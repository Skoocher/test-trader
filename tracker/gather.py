"""What each herb, vein and beast gives on average. The numbers are in data/gather.json, by name.

Herbs, veins and the named beasts come from what players recorded in Forever (Wowhead, as averaged by farmboy.evyl.net). Swings per
vein and the other beasts come from Classic's tables (cmangos/classic-db)."""
import json, os

FILE = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "data", "gather.json")


def load(names):
    """The table with item IDs instead of names. names: item ID -> name. Items we don't know are left out."""
    with open(FILE, encoding="utf-8") as f: raw = json.load(f)
    ids = {}
    for i, n in names.items(): ids.setdefault(n.lower().replace("’", "'"), int(i))
    def flat(items): return [x for n, q in items.items() if n.lower() in ids for x in (ids[n.lower()], q)]
    return dict(scarce=[ids[n.lower()] for n in raw["scarce"] if n.lower() in ids],
                nodes={n: (v["prof"], v["skill"], v["swings"], flat(v["items"]), flat(v.get("zg", {}))) for n, v in raw["nodes"].items()},
                skins=[(level, flat(items)) for level, items in raw["skins"]], beasts={n: f for n, v in raw["beasts"].items() if (f := flat(v))}, skinnable=raw["skinnable"])
