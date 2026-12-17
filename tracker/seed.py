"""Starter history. Fills in the weeks before this tracker began, once per item, from auctionhouse.tk.gg's open API,
which reads the same Blizzard snapshots. It asks slowly, one item at a time, and stops when every item has been done."""
import time
from datetime import datetime, timezone
from statistics import median
from .blizzard import ApiError, request
from .store import KEEP

SITE = "https://auctionhouse.tk.gg"
PER_RUN, PAUSE, LONGEST = 250, 1.5, 600                 # items, seconds between them, seconds in all


class Unusable(ValueError):
    """The site answered with something this can't safely read."""


def whole(v): return None if v is None else int(round(v))


def day_start(v):
    if isinstance(v, str): return int(datetime.fromisoformat(v[:10]).replace(tzinfo=timezone.utc).timestamp())
    return int(v) * 86400 if v < 10 ** 6 else int(v) // (1000 if v > 10 ** 11 else 1)


def convert(answer, region, house):
    """Their answer as (hourly rows, daily rows) in this tracker's layout."""
    try:
        where, s = answer.get("house") or {}, answer["series"]
        if isinstance(where, dict) and (where.get("house", house) != house or where.get("region", region) != region):
            raise Unusable("the answer is for a different auction house")
        hourly = []
        for k, t in enumerate(s["t"]):
            at = lambda name: (s.get(name) or [None] * (k + 1))[k]
            ask, qty = whole(at("ask")), whole(at("listed")) or 0
            if qty and not ask: continue
            hourly.append([int(t) // 1000, ask if qty else None, ask if qty else None, (whole(at("median")) or ask) if qty else None, qty, whole(at("listings")) or 0,
                           whole(at("sold")), whole(at("added")), whole(at("cancelled")), whole(at("expired"))])
        daily, d = [], answer.get("daily") or {}
        for row in d.get("rows") or []:
            row = row if isinstance(row, dict) else dict(zip(d["f"], row))
            if row.get("low") and row.get("close"):
                daily.append([day_start(row["d"]), whole(row["low"]), whole(row["close"]), whole(row["close"]), whole(row.get("listed")) or 0, whole(row.get("vol")) or 0, 0])
        return sorted(hourly), sorted(daily)
    except Unusable: raise
    except (KeyError, IndexError, TypeError, ValueError, AttributeError) as e:
        raise Unusable(f"unexpected layout ({type(e).__name__}: {e})")


def merge(h, hourly, daily, keep_from):
    """Adds only what is older than this tracker's own records, which always win."""
    start = h["h"][0][0] if h["h"] else 10 ** 12
    old = [r for r in hourly if keep_from <= r[0] < start - 1800]
    h["h"] = old + h["h"]; h.pop("saved", None)             # older rows were added, so its file must be rewritten
    edge = min([r[0] for r in h["h"]] + [r[0] for r in h["d"]] + [start])
    h["d"] = [r for r in daily if keep_from <= r[0] and r[0] + 86400 <= edge] + h["d"]
    return len(old)


def run(store, cat, cfg, progress, fetch=None, sleep=time.sleep):
    """Seeds the next batch. progress = {done: [ids], off: reason or None}. Never raises: starter history is a bonus."""
    progress.setdefault("done", []); progress.setdefault("off", None)
    if not cfg["starter_history"] or progress["off"]: return progress
    fetch = fetch or (lambda i: request(f"{SITE}/api/m/{cfg['region']}-2-{cfg['house_id']}/item/{i}?hours=720", tries=2, timeout=40)[0])
    first = set(cfg["always_follow"])
    rank = lambda i: (cat["items"][i]["name"] not in first, cat["items"][i]["cat"] == "Other goods", -(store.items[i]["h"][-1][5] if store.items[i]["h"] else 0))
    queue = sorted((i for i in cat["items"] if i in store.items), key=rank)
    progress["total"] = len(queue)
    done = set(progress["done"]); todo = [i for i in queue if i not in done][:PER_RUN]
    got, ratios, began = {}, [], time.time()
    for k, i in enumerate(todo):
        if time.time() - began > LONGEST: break
        if k: sleep(PAUSE)
        try: hourly, daily = convert(fetch(i), cfg["region"], cfg["house_id"])
        except ApiError as e:
            if e.status == 404: got[i] = ([], []); continue
            print(f"Starter history paused until next time: {e}"); break
        except Unusable as e:
            progress["off"] = str(e); print(f"Starter history switched off: {e}"); break
        got[i] = (hourly, daily)
        own = store.items[i]["h"]
        if own and own[0][1]:
            near = [r for r in hourly if r[1] and abs(r[0] - own[0][0]) <= 3 * 3600]
            if near: ratios.append(near[-1][1] / own[0][1])
    # If their prices don't match ours for the same hours, something is wrong with the units or the house.
    if len(ratios) >= 8 and not .5 <= median(ratios) <= 2:
        progress["off"] = "its prices don't match Blizzard's for the same hours"; print(f"Starter history switched off: {progress['off']}")
        return progress
    if progress["off"]: return progress
    rows = 0
    for i, (hourly, daily) in got.items():
        rows += merge(store.items[i], hourly, daily, store.state["ts"] - KEEP)
    progress["done"] = sorted(done | set(got))
    if todo: print(f"Starter history: {len(progress['done'])} of {len(queue)} items, {rows:,} hours added.")
    return progress
