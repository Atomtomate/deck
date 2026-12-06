#!/usr/bin/env bash
# Tests server/deploy.sh without root, against a stand-in for the hub's server:
#   - the nginx site file is a copy of the real one (certbot TLS, location / to the hub),
#     and every "nginx -t" is the real nginx (nginx:alpine in Docker) reading it
#   - systemctl is a stand-in that runs the unit's ExecStart with its EnvironmentFile
#   - the receiver's own tests run once more under Python 3.8, the server's version
# Needs Docker, curl, openssl. Run: bash tests/test-deploy.sh
set -u
HERE="$(cd "$(dirname "$0")" && pwd)"
SRC="$(cd "$HERE/.." && pwd)"
DEPLOY="$SRC/server/deploy.sh"
T="$HOME/deck-deploy-test"
PASS=0 FAILED=0
check() {  # check <description> <command...>
  local desc="$1"; shift
  if "$@" >/dev/null 2>&1; then echo "PASS  $desc"; PASS=$((PASS + 1))
  else echo "FAIL  $desc"; FAILED=$((FAILED + 1)); fi
}
stop_receiver() { [ -f "$T/receiver.pid" ] && kill "$(cat "$T/receiver.pid")" 2>/dev/null; rm -f "$T/receiver.pid"; }
trap stop_receiver EXIT
stop_receiver; rm -rf "$T"; mkdir -p "$T"/{bin,nginx/conf.d,le/live/78.46.228.140.sslip.io,systemd}

export T DEPLOY_TEST=1 DECK_PORT=8790
export DECK_NGINX_CONF="$T/nginx/conf.d/wow-forever-hub.conf" DECK_APP_DIR="$T/opt/deck-reports"
export DECK_ENV_FILE="$T/deck-reports.env" DECK_UNIT_DIR="$T/systemd" DECK_BACKUP_DIR="$T/backups"
export DECK_STORE="$T/store" DEPLOY_CHECK_BASE="http://127.0.0.1:8790"
CONF="$DECK_NGINX_CONF" UNIT="$T/systemd/deck-reports.service"

# The hub's nginx site file as it is on the server (certbot wrote the TLS lines; no final newline)
printf '%s' 'server {
    server_name 78.46.228.140.sslip.io;
    client_max_body_size 10m;
    location / {
        proxy_pass http://127.0.0.1:3000;
        proxy_set_header Host $host;
        proxy_set_header X-Real-IP $remote_addr;
        proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto $scheme;
    }

    listen [::]:443 ssl ipv6only=on; # managed by Certbot
    listen 443 ssl; # managed by Certbot
    ssl_certificate /etc/letsencrypt/live/78.46.228.140.sslip.io/fullchain.pem; # managed by Certbot
    ssl_certificate_key /etc/letsencrypt/live/78.46.228.140.sslip.io/privkey.pem; # managed by Certbot
    include /etc/letsencrypt/options-ssl-nginx.conf; # managed by Certbot
    ssl_dhparam /etc/letsencrypt/ssl-dhparams.pem; # managed by Certbot

}
server {
    if ($host = 78.46.228.140.sslip.io) {
        return 301 https://$host$request_uri;
    } # managed by Certbot


    listen 80;
    listen [::]:80;
    server_name 78.46.228.140.sslip.io;
    return 404; # managed by Certbot


}' >"$CONF"
cp "$CONF" "$T/original.conf"
# What certbot's include files hold, and a throwaway certificate
printf '%s\n' 'ssl_session_cache shared:le_nginx_SSL:10m;' 'ssl_session_timeout 1440m;' 'ssl_session_tickets off;' \
  'ssl_protocols TLSv1.2 TLSv1.3;' 'ssl_prefer_server_ciphers off;' >"$T/le/options-ssl-nginx.conf"
openssl dhparam -dsaparam -out "$T/le/ssl-dhparams.pem" 2048 2>/dev/null
openssl req -x509 -newkey rsa:2048 -nodes -days 1 -subj /CN=78.46.228.140.sslip.io \
  -keyout "$T/le/live/78.46.228.140.sslip.io/privkey.pem" -out "$T/le/live/78.46.228.140.sslip.io/fullchain.pem" 2>/dev/null

cat >"$T/bin/nginx" <<'SH'
#!/bin/bash
[ "$1" = -t ] || { echo "unexpected: nginx $*" >&2; exit 1; }
echo "nginx -t" >>"$T/calls.log"
docker run --rm -v "$T/nginx/conf.d:/etc/nginx/conf.d:ro" -v "$T/le:/etc/letsencrypt:ro" nginx:alpine nginx -t
SH
cat >"$T/bin/systemctl" <<'SH'
#!/bin/bash
echo "systemctl $*" >>"$T/calls.log"
pidf="$T/receiver.pid"
running() { [ -f "$pidf" ] && kill -0 "$(cat "$pidf")" 2>/dev/null; }
start() {
  running && return 0
  cmd=$(sed -n 's/^ExecStart=//p' "$DECK_UNIT_DIR/deck-reports.service")
  ( set -a; . "$DECK_ENV_FILE"; set +a; exec $cmd ) >>"$T/receiver.log" 2>&1 &
  echo $! >"$pidf"
}
stop() { running && kill "$(cat "$pidf")"; rm -f "$pidf"; sleep 0.3; }
case "$*" in
  "is-active -q deck-reports") running ;;
  "enable -q deck-reports"|"daemon-reload"|"reload nginx") exit 0 ;;
  "start deck-reports") start ;;
  "restart deck-reports") stop; start ;;
  "disable --now deck-reports") stop ;;
  *) echo "unexpected: systemctl $*" >&2; exit 1 ;;
esac
SH
printf '#!/bin/sh\necho "(journal of deck-reports)"\n' >"$T/bin/journalctl"
chmod +x "$T/bin/"*
export PATH="$T/bin:$PATH"
deploy() { local log="$1"; shift; : >"$T/calls.log"; bash "$DEPLOY" "$@" >"$log" 2>&1; }
same_text() { cmp <(sed -e '$a\' "$1") <(sed -e '$a\' "$2"); }   # ignores a missing final newline
TOKEN=$(sed -n 's/^REPORT_TOKEN="\([A-Za-z0-9_-]*\)".*/\1/p' "$SRC/install-wowup.sh")

echo "== the stand-in"
check "real nginx accepts the server's site file as it is" bash "$T/bin/nginx" -t

echo "== nginx refuses: the old file comes back"
sed 's/^    client_max_body_size 10m;$/    client_max_body_size 10m;\n    no_such_directive on;/' "$T/original.conf" >"$T/broken.conf"
cat "$T/broken.conf" >"$CONF"
deploy "$T/run0.log"; rc=$?
check "deploy stops (exit $rc)" test "$rc" -ne 0
check "  and says why" grep -q "nginx refused the new config" "$T/run0.log"
check "  the site file is exactly as before" cmp "$CONF" "$T/broken.conf"
check "  nginx was not reloaded" bash -c "! grep -q 'reload nginx' '$T/calls.log'"
stop_receiver; rm -rf "$T/opt" "$T/deck-reports.env" "$UNIT"
cat "$T/original.conf" >"$CONF"

echo "== first deploy"
deploy "$T/run1.log"; rc=$?
check "deploy finishes (exit $rc)" test "$rc" -eq 0
check "  takes the token from install-wowup.sh" grep -qx "REPORT_TOKEN=$TOKEN" "$DECK_ENV_FILE"
check "  makes a reading password, root only" bash -c "grep -qE '^READ_PASSWORD=.{20,}$' '$DECK_ENV_FILE' && [ \"\$(stat -c %a '$DECK_ENV_FILE')\" = 600 ]"
check "  does not print the password" bash -c "! grep -q \"\$(sed -n 's/^READ_PASSWORD=//p' '$DECK_ENV_FILE')\" '$T/run1.log'"
check "  copies the receiver" cmp "$SRC/server/receiver.py" "$DECK_APP_DIR/receiver.py"
check "  unit runs it as a throwaway user on 127.0.0.1:8790" bash -c "grep -q '^DynamicUser=yes' '$UNIT' && grep -q 'receiver.py 8790 ' '$UNIT' && grep -qx 'BIND=127.0.0.1' '$DECK_ENV_FILE'"
if command -v systemd-analyze >/dev/null; then
  check "  systemd accepts the unit (systemd-analyze verify)" systemd-analyze verify "$UNIT"
fi
check "  route sits in front of the hub's location /, once" bash -c "[ \"\$(grep -c 'location ^~ /deck-report' '$CONF')\" = 1 ] && awk '/location \\^~ \\/deck-report/ {r=NR} /location \\/ \\{/ {h=NR} END {exit !(r && h && r < h)}' '$CONF'"
check "  forwards the sender's address, not a chain" grep -q 'proxy_set_header X-Forwarded-For \$remote_addr;' "$CONF"
check "  real nginx accepts the new file" bash "$T/bin/nginx" -t
check "  nginx tested, then reloaded" awk '/nginx -t/ && !t { t = NR } /reload nginx/ { r = NR } END { exit !(t && r && t < r) }' "$T/calls.log"
newest=$(ls -1t "$T/backups/"wow-forever-hub.conf.* 2>/dev/null | head -n 1)
check "  the old file is backed up" same_text "$newest" "$T/original.conf"
check "  checks itself" grep -q "Checked: health ok, a report without the token is refused" "$T/run1.log"
NAME=20261206-123000_setup_ok.txt
code=$(curl -s -o /dev/null -w '%{http_code}' -H "Authorization: Bearer $TOKEN" -H "X-WowUp-Report: $NAME" \
  -H 'X-WowUp-Device: deck-1' -H 'X-Forwarded-For: 198.51.100.7' --data-binary 'Ergebnis: OK' http://127.0.0.1:8790/deck-report)
check "a report with the token is taken ($code)" test "$code" = 201
check "  and lands in the store" grep -qx 'Ergebnis: OK' "$DECK_STORE/deck-1/$NAME"
check "  the log has the address nginx passes on" grep -q " 201 198.51.100.7 deck-1 $NAME" "$T/receiver.log"
PW=$(sed -n 's/^READ_PASSWORD=//p' "$DECK_ENV_FILE")
check "the list needs the password, and shows the report with it" bash -c "[ \"\$(curl -s -o /dev/null -w '%{http_code}' http://127.0.0.1:8790/deck-report/)\" = 401 ] && curl -s -u 'x:$PW' http://127.0.0.1:8790/deck-report/ | grep -q '$NAME'"

echo "== run again"
cp "$CONF" "$T/after1.conf"; cp "$DECK_ENV_FILE" "$T/after1.env"; cp "$UNIT" "$T/after1.unit"
deploy "$T/run2.log"; rc=$?
check "second run finishes (exit $rc)" test "$rc" -eq 0
check "  changes nothing" bash -c "cmp '$CONF' '$T/after1.conf' && cmp '$DECK_ENV_FILE' '$T/after1.env' && cmp '$UNIT' '$T/after1.unit'"
check "  neither restarts the receiver nor reloads nginx" bash -c "! grep -q -E 'restart deck-reports|reload nginx' '$T/calls.log'"
deploy "$T/run3.log" --token other-token-0123456789; rc=$?
check "a new token is taken and the receiver restarted (exit $rc)" bash -c "[ $rc -eq 0 ] && grep -qx 'REPORT_TOKEN=other-token-0123456789' '$DECK_ENV_FILE' && [ \"\$(grep -c '^REPORT_TOKEN=' '$DECK_ENV_FILE')\" = 1 ] && grep -q 'restart deck-reports' '$T/calls.log'"
check "  the old token no longer works" test "$(curl -s -o /dev/null -w '%{http_code}' -H "Authorization: Bearer $TOKEN" --data-binary x http://127.0.0.1:8790/deck-report)" = 401
check "  the password stayed" grep -qx "READ_PASSWORD=$PW" "$DECK_ENV_FILE"
check "a short token is refused" bash -c "! bash '$DEPLOY' --token short"

echo "== addon copies (--files)"
mkdir -p "$T/files"
python3 -c 'import sys, zipfile; z = zipfile.ZipFile(sys.argv[1], "w"); z.writestr("Baganator/Baganator.toc", "## Interface: 16001\n"); z.close()' "$T/files/baganator.zip"
printf 'deck-1\n' >"$T/files/devices.txt"
: >"$T/calls.log"
deploy "$T/run3f.log" --token other-token-0123456789 --files "$T/files"; rc=$?
check "deploy with --files finishes (exit $rc)" test "$rc" -eq 0
check "  copies installed, readable by the throwaway user" \
  bash -c "cmp '$T/files/baganator.zip' '$DECK_APP_DIR/files/baganator.zip' && [ \"\$(stat -c %a '$DECK_APP_DIR/files/baganator.zip')\" = 644 ] && [ \"\$(stat -c %a '$DECK_APP_DIR/files')\" = 755 ]"
check "  turned on in the settings, receiver restarted" bash -c "grep -qx 'FILES=$DECK_APP_DIR/files' '$DECK_ENV_FILE' && grep -q 'restart deck-reports' '$T/calls.log'"
check "  the known device gets the copy" test "$(curl -s -o /dev/null -w '%{http_code}' -H 'Authorization: Bearer other-token-0123456789' -H 'X-WowUp-Device: deck-1' http://127.0.0.1:8790/deck-report/files/baganator.zip)" = 200
check "  another device does not" test "$(curl -s -o /dev/null -w '%{http_code}' -H 'Authorization: Bearer other-token-0123456789' -H 'X-WowUp-Device: deck-2' http://127.0.0.1:8790/deck-report/files/baganator.zip)" = 403
cp "$DECK_ENV_FILE" "$T/after3f.env"; : >"$T/calls.log"
deploy "$T/run3g.log" --token other-token-0123456789; rc=$?
check "a later run without --files keeps the copies, no restart (exit $rc)" \
  bash -c "[ $rc -eq 0 ] && cmp '$DECK_ENV_FILE' '$T/after3f.env' && test -f '$DECK_APP_DIR/files/baganator.zip' && ! grep -q 'restart deck-reports' '$T/calls.log'"
rm "$T/files/devices.txt"
check "--files without devices.txt is refused" bash -c "! bash '$DEPLOY' --token other-token-0123456789 --files '$T/files'"

echo "== a taken port"
stop_receiver; rm -f "$UNIT"
python3 -m http.server 8790 --bind 127.0.0.1 >/dev/null 2>&1 & other=$!; sleep 0.5
deploy "$T/run4.log"; rc=$?
kill "$other" 2>/dev/null; wait "$other" 2>/dev/null
check "deploy stops when port 8790 is someone else's (exit $rc)" bash -c "[ $rc -ne 0 ] && grep -q 'port 8790 on this server is taken' '$T/run4.log'"

echo "== remove"
deploy "$T/run5.log"; deploy "$T/run6.log" --remove; rc=$?
check "remove finishes (exit $rc)" test "$rc" -eq 0
check "  the site file is as it was" same_text "$CONF" "$T/original.conf"
check "  real nginx accepts it" bash "$T/bin/nginx" -t
check "  receiver stopped, unit, settings and copy gone" bash -c "! test -e '$T/receiver.pid' && ! test -e '$UNIT' && ! test -e '$DECK_ENV_FILE' && ! test -e '$DECK_APP_DIR'"
check "  the reports stay" test -f "$DECK_STORE/deck-1/$NAME"

echo "== the receiver on the server's Python (3.8)"
check "receiver tests pass under Python 3.8" docker run --rm -v "$SRC:/w:ro" python:3.8-alpine \
  sh -c 'apk add -q --no-progress bash curl coreutils >/dev/null 2>&1 && bash /w/tests/test-receiver.sh'

echo
echo "Passed: $PASS  Failed: $FAILED   (files in $T)"
[ "$FAILED" -eq 0 ]
