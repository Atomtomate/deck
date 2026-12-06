# WoW: Forever on the Steam Deck: setup

A semi-one-click setup for World of Warcraft: Forever on a Steam Deck (SteamOS desktop mode, no
root, no typing). It installs and connects:

- **WowUp** with an addon list ready to import (Questie, Pawn, Baganator + Syndicator, TomTom,
  GTFO, Dialogue UI, What's Training?, Dejunk, MinimapButtonButton)
- the **Spoken Manager**, set up so it installs **German voices** for quests, gossip, places,
  books and bosses by itself
- start-menu, desktop and autostart entries, and cleanup of earlier attempts
- a **report** after every run (and when a start fails) to the receiver in `server/`, so
  problems can be fixed from afar; the player is told about this in the guide

Everything the player sees is in German. The player's guide is
[Anleitung-WowUp.md](Anleitung-WowUp.md).

## How it is delivered

The player downloads `WowUp-installieren.desktop` from the newest release:

    https://github.com/Atomtomate/wow-forever-deck-setup/releases/latest/download/WowUp-installieren.desktop

Double-clicking it opens a terminal that downloads the newest release's `install-wowup.sh` and
runs it, but only if its last line is `# WOWUP-SETUP-END` (so a cut-off download or an error
page never runs). Fixing the script and publishing a new release is therefore enough: running
the same launcher again picks up the fix.

## Publishing a new version

1. `bash tests/run-tests.sh` (Linux or WSL with python3 and curl) must pass.
2. `gh release create deck-vN install-wowup.sh WowUp-installieren.desktop --title "…" --notes "…"`
   The newest release is what `releases/latest/download/…` points at. Tags are `deck-v1`,
   `deck-v2`, …

## Files

| File | What it is |
|---|---|
| `install-wowup.sh` | the setup; its header documents settings, steps, error codes and the call home |
| `WowUp-installieren.desktop` | the launcher the player downloads |
| `Anleitung-WowUp.md` | the player's guide (German) |
| `server/` | the report receiver and its deploy script (see [server/README.md](server/README.md)) |
| `tests/` | `run-tests.sh` (setup, launcher, call home, receiver), `test-deploy.sh` (server deploy; needs Docker) |
| `docs/addons.md` | why these addons, and what was left out |
| `docs/companion.md` | where the Forever Friends addon and companion would fit in |
