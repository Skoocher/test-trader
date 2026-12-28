"""Prices for every buy-now item that isn't a trade good, and what crafted gear costs to make right now."""
import json, os
from collections import defaultdict
from statistics import median
from . import analysis, catalog

KEEP_DAYS = 30                       # 212: a month, for BoE price history and the cheapest weekday


def scan(raw):
    """Gear listings: id -> [cheapest, how many, how many versions]. Versions are random endings and upgrades."""
    out, kinds = {}, defaultdict(set)
    for a in raw:
        if a.get("unit_price") or not a.get("buyout"): continue
        item = a["item"]; i, each = item["id"], round(a["buyout"] / (a.get("quantity") or 1))
        kinds[i].add(json.dumps([item.get("bonus_lists"), item.get("modifiers")]))
        low, n = out.get(i, (each, 0))
        out[i] = (min(low, each), n + 1)
    return {i: [low, n, len(kinds[i])] for i, (low, n) in out.items()}


def all_books(raw):
    """Order books for every item on the auction house, trade goods and the rest."""
    b = defaultdict(list)
    for a in raw:
        qty = a.get("quantity") or 1
        price = a.get("unit_price") or (a.get("buyout") and round(a["buyout"] / qty))
        if price: b[a["item"]["id"]].append((price, qty))
    return {k: sorted(v) for k, v in b.items()}


def remember(history, found, day, raw=None):
    """Cheapest price per day for the last month: [day, cheapest, most listed, sold]. 212: sold counts listings of 4g or more
    that went before they ran out (an auction gone while it still had more than 2 hours left)."""
    for i, (low, n, _) in found.items():
        h = history.setdefault(str(i), [])
        if h and h[-1][0] == day:
            h[-1][1] = min(h[-1][1], low)
            while len(h[-1]) < 4: h[-1].append(0)
            h[-1][2] = max(h[-1][2], n)
        else: h.append([day, low, n, 0])
    if raw is not None:                                                   # which dear listings went early since last hour
        seen = history.get("_ids", {})
        now = {}
        for a in raw:
            if a.get("unit_price") or not a.get("buyout") or a["buyout"] < 40000 or "id" not in a: continue
            now[str(a["id"])] = [a["item"]["id"], a.get("time_left", "")]
        for aid, (i, left) in seen.items():
            if aid not in now and left not in ("SHORT",):
                h = history.setdefault(str(i), [])
                if h and h[-1][0] == day:
                    while len(h[-1]) < 4: h[-1].append(0)
                    h[-1][3] += 1
        history["_ids"] = now
    for i in list(history):
        if i == "_ids": continue
        history[i] = [x for x in history[i] if x[0] > day - KEEP_DAYS]
        if not history[i]: del history[i]
    return history


def boe(history, facts, day, least=50000):
    """212: BoE pieces usually worth `least` or more (5g): {id: dict(low, n, usual, lo, hi, cheap, held, weeks, sold7, days)}.
    For price history and when they're cheaper, never for trading. cheap: the weekday (Monday 0) that's usually cheapest, only
    when it was below the week's middle in at least 3 of the weeks seen (3 at least); else -1."""
    from datetime import date
    out = {}
    for k, h in history.items():
        if k == "_ids" or not h: continue
        i = int(k)
        f = facts.get(k) or facts.get(i)
        if not f or f[4] == 1 or f[2] not in (2, 4): continue                    # gear that binds when equipped
        lows = [x[1] for x in h]
        usual = median(lows)
        if usual < least: continue
        last = h[-1]
        weeks = {}
        for x in h:
            d = date.fromordinal(date(1970, 1, 1).toordinal() + x[0])
            weeks.setdefault(d.isocalendar()[:2], {})[d.weekday()] = x[1]
        full = [w for w in weeks.values() if len(w) >= 5]
        cheap, held = -1, 0
        if len(full) >= 3:
            ratio = {}
            for wd in range(7):
                r = [w[wd] / median(w.values()) for w in full if wd in w]
                if len(r) >= 3: ratio[wd] = sum(r) / len(r)
            if ratio:
                best = min(ratio, key=ratio.get)
                held = sum(1 for w in full if best in w and w[best] < median(w.values()))
                if held >= 3 and ratio[best] <= .97: cheap = best
        sold7 = sum((x[3] if len(x) > 3 else 0) for x in h if x[0] > day - 7)
        out[i] = dict(low=last[1] if last[0] == day else None, n=last[2] if last[0] == day and len(last) > 2 else 0, usual=round(usual), lo=min(lows), hi=max(lows),
                      cheap=cheap, held=held, weeks=len(full), sold7=sold7, days=len(h), line=",".join(str(x[1]) for x in h[-30:]))
    return out


def build(cat, raw, history, ts, found=None):
    found, books = found or scan(raw), all_books(raw)
    with open(os.path.join(catalog.HERE, "vendor_goods.json"), encoding="utf-8") as f:
        sold = {int(i): v for i, v in json.load(f).items()}
    vendor = {**{i: p for i, (_, p) in sold.items()}, **cat["vendor"]}
    ref = catalog.goods()
    name = lambda i: cat["names"].get(i) or (sold.get(i) or ref.get(i) or [f"Item {i}"])[0]
    by_product = defaultdict(list)
    have = {r.get("prof") for r in cat["recipes"]}
    for r in cat["recipes"] + [{**r, "transmute": "transmute" in r["name"].lower()} for r in cat["gear"] if r["prof"] not in have]:
        by_product[r["product"]].append(r)
    crafts = []
    for r in cat["gear"]:
        parts = []
        for i, q in r["reagents"]:
            c = analysis.cost_of(i, q, books, vendor, by_product, (r["product"],))
            parts.append([i, name(i), q, round(c[0]) if c else None, c[1] if c else None])
        cost = sum(p[3] for p in parts) if all(p[3] is not None for p in parts) else None
        crafts.append([r["product"], cat["names"].get(r["product"]) or r["name"], r["prof"], cost, r["qty"], parts])
    items = []
    for i, (low, n, versions) in found.items():
        if i not in cat["names"]: continue
        past = [x[1] for x in history.get(str(i), []) if x[0] < ts // 86400]
        items.append([i, cat["names"][i], low, n, versions, round(median(past)) if len(past) >= 3 else None])
    return dict(updated=ts, items=items, crafts=crafts, ready=bool(cat["gear"]))
