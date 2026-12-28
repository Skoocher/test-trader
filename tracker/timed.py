"""Trades for a set time: buy now, and sell within a day, three days or a week.

For each item it looks back at every hour when the price was about as low as it is now, and counts how often enough of it then sold
at the asking price in time. Every suggestion is also followed afterwards, so each period shows how its calls really turned out."""
from statistics import median
from .analysis import DAY, HOUR, LOW, MED, MIN, N, QTY, SOLD, T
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


def kind_of(c):
    """What a practice trade is judged as: a suggestion kind ("deal", "craft", ...), "w" for a weekly cycle, or the days of a buy-and-hold."""
    return c.get("kind") or ("w" if c.get("model") == "week" else c["days"])


VERDICT_DAYS, VERDICT_KEEP = 365, 40        # 162: verdicts (no prices) are kept a year, the last 40 for each item and kind


def _verdict(record, c, ret, end):
    v = record.setdefault("verdicts", {})
    key = f"{kind_of(c)}:{c['id']}"
    v.setdefault(key, []).append([int(end // DAY), 1 if ret > 0 else 0, ret, 1 if c.get("seed") else 0])
    v[key] = v[key][-VERDICT_KEEP:]


def prune_verdicts(record, now):
    v = record.get("verdicts", {})
    for k in list(v):
        v[k] = [x for x in v[k] if x[0] > (now // DAY) - VERDICT_DAYS]
        if not v[k]: del v[k]


def honest(record, calls, histories, now, cat, cfg):
    book = record.get(HONEST)
    if book is None:                                                  # first run: judge everything the practice record still has
        old = record.get("timed", {})
        book = record[HONEST] = {"open": [dict(c) for c in old.get("done", []) + old.get("open", [])], "done": []}
        for c in book["open"]:
            for k in ("end", "sold", "ret"): c.pop(k, None)
    dep_rate = cfg["deposit_percent_of_vendor_price"] / 100
    cut = 1 - cfg["auction_house_cut_percent"] / 100
    relist = cat.get("relist", {})
    still = []
    for c in book["open"]:
        rows = histories.get(c["id"], [])
        end = c["ts"] + c["days"] * DAY
        if now < end and not any(r[T] > c["ts"] for r in rows): still.append(c); continue
        later = next((r for r in rows if r[T] >= c["ts"] + HOUR - 600 and r[QTY]), None)
        if later is None and now < end: still.append(c); continue
        if c.get("kind") in ("disenchant", "buyde"):                      # 190: ingredients +3% (214: gear at its listed price), the materials when it's done
            if now < end: still.append(c); continue
            got = 0
            for mat, n in c.get("mats") or []:
                at = [r[LOW] for r in histories.get(mat, []) if end - 3 * HOUR <= r[T] <= end + 3 * HOUR and r[QTY] and r[LOW]]
                if at: got += n * median(at) * cut
            if not got: continue
            paid = c["cost"] * (1.03 if c.get("kind") == "disenchant" else 1)
            ret = round((got / paid - 1) * 100, 1)
            book["done"].append({**c, "paid": round(paid), "end": end, "sold": True, "ret": ret})
            _verdict(record, c, ret, end); continue
        cost = round(c["cost"] * 1.03) if c.get("kind") == "craft" else max(c["cost"], later[MIN]) if later else c["cost"]   # ingredients: 3% for prices moving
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
        # 171: deposits lost: every failed day-long listing, and at least the item's own usual relists (undercut reposts, expiries)
        lost = dep * max((posts - 1) if part >= 1 else posts, relist.get(c["id"], 0))
        back = part * c["sell"] * cut + (1 - part) * min(c["sell"], last or c["sell"]) * cut - lost
        ret = round((back / cost - 1) * 100, 1)
        # 194: a win that came from a spike (the price over half above the week before) counts for Early, never for Strong
        before = [r[LOW] for r in rows if c["ts"] - 7 * DAY <= r[T] < c["ts"] and r[QTY] and r[LOW]]
        during = [r[LOW] for r in rows if c["ts"] < r[T] <= (over or end) and r[QTY] and r[LOW]]
        spike = bool(before and during and ret > 0 and max(during) > 1.5 * median(before))
        book["done"].append({**c, "paid": cost, "end": over or end, "sold": part >= 1, "ret": ret, "spike": spike})
        _verdict(record, {**c, "seed": c.get("seed") or spike}, ret, over or end)
    busy = {(kind_of(c), c["id"]) for c in still} | {(kind_of(c), c["id"]) for c in book["done"] if c["ts"] + c["days"] * DAY > now}
    for c in calls:
        if (kind_of(c), c["id"]) not in busy:
            still.append({"ts": now} | {k: c[k] for k in ("days", "id", "cost", "sell", "units", "model", "kind", "ts", "mats") if k in c}); busy.add((kind_of(c), c["id"]))
    book["open"], book["done"] = still, [c for c in book["done"] if c["ts"] > now - KEEP][-8000:]
    prune_verdicts(record, now)
    out = {}
    kinds = sorted({str(kind_of(c)) for c in book["done"]} | {str(k) for k in PERIODS})
    for k in kinds:
        done = [c for c in book["done"] if str(kind_of(c)) == k]; spent = sum(c.get("paid", c["cost"]) * c["units"] for c in done)
        name = "week" if k == "w" else int(k) if k.isdigit() else k
        out[name] = dict(n=len(done), open=sum(str(kind_of(c)) == k for c in still), sold=sum(c["sold"] for c in done), won=sum(c["ret"] > 0 for c in done),
                         ret=round(sum(c["ret"] * c.get("paid", c["cost"]) * c["units"] for c in done) / spent, 1) if done else None)
    return out


def migrate_verdicts(record):
    """Once: verdicts for what the honest record had already judged (the weekly ones were judged on the weeks that found them)."""
    if "verdicts" in record: return
    record["verdicts"] = {}
    for c in sorted(record.get(HONEST, {}).get("done", []), key=lambda c: c["end"]):
        _verdict(record, {**c, "seed": c.get("seed") or c.get("model") == "week"}, c["ret"], c["end"])


def seed_chances(record, full, info, now):
    """161, once: the suggestions the old practice record followed, judged again the honest way (they were made at the time, so they count)."""
    if record.get("chances_seeded"): return
    book = record.setdefault(HONEST, {"open": [], "done": []})
    hold = dict(deal=3, trend=3, gap=2, craft=2)        # not weekday or hourly buys: those wait for their day or hour, which the old record didn't keep
    for c in record.get("done", []) + record.get("open", []):
        if c.get("strat") not in hold or c["id"] not in full: continue
        units = max(1, round((info.get(c["id"], {}).get("sold24") or 0) * .05))
        book["open"].append(dict(kind=c["strat"], days=hold[c["strat"]], id=c["id"], cost=c["cost"], sell=c["sell"], units=units, ts=c["ts"]))
    record["chances_seeded"] = True


def chance_calls(chances, now=None, tz="UTC"):
    """Practice calls for the suggestions. A weekday buy is judged until its dear day; an hourly cycle starts at its cheap hour."""
    from datetime import datetime, timedelta
    from zoneinfo import ZoneInfo
    hold = dict(deal=3, trend=3, gap=2, timing=7, craft=2, cycle=1, disenchant=1, reset=3, buyde=1)
    out = []
    for c in chances:
        if c["strat"] not in hold: continue
        call = dict(kind=c["strat"], days=hold[c["strat"]], id=c["id"], cost=c["cost"], sell=c["sell"], units=c["units"])
        if c["strat"] == "timing": call["days"] = c.get("gap", 7)
        if c["strat"] in ("disenchant", "buyde"):                         # 190, 214: judged on what the dust and essence fetch a day later
            if not c.get("mats"): continue
            call["mats"] = c["mats"]
        if c["strat"] == "cycle": call["kind"] = "cycle-" + c.get("group", "wk")          # 164: proof for each kind of day
        if c["strat"] == "cycle" and c.get("hours") and now:
            t = datetime.fromtimestamp(now, ZoneInfo(tz)).replace(minute=0, second=0, microsecond=0)
            while t.hour != c["hours"][0] or t.timestamp() < now: t += timedelta(hours=1)
            call["ts"] = int(t.timestamp())
        out.append(call)
    return out


# 154, 162, 172. Proof from the verdicts: enough trades made after the pattern was found, paying more than the margin.
WEEKLY_KINDS = {"w", "7", "timing"}


def proven(record, now, margin=10):
    """key -> dict(state, why, n, won, ret, tight, risky). key is (kind, id) with kind as kind_of gives it.
    state: 1 proven, 0 losing, paused or under the margin, 2 no record yet, 3 early (paying, not enough trades yet)."""
    out = {}
    for key, vs in record.get("verdicts", {}).items():
        k, i = key.rsplit(":", 1)
        kind = int(k) if k.isdigit() else k
        need = 2 if k in WEEKLY_KINDS else 5
        real = [v for v in vs if not v[3]]
        use = real or vs
        n, won = len(use), sum(v[1] for v in use)
        ret = sum(v[2] for v in use) / n if n else 0
        weeks = {}
        for v in use: weeks.setdefault(v[0] // 7, []).append(v[2])
        risky = len(weeks) >= 2 and min(sum(x) / len(x) for x in weeks.values()) < 0
        d = dict(n=len(real), won=sum(v[1] for v in real), ret=round(ret, 1), tight=0 < ret - margin < 5, risky=risky)
        last2 = real[-2:]
        if len(last2) == 2 and not last2[0][1] and not last2[1][1] and now // DAY - last2[1][0] < 7:
            d.update(state=0, why=f"lost the last two times; paused until {7 - int(now // DAY - last2[1][0])} more days pass")
        elif ret <= 0:
            d.update(state=0, why=f"{n} practice {'trade' if n == 1 else 'trades'} lost {abs(round(ret))}% on average")
        elif ret < margin:
            d.update(state=0, why=f"pays {round(ret)}% on average after costs, under the {margin}% margin")
        elif not real:
            d.update(state=3, why=f"looked good in past weeks ({won} of {n}), not yet judged since it was found")
        elif len(real) < need:
            d.update(state=3, why=f"{d['won']} of {len(real)} practice trades paid, {round(ret)}% on average; needs {need}")
        else:
            d.update(state=1, why=f"{d['won']} of {len(real)} practice trades paid, {round(ret)}% on average")
        out[(kind, int(i))] = d
    return out


# 159. Weekly cycles: cheap on one weekday and dear on another, the same way every week. Judged honestly like the rest.
def weekly_cycle(rows, now, tz, since=None):
    """{cheap, dear, swing (% of the week's middle price), weeks, held, low, high} or None.
    Each day is its middle lowest price against the middle of the 7 days around it, so a general rise or fall isn't a cycle."""
    from datetime import datetime
    from zoneinfo import ZoneInfo
    z = ZoneInfo(tz)
    days, stock = {}, {}
    for r in rows:                                                   # 165: the main price (a tenth of the stock is at or under it), not one odd cheap unit
        if r[QTY] and r[LOW] and (since is None or r[T] >= since):
            d = datetime.fromtimestamp(r[T], z).date()
            days.setdefault(d, []).append(r[LOW]); stock.setdefault(d, []).append(r[QTY])
    days = {d: median(v) for d, v in days.items() if len(v) >= 12}
    order = sorted(days)
    if len(order) < 21: return None
    rel = {}
    for d in order:
        around = [days[x] for x in order if abs((x - d).days) <= 3]
        if len(around) >= 6: rel[d] = days[d] / median(around)
    by = {}
    for d, v in rel.items(): by.setdefault(d.weekday(), []).append(v)
    if len(by) < 7 or min(len(v) for v in by.values()) < 3: return None
    mid = {k: median(v) for k, v in by.items()}
    cheap, dear = min(mid, key=mid.get), max(mid, key=mid.get)
    weeks = held = 0
    for d, v in rel.items():                                         # every cheap day, against the next dear day after it
        if d.weekday() != cheap: continue
        gap = (dear - cheap) % 7 or 7
        nxt = next((x for x in rel if (x - d).days == gap), None)
        if nxt is None: continue
        weeks += 1; held += rel[nxt] > v
    latest = median([days[x] for x in order[-7:]])
    # 165: how many are usually there at the cheap price on the cheap day: a tenth of the stock is at or under the main price
    there = [median(stock[d]) * .10 for d in days if d.weekday() == cheap and stock.get(d)]
    return dict(cheap=cheap, dear=dear, swing=round((mid[dear] - mid[cheap]) * 100, 1), weeks=weeks, held=held,
                low=round(latest * mid[cheap]), high=round(latest * mid[dear]), gap=(dear - cheap) % 7 or 7,
                there=max(1, round(median(there))) if there else 0)


def weekly_cycles(full, info, now, tz, since=None):
    out = {}
    for i, rows in full.items():
        d = info.get(i)
        if not d or (d.get("sold24") or 0) < 300 or not rows: continue
        c = weekly_cycle(rows, now, tz, since)
        if c and 15 <= c["swing"] <= 60 and c["weeks"] >= 3 and c["held"] == c["weeks"] and c["low"] >= 300:     # far more is a thin market's spikes, not a cycle
            want = max(1, round((d.get("sold24") or 0) * .05))
            c["units"] = min(want, c["there"]) if c.get("there") else want; out[i] = c          # 165: no more than are usually there at that price
    return out


def cycle_limit(c, d, cut=.05, margin=10):
    """179: the most worth paying: the lower of what makes the margin at the dear price and what doesn't lose at the usual price."""
    usual = (d or {}).get("typical") or c["low"]
    return min(c["high"] * (1 - cut) / (1 + margin / 100), usual * (1 - cut))


def cycle_calls(cycles, info, now, tz, cut=.05, margin=10):
    """Practice calls for today's cheap-day items: buy now, sell by the dear day. 174/175: only at an hour when it's within the limit."""
    from datetime import datetime
    from zoneinfo import ZoneInfo
    today = datetime.fromtimestamp(now, ZoneInfo(tz)).weekday()
    out = []
    for i, c in cycles.items():
        if c["cheap"] != today: continue
        low = (info.get(i) or {}).get("low")
        if low and low > cycle_limit(c, info.get(i), cut, margin): continue
        out.append(dict(days=c["gap"], id=i, cost=c["low"], sell=c["high"], units=c.get("units", 1), model="week"))
    return out


def missed_cycles(record, cycles, full, info, now, tz, cut=.05, margin=10):
    """175: a cheap day on which it never came within the limit is a failed week for that cycle: a verdict that it didn't pay
    (no prices kept). Judged once, the day after."""
    from datetime import datetime, timedelta
    from zoneinfo import ZoneInfo
    z = ZoneInfo(tz)
    yday = (datetime.fromtimestamp(now, z) - timedelta(days=1)).date()
    seen = record.setdefault("cycle_checked", {})
    for k in [k for k, d in seen.items() if d < int(now // DAY) - 30]: del seen[k]
    for i, c in cycles.items():
        if c["cheap"] != yday.weekday() or f"{i}:{yday}" in seen: continue
        prices = [r[LOW] for r in full.get(i) or [] if r[QTY] and r[LOW] and datetime.fromtimestamp(r[T], z).date() == yday]
        if len(prices) < 12: continue
        seen[f"{i}:{yday}"] = int(now // DAY)
        best, limit = min(prices), cycle_limit(c, info.get(i), cut, margin)
        if best > limit:
            ret = round((c["high"] * (1 - cut) / best - 1) * 100, 1)
            _verdict(record, dict(model="week", id=i), min(ret, 0), now)              # never within the limit: it didn't pay


def seed_cycles(record, cycles, full, tz, now):
    """Once: practice calls for the past cheap days of each cycle, so there is a record to judge from the start."""
    book = record.setdefault(HONEST, {"open": [], "done": []})
    if record.get("weekly_seeded"): return
    from datetime import datetime
    from zoneinfo import ZoneInfo
    z = ZoneInfo(tz)
    for i, c in cycles.items():
        rows = full.get(i) or []
        seen = set()
        for r in rows:
            if not (r[QTY] and r[LOW]) or now - r[T] > 21 * DAY or now - r[T] < (c["gap"] + 1) * DAY: continue
            dt = datetime.fromtimestamp(r[T], z)
            if dt.weekday() != c["cheap"] or dt.hour < 12 or dt.date() in seen: continue
            seen.add(dt.date())
            book["open"].append(dict(days=c["gap"], id=i, cost=r[LOW], sell=round(r[LOW] * c["high"] / max(1, c["low"])), units=c.get("units", 1), model="week", ts=r[T], seed=True))
    record["weekly_seeded"] = True
