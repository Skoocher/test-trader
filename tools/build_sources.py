"""One-off: builds data/recipe_sources.json from the public Classic world database (github.com/brotalnia/database).
For every recipe item: Horde and neutral vendors (with reputation needed), the mobs that drop it (top by chance), quests that give it.
For every crafted product: the Horde and neutral trainers who teach it. Run with the path to an extracted world_full_*.sql cache
made by tools' loader (a pickle of the tables). Not run by the hourly collector."""
import json, math, os, pickle, sys
from collections import defaultdict

HERE = os.path.dirname(os.path.abspath(__file__))
# 135: the libram turn-ins' parts, so each can say where it comes from
PARTS = [18332, 18333, 18334, 18335, 14344, 12938, 12753, 12735, 12363, 11754, 11752, 8424, 11732, 8411, 11733, 11952, 11734, 11564, 11753, 11567, 11751, 11736, 11737, 11951, 11563]
RANKS = ["Hated", "Hostile", "Unfriendly", "Neutral", "Friendly", "Honored", "Revered", "Exalted"]
HORDE_RACES, ALLIANCE_RACES = 2 | 16 | 32 | 128, 1 | 4 | 8 | 64


def latest(rows, key="entry"):
    out = {}
    for r in rows:
        k = int(r[key]); p = int(r.get("patch") or 0)
        if p <= 10 and (k not in out or p >= int(out[k].get("patch") or 0)): out[k] = r
    return out


def main(pkl, out_path):
    db = pickle.load(open(pkl, "rb"))
    for t in db.values():
        for r in t:
            for k in r: r[k] = r[k].strip()
    ref = json.load(open(os.path.join(HERE, "..", "data", "recipes_from.json"), encoding="utf-8"))
    wanted = {int(i) for i in ref["items"]} | set(PARTS)
    products = {int(k.split(":")[1]) for k in ref["learn"]}
    items = latest(db["item_template"]); npcs = latest(db["creature_template"]); quests = latest(db["quest_template"]); spells = latest(db["spell_template"])
    ftmpl = {int(r["id"]): r for r in db["faction_template"]}
    fname = {int(r["id"]): r["name"] for r in db["faction"]}
    maps = {int(r["entry"]): r for r in db["map_template"]}
    taxi = [(int(r["map_id"]), float(r["x"]), float(r["y"]), r["name"]) for r in db["taxi_nodes"] if ", " in r["name"] and not any(w in r["name"] for w in (" to ", "Zep", "Transport", "Generic", "Boat"))]
    spawn = {}
    for r in db["creature"]:
        i = int(r["id"])
        m = maps.get(int(r["map"]))
        if m and any(w in m["map_name"] for w in ("Zep", "Boat", "Transport", "Ship", "Test")): continue
        if i not in spawn: spawn[i] = (int(r["map"]), float(r["position_x"]), float(r["position_y"]))

    def hostile(n):
        f = ftmpl.get(int(n["faction"]))
        if not f: return False
        return bool(int(f["hostile_mask"]) & 4) or "67" in (f["enemy_faction1"], f["enemy_faction2"], f["enemy_faction3"], f["enemy_faction4"])

    def where(i, zone_only=False):
        s = spawn.get(i)
        if not s: return ""
        m = maps.get(s[0])
        if m and int(m["map_type"]) != 0: return m["map_name"]
        best = min((t for t in taxi if t[0] == s[0]), key=lambda t: (t[1] - s[1]) ** 2 + (t[2] - s[2]) ** 2, default=None)
        if not best: return m["map_name"] if m else ""
        name = best[3]
        if zone_only and ", " in name: return name.split(", ", 1)[1]
        return name

    def lvl(n): a, b = int(n["level_min"]), int(n["level_max"]); return str(a) if a == b else f"{a}-{b}"

    out = {"items": {}, "trainers": {}}
    # vendors
    vend = defaultdict(list)
    vtmpl = defaultdict(list)
    for r in db["npc_vendor_template"]: vtmpl[int(r["entry"])].append(r)
    for r in db["npc_vendor"]: vend[int(r["entry"])].append(r)
    for e, n in npcs.items():
        if int(n.get("vendor_id") or 0): vend[e] += vtmpl[int(n["vendor_id"])]
    for e, rows in vend.items():
        n = npcs.get(e)
        if not n or hostile(n) or e not in spawn: continue
        for r in rows:
            i = int(r["item"])
            if i not in wanted: continue
            it = items.get(i, {})
            rep = int(it.get("required_reputation_faction") or 0)
            o = out["items"].setdefault(str(i), {})
            o.setdefault("v", []).append([n["name"], where(e), int(it.get("buy_price") or 0), fname.get(rep, "") if rep else "", RANKS[int(it.get("required_reputation_rank") or 0)] if rep else "", 1 if int(r["maxcount"]) > 0 else 0])
    # drops: chance of an item from a loot table, following references
    def tables(rows):
        t = defaultdict(list)
        for r in rows:
            if int(r.get("patch_min") or 0) <= 10: t[int(r["entry"])].append(r)
        return t
    cl, rl = tables(db["creature_loot_template"]), tables(db["reference_loot_template"])
    def chances(table, entry, seen=()):
        rows = table[entry] if table is not None else rl[entry]
        groups = defaultdict(list)
        for r in rows: groups[int(r["groupid"])].append(r)
        got = defaultdict(float)
        for g, rs in groups.items():
            fixed = sum(abs(float(r["ChanceOrQuestChance"])) for r in rs if float(r["ChanceOrQuestChance"]) != 0)
            zero = [r for r in rs if float(r["ChanceOrQuestChance"]) == 0]
            for r in rs:
                c = abs(float(r["ChanceOrQuestChance"]))
                if c == 0: c = (100 - fixed) / len(zero) if g else 100 if not zero else 0
                ref = int(r["mincountOrRef"])
                if ref < 0:
                    if -ref in seen: continue
                    for i, cc in chances(None, -ref, seen + (-ref,)).items(): got[i] += c / 100 * cc * max(1, int(r["maxcount"]))
                else: got[int(r["item"])] += c
        return got
    drops = defaultdict(list)
    byloot = defaultdict(list)
    for e, n in npcs.items():
        if int(n.get("loot_id") or 0): byloot[int(n["loot_id"])].append(e)
    for lid, es in byloot.items():
        if lid not in cl: continue
        for i, c in chances(cl, lid).items():
            if i in wanted and c > 0:
                for e in es: drops[i].append((c, e))
    for i, ds in drops.items():
        ds.sort(key=lambda x: -x[0])
        o = out["items"].setdefault(str(i), {})
        levels = sorted(int(npcs[e]["level_max"]) for _, e in ds)
        if len(ds) >= 40: o["w"] = [levels[len(levels) // 10], levels[-1 - len(levels) // 10], len(ds)]
        o["d"] = [[npcs[e]["name"], round(c, 3), lvl(npcs[e]), where(e, True)] for c, e in ds[:10]]
    # objects you loot (plants, chests, things on the ground): which ones, how likely, and where
    gl = tables(db["gameobject_loot_template"])
    gobs = latest(db["gameobject_template"])
    gspawn = {}
    for r in db["gameobject"]:
        i = int(r["id"])
        if i not in gspawn: gspawn[i] = (int(r["map"]), float(r["position_x"]), float(r["position_y"]))
    def gwhere(i, zone_only=True):
        s2 = gspawn.get(i)
        if not s2: return ""
        m = maps.get(s2[0])
        if m and int(m["map_type"]) != 0: return m["map_name"]
        best = min((t for t in taxi if t[0] == s2[0]), key=lambda t: (t[1] - s2[1]) ** 2 + (t[2] - s2[2]) ** 2, default=None)
        if not best: return ""
        return best[3].split(", ", 1)[1] if zone_only and ", " in best[3] else best[3]
    objs = defaultdict(list)
    for e, g in gobs.items():
        if int(g.get("type") or 0) != 3: continue
        lid = int(g.get("data1") or 0)
        if lid not in gl: continue
        for i, c in chances(gl, lid).items():
            if i in PARTS and c > 0: objs[i].append((c, e))
    for i, os_ in objs.items():
        os_.sort(key=lambda x: -x[0])
        seen, keep = set(), []
        for c, e in os_:
            nm = gobs[e]["name"]
            if nm in seen: continue
            seen.add(nm); keep.append([nm, round(c, 3), gwhere(e)])
        out["items"].setdefault(str(i), {})["o"] = keep[:6]
    # quests
    givers = defaultdict(list)
    for r in db["creature_questrelation"]: givers[int(r["quest"])].append(int(r["id"]))
    for q, r in quests.items():
        races = int(r["RequiredRaces"] or 0)
        if races and not races & HORDE_RACES: continue
        rew = {int(r.get(f"RewItemId{k}") or 0) for k in range(1, 5)} | {int(r.get(f"RewChoiceItemId{k}") or 0) for k in range(1, 7)}
        for i in rew & wanted:
            g = next((npcs[e] for e in givers[q] if e in npcs and not hostile(npcs[e])), None)
            ge = next((e for e in givers[q] if e in npcs and not hostile(npcs[e])), None)
            out["items"].setdefault(str(i), {}).setdefault("q", []).append([r["Title"], g["name"] if g else "", where(ge) if ge else "", int(r["QuestLevel"] or 0)])
    # trainers: what each one teaches, by the item the recipe makes
    ttmpl = defaultdict(list)
    for r in db["npc_trainer_template"]: ttmpl[int(r["entry"])].append(r)
    teach = defaultdict(list)
    for r in db["npc_trainer"]: teach[int(r["entry"])].append(r)
    for e, n in npcs.items():
        if int(n.get("trainer_id") or 0): teach[e] += ttmpl[int(n["trainer_id"])]
    def makes(s):
        sp = spells.get(s)
        if not sp: return 0
        if int(sp["effect1"]) == 36: sp = spells.get(int(sp["effectTriggerSpell1"])) or {}
        for k in (1, 2, 3):
            if int(sp.get(f"effect{k}") or 0) == 24: return int(sp.get(f"effectItemType{k}") or 0)
        return 0
    for e, rows in teach.items():
        n = npcs.get(e)
        if not n or hostile(n) or e not in spawn: continue
        for r in rows:
            p = makes(int(r["spell"]))
            if p in products:
                out["trainers"].setdefault(str(p), []).append([n["name"], n["subname"], where(e), int(r["spellcost"]), int(r["reqskillvalue"])])
    CITY = ("Orgrimmar", "Undercity", "Thunder Bluff")
    for p, ts in out["trainers"].items():
        seen, keep = set(), []
        for t in sorted(ts, key=lambda t: (not any(c in t[2] for c in CITY), t[2], t[0])):
            if t[0] not in seen: seen.add(t[0]); keep.append(t)
        out["trainers"][p] = keep[:6]
    for o in out["items"].values():
        if "v" in o: o["v"] = sorted({tuple(v) for v in o["v"]}, key=lambda v: (bool(v[3]), v[1]))[:6]
    json.dump(out, open(out_path, "w", encoding="utf-8"), ensure_ascii=False, separators=(",", ":"), sort_keys=True)
    print(len(out["items"]), "recipe items,", len(out["trainers"]), "trained products")


if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2] if len(sys.argv) > 2 else os.path.join(HERE, "..", "data", "recipe_sources.json"))


def lua(json_path, lua_path):
    """Writes the reference as a Lua file shipped with the addon (it doesn't change, so it isn't in the hourly price file)."""
    d = json.load(open(json_path, encoding="utf-8"))
    q = lambda s: '"' + str(s).replace("\\", "\\\\").replace('"', '\\"').replace("|", "/") + '"'
    def val(v):
        if isinstance(v, list): return "{" + ",".join(val(x) for x in v) + "}"
        if isinstance(v, float): return ("%.3f" % v).rstrip("0").rstrip(".")
        if isinstance(v, int): return str(v)
        return q(v)
    out = ["-- Where recipes come from, from the public Classic world database. Made by tools/build_sources.py.", "local _, ns = ...", "ns.SOURCES = { i = {"]
    for i in sorted(d["items"], key=int):
        o = d["items"][i]
        out.append(f"[{i}]={{" + ",".join(f"{k}={val(o[k])}" for k in sorted(o)) + "},")
    out.append("}, t = {")
    for p in sorted(d["trainers"], key=int): out.append(f"[{p}]={val(d['trainers'][p])},")
    out.append("}, r = {")
    ref = json.load(open(os.path.join(HERE, "..", "data", "recipes_from.json"), encoding="utf-8"))
    by = {}
    for k, (skill, its) in ref["learn"].items():
        if its: by.setdefault(int(k.split(":")[1]), set()).update(its)
    for p in sorted(by): out.append(f"[{p}]={{" + ",".join(str(i) for i in sorted(by[p])) + "},")
    out.append("}, n = {")                                         # recipe items' names, for searching by the recipe's own name
    for i in sorted(ref["items"], key=int): out.append(f"[{i}]={q(ref['items'][i][0])},")
    out.append("} }")
    open(lua_path, "w", encoding="utf-8", newline="\n").write("\n".join(out) + "\n")
