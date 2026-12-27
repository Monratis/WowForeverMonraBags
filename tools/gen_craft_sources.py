#!/usr/bin/env python3
"""Builds modules/MonraUICharacter/CraftSources.lua: where a recipe comes from, so no other addon is needed.

Usage: python gen_craft_sources.py <CraftData.lua> <classicdb.sql.gz> <folder with UiMap CSVs> <out.lua> <cooldowns out.lua>
NPCs, vendors, drops, quests, trainers and cooldowns are server data: CMaNGOS classic-db (GPL-3.0). The zone a spawn
stands in comes from the game's UiMap and UiMapAssignment tables (wago.tools).
"""
import collections
import csv
import gzip
import pathlib
import re
import sys

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
from gen_craft_data import PROFESSIONS, sql_values  # noqa: E402

TABLES = ("creature", "creature_template", "creature_questrelation", "quest_template", "spell_template",
          "npc_vendor", "npc_vendor_template", "npc_trainer", "npc_trainer_template",
          "creature_loot_template", "reference_loot_template", "gameobject", "gameobject_template")
ALLIANCE, HORDE = 1 | 4 | 8 | 64, 2 | 16 | 32 | 128  # the races of each side, as a quest asks for them
ZONE = "3"  # UiMap.Type
SHOWN = 8  # vendors or monsters listed for one recipe
PER_ZONE = 4  # spots of one kind of place kept for a zone
WORLD = 20  # a recipe more kinds of monsters than this drop is a world drop
RANKS = {"Apprentice": 1, "Journeyman": 2, "Expert": 3, "Artisan": 4, "Master": 4}


def read(path):
    """{table: [{column: text}]} of the tables we need"""
    columns, rows, creating = collections.defaultdict(list), collections.defaultdict(list), None
    with gzip.open(path, "rt", encoding="utf-8", errors="replace") as handle:
        for line in handle:
            start = re.match(r"CREATE TABLE `(\w+)`", line)
            if start:
                creating = start.group(1) if start.group(1) in TABLES else None
            elif creating:
                if line.lstrip().startswith("`"):
                    columns[creating].append(line.split("`")[1])
                elif line.startswith(")"):
                    creating = None
            else:
                insert = re.match(r"INSERT INTO `(\w+)`", line)
                if insert and insert.group(1) in TABLES:
                    name = insert.group(1)
                    rows[name].extend(dict(zip(columns[name], values)) for values in sql_values(line))
    return rows


def zones(folder):
    """[(continent, min x, min y, max x, max y, UiMap)], the smallest first: it wins where rectangles overlap"""
    def rows(name):
        with open(pathlib.Path(folder) / (name + ".csv"), encoding="utf-8", newline="") as handle:
            yield from csv.DictReader(handle)

    kinds = {r["ID"] for r in rows("UiMap") if r["Type"] == ZONE}
    found = [(int(r["MapID"]), float(r["Region_0"]), float(r["Region_1"]), float(r["Region_3"]), float(r["Region_4"]),
              int(r["UiMapID"])) for r in rows("UiMapAssignment") if r["UiMapID"] in kinds and r["OrderIndex"] == "0"]
    return sorted(found, key=lambda z: (z[3] - z[1]) * (z[4] - z[2]))


def place(areas, continent, x, y):
    """(UiMap, x, y in percent) of a world position, None inside an instance"""
    for on, low_x, low_y, high_x, high_y, ui_map in areas:
        if on == continent and low_x <= x <= high_x and low_y <= y <= high_y:
            return ui_map, round((high_y - y) / (high_y - low_y) * 100, 1), round((high_x - x) / (high_x - low_x) * 100, 1)


def text(value):
    return '"' + value.replace("\\", "\\\\").replace('"', '\\"') + '"'


def main(data, classic, maps, out, waits):
    recipes, line = {}, 0
    for row in pathlib.Path(data).read_text(encoding="utf-8").splitlines():
        head = re.match(r"\s*\[(\d+)\] = \{$", row)
        if head:
            line = int(head.group(1))
        recipe = re.match(r"\s*\[(\d+)\]=\{\d+,\d+,\d+,\d+,\d+,(\d+),", row)
        if recipe:
            recipes[line, int(recipe.group(1))] = int(recipe.group(2))
    patterns = {item for item in recipes.values() if item}
    spells = {spell for _, spell in recipes}

    db = read(classic)
    areas = zones(maps)
    npcs = {int(r["Entry"]): r for r in db["creature_template"]}
    spots = {}
    for r in db["creature"]:
        ident = int(r["id"])
        if not spots.get(ident):
            spots[ident] = place(areas, int(r["map"]), float(r["position_x"]), float(r["position_y"]))

    # a side for each faction template: that of the quests its NPCs give, when they all agree
    quests = {int(r["entry"]): r for r in db["quest_template"]}
    gives, sides = collections.defaultdict(list), collections.defaultdict(set)
    for r in db["creature_questrelation"]:
        npc, quest = int(r["id"]), int(r["quest"])
        gives[quest].append(npc)
        races = int(quests[quest]["RequiredRaces"]) if quest in quests else 0
        side = "A" if races & ALLIANCE and not races & HORDE else "H" if races & HORDE and not races & ALLIANCE else ""
        if side and npc in npcs:
            sides[npcs[npc]["Faction"]].add(side)

    def side_of(npc):
        found = sides.get(npcs[npc]["Faction"], set())
        return next(iter(found)) if len(found) == 1 else ""

    used = set()

    def listed(found):
        """the NPCs worth naming: those that stand on a zone map first"""
        keep = sorted((n for n in found if n in npcs and n in spots), key=lambda n: (spots[n] is None, n))[:SHOWN]
        used.update(keep)
        return keep

    def templated(table, column):
        by_template = collections.defaultdict(list)
        for ident, r in npcs.items():
            if int(r[column]):
                by_template[int(r[column])].append(ident)
        return by_template.get, db[table]

    vendors = collections.defaultdict(set)
    for r in db["npc_vendor"]:
        if int(r["item"]) in patterns:
            vendors[int(r["item"])].add(int(r["entry"]))
    owners, rows = templated("npc_vendor_template", "VendorTemplateId")
    for r in rows:
        if int(r["item"]) in patterns:
            vendors[int(r["item"])].update(owners(int(r["entry"]), []))

    # loot: a row is an item, or (mincountOrRef < 0) a whole table of the reference loot
    references = collections.defaultdict(list)
    for r in db["reference_loot_template"]:
        if int(r["item"]) in patterns:
            references[int(r["entry"])].append((int(r["item"]), abs(float(r["ChanceOrQuestChance"]))))
    loot = collections.defaultdict(dict)
    for r in db["creature_loot_template"]:
        ref, chance = int(r["mincountOrRef"]), float(r["ChanceOrQuestChance"])
        if ref < 0:
            for item, inner in references.get(-ref, []):
                share = abs(chance) * (inner or 0) / 100
                loot[item].setdefault(int(r["entry"]), share)
        elif int(r["item"]) in patterns:
            loot[int(r["item"])][int(r["entry"])] = abs(chance)
    droppers = collections.defaultdict(list)
    for ident, r in npcs.items():
        if int(r["LootId"]):
            droppers[int(r["LootId"])].append(ident)

    rewards = collections.defaultdict(list)
    fields = [f"RewItemId{i}" for i in range(1, 5)] + [f"RewChoiceItemId{i}" for i in range(1, 7)]
    for ident, r in quests.items():
        for item in {int(r[f]) for f in fields} & patterns:
            rewards[item].append(ident)

    sources = []
    for item in sorted(patterns):
        parts = []
        sold = listed(vendors.get(item, ()))
        if sold:
            parts.append("v={%s}" % ",".join(map(str, sold)))
        kinds = {npc: chance for table, chance in loot.get(item, {}).items() for npc in droppers.get(table, [])
                 if npc in spots}
        if len(kinds) > WORLD:
            parts.append("w=true")
        elif kinds:
            best = sorted(kinds, key=lambda n: (-kinds[n], n))[:SHOWN]
            used.update(best)
            parts.append("d={%s}" % ",".join("{%d,%g}" % (n, round(kinds[n], 2)) for n in best))
        asked = []
        for quest in rewards.get(item, [])[:SHOWN]:
            starter = listed(gives.get(quest, []))
            asked.append("{%d,%d,%s}" % (quest, starter[0] if starter else 0, text(quests[quest]["Title"])))
        if asked:
            parts.append("q={%s}" % ",".join(asked))
        if parts:
            sources.append(f"    [{item}]={{{','.join(parts)}}},")

    # trainers: who sells which recipe, and how far each of them teaches
    teaches = {}
    for r in db["spell_template"]:
        for i in (1, 2, 3):
            if r[f"Effect{i}"] == "36" and int(r[f"EffectTriggerSpell{i}"]):
                teaches[int(r["Id"])] = int(r[f"EffectTriggerSpell{i}"])
    taught, trainers = set(), collections.defaultdict(dict)
    owners, template_rows = templated("npc_trainer_template", "TrainerTemplateId")
    offers = [(int(r["entry"]), r) for r in db["npc_trainer"]]
    offers += [(npc, r) for r in template_rows for npc in owners(int(r["entry"]), [])]
    for npc, r in offers:
        skill_line, rank = int(r["reqskill"]), int(r["reqskillvalue"])
        if skill_line not in PROFESSIONS or npc not in spots or not spots[npc]:
            continue
        spell = teaches.get(int(r["spell"]), int(r["spell"]))
        if spell in spells:
            taught.add(spell)
        trainers[skill_line][npc] = max(trainers[skill_line].get(npc, 0), rank)
    trainer_lines = []
    for skill_line in sorted(trainers):
        entries = []
        for npc, most in sorted(trainers[skill_line].items()):
            title = npcs[npc]["SubName"]
            rank = next((v for k, v in RANKS.items() if k in title), 4 if most > 225 else 3 if most > 150
                        else 2 if most > 75 else 1)
            used.add(npc)
            entries.append("{%d,%d}" % (npc, rank))
        trainer_lines.append(f"    [{skill_line}]={{{','.join(entries)}}},")

    cooldowns = {}
    for r in db["spell_template"]:
        ident = int(r["Id"])
        if ident in spells:
            wait = max(int(r["RecoveryTime"]), int(r["CategoryRecoveryTime"])) // 1000
            if wait >= 3600:  # shorter ones (a campfire) are not worth a reminder
                cooldowns[ident] = wait

    # what a recipe asks for besides materials: a place (spell focus) and tools carried
    needs, focuses, tools = [], set(), set()
    for r in sorted(db["spell_template"], key=lambda r: int(r["Id"])):
        ident = int(r["Id"])
        if ident not in spells:
            continue
        focus = int(r["RequiresSpellFocus"])
        carried = [int(r[k]) for k in ("Totem1", "Totem2") if int(r[k])]
        if focus or carried:
            needs.append(f"    [{ident}]={{{','.join(map(str, [focus] + carried))}}},")
            focuses.update([focus] if focus else [])
            tools.update(carried)

    # where each place stands: a few spots per zone are enough to lead to the nearest
    kinds = {int(r["entry"]): int(r["data0"]) for r in db["gameobject_template"] if r["type"] == "8"}
    found = collections.defaultdict(lambda: collections.defaultdict(list))
    for r in db["gameobject"]:
        focus = kinds.get(int(r["id"]))
        spot = focus in focuses and place(areas, int(r["map"]), float(r["position_x"]), float(r["position_y"]))
        if spot and len(found[focus][spot[0]]) < PER_ZONE:
            found[focus][spot[0]].append(spot)
    places = [f"    [{focus}]={{{','.join('{%d,%g,%g}' % s for z in sorted(zones_) for s in zones_[z])}}},"
              for focus, zones_ in sorted(found.items())]

    # every vendor of a tool: the nearest is picked in game
    sellers = collections.defaultdict(set)
    for r in db["npc_vendor"]:
        if int(r["item"]) in tools:
            sellers[int(r["item"])].add(int(r["entry"]))
    owners, rows = templated("npc_vendor_template", "VendorTemplateId")
    for r in rows:
        if int(r["item"]) in tools:
            sellers[int(r["item"])].update(owners(int(r["entry"]), []))
    sold_lines = []
    for item, found_npcs in sorted(sellers.items()):
        keep = sorted(n for n in found_npcs if n in npcs and spots.get(n))
        used.update(keep)
        sold_lines.append(f"    [{item}]={{{','.join(map(str, keep))}}},")

    npc_lines = []
    for npc in sorted(used):
        spot = spots.get(npc)
        where = "%d,%g,%g" % spot if spot else "0,0,0"
        npc_lines.append(f"    [{npc}]={{{text(npcs[npc]['Name'])},{text(side_of(npc))},{where}}},")

    lines = [
        "-- Generated by tools/gen_craft_sources.py - do not edit.",
        "-- Source: CMaNGOS classic-db (GPL-3.0); zones from the game's UiMap tables. Recipes Forever added are not",
        "-- in it. A side is told from the quests an NPC's faction gives, empty when they do not tell.",
        "local UI = MonraUI.UI",
        "-- [npc] = { name, side, map (0: inside an instance), x, y }",
        "UI.CraftNPCs = {", *npc_lines, "}",
        "-- [recipe item] = { v = vendors, d = { npc, chance }, q = { quest, npc, title }, w = world drop }",
        "UI.CraftSources = {", *sources, "}",
        "-- [profession] = { { npc, rank } }",
        "UI.CraftTrainers = {", *trainer_lines, "}",
        "-- recipes a trainer sells",
        "UI.CraftTaught = {", *[f"    [{s}]=true," for s in sorted(taught)], "}",
        "-- [recipe] = { spell focus (0: none), tool item, ... }",
        "UI.CraftNeeds = {", *needs, "}",
        "-- [spell focus] = { { map, x, y }, ... }",
        "UI.CraftPlaces = {", *places, "}",
        "-- [tool item] = { npc, ... } who sell it",
        "UI.CraftToolVendors = {", *sold_lines, "}",
    ]
    pathlib.Path(out).write_text("\n".join(lines) + "\n", encoding="utf-8", newline="\n")
    line_of = {spell: skill_line for skill_line, spell in recipes}
    pathlib.Path(waits).write_text("\n".join([
        "-- Generated by tools/gen_craft_sources.py - do not edit.",
        "-- Source: CMaNGOS classic-db (GPL-3.0). [recipe] = { profession, seconds before it can be made again }",
        "local UI = MonraUI.UI",
        "UI.CraftCooldownData = {",
        *[f"    [{s}]={{{line_of[s]},{w}}}," for s, w in sorted(cooldowns.items())],
        "}",
    ]) + "\n", encoding="utf-8", newline="\n")
    print(f"{len(npc_lines)} NPCs, {len(sources)} recipe items, {len(taught)} trainer recipes, "
          f"{len(cooldowns)} cooldowns: { {s: w for s, w in cooldowns.items()} }")
    missing = patterns - {int(s.split('[')[1].split(']')[0]) for s in sources}
    print(f"recipe items without a source: {len(missing)} of {len(patterns)}")


if __name__ == "__main__":
    main(*sys.argv[1:6])
