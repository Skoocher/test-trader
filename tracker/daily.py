"""Once a day: the last weeks' daily prices for every item in one request, and about how many of each sell in a day, both from
Umbral Market's open API. They fill in for items this tracker can't judge by itself yet; its own records always win."""
import urllib.parse
from .blizzard import ApiError, request
from .catalog import UMBRAL
from .store import KEEP

DAY = 86400


def rows_of(answer, region, house):
    """{item id: [[time, cheapest, low, median, units, None, None], ...]}, oldest first. Raises ValueError if it can't be trusted."""
    if answer.get("region") != region or answer.get("house") != house: raise ValueError("the answer is for a different auction house")
    if answer.get("res", "1d") != "1d": raise ValueError("the answer isn't daily")
    days, f = answer["days"], answer["fields"]
    low, med, qty = f.index("minp"), f.index("med"), f.index("qty")
    if any(b - a != DAY for a, b in zip(days, days[1:])): raise ValueError("the days aren't in order")
    out = {}
    for i, rows in answer["items"].items():
        if len(rows) != len(days): raise ValueError("the days don't match the prices")
        good = [[int(t), int(r[low]), int(r[low]), int(r[med] or r[low]), int(r[qty] or 0), None, None] for t, r in zip(days, rows) if r and r[low]]
        if good: out[int(i)] = good
    return out


def rates_of(answer):
    f = answer["fields"]; i, n = f.index("id"), f.index("sold_per_day")
    return {str(r[i]): round(float(r[n]), 2) for r in reversed(answer["rows"]) if r[n] is not None}


def run(store, cat, cfg, seen, fetch=None):
    """seen = {day, rates}, remembered between runs. Never raises: this only ever adds something extra."""
    now = store.state["ts"]
    if seen.get("day") == now // DAY: return
    fetch = fetch or (lambda path, **q: request(f"{UMBRAL}/{path}?{urllib.parse.urlencode(q)}", tries=2, timeout=60)[0])
    if seen.get("at", now) < now - 14 * DAY: seen.pop("rates", None)                # too old to be any use
    try:
        history = rows_of(fetch("history", region=cfg["region"], house=cfg["house_id"]), cfg["region"], cfg["house_id"])
        rates = rates_of(fetch("items", region=cfg["region"], set=cfg["umbral_set"], faction=cfg["umbral_faction"]))
    except (ApiError, ValueError, KeyError, IndexError, TypeError, AttributeError) as e:
        print(f"Skipped the daily prices from Umbral Market this time: {type(e).__name__}: {e}"); return
    added = 0
    for i in cat["items"]:
        h = store.items.get(i)
        if not h or i not in history: continue
        start = h["h"][0][0] if h["h"] else now
        rows = [r for r in history[i] if r[0] >= now - KEEP and r[0] + DAY <= start]
        if rows and rows != h["d"]: h["d"] = rows; h.pop("saved", None); added += 1       # its file must be rewritten
    seen.update(day=now // DAY, at=now, rates={i: v for i, v in rates.items() if int(i) in cat["items"]})
    print(f"Daily prices from Umbral Market: {added:,} items filled in, {len(seen['rates']):,} sales estimates.")
