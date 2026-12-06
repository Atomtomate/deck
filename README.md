# WoW: Forever on the Steam Deck: setup

A semi-one-click setup for World of Warcraft: Forever on a Steam Deck (SteamOS desktop mode, no
root, no typing). It installs and connects:

- **WowUp**, and the addons installed straight into every WoW: Forever it finds (Questie, Pawn,
  Baganator + Syndicator, TomTom, GTFO, Dialogue UI, What's Training?, Dejunk,
  MinimapButtonButton): each from its author's newest release on GitHub or WowInterface, else
  from a copy on the server in `server/` that only known devices get. WowUp's Import list is
  only the fallback for an addon that could not be installed.
- the **Spoken Manager**, set up so it installs **German voices** for quests, gossip, places,
  books and bosses by itself
- the **WoW-Helfer**, a small window with big buttons: take over the addons, open the picture
  guide, start WowUp or the voices, check and repair everything, ask for help
- start-menu, desktop and autostart entries, and cleanup of earlier attempts
- a **report** after every run (and when a start fails) to the receiver in `server/`, so
  problems can be fixed from afar; the player is told about this in the guide
- a **self-update**: a new release reaches the Deck by itself, nothing has to be downloaded again

Running it again redoes nothing that is already right: WowUp and the Spoken Manager are closed
only when their settings really need a change, and AppImages and addons are downloaded only when
there is a newer version. An addon that WowUp or the player updated is left alone.

## Self-update

The setup leaves `~/.local/share/wowup-setup/self-update.sh`, started at every desktop login and
by every start of WowUp or the Spoken Manager; it acts at most every 6 hours. It downloads the
newest release's `install-wowup.sh` and, if that differs from the version that last ran on the
Deck, runs it once without any window (`WOWUP_AUTO_UPDATE=1`). Otherwise the installed version
runs that way once a week (daily while an addon is missing or something had to wait), so the
addons get their updates. Such a run never closes an open WowUp or Spoken Manager (that part
waits for the next run), asks nothing, and sends its report home as `<time>_update_<result>.txt`.
A release that fails three times is not tried again; the Deck keeps the last version that worked.
So: **publishing a release is all it takes**. The Deck's log is `update.log` next to the script.

## Addon copies on the server

Baganator, Syndicator and MinimapButtonButton are only on CurseForge and Wago (All Rights
Reserved, no public download the setup could use), so they come from a copy on the server; the
other addons have a copy there too, used only when their own source fails. The receiver hands a
copy out only with the report token and a device ID listed in its `devices.txt` (see
[server/README.md](server/README.md)). To refresh them, zip each addon folder from a WoW: Forever
`Interface/AddOns` (Questie's zip holds `Questie` and `QuestieDB`), named as in `ADDONS_JSON`'s
`"mirror"` entries, and deploy them with `deploy.sh --files`. A copy only fills a gap: it never
replaces an installed addon, and the author's own release replaces it once that works.

Everything the player sees is in German.

## How it is delivered

No browser is needed on the Deck. SteamOS's Firefox icon is only a stand-in that first installs
Firefox through Discover, and that step stopped the first real attempt. So:

1. Send the player the picture guide, **https://atomtomate.github.io/deck/** (`docs/`, served by
   GitHub Pages), to their phone. They read it there and do the steps on the Deck.
2. Send this line in Steam chat, as a message of its own:

   ```
   curl -fsSL https://atomtomate.github.io/deck/go | bash
   ```

   The guide shows them how to copy it (triple-click on "curl", Ctrl+C), open Konsole from the
   start menu, right-click → "Einfügen", and press Enter.

`docs/go` downloads the newest release's `install-wowup.sh` and runs it, but only if its last line
is `# WOWUP-SETUP-END` (so a cut-off download or an error page never runs). The setup runs in its
own session, so closing Konsole doesn't stop it. Everything in `docs/go` is inside a function that
only its last line calls, so a cut-off copy of `docs/go` runs nothing. Fixing the script and
publishing a new release is therefore enough: pasting the same line again, or "Alles prüfen und
reparieren" in the WoW-Helfer, picks up the fix.

`WowUp-installieren.desktop` (in every release) does the same from a double-click, for a Deck
that has a browser or a USB stick; the WoW-Helfer runs exactly its command.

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
WowUp step; the helper links to the addon step. Both appear only where a browser really opens: an
installed browser app (Flatpak), or any system that is not SteamOS. Otherwise they say where to
find the pictures in the guide on the phone. The page's sections have fixed ids
(`desktop`, `laden`, `starten`, `wowup`, `addons`, `fertig`, `hilfe`), so keep them.

## Publishing a new version

1. After changing `helfer/wowup-helfer.sh`: `python3 helfer/embed.py` (copies it into
   `install-wowup.sh`, which writes it on the Deck).
2. `bash tests/run-tests.sh` (Linux or WSL with python3 and curl) must pass. It never calls
   GitHub, WowInterface or the server for addons: `tests/fake-addon-sources.py` stands in.
3. Push `main` (the guide updates itself), then
   `gh release create deck-vN install-wowup.sh WowUp-installieren.desktop --title "…" --notes "…"`.
   The newest release is what `releases/latest/download/…` points at. Tags are `deck-v1`,
   `deck-v2`, … Decks with deck-v5 or newer pick it up by themselves (see Self-update).

## Files

| File | What it is |
|---|---|
| `install-wowup.sh` | the setup; its header documents settings, steps, error codes and the call home |
| `WowUp-installieren.desktop` | the launcher the player downloads |
| `docs/` | the picture guide (German): `index.html`, screenshots in `img/`; `go`, the start script behind the line pasted into Konsole |
| `helfer/` | the WoW-Helfer window (`wowup-helfer.sh`) and `embed.py` |
| `server/` | the report receiver and its deploy script (see [server/README.md](server/README.md)) |
| `tests/` | `run-tests.sh` (setup, addons, re-runs, self-update, freeing space, progress window, launcher, guide button, call home, receiver, helper), `fake-addon-sources.py` (its stand-in for the addon sources), `test-helfer.sh` (the WoW-Helfer window), `test-deploy.sh` (server deploy; needs Docker) |
| `notes/addons.md` | why these addons, and what was left out |
| `notes/companion.md` | where the Forever Friends addon and companion would fit in |
