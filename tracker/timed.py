"""Trades for a set time: buy now, and sell within a day, three days or a week.

For each item it looks back at every hour when the price was about as low as it is now, and counts how often enough of it then sold
at the asking price in time. Every suggestion is also followed afterwards, so each period shows how its calls really turned out."""
from statistics import median
from .analysis import DAY, HOUR, MED, MIN, N, QTY, SOLD, T
from .store import KEEP
from .strategies import net, sells_enough, up_to

PERIODS = (1, 3, 7)
SHARE = .25            # of everything sold at your price or above, what one seller can hope for
NEAR = 1.05            # "about as low as now"
CASES, DAYS = 24, 3    # past hours, and different days, needed before a guess is worth anything
LIKELY = .70           # after marking down: two imaginary coin flips are added to what was seen, so thin evidence can't look certain
CAL = {}               # the day's table from what the model said to what really happened (calibrate.py); empty: the model's own chance


class Odds(float):
    """A chance after correcting it to what really happened, which still knows the model's own (for checking later)."""
    def __new__(cls, real, model): o = float.__new__(cls, real); o.model = model; return o


class Past:
    """One item's history as an even row of hours: cheapest price, price things sold at, and units sold."""
    def __init__(self, rows, now):
        rows = [r for r in rows if now - KEEP <= r[T] <= now]
        self.ok = len(rows) >= 240 and rows[-1][T] - rows[0][T] >= 10 * DAY
        if not self.ok: return
        start = rows[0][T]; n = round((now - start) / HOUR) + 1
        self.price, sold = [None] * n, [0] * n
        for r in rows:
            k = round((r[T] - start) / HOUR)
            if k < n and r[QTY]: self.price[k] = r[MIN]
            if k < n: sold[k] = r[SOLD] or 0
        gap = 0
        for k in range(1, n):                                        # a missed hour or two keeps the last price
            if self.price[k] is not None: gap = 0
            elif gap < 2: gap += 1; self.price[k] = self.price[k - 1]
        before = [None] + self.price[:-1]
        self.at = [min([p for p in (a, b) if p is not None], default=None) for a, b in zip(before, self.price)]
        self.sold, self.start, self.n = sold, start, n
        self.day = sum(sold[-24 * 7:]) / min(n, 24 * 7) * 24

    def spread(self, parts, hours=24 * 14):
        """The prices below which these parts of everything sold changed hands."""
        pairs = sorted((p, s) for p, s in zip(self.at[-hours:], self.sold[-hours:]) if p and s)
        total = sum(s for _, s in pairs)
        if len(pairs) < 24 or not total: return None
        out, seen, k = [], 0, 0
        for part in parts:
            while seen < part * total - 1e-9: seen += pairs[k][1]; k += 1
            out.append(pairs[max(0, k - 1)][0])
        return out

    def above(self, price):
        """Running total of units sold at this price or more."""
        c = [0]
        for p, s in zip(self.at, self.sold): c.append(c[-1] + (s if p and p >= price else 0))
        return c


def band(past):
    """The bottom and top of where it sells in good numbers, and how many sell in a day there: [low, high, a day, a day at the high]."""
    ends = past.ok and past.spread([.15, .85])
    if not ends or past.day < 5: return None
    n = min(past.n, 24 * 14); rate = lambda p: sum(s for a, s in zip(past.at[-n:], past.sold[-n:]) if a and a >= p) / n * 24
    return [ends[0], ends[1], round(rate(ends[0]), 1), round(rate(ends[1]), 1)]


def chance(past, price, sell, days, units=None, floor=0, raw=False):
    """(odds, hits, cases, units): how often, from a price like this, enough sold at `sell` in time. None if that has hardly happened. floor: ignore
    hours when the price was below this. The odds are corrected to what really happened (CAL), unless raw."""
    hours, c = days * 24, past.above(sell)
    starts = [k for k in range(past.n - hours) if past.price[k] and floor <= past.price[k] <= price * NEAR]
    seen = len({(past.start // HOUR + k) // 24 for k in starts})
    if len(starts) < CASES or seen < DAYS: return None
    got = [c[k + hours + 1] - c[k + 1] for k in starts]
    if units is None: units = max(1, int(median(c[k + hours + 1] - c[k + 1] for k in range(past.n - hours)) * .1))
    hits = sum(g * SHARE >= units for g in got)
    weight = seen / days                                             # overlapping weeks aren't separate evidence
    model = (hits / len(got) * weight + 1) / (weight + 2)
    if raw or not CAL: return model, hits, len(got), units
    from .calibrate import apply
    return Odds(apply(CAL, days, model), model), hits, len(got), units


def find(cat, info, books, pasts, now, cfg):
    """Buy now, sell within a day, 3 days or a week. Each comes with std: whether the standard settings (70%, the least profit) would
    suggest it. Looser ones are kept too, down to the export floors, so your own thresholds in the addon and dashboard can show them."""
    from . import listing
    out = []
    floor, least = cfg.get("export_chance_percent", 70) / 100, min(cfg["min_timed_profit_copper"], cfg.get("export_profit_copper", cfg["min_timed_profit_copper"]))
    for i, past in pasts.items():
        d, levels = info[i], books.get(i)
        if not past.ok or not levels or i in cat["vendor"] or i in cat.get("plain", ()) or not sells_enough(d.get("typical") or levels[0][0], past.day, cfg): continue
        prices = past.spread([.5, .6, .7, .8, .85])
        if not prices: continue
        recent = [p for p in past.price[-24:] if p]; wider = [p for p in past.price[-72:] if p]
        falling = bool(recent and wider and median(recent) < median(wider) * .95)
        for days in PERIODS:
            best = None
            for top in sorted(set(prices)):
                sell = top - 1; after = net(sell, i, cat, cfg)
                limit = after / (1 + cfg["min_timed_margin_percent"] / 100)
                if levels[0][0] > limit: continue
                start = levels[0][0]
                found = chance(past, start, sell, days)
                if not found:                                                   # this cheap has hardly happened: judge it by what's left once you've bought
                    rest = left_after(levels, max(1, int(past.day * days * .05)))
                    start = min(rest or sell + 1, sell + 1)
                    found = start > levels[0][0] and chance(past, start, sell, days)
                if not found: continue
                lot = listing.after(past, sell, i, cat, cfg)                     # in cautious batches, how many really sell in time
                if not lot or lot["after"] <= cat.get("sells", {}).get(i, 0): continue    # can't be listed safely, or a vendor pays more
                units = min(found[3], max(1, int(past.day * days * .05)), max(1, int(cfg["max_timed_spend_copper"] // levels[0][0])), max(1, int(lot["per_day"] * days)))
                units, cost = up_to(levels, limit, units)
                if not units or cost > max(cfg["max_timed_spend_copper"], levels[0][0]): continue
                found = chance(past, start, sell, days, units)
                odds, each = found[0], cost / units
                if listing.deposit(cat.get("sells", {}).get(i, 0), lot["hours"], cfg) > sell * (1 - cfg["auction_house_cut_percent"] / 100) - each: continue   # an expiry would cost more than a sale makes
                after = lot["after"]; gain = after - each
                if odds < floor or gain * units < least: continue
                std = odds >= LIKELY and gain * units >= cfg["min_timed_profit_copper"]
                worth = odds * gain - (1 - odds) * each * .15            # a miss has cost about 15% on average
                if worth > 0 and (not best or (std, worth * units) > best[0]):          # a standard one always beats a looser one
                    best = ((std, worth * units), dict(days=days, id=i, buy=round(limit), cost=max(1, round(each)), sell=sell, units=units, each=round(gain),
                            profit=round(gain * units), hit=round(100 * found[1] / found[2]), odds=round(100 * odds), model=round(100 * getattr(odds, "model", odds)), std=std, cases=found[2], falling=falling, allow=lot["allow"], hours=lot["hours"], batch=lot["batch"]))
            if best: out.append(best[1])
    return sorted(out, key=lambda x: (x["days"], -x["profit"]))


def left_after(levels, n):
    """The cheapest listing left once you've bought n, cheapest first. None if you'd buy them all."""
    for price, qty in levels:
        if n < qty: return price
        n -= qty
    return None


def better_later(past, price):
    """(price, days, percent of past times): the soonest time it usually sells for at least 8% more than now, or None."""
    prices = past.ok and past.day >= 5 and past.spread([.5, .6, .7, .8, .85])
    for days in PERIODS if prices else ():
        for top in sorted(set(prices), reverse=True):
            if top - 1 < price * 1.08: break
            found = chance(past, price, top - 1, days)
            if found and found[0] >= LIKELY: return top - 1, days, round(100 * found[1] / found[2])
    return None


def score(record, calls, histories, now, cat, cfg, name="timed"):
    """Practice results. A call is won if enough sold at its price in time; if not, what is left is sold at the price when time ran out."""
    book = record.setdefault(name, {}); book.setdefault("open", []); book.setdefault("done", [])
    still = []
    for c in book["open"]:
        end, got, over, last = c["ts"] + c["days"] * DAY, 0, None, None
        for r in histories.get(c["id"], []):
            if r[T] <= c["ts"] or r[T] > end + 3 * HOUR: continue
            if r[QTY]: last = r[MIN]
            if r[T] <= end and r[QTY] and r[MIN] >= c["sell"]: got += (r[SOLD] or 0) * SHARE
            if got >= c["units"]: over = r[T]; break
        if over is None and now < end: still.append(c); continue
        if over is None and last is None: continue                   # nothing to judge it by
        part = min(1, got / c["units"])
        back = part * net(c["sell"], c["id"], cat, cfg) + (1 - part) * (net(min(c["sell"], last), c["id"], cat, cfg) if part < 1 else 0)
        book["done"].append({**c, "end": over or end, "sold": part >= 1, "ret": round((back / c["cost"] - 1) * 100, 1)})
    busy = {(c["days"], c["id"]) for c in still} | {(c["days"], c["id"]) for c in book["done"] if c["ts"] + c["days"] * DAY > now}
    for c in calls:
        if (c["days"], c["id"]) not in busy: still.append({k: c[k] for k in ("days", "id", "cost", "sell", "units", "model") if k in c} | {"ts": now})
    book["open"], book["done"] = still, [c for c in book["done"] if c["ts"] > now - KEEP][-5000:]
    out = {}
    for days in PERIODS:
        done = [c for c in book["done"] if c["days"] == days]; spent = sum(c["cost"] * c["units"] for c in done)
        out[days] = dict(n=len(done), open=sum(c["days"] == days for c in still), sold=sum(c["sold"] for c in done), won=sum(c["ret"] > 0 for c in done),
                         ret=round(sum(c["ret"] * c["cost"] * c["units"] for c in done) / spent, 1) if done else None)
    return out


def ready(histories, now): return {i: Past(rows, now) for i, rows in histories.items()}


# 153. Honest practice: the same calls judged the way a real trade goes.
#  - you pay the price an hour later if it went up (prices are an hour old by the time you act);
#  - your share of sales shrinks when many listings compete;
#  - every failed day-long listing loses its deposit (on top of the usual allowance only for the posts that sell).
HONEST = "honest"


def _share(rows, ts, end):
    """How much of the selling one seller can hope for: a quarter with up to 20 listings, less with more (at least 5%)."""
    n = [r[N] for r in rows if ts < r[T] <= end and r[QTY]]
    if not n: return SHARE
    return max(.05, min(SHARE, 5 / max(1, median(n))))


def honest(record, calls, histories, now, cat, cfg):
    book = record.get(HONEST)
    if book is None:                                                  # first run: judge everything the practice record still has
        old = record.get("timed", {})
        book = record[HONEST] = {"open": [dict(c) for c in old.get("done", []) + old.get("open", [])], "done": []}
        for c in book["open"]:
            for k in ("end", "sold", "ret"): c.pop(k, None)
    dep_rate = cfg["deposit_percent_of_vendor_price"] / 100
    cut = 1 - cfg["auction_house_cut_percent"] / 100
    still = []
    for c in book["open"]:
        rows = histories.get(c["id"], [])
        end = c["ts"] + c["days"] * DAY
        if now < end and not any(r[T] > c["ts"] for r in rows): still.append(c); continue
        later = next((r for r in rows if r[T] >= c["ts"] + HOUR - 600 and r[QTY]), None)
        if later is None and now < end: still.append(c); continue
        cost = max(c["cost"], later[MIN]) if later else c["cost"]
        share = _share(rows, c["ts"], end)
        got, over, last = 0, None, None
        for r in rows:
            if r[T] <= c["ts"] or r[T] > end + 3 * HOUR: continue
            if r[QTY]: last = r[MIN]
            if r[T] <= end and r[QTY] and r[MIN] >= c["sell"]: got += (r[SOLD] or 0) * share
            if got >= c["units"]: over = r[T]; break
        if over is None and now < end: still.append(c); continue
        if over is None and last is None: continue
        part = min(1, got / c["units"])
        dep = cat.get("sells", {}).get(c["id"], 0) * dep_rate
        posts = max(1, -(-((over or end) - c["ts"]) // DAY))          # a day-long listing each day until it sells
        lost = dep * ((posts - 1) if part >= 1 else posts)
        back = part * c["sell"] * cut + (1 - part) * min(c["sell"], last or c["sell"]) * cut - lost
        book["done"].append({**c, "paid": cost, "end": over or end, "sold": part >= 1, "ret": round((back / cost - 1) * 100, 1)})
    busy = {(c["days"], c["id"]) for c in still} | {(c["days"], c["id"]) for c in book["done"] if c["ts"] + c["days"] * DAY > now}
    for c in calls:
        if (c["days"], c["id"]) not in busy: still.append({k: c[k] for k in ("days", "id", "cost", "sell", "units", "model") if k in c} | {"ts": now})
    book["open"], book["done"] = still, [c for c in book["done"] if c["ts"] > now - KEEP][-5000:]
    out = {}
    for days in PERIODS:
        done = [c for c in book["done"] if c["days"] == days]; spent = sum(c.get("paid", c["cost"]) * c["units"] for c in done)
        out[days] = dict(n=len(done), open=sum(c["days"] == days for c in still), sold=sum(c["sold"] for c in done), won=sum(c["ret"] > 0 for c in done),
                         ret=round(sum(c["ret"] * c.get("paid", c["cost"]) * c["units"] for c in done) / spent, 1) if done else None)
    return out


# 154. Proven: an item and length the honest record says has paid. Two losses in a row pause it for a week.
def proven(record, now):
    """(days, id) -> (state, why). state: 1 proven, 0 paused or losing, 2 no record yet."""
    by = {}
    for c in record.get(HONEST, {}).get("done", []):
        by.setdefault((c["days"], c["id"]), []).append(c)
    out = {}
    for key, done in by.items():
        done.sort(key=lambda c: c["end"])
        spent = sum(c.get("paid", c["cost"]) * c["units"] for c in done)
        ret = sum(c["ret"] * c.get("paid", c["cost"]) * c["units"] for c in done) / spent if spent else 0
        if len(done) >= 2 and done[-1]["ret"] <= 0 and done[-2]["ret"] <= 0 and now - done[-1]["end"] < 7 * DAY:
            out[key] = (0, f"lost the last two times; paused until {7 - int((now - done[-1]['end']) // DAY)} more days pass")
        elif ret <= 0:
            out[key] = (0, f"{len(done)} practice {'trade' if len(done) == 1 else 'trades'} lost {abs(round(ret))}% on average")
        elif len(done) < 2:
            out[key] = (2, "only one practice trade so far")
        else:
            out[key] = (1, f"{sum(c['ret'] > 0 for c in done)} of {len(done)} practice trades paid, {round(ret)}% on average")
    return out
