#!/usr/bin/env python3
"""Receiver for the Steam Deck setup's reports (the call home of install-wowup.sh).

What it takes (the header of install-wowup.sh is the other side of this):
  POST <BASE>/    body: the report text
                  X-WowUp-Report: <YYYYmmdd-HHMMSS>_<setup|update|start|status>_<ok|warn|error>.txt
                  X-WowUp-Device: a random ID per device
                  Authorization: Bearer <token>      (when a token is set)
  -> 201, saved as <folder>/<device>/<name>

Addon copies, only when FILES is set (the setup's ADDONS_JSON "mirror" sources):
  GET <BASE>/files/<name>.zip   the zip from the FILES folder, only with the token and an
                                X-WowUp-Device listed in FILES/devices.txt (one per line)
                                -> 200, 401 (token), 403 (device) or 404

What it shows, only when READ_PASSWORD is set (HTTP Basic auth, any user name):
  GET <BASE>/                   the newest reports, newest first
  GET <BASE>/<device>/<name>    one report as text
  GET <BASE>/health             "ok", without a password, for checks

The Deck keeps a report until the server answers 2xx and sends the oldest first, so a report
this server refused for good would hold up every later one. So it stores whatever arrives
with the right token: an odd name is cleaned up, an oversized body is cut short and marked.
It refuses only a wrong token (401), too many reports from one address (429), a body far
beyond any report (413) and a full store (507). The Deck's outbox keeps its 20 newest
reports, so even those clear up by themselves.

Usage: receiver.py <port> <folder> [token]
Environment (all optional):
  REPORT_TOKEN     the token (instead of the third argument)
  READ_PASSWORD    password for reading the reports in a browser; unset = no reading
  BIND             address to listen on (default 127.0.0.1)
  BASE             path prefix, e.g. /deck-report when a proxy passes that path on (default "")
  NOTIFY_URL       each new report's name is POSTed here, e.g. an ntfy.sh topic URL
  FILES            folder with the addon copies and devices.txt (see above); unset = none
  KEEP_BYTES, MAX_BYTES, MAX_TOTAL, PER_DEVICE, RATE_PER_HOUR   limits (defaults below)
Standard library only.
"""
import base64
import collections
import hmac
import html
import http.server
import ipaddress
import os
import re
import shutil
import sys
import threading
import time
import urllib.parse
import urllib.request


def env_int(name, default):
    try:
        return int(os.environ.get(name) or default)
    except ValueError:
        return default


PORT = int(sys.argv[1])
FOLDER = os.path.abspath(sys.argv[2])
TOKEN = os.environ.get("REPORT_TOKEN") or (sys.argv[3] if len(sys.argv) > 3 else "")
READ_PASSWORD = os.environ.get("READ_PASSWORD", "")
BIND = os.environ.get("BIND") or "127.0.0.1"
BASE = os.environ.get("BASE", "").strip("/")
BASE = "/" + BASE if BASE else ""
NOTIFY_URL = os.environ.get("NOTIFY_URL", "")
FILES = os.environ.get("FILES", "")

KEEP_BYTES = env_int("KEEP_BYTES", 2_000_000)      # a report is about 30 KB; longer is cut here
MAX_BYTES = env_int("MAX_BYTES", 5_000_000)        # up to this is read (and cut); more is refused
MAX_TOTAL = env_int("MAX_TOTAL", 500_000_000)      # all stored reports together
PER_DEVICE = env_int("PER_DEVICE", 1000)           # the newest this many are kept per device
RATE_PER_HOUR = env_int("RATE_PER_HOUR", 60)       # reports (and failed logins) per address
LIST_LIMIT = 500

NAME_RE = re.compile(r"[0-9]{8}-[0-9]{6}_(setup|update|start|status)_(ok|warn|error)\.txt")
ZIP_RE = re.compile(r"[A-Za-z0-9_-]{1,80}\.zip")
DEVICE_RE = re.compile(r"[A-Za-z0-9-]{1,64}")
SAFE_RE = re.compile(r"[A-Za-z0-9_-][A-Za-z0-9_.-]{0,99}")   # stored names, as read back

LOCK = threading.Lock()
TOTAL = [0]   # bytes stored, kept up to date under LOCK


def log(*parts):
    print(time.strftime("%Y-%m-%d %H:%M:%S"), *parts, flush=True)


class Limiter:
    """At most RATE_PER_HOUR events per key in any hour."""

    def __init__(self):
        self.events = collections.defaultdict(collections.deque)
        self.lock = threading.Lock()

    def allow(self, key):
        now = time.monotonic()
        with self.lock:
            if len(self.events) > 10_000:
                self.events.clear()
            seen = self.events[key]
            while seen and now - seen[0] > 3600:
                seen.popleft()
            if len(seen) >= RATE_PER_HOUR:
                return False
            seen.append(now)
            return True


UPLOADS = Limiter()
BAD_LOGINS = Limiter()


def clean_device(raw):
    if DEVICE_RE.fullmatch(raw):
        return raw
    return re.sub(r"[^A-Za-z0-9-]", "_", raw)[:64] or "unknown"


def clean_name(raw):
    """The Deck's own names pass as they are; anything else gets the server's time in front."""
    if NAME_RE.fullmatch(raw):
        return raw
    name = re.sub(r"[^A-Za-z0-9_.-]", "_", raw)
    name = name[:-4] if name.endswith(".txt") else name
    return f"{time.strftime('%Y%m%d-%H%M%S')}_unbekannt_{name[:60] or 'bericht'}.txt"


def store_size():
    total = 0
    for root, _dirs, files in os.walk(FOLDER):
        for f in files:
            try:
                total += os.path.getsize(os.path.join(root, f))
            except OSError:
                pass
    return total


def prune(folder):
    """Keeps the newest PER_DEVICE reports of one device. Call with LOCK held."""
    try:
        files = [e for e in os.scandir(folder) if e.is_file() and not e.name.startswith(".")]
    except OSError:
        return
    files.sort(key=lambda e: e.stat().st_mtime)
    for old in files[:max(0, len(files) - PER_DEVICE)]:
        try:
            size = old.stat().st_size
            os.remove(old.path)
            TOTAL[0] -= size
        except OSError:
            pass


def notify(device, name):
    if not NOTIFY_URL:
        return

    def send():
        try:
            req = urllib.request.Request(NOTIFY_URL, data=f"{name} (Gerät {device[:8]})".encode(),
                                         headers={"Title": "Steam-Deck-Bericht"})
            urllib.request.urlopen(req, timeout=10).close()
        except Exception as e:   # a notice that does not go out must not cost the report
            log("notify failed:", type(e).__name__)
    threading.Thread(target=send, daemon=True).start()


def known_devices():
    """The device IDs in FILES/devices.txt (read each time, so a new line needs no restart)."""
    try:
        with open(os.path.join(FILES, "devices.txt"), encoding="utf-8") as f:
            return {line.strip() for line in f if line.strip() and not line.startswith("#")}
    except OSError:
        return set()


def kind_of(name):
    m = NAME_RE.fullmatch(name)
    if not m:
        return "", "", ""
    stamp = f"{name[6:8]}.{name[4:6]}.{name[0:4]} {name[9:11]}:{name[11:13]}:{name[13:15]}"
    return stamp, m.group(1), m.group(2)


class Handler(http.server.BaseHTTPRequestHandler):
    timeout = 30            # a client that stops sending does not hold a thread for long
    server_version = "deck-reports"
    sys_version = ""

    def log_message(self, *args):
        pass

    def client_ip(self):
        peer = self.client_address[0]
        forwarded = self.headers.get("X-Forwarded-For", "")
        try:
            behind_proxy = ipaddress.ip_address(peer).is_private or ipaddress.ip_address(peer).is_loopback
        except ValueError:
            behind_proxy = False
        if behind_proxy and forwarded:
            return forwarded.split(",")[-1].strip()   # the proxy appends the address it saw
        return peer

    def reply(self, code, text, ctype="text/plain; charset=utf-8", headers=()):
        body = text.encode("utf-8")
        self.send_response(code)
        self.send_header("Content-Type", ctype)
        self.send_header("Content-Length", str(len(body)))
        self.send_header("Cache-Control", "no-store")
        self.send_header("X-Content-Type-Options", "nosniff")
        for k, v in headers:
            self.send_header(k, v)
        self.end_headers()
        if self.command != "HEAD":
            self.wfile.write(body)

    # ------------------------------------------------------------------ upload
    def do_POST(self):
        path = urllib.parse.urlsplit(self.path).path
        ip = self.client_ip()
        self.close_connection = True
        if path.rstrip("/") != BASE:
            return self.reply(404, "not found\n")
        length = self.headers.get("Content-Length", "")
        if not length.isdigit():
            return self.reply(411, "length required\n")
        length = int(length)
        if length > MAX_BYTES:
            log(413, ip, length)
            return self.reply(413, "too large\n")
        # Read before any answer: closing a socket with unread data resets the connection,
        # and the client (or the proxy in front) would see that instead of the answer.
        try:
            body = self.rfile.read(min(length, KEEP_BYTES))
            rest = length - len(body)
            while rest > 0:
                chunk = self.rfile.read(min(rest, 65536))
                if not chunk:
                    break
                rest -= len(chunk)
        except OSError:
            log("read failed", ip)
            return
        if TOKEN and not hmac.compare_digest(self.headers.get("Authorization", "").encode(),
                                             f"Bearer {TOKEN}".encode()):
            log(401, ip, "wrong token")
            return self.reply(401, "wrong token\n")
        if not UPLOADS.allow(ip):
            log(429, ip)
            return self.reply(429, "too many reports\n")
        if len(body) < length:
            body += f"\n\n[... vom Server gekürzt: {length} Bytes gesendet, {len(body)} behalten]\n".encode()
        device = clean_device(self.headers.get("X-WowUp-Device", ""))
        name = clean_name(self.headers.get("X-WowUp-Report", ""))
        folder = os.path.join(FOLDER, device)
        with LOCK:
            if TOTAL[0] + len(body) > MAX_TOTAL:
                log(507, ip, device, name, "store full")
                return self.reply(507, "store full\n")
            os.makedirs(folder, exist_ok=True)
            target, n = os.path.join(folder, name), 1
            while os.path.exists(target):
                n += 1
                target = os.path.join(folder, f"{name[:-4]}-{n}.txt")
            tmp = os.path.join(folder, f".incoming-{os.getpid()}-{threading.get_ident()}")
            with open(tmp, "wb") as f:
                f.write(body)
            os.replace(tmp, target)
            TOTAL[0] += len(body)
            prune(folder)
        log(201, ip, device, os.path.basename(target), len(body))
        notify(device, os.path.basename(target))
        return self.reply(201, "ok\n")

    # ------------------------------------------------------------------ reading
    def authorized(self):
        auth = self.headers.get("Authorization", "")
        if auth.startswith("Basic "):
            try:
                _user, _, password = base64.b64decode(auth[6:], validate=True).decode("utf-8").partition(":")
            except Exception:
                password = ""
            if hmac.compare_digest(password.encode(), READ_PASSWORD.encode()):
                return True
        return False

    def do_HEAD(self):
        self.do_GET()

    def send_file(self, name):
        """An addon copy: only with the token and a device listed in FILES/devices.txt."""
        ip = self.client_ip()
        if not ZIP_RE.fullmatch(name):
            return self.reply(404, "not found\n")
        device = self.headers.get("X-WowUp-Device", "")
        token_ok = not TOKEN or hmac.compare_digest(self.headers.get("Authorization", "").encode(),
                                                    f"Bearer {TOKEN}".encode())
        device_ok = bool(DEVICE_RE.fullmatch(device)) and device in known_devices()
        if not (token_ok and device_ok):
            if not BAD_LOGINS.allow(ip):
                log(429, ip, "files: too many refused")
                return self.reply(429, "too many attempts\n")
            log(401 if not token_ok else 403, ip, "files:", name, "device", device[:64])
            return self.reply(401, "wrong token\n") if not token_ok else self.reply(403, "unknown device\n")
        path = os.path.join(FILES, name)
        if not os.path.isfile(path):
            log(404, ip, "files:", name)
            return self.reply(404, "not found\n")
        size = os.path.getsize(path)
        self.send_response(200)
        self.send_header("Content-Type", "application/zip")
        self.send_header("Content-Length", str(size))
        self.send_header("Cache-Control", "no-store")
        self.end_headers()
        if self.command != "HEAD":
            with open(path, "rb") as f:
                shutil.copyfileobj(f, self.wfile)
        log(200, ip, device, "files:", name, size)

    def do_GET(self):
        path = urllib.parse.unquote(urllib.parse.urlsplit(self.path).path)
        if path == BASE + "/health":
            return self.reply(200, "ok\n")
        if FILES and path.startswith(BASE + "/files/"):
            return self.send_file(path[len(BASE) + len("/files/"):])
        if path == BASE and BASE:
            return self.reply(301, "", headers=[("Location", BASE + "/")])
        if not path.startswith(BASE + "/") or not READ_PASSWORD:
            return self.reply(404, "not found\n")
        if not self.authorized():
            ip = self.client_ip()
            if "Authorization" in self.headers and not BAD_LOGINS.allow(ip):
                log(429, ip, "too many failed logins")
                return self.reply(429, "too many attempts\n")
            return self.reply(401, "password needed\n",
                              headers=[("WWW-Authenticate", 'Basic realm="Steam-Deck-Berichte", charset="UTF-8"')])
        rel = path[len(BASE) + 1:]
        if rel == "":
            return self.reply(200, self.listing(), "text/html; charset=utf-8")
        parts = rel.split("/")
        if len(parts) == 2 and all(SAFE_RE.fullmatch(p) for p in parts):
            file = os.path.join(FOLDER, parts[0], parts[1])
            if os.path.isfile(file) and os.path.realpath(file).startswith(os.path.realpath(FOLDER) + os.sep):
                with open(file, "rb") as f:
                    text = f.read().decode("utf-8", "replace")
                return self.reply(200, text)
        return self.reply(404, "not found\n")

    def listing(self):
        reports = []
        try:
            devices = [d for d in os.scandir(FOLDER) if d.is_dir() and not d.name.startswith(".")]
        except OSError:
            devices = []
        for d in devices:
            for e in os.scandir(d.path):
                if e.is_file() and not e.name.startswith("."):
                    st = e.stat()
                    reports.append((st.st_mtime, d.name, e.name, st.st_size))
        reports.sort(reverse=True)
        colors = {"ok": "#1a7f37", "warn": "#9a6700", "error": "#cf222e"}
        rows = []
        for mtime, device, name, size in reports[:LIST_LIMIT]:
            stamp, kind, result = kind_of(name)
            stamp = stamp or time.strftime("%d.%m.%Y %H:%M:%S", time.localtime(mtime))
            href = urllib.parse.quote(f"{device}/{name}")
            rows.append(
                f'<tr><td>{html.escape(stamp)}</td><td title="{html.escape(device)}">{html.escape(device[:8])}</td>'
                f'<td>{html.escape(kind or "?")}</td>'
                f'<td style="color:{colors.get(result, "inherit")};font-weight:600">{html.escape(result or "?")}</td>'
                f'<td style="text-align:right">{size // 1024 + 1} KB</td>'
                f'<td><a href="{href}">{html.escape(name)}</a></td></tr>')
        empty = '<tr><td colspan="6">Noch keine Berichte.</td></tr>'
        return (
            '<!doctype html><html lang="de"><head><meta charset="utf-8">'
            '<meta name="viewport" content="width=device-width, initial-scale=1">'
            '<title>Steam-Deck-Berichte</title><style>'
            'body{font:15px/1.4 system-ui,sans-serif;margin:1.5rem;color:#1f2328}'
            'table{border-collapse:collapse}td,th{padding:.3rem .7rem;border-bottom:1px solid #d0d7de;text-align:left}'
            'th{font-weight:600}a{color:#0969da}</style></head><body>'
            f'<h1>Steam-Deck-Berichte</h1><p>{len(reports)} Berichte, die neuesten zuerst.'
            ' Zeiten sind die des Steam Decks.</p>'
            '<table><tr><th>Zeit</th><th>Gerät</th><th>Art</th><th>Ergebnis</th><th>Größe</th><th>Datei</th></tr>'
            + ("".join(rows) or empty) + '</table></body></html>')


def main():
    os.makedirs(FOLDER, exist_ok=True)
    TOTAL[0] = store_size()
    server = http.server.ThreadingHTTPServer((BIND, PORT), Handler)
    server.daemon_threads = True
    log(f"listening on {BIND}:{PORT}{BASE or '/'}; store {FOLDER} ({TOTAL[0]} bytes);",
        "token set" if TOKEN else "NO TOKEN", "| reading", "on" if READ_PASSWORD else "off",
        "| notify", "on" if NOTIFY_URL else "off", "| files", FILES or "off")
    server.serve_forever()


if __name__ == "__main__":
    main()
