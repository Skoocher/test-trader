"""Saved history: one small file per item, plus the last snapshot."""
import json, os
from statistics import median
from . import movement
from .analysis import day_of, T, MIN, LOW, MED, QTY, SOLD, ADDED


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
            if f.endswith(".json"): self.items[int(f[:-5])] = read(os.path.join(d, f), None)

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

    def trim(self, keep_days, tz, other_days=None):
        """Older hours become one row per day: [time, cheapest, low, median, average units, sold, added]."""
        for h in self.items.values():
            cutoff = self.state["ts"] - (other_days if other_days and h.get("cat") == "Other goods" else keep_days) * 86400
            old = [r for r in h["h"] if r[T] < cutoff]
            days = {}
            for r in old: days.setdefault(day_of(r[T], tz), []).append(r)
            edge = day_of(cutoff, tz)
            for day, rows in sorted(days.items()):
                if day >= edge: continue                         # only whole days
                p = [r for r in rows if r[QTY]]
                if p: h["d"].append([rows[0][T], min(r[MIN] for r in p), round(median(r[LOW] for r in p)), round(median(r[MED] for r in p)),
                                     round(sum(r[QTY] for r in rows) / len(rows)), sum(r[SOLD] or 0 for r in rows), sum(r[ADDED] or 0 for r in rows)])
            h["h"] = [r for r in h["h"] if day_of(r[T], tz) >= edge]

    def save(self):
        for i, h in self.items.items(): write(os.path.join(self.folder, "items", f"{i}.json"), h)
        write(os.path.join(self.folder, "state.json"), self.state)
