#!/usr/bin/env bash
#
# WowUp setup for the Steam Deck (SteamOS desktop mode). Started by docs/go (a line the player
# pastes into Konsole), by the launcher or by the WoW-Helfer, it shows its steps in a progress
# window (kdialog); started in a terminal without WOWUP_GUI=1, it prints them there.
#
# Runs from start to end without asking for anything:
#   1. finds World of Warcraft (Proton/Wine prefixes in the home folder or on the SD card)
#   2. downloads the AppImages of WowUp and of the Spoken Manager from GitHub and checks their
#      checksums
#   3. tells WowUp where WoW is (the most recently played WoW: Forever is selected), turns on
#      automatic addon updates, sets WowUp's language to German, its window to maximized and
#      closing the window to quit WowUp (so it behaves in Steam's Game Mode)
#   4. German voices: sets up the Spoken Manager (German, automatic updates, starts hidden at
#      every desktop login) and puts empty folders for the German voice packs into WoW:
#      Forever's AddOns folder; the Manager then installs Spoken and those packs by itself.
#      Installs the addons (ADDONS_JSON below) into every WoW: Forever it found: each from its
#      author's newest release (GitHub, WowInterface), else from a copy on the helper's server.
#      An addon that someone else installed or updated (WowUp, the player) is left alone.
#      Also unpacks the bundled addons (BUNDLE_JSON below).
#   5. adds WowUp, the Spoken Manager and the WoW-Helfer (a window with big buttons:
#      take over the addons, picture guide, repair, ask for help) to the desktop and the app menu
#   6. starts both, checks that WowUp really started and read its settings and shows the
#      remaining steps in a window. Only if an addon is still missing, the addon list goes on
#      the clipboard for WowUp's Import feature (ADDON_IMPORT_JSON below).
#
# Design rule: only four things may stop the setup: no WoW: Forever found, WowUp's download
# failed, WowUp's settings could not be written, or WowUp crashes when started. Problems with
# the German voices or a bundled addon do not stop it (WowUp is still useful): they become a
# "Hinweis" in the final message and in the report, which goes home. Everything else (icon,
# clipboard, start check, lock, tidying up an earlier attempt) is best effort and can never
# make the setup fail.
#
# An earlier attempt is fine: existing WowUp settings are kept (with a backup), and old WowUp
# shortcuts are moved aside so only one "WowUp" is left. Running it again redoes nothing that
# is already right: WowUp and the Spoken Manager are closed only if their settings really need
# a change (they would overwrite them), AppImages and addons are downloaded only when a newer
# version exists, and an app that is already open is not started a second time.
#
# Self-update: the setup leaves ~/.local/share/wowup-setup/self-update.sh behind. It runs at
# every desktop login and every start of WowUp or the Spoken Manager, and acts at most every
# 6 hours: it downloads the newest release's install-wowup.sh (SETUP_URL) and, if that differs
# from the version that last ran here completely, runs it once without any window
# (WOWUP_AUTO_UPDATE=1). Otherwise the installed version runs that way once a week (once a day
# while an addon is missing or something had to wait), so the addons get their updates. Such a
# run never closes a running WowUp or Spoken Manager (that part waits for the next run), never
# asks anything and sends its report home like any run. A release that fails three times is
# not tried again. Its log: ~/.local/share/wowup-setup/update.log.
#
# Everything the player sees is in German. Every run, successful or not, ends with
# WowUp-Protokoll.txt on the desktop: the full log plus the details needed to find a problem
# from afar. Failures also show a German message with a short error code. Safe to run again.
# Writes only inside the home folder and never uses sudo.
#
# Call home: if REPORT_URL is set, every setup run sends its WowUp-Protokoll.txt there, and the
# start helper sends a report whenever WowUp or the Spoken Manager cannot start. Until all
# German voice packs have arrived, each start (WowUp, or the Manager at desktop login) also
# sends a short status report. A report that cannot be sent (no internet) waits in
# ~/.local/share/wowup-setup/outbox and goes out on the next setup run or start.
# What the server receives:
#   POST <REPORT_URL>
#   Content-Type: text/plain; charset=utf-8   body: the report text
#   X-WowUp-Report: <YYYYmmdd-HHMMSS>_<setup|start|status|update>_<ok|warn|error>.txt
#   X-WowUp-Device: a random ID made once per device (no personal data), to tell devices apart
#   Authorization: Bearer <REPORT_TOKEN>      only if REPORT_TOKEN is set
# Any 2xx answer counts as delivered. server/receiver.py is the server side (see server/README.md).
#
# Overrides for testing (environment variables):
#   WOWUP_SEARCH_ROOTS  folders to search for WoW, separated by ":" (default: home folder and SD cards)
#   WOWUP_NO_START=1    do not start WowUp at the end (also skips the start check)
#   WOWUP_NO_POPUPS=1   show messages in the terminal only
#   WOWUP_REPORT_URL    send reports here instead of REPORT_URL
#   WOWUP_AUTO_UPDATE=1 the self-update's mode: no windows, no start, never closes a running app
#   WOWUP_SETUP_URL     where the self-update looks for new releases (instead of SETUP_URL)
#   WOWUP_GITHUB_API, WOWUP_WOWI_API, WOWUP_ADDON_MIRROR (empty: no copies)
#                       where the addons come from (see ADDONS_JSON)
#   WOWUP_RETRY_SLEEP   seconds before a failed download is tried again
#   WOWUP_STEAM_ROOT, WOWUP_UNINSTALL_WAIT, WOWUP_STEAM_CLOSE_WAIT, WOWUP_STEAM_PROC
#   WOWUP_OS_RELEASE, WOWUP_FLATPAK_SYSTEM_DIR   whether a browser opens (see BROWSER_APPS)
#                       freeing space (see the settings below)

set -uo pipefail

# =============================================================================
# Addon list for WowUp's Import feature (Meine Addons > ⋮ > Addons importieren/exportieren): the
# fallback for addons the setup could not install itself (ADDONS_JSON below).
# This is WowUp export data. Wago addons are listed by their Wago addon ID, e.g.
#   {"name": "Questie", "provider_name": "Wago", "id": "<Wago addon ID>"}
# Leave "addons" empty to skip the addon step. Leave Spoken out: the Spoken Manager handles it.
# GitHub addons are listed as "owner/repo"; WowUp takes the release whose release.json lists
# the "forever" flavor (or a zip named *-forever.zip). Provider names: "Wago", "GitHub".
# The set (see notes/addons.md, Core): Questie (quests on map and minimap; the Wago
# release includes QuestieDB), Pawn (upgrade arrows), Baganator + Syndicator (one bag window;
# Baganator needs Syndicator), TomTom (coordinates, waypoint arrow), GTFO (warning sound when
# standing in fire), Dialogue UI (big, readable quest text; Spoken has a mode for it),
# What's Training? (which spells to buy at the trainer), Dejunk (sells junk and repairs at
# vendors; switched on once with /dejunk) and MinimapButtonButton (gathers the addons' minimap
# buttons into one). The last two stand in for Leatrix Plus, which is CurseForge-only and
# "All Rights Reserved", so it cannot be bundled or updated by WowUp.
# =============================================================================
ADDON_IMPORT_JSON=$(cat <<'JSON'
{
  "client_type": "Forever",
  "addons": [
    {"name": "Questie", "provider_name": "Wago", "id": "qv634BKb"},
    {"name": "Pawn", "provider_name": "Wago", "id": "R4N2k46L"},
    {"name": "Baganator", "provider_name": "Wago", "id": "4N2kdZ6L"},
    {"name": "Syndicator", "provider_name": "Wago", "id": "EGPevkN1"},
    {"name": "TomTom", "provider_name": "Wago", "id": "Rn6VaONd"},
    {"name": "GTFO", "provider_name": "Wago", "id": "PANz0MK4"},
    {"name": "DialogueUI", "provider_name": "Wago", "id": "bGoMjq60"},
    {"name": "What's Training?", "provider_name": "GitHub", "id": "fusionpit/WhatsTraining"},
    {"name": "Dejunk", "provider_name": "Wago", "id": "e56nlDG9"},
    {"name": "MinimapButtonButton", "provider_name": "Wago", "id": "pkNM4QGz"}
  ]
}
JSON
)

# =============================================================================
# Addons the setup installs itself: the same set as above (notes/addons.md), into every WoW:
# Forever it finds. Per addon: its folders (the first one's .toc must name WoW: Forever's
# interface number, 16001) and its sources, tried in this order until one works:
#   {"github": "owner/repo"}   the newest GitHub release: the zip its release.json lists for the
#                              "forever" flavor, else the zip matching "asset" (a regex), else
#                              the only *-forever.zip or *-camelot.zip, else the only zip
#   {"wowi": <id>}             WowInterface's file <id> (its md5 checksum is checked)
#   {"mirror": "<name>.zip"}   a copy on the helper's server (ADDON_MIRROR; server/README.md),
#                              which gives it only to known devices. A copy only fills a gap:
#                              it never replaces an installed addon.
# An addon is updated only while it is still the version this setup installed: once WowUp or
# the player updated or replaced it, it is left alone. One the setup installed that has gone
# missing is installed again. STATE_DIR/addons-installed.json records what it installed.
# Baganator, Syndicator and MinimapButtonButton are only on CurseForge and Wago (All Rights
# Reserved), so they come from the copy only.
# =============================================================================
ADDONS_JSON=$(cat <<'JSON'
[
  {"name": "Questie", "folders": ["Questie", "QuestieDB"], "sources": [{"github": "Questie/Questie"}, {"mirror": "questie.zip"}]},
  {"name": "Pawn", "folders": ["Pawn"], "sources": [{"github": "VgerMods/Pawn", "asset": "-Forever\\.zip$"}, {"wowi": 7296}, {"mirror": "pawn.zip"}]},
  {"name": "Baganator", "folders": ["Baganator"], "sources": [{"mirror": "baganator.zip"}]},
  {"name": "Syndicator", "folders": ["Syndicator"], "sources": [{"mirror": "syndicator.zip"}]},
  {"name": "TomTom", "folders": ["TomTom"], "sources": [{"wowi": 7032}, {"mirror": "tomtom.zip"}]},
  {"name": "GTFO", "folders": ["GTFO"], "sources": [{"wowi": 17996}, {"mirror": "gtfo.zip"}]},
  {"name": "Dialogue UI", "folders": ["DialogueUI"], "sources": [{"github": "Peterodox/YUI-Dialogue"}, {"mirror": "dialogueui.zip"}]},
  {"name": "What's Training?", "folders": ["WhatsTraining"], "sources": [{"github": "fusionpit/WhatsTraining"}, {"wowi": 25031}, {"mirror": "whatstraining.zip"}]},
  {"name": "Dejunk", "folders": ["Dejunk"], "sources": [{"github": "moody/Dejunk"}, {"wowi": 25313}, {"mirror": "dejunk.zip"}]},
  {"name": "MinimapButtonButton", "folders": ["MinimapButtonButton"], "sources": [{"mirror": "minimapbuttonbutton.zip"}]}
]
JSON
)

# =============================================================================
# Bundled addons: the ones WowUp cannot install (the group's own addon, CurseForge-only
# addons). Each entry is a zip file at a fixed https URL whose top folders are addon folders
# (each with a .toc file directly inside), the way addon release zips are built:
#   {"name": "Forever Friends", "url": "https://.../ForeverFriends.zip", "sha256": ""}
# They are unpacked into WoW: Forever's AddOns folder; a folder of the same name is replaced
# (the old one is kept in Interface/wowup-setup-backup). Every setup run installs them anew,
# so a URL that always points to the newest release (GitHub: .../releases/latest/download/x.zip)
# updates them whenever the setup runs. "sha256" (from `sha256sum x.zip`) pins one exact file;
# leave it empty for such a "latest" URL. A failed download only becomes a "Hinweis".
# =============================================================================
BUNDLE_JSON=$(cat <<'JSON'
[]
JSON
)

# =============================================================================
# Settings
# =============================================================================
SETUP_VERSION="2026-12-06 (deck-v5)"   # shown in WowUp-Protokoll.txt, to tell which version ran
WOWUP_REPO="WowUp/WowUp"
WOWUP_PINNED_VERSION=""   # e.g. "2.25.5" to install exactly that release; empty = newest release
WOWUP_LANGUAGE="de"
MIN_FREE_KB=1000000       # both AppImages, a temporary copy and some room to spare
# When space is short, the setup offers to uninstall one or two big Steam games on that drive
# (they can be installed again from the library). With Steam open, Steam uninstalls the game
# after its own question. If it has not done so after UNINSTALL_WAIT, or Steam is not open, the
# setup deletes the game itself: Steam is closed first (so it cannot keep the game in its list),
# then the manifest and the game folder go; Proton saves (compatdata) stay. Steam reopens after.
STEAM_ROOT="${WOWUP_STEAM_ROOT:-$HOME/.local/share/Steam}"
UNINSTALL_WAIT="${WOWUP_UNINSTALL_WAIT:-90}"       # seconds to wait for Steam to uninstall a game
STEAM_CLOSE_WAIT="${WOWUP_STEAM_CLOSE_WAIT:-30}"   # seconds Steam gets to close by itself
STEAM_PROC="${WOWUP_STEAM_PROC:-steam}"            # the Steam client's process name
STEAM_CLOSED=0                                     # 1 while the setup has Steam closed
# Spoken Manager: its electron-builder update feed (a GitHub release that always has the newest)
SPOKEN_FEED="https://github.com/rusty-key/spoken-wow/releases/download/manager-latest"
SPOKEN_API="https://api.github.com/repos/rusty-key/spoken-wow/releases/tags/manager-latest"
# The German voice packs (folder names in the Manager's pack index), about 2.7 GB together.
# Both factions' quest packs, since the setup cannot know which faction he plays.
SPOKEN_PACKS="SpokenQuestsAudioShared_deDE SpokenQuestsAudioAlliance_deDE SpokenQuestsAudioHorde_deDE SpokenQuestsAudioGossip_deDE SpokenPlacesAudio_deDE SpokenReadablesAudio_deDE SpokenBossesAudio_deDE"
SPOKEN_MIN_FREE_KB=3500000   # free space the packs need on the drive with WoW (home or SD card)
# Call home (see the top of this file). Empty = reports stay on the device only.
REPORT_URL="https://78.46.228.140.sslip.io/deck-report"   # server/receiver.py beside the Forever Friends hub
REPORT_TOKEN="BWnN04RttwtrKMxJqg8TxRbwORBTC-cy"   # readable here, so it only keeps out random noise
REPORT_URL="${WOWUP_REPORT_URL:-$REPORT_URL}"
REPORT_TOKEN="${WOWUP_REPORT_TOKEN:-$REPORT_TOKEN}"
# Copies of the addons (ADDONS_JSON "mirror"): the same server, for known devices only
ADDON_MIRROR="${WOWUP_ADDON_MIRROR-${REPORT_URL:+${REPORT_URL%/}/files}}"
# Self-update (see the top of this file): where the newest release's setup is
SETUP_URL="${WOWUP_SETUP_URL:-https://github.com/Atomtomate/deck/releases/latest/download/install-wowup.sh}"
AUTO="${WOWUP_AUTO_UPDATE:-0}"

# The picture guide (docs/index.html in this repository, on GitHub Pages); its sections have ids
GUIDE_URL="https://atomtomate.github.io/deck/"
# A browser that really opens: on SteamOS the Firefox icon is only a stand-in that first asks to
# install Firefox in Discover, so there only installed browser apps (Flatpak) count. Without
# one, the guide's buttons point to the guide on the phone instead.
OS_RELEASE="${WOWUP_OS_RELEASE:-/etc/os-release}"
FLATPAK_SYSTEM_DIR="${WOWUP_FLATPAK_SYSTEM_DIR:-/var/lib/flatpak}"
BROWSER_APPS="org.mozilla.firefox com.google.Chrome org.chromium.Chromium com.microsoft.Edge com.brave.Browser com.vivaldi.Vivaldi com.opera.Opera io.gitlab.librewolf-community org.kde.falkon org.gnome.Epiphany"

INSTALL_DIR="$HOME/Applications"
APPIMAGE="$INSTALL_DIR/WowUp.AppImage"
LAUNCHER="$INSTALL_DIR/wowup-start.sh"
STATE_DIR="$HOME/.local/share/wowup-setup"
LOG="$STATE_DIR/setup.log"
START_LOG="$STATE_DIR/start.log"
START_FAILED_MARKER="$STATE_DIR/start-failed"
PY="$STATE_DIR/helper.py"
SENDER="$STATE_DIR/send-reports.sh"
OUTBOX="$STATE_DIR/outbox"
WOWUP_CONFIG_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/WowUp"
APPS_DIR="$HOME/.local/share/applications"
MENU_ENTRY="$APPS_DIR/wowup.desktop"
DESKTOP_DIR="$(xdg-user-dir DESKTOP 2>/dev/null || true)"
if [ -z "$DESKTOP_DIR" ] || [ "$DESKTOP_DIR" = "$HOME" ]; then
  DESKTOP_DIR="$HOME/Desktop"
fi
REPORT_FILE="$DESKTOP_DIR/WowUp-Protokoll.txt"
OLD_SHORTCUTS_DIR="$STATE_DIR/alte-verknuepfungen"
ADDON_FILE="$STATE_DIR/addon-liste.txt"
ADDON_DESKTOP_FILE="$DESKTOP_DIR/WowUp-Addonliste.txt"
SPOKEN_APPIMAGE="$INSTALL_DIR/Spoken-Manager.AppImage"   # no version in the name: the Manager updates this file in place
SPOKEN_LAUNCHER="$INSTALL_DIR/spoken-start.sh"
SPOKEN_START_LOG="$STATE_DIR/spoken-start.log"
SPOKEN_START_FAILED_MARKER="$STATE_DIR/spoken-start-failed"
SPOKEN_CONFIG_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/Spoken Manager"
SPOKEN_INFO="$STATE_DIR/spoken.json"   # where the packs go, for status reports
SPOKEN_MENU_ENTRY="$APPS_DIR/spoken-manager.desktop"
# The WoW-Helfer window: helfer/wowup-helfer.sh in the repository, embedded in write_helfer
HELFER="$INSTALL_DIR/wowup-helfer.sh"
HELFER_MENU_ENTRY="$APPS_DIR/wowup-helfer.desktop"
AUTOSTART_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/autostart"
SPOKEN_AUTOSTART="$AUTOSTART_DIR/wowup-setup-spoken-manager.desktop"
UPDATER="$STATE_DIR/self-update.sh"
UPDATE_AUTOSTART="$AUTOSTART_DIR/wowup-setup-update.desktop"
INSTALLED_SETUP="$STATE_DIR/installed-setup.sh"   # the version that last ran here completely
ADDON_STATE="$STATE_DIR/addons-installed.json"
AUTO_MARKER="$STATE_DIR/auto-running"

# =============================================================================
# Messages for the player (German)
# =============================================================================
T_TITLE="WowUp-Einrichtung"
T_STEP1="Schritt 1 von 6: World of Warcraft wird gesucht (das kann etwa eine Minute dauern) …"
T_FOUND="Gefunden:"
T_STEP2="Schritt 2 von 6: WowUp und der Spoken Manager (für die deutschen Stimmen) werden heruntergeladen …"
T_UP_TO_DATE="WowUp ist schon auf dem neuesten Stand."
T_SPOKEN_UP_TO_DATE="Der Spoken Manager ist schon auf dem neuesten Stand."
T_RETRY="Die Verbindung hat nicht geklappt, neuer Versuch …"
T_STEP3="Schritt 3 von 6: WowUp wird mit World of Warcraft verbunden …"
T_CLOSING="WowUp ist gerade geöffnet und wird kurz geschlossen."
T_SPOKEN_CLOSING="Der Spoken Manager ist gerade geöffnet und wird kurz geschlossen."
T_STEP4="Schritt 4 von 6: Deutsche Stimmen und weitere Addons werden eingerichtet …"
T_BUNDLE_OK="Addon installiert:"
T_ADDONS_INSTALLING="Addons werden installiert (das kann ein paar Minuten dauern) …"
T_ADDON_SAME="schon auf dem neuesten Stand"
T_WOWUP_KNOWN="WowUp ist schon richtig eingerichtet."
T_SPOKEN_KNOWN="Der Spoken Manager ist schon richtig eingerichtet."
T_RUNNING_LATER="(%s ist gerade geöffnet; das wird bei der nächsten Aktualisierung erledigt)"
T_ALREADY_RUNNING="%s läuft schon."
T_WAIT_AUTO="Die automatische Aktualisierung läuft gerade. Die Einrichtung startet, sobald sie fertig ist …"
T_STEP5="Schritt 5 von 6: Verknüpfungen werden angelegt …"
T_OLD_SHORTCUT="Alte Verknüpfung beiseitegelegt:"
T_STEP6="Schritt 6 von 6: WowUp und der Spoken Manager werden gestartet …"
T_START_OK="WowUp läuft."
T_SPOKEN_START_OK="Der Spoken Manager läuft."
T_CLOSE_WINDOW="Fertig! Dieses schwarze Fenster kannst du schließen, sobald du die Schritte oben erledigt hast."

T_STARTING="Die Einrichtung startet …"
T_SPACE_FOR_SETUP="Für die Einrichtung ist auf dem Steam Deck zu wenig Platz frei"
T_SPACE_FOR_VOICES="Für die deutschen Stimmen ist auf dem Laufwerk mit World of Warcraft zu wenig Platz frei"
T_SPACE_FREE_NEED=" (frei: %s, gebraucht: %s)."
T_SPACE_ASK="\n\nDu kannst dafür ein oder zwei Spiele deinstallieren. Du kannst sie später jederzeit wieder aus deiner Steam-Bibliothek installieren.\n\nKlicke die Spiele an, die weg dürfen (sie werden dann farbig markiert), und danach auf „OK“."
T_GAME_LAST="zuletzt gespielt %s"
T_GAME_NEVER="nie gespielt"
T_GAME_CLOUD="Spielstände in der Steam Cloud"
T_SPACE_LOW="Zu wenig Platz frei: %s frei, gebraucht werden %s."
T_SPACE_STEAM="Steam fragt jetzt, ob „%s“ deinstalliert werden soll.\nBitte dort auf „Deinstallieren“ klicken."
T_SPACE_GONE="Deinstalliert, um Platz zu schaffen: %s (Steam-App %s)"
T_SPACE_SELF="Steam hat „%s“ nicht deinstalliert.\nDie Einrichtung schließt Steam kurz und löscht das Spiel selbst."
T_SPACE_DELETING="„%s“ wird gelöscht …"
T_SPACE_DELETED="Gelöscht, um Platz zu schaffen: %s (Steam-App %s; Steam zeigt das Spiel jetzt als nicht installiert)"
T_SPACE_NOT_GONE="„%s“ konnte nicht gelöscht werden."
T_STEAM_NOT_CLOSED="Steam ließ sich nicht schließen, deshalb wurde „%s“ nicht gelöscht."
T_SPACE_IN_STEAM="„%s“ wurde nicht deinstalliert. (Die Einrichtung läuft aus Steam heraus und schließt Steam deshalb nicht.)"
T_SPACE_NO_GAMES="Auf diesem Laufwerk gibt es keine Steam-Spiele, die deinstalliert werden könnten."
T_SPACE_DECLINED="Kein Spiel zum Deinstallieren ausgewählt."
T_ERR_RUNNING="Die Einrichtung läuft schon in einem anderen Fenster.\n\nBitte warte, bis sie dort fertig ist."
T_ERR_ROOT="Bitte starte die Einrichtung ganz normal per Doppelklick, nicht als Administrator."
T_ERR_TOOLS="Auf diesem Gerät fehlen Programme, die die Einrichtung braucht (curl und python3)."
T_ERR_SPACE="Auf dem Steam Deck ist zu wenig Speicherplatz frei.\n\nBitte mach mindestens 1 GB frei (zum Beispiel, indem du ein Spiel löschst, das du nicht mehr spielst) und starte die Einrichtung dann noch einmal."
T_ERR_NO_WOW="World of Warcraft wurde auf diesem Steam Deck nicht gefunden.\n\nFalls das Spiel auf der SD-Karte installiert ist: Steck sie ein. Starte World of Warcraft einmal ganz normal, beende es wieder und starte dann diese Einrichtung noch einmal."
T_ERR_NO_FOREVER="World of Warcraft: Forever wurde auf diesem Steam Deck nicht gefunden (nur andere WoW-Versionen).\n\nFalls das Spiel auf der SD-Karte installiert ist: Steck sie ein. Starte World of Warcraft: Forever einmal ganz normal, beende es wieder und starte dann diese Einrichtung noch einmal."
T_ERR_DOWNLOAD="WowUp konnte nicht heruntergeladen werden.\n\nBitte prüfe, ob das Steam Deck mit dem Internet verbunden ist, und starte die Einrichtung noch einmal."
T_ERR_CHECKSUM="Der Download von WowUp war fehlerhaft.\n\nBitte starte die Einrichtung noch einmal."
T_ERR_SETUP="WowUp konnte nicht eingerichtet werden."
T_ERR_START="WowUp wurde installiert, startet aber nicht richtig."
T_REPORT="\n\nAuf dem Desktop liegt jetzt die Datei „WowUp-Protokoll.txt“. Bitte schick sie (oder ein Foto dieser Meldung) an die Person, von der du diese Einrichtung bekommen hast."
T_REPORT_SENT="\n\nEin Bericht über das Problem wurde automatisch an die Person geschickt, von der du diese Einrichtung bekommen hast. Sag ihr am besten kurz Bescheid."
T_REPORT_QUEUED="\n\nEin Bericht über das Problem wird automatisch an die Person geschickt, von der du diese Einrichtung bekommen hast, sobald das Steam Deck mit dem Internet verbunden ist. Sag ihr am besten kurz Bescheid."
T_WARN_SPOKEN_DL="Achtung: Der Spoken Manager für die deutschen Stimmen konnte nicht heruntergeladen werden. WowUp funktioniert trotzdem. Bitte starte die Einrichtung später noch einmal."
T_WARN_SPOKEN_SETUP="Achtung: Die deutschen Stimmen konnten nicht vollständig eingerichtet werden."
T_WARN_SPOKEN_START="Achtung: Der Spoken Manager für die deutschen Stimmen startet nicht richtig."
T_WARN_SPOKEN_SPACE="Achtung: Für die deutschen Stimmen ist auf dem Laufwerk mit World of Warcraft zu wenig Platz frei (gebraucht werden etwa 3 GB). Bitte mach Platz frei, zum Beispiel, indem du ein Spiel löschst, das du nicht mehr spielst. Danach lädt der Spoken Manager die Stimmen von selbst, sobald du das nächste Mal in den Desktop-Modus wechselst."
T_WARN_HELFER="Achtung: Der WoW-Helfer konnte nicht eingerichtet werden. WowUp funktioniert trotzdem."
T_WARN_BUNDLE="Achtung: Dieses Addon konnte nicht installiert werden (bitte starte die Einrichtung später noch einmal):"
T_WARN_ADDONS="Achtung: Diese Addons fehlen noch (die Einrichtung versucht es später von selbst noch einmal):"
T_WARN_UPDATER="Achtung: Die automatische Aktualisierung konnte nicht eingerichtet werden. Alles andere funktioniert."
T_WARN_REPORT="\n\nDie Person, von der du diese Einrichtung bekommen hast, bekommt darüber automatisch einen Bericht."
T_WARN_REPORT_LOCAL="\n\nBitte schick die Datei „WowUp-Protokoll.txt“ vom Desktop an die Person, von der du diese Einrichtung bekommen hast."

T_DONE="WowUp ist installiert und mit World of Warcraft verbunden."
T_FIRST_RUN="\n\nIn WowUp: „Bestätigen“ klicken, dann im Wago-Fenster den blauen Knopf „Accept“."
T_IMPORT="\n\nAddons übernehmen (die Liste ist schon kopiert):\n⋮ oben rechts → „Addons importieren/exportieren“ → „Import“ → „Einfügen“ → „Import“ → „Installieren“."
T_IMPORT_FALLBACK="\n\nKlappt „Einfügen“ nicht: auf dem Desktop den „WoW-Helfer“ öffnen → „Addons in WowUp übernehmen“."
T_ADDONS_DONE="\n\nDie Addons sind installiert und laden mit dem Spiel. Sie bleiben von selbst aktuell."
T_SPOKEN="\n\nDie deutschen Stimmen laden jetzt von selbst (etwa eine Stunde). Bitte so lange im Desktop-Modus bleiben."
T_GUIDE_BUTTON="Anleitung mit Bildern"
T_GUIDE_PHONE="\n\nBilder dazu: in der Anleitung auf dem Handy, ab Schritt 4."

# =============================================================================
# Helpers
# =============================================================================
say()  { printf '\n==> %b\n' "$1"; progress_step "$1"; }
info() { printf '    %b\n' "$1"; }

# popup <info|error> <text>: a window the player has to click away; terminal only if there is no display
popup() {
  local kind="$1" text
  text="$(printf '%b' "$2")"
  [ "${WOWUP_NO_POPUPS:-0}" = 1 ] && return 0
  [ -n "${DISPLAY:-}${WAYLAND_DISPLAY:-}" ] || return 0
  if command -v kdialog >/dev/null 2>&1; then
    if [ "$kind" = error ]; then
      kdialog --title "$T_TITLE" --error "$text" >/dev/null 2>&1 9>&-
    else
      kdialog --title "$T_TITLE" --msgbox "$text" >/dev/null 2>&1 9>&-
    fi
  elif command -v zenity >/dev/null 2>&1; then
    # zenity reads Pango markup, so escape it
    text="${text//&/&amp;}"; text="${text//</&lt;}"; text="${text//>/&gt;}"
    if [ "$kind" = error ]; then
      zenity --error --title "$T_TITLE" --no-wrap --text "$text" >/dev/null 2>&1 9>&-
    else
      zenity --info --title "$T_TITLE" --no-wrap --text "$text" >/dev/null 2>&1 9>&-
    fi
  fi
  return 0
}

# have_browser: 0 if a web browser really opens on this device (see BROWSER_APPS above)
have_browser() {
  local a
  command -v xdg-open >/dev/null 2>&1 || return 1
  for a in $BROWSER_APPS; do
    if [ -d "$HOME/.local/share/flatpak/app/$a" ] || [ -d "$FLATPAK_SYSTEM_DIR/app/$a" ]; then
      return 0
    fi
  done
  grep -qs '^ID="\{0,1\}steamos' "$OS_RELEASE" && return 1
  return 0
}

# open_guide [section id]: the picture guide in the browser, without waiting for it
open_guide() {
  command -v xdg-open >/dev/null 2>&1 || return 0
  (xdg-open "$GUIDE_URL${1:+#$1}" >/dev/null 2>&1 9>&- &)
}

# popup_guide <text> <section id>: like "popup info", with a second button that opens the
# picture guide at that section (without a browser: a line pointing to the guide on the phone)
popup_guide() {
  local text
  if ! have_browser; then
    popup info "$1$T_GUIDE_PHONE"
    return 0
  fi
  text="$(printf '%b' "$1")"
  [ "${WOWUP_NO_POPUPS:-0}" = 1 ] && return 0
  [ -n "${DISPLAY:-}${WAYLAND_DISPLAY:-}" ] || return 0
  if command -v kdialog >/dev/null 2>&1; then
    kdialog --title "$T_TITLE" --yes-label "$T_GUIDE_BUTTON" --no-label "OK" --yesno "$text" \
      >/dev/null 2>&1 9>&- || return 0
  elif command -v zenity >/dev/null 2>&1; then
    text="${text//&/&amp;}"; text="${text//</&lt;}"; text="${text//>/&gt;}"
    zenity --question --title "$T_TITLE" --no-wrap --ok-label "$T_GUIDE_BUTTON" --cancel-label "OK" \
      --text "$text" >/dev/null 2>&1 9>&- || return 0
  else
    return 0
  fi
  open_guide "$2"
}

# --- Progress window (the launcher starts the setup without a terminal) --------------------
# kdialog's progress window, driven over D-Bus. PROGRESS is its "<bus name> <object path>".
# Every call is best effort and short: if the window is gone, the setup just goes on.
PROGRESS=""
progress_open() {
  [ "${GUI:-0}" = 1 ] || return 0
  PROGRESS="$(kdialog --title "$T_TITLE" --progressbar "$(printf '%b' "$1")" 6 2>/dev/null 9>&-)" || PROGRESS=""
  case "$PROGRESS" in *" /"*) ;; *) PROGRESS="" ;; esac
  progress_call org.kde.kdialog.ProgressDialog.showCancelButton boolean:false
}
progress_call() {  # progress_call <dbus-send arguments after the object path...>
  [ -n "$PROGRESS" ] || return 0
  timeout 5 dbus-send --session --print-reply --dest="${PROGRESS%% *}" "${PROGRESS#* }" "$@" \
    >/dev/null 2>&1 9>&- || true
}
progress_text() { progress_call org.kde.kdialog.ProgressDialog.setLabelText "string:$1"; }
progress_value() {
  progress_call org.freedesktop.DBus.Properties.Set string:org.kde.kdialog.ProgressDialog string:value "variant:int32:$1"
}
progress_close() { progress_call org.kde.kdialog.ProgressDialog.close; PROGRESS=""; }
progress_step() {  # from say(): "Schritt N von 6: …" moves the bar to N-1 of 6 and shows the text
  [ -n "$PROGRESS" ] || return 0
  local text
  text="$(printf '%b' "$1")"
  case "$text" in
    "Schritt "[1-6]" von 6: "*)
      progress_value "$(( ${text:8:1} - 1 ))"
      text="${text:0:15}"$'\n'"${text:17}" ;;
  esac
  progress_text "$text"
}

# --- Freeing space: uninstall one or two Steam games -------------------------------------
free_kb()  { df -Pk "$1" 2>/dev/null | awk 'NR==2 {print $4}'; }
mount_of() { df -Pk "$1" 2>/dev/null | awk 'NR==2 {print $6}'; }
gb() { awk -v k="$1" 'BEGIN { printf "%.1f GB", k / 1048576 }' | tr . ,; }
can_ask() {
  [ "${WOWUP_NO_POPUPS:-0}" != 1 ] && [ -n "${DISPLAY:-}${WAYLAND_DISPLAY:-}" ] &&
    { command -v kdialog >/dev/null 2>&1 || command -v zenity >/dev/null 2>&1; }
}

# pick_games <question> <games tsv>: the player picks games (kdialog: a click highlights a line,
# zenity: tick boxes); prints the chosen appids, one per line. Fails on "Abbrechen" or a closed window.
pick_games() {
  local id name kb last cloud label k=() z=()
  while IFS=$'\t' read -r id name kb last cloud _; do
    label="$name – $(gb "$kb"), "
    if [ "${last:-0}" -gt 0 ] 2>/dev/null; then
      label="$label$(printf "$T_GAME_LAST" "$(date -d "@$last" '+%m.%Y')")"
    else
      label="$label$T_GAME_NEVER"
    fi
    [ "$cloud" = 1 ] && label="$label, $T_GAME_CLOUD"
    k+=("$id" "$label" off)
    z+=(FALSE "$id" "$label")
  done <"$2"
  if command -v kdialog >/dev/null 2>&1; then
    # (kdialog keeps its own OK/Abbrechen buttons here, so the question says what OK does)
    kdialog --title "$T_TITLE" --geometry 820x480 --separate-output --checklist "$(printf '%b' "$1")" \
      "${k[@]}" 2>/dev/null 9>&-
  else
    zenity --list --checklist --title "$T_TITLE" --width 820 --height 480 --text "$(printf '%b' "$1")" \
      --column "" --column Nr --column Spiel \
      --hide-column 2 --print-column 2 --separator $'\n' "${z[@]}" 2>/dev/null 9>&-
  fi
}

# The Steam client's processes of this user, and its steam.sh wrapper (read from /proc, so no
# extra tool is needed)
steam_pids() {
  local d c
  for d in /proc/[0-9]*; do
    [ -O "$d" ] || continue
    read -r c 2>/dev/null <"$d/comm" || continue
    case "$c" in "$STEAM_PROC"|"$STEAM_PROC.sh") echo "${d#/proc/}" ;; esac
  done
  return 0
}
steam_running() { [ -n "$(steam_pids)" ]; }

# The setup was started from inside Steam (a shortcut, or Game Mode): closing Steam would end it
started_from_steam() { [ -n "${SteamGameId:-}${SteamAppId:-}" ] || [ "${XDG_CURRENT_DESKTOP:-}" = gamescope ]; }

# steam_bg <args>: runs the steam command in the background in its own process group, so
# end_steam_helpers can stop it (a request still starting up could otherwise open a new Steam)
STEAM_HELPERS=""
steam_bg() {
  if command -v setsid >/dev/null 2>&1; then
    setsid steam "$@" >/dev/null 2>&1 </dev/null 9>&- &
  else
    steam "$@" >/dev/null 2>&1 </dev/null 9>&- &
  fi
  STEAM_HELPERS="$STEAM_HELPERS $!"
}
end_steam_helpers() {
  local p
  for p in $STEAM_HELPERS; do
    kill -KILL -- "-$p" 2>/dev/null || kill -KILL "$p" 2>/dev/null
  done
  STEAM_HELPERS=""
  return 0
}

# close_steam: asks Steam to quit, and ends it if it does not (TERM lets it save its settings;
# KILL only if it is still there 20 s later). 0 = Steam is closed.
close_steam() {
  local waited=0 sig pids
  steam_running || return 0
  STEAM_CLOSED=1
  command -v steam >/dev/null 2>&1 && steam_bg -shutdown
  while steam_running && [ "$waited" -lt "$STEAM_CLOSE_WAIT" ]; do sleep 1; waited=$((waited + 1)); done
  end_steam_helpers
  for sig in TERM KILL; do
    pids="$(steam_pids)"
    [ -n "$pids" ] || break
    # shellcheck disable=SC2086
    kill -s "$sig" $pids 2>/dev/null
    waited=0
    while steam_running && [ "$waited" -lt 20 ]; do sleep 1; waited=$((waited + 1)); done
  done
  steam_running && return 1
  sleep 2   # its helper processes end with it
  return 0
}

# reopen_steam: starts Steam again (in the tray, as it runs on the desktop) if the setup closed it
reopen_steam() {
  [ "$STEAM_CLOSED" = 1 ] || return 0
  STEAM_CLOSED=0
  command -v steam >/dev/null 2>&1 || return 0
  if command -v setsid >/dev/null 2>&1; then
    setsid -f steam -silent >/dev/null 2>&1 </dev/null 9>&-
  else
    (steam -silent >/dev/null 2>&1 </dev/null 9>&- &)
  fi
  return 0
}

# steam_uninstall <appid> <name> <appmanifest>: 0 = the game is gone. With Steam open, Steam
# uninstalls it (after its own question). If Steam has not done so after UNINSTALL_WAIT, or is
# not open, the setup deletes the game itself (helper.py remove-game, with Steam closed).
steam_uninstall() {
  local waited=0 text
  if steam_running || started_from_steam; then
    text="$(printf "$T_SPACE_STEAM" "$2")"
    info "$text"
    progress_text "$text"
    if command -v steam >/dev/null 2>&1; then
      steam_bg "steam://uninstall/$1"
    else
      (xdg-open "steam://uninstall/$1" >/dev/null 2>&1 </dev/null 9>&- &)
    fi
    while [ -e "$3" ] && [ "$waited" -lt "$UNINSTALL_WAIT" ]; do sleep 1; waited=$((waited + 1)); done
    if [ ! -e "$3" ]; then
      sleep 2   # Steam may still be deleting the last files
      info "$(printf "$T_SPACE_GONE" "$2" "$1")"
      return 0
    fi
    if started_from_steam; then
      info "$(printf "$T_SPACE_IN_STEAM" "$2")"
      return 1
    fi
    text="$(printf "$T_SPACE_SELF" "$2")"
    info "$text"
    progress_text "$text"
    if ! close_steam; then
      info "$(printf "$T_STEAM_NOT_CLOSED" "$2")"
      return 1
    fi
    if [ ! -e "$3" ]; then   # Steam finished just before it closed
      info "$(printf "$T_SPACE_GONE" "$2" "$1")"
      return 0
    fi
  else
    text="$(printf "$T_SPACE_DELETING" "$2")"
    info "$text"
    progress_text "$text"
  fi
  if python3 "$PY" remove-game "$3" && [ ! -e "$3" ]; then
    info "$(printf "$T_SPACE_DELETED" "$2" "$1")"
    return 0
  fi
  info "$(printf "$T_SPACE_NOT_GONE" "$2")"
  return 1
}

# free_up_space <path> <KB needed> <reason>: if the drive with <path> has less free than needed,
# offers the biggest installed Steam games on that same drive for uninstalling (two rounds at
# most). 0 = enough space now (or unknown), 1 = still too little. Reopens Steam if it closed it.
free_up_space() {
  local rc=0
  free_up_space_rounds "$@" || rc=$?
  reopen_steam
  return "$rc"
}
free_up_space_rounds() {
  local path="$1" need="$2" free mnt round id name kb last cloud lib manifest picked
  free="$(free_kb "$path")"
  [ -n "$free" ] && [ "$free" -lt "$need" ] 2>/dev/null || return 0
  info "$(printf "$T_SPACE_LOW" "$(gb "$free")" "$(gb "$need")")"
  can_ask || return 1
  mnt="$(mount_of "$path")"
  for round in 1 2; do
    python3 "$PY" steam-games "$STEAM_ROOT" >"$WORK/games-all.tsv" 2>/dev/null || return 1
    : >"$WORK/games.tsv"
    while IFS=$'\t' read -r id name kb last cloud lib manifest; do
      [ -n "$lib" ] && [ "$(mount_of "$lib")" = "$mnt" ] &&
        printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\n' "$id" "$name" "$kb" "$last" "$cloud" "$lib" "$manifest" >>"$WORK/games.tsv"
    done <"$WORK/games-all.tsv"
    head -n 8 "$WORK/games.tsv" >"$WORK/games-offer.tsv"   # the biggest ones
    if [ ! -s "$WORK/games-offer.tsv" ]; then
      info "$T_SPACE_NO_GAMES"
      return 1
    fi
    progress_text "$(printf '%b' "$3")."
    if ! picked="$(pick_games "$3$(printf "$T_SPACE_FREE_NEED" "$(gb "$free")" "$(gb "$need")")$T_SPACE_ASK" \
                     "$WORK/games-offer.tsv")" || [ -z "$picked" ]; then
      info "$T_SPACE_DECLINED"
      return 1
    fi
    for id in $picked; do
      [[ "$id" =~ ^[0-9]+$ ]] || continue
      IFS=$'\t' read -r _ name _ _ _ _ manifest < <(awk -F'\t' -v id="$id" '$1 == id' "$WORK/games-offer.tsv")
      [ -n "$manifest" ] && steam_uninstall "$id" "$name" "$manifest"
    done
    free="$(free_kb "$path")"
    [ -n "$free" ] && [ "$free" -lt "$need" ] 2>/dev/null || return 0
    info "$(printf "$T_SPACE_LOW" "$(gb "$free")" "$(gb "$need")")"
  done
  return 1
}

fail() {  # fail <German message> <short error code, so a photo of the message is enough>
  local how="$T_REPORT"
  say "FEHLER: $1\n    (Fehlercode: $2)"
  write_report 1
  if [ "$REPORT_SENT" = yes ]; then how="$T_REPORT_SENT"; elif [ "$REPORT_SENT" = queued ]; then how="$T_REPORT_QUEUED"; fi
  printf '%b\n' "${how#'\n\n'}"
  progress_close
  popup error "$1\n\n(Fehlercode: $2)$how"
  exit 1
}

# warn <German message> <short code>: a problem that does not stop the setup. It is shown again
# in the final message and makes the report "OK mit Hinweisen".
warn() {
  say "HINWEIS: $1\n    (Code: $2)"
  WARN_CODES="${WARN_CODES:+$WARN_CODES }$2"
  WARN_TEXT="$WARN_TEXT\n\n$1 (Code: $2)"
}

# Runs a command up to 3 times, for flaky Wi-Fi
retry() {
  local n rc
  for n in 1 2 3; do
    "$@" && return 0
    rc=$?
    echo "    (Versuch $n fehlgeschlagen, Fehlercode $rc)"
    [ "$n" -lt 3 ] && { info "$T_RETRY"; sleep "${WOWUP_RETRY_SLEEP:-5}"; }
  done
  return 1
}

fetch_small() {  # fetch_small <url> <file>
  curl -fsSL --connect-timeout 20 --max-time 120 -o "$2" "$1"
}

fetch_big() {  # fetch_big <url> <file>; resumes a partial download on retry
  local rc
  # A download that stalls (under 10 KB/s for a minute) is stopped, and retry() resumes it
  if [ "$TTY" != /dev/null ]; then
    curl -fL -C - --connect-timeout 20 --speed-limit 10000 --speed-time 60 \
      --progress-bar -o "$2" "$1" 2>"$TTY"
  else
    curl -fsSL -C - --connect-timeout 20 --speed-limit 10000 --speed-time 60 -o "$2" "$1"
  fi
  rc=$?
  [ "$rc" -eq 33 ] && rm -f "$2"   # server cannot resume: start over next time
  return "$rc"
}

fetch_zip() {  # fetch_zip <url> <file>: addon zips, no progress bar, stalls are stopped like in fetch_big
  rm -f "$2"
  curl -fsSL --connect-timeout 20 --max-time 900 --speed-limit 5000 --speed-time 60 -o "$2" "$1"
}

# A running WowUp, including copies from earlier attempts under other names (a renamed
# "wowup.appimage", "WowUp-2.25.5(1).AppImage" in Downloads ...). The letter pairs make it
# ignore upper/lower case. "/wowup" alone is WowUp's program inside a mounted or unpacked AppImage.
wowup_running_pattern='\.mount_[Ww][Oo][Ww][Uu][Pp]|/[Ww][Oo][Ww][Uu][Pp][^/]*\.[Aa][Pp][Pp][Ii][Mm][Aa][Gg][Ee]|/wowup( |$)|wowup-start\.sh'
# The same for the Spoken Manager ("spoken-manager" is its program inside the AppImage)
spoken_running_pattern='\.mount_[Ss]poken|/[Ss]poken-[Mm]anager[^/]*\.[Aa][Pp][Pp][Ii][Mm][Aa][Gg][Ee]|/spoken-manager( |$)|spoken-start\.sh'

stop_matching() {  # stop_matching <pattern> <German message>
  pgrep -f "$1" >/dev/null 2>&1 || return 0
  info "$2"
  pkill -f "$1" 2>/dev/null
  local _
  for _ in 1 2 3 4 5 6 7 8 9 10; do
    pgrep -f "$1" >/dev/null 2>&1 || return 0
    sleep 1
  done
  pkill -9 -f "$1" 2>/dev/null
  sleep 1
}
stop_wowup()  { stop_matching "$wowup_running_pattern" "$T_CLOSING"; }
stop_spoken() { stop_matching "$spoken_running_pattern" "$T_SPOKEN_CLOSING"; }

# fetch_appimage <wowup|spoken>: makes sure the newest AppImage is installed, checked against the
# release's checksum. On failure it returns 1 with FETCH_CODE set to the error code.
fetch_appimage() {
  local kind="$1" base api pattern target sfx up_to_date label running version="" file="" url="" hkind="" hash=""
  FETCH_CODE=""
  if [ "$kind" = wowup ]; then
    label="WowUp" sfx="" target="$APPIMAGE" up_to_date="$T_UP_TO_DATE" running="$wowup_running_pattern"
    pattern='WowUp-[0-9][A-Za-z0-9._-]*\.AppImage'
    if [ -n "$WOWUP_PINNED_VERSION" ]; then
      base="https://github.com/$WOWUP_REPO/releases/download/v$WOWUP_PINNED_VERSION"
      api="https://api.github.com/repos/$WOWUP_REPO/releases/tags/v$WOWUP_PINNED_VERSION"
    else
      base="https://github.com/$WOWUP_REPO/releases/latest/download"
      api="https://api.github.com/repos/$WOWUP_REPO/releases/latest"
    fi
  else
    label="Spoken Manager" sfx="-SPOKEN" target="$SPOKEN_APPIMAGE" up_to_date="$T_SPOKEN_UP_TO_DATE"
    running="$spoken_running_pattern"
    pattern='Spoken-Manager-[0-9][A-Za-z0-9._-]*-linux\.AppImage'
    base="$SPOKEN_FEED" api="$SPOKEN_API"
  fi
  # Preferred: electron-builder's update file, which names the AppImage and its sha512
  if retry fetch_small "$base/latest-linux.yml" "$WORK/$kind-latest-linux.yml" &&
     read -r version file hkind hash \
       < <(python3 "$PY" release-yml "$WORK/$kind-latest-linux.yml" 2>/dev/null) && [ -n "$hash" ]; then
    url="$base/$file"
  # Fallback: GitHub's release API (with GitHub's sha256 of the file when it provides one)
  elif retry fetch_small "$api" "$WORK/$kind-release.json" &&
     read -r version file url hkind hash \
       < <(python3 "$PY" release-api "$WORK/$kind-release.json" "$pattern" 2>/dev/null) && [ -n "$url" ]; then
    info "(über die GitHub-API)"
  else
    FETCH_CODE="DL-INFO$sfx"; return 1
  fi
  info "$label $version ($file)"
  if [ -f "$target" ] && python3 "$PY" check "$hkind" "$hash" "$target"; then
    info "$up_to_date"
  elif [ "$AUTO" = 1 ] && [ -f "$target" ] && pgrep -f "$running" >/dev/null 2>&1; then
    info "$(printf "$T_RUNNING_LATER" "$label")"   # (both also update themselves)
    DEFERRED=1
  else
    retry fetch_big "$url" "$WORK/$kind.AppImage" || { FETCH_CODE="DL-APP$sfx"; return 1; }
    python3 "$PY" check "$hkind" "$hash" "$WORK/$kind.AppImage" || { FETCH_CODE="CHECKSUM$sfx"; return 1; }
    [ "$AUTO" = 1 ] || "stop_$kind"
    mv -f "$WORK/$kind.AppImage" "$target" || { FETCH_CODE="MOVE$sfx"; return 1; }
  fi
  chmod +x "$target" || { FETCH_CODE="CHMOD$sfx"; return 1; }
  return 0
}

# Prints every Wow*.exe inside a "World of Warcraft/_<client>_" folder; helper.py checks them
find_wow_executables() {
  local roots=() d
  if [ -n "${WOWUP_SEARCH_ROOTS:-}" ]; then
    IFS=':' read -r -a roots <<<"$WOWUP_SEARCH_ROOTS"
  else
    roots=("$HOME")
    for d in /run/media /media; do
      [ -d "$d" ] && roots+=("$d")
    done
  fi
  timeout 600 find "${roots[@]}" -maxdepth 16 \
    \( -type d \( \
         -path "$HOME/.cache" -o -path "$HOME/.local/share/Trash" -o -path "$STATE_DIR" \
         -o -name dosdevices -o -name .git -o -name node_modules \
         -o -path '*/steamapps/common' -o -path '*/steamapps/shadercache' \
         -o -path '*/steamapps/downloading' -o -path '*/steamapps/workshop' \
         -o -ipath '*/drive_c/windows' \
         -o -ipath '*/world of warcraft/data' -o -ipath '*/world of warcraft/_*_/*' \
       \) -prune \) \
    -o \( \( -type f -o -type l \) -name 'Wow*.exe' -ipath '*/world of warcraft/_*_/*' -print \) 2>/dev/null
}

copy_to_clipboard() {  # copy_to_clipboard <file>
  local text q
  text="$(cat "$1")"
  # KDE's clipboard (Klipper runs inside the Plasma desktop on SteamOS)
  for q in qdbus6 qdbus qdbus-qt6 qdbus-qt5; do
    if command -v "$q" >/dev/null 2>&1 &&
       "$q" org.kde.klipper /klipper setClipboardContents "$text" >/dev/null 2>&1; then
      return 0
    fi
  done
  if command -v dbus-send >/dev/null 2>&1 &&
     dbus-send --session --print-reply --dest=org.kde.klipper /klipper \
       org.kde.klipper.klipper.setClipboardContents "string:$text" >/dev/null 2>&1; then
    return 0
  fi
  # These keep running in the background to hold the clipboard, so they must not hold the lock
  if [ -n "${WAYLAND_DISPLAY:-}" ] && command -v wl-copy >/dev/null 2>&1 &&
     wl-copy <"$1" >/dev/null 2>&1 9>&-; then
    return 0
  fi
  if [ -n "${DISPLAY:-}" ] && command -v xclip >/dev/null 2>&1 &&
     xclip -selection clipboard <"$1" >/dev/null 2>&1 9>&-; then
    return 0
  fi
  if [ -n "${DISPLAY:-}" ] && command -v xsel >/dev/null 2>&1 &&
     xsel --clipboard --input <"$1" >/dev/null 2>&1 9>&-; then
    return 0
  fi
  return 1
}

write_helper() {
  cat >"$PY" <<'PY'
"""Helper for install-wowup.sh: finds WoW clients, checks downloads, writes WowUp's settings."""
import base64
import hashlib
import json
import os
import re
import shutil
import sys
import time
import uuid

# WowClientType values from WowUp (wowup-lib/src/types.ts)
RETAIL, CLASSIC, CLASSIC_ERA, ANNIVERSARY, FOREVER = 0, 1, 6, 9, 10
NAMES = {
    FOREVER: "World of Warcraft: Forever",
    RETAIL: "World of Warcraft",
    CLASSIC: "World of Warcraft Classic",
    CLASSIC_ERA: "World of Warcraft Classic Era",
    ANNIVERSARY: "World of Warcraft Classic Anniversary",
}


def client_type(exe):
    """Same rules as WowUp's Linux getClientType(); PTR and beta clients are left out."""
    low = exe.lower()
    name = os.path.basename(exe)
    if name == "Wow.exe":
        return FOREVER if "_forever_" in low else RETAIL
    if name == "WowClassic.exe":
        if "_classic_era_" in low:
            return CLASSIC_ERA
        if "_anniversary_" in low:
            return ANNIVERSARY
        return CLASSIC
    return None


def last_used(exe):
    """When this client was last played or patched: the newest of its settings, logs and binary."""
    client_dir = os.path.dirname(exe)
    times = []
    for rel in ("WTF/Config.wtf", "WTF", "Logs", "Cache", "Errors", os.path.basename(exe)):
        try:
            times.append(os.path.getmtime(os.path.join(client_dir, rel)))
        except OSError:
            pass
    return max(times, default=0)


def norm(path):
    """Same as WowUp's normalizeInstallationPath()."""
    return os.path.normpath(path).lower()


def cmd_scan(list_file):
    seen, found = set(), []
    with open(list_file, encoding="utf-8", errors="surrogateescape") as f:
        for line in f:
            exe = line.rstrip("\n")
            client_dir = os.path.dirname(exe)
            wow_dir = os.path.dirname(client_dir)
            if os.path.basename(wow_dir).lower() != "world of warcraft":
                continue
            if not re.fullmatch(r"_[a-z0-9_]+_", os.path.basename(client_dir).lower()):
                continue
            ct = client_type(exe)
            if ct is None or not os.path.isfile(exe):
                continue
            real = os.path.realpath(exe)
            if real in seen:
                continue
            seen.add(real)
            found.append((ct, exe))
    # WoW: Forever first, each version's most recently used copy first
    found.sort(key=lambda item: (item[0] != FOREVER, item[0], -last_used(item[1])))
    for ct, exe in found:
        print(f"{ct}\t{NAMES[ct]}\t{exe}")


def cmd_configure(config_dir, clients_file, language, mode="write"):
    """Puts the WoW clients into WowUp's settings and sets the options below. Writes (after a
    backup) only if something changes. mode "check" changes nothing: exit 0 = all set, 3 = not."""
    clients = []
    with open(clients_file, encoding="utf-8", errors="surrogateescape") as f:
        for line in f:
            ct, _, exe = line.rstrip("\n").split("\t", 2)
            clients.append((int(ct), exe))

    pref_path = os.path.join(config_dir, "preferences.json")
    prefs, before = {}, None
    if os.path.exists(pref_path):
        try:
            with open(pref_path, encoding="utf-8") as f:
                prefs = json.load(f)
        except (OSError, ValueError):
            prefs = {}
        if not isinstance(prefs, dict):
            prefs = {}
        before = json.dumps(prefs, sort_keys=True)

    installs = prefs.get("wow_installations")
    if not isinstance(installs, list):
        installs = []

    def keep(i):
        """Drop broken entries and ones whose game files are gone (e.g. from earlier attempts).
        Entries on an SD card stay even if missing: the card may just not be inserted now."""
        loc = i.get("location") if isinstance(i, dict) else None
        if not isinstance(loc, str):
            return False
        return os.path.isfile(loc) or loc.startswith(("/run/media/", "/media/"))

    installs = [i for i in installs if keep(i)]
    for i in installs:
        # An entry for WoW: Forever saved as Retail (by an older WowUp) counts as Forever;
        # WowUp corrects these itself when it starts, but the selection below needs it now
        if client_type(i["location"]) == FOREVER and i.get("clientType") != FOREVER:
            i["clientType"] = FOREVER
            label = str(i.get("label") or "{defaultName}")
            i["displayName"] = label.replace("{defaultName}", NAMES[FOREVER])
    # The same game can be reached through different paths (~/.steam/steam is a link to
    # ~/.local/share/Steam), so compare the real files, not just the path text
    known = {norm(i["location"]) for i in installs} | {os.path.realpath(i["location"]) for i in installs}

    for ct, exe in clients:
        if norm(exe) in known or os.path.realpath(exe) in known:
            continue
        same_type = sum(1 for i in installs if i.get("clientType") == ct)
        label = "{defaultName}" if same_type == 0 else "{defaultName} %d" % (same_type + 1)
        installs.append({
            "id": str(uuid.uuid4()),
            "clientType": ct,
            "defaultAddonChannelType": 0,  # stable releases
            "defaultAutoUpdate": True,
            "label": label,
            "displayName": label.replace("{defaultName}", NAMES[ct]),
            "location": exe,
            "selected": False,
        })
        known.add(norm(exe))
        known.add(os.path.realpath(exe))

    # Select the most recently used WoW: Forever; without one, keep the current choice
    forever = [i for i in installs if i.get("clientType") == FOREVER]
    target = max(forever, key=lambda i: last_used(i["location"])) if forever else None
    if target is None and installs and not any(i.get("selected") for i in installs):
        target = installs[0]
    if target is not None:
        for i in installs:
            i["selected"] = i is target
        target["defaultAutoUpdate"] = True

    prefs["wow_installations"] = installs
    prefs["selected_language"] = language
    # Open maximized: at WowUp's default window size the right end of the toolbar is cut off
    prefs["main-window-is-maximized"] = True
    prefs["main-window-is-fullscreen"] = False
    # Closing the window quits WowUp instead of hiding it in the tray: Steam's Game Mode has no
    # tray, so a hidden WowUp would keep running there. WowUp stores this as the text "true"/"false".
    prefs["collapse_to_tray"] = "false"
    # If Wago was switched off in an earlier attempt, the addons could not be installed:
    # switch it back on (WowUp's only addon source on Linux besides GitHub)
    for provider in prefs.get("addon_providers") or []:
        if (isinstance(provider, dict) and str(provider.get("providerName")).lower() == "wago"
                and provider.get("enabled") is False):
            provider["enabled"] = True
            if mode != "check":
                print("    (Wago war ausgeschaltet und ist jetzt wieder eingeschaltet)")

    changed = before is None or json.dumps(prefs, sort_keys=True) != before
    if mode == "check" and changed:
        sys.exit(3)
    if changed:
        os.makedirs(config_dir, exist_ok=True)
        if before is not None:
            shutil.copy2(pref_path, pref_path + ".backup-" + time.strftime("%Y%m%d-%H%M%S"))
        tmp = pref_path + ".tmp"
        with open(tmp, "w", encoding="utf-8") as f:
            json.dump(prefs, f, indent="\t", ensure_ascii=False)
        os.replace(tmp, pref_path)

    for i in installs:
        mark = "*" if i.get("selected") else " "
        print(f"    {mark} {i.get('displayName')}: {i['location']}")


def cmd_verify(pref_path, since):
    """Exit 0 once WowUp has rewritten its settings after `since` and still has a selected game."""
    if os.path.getmtime(pref_path) <= float(since):
        sys.exit(1)
    with open(pref_path, encoding="utf-8") as f:
        prefs = json.load(f)
    installs = [i for i in prefs.get("wow_installations") or [] if isinstance(i, dict)]
    if not any(i.get("selected") and os.path.isfile(str(i.get("location"))) for i in installs):
        sys.exit(1)


def cmd_release_yml(yml_path):
    """electron-builder's latest-linux.yml: prints version, AppImage file name, hash kind, hash."""
    with open(yml_path, encoding="utf-8") as f:
        text = f.read()

    def top(key):
        m = re.search(r"^%s:[ \t]*['\"]?([^'\"\r\n]+?)['\"]?[ \t]*$" % key, text, re.M)
        return m.group(1) if m else None

    version, name, sha = top("version"), top("path"), top("sha512")
    if not (name and sha):
        m = re.search(r"-[ \t]*url:[ \t]*(\S+\.AppImage)[ \t]*\r?\n[ \t]*sha512:[ \t]*(\S+)", text)
        if m:
            name, sha = m.group(1), m.group(2)
    if not name or not sha or not re.fullmatch(r"[A-Za-z0-9._-]+\.AppImage", name):
        sys.exit("latest-linux.yml has no AppImage entry")
    print(version or "?", name, "sha512-b64", sha)


def cmd_release_api(json_path, pattern=r"WowUp-[0-9][A-Za-z0-9._-]*\.AppImage"):
    """GitHub's release API: prints version, file name, download URL, hash kind, hash."""
    with open(json_path, encoding="utf-8") as f:
        data = json.load(f)
    version = str(data.get("tag_name") or "?").lstrip("v")
    for asset in data.get("assets") or []:
        name = asset.get("name") or ""
        url = asset.get("browser_download_url") or ""
        if (re.fullmatch(pattern, name) and "arm64" not in name and "aarch64" not in name
                and url.startswith("https://github.com/")):
            m = re.search(r"-(\d+\.\d+[0-9.]*)", name)
            if version in ("?", "") or not version[:1].isdigit():
                version = m.group(1) if m else version
            digest = asset.get("digest") or ""
            if digest.startswith("sha256:"):
                print(version, name, url, "sha256-hex", digest.split(":", 1)[1])
            else:
                print(version, name, url, "none", "-")
            return
    sys.exit("release has no AppImage")


def cmd_check(kind, expected, path):
    """Exit 0 if the file matches the expected hash (or, without one, looks like a real AppImage)."""
    if kind == "none":
        with open(path, "rb") as f:
            ok = f.read(4) == b"\x7fELF" and os.path.getsize(path) > 50_000_000
        sys.exit(0 if ok else 1)
    algo, encoding = kind.split("-")
    h = hashlib.new(algo)
    with open(path, "rb") as f:
        for chunk in iter(lambda: f.read(1 << 20), b""):
            h.update(chunk)
    actual = base64.b64encode(h.digest()).decode() if encoding == "b64" else h.hexdigest()
    sys.exit(0 if actual == expected else 1)


def cmd_addons(out_path):
    """Checks the addon list from stdin, writes it compactly, prints how many addons it has."""
    data = json.loads(sys.stdin.read())
    addons = data.get("addons") or []
    if addons:
        with open(out_path, "w", encoding="utf-8") as f:
            json.dump(data, f, separators=(",", ":"), ensure_ascii=False)
    print(len(addons))


def cmd_report(pref_path):
    """For WowUp-Protokoll.txt: the WowUp settings that matter here, and each game's AddOns folder.
    Only the values listed are shown, nothing personal (other settings by name only)."""
    try:
        with open(pref_path, encoding="utf-8") as f:
            prefs = json.load(f)
    except (OSError, ValueError) as e:
        print("preferences.json nicht lesbar:", e)
        return
    for key in ("selected_language", "collapse_to_tray", "main-window-is-maximized",
                "addon_providers", "wago_prompt", "telemetry_enabled", "addon_migration_version"):
        print(f"{key}: {json.dumps(prefs.get(key), ensure_ascii=False)}")
    print("alle Einstellungen (nur Namen):", ", ".join(sorted(prefs)))
    for i in prefs.get("wow_installations") or []:
        if not isinstance(i, dict):
            continue
        loc = str(i.get("location"))
        mark = "*" if i.get("selected") else " "
        print(f"{mark} {i.get('displayName')} | Typ {i.get('clientType')} | "
              f"Auto-Update {i.get('defaultAutoUpdate')} | vorhanden {os.path.isfile(loc)} | {loc}")
        try:
            names = sorted(os.listdir(os.path.join(os.path.dirname(loc), "Interface", "AddOns")))
            print(f"    AddOns ({len(names)}): {', '.join(names)[:4000]}")
        except OSError:
            print("    (kein AddOns-Ordner)")


def write_json(path, data):
    tmp = path + ".tmp"
    with open(tmp, "w", encoding="utf-8") as f:
        json.dump(data, f, indent=2, ensure_ascii=False)
    os.replace(tmp, path)


def read_json(path):
    """The file's JSON object, or None if it is missing or not a JSON object."""
    try:
        with open(path, encoding="utf-8") as f:
            data = json.load(f)
    except (OSError, ValueError):
        return None
    return data if isinstance(data, dict) else None


def find_child(parent, name):
    """The entry of `parent` called `name`, ignoring upper/lower case (WoW does not care)."""
    try:
        for entry in os.listdir(parent):
            if entry.lower() == name.lower():
                return os.path.join(parent, entry)
    except OSError:
        pass
    return os.path.join(parent, name)


def cmd_selected(pref_path):
    """Prints the selected WoW: Forever's client folder and its AddOns folder (made if missing)."""
    prefs = read_json(pref_path) or {}
    installs = [i for i in prefs.get("wow_installations") or []
                if isinstance(i, dict) and i.get("clientType") == FOREVER
                and os.path.isfile(str(i.get("location")))]
    if not installs:
        sys.exit("no WoW: Forever in WowUp's settings")
    chosen = next((i for i in installs if i.get("selected")), installs[0])
    client_dir = os.path.dirname(chosen["location"])
    addons = find_child(find_child(client_dir, "Interface"), "AddOns")
    os.makedirs(addons, exist_ok=True)
    print(client_dir)
    print(addons)


# The Spoken Manager's settings that matter here. It drops keys it does not know.
SPOKEN_SETTINGS = {
    "uiLanguage": "deDE", "voiceLanguage": "deDE", "includePrereleases": False,
    "checkOnStart": True, "autoUpdateManager": True, "autoUpdateContent": True,
    # The setup's own autostart entry starts it (through the start helper, with its fallbacks),
    # so the Manager's own entry stays off
    "startAtLogin": False,
    # Closing the window keeps it running in the tray, so downloads go on
    "minimizeToTray": True,
}
# Only where nothing is set yet: "sharing" off skips the only question it asks on first start
SPOKEN_DEFAULTS = {
    "downloadsPath": "", "keepDownloads": False, "voiceAuthors": {}, "lastGameId": "",
    "sharing": "off", "proxy": "", "dismissedAnnouncement": "listen-2026-11",
}


def spoken_game_id(root):
    """The Manager's ID for a game folder (games.ts gameIdFor: sha1 of the path, 12 hex digits)."""
    return hashlib.sha1(root.encode("utf-8", "surrogateescape")).hexdigest()[:12]


def cmd_spoken_config(config_dir, client_dir, addons_dir, info_path, packs, check=False):
    """Writes the Manager's settings, makes sure it finds this WoW: Forever, and puts empty
    folders for the German packs into AddOns: the Manager installs packs whose folder it finds
    (and Spoken with them) by itself when automatic content updates are on. Writes only what
    changes. check=True changes nothing: exit 0 = all set, 3 = something to do."""
    settings_path = os.path.join(config_dir, "settings.json")
    old_settings = read_json(settings_path)
    settings = dict(old_settings or {})
    settings.update(SPOKEN_SETTINGS)
    for key, value in SPOKEN_DEFAULTS.items():
        settings.setdefault(key, value)

    # The Manager searches Wine/Proton prefixes in the home folder only. A game elsewhere (SD
    # card) goes into its list of added folders. Not for games in the home folder: the same
    # folder under a second spelling would show up twice.
    root = os.path.realpath(client_dir)
    home = os.path.realpath(os.path.expanduser("~"))
    state_path = os.path.join(config_dir, "state.json")
    old_state = read_json(state_path)
    state, added = old_state, False
    outside_home = not (root + os.sep).startswith(home + os.sep)
    hidden = old_state is not None and spoken_game_id(root) in (old_state.get("hiddenGames") or [])
    if outside_home or hidden:
        if old_state is None:
            state = {"version": 1, "manualGames": [], "hiddenGames": [], "installs": {}}
        else:
            state = json.loads(json.dumps(old_state))
        manual = [m for m in state.get("manualGames") or [] if isinstance(m, str)]
        if outside_home and root not in manual:
            manual.append(root)
            added = True
        state["manualGames"] = manual
        # Taken off the Manager's list in an earlier attempt: put it back
        state["hiddenGames"] = [h for h in state.get("hiddenGames") or [] if h != spoken_game_id(root)]

    missing = [p for p in packs if not os.path.exists(find_child(addons_dir, p))]
    info = {"config_dir": config_dir, "addons_dir": addons_dir, "packs": packs}
    if check:
        todo = settings != old_settings or state != old_state or missing or read_json(info_path) != info
        sys.exit(3 if todo else 0)
    os.makedirs(config_dir, exist_ok=True)
    if settings != old_settings:
        if old_settings is not None:
            shutil.copy2(settings_path, settings_path + ".backup-" + time.strftime("%Y%m%d-%H%M%S"))
        write_json(settings_path, settings)
    if state != old_state:
        if added:
            print(f"    (Spiel-Ordner beim Spoken Manager eingetragen: {root})")
        write_json(state_path, state)
    for pack in missing:
        os.makedirs(find_child(addons_dir, pack), exist_ok=True)
    if missing:
        print(f"    (Ordner für {len(missing)} deutsche Sprachpakete angelegt)")
    write_json(info_path, info)


def folder_size(path):
    files = size = 0
    for base, _, names in os.walk(path):
        for n in names:
            try:
                size += os.path.getsize(os.path.join(base, n))
                files += 1
            except OSError:
                pass
    return files, size


def cmd_spoken_status(info_path):
    """Whether Spoken and every German pack are installed, by the Manager's own record and by
    the files. Exit 0 = all there. For reports: nothing personal is printed."""
    info = read_json(info_path)
    if info is None:
        sys.exit("spoken.json missing")
    addons = info["addons_dir"]
    state = read_json(os.path.join(info["config_dir"], "state.json")) or {}
    settings = read_json(os.path.join(info["config_dir"], "settings.json")) or {}
    recorded = {}
    for game, entries in (state.get("installs") or {}).items():
        for key, entry in (entries or {}).items():
            if isinstance(entry, dict):
                for folder in entry.get("folders") or []:
                    recorded[str(folder).lower()] = f"{key} {entry.get('version')}"
    toc = os.path.join(find_child(addons, "Spoken"), "Spoken.toc")
    version = None
    try:
        with open(toc, encoding="utf-8-sig", errors="replace") as f:
            m = re.search(r"^##\s*Version:\s*(\S+)", f.read(), re.M)
            version = m.group(1) if m else "?"
    except OSError:
        pass
    ok = version is not None and "spoken" in recorded
    print(f"Spoken: {version or 'fehlt'} | laut Spoken Manager: {recorded.get('spoken', 'nicht installiert')}")
    total = 0
    for pack in info["packs"]:
        files, size = folder_size(find_child(addons, pack))
        total += size
        mark = recorded.get(pack.lower())
        ok = ok and bool(mark) and files > 0
        print(f"  {pack}: {files} Dateien, {size // 1048576} MB | {mark or 'noch nicht installiert'}")
    print(f"zusammen {total // 1048576} MB | Ergebnis: {'alles da' if ok else 'noch nicht vollständig'}")
    print("Spoken-Manager-Einstellungen:", json.dumps(
        {k: settings.get(k) for k in list(SPOKEN_SETTINGS) + ["sharing"]}, ensure_ascii=False))
    print("Spiele des Spoken Managers (Zahl):", len(state.get("installs") or {}),
          "| eingetragene Ordner:", state.get("manualGames"))
    log = os.path.join(info["config_dir"], "logs", "manager.log")
    try:
        with open(log, encoding="utf-8", errors="replace") as f:
            lines = [l.rstrip() for l in f.readlines()[-400:]
                     if "fails its checks" not in l
                     and not re.search(r"token|auth|passw|secret|api.?key|cookie|proxy", l, re.I)]
        print("--- manager.log (Ende)")
        print("\n".join(lines[-25:]))
    except OSError:
        print("(manager.log fehlt)")
    sys.exit(0 if ok else 1)


def cmd_bundle_list():
    """Checks BUNDLE_JSON from stdin; prints name, URL and sha256 (or -) per line."""
    data = json.loads(sys.stdin.read())
    if not isinstance(data, list):
        sys.exit("BUNDLE_JSON must be a list")
    for entry in data:
        name, url = str(entry.get("name") or "").strip(), str(entry.get("url") or "").strip()
        sha = str(entry.get("sha256") or "").strip().lower() or "-"
        local = re.match(r"http://(127\.0\.0\.1|localhost)[:/]", url)   # for the tests
        if not name or "\t" in name or not (url.startswith("https://") or local) or re.search(r"\s", url):
            sys.exit(f"bad entry: {entry!r}")
        if sha != "-" and not re.fullmatch(r"[0-9a-f]{64}", sha):
            sys.exit(f"bad sha256: {entry!r}")
        print(f"{name}\t{url}\t{sha}")


def cmd_bundle_install(zip_path, sha, addons_dir, backup_root):
    """Unpacks an addon zip into AddOns. Its top folders that hold a .toc file are the addons;
    other files in it are ignored. Prints the installed folders."""
    import tempfile
    import zipfile
    if sha != "-":
        h = hashlib.sha256()
        with open(zip_path, "rb") as f:
            for chunk in iter(lambda: f.read(1 << 20), b""):
                h.update(chunk)
        if h.hexdigest() != sha:
            sys.exit("sha256 does not match")
    with zipfile.ZipFile(zip_path) as z:
        members = z.infolist()
        for m in members:
            parts = m.filename.split("/")
            if m.filename.startswith("/") or "\\" in m.filename or ".." in parts or ":" in parts[0]:
                sys.exit(f"unsafe path in zip: {m.filename!r}")
        addons = sorted({m.filename.split("/")[0] for m in members
                         if re.fullmatch(r"[^/]+/[^/]+\.toc", m.filename, re.I)})
        if not addons:
            sys.exit("no addon folder (with a .toc file) in the zip")
        parent = os.path.dirname(addons_dir)
        stage = tempfile.mkdtemp(prefix=".wowup-setup-", dir=parent)   # same drive: moves are instant
        try:
            z.extractall(stage, members=[m for m in members if m.filename.split("/")[0] in addons])
            stamp = time.strftime("%Y%m%d-%H%M%S")
            for name in addons:
                dest = find_child(addons_dir, name)
                if os.path.lexists(dest):
                    backup = os.path.join(backup_root, stamp)
                    os.makedirs(backup, exist_ok=True)
                    shutil.move(dest, os.path.join(backup, os.path.basename(dest)))
                os.replace(os.path.join(stage, name), os.path.join(addons_dir, name))
                print(name)
        finally:
            shutil.rmtree(stage, ignore_errors=True)
    # Keep the three newest backups
    try:
        for old in sorted(os.listdir(backup_root))[:-3]:
            shutil.rmtree(os.path.join(backup_root, old), ignore_errors=True)
    except OSError:
        pass


# --- Addons the setup installs itself (ADDONS_JSON): the author's newest release, else a copy

GITHUB_API = os.environ.get("WOWUP_GITHUB_API", "https://api.github.com")
WOWI_API = os.environ.get("WOWUP_WOWI_API", "https://api.mmoui.com/v4/game/WOW")
RETRY_SLEEP = float(os.environ.get("WOWUP_RETRY_SLEEP", "2"))
FOREVER_INTERFACE = "16001"     # WoW: Forever's interface number, as in the addons' .toc files


def _get(url, headers=None, dest=None, max_bytes=400_000_000, timeout=60):
    """GET with three tries. Returns the body, or with `dest` writes it there."""
    import urllib.error
    import urllib.request
    last = None
    for attempt in range(3):
        if attempt:
            time.sleep(RETRY_SLEEP * attempt)
        try:
            req = urllib.request.Request(url, headers={"User-Agent": "wowup-deck-setup", **(headers or {})})
            with urllib.request.urlopen(req, timeout=timeout) as r:
                if dest is None:
                    data = r.read(max_bytes + 1)
                    if len(data) > max_bytes:
                        raise ValueError("too large")
                    return data
                size = 0
                with open(dest, "wb") as f:
                    for chunk in iter(lambda: r.read(1 << 16), b""):
                        size += len(chunk)
                        if size > max_bytes:
                            raise ValueError("too large")
                        f.write(chunk)
                return size
        except urllib.error.HTTPError as e:
            last = f"HTTP {e.code}"
            if e.code in (401, 403, 404, 410):    # another try will not change these
                break
        except (OSError, ValueError) as e:
            last = f"{type(e).__name__}: {e}"
    raise RuntimeError(last or "failed")


def _resolve(src, mirror_base, token, device):
    """Where one source's newest zip is: (url, headers, label, release id, md5 or "")."""
    if "github" in src:
        repo = src["github"]
        rel = json.loads(_get(f"{GITHUB_API}/repos/{repo}/releases/latest",
                              {"Accept": "application/vnd.github+json"}, max_bytes=5_000_000))
        assets = {a.get("name"): a.get("browser_download_url") for a in rel.get("assets") or []
                  if a.get("name") and a.get("browser_download_url")}
        pick = None
        if "release.json" in assets:      # the packager's list of which zip is for which game
            meta = json.loads(_get(assets["release.json"], max_bytes=2_000_000))
            for r in meta.get("releases") or []:
                flavors = {str(m.get("flavor")) for m in r.get("metadata") or [] if isinstance(m, dict)}
                if "forever" in flavors and r.get("filename") in assets:
                    pick = r["filename"]
                    break
        if pick is None and src.get("asset"):
            pick = next((n for n in sorted(assets) if re.search(src["asset"], n)), None)
        if pick is None:
            zips = [n for n in sorted(assets) if n.lower().endswith(".zip")]
            forever = [n for n in zips if re.search(r"[-_](forever|camelot)\.zip$", n, re.I)]
            pick = forever[0] if len(forever) == 1 else (zips[0] if len(zips) == 1 else None)
        if pick is None:
            raise RuntimeError("no zip for WoW: Forever in the newest release")
        tag = str(rel.get("tag_name") or "")
        return assets[pick], {}, f"GitHub {repo} {tag}", f"github:{repo}:{tag}:{pick}", ""
    if "wowi" in src:
        wid = int(src["wowi"])
        data = json.loads(_get(f"{WOWI_API}/filedetails/{wid}.json", max_bytes=5_000_000))
        entry = data[0] if isinstance(data, list) and data else data
        url = str(entry.get("downloadUri") or "")
        if not url.startswith(("https://", "http://127.0.0.1")):
            raise RuntimeError("no download link")
        version, md5 = str(entry.get("version") or ""), str(entry.get("checksum") or "").lower()
        return url, {}, f"WowInterface {version}", f"wowi:{wid}:{version}:{md5}", md5
    if "mirror" in src:
        if not mirror_base:
            raise RuntimeError("no copy configured")
        name = src["mirror"]
        return (f"{mirror_base}/{name}", {"Authorization": f"Bearer {token}", "X-WowUp-Device": device},
                "Kopie", f"mirror:{name}", "")
    raise RuntimeError(f"unknown source {src!r}")


def _zip_addons(zip_path):
    """The addon folders in a zip (top folders with a .toc file directly inside), or exits."""
    import zipfile
    with zipfile.ZipFile(zip_path) as z:
        if z.testzip() is not None:
            raise RuntimeError("damaged zip")
        tocs = {}
        for m in z.infolist():
            parts = m.filename.split("/")
            if m.filename.startswith("/") or "\\" in m.filename or ".." in parts or ":" in parts[0]:
                raise RuntimeError(f"unsafe path in zip: {m.filename!r}")
            if (m.external_attr >> 16) & 0o170000 == 0o120000:
                raise RuntimeError(f"link in zip: {m.filename!r}")
            if re.fullmatch(r"[^/]+/[^/]+\.toc", m.filename, re.I):
                tocs.setdefault(parts[0], []).append(z.read(m).decode("utf-8-sig", "replace"))
        return tocs


def _toc_version(folder):
    """The "## Version" of an installed addon folder ("" if none)."""
    try:
        for entry in sorted(os.listdir(folder)):
            if entry.lower().endswith(".toc"):
                with open(os.path.join(folder, entry), encoding="utf-8-sig", errors="replace") as f:
                    m = re.search(r"^## Version:\s*(.+?)\s*$", f.read(), re.M)
                if m:
                    return m.group(1)
    except OSError:
        pass
    return ""


def _present(addons_dir, folders):
    for name in folders:
        path = find_child(addons_dir, name)
        try:
            if not any(e.lower().endswith(".toc") for e in os.listdir(path)):
                return False
        except OSError:
            return False
    return True


def _install_folders(zip_path, folders_in_zip, addons_dir):
    """Unpacks these top folders of the zip into AddOns, each replacing the old one."""
    import tempfile
    import zipfile
    stage = tempfile.mkdtemp(prefix=".wowup-setup-", dir=os.path.dirname(addons_dir))
    try:
        with zipfile.ZipFile(zip_path) as z:
            z.extractall(stage, members=[m for m in z.infolist() if m.filename.split("/")[0] in folders_in_zip])
        for name in folders_in_zip:
            dest, old = find_child(addons_dir, name), None
            if os.path.lexists(dest):
                old = os.path.join(stage, ".old-" + os.path.basename(dest))
                os.replace(dest, old)
            try:
                os.replace(os.path.join(stage, name), os.path.join(addons_dir, name))
            except OSError:
                if old:
                    os.replace(old, dest)      # put the old one back
                raise
    finally:
        shutil.rmtree(stage, ignore_errors=True)


def cmd_addons_list():
    """Checks ADDONS_JSON from stdin; prints the names, one per line."""
    data = json.loads(sys.stdin.read())
    if not isinstance(data, list):
        sys.exit("ADDONS_JSON must be a list")
    for e in data:
        name, folders, sources = e.get("name"), e.get("folders"), e.get("sources")
        if not (isinstance(name, str) and name.strip() and "\t" not in name):
            sys.exit(f"bad name: {e!r}")
        if not (isinstance(folders, list) and folders and
                all(isinstance(f, str) and re.fullmatch(r"[A-Za-z0-9_.!-]+", f) for f in folders)):
            sys.exit(f"bad folders: {e!r}")
        if not (isinstance(sources, list) and sources and all(
                isinstance(s, dict) and len(s.keys() & {"github", "wowi", "mirror"}) == 1 for s in sources)):
            sys.exit(f"bad sources: {e!r}")
        for s in sources:
            if "github" in s and not re.fullmatch(r"[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+", str(s["github"])):
                sys.exit(f"bad GitHub repository: {e!r}")
            if "wowi" in s and not str(s["wowi"]).isdigit():
                sys.exit(f"bad WowInterface id: {e!r}")
            if "mirror" in s and not re.fullmatch(r"[A-Za-z0-9_-]+\.zip", str(s["mirror"])):
                sys.exit(f"bad copy name: {e!r}")
        print(name)


def cmd_addons_install(spec_path, state_path, work, *addons_dirs):
    """Installs the addons of ADDONS_JSON into each AddOns folder. Per addon and folder it prints
    one line: OK (installed or updated), SAME (already the newest), KEEP (left as it is) or
    FAIL (missing, and no source worked), then a tab, the AddOns folder, the name and a note.
    An addon someone else installed or updated (WowUp, the player) is never touched. A copy from
    the server only fills in a missing addon, it never replaces one."""
    with open(spec_path, encoding="utf-8") as f:
        spec = json.load(f)              # a list (read_json takes objects only); checked by addons-list
    state = read_json(state_path) or {}
    mirror_base = os.environ.get("WOWUP_ADDON_MIRROR", "")
    token = os.environ.get("WOWUP_ADDON_TOKEN", "")
    device = os.environ.get("WOWUP_DEVICE_ID", "")
    zips = {}     # release id -> (zip path, addon folders in it), so each zip is fetched once
    for addon in spec:
        name, folders = addon["name"], addon["folders"]
        for addons_dir in addons_dirs:
            mine = state.setdefault(addons_dir, {}).get(name)
            present = _present(addons_dir, folders)
            version = _toc_version(find_child(addons_dir, folders[0])) if present else ""
            if present and not (mine and mine.get("version") == version):
                print(f"KEEP\t{addons_dir}\t{name}\tschon vorhanden (nicht von dieser Einrichtung)")
                continue
            done, errors = False, []
            for src in addon["sources"]:
                if present and "mirror" in src:
                    break                  # the installed one stays; a copy is only for a gap
                try:
                    url, headers, label, rid, md5 = _resolve(src, mirror_base, token, device)
                    if present and mine.get("id") == rid:
                        print(f"SAME\t{addons_dir}\t{name}\t{label}")
                        done = True
                        break
                    if rid not in zips:
                        path = os.path.join(work, f"addon-{len(zips) + 1}.zip")
                        _get(url, headers, dest=path)
                        if md5:
                            h = hashlib.md5()
                            with open(path, "rb") as f:
                                for chunk in iter(lambda: f.read(1 << 20), b""):
                                    h.update(chunk)
                            if h.hexdigest() != md5:
                                raise RuntimeError("checksum does not match")
                        tocs = _zip_addons(path)
                        missing = [f for f in folders if f not in tocs]
                        if missing:
                            raise RuntimeError("zip lacks " + ", ".join(missing))
                        if not any(re.search(rf"^## Interface:.*\b{FOREVER_INTERFACE}\b", t, re.M)
                                   for t in tocs[folders[0]]):
                            raise RuntimeError("not made for WoW: Forever (no interface " + FOREVER_INTERFACE + ")")
                        zips[rid] = (path, sorted(tocs))
                    path, in_zip = zips[rid]
                    _install_folders(path, in_zip, addons_dir)
                    state[addons_dir][name] = {
                        "id": rid, "version": _toc_version(find_child(addons_dir, folders[0])),
                        "folders": in_zip}
                    write_json(state_path, state)
                    print(f"OK\t{addons_dir}\t{name}\t{label}")
                    done = True
                    break
                except Exception as e:     # noqa: BLE001 - every failure means: next source
                    errors.append(f"{next(iter(src))}: {e}")
                    print(f"({name}: {next(iter(src))} ging nicht: {e})", file=sys.stderr)
            if not done:
                if present:
                    note = "keine neuere Version erreichbar" if errors else "bleibt, wie es ist (nur als Kopie erhältlich)"
                    print(f"KEEP\t{addons_dir}\t{name}\t{note}")
                else:
                    print(f"FAIL\t{addons_dir}\t{name}\t{'; '.join(errors)}")
    for path, _ in zips.values():
        try:
            os.remove(path)
        except OSError:
            pass


def cmd_addons_dir(exe):
    """Prints the AddOns folder of the WoW client with this program (made if missing)."""
    addons = find_child(find_child(os.path.dirname(exe), "Interface"), "AddOns")
    os.makedirs(addons, exist_ok=True)
    print(addons)


# --- Installed Steam games, for freeing space (the setup offers to uninstall one or two)
# ---------------------------------------------------------------- VDF parser

def _tokenize_vdf(text):
    """Yield (kind, value) with kind in 'str', 'open', 'close'."""
    i = 0
    n = len(text)
    while i < n:
        c = text[i]
        if c in " \t\r\n﻿":
            i += 1
        elif c == "/" and text.startswith("//", i):
            j = text.find("\n", i)
            i = n if j < 0 else j + 1
        elif c == "{":
            yield ("open", "{")
            i += 1
        elif c == "}":
            yield ("close", "}")
            i += 1
        elif c == '"':
            i += 1
            buf = []
            while i < n:
                c = text[i]
                if c == "\\" and i + 1 < n:
                    e = text[i + 1]
                    if e == "n":
                        buf.append("\n")
                    elif e == "t":
                        buf.append("\t")
                    elif e == '"':
                        buf.append('"')
                    elif e == "\\":
                        buf.append("\\")
                    else:
                        buf.append("\\" + e)
                    i += 2
                elif c == '"':
                    i += 1
                    break
                else:
                    buf.append(c)
                    i += 1
            yield ("str", "".join(buf))
        else:
            j = i
            while j < n and text[j] not in " \t\r\n{}\"":
                if text[j] == "/" and text.startswith("//", j):
                    break
                j += 1
            if j == i:
                j = i + 1
            yield ("str", text[i:j])
            i = j


def parse_vdf(text):
    """Parse Valve text KeyValues into nested dicts (last duplicate wins)."""
    root = {}
    stack = [root]
    key = None
    for kind, val in _tokenize_vdf(text):
        if key is None:
            if kind == "str":
                key = val
            elif kind == "close" and len(stack) > 1:
                stack.pop()
        else:
            if kind == "open":
                d = {}
                stack[-1][key] = d
                stack.append(d)
            elif kind == "str":
                stack[-1][key] = val
            elif kind == "close" and len(stack) > 1:
                stack.pop()
            key = None
    return root


def get_ci(d, key, default=None):
    """Case-insensitive dict lookup."""
    if not isinstance(d, dict):
        return default
    if key in d:
        return d[key]
    lk = str(key).lower()
    for k in d:
        if str(k).lower() == lk:
            return d[k]
    return default


# ------------------------------------------------------------------ helpers

_EXCLUDED_APPIDS = set(str(x) for x in (
    228980, 1070560, 1391110, 1628350, 4183110, 1493710, 1826330, 2180100,
    2230260, 2348590, 2805730, 3658110, 961940, 1054830, 1113280, 1245040,
    1420170, 1580130, 1887720, 858280, 930400, 250820))
_EXCLUDED_NAME_RE = re.compile(
    r"^(proton\b|steam linux runtime|steamworks common redistributables|steamvr)",
    re.IGNORECASE)
_WOW_RE = re.compile(r"world\s+of\s+warcraft|battle\.net", re.IGNORECASE)


def _read_vdf_file(path):
    try:
        with open(path, "rb") as f:
            raw = f.read()
        return parse_vdf(raw.decode("utf-8", "surrogateescape"))
    except Exception:
        return {}


def _to_int(v, default=0):
    try:
        return int(str(v).strip())
    except Exception:
        return default


def _library_paths(steam_root):
    paths = []
    vdf = _read_vdf_file(os.path.join(steam_root, "steamapps", "libraryfolders.vdf"))
    lf = get_ci(vdf, "libraryfolders")
    if isinstance(lf, dict):
        for k, v in lf.items():
            if not str(k).isdigit():
                continue
            if isinstance(v, dict):
                p = get_ci(v, "path")
            else:
                p = v
            if isinstance(p, str) and p:
                paths.append(p)
    paths.append(steam_root)
    out = []
    seen = set()
    for p in paths:
        try:
            if not os.path.isdir(p):
                continue
            rp = os.path.realpath(p)
        except Exception:
            continue
        key = os.path.normcase(rp)
        if key in seen:
            continue
        seen.add(key)
        out.append(p)
    return out


def _dir_size(path):
    total = 0
    for dirpath, dirnames, filenames in os.walk(path, followlinks=False):
        for fn in filenames:
            try:
                st = os.lstat(os.path.join(dirpath, fn))
            except OSError:
                continue
            if (st.st_mode & 0o170000) == 0o100000:
                total += st.st_size
    return total


def _userdata_dirs(steam_root):
    base = os.path.join(steam_root, "userdata")
    try:
        names = sorted(os.listdir(base))
    except OSError:
        return []
    return [os.path.join(base, n) for n in names if os.path.isdir(os.path.join(base, n))]


def _last_played_map(steam_root):
    result = {}
    for ud in _userdata_dirs(steam_root):
        try:
            d = _read_vdf_file(os.path.join(ud, "config", "localconfig.vdf"))
            for key in ("UserLocalConfigStore", "Software", "Valve", "Steam"):
                d = get_ci(d, key)
            apps = get_ci(d, "apps")
            if not isinstance(apps, dict):
                continue
            for appid, info in apps.items():
                lp = _to_int(get_ci(info, "LastPlayed"))
                if lp > result.get(str(appid), 0):
                    result[str(appid)] = lp
        except Exception:
            continue
    return result


def _has_cloud(steam_root, appid):
    for ud in _userdata_dirs(steam_root):
        if os.path.isdir(os.path.join(ud, appid, "remote")):
            return True
    return False


def _clean(s):
    return re.sub(r"[\t\r\n]+", " ", str(s)).strip()


def _scan_manifest(lib, mpath):
    state = get_ci(_read_vdf_file(mpath), "AppState")
    if not isinstance(state, dict):
        return None
    appid = str(get_ci(state, "appid", "")).strip()
    if not appid.isdigit():
        return None
    name = _clean(get_ci(state, "name", "") or "")
    installdir = str(get_ci(state, "installdir", "") or "")
    if not (_to_int(get_ci(state, "StateFlags")) & 4):
        return None
    if appid in _EXCLUDED_APPIDS:
        return None
    if _EXCLUDED_NAME_RE.search(name):
        return None
    if _WOW_RE.search(name) or _WOW_RE.search(installdir):
        return None
    size = _to_int(get_ci(state, "SizeOnDisk"))
    if size <= 0 and installdir and ".." not in installdir.replace("\\", "/").split("/"):
        try:
            size = _dir_size(os.path.join(lib, "steamapps", "common", installdir))
        except Exception:
            size = 0
    if not name:
        name = _clean(installdir) or appid
    return {"appid": appid, "name": name, "size_kb": size // 1024,
            "library": lib, "manifest": mpath}


def cmd_steam_games(steam_root):
    games = []
    for lib in _library_paths(steam_root):
        sa = os.path.join(lib, "steamapps")
        try:
            files = sorted(os.listdir(sa))
        except OSError:
            continue
        for fn in files:
            if not (fn.startswith("appmanifest_") and fn.endswith(".acf")):
                continue
            try:
                g = _scan_manifest(lib, os.path.join(sa, fn))
            except Exception:
                g = None
            if g:
                games.append(g)
    played = _last_played_map(steam_root)
    games.sort(key=lambda g: (-g["size_kb"], g["name"].lower(), g["appid"]))
    for g in games:
        print("\t".join([
            g["appid"], g["name"], str(g["size_kb"]),
            str(played.get(g["appid"], 0)),
            "1" if _has_cloud(steam_root, g["appid"]) else "0",
            _clean(g["library"]), _clean(g["manifest"]),
        ]))


def _rmtree(path):
    """Deletes a real folder (links inside are removed, never followed). True = it is gone."""
    def retry(func, p, _exc):
        # read-only or unreadable parts: make them usable for the owner (never the folder that
        # holds the one being deleted), then try a removal again; the next pass does the rest
        for q in ((p,) if p == path else (os.path.dirname(p), p)):
            try:
                if not os.path.islink(q):
                    os.chmod(q, 0o700)
            except Exception:
                pass
        if func in (os.unlink, os.remove, os.rmdir):
            try:
                func(p)
            except Exception:
                pass
    for _ in range(5):
        if not os.path.lexists(path):
            return True
        try:
            if sys.version_info >= (3, 12):
                shutil.rmtree(path, onexc=retry)
            else:
                shutil.rmtree(path, onerror=retry)
        except Exception:
            pass
    return not os.path.lexists(path)


def cmd_remove_game(manifest):
    """Deletes an installed Steam game the way an uninstall does, for when Steam does not:
    the manifest first (so Steam sees the game as not installed), then the game folder, its
    shader cache, workshop items and unfinished downloads. Proton saves (compatdata) and
    Steam Cloud data stay. Refuses anything that is not plainly one game's own folder.
    Steam must be closed. Exit 0 = gone, 1 = parts are left, 2 = refused (nothing touched)."""
    def refuse(why):
        print("nicht gelöscht: " + why)
        sys.exit(2)
    mpath = os.path.abspath(manifest)
    sa = os.path.dirname(mpath)
    m = re.fullmatch(r"appmanifest_(\d+)\.acf", os.path.basename(mpath))
    if not m or os.path.basename(sa) != "steamapps" or os.path.islink(mpath) or not os.path.isfile(mpath):
        refuse("keine Manifestdatei eines Steam-Spiels: " + mpath)
    appid = m.group(1)
    state = get_ci(_read_vdf_file(mpath), "AppState")
    if not isinstance(state, dict) or str(get_ci(state, "appid", "")).strip() != appid:
        refuse("das Manifest passt nicht zur Steam-App " + appid)
    name = _clean(get_ci(state, "name", "") or "")
    inst = get_ci(state, "installdir", "")
    if not isinstance(inst, str) or inst in ("", ".", "..") or "/" in inst or "\0" in inst:
        refuse("ungültiger Spielordner im Manifest: %r" % (inst,))
    if appid in _EXCLUDED_APPIDS or _EXCLUDED_NAME_RE.search(name) or _WOW_RE.search(name) or _WOW_RE.search(inst):
        refuse("ein Steam-Werkzeug oder World of Warcraft: " + (name or inst))
    for fn in sorted(os.listdir(sa)):
        if fn == os.path.basename(mpath) or not (fn.startswith("appmanifest_") and fn.endswith(".acf")):
            continue
        other = get_ci(_read_vdf_file(os.path.join(sa, fn)), "AppState")
        # (casefold: SD cards with exFAT do not tell "Game" from "game")
        if isinstance(other, dict) and str(get_ci(other, "installdir", "") or "").casefold() == inst.casefold():
            refuse("der Ordner gehört auch zu " + fn)
    common = os.path.join(sa, "common")
    target = os.path.join(common, inst)
    if os.path.islink(sa) or os.path.islink(common):
        refuse("steamapps oder common ist eine Verknüpfung (das legt Steam nie so an): " + common)
    if os.path.islink(target):
        refuse("der Spielordner ist eine Verknüpfung: " + target)
    if not os.path.isdir(target):
        refuse("der Spielordner fehlt (es würde kein Platz frei): " + target)
    if os.path.dirname(os.path.realpath(target)) != os.path.realpath(common):
        refuse("der Spielordner liegt nicht in " + common)
    os.remove(mpath)
    gone = _rmtree(target)
    for extra in (os.path.join(sa, "shadercache", appid), os.path.join(sa, "workshop", "content", appid),
                  os.path.join(sa, "downloading", appid), os.path.join(sa, "temp", appid)):
        if not os.path.islink(extra):
            _rmtree(extra)
    try:
        os.remove(os.path.join(sa, "workshop", "appworkshop_%s.acf" % appid))
    except OSError:
        pass
    if not gone:
        print("Reste blieben übrig in " + target)
        sys.exit(1)
    print("gelöscht: " + target + " (Proton-Spielstände in compatdata/%s bleiben)" % appid)


if __name__ == "__main__":
    sys.stdout.reconfigure(errors="surrogateescape")
    commands = {
        "scan": cmd_scan,
        "configure": cmd_configure,
        "verify": cmd_verify,
        "release-yml": cmd_release_yml,
        "release-api": cmd_release_api,
        "check": cmd_check,
        "addons": cmd_addons,
        "report": cmd_report,
        "selected": cmd_selected,
        "spoken-config": lambda c, d, a, i, *packs: cmd_spoken_config(c, d, a, i, list(packs)),
        "spoken-config-check": lambda c, d, a, i, *packs: cmd_spoken_config(c, d, a, i, list(packs), True),
        "addons-list": cmd_addons_list,
        "addons-install": cmd_addons_install,
        "addons-dir": cmd_addons_dir,
        "spoken-status": cmd_spoken_status,
        "bundle-list": cmd_bundle_list,
        "bundle-install": cmd_bundle_install,
        "steam-games": cmd_steam_games,
        "remove-game": cmd_remove_game,
    }
    commands[sys.argv[1]](*sys.argv[2:])
PY
}

write_launcher() {  # write_launcher <start helper> <AppImage> <name shown to the player> <wowup|spoken>
  {
    echo '#!/usr/bin/env bash'
    printf 'APP=%q\nNAME=%q\nTAG=%q\n' "$2" "$3" "$4"
    cat <<'SH'
# Starts the app (written by the WowUp setup). If the AppImage cannot start the normal way,
# tries two fallbacks. If nothing works: a German error window, a report on the desktop and
# one for the helper.
STATE="$HOME/.local/share/wowup-setup"
if [ "$TAG" = wowup ]; then LOG="$STATE/start.log" MARKER="$STATE/start-failed"
else LOG="$STATE/$TAG-start.log" MARKER="$STATE/$TAG-start-failed"; fi
mkdir -p "$STATE"
rm -f "$MARKER"
if [ "$(stat -c %s "$LOG" 2>/dev/null || echo 0)" -gt 1000000 ]; then : >"$LOG"; fi
{ echo; echo "=== $(date '+%Y-%m-%d %H:%M:%S') === $*"
  echo "Sitzung: ${XDG_SESSION_TYPE:-?}${SteamGameId:+ | aus Steam gestartet (SteamGameId $SteamGameId)}"; } >>"$LOG"
SENDER="$STATE/send-reports.sh"
# German voices: until Spoken and all packs have arrived, every start sends a short status
# report (at most 20), so the helper sees whether the downloads finished
if [ -f "$STATE/spoken-pending" ] && [ -f "$STATE/helper.py" ] && [ -f "$STATE/spoken.json" ] &&
   grep -q . "$STATE/report-url" 2>/dev/null && [ -z "${WOWUP_FROM_SETUP:-}" ] && command -v python3 >/dev/null 2>&1 &&
   mkdir -p "$STATE/outbox"; then
  read -r sent <"$STATE/spoken-pending" 2>/dev/null
  case "$sent" in ''|*[!0-9]*) sent=0 ;; esac
  status="$STATE/spoken-status.tmp"
  { echo "Status deutsche Stimmen | $(date '+%Y-%m-%d %H:%M:%S') | gestartet: $NAME $*"
    timeout 60 python3 "$STATE/helper.py" spoken-status "$STATE/spoken.json"; } >"$status" 2>&1
  if grep -q 'Ergebnis: alles da' "$status"; then result=ok; rm -f "$STATE/spoken-pending"
  else result=warn; echo $((sent + 1)) >"$STATE/spoken-pending"; fi
  if [ "$result" = ok ] || [ "$sent" -lt 20 ]; then
    mv -f "$status" "$STATE/outbox/$(date '+%Y%m%d-%H%M%S')_status_$result.txt"
  fi
  rm -f "$status"
fi
# Reports that could not be sent earlier (no internet) go out now, in the background
[ -x "$SENDER" ] && { "$SENDER" >/dev/null 2>&1 </dev/null & }
# The setup's self-update (acts at most every 6 hours), on its own so it outlives this app
if [ -z "${WOWUP_FROM_SETUP:-}" ] && [ -x "$STATE/self-update.sh" ]; then
  if command -v setsid >/dev/null 2>&1; then setsid -f "$STATE/self-update.sh" >/dev/null 2>&1 </dev/null
  else nohup "$STATE/self-update.sh" >/dev/null 2>&1 </dev/null & fi
fi

attempt() {
  local started=$SECONDS rc
  # Unpacking an AppImage lists every file it unpacks: keep those lines out of the log
  "$@" 2>&1 | grep --line-buffered -v '^/[^[:space:]]*appimage_extracted_' >>"$LOG"
  rc=${PIPESTATUS[0]}
  # An error exit within 20 seconds means WowUp could not start.
  # Anything else is a normal close (or WowUp was already open).
  if [ "$rc" -ne 0 ] && [ $((SECONDS - started)) -lt 20 ]; then
    echo "--- start failed with exit code $rc: $*" >>"$LOG"
    return 1
  fi
  return 0
}

attempt "$APP" "$@" && exit 0
attempt "$APP" --no-sandbox "$@" && exit 0
attempt env APPIMAGE_EXTRACT_AND_RUN=1 "$APP" --no-sandbox "$@" && exit 0

date >"$MARKER"
DESKTOP="$(xdg-user-dir DESKTOP 2>/dev/null || true)"
if [ -z "$DESKTOP" ] || [ "$DESKTOP" = "$HOME" ]; then DESKTOP="$HOME/Desktop"; fi
PROBLEM="${NAME// /-}-Startproblem.txt"
cp -f "$LOG" "$DESKTOP/$PROBLEM" 2>/dev/null
# Call home: a report of the failed start goes to the helper (waits in the outbox if offline).
# Started by the setup, the setup's own report already contains this log.
if [ -z "${WOWUP_FROM_SETUP:-}" ] && [ -x "$SENDER" ] && mkdir -p "$STATE/outbox"; then
  { echo "$NAME-Startproblem | $(date '+%Y-%m-%d %H:%M:%S')"
    echo "Ergebnis: FEHLER beim Start von $NAME"
    uname -a; grep -s -E '^(PRETTY_NAME|VERSION_ID)=' /etc/os-release
    echo "FUSE2: $(ldconfig -p 2>/dev/null | grep -c 'libfuse.so.2') | /dev/fuse: $([ -e /dev/fuse ] && echo ja || echo nein)"
    ls -la "$APP"; df -h "$HOME" /tmp
    echo; echo "--- ${LOG##*/} (Ende)"; tail -n 150 "$LOG"
  } >"$STATE/outbox/$(date '+%Y%m%d-%H%M%S')_start_error.txt" 2>&1
  "$SENDER" >/dev/null 2>&1 </dev/null &
fi
if [ -z "${WOWUP_FROM_SETUP:-}" ]; then
  MSG="$NAME konnte nicht gestartet werden.

Bitte starte das Steam Deck einmal neu und versuch es dann noch einmal. Klappt es immer noch nicht, schick die Datei „$PROBLEM“ vom Desktop an die Person, die $NAME für dich eingerichtet hat."
  if command -v kdialog >/dev/null 2>&1; then
    kdialog --title "$NAME" --error "$MSG"
  elif command -v zenity >/dev/null 2>&1; then
    zenity --error --title "$NAME" --no-wrap --text "$MSG"
  fi
fi
exit 1
SH
  } >"$1.tmp" && chmod +x "$1.tmp" && mv -f "$1.tmp" "$1"
}

# Call home: writes the sender script and its settings. The start helper uses the same sender,
# so reports keep arriving after the setup is long done. Best effort: if this fails, reports
# just stay on the device.
write_sender() {
  mkdir -p "$OUTBOX" || return 0
  printf '%s\n' "$REPORT_URL" >"$STATE_DIR/report-url"
  printf '%s\n' "$REPORT_TOKEN" >"$STATE_DIR/report-token"
  chmod 600 "$STATE_DIR/report-token" 2>/dev/null
  if [ ! -s "$STATE_DIR/device-id" ]; then
    cat /proc/sys/kernel/random/uuid >"$STATE_DIR/device-id" 2>/dev/null || date +%s%N >"$STATE_DIR/device-id"
  fi
  cat >"$SENDER.tmp" <<'SH'
#!/usr/bin/env bash
# Sends the reports waiting in the outbox to the helper's server (written by the WowUp setup).
# Oldest first; a report is deleted only after the server answered 2xx. Never asks anything.
STATE="$HOME/.local/share/wowup-setup"
OUTBOX="$STATE/outbox"
URL="" TOKEN="" DEVICE=""
read -r URL <"$STATE/report-url" 2>/dev/null
read -r TOKEN <"$STATE/report-token" 2>/dev/null
read -r DEVICE <"$STATE/device-id" 2>/dev/null
[ -n "$URL" ] && command -v curl >/dev/null 2>&1 || exit 0
# One sender at a time (the setup and a WowUp start can overlap)
if command -v flock >/dev/null 2>&1; then exec 8>"$STATE/send.lock" && flock -n 8 || exit 0; fi
LOG="$STATE/send.log"
for f in "$OUTBOX"/*.txt; do
  [ -f "$f" ] || continue
  name="${f##*/}"
  args=(-sS -o /dev/null -w '%{http_code}' --connect-timeout 10 --max-time 30
        -H 'Content-Type: text/plain; charset=utf-8' -H "X-WowUp-Report: $name"
        -H "X-WowUp-Device: $DEVICE" --data-binary "@$f")
  [ -n "$TOKEN" ] && args+=(-H "Authorization: Bearer $TOKEN")
  code="$(curl "${args[@]}" "$URL" 2>>"$LOG")"
  if [[ "$code" == 2?? ]]; then
    rm -f "$f"; echo "$(date '+%F %T') gesendet: $name" >>"$LOG"
  else
    echo "$(date '+%F %T') nicht gesendet (HTTP ${code:-?}): $name" >>"$LOG"; break
  fi
done
if [ "$(stat -c %s "$LOG" 2>/dev/null || echo 0)" -gt 100000 ]; then
  tail -n 300 "$LOG" >"$LOG.tmp" && mv -f "$LOG.tmp" "$LOG"
fi
# The outbox keeps at most the 20 newest reports
ls -1t "$OUTBOX"/*.txt 2>/dev/null | tail -n +21 | while read -r old; do rm -f "$old"; done
[ -z "$(ls -A "$OUTBOX" 2>/dev/null)" ]   # exit 0 = everything delivered
SH
  chmod +x "$SENDER.tmp" && mv -f "$SENDER.tmp" "$SENDER"
  return 0
}

# Self-update (see the top of this file): the updater, the address it checks, and its start at
# every desktop login (the start helper starts it too). Returns 1 if a part could not be written.
write_updater() {
  mkdir -p "$AUTOSTART_DIR" || return 1
  printf '%s\n' "$SETUP_URL" >"$STATE_DIR/update-url" || return 1
  cat >"$UPDATER.tmp" <<'SH' || return 1
#!/usr/bin/env bash
# Keeps the WowUp setup and the addons up to date (written by the WowUp setup; see the top of
# install-wowup.sh). Started at desktop login (--login: first waits two minutes for the
# network) and by every start of WowUp or the Spoken Manager. Acts at most every 6 hours
# (--now: at once). A new release of the setup runs once, without any window; otherwise the
# installed version runs that way once a week (once a day while something is missing). A
# release that fails three times is not tried again. Never asks anything.
STATE="$HOME/.local/share/wowup-setup"
LOG="$STATE/update.log"
NEW="$STATE/update-new.sh"
INSTALLED="$STATE/installed-setup.sh"
URL=""
read -r URL <"$STATE/update-url" 2>/dev/null
[ -n "$URL" ] && command -v curl >/dev/null 2>&1 || exit 0
[ "${1:-}" = --login ] && sleep "${WOWUP_UPDATE_DELAY:-120}"
if command -v flock >/dev/null 2>&1; then exec 7>"$STATE/update.lock" && flock -n 7 || exit 0; fi
if [ "${1:-}" != --now ] && [ -n "$(find "$STATE/update-checked" -mmin -360 2>/dev/null)" ]; then exit 0; fi
log() { echo "$(date '+%F %T') $*" >>"$LOG"; }
run_setup() {  # run_setup <script> <why>
  local rc gentle=(nice -n 10)
  command -v ionice >/dev/null 2>&1 && gentle=(ionice -c2 -n7 nice -n 10)
  log "Einrichtung startet ($2)"
  WOWUP_AUTO_UPDATE=1 timeout 7200 "${gentle[@]}" bash "$1" >>"$LOG" 2>&1 </dev/null 7>&-
  rc=$?
  log "Einrichtung beendet (exit $rc)"
  return "$rc"
}
finish() {
  rm -f "$NEW"
  if [ "$(stat -c %s "$LOG" 2>/dev/null || echo 0)" -gt 1000000 ]; then
    tail -n 3000 "$LOG" >"$LOG.tmp" && mv -f "$LOG.tmp" "$LOG"
  fi
  exit 0
}
rm -f "$NEW"
if ! curl -fsSL --retry 2 --connect-timeout 20 --max-time 300 -o "$NEW" "$URL" </dev/null 2>>"$LOG" ||
   ! grep -qx '# WOWUP-SETUP-END' "$NEW" || ! bash -n "$NEW" 2>>"$LOG"; then
  log "keine neue Version geladen (offline oder unvollständig); später noch einmal"
  finish
fi
touch "$STATE/update-checked"
if ! cmp -s "$NEW" "$INSTALLED"; then
  sha="$(sha256sum "$NEW" | cut -d' ' -f1)" fsha="" failed=0
  [ -f "$STATE/update-failed" ] && read -r fsha failed <"$STATE/update-failed"
  case "$failed" in ''|*[!0-9]*) failed=0 ;; esac
  [ "$fsha" = "$sha" ] || failed=0
  if [ "$failed" -lt 3 ]; then
    if run_setup "$NEW" "neue Version"; then
      rm -f "$STATE/update-failed"
      touch "$STATE/update-weekly"
    else
      echo "$sha $((failed + 1))" >"$STATE/update-failed"
    fi
    finish
  fi
  log "die neue Version ist dreimal fehlgeschlagen und wird nicht mehr versucht"
fi
every=10080
[ -f "$STATE/rerun-soon" ] && every=1440
if [ -f "$INSTALLED" ] && [ -z "$(find "$STATE/update-weekly" -mmin "-$every" 2>/dev/null)" ]; then
  touch "$STATE/update-weekly"
  run_setup "$INSTALLED" "regelmäßige Prüfung"
fi
finish
SH
  chmod +x "$UPDATER.tmp" && mv -f "$UPDATER.tmp" "$UPDATER" || return 1
  cat >"$UPDATE_AUTOSTART.tmp" <<EOF || return 1
[Desktop Entry]
Type=Application
Name=WowUp-Einrichtung: Aktualisierung
Comment=Hält die WowUp-Einrichtung und die Addons aktuell (eingerichtet von der WowUp-Einrichtung)
Exec="$UPDATER" --login
Icon=system-software-update
Terminal=false
NoDisplay=true
X-GNOME-Autostart-enabled=true
EOF
  mv -f "$UPDATE_AUTOSTART.tmp" "$UPDATE_AUTOSTART"
}

# Puts a copy of the report into the outbox and sends what is waiting there. Sets REPORT_SENT to
# yes (delivered), queued (will go out later) or off (no REPORT_URL).
send_report() {  # send_report <setup|start> <ok|error> <file>
  REPORT_SENT=off
  [ -n "$REPORT_URL" ] && [ -x "$SENDER" ] || return 0
  cp -f "$3" "$OUTBOX/$(date '+%Y%m%d-%H%M%S')_$1_$2.txt" 2>/dev/null || return 0
  if timeout 120 "$SENDER" >/dev/null 2>&1 9>&-; then REPORT_SENT=yes; else REPORT_SENT=queued; fi
  return 0
}

extract_icon() {  # extract_icon <AppImage> <png to write>
  local dir icon
  dir="$(mktemp -d "$STATE_DIR/icon.XXXXXX")" || return 0
  # The AppImage keeps its icons in usr/share/icons/hicolor/<size>/apps/; take the biggest
  ( cd "$dir" && "$1" --appimage-extract 'usr/share/icons/*' >/dev/null 2>&1 )
  icon="$(find "$dir/squashfs-root" -type f -name '*.png' -printf '%s %p\n' 2>/dev/null |
          sort -n | tail -n 1 | cut -d' ' -f2-)"
  [ -n "$icon" ] && cp -f "$icon" "$2" 2>/dev/null
  rm -rf "$dir"
  return 0
}

# write_entry <menu entry> <desktop copy> <name> <description> <comment> <start helper> <icon png> <fallback icon>
write_entry() {
  local icon="$8"
  [ -f "$7" ] && icon="$7"
  cat >"$1" <<EOF
[Desktop Entry]
Type=Application
Name=$3
GenericName=$4
Comment=$5
Exec="$6"
Icon=$icon
Terminal=false
Categories=Game;Utility;
EOF
  chmod +x "$1" && cp -f "$1" "$2" && chmod +x "$2"
}

write_menu_entries() {
  write_entry "$MENU_ENTRY" "$DESKTOP_DIR/WowUp.desktop" "WowUp" "Addon-Manager für World of Warcraft" \
    "Addons für World of Warcraft installieren und aktualisieren" "$LAUNCHER" \
    "$STATE_DIR/wowup.png" applications-games || return 1
  # Refresh the app menu (Plasma 6 or 5); not essential
  { kbuildsycoca6 || kbuildsycoca5; } >/dev/null 2>&1 || true
}

# The Spoken Manager: menu entry, desktop icon, and its start at every desktop login (hidden in
# the tray, so it keeps the German voices up to date). Returns 1 if an entry could not be written.
write_spoken_entries() {
  write_entry "$SPOKEN_MENU_ENTRY" "$DESKTOP_DIR/Spoken-Manager.desktop" "Spoken Manager" \
    "Deutsche Sprachausgabe für World of Warcraft" "Spoken und die deutschen Stimmen installieren und aktualisieren" \
    "$SPOKEN_LAUNCHER" "$STATE_DIR/spoken-manager.png" audio-speakers || return 1
  mkdir -p "$AUTOSTART_DIR" || return 1
  cat >"$SPOKEN_AUTOSTART" <<EOF || return 1
[Desktop Entry]
Type=Application
Name=Spoken Manager
Comment=Hält die deutschen Stimmen für World of Warcraft aktuell (eingerichtet von der WowUp-Einrichtung)
Exec="$SPOKEN_LAUNCHER" --hidden
Icon=audio-speakers
Terminal=false
X-GNOME-Autostart-enabled=true
EOF
  # The Manager's own login entry (from an earlier install) would start a second copy
  if [ -f "$AUTOSTART_DIR/spoken-manager.desktop" ]; then
    mkdir -p "$OLD_SHORTCUTS_DIR" && mv -f "$AUTOSTART_DIR/spoken-manager.desktop" "$OLD_SHORTCUTS_DIR/autostart-spoken-manager.desktop" &&
      info "$T_OLD_SHORTCUT autostart/spoken-manager.desktop"
  fi
  { kbuildsycoca6 || kbuildsycoca5; } >/dev/null 2>&1 || true
  return 0
}

# Shortcuts from an earlier attempt (e.g. a downloaded WowUp AppImage added to the menu by hand or
# with Gear Lever) would show a second "WowUp" next to the new one. They are moved, not deleted,
# into $OLD_SHORTCUTS_DIR. Only shortcuts that start a WowUp or Spoken Manager AppImage directly
# are touched, so "WowUp installieren" and the new shortcuts stay. Best effort.
# The WoW-Helfer: the copy below must stay the same as helfer/wowup-helfer.sh (tests check it;
# refresh it with python3 helfer/embed.py after changing that file)
write_helfer() {
  mkdir -p "$INSTALL_DIR" "$APPS_DIR" "$DESKTOP_DIR" || return 1
  cat >"$HELFER.tmp" <<'HELFER_EOF' || return 1
#!/usr/bin/env bash
# WoW-Helfer: one small window with the things the player needs most (written by the WowUp
# setup). Everything the player sees is German. Needs only bash, coreutils, curl and kdialog
# (or zenity). Needs no admin rights and writes only inside the home folder.
#
# Every path below can be overridden by an environment variable of the same name (for tests).

set -u

INSTALL_DIR="${INSTALL_DIR:-$HOME/Applications}"
LAUNCHER="${LAUNCHER:-$INSTALL_DIR/wowup-start.sh}"
SPOKEN_LAUNCHER="${SPOKEN_LAUNCHER:-$INSTALL_DIR/spoken-start.sh}"
APPIMAGE="${APPIMAGE:-$INSTALL_DIR/WowUp.AppImage}"
SPOKEN_APPIMAGE="${SPOKEN_APPIMAGE:-$INSTALL_DIR/Spoken-Manager.AppImage}"
STATE_DIR="${STATE_DIR:-$HOME/.local/share/wowup-setup}"
SENDER="${SENDER:-$STATE_DIR/send-reports.sh}"
OUTBOX="${OUTBOX:-$STATE_DIR/outbox}"
LOG="${LOG:-$STATE_DIR/setup.log}"
ADDON_FILE="${ADDON_FILE:-$STATE_DIR/addon-liste.txt}"
DESKTOP_DIR="${DESKTOP_DIR:-$(xdg-user-dir DESKTOP 2>/dev/null || true)}"
if [ -z "$DESKTOP_DIR" ] || [ "$DESKTOP_DIR" = "$HOME" ]; then
  DESKTOP_DIR="$HOME/Desktop"
fi
ADDON_DESKTOP_FILE="${ADDON_DESKTOP_FILE:-$DESKTOP_DIR/WowUp-Addonliste.txt}"
GUIDE_URL="${GUIDE_URL:-https://atomtomate.github.io/deck/}"
GUIDE_ADDONS_URL="${GUIDE_ADDONS_URL:-https://atomtomate.github.io/deck/#addons}"
# A browser that really opens: on SteamOS the Firefox icon is only a stand-in that first asks to
# install Firefox in Discover, so there only installed browser apps (Flatpak) count. Without
# one, the guide's buttons point to the guide on the phone instead.
OS_RELEASE="${OS_RELEASE:-/etc/os-release}"
FLATPAK_SYSTEM_DIR="${FLATPAK_SYSTEM_DIR:-/var/lib/flatpak}"
BROWSER_APPS="org.mozilla.firefox com.google.Chrome org.chromium.Chromium com.microsoft.Edge com.brave.Browser com.vivaldi.Vivaldi com.opera.Opera io.gitlab.librewolf-community org.kde.falkon org.gnome.Epiphany"
SETUP_URL="${SETUP_URL:-https://github.com/Atomtomate/deck/releases/latest/download/install-wowup.sh}"

TITLE="WoW-Helfer"
MENU_WIDTH="${MENU_WIDTH:-640}"
MENU_HEIGHT="${MENU_HEIGHT:-460}"

# The same command as the Exec line of WowUp-installieren.desktop (the URL has no ' or special
# characters): the setup then shows a progress window, or a terminal where kdialog is missing
SETUP_CMD="rm -f /tmp/wowup-setup.sh; if curl -fsSL --retry 3 --connect-timeout 20 --max-time 120 -o /tmp/wowup-setup.sh '$SETUP_URL' && grep -qx '# WOWUP-SETUP-END' /tmp/wowup-setup.sh; then WOWUP_GUI=1 bash /tmp/wowup-setup.sh; else kdialog --title WowUp-Einrichtung --error 'Die Einrichtung konnte nicht geladen werden. Bitte prüfe die Internetverbindung und versuche es noch einmal.' || konsole --hold -e echo 'Die Einrichtung konnte nicht geladen werden. Bitte prüfe die Internetverbindung und versuche es noch einmal.'; fi"
SETUP_SHELL="${SETUP_SHELL:-bash}"

T_PROMPT="Was möchtest du tun?"
T_ADDONS="Addons in WowUp übernehmen"
T_GUIDE="Anleitung mit Bildern öffnen"
T_WOWUP="WowUp starten"
T_SPOKEN="Deutsche Stimmen (Spoken Manager) starten"
T_CHECK="Alles prüfen und reparieren"
T_HELP="Hilfe anfordern"
T_CLOSE="Schließen"
T_MSG_COPIED="Die Addon-Liste ist kopiert. Gehe in WowUp so vor:

⋮ → „Addons importieren/exportieren“ → „Import“ → „Einfügen“ → „Import“ → „Installieren“"
T_MSG_NOCOPY="Die Liste konnte nicht kopiert werden. Du findest sie in der Datei „WowUp-Addonliste.txt“ auf dem Desktop."
T_MSG_GUIDE_OPEN="Die Anleitung mit Bildern ist im Browser geöffnet."
T_MSG_GUIDE_PHONE_ADDONS="Bilder dazu: in der Anleitung auf dem Handy, Schritt 5."
T_MSG_GUIDE_PHONE="Die Anleitung mit Bildern öffnest du am besten auf dem Handy:

atomtomate.github.io/deck"
T_MSG_HELP_SENT="Die Person, die das hier eingerichtet hat, hat eine Nachricht von dir bekommen und meldet sich bei dir."
T_MSG_HELP_QUEUED="Die Nachricht ist fertig und wird gesendet, sobald das Steam Deck Internet hat. Die Person, die das hier eingerichtet hat, meldet sich dann bei dir."
T_MSG_HELP_NONE="Die Nachricht konnte nicht gesendet werden. Bitte schick die Datei „WowUp-Protokoll.txt“ vom Desktop an die Person, die das hier eingerichtet hat."
T_MSG_NODIALOG="Weder kdialog noch zenity ist installiert."

HAVE_KDIALOG=0
command -v kdialog >/dev/null 2>&1 && HAVE_KDIALOG=1
HAVE_ZENITY=0
command -v zenity >/dev/null 2>&1 && HAVE_ZENITY=1

# have_browser: 0 if a web browser really opens on this device (see BROWSER_APPS above)
have_browser() {
  local a
  command -v xdg-open >/dev/null 2>&1 || return 1
  for a in $BROWSER_APPS; do
    if [ -d "$HOME/.local/share/flatpak/app/$a" ] || [ -d "$FLATPAK_SYSTEM_DIR/app/$a" ]; then
      return 0
    fi
  done
  grep -qs '^ID="\{0,1\}steamos' "$OS_RELEASE" && return 1
  return 0
}

# Starts a program on its own, so this window can close while it keeps running
detach() {
  if command -v setsid >/dev/null 2>&1; then
    setsid -f "$@" >/dev/null 2>&1 </dev/null
  else
    "$@" >/dev/null 2>&1 </dev/null &
  fi
  return 0
}

# Shows a short message
msg() {  # msg <text>
  if [ "$HAVE_KDIALOG" = 1 ]; then
    kdialog --title "$TITLE" --msgbox "$1" >/dev/null 2>&1
  elif [ "$HAVE_ZENITY" = 1 ]; then
    zenity --info --title "$TITLE" --no-wrap --text "$1" >/dev/null 2>&1
  else
    echo "$1" >&2
  fi
  return 0
}

# Shows the menu and prints the chosen tag; fails if the window was closed or cancelled
menu() {
  if [ "$HAVE_KDIALOG" = 1 ]; then
    kdialog --title "$TITLE" --geometry "${MENU_WIDTH}x${MENU_HEIGHT}" --menu "$T_PROMPT" \
      1 "$T_ADDONS" 2 "$T_GUIDE" 3 "$T_WOWUP" 4 "$T_SPOKEN" 5 "$T_CHECK" 6 "$T_HELP" 7 "$T_CLOSE" 2>/dev/null
  else
    zenity --list --title "$TITLE" --text "$T_PROMPT" --width "$MENU_WIDTH" --height "$MENU_HEIGHT" \
      --hide-header --column Nr --column Auswahl --hide-column 1 --print-column 1 \
      1 "$T_ADDONS" 2 "$T_GUIDE" 3 "$T_WOWUP" 4 "$T_SPOKEN" 5 "$T_CHECK" 6 "$T_HELP" 7 "$T_CLOSE" 2>/dev/null
  fi
}

# Same strategy as copy_to_clipboard in install-wowup.sh
copy_to_clipboard() {  # copy_to_clipboard <file>
  local text q
  [ -s "$1" ] || return 1
  text="$(cat "$1")"
  # KDE's clipboard (Klipper runs inside the Plasma desktop on SteamOS)
  for q in qdbus6 qdbus qdbus-qt6 qdbus-qt5; do
    if command -v "$q" >/dev/null 2>&1 &&
       "$q" org.kde.klipper /klipper setClipboardContents "$text" >/dev/null 2>&1; then
      return 0
    fi
  done
  if command -v dbus-send >/dev/null 2>&1 &&
     dbus-send --session --print-reply --dest=org.kde.klipper /klipper \
       org.kde.klipper.klipper.setClipboardContents "string:$text" >/dev/null 2>&1; then
    return 0
  fi
  if [ -n "${WAYLAND_DISPLAY:-}" ] && command -v wl-copy >/dev/null 2>&1 &&
     wl-copy <"$1" >/dev/null 2>&1; then
    return 0
  fi
  if [ -n "${DISPLAY:-}" ] && command -v xclip >/dev/null 2>&1 &&
     xclip -selection clipboard <"$1" >/dev/null 2>&1; then
    return 0
  fi
  if [ -n "${DISPLAY:-}" ] && command -v xsel >/dev/null 2>&1 &&
     xsel --clipboard --input <"$1" >/dev/null 2>&1; then
    return 0
  fi
  return 1
}

do_addons() {
  local src="$ADDON_FILE"
  [ -s "$src" ] || src="$ADDON_DESKTOP_FILE"
  local copied=0 text guide="$T_MSG_GUIDE_PHONE_ADDONS"
  copy_to_clipboard "$src" && copied=1
  detach "$LAUNCHER"
  if have_browser; then
    detach xdg-open "$GUIDE_ADDONS_URL"
    guide="$T_MSG_GUIDE_OPEN"
  fi
  if [ "$copied" = 1 ]; then text="$T_MSG_COPIED"; else text="$T_MSG_NOCOPY"; fi
  msg "$text

$guide"
}

do_help() {
  local name tmp free
  if [ ! -x "$SENDER" ] || ! mkdir -p "$OUTBOX" 2>/dev/null; then
    msg "$T_MSG_HELP_NONE"
    return 0
  fi
  name="$(date '+%Y%m%d-%H%M%S')_status_warn.txt"
  tmp="$OUTBOX/.$name.tmp"
  free="$(df -h "$HOME" 2>/dev/null | awk 'NR==2 {print $4}')"
  {
    echo "Hilfe angefordert über den WoW-Helfer"
    echo "Datum: $(date '+%Y-%m-%d %H:%M:%S')"
    echo "Freier Platz im Home-Ordner: ${free:-?}"
    echo "WowUp-AppImage: $([ -f "$APPIMAGE" ] && echo ja || echo nein)"
    echo "Spoken-Manager-AppImage: $([ -f "$SPOKEN_APPIMAGE" ] && echo ja || echo nein)"
    echo "Start-Skript WowUp: $([ -x "$LAUNCHER" ] && echo ja || echo nein)"
    echo "Start-Skript Spoken Manager: $([ -x "$SPOKEN_LAUNCHER" ] && echo ja || echo nein)"
    uname -sr 2>/dev/null
    grep -s -E '^(PRETTY_NAME|VERSION_ID)=' /etc/os-release
    if [ -f "$LOG" ]; then
      echo
      echo "--- ${LOG##*/} (Ende)"
      tail -n 30 "$LOG"
    fi
  } >"$tmp" 2>&1 && mv -f "$tmp" "$OUTBOX/$name" || { rm -f "$tmp"; msg "$T_MSG_HELP_NONE"; return 0; }
  # The sender deletes a report only once the server took it (it also exits 0 when it skips a
  # run, e.g. while another send is going on), so the file itself says whether it went out
  timeout 60 "$SENDER" >/dev/null 2>&1 </dev/null
  if [ ! -e "$OUTBOX/$name" ]; then msg "$T_MSG_HELP_SENT"; else msg "$T_MSG_HELP_QUEUED"; fi
}

main() {
  local choice
  if [ "$HAVE_KDIALOG" = 0 ] && [ "$HAVE_ZENITY" = 0 ]; then
    echo "$T_MSG_NODIALOG" >&2
    return 1
  fi
  while true; do
    choice="$(menu)" || break
    case "$choice" in
      1) do_addons ;;
      2) if have_browser; then detach xdg-open "$GUIDE_URL"; else msg "$T_MSG_GUIDE_PHONE"; fi ;;
      3) detach "$LAUNCHER" ;;
      4) detach "$SPOKEN_LAUNCHER" ;;
      5) detach "$SETUP_SHELL" -c "$SETUP_CMD" ;;
      6) do_help ;;
      *) break ;;
    esac
  done
  return 0
}

main
HELFER_EOF
  chmod +x "$HELFER.tmp" && mv -f "$HELFER.tmp" "$HELFER" || return 1
  write_entry "$HELFER_MENU_ENTRY" "$DESKTOP_DIR/WoW-Helfer.desktop" "WoW-Helfer" \
    "Hilfe für WowUp und World of Warcraft" "Addons übernehmen, Anleitung, reparieren, Hilfe anfordern" \
    "$HELFER" "" help-contents || return 1
  { kbuildsycoca6 || kbuildsycoca5; } >/dev/null 2>&1 || true
}

move_old_shortcuts() {
  local f
  for f in "$APPS_DIR"/*.desktop "$DESKTOP_DIR"/*.desktop; do
    [ -f "$f" ] || continue
    case "$f" in
      "$MENU_ENTRY"|"$DESKTOP_DIR/WowUp.desktop"|"$SPOKEN_MENU_ENTRY"|"$DESKTOP_DIR/Spoken-Manager.desktop") continue ;;
    esac
    grep -qiE '^Exec=.*(wowup|spoken-manager)[^/]*\.appimage' "$f" 2>/dev/null || continue
    mkdir -p "$OLD_SHORTCUTS_DIR" 2>/dev/null &&
      mv -f "$f" "$OLD_SHORTCUTS_DIR/" 2>/dev/null &&
      info "$T_OLD_SHORTCUT ${f##*/}"
  done
  return 0
}

# German voices: the Manager's settings, its game list, the empty pack folders, a space check.
# Problems become a "Hinweis"; WowUp works without this.
setup_spoken() {
  # Only a change needs the Manager closed (it would overwrite its settings when it quits)
  if python3 "$PY" spoken-config-check "$SPOKEN_CONFIG_DIR" "$FOREVER_DIR" "$ADDONS_DIR" "$SPOKEN_INFO" $SPOKEN_PACKS 2>/dev/null; then
    info "$T_SPOKEN_KNOWN"
  elif [ "$AUTO" = 1 ] && pgrep -f "$spoken_running_pattern" >/dev/null 2>&1; then
    info "$(printf "$T_RUNNING_LATER" "Der Spoken Manager")"
    DEFERRED=1
  else
    stop_spoken
    if ! python3 "$PY" spoken-config "$SPOKEN_CONFIG_DIR" "$FOREVER_DIR" "$ADDONS_DIR" "$SPOKEN_INFO" $SPOKEN_PACKS; then
      warn "$T_WARN_SPOKEN_SETUP" SPOKEN-SETTINGS
      return 0
    fi
  fi
  # Status reports at each start until everything has arrived (see the start helper)
  if python3 "$PY" spoken-status "$SPOKEN_INFO" >/dev/null 2>&1; then
    rm -f "$STATE_DIR/spoken-pending"
    info "(Spoken und alle deutschen Sprachpakete sind schon da)"
    return 0
  fi
  # (the self-update keeps the count of status reports sent so far)
  [ "$AUTO" = 1 ] && [ -f "$STATE_DIR/spoken-pending" ] || echo 0 >"$STATE_DIR/spoken-pending"
  free_up_space "$ADDONS_DIR" "$SPOKEN_MIN_FREE_KB" "$T_SPACE_FOR_VOICES" || warn "$T_WARN_SPOKEN_SPACE" SPOKEN-SPACE
  return 0
}

# Addons WowUp cannot install: unpacked from their zips (BUNDLE_JSON). A failed one is a "Hinweis".
install_bundles() {
  local name url sha n=0 zip folders
  while IFS=$'\t' read -r name url sha; do
    n=$((n + 1))
    zip="$WORK/bundle-$n.zip"
    info "$name …"
    if ! retry fetch_zip "$url" "$zip"; then
      warn "$T_WARN_BUNDLE $name" "BUNDLE-DL-$n"
    elif ! folders="$(python3 "$PY" bundle-install "$zip" "$sha" "$ADDONS_DIR" "$(dirname "$ADDONS_DIR")/wowup-setup-backup")"; then
      warn "$T_WARN_BUNDLE $name" "BUNDLE-ZIP-$n"
    else
      info "$T_BUNDLE_OK $name ($(printf '%s' "$folders" | tr '\n' ' '))"
    fi
    rm -f "$zip"
  done <"$WORK/bundles.tsv"
  return 0
}

# The addons of ADDONS_JSON, into every WoW: Forever found (see there). A missing one is a
# "Hinweis" (the self-update tries again after a day); WowUp's Import is the fallback then.
install_addons() {
  local ct exe dir dirs=() device="" rc st d name note missing
  [ -s "$WORK/addon-names.txt" ] || return 0
  progress_text "$T_ADDONS_INSTALLING"
  info "$T_ADDONS_INSTALLING"
  while IFS=$'\t' read -r ct _ exe; do
    [ "$ct" = 10 ] || continue
    dir="$(python3 "$PY" addons-dir "$exe")" && [ -d "$dir" ] && dirs+=("$dir")
  done <"$WORK/clients.tsv"
  if [ "${#dirs[@]}" -eq 0 ]; then
    warn "$T_WARN_ADDONS $(paste -sd, "$WORK/addon-names.txt" | sed 's/,/, /g')" ADDONS-NODIR
    return 0
  fi
  read -r device <"$STATE_DIR/device-id" 2>/dev/null
  WOWUP_ADDON_MIRROR="$ADDON_MIRROR" WOWUP_ADDON_TOKEN="$REPORT_TOKEN" WOWUP_DEVICE_ID="$device" \
    timeout 3600 python3 "$PY" addons-install "$WORK/addons.json" "$ADDON_STATE" "$WORK" "${dirs[@]}" \
    >"$WORK/addons.out"
  rc=$?
  [ "$rc" -eq 0 ] || echo "    (die Addon-Installation endete mit Fehlercode $rc)"
  while IFS=$'\t' read -r st d name note; do
    [ "${#dirs[@]}" -gt 1 ] && note="$note | $d"
    case "$st" in
      OK) info "$T_BUNDLE_OK $name ($note)" ;;
      SAME) info "$name: $T_ADDON_SAME ($note)" ;;
      KEEP) info "$name: $note" ;;
      FAIL) info "$name: FEHLT ($note)" ;;
    esac
  done <"$WORK/addons.out"
  # Missing: every addon that is not OK, SAME or KEEP in each of the folders
  missing="$(awk -F'\t' -v n="${#dirs[@]}" 'NR == FNR { want[$0] = 1; next }
      $1 ~ /^(OK|SAME|KEEP)$/ { ok[$3]++ } END { for (a in want) if (ok[a] < n) print a }' \
      "$WORK/addon-names.txt" "$WORK/addons.out" | sort | paste -sd, - | sed 's/,/, /g')"
  if [ -n "$missing" ]; then
    warn "$T_WARN_ADDONS $missing" ADDONS-MISSING
  else
    ADDONS_INSTALLED=1
  fi
  return 0
}

# Writes WowUp-Protokoll.txt to the desktop: the setup log plus everything needed to find a
# problem from afar. Runs at the end of every run, also after an error or when the window is
# closed early, so the file on the desktop is always from the latest run. Every part is best
# effort and the output goes only into the file (the terminal may already be gone).
write_report() {  # write_report <exit code>
  local rc="$1" tmp="$STATE_DIR/protokoll.tmp" f
  REPORT_WRITTEN=1
  sleep 1   # let tee write the last lines into the log
  {
    echo "WowUp-Protokoll | Einrichtung Version $SETUP_VERSION | $(date '+%Y-%m-%d %H:%M:%S')"
    if [ "$rc" -ne 0 ]; then echo "Ergebnis: FEHLER (exit $rc)"
    elif [ -n "$WARN_CODES" ]; then echo "Ergebnis: OK mit Hinweisen ($WARN_CODES)"
    else echo "Ergebnis: OK"; fi
    [ "$AUTO" = 1 ] && echo "Modus: automatische Aktualisierung (ohne Fenster)"
    echo
    cat "$LOG"
    echo
    echo "==================== Details für die Fehlersuche ===================="
    echo "--- System"
    uname -a
    grep -s -E '^(PRETTY_NAME|VERSION_ID|BUILD_ID)=' /etc/os-release
    echo "Sitzung: ${XDG_SESSION_TYPE:-?} | Desktop: ${XDG_CURRENT_DESKTOP:-?} | DISPLAY=${DISPLAY:-} | WAYLAND_DISPLAY=${WAYLAND_DISPLAY:-}"
    echo "FUSE2: $(ldconfig -p 2>/dev/null | grep -c 'libfuse.so.2') | /dev/fuse: $([ -e /dev/fuse ] && echo ja || echo nein)"
    df -h "$HOME" /tmp
    echo; echo "--- Gefundene WoW-Programme (roh, dann ausgewertet)"
    [ -n "$WORK" ] && cat "$WORK/candidates.txt" && echo "--" && cat "$WORK/clients.tsv"
    echo; echo "--- WowUp-Einstellungen"
    [ -f "$PY" ] && timeout 60 python3 "$PY" report "$WOWUP_CONFIG_DIR/preferences.json"
    echo; echo "--- Installierte Dateien"
    ls -la "$INSTALL_DIR" "$STATE_DIR" "$OLD_SHORTCUTS_DIR"
    echo; echo "--- Dateien mit WowUp oder CurseForge im Namen (z. B. von früheren Versuchen)"
    timeout 60 find "$HOME" -maxdepth 4 \
      \( -path "$WOWUP_CONFIG_DIR" -o -path "$HOME/.cache" -o -path "$HOME/.local/share/Steam" \) -prune \
      -o \( -iname '*wowup*' -o -iname '*curseforge*' \) -print | head -n 60
    echo; echo "--- Verknüpfungen, die WowUp erwähnen"
    grep -il wowup "$APPS_DIR"/*.desktop "$DESKTOP_DIR"/*.desktop
    echo; echo "--- Steam-Verknüpfungen (Spielmodus) mit WowUp"
    for f in "$HOME"/.local/share/Steam/userdata/*/config/shortcuts.vdf; do
      [ -f "$f" ] && echo "$f:" && LC_ALL=C grep -aoiE '[[:print:]]*wowup[[:print:]]*' "$f" | head -n 10
    done
    echo; echo "--- Laufende WowUp-Programme"
    pgrep -af "$wowup_running_pattern" | cut -c1-250
    echo; echo "--- start.log (Ende)"
    tail -n 80 "$START_LOG"
    echo; echo "--- WowUps eigenes Log (Ende, ohne Zeilen mit Zugangsdaten)"
    for f in "$WOWUP_CONFIG_DIR"/logs/*.log; do
      [ -f "$f" ] && echo "[$f]" && tail -n 80 "$f" | grep -viE 'token|auth|passw|secret|api.?key|cookie'
    done
    echo; echo "--- Spoken Manager und deutsche Stimmen"
    [ -f "$SPOKEN_INFO" ] && timeout 60 python3 "$PY" spoken-status "$SPOKEN_INFO"
    echo "Statusberichte noch offen: $(cat "$STATE_DIR/spoken-pending" 2>/dev/null || echo nein)"
    ls -la "$SPOKEN_CONFIG_DIR" "$AUTOSTART_DIR"
    pgrep -af "$spoken_running_pattern" | cut -c1-250
    echo "[spoken-start.log, Ende]"; tail -n 40 "$SPOKEN_START_LOG"
    echo; echo "--- Addons (von dieser Einrichtung installiert)"
    [ -n "$WORK" ] && cat "$WORK/addons.out"
    echo "[addons-installed.json]"; cat "$ADDON_STATE"
    echo; echo "--- Selbst-Update"
    ls -la "$UPDATER" "$INSTALLED_SETUP" "$UPDATE_AUTOSTART"
    grep -E '^[0-9]{4}-[0-9]{2}-[0-9]{2} ' "$STATE_DIR/update.log" | tail -n 15
    echo; echo "--- Berichte an den Helfer (send.log, Ende)"
    tail -n 10 "$STATE_DIR/send.log"
  } >"$tmp" 2>&1
  mv -f "$tmp" "$REPORT_FILE" 2>/dev/null || cp -f "$tmp" "$REPORT_FILE" 2>/dev/null
  local kind=setup
  [ "$AUTO" = 1 ] && kind=update
  if [ "$rc" -ne 0 ]; then send_report "$kind" error "$REPORT_FILE"
  elif [ -n "$WARN_CODES" ]; then send_report "$kind" warn "$REPORT_FILE"
  else send_report "$kind" ok "$REPORT_FILE"; fi
  return 0
}

# EXIT trap: the report is written however the setup ends
finish() {
  trap '' PIPE   # the terminal may be closed already
  reopen_steam
  progress_close
  [ "$REPORT_WRITTEN" = 1 ] || write_report "$1"
  [ "$AUTO" = 1 ] && rm -f "$AUTO_MARKER"
  [ -n "$WORK" ] && rm -rf "$WORK"
}

launch_detached() {  # launch_detached <start helper>
  # The lock (fd 9) is closed for the app, so a later setup run is not blocked while it runs
  if command -v setsid >/dev/null 2>&1; then
    WOWUP_FROM_SETUP=1 setsid -f "$1" >/dev/null 2>&1 </dev/null 9>&-
  else
    WOWUP_FROM_SETUP=1 nohup "$1" >/dev/null 2>&1 </dev/null 9>&- &
  fi
}
start_wowup() { launch_detached "$LAUNCHER"; }

# The Spoken Manager starts before WowUp, so WowUp's window ends up in front of it
start_spoken() {
  rm -f "$SPOKEN_START_FAILED_MARKER"
  SPOKEN_STARTED_AT=$SECONDS
  if pgrep -f "$spoken_running_pattern" >/dev/null 2>&1; then
    SPOKEN_WAS_RUNNING=1
    return 0
  fi
  launch_detached "$SPOKEN_LAUNCHER"
}

# The start helper needs up to 20 seconds per way of starting to tell a failed start
check_spoken() {
  local _
  if [ "$SPOKEN_WAS_RUNNING" = 1 ]; then
    info "$(printf "$T_ALREADY_RUNNING" "Der Spoken Manager")"
    return 0
  fi
  for _ in $(seq 1 75); do
    if [ -f "$SPOKEN_START_FAILED_MARKER" ]; then
      echo "--- spoken-start.log (Ende):"; tail -n 40 "$SPOKEN_START_LOG" 2>/dev/null
      warn "$T_WARN_SPOKEN_START" SPOKEN-START
      return 0
    fi
    [ $((SECONDS - SPOKEN_STARTED_AT)) -ge 25 ] && break
    sleep 1
  done
  if pgrep -f "$spoken_running_pattern" >/dev/null 2>&1; then info "$T_SPOKEN_START_OK"
  else echo "(Start des Spoken Managers nicht bestätigt, Einrichtung geht trotzdem weiter)"; fi
  return 0
}

# Starts WowUp and waits (up to a minute) until it is up, so the instructions open on top of it.
# Only a crash fails the setup: the start helper leaves a marker when every way of starting
# WowUp failed. Not being able to confirm the start is never treated as an error.
start_and_check_wowup() {
  local since _
  if pgrep -f "$wowup_running_pattern" >/dev/null 2>&1; then
    info "$(printf "$T_ALREADY_RUNNING" WowUp)"
    return 0
  fi
  rm -f "$START_FAILED_MARKER"
  since="$(date +%s)"
  sleep 1
  start_wowup
  for _ in $(seq 1 60); do
    sleep 1
    if [ -f "$START_FAILED_MARKER" ]; then
      echo "--- start.log (Ende):"; tail -n 60 "$START_LOG" 2>/dev/null
      fail "$T_ERR_START" START
    fi
    if python3 "$PY" verify "$WOWUP_CONFIG_DIR/preferences.json" "$since" 2>/dev/null; then
      info "$T_START_OK"
      sleep 5   # let WowUp's window come up
      return 0
    fi
  done
  echo "(Start von WowUp nicht bestätigt, Einrichtung geht trotzdem weiter)"
  return 0
}

# =============================================================================
# Main
# =============================================================================
WORK="" REPORT_WRITTEN=0 REPORT_SENT=off WARN_CODES="" WARN_TEXT="" SPOKEN_READY=0 SPOKEN_STARTED_AT=0
SPOKEN_WAS_RUNNING=0 ADDONS_INSTALLED=0 DEFERRED=0 SELF_COPY=""

# The self-update's runs (WOWUP_AUTO_UPDATE=1, see the top of this file): no window, no start
if [ "$AUTO" = 1 ]; then
  export WOWUP_NO_POPUPS=1 WOWUP_NO_START=1 WOWUP_GUI=0
fi

# The launcher starts the setup without a terminal (WOWUP_GUI=1): then a progress window shows
# the steps. Without kdialog it falls back to a terminal window, as before. (Before the lock,
# so the terminal's copy can take it.)
GUI=0
if [ "${WOWUP_GUI:-0}" = 1 ] && [ "${WOWUP_NO_POPUPS:-0}" != 1 ]; then
  if [ -n "${DISPLAY:-}${WAYLAND_DISPLAY:-}" ] && command -v kdialog >/dev/null 2>&1 &&
     command -v dbus-send >/dev/null 2>&1; then
    GUI=1
  elif command -v konsole >/dev/null 2>&1 && [ -z "${WOWUP_IN_KONSOLE:-}" ]; then
    WOWUP_GUI=0 WOWUP_IN_KONSOLE=1 exec konsole --hold -e bash "$0"
  fi
fi
if ! mkdir -p "$STATE_DIR" "$INSTALL_DIR" "$APPS_DIR" "$DESKTOP_DIR"; then
  printf '%b\n' "$T_ERR_SETUP (Fehlercode: MKDIR)"
  popup error "$T_ERR_SETUP\n\n(Fehlercode: MKDIR)"
  exit 1
fi

# Only one setup at a time (double-clicked twice, or clicked again while it runs).
# Best effort: without flock, or if the lock file cannot be opened, the setup just runs.
if command -v flock >/dev/null 2>&1 && { exec 9>"$STATE_DIR/lock"; } 2>/dev/null; then
  if ! flock -n 9; then
    # The self-update has no window: wait for it rather than point to "another window"
    if [ "$AUTO" != 1 ] && [ -f "$AUTO_MARKER" ]; then
      printf '%b\n' "$T_WAIT_AUTO"
      progress_open "$T_WAIT_AUTO"
    fi
    if [ "$AUTO" = 1 ] || [ ! -f "$AUTO_MARKER" ] || ! flock -w 1800 9; then
      progress_close
      popup info "$T_ERR_RUNNING"
      printf '%b\n' "$T_ERR_RUNNING"
      exit 0
    fi
  fi
fi
[ "$AUTO" = 1 ] && echo $$ >"$AUTO_MARKER" 2>/dev/null

# The download progress bar goes to the terminal only, not into the log
if { : >/dev/tty; } 2>/dev/null; then TTY=/dev/tty; else TTY=/dev/null; fi
: >"$LOG"
exec > >(tee -a "$LOG") 2>&1
# From here on, every way the setup can end leaves WowUp-Protokoll.txt on the desktop,
# also closing the window early (HUP) or Ctrl+C. Closing the window also ends tee, and the
# next output would then kill the script with SIGPIPE before the report is written, so
# SIGPIPE ends it the same orderly way.
trap 'finish $?' EXIT
trap 'exit 129' HUP
trap 'exit 130' INT
trap 'exit 141' PIPE
trap 'exit 143' TERM
if [ -n "$PROGRESS" ]; then progress_text "$T_STARTING"; else progress_open "$T_STARTING"; fi
write_sender   # first, so even the earliest failure can be reported
echo "===== WowUp-Einrichtung $(date '+%Y-%m-%d %H:%M:%S') | Version $SETUP_VERSION ====="
echo "System: $(grep -s '^PRETTY_NAME=' /etc/os-release | cut -d= -f2 | tr -d '"')" \
     "$(grep -s '^VERSION_ID=' /etc/os-release | cut -d= -f2 | tr -d '"')" \
     "| Sitzung: ${XDG_SESSION_TYPE:-?}" \
     "| FUSE2: $(ldconfig -p 2>/dev/null | grep -q 'libfuse.so.2' && echo ja || echo nein)" \
     "| Benutzer: $(id -un) | Home: $HOME"

[ "$(id -u)" -ne 0 ] || fail "$T_ERR_ROOT" ROOT
for tool in curl python3; do
  command -v "$tool" >/dev/null 2>&1 || fail "$T_ERR_TOOLS" "TOOLS-$tool"
done
rm -f "$DESKTOP_DIR/WowUp-Einrichtung-Problem.txt"   # report file name of older versions
rm -rf "$STATE_DIR"/tmp.* "$STATE_DIR"/icon.* "$STATE_DIR"/protokoll.tmp 2>/dev/null   # leftovers of an interrupted run
write_helper || fail "$T_ERR_SETUP" HELPER
WORK="$(mktemp -d "$STATE_DIR/tmp.XXXXXX")" || { WORK=""; fail "$T_ERR_SETUP" TMP; }
# A copy of this script: after a complete run it becomes INSTALLED_SETUP, which the
# self-update compares new releases with
if [ -f "$0" ] && grep -qx '# WOWUP-SETUP-END' "$0" 2>/dev/null && cp -f "$0" "$WORK/self.sh" 2>/dev/null; then
  SELF_COPY="$WORK/self.sh"
fi
# Room for the downloads; if it is short, the player may uninstall a game or two
free_up_space "$HOME" "$MIN_FREE_KB" "$T_SPACE_FOR_SETUP" || fail "$T_ERR_SPACE" SPACE

# --- 1. Find World of Warcraft ------------------------------------------------
say "$T_STEP1"
find_wow_executables >"$WORK/candidates.txt"
python3 "$PY" scan "$WORK/candidates.txt" >"$WORK/clients.tsv" || fail "$T_ERR_SETUP" SCAN
[ -s "$WORK/clients.tsv" ] || fail "$T_ERR_NO_WOW" NO-WOW
while IFS=$'\t' read -r _ name path; do
  info "$T_FOUND $name – $path"
done <"$WORK/clients.tsv"
# The addons are for WoW: Forever. Pointing WowUp at another version would look like a success
# while every addon install fails, so a missing Forever stops here, with the report.
grep -q $'^10\t' "$WORK/clients.tsv" || fail "$T_ERR_NO_FOREVER" NO-FOREVER

# Mistakes in the two addon lists are mistakes in this script: they stop the setup here, before
# anything is changed, so they cannot pass silently (the tests check it)
ADDON_COUNT="$(printf '%s' "$ADDON_IMPORT_JSON" | python3 "$PY" addons "$ADDON_FILE")" || fail "$T_ERR_SETUP" ADDON-LIST
printf '%s' "$BUNDLE_JSON" | python3 "$PY" bundle-list >"$WORK/bundles.tsv" || fail "$T_ERR_SETUP" BUNDLE-LIST
printf '%s' "$ADDONS_JSON" >"$WORK/addons.json" &&
  python3 "$PY" addons-list <"$WORK/addons.json" >"$WORK/addon-names.txt" || fail "$T_ERR_SETUP" ADDONS-LIST

# --- 2. Download WowUp and the Spoken Manager -----------------------------------
say "$T_STEP2"
if ! fetch_appimage wowup; then
  case "$FETCH_CODE" in
    DL-*) fail "$T_ERR_DOWNLOAD" "$FETCH_CODE" ;;
    CHECKSUM) fail "$T_ERR_CHECKSUM" CHECKSUM ;;
    *) fail "$T_ERR_SETUP" "$FETCH_CODE" ;;
  esac
fi
SPOKEN_READY=1
if ! fetch_appimage spoken; then
  # A Manager installed by an earlier run keeps working (and updates itself): keep using it
  if [ -x "$SPOKEN_APPIMAGE" ] && [ "$(stat -c %s "$SPOKEN_APPIMAGE" 2>/dev/null || echo 0)" -gt 50000000 ]; then
    echo "(Spoken Manager: Download nicht möglich ($FETCH_CODE), die vorhandene Version bleibt)"
  else
    SPOKEN_READY=0
    warn "$T_WARN_SPOKEN_DL" "$FETCH_CODE"
  fi
fi

# --- 3. Tell WowUp where WoW is -------------------------------------------------
say "$T_STEP3"
# Only a change needs WowUp closed (it would overwrite its settings when it quits)
if python3 "$PY" configure "$WOWUP_CONFIG_DIR" "$WORK/clients.tsv" "$WOWUP_LANGUAGE" check 2>/dev/null; then
  info "$T_WOWUP_KNOWN"
elif [ "$AUTO" = 1 ] && pgrep -f "$wowup_running_pattern" >/dev/null 2>&1; then
  info "$(printf "$T_RUNNING_LATER" WowUp)"
  DEFERRED=1
else
  stop_wowup
  python3 "$PY" configure "$WOWUP_CONFIG_DIR" "$WORK/clients.tsv" "$WOWUP_LANGUAGE" || fail "$T_ERR_SETUP" SETTINGS
fi
# The WoW: Forever that WowUp now manages gets the voice packs and the bundled addons
FOREVER_DIR="" ADDONS_DIR=""
{ read -r FOREVER_DIR; read -r ADDONS_DIR; } < <(python3 "$PY" selected "$WOWUP_CONFIG_DIR/preferences.json")

# --- 4. German voices and bundled addons -------------------------------------------
say "$T_STEP4"
if [ -z "$ADDONS_DIR" ] || [ ! -d "$ADDONS_DIR" ]; then
  warn "$T_WARN_SPOKEN_SETUP" ADDONS-DIR
  [ -s "$WORK/bundles.tsv" ] && warn "$T_WARN_BUNDLE $(cut -f1 "$WORK/bundles.tsv" | paste -sd, -)" BUNDLE-DIR
else
  [ "$SPOKEN_READY" = 1 ] && setup_spoken
  install_bundles
fi
install_addons

# --- 5. Shortcuts ------------------------------------------------------------------
say "$T_STEP5"
write_launcher "$LAUNCHER" "$APPIMAGE" "WowUp" wowup || fail "$T_ERR_SETUP" LAUNCHER
extract_icon "$APPIMAGE" "$STATE_DIR/wowup.png"
move_old_shortcuts
write_menu_entries || fail "$T_ERR_SETUP" MENU
if [ "$SPOKEN_READY" = 1 ]; then
  extract_icon "$SPOKEN_APPIMAGE" "$STATE_DIR/spoken-manager.png"
  if ! write_launcher "$SPOKEN_LAUNCHER" "$SPOKEN_APPIMAGE" "Spoken Manager" spoken || ! write_spoken_entries; then
    SPOKEN_READY=0
    warn "$T_WARN_SPOKEN_SETUP" SPOKEN-MENU
  fi
fi
write_helfer || warn "$T_WARN_HELFER" HELFER
write_updater || warn "$T_WARN_UPDATER" UPDATER

# --- 6. Start the Spoken Manager and WowUp, show the remaining steps -----------------
if [ "${WOWUP_NO_START:-0}" != 1 ]; then
  say "$T_STEP6"
  [ "$SPOKEN_READY" = 1 ] && start_spoken
  start_and_check_wowup
  [ "$SPOKEN_READY" = 1 ] && check_spoken
fi

MESSAGE="$T_DONE$T_FIRST_RUN"
if [ "$ADDONS_INSTALLED" = 1 ]; then
  MESSAGE="$MESSAGE$T_ADDONS_DONE"
elif [ "${ADDON_COUNT:-0}" -gt 0 ] 2>/dev/null && [ "$AUTO" != 1 ]; then
  # The list goes on the clipboard for "Einfügen", and on the desktop in case that fails
  cp -f "$ADDON_FILE" "$ADDON_DESKTOP_FILE"
  copy_to_clipboard "$ADDON_FILE" || echo "(Zwischenablage nicht verfügbar)"
  MESSAGE="$MESSAGE$T_IMPORT$T_IMPORT_FALLBACK"
fi
[ "$SPOKEN_READY" = 1 ] && [ -f "$STATE_DIR/spoken-pending" ] && MESSAGE="$MESSAGE$T_SPOKEN"

say "$T_DONE"
printf '%b\n' "${MESSAGE#"$T_DONE"}"
# The setup is complete here. This version counts as installed (the self-update compares new
# releases with it); something missing or put off makes the self-update come back after a day.
if [ -n "$SELF_COPY" ] && cp -f "$SELF_COPY" "$INSTALLED_SETUP.tmp" 2>/dev/null; then
  mv -f "$INSTALLED_SETUP.tmp" "$INSTALLED_SETUP"
fi
case " $WARN_CODES " in
  *" ADDONS-MISSING "*|*" ADDONS-NODIR "*) : >"$STATE_DIR/rerun-soon" ;;
  *) if [ "$DEFERRED" = 1 ]; then : >"$STATE_DIR/rerun-soon"; else rm -f "$STATE_DIR/rerun-soon"; fi ;;
esac
# Write the report now, so closing the window while the message below is open does not turn
# the result into an error
write_report 0
if [ -n "$WARN_TEXT" ]; then
  # Problems that did not stop the setup come first, with what happens to the report
  if [ "$REPORT_SENT" = off ]; then WARN_TEXT="$WARN_TEXT$T_WARN_REPORT_LOCAL"; else WARN_TEXT="$WARN_TEXT$T_WARN_REPORT"; fi
  printf '%b\n' "${WARN_TEXT#'\n\n'}"
  MESSAGE="$T_DONE$WARN_TEXT${MESSAGE#"$T_DONE"}"
fi
progress_value 6
progress_close
popup_guide "$MESSAGE" wowup
[ "$GUI" = 1 ] || say "$T_CLOSE_WINDOW"
exit 0
# The launcher runs this script only if the next line arrived exactly like this (complete
# download, no Windows line endings). Keep it the last line.
# WOWUP-SETUP-END
