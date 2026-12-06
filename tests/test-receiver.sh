#!/usr/bin/env bash
# Tests for server/receiver.py, the server side of the setup's call home.
# Needs python3 and curl; uses ports 8771-8773 on 127.0.0.1. Run: bash tests/test-receiver.sh
set -u
HERE="$(cd "$(dirname "$0")" && pwd)"
RECEIVER="$HERE/../server/receiver.py"
ROOT="$(mktemp -d)"
PASS=0 FAILED=0
PIDS=()
trap 'kill "${PIDS[@]}" 2>/dev/null; rm -rf "$ROOT"' EXIT

check() {  # check <description> <command...>
  local desc="$1"; shift
  if "$@" >/dev/null 2>&1; then echo "PASS  $desc"; PASS=$((PASS + 1))
  else echo "FAIL  $desc"; FAILED=$((FAILED + 1)); fi
}
start() {  # start <port> <folder> VAR=value...
  local port="$1" folder="$2"; shift 2
  env "$@" python3 "$RECEIVER" "$port" "$folder" >"$ROOT/log-$port.txt" 2>&1 & PIDS+=($!)
  for _ in $(seq 50); do curl -s "http://127.0.0.1:$port/health" >/dev/null 2>&1 && return; sleep 0.1; done
  curl -s "http://127.0.0.1:$port/deck-report/health" >/dev/null 2>&1
}
post() {  # post <url> <file> <report name> <device> [extra curl args...]; prints the HTTP code
  local url="$1" file="$2" name="$3" device="$4"; shift 4
  curl -s -o /dev/null -w '%{http_code}' -H 'Content-Type: text/plain; charset=utf-8' \
    -H "X-WowUp-Report: $name" -H "X-WowUp-Device: $device" --data-binary "@$file" "$@" "$url"
}
is() { [ "$1" = "$2" ]; }

head -c 300 /dev/urandom | base64 >"$ROOT/report.txt"
printf 'Ergebnis: OK\nÄrger mit Umlauten: ä ö ü ß\n' >>"$ROOT/report.txt"
head -c 3000 /dev/zero | tr '\0' 'x' >"$ROOT/big.txt"
head -c 6000 /dev/zero | tr '\0' 'y' >"$ROOT/huge.txt"
NAME=20261206-101500_setup_ok.txt
DEV=3f1c0d2e-8a6b-4f0e-9d1a-2b3c4d5e6f70

echo "== A: plain receiver (token t0k, reading with a password)"
A=http://127.0.0.1:8771 IN="$ROOT/a"
start 8771 "$IN" REPORT_TOKEN=t0k READ_PASSWORD=geheim KEEP_BYTES=1000 MAX_BYTES=5000 PER_DEVICE=3 RATE_PER_HOUR=50
check "health answers without a password" bash -c "curl -s $A/health | grep -qx ok"
check "a report without the token is refused (401)" is "$(post $A/ "$ROOT/report.txt" $NAME $DEV)" 401
check "a report with a wrong token is refused (401)" is "$(post $A/ "$ROOT/report.txt" $NAME $DEV -H 'Authorization: Bearer nope')" 401
check "nothing was stored for them" test ! -e "$IN/$DEV"
check "a report with the token is taken (201)" is "$(post $A/ "$ROOT/report.txt" $NAME $DEV -H 'Authorization: Bearer t0k')" 201
check "stored under the device, byte for byte" cmp "$ROOT/report.txt" "$IN/$DEV/$NAME"
check "the same name again is kept beside it, not over it" bash -c "[ \"\$(curl -s -o /dev/null -w '%{http_code}' -H 'X-WowUp-Report: $NAME' -H 'X-WowUp-Device: $DEV' -H 'Authorization: Bearer t0k' --data-binary @'$ROOT/report.txt' $A/)\" = 201 ] && test -f '$IN/$DEV/${NAME%.txt}-2.txt'"
check "odd names and devices are cleaned and stay inside the store (201)" is "$(post $A/ "$ROOT/report.txt" '../../evil.sh' '../x' -H 'Authorization: Bearer t0k')" 201
check "  stored as ___x/<time>_unbekannt_.._.._evil.sh.txt" bash -c "ls '$IN/___x/' | grep -qE '^[0-9]{8}-[0-9]{6}_unbekannt_\.\._\.\._evil\.sh\.txt$'"
check "  and nothing outside the store" bash -c "! ls '$ROOT' | grep -q evil"
check "a report without a name or device still arrives (201)" is "$(curl -s -o /dev/null -w '%{http_code}' -H 'Authorization: Bearer t0k' --data-binary @"$ROOT/report.txt" $A/)" 201
check "  filed under unknown" bash -c "ls '$IN/unknown/' | grep -q '_unbekannt_bericht.txt$'"
check "an oversized report is cut short but taken (201)" is "$(post $A/ "$ROOT/big.txt" 20261206-101600_start_error.txt $DEV -H 'Authorization: Bearer t0k')" 201
check "  keeping the first 1000 bytes and saying it was cut" bash -c "head -c 1000 '$IN/$DEV/20261206-101600_start_error.txt' | cmp - <(head -c 1000 '$ROOT/big.txt') && grep -q 'vom Server gekürzt: 3000 Bytes gesendet, 1000 behalten' '$IN/$DEV/20261206-101600_start_error.txt'"
check "a body far beyond any report is refused (413)" is "$(post $A/ "$ROOT/huge.txt" 20261206-101700_setup_ok.txt $DEV -H 'Authorization: Bearer t0k')" 413
for i in 1 2 3 4; do post $A/ "$ROOT/report.txt" "20261206-10200${i}_status_warn.txt" many -H 'Authorization: Bearer t0k' >/dev/null; sleep 0.05; done
check "only the newest PER_DEVICE (3) reports are kept per device" bash -c "[ \"\$(ls '$IN/many' | wc -l)\" -eq 3 ] && ! test -e '$IN/many/20261206-102001_status_warn.txt'"
check "a POST to another path is refused (404)" is "$(post $A/other "$ROOT/report.txt" $NAME $DEV -H 'Authorization: Bearer t0k')" 404
check "reading without a password asks for one (401 + Basic)" bash -c "curl -s -D - -o /dev/null $A/ | grep -qi '^WWW-Authenticate: Basic'"
check "reading with a wrong password is refused (401)" is "$(curl -s -o /dev/null -w '%{http_code}' -u x:falsch $A/)" 401
check "the list shows the reports, any user name" bash -c "curl -s -u papa:geheim $A/ | grep -q '$NAME' && curl -s -u papa:geheim $A/ | grep -q '06.12.2026 10:15:00'"
check "a report reads back as UTF-8 text" bash -c "curl -s -u x:geheim $A/$DEV/$NAME | grep -q 'Ärger mit Umlauten: ä ö ü ß' && curl -s -D - -o /dev/null -u x:geheim $A/$DEV/$NAME | grep -qi 'text/plain; charset=utf-8'"
check "no way out of the store (../ encoded)" is "$(curl -s -o /dev/null -w '%{http_code}' --path-as-is -u x:geheim "$A/%2e%2e/%2e%2e/etc/passwd")" 404
check "no way out of the store (../ plain)" is "$(curl -s -o /dev/null -w '%{http_code}' --path-as-is -u x:geheim "$A/$DEV/../../../etc/passwd")" 404
check "the log names no report content" bash -c "! grep -q 'Ergebnis' '$ROOT/log-8771.txt' && grep -q '201 127.0.0.1 $DEV $NAME' '$ROOT/log-8771.txt'"

echo "== B: limits (no reading, 2 reports an hour, a tiny store)"
B=http://127.0.0.1:8772 IN="$ROOT/b"
head -c 400 /dev/zero | tr '\0' 'z' >"$ROOT/400.txt"
start 8772 "$IN" REPORT_TOKEN=t0k RATE_PER_HOUR=2 MAX_TOTAL=500
check "reading is off without READ_PASSWORD (404)" is "$(curl -s -o /dev/null -w '%{http_code}' -u x:y $B/)" 404
check "first report fits (201)" is "$(post $B/ "$ROOT/400.txt" $NAME $DEV -H 'Authorization: Bearer t0k')" 201
check "a full store refuses (507)" is "$(post $B/ "$ROOT/400.txt" $NAME $DEV -H 'Authorization: Bearer t0k')" 507
check "the third report within the hour is refused (429)" is "$(post $B/ "$ROOT/400.txt" $NAME $DEV -H 'Authorization: Bearer t0k')" 429
check "the limit counts the address the proxy saw, not the proxy" is "$(post $B/ "$ROOT/400.txt" $NAME $DEV -H 'Authorization: Bearer t0k' -H 'X-Forwarded-For: 203.0.113.9')" 507

echo "== C: behind a proxy path (BASE=/deck-report)"
C=http://127.0.0.1:8773 IN="$ROOT/c"
start 8773 "$IN" REPORT_TOKEN=t0k READ_PASSWORD=geheim BASE=/deck-report
check "health under the prefix" bash -c "curl -s $C/deck-report/health | grep -qx ok"
check "reports go to /deck-report (201)" is "$(post $C/deck-report "$ROOT/report.txt" $NAME $DEV -H 'Authorization: Bearer t0k')" 201
check "and to /deck-report/ (201)" is "$(post $C/deck-report/ "$ROOT/report.txt" 20261206-101501_setup_ok.txt $DEV -H 'Authorization: Bearer t0k')" 201
check "but not to / (404)" is "$(post $C/ "$ROOT/report.txt" $NAME $DEV -H 'Authorization: Bearer t0k')" 404
check "/deck-report redirects to /deck-report/ for reading" bash -c "curl -s -D - -o /dev/null $C/deck-report | grep -qi '^Location: /deck-report/'"
check "the list links work under the prefix" bash -c "href=\$(curl -s -u x:geheim $C/deck-report/ | grep -o 'href=\"[^\"]*$NAME\"' | cut -d'\"' -f2) && curl -s -u x:geheim \"$C/deck-report/\$href\" | grep -q 'Ergebnis: OK'"
check "the self-update's report names are the Deck's own (kept as they are)" \
  bash -c "[ \"\$(curl -s -o /dev/null -w '%{http_code}' -H 'X-WowUp-Report: 20261206-120000_update_ok.txt' -H 'X-WowUp-Device: $DEV' -H 'Authorization: Bearer t0k' --data-binary @'$ROOT/report.txt' $C/deck-report)\" = 201 ] && test -f '$IN/$DEV/20261206-120000_update_ok.txt'"
check "without FILES there are no addon copies" bash -c "[ \"\$(curl -s -o /dev/null -w '%{http_code}' -H 'Authorization: Bearer t0k' -H 'X-WowUp-Device: $DEV' $C/deck-report/files/x.zip)\" != 200 ]"

echo "== D: addon copies (FILES), for known devices only"
D=http://127.0.0.1:8774/deck-report FILESDIR="$ROOT/files"
mkdir -p "$FILESDIR"
printf '# who may download the copies\n%s\n' "$DEV" >"$FILESDIR/devices.txt"
python3 -c 'import sys, zipfile; z = zipfile.ZipFile(sys.argv[1], "w"); z.writestr("X/X.toc", "## Interface: 16001\n"); z.close()' "$FILESDIR/x.zip"
start 8774 "$ROOT/d" REPORT_TOKEN=t0k FILES="$FILESDIR" BASE=/deck-report RATE_PER_HOUR=50
get() { curl -s -o "$ROOT/got.zip" -w '%{http_code}' --path-as-is "$@"; }
check "a known device with the token gets the copy (200)" is "$(get -H 'Authorization: Bearer t0k' -H "X-WowUp-Device: $DEV" $D/files/x.zip)" 200
check "  byte for byte" cmp "$ROOT/got.zip" "$FILESDIR/x.zip"
check "without the token: 401" is "$(get -H "X-WowUp-Device: $DEV" $D/files/x.zip)" 401
check "an unknown device: 403" is "$(get -H 'Authorization: Bearer t0k' -H 'X-WowUp-Device: 0000-other' $D/files/x.zip)" 403
check "no device: 403" is "$(get -H 'Authorization: Bearer t0k' $D/files/x.zip)" 403
check "the comment line is no device: 403" is "$(get -H 'Authorization: Bearer t0k' -H 'X-WowUp-Device: # who may download the copies' $D/files/x.zip)" 403
check "a copy that is not there: 404" is "$(get -H 'Authorization: Bearer t0k' -H "X-WowUp-Device: $DEV" $D/files/nope.zip)" 404
check "devices.txt itself is not handed out (404)" is "$(get -H 'Authorization: Bearer t0k' -H "X-WowUp-Device: $DEV" $D/files/devices.txt)" 404
check "no way out of the folder (404)" is "$(get -H 'Authorization: Bearer t0k' -H "X-WowUp-Device: $DEV" "$D/files/..%2f..%2freport.txt")" 404
printf '%s\n' 1111-new-deck >>"$FILESDIR/devices.txt"
check "a device added to devices.txt can download at once, without a restart" is "$(get -H 'Authorization: Bearer t0k' -H 'X-WowUp-Device: 1111-new-deck' $D/files/x.zip)" 200
check "the log names the refused device" grep -q "403 127.0.0.1 files: x.zip device 0000-other" "$ROOT/log-8774.txt"

echo
echo "Passed: $PASS  Failed: $FAILED"
[ "$FAILED" -eq 0 ]
