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

    KIT = """local names = { 'Flask of the Titans', 'Flask of Natural Aggression', 'Flask of Natural Precision', 'Flask of Supreme Power', 'Elixir of the Mongoose', 'Elixir of Giants',
            'Elixir of the Grizzly', 'Elixir of Greater Agility', 'Distilled Firewater', 'Smoked Desert Dumplings', 'Steaming Stag Steak', 'Bear Bruscitti', 'Swiftstrike Steak',
            'Elemental Sharpening Stone', 'Dense Sharpening Stone', 'Major Frenzy Potion', 'Mighty Rage Potion', 'Thistle Tea', 'Snickerfang Jowl', 'Blasted Boar Lung', 'Scorpok Pincer', 'R.O.I.D.S.',
            'Free Action Potion', 'Major Healing Potion', 'Greater Arcane Elixir', 'Elixir of Fire Power', 'Elixir of the Owl', 'Lobster Stew', 'Sage\\'s Tea' }
        local cost = { ['Elixir of the Mongoose'] = 4800, ['Elixir of Giants'] = 5900, ['Elixir of the Grizzly'] = 10500, ['Elixir of Greater Agility'] = 1600, ['Bear Bruscitti'] = 1100, ['Steaming Stag Steak'] = 2000,
            ['Smoked Desert Dumplings'] = 2400, ['Snickerfang Jowl'] = 500, ['Blasted Boar Lung'] = 3300, ['Scorpok Pincer'] = 6300 }
        KID = {}; local items = {}; for k, v in pairs(MarketTrader_Data.items) do items[k] = v end
        for i, n in ipairs(names) do KID[n] = 900 + i; NAME[900 + i] = n; items[900 + i] = { n, cost[n] or 10000, cost[n] or 10000, 500, 500, 'Moving', 0 } end
        MarketTrader_Data.items = items; MarketTrader_Data.names = {}
        function lines(kind, k) local t = {}; for _, r in ipairs((NS.KitLines(kind, k))) do t[#t + 1] = (r.on and '' or '-') .. r.name end return table.concat(t, ', ') end"""

    def test_kits_follow_the_guides_and_the_raid(self):
        self.x(self.KIT)
        fury = "{ class = 'WARRIOR', spec = 2, tier = 'best', raids = 2, hours = 3, raid = 'ony', set = {} }"
        self.assertEqual(self.e(f"lines('pve', {fury})"), "Flask of the Titans, Elixir of the Mongoose, Elixir of Giants, Distilled Firewater, Bear Bruscitti, -Rumsey Rum Black Label, Elemental Sharpening Stone, Major Frenzy Potion, Mighty Rage Potion, -R.O.I.D.S.")
        self.assertNotIn("Mighty Rage", self.e("lines('pve', { class = 'PALADIN', spec = 3, tier = 'best', raids = 2, hours = 3, raid = 'ony', set = {} })"))    # Warrior and Druid only
        cat = self.e("lines('pve', { class = 'DRUID', spec = 2, tier = 'best', raids = 2, hours = 3, raid = 'hyjal', set = {} })")
        self.assertTrue(cat.startswith("Flask of Natural Aggression")); self.assertIn("Thistle Tea", cat); self.assertIn("Mighty Rage Potion", cat)
        self.assertTrue(self.e("lines('pve', { class = 'WARRIOR', spec = 3, tier = 'best', raids = 2, hours = 3, raid = 'barrow', set = {} })").startswith("Flask of Natural Precision"))
        self.assertTrue(self.e("lines('pve', { class = 'MAGE', spec = 2, tier = 'best', raids = 2, hours = 3, raid = 'hyjal', set = {} })").startswith("Flask of Supreme Power, Greater Arcane Elixir, Elixir of Fire Power"))
        self.assertNotIn("Power,", self.e("lines('pve', { class = 'MAGE', spec = 1, tier = 'best', raids = 2, hours = 3, raid = 'ony', set = {} })").replace("Supreme Power,", ""))   # Arcane: no school elixir
        self.assertIn("-Flask", self.e(f"lines('pve', {{ class = 'WARRIOR', spec = 2, tier = 'next', raids = 2, hours = 3, raid = 'ony', set = {{}} }})"))
        self.assertEqual(self.e(f"NS.KitLines('pve', {fury})[1].carry"), 3)                       # 2 nights of 3 hours, 2 hours a flask

    def test_cheapest_elixir_pair_and_durations_from_the_game(self):
        self.x(self.KIT + "; K = { class = 'WARRIOR', spec = 2, tier = 'best', raids = 1, hours = 3, raid = 'ony', set = {} }")
        r = self.e("NS.KitLines('pve', K)[2]"); self.assertEqual(r.name, "Elixir of the Mongoose"); self.assertIn("Grizzly", " ".join(r.pairOther.names.values()))
        self.x("""GetItemSpell = function(id) return 'x', id end; C_Spell = { GetSpellDescription = function(id) return id == KID['Elixir of the Grizzly'] and 'Increases Strength by 25 and crit by 2% for 2 hours.' or 'Increases Agility by 25 for 1 hour.' end }
            C_Item.GetItemInfoInstant = function(id) return id, '', '', '', 0, 0 end; MarketTraderDB.effect = {}""")
        self.assertEqual(list(self.e("{ NS.Minutes(KID['Elixir of the Grizzly'], 'Elixir of the Grizzly', 'elixir') }").values()), [120, True])
        self.assertEqual(self.e("NS.KitLines('pve', K)[2].name"), "Elixir of the Grizzly")         # lasting twice as long makes it the cheaper pair now
        self.x("NS.KitSwitch('pve', 'pair', K)"); self.assertEqual(self.e("NS.KitLines('pve', K)[2].name"), "Elixir of the Mongoose")

    def test_carry_amounts_buy_only_whats_missing(self):
        self.x(self.KIT + """; K = NS.KitChoice(); K.class, K.spec, K.tier = 'WARRIOR', 2, 'budget'
            MarketTraderDB.hold.Alch = 'H|' .. T .. '|Alch|' .. KID['Bear Bruscitti'] .. ':4:x||||'""")
        food = "(function() for _, r in ipairs((NS.KitLines('pve'))) do if r.kind == 'food' then return r end end end)()"
        self.assertEqual(self.e(food).have, 4); self.assertEqual(self.e(food).get, 6)              # carry 10 by default, 4 held on another character
        self.x("NS.KitCarry('Bear Bruscitti', 5)"); self.assertEqual(self.e(food).get, 1)
        self.x("MarketTraderDB.owned.Alch = { KID['Bear Bruscitti'] .. ':9:1000', 0, T }"); self.assertEqual(self.e(food).get, 1)     # on auction doesn't count
        self.assertIn("1 Bear Bruscitti", self.e("NS.KitPlan()"))
        self.assertIn("buy:1 Bear Bruscitti", self.e("steps()"))
        self.assertIn("Kit for Bankalt", " ".join(r["title"] for r in self.e("NS.JobRows()").values() if r["title"]))

    def test_blasted_lands_parts_and_hand_in(self):
        self.x(self.KIT + "; K = NS.KitChoice(); K.class, K.spec = 'WARRIOR', 2; NS.KitToggle('pve', 'blasted')")
        r = self.e("(function() for _, r in ipairs((NS.KitLines('pve'))) do if r.parts then return r end end end)()")
        self.assertEqual(r.name, "R.O.I.D.S."); self.assertEqual(r.each, 3 * 500 + 2 * 3300 + 6300); self.assertTrue(r.on)
        self.x("NS.KitPlan()"); st = self.e("steps()")
        for part in ("3 Snickerfang Jowl", "2 Blasted Boar Lung", "1 Scorpok Pincer"): self.assertIn("buy:" + part, st)
        self.x("give('Bankalt', 0, KID['Snickerfang Jowl'], 3); give('Bankalt', 0, KID['Blasted Boar Lung'], 2); give('Bankalt', 0, KID['Scorpok Pincer'], 1); NS.Hold()")
        hand = self.e("(function() for _, s in ipairs(NS.Steps('Bankalt')) do if s.kind == 'handin' then return s end end end)()")
        self.assertIn("Bloodmage Drazial", hand.title); self.assertNotIn("Snickerfang", self.e("steps()"))
        self.x("NS.KitSwitch('pve', 'blasted')"); self.assertEqual(self.e("(function() for _, r in ipairs((NS.KitLines('pve'))) do if r.parts then return r.name end end end)()"), "Ground Scorpok Assay")

    def test_clear_list(self):
        self.x("NS.AddJob(700, 3); MarketTraderDB.kitBuy = { Bankalt = { [701] = 50 } }; NS.Open('main'); click('Crafting'); P = MarketTraderFrame.Crafting; P.mine.scripts.OnClick(); P.clear.scripts.OnClick()")
        self.assertIn("Clear the whole list", self.e("PLAIN(P.ask.text.text)")); self.assertEqual(self.e("#MarketTraderDB.queue"), 2)      # the Flask and the Oil it needs
        self.x("P.ask.craft.scripts.OnClick()"); self.assertEqual(self.e("#MarketTraderDB.queue"), 2)          # Keep it
        self.x("P.clear.scripts.OnClick(); P.ask.buy.scripts.OnClick()"); self.assertEqual(self.e("#MarketTraderDB.queue"), 0); self.assertIsNone(self.e("next(MarketTraderDB.kitBuy)"))
        self.assertIn("Cleared", self.e("P.note.text"))

    def test_kits_page(self):
        self.x(self.KIT + "; NS.Open('main'); click('Kits')"); self.assertTrue(self.e("MarketTraderFrame.Kits:IsVisible()"))
        self.assertIn("Flasks for 2 raid nights", self.e("MarketTraderFrame.Kits.note.text"))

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
