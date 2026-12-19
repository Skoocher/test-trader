"""How many to list at once, for how long, and what listings that expire cost.

Only hours when your price would have been among the cheapest count as chances to sell. A batch is what sold within the listing
time nine times out of ten (or 19 in 20, or 4 in 5) from such an hour, counting a quarter of those sales as yours. The shortest
listing that sells the most for each hour it is up comes first, and never one whose lost deposit would cost more than a sale makes."""
SHARE = .25                                # as in timed.py: of everything sold at your price or above, what one seller can hope for

HOURS = (2, 8, 24)
PCT = {2: .05, 8: .20, 24: .60}            # the deposit, as a part of what a vendor pays, for each listing length
SURE = (.05, .10, .20)                     # 19 in 20, 9 in 10 and 4 in 5
NEAR = .95                                 # the cheapest is at least this close to your price: yours would be among the first bought
FLOOR = .2                                 # allow for at least one batch in five expiring, whatever the history says
_seen = {}


def deposit(vendor, hours, cfg): return vendor * PCT[hours] * cfg["deposit_percent_of_vendor_price"] / 20


def lots(past, price):
    """{hours: [19 in 20, 9 in 10, 4 in 5]}: how many of yours would have sold within that time, or None without enough history."""
    key = (id(past), past.start, past.n, price)
    if key in _seen: return _seen[key]
    c, out = past.above(price), {}
    starts = [k for k in range(past.n - HOURS[-1]) if past.at[k] and past.at[k] >= price * NEAR]
    if len(starts) >= 24:
        for h in HOURS:
            got = sorted((c[k + h] - c[k]) * SHARE for k in starts)
            out[h] = [int(got[int(q * (len(got) - 1))]) for q in SURE]
    if len(_seen) > 50000: _seen.clear()
    _seen[key] = out = out or None
    return out


def pick(table, vendor, cfg, per, sure=1):
    """(hours, batch) or None: the length that sells the most for each hour it is up; a longer one has to sell a tenth more an hour to be chosen."""
    best = None
    for h in HOURS:
        n = table[h][sure]
        if n >= 1 and deposit(vendor, h, cfg) <= per and (not best or n / h > best[1] / best[0] * 1.1): best = (h, n)
    return best


def after(past, price, i, cat, cfg, cost=0, sure=1):
    """What one sale really brings in, allowing for the deposits of listings that expire first:
    {after, allow, hours, batch, per_day}, or None if it can't be listed safely. per_day is how many a day batches like this sold. You list a batch whenever the price is right, and relist what is left."""
    table = lots(past, price)
    vendor, cut = cat.get("sells", {}).get(i, 0), 1 - cfg["auction_house_cut_percent"] / 100
    if not table: return None
    choice = pick(table, vendor, cfg, price * cut - (cost or 0), sure)
    if not choice: return None
    h, b = choice
    c, sold, lost, k = past.above(price), 0, 0, 0
    while k < past.n - h:
        if past.at[k] and past.at[k] >= price * NEAR:
            got = min(b, (c[k + h] - c[k]) * SHARE); sold += got; lost += b - got; k += h
        else: k += 1
    if sold <= 0: return None
    allow = deposit(vendor, h, cfg) * max(lost / sold, FLOOR)                  # real life is messier than the history: never less than the floor
    return dict(after=price * cut - allow, allow=round(allow, 1), hours=h, batch=b, per_day=sold / (past.n / 24))     # per_day: what batches like this sold


def table_for(past):
    """For the addon: [[price, [2 hours], [8 hours], [24 hours]], ...] at two prices, cheapest first."""
    prices = past.ok and past.day >= 5 and past.spread([.6, .85])
    out = []
    for p in sorted(set(prices or ())):
        t = lots(past, p)
        if t: out.append([p, *(t[h] for h in HOURS)])
    return out or None
