"""Turns the hourly history into labels, buying ideas, timing and crafting profit.

Hourly row: [time, cheapest, low, median, units, listings, sold, added, cancelled, expired]
sold/added/cancelled/expired are null when the gap between snapshots was too long to judge.
"""
from collections import defaultdict
from datetime import datetime
from functools import lru_cache
from statistics import mean, median
from zoneinfo import ZoneInfo
from . import disenchant

T, MIN, LOW, MED, QTY, N, SOLD, ADDED, CANC, EXP = range(10)
HOUR, DAY = 3600, 86400
PATTERN_DAYS = 14


@lru_cache(200000)
def local(ts, tz):
    """(date, weekday with Monday = 0, hour) in your time zone."""
    t = datetime.fromtimestamp(ts, ZoneInfo(tz))
    return t.date(), t.weekday(), t.hour


def day_of(ts, tz): return local(ts, tz)[0]


def recent(rows, now, seconds):
    return [r for r in rows if r[T] > now - seconds]


def describe(rows, now, daily=(), about=None):
    """Everything known about one item right now, with a label and the reason for it. daily: one row per day from before the
    hourly rows begin. about: how many sell a day according to others, used only until this tracker can tell for itself."""
    last = rows[-1]
    live = last if last[T] == now and last[QTY] else None
    day = [r for r in recent(rows, now, DAY) if r[SOLD] is not None]
    hours = len(day)
    sold, added = sum(r[SOLD] for r in day), sum(r[ADDED] for r in day)
    week = [r[LOW] for r in recent(rows, now, 14 * DAY) if r[QTY]]       # 194: two weeks, so one spike doesn't become the usual price
    before = [r for r in rows if abs(r[T] - (now - DAY)) <= 2 * HOUR and r[QTY]]
    d = dict(min=live[MIN] if live else None, low=live[LOW] if live else None, med=live[MED] if live else None,
             qty=live[QTY] if live else 0, n=live[N] if live else 0, sold24=sold, added24=added, hours=hours,
             typical=round(median(week)) if len(week) >= 24 else None, change24=None, stock_hours=None,
             change72=None, sold_before=None, sold7=None)
    if d["typical"] is None:
        old = [r[LOW] for r in daily if r[T] > now - 8 * DAY] + ([median(week)] if week else [])
        if len(old) >= 3: d["typical"] = round(median(old))
    # After a crash the week's middle lags behind: when each of the last 2 days sits 25% or more under it, they are the usual price.
    two = [r[LOW] for r in recent(rows, now, 2 * DAY) if r[QTY]]
    one = [r[LOW] for r in recent(rows, now, DAY) if r[QTY]]
    prev = [r[LOW] for r in rows if now - 2 * DAY < r[T] <= now - DAY and r[QTY]]
    if d["typical"] and len(one) >= 12 and len(prev) >= 12 and max(median(one), median(prev)) <= d["typical"] * .75:
        d["dropped"] = round((1 - median(two) / d["typical"]) * 100)
        d["typical"] = round(median(two))
    # 194: volatile: the day's middle price moved by more than half within the last week
    mids = defaultdict(list)
    for r in recent(rows, now, 7 * DAY):
        if r[QTY] and r[LOW]: mids[int(r[T] // DAY)].append(r[LOW])
    mids = [median(v) for v in mids.values() if len(v) >= 6]
    if len(mids) >= 3 and min(mids) > 0 and max(mids) / min(mids) >= 1.5:
        d["volatile"] = round((max(mids) / min(mids) - 1) * 100)
    long = [r[SOLD] for r in recent(rows, now, 7 * DAY) if r[SOLD] is not None]
    if len(long) >= 48: d["sold7"] = round(sum(long) / len(long) * 168, 1)
    old = [r[LOW] for r in rows if now - 84 * HOUR <= r[T] <= now - 60 * HOUR and r[QTY]]
    if live and len(old) >= 12: d["change72"] = round((live[LOW] / median(old) - 1) * 100, 1)
    past = [r[SOLD] for r in rows if now - 3 * DAY < r[T] <= now - DAY and r[SOLD] is not None]
    if len(past) >= 24: d["sold_before"] = round(sum(past) / len(past) * 24, 1)
    if live and before:
        d["change24"] = round((live[LOW] / min(before, key=lambda r: abs(r[T] - (now - DAY)))[LOW] - 1) * 100, 1)
    # A slow day's sales (99): of the last 14 whole days, the one that 9 in 10 beat. For the size of each listing when you're cheapest.
    days = {}
    for r in recent(rows, now, 14 * DAY):
        if r[SOLD] is not None: days.setdefault((now - r[T]) // DAY, []).append(r[SOLD])
    full = sorted(sum(v) * 24 / len(v) for v in days.values() if len(v) >= 20)
    if len(full) >= 5: d["slow"] = round(full[max(0, int(len(full) * .1 + .5) - 1)])
    # The best figure for how many sell in a day. None = nobody knows yet.
    d["rate"] = round(sold / hours * 24, 1) if hours >= 12 and sold else round(d["sold7"] / 7, 2) if d["sold7"] is not None else about
    if hours < 12:
        return {**d, "signal": "Not enough data", "why": f"{hours} of the 12 hours needed have been compared so far."}
    if sold: d["stock_hours"] = round(d["qty"] / (sold / hours), 1)
    if not live:
        why = f"None listed now; about {sold:,} sold in the last day." if sold else "None listed and no sales seen in the last day."
        return {**d, "signal": "High demand" if sold else "Not enough data", "why": why}
    stock, up = d["stock_hours"], (d["change24"] or 0) >= 15
    if not sold:
        why = "Nothing seems to have sold in the last day" + (
            f", although the price is up {d['change24']:.0f}%. That may just be sellers trying a higher price." if up else ".")
        return {**d, "signal": "Surplus", "why": why}
    rate = f"About {sold:,} sold in the last day with {d['qty']:,} listed, so roughly {human(stock)} of stock."
    if stock <= 12 or (up and sold >= .5 * d["qty"]):
        return {**d, "signal": "High demand", "why": rate + (f" Price is up {d['change24']:.0f}%." if up else "")}
    return {**d, "signal": "Moving" if stock <= 72 else "Surplus", "why": rate}


def human(h):
    return f"{h:.0f} hours" if h < 48 else f"{h / 24:.0f} days"


def best_hours(rows, now, tz):
    """Cheapest and dearest hour of the day, comparing each hour with that same day's middle price. Also how often that held
    (days the dear hour beat the cheap one by at least half the usual swing) and the 3 hours with the most sales."""
    days, sold = defaultdict(list), defaultdict(float)
    for r in recent(rows, now, 30 * DAY):
        if r[QTY]:
            date, _, hour = local(r[T], tz)
            days[date].append((hour, r[LOW]))
            sold[hour] += r[SOLD] or 0
    days = {d: v for d, v in days.items() if len(v) >= 18}
    if len(days) < PATTERN_DAYS:
        return dict(days=len(days))
    by = defaultdict(list)
    for v in days.values():
        mid = median(p for _, p in v)
        for h, p in v: by[h].append(p / mid)
    # The middle of all days, not the average, then blended with the hours either side: one wild hour on one day isn't a pattern.
    mid = {h: median(v) for h, v in by.items() if len(v) >= PATTERN_DAYS / 2}
    if len(mid) < 24: return dict(days=len(days))
    avg = {h: (mid[(h - 1) % 24] + 2 * mid[h] + mid[(h + 1) % 24]) / 4 for h in range(24)}
    buy, sell = min(avg, key=avg.get), max(avg, key=avg.get)
    # A high asking price at an hour when little sells only means the cheap ones ran out: the dear hour must be one when it sells.
    total = sum(sold.values())
    if total >= 20:
        busy = [h for h in range(24) if sold[h] >= .8 * total / 24]
        if busy: sell = max(busy, key=avg.get)
    out = dict(days=len(days), swing=round((avg[sell] / avg[buy] - 1) * 100, 1), shape=avg)
    if out["swing"] >= 3:
        out.update(buy=buy, sell=sell, curve=[round(avg.get(h, 1) * 1000) for h in range(24)])
        need, seen, won = 1 + out["swing"] / 200, 0, 0
        for v in days.values():
            at = dict(v)
            if buy in at and sell in at and at[buy]:
                seen += 1; won += at[sell] / at[buy] >= need
        out.update(held=round(100 * won / seen) if seen >= PATTERN_DAYS / 2 else 0)
    out["groups"] = day_patterns(rows, now, tz)                    # 164
    if total >= 20:                                               # when most of it sells: the best 3 hours in a row
        peak = max(range(24), key=lambda h: sold[h] + sold[(h + 1) % 24] + sold[(h + 2) % 24])
        out.update(peak=peak, peak_share=round(100 * (sold[peak] + sold[(peak + 1) % 24] + sold[(peak + 2) % 24]) / total))
    return out


# 164. The daily swing by kind of day: weekday evenings and weekends trade differently, so the cheap and dear hours, and how
# often they hold, are worked out for Monday to Thursday, Friday and Saturday, and Sunday, and for single weekdays with enough days.
DAY_GROUPS = {"wk": (0, 1, 2, 3), "fs": (4, 5), "su": (6,), **{f"d{k}": (k,) for k in range(7)}}
GROUP_DAYS = 4


def _swing(days, sold):
    """The cheap and dear hour over these days ({date: [(hour, price)]}), with how often the dear one beat the cheap one."""
    by = defaultdict(list)
    for v in days.values():
        mid = median(p for _, p in v)
        for h, p in v: by[h].append(p / mid)
    mid = {h: median(v) for h, v in by.items() if len(v) >= len(days) / 2}
    if len(mid) < 24: return None
    avg = {h: (mid[(h - 1) % 24] + 2 * mid[h] + mid[(h + 1) % 24]) / 4 for h in range(24)}
    buy, sell = min(avg, key=avg.get), max(avg, key=avg.get)
    total = sum(sold.values())
    if total >= 20:
        busy = [h for h in range(24) if sold[h] >= .8 * total / 24]
        if busy: sell = max(busy, key=avg.get)
    swing = round((avg[sell] / avg[buy] - 1) * 100, 1)
    if swing < 3 or buy == sell: return None
    need, seen, won = 1 + swing / 200, 0, 0
    for v in days.values():
        at = dict(v)
        if buy in at and sell in at and at[buy]:
            seen += 1; won += at[sell] / at[buy] >= need
    if seen < len(days) / 2: return None
    return dict(buy=buy, sell=sell, swing=swing, held=round(100 * won / seen), days=len(days), low=round(avg[buy] * 1000), high=round(avg[sell] * 1000))


def day_patterns(rows, now, tz):
    """{group: pattern} for the day groups and single weekdays with at least GROUP_DAYS days, and busy: each weekday's sales
    as % of the average day's."""
    days, sold, wsold, wdays = defaultdict(list), defaultdict(lambda: defaultdict(float)), defaultdict(float), defaultdict(set)
    for r in recent(rows, now, 30 * DAY):
        if r[QTY]:
            date, wd, hour = local(r[T], tz)
            days[date].append((hour, r[LOW]))
            sold[wd][hour] += r[SOLD] or 0
            wsold[wd] += r[SOLD] or 0; wdays[wd].add(date)
    days = {d: v for d, v in days.items() if len(v) >= 18}
    out = {}
    for g, wds in DAY_GROUPS.items():
        these = {d: v for d, v in days.items() if d.weekday() in wds}
        if len(these) < GROUP_DAYS: continue
        hs = defaultdict(float)
        for wd in wds:
            for h, n in sold[wd].items(): hs[h] += n
        p = _swing(these, hs)
        if p: out[g] = p
    per = {wd: wsold[wd] / len(wdays[wd]) for wd in wsold if wdays[wd]}
    if len(per) == 7 and sum(per.values()):
        mean = sum(per.values()) / 7
        out["busy"] = [round(100 * per[wd] / mean) for wd in range(7)]
    return out


def day_pattern(groups, weekday, held=70):
    """The pattern for this weekday: its own when that holds, else its group's; None when neither holds on this kind of day."""
    group = next(g for g in ("wk", "fs", "su") if weekday in DAY_GROUPS[g])
    p = (groups or {}).get(group)
    if p and p["held"] >= held: return dict(p, group=group, own=group)
    p = (groups or {}).get(f"d{weekday}")                    # a single weekday has few days, so it must hold more often
    if p and p["held"] >= max(held, 80): return dict(p, group=group, own=f"d{weekday}")
    return None


def cheap_times(rows, now, tz):
    """When it is usually cheapest, by weekday (Monday = 0) and by hour, and how often that held. For the recipe watch list.
    week: price on each weekday against that week's middle price; whits of weeks: how many weeks the best day was below it.
    hour: the same through the day, blended with the hours either side; hhits of days."""
    out, weeks, days = {}, defaultdict(list), defaultdict(list)
    for r in recent(rows, now, 30 * DAY):
        if r[QTY] and r[LOW]:
            d, wd, h = local(r[T], tz)
            weeks[d.isocalendar()[:2]].append((wd, r[LOW])); days[d].append((h, r[LOW]))
    each = []
    for v in (v for v in weeks.values() if len(v) >= 140):
        mid, by = median(p for _, p in v), defaultdict(list)
        for wd, p in v: by[wd].append(p)
        each.append({wd: mean(p) / mid for wd, p in by.items()})
    ratio = {wd: mean(m[wd] for m in each if wd in m) for wd in range(7) if sum(wd in m for m in each) >= 3}
    if len(ratio) == 7:
        best, seen = min(ratio, key=ratio.get), None
        seen = [m[best] for m in each if best in m]
        out.update(week=[round(ratio[wd] * 1000) for wd in range(7)], wbest=best, weeks=len(seen), whits=sum(x < 1 for x in seen))
        dear = max(ratio, key=ratio.get)                                   # and the dearest day, for selling
        out.update(wdear=dear, dhits=sum(m[dear] > 1 for m in each if dear in m))
    each = []
    for v in (v for v in days.values() if len(v) >= 18):
        mid = median(p for _, p in v)
        each.append({h: p / mid for h, p in v})
    if len(each) >= PATTERN_DAYS:
        mid = {h: median(m[h] for m in each if h in m) for h in range(24) if sum(h in m for m in each) >= PATTERN_DAYS / 2}
        if len(mid) == 24:
            avg = {h: (mid[(h - 1) % 24] + 2 * mid[h] + mid[(h + 1) % 24]) / 4 for h in range(24)}
            best = min(avg, key=avg.get)
            seen = [m[best] for m in each if best in m]
            out.update(hour=[round(avg[h] * 1000) for h in range(24)], hbest=best, days=len(seen), hhits=sum(x < 1 for x in seen))
    return out


def market_hours(hours):
    """How prices move through the day across all goods with enough history. A stand-in for items that are still too new."""
    shapes = [h.pop("shape") for h in hours.values() if "shape" in h]
    if len(shapes) < 20: return None
    curve = [round(median(s[h] for s in shapes) * 1000) for h in range(24)]
    return curve if max(curve) >= min(curve) * 1.03 else None


def buy_total(levels, n):
    """What it really costs to buy n units, working up from the cheapest listing. None if there aren't enough."""
    total = 0
    for price, qty in levels or []:
        take = min(qty, n); total += take * price; n -= take
        if n <= 0: return total
    return None


def cost_of(item, n, books, vendor, by_product, seen=()):
    """Cheapest way to get n units: vendor, auction house, or crafting it. Returns (cost, how)."""
    options = []
    if item in vendor: options.append((vendor[item] * n, "vendor"))
    ah = buy_total(books.get(item), n)
    if ah is not None: options.append((ah, "buy"))
    if item not in seen and len(seen) < 3:
        for r in by_product.get(item, []):
            if r["transmute"]: continue          # cooldowns: can't be relied on as a step
            crafts = -(-n // r["qty"])
            parts = [cost_of(i, q * crafts, books, vendor, by_product, (*seen, item)) for i, q in r["reagents"]]
            if all(parts): options.append((sum(p[0] for p in parts), "craft"))
    return min(options) if options else None


def fee(i, cat, cfg):
    """Expected deposit lost per unit sold: deposits only come back on a sale, and many posts fail (171: as often as this item's do)."""
    return cat.get("sells", {}).get(i, 0) * cfg["deposit_percent_of_vendor_price"] / 100 * cat.get("relist", {}).get(i, cfg["failed_posts_per_sale"])


def relist_rate(rows, now, days=14):
    """171. Failed posts for each sale: listings that expired or were cancelled (usually to undercut and post again) against those that sold."""
    recent = [r for r in rows if now - days * DAY < r[T] <= now]
    sold = sum(r[SOLD] or 0 for r in recent)
    if sold < 20: return None
    return sum((r[EXP] or 0) + (r[CANC] or 0) for r in recent) / sold


def relist_rates(full, now, usual):
    """171. Each item's failed posts per sale, scaled so the typical item costs the usual allowance (the market's own churn, from
    bots reposting all day, is far higher than one trader's): an item twice as hard to sell as most costs twice the relists."""
    raw = {i: r for i, rows in full.items() if rows for r in [relist_rate(rows, now)] if r is not None}
    if not raw: return {}
    mid = median(raw.values()) or 1
    return {i: round(min(20.0, max(0.2, usual * r / mid)), 2) for i, r in raw.items()}          # 192: no cap at 3


SELLING = ("Moving", "High demand")


def break_down(item, cat, info, cfg):
    """What disenchanting one is worth on average after fees: {value, main, per, parts}. None if it can't be priced."""
    out = disenchant.results(*cat.get("gear_facts", {}).get(item, [0, 0, 0])[:3])
    if not out: return None
    cut, value = 1 - cfg["auction_house_cut_percent"] / 100, 0
    main = max(out, key=lambda x: x[1])
    if main[0] == disenchant.NEXUS: return None
    worth = []                                         # (chance, value) of every dependable result, to judge the luck involved
    plain = 0
    for mat, chance, lo, hi in out:
        if chance < disenchant.DEPENDABLE: continue
        d = info.get(mat) or {}
        if not d.get("min"):
            if mat == main[0]: return None             # can't value it without its usual result
            continue                                   # a missing rare result counts as nothing
        price = min(d["min"], d["typical"] or d["min"])
        each = max(0, price * cut - fee(mat, cat, cfg))
        extra = disenchant.SALVAGER if mat in disenchant.DUSTS or mat in disenchant.ESSENCES else 0     # 191: beside the Arcane Salvager
        plain += chance * (lo + hi) / 2 * each
        value += chance * ((lo + hi) / 2 + extra) * each
        worth += [(chance / (hi - lo + 1), (n + extra) * each) for n in range(lo, hi + 1)]
    spread = max(0, sum(c * v * v for c, v in worth) - value ** 2) ** .5
    return dict(value=value, plain=plain, spread=spread, main=main[0], per=main[1] * (main[2] + main[3]) / 2, parts=[list(x) for x in out])


def depth(cat, books, chances, crafts, levels=60):
    """Cheapest price levels [price, units] for everything the Plan tab might buy."""
    need = {b["id"] for b in chances if b["strat"] == "deal"} | {p["id"] for c in crafts if c["verdict"] in ("Craft", "Disenchant") for p in c["parts"]}
    out = {}
    for i in need - set(cat["vendor"]):
        merged = {}
        for price, qty in books.get(i, []): merged[price] = merged.get(price, 0) + qty
        out[i] = [[p, q] for p, q in sorted(merged.items())[:levels]]
    return out


def crafting(cat, books, info, cfg):
    cut = 1 - cfg["auction_house_cut_percent"] / 100
    by_product = defaultdict(list)
    for r in cat["recipes"]: by_product[r["product"]].append(r)
    out, plain = [], cat.get("plain", ())
    for r in cat["recipes"]:
        p = info.get(r["product"]) or {}
        # Price a full batch if enough is listed, otherwise a single craft.
        for batch in ([1] if r["transmute"] else [cfg["crafts_per_batch"], 1]):
            found = [cost_of(i, q * batch, books, cat["vendor"], by_product, (r["product"],)) for i, q in r["reagents"]]
            if all(found): break
        parts, short = [], []
        for (i, q), c in zip(r["reagents"], found):
            parts.append(dict(id=i, n=q, cost=round(c[0] / batch) if c else None, how=c[1] if c else None))
            if not c: short.append(cat["items"][i]["name"])
        row = dict(product=r["product"], qty=r["qty"], transmute=r["transmute"], batch=batch, parts=parts, prof=r.get("prof", "alchemy"),
                   learn=r.get("learn"), signal=p.get("signal"), sold24=p.get("sold24", 0), sold7=p.get("sold7"))
        gear = r["product"] in cat.get("gear_facts", {})
        apart = None if short or not gear else break_down(r["product"], cat, info, cfg)
        if short or not (p.get("min") or apart):
            row.update(verdict="No price", why=("Not enough listed: " + ", ".join(short)) if short else "Nobody is selling this right now.")
            out.append(row); continue
        cost = sum(x["cost"] for x in parts)
        raw = sum((x["cost"] if x["how"] == "craft" else (info.get(x["id"], {}).get("min") or 0) * x["n"]) * cut for x in parts if x["how"] != "vendor")
        bought = sum(x["cost"] for x in parts if x["how"] == "vendor")
        worth = lambda profit: profit >= cfg["min_profit_per_craft_copper"] and profit >= cost * cfg["min_craft_margin_percent"] / 100
        each = income = profit = None
        if p.get("min"):
            # Be cautious: never assume a better price than this week's usual one.
            each = min(p["min"], p["typical"] or p["min"])
            income = (each * cut - fee(r["product"], cat, cfg)) * r["qty"]
            profit = income - cost
        # Gear sells in ones and twos, so judge it over a week instead of a day.
        weekly = gear and p.get("sold7") and p["sold7"] >= 2 and p["qty"] / p["sold7"] <= 2
        only = r["product"] in plain                                       # uncommon gear is never made to sell whole
        sells = not only and profit is not None and worth(profit) and (p["signal"] in SELLING or weekly)
        row["daily"] = p.get("sold24", 0) if p.get("signal") in SELLING else (p["sold7"] / 7 if weekly else 0)
        if apart:
            de_income = apart["value"] * r["qty"]
            row["de"] = dict(value=round(apart["value"]), profit=round(de_income - cost), parts=apart["parts"])
            moving = (info.get(apart["main"]) or {}).get("signal") in SELLING
            # Ten in a row should make gold about nine times in ten. Otherwise it is a gamble, not a trade.
            lucky = (apart["value"] - cost / r["qty"]) * 10 ** .5 < 1.28 * apart["spread"]
            row["de"]["lucky"] = lucky
            if worth(de_income - cost) and moving and not lucky and not (sells and profit >= de_income - cost):
                name = cat["items"][apart["main"]]["name"]
                row.update(verdict="Disenchant", sell=round(apart["value"]), income=round(de_income), profit=round(de_income - cost), cost=round(cost),
                           margin=round((de_income / cost - 1) * 100, 1) if cost else None, vs_raw=round(de_income - raw - bought), main=apart["main"], daily=info[apart["main"]]["sold24"] / apart["per"],
                           why=f"Worth more as {name} than " + ("sold whole." if sells or profit is not None and profit < de_income - cost else "you can rely on selling it for."),
                           mats=[[m, round(ch * ((lo + hi) / 2 + (disenchant.SALVAGER if m in disenchant.DUSTS or m in disenchant.ESSENCES else 0)), 3)]
                                 for m, ch, lo, hi in apart["parts"] if ch >= disenchant.DEPENDABLE])           # 190: what one gives, for judging it later
                out.append(row); continue
        if profit is None:
            row.update(cost=round(cost), verdict="Skip", why="Nobody is selling this right now, and disenchanting it doesn't pay."); out.append(row); continue
        row.update(cost=round(cost), sell=round(each), income=round(income), profit=round(profit),
                   margin=round(profit / cost * 100, 1) if cost else None, vs_raw=round(income - raw - bought))
        if only:
            row.update(verdict="Skip", why="Uncommon gear is only worth making to disenchant, and that doesn't pay right now.")
        elif not worth(profit):
            row.update(verdict="Skip", why="Too little or no profit after fees." if profit > 0 else "The ingredients cost more than you would get back.")
        elif (better := next((x["id"] for x in parts if x["how"] == "craft" and info.get(x["id"], {}).get("signal") in SELLING
                              and (info[x["id"]]["min"] or 0) * x["n"] * cut - x["cost"] > profit), None)):
            row.update(verdict="Skip", why=f"You would make more by crafting and selling the {cat['items'][better]['name']} on its own.")
        elif p["signal"] in SELLING:
            row.update(verdict="Craft", why="Profitable, and it is selling.")
        elif weekly:
            row.update(verdict="Craft", why=f"Profitable, but only about {p['sold7']:.0f} sell a week, so make one at a time.")
        elif p["signal"] == "Surplus":
            row.update(verdict="Slow seller", why="Profitable on paper, but it isn't selling fast enough to rely on.")
        else:
            row.update(verdict="Wait", why="Profitable on paper, but there isn't enough sales data yet.")
        out.append(row)
    rank = {"Craft": 0, "Disenchant": 0, "Wait": 1, "Slow seller": 2, "Skip": 3, "No price": 4}
    return sorted(out, key=lambda x: (rank[x["verdict"]], -(x.get("profit") or 0)))


def history_line(rows, now):
    """155. A short price history for the addon: the lowest price and how many were listed every 2 hours for 7 days, then the day's
    middle lowest price for 28 days. Prices are in copper; a missing value is empty. Returns None when there is too little."""
    recent = [r for r in rows if now - 7 * DAY < r[T] <= now and r[QTY]]
    if len(recent) < 24: return None
    start = int((now - 7 * DAY) // (2 * HOUR) * 2 * HOUR)
    price, qty = [None] * 84, [None] * 84
    for r in recent:
        k = int((r[T] - start) // (2 * HOUR))
        if 0 <= k < 84:
            price[k] = r[MIN] if price[k] is None else min(price[k], r[MIN]); qty[k] = r[QTY]
    days = {}
    for r in rows:
        if now - 28 * DAY < r[T] <= now and r[QTY]: days.setdefault(int((r[T] - (now - 28 * DAY)) // DAY), []).append(r[MIN])
    daily = [sorted(days[k])[len(days[k]) // 2] if k in days else None for k in range(28)]
    b36 = lambda v: "" if v is None else _b36(int(v))
    return f"{start}|{','.join(b36(v) for v in price)}|{','.join(b36(v) for v in qty)}|{','.join(b36(v) for v in daily)}"


def _b36(n):
    d = "0123456789abcdefghijklmnopqrstuvwxyz"
    if n <= 0: return "0"
    out = ""
    while n: n, r = divmod(n, 36); out = d[r] + out
    return out
