#!/usr/bin/env bash
# Tests install-wowup.sh and the launcher against a fake Steam Deck home folder, including
# leftovers of an earlier attempt to install WowUp.
# Run in WSL or any Linux:   bash tests/run-tests.sh
# Downloads the real WowUp AppImage (about 130 MB) on the first run and caches it.
set -u

HERE="$(cd "$(dirname "$0")" && pwd)"
SETUP_DIR="$(cd "$HERE/.." && pwd)"
REAL_SCRIPT="$SETUP_DIR/install-wowup.sh"
# The tests run a copy with REPORT_URL emptied, so they never call home to the real server
# (test 8b points the copy at a local receiver instead).
SCRIPT="$(mktemp -d)/install-wowup.sh"
# The copy also takes the addons and its own new releases from a local stand-in for GitHub,
# WowInterface and the server (tests/fake-addon-sources.py on port 8768), so the tests never
# depend on those sites. A test can still set any of these itself.
SOURCES_URL=http://127.0.0.1:8768
TEST_SOURCES="export WOWUP_GITHUB_API=\"\${WOWUP_GITHUB_API:-$SOURCES_URL/gh}\" WOWUP_WOWI_API=\"\${WOWUP_WOWI_API:-$SOURCES_URL/wowi}\"
export WOWUP_ADDON_MIRROR=\"\${WOWUP_ADDON_MIRROR-$SOURCES_URL/mirror}\" WOWUP_RETRY_SLEEP=\"\${WOWUP_RETRY_SLEEP:-0}\"
export WOWUP_SETUP_URL=\"\${WOWUP_SETUP_URL:-$SOURCES_URL/release/install-wowup.sh}\""
sed 's|^REPORT_URL="[^"$]*"|REPORT_URL=""|' "$REAL_SCRIPT" |
  awk -v inj="$TEST_SOURCES" '{ print } /^set -uo pipefail$/ { print inj }' >"$SCRIPT"
LAUNCHER="$SETUP_DIR/WowUp-installieren.desktop"
ROOT="${TEST_ROOT:-/tmp/wowup-test}"
FAKE_HOME="$ROOT/home"
SD="$ROOT/sdcard"
CACHE="${TEST_CACHE:-$HOME/.cache/wowup-test}"   # keeps the AppImage between test runs
STATE="$FAKE_HOME/.local/share/wowup-setup"
PREFS="$FAKE_HOME/.config/WowUp/preferences.json"
REPORT="$FAKE_HOME/Desktop/WowUp-Protokoll.txt"
APPS="$FAKE_HOME/.local/share/applications"
STEAM="$FAKE_HOME/.local/share/Steam"
FOREVER_EXE="$STEAM/steamapps/compatdata/3141592653/pfx/drive_c/Program Files (x86)/World of Warcraft/_forever_/Wow.exe"
export FOREVER_EXE
ADDONS="${FOREVER_EXE%/Wow.exe}/Interface/AddOns"
OLD_FOREVER="$STEAM/steamapps/compatdata/2718281828/pfx/drive_c/Program Files (x86)/World of Warcraft/_forever_"
SPOKEN_CFG="$FAKE_HOME/.config/Spoken Manager"
AUTOSTART="$FAKE_HOME/.config/autostart"
PACKS="SpokenQuestsAudioShared_deDE SpokenQuestsAudioAlliance_deDE SpokenQuestsAudioHorde_deDE SpokenQuestsAudioGossip_deDE SpokenPlacesAudio_deDE SpokenReadablesAudio_deDE SpokenBossesAudio_deDE"
PASS=0
FAILED=0

check() {  # check <description> <command...>
  local desc="$1"; shift
  if "$@" >/dev/null 2>&1; then
    echo "PASS  $desc"; PASS=$((PASS + 1))
  else
    echo "FAIL  $desc"; FAILED=$((FAILED + 1))
  fi
}

json_check() {  # json_check <file> <python expression using d (the file's JSON)>
  python3 - "$1" "$2" <<'PY'
import json, sys
d = json.load(open(sys.argv[1], encoding="utf-8"))
sys.exit(0 if eval(sys.argv[2]) else 1)
PY
}

packs_in() {  # packs_in <AddOns folder>: every German pack folder is there
  local p
  for p in $PACKS; do [ -d "$1/$p" ] || return 1; done
}

prefs_check() {  # prefs_check <python expression using p (preferences), inst (installations), real(), FOREVER>
  python3 - "$PREFS" "$1" <<'PY'
import json, os, sys
p = json.load(open(sys.argv[1], encoding="utf-8"))
inst = p.get("wow_installations", [])
real = os.path.realpath
FOREVER = real(os.environ["FOREVER_EXE"])
sys.exit(0 if eval(sys.argv[2]) else 1)
PY
}

run_setup() {  # run_setup <script> <logfile>; clean environment like a fresh Konsole
  env -i HOME="$FAKE_HOME" PATH="/usr/local/bin:/usr/bin:/bin" LANG=C.UTF-8 \
    WOWUP_SEARCH_ROOTS="$FAKE_HOME:$SD" WOWUP_NO_START=1 WOWUP_NO_POPUPS=1 \
    bash "$1" >"$2" 2>&1
}

make_fake_deck() {
  rm -rf "$ROOT"
  mkdir -p "$FAKE_HOME" "$SD"
  local pfx="$STEAM/steamapps/compatdata/3141592653/pfx"
  local wow="$pfx/drive_c/Program Files (x86)/World of Warcraft"
  mkdir -p "$wow/_forever_/Interface/AddOns/Questie" "$wow/_forever_/WTF" "$wow/_retail_" "$wow/_ptr_" "$wow/Data"
  touch "$wow/_forever_/Wow.exe" "$wow/_forever_/WTF/Config.wtf" "$wow/_retail_/Wow.exe" \
        "$wow/_ptr_/WowT.exe" "$wow/World of Warcraft Launcher.exe"
  touch "$wow/_forever_/Interface/AddOns/Wow.exe"          # decoy inside an addon folder
  mkdir -p "$pfx/dosdevices" && ln -s / "$pfx/dosdevices/z:" # like a real Proton prefix
  mkdir -p "$pfx/drive_c/windows/system32"
  mkdir -p "$FAKE_HOME/.steam" && ln -s "$STEAM" "$FAKE_HOME/.steam/steam"   # as on a real Deck
  # An abandoned, older WoW: Forever from an earlier attempt in another prefix
  local old="$STEAM/steamapps/compatdata/2718281828/pfx/drive_c/Program Files (x86)/World of Warcraft/_forever_"
  mkdir -p "$old/WTF" && touch "$old/Wow.exe" "$old/WTF/Config.wtf"
  touch -d '2026-11-05 12:00' "$old/Wow.exe" "$old/WTF/Config.wtf" "$old/WTF" "$old"
  # WoW Classic Era on the "SD card"
  local sdwow="$SD/steamapps/compatdata/42/pfx/drive_c/Program Files (x86)/World of Warcraft"
  mkdir -p "$sdwow/_classic_era_" && touch "$sdwow/_classic_era_/WowClassic.exe"

  # Leftovers of an earlier attempt to install WowUp:
  # - its settings: a stale entry, WoW: Forever added through ~/.steam/steam and saved as
  #   Retail (clientType 0), and Wago switched off in the first-start dialog
  mkdir -p "$FAKE_HOME/.config/WowUp"
  cat >"$PREFS" <<EOF
{"selected_language": "en", "some_other_setting": "keep me", "collapse_to_tray": "true",
 "addon_providers": [{"providerName": "wago", "enabled": false, "canEdit": true}],
 "wow_installations": [
  {"id": "old", "clientType": 0, "location": "/nowhere/_retail_/Wow.exe", "label": "{defaultName}",
   "displayName": "World of Warcraft", "selected": true, "defaultAddonChannelType": 0, "defaultAutoUpdate": false},
  {"id": "earlier", "clientType": 0,
   "location": "$FAKE_HOME/.steam/steam/steamapps/compatdata/3141592653/pfx/drive_c/Program Files (x86)/World of Warcraft/_forever_/Wow.exe",
   "label": "{defaultName}", "displayName": "World of Warcraft", "selected": false,
   "defaultAddonChannelType": 0, "defaultAutoUpdate": false}]}
EOF
  # - downloaded AppImages, one renamed and added to the menu (as Gear Lever does), one on the desktop
  mkdir -p "$FAKE_HOME/Downloads" "$FAKE_HOME/AppImages" "$APPS" "$FAKE_HOME/Desktop"
  echo fake >"$FAKE_HOME/Downloads/WowUp-2.25.5.AppImage"
  echo fake >"$FAKE_HOME/AppImages/wowup.appimage"
  printf '[Desktop Entry]\nType=Application\nName=WowUp\nExec=%s\n' "$FAKE_HOME/AppImages/wowup.appimage" \
    >"$APPS/gearlever_wowup_ab12cd.desktop"
  printf '[Desktop Entry]\nType=Application\nName=WowUp alt\nExec="%s" %%U\n' "$FAKE_HOME/Downloads/WowUp-2.25.5.AppImage" \
    >"$FAKE_HOME/Desktop/WowUp-alt.desktop"
  # - shortcuts that must stay: an unrelated app and the setup launcher itself
  printf '[Desktop Entry]\nType=Application\nName=Firefox\nExec=firefox %%u\n' >"$APPS/firefox.desktop"
  cp "$LAUNCHER" "$FAKE_HOME/Desktop/"
  # - a Spoken Manager installed by hand earlier: menu entry, its own login entry, its settings
  echo fake >"$FAKE_HOME/AppImages/Spoken-Manager-0.2.7-linux.AppImage"
  printf '[Desktop Entry]\nType=Application\nName=Spoken Manager\nExec=%s\n' "$FAKE_HOME/AppImages/Spoken-Manager-0.2.7-linux.AppImage" \
    >"$APPS/gearlever_spoken_manager.desktop"
  mkdir -p "$AUTOSTART" "$SPOKEN_CFG"
  printf '[Desktop Entry]\nType=Application\nName=Spoken Manager\nExec="%s" --hidden\n' "$FAKE_HOME/AppImages/Spoken-Manager-0.2.7-linux.AppImage" \
    >"$AUTOSTART/spoken-manager.desktop"
  echo '{"uiLanguage": "enUS", "keepDownloads": true, "startAtLogin": true}' >"$SPOKEN_CFG/settings.json"

  # Reuse cached AppImages so repeated test runs skip the big downloads
  mkdir -p "$FAKE_HOME/Applications"
  [ -f "$CACHE/WowUp.AppImage" ] && cp "$CACHE/WowUp.AppImage" "$FAKE_HOME/Applications/"
  [ -f "$CACHE/Spoken-Manager.AppImage" ] && cp "$CACHE/Spoken-Manager.AppImage" "$FAKE_HOME/Applications/"
}

run_setup_env() {  # run_setup_env <script> <logfile> VAR=value...: run_setup with more settings
  local script="$1" log="$2"; shift 2
  env -i HOME="$FAKE_HOME" PATH="/usr/local/bin:/usr/bin:/bin" LANG=C.UTF-8 \
    WOWUP_SEARCH_ROOTS="$FAKE_HOME:$SD" WOWUP_NO_START=1 WOWUP_NO_POPUPS=1 "$@" bash "$script" >"$log" 2>&1
}

# The stand-in for GitHub, WowInterface and the server (see TEST_SOURCES above), beside $ROOT
# (which the fake Deck replaces). Started on its own (setsid), so a bare "wait" does not wait
# for it; its log tells which files were downloaded.
SOURCES="$ROOT-sources" SOURCES_LOG="$ROOT-sources.log"
make_sources() {  # make_sources [Questie version]
  rm -rf "$SOURCES" && python3 "$HERE/fake-addon-sources.py" "$SOURCES" "$SOURCES_URL" "$@" && mkdir -p "$SOURCES/release"
}
make_sources
[ -f "$ROOT-sources.pid" ] && kill "$(cat "$ROOT-sources.pid")" 2>/dev/null
: >"$SOURCES_LOG"
setsid -f bash -c 'echo $$ >"$1.pid"; exec python3 -m http.server 8768 --bind 127.0.0.1 --directory "$1" >>"$1.log" 2>&1' _ "$SOURCES"
trap 'kill "$(cat "$ROOT-sources.pid" 2>/dev/null)" 2>/dev/null' EXIT
for _ in $(seq 50); do curl -s -o /dev/null "$SOURCES_URL/" && break; sleep 0.1; done
# Stand-ins for an open WowUp and Spoken Manager (the setup recognizes them by their names)
FAKEBIN="$ROOT-bin"
mkdir -p "$FAKEBIN" && cp "$(command -v sleep)" "$FAKEBIN/wowup" && cp "$(command -v sleep)" "$FAKEBIN/spoken-manager"
open_app() { setsid -f "$FAKEBIN/$1" 900 >/dev/null 2>&1 </dev/null; sleep 0.5; }
is_open() { pgrep -f "$FAKEBIN/$1" >/dev/null; }
close_apps() { pkill -f "$FAKEBIN/" 2>/dev/null; sleep 0.5; }
set_pref() {  # set_pref <key> <JSON value>: changes one WowUp setting
  python3 - "$PREFS" "$1" "$2" <<'PY'
import json, sys
p = json.load(open(sys.argv[1], encoding="utf-8"))
p[sys.argv[2]] = json.loads(sys.argv[3])
json.dump(p, open(sys.argv[1], "w", encoding="utf-8"))
PY
}
ADDON_FOLDERS="Questie QuestieDB Pawn Baganator Syndicator TomTom GTFO DialogueUI WhatsTraining Dejunk MinimapButtonButton"
addons_in() {  # addons_in <AddOns folder>: every addon of ADDONS_JSON is there, with its .toc
  local f
  for f in $ADDON_FOLDERS; do [ -f "$1/$f/$f.toc" ] || return 1; done
}

echo "== Test 1: first run on a fake Steam Deck with leftovers of an earlier attempt"
make_fake_deck
run_setup "$SCRIPT" "$ROOT/run1.log"; rc=$?
check "setup finishes without error (exit $rc)" test "$rc" -eq 0
check "AppImage is installed and executable" test -x "$FAKE_HOME/Applications/WowUp.AppImage"
check "AppImage is larger than 50 MB" test "$(stat -c %s "$FAKE_HOME/Applications/WowUp.AppImage" 2>/dev/null || echo 0)" -gt 50000000
check "start helper is executable" test -x "$FAKE_HOME/Applications/wowup-start.sh"
check "app menu entry exists" test -x "$APPS/wowup.desktop"
check "desktop shortcut exists" test -x "$FAKE_HOME/Desktop/WowUp.desktop"
check "WowUp icon extracted and used" grep -q "^Icon=$STATE/wowup.png$" "$APPS/wowup.desktop"
check "WoW-Helfer installed and executable" test -x "$FAKE_HOME/Applications/wowup-helfer.sh"
check "installed WoW-Helfer is helfer/wowup-helfer.sh (embedded copy up to date)" \
  cmp -s "$FAKE_HOME/Applications/wowup-helfer.sh" "$SETUP_DIR/helfer/wowup-helfer.sh"
check "WoW-Helfer in the app menu" grep -qx "Exec=\"$FAKE_HOME/Applications/wowup-helfer.sh\"" "$APPS/wowup-helfer.desktop"
check "WoW-Helfer on the desktop" test -x "$FAKE_HOME/Desktop/WoW-Helfer.desktop"
check "both WoW: Forever copies, Retail and Classic Era (SD card) in WowUp" prefs_check 'sorted(i["clientType"] for i in inst) == [0, 6, 10, 10]'
check "earlier entry for the same game kept, not added twice" prefs_check 'sum(real(i["location"]) == FOREVER for i in inst) == 1 and any(i["id"] == "earlier" for i in inst)'
check "earlier entry corrected from Retail to WoW: Forever" prefs_check '[i["clientType"] for i in inst if i["id"] == "earlier"] == [10]'
check "the recently played WoW: Forever is selected, not the abandoned one" prefs_check '[i["id"] for i in inst if i["selected"]] == ["earlier"]'
check "PTR client and addon-folder decoy left out" prefs_check 'not any("_ptr_" in i["location"] or "AddOns" in i["location"] for i in inst)'
check "stale entry from earlier attempt removed" prefs_check 'not any(i["id"] == "old" for i in inst)'
check "automatic addon updates on for new entries and the selected one" prefs_check 'all(i["defaultAutoUpdate"] for i in inst if i["id"] != "earlier" or i["selected"])'
check "Wago switched back on" prefs_check 'p["addon_providers"][0]["enabled"] is True'
check "WowUp language set to German" prefs_check 'p["selected_language"] == "de"'
check "WowUp window opens maximized" prefs_check 'p["main-window-is-maximized"] is True'
check "closing WowUp quits it (no tray)" prefs_check 'p["collapse_to_tray"] == "false"'
check "other WowUp settings kept" prefs_check 'p["some_other_setting"] == "keep me"'
check "backup of old settings made" bash -c "ls '$FAKE_HOME/.config/WowUp/' | grep -q 'preferences.json.backup-'"
check "old menu entry moved aside" test -f "$STATE/alte-verknuepfungen/gearlever_wowup_ab12cd.desktop" -a ! -e "$APPS/gearlever_wowup_ab12cd.desktop"
check "old desktop shortcut moved aside" test -f "$STATE/alte-verknuepfungen/WowUp-alt.desktop" -a ! -e "$FAKE_HOME/Desktop/WowUp-alt.desktop"
check "unrelated shortcut untouched" test -f "$APPS/firefox.desktop"
check "setup launcher on the desktop untouched" test -f "$FAKE_HOME/Desktop/WowUp-installieren.desktop"
check "old downloads left alone" test -f "$FAKE_HOME/Downloads/WowUp-2.25.5.AppImage"
check "report on the desktop says OK" grep -q "^Ergebnis: OK$" "$REPORT"
check "report has the full log" grep -q "Schritt 4 von 6" "$REPORT"
check "report has the details section" grep -q "Details für die Fehlersuche" "$REPORT"
check "report lists the selected game's AddOns folder" grep -q "AddOns (19): Baganator, Dejunk, DialogueUI, GTFO, MinimapButtonButton, Pawn, Questie, QuestieDB, SpokenBossesAudio_deDE, " "$REPORT"
check "report lists earlier WowUp files" grep -q "Downloads/WowUp-2.25.5.AppImage" "$REPORT"
check "report shows the moved shortcuts" grep -q "Alte Verknüpfung beiseitegelegt: gearlever_wowup_ab12cd.desktop" "$REPORT"
check "no leftover temporary files" bash -c "! ls -d '$STATE'/tmp.* '$STATE'/icon.* '$STATE'/protokoll.tmp 2>/dev/null"
# The addons (from tests/fake-addon-sources.py, which covers each kind of source)
check "all 10 addons installed, in both WoW: Forever" bash -c "$(declare -f addons_in); addons_in '$ADDONS' && addons_in '$OLD_FOREVER/Interface/AddOns'"
check "a source that fails its checks falls back to the next (Dejunk: WowInterface, GTFO: the copy)"   bash -c "grep -q 'Addon installiert: Dejunk (WowInterface' '$ROOT/run1.log' && grep -q 'Addon installiert: GTFO (Kopie' '$ROOT/run1.log'"
check "closing message says they are installed, no import steps"   bash -c "grep -q 'Die Addons sind installiert' '$ROOT/run1.log' && ! grep -q 'Addons importieren/exportieren' '$ROOT/run1.log'"
check "self-update installed, started at login" grep -qx "Exec=\"$STATE/self-update.sh\" --login" "$AUTOSTART/wowup-setup-update.desktop"
# German voices
check "Spoken Manager AppImage installed, executable, larger than 50 MB" bash -c "[ -x '$FAKE_HOME/Applications/Spoken-Manager.AppImage' ] && [ \$(stat -c %s '$FAKE_HOME/Applications/Spoken-Manager.AppImage') -gt 50000000 ]"
check "Spoken start helper is executable" test -x "$FAKE_HOME/Applications/spoken-start.sh"
check "Spoken Manager in the menu and on the desktop" test -x "$APPS/spoken-manager.desktop" -a -x "$FAKE_HOME/Desktop/Spoken-Manager.desktop"
check "Spoken Manager icon extracted and used" grep -q "^Icon=$STATE/spoken-manager.png$" "$APPS/spoken-manager.desktop"
check "Spoken Manager starts hidden at login through the start helper" grep -q "^Exec=\"$FAKE_HOME/Applications/spoken-start.sh\" --hidden$" "$AUTOSTART/wowup-setup-spoken-manager.desktop"
check "the Manager's own old login entry moved aside" test -f "$STATE/alte-verknuepfungen/autostart-spoken-manager.desktop" -a ! -e "$AUTOSTART/spoken-manager.desktop"
check "old Spoken Manager menu entry moved aside" test -f "$STATE/alte-verknuepfungen/gearlever_spoken_manager.desktop"
check "Manager set to German, German voices, automatic updates" json_check "$SPOKEN_CFG/settings.json" 'd["uiLanguage"] == "deDE" and d["voiceLanguage"] == "deDE" and d["autoUpdateContent"] is True and d["autoUpdateManager"] is True and d["minimizeToTray"] is True'
check "Manager's own login entry off, sharing question skipped" json_check "$SPOKEN_CFG/settings.json" 'd["startAtLogin"] is False and d["sharing"] == "off"'
check "other Manager settings kept" json_check "$SPOKEN_CFG/settings.json" 'd["keepDownloads"] is True'
check "all 7 German pack folders in the selected WoW: Forever" packs_in "$ADDONS"
check "none in the abandoned WoW: Forever" test ! -e "$OLD_FOREVER/Interface/AddOns/SpokenBossesAudio_deDE"
check "game in the home folder not added to the Manager's list (it finds it itself)" test ! -e "$SPOKEN_CFG/state.json"
check "status reports pending until the voices have arrived" test -f "$STATE/spoken-pending"
check "report has the voices' status" bash -c "grep -q 'Spoken Manager und deutsche Stimmen' '$REPORT' && grep -q 'SpokenBossesAudio_deDE: 0 Dateien' '$REPORT'"
check "final message mentions the German voices" grep -q "Die deutschen Stimmen laden jetzt von selbst" "$ROOT/run1.log"
mkdir -p "$CACHE" && cp -f "$FAKE_HOME/Applications/WowUp.AppImage" "$FAKE_HOME/Applications/Spoken-Manager.AppImage" "$CACHE/" 2>/dev/null

echo "== Test 2: running it again changes nothing (WowUp and the Spoken Manager are open)"
open_app wowup
run_setup "$SCRIPT" "$ROOT/run2.log"; rc=$?
check "second run finishes without error (exit $rc)" test "$rc" -eq 0
check "second run skips the download" grep -q "WowUp ist schon auf dem neuesten Stand" "$ROOT/run2.log"
check "second run skips the Spoken Manager download" grep -q "Spoken Manager ist schon auf dem neuesten Stand" "$ROOT/run2.log"
check "no duplicate installations" prefs_check 'len(inst) == 4 and len({i["id"] for i in inst}) == 4'
check "own shortcuts are not moved aside" test -x "$APPS/wowup.desktop" -a -x "$FAKE_HOME/Desktop/WowUp.desktop" -a -x "$APPS/spoken-manager.desktop" -a -x "$FAKE_HOME/Desktop/Spoken-Manager.desktop"
check "report still says OK" grep -q "^Ergebnis: OK$" "$REPORT"
check "WowUp's settings already right: the open WowUp is not closed"   bash -c "grep -q 'WowUp ist schon richtig eingerichtet' '$ROOT/run2.log' && pgrep -f '$FAKEBIN/[w]owup'"
check "addons already newest: not downloaded again" test "$(grep -c '"GET /dl/Questie/Questie/Questie-v10.0.0.zip' "$SOURCES_LOG")" -eq 1
close_apps

echo "== Test 2a: the closing message's button for the picture guide"
STUBS="$ROOT/stubs"; mkdir -p "$STUBS"
cat >"$STUBS/kdialog" <<'EOF'
#!/bin/bash
printf '%s\n' "$*" >>"$STUB_LOG/kdialog.log"
exit "${KDIALOG_ANSWER:-0}"
EOF
cat >"$STUBS/xdg-open" <<'EOF'
#!/bin/bash
printf '%s\n' "$*" >>"$STUB_LOG/xdg-open.log"
EOF
chmod +x "$STUBS/kdialog" "$STUBS/xdg-open"
run_with_popups() {  # run_with_popups <logfile> <kdialog exit code: 0 = guide button, 1 = OK> [VAR=value...]
  local log="$1" answer="$2"; shift 2
  rm -f "$ROOT/kdialog.log" "$ROOT/xdg-open.log"
  env -i HOME="$FAKE_HOME" PATH="$STUBS:/usr/local/bin:/usr/bin:/bin" LANG=C.UTF-8 DISPLAY=:99 \
    STUB_LOG="$ROOT" KDIALOG_ANSWER="$answer" WOWUP_FLATPAK_SYSTEM_DIR="$ROOT/no-flatpak" \
    WOWUP_SEARCH_ROOTS="$FAKE_HOME:$SD" WOWUP_NO_START=1 WOWUP_NO_POPUPS=0 \
    "$@" bash "$SCRIPT" >"$log" 2>&1
  sleep 1   # the browser is started in the background
}
run_with_popups "$ROOT/run2a.log" 0; rc=$?
check "setup finishes without error (exit $rc)" test "$rc" -eq 0
check "closing message has the button 'Anleitung mit Bildern' and OK" \
  grep -q -- "--yes-label Anleitung mit Bildern --no-label OK --yesno WowUp ist installiert" "$ROOT/kdialog.log"
check "closing message is short (under 700 characters)" test "$(wc -m <"$ROOT/kdialog.log")" -lt 700
check "the button opens the guide at the WowUp step" grep -qx "https://atomtomate.github.io/deck/#wowup" "$ROOT/xdg-open.log"
run_with_popups "$ROOT/run2a2.log" 1
check "OK opens nothing" test ! -e "$ROOT/xdg-open.log"
# SteamOS's Firefox icon only offers to install Firefox: without an installed browser there is
# no guide button, the message points to the guide on the phone
printf 'NAME="SteamOS"\nID=steamos\n' >"$ROOT/os-release-steamos"
run_with_popups "$ROOT/run2a3.log" 0 WOWUP_OS_RELEASE="$ROOT/os-release-steamos"
check "SteamOS without a browser: a plain closing message, no guide button" \
  bash -c "grep -q -- '--msgbox WowUp ist installiert' '$ROOT/kdialog.log' && ! grep -q -- '--yes-label' '$ROOT/kdialog.log'"
check "  it points to the guide on the phone" grep -q "Bilder dazu: in der Anleitung auf dem Handy, ab Schritt 4\.$" "$ROOT/kdialog.log"
check "  and opens no browser" test ! -e "$ROOT/xdg-open.log"
mkdir -p "$FAKE_HOME/.local/share/flatpak/app/org.mozilla.firefox"
run_with_popups "$ROOT/run2a4.log" 0 WOWUP_OS_RELEASE="$ROOT/os-release-steamos"
check "SteamOS with Firefox installed: the guide button opens it" grep -qx "https://atomtomate.github.io/deck/#wowup" "$ROOT/xdg-open.log"
rm -rf "$FAKE_HOME/.local/share/flatpak"

echo "== Test 2b: WoW: Forever on the SD card (newest played)"
SDFOREVER="$SD/steamapps/compatdata/43/pfx/drive_c/Program Files (x86)/World of Warcraft/_forever_"
mkdir -p "$SDFOREVER/WTF" && touch "$SDFOREVER/Wow.exe" "$SDFOREVER/WTF/Config.wtf"
run_setup "$SCRIPT" "$ROOT/run2b.log"; rc=$?
check "setup finishes (exit $rc)" test "$rc" -eq 0
check "packs go to the SD card's WoW: Forever" packs_in "$SDFOREVER/Interface/AddOns"
check "the SD card game is added to the Manager's list" json_check "$SPOKEN_CFG/state.json" "d['manualGames'] == ['$SDFOREVER'] and d['version'] == 1"
run_setup "$SCRIPT" "$ROOT/run2c.log"
check "and only once" json_check "$SPOKEN_CFG/state.json" "len(d['manualGames']) == 1"
rm -rf "$SD/steamapps/compatdata/43" "$SPOKEN_CFG/state.json"
run_setup "$SCRIPT" "$ROOT/run2d.log"   # back to the home folder's WoW: Forever

echo "== Test 3: recognizing a running WowUp, also copies from earlier attempts"
pattern="$(sed -n "s/^wowup_running_pattern='\(.*\)'$/\1/p" "$SCRIPT")"
check "pattern found in the script" test -n "$pattern"
for cmd in "/home/deck/Applications/WowUp.AppImage" "/home/deck/Downloads/WowUp-2.25.5(1).AppImage" \
           "/home/deck/AppImages/wowup.appimage" "/tmp/.mount_wowup.Ab12Cd/wowup --type=renderer" \
           "/tmp/.mount_WowUp-x1y2z3/wowup" "/tmp/appimage_extracted_abc/wowup --no-sandbox" \
           "bash /home/deck/Applications/wowup-start.sh"; do
  check "matches: $cmd" bash -c 'printf "%s\n" "$1" | grep -qE "$2"' _ "$cmd" "$pattern"
done
for cmd in "bash /tmp/wowup-setup.sh" "tee -a /home/deck/.local/share/wowup-setup/setup.log" \
           "bash -c rm -f /tmp/wowup-setup.sh; if curl -o /tmp/wowup-setup.sh 'https://github.com/x/wowup/releases/download/v1/install-wowup.sh'" \
           "python3 /home/deck/.local/share/wowup-setup/helper.py configure"; do
  check "does not match: ${cmd:0:60}" bash -c '! printf "%s\n" "$1" | grep -qE "$2"' _ "$cmd" "$pattern"
done

echo "== Test 4: addon list for WowUp's Import (the fallback while an addon is missing)"
with_list() {  # with_list <script to write> <new content of ADDON_IMPORT_JSON>
  python3 - "$SCRIPT" "$1" "$2" <<'PY'
import re, sys
src = open(sys.argv[1], encoding="utf-8").read()
new, n = re.subn(r"(ADDON_IMPORT_JSON=\$\(cat <<'JSON'\n).*?(\nJSON\n)",
                 lambda m: m.group(1) + sys.argv[3] + m.group(2), src, count=1, flags=re.S)
assert n == 1, "addon list not found in the script"
open(sys.argv[2], "w", encoding="utf-8").write(new)
PY
}
rm -f "$FAKE_HOME/Desktop/WowUp-Addonliste.txt"
rm -rf "$ADDONS/MinimapButtonButton"   # only on the server, and without the server's copies:
run_setup_env "$SCRIPT" "$ROOT/run4.log" WOWUP_ADDON_MIRROR=; rc=$?
check "setup with an addon missing finishes (exit $rc)" test "$rc" -eq 0
check "a missing addon is a Hinweis, by name" grep -q "Diese Addons fehlen noch .*: MinimapButtonButton (Code: ADDONS-MISSING)" "$ROOT/run4.log"
check "addon list saved compactly, for WoW: Forever" grep -q '^{"client_type":"Forever","addons":\[{"name":"Questie","provider_name":"Wago","id":"qv634BKb"}' "$STATE/addon-liste.txt"
check "every entry has a provider WowUp knows and an ID; Spoken left out" json_check "$STATE/addon-liste.txt" \
  'len(d["addons"]) >= 1 and all(a["provider_name"] in ("Wago", "GitHub") and a["id"] and a["name"] for a in d["addons"]) and all("/" in a["id"] for a in d["addons"] if a["provider_name"] == "GitHub") and not any("spoken" in a["name"].lower() for a in d["addons"])'
check "addon list also on the desktop" test -f "$FAKE_HOME/Desktop/WowUp-Addonliste.txt"
check "import steps are shown" grep -q "Addons importieren/exportieren" "$ROOT/run4.log"
with_list "$ROOT/install-no-addons.sh" '{"client_type": "Forever", "addons": []}'
rm -f "$FAKE_HOME/Desktop/WowUp-Addonliste.txt"
run_setup "$ROOT/install-no-addons.sh" "$ROOT/run4a.log"; rc=$?
check "an empty list skips the addon step (exit $rc)" bash -c "[ $rc -eq 0 ] && ! grep -q 'Addons importieren/exportieren' '$ROOT/run4a.log' && [ ! -e '$FAKE_HOME/Desktop/WowUp-Addonliste.txt' ]"
with_list "$ROOT/install-broken-list.sh" '{"client_type": "Forever", "addons": [{"name": "Broken",}]}'
run_setup "$ROOT/install-broken-list.sh" "$ROOT/run4b.log"; rc=$?
check "a broken addon list stops the setup (exit $rc)" test "$rc" -eq 1
check "with its own error code" grep -q "Fehlercode: ADDON-LIST" "$ROOT/run4b.log"

echo "== Test 4a: the addons on later runs"
sed -i 's/^## Version: 4.0$/## Version: 4.1-wowup/' "$ADDONS/TomTom/TomTom.toc"   # WowUp updated it
make_sources 10.1.0                                                               # a new Questie release
run_setup "$SCRIPT" "$ROOT/run4i.log"
check "an addon WowUp updated is left alone" grep -qx '## Version: 4.1-wowup' "$ADDONS/TomTom/TomTom.toc"
check "an author's new release is installed" grep -qx '## Version: 10.1.0' "$ADDONS/Questie/Questie.toc"

echo "== Test 4b: bundled addons (zips WowUp cannot install)"
mkdir -p "$ROOT/zips"
python3 - "$ROOT/zips" <<'PY'
import sys, zipfile
d = sys.argv[1]
with zipfile.ZipFile(f"{d}/friends.zip", "w") as z:   # like an addon release zip
    z.writestr("ForeverFriends/ForeverFriends.toc", "## Interface: 16001\n## Title: Forever Friends\n## Version: 1.0\n")
    z.writestr("ForeverFriends/core.lua", "-- v1\n")
    z.writestr("ForeverFriends_Options/ForeverFriends_Options.toc", "## Interface: 16001\n")
    z.writestr("README.md", "not an addon\n")
with zipfile.ZipFile(f"{d}/evil.zip", "w") as z:      # tries to write outside AddOns
    z.writestr("Evil/Evil.toc", "## Interface: 16001\n")
    z.writestr("../../../../outside.txt", "x\n")
with zipfile.ZipFile(f"{d}/empty.zip", "w") as z:     # no addon folder in it
    z.writestr("notes.txt", "x\n")
PY
( cd "$ROOT/zips" && exec python3 -m http.server 8767 --bind 127.0.0.1 ) >/dev/null 2>&1 &
zipserver=$!
sleep 1
sha="$(sha256sum "$ROOT/zips/friends.zip" | cut -d' ' -f1)"
with_bundle() {  # with_bundle <script to write> <BUNDLE_JSON list content>
  python3 - "$SCRIPT" "$1" "$2" <<'PY'
import sys
src = open(sys.argv[1], encoding="utf-8").read()
old = "BUNDLE_JSON=$(cat <<'JSON'\n[]\nJSON"
assert old in src
open(sys.argv[2], "w", encoding="utf-8").write(src.replace(old, "BUNDLE_JSON=$(cat <<'JSON'\n" + sys.argv[3] + "\nJSON", 1))
PY
}
with_bundle "$ROOT/install-bundle.sh" "[{\"name\": \"Forever Friends\", \"url\": \"http://127.0.0.1:8767/friends.zip\", \"sha256\": \"$sha\"}]"
mkdir -p "$ADDONS/ForeverFriends" && echo old >"$ADDONS/ForeverFriends/old-file.lua"
run_setup "$ROOT/install-bundle.sh" "$ROOT/run4d.log"; rc=$?
check "setup with a bundled addon finishes (exit $rc)" test "$rc" -eq 0
check "bundled addon unpacked into AddOns" test -f "$ADDONS/ForeverFriends/ForeverFriends.toc" -a -f "$ADDONS/ForeverFriends_Options/ForeverFriends_Options.toc"
check "an older copy is replaced, not mixed" test ! -e "$ADDONS/ForeverFriends/old-file.lua"
check "and kept as a backup" bash -c "ls '${ADDONS%/AddOns}/wowup-setup-backup/'*/ForeverFriends/old-file.lua"
check "files beside the addon folders are left out" test ! -e "$ADDONS/README.md"
check "no staging leftovers" bash -c "! ls -d '${ADDONS%/AddOns}'/.wowup-setup-* 2>/dev/null"
check "installed addon named in the log" grep -q "Addon installiert: Forever Friends (ForeverFriends ForeverFriends_Options)" "$ROOT/run4d.log"
check "report says OK" grep -q "^Ergebnis: OK$" "$REPORT"
with_bundle "$ROOT/install-bundle-bad.sh" "[{\"name\": \"Falscher Hash\", \"url\": \"http://127.0.0.1:8767/friends.zip\", \"sha256\": \"$(printf '0%.0s' $(seq 64))\"},
 {\"name\": \"Boese\", \"url\": \"http://127.0.0.1:8767/evil.zip\"}, {\"name\": \"Leer\", \"url\": \"http://127.0.0.1:8767/empty.zip\"},
 {\"name\": \"Weg\", \"url\": \"http://127.0.0.1:8767/missing.zip\"}]"
run_setup "$ROOT/install-bundle-bad.sh" "$ROOT/run4e.log"; rc=$?
check "failed bundled addons do not stop the setup (exit $rc)" test "$rc" -eq 0
check "wrong checksum, unsafe zip, zip without addon and missing file are each a Hinweis" grep -q "^Ergebnis: OK mit Hinweisen (BUNDLE-ZIP-1 BUNDLE-ZIP-2 BUNDLE-ZIP-3 BUNDLE-DL-4)$" "$REPORT"
check "the unsafe zip wrote nothing outside AddOns" bash -c "! find '$ROOT' -name outside.txt | grep -q . && [ ! -e '$ADDONS/Evil' ]"
check "German notice names the addon" grep -q "Achtung: Dieses Addon konnte nicht installiert werden (bitte starte die Einrichtung später noch einmal): Weg" "$ROOT/run4e.log"
check "and says where the report goes" grep -q "Bitte schick die Datei „WowUp-Protokoll.txt“" "$ROOT/run4e.log"
with_bundle "$ROOT/install-bundle-broken.sh" '[{"name": "Kaputt", "url": "ftp://example.org/x.zip"}]'
run_setup "$ROOT/install-bundle-broken.sh" "$ROOT/run4f.log"; rc=$?
check "a broken bundle list stops the setup (exit $rc)" test "$rc" -eq 1
check "with its own error code" grep -q "Fehlercode: BUNDLE-LIST" "$ROOT/run4f.log"
kill "$zipserver" 2>/dev/null
rm -rf "$ADDONS/ForeverFriends" "$ADDONS/ForeverFriends_Options"

echo "== Test 4c: the Spoken Manager cannot be downloaded"
sed -e 's|^SPOKEN_FEED=.*|SPOKEN_FEED="http://127.0.0.1:9/feed"|' -e 's|^SPOKEN_API=.*|SPOKEN_API="http://127.0.0.1:9/api"|' \
  "$SCRIPT" >"$ROOT/install-no-spoken.sh"
mv "$FAKE_HOME/Applications/Spoken-Manager.AppImage" "$ROOT/Spoken-Manager.AppImage.real"
run_setup "$ROOT/install-no-spoken.sh" "$ROOT/run4g.log"; rc=$?
check "setup still finishes (exit $rc)" test "$rc" -eq 0
check "a Hinweis with its code, not an error" grep -q "^Ergebnis: OK mit Hinweisen (DL-INFO-SPOKEN)$" "$REPORT"
check "German notice shown" grep -q "Der Spoken Manager für die deutschen Stimmen konnte nicht heruntergeladen werden" "$ROOT/run4g.log"
check "WowUp is still set up" test -x "$APPS/wowup.desktop"
mv -f "$ROOT/Spoken-Manager.AppImage.real" "$FAKE_HOME/Applications/Spoken-Manager.AppImage"
run_setup "$ROOT/install-no-spoken.sh" "$ROOT/run4h.log"; rc=$?
check "with a Manager from an earlier run: no Hinweis (exit $rc)" grep -q "^Ergebnis: OK$" "$REPORT"
check "the installed Manager is kept" grep -q "die vorhandene Version bleibt" "$ROOT/run4h.log"
run_setup "$SCRIPT" "$ROOT/run4c.log"   # back to a clean state for the next tests

echo "== Test 4d: too little space (a fake full disk), and freeing it by uninstalling a game"
# Stand-ins: df answers with the free space written in $FAKE_DF/{home,sd}, plus the size of
# every listed game whose folder is gone; steam "uninstalls" (deletes the manifest and the game
# folder) unless FAKE_STEAM_REFUSE=1, and -shutdown ends the fake Steam (a copy of sleep named
# fakesteam) unless FAKE_STEAM_STUCK=1; kdialog answers the game list from KDIALOG_CHECKLIST
# (CANCEL = "Abbrechen"); dbus-send logs.
STUBS2="$ROOT/stubs-space"; FAKE_DF="$ROOT/df"; mkdir -p "$STUBS2" "$FAKE_DF"
cat >"$STUBS2/df" <<'EOF'
#!/bin/bash
[ "$1" = -Pk ] || exec /bin/df "$@"
m=home mp=/home
case "$2" in "$FAKE_SD"*) m=sd mp=/run/media/sdcard ;; esac
free=$(cat "$FAKE_DF_DIR/$m")
if [ -f "$FAKE_DF_DIR/games-$m" ]; then
  while read -r kb dir; do [ -e "$dir" ] || free=$((free + kb)); done <"$FAKE_DF_DIR/games-$m"
fi
echo "Filesystem 1024-blocks Used Available Capacity Mounted on"
echo "/dev/fake-$m 100000000 1 $free 50% $mp"
EOF
cat >"$STUBS2/kdialog" <<'EOF'
#!/bin/bash
printf '%s\n' "$*" >>"$STUB_LOG/kdialog.log"; printf 'kdialog %s\n' "$*" >>"$STUB_LOG/calls.log"
case " $* " in
  *" --progressbar "*) echo "org.kde.kdialog-4242 /ProgressDialog"; exit 0 ;;
  *" --checklist "*) [ "${KDIALOG_CHECKLIST:-CANCEL}" = CANCEL ] && exit 1
                     printf '%s\n' $KDIALOG_CHECKLIST; exit 0 ;;
  *" --yesno "*) exit 1 ;;   # "OK", not the guide
esac
exit 0
EOF
cat >"$STUBS2/dbus-send" <<'EOF'
#!/bin/bash
printf '%s\n' "$*" >>"$STUB_LOG/dbus.log"; printf 'dbus-send %s\n' "$*" >>"$STUB_LOG/calls.log"
EOF
cat >"$STUBS2/steam" <<'EOF'
#!/usr/bin/env python3
import os, re, shutil, subprocess, sys
url = sys.argv[-1]
open(os.environ["STUB_LOG"] + "/steam.log", "a").write(url + "\n")
if url == "-shutdown" and os.environ.get("FAKE_STEAM_STUCK") != "1":
    subprocess.run(["pkill", "-x", "fakesteam"])
m = re.match(r"steam://uninstall/(\d+)$", url)
if not m or os.environ.get("FAKE_STEAM_REFUSE") == "1":
    sys.exit(0)
for lib in os.environ["FAKE_LIBS"].split(":"):
    f = os.path.join(lib, "steamapps", "appmanifest_%s.acf" % m.group(1))
    if os.path.exists(f):
        inst = re.search(r'"installdir"\s+"([^"]+)"', open(f, encoding="utf-8").read()).group(1)
        subprocess.run(["chmod", "-R", "u+rwx", os.path.join(lib, "steamapps", "common", inst)])
        shutil.rmtree(os.path.join(lib, "steamapps", "common", inst), ignore_errors=True)
        os.remove(f)
EOF
cp /bin/sleep "$ROOT/fakesteam"
steam_on() { "$ROOT/fakesteam" 600 >/dev/null 2>&1 </dev/null & sleep 0.3; }
steam_off() { pkill -x fakesteam; sleep 0.3; }
steam_is_on() { pgrep -x fakesteam >/dev/null; }
cp "$ROOT/stubs/xdg-open" "$STUBS2/xdg-open"
chmod +x "$STUBS2"/*

make_games() {  # a home library and the SD card's, a few games, a tool, a last-played date
  chmod -R u+rwx "$STEAM/steamapps/common" 2>/dev/null
  rm -rf "$STEAM/steamapps"/appmanifest_*.acf "$STEAM/steamapps/common" "$STEAM/userdata" \
         "$STEAM/steamapps/compatdata/1001" "$STEAM/steamapps/shadercache/1001" "$STEAM/steamapps/workshop/content/1001" \
         "$SD/steamapps"/appmanifest_*.acf "$SD/steamapps/common" "$FAKE_DF"/games-*
  mkdir -p "$STEAM/steamapps/common" "$SD/steamapps/common"
  printf '"libraryfolders"\n{\n\t"0"\n\t{\n\t\t"path"\t\t"%s"\n\t}\n\t"1"\n\t{\n\t\t"path"\t\t"%s"\n\t}\n}\n' \
    "$STEAM" "$SD" >"$STEAM/steamapps/libraryfolders.vdf"
  game() {  # game <library> <appid> <name> <installdir> <size in KB>
    mkdir -p "$1/steamapps/common/$4" && echo x >"$1/steamapps/common/$4/game.bin"
    printf '"AppState"\n{\n\t"appid"\t\t"%s"\n\t"name"\t\t"%s"\n\t"StateFlags"\t\t"4"\n\t"installdir"\t\t"%s"\n\t"SizeOnDisk"\t\t"%s"\n}\n' \
      "$2" "$3" "$4" "$(( $5 * 1024 ))" >"$1/steamapps/appmanifest_$2.acf"
    case "$1" in "$SD"*) echo "$5 $1/steamapps/common/$4" >>"$FAKE_DF/games-sd" ;;
                 *) echo "$5 $1/steamapps/common/$4" >>"$FAKE_DF/games-home" ;; esac
  }
  game "$STEAM" 1001 "Großes Spiel" "Big Game" 20971520            # 20 GB
  game "$STEAM" 1002 "Kleines Spiel" "Small Game" 2097152           # 2 GB
  game "$STEAM" 1493710 "Proton Experimental" "Proton - Experimental" 1048576
  game "$SD" 2001 "Spiel auf der SD-Karte" "SD Game" 10485760
  # the big game's Proton prefix (saves), shader cache and a workshop item
  mkdir -p "$STEAM/steamapps/compatdata/1001/pfx" "$STEAM/steamapps/shadercache/1001" \
           "$STEAM/steamapps/workshop/content/1001/77"
  echo save >"$STEAM/steamapps/compatdata/1001/pfx/save.dat"
  echo x >"$STEAM/steamapps/common/Big Game/readonly.bin"; chmod a-w "$STEAM/steamapps/common/Big Game/readonly.bin"
  mkdir -p "$STEAM/steamapps/common/Big Game/locked" && echo x >"$STEAM/steamapps/common/Big Game/locked/f"
  chmod a-w "$STEAM/steamapps/common/Big Game/locked"
  mkdir -p "$STEAM/steamapps/common/Big Game/noread/deeper" && echo x >"$STEAM/steamapps/common/Big Game/noread/deeper/f"
  chmod 000 "$STEAM/steamapps/common/Big Game/noread"
  chmod 000 "$STEAM/steamapps/common/Big Game"
  mkdir -p "$STEAM/userdata/123/config" "$STEAM/userdata/123/1001/remote"
  printf '"UserLocalConfigStore"\n{\n"Software"\n{\n"Valve"\n{\n"Steam"\n{\n"apps"\n{\n"1001"\n{\n"LastPlayed"\t"1741000000"\n}\n}\n}\n}\n}\n}\n' \
    >"$STEAM/userdata/123/config/localconfig.vdf"
}
run_space() {  # run_space <logfile> <free KB at home> <free KB on the SD card> [VAR=value...]
  local log="$1"
  echo "$2" >"$FAKE_DF/home"; echo "$3" >"$FAKE_DF/sd"; shift 3
  rm -f "$ROOT"/kdialog.log "$ROOT"/dbus.log "$ROOT"/steam.log "$ROOT"/calls.log "$ROOT"/xdg-open.log
  env -i HOME="$FAKE_HOME" PATH="$STUBS2:/usr/local/bin:/usr/bin:/bin" LANG=C.UTF-8 DISPLAY=:99 TZ=UTC \
    STUB_LOG="$ROOT" FAKE_DF_DIR="$FAKE_DF" FAKE_SD="$SD" FAKE_LIBS="$STEAM:$SD" \
    WOWUP_SEARCH_ROOTS="$FAKE_HOME:$SD" WOWUP_NO_START=1 WOWUP_NO_POPUPS=0 WOWUP_UNINSTALL_WAIT=2 \
    WOWUP_STEAM_PROC=fakesteam WOWUP_STEAM_CLOSE_WAIT=1 \
    "$@" bash "$SCRIPT" >"$log" 2>&1
}
before() {  # before <first pattern> <second pattern>: both in calls.log, the first one earlier
  local a b
  a="$(grep -n -m1 -F -- "$1" "$ROOT/calls.log" | cut -d: -f1)"
  b="$(grep -n -m1 -F -- "$2" "$ROOT/calls.log" | cut -d: -f1)"
  [ -n "$a" ] && [ -n "$b" ] && [ "$a" -lt "$b" ]
}
make_games

# The checks as they were, without any dialog
run_space "$ROOT/run4i.log" 500000 50000000 WOWUP_NO_POPUPS=1; rc=$?
check "home under 1 GB free stops the setup (exit $rc)" test "$rc" -eq 1
check "  with the German message and code SPACE" \
  bash -c "grep -q 'zu wenig Speicherplatz frei' '$ROOT/run4i.log' && grep -q 'Fehlercode: SPACE' '$ROOT/run4i.log'"
check "  before anything is downloaded" bash -c "! grep -q 'Schritt 2 von 6' '$ROOT/run4i.log'"
check "  the report says how much was free" bash -c "grep -q '^Ergebnis: FEHLER (exit 1)$' '$REPORT' && grep -q 'Zu wenig Platz frei: 0,5 GB frei, gebraucht werden 1,0 GB' '$REPORT'"
run_space "$ROOT/run4j.log" 2000000 50000000 WOWUP_NO_POPUPS=1; rc=$?
check "under 3.5 GB for the voices: the setup still finishes (exit $rc)" test "$rc" -eq 0
check "  with the Hinweis SPOKEN-SPACE" grep -q '^Ergebnis: OK mit Hinweisen (SPOKEN-SPACE)$' "$REPORT"

# Home full, Steam closed: the player picks a game, the setup deletes it, the setup goes on
run_space "$ROOT/run4k.log" 500000 50000000 KDIALOG_CHECKLIST=1001; rc=$?
check "home full, a game picked: the setup goes on and finishes (exit $rc)" \
  bash -c "[ $rc -eq 0 ] && grep -q '^Ergebnis: OK$' '$REPORT'"
check "  the question says why and how much is free" \
  grep -q "Für die Einrichtung ist auf dem Steam Deck zu wenig Platz frei (frei: 0,5 GB, gebraucht: 1,0 GB)\.$" "$ROOT/kdialog.log"
check "  and that the games can be installed again" \
  grep -q "^Du kannst dafür ein oder zwei Spiele deinstallieren. Du kannst sie später jederzeit wieder aus deiner Steam-Bibliothek installieren.$" "$ROOT/kdialog.log"
check "  a list to pick from, and the text says to click „OK“" bash -c "grep -q -- '--geometry 820x480 --separate-output --checklist' '$ROOT/kdialog.log' && grep -q '^Klicke die Spiele an, die weg dürfen (sie werden dann farbig markiert), und danach auf „OK“. 1001 ' '$ROOT/kdialog.log'"
check "  the biggest game first, with size, last played and cloud saves" \
  grep -q "1001 Großes Spiel – 20,0 GB, zuletzt gespielt 03.2025, Spielstände in der Steam Cloud off 1002 Kleines Spiel – 2,0 GB, nie gespielt off$" "$ROOT/kdialog.log"
check "  Proton (a tool) is not offered" bash -c "! grep -q 'Proton' '$ROOT/kdialog.log'"
check "  the SD card's game is not offered (it would free the wrong drive)" bash -c "! grep -q 'SD-Karte' '$ROOT/kdialog.log'"
check "  Steam is closed, so it is neither started nor asked" test ! -e "$ROOT/steam.log"
check "  the game's manifest and folder are gone (read-only and unreadable parts too), the others stay" \
  bash -c "[ ! -e '$STEAM/steamapps/appmanifest_1001.acf' ] && [ ! -e '$STEAM/steamapps/common/Big Game' ] && [ -e '$STEAM/steamapps/appmanifest_1002.acf' ] && [ -e '$STEAM/steamapps/common/Small Game/game.bin' ] && [ -e '$SD/steamapps/appmanifest_2001.acf' ]"
check "  its shader cache and workshop items are gone" \
  bash -c "[ ! -e '$STEAM/steamapps/shadercache/1001' ] && [ ! -e '$STEAM/steamapps/workshop/content/1001' ]"
check "  its Proton saves stay" test -f "$STEAM/steamapps/compatdata/1001/pfx/save.dat"
check "  the library's common folder keeps its permissions"   bash -c "[ \"\$(stat -c %a '$STEAM/steamapps/common')\" = \"\$(stat -c %a '$SD/steamapps/common')\" ]"
check "  the player sees what happens" grep -q "„Großes Spiel“ wird gelöscht …" "$ROOT/run4k.log"
check "  the report names the deleted game" grep -q "Gelöscht, um Platz zu schaffen: Großes Spiel (Steam-App 1001;" "$REPORT"

# Steam open and it uninstalls: Steam is left alone
make_games; steam_on
run_space "$ROOT/run4k2.log" 500000 50000000 KDIALOG_CHECKLIST=1001; rc=$?
check "Steam open, Steam uninstalls: the setup finishes (exit $rc)" bash -c "[ $rc -eq 0 ] && grep -q '^Ergebnis: OK$' '$REPORT'"
check "  Steam was asked to uninstall the picked game, and nothing else" \
  bash -c "[ \"\$(cat '$ROOT/steam.log')\" = 'steam://uninstall/1001' ]"
check "  Steam stays open" steam_is_on
check "  the report names the uninstalled game" grep -q "Deinstalliert, um Platz zu schaffen: Großes Spiel (Steam-App 1001)" "$REPORT"
steam_off

make_games
run_space "$ROOT/run4l.log" 500000 50000000 KDIALOG_CHECKLIST=CANCEL; rc=$?
check "home full, „Abbrechen“: stops with SPACE, nothing uninstalled (exit $rc)" \
  bash -c "[ $rc -eq 1 ] && grep -q 'Fehlercode: SPACE' '$ROOT/run4l.log' && [ ! -e '$ROOT/steam.log' ]"
# Steam open but it does not uninstall (no answer, or "Abbrechen" there): the setup closes
# Steam, deletes the game itself and opens Steam again
make_games; steam_on
run_space "$ROOT/run4m.log" 500000 50000000 KDIALOG_CHECKLIST=1001 FAKE_STEAM_REFUSE=1 WOWUP_GUI=1; rc=$?
check "Steam does not uninstall: the setup deletes the game and finishes (exit $rc)" \
  bash -c "[ $rc -eq 0 ] && grep -q '^Ergebnis: OK$' '$REPORT' && [ ! -e '$STEAM/steamapps/appmanifest_1001.acf' ] && [ ! -e '$STEAM/steamapps/common/Big Game' ]"
check "  the window says so, on two lines" bash -c "grep -qx '.*setLabelText string:Steam hat „Großes Spiel“ nicht deinstalliert\.' '$ROOT/dbus.log' && grep -qx 'Die Einrichtung schließt Steam kurz und löscht das Spiel selbst\.' '$ROOT/dbus.log'"
check "  Steam was asked to close first, and opened again after" \
  bash -c "[ \"\$(tr '\n' ' ' <'$ROOT/steam.log')\" = 'steam://uninstall/1001 -shutdown -silent ' ]"
check "  the other game stays" test -e "$STEAM/steamapps/common/Small Game/game.bin"
check "  the question came once (one game was enough)" test "$(grep -c -- '--checklist' "$ROOT/kdialog.log")" -eq 1
steam_off

# Steam does not uninstall and does not close when asked: it is ended, then the same
make_games; steam_on
run_space "$ROOT/run4m2.log" 500000 50000000 KDIALOG_CHECKLIST=1002 FAKE_STEAM_REFUSE=1 FAKE_STEAM_STUCK=1; rc=$?
check "Steam stuck: it is ended, the game deleted, the setup finishes (exit $rc)" \
  bash -c "[ $rc -eq 0 ] && ! pgrep -x fakesteam >/dev/null && [ ! -e '$STEAM/steamapps/appmanifest_1002.acf' ]"
steam_off

# Started from inside Steam (a shortcut or Game Mode): closing Steam would end the setup, so
# only Steam's own uninstall is used
make_games; steam_on
run_space "$ROOT/run4m3.log" 500000 50000000 KDIALOG_CHECKLIST=1001 FAKE_STEAM_REFUSE=1 SteamAppId=4242; rc=$?
check "started from Steam, Steam does not uninstall: stops with SPACE (exit $rc)" \
  bash -c "[ $rc -eq 1 ] && grep -q 'läuft aus Steam heraus' '$ROOT/run4m3.log'"
check "  Steam was neither closed nor ended, the game is still there" \
  bash -c "pgrep -x fakesteam >/dev/null && ! grep -q -- -shutdown '$ROOT/steam.log' && [ -e '$STEAM/steamapps/appmanifest_1001.acf' ] && [ -d '$STEAM/steamapps/common/Big Game' ]"
steam_off

# A broken manifest whose folder points outside the library: nothing is deleted
make_games
mkdir -p "$ROOT/outside" && echo keep >"$ROOT/outside/keep.txt"
printf '"AppState"\n{\n\t"appid"\t\t"1003"\n\t"name"\t\t"Kaputtes Spiel"\n\t"StateFlags"\t\t"4"\n\t"installdir"\t\t"../.."\n\t"SizeOnDisk"\t\t"40000000000"\n}\n' \
  >"$STEAM/steamapps/appmanifest_1003.acf"
run_space "$ROOT/run4v.log" 500000 50000000 KDIALOG_CHECKLIST=1003; rc=$?
check "a manifest pointing outside the library: refused, stops with SPACE (exit $rc)" \
  bash -c "[ $rc -eq 1 ] && grep -q 'nicht gelöscht: ungültiger Spielordner' '$ROOT/run4v.log' && grep -q '„Kaputtes Spiel“ konnte nicht gelöscht werden' '$ROOT/run4v.log'"
check "  nothing at all was deleted" \
  bash -c "[ -e '$STEAM/steamapps/appmanifest_1003.acf' ] && [ -d '$STEAM/steamapps/common/Big Game' ] && [ -e '$STEAM/steamapps/common/Small Game/game.bin' ] && [ -e '$STEAM/steamapps/libraryfolders.vdf' ] && [ -e '$ROOT/outside/keep.txt' ]"

# remove-game on its own: everything that is not plainly one game's own folder is refused
RG="$ROOT/rg/lib/steamapps"; rm -rf "$ROOT/rg"; mkdir -p "$RG/common/Shared" "$RG/common/Real"
ln -s "$ROOT/outside" "$RG/common/Linked"
rg_manifest() {  # rg_manifest <appid> <name> <installdir>
  printf '"AppState"\n{\n\t"appid"\t\t"%s"\n\t"name"\t\t"%s"\n\t"StateFlags"\t\t"4"\n\t"installdir"\t\t"%s"\n}\n' \
    "$1" "$2" "$3" >"$RG/appmanifest_$1.acf"
}
rg_refused() {  # rg_refused <appid>: exit 2, and the manifest is still there
  python3 "$STATE/helper.py" remove-game "$RG/appmanifest_$1.acf" >"$ROOT/rg.out" 2>&1
  [ $? -eq 2 ] && [ -e "$RG/appmanifest_$1.acf" ]
}
rg_manifest 11 "Leer" "";              check "remove-game refuses an empty folder name" rg_refused 11
rg_manifest 12 "Punkt" ".";            check "  … the library's common folder itself" rg_refused 12
rg_manifest 13 "Pfad" "Real/../..";     check "  … a path instead of a folder name" rg_refused 13
rg_manifest 14 "Link" "Linked";        check "  … a folder that is a link (and leaves its target alone)" bash -c "$(declare -f rg_refused); RG='$RG' STATE='$STATE' ROOT='$ROOT'; rg_refused 14 && [ -e '$ROOT/outside/keep.txt' ] && [ -L '$RG/common/Linked' ]"
rg_manifest 15 "A" "Shared"; rg_manifest 16 "B" "Shared"
check "  … a folder two games share" bash -c "$(declare -f rg_refused); RG='$RG' STATE='$STATE' ROOT='$ROOT'; rg_refused 15 && [ -d '$RG/common/Shared' ]"
rg_manifest 17 "World of Warcraft" "Real"; check "  … World of Warcraft" bash -c "$(declare -f rg_refused); RG='$RG' STATE='$STATE' ROOT='$ROOT'; rg_refused 17 && [ -d '$RG/common/Real' ]"
rm -f "$RG/appmanifest_17.acf"
rg_manifest 18 "Falsch" "Real"; sed -i 's/"18"/"99"/' "$RG/appmanifest_18.acf"
check "  … a manifest whose app number does not match its file name" rg_refused 18
rg_manifest 20 "Fehlt" "Missing";      check "  … a game whose folder is missing (no space would be freed)" rg_refused 20
mkdir -p "$ROOT/rg/lib2/steamapps" "$ROOT/rg/shared/Music"; ln -s "$ROOT/rg/shared" "$ROOT/rg/lib2/steamapps/common"
printf '"AppState"\n{\n\t"appid"\t\t"21"\n\t"name"\t\t"Musik"\n\t"StateFlags"\t\t"4"\n\t"installdir"\t\t"Music"\n}\n' >"$ROOT/rg/lib2/steamapps/appmanifest_21.acf"
check "  … a library whose common folder is a link" \
  bash -c "python3 '$STATE/helper.py' remove-game '$ROOT/rg/lib2/steamapps/appmanifest_21.acf' >/dev/null 2>&1; [ \$? -eq 2 ] && [ -d '$ROOT/rg/shared/Music' ]"
rg_manifest 22 "Gross" "Real"; rg_manifest 23 "Klein" "real"
check "  … a folder two games share, also when they differ only in case" rg_refused 22
rm -f "$RG/appmanifest_22.acf" "$RG/appmanifest_23.acf"
check "  … a file that is not a manifest" bash -c "echo x >'$RG/notes.acf'; python3 '$STATE/helper.py' remove-game '$RG/notes.acf' >/dev/null 2>&1; [ \$? -eq 2 ] && [ -e '$RG/notes.acf' ]"
rm -f "$RG"/appmanifest_1[1-8].acf "$RG"/appmanifest_20.acf
rg_manifest 19 "Echt" "Real"
check "  and deletes a plain game" bash -c "python3 '$STATE/helper.py' remove-game '$RG/appmanifest_19.acf' >/dev/null && [ ! -e '$RG/appmanifest_19.acf' ] && [ ! -e '$RG/common/Real' ] && [ -e '$ROOT/outside/keep.txt' ]"
rm -rf "$ROOT/rg" "$ROOT/outside"
make_games
rm -f "$STEAM/steamapps"/appmanifest_100[12].acf
run_space "$ROOT/run4n.log" 500000 50000000 KDIALOG_CHECKLIST=2001; rc=$?
check "home full, games only on the SD card: no list, stops with SPACE (exit $rc)" \
  bash -c "[ $rc -eq 1 ] && ! grep -q -- '--checklist' '$ROOT/kdialog.log' && grep -q 'keine Steam-Spiele' '$ROOT/run4n.log'"

# Short for the voices on WoW's drive: the same offer, the voices' reason
make_games
run_space "$ROOT/run4o.log" 2000000 50000000 KDIALOG_CHECKLIST=1002; rc=$?
check "voices short, a game picked: no Hinweis (exit $rc)" bash -c "[ $rc -eq 0 ] && grep -q '^Ergebnis: OK$' '$REPORT'"
check "  the question names the German voices" \
  grep -q "Für die deutschen Stimmen ist auf dem Laufwerk mit World of Warcraft zu wenig Platz frei (frei: 1,9 GB, gebraucht: 3,3 GB)" "$ROOT/kdialog.log"
make_games
run_space "$ROOT/run4p.log" 2000000 50000000 KDIALOG_CHECKLIST=CANCEL; rc=$?
check "voices short, „Abbrechen“: finishes with the Hinweis SPOKEN-SPACE (exit $rc)" \
  bash -c "[ $rc -eq 0 ] && grep -q '^Ergebnis: OK mit Hinweisen (SPOKEN-SPACE)$' '$REPORT'"

echo "== Test 4e: a progress window instead of the terminal"
run_space "$ROOT/run4q.log" 50000000 50000000 WOWUP_GUI=1; rc=$?
check "setup finishes (exit $rc)" test "$rc" -eq 0
check "progress window with 6 steps opened" grep -q -- "--title WowUp-Einrichtung --progressbar Die Einrichtung startet … 6" "$ROOT/kdialog.log"
check "it talks to the window kdialog named" grep -q -- "--dest=org.kde.kdialog-4242 /ProgressDialog" "$ROOT/dbus.log"
check "every step is shown in it, its number on a line of its own" \
  bash -c "for n in 1 2 3 4 5; do grep -qx \".*setLabelText string:Schritt \$n von 6\" '$ROOT/dbus.log' || exit 1; done"
check "  e.g. step 2's text on the next line" grep -qx "WowUp und der Spoken Manager (für die deutschen Stimmen) werden heruntergeladen …" "$ROOT/dbus.log"
check "its Cancel button (which would do nothing) is hidden" grep -q "ProgressDialog.showCancelButton boolean:false" "$ROOT/dbus.log"
check "the bar moves step by step to the end" \
  bash -c "grep -q 'string:value variant:int32:3' '$ROOT/dbus.log' && grep -q 'string:value variant:int32:6' '$ROOT/dbus.log'"
check "it closes before the closing message" before "ProgressDialog.close" "--yesno"
check "no line about closing a black window" bash -c "! grep -q 'schwarze Fenster' '$ROOT/run4q.log'"
make_games; steam_on
run_space "$ROOT/run4r.log" 500000 50000000 WOWUP_GUI=1 KDIALOG_CHECKLIST=1001; rc=$?
check "freeing space with the window open: setup finishes (exit $rc)" test "$rc" -eq 0
check "  while the question is open, the window says why" \
  grep -qx ".*setLabelText string:Für die Einrichtung ist auf dem Steam Deck zu wenig Platz frei\." "$ROOT/dbus.log"
check "  then it tells the player to confirm in Steam, on two lines" bash -c "grep -qx '.*setLabelText string:Steam fragt jetzt, ob „Großes Spiel“ deinstalliert werden soll\.' '$ROOT/dbus.log' && grep -qx 'Bitte dort auf „Deinstallieren“ klicken\.' '$ROOT/dbus.log'"
steam_off
make_games
run_space "$ROOT/run4s.log" 500000 50000000 WOWUP_GUI=1 KDIALOG_CHECKLIST=CANCEL; rc=$?
check "an error closes the window before the error message (exit $rc)" \
  bash -c "[ $rc -eq 1 ] && grep -q 'ProgressDialog.close' '$ROOT/calls.log'"
check "  in that order" before "ProgressDialog.close" "--error"
NOKD="$ROOT/stubs-nokdialog"; mkdir -p "$NOKD"
printf '#!/bin/bash\nprintf "%%s\\n" "$*" >>"%s/konsole.log"\n' "$ROOT" >"$NOKD/konsole" && chmod +x "$NOKD/konsole"
rm -f "$ROOT/konsole.log"
env -i HOME="$FAKE_HOME" PATH="$NOKD:/usr/local/bin:/usr/bin:/bin" LANG=C.UTF-8 DISPLAY=:99 \
  WOWUP_GUI=1 WOWUP_NO_START=1 bash "$SCRIPT" >"$ROOT/run4t.log" 2>&1
check "without kdialog the setup moves into a terminal window" grep -qx -- "--hold -e bash $SCRIPT" "$ROOT/konsole.log"
# clean state for the next tests
steam_off 2>/dev/null
chmod -R u+rwx "$STEAM/steamapps/common" 2>/dev/null
rm -rf "$STEAM/steamapps"/appmanifest_*.acf "$STEAM/steamapps/common" "$STEAM/userdata" "$STEAM/steamapps/libraryfolders.vdf" \
       "$STEAM/steamapps/compatdata/1001" "$STEAM/steamapps/shadercache/1001" "$STEAM/steamapps/workshop/content/1001" \
       "$SD/steamapps"/appmanifest_*.acf "$SD/steamapps/common" "$FAKE_DF"/games-*
run_setup "$SCRIPT" "$ROOT/run4u.log"

echo "== Test 5: a second setup while one is running"
( exec 9>"$STATE/lock"; flock 9; exec sleep 60 ) & holder=$!
sleep 0.3
run_setup "$SCRIPT" "$ROOT/run5.log"; rc=$?
kill "$holder"; wait "$holder" 2>/dev/null
check "second setup stops politely (exit $rc)" test "$rc" -eq 0
check "it says the setup is already running" grep -q "läuft schon in einem anderen Fenster" "$ROOT/run5.log"
check "settings untouched by the second setup" prefs_check 'len(inst) == 4'
check "report of the first setup not overwritten" grep -q "^Ergebnis: OK$" "$REPORT"

echo "== Test 5c: the self-update"
upd() { env -i HOME="$FAKE_HOME" PATH="/usr/local/bin:/usr/bin:/bin" LANG=C.UTF-8 WOWUP_SEARCH_ROOTS="$FAKE_HOME:$SD" "$STATE/self-update.sh" --now; }
runs() { grep -c 'Einrichtung startet (neue Version)' "$STATE/update.log" 2>/dev/null; }
touch "$STATE/update-weekly"
sed 's/^SETUP_VERSION="[^"]*"/SETUP_VERSION="test-neu"/' "$SCRIPT" >"$SOURCES/release/install-wowup.sh"
open_app wowup; set_pref selected_language '"en"'
upd; upd
check "a new release runs once, by itself, and becomes the installed version"   bash -c "[ $(runs) -eq 1 ] && cmp -s '$SOURCES/release/install-wowup.sh' '$STATE/installed-setup.sh'"
check "  it does not close the open WowUp (the setting waits)" bash -c "pgrep -f '$FAKEBIN/[w]owup' && grep -q '\"selected_language\": \"en\"' '$PREFS'"
close_apps
printf '#!/bin/bash
exit 1
# WOWUP-SETUP-END
' >"$SOURCES/release/install-wowup.sh"
for _ in 1 2 3 4; do upd; done
check "a release that fails is tried three times, then no more" test "$(runs)" -eq 4
run_setup "$SCRIPT" "$ROOT/run5c.log"   # back to the tests' own version

echo "== Test 6: WowUp cannot start at all"
mv "$FAKE_HOME/Applications/WowUp.AppImage" "$ROOT/WowUp.AppImage.real"
printf '#!/bin/sh\necho "simulated crash" >&2\nexit 1\n' >"$FAKE_HOME/Applications/WowUp.AppImage"
chmod +x "$FAKE_HOME/Applications/WowUp.AppImage"
env -i HOME="$FAKE_HOME" PATH="/usr/bin:/bin" WOWUP_FROM_SETUP=1 SteamGameId=123 "$FAKE_HOME/Applications/wowup-start.sh"; rc=$?
check "start helper reports failure (exit $rc)" test "$rc" -eq 1
check "start helper tried all three ways" test "$(grep -c '^--- start failed' "$STATE/start.log")" -eq 3
check "start helper notes a start from Steam" grep -q "aus Steam gestartet" "$STATE/start.log"
check "start helper leaves the marker for the setup" test -f "$STATE/start-failed"
check "start helper leaves a report on the desktop" test -f "$FAKE_HOME/Desktop/WowUp-Startproblem.txt"
mv -f "$ROOT/WowUp.AppImage.real" "$FAKE_HOME/Applications/WowUp.AppImage"

echo "== Test 7: download fallback through GitHub's API"
curl -fsSL -o "$ROOT/release.json" https://api.github.com/repos/WowUp/WowUp/releases/latest
read -r v name url kind hash < <(python3 "$STATE/helper.py" release-api "$ROOT/release.json")
check "API fallback finds the AppImage ($name)" bash -c "[[ '$name' == WowUp-*.AppImage && '$url' == https://github.com/* ]]"
check "API fallback has a checksum (kind: $kind)" test "$kind" = sha256-hex
check "installed AppImage matches the API checksum" python3 "$STATE/helper.py" check "$kind" "$hash" "$FAKE_HOME/Applications/WowUp.AppImage"
check "a wrong checksum is rejected" bash -c "! python3 '$STATE/helper.py' check sha256-hex 0000 '$FAKE_HOME/Applications/WowUp.AppImage'"

echo "== Test 8: the launcher's command, exactly as written in the .desktop file"
mkdir -p "$ROOT/www" "$ROOT/bin"
cp "$SCRIPT" "$ROOT/www/install-wowup.sh"
head -c 3000 "$SCRIPT" >"$ROOT/www/cut-off.sh"
sed 's/$/\r/' "$SCRIPT" >"$ROOT/www/crlf.sh"
( cd "$ROOT/www" && exec python3 -m http.server 8765 --bind 127.0.0.1 ) >/dev/null 2>&1 &
server=$!
sleep 1
# "konsole --hold -e <command...>" just runs the command here
printf '#!/bin/sh\nshift 2\nexec "$@"\n' >"$ROOT/bin/konsole" && chmod +x "$ROOT/bin/konsole"
launch() {  # launch <url> <logfile>: runs the Exec line the way the desktop splits it
  python3 - "$LAUNCHER" "$1" <<'PY' >"$ROOT/exec-args"
import re, shlex, sys
line = next(l for l in open(sys.argv[1], encoding="utf-8") if l.startswith("Exec="))
# The real download URL, swapped for the test server's
line = re.sub(r"(-o /tmp/wowup-setup\.sh ')[^']*'", lambda m: m.group(1) + sys.argv[2] + "'", line)
print("\0".join(shlex.split(line[5:])), end="")
PY
  xargs -0 -a "$ROOT/exec-args" env -i HOME="$FAKE_HOME" PATH="$ROOT/bin:/usr/bin:/bin" LANG=C.UTF-8 \
    WOWUP_SEARCH_ROOTS="$FAKE_HOME:$SD" WOWUP_NO_START=1 WOWUP_NO_POPUPS=1 >"$2" 2>&1
}
launch "http://127.0.0.1:8765/install-wowup.sh" "$ROOT/run8a.log"
check "launcher downloads and runs the setup" grep -q "Schritt 4 von 6" "$ROOT/run8a.log"
check "launcher opens no terminal: the setup shows a progress window" \
  bash -c "grep -qx 'Terminal=false' '$LAUNCHER' && grep -q '^Exec=bash -c .* then WOWUP_GUI=1 bash /tmp/wowup-setup.sh; else kdialog ' '$LAUNCHER'"
check "launcher fetches the newest release's install-wowup.sh" \
  grep -q "^Exec=.* -o /tmp/wowup-setup.sh 'https://github.com/Atomtomate/deck/releases/latest/download/install-wowup.sh' " "$LAUNCHER"
check "launcher URL is safe in a .desktop file (no % \" \` \$ \\)" \
  bash -c "! sed -n \"s/^Exec=.* -o \/tmp\/wowup-setup.sh '\([^']*\)'.*/\1/p\" '$LAUNCHER' | grep -q '[%\"\`\$\\\\]'"
check "the real script calls home over https, with a token" \
  bash -c "grep -qE '^REPORT_URL=\"https://[^\"]+/deck-report\"' '$REAL_SCRIPT' && grep -qE '^REPORT_TOKEN=\"[A-Za-z0-9_-]{16,}\"' '$REAL_SCRIPT'"
check "the tests' copy of it does not" grep -qE '^REPORT_URL=""( |$)' "$SCRIPT"
check "  but still lets a test point it elsewhere" grep -qx 'REPORT_URL="${WOWUP_REPORT_URL:-$REPORT_URL}"' "$SCRIPT"
launch "http://127.0.0.1:8765/cut-off.sh" "$ROOT/run8b.log"
check "launcher refuses a cut-off download" grep -q "konnte nicht geladen werden" "$ROOT/run8b.log"
launch "http://127.0.0.1:8765/crlf.sh" "$ROOT/run8c.log"
check "launcher refuses a copy with Windows line endings" grep -q "konnte nicht geladen werden" "$ROOT/run8c.log"
launch "http://127.0.0.1:8765/missing.sh" "$ROOT/run8d.log"
check "launcher explains a failed download" grep -q "konnte nicht geladen werden" "$ROOT/run8d.log"

echo "== Test 8c: the line the player pastes into Konsole (docs/go), no browser needed"
GO="$SETUP_DIR/docs/go"
LINE='curl -fsSL https://atomtomate.github.io/deck/go | bash'
go_run() {  # go_run <setup url> <logfile>: the start script, fed to bash the way "curl … | bash" does
  env -i HOME="$FAKE_HOME" PATH="$ROOT/bin:/usr/bin:/bin" LANG=C.UTF-8 WOWUP_SETUP_URL="$1" \
    WOWUP_SEARCH_ROOTS="$FAKE_HOME:$SD" WOWUP_NO_START=1 WOWUP_NO_POPUPS=1 bash <"$GO" >"$2" 2>&1
}
setup_pid() { pgrep -o -f "[b]ash /tmp/wowup-setup.sh"; }
wait_setup() {  # waits for the detached setup to start, notes its session, waits for its end
  local i p=""
  for i in $(seq 1 50); do p="$(setup_pid)" && break; sleep 0.1; done
  [ -n "$p" ] && ps -o sid= -p "$p" | tr -d ' ' >"$ROOT/go-sid"
  for i in $(seq 1 300); do setup_pid >/dev/null || return 0; sleep 1; done
  return 1
}
touch "$ROOT/go-start"; sleep 1
go_run "http://127.0.0.1:8765/install-wowup.sh" "$ROOT/run8e.log"; rc=$?
wait_setup
check "pasted line: the setup runs on its own and finishes (exit $rc)" \
  bash -c "[ $rc -eq 0 ] && [ '$REPORT' -nt '$ROOT/go-start' ] && grep -q '^Ergebnis: OK$' '$REPORT'"
check "  in its own session, so closing Konsole does not stop it" \
  bash -c "[ -s '$ROOT/go-sid' ] && [ \"\$(cat '$ROOT/go-sid')\" != \"\$(ps -o sid= -p $$ | tr -d ' ')\" ]"
check "  Konsole says the black window may be closed" grep -q "Dieses schwarze Fenster kannst du schließen" "$ROOT/run8e.log"
go_run "http://127.0.0.1:8765/cut-off.sh" "$ROOT/run8f.log"; rc=$?
check "pasted line refuses a cut-off setup (exit $rc)" bash -c "[ $rc -eq 1 ] && grep -q 'konnte nicht geladen werden' '$ROOT/run8f.log' && ! pgrep -f '[b]ash /tmp/wowup-setup.sh'"
go_run "http://127.0.0.1:8765/crlf.sh" "$ROOT/run8g.log"
check "  and a copy with Windows line endings" grep -q "konnte nicht geladen werden" "$ROOT/run8g.log"
go_run "http://127.0.0.1:8765/missing.sh" "$ROOT/run8h.log"
check "  and explains a failed download" grep -q "konnte nicht geladen werden" "$ROOT/run8h.log"
# If the start script itself arrives cut off (at any point), bash must run nothing
mkdir -p "$ROOT/bin-curllog"; rm -f "$ROOT/curl-calls.log"
printf '#!/bin/sh\necho "$*" >>"%s/curl-calls.log"\nexit 1\n' "$ROOT" >"$ROOT/bin-curllog/curl"; chmod +x "$ROOT/bin-curllog/curl"
size=$(wc -c <"$GO")
for n in $(seq 1 7 $((size - 2))); do
  head -c "$n" "$GO" | env -i HOME="$FAKE_HOME" PATH="$ROOT/bin-curllog:/usr/bin:/bin" bash >/dev/null 2>&1
done
check "a cut-off copy of the start script runs nothing (every cut point)" test ! -e "$ROOT/curl-calls.log"
check "  while the whole script does run" \
  bash -c "env -i PATH='$ROOT/bin-curllog:/usr/bin:/bin' HOME='$FAKE_HOME' bash <'$GO' >/dev/null 2>&1; [ -s '$ROOT/curl-calls.log' ]"
check "the start script fetches the same release file as the launcher" \
  bash -c "a=\"\$(grep -o 'https://github.com/Atomtomate/deck/releases/latest/download/install-wowup.sh' '$GO')\"; [ -n \"\$a\" ] && grep -qF \"'\$a'\" '$LAUNCHER'"
check "the start script has no Windows line endings" bash -c "! grep -q \$'\r' '$GO'"
check "the line in its header is the one the guide shows" bash -c "grep -qF '#   $LINE' '$GO' && grep -qF '$LINE' '$SETUP_DIR/docs/index.html'"
kill "$server" 2>/dev/null

echo "== Test 8b: call home (reports to the helper's server)"
INBOX="$ROOT/inbox"
receiver() { python3 "$SETUP_DIR/server/receiver.py" 8766 "$INBOX" t0k >/dev/null 2>&1 & receiver_pid=$!; sleep 1; }
run_setup_with() {  # run_setup_with <logfile> VAR=value...
  local log="$1"; shift
  env -i HOME="$FAKE_HOME" PATH="/usr/local/bin:/usr/bin:/bin" LANG=C.UTF-8 \
    WOWUP_SEARCH_ROOTS="$FAKE_HOME:$SD" WOWUP_NO_START=1 WOWUP_NO_POPUPS=1 "$@" bash "$SCRIPT" >"$log" 2>&1
}
CALL=(WOWUP_REPORT_URL=http://127.0.0.1:8766/ WOWUP_REPORT_TOKEN=t0k)
receiver
run_setup_with "$ROOT/run8e.log" "${CALL[@]}"; rc=$?
device="$(cat "$STATE/device-id" 2>/dev/null)"
check "setup with call home finishes (exit $rc)" test "$rc" -eq 0
check "device ID made" test -n "$device"
check "report arrived on the server, filed under the device ID" bash -c "ls '$INBOX/$device/' | grep -q '_setup_ok.txt$'"
check "it is the full report" bash -c "grep -q '^Ergebnis: OK$' '$INBOX/$device/'*_setup_ok.txt"
check "outbox empty after delivery" bash -c "[ -z \"\$(ls -A '$STATE/outbox')\" ]"
run_setup_with "$ROOT/run8f.log" WOWUP_REPORT_URL=http://127.0.0.1:8766/ WOWUP_REPORT_TOKEN=wrong; rc=$?
check "a refused report does not fail the setup (exit $rc)" test "$rc" -eq 0
check "a refused report stays in the outbox" bash -c "ls '$STATE/outbox/' | grep -q '_setup_ok.txt$'"
rm -f "$STATE/outbox/"*.txt
kill "$receiver_pid" 2>/dev/null; wait "$receiver_pid" 2>/dev/null
run_setup_with "$ROOT/run8g.log" "${CALL[@]}"; rc=$?
check "server offline: setup still finishes (exit $rc)" test "$rc" -eq 0
check "server offline: report waits in the outbox" test "$(ls "$STATE/outbox/" | wc -l)" -eq 1
check "send.log notes the failed attempt" grep -q "nicht gesendet" "$STATE/send.log"
rm -rf "$INBOX"; receiver
mv "$FAKE_HOME/Applications/WowUp.AppImage" "$ROOT/WowUp.AppImage.real"
printf '#!/bin/sh\nexit 0\n' >"$FAKE_HOME/Applications/WowUp.AppImage"; chmod +x "$FAKE_HOME/Applications/WowUp.AppImage"
arrived() { local _; for _ in $(seq 50); do ls "$INBOX/$device/" 2>/dev/null | grep -q "$1" && [ -z "$(ls -A "$STATE/outbox")" ] && return 0; sleep 0.1; done; }  # the launcher sends in the background
env -i HOME="$FAKE_HOME" PATH="/usr/bin:/bin" "$FAKE_HOME/Applications/wowup-start.sh"
arrived '_status_warn.txt$'
check "next WowUp start sends the waiting report" bash -c "ls '$INBOX/$device/' | grep -q '_setup_ok.txt$' && [ -z \"\$(ls -A '$STATE/outbox')\" ]"
check "and a status report on the German voices (not there yet)" bash -c "grep -q 'noch nicht vollständig' '$INBOX/$device/'*_status_warn.txt"
# The Manager has installed everything: its record and the files
mkdir -p "$ADDONS/Spoken" && printf '## Interface: 16001\n## Version: 3.13.2\n' >"$ADDONS/Spoken/Spoken.toc"
for p in $PACKS; do echo x >"$ADDONS/$p/a.ogg"; done
python3 - "$SPOKEN_CFG/state.json" "$PACKS" <<'PY'
import json, sys
installs = {"spoken": {"version": "3.13.2", "folders": ["Spoken", "Spoken_Quests"]}}
for p in sys.argv[2].split():
    installs[p] = {"version": "1", "folders": [p]}
json.dump({"version": 1, "manualGames": [], "hiddenGames": [], "installs": {"57e2b0e534c7": installs}}, open(sys.argv[1], "w"))
PY
env -i HOME="$FAKE_HOME" PATH="/usr/bin:/bin" "$FAKE_HOME/Applications/wowup-start.sh"
arrived '_status_ok.txt$'
check "once everything is there: one last status report saying so" bash -c "grep -q 'Ergebnis: alles da' '$INBOX/$device/'*_status_ok.txt"
check "and no more status reports after that" test ! -e "$STATE/spoken-pending"
printf '#!/bin/sh\nexit 1\n' >"$FAKE_HOME/Applications/WowUp.AppImage"
env -i HOME="$FAKE_HOME" PATH="/usr/bin:/bin" "$FAKE_HOME/Applications/wowup-start.sh"
arrived '_start_error.txt$'
check "a failed WowUp start reports home" bash -c "ls '$INBOX/$device/' | grep -q '_start_error.txt$'"
check "with the start log" bash -c "grep -q 'start failed with exit code 1' '$INBOX/$device/'*_start_error.txt"
mv -f "$ROOT/WowUp.AppImage.real" "$FAKE_HOME/Applications/WowUp.AppImage"
run_setup_with "$ROOT/run8h.log" "${CALL[@]}" WOWUP_SEARCH_ROOTS="$ROOT/empty"; rc=$?
check "a failed setup reports home (exit $rc)" bash -c "ls '$INBOX/$device/' | grep -q '_setup_error.txt$'"
check "and says so in German" grep -q "wurde automatisch an die Person geschickt" "$ROOT/run8h.log"
kill "$receiver_pid" 2>/dev/null; wait "$receiver_pid" 2>/dev/null
rm -f "$STATE/start-failed" "$FAKE_HOME/Desktop/WowUp-Startproblem.txt"

echo "== Test 9: the window is closed in the middle of the setup"
mkdir -p "$ROOT/slowbin" && printf '#!/bin/sh\nexec sleep 30\n' >"$ROOT/slowbin/curl" && chmod +x "$ROOT/slowbin/curl"
rm -f "$REPORT"   # so only a report from this run can pass
setsid env -i HOME="$FAKE_HOME" PATH="$ROOT/slowbin:/usr/bin:/bin" LANG=C.UTF-8 \
  WOWUP_SEARCH_ROOTS="$FAKE_HOME:$SD" WOWUP_NO_START=1 WOWUP_NO_POPUPS=1 \
  bash "$SCRIPT" >"$ROOT/run9.log" 2>&1 &
pid=$!
for _ in $(seq 1 60); do grep -q "Schritt 2 von 6" "$STATE/setup.log" 2>/dev/null && break; sleep 0.5; done
sleep 1
kill -HUP -- "-$pid" 2>/dev/null   # like closing Konsole: every process of the window gets HUP
wait "$pid" 2>/dev/null
check "report written after the window was closed" grep -qE "^Ergebnis: FEHLER \(exit (129|141)\)$" "$REPORT"
check "and it still has the log up to that point" grep -q "Schritt 2 von 6" "$REPORT"
check "no leftover temporary files" bash -c "! ls -d '$STATE'/tmp.* '$STATE'/protokoll.tmp 2>/dev/null"

echo "== Test 10: only other WoW versions, no WoW: Forever"
rm -rf "$STEAM/steamapps/compatdata/3141592653/pfx/drive_c/Program Files (x86)/World of Warcraft/_forever_" \
       "$STEAM/steamapps/compatdata/2718281828"
run_setup "$SCRIPT" "$ROOT/run10.log"; rc=$?
check "setup stops with an error (exit $rc)" test "$rc" -eq 1
check "German error message shown" grep -q "Forever wurde auf diesem Steam Deck nicht gefunden" "$ROOT/run10.log"
check "error code shown" grep -q "Fehlercode: NO-FOREVER" "$ROOT/run10.log"
check "report says FEHLER and lists what was found" bash -c "grep -q '^Ergebnis: FEHLER (exit 1)$' '$REPORT' && grep -q '_retail_/Wow.exe' '$REPORT'"

echo "== Test 11: no World of Warcraft installed"
rm -rf "$STEAM" "$SD"/*
run_setup "$SCRIPT" "$ROOT/run11.log"; rc=$?
check "setup stops with an error (exit $rc)" test "$rc" -eq 1
check "German error message shown" grep -q "World of Warcraft wurde auf diesem Steam Deck nicht gefunden" "$ROOT/run11.log"
check "report on the desktop" grep -q "Fehlercode: NO-WOW" "$REPORT"

echo "== Test 12: the report receiver (the server side of the call home)"
check "receiver tests pass (tests/test-receiver.sh)" bash "$HERE/test-receiver.sh"

echo "== Test 13: the WoW-Helfer window"
check "WoW-Helfer tests pass (tests/test-helfer.sh)" bash "$HERE/test-helfer.sh"
check "the picture guide has every section the setup and the helper link to" \
  bash -c 'for id in wowup addons; do grep -q "id=.$id." "$1" || exit 1; done' _ "$SETUP_DIR/docs/index.html"
check "the guide needs no browser on the Deck: no download step, the line to paste instead" \
  bash -c "! grep -q 'WowUp-installieren.desktop' '$SETUP_DIR/docs/index.html' && grep -qF '$LINE' '$SETUP_DIR/docs/index.html'"

echo
echo "Passed: $PASS  Failed: $FAILED   (logs in $ROOT)"
[ "$FAILED" -eq 0 ]
