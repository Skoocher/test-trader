"""Makes a FAKE auction house and runs it through the real tracker, to test it and preview the dashboard."""
import json, math, os, random, shutil, sys
from datetime import datetime
from zoneinfo import ZoneInfo
from collect import ROOT, config, publish, summarise
from tracker import catalog, disenchant, movement
from tracker.store import Store, write

KEEP = """Flask of the Titans|Flask of Supreme Power|Flask of Distilled Wisdom|Major Mana Potion|Superior Mana Potion|
Greater Fire Protection Potion|Greater Shadow Protection Potion|Elixir of the Mongoose|Greater Arcane Elixir|Mageblood Elixir|
Elixir of Giants|Free Action Potion|Limited Invulnerability Potion|Mighty Rage Potion|Stonescale Oil|Arcanite Bar|
Flask of Natural Aggression|Flask of Natural Swiftness|Elixir of Greater Agility|Shadow Oil|Blackmouth Oil""".replace("\n", "").split("|")
BASE = {"Black Lotus": 450000, "Death Lotus": 380000, "Dreamfoil": 9500, "Gromsblood": 7800, "Mountain Silversage": 12500, "Plaguebloom": 8800,
        "Icecap": 10500, "Sungrass": 4200, "Blindweed": 5200, "Ghost Mushroom": 11000, "Golden Sansam": 4500, "Demonsage": 9000,
        "Marefoil": 8200, "Arcane Crystal": 320000, "Thorium Bar": 9000, "Stonescale Eel": 6000, "Elemental Fire": 28000,
        "Fadeleaf": 2600, "Grave Moss": 5200, "Goldthorn": 2400, "Stranglekelp": 1900, "Oily Blackmouth": 900}


OTHER = {14227: ("Ironweb Spider Silk", 11200), 14047: ("Runecloth", 2600), 10620: ("Thorium Ore", 4200), 8170: ("Rugged Leather", 1900), 12364: ("Huge Emerald", 52000), 7078: ("Essence of Fire", 61000),
         7080: ("Essence of Water", 48000), 12811: ("Righteous Orb", 140000), 4338: ("Mageweave Cloth", 1500), 12808: ("Essence of Undeath", 39000), 13422: ("Stonescale Eel", 6000)}


# Real leatherworking recipes; the prices are made up. The second number says how well each one sells.
LEATHER = {15076: ("Heavy Scorpid Vest", .2, [[8170, 6], [15408, 6], [14341, 1]]), 15083: ("Wicked Leather Gauntlets", 0, [[8170, 8], [2325, 1], [14341, 1]]),
           15092: ("Runic Leather Bracers", 0, [[8170, 6], [7971, 1], [14341, 1]]), 15063: ("Devilsaur Gauntlets", .25, [[8170, 30], [15417, 8], [14341, 1]]),
           8197: ("Nightscape Boots", 0, [[4304, 16], [8343, 2]]), 15564: ("Rugged Armor Kit", None, [[8170, 5]])}
OTHER.update({4304: ("Thick Leather", 1100), 15408: ("Heavy Scorpid Scale", 2600), 15417: ("Devilsaur Leather", 38000), 7971: ("Black Pearl", 9000), 16204: ("Illusion Dust", 9500),
              11176: ("Dream Dust", 9800), 16202: ("Lesser Eternal Essence", 21000), 14343: ("Small Brilliant Shard", 30000), 16203: ("Greater Eternal Essence", 62000),
              14344: ("Large Brilliant Shard", 78000), 11175: ("Greater Nether Essence", 19000), 11178: ("Large Radiant Shard", 26000)})


def away(store, rnd):
    """A made-up neutral auction house: usually dearer, now and then cheaper."""
    return {i: [(int(p * rnd.uniform(.85, 1.35)), q) for p, q in v[:20]] for i, v in movement.book(store.state["listings"]).items()}


def trader(record, store, cat, cfg, rnd):
    """Makes up a player who follows some of the tracker's calls, and the addon log that would result."""
    from tracker.strategies import fee
    rows = {i: {r[0]: r for r in h["h"]} for i, h in store.items.items()}
    recipe = {r["product"]: r for r in cat["recipes"]}
    ev, name = [], lambda i: cat["items"][i]["name"]
    for c in record["done"] + record["open"]:
        if c["cost"] > 600000 or rnd.random() > .45: continue
        n = 1 if c["cost"] > 100000 else rnd.choice([5, 10, 20, 30]); i, ts = c["id"], c["ts"] + rnd.randint(60, 3000)
        if c["strat"] == "craft":
            r = recipe[i]; k = max(1, round(n / r["qty"])); n = k * r["qty"]
            for x, q in r["reagents"]:
                v = cat["vendor"].get(x); p = v or (rows[x].get(c["ts"]) or [0, 0])[1]
                if not p: break
                ev.append((ts, -p * q * k, f"{'V' if v else 'B'}|{ts}|Sample|{x}|{name(x)}|{q * k}|{p * q * k}" + ("" if v else "|")))
            else: pass
        else: ev.append((ts, -c["cost"] * n, f"B|{ts}|Sample|{i}|{name(i)}|{n}|{c['cost'] * n}|{c['strat']}"))
        dep = round(cat["sells"].get(i, 0) * .2 * n)
        if "end" in c:
            end = c["end"] + rnd.randint(60, 3000); gross = (c["sell"] if c["won"] else rows[i][c["end"]][1]) * n
            ev.append((ts + 900, -dep, f"P|{ts + 900}|Sample|{i}|{name(i)}|{n}|{c['sell']}|{dep}"))
            if not c["won"]: ev.append((end - 3600, -dep, f"X|{end - 3600}|Sample|{i}|{name(i)}|{n}"))
            ev.append((end, gross - gross // 20 + dep, f"S|{end}|Sample|{i}|{name(i)}|{n}|{gross}|{dep}|{gross // 20}"))
    ev = sorted(e for e in ev if e[0] <= store.state["ts"]); gold, hold, lines = 9000000, {}, []
    start = min(e[0] for e in ev) - 3600; k = 0
    for t in range(start, store.state["ts"] + 1, 6 * 3600):
        while k < len(ev) and ev[k][0] <= t:
            f = ev[k][2].split("|"); gold += ev[k][1]; i, n = int(f[3]), int(f[5])
            if f[0] in "BV": hold[i] = hold.get(i, 0) + n
            elif f[0] == "S":
                if hold.get(i, 0) >= n: hold[i] -= n
                elif i in recipe:
                    for x, q in recipe[i]["reagents"]: hold[x] = max(0, hold.get(x, 0) - q * n // recipe[i]["qty"])
            lines.append(ev[k][2]); k += 1
        lines.append(f"N|{t}|Sample|{round(gold)}|" + ",".join(f"{i}:{n}" for i, n in hold.items() if n) + "||0")
    # The silk from the real request: 400 bought at 40s on Monday, sold 100 at a time at 73s.
    silk = "14227|Ironweb Spider Silk"; end = store.state["ts"]; now = {i: h["h"][-1][1] for i, h in store.items.items()}; mark = int(now[14227] * 1.04)
    lines += [f"B|{end - 190000}|Sample|{silk}|400|1600000|", f"P|{end - 90000}|Sample|{silk}|100|7300|50000", f"S|{end - 70000}|Sample|{silk}|100|730000|50000|36500",
              f"G|{end - 3600}|Sample|WARRIOR|60|1:1:57:Sample Helm,16:2:63:Sample Axe,7:900101:61:Sample Legplates", f"G|{end - 3600}|Samplebank|ROGUE|34|1:3:30:Sample Hood",
              f"N|{start}|Samplebank|2400000|14047:200||0", f"N|{end - 7 * 86400}|Samplebank|3100000|14047:260||0", f"N|{end - 4000}|Samplebank|3350000|14047:260|13463:60:{int(now[13463] * 1.2)}|0"]
    for k, l in enumerate(lines):                    # carry the silk through the sample player's records
        f = l.split("|")
        if f[0] != "N" or f[2] != "Sample" or int(f[1]) < end - 190000: continue
        listed, sold = int(f[1]) > end - 90000, int(f[1]) > end - 70000
        left = 200 if int(f[1]) > end - 25000 else 300 if listed else 400
        f[3] = str(int(f[3]) - 1600000 - 50000 * listed + 743500 * sold)
        f[4] = ",".join(filter(None, [f[4], f"14227:{left}"])); f[5] = f"14227:100:{mark}" if left == 200 else f"14227:100:7300" if listed and not sold else ""
        lines[k] = "|".join(f)
    # Gloves made from bought leather, then disenchanted and the dust sold.
    t = end - 260000; dust = now[11176]
    lines += [f"B|{t}|Sample|8170|Rugged Leather|48|{48 * 1700}|disenchant", f"V|{t + 60}|Sample|2325|Black Dye|6|6000", f"V|{t + 70}|Sample|14341|Rune Thread|6|30000"]
    lines += [f"D|{t + 900 + k}|Sample|15083|Wicked Leather Gauntlets|1|{m}" for k, m in enumerate(["11176:3:Dream Dust", "11176:5:Dream Dust", "16202:1:Lesser Eternal Essence", "11176:2:Dream Dust", "11176:4:Dream Dust", "11176:5:Dream Dust"])]
    lines += [f"S|{t + 90000}|Sample|11176|Dream Dust|19|{19 * dust}|0|{19 * dust // 20}"]
    # What each character holds, and some auctions that have been undercut.
    last = {f[2]: f for f in (l.split("|") for l in lines) if f[0] == "N"}; good = lambda i, n: f"{i}:{n}:{name(i)}"
    last["Samplebank"][5] += f",14047:200:{int(now[14047] * .97)}"; last["Sample"][5] += f",11176:12:{int(dust * 1.06)}"
    lines = [l for l in lines if l.split("|")[:3] not in (last["Sample"][:3], last["Samplebank"][:3])] + ["|".join(last[w]) for w in ("Sample", "Samplebank")]
    bags = {int(k): int(v) for k, v in (x.split(":") for x in last["Sample"][4].split(",") if x)}
    inbag = ",".join(good(i, n - n // 3) for i, n in bags.items() if n); inbank = ",".join(good(i, n // 3) for i, n in bags.items() if n // 3)
    ups = lambda w: ",".join(good(int(a.split(":")[0]), a.split(":")[1]) for a in last[w][5].split(",") if a)
    lines += [f"H|{last['Sample'][1]}|Sample|{inbag},5500:3:Iridescent Pearl|{inbank}|{good(16202, 1)}|{ups('Sample')}",
              f"H|{last['Samplebank'][1]}|Samplebank|{good(14227, 60)}|{good(14047, 260)},{good(8170, 140)}||{ups('Samplebank')}"]
    # Professions and recipes, as the addon reads them from the profession windows.
    lines = [l + "|alchemy:300,leatherworking:265" if l.startswith("H|") and "|Sample|" in l else l + "|enchanting:300" if l.startswith("H|") else l for l in lines]
    known = [r["product"] for r in cat["recipes"] if r["prof"] == "alchemy"]
    lines += [f"K|{end - 3600}|Sample|alchemy|{','.join(map(str, known))}", f"K|{end - 3600}|Sample|leatherworking|15083,15564,15092",
              f"R|{end - 3600}|leatherworking|15076~Drop: Firetail Scorpid. Zone: Silithus^8197~Trainer: Una. Zone: Thunder Bluff^15063~Vendor: Nergal. Zone: Un'Goro Crater. Cost: 1g 60s"]
    # Cooldowns, and goods still held from earlier buys, as the addon exports them.
    lines += [f"Q|{end - 3600}|Sample|17187~{end - 7200}~12360~Transmute: Arcanite^17559~{end + 30000}~7078~Transmute: Air to Fire^17560~{end + 30000}~7076~Transmute: Earth to Water",
              f"L|{end - 3600}|all|13510~Sample~profit~0~^13444~Sample~me~40~^3577~Sample~profit~0~5",
              f"I|{end - 3600}|all|14227~60~{int(now[14227] * .8)}~3 days~{int(now[14227] * 1.25)}~{end + 86400}^13463~40~{int(now[13463] * 1.3)}~Daily~{int(now[13463] * 1.4)}~{end - 3 * 86400}^8170~140~{int(now[8170] * .7)}~Deal~{int(now[8170] * .9)}~{end + 3 * 86400}"]
    return "\n".join(lines)


def wares(store, cat):
    """Made-up gear, to show the Gear page."""
    from tracker import gear
    names = {900101: "Sample Legplates", 900102: "Sample Warbelt", 900103: "Sample Greathelm", 900104: "Sample Cloak", 900105: "Sample Gauntlets", 900106: "Sample Ring"}
    item = lambda i, price: dict(item={"id": i}, buyout=price, quantity=1)
    raw = [dict(item={"id": v[0]}, unit_price=v[1], quantity=v[2]) for v in store.state["listings"].values()]
    raw += [item(900102, 1400000), item(900102, 1500000), item(900103, 5200000), item(900104, 950000), item(900106, 640000)]
    day = store.state["ts"] // 86400; past = {"900104": [[day - k, 600000] for k in range(1, 6)], "900106": [[day - k, 820000] for k in range(1, 6)]}
    recipe = lambda p, parts, prof: dict(product=p, qty=1, reagents=parts, name=names[p], prof=prof)
    g = {**cat, "names": {**{i: d["name"] for i, d in cat["items"].items()}, **names}, "gear": [
        recipe(900103, [[12360, 4], [12364, 2], [7078, 2]], "blacksmithing"), recipe(900102, [[8170, 30], [7080, 10], [14341, 2]], "leatherworking"), recipe(900105, [[12359, 20], [99999, 1]], "blacksmithing")]}
    return gear.build(g, raw, past, store.state["ts"])


def run(folder, days=28, seed=7):
    rnd = random.Random(seed)
    cfg = {**config(), "professions": ["alchemy", "leatherworking"]}
    fake = {str(900001 + k): n for k, n in enumerate(["Death Lotus", "Demonsage", "Marefoil", "Flask of Natural Aggression", "Flask of Natural Swiftness"])}
    cat = catalog.build({**cfg, "extra_items": []}, fake)
    cat["recipes"] = [r for r in cat["recipes"] if cat["items"][r["product"]]["name"] in KEEP]
    ids = {r["product"] for r in cat["recipes"]} | {i for r in cat["recipes"] for i, _ in r["reagents"]}
    cat["items"] = {i: d for i, d in cat["items"].items() if i in ids}
    cat["gear"] = [dict(product=i, qty=1, reagents=v[2], name=v[0], prof="leatherworking") for i, v in LEATHER.items()]
    catalog.lessons(catalog.add_professions(cat, cfg)); ids |= set(LEATHER) | {i for v in LEATHER.values() for i, _ in v[2]}
    cat["items"] = {i: d for i, d in cat["items"].items() if i in ids}
    cat.update(source="demo", missing=[], vendor={i: v for i, v in cat["vendor"].items() if i in ids})
    for i, (n, price) in OTHER.items(): cat["items"].setdefault(i, dict(name=n, cat="Enchanting" if i in disenchant.MATERIALS else "Other goods")); ids.add(i); BASE[n] = price
    ref = catalog.goods(); cat["sells"] = {i: ref[i][1] for i in ids if i in ref}
    cat["sells"].update({i: v[3] for i, v in cat["gear_facts"].items()})
    cost = lambda r: sum(cat["vendor"].get(i) or BASE.get(cat["items"][i]["name"], 3000) * 1 for i, q in r["reagents"] for _ in range(q)) / r["qty"]
    fair = {i: BASE.get(d["name"], 3000) for i, d in cat["items"].items()}
    for _ in range(3):
        for r in cat["recipes"]:
            fair[r["product"]] = sum((cat["vendor"].get(i) or fair[i]) * q for i, q in r["reagents"]) / r["qty"] * random.Random(r["product"]).uniform(.9, 1.45)
    ease = {i: rnd.choice([.04, .35, .9, 1.0, 1.0, 1.15]) for i in ids}
    ease.update({i: v[1] for i, v in LEATHER.items() if v[1] is not None}); ease.update({i: 1.0 for i in disenchant.MATERIALS if i in ids})
    expensive = lambda i: fair[i] > 100000 or i in cat["gear_facts"]
    shutil.rmtree(folder, ignore_errors=True)
    store, live, nid = Store(os.path.join(folder, "data")), {}, 1000
    now = 1765843200 + 31536000                       # 16 Dec 2026, 00:00 UTC
    truth = est = 0
    record = {}
    LEFT = lambda s: "SHORT" if s < 1800 else "MEDIUM" if s < 7200 else "LONG" if s < 43200 else "VERY_LONG"
    drift = {i: 0.0 for i in ids}
    for step in range(days * 24, -1, -1):
        ts = now - step * 3600
        t = datetime.fromtimestamp(ts, ZoneInfo("Europe/London"))
        busy = 1 + .9 * math.exp(-((t.hour - 20) ** 2) / 9) - .6 * math.exp(-((t.hour - 5) ** 2) / 12) + (.4 if t.weekday() in (2, 6) and 17 <= t.hour <= 22 else 0)
        actual = {i: 0 for i in ids}
        for i in ids:
            drift[i] = drift[i] * .985 + rnd.gauss(0, .012)
            mine = sorted((v[1], a) for a, v in live.items() if v[0] == i)
            for _, a in mine:
                if live[a][4] <= ts: del live[a]
            size = 1 if expensive(i) else 20
            stock = sum(v[2] for v in live.values() if v[0] == i)
            target = (8 if expensive(i) else 900)
            want = int(max(0, rnd.gauss(1, .35)) * (.5 if expensive(i) else 45) * busy * ease[i] + rnd.random())
            price = fair[i] * math.exp(drift[i]) * (1 + .07 * (busy - 1)) * (1 - .12 * min(1.5, stock / target - 1) if stock else 1.15)
            for p, a in sorted((v[1], a) for a, v in live.items() if v[0] == i):      # buyers, cheapest first
                if want <= 0 or p > price * 1.35: break
                take = min(want, live[a][2]); live[a][2] -= take; want -= take; actual[i] += take
                if not live[a][2]: del live[a]
            for a in [a for a, v in live.items() if v[0] == i]:                        # sellers cancel and repost
                if rnd.random() < .02:
                    v = live.pop(a); nid += 1
                    live[nid] = [i, max(1, int(min([x[1] for x in live.values() if x[0] == i] or [v[1]]) * .99), int(price * .8)), v[2], 0, ts + 172800]
            supply = (.5 if expensive(i) else 45) * (1.5 - .35 * busy) * (1.9 if stock < target * .5 else 1 if stock < target else .45)
            while supply > 0:
                if rnd.random() < supply / size:
                    nid += 1; q = 1 if expensive(i) else rnd.choice([5, 10, 20, 20, 20, 40])
                    live[nid] = [i, max(1, int(price * rnd.uniform(.97, 1.22))), q, 0, ts + rnd.choice([43200, 86400, 172800])]
                supply -= size
        if step == 0:                                   # a seller dumps a few goods, so the preview shows more strategies
            for i, cutp in ((14047, .74), (13463, .78), (8170, .75)):
                for k in range(4): nid += 1; live[nid] = [i, int(min(v[1] for v in live.values() if v[0] == i) * cutp), 20, 0, ts + 86400]
            nid += 1; live[nid] = [4338, 190, 60, 0, ts + 86400]
        raw = [dict(id=a, item={"id": v[0]}, unit_price=v[1], quantity=v[2], time_left=LEFT(v[4] - ts)) for a, v in live.items()]
        store.add(ts, movement.parse(raw, cat["items"]), cat)
        if step <= 15 * 24 and step % 3 == 0: s = summarise(store, cat, cfg, record, away(store, rnd), demo=True)
        if step < days * 24:
            truth += sum(actual.values()); est += sum(store.items[i]["h"][-1][6] or 0 for i in ids if store.items.get(i, {}).get("h"))
    store.save()
    publish(folder, s)
    write(os.path.join(folder, "data", "gear.json"), wares(store, cat))
    return s, truth, est, trader(record, store, cat, cfg, rnd)


if __name__ == "__main__":
    folder = sys.argv[1] if len(sys.argv) > 1 else "demo-site"
    s, truth, est, log = run(folder)
    with open(os.path.join(folder, "sample-log.txt"), "w") as f: f.write(log)
    print(f"Fake data made: {len(s['items'])} items. Real fake sales {truth:,}, tracker's estimate {est:,} ({est / truth:.0%}).")
