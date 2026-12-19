"""What 1.18 adds: favourites, recipe search and pricing any recipe, buy or craft, ingredient timing, Master Chef, Bartering,
workstations, Greenhouse seeds, effects, kits, price targets, goods on other characters, the weekly rush, the version, tooltip checks."""
import os, sys, unittest
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
from tests import test_addon as base, test_crafting as craft


@unittest.skipUnless(base.lua51, "lupa is not installed")
class Features(unittest.TestCase):
    setUp, x, e = craft.Crafting.setUp, craft.Crafting.x, craft.Crafting.e

    def said(self): return "\n".join(self.e("table.concat(SAID, '\\n')").split("\n"))

    def test_favourites_come_first_and_can_be_the_only_ones(self):
        self.x("""MarketTrader_Data.crafts[2] = { 702, 1, 5, 100, 900, 1, 3000, 90, 'List it now.', 'alchemy', 200, 0 }""")
        self.assertEqual([x for x in self.e("(function() local t = {}; for _, c in ipairs(NS.Crafts()) do t[#t + 1] = c.id end return table.concat(t, ',') end)()").split(",")], ["700", "702"])
        self.assertIn("is a favourite", self.e("NS.ToggleFavourite(702)"))
        self.assertEqual(self.e("NS.Crafts()[1].id"), 702)                                       # favourites first
        self.x("MarketTraderDB.ui.favOnly = true"); self.assertEqual(self.e("#NS.Crafts()"), 1)
        self.assertEqual(self.e("NS.ShopFind('')[1].id"), 702)                                   # in the search too
        self.assertIn("no longer", self.e("NS.ToggleFavourite(702)"))

    def test_search_prices_recipes_nobody_can_make_and_opens_their_shopping_list(self):
        self.x("""MarketTrader_Data.recipes[3] = { 705, 1, 'tailoring', 250, 0, { 701, 3, 703, 2 } }; MarketTrader_Data.names = { [705] = 'Odd' }
            NS.Open('main'); click('Crafting'); P = MarketTraderFrame.Crafting; P.search.scripts.OnClick(); P.find.text = 'Odd'; P.find.scripts.OnTextChanged(P.find, true)""")
        row = "table.concat((function() local t = {}; for _, c in ipairs(P.table.rows[1].cells) do if c:IsShown() then t[#t + 1] = PLAIN(c.text) end end return t end)(), ' | ')"
        self.assertEqual(self.e(row), "Odd | Nobody: Tailoring | 3s 12c | not sold")        # 3 Herb at 1s and 2 Vials at 6c
        self.assertIn("None of your characters can make this", " ".join(self.e("table.concat(select(2, P.table.tip(P.table.rows[1].x)), ' ')").split()))
        self.x("P.table.rows[1].buttons[3].scripts.OnClick()"); self.assertEqual(self.e("NS.Tab()"), "Shopping"); self.assertEqual(self.e("MarketTraderDB.shop.id"), 705)
        self.x("NS.Open('main'); click('Crafting'); P.search.scripts.OnClick(); P.table.rows[1].buttons[2].scripts.OnClick()"); self.assertTrue(self.e("NS.Watched(705) ~= nil"))

    def test_watch_by_name_from_the_list_or_chat(self):
        self.assertIn("Watching Flask", self.e("NS.WatchByName('flask')"))
        self.assertIn("No recipe makes", self.e("NS.WatchByName('Nothing like it')"))
        self.x("NS.Watch(700, false); SlashCmdList.MARKETTRADER('watch Flask')"); self.assertTrue(self.e("NS.Watched(700) ~= nil"))
        self.x("NS.Open('main'); click('Shopping'); MarketTraderFrame.Shopping.watching.scripts.OnClick(); NS.Watch(700, false); MarketTraderFrame.Shopping.addName.text = 'Oil'; MarketTraderFrame.Shopping.addWatch.scripts.OnClick()")
        self.assertTrue(self.e("NS.Watched(702) ~= nil"))

    def test_asks_when_buying_it_ready_made_costs_less(self):
        self.x("MarketTrader_Data.book[700] = { 200, 300 }; NS.Open('main'); click('Crafting'); P = MarketTraderFrame.Crafting; P.worth.scripts.OnClick()")
        self.assertIsNotNone(self.e("NS.CraftCheck(700, 3)"))
        self.x("P.add(700, 3)"); self.assertIn("Cheaper to buy", self.e("PLAIN(P.ask.text.text)")); self.assertEqual(self.e("#MarketTraderDB.queue"), 0)
        self.x("click('Wait')"); self.assertEqual(self.e("NS.Watched(700).purpose"), "me"); self.assertEqual(self.e("#MarketTraderDB.queue"), 0)
        self.x("P.add(700, 3); click('Craft anyway')"); self.assertEqual(self.e("MarketTraderDB.queue[1].left"), 3)
        self.x("P.mine.scripts.OnClick()"); self.assertIn("Cheaper to buy right now", self.e("(function() for _, r in ipairs(NS.JobRows()) do if r.job then return PLAIN(r.deal) end end end)()"))
        self.x("local b = {}; for k, v in pairs(MarketTrader_Data.book) do b[k] = v end; b[700] = { 5000, 300 }; MarketTrader_Data.book = b"); self.assertIsNone(self.e("NS.CraftCheck(700, 3)"))

    def test_waits_to_buy_an_ingredient_when_it_is_dear_but_lets_you_buy_anyway(self):
        self.x("MarketTrader_Data.items[701][2], MarketTrader_Data.book[701] = 130, { 130, 900 }; NS.AddJob(700, 3)")
        buy = self.e("(function() for _, s in ipairs(NS.Steps('Bankalt')) do if s.kind == 'buy' and s.id == 701 then return s end end end)()")
        self.assertEqual(buy.label, "Buy anyway"); self.assertIn("Wait: 30% over its usual", buy.why); self.assertIn("Wait to buy", buy.title)
        self.x("MarketTrader_Data.items[701][2], MarketTrader_Data.book[701] = 80, { 80, 900 }")
        buy = self.e("(function() for _, s in ipairs(NS.Steps('Bankalt')) do if s.kind == 'buy' and s.id == 701 then return s end end end)()")
        self.assertEqual(buy.label, "Buy"); self.assertIn("Buy now: 20% under", buy.why)

    def test_master_chef_is_planned_at_sixty_percent(self):
        self.x("""MarketTrader_Data.recipes[3] = { 705, 1, 'cooking', 300, 0, { 704, 1 } }; MarketTraderDB.prof.Alch.cooking = 300; MarketTraderDB.known['Alch/cooking'] = 'K|1|Alch|cooking|705'
            switch('Alch'); NS.SetChef(5)""")
        self.assertAlmostEqual(self.e("NS.ChefExtra('Alch')"), .3)
        self.assertEqual(self.e("NS.ShopPlan(705, 13, true).makes"), 13); self.assertEqual(self.e("NS.ShopPlan(705, 13, true).rows[1].need"), 10)       # 10 cooks for 13
        self.assertIn("Master Chef is planned at +30%", self.e("NS.AddJob(705, 13)")); self.assertEqual(self.e("MarketTraderDB.queue[1].left"), 10)
        self.x("""C_Traits = { GetConfigIDByTreeID = function() return 1 end, GetTreeNodes = function() return { 5 } end, GetNodeInfo = function() return { activeRank = 2, maxRanks = 5, activeEntry = { entryID = 9 } } end,
            GetEntryInfo = function() return { definitionID = 3 } end, GetDefinitionInfo = function() return { overrideName = 'Master Chef' } end }; NS.LegacyChanged(); NS.ReadLegacy()""")
        self.assertEqual(list(self.e("{ NS.ChefRank('Alch') }").values()), [2, "read"])          # read from the Legacy tree wins over the setting

    def test_bartering_takes_five_percent_off_listed_vendor_prices(self):
        self.assertEqual(self.e("(NS.VendorPrice(703))"), 6)
        self.x("NS.SetBartering(true)"); self.assertEqual(self.e("(NS.VendorPrice(703))"), 6)       # 5.7 rounds up
        self.x("MarketTrader_Data.vendor[703] = 1000"); self.assertEqual(self.e("(NS.VendorPrice(703))"), 950)
        self.x("MarketTraderDB.vendor[703] = 990"); self.assertEqual(self.e("(NS.VendorPrice(703))"), 990)       # a price you saw at the vendor already has it

    def test_workstations_warn_on_the_list_and_show_under_camp(self):
        self.x("""MarketTraderDB.needs[700] = 'Iron Oven'; MarketTraderDB.prof.Alch.cooking = 300; NS.AddJob(700, 1)""")
        self.assertIn("Needs an Iron Oven nearby", self.e("NS.NeedsText(700)")); self.assertIn("Quartermaster Zigris", self.e("NS.NeedsText(700)"))
        self.assertIn("Iron Oven", " ".join(r["why"] for r in self.e("NS.JobRows()").values() if r["why"]))
        names = [r["name"] for r in self.e("NS.StationRows()").values()]; self.assertIn("Iron Oven", names); self.assertIn("Alchemy Laboratory", names); self.assertNotIn("Loom", names)
        self.assertEqual(self.e("NS.StationRows()[1].name"), "Iron Oven")                         # needed by your list, so first

    def test_greenhouse_seeds_only_with_a_greenhouse(self):
        self.x("MarketTrader_Data.items[800] = { 'Dreamfoil', 2000, 2000, 900, 900, 'Moving', 0 }; MarketTrader_Data.items[801] = { 'Scarce Herb Seeds', 100, 100, 50, 50, 'Moving', 0 }")
        self.assertEqual(self.e("#NS.SeedRows()"), 0)
        self.x("MarketTraderDB.ui.greenhouse = true"); r = self.e("NS.SeedRows()[1]")
        self.assertEqual(r.name, "Scarce Herb Seeds"); self.assertGreater(r.grow, 0); self.assertIn("Plant them", r.advice)

    def test_effects_are_short(self):
        self.x("""GetItemSpell = function() return 'x', 99 end; C_Spell = { GetSpellDescription = function() return 'Increases agility by 25 and critical strike chance by 2% for 1 hour.' end }
            C_Item.GetItemInfoInstant = function(id) return id, '', '', '', 0, id == 700 and 0 or 7 end""")
        self.assertEqual(self.e("NS.Effect(700)"), "Agility by 25 and critical strike chance by 2%, 1 h")
        self.assertIsNone(self.e("NS.Effect(701)"))                                              # not a consumable
        self.assertIn("E|", self.e("NS.Export()"))

    def test_kits_stack_and_plan(self):
        rows = self.e("(function() local k = { class = 'WARRIOR', spec = 2, tier = 'best', raids = 2 }; local r = NS.KitRows('pve', k); local t = {}; for _, x in ipairs(r) do t[#t + 1] = x.name .. ' ' .. x.target end return table.concat(t, ', ') end)()")
        self.assertEqual(rows, "Flask of Natural Aggression 2, Elixir of the Grizzly 4, Elixir of the Mongoose 4, Steaming Stag Steak 4, Elemental Sharpening Stone 4, Mighty Rage Potion 6")
        kept, dropped = self.e("NS.KitStack({ { name = 'A', slot = 'flask' }, { name = 'B', slot = 'flask' }, { name = 'C', slot = 'elixir:agility crit' }, { name = 'D', slot = 'elixir:crit' }, { name = 'E', slot = 'potion' }, { name = 'F', slot = 'potion' } })")
        self.assertEqual(len(kept), 4); self.assertEqual(len(dropped), 2)                       # one flask, one crit elixir, any number of potions
        self.x("MarketTrader_Data.names = { [700] = 'Free Action Potion' }"); self.assertIn("Added to your crafting list: 2 Free Action Potion", self.e("NS.KitPlan({ class = 'WARRIOR', spec = 1, tier = 'budget', raids = 1 })"))
        self.x("NS.Open('main'); click('Kits')"); self.assertTrue(self.e("MarketTraderFrame.Kits:IsVisible()"))

    def test_price_targets(self):
        self.x("MarketTraderDB.ui.chat = true; MarketTraderDB.ui.icon = true; NS.PlaceIcon()")
        self.assertIn("Target set", self.e("NS.TargetCommand('Herb 90c')")); self.assertEqual(self.e("NS.Target(701).price"), 90)
        self.assertEqual(self.e("#NS.TargetsUnseen()"), 0); self.assertFalse(self.e("MarketTraderIcon.target:IsShown()"))
        self.x("NS.Live(701, { { 85, 900 } })")
        self.assertIn("price target", self.said()); self.assertTrue(self.e("MarketTraderIcon.target:IsShown()")); self.assertIn("reached", self.e("NS.TargetLine(701)"))
        self.x("MarketTraderIcon.scripts.OnClick(MarketTraderIcon, 'LeftButton')"); self.assertFalse(self.e("MarketTraderIcon.target:IsShown()")); self.assertEqual(self.e("NS.Tab()"), "Shopping")
        self.assertTrue(self.e("MarketTraderFrame.Shopping.aim")); self.assertTrue(self.e("NS.TargetRows()[1].hit"))
        self.assertIn("T|", self.e("NS.Export()")); self.assertIn("701~90", self.e("NS.Export()"))
        self.assertIn("no target", self.e("NS.TargetCommand('Herb')"))

    def test_sell_panel_shows_other_characters_goods(self):
        self.x("""MarketTraderDB.hold.Alch = 'H|' .. (T - 7200) .. '|Alch|702:30:Oil|701:40:Herb||'; MarketTraderDB.seller = 'Bankalt'
            fire('AUCTION_HOUSE_SHOW'); NS.OpenSide()""")
        away = self.e("(function() local t = {}; for _, r in ipairs(NS.AwayList()) do t[#t + 1] = r.who .. ':' .. r.id .. ':' .. r.where end table.sort(t) return table.concat(t, ',') end)()")
        self.assertIn("Alch:702:bags", away)
        r = self.e("(function() for _, r in ipairs(NS.SellList(true)) do if r.who == 'Alch' and r.id == 702 then return r end end end)()")
        self.assertIn("Log on to Alch and send it to Bankalt", r.why); self.assertIn("As of 2 hours ago", r.why)
        self.assertEqual(self.e("#NS.SellList()"), self.e("(function() local n = 0; for _, r in ipairs(NS.SellList(true)) do if not r.who then n = n + 1 end end return n end)()"))     # the plain list stays this character's
        self.x("MarketTraderDB.ui.sellWho = 'Alch'; NS.Refresh()"); self.assertIn("Alch", self.e("MarketTraderSideFrame.rows[1].title.text"))

    def test_consumables_before_the_weekly_rush(self):
        self.x("C_Item.GetItemInfoInstant = function(id) return id, '', '', '', 0, 0 end; MarketTrader_Data.reset = { (math.floor(T / 86400) + 3 + 1) % 7, 4 }")   # the reset is tomorrow
        self.assertEqual(self.e("(NS.Rush(700))"), "before")
        self.x("MarketTrader_Data.reset = { (math.floor(T / 86400) + 3) % 7, 0 }"); self.assertEqual(self.e("(NS.Rush(700))"), "after")    # earlier today
        self.x("C_Item.GetItemInfoInstant = function(id) return id, '', '', '', 0, 7 end"); self.assertIsNone(self.e("(NS.Rush(700))"))

    def test_version_and_tooltip_report(self):
        self.x("MarketTraderDB.ui.chat = true; NS.Open('main'); C_AddOns = { GetAddOnMetadata = function() return '1.18.0' end }; NS.Refresh(); SlashCmdList.MARKETTRADER('version')")
        self.assertIn("v1.18.0", self.e("MarketTraderFrame.title.text")); self.assertIn("version 1.18.0", self.said())
        self.x("SlashCmdList.MARKETTRADER('tip')"); self.assertIn("no herb or vein tooltip seen yet", self.said())

    def test_a_numbered_name_gives_way_to_the_games(self):
        self.x("MarketTrader_Data.names = { [705] = 'Item 705' }"); self.assertEqual(self.e("NS.GoodName(705)"), "Odd")


if __name__ == "__main__":
    unittest.main()
