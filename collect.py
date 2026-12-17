"""Runs every hour: read the auction house, compare with last time, score the strategies, refresh the dashboard and addon."""
import json, os, shutil, sys
from tracker import addon, analysis, catalog, daily, gear, movement, seed, strategies, timed
from tracker.blizzard import ApiError, Blizzard
from tracker.store import Store, read, write


def ladder(levels, most):
    """The cheapest price levels as [price, units], same prices added together."""
    out = []
    for price, qty in levels:
        if out and out[-1][0] == price: out[-1][1] += qty
        elif len(out) < most: out.append([price, qty])
        else: break
    return out


ROOT = os.path.dirname(os.path.abspath(__file__))
# Used when config.json is from an older version and lacks a setting.
DEFAULTS = dict(max_other_goods=500, deal_discount_percent=15, min_trade_margin_percent=10, deposit_percent_of_vendor_price=20,
                failed_posts_per_sale=.6, compare_with_house_id=116, compare_with_house_name="Blackwater",
                always_follow=["Ironweb Spider Silk"], ah_ledger_market="forever.pvp.horde.eu", follow_all_materials=True, starter_history=True, min_chance_profit_copper=5000, crafting="all",
                min_timed_profit_copper=3000, min_timed_margin_percent=5, max_timed_spend_copper=500000)


def config():
    with open(os.path.join(ROOT, "config.json"), encoding="utf-8") as f: c = {**DEFAULTS, **json.load(f)}
    c["professions"] = list(catalog.PROFESSIONS) if c["crafting"] == "all" else [p for p in c["crafting"] if p in catalog.PROFESSIONS]
    return c


def summarise(store, cat, cfg, record, other=None, demo=False, rates=None):
    now, books = store.state["ts"], movement.book(store.state["listings"])
    info, hours, histories = {}, {}, {}
    for i in cat["items"]:
        rows = store.items.get(i, {}).get("h")
        if not rows: continue
        histories[i] = rows
        info[i] = analysis.describe(rows, now, store.items[i]["d"], (rates or {}).get(str(i)))
        hours[i] = analysis.best_hours(rows, now, cfg["timezone"])
    market = analysis.market_hours(hours)
    crafts = analysis.crafting(cat, books, info, cfg)
    chances = strategies.find(cat, info, books, histories, crafts, other, now, cfg)
    score = strategies.score(record, chances, histories, now, cat, cfg)
    pasts = timed.ready(histories, now)
    calls = timed.find(cat, info, books, pasts, now, cfg)
    practice = timed.score(record, calls, histories, now, cat, cfg)
    first = min((h["h"][0][0] for h in store.items.values() if h["h"]), default=now)
    return dict(updated=now, house=cfg["house_name"], ledger=cfg["ah_ledger_market"], tz=cfg["timezone"], cut=cfg["auction_house_cut_percent"], demo=demo,
                first=first, source=cat["source"], missing=cat["missing"], batch=cfg["crafts_per_batch"], other=cfg["compare_with_house_name"] if other else None,
                names={i: d["name"] for i, d in cat["items"].items()}, filled=any(h["d"] for h in store.items.values()),
                items=[dict(id=i, name=cat["items"][i]["name"], cat=cat["items"][i]["cat"], vendor=cat["vendor"].get(i), timing=hours[i],
                            fee=round(analysis.fee(i, cat, cfg), 1), band=timed.band(pasts[i]), **d) for i, d in info.items()],
                books={i: ladder(books.get(i, ()), 8) for i in info},
                chances=chances, score=score, timed=calls, practice=practice, crafts=crafts, depth=analysis.depth(cat, books, chances, crafts), vendor=cat["vendor"],
                recipes=[[r["product"], r["qty"], r["reagents"]] for r in cat["recipes"]],
                makes=[[r["product"], r["qty"], r.get("prof", "alchemy"), (r.get("learn") or {}).get("skill") or 0, int(r["transmute"]), r["reagents"]] for r in cat["recipes"]], professions=cfg["professions"], market=market,
                rules=dict(deal=cfg["deal_discount_percent"], margin=cfg["min_trade_margin_percent"], least=cfg["min_chance_profit_copper"],
                           fee=cfg["deposit_percent_of_vendor_price"] / 100 * cfg["failed_posts_per_sale"]),
                pays={i: v for i, v in cat.get("sells", {}).items() if i in info})


def publish(folder, summary):
    write(os.path.join(folder, "data", "summary.json"), {k: v for k, v in summary.items() if k not in ("books", "makes")})
    shutil.copy(os.path.join(ROOT, "web", "index.html"), os.path.join(folder, "index.html"))
    owner, _, repo = os.environ.get("GITHUB_REPOSITORY", "").partition("/")
    url = "" if not repo else f"https://{owner.lower()}.github.io/" + ("" if repo.lower() == owner.lower() + ".github.io" else repo + "/")
    addon.build(os.path.join(ROOT, "addon", addon.NAME), os.path.join(folder, "addon"), summary, url)


def main(folder="site"):
    cfg = config()
    cid, secret = os.environ.get("BNET_CLIENT_ID", "").strip(), os.environ.get("BNET_CLIENT_SECRET", "").strip()
    if not cid or not secret:
        sys.exit("Missing API keys: add BNET_CLIENT_ID and BNET_CLIENT_SECRET as repository secrets.")
    data = os.path.join(folder, "data"); os.makedirs(data, exist_ok=True)
    try:
        api = Blizzard(cid, secret, cfg["region"])
        ts, raw = api.snapshot(cfg["ruleset_id"], cfg["house_id"])
    except ApiError as e:
        if e.status in (0, 408, 429) or e.status >= 500:      # a blip or maintenance: try again next time
            print(f"::warning::Blizzard is unavailable, nothing changed: {e}"); return False
        sys.exit(f"Stopped without changing anything: {e}")
    store = Store(data)
    if ts <= store.state["ts"]:
        print("No new snapshot from Blizzard yet."); return False
    cat = catalog.widen(catalog.load(cfg, os.path.join(data, "catalog.json")), raw, store.state.get("known", []), cfg)
    cur = movement.parse(raw, cat["items"])
    if not cur: sys.exit("None of the tracked items were found in the auction house data; nothing saved.")
    other = None
    if cfg["compare_with_house_id"]:
        try:
            when, away = api.snapshot(cfg["ruleset_id"], cfg["compare_with_house_id"])
            if abs(when - ts) <= 2 * 3600: other = movement.book(movement.parse(away, cat["items"]))
        except ApiError as e:
            print(f"Skipped the {cfg['compare_with_house_name']} comparison this time: {e}")
    record = read(os.path.join(data, "record.json"), {})
    store.add(ts, cur, cat)
    began = read(os.path.join(data, "seed.json"), {})
    store.trim()                                              # clears sales judged over too long a gap, so they can be filled in
    seed.run(store, cat, cfg, began)
    bulk = began.setdefault("daily", {})
    if cfg["use_umbral_market_for_names_and_recipes"]: daily.run(store, cat, cfg, bulk)
    store.trim()
    summary = summarise(store, cat, cfg, record, other, rates=bulk.get("rates"))
    summary["seed"] = dict(done=len(began.get("done", [])), total=began.get("total", 0), off=began.get("off"))
    past = read(os.path.join(data, "gear-history.json"), {})
    wares = gear.build(cat, raw, past, ts)
    store.save(); write(os.path.join(data, "record.json"), record)
    write(os.path.join(data, "seed.json"), began)
    write(os.path.join(data, "gear-history.json"), past); write(os.path.join(data, "gear.json"), wares)
    publish(folder, summary)
    print(f"Followed {len(cur):,} of {len(raw):,} listings across {len(summary['items'])} items; {len(summary['chances'])} chances. "
          f"Gear: {len(wares['items'])} for sale, {len(wares['crafts'])} recipes. Recipes: {cat['source']}. Unidentified items: {len(cat['missing'])}.")
    return True


if __name__ == "__main__":
    changed = main()
    if os.environ.get("GITHUB_OUTPUT"):
        with open(os.environ["GITHUB_OUTPUT"], "a") as f: f.write(f"changed={'true' if changed else 'false'}\n")
