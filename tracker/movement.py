"""Compares two hourly snapshots, listing by listing, and works out what happened.

A listing is [item_id, unit_price, quantity, time_left], keyed by Blizzard's auction ID.
"""
from collections import defaultdict

# The least time a listing can still have left, in seconds, for each Blizzard time_left value.
AT_LEAST = {"SHORT": 0, "MEDIUM": 1800, "LONG": 7200, "VERY_LONG": 43200}
MAX_GAP = 6900             # just under two hours. Beyond it most listings could have run out by themselves, so sales are unknown, not zero
REPOST_FLOOR = 0.85       # a repost is usually a small undercut, not a huge drop


def parse(raw, wanted):
    out = {}
    for a in raw:
        item = (a.get("item") or {}).get("id")
        if item not in wanted:
            continue
        qty = int(a.get("quantity") or 1)
        price = a.get("unit_price")
        if price is None and a.get("buyout"):
            price = round(a["buyout"] / qty)
        if not price or qty < 1:      # bid-only listings have no buy price
            continue
        out[str(a["id"])] = [item, int(price), qty, a.get("time_left") or "SHORT"]
    return out


def compare(prev, cur, gap):
    """item id -> {sold, added, cancelled, expired} in units, or None if it can't be estimated."""
    if gap <= 0 or gap > MAX_GAP:
        return None
    res = defaultdict(lambda: dict(sold=0, added=0, cancelled=0, expired=0))
    gone, fresh, staying = defaultdict(list), defaultdict(list), {}

    for aid, (item, price, qty, left) in prev.items():
        now = cur.get(aid)
        if now is None:
            gone[item].append((price, qty, left))
            continue
        if now[2] < qty:                       # part of the stack was bought: certain sale
            res[item]["sold"] += qty - now[2]
        else:                                  # untouched by buyers
            staying[item] = min(staying.get(item, price), price)
    for aid, (item, price, qty, _) in cur.items():
        if aid not in prev:
            fresh[item].append((price, qty))

    for item, listings in gone.items():
        new = sorted(fresh.get(item, []))
        for price, qty, left in sorted(listings):
            # Same quantity back at a slightly lower price: the seller reposted to undercut.
            match = next((f for f in new if f[1] == qty and price * REPOST_FLOOR <= f[0] < price), None)
            cheaper_left = item in staying and staying[item] < price
            if AT_LEAST.get(left, 0) < gap:
                # It could have run out of time. Only a listing that buyers had reached counts as sold.
                kind = "expired"
            elif cheaper_left:
                kind = "cancelled"             # buyers would have taken the cheaper one first
            elif match:
                kind = "cancelled"
            else:
                kind = "sold"
            if kind != "sold" and match:
                new.remove(match)              # a repost is not new supply
            res[item][kind] += qty
        fresh[item] = new
    for item, new in fresh.items():
        n = sum(q for _, q in new)
        if n:
            res[item]["added"] += n
    return dict(res)


def book(listings):
    """item id -> [(unit price, quantity)] cheapest first."""
    b = defaultdict(list)
    for item, price, qty, _ in listings.values():
        b[item].append((price, qty))
    return {k: sorted(v) for k, v in b.items()}


def price_at(levels, share):
    """The unit price reached after buying this share of everything listed."""
    target, seen = sum(q for _, q in levels) * share, 0
    for price, qty in levels:
        seen += qty
        if seen >= target:
            return price
    return levels[-1][0]


def stats(levels):
    """cheapest, low (10% of stock is at or below it, so one odd listing can't move it), median, units, listings"""
    return [levels[0][0], price_at(levels, .10), price_at(levels, .50), sum(q for _, q in levels), len(levels)]
