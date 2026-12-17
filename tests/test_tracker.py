import io, json, os, sys, tempfile, unittest, urllib.error
from unittest import mock
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
import collect
from tracker import analysis, blizzard, catalog, movement, strategies
from tracker.store import Store

H = 3600
CFG = {**collect.config(), "starter_history": False}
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
        base = dict(min=800, low=800, med=900, typical=1000, sold24=100, stock_hours=20, change24=0, change72=0, sold_before=100, signal="Moving")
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
        self.assertEqual((len(h), h[-1][4], h[1]), (721, 5, [self.NOW - 719 * H, 100, 100, 109, 50, 4, 2, 1, 0, 0]))
        self.assertEqual([r[1:] for r in s.items[1]["d"]], [[80, 90, 90, 40, 7, 0]])
        self.assertEqual(h, sorted(h)); self.assertEqual(p["done"], [1])
        d = analysis.describe(h, self.NOW)
        self.assertEqual((d["typical"], d["signal"]), (100, "High demand"))                             # useful from the first run
        self.assertEqual(analysis.best_hours(h, self.NOW, "Europe/London")["days"] >= 28, True)
        calls = []; self.run_(s, cat, calls.append, p); self.assertEqual(calls, [])                      # never asked twice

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
        past = {"1": [[day - 20, 1], [day - 3, 500], [day - 2, 600], [day - 1, 700]]}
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
        # 75% x 1.5 dust x 28s50 + 20% x 1.5 essence x 95s + 5% shard x 3g80 = 3206.25 + 2850 + 1900
        self.assertEqual((c["verdict"], c["cost"], c["sell"], c["profit"]), ("Disenchant", 2500, 7956, 5456))

    def test_sells_whole_when_that_pays_more(self):
        c = self.run_(30000, sold7=14); self.assertEqual((c["verdict"], c["profit"]), ("Craft", 26000)); self.assertIn("14 sell a week", c["why"])

    def test_dear_listing_nobody_buys_is_disenchanted_instead(self):
        self.assertEqual(self.run_(30000)["verdict"], "Disenchant")

    def test_neither_pays(self):
        self.assertEqual(self.run_(None, dust=10, facts=(2, 12, 4, 0))["verdict"], "No price")          # its dust isn't listed at all
        self.assertEqual(self.run_(1000, dust=1, dust_signal="Surplus")["verdict"], "Skip")
        self.assertEqual(self.run_(None, facts=(1, 58, 4, 0))["verdict"], "No price")                     # white gear can't be disenchanted

    def test_becomes_a_chance_sized_to_the_dust_market(self):
        c = self.run_(None)
        x = strategies.find(self.cat, self.info, self.books, __import__("collections").defaultdict(list), [c], None, 1797379200, CFG)[0]
        self.assertEqual((x["strat"], x["units"], x["profit"]), ("disenchant", 18, 5456 * 18))            # a fifth of 100 dust / 1.125 each

    def test_recipes_for_the_same_dust_share_one_limit(self):
        c = self.run_(None); self.assertEqual((c["main"], c["vs_raw"]), (16204, 7956 - 1900 - 500))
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
        self.assertEqual((c["items"][15063]["cat"], c["items"][8170]["cat"], c["items"][16204]["cat"]), ("Leatherworking", "Leather and hides", "Enchanting"))
        self.assertNotIn(5, c["items"])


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
        def get(path, allow_404=False):
            if path.endswith("commodities"): raise blizzard.ApiError(503, "x")
            return {"auctions": [{"id": 1}]}, {}
        b.get = get
        with self.assertRaises(blizzard.ApiError): b.snapshot(1, 113)


class WholeRun(unittest.TestCase):
    def test_three_hours_end_to_end(self):
        snap = lambda q: [dict(id=k, item={"id": 13468}, unit_price=400000, quantity=1, time_left="VERY_LONG") for k in range(q)]
        feed = iter([(1797379200, snap(15)), (1797379200, snap(15)), (1797379200 + H, snap(3))])
        fake = mock.Mock()
        def snapshot(rules, house):
            if house == 116: raise blizzard.ApiError(503, "down")        # the comparison house failing must not matter
            return next(feed)
        fake.snapshot.side_effect = snapshot
        with tempfile.TemporaryDirectory() as d, mock.patch.object(collect, "Blizzard", return_value=fake), mock.patch.object(collect, "config", return_value=CFG), \
                mock.patch.object(catalog, "fetch_live", side_effect=blizzard.ApiError(0, "offline")), \
                mock.patch.dict(os.environ, BNET_CLIENT_ID="a", BNET_CLIENT_SECRET="b"), mock.patch.dict(catalog.load.__globals__):
            catalog.load.__defaults__ = (catalog.fetch_live, None)
            self.assertEqual([collect.main(d) for _ in range(3)], [True, False, True])
            item = json.load(open(os.path.join(d, "data/items/13468.json")))
            self.assertEqual([r[6] for r in item["h"]], [None, 12]); self.assertEqual(item["ladder"], [[400000, 3, 15]])
            self.assertTrue(os.path.exists(os.path.join(d, "index.html")))

    def test_old_hours_become_days(self):
        with tempfile.TemporaryDirectory() as d:
            s = Store(d); cat = dict(items={1: dict(name="x", cat="Herb")})
            for k in range(24 * 70): s.add(1780000000 + k * H, {"1": [1, 100, 5, "VERY_LONG"]}, cat)
            for _ in range(2): s.trim(60, "Europe/London")
            self.assertTrue(9 <= len(s.items[1]["d"]) <= 11); self.assertTrue(len(s.items[1]["h"]) <= 61 * 24)


if __name__ == "__main__": unittest.main()
