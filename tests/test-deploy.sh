#!/usr/bin/env bash
# Tests server/deploy.sh against a stand-in for the hub's server: a compose project shaped like
# the hub's (a "hub" service, Caddy under the "standalone" profile with the Caddyfile mounted),
# with Caddy's own test certificate on 127.0.0.1:8443. Needs Docker with compose; pulls
# caddy:2-alpine and python:3.12-alpine. Leaves nothing running. Run: bash tests/test-deploy.sh
set -u
HERE="$(cd "$(dirname "$0")" && pwd)"
DEPLOY="$HERE/../server/deploy.sh"
HUB="$HOME/deck-deploy-test-hub"
TOKEN=test-token-0123456789abcdef
PASS=0 FAILED=0

check() {  # check <description> <command...>
  local desc="$1"; shift
  if "$@" >/dev/null 2>&1; then echo "PASS  $desc"; PASS=$((PASS + 1))
  else echo "FAIL  $desc"; FAILED=$((FAILED + 1)); fi
}
dc() { (cd "$HUB" && docker compose --profile standalone "$@"); }
cleanup() {
  [ -d "$HUB" ] || return 0
  dc down -v --remove-orphans >/dev/null 2>&1
  # The receiver writes as nobody: clear its files from inside a container
  [ -d "$HUB/store" ] && docker run --rm -v "$HUB/store:/s" python:3.12-alpine sh -c 'rm -rf /s/*' >/dev/null 2>&1
  rm -rf "$HUB"
}
deploy() {  # deploy <log> [args...]
  local log="$1"; shift
  DEPLOY_TEST=1 DEPLOY_INSECURE=1 DEPLOY_CHECK_PORT=8443 DECK_STORE="$HUB/store" \
    bash "$DEPLOY" --hub "$HUB" "$@" >"$log" 2>&1
}
site() { curl -sk --max-time 10 --resolve deck.test:8443:127.0.0.1 "$@"; }
trap cleanup EXIT

cleanup
mkdir -p "$HUB" && cd "$HUB" || exit 1
cat >docker-compose.yml <<'YAML'
services:
  hub:
    image: python:3.12-alpine
    command: ["python", "-m", "http.server", "3000"]
  caddy:
    profiles: ["standalone"]
    image: caddy:2-alpine
    ports:
      - "127.0.0.1:8443:443"
    volumes:
      - ./Caddyfile:/etc/caddy/Caddyfile:ro
      - caddy-data:/data
volumes:
  caddy-data:
YAML
printf 'deck.test {\n\ttls internal\n\tencode zstd gzip\n\treverse_proxy hub:3000\n}\n' >Caddyfile
printf 'PUBLIC_URL=https://deck.test\nSOMETHING=else\n' >.env
dc up -d >"$HUB.up.log" 2>&1 || { cat "$HUB.up.log"; exit 1; }
for _ in $(seq 30); do [ "$(site -o /dev/null -w '%{http_code}' https://deck.test:8443/)" = 200 ] && break; sleep 1; done
check "stand-in hub answers through Caddy" test "$(site -o /dev/null -w '%{http_code}' https://deck.test:8443/)" = 200

echo "== a Caddyfile Caddy refuses is put back"
cp Caddyfile Caddyfile.good
# In place, like everything that writes this file: the container follows the file itself
sed 's/^\tencode zstd gzip$/\tencode zstd gzip\n\tno_such_directive/' Caddyfile.good >Caddyfile.tmp && cat Caddyfile.tmp >Caddyfile
cp Caddyfile Caddyfile.broken
deploy "$HUB.run0.log" --token "$TOKEN"; rc=$?
check "deploy stops (exit $rc)" test "$rc" -ne 0
check "  and says why" grep -q "Caddy refused the new Caddyfile" "$HUB.run0.log"
check "  the Caddyfile is exactly as before" cmp Caddyfile Caddyfile.broken
check "  and the hub still answers" test "$(site -o /dev/null -w '%{http_code}' https://deck.test:8443/)" = 200
cat Caddyfile.good >Caddyfile

echo "== deploy"
check "a short token is refused" bash -c "! DEPLOY_TEST=1 bash '$DEPLOY' --hub '$HUB' --token short"
deploy "$HUB.run1.log" --token "$TOKEN"; rc=$?
check "deploy finishes (exit $rc)" test "$rc" -eq 0
check "  and checks itself" grep -q "Checked: health ok, reports without the token refused, the hub still answers" "$HUB.run1.log"
check "  prints the installer settings" grep -q "REPORT_URL=\"https://deck.test/deck-report\"" "$HUB.run1.log"
check "  but not the reading password" bash -c "! grep -q \"\$(sed -n 's/^DECK_READ_PASSWORD=//p' .env)\" '$HUB.run1.log'"
check "receiver copied" cmp "$HERE/../server/receiver.py" deck-reports/receiver.py
check ".env got the token and a password, kept the rest" bash -c "grep -qx 'DECK_REPORT_TOKEN=$TOKEN' .env && grep -qE '^DECK_READ_PASSWORD=.{20,}$' .env && grep -qx 'SOMETHING=else' .env"
check "Caddyfile has the route once, the hub's proxy untouched" bash -c "[ \"\$(grep -c 'reverse_proxy deck-reports:8080' Caddyfile)\" = 1 ] && grep -q 'reverse_proxy hub:3000' Caddyfile"
check "the file from before is kept" cmp Caddyfile.before-deck-reports Caddyfile.good
check "receiver runs as nobody, read-only" bash -c "[ \"\$(docker inspect -f '{{.Config.User}} {{.HostConfig.ReadonlyRootfs}}' \$(cd '$HUB' && docker compose ps -q deck-reports))\" = '65534:65534 true' ]"
NAME=20261206-120000_setup_ok.txt
code=$(site -o /dev/null -w '%{http_code}' -H "Authorization: Bearer $TOKEN" -H "X-WowUp-Report: $NAME" \
  -H 'X-WowUp-Device: deck-1' --data-binary 'Ergebnis: OK' https://deck.test:8443/deck-report)
check "a report through Caddy is taken ($code)" test "$code" = 201
check "  and lands in the store" bash -c "grep -qx 'Ergebnis: OK' '$HUB/store/deck-1/$NAME'"
caddy_ip=$(docker inspect -f '{{range .NetworkSettings.Networks}}{{.IPAddress}}{{end}}' "$(dc ps -q caddy)")
check "  the receiver logs the sender's address, not Caddy's ($caddy_ip)" bash -c "cd '$HUB' && docker compose logs deck-reports | grep ' 201 ' | grep ' deck-1 ' | grep -qv ' 201 $caddy_ip '"
PW=$(sed -n 's/^DECK_READ_PASSWORD=//p' .env)
check "the list needs the password" test "$(site -o /dev/null -w '%{http_code}' https://deck.test:8443/deck-report/)" = 401
check "  and shows the report with it" bash -c "curl -sk --resolve deck.test:8443:127.0.0.1 -u 'x:$PW' https://deck.test:8443/deck-report/ | grep -q '$NAME'"
check "  and the report reads back" bash -c "curl -sk --resolve deck.test:8443:127.0.0.1 -u 'x:$PW' https://deck.test:8443/deck-report/deck-1/$NAME | grep -qx 'Ergebnis: OK'"
check "the hub still answers everything else" test "$(site -o /dev/null -w '%{http_code}' https://deck.test:8443/some/page)" = 404

echo "== run again"
cp Caddyfile Caddyfile.after1; cp .env .env.after1
deploy "$HUB.run2.log" --token "$TOKEN"; rc=$?
check "second run finishes (exit $rc)" test "$rc" -eq 0
check "  changes nothing" bash -c "cmp Caddyfile Caddyfile.after1 && cmp .env .env.after1"
check "  the report is still there" test -f "$HUB/store/deck-1/$NAME"
deploy "$HUB.run3.log" --token other-token-0123456789; rc=$?
check "a new token is taken (exit $rc)" bash -c "[ $rc -eq 0 ] && grep -qx 'DECK_REPORT_TOKEN=other-token-0123456789' .env && [ \"\$(grep -c '^DECK_REPORT_TOKEN=' .env)\" = 1 ]"
check "  the old token no longer works" test "$(site -o /dev/null -w '%{http_code}' -H "Authorization: Bearer $TOKEN" --data-binary x https://deck.test:8443/deck-report)" = 401
check "  the password stayed" grep -qx "DECK_READ_PASSWORD=$PW" .env
check "a foreign override file is not touched" bash -c "mv docker-compose.override.yml ours.yml && printf 'services: {}\n' >docker-compose.override.yml && ! DEPLOY_TEST=1 DEPLOY_INSECURE=1 DEPLOY_CHECK_PORT=8443 DECK_STORE='$HUB/store' bash '$DEPLOY' --hub '$HUB' --token '$TOKEN' && grep -qx 'services: {}' docker-compose.override.yml; s=\$?; mv ours.yml docker-compose.override.yml; exit \$s"

echo
echo "Passed: $PASS  Failed: $FAILED   (logs: $HUB.*.log until the next run)"
[ "$FAILED" -eq 0 ]
