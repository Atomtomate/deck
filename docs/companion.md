# Where the Forever Friends companion fits in

Notes for adding the Forever Friends addon and its companion (`Atomtomate/wow-forever-addons`)
to this setup. Nothing of it is built yet.

## What the setup is

`install-wowup.sh`, plain bash, no root. The player double-clicks `WowUp-installieren.desktop`,
which downloads the newest release's script and runs it in Konsole. It finds WoW: Forever under
Steam/Proton (home folder and SD cards), installs WowUp (AppImage) with an addon list to import,
the Spoken Manager with the German voice packs, start-menu/desktop/autostart entries, optional
addon zips (`BUNDLE_JSON`), and sends a report home after every run.

## What would suit it from the companion side

- A Linux x86-64 build as a **release asset with a stable name** and a **SHA-256** beside it
  (or in the release body), e.g. `releases/latest/download/ff-companion-linux-amd64`. The setup
  already downloads and checks AppImages this way (`fetch_appimage`), so the same pattern fits.
- A **non-interactive setup command** in the companion, e.g.
  `ff-companion setup --game-dir <path> [--hub <url>]`, that writes its own config and its own
  `systemd --user` unit or autostart entry. Then the setup only downloads, checks and calls it,
  and the companion owns everything it creates. If the companion would rather not, the setup
  can write a `~/.config/autostart` entry itself, as it does for the Spoken Manager.
- The browser approval (linking a PC to the hub) has to be something the player can click
  through with a mouse: a URL the companion opens with `xdg-open`, no typed codes.

## Who owns what

- **The setup** finds the game. The chosen WoW: Forever folder (resolved path) and its AddOns
  folder are recorded in `~/.local/share/wowup-setup/spoken.json` (`addons_dir`) after each run,
  and the setup can pass them to the companion as an argument.
- **The companion** owns the ForeverFriends addon (if it installs it) and everything about the
  hub. Then ForeverFriends must **not** also go into `BUNDLE_JSON` or WowUp's import list,
  or two installers would fight over one folder.
- **WowUp** owns the addons in its import list (its own `addons.json`); **the Spoken Manager**
  owns Spoken and the voice packs (its `state.json`); **the setup** owns only the zips in
  `BUNDLE_JSON` (it replaces those folders on every run and keeps backups).

## What has been tested

All of it in WSL against a fake Steam Deck home folder (`tests/run-tests.sh`), including real
WowUp and Spoken Manager AppImages and a full German voice-pack download. Nothing has run on a
real Steam Deck yet: the `.desktop` trust prompt, kdialog windows and AppImage (FUSE) start are
the parts only a real Deck can confirm.
