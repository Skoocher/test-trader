"""Prices for every buy-now item that isn't a trade good, and what crafted gear costs to make right now."""
import json, os
from collections import defaultdict
from statistics import median
from . import analysis, catalog

KEEP_DAYS = 14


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


def remember(history, found, day):
    """Cheapest price per day for the last two weeks, so an unusually dear day is easy to spot."""
    for i, (low, _, _) in found.items():
        h = history.setdefault(str(i), [])
        if h and h[-1][0] == day: h[-1][1] = min(h[-1][1], low)
        else: h.append([day, low])
    for i in list(history):
        history[i] = [x for x in history[i] if x[0] > day - KEEP_DAYS]
        if not history[i]: del history[i]
    return history


def build(cat, raw, history, ts):
    found, books = scan(raw), all_books(raw)
    remember(history, found, ts // 86400)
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
        past = [p for d, p in history.get(str(i), []) if d < ts // 86400]
        items.append([i, cat["names"][i], low, n, versions, round(median(past)) if len(past) >= 3 else None])
    return dict(updated=ts, items=items, crafts=crafts, ready=bool(cat["gear"]))
