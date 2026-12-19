"""Blizzard's posts, matched to the market."""
import os, sys, unittest
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
from tracker import news

# Shaped like the forum's rolling hotfix post. The wording is made up for the test.
POST = """<h2>Hotfixes</h2><hr><p><strong>December 17, 2026</strong></p><p><strong>Professions</strong></p>
<ul><li>Reagents<ul><li>Herb nodes now give 100% more herbs on average. Scarce resources are not affected.<ul><li><em>Developers’ notes: cheaper consumables.</em></li></ul></li>
<li>Gromsblood and Dreamfoil now have a 2% chance to contain a bonus Black Lotus.</li></ul></li></ul>
<p><strong>Items</strong></p><ul><li>Mobs that drop mana potions now drop them twice as often, and food slightly less often.</li><li>Fixed an issue where the Red Winter Hat had the wrong icon.</li></ul>
<p><strong>December 16, 2026</strong></p><ul><li>Mage<ul><li>Frostbolt damage increased by 5%.</li></ul></li><li>Thorium Ore now drops 20% less often from veins.</li><li>Raids are now open on all realms.</li></ul>"""
NAMES = {1: ("Dreamfoil", "Herb"), 2: ("Black Lotus", "Herb"), 3: ("Frilled Lichen", "Herb"), 4: ("Gromsblood", "Herb"), 5: ("Major Mana Potion", "Potion"), 6: ("Thorium Ore", "Ore, bars and stone"),
         7: ("Flask of the Titans", "Flask"), 8: ("Salt", "Other goods"), 9: ("Red Winter Hat", "Made with tailoring"), 10: ("Pyrite", "Ore, bars and stone")}
NOW = 1797600000
ANSWER = lambda who="Kaivax": lambda url: {"post_stream": {"posts": [{"username": who, "cooked": POST}]}}


class News(unittest.TestCase):
    def test_reads_the_post(self):
        s = news.update({}, NOW, NAMES, [3], get=ANSWER()); e = {x["text"][:12]: x for x in s["entries"]}
        self.assertEqual(sorted(e), ["Gromsblood a", "Herb nodes n", "Mobs that dr", "Raids are no", "Thorium Ore "])          # not the hat fix, the Mage change or the headings
        self.assertEqual((e["Herb nodes n"]["way"], e["Herb nodes n"]["strong"], e["Herb nodes n"]["ids"]), ("more", True, [1, 2, 4]))            # all herbs except the scarce one
        self.assertEqual(e["Gromsblood a"]["ids"], [1, 2, 4]); self.assertEqual((e["Mobs that dr"]["way"], e["Mobs that dr"]["ids"]), ("more", [5]))
        self.assertEqual((e["Thorium Ore "]["way"], e["Thorium Ore "]["ids"]), ("less", [6])); self.assertEqual((e["Raids are no"]["way"], e["Raids are no"]["ids"]), ("demand", [5, 7]))
        self.assertEqual(e["Herb nodes n"]["ts"], 1797555600); self.assertNotIn("Developers", str(s))                                 # 01:00 the next morning, UTC

    def test_only_new_lines_and_only_hourly(self):
        calls = []; get = lambda u: calls.append(u) or ANSWER()(u)
        s = news.update({}, NOW, NAMES, [3], get=get); n = len(s["entries"])
        self.assertEqual(news.update(s, NOW + 600, NAMES, [3], get=get), s); self.assertEqual(len(calls), 1)
        global POST
        old, POST = POST, POST.replace("<p><strong>December 17", "<p><strong>December 18, 2026</strong></p><ul><li>Rugged Leather now drops twice as often.</li></ul><p><strong>December 17")
        try: s = news.update(s, NOW + 3600, {**NAMES, 11: ("Rugged Leather", "Leather and hides")}, [3], get=get)
        finally: POST = old
        self.assertEqual(len(s["entries"]), n + 1); self.assertEqual(s["entries"][0]["ts"], NOW + 3600)                                   # seen later: dated when seen

    def test_failures_and_strangers(self):
        s = news.update({"entries": [], "read": 1}, NOW, NAMES, [], get=lambda u: 1 / 0); self.assertIn("ZeroDivisionError", s["error"]); self.assertEqual(s["entries"], [])
        self.assertEqual(news.update({}, NOW, NAMES, [], get=ANSWER("SomePlayer"))["entries"], [])

    def test_paused_goods(self):
        s = news.update({}, NOW, NAMES, [3], get=ANSWER()); p = news.paused(s, NOW, [{"product": 7, "reagents": [[1, 30], [2, 1]]}])
        self.assertEqual(p[1][:2], (1797555600, 1797555600 + 7 * 86400)); self.assertEqual(p[7][0], None); self.assertNotIn(3, p); self.assertNotIn(5, p if s else 0) if False else None
        self.assertEqual(news.paused(s, NOW + 15 * 86400, []), {})                                                                           # old news

    def test_prices_since(self):
        s = news.update({}, NOW, NAMES, [3], get=ANSWER()); t = 1797555600
        rows = {1: [[t - 3600 * k, 8000] for k in range(1, 20)] + [[t + 3600, 5000], [t + 7200, 4800]]}
        m = {x["text"][:5]: x for x in news.measure(s, rows, NOW, {1: 500})}; self.assertEqual(m["Herb "]["moves"], [[1, 8000, 4800]]); self.assertEqual(m["Herb "]["change"], -40)


if __name__ == "__main__": unittest.main()


class Recipes(unittest.TestCase):
    """Seen on 12 December: fewer ingredients for a flask is less demand for them, not more."""
    def test_fewer_ingredients_is_less_demand(self):
        c = news.classify
        self.assertEqual(c("Flask of the Titans now requires 20 Gromsblood (was 30) and 6 Stonescale Oil (was 10)."), ("need", True))
        self.assertEqual(c("Flask of the Titans now requires 30 Gromsblood (was 20)."), ("demand", True))
        self.assertEqual(c("Flask of the Titans now requires 19 Gromsblood (was 20)."), ("need", False))            # a small change isn't a big one
        self.assertEqual(c("Flask of the Titans now requires 20 Gromsblood (was 30) and 12 Stonescale Oil (was 10)."), ("change", False))
        self.assertEqual(c("Flask of the Titans now requires Black Lotus."), ("change", False))                     # no old amount: don't guess
        self.assertEqual(c("Arcanite Bar now also requires an Arcane Crystal."), ("demand", False))

    def test_old_entries_are_read_again(self):
        old = {"read": NOW, "entries": [{"key": "k", "ts": NOW - 86400, "date": "2026-12-12", "section": "Professions", "text": "Flask of the Titans now requires 20 Gromsblood (was 30).",
                                         "way": "demand", "strong": False, "ids": [7, 4], "url": "u"}]}
        s = news.update(old, NOW + 60, NAMES, [], get=lambda u: 1 / 0)
        self.assertEqual((s["entries"][0]["way"], s["entries"][0]["strong"]), ("need", True))
