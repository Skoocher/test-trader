"""Saved history. items/<id>.json holds an item's older rows and is rewritten about once a day. recent/<n>.json holds the latest
hours for many items together, so an hourly save only uploads a little. Nothing read from the auction house is kept for more than
30 days: that is a condition of Blizzard's API terms, so it isn't a setting."""
import json, os
from . import movement
from .analysis import T


SHELVES = 40
DAY = 86400
KEEP = 28 * DAY                            # what is used. A saved file is rewritten before anything in it is 30 days old.


def read(path, default):
    if not os.path.exists(path): return default
    with open(path, encoding="utf-8") as f: return json.load(f)     # a damaged file must stop the run, not reset history


def write(path, obj):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path + ".tmp", "w", encoding="utf-8") as f: json.dump(obj, f, separators=(",", ":"), ensure_ascii=False)
    os.replace(path + ".tmp", path)


def ladder(now, before, depth=12):
    """The cheapest price levels: [price, units now, units an hour ago (null if unknown)]."""
    a, b = {}, {}
    for p, q in now: a[p] = a.get(p, 0) + q
    for p, q in before or []: b[p] = b.get(p, 0) + q
    return [[p, a.get(p, 0), b.get(p, 0) if before is not None else None] for p in sorted({*a, *b})[:depth]]


class Store:
    def __init__(self, folder):
        self.folder = folder
        self.state = read(os.path.join(folder, "state.json"), {"ts": 0, "listings": {}, "known": []})
        self.items = {}
        d = os.path.join(folder, "items")
        for f in os.listdir(d) if os.path.isdir(d) else []:
            if f.endswith(".json"):
                h = read(os.path.join(d, f), None); self.items[int(f[:-5])] = h
                h["saved"] = h["h"][-1][T] if h["h"] else 0                         # how far this file goes
                h["first"] = min([r[T] for r in h["h"][:1] + h["d"][:1]], default=0)  # and how far back
        for n in range(SHELVES):
            for i, r in read(os.path.join(folder, "recent", f"{n}.json"), {}).items():
                h = self.items.get(int(i))
                if not h: continue
                h["h"] += [x for x in r["h"] if x[T] > h["saved"]]; h["ladder"] = r["ladder"]

    def add(self, ts, cur, cat):
        """Records one snapshot. Returns False if it is not newer than the last one."""
        prev, last = self.state["listings"], self.state["ts"]
        if ts <= last: return False
        known = set(self.state.get("known", []))
        moves = movement.compare(prev, cur, ts - last) if last else None
        # If most listings vanish at once, that's Blizzard's data, not shoppers.
        if moves is not None and len(prev) > 200 and len(cur) < len(prev) * .3:
            print("Listings dropped suspiciously; not counting sales this hour."); moves = None
        books, before = movement.book(cur), movement.book(prev)
        for i, meta in cat["items"].items():
            h = self.items.setdefault(i, {"id": i, "h": [], "d": []})
            h.update(name=meta["name"], cat=meta["cat"])
            m = (moves or {}).get(i) or dict(sold=0, added=0, cancelled=0, expired=0)
            if moves is None or i not in known: m = dict.fromkeys(m)
            s = movement.stats(books[i]) if i in books else [None, None, None, 0, 0]
            h["ladder"] = ladder(books.get(i, []), before.get(i, []) if moves is not None else None)
            if s[3] or h["h"]: h["h"].append([ts, *s, m["sold"], m["added"], m["cancelled"], m["expired"]])
        self.state = {"ts": ts, "listings": cur, "known": sorted(cat["items"])}
        return True

    def trim(self):
        """Drops everything past the limit. Daily rows only fill the days before the hourly ones begin."""
        edge = self.state["ts"] - KEEP
        for h in self.items.values():
            h["h"] = [r for r in h["h"] if r[T] >= edge]
            for a, b in zip(h["h"], h["h"][1:]):                         # older versions also judged gaps that were too long
                if b[T] - a[T] > movement.MAX_GAP: b[6:10] = [None] * 4
            start = h["h"][0][T] if h["h"] else self.state["ts"]
            h["d"] = [r for r in h["d"] if edge <= r[T] and r[T] + DAY <= start]

    def save(self):
        shelves = [{} for _ in range(SHELVES)]
        for i, h in self.items.items():
            file = os.path.join(self.folder, "items", f"{i}.json")
            if not h["h"] and not h["d"]:                                           # never for sale, or not for a month
                if os.path.exists(file): os.remove(file)
                continue
            new = [r for r in h["h"] if r[T] > h["saved"]] if "saved" in h else None
            stale = h.get("first") and h["first"] < self.state["ts"] - 29 * DAY
            if new is None or stale or len(new) >= 20 + i % 8:                      # spread out, so they don't all roll over at once
                write(file, {k: v for k, v in h.items() if k not in ("saved", "first", "ladder")})
                h["saved"], new = h["h"][-1][T] if h["h"] else 0, []
            shelves[i % SHELVES][i] = dict(h=new, ladder=h.get("ladder", []))
        for n, s in enumerate(shelves): write(os.path.join(self.folder, "recent", f"{n}.json"), s)
        write(os.path.join(self.folder, "state.json"), self.state)
