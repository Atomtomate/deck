#!/usr/bin/env python3
"""Builds a static copy of the addon sources for tests/run-tests.sh, which serves it on
127.0.0.1: GitHub's release API (gh/), WowInterface's file API (wowi/), the release zips (dl/)
and the copies on the helper's server (mirror/). Each source path of ADDONS_JSON is covered:

  Questie      GitHub, release.json names the Forever zip (beside a Classic zip)
  Pawn         GitHub, picked by its "asset" pattern; its .toc starts with a byte-order mark
  Dialogue UI  GitHub, the only *-forever.zip
  Dejunk       GitHub zip not made for Forever (rejected), then WowInterface
  What's Tr.   no GitHub release (404), then WowInterface
  TomTom       WowInterface, checksum right
  GTFO         WowInterface with a wrong checksum (rejected), then the copy
  Baganator, Syndicator, MinimapButtonButton   the copy only

Usage: fake-addon-sources.py <folder> <base URL> [Questie version]
"""
import hashlib
import json
import os
import sys
import zipfile

out, base = sys.argv[1], sys.argv[2].rstrip("/")
questie_version = sys.argv[3] if len(sys.argv) > 3 else "10.0.0"
FOREVER, CLASSIC, RETAIL = "11508, 16001", "11508", "110105"


def addon_zip(rel, folders, interface=FOREVER, version="1.0", bom=False):
    path = os.path.join(out, rel)
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with zipfile.ZipFile(path, "w", zipfile.ZIP_DEFLATED) as z:
        for f in folders:
            toc = f"## Interface: {interface}\n## Title: {f}\n## Version: {version}\n{f}.lua\n"
            z.writestr(f"{f}/{f}.toc", ("﻿" if bom else "") + toc)
            z.writestr(f"{f}/{f}.lua", f"-- {f} {version} (test)\n")
    with open(path, "rb") as fh:
        return hashlib.md5(fh.read()).hexdigest()


def write(rel, data):
    path = os.path.join(out, rel)
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w", encoding="utf-8") as f:
        json.dump(data, f)


def github(repo, tag, assets, release_json=None):
    names = list(assets)
    if release_json is not None:
        write(f"dl/{repo}/release.json", release_json)
        names.append("release.json")
    write(f"gh/repos/{repo}/releases/latest", {
        "tag_name": tag,
        "assets": [{"name": n, "browser_download_url": f"{base}/dl/{repo}/{n}"} for n in names]})


def wowi(wid, version, rel, md5):
    write(f"wowi/filedetails/{wid}.json",
          [{"id": wid, "version": version, "downloadUri": f"{base}/{rel}", "checksum": md5}])


q = f"Questie-v{questie_version}"
addon_zip(f"dl/Questie/Questie/{q}.zip", ["Questie", "QuestieDB"], version=questie_version)
addon_zip(f"dl/Questie/Questie/{q}-classic.zip", ["Questie", "QuestieDB"], CLASSIC, questie_version)
github("Questie/Questie", f"v{questie_version}", [f"{q}.zip", f"{q}-classic.zip"], {"releases": [
    {"filename": f"{q}-classic.zip", "metadata": [{"flavor": "classic", "interface": 11508}]},
    {"filename": f"{q}.zip", "metadata": [{"flavor": "forever", "interface": 16001}]}]})

addon_zip("dl/VgerMods/Pawn/Pawn-2.11-Forever.zip", ["Pawn"], version="2.11", bom=True)
addon_zip("dl/VgerMods/Pawn/Pawn-2.11-Classic.zip", ["Pawn"], CLASSIC, "2.11")
github("VgerMods/Pawn", "2.11", ["Pawn-2.11-Classic.zip", "Pawn-2.11-Forever.zip"])

addon_zip("dl/Peterodox/YUI-Dialogue/DialogueUI-0.9-retail.zip", ["DialogueUI"], RETAIL, "0.9")
addon_zip("dl/Peterodox/YUI-Dialogue/DialogueUI-0.9-forever.zip", ["DialogueUI"], version="0.9")
github("Peterodox/YUI-Dialogue", "0.9", ["DialogueUI-0.9-forever.zip", "DialogueUI-0.9-retail.zip"])

addon_zip("dl/moody/Dejunk/Dejunk-2.0.zip", ["Dejunk"], RETAIL, "2.0")
github("moody/Dejunk", "2.0", ["Dejunk-2.0.zip"])
wowi(25313, "2.0", "dl/wowi/Dejunk-2.0.zip", addon_zip("dl/wowi/Dejunk-2.0.zip", ["Dejunk"], version="2.0"))

# fusionpit/WhatsTraining: no release on GitHub (the API answers 404)
wowi(25031, "1.5", "dl/wowi/WhatsTraining-1.5.zip",
     addon_zip("dl/wowi/WhatsTraining-1.5.zip", ["WhatsTraining"], version="1.5"))
wowi(7032, "4.0", "dl/wowi/TomTom-4.0.zip", addon_zip("dl/wowi/TomTom-4.0.zip", ["TomTom"], version="4.0"))
addon_zip("dl/wowi/GTFO-5.0.zip", ["GTFO"], version="5.0")
wowi(17996, "5.0", "dl/wowi/GTFO-5.0.zip", "0" * 32)      # wrong checksum

for name, folder in (("baganator", "Baganator"), ("syndicator", "Syndicator"),
                     ("minimapbuttonbutton", "MinimapButtonButton"), ("gtfo", "GTFO"),
                     ("questie", "Questie"), ("pawn", "Pawn"), ("tomtom", "TomTom"),
                     ("dialogueui", "DialogueUI"), ("whatstraining", "WhatsTraining"),
                     ("dejunk", "Dejunk")):
    folders = ["Questie", "QuestieDB"] if name == "questie" else [folder]
    addon_zip(f"mirror/{name}.zip", folders, version="copy-1")
