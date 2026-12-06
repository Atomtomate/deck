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
sed 's|^REPORT_URL="[^"$]*"|REPORT_URL=""|' "$REAL_SCRIPT" >"$SCRIPT"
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
check "report lists the selected game's AddOns folder" grep -q "AddOns (9): Questie, SpokenBossesAudio_deDE, " "$REPORT"
check "report lists earlier WowUp files" grep -q "Downloads/WowUp-2.25.5.AppImage" "$REPORT"
check "report shows the moved shortcuts" grep -q "Alte Verknüpfung beiseitegelegt: gearlever_wowup_ab12cd.desktop" "$REPORT"
check "no leftover temporary files" bash -c "! ls -d '$STATE'/tmp.* '$STATE'/icon.* '$STATE'/protokoll.tmp 2>/dev/null"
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

echo "== Test 2: running it again changes nothing"
run_setup "$SCRIPT" "$ROOT/run2.log"; rc=$?
check "second run finishes without error (exit $rc)" test "$rc" -eq 0
check "second run skips the download" grep -q "WowUp ist schon auf dem neuesten Stand" "$ROOT/run2.log"
check "second run skips the Spoken Manager download" grep -q "Spoken Manager ist schon auf dem neuesten Stand" "$ROOT/run2.log"
check "no duplicate installations" prefs_check 'len(inst) == 4 and len({i["id"] for i in inst}) == 4'
check "own shortcuts are not moved aside" test -x "$APPS/wowup.desktop" -a -x "$FAKE_HOME/Desktop/WowUp.desktop" -a -x "$APPS/spoken-manager.desktop" -a -x "$FAKE_HOME/Desktop/Spoken-Manager.desktop"
check "report still says OK" grep -q "^Ergebnis: OK$" "$REPORT"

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
run_with_popups() {  # run_with_popups <logfile> <kdialog exit code: 0 = guide button, 1 = OK>
  rm -f "$ROOT/kdialog.log" "$ROOT/xdg-open.log"
  env -i HOME="$FAKE_HOME" PATH="$STUBS:/usr/local/bin:/usr/bin:/bin" LANG=C.UTF-8 DISPLAY=:99 \
    STUB_LOG="$ROOT" KDIALOG_ANSWER="$2" \
    WOWUP_SEARCH_ROOTS="$FAKE_HOME:$SD" WOWUP_NO_START=1 WOWUP_NO_POPUPS=0 \
    bash "$SCRIPT" >"$1" 2>&1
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

echo "== Test 4: addon list for WowUp's Import"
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
run_setup "$SCRIPT" "$ROOT/run4.log"; rc=$?
check "setup with the addon list finishes (exit $rc)" test "$rc" -eq 0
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

echo "== Test 5: a second setup while one is running"
( exec 9>"$STATE/lock"; flock 9; sleep 8 ) &
sleep 1
run_setup "$SCRIPT" "$ROOT/run5.log"; rc=$?
wait
check "second setup stops politely (exit $rc)" test "$rc" -eq 0
check "it says the setup is already running" grep -q "läuft schon in einem anderen Fenster" "$ROOT/run5.log"
check "settings untouched by the second setup" prefs_check 'len(inst) == 4'
check "report of the first setup not overwritten" grep -q "^Ergebnis: OK$" "$REPORT"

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
env -i HOME="$FAKE_HOME" PATH="/usr/bin:/bin" "$FAKE_HOME/Applications/wowup-start.sh"
sleep 3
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
sleep 3
check "once everything is there: one last status report saying so" bash -c "grep -q 'Ergebnis: alles da' '$INBOX/$device/'*_status_ok.txt"
check "and no more status reports after that" test ! -e "$STATE/spoken-pending"
printf '#!/bin/sh\nexit 1\n' >"$FAKE_HOME/Applications/WowUp.AppImage"
env -i HOME="$FAKE_HOME" PATH="/usr/bin:/bin" "$FAKE_HOME/Applications/wowup-start.sh"
sleep 3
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
check "the guide's download button is the launcher of the newest release" \
  grep -q 'href="https://github.com/Atomtomate/deck/releases/latest/download/WowUp-installieren.desktop"' "$SETUP_DIR/docs/index.html"

echo
echo "Passed: $PASS  Failed: $FAILED   (logs in $ROOT)"
[ "$FAILED" -eq 0 ]
