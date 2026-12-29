"""One-off: compare the Horde, Alliance and Blackwater (neutral) auction houses from the same hour, for trading through
Blackwater with an Alliance friend. Prices only; nothing is kept or changed. Writes compare.json and a Markdown summary."""
import json, os, sys
from statistics import median
sys.path.insert(0, os.path.join(os.path.dirname(__file__), ".."))
from tracker.blizzard import Blizzard, ApiError

cfg = json.load(open(os.path.join(os.path.dirname(__file__), "..", "config.json")))
api = Blizzard(os.environ["BNET_CLIENT_ID"], os.environ["BNET_CLIENT_SECRET"], cfg["region"])
ruleset, mine = cfg["ruleset_id"], cfg["house_id"]
out = {"houses": {}}

# 1. Which houses there are
for path in (f"/data/wow/ruleset/{ruleset}/auctions/index", "/data/wow/auctions/index"):
    try:
        data, _ = api.get(path, allow_404=True)
        if data: out["index"] = data; break
    except ApiError as e: out.setdefault("index_errors", []).append(f"{path}: {e}")
names = {}
for h in (out.get("index") or {}).get("auctions") or (out.get("index") or {}).get("houses") or []:
    hid = h.get("id") or (h.get("key") or {}).get("id")
    nm = h.get("name")
    if isinstance(nm, dict): nm = nm.get("en_GB") or nm.get("en_US")
    if hid: names[int(hid)] = nm or str(hid)
if not names:                                            # no index: try the ids around ours
    for hid in range(mine - 15, mine + 16):
        try:
            data, _ = api.get(f"/data/wow/ruleset/{ruleset}/auctions/{hid}/commodities", allow_404=True)
            if data and data.get("auctions"): names[hid] = f"house {hid} ({len(data['auctions'])} commodity listings)"
        except ApiError: pass
out["houses"] = names
print("Houses:", json.dumps(names, indent=1))

def pick(word):
    mine_name = (names.get(mine) or "").lower()
    pre = mine_name.split("horde")[0].strip() if "horde" in mine_name else ""
    for hid, nm in names.items():
        n = (nm or "").lower()
        if word in n and (not pre or n.startswith(pre)): return hid
    for hid, nm in names.items():
        if word in (nm or "").lower(): return hid
alliance, neutral = pick("alliance"), pick("blackwater")
print("Mine", mine, names.get(mine), "| Alliance", alliance, names.get(alliance), "| Blackwater", neutral, names.get(neutral))

def book(hid):
    """{item: [(price each, units)]} from one house, commodities and items alike."""
    ts, raw = api.snapshot(ruleset, hid)
    b = {}
    for a in raw:
        q = a.get("quantity") or 1
        each = a.get("unit_price") or (a.get("buyout") or 0) / q
        if each: b.setdefault(a["item"]["id"], []).append((each, q))
    for v in b.values(): v.sort()
    return ts, b

def cost(levels, n):
    """What the cheapest n cost each on average (None if fewer than n are listed)."""
    got, spent = 0, 0
    for p, q in levels:
        k = min(q, n - got); got += k; spent += k * p
        if got >= n: return spent / n
    return None

def value(levels):
    """What it can sell for: the price a tenth of the stock is at or under (the collector's main price), else the cheapest."""
    total = sum(q for _, q in levels)
    run = 0
    for p, q in levels:
        run += q
        if run >= total * .1: return p

books = {}
for key, hid in (("horde", mine), ("alliance", alliance), ("blackwater", neutral)):
    if hid is None: print("No", key, "house found"); continue
    try: books[key] = book(hid); print(key, "listings for", len(books[key][1]), "items at", books[key][0])
    except ApiError as e: print(key, "couldn't be read:", e)

names_file = os.environ.get("NAMES", "")
item_names = json.load(open(names_file)) if names_file and os.path.exists(names_file) else {}
def nm(i):
    v = item_names.get(str(i))
    return (v[0] if isinstance(v, list) else v) or f"Item {i}"

rows = []
if "horde" in books and "alliance" in books:
    H, A = books["horde"][1], books["alliance"][1]
    for direction, frm, to in (("Horde → Alliance", H, A), ("Alliance → Horde", A, H)):
        for i in set(frm) & set(to):
            stock_to = sum(q for _, q in to[i])
            if len(to[i]) < 3 or stock_to < 3: continue                     # one or two hopeful listings aren't a price
            n = max(1, min(20, stock_to // 10 or 1))                       # no more than a tenth of what's listed there
            c = cost(frm[i], n)
            v = min(value(to[i]), cost(to[i], 3) or value(to[i]))           # what you'd have to beat there: the cheapest few
            if not c or not v or c < 500: continue                           # nothing under 5s each
            p = (0.95 * v + c) / 1.85                                         # the Blackwater price that splits the profit evenly
            each = 0.85 * p - c
            if each <= 0 or v < c * 1.24: continue
            bw = books.get("blackwater", (0, {}))[1].get(i)
            rows.append(dict(direction=direction, id=i, name=nm(i), neutral=bw[0][0] if bw else None, n=n, cost=round(c), sells=round(v), gap=round((v / c - 1) * 100),
                             blackwater_price=round(p), each_share=round(each), profit_both=round(2 * each * n),
                             listed_there=stock_to, listings_there=len(to[i])))
rows.sort(key=lambda r: -r["profit_both"])
for r in rows[:60]:
    if r["name"].startswith("Item "):
        try: r["name"] = api.item_name(r["id"]) or r["name"]
        except ApiError: pass
out["rows"] = rows
json.dump(out, open("compare.json", "w"), indent=1)

def g(c): c = int(c); return f"{c // 10000}g {c // 100 % 100}s" if c >= 10000 else f"{c // 100}s {c % 100}c"
lines = [f"## Horde vs Alliance, split through Blackwater ({len(rows)} items where the gap beats the costs)", "",
         "| Direction | Item | Buy each | Sells for | Gap | List on Blackwater at | Each of you per unit | For n | Profit for both | Listed there | Cheapest on Blackwater |", "|---|---|---|---|---|---|---|---|---|---|---|"]
for r in rows[:60]:
    lines.append(f"| {r['direction']} | {r['name']} | {g(r['cost'])} | {g(r['sells'])} | {r['gap']}% | {g(r['blackwater_price'])} | {g(r['each_share'])} | {r['n']} | {g(r['profit_both'])} | {r['listed_there']} ({r['listings_there']} listings) | {g(r['neutral']) if r['neutral'] else '-'} |")
open(os.environ.get("GITHUB_STEP_SUMMARY", "summary.md"), "a").write("\n".join(lines) + "\n")
print("\n".join(lines))
