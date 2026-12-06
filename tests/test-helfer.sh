#!/usr/bin/env bash
# Tests helfer/wowup-helfer.sh (the WoW-Helfer window) with stub kdialog, zenity, xdg-open,
# konsole, qdbus, xclip and start helpers. Nothing opens on screen, nothing touches the network.
# Run in WSL or any Linux:   bash tests/test-helfer.sh
set -u

HERE="$(cd "$(dirname "$0")" && pwd)"
SCRIPT="$HERE/../helfer/wowup-helfer.sh"
T="$(mktemp -d)"
trap 'rm -rf "$T"' EXIT
PASS=0
FAILED=0
TOTAL=0

check() {  # check <description> <command...>
  local desc="$1"; shift
  TOTAL=$((TOTAL + 1))
  if "$@" >/dev/null 2>&1; then
    echo "PASS  $desc"; PASS=$((PASS + 1))
  else
    echo "FAIL  $desc"; FAILED=$((FAILED + 1))
  fi
}

# --- fake Deck ---------------------------------------------------------------------------
export HOME="$T/home"
BIN="$T/bin"
LOGS="$T/logs"
STATE="$HOME/.local/share/wowup-setup"
mkdir -p "$BIN" "$LOGS" "$HOME/Applications" "$STATE/outbox" "$HOME/Desktop"
printf 'EXPORT-DATA {"addons": []}\n' >"$STATE/addon-liste.txt"
echo "Setup-Protokoll Zeile" >"$STATE/setup.log"
: >"$HOME/Applications/WowUp.AppImage"

stub() {  # stub <name> <body...>: a stub that logs its arguments, then runs <body>
  local name="$1"; shift
  { echo '#!/usr/bin/env bash'
    echo "echo \"\$*\" >>\"$LOGS/$name.log\""
    printf '%s\n' "$@"; } >"$BIN/$name"
  chmod +x "$BIN/$name"
}

MENU_STUB='
if printf "%s\n" "$@" | grep -qx -e --menu -e --list; then
  q="'"$LOGS"'/queue"
  [ -s "$q" ] || exit 1
  c="$(head -n 1 "$q")"; sed -i 1d "$q"
  [ "$c" = CANCEL ] && exit 1
  echo "$c"; exit 0
fi
exit 0'
stub kdialog "$MENU_STUB"
stub zenity "$MENU_STUB"
stub xdg-open 'exit 0'
stub konsole 'exit 0'
stub setup-shell 'exit 0'
export SETUP_SHELL="$BIN/setup-shell"
stub qdbus '[ -z "${QDBUS_FAIL:-}" ] || exit 1; printf "%s" "$4" >"'"$LOGS"'/clip-qdbus"; exit 0'
stub xclip 'cat >"'"$LOGS"'/clip-xclip"; exit 0'
for h in wowup-start.sh spoken-start.sh; do
  { echo '#!/usr/bin/env bash'; echo "echo started >>\"$LOGS/$h.log\""; } >"$HOME/Applications/$h"
  chmod +x "$HOME/Applications/$h"
done
# Like the real sender: a delivered report leaves the outbox (here into sent/)
write_sender_stub() {
  cat >"$STATE/send-reports.sh" <<SH
#!/usr/bin/env bash
ls -1 "$STATE/outbox" >>"$LOGS/sender.log"
mkdir -p "$LOGS/sent" && mv -f "$STATE"/outbox/*.txt "$LOGS/sent/" 2>/dev/null
exit 0
SH
  chmod +x "$STATE/send-reports.sh"
}
write_sender_stub

# kdialog is removed for the zenity test by running with a PATH that has no kdialog
SYS_PATH="$PATH"
ZEN="$T/bin-zen"
mkdir -p "$ZEN"
for f in zenity xdg-open konsole qdbus xclip; do cp "$BIN/$f" "$ZEN/$f"; done
SYS_PATH="$(echo "$PATH" | tr ':' '\n' | while read -r d; do [ -x "$d/kdialog" ] || printf '%s:' "$d"; done)"
SYS_PATH="${SYS_PATH%:}"

run() {  # run <choices...>: runs the helper with a scripted queue of menu choices
  : >"$LOGS/queue"
  local c
  for c in "$@"; do echo "$c" >>"$LOGS/queue"; done
  PATH="$BIN:$SYS_PATH" DISPLAY="" WAYLAND_DISPLAY="" timeout 30 bash "$SCRIPT" >"$LOGS/out" 2>&1
  local rc=$?
  sleep 0.3   # detached helpers need a moment
  return $rc
}
reset() { rm -f "$LOGS"/*.log "$LOGS"/clip-* "$LOGS"/out; rm -f "$STATE"/outbox/*; }
logged() { grep -q -- "$2" "$LOGS/$1" 2>/dev/null; }

# --- static --------------------------------------------------------------------------------
check "bash -n helper script" bash -n "$SCRIPT"
check "bash -n this test" bash -n "$0"
check "no tabs in the helper script" bash -c "! grep -q \$'\t' '$SCRIPT'"
check "no CRLF in the helper script" bash -c "! grep -q \$'\r' '$SCRIPT'"
check "no HELFER_EOF line (heredoc delimiter)" bash -c "! grep -qx HELFER_EOF '$SCRIPT'"
check "no sudo in the helper script" bash -c "! grep -qw sudo '$SCRIPT'"

# --- menu: 7 = Schließen ---------------------------------------------------------------------
reset
check "Schließen ends the loop (exit 0, queue used)" run 7
check "menu title WoW-Helfer and all entries shown" bash -c "
  grep -q -- '--title WoW-Helfer' '$LOGS/kdialog.log' &&
  for e in 'Addons in WowUp übernehmen' 'Anleitung mit Bildern öffnen' 'WowUp starten' 'Deutsche Stimmen (Spoken Manager) starten' 'Alles prüfen und reparieren' 'Hilfe anfordern' 'Schließen'; do
    grep -q -- \"\$e\" '$LOGS/kdialog.log' || exit 1
  done; grep -q -- '--geometry' '$LOGS/kdialog.log'"

reset
check "cancelled dialog (non-zero exit) ends the loop" run CANCEL 3
check "nothing after a cancel was run" bash -c "! [ -e '$LOGS/wowup-start.sh.log' ]"

# --- Anleitung -------------------------------------------------------------------------------
reset
run 2 7
check "Anleitung opens the guide URL" logged xdg-open.log "https://atomtomate.github.io/deck/\$"
check "menu comes back after an action" bash -c "[ \"\$(grep -c -- '--menu' '$LOGS/kdialog.log')\" = 2 ]"

# --- WowUp / Spoken --------------------------------------------------------------------------
reset
run 3 7
check "WowUp starten runs the WowUp start helper" logged wowup-start.sh.log started
check "WowUp starten does not run the Spoken helper" bash -c "! [ -e '$LOGS/spoken-start.sh.log' ]"
reset
run 4 7
check "Spoken Manager starten runs the Spoken start helper" logged spoken-start.sh.log started
check "Spoken Manager starten does not run WowUp" bash -c "! [ -e '$LOGS/wowup-start.sh.log' ]"

# --- Addons ------------------------------------------------------------------------------------
reset
run 1 7
check "Addons: list copied through klipper (qdbus)" bash -c "grep -q 'EXPORT-DATA' '$LOGS/clip-qdbus'"
check "Addons: WowUp started" logged wowup-start.sh.log started
check "Addons: picture guide #addons opened" logged xdg-open.log "https://atomtomate.github.io/deck/#addons"
check "Addons: msgbox tells the import steps" logged kdialog.log "Addons importieren/exportieren“ → „Import“ → „Einfügen“ → „Import“ → „Installieren“"

reset
: >"$LOGS/queue"; echo 1 >>"$LOGS/queue"; echo 7 >>"$LOGS/queue"
PATH="$BIN:$SYS_PATH" QDBUS_FAIL=1 DISPLAY=:0 WAYLAND_DISPLAY="" timeout 30 bash "$SCRIPT" >/dev/null 2>&1; sleep 0.3
check "Addons: xclip fallback gets the list when klipper fails" bash -c "grep -q 'EXPORT-DATA' '$LOGS/clip-xclip'"

reset
: >"$LOGS/queue"; echo 1 >>"$LOGS/queue"; echo 7 >>"$LOGS/queue"
PATH="$BIN:$SYS_PATH" QDBUS_FAIL=1 DISPLAY="" WAYLAND_DISPLAY="" timeout 30 bash "$SCRIPT" >/dev/null 2>&1; sleep 0.3
check "Addons: no clipboard -> msgbox names WowUp-Addonliste.txt" logged kdialog.log "WowUp-Addonliste.txt"
check "Addons: no clipboard -> guide still opened" logged xdg-open.log "#addons"
check "Addons: no clipboard -> no import steps claimed" bash -c "! grep -q 'Die Addon-Liste ist kopiert' '$LOGS/kdialog.log'"

# --- Alles prüfen und reparieren ---------------------------------------------------------------
reset
run 5 7
check "Prüfen: setup started without a terminal window" logged setup-shell.log "^-c "
check "Prüfen: with the progress window" logged setup-shell.log "WOWUP_GUI=1 bash /tmp/wowup-setup.sh"
check "Prüfen: command has the release URL" logged setup-shell.log "releases/latest/download/install-wowup.sh"
check "Prüfen: command checks the END marker" logged setup-shell.log "grep -qx '# WOWUP-SETUP-END' /tmp/wowup-setup.sh"
same_as_launcher() {  # the helper runs exactly the command of WowUp-installieren.desktop
  local cmd
  cmd="$(sed -n 's/^Exec=bash -c "\(.*\)"$/\1/p' "$HERE/../WowUp-installieren.desktop")"
  [ -n "$cmd" ] && grep -qxF -- "-c $cmd" "$LOGS/setup-shell.log"
}
check "Prüfen: exactly the command of WowUp-installieren.desktop" same_as_launcher

# --- Hilfe anfordern ---------------------------------------------------------------------------
reset
run 6 7
check "Hilfe: report file named <date>_status_warn.txt in the outbox (when the sender ran)" grep -Eq '^[0-9]{8}-[0-9]{6}_status_warn\.txt$' "$LOGS/sender.log"
# The stub sender "delivers" it into sent/
OUTFILE="$(ls "$LOGS"/sent/*_status_warn.txt 2>/dev/null | tail -n 1)"
check "Hilfe: report file exists with the right name pattern" bash -c "basename '$OUTFILE' | grep -Eq '^[0-9]{8}-[0-9]{6}_status_warn\.txt\$'"
check "Hilfe: header line" bash -c "head -n 1 '$OUTFILE' | grep -qx 'Hilfe angefordert über den WoW-Helfer'"
check "Hilfe: report has facts (date, AppImage, free space)" bash -c "grep -q '^Datum:' '$OUTFILE' && grep -q '^WowUp-AppImage: ja' '$OUTFILE' && grep -q '^Spoken-Manager-AppImage: nein' '$OUTFILE' && grep -q '^Freier Platz' '$OUTFILE'"
check "Hilfe: end of setup.log included" bash -c "grep -q 'Setup-Protokoll Zeile' '$OUTFILE'"
check "Hilfe: no half-written temp file left" bash -c "! ls -A '$STATE/outbox' | grep -q '^\\.'"
check "Hilfe: player told a message was sent" logged kdialog.log "Nachricht von dir bekommen"

reset
rm -f "$STATE/send-reports.sh"
run 6 7
check "Hilfe without sender: no report file" bash -c "! ls '$STATE'/outbox/*.txt"
check "Hilfe without sender: msgbox points to WowUp-Protokoll.txt" logged kdialog.log "WowUp-Protokoll.txt"
cat >"$STATE/send-reports.sh" <<SH
#!/usr/bin/env bash
ls -1 "$STATE/outbox" >>"$LOGS/sender.log"
exit 1
SH
chmod +x "$STATE/send-reports.sh"
reset
run 6 7
check "Hilfe with offline sender: report stays queued and player is told" bash -c "ls '$STATE'/outbox/*_status_warn.txt && grep -q 'sobald das Steam Deck Internet hat' '$LOGS/kdialog.log'"
# The real sender also exits 0 when it skips a run (another send going on, no address)
cat >"$STATE/send-reports.sh" <<SH
#!/usr/bin/env bash
exit 0
SH
reset
run 6 7
check "Hilfe when the sender skipped the run: not claimed as sent" bash -c "grep -q 'sobald das Steam Deck Internet hat' '$LOGS/kdialog.log' && ! grep -q 'Nachricht von dir bekommen' '$LOGS/kdialog.log'"
write_sender_stub

# --- several actions in one session --------------------------------------------------------------
reset
run 2 3 4 7
check "Several actions in one session all run" bash -c "grep -q started '$LOGS/wowup-start.sh.log' && grep -q started '$LOGS/spoken-start.sh.log' && grep -q deck/ '$LOGS/xdg-open.log'"
check "Queue fully used up" bash -c "! [ -s '$LOGS/queue' ]"

# --- zenity fallback ---------------------------------------------------------------------------
reset
: >"$LOGS/queue"; echo 2 >>"$LOGS/queue"; echo 1 >>"$LOGS/queue"; echo 7 >>"$LOGS/queue"
PATH="$ZEN:$SYS_PATH" DISPLAY="" WAYLAND_DISPLAY="" timeout 30 bash "$SCRIPT" >"$LOGS/out" 2>&1; sleep 0.3
check "zenity fallback: kdialog really absent" bash -c "! [ -e '$LOGS/kdialog.log' ]"
check "zenity fallback: list shown with title and entries" bash -c "grep -q -- '--list' '$LOGS/zenity.log' && grep -q -- 'WoW-Helfer' '$LOGS/zenity.log' && grep -q 'Hilfe anfordern' '$LOGS/zenity.log'"
check "zenity fallback: actions run (guide, addons)" bash -c "grep -q 'atomtomate.github.io/deck/\$' '$LOGS/xdg-open.log' && grep -q '#addons' '$LOGS/xdg-open.log'"
check "zenity fallback: msgbox via zenity --info" logged zenity.log "--info"
check "zenity fallback: Schließen ended the loop" bash -c "! [ -s '$LOGS/queue' ]"

reset
: >"$LOGS/queue"; echo CANCEL >>"$LOGS/queue"
PATH="$ZEN:$SYS_PATH" DISPLAY="" WAYLAND_DISPLAY="" timeout 30 bash "$SCRIPT" >/dev/null 2>&1
check "zenity fallback: cancel ends the loop" test $? -eq 0

# --- SteamOS without a browser: the guide is on the phone ----------------------------------------
# (SteamOS's Firefox icon only offers to install Firefox; only installed browser apps count)
printf 'NAME="SteamOS"\nID=steamos\n' >"$T/os-release-steamos"
export FLATPAK_SYSTEM_DIR="$T/no-flatpak"
reset
OS_RELEASE="$T/os-release-steamos" run 2 1 7
check "no browser (SteamOS): Anleitung points to the phone and opens nothing" \
  bash -c "! [ -e '$LOGS/xdg-open.log' ] && grep -q 'am besten auf dem Handy' '$LOGS/kdialog.log' && grep -q '^atomtomate.github.io/deck\$' '$LOGS/kdialog.log'"
check "no browser (SteamOS): Addons names step 5 of the guide on the phone" \
  bash -c "grep -q 'auf dem Handy, Schritt 5' '$LOGS/kdialog.log' && ! grep -q 'im Browser geöffnet' '$LOGS/kdialog.log'"
check "no browser (SteamOS): Addons still copies the list and starts WowUp" \
  bash -c "grep -q 'EXPORT-DATA' '$LOGS/clip-qdbus' && grep -q started '$LOGS/wowup-start.sh.log'"
reset
mkdir -p "$HOME/.local/share/flatpak/app/org.mozilla.firefox"
OS_RELEASE="$T/os-release-steamos" run 2 7
check "SteamOS with Firefox installed: Anleitung opens it" logged xdg-open.log "https://atomtomate.github.io/deck/\$"
rm -rf "$HOME/.local/share/flatpak"
reset
mkdir -p "$T/no-flatpak/app/com.google.Chrome"
OS_RELEASE="$T/os-release-steamos" run 2 7
check "SteamOS with Chrome installed for all users: Anleitung opens it" logged xdg-open.log "https://atomtomate.github.io/deck/\$"
rm -rf "$T/no-flatpak"

# --- env overrides really are used -----------------------------------------------------------------
reset
: >"$LOGS/queue"; echo 2 >>"$LOGS/queue"; echo 7 >>"$LOGS/queue"
PATH="$BIN:$SYS_PATH" GUIDE_URL="https://example.test/x" timeout 30 bash "$SCRIPT" >/dev/null 2>&1; sleep 0.3
check "GUIDE_URL override is used" logged xdg-open.log "https://example.test/x"

echo
if [ "$FAILED" -eq 0 ]; then
  echo "PASS $PASS/$TOTAL"
  exit 0
fi
echo "FAIL: $FAILED of $TOTAL failed (PASS $PASS/$TOTAL)"
exit 1
