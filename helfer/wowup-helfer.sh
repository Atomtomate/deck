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

⋮ → „Addons importieren/exportieren“ → „Import“ → „Einfügen“ → „Import“ → „Installieren“

Die Anleitung mit Bildern ist im Browser geöffnet."
T_MSG_NOCOPY="Die Liste konnte nicht kopiert werden. Du findest sie in der Datei „WowUp-Addonliste.txt“ auf dem Desktop. Die Anleitung mit Bildern ist im Browser geöffnet."
T_MSG_HELP_SENT="Die Person, die das hier eingerichtet hat, hat eine Nachricht von dir bekommen und meldet sich bei dir."
T_MSG_HELP_QUEUED="Die Nachricht ist fertig und wird gesendet, sobald das Steam Deck Internet hat. Die Person, die das hier eingerichtet hat, meldet sich dann bei dir."
T_MSG_HELP_NONE="Die Nachricht konnte nicht gesendet werden. Bitte schick die Datei „WowUp-Protokoll.txt“ vom Desktop an die Person, die das hier eingerichtet hat."
T_MSG_NODIALOG="Weder kdialog noch zenity ist installiert."

HAVE_KDIALOG=0
command -v kdialog >/dev/null 2>&1 && HAVE_KDIALOG=1
HAVE_ZENITY=0
command -v zenity >/dev/null 2>&1 && HAVE_ZENITY=1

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
  local copied=0
  copy_to_clipboard "$src" && copied=1
  detach "$LAUNCHER"
  detach xdg-open "$GUIDE_ADDONS_URL"
  if [ "$copied" = 1 ]; then msg "$T_MSG_COPIED"; else msg "$T_MSG_NOCOPY"; fi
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
      2) detach xdg-open "$GUIDE_URL" ;;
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
