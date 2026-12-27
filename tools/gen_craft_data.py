#!/usr/bin/env python3
"""Builds modules/MonraUICharacter/CraftData.lua from the game's own tables.

Usage: python -I gen_craft_data.py <folder with the CSVs> <build> <out.lua> <classicdb.sql.gz>
The CSVs are https://wago.tools/db2/<Table>/csv?build=<build> for SkillLineAbility, SpellReagents, SpellEffect,
SpellName and ItemSparse. The skill a trainer asks for and the fee are server data, not in those tables: they come
from the trainer tables of CMaNGOS classic-db (GPL-3.0, Full_DB/*.sql.gz), only for recipes the game's tables have.
"""
import collections
import csv
import gzip
import pathlib
import re
import sys

# the professions that craft: Poisons, First Aid, Blacksmithing, Leatherworking, Alchemy, Cooking, Mining, Tailoring,
# Engineering, Enchanting
PROFESSIONS = (40, 129, 164, 165, 171, 185, 186, 197, 202, 333)
CREATE_ITEM = "24"
LEARN_SPELL = "36"
TRAINER_ROW = re.compile(r"\((\d+),(\d+),(\d+),(\d+),(\d+),")
TAUGHT_BY = re.compile(r"^(?:Pattern|Plans|Recipe|Schematic|Formula|Manual): (.+)$")


# Season of Discovery recipes are still in the game's tables, but Forever does not have them. Its spells sit in one
# range; Forever's own camp items were numbered inside it too and are told apart by their much higher item numbers.
SEASON_SPELLS = range(400000, 1240000)
FOREVER_ITEMS = 270000


def trainer_rows(path):
    """{(profession, spell a trainer sells): (lowest skill asked, fee)}"""
    found = {}
    with gzip.open(path, "rt", encoding="utf-8", errors="replace") as handle:
        for line in handle:
            if not line.startswith(("INSERT INTO `npc_trainer` ", "INSERT INTO `npc_trainer_template` ")):
                continue
            for match in TRAINER_ROW.finditer(line):
                _, spell, fee, skill, rank = map(int, match.groups())
                if skill in PROFESSIONS and rank > 0:
                    found[skill, spell] = min(found.get((skill, spell), (rank, fee)), (rank, fee))
    return found


def sql_values(line):
    """The rows of one INSERT line, each a list of its fields as text (strings without their quotes)."""
    row, field, quoted, depth, i = [], [], False, 0, line.index("VALUES") + 6
    while i < len(line):
        c = line[i]
        if quoted:
            if c == "\\":
                i += 1
                field.append(line[i])
            elif c == "'":
                quoted = False
            else:
                field.append(c)
        elif c == "'":
            quoted = True
        elif c == "(" and depth == 0:
            row, field, depth = [], [], 1
        elif depth and c == ",":
            row.append("".join(field))
            field = []
        elif depth and c == ")":
            row.append("".join(field))
            yield row
            depth = 0
        elif depth:
            field.append(c)
        i += 1


def teaching_spells(path):
    """{spell a trainer sells: the spell it teaches}, from the database's own spell table"""
    columns, found = [], {}
    with gzip.open(path, "rt", encoding="utf-8", errors="replace") as handle:
        reading = False
        for line in handle:
            if line.startswith("CREATE TABLE `spell_template`"):
                reading = True
            elif reading:
                if line.lstrip().startswith("`"):
                    columns.append(line.split("`")[1])
                elif line.startswith(")"):
                    reading = False
            elif line.startswith("INSERT INTO `spell_template`"):
                ident = columns.index("Id")
                pairs = [(columns.index(f"Effect{n}"), columns.index(f"EffectTriggerSpell{n}")) for n in (1, 2, 3)]
                for row in sql_values(line):
                    for effect, taught in pairs:
                        if row[effect] == LEARN_SPELL and row[taught] != "0":
                            found.setdefault(int(row[ident]), int(row[taught]))
    return found


def main(folder, build, out, classic):
    def rows(name):
        with open(pathlib.Path(folder) / (name + ".csv"), encoding="utf-8", newline="") as handle:
            yield from csv.DictReader(handle)

    names = {int(r["ID"]): r["Name_lang"] for r in rows("SpellName")}
    reagents = {}
    for r in rows("SpellReagents"):
        list_ = [(int(r[f"Reagent_{i}"]), int(r[f"ReagentCount_{i}"])) for i in range(8)]
        list_ = [(item, count) for item, count in list_ if item > 0 and count > 0]
        if list_:
            reagents[int(r["SpellID"])] = list_
    made, teaches = {}, {}
    for r in rows("SpellEffect"):
        if r["Effect"] == LEARN_SPELL and int(r["EffectTriggerSpell"]) > 0:
            teaches[int(r["SpellID"])] = int(r["EffectTriggerSpell"])
        if r["Effect"] == CREATE_ITEM and int(r["EffectItemType"]) > 0:
            count = max(1, round(float(r["EffectBasePointsF"])))
            made[int(r["SpellID"])] = (int(r["EffectItemType"]), count)

    # a pattern, plan or recipe item says the skill it needs; it names the spell it teaches
    taught = {}
    for r in rows("ItemSparse"):
        match = TAUGHT_BY.match(r["Display_lang"])
        skill, rank = int(r["RequiredSkill"]), int(r["RequiredSkillRank"])
        if match and skill in PROFESSIONS and rank > 0:
            taught[skill, match.group(1)] = (rank, int(r["ID"]))

    # a trainer sells a spell that teaches the recipe: the game's tables know some, the database's the rest
    teaches = {**teaching_spells(classic), **teaches}
    trainer = {(line, teaches.get(spell, spell)): value for (line, spell), value in trainer_rows(classic).items()}

    recipes = collections.defaultdict(dict)
    for r in rows("SkillLineAbility"):
        line, spell = int(r["SkillLine"]), int(r["Spell"])
        grey, yellow = int(r["TrivialSkillLineRankHigh"]), int(r["TrivialSkillLineRankLow"])
        if line not in PROFESSIONS or spell not in reagents or grey <= 0:
            continue
        item, count = made.get(spell, (0, 0))
        if spell in SEASON_SPELLS and item < FOREVER_ITEMS:
            continue
        low = int(r["MinSkillLineRank"])
        learn, pattern = taught.get((line, names.get(spell)), (low if low > 1 else 0, 0))
        fee = 0
        if not pattern and (line, spell) in trainer:
            learn, fee = trainer[line, spell]
            # Forever moved some ranges down: a recipe is never asked for above where it turns yellow
            if learn > yellow:
                learn = max(1, yellow - 20)
        recipes[line][spell] = (learn, yellow, grey, item, count, pattern, reagents[spell], fee)

    lines = [
        "-- Generated by tools/gen_craft_data.py - do not edit.",
        f"-- Source: the game's own tables, build {build}, read through wago.tools.",
        "-- Trainer skills and fees: CMaNGOS classic-db (GPL-3.0); a visit to a trainer overrides them in game.",
        "-- [profession][spell] = { skill to learn (0: not in the tables, a trainer teaches it), yellow, grey,",
        "--     item made, how many, pattern item (0: none), { reagent, count, ... }, trainer's fee }",
        "local UI = MonraUI.UI",
        "UI.CraftData = {",
    ]
    for line in sorted(recipes):
        lines.append(f"    [{line}] = {{")
        for spell, (learn, yellow, grey, item, count, pattern, needs, fee) in sorted(recipes[line].items()):
            flat = ",".join(f"{i},{c}" for i, c in needs)
            lines.append(f"        [{spell}]={{{learn},{yellow},{grey},{item},{count},{pattern},{{{flat}}},{fee}}},")
        lines.append("    },")
    lines.append("}")
    pathlib.Path(out).write_text("\n".join(lines) + "\n", encoding="utf-8", newline="\n")
    for line in sorted(recipes):
        known = sum(1 for r in recipes[line].values() if r[0] > 0)
        trained = sum(1 for r in recipes[line].values() if r[7] > 0)
        print(f"profession {line}: {len(recipes[line])} recipes, {known} with a known skill to learn, "
              f"{trained} from a trainer")


if __name__ == "__main__":
    main(*sys.argv[1:5])
