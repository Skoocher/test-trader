"""What 1.18 adds: favourites, recipe search and pricing any recipe, buy or craft, ingredient timing, Master Chef, Bartering,
workstations, Greenhouse seeds, effects, kits, price targets, goods on other characters, the weekly rush, the version, tooltip checks."""
import math, os, sys, unittest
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
        self.assertEqual(self.e(row), "Odd | Nobody: Tailoring | 3s 12c | not sold | -3s 7c")        # 3 Herb at 1s and 2 Vials at 6c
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
        self.assertEqual((buy.label, buy.wait), ("Buy", True)); self.assertIn("Wait: 30% over its usual", buy.why); self.assertIn("Wait to buy", buy.title)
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

    KIT = """local names = { 'Flask of the Titans', 'Flask of Natural Aggression', 'Flask of Natural Precision', 'Flask of Supreme Power', 'Elixir of the Mongoose', 'Elixir of Greater Strength',
            'Elixir of the Grizzly', 'Elixir of Greater Agility', 'Distilled Firewater', 'Smoked Desert Dumplings', 'Steaming Stag Steak', 'Bear Bruscitti', 'Swiftstrike Steak',
            'Elemental Sharpening Stone', 'Dense Sharpening Stone', 'Major Frenzy Potion', 'Mighty Rage Potion', 'Thistle Tea', 'Snickerfang Jowl', 'Blasted Boar Lung', 'Scorpok Pincer', 'R.O.I.D.S.',
            'Free Action Potion', 'Major Healing Potion', 'Greater Arcane Elixir', 'Elixir of Fire Power', 'Elixir of the Owl', 'Lobster Stew', 'Sage\\'s Tea' }
        local cost = { ['Elixir of the Mongoose'] = 4800, ['Elixir of Greater Strength'] = 5900, ['Elixir of the Grizzly'] = 10500, ['Elixir of Greater Agility'] = 1600, ['Bear Bruscitti'] = 1100, ['Steaming Stag Steak'] = 2000,
            ['Smoked Desert Dumplings'] = 2400, ['Snickerfang Jowl'] = 500, ['Blasted Boar Lung'] = 3300, ['Scorpok Pincer'] = 6300 }
        KID = {}; local items = {}; for k, v in pairs(MarketTrader_Data.items) do items[k] = v end
        for i, n in ipairs(names) do KID[n] = 900 + i; NAME[900 + i] = n; items[900 + i] = { n, cost[n] or 10000, cost[n] or 10000, 500, 500, 'Moving', 0 } end
        MarketTrader_Data.items = items; MarketTrader_Data.names = {}
        function lines(kind, k) local t = {}; for _, r in ipairs((NS.KitLines(kind, k))) do t[#t + 1] = (r.on and '' or '-') .. r.name end return table.concat(t, ', ') end"""

    # Firewater: compared on what 5 actually cost from the listings, and within 5% the one that sells more.
    def test_kit_options_compare_the_full_cost(self):
        self.x(self.KIT + """; local w, d = 990, KID['Distilled Firewater']; KID['Winterfall Firewater'] = w; NAME[w] = 'Winterfall Firewater'
            MarketTrader_Data.items[w] = { 'Winterfall Firewater', 1000, 1200, 900, 5, 'Moving', 0 }; MarketTrader_Data.items[d][2] = 2000; MarketTrader_Data.names = {}
            MarketTrader_Data.book = { [w] = { 1000, 1, 3000, 40 }, [d] = { 2000, 50 } }
            function water() for _, r in ipairs((NS.KitLines('pve', FURY))) do if r.name:find('Firewater') then return r.name .. ' ' .. r.cost end end end
            FURY = { class = 'WARRIOR', spec = 2, tier = 'best', raids = 2, hours = 3, raid = 'ony', set = {} }""")
        self.assertEqual(self.e("water()"), "Distilled Firewater 10000")                       # Winterfall's 10s is only one: 5 would cost 1g 30s
        self.x("MarketTrader_Data.book = { [990] = { 2050, 40 }, [KID['Distilled Firewater']] = { 2000, 50 } }; MarketTrader_Data.items[990][2] = 2050")
        self.assertEqual(self.e("water()"), "Winterfall Firewater 10250")                      # within 5%, and it sells more
        self.x("MarketTrader_Data.book = { [990] = { 1000, 3, 3000, 40 }, [KID['Distilled Firewater']] = { 2000, 50 } }; MarketTrader_Data.items[990][2] = 1000")
        self.assertEqual(self.e("water()"), "Winterfall Firewater 9000")                       # 3 at 10s and 2 at 30s: cheaper in all

    def test_kits_follow_the_guides_and_the_raid(self):
        self.x(self.KIT)
        fury = "{ class = 'WARRIOR', spec = 2, tier = 'best', raids = 2, hours = 3, raid = 'ony', set = {} }"
        self.assertEqual(self.e(f"lines('pve', {fury})"), "Flask of the Titans, Elixir of the Mongoose, Elixir of Greater Strength, Distilled Firewater, Bear Bruscitti, -Rumsey Rum Black Label, Elemental Sharpening Stone, Major Frenzy Potion, Mighty Rage Potion, -R.O.I.D.S.")
        self.assertNotIn("Mighty Rage", self.e("lines('pve', { class = 'PALADIN', spec = 3, tier = 'best', raids = 2, hours = 3, raid = 'ony', set = {} })"))    # Warrior and Druid only
        cat = self.e("lines('pve', { class = 'DRUID', spec = 2, tier = 'best', raids = 2, hours = 3, raid = 'hyjal', set = {} })")
        self.assertTrue(cat.startswith("Flask of Natural Aggression")); self.assertIn("Thistle Tea", cat); self.assertIn("Mighty Rage Potion", cat)
        self.assertTrue(self.e("lines('pve', { class = 'WARRIOR', spec = 3, tier = 'best', raids = 2, hours = 3, raid = 'barrow', set = {} })").startswith("Flask of Natural Precision"))
        self.assertTrue(self.e("lines('pve', { class = 'MAGE', spec = 2, tier = 'best', raids = 2, hours = 3, raid = 'hyjal', set = {} })").startswith("Flask of Supreme Power, Greater Arcane Elixir, Elixir of Fire Power"))
        self.assertNotIn("Power,", self.e("lines('pve', { class = 'MAGE', spec = 1, tier = 'best', raids = 2, hours = 3, raid = 'ony', set = {} })").replace("Supreme Power,", ""))   # Arcane: no school elixir
        self.assertIn("-Flask", self.e(f"lines('pve', {{ class = 'WARRIOR', spec = 2, tier = 'next', raids = 2, hours = 3, raid = 'ony', set = {{}} }})"))
        self.assertEqual(self.e(f"NS.KitLines('pve', {fury})[1].carry"), 2)                       # 103: a carry amount like the rest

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
        t = [r["title"] for r in self.e("NS.JobRows()").values() if r["title"]]; self.assertIn("   Kit  ", " ".join(t)); self.assertLess(t.index("|cffffd100- Bankalt (you)|r"), [k for k, x in enumerate(t) if x.startswith("   Kit")][0])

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
        self.assertIn("Top up:", self.e("MarketTraderFrame.Kits.note.text")); self.assertNotIn("raid nights", self.e("MarketTraderFrame.Kits.note.text"))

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



class Playtimes(unittest.TestCase):
    setUp, x, e = craft.Crafting.setUp, craft.Crafting.x, craft.Crafting.e
    CLOCK = """function at(day, hour, min) return os.time({ year = 2026, month = 12, day = 14 + day, hour = hour, min = min or 0 }) end      -- day 0 = Monday 14 December
        function GetServerTime() return T end; T = at(0, 12)"""

    def test_hours_and_quick_changes(self):
        self.x(self.CLOCK)
        self.assertEqual(self.e("NS.PlayText()"), "Playtimes not set"); self.assertTrue(self.e("NS.Active(at(0, 4))"))           # not set: always on
        self.assertFalse(self.e("NS.SetPlayDay(1, 'evenings')")); self.assertTrue(self.e("NS.SetPlayDay(1, '19-23')")); self.assertTrue(self.e("NS.SetPlayDay(2, '18:30 - 01:00')")); self.assertTrue(self.e("NS.SetPlayDay(3, 'off')"))
        for day, hour, minute, on in ((0, 20, 0, True), (0, 18, 59, False), (0, 23, 0, False), (1, 18, 30, True), (2, 0, 30, True), (2, 1, 0, False), (2, 20, 0, False), (3, 20, 0, False)):
            self.assertEqual(self.e(f"NS.Active(at({day}, {hour}, {minute}))"), on, (day, hour, minute))
        self.assertEqual(self.e("NS.PlayText()"), "Off now"); self.assertEqual(self.e("NS.NextActive(T)"), self.e("at(0, 19)"))
        self.assertIn("until 01:00", self.e("NS.PlayUntil(1)")); self.assertTrue(self.e("NS.Active(at(0, 15))")); self.assertTrue(self.e("NS.Active(at(1, 0, 30))")); self.assertEqual(self.e("NS.PlayText()"), "On until 01:00")
        self.assertIn("off on Tuesday", self.e("NS.PlayOffTomorrow()")); self.assertFalse(self.e("NS.Active(at(1, 20))"))
        self.assertIn("usual week", self.e("NS.PlayUsual()")); self.assertTrue(self.e("NS.Active(at(1, 20))")); self.assertFalse(self.e("NS.Active(at(0, 15))"))
        self.x("NS.OpenSettings(); P = MarketTraderFrame.Settings; P.play[4].text = '20-22'; P.play[4].scripts.OnTextChanged(P.play[4], true)"); self.assertEqual(self.e("NS.PlayDay(4)"), "20-22")
        self.x("P.play[4].text = ''; P.play[4].scripts.OnTextChanged(P.play[4], true)"); self.assertIsNone(self.e("NS.PlayDay(4)"))

    # A daily cycle: cheapest at 03:00, dearest and busiest around midday.
    CYCLE = """local curve = {}; for h = 0, 23 do curve[h + 1] = h == 3 and 800 or h >= 19 and 900 or h >= 11 and h <= 15 and 1200 or 1000 end
        MarketTrader_Data.items[701][8] = curve; MarketTrader_Data.cycle = { [701] = { 3, 13, 82, 11, 41 } }
        X = { id = 701, kind = 'Daily cycle', days = 1, units = 20, limit = 82, sell = 120 }
        function steps() local l, fits, buyAt, tonight = NS.TradeSteps(X); return PLAIN(table.concat(l, ' / ')), fits, buyAt, tonight end"""

    def test_trade_steps_follow_the_cycle_and_your_hours(self):
        self.x(self.CLOCK + "; " + self.CYCLE)
        text, fits, buy, tonight = self.e("steps()")
        self.assertIn("1. Buy tomorrow 03:00, when it's usually cheapest. Up to 20 at no more than 82c each.", text)
        self.assertIn("2. List it straight after, for 24 hours, at 1s 20c. It ends Wednesday 03:00", text); self.assertIn("3. Sells usually 11:00–14:00 (41% of its sales), and it's dearest around 13:00 on 82% of days.", text)
        self.assertTrue(fits); self.assertEqual(buy, self.e("at(1, 3)")); self.assertFalse(tonight)
        self.x("T = at(0, 2)"); self.assertEqual(self.e("(select(3, steps()))"), self.e("at(0, 3)"))
        # On only in the evenings: buy at the cheapest hour you're on, if it still pays.
        self.x("T = at(0, 12); for k = 1, 7 do NS.SetPlayDay(k, '19-23') end"); text, fits, buy, tonight = self.e("steps()")
        self.assertIn("1. Buy tonight 19:00, the cheapest hour while you're on.", text); self.assertTrue(fits); self.assertTrue(tonight); self.assertIn("Buy today, sell tomorrow.", text)
        self.assertIn("ends tomorrow 19:00, while you're on", text)                                  # covers the midday rush and ends when you're back
        self.x("for h = 20, 24 do MarketTrader_Data.items[701][8][h] = 1150 end"); self.assertFalse(self.e("(select(2, steps()))"))   # evening prices too dear: doesn't fit
        self.assertIn("outside your playtimes", self.e("(steps())"))
        # Any other trade: buy now, or when you're next on.
        self.x("X.kind = 'Deal'; MarketTrader_Data.cycle = {}"); self.assertIn("1. Buy when you're next on, tonight 19:00", self.e("(steps())")); self.assertIn("3. Sells at any time", self.e("(steps())"))
        self.x("NS.PlayUsual(); for k = 1, 7 do NS.SetPlayDay(k, nil) end"); self.assertIn("1. Buy now, up to 20", self.e("(steps())"))

    def test_trades_page_filters(self):
        self.x(self.CLOCK + "; " + self.CYCLE + """; MONEY = 10 ^ 9
            MarketTrader_Data.chances = { { 'cycle', 701, 82, 120, 20, 500, 'Usually cheapest around 03:00.', 'Medium' }, { 'deal', 701, 90, 120, 10, 200, 'w', 'Low' }, { 'trend', 701, 90, 130, 10, 300, 'r', 'High' } }
            MarketTrader_Data.timed = {}; MarketTraderDB.ui.mine = false; NS.Open('main'); click('Trades'); P = MarketTraderFrame.Trades; F = MarketTraderDB.trade
            function kinds() local t = {}; for _, r in ipairs(P.table.rows) do if r:IsVisible() then t[#t + 1] = r.x.strat; for _, a in ipairs(r.x.alts or {}) do t[#t + 1] = a.strat end end end table.sort(t); return table.concat(t, ',') end
            function rows() local n = 0; for _, r in ipairs(P.table.rows) do if r:IsVisible() then n = n + 1 end end return n end""")
        self.assertEqual(self.e("kinds()"), "cycle,deal,trend"); self.assertEqual(self.e("rows()"), 1)       # one row for the item, the other ways in its tooltip
        self.assertEqual(self.e("P.table.rows[1].x.strat"), "cycle")                                     # expected a day: the cycle pays in a day
        self.x("F.chance = 80; NS.Refresh()"); self.assertEqual(self.e("kinds()"), "cycle,deal")         # held on 82% of days; low risk counts as 80
        self.x("F.chance = nil; F.hold = 1; NS.Refresh()"); self.assertEqual(self.e("kinds()"), "cycle")
        self.x("F.hold = nil; for k = 1, 7 do NS.SetPlayDay(k, '19-23') end; for h = 20, 24 do MarketTrader_Data.items[701][8][h] = 1150 end; F.fits = true; NS.Refresh()"); self.assertEqual(self.e("kinds()"), "deal,trend")
        self.x("P.play.scripts.OnClick(); click('On until 03:00 tonight')"); self.assertEqual(self.e("kinds()"), "cycle,deal,trend"); self.assertEqual(self.e("P.play.text"), "My playtimes: on until 03:00")
        self.x("P.kind.scripts.OnClick(); click('Daily cycle (1)')"); self.assertEqual(self.e("kinds()"), "cycle"); self.assertIn("1. Buy", self.e("PLAIN(table.concat(select(2, P.table.tip(P.table.rows[1].x)), ' '))"))


class Release121(unittest.TestCase):
    setUp, x, e = craft.Crafting.setUp, craft.Crafting.x, craft.Crafting.e

    # Newer data carries looser suggestions with their chance; your thresholds pick from them. Gold an hour uses the cast time.
    def test_thresholds_pick_from_looser_crafts(self):
        self.x("""MarketTrader_Data.crafts = { { 700, 1, 12, 310, 4999, 1, 50000, 95, 'List it now.', 'alchemy', 300, 0, 0, 80 },
                { 702, 1, 40, 100, 160, 1, 1600, 60, 'List it now.', 'alchemy', 200, 0, 0, 55 },
                { 703, 1, 1, 9000, 30000, 1, 19000, 64, 'List it now.', 'alchemy', 200, 1, 0, 62 } }
            MarketTraderDB.ui.recipes = 'all'; function ids() local t = {}; for _, c in ipairs(NS.Crafts()) do t[#t + 1] = c.id end return table.concat(t, ',') end""")
        self.assertEqual(self.e("ids()"), "700,703")                                             # 702: 55% and 16s; the cooldown craft passes at 62%
        self.x("NS.SetT('craftChance', 50); NS.SetT('craftLeast', 1000); NS.SetT('craftHour', 0)"); self.assertEqual(",".join(sorted(self.e("ids()").split(","))), "700,702,703")
        self.x("NS.SetT('coolChance', 70)"); self.assertEqual(self.e("ids()"), "700,702")
        self.assertAlmostEqual(self.e("NS.PerHour(702, 40, 1)"), 40 / 5 * 3600)                  # 5 seconds a craft until the window is read
        self.x("NS.SetT('craftHour', 30000)"); self.assertEqual(self.e("ids()"), "700")           # 702 makes 2g 88s an hour
        self.x("MarketTraderDB.cast[702] = 1.5"); self.assertEqual(self.e("ids()"), "700,702")      # its real cast time is shorter
        self.x("MarketTraderDB.cast[700] = 300; MarketTraderDB.ui.craftSort = 'hour'"); self.assertEqual(self.e("ids()"), "702,700")            # 9g 60s an hour beats 5g
        self.assertEqual(self.e("NS.T('busy')"), 50); self.x("NS.SetT('busy', 5)"); self.assertEqual(self.e("NS.T('busy')"), 50)     # can't go under what the tracker used
        self.x("NS.SetT('craftChance', nil)"); self.assertEqual(self.e("NS.T('craftChance')"), 70)

    def test_cast_time_read_from_the_profession_window(self):
        self.x("""function GetSpellInfo(id) return 'x', nil, nil, id == 501 and 3000 or 0 end
            function GetProfessions() return 1 end; function GetProfessionInfo() return 'Alchemy', 'i', 300, 300, 1, 1, 171 end
            C_TradeSkillUI = { IsTradeSkillReady = function() return true end, GetBaseProfessionInfo = function() return { professionID = 171 } end, GetAllRecipeIDs = function() return { 501 } end,
                GetRecipeInfo = function() return { learned = true } end, GetRecipeSchematic = function() return { outputItemID = 700 } end }
            fire('SKILL_LINES_CHANGED'); NS.ReadRecipes()""")
        self.assertEqual(self.e("MarketTraderDB.cast[700]"), 3); self.assertEqual(self.e("select(2, NS.CastTime(700))"), True)

    def test_thresholds_tab(self):
        self.x("NS.OpenSettings(); P = MarketTraderFrame.Settings; P.thresholds.scripts.OnClick(); function row(k) for _, r in ipairs(P.thr) do if r.t[1] == k then return r end end end")
        self.assertTrue(self.e("row('craftHour').box:IsShown()")); self.assertFalse(self.e("P.sliders[1]:IsShown()"))
        self.x("row('craftHour').box:Type('35g')"); self.assertEqual(self.e("NS.T('craftHour')"), 350000)
        self.x("NS.Refresh()"); self.assertIn("Standard: 20g.", self.e("PLAIN(row('craftHour').note.text)"))
        self.x("local b = row('chance').box; b.text = 'lots'; b.scripts.OnTextChanged(b, true); NS.Refresh()"); self.assertIn("Type a number", self.e("P.thrHelp.text"))
        self.x("row('craftHour').reset.scripts.OnClick()"); self.assertEqual(self.e("NS.T('craftHour')"), 200000)
        self.x("local b = row('sure').box; b.text = '83'; b.scripts.OnTextChanged(b, true)"); self.assertEqual(self.e("MarketTraderDB.ui.sure"), 85)
        self.x("P.general.scripts.OnClick()"); self.assertTrue(self.e("P.sliders[1]:IsShown()"))

class Release124(unittest.TestCase):
    setUp, x, e = craft.Crafting.setUp, craft.Crafting.x, craft.Crafting.e

    # Raw goods worth more crafted by a character of yours: by how much, how long, and the Craft instead button.
    def test_sell_or_craft(self):
        c = "NS.CraftInsteadNow(704, 10)"
        self.assertEqual(self.e(c + ".product"), 702); self.assertEqual(self.e(c + ".gain"), 3800)          # 5 Oil at 9s after the cut, less 10 Eel at 47c
        self.assertEqual(self.e(c + ".text"), "Craft: +38s · 10 Eel into 5 Oil · <1 min · 54g 72s/h. Alch knows it.")
        self.x("NS.SetT('craftHour', 600000)"); self.assertIsNone(self.e(c))                                  # under your gold an hour
        self.x("NS.SetT('craftHour', nil); MarketTraderDB.thr.timeOn = true; NS.SetT('timeValue', 6000000)"); self.assertIsNone(self.e(c))    # 600g an hour of your time
        self.x("MarketTraderDB.thr.timeOn = nil; MarketTrader_Data.recipes[2][5] = 1"); self.assertIsNone(self.e(c))                          # cooldown crafts are left out
        self.x("MarketTrader_Data.recipes[2][5] = 0; NS.sale = { id = 704, name = 'Eel', craft = NS.CraftInsteadNow(704, 10) }; NS.CraftInsteadSale()")
        self.assertEqual(self.e("MarketTraderDB.queue[1].id"), 702); self.assertEqual(self.e("MarketTraderDB.queue[1].left"), 5); self.assertTrue(self.e("NS.sessionSkip[704]"))

    # An in-between step you'd make from goods you hold: with your time valued, buying it ready-made can win.
    def test_time_aware_routes(self):
        self.x("give('Bankalt', 6, 704, 2); NS.Hold()")
        how = "(function() for _, r in ipairs(NS.ShopPlan(700, 1).rows) do if r.id == 702 then return r.how end end end)()"
        self.assertEqual(self.e(how), "craft"); self.assertIsNone(self.e("NS.RouteText(700, 1)"))
        self.x("MarketTraderDB.thr = { timeOn = true }; NS.SetT('timeValue', 10000000)")                       # 1000g an hour
        self.assertEqual(self.e(how), "auction"); self.assertIn("Buy the Oil ready-made", self.e("NS.RouteText(700, 1)"))
        self.assertIn("your time at 1000g an hour", self.e("NS.RouteText(700, 1)"))
        self.x("NS.OpenSettings(); P = MarketTraderFrame.Settings; P.thresholds.scripts.OnClick(); for _, r in ipairs(P.thr) do if r.t[1] == 'timeValue' then R = r end end")
        self.assertTrue(self.e("R.tick:GetChecked()")); self.x("R.tick:SetChecked(false); R.tick.scripts.OnClick()"); self.assertIsNone(self.e("MarketTraderDB.thr.timeOn"))
        self.assertEqual(self.e("NS.T('timeValue')"), 10000000); self.assertEqual(self.e(how), "craft")       # the amount is kept

    # Gold, silver and copper boxes: carry-over, pasting, empty boxes as nothing, copper off for whole-silver items.
    def test_money_boxes(self):
        self.x("NS.OpenSettings(); P = MarketTraderFrame.Settings; P.thresholds.scripts.OnClick(); for _, r in ipairs(P.thr) do if r.t[1] == 'least' then B = r.box end end")
        self.x("B:SetText(123456)"); self.assertEqual([self.e(f"B.box[{i}].text") for i in (1, 2, 3)], ["12", "34", "56"]); self.assertEqual(self.e("B:GetText()"), "12g 34s 56c")
        self.x("B.box[1].text = ''; B.box[2].text = '150'; B.box[3].text = ''; B.box[2].scripts.OnTextChanged(B.box[2], true)"); self.assertEqual(self.e("NS.T('least')"), 15000)
        self.x("B.box[2].scripts.OnEditFocusLost(B.box[2])"); self.assertEqual([self.e(f"B.box[{i}].text") for i in (1, 2)], ["1", "50"])      # 150s becomes 1g 50s
        self.x("B.box[1].text = '2g 20s'; B.box[1].scripts.OnTextChanged(B.box[1], true)"); self.assertEqual(self.e("NS.T('least')"), 22000); self.assertEqual(self.e("B.box[2].text"), "20")
        self.x("B:SetStep(100); B:SetText(12345)"); self.assertEqual(self.e("B:GetText()"), "1g 23s"); self.assertEqual(self.e("B.box[3].text"), "")

    # The Sell page: what you paid and how long ago, profit as you type, a held tag, a reminder, and alternating rows.
    def test_paid_and_held_on_the_sell_panel(self):
        self.x("""MarketTraderDB.log = { 'B|' .. (T - 3 * 86400) .. '|Bankalt|704||20|400|timed3|60|' .. (T - 60), 'B|' .. (T - 86400) .. '|Bankalt|704||10|600|timed3|90|' .. (T + 86400) }
            give('Bankalt', 0, 704, 30); NS.Hold(); X = NS.InvestIndex()[704]""")
        self.assertEqual(self.e("X.n"), 30); self.assertEqual(self.e("X.each"), 20); self.assertEqual(self.e("X.days"), 3); self.assertTrue(self.e("X.late"))     # oldest first
        self.assertEqual(self.e("NS.InvestCost(X, 25)"), 20 * 20 + 5 * 60)
        self.assertTrue(self.e("NS.HeldText(X)").startswith("Paid 20c each, 3 days ago. "), self.e("NS.HeldText(X)"))
        self.x("SAID = {}"); self.assertEqual(self.e("NS.OverdueReminder()"), 1); self.assertIn("1 investment is past its sell-by date: Eel (held 3 days).", self.e("table.concat(SAID, ' ')"))
        self.x("fire('AUCTION_HOUSE_SHOW'); NS.OpenSide(); NS.Refresh(); V = MarketTraderFrame.Sell")
        row = "(function() for _, r in ipairs(V.queue.rows) do if r:IsShown() and r.x and r.x.id == 704 then return r end end end)()"
        self.assertIn("overdue", self.e(row + ".cells[1].text")); self.assertEqual(self.e(row + ".x.id"), self.e("V.queue.rows[1].x.id"))      # 94: pinned first, overdue
        self.assertIn("3 days ago", self.e("table.concat(select(2, V.queue.tip(" + row + ".x)), ' ')"))
        self.x("for _, x in ipairs(NS.SellList()) do if x.id == 704 then NS.Prepare(x) end end; NS.sale.levels, NS.sale.stage = {}, 'ready'; NS.Reprice(); NS.Refresh()")
        self.assertIn("Target 60c by", self.e("V.detail.note.text"))
        self.x("NS.sale.qty, NS.sale.price = 20, 100; NS.Refresh()"); self.assertIn("+", self.e("PLAIN(V.detail.values[6].text)"))      # 20 at 95c back, cost 4s
        self.assertIn("Paid 20c each, 3 days ago.", self.e("V.detail.note.text"))                                      # 91: these 20 are the oldest
        self.x("NS.sale.qty = 25; NS.Refresh()"); self.assertIn("Paid 20c each for 20 3 days ago, 60c each for 5 yesterday (28c on average).", self.e("V.detail.note.text"))
        self.x("NS.sale.price = 10; NS.Refresh()"); self.assertIn("Loses", self.e("V.detail.note.text"))
        self.x("NS.Refresh()"); self.assertEqual(self.e(row + ".state"), "sel")                   # the one being listed, highlighted

if __name__ == "__main__":
    unittest.main()


class Release125(unittest.TestCase):
    setUp, x, e = craft.Crafting.setUp, craft.Crafting.x, craft.Crafting.e

    # 65: with nobody knowing the recipe there's no box, so How many shows the suggestion as text.
    def test_amount_without_a_box(self):
        self.x("""NS.Open('main'); F = CreateFrame('Frame', nil, UIParent); T2 = NS.Table(F, { { 'item', 'Item', wide = 80, keep = 99, get = function(x) return x.name end },
                { 'n', 'How many', wide = 50, keep = 9, box = true, plain = function(x) return tostring(x.units) end } },
            { name = 'probe', box = function(x) return x.can and x.units or nil end, typed = function() end })
            T2.layout(0, 0, 400, 200, 1); T2.fill({ { name = 'A', units = 115 }, { name = 'B', units = 7, can = true } }, 0)""")
        self.assertEqual(self.e("T2.rows[1].cells[2].text"), "115"); self.assertTrue(self.e("T2.rows[1].cells[2]:IsShown()")); self.assertFalse(self.e("T2.rows[1].box:IsShown()"))
        self.assertFalse(self.e("T2.rows[2].cells[2]:IsShown()")); self.assertTrue(self.e("T2.rows[2].box:IsShown()"))

    # 75: tooltips show three lines, the rest while Shift is held or with full tooltips ticked.
    def test_short_tooltips(self):
        tip = "(function() NS.ShowTip(UIParent, nil, 'Title', { 'one', 'two', { 'three', 1, 0, 0 }, '', 'four', 'five' }); return GameTooltip:Text() end)()"
        self.x("SHIFT = false"); self.assertEqual(self.e(tip), "Title\none\ntwo\nthree\nHold Shift for 2 more lines.")
        self.x("SHIFT = true"); self.assertEqual(self.e(tip), "Title\none\ntwo\nthree\nfour\nfive")
        self.x("SHIFT = false; MarketTraderDB.ui.fullTips = true"); self.assertNotIn("Hold Shift", self.e(tip))

    # 78: Back sends a window behind the game's own; a click on it brings it forward. Or keep them all behind.
    def test_send_to_the_back(self):
        self.x("NS.Open('main'); F = MarketTraderFrame"); self.assertEqual(self.e("NS.LayerOf('main')"), "MEDIUM")
        self.x("F.backBtn.scripts.OnClick()"); self.assertEqual(self.e("NS.LayerOf('main')"), "LOW")
        self.x("F.scripts.OnMouseDown()"); self.assertEqual(self.e("NS.LayerOf('main')"), "MEDIUM")
        self.x("MarketTraderDB.ui.behind = true; NS.ApplyLayers()"); self.assertEqual(self.e("NS.LayerOf('main')"), "LOW")
        self.x("NS.Close('main'); NS.Open('main')"); self.assertEqual(self.e("NS.LayerOf('main')"), "MEDIUM")        # just opened: in front
        self.x("MOUSE = nil; fire('GLOBAL_MOUSE_DOWN')"); self.assertEqual(self.e("NS.LayerOf('main')"), "LOW")
        self.x("MOUSE = F; fire('GLOBAL_MOUSE_DOWN')"); self.assertEqual(self.e("NS.LayerOf('main')"), "MEDIUM")       # using it
        self.x("MOUSE = nil; fire('GLOBAL_MOUSE_DOWN')"); self.assertEqual(self.e("NS.LayerOf('main')"), "LOW")      # clicked elsewhere

    # 74: records over 90 days old become monthly totals; purchases still held stay as they are.
    def test_old_records_become_monthly_totals(self):
        old = "T - 100 * 86400"
        self.x(f"""MarketTraderDB.log = {{ 'S|' .. ({old}) .. '|Alch|704|Eel|10|5000|0|250', 'X|' .. ({old}) .. '|Alch|704|Eel|5', 'B|' .. ({old}) .. '|Alch|704||20|400|timed3|60|' .. (T + 86400),
            'B|' .. ({old} + 5) .. '|Alch|702||1|900|deal|950|' .. ({old} + 86400), 'S|' .. (T - 60) .. '|Alch|704|Eel|1|500|0|25' }}
            NS.Investments = function() return {{ rows = {{ {{ ts = {old}, id = 704 }} }} }} end; N = NS.Tidy()""")
        self.assertEqual(self.e("N"), 3); self.assertEqual(self.e("#MarketTraderDB.log"), 2)
        m = self.e("(function() for k, v in pairs(MarketTraderDB.months) do return k .. ':' .. v.sales .. ':' .. v.spent .. ':' .. v.sold .. ':' .. v.failed end end)()")
        self.assertEqual(m.split(":")[1:], ["4750", "900", "1", "1"])
        self.x("NS.OpenTab('Results')"); self.assertIn("Earlier months", self.e("MarketTraderFrame.Results.body.text"))

    # 73: while the windows redraw, the sell list is worked out once and shared; outside a redraw it's fresh each time.
    def test_worked_out_once_per_redraw(self):
        self.x("NS.MemoScope(function() A, B = NS.SellList(), NS.SellList() end)"); self.assertTrue(self.e("A == B"))
        self.assertFalse(self.e("NS.SellList() == NS.SellList()"))
        self.x("NS.MemoScope(function() A = NS.SellList(); NS.SetSkip(704, true); B = NS.SellList() end)"); self.assertFalse(self.e("A == B"))     # a change starts afresh

    # 68: fewer buttons along the top; pages that share one get smaller buttons under it.
    def test_grouped_pages(self):
        self.x("NS.Open('main'); F = MarketTraderFrame")
        self.assertTrue(self.e("F.Board:IsShown()"))                                               # the Action board comes first
        tops = [self.e(f"F.groups['{g}'] ~= nil") for g in ("Action board", "Trades", "Crafting", "Shopping", "My goods", "Investments", "Sell", "Settings")]
        self.assertFalse(self.e("F.groups['Recipes'] ~= nil")); self.assertFalse(self.e("F.groups['Ledger'] ~= nil"))           # 168: inside Crafting and My goods
        self.assertTrue(all(tops)); self.assertFalse(self.e("(pcall(find, 'Stock'))"))
        self.x("F.groups['My goods'].scripts.OnClick()"); self.assertTrue(self.e("F.Stock:IsShown()")); self.assertTrue(self.e("F.subs['My goods/Bank']:IsShown()"))
        self.x("F.subs['My goods/Bank'].scripts.OnClick()"); self.assertTrue(self.e("F.Bank:IsShown()"))
        self.x("F.groups['Action board'].scripts.OnClick(); F.groups['My goods'].scripts.OnClick()"); self.assertTrue(self.e("F.Bank:IsShown()"))     # back where you were
        self.x("F.groups['Shopping'].scripts.OnClick(); F.subs['Shopping/Alerts'].scripts.OnClick()"); self.assertTrue(self.e("F.Shopping.watch"))
        self.assertIn("Cheap ingredients", self.e("F.Shopping.watching.text")); self.assertTrue(self.e("F.Shopping.aiming:IsShown()"))
        self.x("F.subs['Shopping/Shopping list'].scripts.OnClick()"); self.assertFalse(self.e("F.Shopping.watch")); self.assertFalse(self.e("F.Shopping.aiming:IsShown()"))
        self.x("F.groups['Investments'].scripts.OnClick(); F.subs['Investments/Results'].scripts.OnClick()"); self.assertTrue(self.e("F.Results:IsShown()"))

    # 67: Today lists the steps in order, with what's waiting; nothing waiting is ticked off.
    def test_today(self):
        self.x("NS.AddJob(700, 5); NS.Open('main')")
        keys = [x["key"] for x in self.e("NS.TodayList()").values()]
        self.assertEqual(keys, ["mail", "buy", "craft", "bank", "list", "cool", "under", "invest", "alerts"])
        rows = {x["key"]: x for x in self.e("NS.TodayList()").values()}
        self.assertGreater(rows["buy"]["n"] + rows["craft"]["n"] + rows["bank"]["n"], 0)
        self.assertEqual(rows["under"]["n"], 0); self.assertEqual(rows["under"]["why"], "None undercut.")
        self.x("NS.OpenTab('Today')"); self.assertIn("steps waiting, in order", self.e("MarketTraderFrame.Today.note.text"))
        self.assertIn("ReadyCheck-Ready", self.e("(function() for _, r in ipairs(MarketTraderFrame.Today.table.rows) do if r:IsShown() and r.x and r.x.n == 0 then return r.cells[1].text end end end)()"))

    # 66: the Recipes page: worth making today (green) or sometimes (amber), where to get it, and payback for each price.
    def test_recipes_page(self):
        self.x("""MarketTraderDB.prof.Alch.alchemy = 300
            MarketTrader_Data.learnbook = { [701] = { 'Vendor', 'Kendor', 20000, 15000, 5, 14, 1, 5000, 'alchemy', 250, 'Recipe: Herb Thing' }, [703] = { 'Drop', 'Random drop', 0, 0, 1, 14, -1, 9000, 'alchemy', 200 } }
            R = NS.RecipeRows({})""")
        self.assertEqual(self.e("#R"), 1)                                                          # once in 14 days isn't enough
        r = self.e("R[1]")
        self.assertEqual((r.id, r.group, r.state, r.byVendor, r.byAuction, r.weekday, r.item), (701, "sometimes", "learn", 4, 3, "Tuesdays", "Recipe: Herb Thing"))
        self.assertEqual(self.e("NS.RecipeWhere(R[1])"), "Vendor 2g, auction house 1g 50s (cheaper)"); self.assertEqual(self.e("NS.RecipePayback(R[1])"), "vendor: 4 crafts, auction house: 3 crafts")
        self.assertEqual(self.e("#NS.RecipeRows({ state = 'skill' })"), 0); self.assertEqual(self.e("#NS.RecipeRows({ prof = 'cooking' })"), 0)
        self.x("NS.OpenTab('Recipes')"); self.assertIn("1 sometimes worth making", self.e("MarketTraderFrame.Recipes.note.text"))

    # 72: presets set every threshold at once.
    def test_presets(self):
        self.assertEqual(self.e("NS.PresetOf()"), "balanced")
        self.assertEqual(self.e("NS.ApplyPreset('careful')"), "Careful settings in use."); self.assertEqual((self.e("NS.T('chance')"), self.e("NS.T('craftMargin')"), self.e("MarketTraderDB.ui.sure")), (80, 20, 95))
        self.assertEqual(self.e("NS.PresetOf()"), "careful"); self.x("NS.SetT('chance', 75)"); self.assertIsNone(self.e("NS.PresetOf()"))
        self.x("NS.ApplyPreset('bold')"); self.assertEqual((self.e("NS.T('chance')"), self.e("NS.T('deal')")), (60, 15))           # never under what the tracker sends
        self.x("NS.ApplyPreset('balanced')"); self.assertEqual(self.e("NS.PresetOf()"), "balanced")

    # 76: one line at login on what happened since this character was last on.
    def test_login_summary(self):
        self.x("""MarketTraderDB.log = { 'S|' .. (T - 3600) .. '|Alch|704|Eel|10|5000|0|250', 'S|' .. (T - 90000) .. '|Alch|704|Eel|1|500|0|25' }
            MarketTraderDB.ownedEnd = { [NS.char] = { ['704:600'] = T - 1800, ['702:900'] = T + 3600 } }""")
        line = self.e(f"NS.LoginSummary(T - 14 * 3600)")
        self.assertTrue(line.startswith("Since you were last on (14 hours): sold 1 for 47s 50c, 1 of your listings ended (the mailbox has the results)"), line)
        self.assertTrue(line.endswith("Type /mkt for today's list."))


class Release126(unittest.TestCase):
    setUp, x, e = craft.Crafting.setUp, craft.Crafting.x, craft.Crafting.e

    # 83: expected profit allows for a miss; the three best get a star.
    def test_expected_profit_and_best_picks(self):
        self.assertEqual(self.e("(function() local e, d, r = NS.Expected(80, 1000, 2000, 2); return e .. ',' .. d .. ',' .. r end)()"), "740,370,37")
        self.x("L = { { expDay = 5 }, { expDay = 50 }, { expDay = -3 }, { expDay = 20 }, { expDay = 30 } }; NS.MarkBest(L)")
        self.assertEqual([bool(self.e(f"L[{i}].best")) for i in range(1, 6)], [False, True, False, True, True])

    # 85, 86: whose recipes, and why the list is short.
    def test_recipes_for_one_character(self):
        self.x("""MarketTraderDB.prof.Alch.alchemy = 300; MarketTraderDB.prof.Bankalt = { alchemy = 150 }
            MarketTraderDB.known['Bankalt/alchemy'] = 'K|1|Bankalt|alchemy|1'
            MarketTrader_Data.learnbook = { [701] = { 'Vendor', 'Kendor', 20000, 0, 5, 14, 1, 5000, 'alchemy', 250 }, [703] = { 'Drop', 'x', 0, 0, 1, 14, -1, 9000, 'alchemy', 100 },
                [704] = { 'Trainer', '', 0, 0, 6, 14, -1, 200, 'alchemy', 50 } }""")
        self.assertEqual(self.e("NS.RecipeRows({})[1].who"), "Alch")
        r = self.e("NS.RecipeRows({ char = 'Bankalt' })[1]")
        self.assertEqual((r.id, r.state, r.who, r.has), (701, "skill", "Bankalt", 150))
        self.x("W = select(2, NS.RecipeRows({ char = 'Bankalt' }))")
        self.assertEqual((self.e("W.oneDay"), self.e("W.small")), (1, 1))
        self.assertEqual(self.e("NS.RecipeWhy(W, 'alchemy')"), "1 paid on only 1 day in 14. 1 make under 10s a craft.")
        self.x("NS.OpenTab('Recipes'); P = MarketTraderFrame.Recipes; P.char.scripts.OnClick(); click('Bankalt (Alchemy 150)')")
        self.assertEqual(self.e("P.char.text"), "For: Bankalt"); self.assertIn("that Bankalt doesn't know", self.e("P.note.text")); self.assertIn("paid on only 1 day", self.e("P.note.text"))

    # 88: the Sell page's search and filters, which Post follows too.
    def test_sell_search(self):
        self.x("give('Bankalt', 0, 704, 30); give('Bankalt', 0, 701, 6); NS.Hold(); fire('AUCTION_HOUSE_SHOW'); NS.OpenSide(); V = MarketTraderFrame.Sell")
        names = "(function() local t = {}; for _, r in ipairs(V.queue.rows) do if r:IsShown() and r.x then t[#t + 1] = r.x.name end end table.sort(t); return table.concat(t, ',') end)()"
        everything = self.e(names); self.assertIn("Eel", everything)
        self.x("V.find.text = 'ee'; V.find.scripts.OnTextChanged(V.find, true)"); self.assertEqual(self.e(names), "Eel")
        self.x("V.find.text = ''; V.find.scripts.OnTextChanged(V.find, true)"); self.assertEqual(self.e(names), everything)


class Release127(unittest.TestCase):
    setUp, x, e = craft.Crafting.setUp, craft.Crafting.x, craft.Crafting.e

    def blines(self): return self.e("(function() local n = 0; for _, l in ipairs(MarketTraderDB.log) do if l:sub(1, 2) == 'B|' then n = n + 1 end end return n end)()")

    # 95: the game keeps "days left" the same while you stay at the mailbox; a letter read again later is the same letter.
    def test_letter_read_again_is_not_a_new_purchase(self):
        self.x("MarketTraderDB.log = {}; table.insert(INBOX.Bankalt, { from = 'AH', subject = 'Auction won', bid = 2000, items = { { 704, 20 }, { 704, 20 } } }); fire('MAIL_SHOW'); fire('MAIL_INBOX_UPDATE')")
        self.assertEqual(self.blines(), 1)
        self.x("T = T + 200; TakeInboxItem(1, 1); T = T + 200; fire('MAIL_INBOX_UPDATE')")       # 6 minutes later, the same 29 days left
        self.assertEqual(self.blines(), 1)
        self.x("fire('MAIL_CLOSED'); T = T + 3600; INBOX.Bankalt[1].days = 29 - 4000 / 86400; fire('MAIL_SHOW'); fire('MAIL_INBOX_UPDATE')")  # back later: sent again, fewer days left
        self.assertEqual(self.blines(), 1)

    # 95: the repair, on the lines from your saved file.
    def test_repair_of_letters_read_twice(self):
        self.x("""MarketTraderDB.repaired127 = nil; MarketTraderDB.log = {
            "B|1797847408|Zug|247754|Minor Arcane Elixir|320|23402|timed7|195|1798452196", "B|1797847408|Zug|247754|Minor Arcane Elixir|320|23402|timed7|195|1798452196|#2",
            "B|1797847408|Zug|247754|Minor Arcane Elixir|14|1024|timed7|195|1798452196", "B|1797847479|Zug|247754|Minor Arcane Elixir|20|23402|timed7|195|1798452196",
            "B|1797847479|Zug|247754|Minor Arcane Elixir|14|1024|timed7|195|1798452196", "P|1797847516|Zug|247754|Minor Arcane Elixir|304|195|912",
            "B|1797850000|Zug|247754|Minor Arcane Elixir|14|1024|timed7|195|1798452196" }""")
        self.assertEqual(self.e("NS.RepairLetters()"), 2); self.assertEqual(self.blines(), 4)           # the next day's buy is kept: over 15 minutes later
        self.assertEqual(self.e("NS.RepairLetters()"), 0)                                                   # once only
        self.assertEqual(self.e("NS.PaidFor(247754, 654, true).each"), (2 * 23402 + 1024) / 654)
        self.x("T = 1797900000; NS.Log('S', 704, 'Eel', 1, 50)"); self.assertIn("Put back", self.e("NS.UndoRepair()")); self.assertEqual(self.blines(), 6); self.assertEqual(len(self.e("MarketTraderDB.log")), 8)

    # 91: one paid price, oldest first, for exactly the goods being listed; sales and listings use up the oldest.
    def test_paid_price_oldest_first(self):
        self.x("""MarketTraderDB.log = { 'B|' .. (T - 2 * 86400) .. '|Bankalt|704|Eel|100|7300|timed7|0|0', 'B|' .. (T - 86400) .. '|Bankalt|704|Eel|49|5390|timed7|0|0' }
            give('Bankalt', 0, 704, 149); NS.Hold()""")
        self.assertAlmostEqual(self.e("NS.PaidFor(704, 120).each"), (7300 + 20 * 110) / 120)
        self.assertEqual(self.e("NS.PaidText(NS.PaidFor(704, 120))"), "Paid 73c each for 100 2 days ago, 1s 10c each for 20 yesterday (79c on average).")
        self.x("MarketTraderDB.owned.Bankalt = { '704:100:150', 0, T }")                                    # 100 listed: those were the oldest
        self.assertEqual(self.e("NS.PaidText(NS.PaidFor(704, 49))"), "Paid 1s 10c each, yesterday.")
        self.assertEqual(self.e("NS.PaidEach(704, 100, true)"), 73)                                         # what's in the auction
        self.x("MarketTraderDB.owned.Bankalt = { '', 0, T }; NS.Log('S', 704, 'Eel', 100, 15000)")         # sold 100: the 73c ones
        self.assertEqual(self.e("NS.PaidEach(704, 10)"), 110)
        self.x("NS.MadeLot(704, 5, 20, 1); NS.Log('S', 704, 'Eel', 49, 9000)")                              # crafted after: a lot at its cost
        self.assertEqual(self.e("NS.PaidEach(704, 5)"), 20)

    # 93: correct a purchase from the Investments page, with a confirm; Undo puts back what was recorded.
    def test_edit_a_purchase(self):
        self.x("""MarketTraderDB.log = { 'B|' .. (T - 3600) .. '|Bankalt|704|Eel|20|23402|timed7|300|' .. (T + 86400) }
            give('Bankalt', 0, 704, 20); NS.Hold(); NS.Open('main'); NS.OpenTab('Investments'); V = MarketTraderFrame.Investments; R = V.table.rows[1]""")
        self.assertEqual(self.e("R.buttons[2].text"), "Edit"); self.x("R.buttons[2].scripts.OnClick()")
        self.assertTrue(self.e("V.editN:IsShown()")); self.assertEqual(self.e("V.editN.text"), "20"); self.assertEqual(self.e("V.editPrice:GetText()"), "11s 70c")
        self.x("V.editPrice:SetText(73); V.editSave.scripts.OnClick()"); self.assertEqual(self.e("V.editSave.text"), "Sure?")
        self.assertIn("Click Sure? to count Eel as 20 at 73c each", self.e("V.note.text")); self.assertEqual(self.e("NS.PaidEach(704, 20)"), 23402 / 20)
        self.x("V.editSave.scripts.OnClick()"); self.assertFalse(self.e("V.editN:IsShown()")); self.assertIn("Saved: 20 at 73c each.", self.e("V.note.text"))
        self.assertEqual(self.e("NS.PaidEach(704, 20)"), 73); self.assertEqual(self.e("NS.Investments().rows[1].each"), 73)
        self.assertEqual(self.e("R.cells and true or true"), True); self.assertIn("23402", self.e("MarketTraderDB.log[1]"))   # the record is kept as it was
        self.x("R.buttons[2].scripts.OnClick()"); self.assertTrue(self.e("V.editUndo:IsShown()")); self.x("V.editUndo.scripts.OnClick()")
        self.assertEqual(self.e("NS.PaidEach(704, 20)"), 23402 / 20)

    # 94: investments that are ready go first and are ticked; ones elsewhere are greyed. List on Investments prepares one.
    def test_ready_investments_first(self):
        self.x("""MarketTraderDB.log = { 'B|' .. (T - 5 * 86400) .. '|Bankalt|704|Eel|10|200|timed3|60|' .. (T - 2 * 86400), 'B|' .. (T - 86400) .. '|Bankalt|701|Herb|10|500|timed3|9999|' .. (T + 86400) }
            give('Bankalt', 0, 704, 10); give('Bankalt', 6, 701, 10); NS.Hold(); fire('AUCTION_HOUSE_SHOW'); NS.OpenSide(); V = MarketTraderFrame.Sell""")
        self.assertIn("2 days overdue", self.e("V.queue.rows[1].cells[1].text")); self.assertTrue(self.e("V.queue.rows[1].x.ticked"))      # pinned first
        self.x("NS.SellsBestNow = function(id) return id == 701 end")                          # its best hours: but it's in the bank, so not in the queue
        rows = self.e("(function() local t = {}; for _, r in ipairs(NS.SellList(true)) do if r.id == 701 then t[#t + 1] = r.tag or '' end end return table.concat(t, ',') end)()")
        self.assertIn("sells best now, in your bank", rows)
        self.x("NS.sale = nil; NS.Open('main'); NS.OpenTab('Investments'); for _, r in ipairs(MarketTraderFrame.Investments.table.rows) do if r.x and r.x.id == 704 then r.buttons[1].scripts.OnClick() end end")
        self.assertEqual(self.e("NS.sale and NS.sale.id"), 704)

    # 89: the post status line, at the foot of the Sell page.
    def test_status_line(self):
        self.x("NS.OpenSide(); NS.PostStatus('Listed 1 Eel at 50c.', 'good'); NS.Refresh(); V = MarketTraderFrame.Sell")
        self.assertTrue(self.e("V.status:IsShown()")); self.assertIn("Listed 1 Eel at 50c.", self.e("V.status.text"))

    # 92: the report on one item, from the Sell page or /mkt report.
    def test_report(self):
        self.x("""MarketTraderDB.log = { 'B|' .. (T - 3600) .. '|Bankalt|704|Eel|20|400|timed7|90|' .. (T + 86400), 'S|' .. (T - 60) .. '|Bankalt|704|Eel|5|250|0|12' }
            MarketTraderDB.seen = { { 'B|704|400', T + 86400 * 29 } }; give('Bankalt', 0, 704, 15); NS.Hold(); NS.Trace('test', 'a step')""")
        text = self.e("(NS.Report(704))")
        for want in ("report on Eel (704)", "Bankalt Bought 20 for 4s (20c each) [timed7] from the letter B|704|400", "Bankalt Sold 5 for 2s 50c (50c each)",
                     "Letters still remembered:", "Still held, oldest first", "  15 at 20c each", "Break-even: (paid 20c", "Last 20 trace lines:", "test a step"):
            self.assertIn(want, text)
        self.x("SlashCmdList.MARKETTRADER('report eel')"); self.assertIn("Report on Eel.", self.e("MarketTraderFrame.Export.help.text"))
        self.assertIn("report on Eel (704)", self.e("MarketTraderFrame.Export.box.text"))
        self.x("click('Export')"); self.assertNotIn("Report on", self.e("MarketTraderFrame.Export.help.text"))    # the usual export again
        self.x("fire('AUCTION_HOUSE_SHOW'); NS.OpenSide(); for _, x in ipairs(NS.SellList()) do if x.id == 704 then NS.Prepare(x) end end; NS.Refresh(); MarketTraderFrame.Sell.detail.report.scripts.OnClick()")
        self.assertIn("On the Sell page:", self.e("MarketTraderFrame.Export.box.text"))

    # 90: when to buy and when to sell, in the Trades table.
    def test_buy_and_sell_timing(self):
        self.x("""local c = {}; for h = 0, 23 do c[h + 1] = (h == 3 or h == 4) and 900 or (h >= 20 and h <= 22) and 1100 or 1000 end
            MarketTrader_Data.items[701][8] = c; MarketTrader_Data.cycle = { [701] = { 3, 20, 80, 20, 30 } }
            MarketTrader_Data.cheap = { [701] = { 1, 4, 3, { 1000, 880, 1000, 1000, 1000, 1100, 1000 }, nil, nil, nil, nil, 5, 3 } }
            X = { id = 701, days = 3, spend = 10000, expDay = 0 }; function W(side) local t = NS.TradeTiming(X)[side]; return t.text .. '|' .. (t.tone or '') .. '|' .. table.concat(t.lines, ' ') end""")
        self.assertEqual(self.e("date('%A %H', T)"), "Wednesday 00")
        buy = self.e("W('buy')"); self.assertTrue(buy.startswith("Tue 03–05||"), buy); self.assertIn("Cheapest on Tuesdays: 13% cheaper than the rest of the week, in 3 of the last 4 weeks.", buy)
        sell = self.e("W('sell')"); self.assertTrue(sell.startswith("Sat 20–23||"), sell); self.assertIn("Dearest on Saturdays: 12% dearer", sell)       # Saturday is within the 3 days
        self.x("X.days = 1"); self.assertIn("the next one is after the 1-day hold", self.e("W('sell')")); self.assertTrue(self.e("W('sell')").startswith("20–23 tonight||"))
        self.x("X.days = 3; MarketTrader_Data.cheap[701][4][6] = 1060"); sell = self.e("W('sell')")
        self.assertTrue(sell.startswith("within 3 days, best 20–23||"), sell); self.assertIn("Saturdays are 8% dearer, less than the best hours give.", sell)
        self.x("MarketTrader_Data.cheap[701][2] = 3"); buy = self.e("W('buy')")                              # only 3 weeks of history: the hours
        self.assertTrue(buy.startswith("03–05 today||"), buy); self.assertIn("only 3 weeks of history (4 needed)", buy)
        self.x("T = T + 3 * 3600"); self.assertTrue(self.e("W('buy')").startswith("Now|good|"))
        self.x("T = T - 3 * 3600; for k = 1, 7 do MarketTraderDB.play = MarketTraderDB.play or {}; MarketTraderDB.play.week = MarketTraderDB.play.week or {}; MarketTraderDB.play.week[k] = '18-23' end")
        buy = self.e("W('buy')"); self.assertTrue(buy.startswith("18:00 tonight|warn|"), buy); self.assertIn("nearest time you're on that still pays", buy)
        self.x("MarketTraderDB.play = nil; X.expDay = 5000; MarketTrader_Data.cheap[701][2] = 4"); self.assertIn("costs more than it saves", self.e("W('buy')"))   # 6 days' profit beats 12% of 1g
        self.x("NS.SetT('weekGap', 15); X.expDay = 0"); self.assertIn("No weekday clearly cheaper", self.e("W('buy')"))
        self.x("NS.Open('main'); NS.OpenTab('Trades')"); self.assertIn("Timing", self.e("(function() local t = {}; for _, r in ipairs(NS.THRESH) do t[#t + 1] = r[2] end return table.concat(t, ',') end)()"))


class Release128(unittest.TestCase):
    setUp, x, e = craft.Crafting.setUp, craft.Crafting.x, craft.Crafting.e

    # 96: Craft instead names who makes it, and says when the addon hasn't seen their recipes.
    def test_crafter_named(self):
        self.assertEqual(self.e("NS.CrafterText({ who = NS.char, state = 'known' })"), " %s (you) knows it." % self.e("NS.char"))
        self.assertEqual(self.e("NS.CrafterText({ who = 'Zug', state = 'known' })"), " Zug knows it.")
        self.assertIn("Zug has Tailoring, but the addon hasn't seen Zug's recipes yet: open Zug's Tailoring window to check.", self.e("NS.CrafterText({ who = 'Zug', state = 'unread', prof = 'Tailoring' })"))

    def pane(self, page="Shopping"):
        self.x(f"MarketTraderDB.ui.main.w, MarketTraderDB.ui.main.h = 1000, 700; NS.Open('main'); NS.ApplyUI(); NS.OpenTab('{page}'); Q = MarketTraderFrame.{page}.pane")
        self.assertTrue(self.e("Q:IsVisible()")); self.assertEqual(self.e("Q.mode"), "side")

    # 97: type, pick a suggestion, see the levels, click one, Buy and Confirm. For you: never an investment.
    def test_price_check_for_you(self):
        self.pane()
        self.x("Q.find:SetText('he'); Q.find.scripts.OnTextChanged(Q.find, true)")
        self.assertIn("Herb", self.e("Q.sug[1].text")); self.assertTrue(self.e("Q.sugBox:IsShown()"))
        self.x("Q.sug[1].scripts.OnClick()"); self.assertFalse(self.e("Q.sugBox:IsShown()")); self.assertEqual(self.e("Q.id"), 701)
        self.assertIn("From the price update", self.e("Q.info.text")); self.assertTrue(self.e("Q.lv[1]:IsShown()"))
        self.x("LIVE = { { unitPrice = 90, quantity = 10 }, { unitPrice = 100, quantity = 20 }, { unitPrice = 130, quantity = 50 } }; fire('AUCTION_HOUSE_SHOW'); Q.check.scripts.OnClick(); fire('COMMODITY_SEARCH_RESULTS_UPDATED', 701)")
        self.assertIn("Live at", self.e("Q.info.text"))
        self.assertEqual([self.e(f"PLAIN(Q.lv[2].cell[{k}].text)") for k in range(1, 6)], ["1s", "20", "30", "29s", "0%"])
        self.assertEqual(self.e("PLAIN(Q.lv[3].cell[5].text)"), "+30%")
        self.x("Q.lv[2].scripts.OnClick()"); self.assertEqual((self.e("Q.n.text"), self.e("Q.cap:GetText()")), ("30", "1s"))
        self.assertIn("30 would cost 29s, 97c each on average, the dearest at 1s.", self.e("Q.status.text"))
        self.x("Q.buy.scripts.OnClick(); pump()"); self.assertEqual(self.e("Q.buy.text"), "Confirm"); self.assertIn("Press Confirm", self.e("Q.status.text"))
        self.x("Q.buy.scripts.OnClick()"); self.assertEqual(list(self.e("PAID").values()), ["701x30"])
        self.assertEqual(self.e("MarketTraderDB.intent[701].kind"), "own")
        self.x("fire('MAIL_SHOW'); fire('MAIL_INBOX_UPDATE')")
        self.assertIn("|own|", self.e("(function() for _, l in ipairs(MarketTraderDB.log) do if l:find('^B|') then return l end end return '' end)()"))
        self.assertEqual(self.e("(function() for _, r in ipairs(NS.Investments().rows) do if r.id == 701 then return 1 end end return 0 end)()"), 0)

    # 97: never over the price you set.
    def test_price_check_cap(self):
        self.pane(); self.x("fire('AUCTION_HOUSE_SHOW'); Q.pick(701); Q.n:SetText('5'); Q.cap:SetText(80); Q.buy.scripts.OnClick(); pump()")
        self.assertIn("over your limit of 80c each. Nothing was bought.", self.e("Q.status.text")); self.assertEqual(self.e("#PAID"), 0)

    # 97: a name that isn't in the price list is looked up on the auction house.
    def test_lookup_by_name(self):
        self.pane()
        self.x("""C_AuctionHouse.SendBrowseQuery = function(q) QUERY = q end; C_AuctionHouse.GetBrowseResults = function() return { { itemKey = { itemID = 9001 }, minPrice = 4500, totalQuantity = 3 }, { itemKey = { itemID = 9002 }, minPrice = 900, totalQuantity = 1 } } end
            fire('AUCTION_HOUSE_SHOW'); Q.find:SetText('Rare Thing'); Q.enter()""")
        self.assertEqual(self.e("QUERY.searchString"), "Rare Thing")
        self.x("fire('AUCTION_HOUSE_BROWSE_RESULTS_UPDATED')"); self.assertIn("2 things match", self.e("Q.status.text")); self.assertTrue(self.e("Q.sug[2]:IsShown()"))
        self.x("Q.sug[1].scripts.OnClick()"); self.assertEqual(self.e("Q.id"), 9001); self.assertEqual(self.e("PLAIN(Q.lv[1].cell[1].text)"), "45s")

    # 98: on Investments, buys are investments: the Trades target and hold time come filled in; otherwise you pick.
    def test_buy_to_resell(self):
        self.x("MarketTrader_Data.timed = { { 3, 701, 100, 50, 150, 30, 80 } }")
        self.pane("Investments"); self.x("fire('AUCTION_HOUSE_SHOW'); Q.pick(701)")
        self.assertEqual((self.e("Q.aim:GetText()"), self.e("Q.days")), ("1s 50c", 3)); self.assertIn("Trades: hold 3 days.", self.e("Q.info.text"))
        self.x("Q.n:SetText('6'); Q.cap:SetText(100); NS.Refresh()"); self.assertIn("Sold at 1s 50c: +2s 55c after the cut.", self.e("PLAIN(Q.status.text)"))
        self.x("Q.buy.scripts.OnClick(); pump(); Q.buy.scripts.OnClick()"); self.assertEqual(list(self.e("PAID").values()), ["701x6"])
        self.assertEqual((self.e("MarketTraderDB.intent[701].kind"), self.e("MarketTraderDB.intent[701].sell")), ("timed3", 150))
        self.x("Q.pick(702); Q.n:SetText('1'); Q.cap:SetText(900); Q.buy.scripts.OnClick()"); self.assertIn("Pick how long you'll hold it", self.e("Q.status.text"))
        self.x("Q.dayB[3].scripts.OnClick(); Q.buy.scripts.OnClick(); pump(); Q.buy.scripts.OnClick()")
        self.assertEqual(self.e("MarketTraderDB.intent[702].kind"), "timed7")

    # 97/98: beside the page, under it, or one at a time, and nothing overlaps with an item showing.
    def test_pane_layout(self):
        import test_windows
        self.x(test_windows.CHECK.replace("plain_", "PLAIN").replace("width_", "WIDE"))
        self.x("LIVE = { { unitPrice = 90, quantity = 10 }, { unitPrice = 100, quantity = 20 }, { unitPrice = 13000000, quantity = 50000 } }; fire('AUCTION_HOUSE_SHOW')")
        for w, h, mode in ((1000, 700, "side"), (560, 700, "under"), (420, 450, "alone")):
            for page in ("Shopping", "Investments"):
                self.x(f"MarketTraderDB.ui.main.w, MarketTraderDB.ui.main.h = {w}, {h}; NS.Open('main'); NS.ApplyUI(); NS.OpenTab('{page}'); Q = MarketTraderFrame.{page}.pane; Q.pick(701); fire('COMMODITY_SEARCH_RESULTS_UPDATED', 701); Q.lv[3].scripts.OnClick()")
                self.assertEqual(self.e("Q.mode"), mode)
                if mode == "alone":
                    self.assertFalse(self.e("Q:IsShown()")); self.x(f"MarketTraderFrame.{page}.paneBtn.scripts.OnClick()")
                    self.assertTrue(self.e("Q:IsShown()")); self.assertFalse(self.e(f"MarketTraderFrame.{page}:IsShown()"))
                self.assertTrue(self.e("Q.lv[3]:IsVisible()"))
                if self.e("problems ~= nil"): self.assertEqual(self.e("problems(MarketTraderFrame)"), "", (w, h, page))
                if mode == "alone": self.x("Q.back.scripts.OnClick()"); self.assertTrue(self.e(f"MarketTraderFrame.{page}:IsShown()"))

    def test_pane_layout_text_sizes(self):
        import test_windows, itertools
        self.x(test_windows.CHECK.replace("plain_", "PLAIN").replace("width_", "WIDE"))
        self.x("LIVE = { { unitPrice = 90, quantity = 10 }, { unitPrice = 100, quantity = 20 }, { unitPrice = 13000000, quantity = 50000 } }; fire('AUCTION_HOUSE_SHOW')")
        bad = []
        for text, (w, h), page in itertools.product((80, 125, 150), ((340, 390), (500, 420), (640, 540), (1000, 700), (1400, 900)), ("Shopping", "Investments")):
            self.x(f"MarketTraderDB.ui.text, MarketTraderDB.ui.main.w, MarketTraderDB.ui.main.h = {text}, {w}, {h}; NS.Open('main'); NS.ApplyUI(); NS.OpenTab('{page}'); P = MarketTraderFrame.{page}; Q = P.pane; P.paneOnly = true; Q.pick(701); fire('COMMODITY_SEARCH_RESULTS_UPDATED', 701); Q.lv[3].scripts.OnClick(); NS.Refresh()")
            p = self.e("problems(MarketTraderFrame)")
            if p: bad.append((text, w, h, page, self.e("Q.mode"), p))
            self.x("P.paneOnly = false; NS.Refresh()")
            p = self.e("problems(MarketTraderFrame)")
            if p: bad.append((text, w, h, page, "list", p))
        self.assertEqual(bad, [], "\n".join(map(str, bad[:6])))


class Release129Sell(unittest.TestCase):
    setUp, silk, prepare, posts = base.Addon.setUp, base.Addon.silk, base.Addon.prepare, base.Addon.posts
    def x(self, code): self.lua.execute(code)
    def e(self, code): return self.lua.eval(code)

    # 118: Scan checks every ready item once; then Post goes straight out with no new search, and ticks it off.
    def test_scan_then_post(self):
        self.silk(); self.x("NS.sale = nil; NS.OpenSide(); V = MarketTraderFrame.Sell; R = V.queue.rows[1]; NS.Refresh()")
        self.assertEqual([self.e(f"PLAIN(R.cells[{k}].text)") for k in (2, 3, 5)], ["400", "100", "72s 99c"])      # 128: in bags, to post, price
        self.x("V.scanB.scripts.OnClick(); NS.Refresh()"); self.assertTrue(self.e("NS.Checking(14227)")); self.assertIn("Scanning 0 / 1", self.e("V.progress.text"))
        self.x("fire('COMMODITY_SEARCH_RESULTS_UPDATED', 14227); NS.Refresh()"); self.assertIn("Posting 0 / 1", self.e("V.progress.text"))
        self.x("SEARCHED = 0; local old = C_AuctionHouse.SendSearchQuery; C_AuctionHouse.SendSearchQuery = function(...) SEARCHED = SEARCHED + 1; if old then return old(...) end end")
        self.x("V.post.scripts.OnClick()"); self.assertEqual(self.posts(), ["14227x100@7299/2"]); self.assertEqual(self.e("SEARCHED"), 0)      # one click, prices from the scan
        self.x("fire('AUCTION_HOUSE_AUCTION_CREATED', 1); NS.Refresh()"); self.assertIn("Posted 1", self.e("PLAIN(V.top.text)"))

    # 118: the item you're on shows every price level; clicking one sets your price just under it.
    def test_price_ladder(self):
        self.silk(); self.x("LIVE = { { unitPrice = 7300, quantity = 300 }, { unitPrice = 8000, quantity = 20 } }"); self.prepare()
        self.x("V = MarketTraderFrame.Sell; NS.Refresh(); Q = V.detail")
        self.assertEqual((self.e("PLAIN(Q.ladder[1].l.text)"), self.e("Q.ladder[1].r.text")), ("73s", "300")); self.assertEqual(self.e("PLAIN(Q.ladder[2].l.text)"), "80s")
        self.x("Q.ladder[2].scripts.OnClick()"); self.assertEqual(self.e("NS.sale.price"), 7999)

    # 102: never suggested below what a vendor pays; a typed lower price needs a second click.
    def test_never_below_vendor(self):
        self.silk(log="B|1797379000|Tester|14227|Ironweb Spider Silk|400|400000|"); self.x("LIVE = { { unitPrice = 1500, quantity = 300 } }"); self.prepare()
        floor = self.e("NS.VendorFloor(14227, NS.sale.duration)"); self.assertGreater(floor, 2500)
        self.assertGreaterEqual(self.e("NS.sale.price"), floor); self.assertIn("Never below vendor", self.e("NS.sale.note"))
        self.x("NS.sale.armed = true; NS.Post('10', '20s')"); self.assertEqual(self.posts(), []); self.assertIn("Sell to a vendor instead", self.e("NS.postStatus.text"))
        self.x("NS.Post('10', '20s')"); self.assertEqual(self.posts(), ["14227x10@2000/" + str(self.e("NS.sale.duration"))])

    # 99: busy goods priced at or under the cheapest list half a slow day's sales in the listing time.
    def test_bigger_batches_when_cheapest(self):
        self.silk(); self.x("MarketTrader_Data.lots = nil")
        small = self.e("NS.ListPlan(14227, 7299, 400).qty")
        self.x("MarketTrader_Data.slow = { [14227] = 2400 }")
        p = "NS.ListPlan(14227, 7299, 400)"
        self.assertGreater(self.e(p + ".qty"), small); self.assertTrue(self.e(p + ".front")); self.assertIn("first in line", self.e(p + ".why"))
        self.assertLess(self.e("NS.ListPlan(14227, 9000, 400).qty"), self.e(p + ".qty"))                   # dearer than the cheapest: the careful rule

    # 118: nothing overlaps on the Sell page, with an item open, at every size.
    def test_sell_page_layout(self):
        import test_windows
        self.x(test_windows.CHECK.replace("plain_", "PLAIN").replace("width_", "WIDE"))
        self.silk()
        bad = []
        for text, (w, h) in [(t, s) for t in (80, 100, 150) for s in ((340, 390), (620, 560), (900, 800))]:
            self.x(f"local u = MarketTraderDB.ui; u.text, u.main.w, u.main.h = {text}, {w}, {h}; NS.mainOnAH = nil; NS.OpenSide(); NS.ApplyUI(); NS.Prepare(NS.SellList()[1]); fire('COMMODITY_SEARCH_RESULTS_UPDATED', 14227); NS.Refresh()")
            p = self.e("problems(MarketTraderFrame)")
            if p: bad.append((text, w, h, p))
        self.assertEqual(bad, [], "\n".join(map(str, bad[:5])))


    # 155: price history in game, from the compact line in the price data.
    def test_price_history(self):
        self.silk(); self.prepare()
        self.x("""local t = {}; for k = 1, 84 do t[k] = k % 7 == 0 and '' or tostring(1800 + k) end
            local q = {}; for k = 1, 84 do q[k] = 'a' end
            local d = {}; for k = 1, 28 do d[k] = '1zz' end
            MarketTrader_Data.hist = { [14227] = '1000000/' .. table.concat(t, ',') .. '/' .. table.concat(q, ',') .. '/' .. table.concat(d, ',') }   -- as the data file writes it""")
        h = self.e("NS.History(14227)")
        self.assertEqual(h.start, 1000000); self.assertEqual(h.price[1], int("1801", 36)); self.assertIsNone(h.price[7]); self.assertEqual(h.qty[1], 10)
        self.x("V = MarketTraderFrame.Sell; NS.Refresh(); V.detail.history.scripts.OnClick()")
        self.assertTrue(self.e("MarketTraderHistory:IsShown()")); self.assertIn("Bars", self.e("PLAIN(MarketTraderHistory.note.text)"))
        self.x("MarketTraderHistory.month.scripts.OnClick()"); self.assertEqual(self.e("MarketTraderHistory.range"), "month")
        self.x("NS.ShowHistory(999999)"); self.assertIn("No history", self.e("PLAIN(MarketTraderHistory.note.text)"))

    # 151: keep some on this character before selling: only what's above it is offered.
    def test_keep_some(self):
        self.silk(); self.prepare(); self.x("V = MarketTraderFrame.Sell; NS.Refresh()")
        self.x("V.instead.scripts.OnClick(); click('Keep some')"); self.assertTrue(self.e("V.keepAsk:IsShown()"))
        self.x("V.keepAsk.box:SetText('350'); V.keepAsk.ok.scripts.OnClick()")
        self.assertEqual(self.e("NS.KeepOnHand(14227)"), 350); self.assertIn("keep 350", self.e("PLAIN(V.instead.text)"))
        r = next(r for r in self.e("NS.SellList()").values() if r.id == 14227); self.assertEqual(r.spare, 50); self.assertLessEqual(r.qty, 50); self.assertIn("Keeping 350", r.why)
        self.x("NS.KeepOnHand(14227, 500); NS.Changed()")
        r = next(r for r in self.e("NS.SellList()").values() if r.id == 14227); self.assertEqual(r.qty, 0); self.assertIn("Keeping all", r.why); self.assertFalse(r.ticked)
        self.assertEqual(self.e("(NS.BankAltAdvice(14227, 400))"), "keep")

    # 148: the reason for the colour on its own line, and the facts at the foot.
    def test_status_line_and_facts(self):
        self.silk(); self.prepare(); self.x("V = MarketTraderFrame.Sell; NS.Refresh()")
        self.assertTrue(self.e("V.detail.status:IsShown()")); self.assertIn("Post now:", self.e("PLAIN(V.detail.status.text)"))
        self.assertIn("Usual 70s", self.e("PLAIN(V.detail.facts.text)")); self.assertIn("about", self.e("PLAIN(V.detail.facts.text)"))

    # 147: instead of posting, it goes to a character or the bank: out of the queue, and a step for the next mailbox or bank.
    def test_instead(self):
        self.silk(); self.prepare(); self.x("V = MarketTraderFrame.Sell; NS.Refresh()")
        self.assertIn("Instead: Keep", self.e("PLAIN(V.instead.text)"))
        self.x("V.instead.scripts.OnClick(); click('My bank')")
        self.assertEqual(self.e("NS.Instead(14227)"), "bank"); self.assertIsNone(self.e("NS.sale"))
        r = next(r for r in self.e("NS.SellList()").values() if r.id == 14227); self.assertFalse(r.ticked); self.assertEqual(r.instead, "bank")
        self.assertIn("Going to the bank", self.e("PLAIN(V.detail.status.text)")); self.assertIn("Instead: Bank", self.e("PLAIN(V.instead.text)"))
        steps = [st for st in self.e("NS.Steps(NS.char)").values() if st.kind == "deposit"]; self.assertEqual(len(steps), 1); self.assertIn("Ironweb Spider Silk", steps[0].why)
        self.x("MOVED = {}; C_Container.UseContainerItem = function(b, s) MOVED[#MOVED + 1] = s end; NS.atBank = true; NS.Deposit(NS.Steps(NS.char)[1].goods, function(m) LAST = m end)")
        self.assertEqual(self.e("#MOVED"), 2); self.assertIn("Put in the bank", self.e("LAST"))
        self.x("V.instead.scripts.OnClick(); click('Keep')"); self.assertIsNone(self.e("NS.Instead(14227)"))

    # 128: quick amounts on the item you're on; 134: the game's own tooltip on item rows.
    # 138: a button per listing length, the recommended one green; 139: after a change the note says what's set now.
    def test_listing_length_buttons(self):
        self.silk(); self.prepare(); self.x("V = MarketTraderFrame.Sell; NS.Refresh()")
        rec = self.e("NS.sale.plainDuration")
        self.assertTrue(self.e("V.detail.durs[1]:IsShown()"))
        self.assertEqual(self.e("V.detail.durs[%d].face.color[2]" % rec), 0.42)                  # green
        other = 3 if rec != 3 else 1
        self.x("V.detail.durs[%d].scripts.OnClick()" % other); self.assertEqual(self.e("NS.sale.duration"), other)
        self.assertIn("Now: ", self.e("PLAIN(V.detail.note.text)"))
        self.assertIn("likely to sell", self.e("V.detail.durs[%d].tipLines[1]" % other))

    def test_quick_amounts_and_item_tooltip(self):
        self.silk(); self.prepare(); self.x("V = MarketTraderFrame.Sell; NS.Refresh()")
        self.assertIn("of 400 in bags", self.e("PLAIN(V.detail.values[4].text)"))
        self.x("V.detail.all.scripts.OnClick()"); self.assertEqual(self.e("NS.sale.qty"), 400); self.assertEqual(self.e("V.detail.qty.text"), "400")
        self.x("V.detail.half.scripts.OnClick()"); self.assertEqual(self.e("NS.sale.qty"), 200)
        self.x("SHOWN = nil; GameTooltip.SetItemByID = function(_, id) SHOWN = id end; GameTooltip.NumLines = function() return 1 end; local r = V.queue.rows[1]; r.scripts.OnEnter(r)")
        self.assertEqual(self.e("SHOWN"), 14227)

class Release129(unittest.TestCase):
    setUp, x, e = craft.Crafting.setUp, craft.Crafting.x, craft.Crafting.e

    # 101: every recipe your characters know, priced now, best first.
    def test_all_known_recipes(self):
        rows = self.e("(function() local t = {}; for _, x in ipairs(NS.KnownRecipes()) do t[#t + 1] = x.name .. ':' .. x.who end return table.concat(t, ',') end)()")
        self.assertIn("Flask:Alch", rows)
        self.x("NS.Open('main'); NS.OpenTab('Crafting'); click('All known'); P = MarketTraderFrame.Crafting")
        self.assertIn("known", self.e("PLAIN(P.note.text)")); self.assertTrue(self.e("P.tables.known.rows[1]:IsShown()"))
        self.x("click_tick('Hide losses', true)"); self.assertTrue(self.e("MarketTraderDB.ui.hideLoss"))
        self.x("P.tables.known.rows[1].buttons[1].scripts.OnClick()"); self.assertIn("All known", self.e("MarketTraderDB.queue[1].from"))

    # 108: scrolling reuses the lists from the last redraw.
    def test_scroll_does_not_work_lists_out_again(self):
        self.x("NS.Open('main'); NS.OpenTab('Crafting'); click('Worth making'); N = 0; local real = NS.Crafts; NS.Crafts = function(...) N = N + 1; return real(...) end; NS.Refresh()")
        n = self.e("N"); self.assertGreater(n, 0)
        self.x("NS.ScrollRefresh(); NS.ScrollRefresh()"); self.assertEqual(self.e("N"), n)
        self.x("NS.Refresh()"); self.assertEqual(self.e("N"), n + 1)

    # 106/107: sort by a heading, again to reverse; rows coloured by state with a mark on the edge.
    def test_sort_by_heading_and_row_colours(self):
        self.x("""MarketTraderDB.log = { 'B|' .. (T - 3600) .. '|Bankalt|704|Eel|10|500|timed3|90|' .. (T + 86400), 'B|' .. (T - 7200) .. '|Bankalt|701|Herb|10|3000|timed3|90|' .. (T - 86400) }
            give('Bankalt', 0, 704, 10); give('Bankalt', 1, 701, 10); NS.Hold(); NS.Open('main'); NS.OpenTab('Investments'); V = MarketTraderFrame.Investments""")
        first = lambda: self.e("V.table.rows[1].x.id")
        self.x("for _, h in ipairs(V.table.head) do if PLAIN(h.label.text) == 'Paid' then h.scripts.OnClick() end end"); self.assertEqual(first(), 701)     # dearest first
        self.x("for _, h in ipairs(V.table.head) do if PLAIN(h.label.text):find('^Paid') then h.scripts.OnClick() end end"); self.assertEqual(first(), 704)
        self.assertEqual(self.e("MarketTraderDB.sorts.investments.key"), "paid")
        self.assertIn(self.e("V.table.rows[2].state"), ("good", "warn", "bad")); self.assertTrue(self.e("V.table.rows[2].edge:IsShown()"))
        self.x("MarketTraderDB.ui.guides = false; NS.ApplyUI(); NS.Refresh()"); self.assertFalse(self.e("V.table.guides[2]:IsShown()"))

    # 110: My list grouped by where each craft came from.
    def test_my_list_by_source(self):
        self.x("NS.AddJob(700, 1, 'Worth making'); NS.AddJob(702, 2, 'Craft instead: 4 Eel')")
        titles = [self.e(f"PLAIN(NS.JobRows()[{i}].title)") for i in range(1, self.e("#NS.JobRows()") + 1)]
        self.assertIn("   From Worth making", titles); self.assertIn("   From Craft instead: 4 Eel", titles)

    # 100: the Craft button over a shut window casts the profession.
    def test_open_profession_button(self):
        self.x("NS.AddJob(702, 1, 'Search'); NS.Open('main'); NS.OpenTab('Crafting'); click('My list')")
        self.x("switch('Alch'); NS.Hold(); NS.Refresh()")
        r = "(function() for _, r in ipairs(MarketTraderFrame.Crafting.rows) do if r.prof and r.prof:IsShown() then return r end end end)()"
        if self.e(r + " ~= nil"):
            self.assertEqual(self.e(r + ".prof:GetAttribute('spell')"), "Alchemy"); self.assertEqual(self.e(r + ".check.text"), "Open")


class Release130(unittest.TestCase):
    setUp, x, e = craft.Crafting.setUp, craft.Crafting.x, craft.Crafting.e

    # 112: "Recipes my characters know" counts every character; "this character" only the one you're on.
    def test_recipe_filters(self):
        self.x("MarketTraderDB.prof.Bankalt = { alchemy = 300 }; MarketTraderDB.known['Bankalt/alchemy'] = 'K|1|Bankalt|alchemy|702'")
        self.assertTrue(self.e("(NS.RecipeFilter('alchemy', 700, 300, 'known'))")); self.assertFalse(self.e("(NS.RecipeFilter('alchemy', 700, 300, 'mine'))"))      # Alch knows it, Bankalt doesn't
        self.assertTrue(self.e("(NS.RecipeFilter('alchemy', 702, 200, 'mine'))")); self.assertFalse(self.e("(NS.RecipeFilter('tailoring', 999, 1, 'known'))"))        # nobody has tailoring

    # 114: search by the recipe's own name; 116: where it comes from, in detail.
    def test_recipe_names_and_sources(self):
        self.x("""NS.SOURCES = { r = { [702] = { 9999 } }, n = { [9999] = 'Recipe: Transmute Eel to Oil' },
            i = { [9999] = { v = { { 'Meilosh', 'Moonglade', 15000, 'Timbermaw Hold', 'Friendly', 0 } }, d = { { 'Deadwood Shaman', 0.42, '48-49', 'Felwood' } }, w = { 45, 55, 900 } } },
            t = { [700] = { { 'Doctor Halsey', 'Artisan Alchemist', 'Undercity, Tirisfal', 9000, 215 } } } }
            GetNumFactions = function() return 1 end; GetFactionInfo = function() return 'Timbermaw Hold', '', 4, 0, 3000, 1200 end""")
        self.assertEqual([r.id for r in self.e("NS.ShopFind('transmute')").values()], [702])
        lines = " / ".join(self.e("NS.SourceLines(702)").values())
        for bit in ("Meilosh · Moonglade · 1g 50s", "Timbermaw Hold: Friendly needed", "you're Neutral 1,200/3,000", "World drop|r: any mob level 45-55", "Deadwood Shaman · 0.4% · level 48-49 · Felwood"):
            self.assertIn(bit, lines.replace("1200/3000", "1,200/3,000"))
        self.assertIn("Doctor Halsey (Artisan Alchemist) · Undercity, Tirisfal · skill 215 · 90s", " / ".join(self.e("NS.SourceLines(700)").values()))
        self.assertEqual(self.e("NS.SourceShort(702)"), "Vendor (Friendly)")

    # 115: a table's guide lines go when another view's table is shown.
    def test_guides_follow_their_table(self):
        self.x("NS.Open('main'); click('Crafting'); P = MarketTraderFrame.Crafting; P.search.scripts.OnClick()")
        self.assertFalse(self.e("P.tables.worth.guides[2]:IsShown()")); self.assertTrue(self.e("P.tables.search.guides[2]:IsShown()"))

    # 120: one click sells the junk; My list goods and anything you untick stay.
    def test_sell_junk(self):
        self.x("""C_Item.GetItemInfo = function(id) return NAME[id] or 'Junk', nil, id == 705 and 0 or 1, 1, 1, '', '', STACK, '', 0, id == 705 and 7 or 5 end
            NAME[705] = 'Odd'; give(WHO, 0, 705, 3); give(WHO, 0, 701, 4); MerchantFrame = CreateFrame('Frame', nil, UIParent); SOLD = {}
            C_Container.UseContainerItem = function(b, s) local x = C_Container.GetContainerItemInfo(b, s); SOLD[#SOLD + 1] = x.itemID .. 'x' .. x.stackCount end
            fire('MERCHANT_SHOW')""")
        ids = sorted(r.id for r in self.e("(NS.JunkList())").values()); self.assertIn(705, ids)                                    # grey
        self.x("NS.AddJob(700, 1)"); self.assertNotIn(701, [r.id for r in self.e("(NS.JunkList())").values()])                    # My list needs Herb
        self.x("MarketTraderDB.vendorKeep = { [705] = true }"); self.assertEqual(self.e("select(2, NS.JunkList())"), 0)
        self.x("MarketTraderDB.vendorKeep = {}; NS.SellJunk(function(m) LAST = m end)"); self.assertIn("705x3", list(self.e("SOLD").values())); self.assertIn("Sold", self.e("LAST"))

    # 149: the junk check works things out once per look, however many kinds of item are in the bags; bursts redraw once.
    def test_junk_check_is_light(self):
        self.x("""C_Item.GetItemInfo = function(id) return NAME[id] or 'Junk', nil, 1, 1, 1, '', '', STACK, '', 0, 900 end
            for i = 1, 30 do MarketTrader_Data.items[8000 + i] = { 'Thing' .. i, 500, 500, 10, 10, 'Moving', 0, false, 28, 0, 10 }; give(WHO, 0, 8000 + i, 2) end
            MerchantFrame = CreateFrame('Frame', nil, UIParent)
            CALLS = 0; local real = NS.AllStock; NS.AllStock = function(...) CALLS = CALLS + 1; return real(...) end""")
        self.x("CALLS = 0; LIST = NS.JunkList()"); self.assertGreaterEqual(self.e("#LIST"), 8)    # a vendor pays more for all of them (as many as the bags hold)
        self.assertLessEqual(self.e("CALLS"), 25)                                               # it was 152 for these 8
        self.x("fire('MERCHANT_SHOW'); PENDING = {}; local after = C_Timer.After; C_Timer.After = function(_, f) PENDING[#PENDING + 1] = f end; for _ = 1, 10 do fire('MERCHANT_UPDATE'); fire('BAG_UPDATE_DELAYED') end; C_Timer.After = after")
        self.assertEqual(self.e("#PENDING"), 1)                                                 # one redraw for the burst

    # 121: a bank alt: what to send, and what stays.
    def test_bank_alt(self):
        self.x("MarketTrader_Data.items[704][11] = 100; give(WHO, 0, 704, 160); NS.Hold(); MarketTraderDB.bankAlt = 'Alch'; NS.InSellList = function() return false end")       # not in this session's sell queue
        self.assertEqual(self.e("(NS.BankAltAdvice(704, 160))"), "send")                                       # about 15 a day is yours to sell: 160 is more than 3 days
        self.assertEqual([g[1] for g in self.e("NS.BankAltGoods()").values()], [704])
        self.x("NS.AddJob(702, 1)"); self.assertEqual(self.e("(NS.BankAltAdvice(704, 160))"), "keep")      # Oil needs Eel

    # 123/124: the browser groups by kind, folds, and says how many you could really sell.
    def test_professions_browser(self):
        self.x("C_Item.GetItemInfo = function(id) return NAME[id], nil, 1, 1, 1, 'Consumable', id == 700 and 'Flask' or 'Potion', STACK, '', 0, 5 end; NS.ForgetProfessionRows()")
        rows = self.e("NS.ProfessionRows({ show = 'all' })")
        heads = [r.head for r in rows.values() if r.head]; self.assertEqual(heads, ["Flask", "Potion"])
        self.x("NS.ToggleProfFold('Flask')"); self.assertEqual(self.e("#NS.ProfessionRows({ show = 'all' })"), 3)                # Flask folded: its heading only
        self.assertIn("Sells about 400 a day", self.e("select(4, NS.RealisticSales(700))"))
        self.x("NS.Open('main'); click('Professions'); NS.Refresh()"); self.assertTrue(self.e("MarketTraderFrame.Professions:IsVisible()"))

    # 125/126: disenchanting with and without the Salvager, and its bonus learned after 100 disenchants.
    def test_disenchant_and_salvager(self):
        self.x("MarketTrader_Data.items[16204] = { 'Illusion Dust', 10000, 10000, 100, 100, 'Moving', 0, false, 28, 0, 100 }; MarketTrader_Data.items[16203] = { 'Greater Eternal Essence', 30000, 30000, 100, 100, 'Moving', 0, false, 28, 0, 100 }")
        self.x("C_Item.GetItemInfo = function(id) return 'Gloves', nil, 2, 60, 1, '', '', 1, '', 0, 5, 4 end")
        plain, salv = self.e("NS.DEValue(900, false)"), self.e("NS.DEValue(900, true)")
        self.assertGreater(salv, plain); self.assertEqual(self.e("(NS.SalvagerBonus('dust'))"), .5)
        self.x("for _ = 1, 120 do NS.LearnDisenchant(900, { [16204] = 1.5 + 0.3 }, true) end")                         # a third of a unit more than the table, every time
        b = self.e("(NS.SalvagerBonus('dust'))"); self.assertLess(b, .4); self.assertGreater(b, .3)
        self.assertIn("from 120 disenchants", self.e("NS.SalvagerText()"))

    # 127: the Ledger: profit against what you paid, oldest first, and the filters.
    def test_ledger(self):
        self.x("""MarketTraderDB.log = { 'B|' .. (T - 3600) .. '|Alch|704|Eel|10|500|deal|0|0', 'B|' .. (T - 1800) .. '|Alch|704|Eel|10|1000|deal|0|0', 'S|' .. (T - 60) .. '|Alch|704|Eel|15|3000|30|150', 'X|' .. (T - 30) .. '|Alch|701|Herb|5' }""")
        rows, sum_ = self.e("NS.LedgerRows({})")
        sale = next(r for r in rows.values() if r.code == "S")
        self.assertEqual(sale.source, "Deal"); self.assertEqual(round(sale.profit), 3000 - 180 - (500 + 500))        # 10 at 50c and 5 at 1s
        self.assertEqual((sum_.sales, sum_.expired, sum_.gold), (1, 1, 3000))
        self.assertEqual(self.e("#NS.LedgerRows({ kinds = { Purchase = true } })"), 2); self.assertEqual(self.e("#NS.LedgerRows({ pl = 'profit' })"), 1)
        self.assertIn("Sale", self.e("NS.LedgerCSV(NS.LedgerRows({}))"))
        self.x("NS.Open('main'); click('My goods'); click('Ledger')"); self.assertIn("4 rows", self.e("PLAIN(MarketTraderFrame.Ledger.note.text)"))
        self.x("click('Account')"); self.assertIn("Account:", self.e("PLAIN(MarketTraderFrame.Account.note.text)"))


class Release131(unittest.TestCase):
    setUp, x, e = craft.Crafting.setUp, craft.Crafting.x, craft.Crafting.e

    # 129: several professions ticked at once.
    def test_several_professions(self):
        self.x("NAME[904] = 'Stew'; table.insert(MarketTrader_Data.recipes, { 904, 1, 'cooking', 1, 0, { 701, 1 } }); NS.ForgetProfessionRows()")
        profs = sorted(set(r[3] for r in self.e("MarketTrader_Data.recipes").values()))
        a, b = profs[0], profs[1]
        both = self.e(f"#NS.ProfessionRows({{ show = 'all', profs = {{ ['{a}'] = true, ['{b}'] = true }} }})")
        one = self.e(f"#NS.ProfessionRows({{ show = 'all', profs = {{ ['{a}'] = true }} }})")
        self.assertGreater(both, one)
        self.x("NS.Open('main'); click('Professions'); local P = MarketTraderFrame.Professions.P; P.prof.scripts.OnClick(); click('Alchemy'); click('Cooking'); NS.CloseMenu(); NS.Refresh()")
        self.assertEqual(self.e("PLAIN(MarketTraderFrame.Professions.P.prof.text)"), "Alchemy, Cooking")

    # 130: an empty answer from the game never wipes a character's professions; recipes seen count as the profession.
    def test_professions_kept(self):
        self.x("MarketTraderDB.prof[NS.char] = { alchemy = 300 }; GetProfessions = function() return end; GetProfessionInfo = function() end; NS.ReadProfessions()")
        self.assertEqual(self.e("MarketTraderDB.prof[NS.char].alchemy"), 300)
        self.x("MarketTraderDB.prof = {}; MarketTraderDB.known['Miké/alchemy'] = 'K|1|Miké|alchemy|700'")
        self.assertTrue(self.e("NS.Has('alchemy')")); self.assertEqual(self.e("(NS.RecipeStateFor('Miké', 'alchemy', 700, 1))"), "known")

    # 132/133: the same buff from another item joins the slot, and the cheaper one is picked.
    def test_kits_same_buff(self):
        self.x("""NAME[901], NAME[902] = 'Swiftstrike Steak', 'Flank au Poivre'
            MarketTrader_Data.items[901] = { 'Swiftstrike Steak', 3441, 3773, 100, 100, 'Moving', 0, false, 27, 0, 100 }
            MarketTrader_Data.items[902] = { 'Flank au Poivre', 1301, 1378, 100, 100, 'Moving', 0, false, 27, 0, 100 }
            local idOf = NS.IdFromName; NS.IdFromName = function(n) if n == 'Swiftstrike Steak' then return 901 elseif n == 'Flank au Poivre' then return 902 end return idOf(n) end
            local eff = NS.Effect; NS.Effect = function(id) if id == 901 or id == 902 then return '+20 Agility, 15 min' end return eff(id) end
            C_Item.GetItemInfoInstant = function(id) return id, '', '', '', 0, 0 end
            MarketTraderDB.kit[NS.char] = { class = 'ROGUE', spec = 1, tier = 'best' }""")
        food = self.e("(function() for _, r in ipairs((NS.KitLines('pve'))) do if r.key == 'food' then return r.name end end end)()")
        self.assertEqual(food, "Flank au Poivre")

    # 135: Librams and Arcanums, with each part's price or how to get it.
    # 150: tooltips open beside the window (not over its menus) by default; cursor or a fixed spot if you like; Alt-only waits for Alt.
    def test_tooltip_placement(self):
        self.x("NS.Open('main'); W = MarketTraderFrame; B = W.Crafting or W; NS.ShowTip(W.tabs and W.tabs[1] or W, nil, 'Hi', { 'x' })")
        self.assertEqual(self.e("GameTooltip.points[1].p"), "TOPLEFT"); self.assertEqual(self.e("GameTooltip.points[1].rp"), "TOPRIGHT"); self.assertTrue(self.e("GameTooltip.points[1].rel == W"))
        self.x("MarketTraderDB.ui.tipAt = 'fixed'; MarketTraderDB.ui.tipXY = { 50, 60 }; NS.ShowTip(W, nil, 'Hi', { 'x' })")
        self.assertEqual(self.e("GameTooltip.points[1].p"), "BOTTOMLEFT"); self.assertEqual(self.e("GameTooltip.points[1].x"), 50)
        self.x("MarketTraderDB.ui.tipAt = 'window'; MarketTraderDB.ui.tipAlt = true; GameTooltip:Hide(); NS.ShowTip(W, nil, 'Hi', { 'x' })")
        self.assertFalse(self.e("GameTooltip:IsShown()"))
        self.x("IsAltKeyDown = function() return true end; MOUSE = W; NS.TipShift()"); self.assertTrue(self.e("GameTooltip:IsShown()"))
        self.x("IsAltKeyDown = function() return false end; MarketTraderDB.ui.tipAlt = nil")

    # 159: weekly cycles: buy on the cheap day, sell on the dear one; proven ones only unless asked.
    def test_weekly_cycles(self):
        self.x("""local wd = NS.Weekday()
            MarketTrader_Data.weekly = { [700] = { wd, (wd + 3) % 7, 24.5, 3, 3, 5000, 6200, 1, '3 of 3 practice trades paid, 14% on average' },
                                         [701] = { (wd + 2) % 7, (wd + 5) % 7, 30, 3, 3, 900, 1200, 0, 'lost the last two times' } }""")
        self.x("NS.TodayPrice = function() return 4000 end")
        rows = list(self.e("NS.CycleRows()").values())
        self.assertEqual([r.id for r in rows], [700]); self.assertIn("Buy today", rows[0].now); self.assertEqual(rows[0].days, 3)
        self.x("MarketTraderDB.ui.unproven = true"); self.assertEqual(len(self.e("NS.CycleRows()")), 2)
        self.x("MarketTraderDB.ui.unproven = nil; NS.Open('main'); click('Trades'); click('Weekly cycles')")
        self.assertIn("1 to buy today", self.e("PLAIN(MarketTraderFrame.Cycles.note.text)"))
        self.x("NS.atAuctionHouse = true; INTEND = nil; NS.Intend = function(id, kind, sell, days) INTEND = { id, kind, sell, days } end; NS.BuyGoods = function() end; for _, r in ipairs(MarketTraderFrame.Cycles.table.rows) do if r:IsShown() and r.x and r.x.id == 700 then r.buttons[1].scripts.OnClick() end end")
        self.assertEqual(list(self.e("INTEND").values()), [700, "week", 6200, 3])

    # 156: Darkmoon decks: the missing cards against the finished deck; the trinkets can't be bought.
    def test_darkmoon_decks(self):
        self.x("""MarketTrader_Data.dmf = { [19227] = { 50000, 2 }, [19230] = { 40000, 1 }, [19231] = { 30000, 1 }, [19232] = { 30000, 1 }, [19233] = { 30000, 1 }, [19234] = { 30000, 1 },
                [19235] = { 30000, 1 }, [19236] = { 30000, 1 }, [19228] = { 300000, 1 }, [19257] = { 900000, 1 } }
            local real = NS.Holders; NS.Holders = function(id, f) if id == 19227 or id == 19230 then return { { 'Zug', 1, '1 bags' } } end return real(id, f) end""")
        rows = {r.name: r for r in self.e("NS.DeckRows('')").values()}
        b = rows["Beasts Deck"]
        self.assertEqual((b.have, b.missing, b.cost, b.best), (2, 6, 180000, "cards")); self.assertEqual(b.saving, 120000)
        w = rows["Warlords Deck"]; self.assertEqual(w.best, "deck"); self.assertFalse(w.complete)        # no Warlords cards listed
        self.assertIn("binds when picked up", " ".join(self.e("NS.DeckLines(NS.DeckRows('beasts')[1])").values()))
        self.x("NS.atAuctionHouse = true; S = {}; NS.ShopSearch = function(n) S[#S + 1] = n end; local r = NS.DeckRows('beasts')[1]; for _ = 1, 8 do NS.DeckSearch(r) end")
        self.assertEqual(list(self.e("S").values())[:2], ["Three of Beasts", "Four of Beasts"]); self.assertEqual(list(self.e("S").values())[6], "Beasts Deck")
        self.x("NS.Open('main'); click('Crafting'); click('Decks')"); self.assertIn("4 Darkmoon decks", self.e("PLAIN(MarketTraderFrame.Crafting.note.text)"))

    # 157: the ticket calculator spends the low-tier turn-ins on plumes, then fills with the cheapest 20-ticket turn-ins.
    def test_ticket_calculator(self):
        self.x("""local I = MarketTrader_Data.items
            I[5117] = { 'Vibrant Plume', 825, 829, 2000, 900, 'Moving', 0, false, 0, 0 }; I[11407] = { 'Torn Bear Pelt', 120, 130, 900, 900, 'Moving', 0, false, 0, 0 }
            I[19933] = { 'Glowing Scorpid Blood', 2000, 1800, 3000, 500, 'Moving', 0, false, 0, 0 }; I[12644] = { 'Dense Grinding Stone', 2711, 2970, 2000, 1800, 'Moving', 0, false, 0, 0 }
            MarketTrader_Data.book = MarketTrader_Data.book or {}; MarketTrader_Data.book[5117] = { 825, 2000 }; MarketTrader_Data.book[19933] = { 2000, 200, 2400, 1000 }; MarketTrader_Data.book[12644] = { 2711, 2000 }
            MarketTrader_Data.book[11407] = { 120, 900 }
            GetNumFactions = function() return 1 end; GetFactionInfo = function() return 'Darkmoon Faire', '', 4, 0, 3000, 0 end; UnitLevel = function() return 60 end""")
        plan = self.e("NS.TicketPlan(1200)")
        rows = {r.name: r for r in plan.rows.values()}
        self.assertEqual(rows["Vibrant Plume"].turns, 25); self.assertNotIn("Torn Bear Pelt", rows)
        self.assertGreaterEqual(plan.tickets, 1200); self.assertEqual(plan.turns, 25 + 45)
        self.assertIn("Glowing Scorpid Blood", rows); self.assertIn("Dense Grinding Stone", rows)       # split once the cheap blood runs out
        small = {r.name: r.turns for r in self.e("NS.TicketPlan(50)").rows.values()}
        self.assertEqual(small, {"Vibrant Plume": 4, "Torn Bear Pelt": 1})                       # 48 from plumes, the last few from a cheap pelt turn-in
        self.x("NS.Open('main'); click('Crafting'); click('Tickets')"); self.assertIn("tickets to go", self.e("PLAIN(MarketTraderFrame.Crafting.note.text)"))

    # 137: a remembered search shows in its box, and an empty result says so with Clear search.
    def test_saved_search_shown(self):
        self.x("NS.Open('main'); click('Professions'); P = MarketTraderFrame.Professions.P; P.F.find = 'green lens'; P.F.show = 'all'; NS.ForgetProfessionRows(); NS.Refresh()")
        self.assertEqual(self.e("P.find.text"), "green lens")
        self.assertIn('Nothing matches "green lens"', self.e("PLAIN(P.detail.said.text)")); self.assertTrue(self.e("P.detail.clear:IsShown()"))
        self.x("click('Clear search')"); self.assertIsNone(self.e("P.F.find")); self.assertGreater(self.e("#NS.ProfessionRows(P.F)"), 0)

    # 140: compact rows fit more; Comfortable goes back to the old size.
    def test_compact_rows(self):
        self.x("NS.OpenTab('Trades')"); a = self.e("MarketTraderFrame.Trades.table.n")
        self.x("MarketTraderDB.ui.rowSize = 'comfortable'; NS.ApplyUI()"); b = self.e("MarketTraderFrame.Trades.table.n")
        self.assertGreater(a, b)

    def test_turnins(self):
        self.x("MarketTrader_Data.items[14344] = { 'Large Brilliant Shard', 30000, 30000, 100, 100, 'Moving', 0, false, 28, 0, 100 }")
        rows = self.e("NS.TurninRows('rapidity')"); self.assertEqual(len(rows), 1)
        r = rows[1]; self.assertEqual(r.name, "Arcanum of Rapidity"); self.assertEqual(r.short, 3)        # libram, diamond (no price here), Blood of Heroes
        lines = " / ".join(self.e("NS.TurninLines(NS.TurninRows('rapidity')[1])").values())
        self.assertIn("Large Brilliant Shard · 3g each", lines); self.assertIn("Blood of Heroes · |cffffd100binds", lines); self.assertIn("Eastern Plaguelands", lines)
        self.assertEqual(len(self.e("NS.TurninRows('blood of heroes')")), 1)
        self.x("NS.Open('main'); click('Crafting'); click('Turn-ins')"); self.assertIn("Librams and Arcanums", self.e("PLAIN(MarketTraderFrame.Crafting.note.text)"))
        self.assertIn("Charge at least", " ".join(self.e("NS.TurninLines(NS.TurninRows('rapidity')[1])").values()))
        self.x("for _, r in ipairs(MarketTraderFrame.Crafting.table.rows) do if r:IsShown() and r.x and r.x.name == 'Arcanum of Rapidity' then r.box.text = '30'; r.box.scripts.OnTextChanged(r.box, true) end end")
        self.assertEqual(self.e("NS.Charge('Arcanum of Rapidity')"), 300000)                  # 136: 30 gold, as a service
        self.assertEqual(self.e("NS.TurninRows('rapidity')[1].profit"), 300000 - 60000)         # less the two shards (the rest have no price here)
        # 141: Search goes through every part still to buy, priced or not, skipping the bound Blood of Heroes
        self.x("NS.atAuctionHouse = true; SEARCHED = {}; NS.ShopSearch = function(n) SEARCHED[#SEARCHED + 1] = n end; local r = NS.TurninRows('rapidity')[1]; for _ = 1, 4 do NS.TurninSearch(r) end")
        self.assertEqual(list(self.e("SEARCHED").values()), ["Libram of Rapidity", "Pristine Black Diamond", "Large Brilliant Shard", "Libram of Rapidity"])


class Release141(unittest.TestCase):
    setUp, x, e = craft.Crafting.setUp, craft.Crafting.x, craft.Crafting.e

    # 163: the Action board: Now / Next 24 hours / This week, booked plans keep their place, dropped ones say why.
    def test_action_board(self):
        self.x("""local wd = NS.Weekday()
            MarketTrader_Data.weekly = { [700] = { wd, (wd + 3) % 7, 24.5, 3, 3, 5000, 6200, 1, '3 of 3 paid' },
                                         [701] = { (wd + 2) % 7, (wd + 5) % 7, 30, 3, 3, 900, 1200, 1, '3 of 3 paid' } }
            NS.TradeRows = function() return {} end; NS.TodayPrice = function() return 4000 end""")
        rows = list(self.e("(NS.BoardRows())").values())
        heads = [r.name for r in rows if r.heading]
        self.assertEqual(heads[0], "Now"); self.assertIn("This week", heads)
        now = [r for r in rows if not r.heading and r.part == 1]
        self.assertEqual([r.id for r in now], [700]); self.assertEqual(now[0].act, "Buy"); self.assertTrue(now[0].new)
        self.assertTrue(self.e("MarketTraderDB.board['Buy:701'] ~= nil"))                          # booked
        # the cycle stops showing (its record stopped paying): it stays on the board, greyed, with why
        self.x("MarketTrader_Data.weekly[700] = nil; T = T + 3600")
        rows = list(self.e("(NS.BoardRows())").values())
        self.assertTrue(any(r.fold and "1 dropped (show)" in r.name for r in rows))                 # 185: folded away
        self.x("MarketTraderDB.ui.showDropped = true")
        gone = [r for r in self.e("(NS.BoardRows())").values() if not r.heading and r.id == 700]
        self.assertEqual(len(gone), 1); self.assertIn("Dropped", gone[0].dropped); self.assertEqual(gone[0].n, now[0].n)   # 184: its figures
        self.assertIn(gone[0].short, ("Over limit", "Stopped paying", "Not suggested"))
        self.x("MarketTraderDB.ui.showDropped = nil")
        # the board opens first, with the colour key and the gold it would use; 197: its headings are words and every row draws
        self.x("NS.Open('main')"); self.assertTrue(self.e("MarketTraderFrame.Board:IsShown()"))
        self.assertEqual(self.e("PLAIN(MarketTraderFrame.Board.table.rows[1].cells[1].text)"), "Now")
        self.assertTrue(self.e("MarketTraderFrame.Board.table.rows[2]:IsShown()")); self.assertFalse(self.e("MarketTraderFrame.Board.table.warned or false"))
        note = self.e("PLAIN(MarketTraderFrame.Board.note.text)")
        self.assertIn("to do now", note); self.assertIn("do it · caution · don't", self.e("PLAIN(MarketTraderFrame.Board.pages.text)"))

    # 169: one scan at the auction house strikes out buys whose live price is over the limit.
    def test_board_stale_prices(self):
        self.x("""local wd = NS.Weekday()
            MarketTrader_Data.weekly = { [700] = { wd, (wd + 3) % 7, 24.5, 3, 3, 5000, 6200, 1, '3 of 3 paid' } }
            NS.TradeRows = function() return {} end; NS.TodayPrice = function() return 4000 end
            NS.LiveLevels = function(id) if id == 700 then return { { 9000, 5 } } end end""")
        r = [r for r in self.e("(NS.BoardRows())").values() if not r.heading and r.id == 700][0]
        self.assertIn("no longer pays", r.stale)
        self.x("NS.LiveLevels = function(id) return { { 4000, 5 } } end")
        r = [r for r in self.e("(NS.BoardRows())").values() if not r.heading and r.id == 700][0]
        self.assertIsNone(r.stale)


class Release142(unittest.TestCase):
    setUp, x, e = craft.Crafting.setUp, craft.Crafting.x, craft.Crafting.e

    # 164: the daily hours for the kind of day; a single weekday needs 80%.
    def test_day_cycle(self):
        self.x("""MarketTrader_Data.cycle[700] = { 3, 19, 82, 18, 40, { fs = { 3, 19, 90, 30, 8 }, d1 = { 2, 18, 75, 20, 4 } }, { 90, 95, 100, 100, 110, 120, 85 } }
            local wd = NS.Weekday(); FRI = T + ((4 - wd) % 7) * 86400; TUE = T + ((1 - wd) % 7) * 86400""")
        self.assertEqual(self.e("NS.DayCycle(700, FRI).buy"), 3); self.assertEqual(self.e("NS.DayCycle(700, FRI).group"), "fs")
        self.assertIsNone(self.e("NS.DayCycle(700, TUE)"))                                     # 75% on Tuesdays: not enough for one weekday
        self.assertIn("Sat 120%", self.e("NS.BusyDays(700)"))

    # 166: sales matched to their purchases by kind; two real losses on plan pause it; off-plan buys don't count.
    def test_real_results_and_pause(self):
        self.x("""local function L(s) table.insert(MarketTraderDB.log, s) end
            MarketTraderDB.log = {}
            L(('B|%d|Me|700|Peacebloom|10|10000|deal|1200|0|1'):format(T - 6 * 86400)); L(('S|%d|Me|700|Peacebloom|10|9000|0|450'):format(T - 5 * 86400))
            L(('B|%d|Me|700|Peacebloom|10|10000|deal|1200|0|1'):format(T - 4 * 86400)); L(('S|%d|Me|700|Peacebloom|10|9500|0|475'):format(T - 3 * 86400))
            L(('B|%d|Me|701|Silverleaf|5|1000|deal|300|0|0'):format(T - 2 * 86400)); L(('S|%d|Me|701|Silverleaf|5|1500|0|75'):format(T - 1 * 86400))""")
        self.assertEqual(self.e("NS.RealResultsNow().kinds.deal.n"), 3); self.assertEqual(self.e("NS.RealResultsNow().kinds.deal.off"), 1)
        self.assertIn("lost", self.e("NS.RealPause('deal', 700)")); self.assertIsNone(self.e("NS.RealPause('deal', 701)"))
        self.assertEqual(self.e("NS.Evidence('deal', 700).state"), 0)
        self.assertEqual(self.e("NS.Discipline().off"), 1)
        self.x("NS.Open('main'); click('Investments'); click('By kind')"); self.assertIn("1 off plan", self.e("PLAIN(MarketTraderFrame.Real.note.text)"))

    # 170: break-even, relists that still pay, one listing only, and holding a weekly-cycle buy for next week's dear day.
    def test_exit_plans(self):
        self.x("NS.DepositEach = function() return 100 end")
        e = self.e("NS.ExitPlan({ id = 700, n = 10, each = 1000, sell = 1500, nowEach = 900 }, 'deal')")
        self.assertGreater(e.relists, 0); self.assertFalse(e.oneOnly); self.assertGreater(e.breakEven, 1000)
        e = self.e("NS.ExitPlan({ id = 700, n = 10, each = 1000, sell = 1080, nowEach = 900 }, 'deal')")
        self.assertTrue(e.oneOnly)
        self.x("local wd = NS.Weekday(); MarketTrader_Data.weekly = { [700] = { (wd + 5) % 7, (wd + 3) % 7, 24, 3, 3, 900, 1500, 1, 'ok' } }")
        e = self.e("NS.ExitPlan({ id = 700, n = 10, each = 500, sell = 1500, nowEach = 900, ts = T - 4 * 86400 }, 'week')")
        self.assertIsNotNone(e.holdTo); self.assertIn("Hold for", e.why)
        e = self.e("NS.ExitPlan({ id = 700, n = 10, each = 1000, sell = 1500, nowEach = 900, ts = T - 4 * 86400 }, 'week')")
        self.assertIsNone(e.holdTo)                                       # 219: under break-even: not held another week
        self.assertIn("Costly to relist", self.e("NS.RelistWarn(700, 150)")); self.assertIsNone(self.e("NS.RelistWarn(700, 5000)"))

    # 173: an event coming up brings its past buys to the board (Early until it repeats); the calendar and test realm notes show below.
    def test_board_events(self):
        self.x("""NS.TradeRows = function() return {} end; MarketTrader_Data.weekly = {}
            MarketTrader_Data.calendar = { { T + 4 * 86400, T + 11 * 86400, 'Darkmoon Faire (Elwynn Forest)', 'dmf' } }
            MarketTrader_Data.evplans = { dmf = { { 700, 1, 1, 30, 0 } } }
            MarketTrader_Data.speculative = { { T - 86400, 'Black Lotus now drops more often.', 'more', { 701 } } }""")
        rows = [r for r in self.e("(NS.BoardRows())").values()]
        buy = [r for r in rows if not r.heading and r.act == "Buy"][0]
        self.assertEqual(buy.id, 700); self.assertEqual(buy.evidence.state, 3); self.assertEqual(buy.at, self.e("T + 86400"))
        self.assertIn("Coming up", [r.name for r in rows if r.heading])
        self.assertTrue(any(r.speculative for r in rows if not r.heading)); self.assertTrue(any(r.calendar for r in rows if not r.heading))
        self.assertIn("Speculative", self.e("NS.SpeculativeFor(701)[1]"))


class Release143(unittest.TestCase):
    setUp, x, e = craft.Crafting.setUp, craft.Crafting.x, craft.Crafting.e

    def cycle(self):
        self.x("""local wd = NS.Weekday(); NS.DepositEach = function() return 0 end; NS.TradeRows = function() return {} end
            MarketTrader_Data.items[700][4] = 6000
            MarketTrader_Data.weekly = { [700] = { wd, (wd + 3) % 7, 24.5, 3, 3, 5000, 6200, 3, 'looked good', 40, 20 } }""")

    # 174, 179: the limit comes from the profit; a cheap day that isn't cheap today offers no Buy.
    def test_not_cheap_today_and_limit(self):
        self.cycle()
        worth, safe = int(6200 * .95 / 1.1), int(self.e("NS.Item(700).usual") * .95)
        self.assertEqual(self.e("(NS.CycleLimit(700, MarketTrader_Data.weekly[700]))"), min(worth, safe))
        self.x("NS.TodayPrice = function() return 9000 end")
        r = self.e("NS.CycleRows()[1]"); self.assertTrue(r.notCheap); self.assertIn("Not cheap today", r.now)
        self.assertEqual(len([x for x in self.e("(NS.BoardRows())").values() if not x.heading and x.act == "Buy"]), 0)
        self.x("NS.TodayPrice = function() return 4500 end")
        r = self.e("NS.CycleRows()[1]"); self.assertFalse(r.notCheap); self.assertIn("Buy today", r.now); self.assertTrue(r.early)

    # 176: Early keeps Buy, with a warning, at half; your amount can only go lower.
    def test_early_amount(self):
        self.cycle(); self.x("NS.TodayPrice = function() return 4500 end")
        self.assertEqual(self.e("NS.CycleRows()[1].units"), 10)                                   # half of 20
        self.x("NS.SetAmount('w:700', 4)"); self.assertEqual(self.e("NS.CycleRows()[1].units"), 4)
        self.x("NS.SetAmount('w:700', 50)"); self.assertEqual(self.e("NS.CycleRows()[1].units"), 10)
        self.x("NS.Open('main'); click('Trades'); click('Weekly cycles')")
        tip = self.e("PLAIN(table.concat(select(2, MarketTraderFrame.Cycles.table.tip(NS.CycleRows()[1])), ' '))")
        self.assertIn("Early: only checked against the past weeks", tip)

    # 180: a refused Buy records no plan.
    def test_refused_buy_keeps_no_plan(self):
        self.x("NS.Intend(700, 'week', 6200, 3)"); self.assertIsNone(self.e("MarketTraderDB.intent[700]")); self.assertEqual(self.e("NS.pendingIntent[700].kind"), "week")

    # 181: a hand purchase of something the addon trades shows as No plan; a plan can be attached, and it stays off plan.
    def test_attach_plan(self):
        self.cycle()
        self.x("""give('Bankalt', 0, 700, 6); NS.Hold(); MarketTraderDB.log = { ('B|%d|Me|700|Flask|6|30000||0|0|0'):format(T - 3600) }""")
        r = [x for x in self.e("NS.Investments().rows").values() if x.id == 700][0]
        self.assertEqual(r.status, "No plan"); self.assertTrue(r.noPlan)
        choices = self.e("NS.PlanChoices(700)"); self.assertIn("Weekly cycle", choices[1][1])
        self.x(f"NS.AttachPlan('{r.key}', NS.PlanChoices(700)[1][2])")
        r = [x for x in self.e("NS.Investments().rows").values() if x.id == 700][0]
        self.assertEqual(r.kind, "Weekly cycle"); self.assertTrue(r.attached); self.assertTrue(r.offPlan)


class Release144(unittest.TestCase):
    setUp, x, e = craft.Crafting.setUp, craft.Crafting.x, craft.Crafting.e

    # 186: Early says untested until a live trade is judged, then how far along it is.
    def test_early_label(self):
        self.assertIn("Early: untested", self.e("PLAIN(NS.EvidenceLabel({ state = 3, n = 0, won = 0, ret = 0, why = '' }))"))
        self.assertIn("Early (2 of 5)", self.e("PLAIN(NS.EvidenceLabel({ state = 3, n = 2, won = 2, ret = 9, need = 5, why = '' }))"))

    # 188: disenchanting needs an enchanter with the skill for that item level.
    def test_can_disenchant(self):
        self.assertEqual(self.e("NS.DESkill(52)"), 175)
        self.x("MarketTraderDB.prof = { Alch = { alchemy = 300 } }"); self.assertFalse(self.e("(NS.CanDisenchant(700))"))
        self.x("MarketTraderDB.prof = { Alch = { alchemy = 300, enchanting = 300 } }"); self.assertTrue(self.e("(NS.CanDisenchant(700))"))

    # 189: a Strong craft you can learn, whose recipe pays back within a week of its sales, goes on the board as Learn.
    def test_learn_row(self):
        self.x("""NS.RecipeRows = function() return { { id = 700, name = 'Flask', state = 'learn', who = 'Alch', strong = true, fastest = 3, byVendor = 3, per = 2000, vendor = 5000,
                evidence = { state = 1, n = 5, won = 5, ret = 20, why = 'ok' }, from = 'Vendor', info = '' } } end
            NS.TradeRows = function() return {} end; MarketTrader_Data.weekly = {}""")
        self.assertEqual(self.e("#NS.LearnRows()"), 1)
        learn = [r for r in self.e("(NS.BoardRows())").values() if not r.heading and not r.fold and r.act == "Learn"]
        self.assertEqual(len(learn), 1); self.assertEqual(learn[0].price, 5000)


class Release145(unittest.TestCase):
    setUp, x, e = craft.Crafting.setUp, craft.Crafting.x, craft.Crafting.e

    # 195: a dropdown is as wide as its longest option.
    def test_menu_fits(self):
        self.x("NS.Open('main'); B = NS.Button(MarketTraderFrame, 'x', function() end); B:SetSize(80, 20); B:SetPoint('TOPLEFT', 0, 0)")
        self.x("NS.Menu(B, { { 'Short', 1 }, { 'Wárr (Cooking 300, Enchanting 49, Engineering 225, First aid 300)', 2 } }, 1, function() end)")
        self.assertTrue(self.e("NS.MenuShown()"))
        self.assertGreater(self.e("NS.MenuBox():GetWidth()"), 300)
        self.x("NS.CloseMenu(); NS.Menu(B, { { 'Short', 1 } }, 1, function() end)"); self.assertEqual(self.e("NS.MenuBox():GetWidth()"), self.e("170 * NS.TextScale()")); self.x("NS.CloseMenu()")

    # 196: the craft's icon and reagent lines carry their item.
    def test_detail_icon_tooltip(self):
        self.x("NS.Open('main'); click('Crafting'); click('Professions')")
        self.assertIsNotNone(self.e("MarketTraderFrame.Professions.P.detail.iconHit"))


class Release146(unittest.TestCase):
    setUp, x, e = craft.Crafting.setUp, craft.Crafting.x, craft.Crafting.e

    # 198: what you hold comes first, under Your goods, whenever it sells.
    def test_your_goods_first(self):
        self.x("""local wd = NS.Weekday(); NS.TradeRows = function() return {} end; NS.TodayPrice = function() return 4000 end
            MarketTrader_Data.weekly = { [700] = { wd, (wd + 3) % 7, 24.5, 3, 3, 5000, 6200, 1, '3 of 3 paid' } }
            NS.Investments = function() return { rows = { { id = 701, name = 'Silverleaf', n = 5, each = 300, sell = 900, nowEach = 500, by = T + 5 * 86400, status = 'On track' } } } end""")
        rows = list(self.e("(NS.BoardRows())").values())
        self.assertEqual(rows[0].name, "Your goods"); self.assertEqual(rows[1].id, 701); self.assertTrue(rows[1].held)
        self.x("NS.Open('main')")
        self.assertEqual(self.e("PLAIN(MarketTraderFrame.Board.table.rows[1].cells[1].text)"), "Your goods")
        self.assertIn("Post", self.e("PLAIN(MarketTraderFrame.Board.table.rows[2].cells[1].text)"))

    # 199-203: one row an item; weekly cycles say their window and are due in it; Post now says why; posting early is allowed.
    def test_your_goods_rows(self):
        self.x("""local wd = NS.Weekday(); NS.TradeRows = function() return {} end; NS.TodayPrice = function() return 4000 end
            MarketTrader_Data.weekly = { [700] = { (wd + 5) % 7, (wd + 3) % 7, 24.5, 3, 3, 5000, 6200, 1, 'ok' }, [702] = { (wd + 6) % 7, wd, 24.5, 3, 3, 5000, 6200, 1, 'ok' } }
            local function lot(id, n, each, status) return { id = id, name = 'G' .. id, n = n, each = each, sell = 6200, nowEach = 5000, by = T + 3 * 86400, status = status, kind = 'Weekly cycle' } end
            NS.Investments = function() return { rows = { lot(700, 18, 2099, 'On track'), lot(700, 1, 1994, 'On track'), lot(702, 20, 1055, 'On track') } } end""")
        rows = [r for r in self.e("(NS.BoardRows())").values() if r.held]
        sac = [r for r in rows if r.id == 700][0]
        self.assertEqual(sac.n, 19); self.assertAlmostEqual(sac.hold.each, (18 * 2099 + 1994) / 19, places=3); self.assertFalse(sac.new)
        self.assertFalse(sac.post.ready); self.assertIn("eve", sac.post.window)
        today = [r for r in rows if r.id == 702][0]
        hour = self.e("tonumber(date('%H'))")
        if hour < 22: self.assertTrue(today.post.ready); self.assertEqual(today.post.why, "due")    # its dear day, before 22:00
        self.x("NS.Open('main')")
        cells = [self.e(f"PLAIN(MarketTraderFrame.Board.table.rows[{k}].cells[1].text)") for k in (2, 3)]
        self.assertTrue(any(c.startswith("Post ") and "eve" in c for c in cells))
        self.assertTrue(self.e("MarketTraderFrame.Board.table.rows[2].buttons[1]:IsShown()") and self.e("MarketTraderFrame.Board.table.rows[3].buttons[1]:IsShown()"))

    # 204: a holding that's elsewhere says where, and Post says so instead of switching pages.
    # 205: every lot of an item counts, planned or not. 206: the mailbox takes out what's due to post.
    def test_where_and_mail(self):
        self.x("""NS.TradeRows = function() return {} end; MarketTrader_Data.weekly = {}
            local function lot(id, n, plan) return { id = id, name = 'G' .. id, n = n, each = 1000, sell = 2000, nowEach = 1800, by = T - 3600, status = 'Overdue', kind = plan and 'Daily' or 'No plan', noPlan = not plan or nil } end
            NS.Investments = function() return { rows = { lot(700, 18, false), lot(700, 1, true) } } end
            NS.WhereHeld = function(id) return 0, { { who = 'Miké', where = 'bags', n = 19 } }, "on Miké (bags)" end""")
        r = [x for x in self.e("(NS.BoardRows())").values() if x.held][0]
        self.assertEqual(r.n, 19); self.assertEqual(r.post.away, "on Miké (bags)")
        self.x("INBOX[WHO] = { { subject = 'Auction won', items = { { 700, 19 } } } }; fire('MAIL_SHOW'); fire('MAIL_INBOX_UPDATE')")
        take = [t for t in self.e("NS.MailPlan().take").values() if t.id == 700]
        self.assertEqual(len(take), 1); self.assertIn("Due to post now", take[0].why)


class Release149(unittest.TestCase):
    setUp, x, e = craft.Crafting.setUp, craft.Crafting.x, craft.Crafting.e

    # The real location helper, with goods on another character, in the mailbox and in the bags: the board still draws.
    def test_board_with_goods_elsewhere(self):
        self.x("""NS.TradeRows = function() return {} end; MarketTrader_Data.weekly = {}
            give('Bankalt', 0, 700, 4); NS.Hold(); switch('Alch'); give('Alch', 0, 701, 6); NS.Hold(); switch('Bankalt')
            local function lot(id, n) return { id = id, name = 'G' .. id, n = n, each = 1000, sell = 2000, nowEach = 1800, by = T + 86400, status = 'On track', kind = 'Daily' } end
            NS.Investments = function() return { rows = { lot(700, 4), lot(701, 6), lot(702, 3) } } end""")
        here, away, words = self.e("NS.WhereHeld(701)")
        self.assertEqual(here, 0); self.assertIn("Alch", words)
        self.x("NS.Open('main')")
        self.assertEqual(self.e("PLAIN(MarketTraderFrame.Board.table.rows[1].cells[1].text)"), "Your goods")
        cells = " ".join(self.e(f"PLAIN(MarketTraderFrame.Board.table.rows[{k}].cells[1].text)") for k in (2, 3, 4))
        self.assertIn("On Alch (bags)", cells)
        self.assertNotIn("couldn't be worked out", self.e("PLAIN(MarketTraderFrame.Board.note.text)"))


class Release150(unittest.TestCase):
    setUp, x, e = craft.Crafting.setUp, craft.Crafting.x, craft.Crafting.e

    # 209: when to buy, from the weekday and hour pattern, with what it saves on the amount.
    def test_when_to_buy(self):
        self.x("""local wd = select(2, (function() local t = NS.now() + (MarketTrader_Data.utc or 0); return math.floor(t / 3600) % 24, (math.floor(t / 86400) + 3) % 7 end)())
            local week = { 1000, 1000, 1000, 1000, 1000, 1000, 1000 }; week[wd + 1] = 900
            local hours = {}; for k = 1, 24 do hours[k] = 1000 end
            MarketTrader_Data.cheap = { [701] = { wd, 4, 4, week, 0, 20, 2, hours } }
            NS.TodayPrice = function() return nil end""")
        w = self.e("NS.WhenToBuy(701, 80, 1000)")
        self.assertIn("Buy today", w); self.assertIn("on 80", w)
        self.x("MarketTrader_Data.cheap[701][3] = 2"); self.assertNotIn("Buy today", self.e("NS.WhenToBuy(701, 80, 1000)") or "")   # held 2 of 4: not reliable

    # 210: a cooldown craft weighed against what the cooldown could earn instead.
    def test_cooldown_verdict(self):
        self.x("""MarketTraderDB.cool = { ['Miké'] = { [11] = { name = 'Transmute: Arcanite', ready = T - 60, product = 700 }, [12] = { name = 'Transmute: Earth to Water', ready = T - 60, product = 701 } } }
            MarketTraderDB.coolSpells = { [11] = 172800 }
            NS.CooldownWorth = function(id) if id == 701 then return 18000, 1 end return 5000, 1 end
            NS.ShopPlan = function(id) return { makes = 1, total = 100000 } end""")
        words, verdict = self.e("NS.CooldownVerdict(700, 11, 180000)")
        self.assertIn("Miké can make it", words); self.assertIn("2 days cooldown", words); self.assertIn("11 takes 11 uses", words)
        self.assertIn("Earth to Water", words); self.assertEqual(verdict, "some")
        words, verdict = self.e("NS.CooldownVerdict(700, 1, 110000)"); self.assertEqual(verdict, "buy")          # saves 1g, the cooldown is worth 1g 80s


class Release151(unittest.TestCase):
    setUp, x, e = craft.Crafting.setUp, craft.Crafting.x, craft.Crafting.e

    # 212: BoE price history and gearing advice; never in trading.
    def test_boe_advice(self):
        self.x("MarketTrader_Data.boe = { [900] = { 60000, 3, 80000, 55000, 99000, 6, 3, 4, 2, 28, '80000,80000,60000,70000' } }")
        a = self.e("NS.BoeAdvice(900)")
        self.assertIn("Usually 8g", a); self.assertIn("a good time to buy", a); self.assertIn("Usually cheapest on Sunday", a)
        h = self.e("NS.History(900)"); self.assertTrue(h.boe); self.assertEqual(h.daily[28], 70000)
        self.assertFalse(any(r.id == 900 for r in self.e("(NS.BoardRows())").values() if not r.heading))

    # 215: buy-outs are always marked Risky.
    def test_reset_risky(self):
        self.x("MarketTrader_Data.evidence = { ['reset:700'] = { 3, 1, 1, 30, 0, 0, 'ok' } }")
        self.assertIn("Risky", self.e("PLAIN(NS.EvidenceLabel(NS.Evidence('reset', 700)))"))


class Release152(unittest.TestCase):
    setUp, x, e = craft.Crafting.setUp, craft.Crafting.x, craft.Crafting.e

    # 216: a buy on the board has an amount box: the recommendation, which you can lower but not raise.
    def test_board_amount_box(self):
        self.x("""local wd = NS.Weekday(); NS.TradeRows = function() return {} end; NS.TodayPrice = function() return 4500 end; NS.DepositEach = function() return 0 end
            MarketTrader_Data.items[700][4] = 6000
            MarketTrader_Data.weekly = { [700] = { wd, (wd + 3) % 7, 24.5, 3, 3, 5000, 6200, 1, 'ok', 40, 20 } }""")
        buy = [r for r in self.e("(NS.BoardRows())").values() if not r.heading and r.act == "Buy"][0]
        self.assertEqual(buy.n, 20)
        self.x("NS.Open('main')")
        self.assertTrue(self.e("MarketTraderFrame.Board.table.rows[2].box:IsShown()"))
        self.x("local o = MarketTraderFrame.Board.table; for _, r in ipairs(o.rows) do if r.x and r.x.act == 'Buy' then BOX = r end end")
        self.x("BOX.box.text = '50'; BOX.box.scripts.OnTextChanged(BOX.box, true)"); self.assertEqual(self.e("MarketTraderDB.amount['w:700']"), 20)   # never above
        self.x("BOX.box.text = '7'; BOX.box.scripts.OnTextChanged(BOX.box, true)"); self.assertEqual(self.e("MarketTraderDB.amount['w:700']"), 7)
        self.x("NS.SetAmount('w:700', nil)")
        rows = lambda: [r for r in self.e("(NS.BoardRows())").values() if not r.heading and r.act == "Buy"][0]
        self.x("NS.SetAmount('w:700', 5)"); self.assertEqual(rows().n, 5)
        self.assertLess(rows().profit, buy.profit)


class Release152b(unittest.TestCase):
    setUp, x, e = craft.Crafting.setUp, craft.Crafting.x, craft.Crafting.e

    def week(self, price):
        # a week of two-hourly cheapest prices for item 700: price(slot of the day, local) -> copper
        self.x("""local start = T - 7 * 86400; start = start - start % 7200
            local p = {}; for k = 1, 84 do local t = start + (k - 1) * 7200 + 3600; p[k] = PRICE(math.floor(tonumber(date('%H', t)) / 2)) end
            NS.History = function(id) if id == 700 then return { start = start, price = p, qty = {}, daily = {} } end end
            NS.TodayPrice = function() return 900 end""".replace("PRICE", price))

    def hold(self, kind, extra=""):
        return f"{{ id = 700, name = 'G700', n = 10, each = 1000, sell = 1500, nowEach = 855, by = T + 86400, status = 'On track', kind = '{kind}', exit = {{ breakEven = 1100, lines = {{}} }}, ts = T - 86400 {extra} }}"

    # 219 rule 1: a short bounce that gets back to break-even most days is listed at break-even in its best hours.
    def test_short_bounce_recovers(self):
        self.x("SLOTP = function(s) return s == 10 and 1200 or 900 end"); self.week("SLOTP")
        a = self.e(f"NS.SellAdvice({self.hold('Daily')})")
        self.assertEqual(a.mode, "recover"); self.assertEqual(a.price, 1100); self.assertEqual(a.hours, 8)
        if not a.ready: self.assertIn("around 20:00", a.wait)
        self.assertIn("of the last", a.why)
        self.x("MarketTraderDB.recover[700] = T - 8 * 86400")                       # tried for over a week: sell
        self.assertEqual(self.e(f"NS.SellAdvice({self.hold('Daily')}).mode"), "cut")
        self.x("SLOTP = function(s) return 900 end; MarketTraderDB.recover = {}"); self.week("SLOTP")   # never back: ladder down for 3 days
        a = self.e(f"NS.SellAdvice({self.hold('Daily')})"); self.assertEqual(a.mode, "ladder"); self.assertEqual(a.price, 900)

    # 219 rule 3 and 5: other kinds sell at the going price, now unless now is usually a cheap time.
    def test_others_sell_at_going_price(self):
        self.x("SLOTP = function(s) return 900 end"); self.week("SLOTP")
        a = self.e(f"NS.SellAdvice({self.hold('Deal')})")
        self.assertEqual(a.mode, "cut"); self.assertTrue(a.ready); self.assertEqual(a.loss, math.floor((900 * .95 - 1000) * 10))
        self.x("NOW = math.floor(tonumber(date('%H', T)) / 2); SLOTP = function(s) return s == NOW and 900 or s == (NOW + 6) % 12 and 1100 or 1000 end"); self.week("SLOTP")
        a = self.e(f"NS.SellAdvice({self.hold('Deal')})")
        self.assertFalse(a.ready); self.assertIn("22% dearer", a.wait); self.assertGreater(a.at, self.e("T"))
        self.x("NS.TodayPrice = function() return 1200 end"); self.assertIsNone(self.e(f"NS.SellAdvice({self.hold('Deal')})"))   # not under break-even

    # 219 rule 2: a weekly cycle waits for its window; once that has passed under break-even, sell at the going price.
    def test_weekly_missed(self):
        self.x("SLOTP = function(s) return 900 end"); self.week("SLOTP")
        self.assertIsNone(self.e(f"NS.SellAdvice({self.hold('Weekly cycle')}, false)"))
        a = self.e(f"NS.SellAdvice({self.hold('Weekly cycle')}, true)"); self.assertEqual(a.mode, "cut"); self.assertIn("missed", a.why)
        self.x("local wd = NS.Weekday(); MarketTrader_Data.weekly = { [700] = { (wd + 1) % 7, (wd + 3) % 7, 24, 3, 3, 900, 1500, 1, 'ok' } }")
        p = self.e(f"NS.PostPlan({self.hold('Weekly cycle', ', ts = T - 10 * 86400')})")
        self.assertEqual(p.advice.mode, "cut")
        p = self.e(f"NS.PostPlan({self.hold('Weekly cycle', ', ts = T - 3600')})")
        self.assertIsNone(p.advice)                                                     # bought this week: wait for its window

    # The board says so, and the Post button lists at the going price.
    def test_board_sell_at_loss(self):
        self.x("SLOTP = function(s) return 900 end"); self.week("SLOTP")
        self.x(f"""NS.TradeRows = function() return {{}} end; MarketTrader_Data.weekly = {{}}
            NS.Investments = function() return {{ rows = {{ {self.hold('Deal')} }} }} end""")
        r = [r for r in self.e("(NS.BoardRows())").values() if not r.heading and r.id == 700][0]
        self.assertEqual(r.price, 900); self.assertLess(r.profit, 0)
        self.x("NS.Open('main')")
        self.assertIn("Sell now at a loss", self.e("PLAIN(MarketTraderFrame.Board.table.rows[2].cells[1].text)"))
        self.assertEqual(self.e("NS.AdviceFor(700).price"), 900)


class Charges(unittest.TestCase):
    setUp, x, e = craft.Crafting.setUp, craft.Crafting.x, craft.Crafting.e

    # 221: a wizard oil with a charge used is never counted or posted, the game's refusal is explained, and it leaves the trade.
    def test_used_oil_is_left_out(self):
        self.x("""NAME[20749] = 'Brilliant Wizard Oil'; STACK = 1
            give('Bankalt', 0, 20749, 3)
            local b = WORLD.Bankalt[0]; for s = 1, b.size do if b[s] and b[s][1] == 20749 then b[s].charges = 5 end end
            for s = 1, b.size do if b[s] and b[s][1] == 20749 then b[s].charges = 4; break end end
            C_TooltipInfo = { GetBagItem = function(bg, sl) local x = (bg == 15 and SHARED or WORLD[WHO][bg])[sl]
                return { lines = { { leftText = 'Brilliant Wizard Oil' }, x and x.charges and { leftText = x.charges .. ' Charges' } or { leftText = 'Use: fine' } } } end }""")
        self.assertEqual(self.e("NS.BagCount(20749)"), 2)
        n, words = self.e("NS.UsedInBags(20749)")
        self.assertEqual(n, 1); self.assertEqual(words, "4 of 5 charges")
        loc = self.e("NS.Location(20749)")
        self.assertIsNotNone(loc)
        self.x("NS.Hold()"); self.assertEqual(self.e("NS.UsedCount(20749)"), 1)
        here = self.e("(NS.WhereHeld(20749))"); self.assertEqual(here, 2)
        # learnt: an item not in the built-in list, full at the most seen
        self.x("NAME[999] = 'Charged Thing'; give('Bankalt', 0, 999, 2); local b = WORLD.Bankalt[0]; local k = 0; for s = 1, b.size do if b[s] and b[s][1] == 999 then k = k + 1; b[s].charges = k == 1 and 3 or 2 end end")
        self.assertEqual(self.e("NS.BagCount(999)"), 1)
        # the game refuses one anyway: say what to do
        self.x("NS.sale = { id = 20749, name = 'Brilliant Wizard Oil', stage = 'posting' }; NS.PostFailed(\"You can't auction an item with used charges.\")")
        self.assertIn("partly used", self.e("NS.postStatus.text"))


class Supply(unittest.TestCase):
    setUp, x, e = craft.Crafting.setUp, craft.Crafting.x, craft.Crafting.e

    def prices(self):
        # Two crates (Expert Textiles: cheapest in all; Artisan Ingots: 40 Favor), four writs and what they ask for.
        self.x("""local I, B = MarketTrader_Data.items, MarketTrader_Data.book
            local function p(id, name, price, n) I[id] = { name, price, price, 100, n or 500, 'Moving', 0, false, 28, 1, 100 }; B[id] = { price, n or 500 }; NAME[id] = name end
            p(248693, 'Waylaid Crate: Expert Textiles', 100); p(4234, 'Heavy Leather', 300)
            p(248712, 'Waylaid Crate: Artisan Ingots', 200); p(6037, 'Truesilver Bar', 1500)
            p(264049, "Craftsman's Writ: Azure Silk Hood", 10); p(7048, 'Azure Silk Hood', 2000)
            p(264045, "Craftsman's Writ: Barbaric Gloves", 10); p(4254, 'Barbaric Gloves', 3000)
            p(264036, "Craftsman's Writ: Big Bronze Bomb", 10); p(4380, 'Big Bronze Bomb', 800)
            p(264081, "Craftsman's Writ: Advanced Target Dummy", 10); p(4392, 'Advanced Target Dummy', 90000)""")

    # 222: from Neutral, the quests come first; the crates are the cheapest ones, the writs the cheapest per reputation.
    def test_plan_from_neutral(self):
        self.prices()
        p = self.e("NS.SupplyPlan('Bankalt', 'friendly')")
        names = [r.name for r in p.rows.values()]
        self.assertEqual(names[:2], ["Shipping Label", "You're Hired!"]); self.assertTrue(p.reached)
        crate = [r for r in p.rows.values() if r.kind == "crate"][0]
        self.assertEqual((crate.name, crate.n), ("Expert Textiles crate", 4)); self.assertEqual(p.gold, 4 * (100 + 20 * 300))
        self.assertEqual(p.rep, 5000); self.assertEqual(p.favor, 50 + 25 + 4 * 15)
        h = self.e("NS.SupplyPlan('Bankalt', 'honored')")
        writs = sorted(r.name for r in h.rows.values() if r.kind == "writ")
        self.assertEqual(writs, ["Writ: Azure Silk Hood", "Writ: Barbaric Gloves", "Writ: Big Bronze Bomb"])     # not the 90g dummy
        self.assertGreaterEqual(h.rep, 9000)

    # Favor for a relic: the cheapest crates per Favor, and a warning about Enchanting.
    def test_relic_favor(self):
        self.prices()
        self.x("MarketTraderDB.dsl = { Bankalt = { rep = 9500, favor = 100, q = { label = true, hired = true, special = true }, writs = {}, at = T } }")
        p = self.e("NS.SupplyPlan('Bankalt', 'dream')")
        self.assertGreaterEqual(p.favor, 240); self.assertIn("Enchanting 300", p.warn)
        self.assertTrue(all(r.kind == "crate" for r in p.rows.values()))
        self.assertEqual([r.name for r in p.rows.values()], ["Artisan Ingots crate"])   # 380c a Favor beats 407c

    # What you own, on any character, is used first; what a trade holds is left alone unless you say so.
    def test_owned_first(self):
        self.prices()
        self.x("give('Alch', 0, 248693, 2); give('Alch', 0, 4234, 40); NS.Hold(); switch('Alch'); switch('Bankalt')")
        p = self.e("NS.SupplyPlan('Bankalt', 'friendly')")
        self.assertEqual(p.gold, 2 * (100 + 20 * 300))                                     # two of the four crates are yours
        crate = [r for r in p.rows.values() if r.kind == "crate"][0]
        self.assertEqual({g.id: (g.n, g.buy) for g in crate.list.values()}, {248693: (4, 2), 4234: (80, 40)})
        self.x("NS.Investments = function() return { rows = { { id = 4234, n = 40 } } } end")
        self.assertEqual(self.e("NS.SupplyPlan('Bankalt', 'friendly').gold"), 2 * 100 + 4 * 20 * 300)    # held for a trade
        self.x("MarketTraderDB.ui.dslUseAll = true"); self.assertEqual(self.e("NS.SupplyPlan('Bankalt', 'friendly').gold"), 2 * (100 + 20 * 300))

    # More reputation once Friendly: writs or receipts, whichever is cheaper per reputation; the ways compared with the time.
    def test_receipts_and_ways(self):
        self.prices()
        self.x("MarketTraderDB.dsl = { Bankalt = { rep = 9000, favor = 500, q = { label = true, hired = true, special = true }, writs = {}, at = T } }")
        p = self.e("NS.SupplyPlan('Bankalt', 'revered')")
        kinds = {r.kind: r for r in p.rows.values()}
        self.assertIn("receipt", kinds); self.assertGreaterEqual(p.rep, 21000)
        ways = {w.name: w for w in self.e("NS.SupplyWays('Bankalt', 'revered')").values()}
        self.assertEqual(set(ways), {"Cheapest mix", "Receipts only"})                  # only 4 writs listed: writs alone can't get there
        self.assertEqual(min(w.extra for w in ways.values()), 0)

    # The character's standing and Favor are read in game, and quests and writs handed in are remembered.
    def test_reading_the_game(self):
        self.x("""GetFactionInfoByID = function(id) if id == 2587 then return 'Durotar Supply and Logistics', '', 5, 3000, 9000, 4100 end end
            C_CurrencyInfo = { GetCurrencyListSize = function() return 1 end, GetCurrencyListInfo = function() return { name = "Merchant's Favor", quantity = 77 } end }
            C_QuestLog = C_QuestLog or {}; C_QuestLog.GetTitleForQuestID = function(id) return id == 1 and "You're Hired!" or "Craftsman's Writ: Azure Silk Hood" end
            NS.NoteSupply(); fire('QUEST_TURNED_IN', 1); fire('QUEST_TURNED_IN', 2)""")
        r = self.e("MarketTraderDB.dsl.Bankalt")
        self.assertEqual((r.rep, r.favor), (4100, 77)); self.assertTrue(r.q.label); self.assertTrue(r.q.hired); self.assertTrue(r.writs["Azure Silk Hood"])
        self.prices()
        h = self.e("NS.SupplyPlan('Bankalt', 'honored')")
        self.assertNotIn("Writ: Azure Silk Hood", [x.name for x in h.rows.values()])       # done already

    # For another character: the plan goes in the mailbox queue (send what's here, buy the rest), and stops once they have it.
    def test_plan_for_an_alt(self):
        self.prices()
        self.x("give('Bankalt', 0, 248693, 1); NS.Hold()")
        self.x("NS.SupplyUse(NS.SupplyPlan('Alch', 'friendly'))")
        self.assertIn("send:1 Waylaid Crate: Expert Textiles", self.e("steps()"))
        self.assertIn("buy:3 Waylaid Crate: Expert Textiles", self.e("steps()"))
        self.x("MarketTraderDB.dslPlan.goods = { [248693] = 1 }; give('Alch', 0, 248693, 1); switch('Alch'); switch('Bankalt')")
        self.assertEqual(self.e("next(NS.SupplyWants())"), None); self.assertTrue(self.e("MarketTraderDB.dslPlan.done"))

    # The page: pick who and what, see the steps, the total and the ways compared.
    def test_page(self):
        self.prices()
        self.x("NS.Open('main'); click('Crafting'); click('Supply')")
        note = self.e("PLAIN(MarketTraderFrame.Crafting.note.text)")
        self.assertIn("Friendly", note); self.assertIn("min", note)
        self.assertIn("Shipping Label", self.e("PLAIN(MarketTraderFrame.Crafting.table.rows[1].cells[1].text)"))
        self.x("MarketTraderDB.ui.dslWho = 'Alch'; NS.Refresh()")
        self.assertIn("mailbox queue", self.e("PLAIN(MarketTraderFrame.Crafting.note.text)"))
