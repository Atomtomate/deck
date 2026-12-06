#!/usr/bin/env bash
# Sets up the receiver for the Steam Deck setup's reports beside the Forever Friends hub, on
# the hub's server (the one installed with the hub's install.sh: Docker, Caddy in compose).
# Run it as root on that server, from the folder that holds it and receiver.py:
#
#   sudo bash deploy.sh --token <REPORT_TOKEN from install-wowup.sh> [--hub <hub checkout>]
#
# What it changes, all in the hub's checkout (found from the running hub container):
#   deck-reports/receiver.py      a copy of the receiver.py next to this script
#   docker-compose.override.yml   adds the deck-reports service. Compose reads this file by
#                                 itself, so the hub's scripts/update.sh keeps it running
#   .env                          DECK_REPORT_TOKEN (the token above) and DECK_READ_PASSWORD
#                                 (made once; the password for reading reports in a browser)
#   Caddyfile                     one handle block that sends /deck-report* to the receiver,
#                                 written in place (Caddy's container follows the file itself)
# and /var/lib/deck-reports, where the reports are kept. Then it starts the receiver, checks
# the new Caddyfile, reloads Caddy and asks https://<site>/deck-report/health.
# The hub itself is not restarted or changed. Safe to run again: it refreshes receiver.py and
# leaves alone what is already in place.
#
# Undo: delete the handle block from the Caddyfile (Caddyfile.before-deck-reports is the
# file from before), reload Caddy, then: docker compose rm -sf deck-reports and
# rm docker-compose.override.yml. The reports stay in /var/lib/deck-reports.
set -euo pipefail

log() { printf '==> %s\n' "$*"; }
die() { printf '==> FEHLER / ERROR: %s\n' "$*" >&2; exit 1; }

TOKEN="" HUB=""
while [ $# -gt 0 ]; do
  case "$1" in
    --token) [ $# -ge 2 ] || die "--token needs a value"; TOKEN=$2; shift 2 ;;
    --hub)   [ $# -ge 2 ] || die "--hub needs a value"; HUB=$2; shift 2 ;;
    -h|--help) sed -n '2,23p' "$0"; exit 0 ;;
    *) die "unknown option: $1 (see --help)" ;;
  esac
done

HERE=$(cd "$(dirname "$0")" && pwd)
STORE=${DECK_STORE:-/var/lib/deck-reports}
# DEPLOY_TEST=1 (tests only): run without root against a test checkout, store owned by anyone
CHECK_PORT=${DEPLOY_CHECK_PORT:-443}
[ "$(id -u)" -eq 0 ] || [ -n "${DEPLOY_TEST:-}" ] || die "run as root: sudo bash deploy.sh --token ..."
[ -f "$HERE/receiver.py" ] || die "receiver.py not found next to deploy.sh"
[[ $TOKEN =~ ^[A-Za-z0-9._~-]{16,200}$ ]] ||
  die "--token: give REPORT_TOKEN from install-wowup.sh (16 or more letters, digits, . _ ~ -)"
command -v docker >/dev/null || die "docker not found"
command -v curl >/dev/null || die "curl not found"

# ------------------------------------------------------------------ the hub's checkout
if [ -z "$HUB" ]; then
  cid=$(docker ps -q --filter label=com.docker.compose.service=hub | head -n 1)
  [ -n "$cid" ] || die "no running hub container found; pass --hub <the hub's checkout>"
  HUB=$(docker inspect -f '{{ index .Config.Labels "com.docker.compose.project.working_dir" }}' "$cid")
fi
cd "$HUB" || die "cannot open $HUB"
[ -f docker-compose.yml ] && grep -q '^  hub:' docker-compose.yml || die "$HUB is not the hub's checkout"
[ -f Caddyfile ] || die "no Caddyfile in $HUB"
[ -f .env ] || die "no .env in $HUB"
log "Hub checkout: $HUB"

compose() { docker compose --profile standalone "$@"; }
compose ps --status running --services 2>/dev/null | grep -qx caddy ||
  die "the hub's Caddy container is not running (docker compose --profile standalone); this script only knows that setup"

# The site's name: the first site block's address in the Caddyfile
SITE=$(awk '!/^[[:space:]]*#/ && /^[^[:space:]{][^[:space:]]*[[:space:]]*\{[[:space:]]*$/ { print $1; exit }' Caddyfile)
SITE=${SITE#https://}
[ -n "$SITE" ] && [[ $SITE != http://* ]] || die "could not read an https site address from the Caddyfile"
log "Site: https://$SITE"

# ------------------------------------------------------------------ files
RECREATE=0
if ! cmp -s "$HERE/receiver.py" deck-reports/receiver.py 2>/dev/null; then
  install -D -m 644 "$HERE/receiver.py" deck-reports/receiver.py
  log "Receiver copied to deck-reports/receiver.py"; RECREATE=1
fi

if [ -f docker-compose.override.yml ] && ! grep -q '^  deck-reports:' docker-compose.override.yml; then
  die "docker-compose.override.yml exists and is not this one; add the deck-reports service from server/README.md to it by hand"
fi
if [ ! -f docker-compose.override.yml ]; then
  cat >docker-compose.override.yml <<'YAML'
# Added by deck-setup/server/deploy.sh: the receiver for the Steam Deck setup's reports.
# Compose reads this file next to docker-compose.yml by itself, so scripts/update.sh keeps it
# running. Caddy sends /deck-report* here (the handle block in the Caddyfile).
services:
  deck-reports:
    image: python:3.12-alpine
    restart: unless-stopped
    command: ["python", "-u", "/app/receiver.py", "8080", "/data"]
    environment:
      BIND: "0.0.0.0"
      BASE: /deck-report
      REPORT_TOKEN: ${DECK_REPORT_TOKEN:-}
      READ_PASSWORD: ${DECK_READ_PASSWORD:-}
      NOTIFY_URL: ${DECK_NOTIFY_URL:-}
    volumes:
      - ./deck-reports/receiver.py:/app/receiver.py:ro
      - /var/lib/deck-reports:/data
    user: "65534:65534"
    read_only: true
    cap_drop: [ALL]
    security_opt: ["no-new-privileges:true"]
    logging:
      driver: json-file
      options: {max-size: "5m", max-file: "3"}
YAML
  [ "$STORE" = /var/lib/deck-reports ] || sed -i "s|/var/lib/deck-reports:/data|$STORE:/data|" docker-compose.override.yml
  log "Wrote docker-compose.override.yml"; RECREATE=1
fi

set_env() {  # set_env <key> <value>: adds or replaces one line in .env
  if grep -q "^$1=" .env; then
    [ "$(sed -n "s/^$1=//p" .env | tail -n 1)" = "$2" ] && return 0
    sed -i "s|^$1=.*|$1=$2|" .env
  else
    printf '%s=%s\n' "$1" "$2" >>.env
  fi
  log "Set $1 in .env"; RECREATE=1
}
set_env DECK_REPORT_TOKEN "$TOKEN"
grep -q '^DECK_READ_PASSWORD=.' .env || set_env DECK_READ_PASSWORD "$(head -c 18 /dev/urandom | base64 | tr -d '/+=')"

if [ -n "${DEPLOY_TEST:-}" ]; then install -d -m 777 "$STORE"; else install -d -m 700 -o 65534 -g 65534 "$STORE"; fi

# ------------------------------------------------------------------ the receiver
if [ "$RECREATE" = 1 ]; then compose up -d --force-recreate deck-reports
else compose up -d deck-reports; fi
ok=0
for _ in $(seq 20); do
  if compose exec -T deck-reports python -c \
      "import urllib.request; urllib.request.urlopen('http://127.0.0.1:8080/deck-report/health', timeout=3)" 2>/dev/null; then
    ok=1; break
  fi
  sleep 1
done
[ "$ok" = 1 ] || { compose logs --tail 30 deck-reports; die "the receiver does not answer inside its container"; }
log "Receiver is up"

# ------------------------------------------------------------------ Caddy
if grep -q 'reverse_proxy deck-reports:8080' Caddyfile; then
  log "Caddyfile already sends /deck-report to the receiver"
else
  cp -p Caddyfile Caddyfile.before-deck-reports
  BLOCK=$(printf '\t%s\n' \
    '# Steam Deck setup reports: deck-reports in docker-compose.override.yml (deploy.sh)' \
    'handle /deck-report* {' \
    '	request_body {' \
    '		max_size 6MB' \
    '	}' \
    '	reverse_proxy deck-reports:8080' \
    '}')
  new=$(BLOCK="$BLOCK" awk '
    { print }
    !done && !/^[[:space:]]*#/ && /^[^[:space:]{][^[:space:]]*[[:space:]]*\{[[:space:]]*$/ { print ENVIRON["BLOCK"]; done = 1 }
  ' Caddyfile)
  # In place, not a new file: Caddy's container has this file mounted and would keep the old one
  printf '%s\n' "$new" >Caddyfile
  if ! compose exec -T caddy caddy validate --config /etc/caddy/Caddyfile --adapter caddyfile >/tmp/deck-caddy-validate.log 2>&1; then
    cat Caddyfile.before-deck-reports >Caddyfile
    tail -n 20 /tmp/deck-caddy-validate.log >&2
    die "Caddy refused the new Caddyfile; the old one is back and nothing was reloaded"
  fi
  compose exec -T caddy caddy reload --config /etc/caddy/Caddyfile --adapter caddyfile
  log "Caddy reloaded with the /deck-report route"
fi

# ------------------------------------------------------------------ check from the outside
curl_site() { curl -sS --max-time 20 --resolve "$SITE:$CHECK_PORT:127.0.0.1" ${DEPLOY_INSECURE:+-k} "$@"; }
ORIGIN="https://$SITE:$CHECK_PORT"
health=$(curl_site "$ORIGIN/deck-report/health" 2>&1) || true
[ "$health" = ok ] || die "https://$SITE/deck-report/health answered: $health"
code=$(curl_site -o /dev/null -w '%{http_code}' -X POST --data-binary x "$ORIGIN/deck-report" 2>/dev/null) || true
[ "$code" = 401 ] || die "a report without the token should get 401, got: $code"
code=$(curl_site -o /dev/null -w '%{http_code}' "$ORIGIN/" 2>/dev/null) || true
case "$code" in 2??|3??) ;; *) die "the hub itself answers $code now; check: docker compose logs caddy hub" ;; esac
log "Checked: health ok, reports without the token refused, the hub still answers ($code)"

cat <<EOF

Fertig / Done.
  In install-wowup.sh:   REPORT_URL="https://$SITE/deck-report"
                         REPORT_TOKEN="$TOKEN"
  Read the reports:      https://$SITE/deck-report/   (any user name; the password is
                         DECK_READ_PASSWORD in $HUB/.env)
  Receiver log:          cd $HUB && docker compose logs deck-reports
  Push notices (optional): put DECK_NOTIFY_URL=https://ntfy.sh/<your topic> into .env, run this again
EOF
