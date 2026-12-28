"""Looks for trading chances, one strategy at a time, and keeps score of how each strategy's calls turn out."""
from collections import defaultdict
from statistics import mean, median
from . import analysis, disenchant
from .catalog import label
from .analysis import DAY, HOUR, LOW, MIN, QTY, SELLING, SOLD, T, fee
from .store import KEEP

HOLD = dict(deal=72, trend=72, gap=48, timing=168, craft=48, route=48, cycle=24)      # hours a call gets to work out
RISK = dict(reset="High", buyde="Medium", vendor="None", deal="Low", craft="Medium", route="Medium", disenchant="Medium", timing="Medium", trend="High", gap="High", cycle="Medium")


def money(c):
    """1g 2s 3c"""
    c = int(round(c)); g, s, k = c // 10000, c // 100 % 100, c % 100
    return " ".join(f"{v}{u}" for v, u in ((g, "g"), (s, "s"), (k, "c")) if v) or "0c"


def net(price, i, cat, cfg):
    return price * (1 - cfg["auction_house_cut_percent"] / 100) - fee(i, cat, cfg)


def up_to(levels, limit, most):
    """(units, total cost) for buying at or below a price limit, cheapest first."""
    units = cost = 0
    for price, qty in levels:
        if price > limit or units >= most: break
        take = min(qty, most - units); units += take; cost += take * price
    return units, cost


def weekly(rows, now, tz):
    """Price by weekday against the middle price of the week around it (3 days either side), after three weeks of history.
    Comparing with the days around it takes out a general rise or fall, so a falling price isn't read as a weekday pattern. {weekday: ratio}"""
    days = defaultdict(list)
    for r in rows:
        if r[QTY]:
            date, wd, _ = analysis.local(r[T], tz); days[date].append(r[LOW])
    days = {d: median(v) for d, v in days.items() if len(v) >= 18}
    if len(days) < 21: return {}
    order = sorted(days)
    by = defaultdict(list)
    for d in order:
        around = [days[x] for x in order if abs((x - d).days) <= 3]
        if len(around) >= 6: by[d.weekday()].append(days[d] / median(around))
    return {wd: mean(v) for wd, v in by.items() if len(v) >= 3}


def sells_enough(price, per_day, cfg):
    """Cheap goods earn little each, so many must sell. Dearer ones can move more slowly."""
    return per_day > cfg["min_sales_per_day_cheap"] if price < cfg["cheap_item_copper"] else per_day >= cfg["min_sales_per_day"]


GROUP_NAME = {"wk": "Monday to Thursday", "fs": "Fridays and Saturdays", "su": "Sundays",
              **{f"d{k}": n + "s" for k, n in enumerate("Monday Tuesday Wednesday Thursday Friday Saturday Sunday".split())}}


def find(cat, info, books, histories, crafts, other, now, cfg, hours=None):
    need, out = 1 + cfg["min_trade_margin_percent"] / 100, []
    today = analysis.local(now, cfg["timezone"])[1]
    names = "Monday Tuesday Wednesday Thursday Friday Saturday Sunday".split()

    def add(strat, i, limit, units, cost, sell, why, **extra):
        each = cost / units
        d = info.get(i) or {}
        if strat not in ("vendor", "disenchant", "route", "reset", "buyde"):
            # 194: a volatile item is counted at the lower of today's price and its two-week usual price
            if d.get("volatile"):
                lower = min(x for x in (sell, d.get("typical"), d.get("low")) if x)
                if lower < sell: sell = lower
                why += f" Volatile: its price moved {d['volatile']}% this week, so it's counted at {money(sell)}."
            # 193: crowded: more than 3 days of sales already listed means one at most; more than a week, none
            per, listed = d.get("sold24") or 0, d.get("qty") or 0
            stock = listed / per if per else (99 if listed else 0)
            if stock > 7: return
            if stock > 3:
                units, cost = 1, each
                why += f" Crowded: {listed} listed for {per} sales a day, so one at most."
            extra.setdefault("crowded", round(stock, 1))
        gain = (sell if strat in ("vendor", "disenchant", "buyde") else net(sell, i, cat, cfg)) - each
        if units < 1 or gain <= 0 or gain * units < cfg["min_chance_profit_copper"]: return
        out.append(dict(strat=strat, id=i, buy=round(limit), cost=max(1, round(each)), sell=round(sell), units=int(units),
                        profit=round(gain * units), margin=round(gain / each * 100, 1), risk=RISK[strat], why=why, **extra))

    for i, d in info.items():
        levels = books.get(i)
        if not levels or i in cat["vendor"] or i in cat.get("plain", ()): continue        # uncommon gear is for disenchanting only
        pays = cat.get("sells", {}).get(i, 0)
        n, cost = up_to(levels, pays - 1, 10 ** 9)
        # If most of them are listed under the vendor price, that price (from Classic) must be out of date: nobody sells at a loss.
        if n and n <= max(20, d["qty"] * .5) and not (d["typical"] and d["typical"] < pays * .9): add("vendor", i, pays - 1, n, cost, pays, f"{n:,} listed for less than a vendor pays.")
        # 215: scarce: only 1 or 2 listed, well under the two-week usual price, and it usually sells at least every other day.
        # Buy them out and relist at the usual price. Risky: it fails if someone lists below you.
        rate = d["sold24"] if d.get("rate") is None else d["rate"]
        if 0 < d["qty"] <= 2 and d.get("typical") and (d.get("sold7") or rate * 7) >= 3.5 and not d.get("volatile") and d["signal"] != "Vendor":
            whole = sum(p * q for p, q in levels)
            each = whole / max(1, d["qty"])
            if each <= d["typical"] * .8 and net(d["typical"], i, cat, cfg) >= each * (1 + cfg["min_trade_margin_percent"] / 100):
                add("reset", i, each, d["qty"], whole, d["typical"],
                    f"Only {d['qty']} listed, {100 * (1 - each / d['typical']):.0f}% under its usual {money(d['typical'])}: buy them out and relist at that. Risky: it fails if someone lists below you.")
        if not d["typical"] or d["signal"] not in SELLING or not sells_enough(d["typical"], d["sold24"] if d.get("rate") is None else d["rate"], cfg): continue
        usual, share = d["typical"], max(1, round(d["sold24"] * .2))          # never more than a fifth of a day's sales
        falling = (d["change24"] or 0) <= -10 and (d["change72"] or 0) <= -25

        off = (1 - d["min"] / usual) * 100
        if off >= cfg["deal_discount_percent"] and not falling:
            limit = net(usual, i, cat, cfg) / need
            n, cost = up_to(levels, limit, share)
            if n: add("deal", i, limit, n, cost, usual, f"Cheapest is {off:.0f}% below its usual price, and it is still selling.")

        rising = (d["change72"] or 0) >= 15 and (d["change24"] or 0) >= 0
        if rising and d["sold_before"] and d["sold24"] >= 1.2 * d["sold_before"] and d["stock_hours"] <= 48 and d["low"] <= usual * 1.6:
            limit = d["low"] * 1.03
            n, cost = up_to(levels, limit, max(1, share // 2))
            if n: add("trend", i, limit, n, cost, d["low"] * 1.2,
                      f"Up {d['change72']:.0f}% in three days, with sales up {100 * (d['sold24'] / d['sold_before'] - 1):.0f}%.")

        below = total = 0
        for k, (price, qty) in enumerate(levels[:-1]):
            below += qty; total += price * qty
            if below > d["sold24"] * .5: break
            after = levels[k + 1][0]
            if after >= price * 1.3 and after <= usual * 1.3 and d["sold24"] >= 4:
                if net(after - 1, i, cat, cfg) * below >= total * need:
                    add("gap", i, price, below, total, after - 1, f"Only {below:,} for sale before the price jumps {100 * (after / price - 1):.0f}%.")
                break

        week = weekly(histories[i], now, cfg["timezone"])
        if len(week) == 7:
            cheap, dear = min(week, key=week.get), max(week, key=week.get)
            target = d["low"] * week[dear] / week[cheap]
            if cheap == today and net(target, i, cat, cfg) >= d["low"] * need:
                limit = net(target, i, cat, cfg) / need
                n, cost = up_to(levels, limit, share)
                if n: add("timing", i, limit, n, cost, target, f"{names[cheap]} is usually its cheapest day and {names[dear]} its dearest.", gap=(dear - cheap) % 7 or 7)

        # The daily cycle: cheap at one hour and dear at another on most days. A plan for the cheap hour, not a buy-now.
        # 164: by kind of day. The next buy hour's day must have the pattern (Monday to Thursday, Friday and Saturday, or Sunday).
        h = (hours or {}).get(i) or {}
        hour = analysis.local(now, cfg["timezone"])[2]
        for ahead in (0, 1):
            wd = (today + ahead) % 7
            p = analysis.day_pattern(h.get("groups"), wd)
            if not p or (ahead == 0 and p["buy"] < hour): continue
            low, high = usual * p["low"] / 1000, usual * p["high"] / 1000
            if low * 1.08 <= net(high, i, cat, cfg) <= low * 1.6:              # 8% or more after the cut; far more is a thin market, not a cycle
                limit = low * 1.02
                on = GROUP_NAME[p["own"]]
                add("cycle", i, limit, share, share * low, high, f"On {on}, usually cheapest around {p['buy']:02d}:00 and dearest around {p['sell']:02d}:00, on {p['held']}% of those days.",
                    hours=[p["buy"], p["sell"], p["held"], h.get("peak", p["sell"])], group=p["group"], day=wd)
            break

        away = (other or {}).get(i)
        if away:
            sell = min(d["min"], usual)
            limit = net(sell, i, cat, cfg) / need
            n, cost = up_to(away, limit, share)
            if n: add("route", i, limit, n, cost, sell, f"Cheaper on {cfg['compare_with_house_name']} than on your own auction house.")

    by_product = defaultdict(list)
    for r in cat["recipes"]: by_product[r["product"]].append(r)
    dust = defaultdict(float)                     # share of each dust's daily sales already used by a better recipe
    for c in crafts:
        if c["verdict"] not in ("Craft", "Disenchant"): continue
        apart = c["verdict"] == "Disenchant"
        i, n = c["product"], 1 if c["transmute"] else max(1, round(c["daily"] * .2 / c["qty"]))
        if apart and dust[c["main"]]: n = int(c["daily"] * (.2 - dust[c["main"]]) / c["qty"])
        income = c["sell"] if apart else net(c["sell"], i, cat, cfg)                # a disenchant value is already after fees
        while n:                                  # bigger batches push ingredient prices up, so shrink until it pays
            parts = [analysis.cost_of(p["id"], p["n"] * n, books, cat["vendor"], by_product, (i,)) for p in c["parts"]]
            cost = sum(p[0] for p in parts) if all(parts) else None
            if cost and income * n * c["qty"] >= cost * need: break
            n = n * 2 // 3 if n > 1 else 0
        if n and apart:
            dust[c["main"]] += n * c["qty"] / c["daily"]
            add("disenchant", i, cost / n / c["qty"], n * c["qty"], cost, c["sell"], f"{label(c['prof'])}: {c['why']} Disenchanted beside the Arcane Salvager (+50% chance of an extra dust or essence). An average, so it evens out over several.", prof=c["prof"], mats=c.get("mats"))
        elif n: add("craft", i, cost / n / c["qty"], n * c["qty"], cost, c["sell"], f"{label(c['prof'])}: the ingredients cost less than the finished item sells for.", prof=c["prof"])
    # 214: gear listed under what disenchanting it gives beside the Arcane Salvager (after the cut, with the margin to spare).
    # Greens and blues that bind when equipped; no more of one dust than the market buys in a fifth of a day, shared with crafts.
    found, facts, gbooks = cat.get("gearfound") or {}, cat.get("item_facts") or {}, cat.get("gearbooks") or {}
    if found and facts:
        known = dict(cat)
        known["gear_facts"] = {**{int(k): v[:4] for k, v in facts.items() if v and v[2] in (2, 4)}, **cat.get("gear_facts", {})}
        for i in found:
            f = facts.get(str(i))
            if not f or f[4] == 1 or f[2] not in (2, 4) or f[0] not in (2, 3): continue
            apart = analysis.break_down(i, known, info, cfg)
            if not apart or apart["value"] <= 0: continue
            limit = apart["value"] / need
            daily = (info.get(apart["main"]) or {}).get("sold24") or 0
            most = int(max(0, .2 - dust[apart["main"]]) * daily / apart["per"]) if apart["per"] and daily else 0
            if most < 1: continue
            n, cost = up_to(gbooks.get(i) or [], limit, most)
            if not n: continue
            dust[apart["main"]] += n * apart["per"] / daily
            mats = [[m, round(ch * ((lo + hi) / 2 + (disenchant.SALVAGER if m in disenchant.DUSTS or m in disenchant.ESSENCES else 0)), 3)]
                    for m, ch, lo, hi in apart["parts"] if ch >= disenchant.DEPENDABLE]
            add("buyde", i, limit, n, cost, apart["value"], f"Listed under what disenchanting it gives beside the Arcane Salvager ({money(apart['value'])} on average, after the cut). "
                "An average, so it evens out over several.", mats=mats, quality=f[0], level=f[1])
    return sorted(out, key=lambda x: -x["profit"])


def score(record, chances, histories, now, cat, cfg):
    """Follows every call after it is made. A call wins if the item later sells while its cheapest price is at or
    above the target. When time runs out it is closed at whatever the price is then, good or bad. Scores cover the last four weeks."""
    record.setdefault("open", []); record.setdefault("done", []); still = []
    for c in record["open"]:
        rows = [r for r in histories.get(c["id"], []) if r[T] > c["ts"]]
        won = next((r for r in rows if r[QTY] and r[SOLD] and r[MIN] >= c["sell"]), None)
        late = next((r for r in rows if r[T] >= c["ts"] + HOLD[c["strat"]] * HOUR and r[QTY]), None)
        if won and (not late or won[T] <= late[T]): end, price = won[T], c["sell"]
        elif late: end, price = late[T], late[MIN]
        elif now > c["ts"] + HOLD[c["strat"]] * HOUR + 7 * DAY: continue                 # vanished from sale: can't judge
        else: still.append(c); continue
        record["done"].append({**c, "end": end, "ret": round((net(price, c["id"], cat, cfg) / max(1, c["cost"]) - 1) * 100, 1), "won": bool(won and end == won[T])})
    busy = {(c["strat"], c["id"]) for c in still} | {(c["strat"], c["id"]) for c in record["done"] if c["end"] > now - DAY}
    for c in chances:
        if c["strat"] in HOLD and (c["strat"], c["id"]) not in busy:
            still.append({k: c[k] for k in ("strat", "id", "cost", "sell")} | {"ts": now})
    record["open"], record["done"] = still, [c for c in record["done"] if c["ts"] > now - KEEP][-5000:]
    out = {}
    for s in HOLD:
        done = [c for c in record["done"] if c["strat"] == s]
        out[s] = dict(n=len(done), open=sum(c["strat"] == s for c in still), hit=round(100 * mean(c["won"] for c in done)) if done else None,
                      ret=round(mean(c["ret"] for c in done), 1) if done else None)
    return out
