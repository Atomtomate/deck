# WoW: Forever on the Steam Deck: setup

A semi-one-click setup for World of Warcraft: Forever on a Steam Deck (SteamOS desktop mode, no
root, no typing). It installs and connects:

- **WowUp** with an addon list ready to import (Questie, Pawn, Baganator + Syndicator, TomTom,
  GTFO, Dialogue UI, What's Training?, Dejunk, MinimapButtonButton)
- the **Spoken Manager**, set up so it installs **German voices** for quests, gossip, places,
  books and bosses by itself
- the **WoW-Helfer**, a small window with big buttons: take over the addons, open the picture
  guide, start WowUp or the voices, check and repair everything, ask for help
- start-menu, desktop and autostart entries, and cleanup of earlier attempts
- a **report** after every run (and when a start fails) to the receiver in `server/`, so
  problems can be fixed from afar; the player is told about this in the guide

Everything the player sees is in German.

## How it is delivered

The player opens the picture guide, **https://atomtomate.github.io/deck/** (`docs/`, served by
GitHub Pages), and follows its six steps. Its download button fetches
`WowUp-installieren.desktop` from the newest release. Double-clicking it downloads the newest
release's `install-wowup.sh` and runs it, but only if its last line is `# WOWUP-SETUP-END` (so a
cut-off download or an error page never runs). Fixing the script and publishing a new release is
therefore enough: running the same launcher again, or "Alles prüfen und reparieren" in the
WoW-Helfer, picks up the fix.

No terminal opens: the setup shows a small progress window (kdialog, driven over D-Bus) with
"Schritt N von 6" and what it is doing, and its messages as popups. Where kdialog or D-Bus is
missing it reopens itself in Konsole instead.

When the home folder (setup) or the drive with World of Warcraft (German voices) is short of
space, the setup offers the biggest installed Steam games on that drive in a list (size, last
played, whether saves are in the Steam Cloud; kdialog's "checklist" has no tick boxes on Plasma 6,
a click highlights a line, so the question says so). Nothing is uninstalled unless picked, and
cancelling just ends the setup (or skips the voices) with the usual message. A picked game is
always removed:

1. Steam open: Steam's own uninstall (`steam://uninstall/<appid>`, Steam asks once more). The
   setup waits up to 90 s for the game's manifest to disappear.
2. Steam not open, or it did not uninstall: the setup closes Steam (`steam -shutdown`, then
   TERM, and KILL only 20 s later, so Steam cannot keep the game in its list; never when the
   setup itself was started from Steam), and `helper.py remove-game`
   deletes the manifest, the game folder, its shader cache, workshop items and unfinished
   downloads. Proton saves (`compatdata`, where WoW itself lives too) and Steam Cloud data stay.
   Steam is reopened in the tray, also when the setup is interrupted.
   `remove-game` refuses anything that is not plainly one game's own real folder inside the
   library: empty or path-like folder names, links (also a linked `steamapps` or `common`),
   missing folders, folders two games share, WoW and Steam's tools, manifests that do not match
   their file name. Refusing touches nothing.

The setup's closing message has a button "Anleitung mit Bildern" that opens the guide at the
WowUp step; the helper links to the addon step. The page's sections have fixed ids
(`desktop`, `laden`, `starten`, `wowup`, `addons`, `fertig`, `hilfe`), so keep them.

## Publishing a new version

1. After changing `helfer/wowup-helfer.sh`: `python3 helfer/embed.py` (copies it into
   `install-wowup.sh`, which writes it on the Deck).
2. `bash tests/run-tests.sh` (Linux or WSL with python3 and curl) must pass.
3. Push `main` (the guide updates itself), then
   `gh release create deck-vN install-wowup.sh WowUp-installieren.desktop --title "…" --notes "…"`.
   The newest release is what `releases/latest/download/…` points at. Tags are `deck-v1`,
   `deck-v2`, …

## Files

| File | What it is |
|---|---|
| `install-wowup.sh` | the setup; its header documents settings, steps, error codes and the call home |
| `WowUp-installieren.desktop` | the launcher the player downloads |
| `docs/` | the picture guide (German): `index.html`, screenshots in `img/` |
| `helfer/` | the WoW-Helfer window (`wowup-helfer.sh`) and `embed.py` |
| `server/` | the report receiver and its deploy script (see [server/README.md](server/README.md)) |
| `tests/` | `run-tests.sh` (setup, freeing space, progress window, launcher, guide button, call home, receiver, helper), `test-helfer.sh` (the WoW-Helfer window), `test-deploy.sh` (server deploy; needs Docker) |
| `notes/addons.md` | why these addons, and what was left out |
| `notes/companion.md` | where the Forever Friends addon and companion would fit in |
