"""What is worth crafting to sell, and whether to list it straight away or hold it.

"Now" needs today's price to pay after the cut and to normally sell within a day; below its usual price it says so. "Hold" needs a
price it usually reaches within three days or a week. Cooldown crafts (transmutes) can wait: 60% within a day will do, or today's
price within 3 days. Each row says whether the standard settings would show it (std); looser ones go down to the export floors."""
from collections import defaultdict
from .analysis import cost_of
from .strategies import net, sells_enough
from .timed import LIKELY, chance

UNDER = .95            # further below its usual price than this, it isn't listed now, however cheap it was to make


def days_text(n): return {1: "a day", 3: "3 days", 7: "a week"}[n]


def coins(c):
    g, s, k = c // 10000, c // 100 % 100, c % 100
    return " ".join(x for x in (g and f"{g}g", s and f"{s}s", (k or not (g or s)) and f"{k}c") if x)


def find(cat, info, books, pasts, cfg):
    from . import listing
    by_product = defaultdict(list)
    for r in cat["recipes"]: by_product[r["product"]].append(r)
    out = {}
    floor = cfg.get("export_chance_percent", 70) / 100
    margin_floor = min(cfg["min_craft_margin_percent"], cfg.get("export_margin_percent", cfg["min_craft_margin_percent"]))
    least = min(cfg["min_chance_profit_copper"], cfg.get("export_profit_copper", cfg["min_chance_profit_copper"]))
    for r in cat["recipes"]:
        i = r["product"]; d, past = info.get(i), pasts.get(i)
        if i in cat.get("plain", ()) or i in cat["vendor"] or not d or not d.get("min") or not past or not past.ok: continue
        usual, prices = d["typical"], past.spread([.5, .6, .7, .8])
        if not usual or not prices or not sells_enough(usual, past.day, cfg): continue
        price = d["min"]; best = None

        def cost(crafts):
            parts = [cost_of(x, q * crafts, books, cat["vendor"], by_product, (i,)) for x, q in r["reagents"]]
            return sum(p[0] for p in parts) / (crafts * r["qty"]) if all(parts) else None

        # What the ingredients of one usually come to, to say whether they are cheap today.
        normal = [cat["vendor"].get(x) or (info.get(x) or {}).get("typical") for x, _ in r["reagents"]]
        normal = sum(p * q for p, (_, q) in zip(normal, r["reagents"])) / r["qty"] if all(normal) else None
        options = [(1, price - 1, price)]                                   # today's price: shown if it pays, with a note when under usual
        if r["transmute"]: options.append((3, price - 1, price))             # a cooldown craft can wait a few days at today's price
        options += [(days, p - 1, price) for days in (3, 7) for p in sorted(set(prices)) if p - 1 >= price * 1.08]
        # Dearer today than it usually sells for: also judge listing at the highest prices it has really sold well at. Listed there,
        # yours is the cheapest, so it is judged from the hours when the price was about that.
        options += [(days, p - 1, p) for p in sorted(set(prices))[-2:] if p - 1 < price * .97 for days in (1, 3)]
        for days, sell, start in options:
            if best and days > best[1] and sell < best[2] * 1.05 and sell >= price - 1: continue      # no point waiting longer for the same price
            found = chance(past, start, sell, days, floor=start * .9 if days == 1 else 0)
            if not found: continue
            lot = listing.after(past, sell, i, cat, cfg)                          # in cautious batches, how many really sell in time
            if not lot or lot["after"] <= cat.get("sells", {}).get(i, 0): continue    # can't be listed safely, or a vendor pays more
            units = min(found[3], max(1, int(past.day * days * .05)), max(1, int(lot["per_day"] * days)))
            crafts = 1 if r["transmute"] else max(1, units // r["qty"])
            after = lot["after"]
            while crafts:                                        # bigger batches push ingredient prices up, so shrink until it pays
                each = cost(crafts)
                if each and after >= each * (1 + margin_floor / 100) and each * crafts * r["qty"] <= max(cfg["max_timed_spend_copper"], each * r["qty"]): break
                crafts = crafts * 2 // 3 if crafts > 1 else 0
            if not crafts: continue
            units = crafts * r["qty"]; odds, hits, cases, _ = chance(past, start, sell, days, units, start * .9 if days == 1 else 0)
            if listing.deposit(cat.get("sells", {}).get(i, 0), lot["hours"], cfg) > sell * (1 - cfg["auction_house_cut_percent"] / 100) - each: continue   # an expiry would cost more than a sale makes
            profit = (after - each) * units
            if odds < floor or profit < least: continue
            bar = cfg.get("cooldown_chance_percent", 60) / 100 if r["transmute"] and days == 1 else LIKELY
            std = odds >= bar and profit >= cfg["min_chance_profit_copper"] and after >= each * (1 + cfg["min_craft_margin_percent"] / 100)
            # Waiting has to be clearly better than selling today, so each extra day costs a little.
            worth = (odds * after + (1 - odds) * net(min(price, usual) * .85, i, cat, cfg) - each) * units * {1: 1, 3: .9, 7: .75}[days]
            if not best or (std, worth) > (best[9], best[0]): best = (worth, days, sell, units, each, profit, round(100 * hits / cases), cases, lot, std, round(100 * odds), round(100 * getattr(odds, "model", odds)))
        if not best or best[0] <= 0: continue
        _, days, sell, units, each, profit, hit, cases, lot, std, odds, model = best
        gap = round((price / usual - 1) * 100)
        now_text = "around its usual price" if abs(gap) < 3 else f"{abs(gap)}% {'above' if gap > 0 else 'under'} its usual price"
        if sell < price - 1: why = (f"The price is high today ({abs(gap)}% above usual). Listing at {coins(sell)} still pays {coins(round(profit / units))} each, and at that price it sells within "
                                    f"{days_text(days)} about {odds}% of the time.")
        elif days == 1: why = f"List it now: it is {now_text}{', but it still pays at today' + chr(39) + 's price' if gap <= -5 else ''}, and it sells within a day about {odds}% of the time."
        elif r["transmute"] and sell == price - 1: why = f"A cooldown craft: list it at today's price and give it up to 3 days. It is {now_text}, and it sells within 3 days about {odds}% of the time."
        else: why = f"Make it now but hold it: it is {now_text}. It reaches a better price within {days_text(days)} about {odds}% of the time."
        if normal and each <= normal * .95: why += f" Ingredients are {round((1 - each / normal) * 100)}% cheaper than usual."
        elif normal and each >= normal * 1.1: why += f" Ingredients are {round((each / normal - 1) * 100)}% dearer than usual."
        row = dict(id=i, prof=r.get("prof", "alchemy"), skill=(r.get("learn") or {}).get("skill") or 0, makes=r["qty"], units=units, cost=max(1, round(each)), sell=sell, days=days,
                   when="now" if days == 1 else "hold", each=round(profit / units), profit=round(profit), hit=hit, cases=cases, slow=bool(r["transmute"]), why=why,
                   allow=lot["allow"], hours=lot["hours"], batch=lot["batch"], std=std, odds=odds, model=model, margin=round((lot["after"] / each - 1) * 100))
        if i not in out or (row["std"], row["profit"]) > (out[i]["std"], out[i]["profit"]): out[i] = row
    return sorted(out.values(), key=lambda c: -c["profit"])


def sometimes(r, pasts, cat, cfg, days=14, cache=None):
    """On how many of the last 14 days one craft would have paid at that day's middle prices, which weekday it mostly was,
    and the profit a craft on a typical good day. None without enough history."""
    from datetime import datetime
    from zoneinfo import ZoneInfo
    cache = {} if cache is None else cache

    def daily(i):
        if i not in cache:
            p = pasts.get(i)
            if not p or not p.ok: cache[i] = None
            else:
                out = []
                for d in range(days, 0, -1):
                    hrs = sorted(x for x in p.price[len(p.price) - d * 24: len(p.price) - (d - 1) * 24] if x)
                    out.append(hrs[len(hrs) // 2] if hrs else None)
                cache[i] = out
        return cache[i]

    prod = daily(r["product"])
    if not prod: return None
    parts = []
    for x, q in r["reagents"]:
        v = cat["vendor"].get(x)
        if v: parts.append(([v] * days, q)); continue
        d = daily(x)
        if not d: return None
        parts.append((d, q))
    cut, margin = 1 - cfg["auction_house_cut_percent"] / 100, cfg["min_craft_margin_percent"] / 100
    good, weekdays = [], []
    p = pasts[r["product"]]
    tz = ZoneInfo(cfg.get("timezone") or "UTC")
    for k in range(days):
        if prod[k] is None or any(pp[k] is None for pp, _ in parts): continue
        cost = sum(pp[k] * q for pp, q in parts)
        value = prod[k] * cut * r["qty"]
        if value - cost > 0 and value >= cost * (1 + margin):
            good.append(value - cost)
            ts = p.start + (p.n - (days - k) * 24 + 12) * 3600
            weekdays.append(datetime.fromtimestamp(ts, tz).weekday())
    if not good: return dict(days=0, of=days, good=0, weekday=-1)
    good.sort()
    common = max(set(weekdays), key=weekdays.count)
    return dict(days=len(good), of=days, good=round(good[len(good) // 2]), weekday=common if weekdays.count(common) >= 2 else -1)


def learnbook(cat, pasts, made, cfg):
    """For the Recipes page: recipes worth making today or on 2 or more of the last 14 days, with where to get each one
    (vendor and its price, the cheapest copy on the auction house, or a drop, quest or trainer)."""
    now = {c["id"] for c in made}
    out, cache = {}, {}
    names = cat.get("names", {})
    for r in cat["recipes"]:
        i, l = r["product"], r.get("learn") or {}
        if i in out or i in cat["vendor"] or i in cat.get("plain", ()): continue
        s = sometimes(r, pasts, cat, cfg, cache=cache)
        if i not in now and not (s and s["days"] >= 2): continue
        s = s or dict(days=0, of=14, good=0, weekday=-1)
        item = l.get("name") or next((names.get(x) for x in l.get("items") or [] if names.get(x)), None)
        out[i] = dict(source=l.get("from") or "Unknown", info=l.get("info") or "", cost=l.get("cost") or 0, auction=l.get("auction") or 0, prof=r.get("prof", "alchemy"),
                      skill=l.get("skill") or 0, item=item, **s)
    return out
