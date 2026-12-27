#!/usr/bin/env python3
"""Builds modules/MonraUICharacter/PetData.lua from a checkout of Tamed (https://github.com/moody/Tamed, MIT).

python tools/gen_pet_data.py <Tamed checkout> <BeastAndBow checkout> <pfQuest checkout>

The fast attackers ("best beasts") are picked by attack speed from BeastAndBow (MIT), their spots, levels and rank
from pfQuest (MIT). Both are Classic data: Forever's own changes to beasts are not in them.

WoW Forever is Tamed's Vanilla data with its Forever files laid over it, field by field. Only what the pet training
window needs is kept; of a beast's spawn points one real one (the most central) is kept, to be marked on the map.
"""
import json
import re
import subprocess
import sys
from pathlib import Path

OUT = Path(__file__).resolve().parents[1] / "modules" / "MonraUICharacter" / "PetData.lua"


def read(path):
    return json.loads(path.read_text(encoding="utf-8"))


def merged(base, patch):
    out = {key: dict(value) for key, value in base.items()}
    for key, value in patch.items():
        out[key] = {**out.get(key, {}), **value}
    return out


def beasts(root, flavor):
    return {npc["npc_id"]: npc for npc in map(read, sorted((root / "database" / "npcs" / flavor).glob("*.json")))}


def central(coords):
    x = sum(point[0] for point in coords) / len(coords)
    y = sum(point[1] for point in coords) / len(coords)
    return min(coords, key=lambda point: (point[0] - x) ** 2 + (point[1] - y) ** 2)


def quote(text):
    return '"' + text.replace("\\", "\\\\").replace('"', '\\"') + '"'


def levels(text):
    low, _, high = text.partition("-")
    return int(low), int(high or low)


# the pet families BeastAndBow lists a fast attacker in, by the game's English name
FAMILIES = {"Cats": "Cat", "Bats": "Bat", "Wolves": "Wolf", "CarrionBirds": "Carrion Bird", "Hyenas": "Hyena",
            "Tallstriders": "Tallstrider"}
FAST = 1.3  # seconds between attacks; nearly every beast swings every 2.0
RANKS = {1: "elite", 2: "rare elite", 4: "rare"}


# Forever's own, in no data set: what players' guides of late 2026 agree on, not confirmed by us in game.
# (name, family, level, seconds between attacks, area, map, x, y, zone, abilities, how to get it)
SECRET = [
    ("Ta'shkal", "Cat", 58, 1.0, 616, 2482, 26.0, 65.0, "Mount Hyjal", "cower:6 prowl:3", [
        "Find the Corrupted Cat Figurine under the green fel pools (Felblood Scar, Mount Hyjal), by bones and pale "
        "crystals. It binds to you.",
        "Use it on the Lonely Lantern (the map mark): Ta'shkal appears beside it.",
        "Make sure no other hunter has just summoned it: your figurine could be used up for nothing.",
    ]),
]


def commit_of(root):
    return subprocess.run(["git", "-C", str(root), "rev-parse", "--short", "HEAD"], capture_output=True, text=True,
                          check=True).stdout.strip()


def fast_entries(root):
    family = None
    for line in (root / "BeastAndBow" / "Bestiary" / "Bestarium.lua").read_text(encoding="utf-8-sig").splitlines():
        section = re.match(r'    id = "(\w+)",', line)
        if section:
            family = section.group(1)
        entry = re.search(r'name = "([^"]+)".*?attackSpeed = ([0-9.]+)', line)
        if entry and float(entry.group(2)) <= FAST:
            name = re.sub(r" \((?:Rare|Elite|Rare Elite)\)$", "", entry.group(1))
            level = [int(n) for n in re.findall(r"\d+", re.search(r"level = (\{[\d, ]+\}|\d+)", line).group(1))]
            zone = re.search(r'zone = "([^"]+)"', line).group(1)
            yield name, FAMILIES[family], level[0], level[-1], float(entry.group(2)), zone


def pfquest_units(root):
    names = {}
    for number, name in re.findall(r'\[(\d+)\] = "((?:[^"\\]|\\.)*)"',
                                   (root / "db" / "enUS" / "units.lua").read_text(encoding="utf-8")):
        names.setdefault(name.replace("\\'", "'").lower(), []).append(int(number))
    units = {}
    text = (root / "db" / "units.lua").read_text(encoding="utf-8")
    for block in re.finditer(r"^  \[(\d+)\] = \{(.*?)^  \},", text, re.M | re.S):
        body = block.group(2)
        rank = re.search(r'\["rnk"\] = "(\d+)"', body)
        units[int(block.group(1))] = {
            "rank": RANKS.get(int(rank.group(1)), "") if rank else "",
            "coords": [(float(x), float(y), int(zone)) for x, y, zone in
                       re.findall(r"\{ ([\d.]+), ([\d.]+), (\d+), \d+ \}", body)],
        }
    return names, units


def npc_of(npcs, name):
    return next((i for i, npc in npcs.items() if npc["name"] == name), 0)


def fast_lines(bow, quest, npcs):
    maps = {npc["zone_id"]: npc["ui_map_id"] for npc in npcs.values() if npc.get("ui_map_id")}
    names, units = pfquest_units(quest)
    for name, family, level, speed, area, map_id, x, y, zone, taught, how in SECRET:
        yield "    { %s, %s, %d, %d, %.1f, \"secret\", %d, %d, %s, %s, %s, 1, %s, %s, %d }," % (
            quote(name), quote(family), level, level, speed, area, map_id, x, y, quote(zone), quote(taught),
            quote("\n".join(how)).replace("\n", "\\n"), npc_of(npcs, name))
    for name, family, low, high, speed, zone in fast_entries(bow):
        if zone.startswith("Zul'Gurub"):  # not open in Forever
            continue
        found = [i for i in names.get(name.lower(), ()) if i in units]
        found.sort(key=lambda i: (i not in npcs, -len(units[i]["coords"])))
        unit = units[found[0]] if found else {"rank": "", "coords": []}
        by_zone = {}
        for x, y, area in unit["coords"]:
            if area in maps:
                by_zone.setdefault(area, []).append((x, y))
        area, map_id, x, y, spots = 0, 0, 0, 0, 0
        if by_zone:
            area = max(by_zone, key=lambda a: len(by_zone[a]))
            map_id, spots = maps[area], len(by_zone[area])
            x, y = central(by_zone[area])
        taught = ""
        if found and found[0] in npcs:
            taught = " ".join(f"{a['key']}:{a['rank']}" for a in npcs[found[0]].get("abilities", []))
        yield "    { %s, %s, %d, %d, %.1f, %s, %d, %d, %s, %s, %s, %d, %s, nil, %d }," % (
            quote(name), quote(family), low, high, speed, quote(unit["rank"]), area, map_id, x, y, quote(zone),
            spots, quote(taught), found[0] if found else 0)


def main():
    root = Path(sys.argv[1])
    abilities = merged(read(root / "database" / "abilities" / "vanilla.json"),
                       read(root / "database" / "abilities" / "forever.json"))
    families = merged(read(root / "database" / "families" / "vanilla.json"),
                      read(root / "database" / "families" / "forever.json"))
    npcs = merged(beasts(root, "vanilla"), beasts(root, "forever"))
    bow, quest = Path(sys.argv[2]), Path(sys.argv[3])
    commit = commit_of(root)

    known = {key: {rank["rank"] for rank in ability["ranks"]} for key, ability in abilities.items()}

    lines = [
        "-- Generated by tools/gen_pet_data.py: do not edit by hand.",
        f"-- Pet abilities and tameable beasts from Tamed (https://github.com/moody/Tamed, commit {commit}),",
        "-- MIT License, Copyright (c) 2021-2026 moody. The full notice is in TAMED-LICENSE.txt.",
        f"-- Fast attackers from BeastAndBow (https://github.com/MrDesolass/BeastAndBow, commit {commit_of(bow)}),",
        "-- MIT License, Copyright (c) 2025 MrDesolass, placed with pfQuest (https://github.com/shagu/pfQuest,",
        f"-- commit {commit_of(quest)}), MIT License, Copyright (c) 2017-2021 Eric Mauser (Shagu). Notices:",
        "-- BEASTANDBOW-LICENSE.txt and PFQUEST-LICENSE.txt.",
        "local UI = MonraUI.UI",
        "",
        "-- pet families by the game's English name",
        "UI.PetFamilies = {",
    ]
    for key in sorted(families):
        lines.append(f"    [{quote(families[key]['name'])}] = {quote(key)},")
    lines += [
        "}",
        "",
        "-- ability = { name, families that can learn it (\"\" = all), ranks = { [rank] = { spell, pet level, cost } } }",
        "UI.PetAbilities = {",
    ]
    for key in sorted(abilities):
        ability = abilities[key]
        learned = " ".join(ability.get("learned_by", []))
        lines.append(f"    {key} = {{ name = {quote(ability['name'])}, families = {quote(learned)}, ranks = {{")
        for rank in sorted(ability["ranks"], key=lambda r: r["rank"]):
            lines.append("        [%d] = { %d, %d, %d }," % (
                rank["rank"], rank["spell_id"], rank.get("pet_level", 1), rank.get("training_cost", 0)))
        lines.append("    } },")
    lines += [
        "}",
        "",
        "-- { npc, name, lowest level, highest level, area, map, x, y, \"ability:rank ...\" }; map 0 = not on a map",
        "UI.PetBeasts = {",
    ]
    count = 0
    for npc_id in sorted(npcs):
        npc = npcs[npc_id]
        # a few beasts name an ability this flavor does not have (Gore is The Burning Crusade's): left out, as Tamed does
        taught = " ".join(f"{a['key']}:{a['rank']}" for a in npc.get("abilities", [])
                          if a["rank"] in known.get(a["key"], ()))
        if not taught:
            continue
        low, high = levels(npc["level_range"])
        map_id, x, y = npc.get("ui_map_id") or 0, 0, 0
        if map_id and npc.get("coords"):
            x, y = central(npc["coords"])
        else:
            map_id = 0
        lines.append("    { %d, %s, %d, %d, %d, %d, %s, %s, %s }," % (
            npc_id, quote(npc["name"]), low, high, npc.get("zone_id", 0), map_id, x, y, quote(taught)))
        count += 1
    lines.append("}")
    lines += ["", "-- what a family eats, by the game's English name", "UI.PetDiets = {"]
    for key in sorted(families):
        if families[key].get("diet"):
            lines.append(f"    [{quote(families[key]['name'])}] = {quote(', '.join(families[key]['diet']))},")
    fast = list(fast_lines(bow, quest, npcs))
    lines += [
        "}",
        "",
        "-- { name, family, lowest level, highest level, seconds between attacks, \"rare\"/\"elite\", area, map, x, y,",
        "--   zone as BeastAndBow names it, spots known there, \"ability:rank ...\", how to get a secret one, npc (for its model) }",
        "UI.PetFast = {",
        *fast,
        "}",
    ]
    OUT.write_text("\n".join(lines) + "\n", encoding="utf-8", newline="\n")
    print(f"{len(abilities)} abilities, {count} beasts, {len(fast)} fast attackers -> {OUT}")


if __name__ == "__main__":
    main()
