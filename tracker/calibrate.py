"""Honest chances.

The chance of selling in time comes from how often it happened before, from a price like today's. Checked against what really
happened next, those chances turned out far too low (a 45% chance to sell within a day really sold 81% of the time). So each day this
goes back 8, 11 and 14 days, works out the chance it would have given then for a sample of busy goods, sees what really sold in the
days after, and makes a table from one to the other, separately for a day, 3 days and a week. The table never goes down as the
chance goes up. Suggestions followed since (every one, not just the standard ones) are added in once there are enough of them."""
import math, random
from .analysis import DAY, MIN, QTY, SOLD, T

BINS, ENOUGH, TOP = 20, 15, .97
PERIODS = (1, 3, 7)


def sold_in_time(rows, t0, sell, days, units, share):
    """1 if enough sold at this price or more within the time, counting a share of each sale as yours, as the chance does."""
    got = 0
    for r in rows:
        if r[T] <= t0: continue
        if r[T] > t0 + days * DAY: break
        if r[QTY] and r[MIN] >= sell: got += (r[SOLD] or 0) * share
        if got >= units: return 1
    return 0


def backtest(full, now, sample=300, backs=(8, 11, 14)):
    """{days: [[cases, sold], ...]} by twentieths of the chance the model gave at the time."""
    from . import timed
    bins = {d: [[0, 0] for _ in range(BINS)] for d in PERIODS}
    ids = sorted(i for i, rows in full.items() if rows and len(rows) >= 24 * 12)
    random.Random(int(now // DAY)).shuffle(ids)                     # the same sample all day
    for i in ids[:sample]:
        rows = full[i]
        for back in backs:
            t0 = now - back * DAY
            before = [r for r in rows if r[T] <= t0]
            p = timed.Past(before, t0)
            if not p.ok or p.day < 10: continue
            cur = [r for r in before[-3:] if r[QTY]]
            prices = cur and p.spread([.5, .6, .7, .8, .85])
            if not prices: continue
            for days in PERIODS:
                if back < days: continue
                for top in sorted(set(prices)):
                    f = timed.chance(p, cur[-1][MIN], top - 1, days, raw=True)
                    if not f: continue
                    b = bins[days][min(BINS - 1, int(f[0] * BINS))]
                    b[0] += 1; b[1] += sold_in_time(rows, t0, top - 1, days, f[3], timed.SHARE)
    return bins


def followed(record):
    """The same, from suggestions really made since: their model chance, and whether they sold in time."""
    bins = {d: [[0, 0] for _ in range(BINS)] for d in PERIODS}
    for c in (record.get("checked") or {}).get("done", []):
        if c.get("model") is None or c["days"] not in bins: continue
        b = bins[c["days"]][min(BINS - 1, int(c["model"] / 100 * BINS))]
        b[0] += 1; b[1] += 1 if c["sold"] else 0
    return bins


def table(*sources):
    """{days: [[model chance, real chance], ...]}: bins with enough cases, made never to go down (pooling neighbours that would)."""
    out = {}
    for days in PERIODS:
        points = []
        for k in range(BINS):
            n = sum(s[days][k][0] for s in sources); won = sum(s[days][k][1] for s in sources)
            if n >= ENOUGH: points.append([(k + .5) / BINS, lower(won, n), n])
        pooled = []
        for x, y, n in points:                                            # pool adjacent violators
            pooled.append([x * n, y * n, n])
            while len(pooled) > 1 and pooled[-2][1] / pooled[-2][2] > pooled[-1][1] / pooled[-1][2]:
                a, b = pooled.pop(), pooled.pop(); pooled.append([a[0] + b[0], a[1] + b[1], a[2] + b[2]])
        if len(pooled) >= 2: out[days] = [[round(x / n, 3), round(min(TOP, y / n), 3)] for x, y, n in pooled]
    return out


def lower(won, n, z=1.0):
    """A little under the rate seen (the Wilson lower bound), so the best-looking picks don't promise more than they keep."""
    p = won / n
    return (p + z * z / (2 * n) - z * math.sqrt(p * (1 - p) / n + z * z / (4 * n * n))) / (1 + z * z / n)


def apply(tab, days, odds):
    """The real chance for a chance the model gave. Without a table, the model's own."""
    pts = (tab or {}).get(days) or (tab or {}).get(str(days))
    if not pts: return odds
    if odds <= pts[0][0]: return max(odds, pts[0][1] * odds / pts[0][0]) if pts[0][0] > 0 else pts[0][1]
    for (x0, y0), (x1, y1) in zip(pts, pts[1:]):
        if odds <= x1: return y0 + (y1 - y0) * (odds - x0) / (x1 - x0)
    return pts[-1][1]


def refresh(record, full, now):
    """Today's table, worked out once a day and kept in the record."""
    cal = record.get("calibration") or {}
    if cal.get("day") != int(now // DAY) or not cal.get("table"):
        bins = backtest(full, now)
        cal = dict(day=int(now // DAY), table=table(bins, followed(record)), cases={d: sum(b[0] for b in bins[d]) for d in PERIODS})
        record["calibration"] = cal
    return cal["table"]
