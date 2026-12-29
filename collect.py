"""Runs every hour: read the auction house, compare with last time, score the strategies, refresh the dashboard and addon."""
import copy, json, os, shutil, sys, time, zlib
from tracker import addon, analysis, calibrate, catalog, daily, gather, gear, listing, news, movement, seed, strategies, timed, workshop
from tracker import events as calendar
from tracker import iteminfo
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
                min_timed_profit_copper=3000, min_timed_margin_percent=5, max_timed_spend_copper=500000,
                blizzard_news=True, cheap_item_copper=2000, min_sales_per_day_cheap=50, min_sales_per_day=10,
                weekly_reset=[2, 4], raid_openings=[],
                cooldown_chance_percent=60,                                  # cooldown crafts (transmutes) need this chance of selling within a day
                export_chance_percent=50, export_margin_percent=3, export_profit_copper=1000)   # looser floors: the addon and dashboard apply your own thresholds                        # weekly reset: weekday (Monday 0) and hour in UTC, Wednesday 04:00 in Europe


def config():
    with open(os.path.join(ROOT, "config.json"), encoding="utf-8") as f: c = {**DEFAULTS, **json.load(f)}
    c["professions"] = list(catalog.PROFESSIONS) if c["crafting"] == "all" else [p for p in c["crafting"] if p in catalog.PROFESSIONS]
    return c


def summarise(store, cat, cfg, record, other=None, demo=False, rates=None, told=None):
    now, books = store.state["ts"], movement.book(store.state["listings"])
    info, hours, histories, full = {}, {}, {}, {}
    cat["plain"] = catalog.plain_gear(cat)
    stop = {i: p for i, p in news.paused(told, now, cat["recipes"]).items() if p[1] > now}
    for i in cat["items"]:
        rows = full[i] = store.items.get(i, {}).get("h")
        if not rows: continue
        daily_rows, since = store.items[i]["d"], (stop.get(i) or (None,))[0]
        info[i] = analysis.describe(rows, now, daily_rows, (rates or {}).get(str(i)))
        after = [r for r in rows if since and r[0] >= since]
        if after:                                                          # Blizzard changed how many there are: older prices no longer apply
            if after[-1][0] - after[0][0] >= 3 * 86400: info[i] = analysis.describe(after, now, (), (rates or {}).get(str(i)))
            else:                                                          # too few days to judge: the usual price is what it has been since
                seen = sorted(r[1] for r in after if r[1])
                if seen: info[i]["typical"] = seen[len(seen) // 2]
            rows = after
        histories[i] = rows
        hours[i] = analysis.best_hours(rows, now, cfg["timezone"])
    market = analysis.market_hours(hours)
    hist = {i: line for i, rows in full.items() if rows and (info.get(i, {}).get("sold24") or 0) > 0 for line in [analysis.history_line(rows, now)] if line}   # 155: in game
    used = {i for r in cat["recipes"] for i, _ in r["reagents"]}                    # ingredients: when each is usually cheapest, for the watch list
    cheap = {i: c for i in used if i in histories for c in [analysis.cheap_times(histories[i], now, cfg["timezone"])] if c}
    supply = {i: e["ts"] for e in sorted((told or {}).get("entries", []), key=lambda e: e["ts"]) if e.get("way") == "more" and not e.get("ptr") and now - e["ts"] <= news.ADVICE for i in e["ids"]}
    cat["relist"] = analysis.relist_rates(full, now, cfg["failed_posts_per_sale"])          # 171: each item's own relists
    crafts = analysis.crafting(cat, books, info, cfg)
    chances = [c for c in strategies.find(cat, info, books, histories, crafts, other, now, cfg, hours) if not (c["strat"] in ("deal", "trend", "timing", "gap", "cycle") and c["id"] in stop)
               and not (c["strat"] in ("deal", "trend", "timing", "gap", "route", "cycle") and strategies.net(c["sell"], c["id"], cat, cfg) <= cat.get("sells", {}).get(c["id"], 0))]   # a vendor pays more
    full = {i: h for i, h in full.items() if h}
    score = strategies.score(record, chances, full, now, cat, cfg)
    timed.CAL.clear(); timed.CAL.update(calibrate.refresh(record, full, now))      # chances corrected to what really happened
    pasts = timed.ready(histories, now)
    calls = [c for c in timed.find(cat, info, books, pasts, now, cfg) if c["id"] not in stop]
    for i in {c["id"] for c in calls} | {c["id"] for c in chances}:                  # and for everything to trade: its cheap and dear days, for the Trades page
        if i not in cheap and i in histories:
            c = analysis.cheap_times(histories[i], now, cfg["timezone"])
            if c.get("week"): cheap[i] = {k: v for k, v in c.items() if k not in ("hour", "hbest", "days", "hhits")}
    practice = timed.score(record, [c for c in calls if c["std"]], full, now, cat, cfg)      # practice follows only what the standard settings would suggest
    timed.score(record, calls, full, now, cat, cfg, "checked")                               # every suggestion, to check the chances against later
    weekly = timed.weekly_cycles(full, info, now, cfg["timezone"], since=now - 35 * 86400)   # 159: the same cheap and dear weekday every week
    timed.seed_cycles(record, weekly, full, cfg["timezone"], now)
    timed.missed_cycles(record, weekly, full, info, now, cfg["timezone"], cfg["auction_house_cut_percent"] / 100, cfg["min_trade_margin_percent"])   # 175
    timed.migrate_verdicts(record); timed.seed_chances(record, full, info, now)                # 161, 162
    honest = timed.honest(record, [c for c in calls if c["std"]] + timed.cycle_calls(weekly, info, now, cfg["timezone"], cfg["auction_house_cut_percent"] / 100, cfg["min_trade_margin_percent"]) + timed.chance_calls(chances, now, cfg["timezone"]), full, now, cat, cfg)   # 153, 161: every kind judged the way a real trade goes
    good = timed.proven(record, now, cfg["min_trade_margin_percent"])                         # 154, 162, 172: only what has paid, by more than the margin
    none = dict(state=2, why="no practice record yet", n=0, won=0, ret=0, tight=False, risky=False)
    for c in calls: e = good.get((c["days"], c["id"]), none); c["proven"], c["why_proven"] = e["state"], e["why"]
    for i, c in weekly.items(): e = good.get(("w", i), none); c["proven"], c["why"] = e["state"], e["why"]
    evidence = {f"{k}:{i}": e for (k, i), e in good.items() if i in info}
    calendar.learn(record, full, now, cfg["auction_house_cut_percent"] / 100, {i: d.get("sold24") for i, d in info.items()})     # 173
    evplans = {k: [p for p in ps if p[0] in info] for k, ps in calendar.plans(record, now).items()}
    made = [c for c in workshop.find(cat, info, books, pasts, cfg) if c["id"] not in stop]
    lots = {i: t for i, p in pasts.items() if i in info and (info[i].get("sold24") or 0) >= 5 for t in [listing.table_for(p)] if t}     # batch sizes for the Sell panel
    made_score = timed.score(record, [c for c in made if c["std"]], full, now, cat, cfg, "crafted")
    first = min((h["h"][0][0] for h in store.items.values() if h["h"]), default=now)
    return dict(updated=now, house=cfg["house_name"], ledger=cfg["ah_ledger_market"], tz=cfg["timezone"], cut=cfg["auction_house_cut_percent"], demo=demo,
                first=first, source=cat["source"], missing=cat["missing"], batch=cfg["crafts_per_batch"], other=cfg["compare_with_house_name"] if other else None,
                gather=gather.load({i: d["name"] for i, d in cat["items"].items()}),
                names={i: d["name"] for i, d in cat["items"].items()}, filled=any(h["d"] for h in store.items.values()),
                items=[dict(id=i, name=cat["items"][i]["name"], cat=cat["items"][i]["cat"], vendor=cat["vendor"].get(i), timing=hours[i],
                            fee=round(analysis.fee(i, cat, cfg), 1), band=timed.band(pasts[i]), hold=d["min"] and timed.better_later(pasts[i], d["min"]) or None, **d) for i, d in info.items()],
                books={i: ladder(books.get(i, ()), 8) for i in info},
                ladders={i: ladder(books.get(i, ()), 8) for i in {c["id"] for c in calls + made + chances}},          # for the dashboard's "How many" boxes
                chances=chances, score=score, timed=calls, practice=practice, honest=honest, hist=hist, weekly=weekly, evidence=evidence, relist={i: r for i, r in cat["relist"].items() if i in info}, workshop=made, made_score=made_score, learnbook=workshop.learnbook(cat, pasts, made, cfg), crafts=crafts, depth=analysis.depth(cat, books, chances, crafts), vendor=cat["vendor"],
                recipes=[[r["product"], r["qty"], r["reagents"]] for r in cat["recipes"]],
                makes=[[r["product"], r["qty"], r.get("prof", "alchemy"), (r.get("learn") or {}).get("skill") or 0, int(r["transmute"]), r["reagents"]] for r in cat["recipes"]], professions=cfg["professions"], market=market,
                plain=sorted(i for i in cat["plain"] if i in info), rules=dict(deal=cfg["deal_discount_percent"], margin=cfg["min_trade_margin_percent"], least=cfg["min_chance_profit_copper"], cheap=cfg["cheap_item_copper"], busy=cfg["min_sales_per_day_cheap"], slow=cfg["min_sales_per_day"],
                           fee=cfg["deposit_percent_of_vendor_price"] / 100 * cfg["failed_posts_per_sale"]),
                pays={i: v for i, v in cat.get("sells", {}).items() if i in info},
                news=news.measure(told, full, now, {i: d.get("sold24") for i, d in info.items()}), news_read=(told or {}).get("read"), news_error=(told or {}).get("error"),
                paused={i: [p[1], p[2]] for i, p in stop.items() if i in info}, cheap=cheap, supply=supply, lots=lots,
                reset=list(cfg["weekly_reset"]), events=news.events(told, now, cfg["raid_openings"]),
                calendar=calendar.calendar(now), evplans=evplans, announced=calendar.ANNOUNCED,
                speculative=[e for e in (told or {}).get("entries", []) if e.get("ptr") and now - e["ts"] <= 30 * 86400][:30])


# 156: the Darkmoon cards and decks are single auctions (not stacked goods), so their prices are read straight from the listings.
DMF_CARDS = [19227, 19230, 19231, 19232, 19233, 19234, 19235, 19236, 19258, 19259, 19260, 19261, 19262, 19263, 19264, 19265,
             19268, 19269, 19270, 19271, 19272, 19273, 19274, 19275, 19276, 19278, 19279, 19280, 19281, 19282, 19283, 19284]
DMF_DECKS = [19228, 19257, 19267, 19277]


def dmf_prices(raw):
    """item -> [cheapest buyout, how many listed] for the Darkmoon cards and decks."""
    want, out = set(DMF_CARDS + DMF_DECKS), {}
    for a in raw or []:
        i = a.get("item", {}).get("id")
        if i not in want: continue
        each = (a.get("buyout") or 0) // max(1, a.get("quantity") or 1) or a.get("unit_price") or 0
        if not each: continue
        o = out.setdefault(i, [each, 0]); o[0] = min(o[0], each); o[1] += max(1, a.get("quantity") or 1)
    return out


def gear_step(data, raw, ts, fresh, item, cat):
    """212, 214: gear that doesn't stack: a month of daily prices and early sales, and what each piece is (read a few hundred a
    run, kept in item_facts.json). Puts what the suggestions need into cat. Returns (history, found, facts)."""
    past = read(os.path.join(data, "gear-history.json"), {})
    found = gear.scan(raw)
    if fresh: gear.remember(past, found, ts // 86400, raw)
    facts = read(os.path.join(data, "item_facts.json"), {})
    order = sorted(found, key=lambda i: -found[i][1])
    changed = iteminfo.fill(facts, order, item, day=ts // 86400)
    changed += iteminfo.patch(facts, cat.get("facts") or {}, catalog.classic_facts(), cat.get("names") or {}, cat.get("sells") or {})   # 218
    if changed: write(os.path.join(data, "item_facts.json"), facts)
    cat["gearfound"], cat["item_facts"], cat["gearbooks"] = found, facts, {i: v for i, v in gear.all_books(raw).items() if i in found}
    return past, found, facts


def publish(folder, summary):
    write(os.path.join(folder, "data", "summary.json"), {k: v for k, v in summary.items() if k not in ("books", "makes", "gather", "plain", "lots", "hist", "boe")})
    shutil.copy(os.path.join(ROOT, "web", "index.html"), os.path.join(folder, "index.html"))
    owner, _, repo = os.environ.get("GITHUB_REPOSITORY", "").partition("/")
    url = "" if not repo else f"https://{owner.lower()}.github.io/" + ("" if repo.lower() == owner.lower() + ".github.io" else repo + "/")
    addon.build(os.path.join(ROOT, "addon", addon.NAME), os.path.join(folder, "addon"), summary, url)


HOUR, EARLY, LATE, WAIT, AGAIN = 3600, 240, 1800, 720, 90      # seconds


def newest(api, cfg, last, sleep=time.sleep, clock=time.time):
    """The latest snapshot, or (last, None). The minute Blizzard publishes drifts, so around the time it's due this waits for it."""
    began = clock()
    while True:
        ts, raw = api.snapshot(cfg["ruleset_id"], cfg["house_id"], last)
        if raw is not None and ts > last: return ts, raw
        now = clock()
        if not last or not last + HOUR - EARLY <= now <= last + HOUR + LATE or now - began >= WAIT: return last, None
        print("The next prices are due. Waiting for them."); sleep(AGAIN)


def edition():
    """Changes when a new version or other settings are uploaded."""
    with open(os.path.join(ROOT, "config.json"), "rb") as f: return f"{addon.version(os.path.join(ROOT, 'addon', addon.NAME))}-{zlib.crc32(f.read()):x}"


def history(folder="site"):
    """Older prices for the next few items. Runs after the new prices are published, so it never holds them up."""
    cfg, data = config(), os.path.join(folder, "data")
    store, began = Store(data), read(os.path.join(data, "seed.json"), {})
    if not store.items: return False
    was = len(began.get("done", [])), dict(began.get("asked", {})), began.get("off")
    seed.run(store, {"items": {i: {"name": h.get("name", ""), "cat": h.get("cat", "")} for i, h in store.items.items()}}, cfg, began)
    if was == (len(began.get("done", [])), began.get("asked", {}), began.get("off")): print("No older prices to load."); return False
    store.trim(); store.save(); write(os.path.join(data, "seed.json"), began)
    return True


def main(folder="site"):
    cfg = config()
    cid, secret = os.environ.get("BNET_CLIENT_ID", "").strip(), os.environ.get("BNET_CLIENT_SECRET", "").strip()
    if not cid or not secret:
        sys.exit("Missing API keys: add BNET_CLIENT_ID and BNET_CLIENT_SECRET as repository secrets.")
    data = os.path.join(folder, "data"); os.makedirs(data, exist_ok=True)
    try:
        api = Blizzard(cid, secret, cfg["region"])
        saved, began = read(os.path.join(data, "state.json"), {}).get("ts", 0), read(os.path.join(data, "seed.json"), {})
        changed = began.get("built") != edition()              # then everything is rebuilt at once, not at the next new prices
        ts, raw = api.snapshot(cfg["ruleset_id"], cfg["house_id"]) if changed else newest(api, cfg, saved)
    except ApiError as e:
        if e.status in (0, 408, 429) or e.status >= 500:      # a blip or maintenance: try again next time
            print(f"::warning::Blizzard is unavailable, nothing changed: {e}"); return False
        sys.exit(f"Stopped without changing anything: {e}")
    store = Store(data)
    fresh = ts > store.state["ts"]
    if not fresh and not (changed and raw and store.state["ts"]):
        print("No new snapshot from Blizzard yet."); return False
    cat = catalog.widen(catalog.load(cfg, os.path.join(data, "catalog.json")), raw, store.state.get("known", []), cfg)
    named = read(os.path.join(data, "item_names.json"), {})                 # names for items nobody lists, so every craft and ingredient has one
    if catalog.fill_names(cat, named, api.item_name, time.time()): write(os.path.join(data, "item_names.json"), named)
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
    if fresh: store.add(ts, cur, cat)
    else: record, ts = copy.deepcopy(record), store.state["ts"]; print("No new prices, but the project changed, so everything is rebuilt.")
    store.trim()                                              # clears sales judged over too long a gap, so they can be filled in
    # The very first dashboard waits for some history. After that it loads once the new prices are out, if hourly.yml has that step.
    if fresh and (os.environ.get("HISTORY") != "later" or not began.get("done")): seed.run(store, cat, cfg, began)
    bulk = began.setdefault("daily", {})
    if cfg["use_umbral_market_for_names_and_recipes"]: daily.run(store, cat, cfg, bulk)
    store.trim()
    told = news.update(read(os.path.join(data, "news.json"), {}), int(time.time()), {i: (d["name"], d["cat"]) for i, d in cat["items"].items()},
                       gather.load({i: d["name"] for i, d in cat["items"].items()})["scarce"]) if cfg["blizzard_news"] else {}
    past, found, facts = gear_step(data, raw, ts, fresh, api.item, cat)
    summary = summarise(store, cat, cfg, record, other, rates=bulk.get("rates"), told=told)
    summary["boe"] = gear.boe(past, facts, ts // 86400)
    summary["seed"] = dict(done=len(began.get("done", [])), total=began.get("total", 0), off=began.get("off"))
    summary["dmf"] = dmf_prices(raw)
    wares = gear.build(cat, raw, past, ts, found)
    began["built"] = edition()
    if fresh:
        store.save(); write(os.path.join(data, "record.json"), record); write(os.path.join(data, "gear-history.json"), past)
    with open(os.path.join(data, "release.txt"), "w") as f: f.write(str(ts))                     # the clock reads this
    write(os.path.join(data, "seed.json"), began); write(os.path.join(data, "gear.json"), wares); write(os.path.join(data, "news.json"), told)
    publish(folder, summary)
    print(f"Followed {len(cur):,} of {len(raw):,} listings across {len(summary['items'])} items; {len(summary['chances'])} chances. "
          f"Gear: {len(wares['items'])} for sale, {len(wares['crafts'])} recipes. Recipes: {cat['source']}. Unidentified items: {len(cat['missing'])}.")
    return True


if __name__ == "__main__":
    changed = history() if "--history" in sys.argv else main()
    if os.environ.get("GITHUB_OUTPUT"):
        with open(os.environ["GITHUB_OUTPUT"], "a") as f: f.write(f"changed={'true' if changed else 'false'}\n")
