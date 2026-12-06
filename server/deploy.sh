#!/usr/bin/env bash
# Sets up the receiver for the Steam Deck setup's reports on the Forever Friends hub's server:
# a small systemd service on 127.0.0.1 and one nginx location that sends
# https://<hub site>/deck-report to it. The hub, its container and its .env are not touched.
#
# On the server, in a checkout of this repository:
#   sudo bash server/deploy.sh             set up, or update after a git pull (safe to run again)
#   sudo bash server/deploy.sh --remove    take it all out again (the reports stay)
# Options: --token <token> (default: REPORT_TOKEN in ../install-wowup.sh)
#          --conf <nginx site file> (default: /etc/nginx/conf.d/wow-forever-hub.conf)
#          --files <folder>  the addon copies (*.zip) and devices.txt (the device IDs allowed
#                            to download them, one per line) to serve under /deck-report/files/;
#                            replaces the ones served so far
#
# What it writes:
#   /opt/deck-reports/receiver.py              a copy of the receiver.py next to this script
#   /opt/deck-reports/files/                   with --files: the addon copies and devices.txt
#   /etc/deck-reports.env                      REPORT_TOKEN, READ_PASSWORD (made once), BIND, BASE;
#                                              root only
#   /etc/systemd/system/deck-reports.service   runs the receiver as a throwaway system user;
#                                              reports go to /var/lib/deck-reports
#   the nginx site file                        one "location ^~ /deck-report" block between
#                                              "# deck-reports: begin/end" lines, after a backup
#                                              in /var/backups/deck-reports
# nginx is reloaded only after "nginx -t" accepts the new file; if it does not, the old file is
# put back. At the end it checks https://<site>/deck-report/health, that a report without the
# token is refused and that the hub still answers.
set -euo pipefail

log() { printf '==> %s\n' "$*"; }
die() { printf '==> ERROR: %s\n' "$*" >&2; exit 1; }

HERE=$(cd "$(dirname "$0")" && pwd)
TOKEN="" REMOVE=0 FILES_SRC=""
CONF=${DECK_NGINX_CONF:-/etc/nginx/conf.d/wow-forever-hub.conf}
while [ $# -gt 0 ]; do
  case "$1" in
    --token)  [ $# -ge 2 ] || die "--token needs a value"; TOKEN=$2; shift 2 ;;
    --conf)   [ $# -ge 2 ] || die "--conf needs a value"; CONF=$2; shift 2 ;;
    --files)  [ $# -ge 2 ] || die "--files needs a folder"; FILES_SRC=$2; shift 2 ;;
    --remove) REMOVE=1; shift ;;
    -h|--help) sed -n '2,28p' "$0"; exit 0 ;;
    *) die "unknown option: $1 (see --help)" ;;
  esac
done

# Overridable only for tests/test-deploy.sh
APP_DIR=${DECK_APP_DIR:-/opt/deck-reports}
ENV_FILE=${DECK_ENV_FILE:-/etc/deck-reports.env}
UNIT=${DECK_UNIT_DIR:-/etc/systemd/system}/deck-reports.service
BACKUPS=${DECK_BACKUP_DIR:-/var/backups/deck-reports}
STORE=${DECK_STORE:-/var/lib/deck-reports}
PORT=${DECK_PORT:-8090}
CHECK_BASE=${DEPLOY_CHECK_BASE:-}       # tests: check the receiver directly instead of the site

[ "$(id -u)" -eq 0 ] || [ -n "${DEPLOY_TEST:-}" ] || die "run it with sudo: sudo bash server/deploy.sh"
for c in nginx systemctl curl python3; do command -v "$c" >/dev/null || die "$c not found"; done
[ -f "$CONF" ] || die "nginx site file not found: $CONF (give it with --conf)"
SITE=$(awk '$1 == "server_name" { sub(/;$/, "", $2); print $2; exit }' "$CONF")
[ -n "$SITE" ] || die "no server_name in $CONF"
log "Site: https://$SITE (nginx file $CONF)"

# Writes the nginx site file, tests the whole config and reloads, or puts the old file back.
nginx_apply() {  # nginx_apply <new content>
  local backup
  mkdir -p "$BACKUPS"
  backup="$BACKUPS/$(basename "$CONF").$(date +%Y%m%d-%H%M%S)"
  cp -p "$CONF" "$backup"
  printf '%s\n' "$1" >"$CONF"
  if ! nginx -t >"$BACKUPS/nginx-test.log" 2>&1; then
    cat "$backup" >"$CONF"
    tail -n 20 "$BACKUPS/nginx-test.log" >&2
    die "nginx refused the new config; the old file is back and nginx was not reloaded"
  fi
  systemctl reload nginx
  # Keep the newest 5 backups
  ls -1t "$BACKUPS/$(basename "$CONF")".* 2>/dev/null | tail -n +6 | while read -r old; do rm -f "$old"; done
  log "nginx reloaded (backup of the old file: $backup)"
}

# ------------------------------------------------------------------ remove
if [ "$REMOVE" = 1 ]; then
  if grep -q '# deck-reports: begin' "$CONF"; then
    nginx_apply "$(awk '/# deck-reports: begin/ { skip = 1 } !skip { print } /# deck-reports: end/ { skip = 0 }' "$CONF")"
  fi
  systemctl disable --now deck-reports >/dev/null 2>&1 || true
  rm -f "$UNIT" "$ENV_FILE"
  rm -rf "$APP_DIR"
  systemctl daemon-reload
  log "Removed. The reports stay in $STORE (with the throwaway user: /var/lib/private/deck-reports)."
  exit 0
fi

# ------------------------------------------------------------------ token
if [ -z "$TOKEN" ] && [ -f "$HERE/../install-wowup.sh" ]; then
  TOKEN=$(sed -n 's/^REPORT_TOKEN="\([A-Za-z0-9_-]*\)".*/\1/p' "$HERE/../install-wowup.sh" | head -n 1)
fi
[[ $TOKEN =~ ^[A-Za-z0-9._~-]{16,200}$ ]] ||
  die "no usable token: give --token, or run this from a checkout whose install-wowup.sh sets REPORT_TOKEN"

# ------------------------------------------------------------------ receiver, settings, service
RESTART=0
[ -f "$HERE/receiver.py" ] || die "receiver.py not found next to deploy.sh"
python3 -c 'import sys; sys.exit(sys.version_info < (3, 7))' || die "the receiver needs Python 3.7 or newer"
if ! cmp -s "$HERE/receiver.py" "$APP_DIR/receiver.py" 2>/dev/null; then
  install -D -m 644 "$HERE/receiver.py" "$APP_DIR/receiver.py"
  log "Receiver copied to $APP_DIR/receiver.py"; RESTART=1
fi

if [ ! -f "$ENV_FILE" ]; then
  ( umask 077; cat >"$ENV_FILE" <<EOF
# Settings of deck-reports.service (server/deploy.sh in wow-forever-deck-setup)
REPORT_TOKEN=$TOKEN
READ_PASSWORD=$(head -c 18 /dev/urandom | base64 | tr -d '/+=')
BIND=127.0.0.1
BASE=/deck-report
# Optional: a push notice for each new report, e.g. an ntfy.sh topic
# NOTIFY_URL=https://ntfy.sh/<your topic>
EOF
  )
  log "Wrote $ENV_FILE (token and a new reading password)"; RESTART=1
else
  if ! grep -qx "REPORT_TOKEN=$TOKEN" "$ENV_FILE"; then
    sed -i "s|^REPORT_TOKEN=.*|REPORT_TOKEN=$TOKEN|" "$ENV_FILE"
    grep -qx "REPORT_TOKEN=$TOKEN" "$ENV_FILE" || printf 'REPORT_TOKEN=%s\n' "$TOKEN" >>"$ENV_FILE"
    log "Updated the token in $ENV_FILE"; RESTART=1
  fi
  if ! grep -q '^READ_PASSWORD=.' "$ENV_FILE"; then
    printf 'READ_PASSWORD=%s\n' "$(head -c 18 /dev/urandom | base64 | tr -d '/+=')" >>"$ENV_FILE"
    log "Added a reading password to $ENV_FILE"; RESTART=1
  fi
fi
chmod 600 "$ENV_FILE"

# ------------------------------------------------------------------ addon copies
if [ -n "$FILES_SRC" ]; then
  [ -d "$FILES_SRC" ] || die "--files: no such folder: $FILES_SRC"
  [ -s "$FILES_SRC/devices.txt" ] || die "--files: $FILES_SRC/devices.txt is missing or empty"
  ls "$FILES_SRC"/*.zip >/dev/null 2>&1 || die "--files: no .zip files in $FILES_SRC"
  for z in "$FILES_SRC"/*.zip; do
    [[ $(basename "$z") =~ ^[A-Za-z0-9_-]{1,80}\.zip$ ]] || die "--files: odd file name: $(basename "$z")"
    python3 -c 'import sys, zipfile; sys.exit(zipfile.ZipFile(sys.argv[1]).testzip() is not None)' "$z" ||
      die "--files: damaged zip: $z"
  done
  rm -rf "$APP_DIR/files.new"
  install -d -m 755 "$APP_DIR/files.new"
  install -m 644 "$FILES_SRC"/*.zip "$FILES_SRC/devices.txt" "$APP_DIR/files.new/"
  rm -rf "$APP_DIR/files.old"
  [ -d "$APP_DIR/files" ] && mv "$APP_DIR/files" "$APP_DIR/files.old"
  mv "$APP_DIR/files.new" "$APP_DIR/files"
  rm -rf "$APP_DIR/files.old"
  log "Addon copies served: $(cd "$APP_DIR/files" && ls *.zip | tr '\n' ' ')($(grep -vc '^#' "$APP_DIR/files/devices.txt") devices)"
fi
if [ -d "$APP_DIR/files" ] && ! grep -qx "FILES=$APP_DIR/files" "$ENV_FILE"; then
  sed -i '/^FILES=/d' "$ENV_FILE"
  printf 'FILES=%s\n' "$APP_DIR/files" >>"$ENV_FILE"
  log "Turned on the addon copies in $ENV_FILE"; RESTART=1
fi

unit=$(cat <<EOF
# Written by server/deploy.sh in wow-forever-deck-setup; run it again rather than editing this.
[Unit]
Description=Receiver for the Steam Deck setup's reports (wow-forever-deck-setup)
After=network.target

[Service]
EnvironmentFile=$ENV_FILE
ExecStart=$(command -v python3) -u $APP_DIR/receiver.py $PORT $STORE
DynamicUser=yes
StateDirectory=deck-reports
StateDirectoryMode=0700
Restart=on-failure
RestartSec=5
NoNewPrivileges=yes
ProtectSystem=strict
ProtectHome=yes
PrivateTmp=yes
PrivateDevices=yes
ProtectKernelTunables=yes
ProtectKernelModules=yes
ProtectControlGroups=yes
RestrictAddressFamilies=AF_UNIX AF_INET AF_INET6
RestrictNamespaces=yes
LockPersonality=yes
MemoryMax=256M

[Install]
WantedBy=multi-user.target
EOF
)
if [ "$(cat "$UNIT" 2>/dev/null)" != "$unit" ]; then
  printf '%s\n' "$unit" >"$UNIT"
  systemctl daemon-reload
  log "Wrote $UNIT"; RESTART=1
fi

if ! systemctl is-active -q deck-reports && command -v ss >/dev/null &&
   [ -n "$(ss -ltnH "sport = :$PORT" 2>/dev/null)" ]; then
  die "port $PORT on this server is taken by something else; give another with DECK_PORT=<port>"
fi
systemctl enable -q deck-reports
if [ "$RESTART" = 1 ]; then systemctl restart deck-reports; else systemctl start deck-reports; fi
ok=0
for _ in $(seq 15); do
  [ "$(curl -s --max-time 3 "http://127.0.0.1:$PORT/deck-report/health" 2>/dev/null)" = ok ] && { ok=1; break; }
  sleep 1
done
if [ "$ok" != 1 ]; then
  journalctl -u deck-reports -n 30 --no-pager 2>/dev/null || true
  die "the receiver does not answer on 127.0.0.1:$PORT (log above)"
fi
log "Receiver is up on 127.0.0.1:$PORT"

# ------------------------------------------------------------------ nginx
if grep -q '# deck-reports: begin' "$CONF"; then
  log "nginx already sends /deck-report to the receiver"
else
  grep -qE '^[[:space:]]*location[[:space:]]+/[[:space:]]*\{' "$CONF" ||
    die "no 'location / {' block in $CONF to put the route in front of"
  BLOCK=$(cat <<EOF
    # deck-reports: begin (Steam Deck setup reports; server/deploy.sh in wow-forever-deck-setup)
    location ^~ /deck-report {
        proxy_pass http://127.0.0.1:$PORT;
        proxy_set_header Host \$host;
        proxy_set_header X-Forwarded-For \$remote_addr;
        proxy_set_header X-Forwarded-Proto \$scheme;
        client_max_body_size 6m;
    }
    # deck-reports: end
EOF
)
  nginx_apply "$(BLOCK="$BLOCK" awk '
    !done && /^[[:space:]]*location[[:space:]]+\/[[:space:]]*\{/ { print ENVIRON["BLOCK"]; done = 1 }
    { print }' "$CONF")"
fi

# ------------------------------------------------------------------ check from the outside
if [ -n "$CHECK_BASE" ]; then
  check() { curl -sS --max-time 20 "$@"; }; BASE_URL=$CHECK_BASE
else
  check() { curl -sS --max-time 20 --resolve "$SITE:443:127.0.0.1" "$@"; }; BASE_URL="https://$SITE"
fi
# Right after a reload nginx's old workers still answer for a moment (without the route)
for _ in $(seq 15); do
  health=$(check "$BASE_URL/deck-report/health" 2>&1) || true
  [ "$health" = ok ] && break
  sleep 1
done
[ "$health" = ok ] || die "$BASE_URL/deck-report/health answered: ${health:0:300}"
code=$(check -o /dev/null -w '%{http_code}' -X POST --data-binary x "$BASE_URL/deck-report" 2>/dev/null) || true
[ "$code" = 401 ] || die "a report without the token should get 401, got: $code"
if [ -z "$CHECK_BASE" ]; then
  code=$(check -o /dev/null -w '%{http_code}' "$BASE_URL/" 2>/dev/null) || true
  case "$code" in 2??|3??) ;; *) die "the hub itself answers $code now; check: sudo nginx -t; sudo systemctl status nginx" ;; esac
  log "Checked: health ok, a report without the token is refused, the hub still answers ($code)"
else
  log "Checked: health ok, a report without the token is refused"
fi

cat <<EOF

Done.
  Reports arrive at:  https://$SITE/deck-report   (install-wowup.sh sends them there)
  Read them at:       https://$SITE/deck-report/   any user name; the password:
                        sudo grep READ_PASSWORD $ENV_FILE
  On the server:      sudo ls /var/lib/private/deck-reports     log: journalctl -u deck-reports
  Push notices:       set NOTIFY_URL in $ENV_FILE, then: sudo systemctl restart deck-reports
EOF
