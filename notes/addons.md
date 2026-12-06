# WoW: Forever addons, version 2: revised shortlist

For: an older German player, German game client, Steam Deck in desktop mode, **mouse and keyboard**. Addons are installed by WowUp 2.25.x (Linux AppImage) plus whatever the setup script bundles. Spoken, its German voice packs and the group's own "Forever Friends" addon are handled separately and are left out.

Research date: Sun Dec 6 11:33 WEST 2026. Web only: nothing was downloaded, installed or signed into. It builds on `wow-forever-addons.md` (version 1). Data taken from version 1 without re-checking is marked "(v1)".

---

> **Decision for the setup's first version (6 Dec 2026):** the installer's WowUp import list has the 8 auto-updating Core addons (Questie, Pawn, Baganator, Syndicator, TomTom, GTFO, Dialogue UI, What's Training?) plus **Dejunk and MinimapButtonButton from Wago in place of Leatrix Plus**. Talents Forever is left out for now. Both CurseForge-only picks are "All Rights Reserved", so they cannot be bundled without the authors' permission, and WowUp could not update them.

## 1. Summary

**Core set (10 addons, 9 that he notices plus 1 required library)**

| Name | Delivery path | Wago ID or CurseForge project ID | License (bundled ones) |
|---|---|---|---|
| Questie | (a) Wago via WowUp | Wago `qv634BKb` | n/a |
| Pawn | (a) Wago via WowUp | Wago `R4N2k46L` | n/a |
| Baganator | (a) Wago via WowUp | Wago `4N2kdZ6L` | n/a |
| Syndicator (needed by Baganator) | (a) Wago via WowUp | Wago `EGPevkN1` | n/a |
| TomTom | (a) Wago via WowUp | Wago `Rn6VaONd` | n/a |
| GTFO | (a) Wago via WowUp | Wago `PANz0MK4` | n/a |
| Dialogue UI | (a) Wago via WowUp | Wago `bGoMjq60` (CurseForge 989270) | n/a |
| What's Training? | (b) GitHub releases via WowUp (`fusionpit/WhatsTraining`) | CurseForge 324944 | MIT (bundling allowed too, but not needed) |
| Leatrix Plus | (c) CurseForge only | CurseForge 94855 | **All Rights Reserved**: do not bundle without the author's permission |
| Talents Forever | (c) CurseForge only | CurseForge 1700435 | **All Rights Reserved**: do not bundle without the author's permission |

**What changed from version 1, now that the three wrong assumptions are gone**
- **CurseForge-only addons are allowed.** So **Leatrix Plus** (version 1 rejected it only for being CurseForge-only) and **Talents Forever** move into Core. Leatrix Plus also replaces Dejunk and MinimapButtonButton, which move to Optional as the Wago fallback. **Leatrix Maps** and **BlizzMove** move into Optional.
- **Mouse and keyboard, not gamepad.** Gamepad bugs no longer count. Questie's #8524 and Baganator's gamepad support no longer matter. All controller addons are rejected (Controller Forever, ConsolePort, the Questie gamepad fix, Baganator Controller, DeckKit and others).
- **UI changes are fine when they help.** **Dialogue UI** moves from rejected to Core: big, readable quest text, keys instead of clicks, and Spoken has a display mode built for it. Dungeon Journal stays Optional, because it adds reading rather than removing it.
- Dropped from the version 1 Core: Dejunk and MinimapButtonButton (Leatrix Plus does both), Dungeon Journal and BugSack/BugGrabber (now Optional).

**Licenses of the CurseForge-only picks.** Both CurseForge-only Core picks, **Leatrix Plus and Talents Forever, are "All Rights Reserved"**, and neither has a public source repository with release zips. Bundling their zip in the setup script is not covered by their license. I found no statement from either author allowing (or forbidding) third-party distribution. Options:
1. Download from the official CurseForge page at setup time, either the son by hand or the script fetching the official file. That is not redistribution, but check CurseForge's terms before automating it (I did not check them).
2. Ask the authors for permission to bundle.
3. Use the Wago fallbacks: Dejunk plus MinimapButtonButton instead of Leatrix Plus, and Talentwarden instead of Talents Forever (Talentwarden is brand new).

Either way, these two **will not auto-update**. Leatrix Plus ships a new build every few days.

**Every other CurseForge-hosted pick can be installed by WowUp's GitHub provider.** Their GitHub releases carry a `release.json` that lists the `forever` flavor (Interface 16001): What's Training? (MIT), Map Fix Forever (MIT) and BlizzMove (All Rights Reserved on CurseForge, no license file on GitHub; installing from the author's own GitHub releases needs no redistribution).

**German client warning (check on first login).** During the beta, the new Forever world maps only shipped for English clients, and other languages drew zones as solid green. **Map Fix Forever** (Optional, MIT, installable from GitHub through WowUp) restores them. Its author still released new versions after launch (17 and 23 November), but I could **not verify whether the live German client still has the bug**. Look at the world map once. If zones are solid green, add it.

**Spoken.** I found **no documented conflict** between Spoken and any pick. Spoken's CurseForge page says it is "Compatible with DialogueUI, Immersion, and other story-first addons", and its README has a "DialogueUI" display mode that is the default when Dialogue UI is installed. Flags (details in section 5):
- Turn **off Dialogue UI's own text-to-speech** option.
- Leave **Leatrix Plus's "automate quests"** option off.
- Do not add any other voice-over addon.

**WowUp delivery facts**
- **Wago provider:** requests Forever files (settled).
- **GitHub provider:** uses `release.json` with flavor `forever`, or else a zip named `*-forever.zip` / `*_forever.zip`. Its id is `owner/repo`.
- **WowInterface provider:** it has **no flavor filter**. It always takes the project's single main download and only uses the client type to pick a `_forever.toc` / `-forever.toc` file locally. So WowUp installs a WowInterface addon for Forever only if the author's one zip already contains Forever support. None of the CurseForge-only picks has a WowInterface page that I could find.

**WowUp import list for the auto-updating Core part.** The format comes from the coordinator and is **not tested**. Leatrix Plus and Talents Forever cannot be in it.

```json
{"client_type":"Forever","addons":[
 {"name":"Questie","provider_name":"Wago","id":"qv634BKb"},
 {"name":"Pawn","provider_name":"Wago","id":"R4N2k46L"},
 {"name":"Baganator","provider_name":"Wago","id":"4N2kdZ6L"},
 {"name":"Syndicator","provider_name":"Wago","id":"EGPevkN1"},
 {"name":"TomTom","provider_name":"Wago","id":"Rn6VaONd"},
 {"name":"GTFO","provider_name":"Wago","id":"PANz0MK4"},
 {"name":"Dialogue UI","provider_name":"Wago","id":"bGoMjq60"},
 {"name":"What's Training?","provider_name":"GitHub","id":"fusionpit/WhatsTraining"}
]}
```

**Not an addon, but helps most:** raise the game's own UI scale (Options) before anything else. Addons then add bigger text where the game has no setting: Dialogue UI for quest text, and Leatrix Plus for mail and book text and tooltips.

---

## 2. Core (the default set)

### 2.1 Questie
- **What and why:** Shows quest givers, objectives and turn-ins on the map and minimap, and has a quest tracker. He sees where to go instead of reading quest text for directions.
- **Forever release:** Wago **v12.18.0+v1.1.10** (Wago release list date 3 Dec 2026). Same bundle on GitHub as release `bundle/v12.18.0+v1.1.10`, published 2 Dec 2026 23:47 UTC, about 89 MB. The release notes contain Forever fixes. Wago `qv634BKb`; GitHub `Questie/Questie`.
- **German:** yes (v1: German translation listed on CurseForge).
- **Delivery:** (a) Wago via WowUp.
- **Dependencies and overlaps:** The release is a bundle of Questie plus **QuestieDB** (the tag and body include "QuestieDB 1.1.10"). After the first install, check that both a `Questie` and a `QuestieDB` folder exist.
  - Works with **TomTom**: Questie can point TomTom's arrow at an objective.
  - With **Leatrix Maps** (Optional): an older Leatrix Maps note says that if "Use default map" is off, set Questie's map icon scale to 1.
  - Gamepad bug #8524 no longer matters.

### 2.2 Pawn
- **What and why:** A green arrow on items that are upgrades for his class and spec, plus a tooltip line. Gear decisions need no stat reading.
- **Forever release:** Wago **Pawn 2.14.12**, 4 Dec 2026, Wago `R4N2k46L`. GitHub `VgerMods/Pawn` (v1).
- **German:** **yes, 100%** (CurseForge localization page).
- **Delivery:** (a) Wago via WowUp.
- **Overlaps:** Baganator shows Pawn arrows in its bag window (v1). Dialogue UI has built-in Pawn support (`Code/SupportedAddOns/Pawn.lua` in its source). Treat the arrows as a guide.

### 2.3 Baganator (+ Syndicator, required)
- **What and why:** One bag window with search, sorting, junk shown greyed out, item level on icons, adjustable icon size, the same view for the bank, and upgrade arrows from Pawn. "Easier bags" and bigger icons.
  - The game already has combined bags with sort and search. Baganator's extra value is the bigger icons, the bank in the same view, and the overlays.
- **Forever release:** Baganator **871**, 1 Dec 2026, Wago `4N2kdZ6L`. Syndicator **294**, 1 Dec 2026, Wago `EGPevkN1`.
- **German:** Baganator **mostly** (92.77%, v1). Syndicator has almost no visible text.
- **Delivery:** (a) Wago via WowUp. Add Syndicator explicitly: whether WowUp installs dependencies on its own is unverified.
- **Setup:** On first open, pick the **single bag** view, not categories, and set a larger icon size in its options.
- **Overlaps:** Replaces Bagnon, BetterBags and ArkInventory (all rejected).

### 2.4 TomTom
- **What and why:** A waypoint arrow plus coordinates. Right-click a quest in Questie's tracker to set the arrow, and then he just follows the arrow.
- **Forever release:** Wago **v4.5.0-release**, 2 Dec 2026, Wago `Rn6VaONd`.
- **German:** **unverified** (no localization page reachable).
- **Delivery:** (a) Wago via WowUp.
- **Overlaps:**
  - Leatrix Maps also shows coordinates: if both are installed, turn one off.
  - Waypoint Tracker (Optional) is a second arrow addon: choose one.

### 2.5 GTFO
- **What and why:** Plays a warning sound when he stands in fire or another damaging area. No screen space.
- **Forever release:** Wago **6.12.5**, 2 Dec 2026, Wago `PANz0MK4`.
- **German:** **partly** (80% on the CurseForge localization page). It has very little text anyway.
- **Delivery:** (a) Wago via WowUp.
- **Overlaps:** none. Use `/gtfo options` to set the volume.

### 2.6 Dialogue UI
- **What and why:** Replaces the small quest and gossip window with a large, centred dialogue view.
  - "Adjustable font size to increase readability."
  - Options and quest accept are chosen by key press (number keys, Space), so there is less aiming with the mouse.
  - Books get their own reader view.
  - Bigger text and less clicking on every quest.
- **Forever release:** Wago **v1.0.7-d**, 17 Nov 2026, lists "Forever patch 1.60.1". Wago `bGoMjq60`; CurseForge 989270 (same version); source `Peterodox/YUI-Dialogue`.
- **German:** **yes** (`Locales/deDE.lua`, substantially translated).
- **Delivery:** (a) Wago via WowUp. Its license is "All rights reserved", which does not matter for Wago delivery.
- **Setup (press F1 while a dialogue is open):**
  - Raise the font size.
  - Turn **camera movement off**: its default is not stated, and the zooming can disorient.
  - Keep its **TTS (text-to-speech) option off** so it does not talk alongside Spoken. The option exists ("TTS", "TTS Auto Play" in deDE.lua); I could not verify its default.
- **Spoken:** Spoken offers a "DialogueUI" display mode, "a smaller twin of its quest window". It is Spoken's default on first install when Dialogue UI is present. Spoken's CurseForge page lists it as compatible.
- **Overlaps:**
  - Replaces Immersion, Interaction, QuickQuest and DialogKey (rejected).
  - Leatrix Plus's "quest text bigger" option applies to Blizzard's quest frame, so with Dialogue UI use Dialogue UI's font size instead (my inference).

### 2.7 What's Training?
- **What and why:** Adds a list of spells he can learn now (and what they cost) to the spellbook, and a **"Train All" button at Forever class trainers** (added in 11.3.0). In Forever it also adds a professions recipe tab. Less clicking at the trainer and no guessing when to visit.
- **Forever release:**
  - GitHub release **11.4.11**, 26 Nov 2026. Its `release.json` lists flavors classic 11509, bcc 20506 and **forever 16001**. Newer 12.0.0-beta tags are pre-releases.
  - CurseForge Forever file 11.4.11, 26 Nov 2026.
  - Not on Wago (Wago search finds nothing).
- **German:** **yes** (`Localization.lua` has a full deDE table, for example "Jetzt verfügbar", "Kosten: %s").
- **Delivery:** (b) GitHub releases via WowUp: install from URL `https://github.com/fusionpit/WhatsTraining`, id `fusionpit/WhatsTraining`. WowUp's GitHub provider picks the zip through `release.json` (flavor `forever`) and prefers stable releases.
- **License:** CurseForge shows **MIT License**, and the repo has a LICENSE file. A bundled copy would also be allowed (keep the license file), but it is not needed.
- **Overlaps:**
  - Training Up (Optional) does the same job.
  - Talents Forever also shows a "trainer has something new" card.
  - Leatrix Plus lists "enhance ... trainers". If that option exists in Forever (unverified), enable only one Train All button.

### 2.8 Leatrix Plus (CurseForge only)
- **What and why:** About 80 small switches, all off until enabled. The useful ones for him:
  - "Make quest text, mail text and book text bigger".
  - Tooltips at a "scale you choose".
  - Auto-sell junk and auto-repair at vendors.
  - Faster auto-loot.
  - "Enhance minimap": square, adjustable size, "put addon buttons in one bag".
  - Durability status, free bag slots, flight times, accept summons and resurrection.
  - One addon replaces Dejunk, MinimapButtonButton and Speedy AutoLoot. Version 1 rejected it only for being CurseForge-only; 10 of 14 recommendation lists name it (v1).
- **Forever release:** CurseForge **1.60.40-forever**, 2 Dec 2026, project **94855**. RankedBoost said some options are missing in Forever (v1).
- **German:** **unverified**. The page says the addon's language can be chosen in its settings, but does not name the languages.
- **Delivery:** (c) **CurseForge only**. Not on Wago (Wago search: no results). No WowInterface page found. No official source repository (only an unrelated old fork, `chrisharper/leatrix-plus`, a Shadowlands copy). The leatrix.com link redirects to a Google sign-in page, so it is not a usable public download.
- **License:** **All Rights Reserved** (CurseForge). No redistribution statement found. **Bundling the zip is not covered.** Use the official download at setup time, or ask the author (see section 1).
- **Setup (`/ltp`), suggested:**
  - Switch **on**: Sell junk, Repair, Faster auto loot, Make quest/mail/book text bigger, Enhance minimap (addon buttons in one bag), Enhance tooltip (bigger scale).
  - Leave **off**:
    - **"Automate quests"** (see Spoken, section 5).
    - "Hide error messages": the red error lines tell him why something did not work.
- **Overlaps:**
  - Do not also install Dejunk (selling and repair) or MinimapButtonButton (button bag).
  - Its trainer option may duplicate What's Training?'s Train All button.

### 2.9 Talents Forever (CurseForge only)
- **What and why:** Talent planner with **popular builds** (filter: Leveling, PvE, PvP), refreshed daily from talentsforever.com. He (or the son, once) picks a leveling build, and the addon can **"place points as you level"**. It also shows a card when the trainer has something new. "Easier talents" without reading guides.
- **Forever release:** CurseForge **TalentsForeverBook-0.38.34.20261205.1.zip** (file 10068669), 5 Dec 2026, flavor Forever 1.60.1, project **1700435**. About 1.8M downloads (v1). Made by one person; the page says it was built with AI assistance.
- **German:** **unverified**. The page says it "reads in eight languages besides English" without naming them.
- **Delivery:** (c) **CurseForge only**. Not on Wago. No WowInterface or GitHub page found. Its website links only to CurseForge.
- **License:** **All Rights Reserved**. No redistribution statement. The website's CC BY 4.0 note covers the website's build data, not the addon. **Bundling not covered.**
- **Overlaps:**
  - Talentwarden (Optional, Wago) is the auto-updating alternative.
  - Its trainer card overlaps a little with What's Training?.
- **Fallback:** if the group will not handle another manual CurseForge addon, the son can pick talents for him, or use Talentwarden.

---

## 3. Optional (good, only if he wants it)

| Addon | What it gives him | Forever release (where) | German | Delivery | License (non-Wago) | Overlaps / dependencies |
|---|---|---|---|---|---|---|
| **Map Fix Forever** (conditional) | Restores the real world map art on non-English clients, where the new Forever maps showed as solid green. Also fixes grey city minimaps in Orgrimmar and Stormwind. `/mapfix` shows its status. | GitHub **v1.04**, 23 Nov 2026 (`release.json`: forever 16001); CurseForge 1701856 file MapFixForever_v1.04, 23 Nov | Not needed (no text) | (b) GitHub via WowUp, id `Pirson-s-Addons/MapFixForever`. The v1.04 notes say it is also on Wago, but I could not find the Wago project or its ID | **MIT** (CurseForge and repo). It ships Blizzard map textures, which the author says belong to Blizzard | **Only if the German map is green on live (unverified).** Similar addons: Degreen World Map and ForeverBeta Map Fix, so pick one. Degreen's page warns that this kind of fix "may conflict with Fog of War remover", which includes Leatrix Maps' reveal |
| **Dungeon Journal** | Dungeon quests (where they start), boss loot; opens only on `/dj` | Wago **3.0.2**, 4 Dec 2026 | Yes (v1) | (a) Wago `BKpE3yGE` | n/a | Replaces AtlasLoot. Its "RPG mode" hides pages until bosses die; switch off in `/dj options` |
| **Leatrix Maps** | Reveals unexplored map areas. Shows dungeon entrances, flight points, boats, zeppelins and portals; dungeon maps; coordinates; a movable, scalable map | CurseForge **1.60.39-forever** (file 9959095), 1 Dec 2026, project **298842** | **Yes** (German among 10 languages) | (c) CurseForge only. No Wago, WowInterface or source repository found | **All Rights Reserved**: no bundling without permission | Coordinates overlap TomTom. Questie icon-scale note (2.1). May clash with Map Fix Forever (see above). Same delivery problem as Leatrix Plus |
| **BlizzMove** | Move any Blizzard window, and **Ctrl + mouse wheel makes a window bigger** (Ctrl + right-click resets) | GitHub **v3.8.9**, 2 Dec 2026 (`release.json`: forever 16001); CurseForge 17809, 3.8.9, 2 Dec | Unverified | (b) GitHub via WowUp, id `Kiatra/BlizzMove` | CurseForge: **All Rights Reserved**; the GitHub repo has no license file. Installing from the author's releases is fine, bundling is not | Edit Mode already moves some frames. The page says map rescaling has issues on the modern client |
| **Krowi's Extended Vendor UI** | Bigger vendor window (up to 99×99 slots), search, "usable only" filter: fewer page flips | Wago **24.8**, 4 Dec 2026 | **Partly** ("partly into German") | (a) Wago `mNwQwWKo` | n/a | Libraries: unverified whether Krowi's Util, Menu and Options must be added separately (they exist as separate Wago projects) |
| **Waypoint Tracker – Quest Arrow & NPC Finder (Forever)** | 3D arrow by the fastest route; **one-click "Nearest"**: mailbox, innkeeper, repair, flight master, class or profession trainer, bank. Search any quest, NPC or item | Wago **v1.6.0**, 1 Dec 2026; source `sanjaygbhat/wowforever-waypoint-tracker` | Unverified ("nine languages") | (a) Wago `ZKxOb36k` | n/a | **Second arrow next to TomTom:** pick one (its `/way` and TomTom-compatible waypoints may collide, my inference). Very new (482 Wago downloads) |
| **Dejunk + MinimapButtonButton** (Wago fallback for Leatrix Plus) | Auto-sell junk and auto-repair (off until enabled in `/dejunk`); all addon minimap buttons in one button | Dejunk **3.6.0**, 6 Dec 2026; MBB **1.25**, 4 Dec 2026 | Dejunk yes (`src/locales/deDE.lua`); MBB no text | (a) Wago `e56nlDG9`, `pkNM4QGz` | n/a | **Do not combine with Leatrix Plus** (same jobs) |
| **Training Up** (alternative to What's Training?) | Pop-up of new spells at level-up, badges when something is learnable, costs in the spellbook | Wago **training-up-v0.22.0**, 6 Dec 2026 | Unverified | (a) Wago `96EX8vNg` | n/a | Use instead of, not with, What's Training? |
| **Talentwarden** (alternative to Talents Forever) | Tells him where to spend the next point, glows the next talent, leveling builds for all 27 specs (based on Icy Veins guides) | Wago **v0.2.15-forever**, 5 Dec 2026; source `DrKlampz/talentwarden` (has a LICENSE file) | Unverified | (a) Wago `XKqEXdKy` | n/a | Brand new (25 downloads in total). Use instead of Talents Forever |
| **Auctionator** | Simpler auction house: search lists, price hints | Wago **358**, 1 Dec 2026 | Unverified | (a) Wago `rN4k3xGD` | n/a | Only if he uses the auction house. Its controller problems (v1) no longer matter |
| **Deadly Boss Mods** + **DBM Vanilla/Forever mods** | Big warnings and timers in dungeons and raids with the group (raids open 9 Dec, v1) | DBM **12.1.26**, 27 Nov 2026; mods pack **DBM-Vanilla_SoD-r837**, 23 Nov 2026 (both list Forever 1.60.1) | Unverified here | (a) Wago `qv633o6b` + `7x61xpN1` | n/a | Needs both. Which pack has the Forever dungeon modules is unverified. Do not add BigWigs too |
| **BugGrabber + BugSack** | Collects Lua errors quietly so the son can read them later | BugGrabber **v12.1.3**, BugSack **v12.1.10**, both 4 Dec 2026 | Unverified | (a) Wago `7x61oyG1` + `rkGrrgGy` | n/a | BugSack needs BugGrabber. Mainly for the son |

---

## 4. Rejected

**Rejected in version 1 for a reason that is now gone, so the change is visible:**

| Addon | Version 1 reason | Now |
|---|---|---|
| Leatrix Plus | CurseForge-only | **Core** |
| Dialogue UI | "Visibly replaces the quest dialogue" | **Core** |
| Leatrix Maps | CurseForge-only | **Optional** |
| Auctionator | Only for auction-house users; controller problems | **Optional** (controller part dropped) |
| Bagnon | CurseForge-only and gamepad problems | **Still rejected, new reason:** Baganator does the same job on Wago with auto-updates. Bagnon (CurseForge 1592, 12.1.16 Forever file of 3 Dec) is All Rights Reserved, and its GitHub repo (`Jaliborc/Bagnon`) has no license and no release zips, so it could only be bundled, which ARR does not allow |
| Forever Quest Tint | CurseForge-only | **Still rejected, new reason:** it only marks quests that are new in Forever, so no usability gain. It would be easy to ship: GPLv3, source `alexdia25/forever-quest-tint`, CurseForge 1703732, 0.7.6 of 16 Nov |
| Controller Forever | CurseForge-only, big | **Still rejected, new reason:** he plays with mouse and keyboard |
| ConsolePort | Too big a UI change | **Still rejected:** controller UI |
| Better Vendor Price | Game shows a sell price | Unchanged |

**Other rejections (one line each)**

| Addon(s) | Why not |
|---|---|
| Forever Gamepad UI: Questie (Fix), Baganator Controller, DeckKit, Forever Controller Tweaks, Controller Companion, Gamepad Toggler, Improved Controller & Gamepad, PadChat | Gamepad-only. He uses mouse and keyboard |
| QuickQuest, DialogKey | Auto-accepting quests closes the window at once and may cut Spoken short (my inference). Dialogue UI already gives key selection |
| Immersion, Interaction | Same job as Dialogue UI; pick one |
| Kaliel's Tracker | Questie's tracker is enough |
| RestedXP (paid after level 20), Guidelime, TUGs, Joana's, Azeroth Pilot Reloaded, Polestar | Step-by-step guides add reading and a big window |
| Speedy AutoLoot, Faster Loot | Leatrix Plus has faster auto-loot |
| Scrap, AutoRepair, SellJunk, AutoVendor, VocVendor, Commodum | Same job as Leatrix Plus (or Dejunk) |
| Mapster, OpenMap, MapUtils, MapWise, Mapsterpiece, Forever Simple World Map | Overlap with Leatrix Maps or the game's map. OpenMap conflicts with Leatrix Maps (v1, CQC) |
| Degreen World Map, ForeverBeta Map Fix | Same job as Map Fix Forever; pick one |
| MapCoords, X and Y, Munin.Coordinates | TomTom already shows coordinates |
| HandyNotes (+ plugins), RareScanner, SilverDragon | More map icons and pop-ups, not easier |
| GatherMate2 (+ Data), GatherLite | Only if he takes up herbalism or mining. GatherMate2 is CurseForge All Rights Reserved (26120, Forever 1.52.7 of 13 Nov) |
| AtlasLoot Classic Forever, AtlasLootClassic Continued, Atlas, Attune | Dungeon Journal covers loot and quests |
| BetterBags, ArkInventory, BagSync, AdiBags (no Forever build) | Baganator chosen; the others need more setup |
| RatingBuster, Character Gear Optimizer, GearQuest Forever, BiS-Tooltip, SpecBisTooltip, Forever Leveling BiS, Upgrade Scout | Pawn's arrow is simpler; these add numbers to read |
| Details!, Skada | The game has a damage meter |
| BigWigs (+ LittleWigs) | One boss mod is enough (DBM in Optional) |
| WeakAuras (no Forever build), ForeverAuras, Musca Auras, TellMeWhen, Glowing Bars, SpellActivationOverlay | Need a lot of configuration |
| ElvUI, EllesmereUI, HydraUI, LuckyoneUI, ClassicUI Forever | Full UI overhauls; harder to understand, lots of setup |
| Bartender4, Dominos, Masque, OPie, IceHUD, Titan Panel | Replace or add bars; setup-heavy |
| MoveAny | Edit Mode is built in; BlizzMove (Optional) is simpler |
| Plater, Platynator, Threat Plates, BetterBlizzFrames/Plates | Nameplate tuning, not needed |
| HealBot, VuhDo, Grid2, Clique, HealKit | Only if he plays a healer |
| Enhance QoL (EQOL) | Retail-focused, huge option set (Mythic+, keystones) |
| OneForAll, Naowh Forever, PathForever, ForeverPlus, Improved Forever | All-in-ones that duplicate the picks |
| TradeSkillMaster | Too complex |
| Prat, Chattynator, WIM | Chat replacements; not needed |
| ALL THE THINGS, Narcissus, Chonky Character Sheet | Collection or cosmetic |
| Talent Tree Viewer, Talent Tree Tweaks | Not leveling helpers |
| What's Training? (Forever) (`whats-training-forever`) | A separate project; use the original |
| SimpleAddonManager, AdvancedInterfaceOptions | Tools for the son, not the player |
| Spoken and all Spoken packs | Out of scope (Spoken Manager) |
| VoiceOver Forever, SpeakStone, Yet Another VoiceOver (DE), Lorever (+ German narrator), Forever Voiceover, Forever TTS, TravelSpeaker | Second voice system: would talk over or next to Spoken |

---

## 5. Spoken compatibility flags

- **No documented conflict with any pick.** Spoken's CurseForge page: "Compatible with DialogueUI, Immersion, and other story-first addons." Its README describes a DialogueUI display mode and uses it by default when Dialogue UI is installed. Neither page mentions Questie, Leatrix Plus, QuickQuest or any conflict.
- **Dialogue UI's own TTS:** Dialogue UI has a text-to-speech option ("TTS", "TTS Auto Play" in its deDE locale). Keep it **off**, otherwise the game's TTS voice and Spoken can both read (my inference; default not verified).
- **Quest auto-accept** (Leatrix Plus "automate quests", QuickQuest): Spoken says the quest text "plays as the dialog opens". Neither Spoken page says what happens when the window closes at once. Leave auto-accept **off** (unverified risk).
- **Other voice-over addons** (list in section 4): Spoken's single queue only covers Spoken, so a second voice addon could overlap. None is in this list.
- **Spoken Manager vs WowUp:** Spoken is not in the WowUp import list, so WowUp does not touch Spoken's folders.

---

## 6. Delivery notes

**WowUp providers (from WowUp's source, master branch, app version 2.25.5)**
- **Wago:** maps the Forever client to Wago `game_version` "forever" (settled). Every Core and Optional Wago pick has a release listing "Forever patch 1.60.1".
- **GitHub:**
  - Looks at the newest 5 releases, skipping drafts.
  - If a release has a `release.json`, it takes the file listed for flavor `forever`. Otherwise it needs a zip ending in `-forever.zip` or `_forever.zip` (or `camelot`).
  - It prefers stable releases on the Stable channel. Id format `owner/repo`; install from the repo URL.
  - Checked `release.json` files, each listing `forever` 16001: WhatsTraining 11.4.11, MapFixForever v1.04, BlizzMove v3.8.9.
- **WowInterface** (`wowup-lib/src/addon-providers/wow-interface-addon-provider.ts`):
  - It calls `api.mmoui.com/v4/game/WOW/filedetails/<id>.json` (v3 as fallback) and always uses its single `downloadUri`. There is **no game-version or flavor filtering**.
  - The client type is only used locally to pick the TOC: the Forever branch matches `*_forever.toc` / `*-forever.toc` (or `camelot`).
  - It resolves only URLs or IDs (`searchByUrl`), with no text search.
  - **Result:** WowUp would install a WowInterface project for Forever only if the author's one main zip supports Forever. WowInterface itself does label Forever 1.60.1 compatibility on some pages (search result: BackstageForever).
  - None of the CurseForge-only picks (Leatrix Plus, Leatrix Maps, Talents Forever) has a WowInterface page that I could find.
- **TukUI:** only ElvUI and TukUI; not relevant here.

**CurseForge-only picks, summarized**

| Addon | CurseForge ID | License | Redistribution | Source repo with release zips |
|---|---|---|---|---|
| Leatrix Plus | 94855 | All Rights Reserved | Not allowed by default; no author statement found | None found |
| Talents Forever | 1700435 | All Rights Reserved | Not allowed by default; no author statement found | None found |
| Leatrix Maps (Optional) | 298842 | All Rights Reserved | Not allowed by default; no author statement found | None found |
| What's Training? | 324944 | MIT | Allowed (keep license) | **Yes:** `fusionpit/WhatsTraining`, so WowUp GitHub works |
| Map Fix Forever (Optional) | 1701856 | MIT (map textures are Blizzard's) | Allowed for the code | **Yes:** `Pirson-s-Addons/MapFixForever`, so WowUp GitHub works |
| BlizzMove (Optional) | 17809 | All Rights Reserved (no license file on GitHub) | Not allowed by default | **Yes:** `Kiatra/BlizzMove`, so WowUp GitHub works |

---

## 7. Not verified

- **German map bug on live:** whether the live German client still shows green world maps. Map Fix Forever is labelled for "1.60.1 (Beta)", but it got updates on 17 and 23 Nov. Check in game.
- **German localization:**
  - Unverified: TomTom, Leatrix Plus, Talents Forever, BlizzMove, Training Up, Talentwarden, Waypoint Tracker, Auctionator, DBM, BugSack.
  - Partly: GTFO (80%), Krowi's Extended Vendor UI.
- **Author permission to redistribute** Leatrix Plus, Talents Forever or Leatrix Maps: no statement found either way. leatrix.com redirects to a Google sign-in, which I did not follow.
- **CurseForge terms** for a script that fetches official CurseForge files at install time: not checked.
- **Leatrix Plus in Forever:** which options exist (RankedBoost: "some options missing"), especially the trainer, quest log and text-size options.
- **Dialogue UI:** default state of its camera movement and TTS options.
- **Map Fix Forever on Wago:** the release notes say it is listed, but I could not find the project or its ID.
- **Dependencies:** whether WowUp adds Syndicator, BugGrabber or Krowi's libraries on its own; whether Krowi's Extended Vendor UI needs separate library addons; which DBM pack holds the Forever dungeon modules.
- **WowUp import format** (from the coordinator): not tested.
- **Talents Forever** placing points automatically: taken from its page; not tested in game.

---

## 8. Sources

**Wago (addon and release pages, read on 6 Dec 2026)**
- https://addons.wago.io/addons/questie/versions
- https://addons.wago.io/addons/pawn/versions
- https://addons.wago.io/addons/baganator/versions
- https://addons.wago.io/addons/syndicator/versions
- https://addons.wago.io/addons/tomtom/versions
- https://addons.wago.io/addons/gtfo/versions
- https://addons.wago.io/addons/dui and https://addons.wago.io/addons/dui/versions (Dialogue UI)
- https://addons.wago.io/addons/dungeon-journal/versions
- https://addons.wago.io/addons/dejunk/versions
- https://addons.wago.io/addons/minimapbuttonbutton/versions
- https://addons.wago.io/addons/krowi-extended-vendor-ui and /versions
- https://addons.wago.io/addons/training-up and /versions
- https://addons.wago.io/addons/talentwarden and /versions
- https://addons.wago.io/addons/waypoint-tracker and /versions
- https://addons.wago.io/addons/auctionator/versions
- https://addons.wago.io/addons/deadly-boss-mods-dbm/versions
- https://addons.wago.io/addons/deadly-boss-mods-dbm-bc-vanilla-mods/versions
- https://addons.wago.io/addons/bugsack/versions and https://addons.wago.io/addons/buggrabber/versions
- https://addons.wago.io/addons/eqol
- https://addons.wago.io/addons/talenttree-viewer
- Searches: https://addons.wago.io/?search=leatrix, ?search=blizzmove, ?search=talents%20forever, ?search=whats&game_version=forever, ?search=Map%20Fix%20Forever

**CurseForge (project pages)**
- https://www.curseforge.com/wow/addons/leatrix-plus
- https://www.curseforge.com/wow/addons/leatrix-maps
- https://www.curseforge.com/wow/addons/talents-forever
- https://www.curseforge.com/wow/addons/whats-training
- https://www.curseforge.com/wow/addons/map-fix-forever
- https://www.curseforge.com/wow/addons/blizzmove
- https://www.curseforge.com/wow/addons/bagnon
- https://www.curseforge.com/wow/addons/forever-quest-tint
- https://www.curseforge.com/wow/addons/gathermate2
- https://www.curseforge.com/wow/addons/dialogueui
- https://www.curseforge.com/wow/addons/spoken
- https://www.curseforge.com/wow/addons/degreen-world-map (search result)
- https://legacy.curseforge.com/wow/addons/pawn/localization
- https://legacy.curseforge.com/wow/addons/gtfo/localization

**GitHub**
- https://api.github.com/repos/fusionpit/WhatsTraining/releases/latest, plus its `release.json`; https://github.com/fusionpit/WhatsTraining (Localization.lua, LICENSE)
- https://github.com/Pirson-s-Addons/MapFixForever and https://api.github.com/repos/Pirson-s-Addons/MapFixForever/releases, plus the v1.04 `release.json`
- https://api.github.com/repos/Kiatra/BlizzMove/releases, plus the v3.8.9 `release.json`
- https://github.com/Jaliborc/Bagnon
- https://github.com/Peterodox/YUI-Dialogue (Locales/deDE.lua, Code/SupportedAddOns)
- https://github.com/moody/Dejunk (src/locales/deDE.lua)
- https://api.github.com/repos/Questie/Questie/releases/latest
- https://github.com/rusty-key/spoken-wow (README)
- https://github.com/DrKlampz/talentwarden and https://github.com/sanjaygbhat/wowforever-waypoint-tracker (linked from Wago)
- https://www.github.com/blecaplol/leatrix-plus (fork of chrisharper/leatrix-plus, search result)

**WowUp source**
- https://raw.githubusercontent.com/WowUp/WowUp/master/wowup-electron/src/app/addon-providers/wago-addon-provider.ts
- https://raw.githubusercontent.com/WowUp/WowUp/master/wowup-electron/src/app/addon-providers/github-addon-provider.ts
- https://raw.githubusercontent.com/WowUp/WowUp/master/wowup-lib/src/addon-providers/wow-interface-addon-provider.ts
- https://raw.githubusercontent.com/WowUp/WowUp/master/wowup-lib/src/utils/toc.utils.ts
- https://raw.githubusercontent.com/WowUp/WowUp/master/wowup-electron/src/app/services/addons/addon.provider.factory.ts
- https://raw.githubusercontent.com/WowUp/WowUp/master/wowup-electron/package.json

**Other**
- https://talentsforever.com/
- https://eu.forums.blizzard.com/en/wow/t/character-sheet-lua-error-world-map-issue-wow-forever/629831 (green map on non-English beta clients, 19 Sept 2026)
- https://wowinterface.com/downloads/info27319-BackstageForever.html (search result: WowInterface page with Forever 1.60.1 compatibility)
- Version 1 of this research: `wow-forever-addons.md` (Questie German, Baganator German 92.77%, Pawn/Baganator/Questie/TomTom integration notes, recommendation-list counts)
