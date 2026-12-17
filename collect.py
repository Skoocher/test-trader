"""Runs every hour: read the auction house, compare with last time, score the strategies, refresh the dashboard and addon."""
import json, os, shutil, sys
from tracker import addon, analysis, catalog, gear, movement, seed, strategies
from tracker.blizzard import ApiError, Blizzard
from tracker.store import Store, read, write

ROOT = os.path.dirname(os.path.abspath(__file__))
# Used when config.json is from an older version and lacks a setting.
DEFAULTS = dict(max_other_goods=500, deal_discount_percent=15, min_trade_margin_percent=10, deposit_percent_of_vendor_price=20,
                failed_posts_per_sale=.6, compare_with_house_id=116, compare_with_house_name="Blackwater", keep_hourly_days_other_goods=30,
                always_follow=["Ironweb Spider Silk"], ah_ledger_market="forever.pvp.horde.eu", starter_history=True, starter_history_items=600, professions=["alchemy", "leatherworking"])


def config():
    with open(os.path.join(ROOT, "config.json"), encoding="utf-8") as f: return {**DEFAULTS, **json.load(f)}


def summarise(store, cat, cfg, record, other=None, demo=False):
    now, books = store.state["ts"], movement.book(store.state["listings"])
    info, hours, histories = {}, {}, {}
    for i in cat["items"]:
        rows = store.items.get(i, {}).get("h")
        if not rows: continue
        histories[i] = rows
        info[i] = analysis.describe(rows, now)
        hours[i] = analysis.best_hours(rows, now, cfg["timezone"])
    crafts = analysis.crafting(cat, books, info, cfg)
    chances = strategies.find(cat, info, books, histories, crafts, other, now, cfg)
    score = strategies.score(record, chances, histories, now, cat, cfg)
    first = min((h["h"][0][0] for h in store.items.values() if h["h"]), default=now)
    return dict(updated=now, house=cfg["house_name"], ledger=cfg["ah_ledger_market"], tz=cfg["timezone"], cut=cfg["auction_house_cut_percent"], demo=demo,
                first=first, source=cat["source"], missing=cat["missing"], batch=cfg["crafts_per_batch"], other=cfg["compare_with_house_name"] if other else None,
                names={i: d["name"] for i, d in cat["items"].items()},
                items=[dict(id=i, name=cat["items"][i]["name"], cat=cat["items"][i]["cat"], vendor=cat["vendor"].get(i), timing=hours[i],
                            fee=round(analysis.fee(i, cat, cfg), 1), **d) for i, d in info.items()],
                chances=chances, score=score, crafts=crafts, depth=analysis.depth(cat, books, chances, crafts), vendor=cat["vendor"],
                recipes=[[r["product"], r["qty"], r["reagents"]] for r in cat["recipes"]], professions=cfg["professions"])


def publish(folder, summary):
    write(os.path.join(folder, "data", "summary.json"), summary)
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
    seed.run(store, cat, cfg, began)
    store.trim(cfg["keep_hourly_days"], cfg["timezone"], cfg["keep_hourly_days_other_goods"])
    summary = summarise(store, cat, cfg, record, other)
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
