"""Embeds helfer/wowup-helfer.sh into install-wowup.sh (once; later runs refresh the copy)."""
import re
import sys

root = sys.argv[1] if len(sys.argv) > 1 else __import__("os").path.dirname(__import__("os").path.dirname(__import__("os").path.abspath(__file__)))
inst_path = f"{root}/install-wowup.sh"
s = open(inst_path, encoding="utf-8", newline="").read()
helfer = open(f"{root}/helfer/wowup-helfer.sh", encoding="utf-8", newline="").read()
assert "\r" not in helfer and "\nHELFER_EOF\n" not in "\n" + helfer
if not helfer.endswith("\n"):
    helfer += "\n"


def rep(old, new):
    global s
    assert s.count(old) == 1, (old[:70], s.count(old))
    s = s.replace(old, new)


if "write_helfer()" in s:
    # refresh the embedded copy only
    s = re.sub(r"(cat >\"\$HELFER\.tmp\" <<'HELFER_EOF' \|\| return 1\n).*?(\nHELFER_EOF\n)",
               lambda m: m.group(1) + helfer.rstrip("\n") + m.group(2), s, count=1, flags=re.S)
else:
    rep('SPOKEN_MENU_ENTRY="$APPS_DIR/spoken-manager.desktop"\n',
        'SPOKEN_MENU_ENTRY="$APPS_DIR/spoken-manager.desktop"\n'
        '# The WoW-Helfer window: helfer/wowup-helfer.sh in the repository, embedded in write_helfer\n'
        'HELFER="$INSTALL_DIR/wowup-helfer.sh"\n'
        'HELFER_MENU_ENTRY="$APPS_DIR/wowup-helfer.desktop"\n')
    rep('#   5. adds WowUp and the Spoken Manager to the desktop and the app menu\n',
        '#   5. adds WowUp, the Spoken Manager and the WoW-Helfer (a window with big buttons:\n'
        '#      take over the addons, picture guide, repair, ask for help) to the desktop and the app menu\n')
    rep('T_WARN_BUNDLE=',
        'T_WARN_HELFER="Achtung: Der WoW-Helfer konnte nicht eingerichtet werden. WowUp funktioniert trotzdem."\n'
        'T_WARN_BUNDLE=')
    rep('move_old_shortcuts() {',
        "# The WoW-Helfer: the copy below must stay the same as helfer/wowup-helfer.sh (tests check it;\n"
        "# refresh it with python3 helfer/embed.py after changing that file)\n"
        "write_helfer() {\n"
        "  mkdir -p \"$INSTALL_DIR\" \"$APPS_DIR\" \"$DESKTOP_DIR\" || return 1\n"
        "  cat >\"$HELFER.tmp\" <<'HELFER_EOF' || return 1\n"
        + helfer +
        "HELFER_EOF\n"
        "  chmod +x \"$HELFER.tmp\" && mv -f \"$HELFER.tmp\" \"$HELFER\" || return 1\n"
        "  write_entry \"$HELFER_MENU_ENTRY\" \"$DESKTOP_DIR/WoW-Helfer.desktop\" \"WoW-Helfer\" \\\n"
        "    \"Hilfe für WowUp und World of Warcraft\" \"Addons übernehmen, Anleitung, reparieren, Hilfe anfordern\" \\\n"
        "    \"$HELFER\" \"\" help-contents || return 1\n"
        "  { kbuildsycoca6 || kbuildsycoca5; } >/dev/null 2>&1 || true\n"
        "}\n\n"
        "move_old_shortcuts() {")
    rep('    warn "$T_WARN_SPOKEN_SETUP" SPOKEN-MENU\n  fi\nfi\n',
        '    warn "$T_WARN_SPOKEN_SETUP" SPOKEN-MENU\n  fi\nfi\nwrite_helfer || warn "$T_WARN_HELFER" HELFER\n')

open(inst_path, "w", encoding="utf-8", newline="").write(s)
print("embedded", helfer.count("\n"), "lines")
