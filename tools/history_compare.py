"""One-off: the candidates from compare.json, checked against a month of history on each house (auctionhouse.tk.gg's open
API, the same Blizzard snapshots). For each item and day: the source's cheapest, the destination's cheapest and how many
sold there. Reports items where the split-through-Blackwater gap held on most days and the destination really sells.
Also buying on Blackwater to sell on the Horde house. Nothing is kept: results go to the job log only."""
import json, os, sys, time
from statistics import median
sys.path.insert(0, os.path.join(os.path.dirname(__file__), ".."))
from tracker.blizzard import ApiError, request
from tracker import seed

cfg = json.load(open(os.path.join(os.path.dirname(__file__), "..", "config.json")))
cmp = json.load(open("compare.json"))
H, A, B = cfg["house_id"], 110, 116
for hid, nm in (cmp.get("houses") or {}).items():
    n = (nm or "").lower()
    if "alliance" in n: A = int(hid)
    if "blackwater" in n: B = int(hid)
names = {r["id"]: r["name"] for r in cmp["rows"]}
cands = []
for r in cmp["rows"][:140]:
    if r["id"] not in cands: cands.append(r["id"])
cutoff = time.time() - 30 * 86400

def days(house, i):
    """{day: (cheapest, sold that day)} from a month of hourly history."""
    try: ans, _ = request(f"{seed.SITE}/api/m/{cfg['region']}-2-{house}/item/{i}?hours=720", tries=2, timeout=40)
    except ApiError as e: return {} if e.status == 404 else None
    try: hourly, _ = seed.convert(ans, cfg["region"], house)
    except seed.Unusable: return {}
    out = {}
    for r in hourly:
        if r[0] < cutoff: continue
        d = r[0] // 86400
        lo, sold = out.get(d, (None, 0))
        if r[1]: lo = r[1] if lo is None else min(lo, r[1])
        out[d] = (lo, sold + (r[6] or 0))
    return out

def g(c): c = int(c); return f"{c // 10000}g {c // 100 % 100}s" if c >= 10000 else f"{c // 100}s {c % 100}c"
results, direct = [], []
for k, i in enumerate(cands):
    if k: time.sleep(1.5)
    h, a = days(H, i), days(A, i)
    time.sleep(1.5)
    b = days(B, i)
    if h is None or a is None: print("History paused: the site isn't answering"); break
    for label, src, dst in (("Alliance → Horde", a, h), ("Horde → Alliance", h, a)):
        both = [d for d in src if d in dst and src[d][0] and dst[d][0]]
        if len(both) < 10: continue
        good, profit, sells = 0, [], []
        for d in both:
            c, v = src[d][0], dst[d][0]
            p = (0.95 * v + c) / 1.85
            each = 0.85 * p - c
            if v >= c * 1.24 and each > 0: good += 1; profit.append(each)
            sells.append(dst[d][1])
        rate = median(sells) if sells else 0
        if good / len(both) >= .7 and rate >= 1:
            results.append(dict(dir=label, id=i, name=names.get(i, i), days=len(both), held=good, each=median(profit), sold=rate,
                                src=median(src[d][0] for d in both), dst=median(dst[d][0] for d in both)))
    if b and h:                                                       # buy on Blackwater, sell on the Horde house
        both = [d for d in b if d in h and b[d][0] and h[d][0]]
        if len(both) >= 10:
            gains = [0.95 * h[d][0] - b[d][0] for d in both]
            good = sum(1 for x in gains if x > b[both[0]][0] * .10)
            rate = median(h[d][1] for d in both)
            if good / len(both) >= .7 and rate >= 1:
                direct.append(dict(id=i, name=names.get(i, i), days=len(both), held=good, each=median(gains), sold=rate,
                                   src=median(b[d][0] for d in both), dst=median(h[d][0] for d in both)))
results.sort(key=lambda r: -r["each"] * min(r["sold"], 5)); direct.sort(key=lambda r: -r["each"] * min(r["sold"], 5))
lines = [f"## Checked against a month of history ({len(cands)} candidates)", "", "### Split through Blackwater with an Alliance friend (gap beat the costs on 70%+ of days, and it sells there)",
         "| Direction | Item | Days seen | Days it held | Usual buy | Usual sell there | Each of you per unit | Sold a day there |", "|---|---|---|---|---|---|---|---|"]
lines += [f"| {r['dir']} | {r['name']} | {r['days']} | {r['held']} | {g(r['src'])} | {g(r['dst'])} | {g(r['each'])} | {r['sold']:.0f} |" for r in results[:40]]
lines += ["", "### Buy on Blackwater, sell on the Horde house (no friend needed)", "| Item | Days seen | Days it paid 10%+ | Usual on Blackwater | Usual on Horde | Profit each | Sold a day (Horde) |", "|---|---|---|---|---|---|---|"]
lines += [f"| {r['name']} | {r['days']} | {r['held']} | {g(r['src'])} | {g(r['dst'])} | {g(r['each'])} | {r['sold']:.0f} |" for r in direct[:30]]
open(os.environ.get("GITHUB_STEP_SUMMARY", "summary.md"), "a").write("\n".join(lines) + "\n")
print("\n".join(lines))
