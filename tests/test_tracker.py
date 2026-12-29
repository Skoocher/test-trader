import calendar, io, json, os, re, sys, tempfile, time, unittest, urllib.error, zipfile
from unittest import mock
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
import collect
from tracker import addon, analysis, blizzard, catalog, movement, strategies
from tracker.store import Store

H = 3600
CFG = {**collect.config(), "starter_history": False, "min_chance_profit_copper": 0, "min_sales_per_day_cheap": 5, "min_sales_per_day": 5, "blizzard_news": False}
many = lambda start, n, price, left="VERY_LONG", item=1, qty=1: {str(start + k): [item, price, qty, left] for k in range(n)}


class Movement(unittest.TestCase):
    """The situations described when this tracker was planned (1g 15s = 11500 copper)."""
    def test_undercut_but_no_sales(self):
        prev = many(0, 15, 11500)
        r = movement.compare(prev, {**prev, **many(99, 1, 11400)}, H)[1]
        self.assertEqual((r["sold"], r["added"], r["cancelled"]), (0, 1, 0))

    def test_fifteen_drop_to_three_is_movement(self):
        self.assertEqual(movement.compare(many(0, 15, 11500), many(0, 3, 11500), H)[1]["sold"], 12)

    def test_cheaper_one_left_means_cancelled(self):
        prev = {**many(0, 15, 11500), **many(99, 1, 11400)}
        r = movement.compare(prev, {**many(0, 3, 11500), **many(99, 1, 11400)}, H)[1]
        self.assertEqual((r["sold"], r["cancelled"]), (0, 12))

    def test_same_count_but_all_replaced(self):
        r = movement.compare(many(0, 15, 11500), many(50, 15, 11500), H)[1]
        self.assertEqual((r["sold"], r["added"]), (15, 15))

    def test_sold_out_then_relisted_higher(self):
        r = movement.compare(many(0, 15, 11500), many(50, 4, 20000), H)[1]
        self.assertEqual((r["sold"], r["added"]), (15, 4))

    def test_repost_is_not_a_sale_or_new_supply(self):
        r = movement.compare(many(0, 1, 11500, qty=20), many(5, 1, 11400, qty=20), H)[1]
        self.assertEqual((r["sold"], r["added"], r["cancelled"]), (0, 0, 20))

    def test_part_of_stack_bought(self):
        self.assertEqual(movement.compare({"1": [1, 100, 20, "SHORT"]}, {"1": [1, 100, 5, "SHORT"]}, H)[1]["sold"], 15)

    def test_a_long_gap_is_unknown_not_zero(self):
        self.assertIsNone(movement.compare(many(0, 20, 100, "LONG"), {}, 2 * H + 1)); self.assertEqual(movement.compare(many(0, 20, 100, "LONG"), {}, H + 600)[1]["sold"], 20)
        s = Store("/nonexistent"); s.state["ts"] = 9 * H; s.items = {1: dict(id=1, d=[], h=[[k * H, 1, 1, 1, 5, 1, 0, 0, 0, 0] for k in (4, 5, 7, 8)])}
        s.trim(); self.assertEqual([r[6] for r in s.items[1]["h"]], [0, 0, None, 0])                       # false zeros saved by an older version are cleared

    def test_could_have_expired(self):
        self.assertEqual(movement.compare(many(0, 2, 100, "SHORT"), {}, H)[1]["expired"], 2)

    def test_long_gap_is_not_guessed(self):
        self.assertIsNone(movement.compare(many(0, 5, 100), {}, 5 * H))

    def test_parse_both_listing_types(self):
        raw = [dict(id=1, item={"id": 1}, unit_price=50, quantity=20, time_left="LONG"), dict(id=2, item={"id": 1}, buyout=1000, quantity=10, time_left="LONG"),
               dict(id=3, item={"id": 1}, bid=5, quantity=1, time_left="LONG"), dict(id=4, item={"id": 9}, unit_price=5, quantity=1, time_left="LONG")]
        self.assertEqual(movement.parse(raw, {1}), {"1": [1, 50, 20, "LONG"], "2": [1, 100, 10, "LONG"]})


class Analysis(unittest.TestCase):
    def rows(self, qty, sold, n=30, low=100): return [[k * H, low, low, low, qty, 1, sold, 0, 0, 0] for k in range(1, n + 1)]

    def test_labels(self):
        for qty, sold, want in [(500, 0, "Surplus"), (20, 10, "High demand"), (300, 10, "Moving"), (5000, 10, "Surplus")]:
            self.assertEqual(analysis.describe(self.rows(qty, sold), 30 * H)["signal"], want)
        self.assertEqual(analysis.describe(self.rows(5, 1, 5), 5 * H)["signal"], "Not enough data")

    def test_price_jump_without_sales_is_not_demand(self):
        rows = self.rows(50, 0); rows[-1][1:4] = [200] * 3
        d = analysis.describe(rows, 30 * H)
        self.assertEqual(d["signal"], "Surplus"); self.assertIn("higher price", d["why"])

    def test_craft_profit_by_hand(self):
        cat = dict(items={i: dict(name=str(i), cat="") for i in (1, 2, 3)}, vendor={3: 500},
                   recipes=[dict(product=2, qty=1, reagents=[[1, 2], [3, 1]], transmute=False, label="")])
        books = {1: [(1000, 4), (2000, 100)], 2: [(10000, 50)]}
        info = {1: dict(min=1000, typical=None, signal="Moving"), 2: dict(min=10000, typical=None, signal="Moving", sold24=9)}
        r = analysis.crafting(cat, books, info, CFG)[0]
        # 10 herbs for 5 crafts = 4 at 1000 + 6 at 2000 = 16000, so 3200 each, plus a 500 vial. Income 9500.
        self.assertEqual((r["cost"], r["income"], r["profit"], r["vs_raw"], r["verdict"]), (3700, 9500, 5800, 7100, "Craft"))


class Strategies(unittest.TestCase):
    def setup(self, **d):
        base = dict(min=800, low=800, med=900, typical=1000, sold24=100, qty=100, stock_hours=20, change24=0, change72=0, sold_before=100, signal="Moving")
        return dict(items={1: {}}, vendor={}, sells={}, recipes=[]), {1: {**base, **d}}
    def find(self, cat, info, levels, other=None):
        return {c["strat"]: c for c in strategies.find(cat, info, {1: levels}, {1: []}, [], other, 1797379200, CFG)}

    def test_deal_by_hand(self):
        c = self.find(*self.setup(), [(800, 10), (850, 50), (900, 50)])["deal"]
        # Limit 950 / 1.1 = 863. A fifth of 100 sales = 20 units: 10 at 800 + 10 at 850 = 16500. Sells 20 x 950 = 19000.
        self.assertEqual((c["units"], c["buy"], c["profit"]), (20, 864, 2500))

    def test_a_few_dumped_units_are_a_deal(self):
        self.assertEqual(self.find(*self.setup(min=700, low=1000), [(700, 4), (1000, 500)])["deal"]["units"], 4)

    def test_falling_price_is_not_a_deal(self):
        self.assertNotIn("deal", self.find(*self.setup(change24=-15, change72=-40), [(800, 50)]))

    def test_vendor_gap_route_trend(self):
        cat, info = self.setup(signal="Surplus"); cat["sells"] = {1: 900}
        self.assertEqual(self.find(cat, info, [(800, 5), (950, 5)])["vendor"]["profit"], 500)
        self.assertEqual(self.find(*self.setup(), [(800, 10), (1200, 50)])["gap"]["units"], 10)
        self.assertNotIn("gap", self.find(*self.setup(), [(800, 90), (1200, 50)]))                    # too many to buy out
        self.assertIn("route", self.find(*self.setup(min=1000, low=1000), [(1000, 50)], {1: [(700, 30)]}))
        self.assertIn("trend", self.find(*self.setup(low=1100, change72=25, change24=5, sold_before=50), [(1100, 50)]))

    def test_near_free_item_cannot_stop_the_run(self):
        cat, _ = self.setup()
        s = strategies.score({"open": [dict(strat="craft", id=1, cost=0, sell=5, ts=0)]}, [], {1: [[3600, 9, 9, 9, 1, 1, 1, 0, 0, 0]]}, 3600, cat, CFG)
        self.assertEqual(s["craft"]["n"], 1)

    def test_scorekeeping(self):
        cat, _ = self.setup(); rec, t = {}, 1797379200
        call = [dict(strat="deal", id=1, cost=800, sell=1000)]
        row = lambda k, p, sold: [t + k * H, p, p, p, 10, 1, sold, 0, 0, 0]
        strategies.score(rec, call, {}, t, cat, CFG); strategies.score(rec, call, {}, t, cat, CFG)
        self.assertEqual(len(rec["open"]), 1)                                                            # same call isn't counted twice
        s = strategies.score(rec, [], {1: [row(1, 1000, 0), row(2, 1000, 3)]}, t + 2 * H, cat, CFG)["deal"]
        self.assertEqual((s["n"], s["hit"], s["ret"]), (1, 100, 18.8))
        rec = {}; strategies.score(rec, call, {}, t, cat, CFG)
        s = strategies.score(rec, [], {1: [row(k, 700, 3) for k in range(1, 80)]}, t + 79 * H, cat, CFG)["deal"]
        self.assertEqual((s["hit"], s["ret"]), (0, -16.9))


class LiveLessons(unittest.TestCase):
    """Cases seen in the first real data, 17 December 2026."""
    def test_one_wild_hour_is_not_a_pattern(self):
        now, rows = 1797379200, []
        for k in range(30 * 24, -1, -1):
            h = (now - k * H) // H % 24; price = 1200 if h in (19, 20, 21) else 1000
            if k == 100: price = 60000                                      # one silly hour on one day
            rows.append([now - k * H, price, price, price, 5, 1, 1, 1, 0, 0])
        b = analysis.best_hours(rows, now, "UTC"); self.assertEqual((b["sell"], b["swing"]), (20, 20.0)); self.assertLess(max(b["curve"]), 1300)

    def test_cheapest_day_and_hour_for_the_watch_list(self):
        now, rows = 1797379200, []                                          # a Saturday
        for k in range(28 * 24, -1, -1):
            t = now - k * H; h, wd = t // H % 24, (t // 86400 + 3) % 7       # 1 January 1970 was a Thursday: Monday is 0
            price = 1000 * (.9 if wd == 1 else 1) * (.95 if h in (5, 6, 7) else 1)
            if k == 30: price = 1200                                        # one dear hour on a Tuesday
            rows.append([t, price, price, price, 5, 1, 1, 1, 0, 0])
        c = analysis.cheap_times(rows, now, "UTC")
        self.assertEqual((c["wbest"], c["whits"], c["weeks"], c["hbest"]), (1, c["weeks"], c["weeks"], 6)); self.assertGreaterEqual(c["weeks"], 3)
        self.assertEqual(len(c["week"]), 7); self.assertLess(c["week"][1], 920); self.assertEqual(len(c["hour"]), 24); self.assertGreaterEqual(c["hhits"], c["days"] - 1)
        self.assertEqual(analysis.cheap_times(rows[-200:], now, "UTC"), {})                                           # not enough history: says nothing
        from tests import test_addon; lua = addon.data_lua({**test_addon.SUMMARY, "cheap": {14: c}, "supply": {14: now - 86400}})
        self.assertIn("cheap={[14]={1,%d,%d,{" % (c["weeks"], c["whits"]), lua); self.assertIn("supply={[14]=%d}," % (now - 86400), lua)

    def test_batches_and_what_expired_listings_cost(self):
        from tracker import listing, timed
        now, cfg = 1797379200, {"deposit_percent_of_vendor_price": 20, "auction_house_cut_percent": 5}
        def past(burst):
            rows = []
            for k in range(28 * 24, -1, -1):
                t = now - k * H; h = t // H % 24
                sold = (240 if h == 20 else 0) if burst else 10                 # the same 240 a day: steadily, or all in one evening hour
                rows.append([t, 1000, 1000, 1000, 500, 5, sold, 0, 0, 0])
            return timed.Past(rows, now)
        steady, bursty = past(False), past(True)
        self.assertEqual(listing.lots(steady, 1000), {2: [5, 5, 5], 8: [20, 20, 20], 24: [60, 60, 60]})     # a quarter of the sales
        self.assertEqual(listing.lots(bursty, 1000)[2], [0, 0, 0]); self.assertEqual(listing.lots(bursty, 1000)[24], [60, 60, 60])
        cat = {"sells": {1: 400}}
        a, b = listing.after(steady, 1000, 1, cat, cfg), listing.after(bursty, 1000, 1, cat, cfg)
        self.assertEqual((a["hours"], a["batch"], a["allow"]), (2, 5, 4)); self.assertEqual((b["hours"], b["batch"]), (24, 60))     # 2-hour lots sell steadily; bursts need a day
        self.assertIsNone(listing.after(steady, 1000, 1, cat, cfg, cost=990))                 # losing even a 2-hour deposit (20c) costs more than a sale makes
        # Half the time someone lists far below you: those hours don't count, and a day's batch often doesn't sell.
        rows = [[now - k * H, 1000 if (k // 24) % 2 else 500, 1000, 1000, 500, 5, 10 if (k // 24) % 2 else 0, 0, 0, 0] for k in range(28 * 24, -1, -1)]
        c = listing.after(timed.Past(rows, now), 1000, 1, cat, cfg); self.assertEqual(c["hours"], 2); self.assertGreaterEqual(c["allow"], 0)
        import random; r = random.Random(7)                                     # uneven sales: a few batches don't sell in time, but the floor allows for more
        rows = [[now - k * H, 1000, 1000, 1000, 500, 5, r.choice((0, 0, 4, 10, 30)), 0, 0, 0] for k in range(28 * 24, -1, -1)]
        c = listing.after(timed.Past(rows, now), 1000, 1, cat, cfg); self.assertEqual((c["hours"], c["allow"]), (24, .2 * listing.deposit(400, 24, cfg)))
        t = listing.table_for(steady); self.assertEqual(len(t), 1); self.assertEqual(t[0][0], 1000); self.assertEqual(t[0][2], [20, 20, 20])

    def test_penny_flips_and_wrong_vendor_prices_are_dropped(self):
        base = dict(min=240, low=240, med=300, typical=300, signal="Surplus", sold24=0, change24=0, change72=0, sold_before=None, stock_hours=None)
        cat = dict(items={1: dict(name="Hide", cat="")}, vendor={}, sells={1: 250}, recipes=[])
        find = lambda levels, least=5000, **k: [c["strat"] for c in strategies.find(cat, {1: {**base, "qty": sum(q for _, q in levels), **k}}, {1: levels}, {1: []}, [], None, 1797379200, {**CFG, "min_chance_profit_copper": least})]
        self.assertEqual(find([(249, 90), (300, 500)]), [])                                                  # 90 copper for 90 clicks
        self.assertEqual(find([(100, 90), (300, 500)]), ["vendor"])
        self.assertEqual(find([(85, 993), (300, 5)]), [])                                                    # nearly all of them under the vendor price: that price is out of date
        self.assertEqual(find([(100, 90), (300, 500)], typical=150), [])


class MarketHours(unittest.TestCase):
    def test_new_items_borrow_the_market(self):
        shape = {h: 1.1 if h == 20 else 1 for h in range(24)}
        hours = {i: dict(days=20, shape=dict(shape)) for i in range(20)}; hours[99] = dict(days=2)
        m = analysis.market_hours(hours); self.assertEqual((m[20], m[3]), (1100, 1000)); self.assertNotIn("shape", hours[1])
        self.assertIsNone(analysis.market_hours({1: dict(days=20, shape=shape)}))


class Seed(unittest.TestCase):
    """Uses the layout described on auctionhouse.tk.gg/data."""
    NOW = 1797379200
    def answer(self, price=100, house=113, hours=720):
        t = [(self.NOW - k * H) * 1000 for k in range(hours, -2, -1)]; n = len(t)
        return dict(house=dict(region="eu", house=house), series=dict(t=t, ask=[price] * n, median=[price + 9] * n, listed=[50] * n, listings=[4] * n, sold=[None] + [2] * (n - 1),
                    added=[1] * n, cancelled=[0] * n, expired=[0] * n), daily=dict(f=["d", "open", "high", "low", "close", "vol", "listed"],
                    rows=[["2026-11-05", 1, 2, 80, 90, 7, 40], ["2026-12-15", 1, 2, 80, 90, 7, 40]]))
    def setup(self, n=1, price=100):
        s = Store("/nonexistent"); s.state["ts"] = self.NOW
        s.items = {i: dict(id=i, h=[[self.NOW, price, price, price, 5, 1, None, None, None, None]], d=[]) for i in range(1, n + 1)}
        return s, dict(items={i: dict(name=f"i{i}", cat="Herb") for i in s.items})
    def run_(self, s, cat, fetch, prog=None):
        from tracker import seed
        return seed.run(s, cat, {**CFG, "starter_history": True}, {} if prog is None else prog, fetch, lambda _: None)

    def test_fills_the_past_and_keeps_our_own(self):
        s, cat = self.setup(); p = self.run_(s, cat, lambda i: self.answer())
        h = s.items[1]["h"]
        self.assertEqual((len(h), h[-1][4], h[1]), (28 * 24 + 1, 5, [self.NOW - (28 * 24 - 1) * H, 100, 100, 109, 50, 4, 2, 1, 0, 0]))
        self.assertEqual(s.items[1]["d"], [])                                                           # the daily row from November is past the limit
        self.assertEqual(h, sorted(h)); self.assertEqual(p["done"], [1])
        d = analysis.describe(h, self.NOW)
        self.assertEqual((d["typical"], d["signal"]), (100, "High demand"))                             # useful from the first run
        self.assertEqual(analysis.best_hours(h, self.NOW, "Europe/London")["days"] >= 27, True)
        calls = []; self.run_(s, cat, calls.append, p); self.assertEqual(calls, [])                      # never asked twice

    def test_fills_hours_we_missed_and_sales_we_could_not_judge(self):
        s, cat = self.setup(); own = lambda k, sold: [self.NOW - k * H, 70, 70, 70, 5, 1, sold, sold, sold, sold]
        s.items[1]["h"] = [own(6, 9), own(5, 9), own(1, None), own(0, 9)]                               # missed 4, 3 and 2 hours ago, so the sales 1 hour ago are unknown
        p = dict(done=[1]); calls = []
        def fetch(i): calls.append(i); return self.answer()
        self.run_(s, cat, fetch, p); h = s.items[1]["h"]
        self.assertEqual([(round((self.NOW - r[0]) / H), r[1], r[6]) for r in h[-8:]], [(7, 100, 2), (6, 70, 9), (5, 70, 9), (4, 100, 2), (3, 100, 2), (2, 100, 2), (1, 70, 2), (0, 70, 9)])
        s.trim(); self.assertEqual([r[6] for r in s.items[1]["h"][-8:]], [2, 9, 9, 2, 2, 2, 2, 9])
        self.run_(s, cat, fetch, p); self.assertEqual(calls, [1])                                       # whole again, so not asked twice
        # One missed hour isn't worth another request. Three are, but only after the last time it was asked.
        add = lambda k: s.items[1]["h"].append([self.NOW + k * H, 70, 70, 70, 5, 1, 9, 9, 9, 9])
        add(2); s.state["ts"] = self.NOW + 2 * H; self.run_(s, cat, fetch, p); self.assertEqual(calls, [1])
        add(5); s.state["ts"] = self.NOW + 5 * H; self.run_(s, cat, fetch, p); self.assertEqual(calls, [1, 1])
        self.run_(s, cat, fetch, p); self.assertEqual(calls, [1, 1])                                    # even though the gap is still there

    def test_new_items_come_before_gaps(self):
        s, cat = self.setup(3); p = dict(done=[1]); s.items[1]["h"].insert(0, [self.NOW - 9 * H, 1, 1, 1, 1, 1, 0, 0, 0, 0]); calls = []
        def fetch(i): calls.append(i); return self.answer()
        self.run_(s, cat, fetch, p); self.assertEqual((sorted(calls[:2]), calls[2:]), ([2, 3], [1]))

    def test_wrong_house_units_or_layout_changes_nothing(self):
        for fetch, why in ((lambda i: self.answer(house=110), "different auction house"), (lambda i: {"x": 1}, "unexpected layout"), (lambda i: self.answer(price=10000), "don't match")):
            s, cat = self.setup(12); p = self.run_(s, cat, fetch)
            self.assertIn(why, p["off"]); self.assertTrue(all(len(x["h"]) == 1 for x in s.items.values()))

    def test_pauses_when_the_site_is_busy_and_carries_on_later(self):
        s, cat = self.setup(4); n = []
        def fetch(i):
            n.append(i)
            if len(n) == 3: raise blizzard.ApiError(429, "slow down")
            if len(n) == 1: raise blizzard.ApiError(404, "none")
            return self.answer()
        p = self.run_(s, cat, fetch); self.assertEqual(len(p["done"]), 2); self.assertIsNone(p["off"])
        self.assertEqual(len(self.run_(s, cat, fetch, p)["done"]), 4)


class Gear(unittest.TestCase):
    def test_buy_or_craft_prices(self):
        from tracker import gear
        day = 1797379200 // 86400
        cat = dict(names={1: "Lionheart Helm", 2: "Bar", 3: "Cloth", 4: "Bolt", 5: "Robe"}, vendor={}, recipes=[],
                   gear=[dict(product=5, qty=1, reagents=[[4, 2], [14341, 1], [2, 1]], name="Robe", prof="tailoring"), dict(product=4, qty=1, reagents=[[3, 5]], name="Bolt", prof="tailoring"),
                         dict(product=1, qty=1, reagents=[[99, 1]], name="Lionheart Helm", prof="blacksmithing")])
        a = lambda i, **k: dict(item={"id": i, **k.pop("more", {})}, quantity=k.pop("q", 1), **k)
        raw = [a(1, buyout=900), a(1, buyout=800, more={"bonus_lists": [7]}), a(1, bid=5), a(3, unit_price=10, q=100), a(4, unit_price=90, q=9), a(2, unit_price=300)]
        past = {"1": [[day - 40, 1], [day - 3, 500], [day - 2, 600], [day - 1, 700]]}          # 212: a month is kept, so day - 40 goes
        gear.remember(past, gear.scan(raw), day, raw)
        g = gear.build(cat, raw, past, day * 86400)
        self.assertEqual(g["items"], [[1, "Lionheart Helm", 800, 2, 2, 600]])
        robe, bolt, helm = g["crafts"]
        self.assertEqual(robe[3], 2 * 5 * 10 + 5000 + 300)          # bolts are cheaper to make (50) than to buy (90)
        self.assertEqual([p[4] for p in robe[5]], ["craft", "vendor", "buy"])
        self.assertIsNone(helm[3]); self.assertEqual(helm[5][0][1], "Item 99")
        self.assertEqual(past["1"][0][0], day - 3)

    def test_silk_is_always_followed(self):
        self.assertEqual(catalog.build(CFG)["items"][14227]["name"], "Ironweb Spider Silk")


class Leatherworking(unittest.TestCase):
    """Two hides at 10s and a 5s thread make Gloves (green armor, item level 58)."""
    def run_(self, gloves, dust=3000, dust_signal="Moving", facts=(2, 58, 4, 0), **more):
        hide, thread, g, D, E, S = 1, 2, 3, 16204, 16203, 14344
        item = lambda price, signal="Moving", **k: dict(min=price, typical=price, signal=signal, sold24=100, qty=10, sold7=700, low=price, change24=0, change72=0, sold_before=100, stock_hours=20, **k)
        info = {hide: item(1000), D: item(dust, dust_signal), E: item(10000), S: item(40000)}
        if gloves: info[g] = {**item(gloves, "Surplus"), "sold24": 0, "sold7": 0, **more}
        cat = dict(items={i: dict(name=str(i), cat="") for i in (hide, thread, g, D, E, S)} | {D: dict(name="Illusion Dust", cat="")}, vendor={thread: 500}, sells={},
                   gear_facts={g: list(facts)}, recipes=[dict(product=g, qty=1, reagents=[[hide, 2], [thread, 1]], transmute=False, label="", prof="leatherworking")])
        books = {hide: [(1000, 10 ** 6)]}
        self.cat, self.info, self.books = cat, info, books
        return analysis.crafting(cat, books, info, CFG)[0]

    def test_disenchant_value_by_hand(self):
        c = self.run_(None)                              # nobody sells the gloves, but the dust sells
        # 191: beside the Arcane Salvager, +0.5 dust or essence: 75% x 2 dust x 28s50 + 20% x 2 essence x 95s = 4275 + 3800.
        # The 5% shard is luck, so it isn't counted.
        self.assertEqual((c["verdict"], c["cost"], c["sell"], c["profit"]), ("Disenchant", 2500, 8075, 5575))

    def test_sells_whole_when_that_pays_more(self):
        c = self.run_(30000, sold7=14); self.assertEqual((c["verdict"], c["profit"]), ("Craft", 26000)); self.assertIn("14 sell a week", c["why"])

    def test_dear_listing_nobody_buys_is_disenchanted_instead(self):
        self.assertEqual(self.run_(30000)["verdict"], "Disenchant")

    def test_luck_is_not_a_plan(self):
        self.info = None; c = self.run_(None, dust=400); self.assertEqual(c["verdict"], "Skip")              # 75% of the time you would lose gold
        c = self.run_(None, facts=(3, 60, 4, 0)); self.assertEqual((c["verdict"], c["sell"]), ("Disenchant", round(40000 * .95 * .995)))     # a blue gives its shard every time
        info = {20725: dict(min=9000000, typical=9000000), 14344: dict(min=40000, typical=40000)}
        cat = dict(gear_facts={3: [3, 60, 4, 0], 4: [4, 60, 4, 0]}, sells={})
        self.assertEqual(round(analysis.break_down(3, cat, info, CFG)["value"]), 37810)                      # a 900g Nexus Crystal adds nothing
        self.assertIsNone(analysis.break_down(4, cat, info, CFG))                                            # and epics are never broken down for one

    def test_neither_pays(self):
        self.assertEqual(self.run_(None, dust=10, facts=(2, 12, 4, 0))["verdict"], "No price")          # its dust isn't listed at all
        self.assertEqual(self.run_(1000, dust=1, dust_signal="Surplus")["verdict"], "Skip")
        self.assertEqual(self.run_(None, facts=(1, 58, 4, 0))["verdict"], "No price")                     # white gear can't be disenchanted

    def test_becomes_a_chance_sized_to_the_dust_market(self):
        c = self.run_(None)
        x = strategies.find(self.cat, self.info, self.books, __import__("collections").defaultdict(list), [c], None, 1797379200, CFG)[0]
        self.assertEqual((x["strat"], x["units"], x["profit"]), ("disenchant", 18, 5575 * 18))            # a fifth of 100 dust / 1.125 each

    def test_recipes_for_the_same_dust_share_one_limit(self):
        c = self.run_(None); self.assertEqual((c["main"], c["vs_raw"]), (16204, 8075 - 1900 - 500))
        two = {**c, "product": 4, "profit": 1}; self.cat["items"][4] = dict(name="4", cat=""); self.cat["gear_facts"][4] = [2, 58, 4, 0]
        self.cat["recipes"].append({**self.cat["recipes"][0], "product": 4})
        x = [v for v in strategies.find(self.cat, self.info, self.books, __import__("collections").defaultdict(list), [c, two], None, 1797379200, CFG) if v["strat"] == "disenchant"]
        self.assertEqual([v["id"] for v in x], [3])

    def test_table_is_complete(self):
        from tracker import disenchant as D
        for kind in (D.WEAPON, D.ARMOR):
            for level in range(1, 66):
                for q in (2, 3): self.assertAlmostEqual(sum(x[1] for x in D.results(q, level, kind)), 1)
        self.assertEqual(D.results(3, 58, 4)[0][0], 14344); self.assertEqual(D.results(4, 60, 2), [(20725, 1, 1, 1)]); self.assertEqual(D.results(2, 80, 4), [])
        self.assertTrue(all(x[0] in D.MATERIALS for q in (2, 3, 4) for l in range(1, 90) for x in D.results(q, l, 4)))

    def test_profession_is_added_from_the_live_list(self):
        gear = [dict(product=15063, qty=1, reagents=[[8170, 30], [14341, 1]], name="Devilsaur Gauntlets", prof="leatherworking"), dict(product=5, qty=1, reagents=[[8170, 1]], name="Robe", prof="tailoring")]
        with tempfile.TemporaryDirectory() as d:
            live = [dict(product=13510, qty=1, reagents=[[13468, 1]], name="Flask")]
            c = catalog.load(CFG, os.path.join(d, "c"), lambda _: ({"8170": "Rugged Leather"}, live, gear, {"15063": [3, 59, 4]}), now=10 ** 9)
        self.assertEqual(c["gear_facts"], {15063: [3, 59, 4, 11701]}); self.assertEqual(c["vendor"][14341], 5000)
        self.assertEqual((c["items"][15063]["cat"], c["items"][8170]["cat"], c["items"][16204]["cat"]), ("Made with leatherworking", "Leather and hides", "Enchanting"))
        self.assertEqual(c["items"][5]["cat"], "Made with tailoring")


class Catalog(unittest.TestCase):
    def test_bundled_list(self):
        c = catalog.build(CFG)
        names = {d["name"]: d["cat"] for d in c["items"].values()}
        self.assertEqual((names["Black Lotus"], names["Flask of the Titans"], names["Major Mana Potion"]), ("Herb", "Flask", "Potion"))
        self.assertIn("Death Lotus", c["missing"]); self.assertEqual(len(c["vendor"]), 4)

    def test_live_list_adds_new_items_and_failure_keeps_them(self):
        names = {"250001": "Death Lotus", "250002": "Flask of Natural Aggression", "777": "Boots"}
        live = [dict(product=250002, qty=1, reagents=[[250001, 1], [18256, 1]], name="Flask of Natural Aggression")]
        def broken(_): raise blizzard.ApiError(500, "down")
        with tempfile.TemporaryDirectory() as d:
            p = os.path.join(d, "c.json")
            a = catalog.load(CFG, p, lambda _: (names, live, [], {}), now=10 ** 9)
            self.assertEqual(a["items"][250001], dict(name="Death Lotus", cat="Herb")); self.assertNotIn(777, a["items"])
            b = catalog.load(CFG, p, broken, now=2 * 10 ** 9)
            self.assertEqual(len(b["recipes"]), 1); self.assertEqual(b["source"], "umbral")


class AllProfessions(unittest.TestCase):
    def test_every_profession_by_default_and_old_settings_are_replaced(self):
        self.assertEqual(len(collect.config()["professions"]), 9); self.assertIn("first-aid", collect.config()["professions"])

    def test_newly_added_professions_load_the_same_day(self):
        calls = []
        def fetch(_): calls.append(1); return {"13468": "Black Lotus"}, [dict(product=13510, qty=1, reagents=[[13468, 1]], name="Flask")], [], {}, {}
        with tempfile.TemporaryDirectory() as d:
            p = os.path.join(d, "c.json"); t = 10 ** 9
            catalog.load(CFG, p, fetch, t); catalog.load(CFG, p, fetch, t + 3600); self.assertEqual(len(calls), 1)
            old = json.load(open(p)); del old["asked"]; json.dump(old, open(p, "w"))                      # saved by an earlier version
            catalog.load(CFG, p, fetch, t + 7200); catalog.load(CFG, p, fetch, t + 10800); self.assertEqual(len(calls), 2)

    def test_smelting_weaving_and_vendor_parts_feed_each_other(self):
        """Robe = 2 bolts + vendor thread. A bolt is dear to buy but cheap to weave from cloth. Mooncloth has a cooldown."""
        gear = [dict(product=1, qty=1, reagents=[[14048, 2], [14341, 1]], name="Robe", prof="tailoring"), dict(product=14048, qty=1, reagents=[[14047, 5]], name="Bolt of Runecloth", prof="tailoring"),
                dict(product=14342, qty=1, reagents=[[14256, 2]], name="Mooncloth", prof="tailoring"), dict(product=3575, qty=1, reagents=[[2772, 1]], name="Smelt Iron", prof="mining")]
        cat = catalog.add_professions(dict(items={}, recipes=[], vendor={}, names={}, gear=gear, facts={}, sells={}), CFG)
        item = lambda p: dict(min=p, typical=p, signal="Moving", sold24=100, qty=10, sold7=700)
        info = {1: item(60000), 14048: item(9000), 14047: item(1000), 14342: item(90000), 14256: item(10000), 3575: item(5000), 2772: item(2000)}
        books = {i: [(d["min"], 10 ** 6)] for i, d in info.items()}
        got = {c["product"]: c for c in analysis.crafting(cat, books, info, CFG)}
        self.assertEqual((got[1]["cost"], got[1]["parts"][0]["how"], got[1]["profit"], got[1]["prof"]), (15000, "craft", 57000 - 15000, "tailoring"))
        self.assertEqual((got[3575]["profit"], got[3575]["prof"]), (2750, "mining")); self.assertTrue(got[14342]["transmute"])
        self.assertEqual(cat["items"][1]["cat"], "Made with tailoring")


class Lessons(unittest.TestCase):
    def test_where_recipes_come_from(self):
        from tracker import addon
        gear = [dict(product=15063, qty=1, reagents=[[8170, 1]], name="Devilsaur Gauntlets", prof="leatherworking", skill=290, taught=[15758]), dict(product=2302, qty=1, reagents=[[8170, 1]], name="Boots", prof="leatherworking", skill=None, taught=[]),
                dict(product=250615, qty=1, reagents=[[8170, 1]], name="Thorium Poleaxe", prof="blacksmithing", skill=260, taught=[251467]), dict(product=14152, qty=1, reagents=[[8170, 1]], name="Robe", prof="tailoring")]
        cat = catalog.lessons(catalog.add_professions(dict(items={}, recipes=[], vendor={}, names={}, gear=gear, facts={}, sells={}), CFG))
        catalog.widen(cat, [dict(item={"id": 251467}, buyout=90000, quantity=1), dict(item={"id": 251467}, buyout=25000, quantity=1)], [], CFG)
        l = {r["product"]: r["learn"] for r in cat["recipes"]}
        self.assertEqual((l[2302]["from"], l[15063]["skill"], l[15063]["from"]), ("Trainer", 290, "Vendor"))
        self.assertEqual((l[250615]["from"], l[250615]["auction"], addon.where(l[250615])), ("Unknown", 25000, "on the auction house for 2g 50s"))     # new in Forever, but someone is selling it
        self.assertEqual((l[14152]["skill"], l[14152]["from"], addon.where(dict(**{"from": "Drop"}, info="Random drop"))), (300, "Drop", "Random drop"))                                                                    # no live facts, so Classic's


class Saving(unittest.TestCase):
    def test_hourly_saves_are_small_and_lose_nothing(self):
        from tracker import seed
        with tempfile.TemporaryDirectory() as d:
            cat, t = dict(items={1: dict(name="a", cat="Herb"), 2: dict(name="b", cat="Cloth")}), 1797379200
            full, writes = {1: [], 2: []}, 0
            stamp = lambda i: os.stat(os.path.join(d, "items", f"{i}.json")).st_mtime_ns
            for k in range(60):
                s = Store(d); was = stamp(1) if k else 0
                if k == 30: seed.merge(s.items[1], [[t - H, 7, 7, 7, 1, 1, 0, 0, 0, 0]], [], 0); full[1].insert(0, t - H)
                s.add(t + k * H, {str(i): [i, 100 + k, 5, "LONG"] for i in (1, 2)}, cat); s.trim(); s.save()
                for i in full: full[i].append(t + k * H)
                writes += stamp(1) != was
                back = Store(d).items
                for i in full: self.assertEqual([r[0] for r in back[i]["h"]], full[i])
                self.assertEqual(back[2]["ladder"][0][0], 99 + k if k else 100)
            self.assertLess(writes, 6)

    def test_old_files_still_load(self):
        with tempfile.TemporaryDirectory() as d:
            from tracker.store import write
            write(os.path.join(d, "items", "1.json"), dict(id=1, name="a", cat="Herb", h=[[5, 1, 1, 1, 1, 1, 0, 0, 0, 0]], d=[], ladder=[[1, 1, None]]))
            self.assertEqual(Store(d).items[1]["ladder"], [[1, 1, None]])


class Materials(unittest.TestCase):
    def widen(self, listed, known=(), **cfg):
        c = {**CFG, "max_other_goods": 0, **cfg}; cat = catalog.build(c, {"5001": "Forever Ore", "5002": "Forever Stew", "5003": "Forever Dust", "5004": "Odd Book"})
        cat.update(gear=[dict(product=1, qty=1, reagents=[[5003, 1]], name="x", prof="tailoring")], facts={}, kinds={"5001": [7, 7], "5002": [0, 5]})
        return catalog.widen(catalog.add_professions(cat, c), [dict(item={"id": i}, unit_price=5) for i, n in listed.items() for _ in range(n)], list(known), c)["items"]

    def test_every_listed_material_is_followed(self):
        # Thorium Ore, Runecloth, Huge Emerald, Elemental Sharpening Stone, Brilliant Wizard Oil, Nightfin Soup, and Forever's own ore
        got = self.widen({10620: 1, 14047: 1, 12364: 1, 18262: 1, 20749: 1, 13931: 3, 5001: 1, 5003: 1, 5004: 50})
        self.assertEqual([got[i]["cat"] for i in (10620, 14047, 12364, 18262, 20749, 13931, 5001, 5003)],
                         ["Ore, bars and stone", "Cloth", "Gems", "Weapon oils and stones", "Weapon oils and stones", "Food and drink", "Ore, bars and stone", "Other trade goods"])
        self.assertNotIn(5004, got); self.assertNotIn(17771, got)                                       # not a material; not for sale
        self.assertEqual((got[16204]["cat"], got[12360]["cat"]), ("Enchanting", "Ore, bars and stone"))

    def test_odd_food_waits_until_a_few_are_listed(self):
        self.assertNotIn(5002, self.widen({5002: 2})); self.assertIn(5002, self.widen({5002: 3})); self.assertIn(5002, self.widen({}, known=[5002]))
        self.assertNotIn(14047, self.widen({14047: 5}, follow_all_materials=False))


class GearRecipes(unittest.TestCase):
    def test_one_failed_profession_keeps_its_old_recipes(self):
        r = lambda p, i: dict(product=i, qty=1, reagents=[[1, 1]], name="x", prof=p)
        with tempfile.TemporaryDirectory() as d:
            p = os.path.join(d, "c.json"); live = [dict(product=2, qty=1, reagents=[[1, 1]], name="y")]
            catalog.load(CFG, p, lambda _: ({}, live, [r("tailoring", 5), r("engineering", 6)], {}), now=10 ** 9)
            g = catalog.load(CFG, p, lambda _: ({}, live, [r("tailoring", 7)], {}), now=2 * 10 ** 9)["gear"]
            self.assertEqual(sorted(x["product"] for x in g), [6, 7])


class Fetching(unittest.TestCase):
    def test_retries_then_succeeds(self):
        calls = []
        class R(io.BytesIO): headers = {}
        def opener(req, timeout):
            calls.append(1)
            if len(calls) < 3: raise urllib.error.HTTPError("u", 503, "x", {}, None)
            return R(b'{"ok":1}')
        self.assertEqual(blizzard.request("http://x", opener=opener, sleep=lambda s: 0)[0], {"ok": 1})

    def test_half_failed_read_raises(self):
        b = blizzard.Blizzard.__new__(blizzard.Blizzard)
        def get(path, allow_404=False, since=0):
            if path.endswith("commodities"): raise blizzard.ApiError(503, "x")
            return {"auctions": [{"id": 1}]}, {}
        b.get = get
        with self.assertRaises(blizzard.ApiError): b.snapshot(1, 113)


class Timing(unittest.TestCase):
    """New prices are fetched as soon as they're out, and go out before older history is loaded."""
    T0 = 1797379200
    def play(self, now, out, last=None):
        """now: when the run starts. out: when Blizzard publishes. Returns (time found or None, seconds waited, reads)."""
        t = [now]; api = mock.Mock(); last = self.T0 if last is None else last
        api.snapshot.side_effect = lambda r, h, since: (out, [1]) if t[0] >= out > since else (since, None)
        ts, raw = collect.newest(api, CFG, last, lambda s: t.__setitem__(0, t[0] + s), lambda: t[0])
        return raw and ts, t[0] - now, api.snapshot.call_count

    def test_waits_only_when_prices_are_due(self):
        T = self.T0; due = T + 3600
        self.assertEqual(self.play(due + 60, due), (due, 0, 1)); self.assertEqual(self.play(due - 120, due), (due, 180, 3)); self.assertEqual(self.play(due + 60, due + 300), (due + 300, 270, 4))
        self.assertEqual(self.play(T + 1800, due), (None, 0, 1)); self.assertEqual(self.play(due + 4000, due + 9000), (None, 0, 1))                       # far from the time: one look
        found, waited, _ = self.play(due, due + 9000); self.assertIsNone(found); self.assertLess(waited, 900)                                             # gives up
        self.assertEqual(self.play(T, T + 50, last=0)[1], 0)                                                                                              # the very first run never waits

    def test_asks_blizzard_only_for_something_newer(self):
        b = blizzard.Blizzard.__new__(blizzard.Blizzard); b.region, b.token, asked = "eu", "t", []
        def req(url, headers=None, **k): asked.append(headers.get("If-Modified-Since")); raise blizzard.ApiError(304, "same")
        with mock.patch.object(blizzard, "request", req): self.assertEqual(b.snapshot(1, 113, self.T0), (self.T0, None))
        self.assertEqual(asked, ["Wed, 16 Dec 2026 00:00:00 GMT"]); self.assertEqual(calendar.timegm(time.strptime(asked[0], "%a, %d %b %Y %H:%M:%S GMT")), self.T0)
        same = lambda url, headers=None, **k: ({"auctions": [{"id": 1}]}, {"Last-Modified": asked[0]})                                                    # or it ignores the question
        with mock.patch.object(blizzard, "request", same): self.assertEqual(b.snapshot(1, 113, self.T0), (self.T0, None)); self.assertEqual(b.snapshot(1, 113)[0], self.T0)


class WholeRun(unittest.TestCase):
    def test_upload_rebuilds_at_once_and_history_follows_the_prices(self):
        snap = [dict(id=k, item={"id": 13468}, unit_price=400000, quantity=1, time_left="VERY_LONG") for k in range(15)]; T = 1797379200
        fake = mock.Mock(); fake.snapshot.side_effect = lambda r, h, since=0: (_ for _ in ()).throw(blizzard.ApiError(503, "down")) if h == 116 else (T, snap) if T > since else (since, None)
        seeds = []
        def seeded(store, cat, cfg, began, *a): seeds.append(len(cat["items"])); began["done"] = began.get("done", []) + [len(seeds)]; began.setdefault("asked", {}); return began
        with tempfile.TemporaryDirectory() as d, mock.patch.object(collect, "Blizzard", return_value=fake), mock.patch.object(collect, "config", return_value=CFG), mock.patch.object(catalog, "fetch_live", side_effect=blizzard.ApiError(0, "offline")), \
                mock.patch.dict(os.environ, BNET_CLIENT_ID="a", BNET_CLIENT_SECRET="b", HISTORY="later"), mock.patch.object(collect.seed, "run", seeded):
            catalog.load.__defaults__ = (catalog.fetch_live, None); read = lambda f: open(os.path.join(d, f), "rb").read()
            self.assertTrue(collect.main(d)); self.assertEqual(len(seeds), 1); self.assertEqual(read("data/release.txt"), str(T).encode())                 # the first dashboard has some history
            self.assertTrue(collect.history(d)); self.assertEqual(len(seeds), 2); self.assertFalse(collect.main(d))                                         # nothing new
            state, rec = read("data/state.json"), read("data/record.json"); os.remove(os.path.join(d, "addon", "MarketTrader.zip"))
            with mock.patch.object(collect, "edition", return_value="9.9.9"):
                self.assertTrue(collect.main(d)); self.assertFalse(collect.main(d))                                                                         # rebuilt once, without new prices
            self.assertEqual((read("data/state.json"), read("data/record.json"), len(seeds)), (state, rec, 2)); self.assertTrue(os.path.exists(os.path.join(d, "addon", "MarketTrader.zip")))
            self.assertEqual(len(Store(os.path.join(d, "data")).items[13468]["h"]), 1)

    def test_windows_files(self):
        with tempfile.TemporaryDirectory() as d:
            addon.build(os.path.join(collect.ROOT, "addon", addon.NAME), d, __import__("tests.test_addon", fromlist=["x"]).SUMMARY, "https://x.github.io/y/")
            z = zipfile.ZipFile(os.path.join(d, "MarketTrader.zip")); text = {n.split("/")[1]: z.read(n).decode() for n in z.namelist() if n.endswith((".bat", ".vbs", ".txt"))}
            self.assertEqual(sorted(text), ["Automatic updates.bat", "Update prices.bat", "Update quietly.vbs", "stamp.txt"])
            with open(os.path.join(d, "stamp.txt"), "rb") as f: self.assertEqual(f.read(), text["stamp.txt"].encode())                                      # compared byte for byte by Windows
            for n in ("Automatic updates.bat", "Update prices.bat"):
                t = text[n]; self.assertEqual(t.count("\n"), t.count("\r\n")); self.assertTrue(t.isascii()); self.assertEqual(set(re.findall(r"goto (\w+)", t)), set(re.findall(r"(?m)^:(\w+)", t))); self.assertNotIn("{", t)
                self.assertTrue(all(addon.TASK in l for l in t.split("\r\n") if "schtasks.exe" in l))
            self.assertIn("https://x.github.io/y/addon/stamp.txt", text["Update prices.bat"])

    def test_three_hours_end_to_end(self):
        snap = lambda q: [dict(id=k, item={"id": 13468}, unit_price=400000, quantity=1, time_left="VERY_LONG") for k in range(q)]
        feed = iter([(1797379200, snap(15)), (1797379200, snap(15)), (1797379200 + H, snap(3))])
        fake = mock.Mock()
        def snapshot(rules, house, since=0):
            if house == 116: raise blizzard.ApiError(503, "down")        # the comparison house failing must not matter
            return next(feed)
        fake.snapshot.side_effect = snapshot
        with tempfile.TemporaryDirectory() as d, mock.patch.object(collect, "Blizzard", return_value=fake), mock.patch.object(collect, "config", return_value=CFG), \
                mock.patch.object(catalog, "fetch_live", side_effect=blizzard.ApiError(0, "offline")), \
                mock.patch.dict(os.environ, BNET_CLIENT_ID="a", BNET_CLIENT_SECRET="b"), mock.patch.dict(catalog.load.__globals__):
            catalog.load.__defaults__ = (catalog.fetch_live, None)
            self.assertEqual([collect.main(d) for _ in range(3)], [True, False, True])
            item = Store(os.path.join(d, "data")).items[13468]
            self.assertEqual([r[6] for r in item["h"]], [None, 12]); self.assertEqual(item["ladder"], [[400000, 3, 15]])
            self.assertTrue(os.path.exists(os.path.join(d, "index.html")))

    def test_nothing_is_kept_past_thirty_days(self):
        """Blizzard's API terms (2.18). An older version saved 60 days and daily rows forever: those must go at the first run, from the files too."""
        now = 1797379200; row = lambda k: [now - k * H, 100, 100, 100, 5, 1, 1, 1, 0, 0]
        def oldest(d):
            t = []
            for sub in ("items", "recent"):
                for f in os.listdir(os.path.join(d, sub)):
                    with open(os.path.join(d, sub, f), encoding="utf-8") as h: x = json.load(h)
                    for i in ([x] if sub == "items" else x.values()): t += [r[0] for r in i["h"]] + [r[0] for r in i.get("d", [])]
            return min(t)
        with tempfile.TemporaryDirectory() as d:
            from tracker.store import write
            write(os.path.join(d, "items", "1.json"), dict(id=1, name="a", cat="Herb", h=[row(k) for k in range(60 * 24, 0, -1)], d=[[now - k * 86400, 1, 1, 1, 1, 1, 1] for k in range(200, 60, -1)]))
            write(os.path.join(d, "items", "2.json"), dict(id=2, name="gone", cat="Herb", h=[row(k) for k in range(60 * 24, 40 * 24, -1)], d=[]))     # no longer followed
            write(os.path.join(d, "state.json"), dict(ts=now - H, listings={}, known=[1]))
            cat = dict(items={1: dict(name="a", cat="Herb")})
            for k in range(0, 24 * 9):
                s = Store(d); s.add(now + k * H, {"1": [1, 100, 5, "LONG"]}, cat); s.trim(); s.save()
                self.assertGreater(oldest(d), now + k * H - 30 * 86400)
            self.assertFalse(os.path.exists(os.path.join(d, "items", "2.json"))); self.assertEqual(len(s.items[1]["h"]), 28 * 24 + 1)
        rec = dict(open=[], done=[dict(strat="deal", id=1, ts=now - k * 86400, end=now - k * 86400 + H, cost=1, sell=2, ret=1, won=True) for k in (40, 29, 20)])
        strategies.score(rec, [], {}, now, dict(sells={}), CFG); self.assertEqual(len(rec["done"]), 1)


class Daily(unittest.TestCase):
    NOW = 1797379200 + 5 * H
    def feed(self, house=113, **more):
        day = self.NOW // 86400 * 86400; days = [day - k * 86400 for k in range(89, -1, -1)]
        history = dict(region="eu", house=house, res="1d", days=days, fields=["minp", "mkt", "med", "qty"], items={"1": [[500 + k, 700, 800, 9] for k in range(90)], "2": [None] * 89 + [[5, 5, 5, 5]], "77": [[1, 1, 1, 1]] * 90}, **more)
        items = dict(fields=["id", "name", "sold_per_day"], rows=[[1, "a", 12.345], [2, "b", None], [77, "z", 3]])
        calls = []
        def fetch(path, **q): calls.append((path, q)); return dict(history=history, items=items)[path]
        return fetch, calls
    def store(self):
        s = Store("/nonexistent"); s.state["ts"] = self.NOW; own = [[self.NOW - k * H, 9, 9, 9, 5, 1, 1, 1, 0, 0] for k in range(50, -1, -1)]
        s.items = {1: dict(id=1, h=own, d=[], saved=5), 2: dict(id=2, h=[[self.NOW, 5, 5, 5, 1, 1, None, None, None, None]], d=[], saved=5)}
        return s, dict(items={1: {}, 2: {}})

    def test_one_request_fills_every_item(self):
        from tracker import daily
        s, cat = self.store(); fetch, calls = self.feed(); seen = {}
        daily.run(s, cat, CFG, seen, fetch)
        d = s.items[1]["d"]; self.assertEqual((len(d), d[-1][1], d[0][5]), (25, 586, None))                      # 28 days, less the ones our own hours cover
        self.assertTrue(all(r[0] + 86400 <= s.items[1]["h"][0][0] for r in d)); self.assertNotIn("saved", s.items[1]); self.assertIn("saved", s.items[2])
        self.assertEqual(seen["rates"], {"1": 12.35} if round(12.345, 2) == 12.35 else {"1": round(12.345, 2)})
        self.assertEqual([c[0] for c in calls], ["history", "items"]); self.assertEqual(calls[0][1], dict(region="eu", house=113))
        daily.run(s, cat, CFG, seen, fetch); self.assertEqual(len(calls), 2)                                    # once a day
        s.state["ts"] += 86400; daily.run(s, cat, CFG, seen, fetch); self.assertEqual(len(calls), 4)

    def test_a_bad_answer_changes_nothing(self):
        from tracker import daily
        for fetch in (self.feed(house=110)[0], lambda p, **q: {"x": 1}, lambda p, **q: None, mock.Mock(side_effect=blizzard.ApiError(500, "down"))):
            s, cat = self.store(); seen = {}; daily.run(s, cat, CFG, seen, fetch); self.assertEqual((seen, s.items[1]["d"]), ({}, []))

    def test_fills_in_usual_price_and_sales_until_we_know_better(self):
        one = [[self.NOW, 900, 900, 900, 5, 1, None, None, None, None]]; daily = [[self.NOW - k * 86400, 700, 700, 800, 5, None, None] for k in range(20, 0, -1)]
        d = analysis.describe(one, self.NOW, daily, 40); self.assertEqual((d["typical"], d["rate"], d["signal"]), (700, 40, "Not enough data"))
        d = analysis.describe(one, self.NOW); self.assertEqual((d["typical"], d["rate"]), (None, None))
        own = [[self.NOW - k * H, 900, 900, 900, 5, 1, 2, 2, 0, 0] for k in range(30, -1, -1)]
        d = analysis.describe(own, self.NOW, daily, 40); self.assertEqual((d["typical"], d["rate"]), (900, 48))                                       # ours wins


class Timed(unittest.TestCase):
    """The Daily, 3 days and Weekly trades."""
    NOW = 1797379200
    CAT = dict(vendor={}, sells={1: 0})
    def rows(self, price=lambda k: 1000, sold=lambda k: 40, days=28):
        return [[self.NOW - k * H, price(k), price(k), price(k), 500, 9, sold(k), 5, 0, 0] for k in range(days * 24, -1, -1)]
    def look(self, rows, levels=((800, 1000),), **cfg):
        from tracker import timed
        return timed.find(self.CAT, {1: {}}, {1: list(levels)}, timed.ready({1: rows}, self.NOW), self.NOW, {**CFG, **cfg})
    # Every day it dips to 8s for six hours and is 12s otherwise, and it dips now.
    dip = staticmethod(lambda k: 800 if k % 24 < 6 else 1200)

    def test_finds_a_price_that_usually_comes_back(self):
        calls = self.look(self.rows(self.dip)); self.assertEqual({c["days"] for c in calls}, {1, 3, 7})
        c = calls[0]; self.assertEqual((c["sell"], c["cost"], c["hit"], c["falling"]), (1199, 800, 100, False))
        self.assertEqual(c["profit"], round((1199 * .95 - 800) * c["units"])); self.assertLessEqual(c["units"], 960 * .05)             # 40 an hour, and no more than a twentieth of a day
        week = next(x for x in calls if x["days"] == 7); self.assertGreater(week["units"], c["units"])

    def test_no_call_without_good_evidence(self):
        self.assertEqual(self.look(self.rows()), [])                                                                              # a flat price has nothing in it
        self.assertEqual(self.look(self.rows(self.dip, days=9)), [])                                                              # too new
        self.assertEqual(self.look(self.rows(lambda k: 800 if k < 30 else 1200)), [])                                             # never been this cheap before
        self.assertEqual(self.look(self.rows(self.dip, sold=lambda k: 0)), [])                                                    # nothing sells
        self.assertEqual(self.look(self.rows(self.dip, sold=lambda k: 400 if k % 24 < 6 else 0)), [])                             # sells only while it is cheap
        self.assertEqual([c for c in self.look(self.rows(self.dip), min_timed_profit_copper=10 ** 9) if c["std"]], [])           # only looser ones, for your own thresholds
        half = self.look(self.rows(lambda k: 800 if k % 24 < 6 or (k // 24) % 2 else 1200, sold=lambda k: 40 if (k // 24) % 2 == 0 else 1)); self.assertFalse([c for c in half if c["days"] == 1 and c["std"]]); self.assertTrue(all(c["odds"] < 70 for c in half if c["days"] == 1))

    def test_stops_at_the_price_limit_and_the_most_to_spend(self):
        c = self.look(self.rows(self.dip), levels=[(800, 10), (1190, 5000)])[0]; self.assertEqual((c["units"], c["cost"]), (10, 800)); self.assertLess(c["buy"], 1190)
        for c in self.look(self.rows(self.dip), max_timed_spend_copper=16000): self.assertLessEqual(c["cost"] * c["units"], 16000)

    def test_band_is_where_most_of_it_sells(self):
        from tracker import timed
        past = timed.Past(self.rows(lambda k: 100 if k % 100 < 20 else 500 if k % 100 < 70 else 900, sold=lambda k: 10), self.NOW)
        lo, hi, n, top = timed.band(past); self.assertEqual((lo, hi), (100, 900)); self.assertAlmostEqual(n, 240, 0); self.assertTrue(50 < top < 90)
        self.assertIsNone(timed.band(timed.Past(self.rows(days=3), self.NOW)))

    def test_practice_scores(self):
        from tracker import timed
        rows = self.rows(self.dip); call = dict(days=1, id=1, cost=800, sell=1199, units=50); t0 = self.NOW - 30 * H
        rec = {}; timed.score(rec, [call], {1: [r for r in rows if r[0] <= t0]}, t0, self.CAT, CFG); self.assertEqual(len(rec["timed"]["open"]), 1)
        out = timed.score(rec, [call], {1: rows}, self.NOW, self.CAT, CFG); self.assertEqual((out[1]["n"], out[1]["sold"], out[1]["won"]), (1, 1, 1)); self.assertAlmostEqual(out[1]["ret"], (1199 * .95 / 800 - 1) * 100, 0)
        rec = {}; flat = self.rows(lambda k: 700); timed.score(rec, [call], {1: [r for r in flat if r[0] <= t0]}, t0, self.CAT, CFG)
        out = timed.score(rec, [], {1: flat}, self.NOW, self.CAT, CFG); self.assertEqual((out[1]["sold"], out[1]["won"]), (0, 0)); self.assertLess(out[1]["ret"], -15)
        rec["timed"]["done"][0]["ts"] -= 40 * 86400; timed.score(rec, [], {}, self.NOW, self.CAT, CFG); self.assertEqual(rec["timed"]["done"], [])


class Sales(unittest.TestCase):
    def test_how_many_must_sell_depends_on_price(self):
        from tracker.strategies import sells_enough
        cfg = collect.config(); ok = lambda price, n: sells_enough(price, n, cfg)
        self.assertEqual([ok(1999, 50), ok(1999, 51), ok(2000, 10), ok(2000, 9.9), ok(500000, 12)], [False, True, True, False, True])     # cheap goods: over 50 a day
        info = dict(min=1000, typical=1500, low=1000, sold24=40, rate=40, sold_before=10, qty=200, signal="Moving", change24=0, change72=0, stock_hours=9, timing=None)
        find = lambda cat={}, **d: [c["strat"] for c in strategies.find({"vendor": {}, "sells": {}, "recipes": [], **cat}, {1: {**info, **d}}, {1: [(1000, 50)]}, {1: []}, [], None, 1797379200, {**cfg, "min_chance_profit_copper": 0})]
        self.assertEqual(find(), []); self.assertIn("deal", find(rate=101)); self.assertEqual(find(cat=dict(plain={1}), rate=101), [])


class Workshop(unittest.TestCase):
    """Two herbs at 1s make a potion that usually sells for 5s."""
    NOW = 1797379200
    def look(self, price=lambda k: 500, sold=lambda k: 40, herb=100, usual=None, plain=(), qty=1, transmute=False, **cfg):
        from tracker import timed, workshop
        row = lambda p, s: lambda k: [self.NOW - k * H, p(k), p(k), p(k), 900, 9, s(k), 5, 0, 0]
        rows = {1: [row(lambda k: herb, lambda k: 400)(k) for k in range(28 * 24, -1, -1)], 2: [row(price, sold)(k) for k in range(28 * 24, -1, -1)]}
        info = {i: analysis.describe(r, self.NOW) for i, r in rows.items()}
        if usual: info[2]["typical"] = usual
        cat = dict(vendor={}, sells={}, plain=plain, recipes=[dict(product=2, qty=qty, reagents=[[1, 2]], transmute=transmute, prof="alchemy")])
        return workshop.find(cat, info, {1: [(herb, 10 ** 6)], 2: [(price(0), 900)]}, timed.ready(rows, self.NOW), {**CFG, **cfg})

    def test_list_now_when_the_price_is_normal_and_sells_daily(self):
        c, = self.look(); self.assertEqual((c["when"], c["days"], c["cost"], c["sell"], c["hit"]), ("now", 1, 200, 499, 100)); self.assertIn("List it now: it is around its usual price", c["why"])
        self.assertEqual(c["profit"], round((499 * .95 - 200) * c["units"])); self.assertLessEqual(c["units"], 960 * .05)

    def test_cheap_to_make_is_no_reason_to_sell(self):
        # It has fallen from 5s to 4s and never came back. It still pays at today's price and sells within a day, so it's shown, with a note.
        c, = self.look(price=lambda k: 400 if k < 60 else 500, herb=1); self.assertEqual((c["when"], c["sell"]), ("now", 399)); self.assertIn("still pays at today's price", c["why"])

    def test_make_now_but_hold(self):
        dip = lambda k: 350 if k % 96 < 30 else 500                                              # every four days it dips for a bit over a day
        c, = self.look(price=dip); self.assertEqual((c["when"], c["days"], c["sell"]), ("hold", 3, 499)); self.assertIn("hold it", c["why"]); self.assertIn("30% under its usual price", c["why"]); self.assertIn("within 3 days", c["why"])

    def test_left_out(self):
        self.assertEqual(self.look(herb=300), [])                                                # costs more than it sells for
        self.assertEqual(self.look(sold=lambda k: 0), []); self.assertEqual(self.look(sold=lambda k: 1 if k % 24 == 0 else 0), [])      # hardly ever sells
        self.assertEqual(self.look(plain={2}), [])                                               # uncommon gear is for disenchanting

    def test_waiting_advice_for_anything_you_hold(self):
        from tracker import timed
        rows = lambda p: [[self.NOW - k * H, p(k), p(k), p(k), 900, 9, 40, 5, 0, 0] for k in range(28 * 24, -1, -1)]
        self.assertEqual(timed.better_later(timed.Past(rows(lambda k: 350 if k % 96 < 30 else 500), self.NOW), 350), (499, 3, 100))
        self.assertIsNone(timed.better_later(timed.Past(rows(lambda k: 500), self.NOW), 500))

    def test_uncommon_gear_is_never_bought_to_resell(self):
        from tracker import timed
        cat = dict(facts={"5": [2, 40, 4], "6": [3, 40, 4], "7": [2, 40, 0], "8": [1, 40, 2]}); self.assertEqual(catalog.plain_gear(cat), {5, 8})
        rows = {1: [[self.NOW - k * H, 800 if k % 24 < 6 else 1200, 1, 1, 500, 9, 40, 5, 0, 0] for k in range(28 * 24, -1, -1)]}; look = lambda **c: timed.find({"vendor": {}, "sells": {}, **c.pop("cat", {})}, {1: {}}, {1: [(800, 1000)]}, timed.ready(rows, self.NOW), self.NOW, {**CFG, **c})
        self.assertTrue(look()); self.assertEqual(look(cat=dict(plain={1})), []); self.assertEqual(look(min_sales_per_day_cheap=1000), [])      # nor anything that sells too slowly


if __name__ == "__main__": unittest.main()


class Release118(unittest.TestCase):
    def test_items_known_only_by_number_get_their_names(self):
        cat = dict(items={1: dict(name="Item 1", cat="Material"), 2: dict(name="Herb", cat="Herb")}, names={2: "Herb"},
                   recipes=[dict(product=3, qty=1, reagents=[[1, 2], [2, 1]])])
        asked, cache = [], {}
        def lookup(i):
            asked.append(i)
            if i == 3: raise blizzard.ApiError(0, "blip")
            return {1: "Small Obsidian Shard"}.get(i)
        self.assertEqual(sorted(catalog.unnamed(cat)), [1, 3])
        catalog.fill_names(cat, cache, lookup, now=1000)
        self.assertEqual(cat["items"][1]["name"], "Small Obsidian Shard"); self.assertEqual(cat["names"][1], "Small Obsidian Shard")
        self.assertNotIn("3", cache)                                              # a blip is asked again next time
        asked.clear(); catalog.fill_names(cat, cache, lookup, now=2000); self.assertEqual(asked, [3])     # the cache answers for 1
        cache["3"] = ["", 2000]; asked.clear(); catalog.fill_names(cat, cache, lookup, now=3000); self.assertEqual(asked, [])     # unknown: asked again after a week
        catalog.fill_names(cat, cache, lambda i: "Thing", now=2000 + 8 * 86400); self.assertEqual(cat["names"][3], "Thing")
        cat2 = dict(items={i: dict(name=f"Item {i}") for i in range(100)}, names={}, recipes=[])
        self.assertEqual(catalog.fill_names(cat2, {}, lambda i: "x", now=1, most=10), 10)

    def test_raid_openings_from_the_news(self):
        from tracker import news
        now = 1797379200                                                          # Sat 19 Dec 2026
        state = {"entries": [{"ts": now - 86400, "text": "Blackwing Lair opens on January 13 for all realms."},
                             {"ts": now - 86400, "text": "Molten Core loot tables were updated."},
                             {"ts": now - 86400, "text": "The raid is now available on December 20, 2026."}]}
        ev = news.events(state, now, [["2026-12-23", "Zul'Gurub"]])
        self.assertEqual([n for _, n in ev], ["a raid opening", "Zul'Gurub", "Blackwing Lair"])
        self.assertEqual(time.strftime("%Y-%m-%d %H", time.gmtime(ev[-1][0])), "2027-01-13 04")

    def test_addon_gets_the_reset_and_openings_and_the_updater_keeps_the_trades_file(self):
        from tests.test_addon import SUMMARY
        lua = addon.data_lua({**SUMMARY, "reset": [2, 4], "events": [[1797500000, "Blackwing Lair"]]})
        self.assertIn("reset={2,4},", lua); self.assertIn('events={{1797500000,"Blackwing Lair"}},', lua)
        self.assertIn('xcopy /d /y /q "%%A\\SavedVariables\\MarketTrader.lua" "%DOCS%\\"', addon.BAT)
        self.assertIn("Documents\\Market Trader", addon.BAT)


class Release120(unittest.TestCase):
    NOW = 1797379200                                                       # a Saturday, midnight UTC

    def cycle_rows(self, dear_sales=True, trend=0.0, wed=0.0):
        rows = []
        for k in range(28 * 24, -1, -1):
            t = self.NOW - k * H; h, wd = t // H % 24, (t // 86400 + 3) % 7
            p = 800 if h == 3 else 1200 if 11 <= h <= 14 else 1000
            p = round(p * (1 - trend) ** (k / 24) * (1 + wed if wd == 2 else 1))
            sold = (10 if 11 <= h <= 13 else 1) if dear_sales else 3
            rows.append([t, p, p, p, 100, 5, sold, 0, 0, 0])
        return rows

    def test_daily_cycle_hours_how_often_and_when_it_sells(self):
        b = analysis.best_hours(self.cycle_rows(), self.NOW, "UTC")
        self.assertEqual(b["buy"], 3); self.assertIn(b["sell"], (12, 13)); self.assertEqual(b["held"], 100)
        self.assertEqual(b["peak"], 11); self.assertEqual(b["peak_share"], round(100 * 30 / (30 + 21)))
        rows = self.cycle_rows()
        for r in rows:                                                    # dearest at 05:00 only because nothing sells then: not a selling hour
            if r[0] // H % 24 == 5: r[2], r[6] = 1500, 0
        self.assertNotEqual(analysis.best_hours(rows, self.NOW, "UTC")["sell"], 5)

    def test_weekday_check_takes_out_the_trend(self):
        flat = strategies.weekly(self.cycle_rows(trend=.01), self.NOW, "UTC")
        self.assertLess(max(flat.values()) - min(flat.values()), .02)       # falling 1% a day is not a weekday pattern
        wed = strategies.weekly(self.cycle_rows(trend=.01, wed=.1), self.NOW, "UTC")
        self.assertGreater(wed[2], 1.05)

    def test_cycle_strategy_and_its_export(self):
        cfg = collect.config()
        info = dict(min=1000, typical=1000, low=1000, sold24=300, rate=300, sold_before=300, qty=500, signal="Moving", change24=0, change72=0, stock_hours=9, timing=None)
        hours = {1: analysis.best_hours(self.cycle_rows(), self.NOW, "UTC")}
        find = lambda h, **d: [c for c in strategies.find({"vendor": {}, "sells": {}, "recipes": [], "items": {1: dict(name="Herb", cat="Herb")}}, {1: {**info, **d}}, {1: [(1000, 500)]}, {1: []}, [], None, self.NOW, {**cfg, "min_chance_profit_copper": 0}, h) if c["strat"] == "cycle"]
        c = find(hours)[0]
        p = analysis.day_pattern(hours[1]["groups"], analysis.local(self.NOW, "UTC")[1])
        self.assertAlmostEqual(c["buy"], 1000 * p["low"] / 1000 * 1.02, delta=1); self.assertIn("usually cheapest around 03:00", c["why"]); self.assertEqual(c["hours"][:3], [3, p["sell"], 100])
        self.assertIn(c["group"], ("wk", "fs", "su")); self.assertTrue(c["why"].startswith("On "))
        weak = {k: ({**v, "held": 60} if k != "busy" else v) for k, v in hours[1]["groups"].items()}
        self.assertEqual(find({1: {**hours[1], "groups": weak}}), [])                                     # 164: doesn't hold often enough on this kind of day
        self.assertEqual(find({}), [])
        from tests.test_addon import SUMMARY
        lua = addon.data_lua({**SUMMARY, "items": [{**SUMMARY["items"][0], "timing": {**hours[1], "days": 28}}]})
        self.assertIn("cycle={\n[%d]={3,%d,100,11,59,{" % (SUMMARY["items"][0]["id"], hours[1]["sell"]), lua)
        self.assertIn("wk={3,", lua); self.assertIn("busy" not in lua and "}," or "", lua)


class Release121(unittest.TestCase):
    NOW = 1797379200

    def test_usual_price_catches_up_after_a_crash(self):
        rows = [[self.NOW - k * H, 1000 if k > 48 else 500, 1000 if k > 48 else 500, 1000, 900, 9, 40, 5, 0, 0] for k in range(10 * 24, -1, -1)]
        d = analysis.describe(rows, self.NOW); self.assertEqual(d["typical"], 500); self.assertEqual(d["dropped"], 50)
        rows = [[self.NOW - k * H, 1000 if k > 20 else 500, 1000 if k > 20 else 500, 1000, 900, 9, 40, 5, 0, 0] for k in range(10 * 24, -1, -1)]
        self.assertEqual(analysis.describe(rows, self.NOW)["typical"], 1000)                        # one low day isn't a crash yet

    def test_cooldown_crafts_and_looser_suggestions(self):
        w = Workshop("look")
        c, = w.look(); self.assertTrue(c["std"]); self.assertEqual(c["odds"] >= 70, True); self.assertIn("margin", c)
        c, = w.look(min_chance_profit_copper=10 ** 9); self.assertFalse(c["std"])                     # still sent, for your own thresholds
        dip = lambda k: 400 if k % 72 < 40 else 500                                                   # cheap for most of each 3 days
        made = w.look(price=dip, transmute=True, crafts_per_batch=1)
        self.assertTrue(made and made[0]["units"] == 1)
        lua = addon.data_lua({**__import__("tests.test_addon", fromlist=["SUMMARY"]).SUMMARY, "workshop": [dict(c, odds=62)], "timed": [dict(days=1, id=13463, buy=1, cost=1, sell=2, units=1, hit=80, odds=71, falling=False, allow=0)]})
        self.assertIn(",62},", lua); self.assertIn('{1,13463,1,1,2,1,80,0,0,71,2,""},', lua); self.assertIn("dmf={}", lua)


class Release123(unittest.TestCase):
    def test_forever_names_win(self):
        cat = catalog.build(collect.config(), {"9206": "Elixir of Greater Strength", "3391": "Elixir of Ogre Strength"})
        self.assertEqual(cat["names"][9206], "Elixir of Greater Strength"); self.assertEqual(cat["names"][3391], "Elixir of Ogre Strength")


class Release125(unittest.TestCase):
    """The Recipes page: recipes worth making today, or on some of the last 14 days, and where to get them."""
    NOW = 1797379200
    def book(self, price, herb=100, made=()):
        from tracker import timed, workshop
        row = lambda p: lambda k: [self.NOW - k * H, p(k), p(k), p(k), 900, 9, 40, 5, 0, 0]
        rows = {1: [row(lambda k: herb)(k) for k in range(28 * 24, -1, -1)], 2: [row(price)(k) for k in range(28 * 24, -1, -1)]}
        cat = dict(vendor={}, sells={}, plain=(), names={}, recipes=[dict(product=2, qty=1, reagents=[[1, 2]], transmute=False, prof="alchemy",
                   learn=dict(skill=150, items=[3], **{"from": "Vendor"}, info="Kendor Kabonka", cost=20000, auction=15000, name="Recipe: Potion"))])
        return workshop.learnbook(cat, timed.ready(rows, self.NOW), [dict(id=i) for i in made], {**CFG, "timezone": "Europe/London"})

    def test_sometimes_worth_making(self):
        # Pays on 4 of the last 14 days (every fourth day the potion sells for 5s, otherwise 2s), never today.
        b = self.book(lambda k: 500 if (k // 24) % 4 == 1 else 200)[2]
        self.assertEqual((b["days"], b["of"], b["source"], b["info"], b["cost"], b["auction"], b["item"]), (4, 14, "Vendor", "Kendor Kabonka", 20000, 15000, "Recipe: Potion"))
        self.assertEqual(b["good"], round(500 * .95 - 200))                                      # a good day: 4s 75c back, 2s of herbs
        self.assertEqual(self.book(lambda k: 200), {})                                            # never pays: not listed
        self.assertEqual(self.book(lambda k: 200, made=(2,))[2]["days"], 0)                       # worth making today counts on its own

    def test_exported_for_the_addon(self):
        from tracker import addon
        from tests import test_addon
        s = dict(test_addon.SUMMARY, learnbook={2: dict(source="Vendor", info='Kendor "K"', cost=20000, auction=0, days=3, of=14, weekday=2, good=250, prof="alchemy", skill=150, item=None)})
        text = addon.data_lua(s)
        self.assertIn('learnbook={\n[2]={"Vendor","Kendor \\"K\\"",20000,0,3,14,2,250,"alchemy",150,false},', text)


class Release126(unittest.TestCase):
    """Honest chances, and selling into high prices."""
    NOW = 1797379200

    def test_table_from_model_chance_to_real(self):
        from tracker import calibrate
        bins = {d: [[0, 0] for _ in range(calibrate.BINS)] for d in calibrate.PERIODS}
        for k, (n, won) in {4: (100, 60), 8: (200, 170), 9: (50, 40), 14: (300, 285)}.items(): bins[1][k] = [n, won]     # 45% said, 85% sold; then 80% where it should rise
        tab = calibrate.table(bins)
        self.assertEqual([p[0] for p in tab[1]], [.225, .435, .725])                            # 40% and 45% pooled: the table never goes down
        self.assertTrue(all(b[1] >= a[1] for a, b in zip(tab[1], tab[1][1:])))
        self.assertLess(tab[1][-1][1], .95); self.assertGreater(tab[1][-1][1], .9)              # a little under what was seen
        self.assertAlmostEqual(calibrate.apply(tab, 1, .435), tab[1][1][1]); self.assertEqual(calibrate.apply(tab, 3, .5), .5)     # no table for 3 days: unchanged
        mid = calibrate.apply(tab, 1, .6); self.assertTrue(tab[1][1][1] < mid < tab[1][2][1])
        self.assertEqual(calibrate.apply(tab, 1, .99), tab[1][-1][1]); self.assertLessEqual(calibrate.apply({1: [[.1, .99], [.9, 1]]}, 1, .95), 1)

    def test_worked_out_once_a_day_and_used_by_the_chances(self):
        from tracker import calibrate, timed
        record = {"checked": {"done": [dict(days=1, model=30, sold=True)] * 20}}
        tab = calibrate.refresh(record, {}, self.NOW)                                           # no history: only what was followed counts
        self.assertEqual(record["calibration"]["day"], int(self.NOW // 86400)); self.assertIn(1, tab) if tab else None
        record["calibration"]["table"] = {1: [[.2, .8], [.6, .9]]}
        self.assertEqual(calibrate.refresh(record, {}, self.NOW + 3600), {1: [[.2, .8], [.6, .9]]})      # same day: kept
        rows = [[self.NOW - k * H, 100, 100, 100, 50, 9, 20, 5, 0, 0] for k in range(20 * 24, -1, -1)]
        p = timed.Past(rows, self.NOW)
        raw = timed.chance(p, 100, 99, 1, raw=True)[0]
        timed.CAL.clear(); timed.CAL.update({1: [[0, .5], [1, .9]]})
        try:
            odds = timed.chance(p, 100, 99, 1)[0]
            self.assertAlmostEqual(odds, .5 + .4 * raw); self.assertAlmostEqual(odds.model, raw)    # the real chance, still knowing the model's
        finally: timed.CAL.clear()

    def test_what_is_left_after_buying(self):
        from tracker.timed import left_after
        self.assertEqual(left_after([(100, 5), (150, 10), (300, 2)], 5), 150); self.assertEqual(left_after([(100, 5), (150, 10)], 3), 100); self.assertIsNone(left_after([(100, 5)], 9))

    def test_sells_into_a_high_price(self):
        from tracker import timed, workshop
        # Usually 1s 20c and selling briskly; today 3s, higher than it has ever sold. Made for 50c.
        rows = lambda price: [[self.NOW - k * H, price(k), price(k), price(k), 400, 40, 60, 10, 0, 0] for k in range(20 * 24, -1, -1)]
        hist = {1: rows(lambda k: 25), 2: rows(lambda k: 300 if k == 0 else 120)}
        cat = dict(vendor={}, sells={}, plain=(), names={}, recipes=[dict(product=2, qty=1, reagents=[[1, 2]], transmute=False, prof="alchemy")])
        pasts = timed.ready(hist, self.NOW)
        info = {1: dict(min=25, typical=25), 2: dict(min=300, typical=120)}
        books = {1: [(25, 5000)], 2: [(300, 50)]}
        made = workshop.find(cat, info, books, pasts, {**CFG, "min_chance_profit_copper": 0, "export_profit_copper": 0})
        self.assertEqual(len(made), 1); c = made[0]
        self.assertLess(c["sell"], 299); self.assertIn("The price is high today", c["why"]); self.assertIn("still pays", c["why"])


class SlowDay(unittest.TestCase):
    # 99: a slow day's sales: of the last 14 whole days, the one that 9 in 10 beat.
    def test_slow_day(self):
        from tracker import analysis as a
        now = 1797379200
        rows = []
        for d in range(14):
            per = 100 + d * 10                                   # 2,400 to 5,520 a day
            for h in range(24):
                rows.append([now - d * 86400 - h * 3600, 100, 100, 100, 500, 5, per, 0, 0, 0])
        rows.sort()
        d = a.describe(rows, now)
        self.assertEqual(d["slow"], 2400)                       # 14 days: the slowest is the one 9 in 10 beat


class Honest(unittest.TestCase):
    """153, 154: the practice record judged the way a real trade goes, and only proven trades suggested."""
    def rows(self, start, prices, sold, listings=10):
        # T, MIN, LOW, MED, QTY, N, SOLD, ADDED, CANC, EXP
        return [[start + k * 3600, p, p, p, 100, listings, s, 0, 0, 0] for k, (p, s) in enumerate(zip(prices, sold))]

    def test_pays_the_later_price_and_shares_less_when_crowded(self):
        from tracker import timed
        cfg = dict(deposit_percent_of_vendor_price=5, auction_house_cut_percent=5)
        t0 = 1_000_000
        call = dict(days=1, id=7, cost=100, sell=130, units=10, ts=t0)
        h = {7: self.rows(t0 + 3600, [120] + [130] * 30, [0] + [20] * 30)}
        rec = {"timed": {"done": [], "open": [dict(call)]}}
        out = timed.honest(rec, [], h, t0 + 2 * 86400, {"sells": {7: 20}}, cfg)
        done = rec["honest"]["done"][0]
        self.assertEqual(done["paid"], 120)                                   # the price an hour later
        self.assertTrue(done["sold"]); self.assertEqual(out[1]["n"], 1)
        self.assertAlmostEqual(done["ret"], round((130 * .95 / 120 - 1) * 100, 1), places=1)
        crowded = {7: self.rows(t0 + 3600, [100] + [130] * 23, [0] + [4] * 23, listings=200)}
        rec2 = {"timed": {"done": [], "open": [dict(call)]}}
        timed.honest(rec2, [], crowded, t0 + 2 * 86400, {"sells": {7: 20}}, cfg)
        self.assertFalse(rec2["honest"]["done"][0]["sold"])                   # 200 listings: a 5% share of 4 an hour isn't 10 in a day

    def test_proven_and_paused(self):
        from tracker import timed
        now = 10_000_000 * 3
        day = now // 86400
        rec = {"verdicts": {"3:9": [[day - 20 + k, 1, 14, 0] for k in range(5)]}}
        e = timed.proven(rec, now)[(3, 9)]; self.assertEqual(e["state"], 1); self.assertIn("5 of 5", e["why"])
        rec["verdicts"]["3:9"] += [[day - 3, 0, -5, 0], [day - 2, 0, -8, 0]]
        e = timed.proven(rec, now)[(3, 9)]; self.assertEqual(e["state"], 0); self.assertIn("paused", e["why"])
        rec = {"verdicts": {"deal:9": [[day - 5, 1, 6, 0]] * 6}}                       # pays, but under the 10% margin
        self.assertIn("under the 10% margin", timed.proven(rec, now)[("deal", 9)]["why"])
        rec = {"verdicts": {"deal:9": [[day - 5, 1, 20, 0]] * 3}}                      # daily kinds need five
        self.assertEqual(timed.proven(rec, now)[("deal", 9)]["state"], 3)
        rec = {"verdicts": {"w:9": [[day - 9, 1, 30, 1], [day - 2, 1, 25, 1]]}}         # only judged on the weeks that found it
        e = timed.proven(rec, now)[("w", 9)]; self.assertEqual(e["state"], 3); self.assertIn("not yet judged", e["why"])
        rec = {"verdicts": {"w:9": [[day - 9, 1, 30, 0], [day - 2, 1, 12, 0]]}}
        e = timed.proven(rec, now)[("w", 9)]; self.assertEqual(e["state"], 1); self.assertTrue(e["tight"] is False)

    def test_relist_rate_and_cost(self):
        from tracker import analysis
        now = 2_000_000_000
        rows = [[now - k * 3600, 100, 100, 100, 50, 5, 2, 3, 1, 3] for k in range(100)]     # 2 sold, 4 failed an hour
        self.assertEqual(analysis.relist_rate(rows, now), 2.0)
        cat = {"sells": {1: 100}, "relist": {1: 2.0}}
        self.assertAlmostEqual(analysis.fee(1, cat, {"deposit_percent_of_vendor_price": 20, "failed_posts_per_sale": .6}), 40)


class History(unittest.TestCase):
    def test_history_line(self):
        from tracker import analysis
        now = 2_000_000_000
        rows = [[now - k * 3600, 1000 + k, 0, 0, 50, 5, 1, 0, 0, 0] for k in range(24 * 28)]
        line = analysis.history_line(rows, now)
        start, p, q, d = line.split("|")
        self.assertEqual(len(p.split(",")), 84); self.assertEqual(len(d.split(",")), 28)
        self.assertEqual(int(q.split(",")[-1], 36), 50)
        self.assertIsNone(analysis.history_line(rows[:5], now))


class Darkmoon(unittest.TestCase):
    def test_card_and_deck_prices(self):
        raw = [{"item": {"id": 19227}, "buyout": 50000, "quantity": 1}, {"item": {"id": 19227}, "buyout": 45000, "quantity": 1},
               {"item": {"id": 19228}, "buyout": 300000, "quantity": 1}, {"item": {"id": 2589}, "unit_price": 10, "quantity": 20}]
        self.assertEqual(collect.dmf_prices(raw), {19227: [45000, 2], 19228: [300000, 1]})


class DarkmoonFollowed(unittest.TestCase):
    def test_cards_followed_and_seeded_first(self):
        from tracker import catalog
        self.assertEqual(len(catalog.DARKMOON), 36); self.assertEqual(catalog.DARKMOON[19228], "Beasts Deck"); self.assertEqual(catalog.DARKMOON[19276], "Ace of Portals")


class WeeklyCycle(unittest.TestCase):
    def test_finds_a_steady_weekly_cycle(self):
        from tracker import timed
        from datetime import datetime, timezone
        start = int(datetime(2026, 11, 30, tzinfo=timezone.utc).timestamp())          # a Monday
        rows = []
        for h in range(24 * 28):
            t = start + h * 3600; wd = datetime.fromtimestamp(t, timezone.utc).weekday()
            price = 1000 * (0.85 if wd == 5 else 1.15 if wd == 2 else 1.0)
            rows.append([t, int(price), int(price), int(price), 100, 10, 20, 0, 0, 0])
        c = timed.weekly_cycle(rows, rows[-1][0], "UTC")
        self.assertEqual((c["cheap"], c["dear"]), (5, 2)); self.assertGreaterEqual(c["swing"], 25); self.assertEqual(c["held"], c["weeks"])
        flat = [[r[0], 1000, 1000, 1000, 100, 10, 20, 0, 0, 0] for r in rows]
        self.assertEqual(timed.weekly_cycles({1: flat}, {1: {"sold24": 500}}, rows[-1][0], "UTC"), {})


class Release142(unittest.TestCase):
    """164, 165, 173."""
    START = 1795996800                                                       # Monday 30 November 2026, 00:00 UTC

    def rows(self, days=28, weekend_only=False, cheap_min=False):
        from datetime import datetime, timezone
        out = []
        for k in range(days * 24):
            t = self.START + k * H; d = datetime.fromtimestamp(t, timezone.utc); wd, h = d.weekday(), d.hour
            swing = wd in (4, 5) or not weekend_only
            low = 800 if swing and h == 3 else 1200 if swing and 18 <= h <= 20 else 1000
            out.append([t, 100 if cheap_min else low, low, low, 500, 9, 10 if 18 <= h <= 20 else 2, 0, 0, 0])
        return out

    # 164: the daily swing is worked out for each kind of day; a weekend-only swing doesn't show on a Tuesday.
    def test_day_groups(self):
        rows = self.rows(weekend_only=True); now = rows[-1][0]
        g = analysis.day_patterns(rows, now, "UTC")
        self.assertIn("fs", g); self.assertEqual((g["fs"]["buy"], g["fs"]["sell"]), (3, 19)); self.assertEqual(g["fs"]["held"], 100)
        self.assertNotIn("wk", g)                                                         # no swing Monday to Thursday
        self.assertIsNone(analysis.day_pattern(g, 1)); self.assertEqual(analysis.day_pattern(g, 4)["group"], "fs")
        self.assertEqual(len(g["busy"]), 7)
        self.assertEqual(analysis.day_pattern(analysis.day_patterns(self.rows(), now, "UTC"), 1)["own"], "wk")   # every day: its group first

    # 165: weekly cycles use the main price, not the single cheapest unit, and no more than are usually there.
    def test_weekly_main_price_and_amount(self):
        from tracker import timed
        from datetime import datetime, timezone
        rows = []
        for h in range(24 * 28):
            t = self.START + h * 3600; wd = datetime.fromtimestamp(t, timezone.utc).weekday()
            price = int(1000 * (0.85 if wd == 5 else 1.15 if wd == 2 else 1.0))
            rows.append([t, 5, price, price, 200, 10, 20, 0, 0, 0])                         # one odd unit at 5c the whole time
        c = timed.weekly_cycle(rows, rows[-1][0], "UTC")
        self.assertEqual((c["cheap"], c["dear"]), (5, 2)); self.assertEqual(c["there"], 20); self.assertGreater(c["low"], 500)
        out = timed.weekly_cycles({1: rows}, {1: {"sold24": 2000}}, rows[-1][0], "UTC")
        self.assertEqual(out[1]["units"], 20)                                              # a twentieth of sales would be 100

    # 173: a past event leaves verdicts (no prices); its kind's plan shows the week before the next one, Early until it repeats.
    def test_events_learn_and_plan(self):
        from tracker import events
        s = events._ts("2026-12-07 04:00")
        rows = [[t, 1000 if t < s else 1400, 1000 if t < s else 1400, 1000, 100, 9, 20, 0, 0, 0] for t in range(s - 5 * 86400, s + 6 * 86400, 3600)]
        flat = [[t, 1000, 1000, 1000, 100, 9, 20, 0, 0, 0] for t, *_ in rows]
        record = {}
        events.learn(record, {1: rows, 2: flat}, s + 8 * 86400, .05, {1: 500, 2: 500})
        self.assertEqual([v[1] for v in record["event_verdicts"]["dmf:1"]], [1]); self.assertEqual(record["event_verdicts"]["dmf:2"][0][1], 0)
        self.assertNotIn("1000", json.dumps(record["event_verdicts"]["dmf:1"]))                # a return, not a price
        events.learn(record, {1: rows}, s + 8 * 86400, .05, {1: 500}); self.assertEqual(len(record["event_verdicts"]["dmf:1"]), 1)   # once per event
        p = events.plans(record, events._ts("2027-01-01 04:00"))
        self.assertEqual(p["dmf"][0][:3], (1, 1, 1)); self.assertFalse(p["dmf"][0][4])     # one event: Early
        self.assertNotIn(2, [x[0] for x in p["dmf"]])

    # 173: test realm notes are read with the hotfixes but never pause anything.
    def test_test_realm_notes_never_pause(self):
        from tracker import news
        e = dict(key="k", ts=1797000000, date="2026-12-16", section="", text="Dreamfoil now drops twice as often.", way="more", strong=True, ids=[13463], url="u", ptr=True)
        self.assertEqual(news.paused({"entries": [e]}, 1797000000 + 3600, []), {})
        self.assertIn(13463, news.paused({"entries": [{**e, "ptr": False}]}, 1797000000 + 3600, []))
        topics = {"topic_list": {"topics": [{"id": 9, "title": "WoW Forever 1.60.2 PTR Development Notes", "created_at": "2026-12-16T18:00:00.000Z"},
                                            {"id": 8, "title": "Midnight PTR Development Notes", "created_at": "2026-12-16T18:00:00.000Z"}]}}
        found = news.discover({}, 1797000000, get=lambda url: topics)
        self.assertEqual(list(found), ["9"]); self.assertTrue(found["9"]["ptr"])


class Release143(unittest.TestCase):
    # 175: a cheap day that never came within the limit is a failed week; 174: no practice buy while it's over the limit.
    def test_missed_cheap_day(self):
        from tracker import timed
        from datetime import datetime, timezone
        start = 1795996800                                                    # Monday 30 November 2026
        c = dict(cheap=6, dear=2, low=1000, high=1300, gap=3, units=5)
        sunday = start + 6 * 86400
        rows = [[t, 1500, 1500, 1500, 100, 9, 10, 0, 0, 0] for t in range(sunday, sunday + 86400, 3600)]
        record = {}
        timed.missed_cycles(record, {1: c}, {1: rows}, {1: {"typical": 1200}}, sunday + 86400 + 3600, "UTC")
        self.assertEqual(record["verdicts"]["w:1"][0][1], 0)
        timed.missed_cycles(record, {1: c}, {1: rows}, {1: {"typical": 1200}}, sunday + 86400 + 7200, "UTC"); self.assertEqual(len(record["verdicts"]["w:1"]), 1)   # once
        cheap = [[t, 900, 900, 900, 100, 9, 10, 0, 0, 0] for t in range(sunday, sunday + 86400, 3600)]
        r2 = {}; timed.missed_cycles(r2, {1: c}, {1: cheap}, {1: {"typical": 1200}}, sunday + 86400 + 3600, "UTC"); self.assertNotIn("verdicts", r2)
        self.assertEqual(timed.cycle_calls({1: c}, {1: {"low": 1500, "typical": 1200}}, sunday + 3600, "UTC"), [])
        self.assertEqual(len(timed.cycle_calls({1: c}, {1: {"low": 900, "typical": 1200}}, sunday + 3600, "UTC")), 1)


class Release144(unittest.TestCase):
    find, setup = Strategies.find, Strategies.setup

    # 193: crowded markets: over 3 days of sales listed means one at most; over a week, nothing.
    def test_crowded(self):
        c = self.find(*self.setup(qty=400), [(800, 10), (850, 50), (900, 50)])["deal"]
        self.assertEqual(c["units"], 1); self.assertIn("Crowded: 400 listed for 100 sales a day", c["why"])
        self.assertNotIn("deal", self.find(*self.setup(qty=800), [(800, 10), (850, 50), (900, 50)]))

    # 194: volatile items are counted at the lower of today's and the usual price.
    def test_volatile(self):
        plain = self.find(*self.setup(), [(800, 10), (850, 50), (900, 50)])["deal"]
        cat, info = self.setup(volatile=80, typical=950)
        c = self.find(cat, info, [(800, 10), (850, 50), (900, 50)])
        self.assertTrue("deal" not in c or c["deal"]["profit"] < plain["profit"])
        if "deal" in c: self.assertIn("Volatile", c["deal"]["why"])
        rows = [[1797379200 - k * 3600, 1000 if k > 72 else 1700, 1000 if k > 72 else 1700, 1000, 50, 5, 2, 0, 0, 0] for k in range(10 * 24, -1, -1)]
        self.assertEqual(analysis.describe(rows, 1797379200)["volatile"], 70)
        self.assertNotIn("volatile", analysis.describe([[r[0], 1000, 1000, 1000, 50, 5, 2, 0, 0, 0] for r in rows], 1797379200))

    # 192: an item's own failed-listing rate is no longer capped at 3.
    def test_relist_not_capped(self):
        mk = lambda exp: [[1797379200 - k * 3600, 1000, 1000, 1000, 50, 5, 2, 0, 0, exp] for k in range(48)]
        rates = analysis.relist_rates({1: mk(2), 2: mk(2), 3: mk(30)}, 1797379200, .6)
        self.assertEqual(rates[1], .6); self.assertGreater(rates[3], 3)

    # 191: disenchant values carry the Salvager; 190: make-and-disenchant is judged on what the materials fetch.
    def test_disenchant_practice(self):
        from tracker import timed
        now = 1797379200
        record = {"honest": {"open": [dict(kind="disenchant", days=1, id=5, cost=1000, sell=1500, units=4, ts=now - 2 * 86400, mats=[[16204, 2.0]])], "done": []}}
        hist = {16204: [[now - 86400 + k * 600, 600, 600, 600, 100, 5, 1, 0, 0, 0] for k in range(-6, 7)], 5: []}
        timed.honest(record, [], hist, now, {"sells": {}}, CFG)
        v = record["verdicts"]["disenchant:5"][0]
        self.assertEqual(v[1], 1); self.assertAlmostEqual(v[2], round((2 * 600 * .95 / 1030 - 1) * 100, 1))

    # 194: a win that only came from a spike counts for Early, never for Strong.
    def test_spike_win_is_not_proof(self):
        from tracker import timed
        now = 1797379200; ts = now - 4 * 86400
        rows = [[t, 1000 if t <= ts + 86400 else 1700, 1000 if t <= ts + 86400 else 1700, 1000, 50, 5, 20, 0, 0, 0] for t in range(ts - 8 * 86400, now, 3600)]
        record = {"honest": {"open": [dict(kind="deal", days=3, id=1, cost=1000, sell=1500, units=2, ts=ts)], "done": []}}
        timed.honest(record, [], {1: rows}, now, {"sells": {}}, CFG)
        v = record["verdicts"]["deal:1"][0]
        self.assertEqual((v[1], v[3]), (1, 1))


class Release151(unittest.TestCase):
    find, setup = Strategies.find, Strategies.setup

    # 215: only 1 or 2 listed, well under usual, and it sells at least every other day: buy them out, relist at usual. Risky.
    def test_scarce_buy_out(self):
        c = self.find(*self.setup(qty=2, min=600, low=600, sold24=1, sold7=5), [(600, 2)])
        self.assertIn("reset", c); r = c["reset"]
        self.assertEqual((r["units"], r["sell"], r["risk"]), (2, 1000, "High")); self.assertIn("Risky", r["why"])
        self.assertNotIn("reset", self.find(*self.setup(qty=2, min=600, low=600, sold24=0, sold7=1), [(600, 2)]))      # hardly sells
        self.assertNotIn("reset", self.find(*self.setup(qty=5, min=600, low=600, sold24=1, sold7=5), [(600, 5)]))      # more than 2 listed
        self.assertNotIn("reset", self.find(*self.setup(qty=2, min=950, low=950, sold24=1, sold7=5), [(950, 2)]))      # not cheap enough

    # 214: a green listed under what disenchanting it gives (with the Salvager) is a buy, held to the dust market.
    def test_buy_to_disenchant(self):
        from tracker import disenchant as de
        cat, info = self.setup()
        dust, ess = 16204, 16203
        out = de.results(2, 55, de.ARMOR)
        info.update({m: dict(min=5000, typical=5000, sold24=500, qty=300, signal="Moving") for m, *_ in out})
        cat.update(gearfound={900: [2000, 3, 1]}, item_facts={"900": [2, 55, 4, 500, 0, "Green Gloves"]}, gearbooks={900: [(2000, 1), (2100, 1), (90000, 1)]})
        got = [c for c in strategies.find(cat, info, {1: [(800, 10)]}, {1: []}, [], None, 1797379200, CFG) if c["strat"] == "buyde"]
        self.assertEqual(len(got), 1); self.assertEqual(got[0]["units"], 2); self.assertTrue(got[0]["mats"])
        cat["item_facts"]["900"][4] = 1                                                             # binds on pickup: never
        self.assertFalse([c for c in strategies.find(cat, info, {1: [(800, 10)]}, {1: []}, [], None, 1797379200, CFG) if c["strat"] == "buyde"])

    # 212: BoE history: a month kept, early sales counted, the usual cheapest weekday only when it held.
    def test_boe_summary(self):
        from tracker import gear, iteminfo
        self.assertEqual(iteminfo.parse({"quality": {"type": "RARE"}, "level": 58, "item_class": {"id": 4}, "sell_price": 9000, "preview_item": {"binding": {"type": "ON_EQUIP"}}, "name": "Helm"}),
                         [3, 58, 4, 9000, 0, "Helm"])
        start = 1795996800 // 86400                                                   # a Monday
        hist = {"900": [[start + k, 60000 if (start + k + 3) % 7 == 6 else 80000, 2, 0] for k in range(28)]}   # Sundays cheaper
        b = gear.boe(hist, {"900": [3, 58, 4, 9000, 0, "Helm"]}, start + 27)[900]
        self.assertEqual(b["cheap"], 6); self.assertGreaterEqual(b["held"], 3); self.assertEqual(b["usual"], 80000)
        self.assertNotIn(900, gear.boe({"900": [[start, 3000, 1, 0]]}, {"900": [3, 58, 4, 9000, 0, "Helm"]}, start))    # under 5g
        raw = [dict(id=1, item={"id": 900}, buyout=70000, time_left="LONG")]
        h = {}; gear.remember(h, gear.scan(raw), start, raw); gear.remember(h, gear.scan([]), start, [])
        self.assertEqual(h["900"][-1][3], 1)                                                       # gone while it had hours left: sold

    # 218: empty answers from Blizzard are filled from what we know, and asked again two weeks later.
    def test_empty_item_answers(self):
        from tracker import iteminfo
        known, asked = {}, []
        iteminfo.fill(known, [900, 901], lambda i: asked.append(i) or None, day=100)
        self.assertEqual(known["900"][2], -1)
        self.assertEqual(iteminfo.patch(known, {"900": [3, 58, 4]}, {901: [2, 30, 2, 1200]}, {900: "Gloves"}, {}), 2)
        self.assertEqual(known["900"][:6], [3, 58, 4, 0, 0, "Gloves"]); self.assertEqual(known["901"][:4], [2, 30, 2, 1200])
        asked.clear(); iteminfo.fill(known, [900, 901], lambda i: asked.append(i) or None, day=105); self.assertEqual(asked, [])   # not yet
        iteminfo.fill(known, [900], lambda i: {"quality": "EPIC", "level": 60, "item_class": {"id": 4}, "name": "Real"}, day=115)
        self.assertEqual(known["900"], [4, 60, 4, 0, 0, "Real"])                                           # a real answer replaces it
        self.assertEqual(iteminfo.patch(known, {"900": [3, 58, 4]}, {}, {}, {}), 0)                        # and is left alone

    # The collector's gear step end to end: history, item facts read once, and what the suggestions need.
    def test_gear_step(self):
        import collect, tempfile
        d = tempfile.mkdtemp()
        raw = [dict(id=1, item={"id": 900}, buyout=70000, time_left="LONG"), dict(id=2, item={"id": 901}, buyout=900, time_left="LONG"), dict(id=3, item={"id": 5}, unit_price=10, quantity=4)]
        asked = []
        item = lambda i: asked.append(i) or {"quality": {"type": "UNCOMMON"}, "level": 40, "item_class": {"id": 4}, "preview_item": {"binding": {"type": "ON_EQUIP"}}, "name": f"G{i}"}
        cat = {}
        past, found, facts = collect.gear_step(d, raw, 1797379200, True, item, cat)
        self.assertEqual(set(found), {900, 901}); self.assertEqual(sorted(asked), [900, 901]); self.assertIn(900, cat["gearbooks"])
        collect.write(os.path.join(d, "gear-history.json"), past)
        collect.gear_step(d, raw, 1797379200 + 3600, True, item, cat); self.assertEqual(len(asked), 2)            # asked once
