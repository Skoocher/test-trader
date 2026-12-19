"""What nodes and skins are worth on hover, with Legacy talents, Cultivation and your own gathers."""
import json, os, sys, unittest
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
from tests import test_addon as base
from tracker import addon, gather

NAMES = {13463: "Dreamfoil", 2: "Stranglevine", 3: "Thorium Ore", 4: "Dense Stone", 5: "Arcane Crystal", 6: "Pitchblende", 7: "Bloodvine", 8: "Rugged Leather", 9: "Devilsaur Leather", 10: "Pristine Scale", 11: "Thick Leather", 12: "Black Lotus", 13: "Light Leather"}
PRICE = {13463: 8000, 2: 4000, 3: 1000, 4: 500, 5: 60000, 6: 2000, 7: 30000, 8: 1200, 9: 7000, 10: 9000, 11: 600, 12: 600000, 13: 50}
WORLD = r"""
PROFS, RANK, RACE, ZONE, COOL, LEVEL, CLOCK = { [1] = { 182, 300 }, [2] = { 186, 300 }, [4] = { 393, 300 } }, 0, "Orc", "Winterspring", { startTime = 0, duration = 0 }, 60, 5000
function GetProfessions() return 1, 2, nil, 4 end
function GetProfessionInfo(i) local p = PROFS[i] or { 0, 0 }; return "x", 1, p[2], 300, 0, 0, p[1] end
function UnitRace() return RACE, RACE end
function UnitLevel(u) return u == "mouseover" and MOB[2] or LEVEL end
function UnitName(u) return u == "mouseover" and MOB[1] or "Tester" end
function UnitIsPlayer() return false end
function GetRealZoneText() return ZONE end
function GetTime() return CLOCK end
C_Item.GetItemInfo = function(id) return "Thing", nil, 1, 1, 1, "", "", 20, "", 0, 1 end
C_Spell = { GetSpellCooldown = function(id) assert(id == 20552); return COOL end, GetSpellName = function(id) return ({ [1] = "Herb Gathering", [2] = "Mining", [3] = "Skinning", [4] = "Fireball", [50] = "Bountiful Harvest", [51] = "Master Chef" })[id] end }
C_Traits = { GetConfigIDByTreeID = function(t) return t == 1187 and NOTREE == nil and 77 or nil end, GetTreeNodes = function() return { 900, 901 } end,
  GetNodeInfo = function(c, n) return { entryIDs = { n * 10 }, activeRank = n == 901 and RANK or 2, maxRanks = 5 } end, GetEntryInfo = function(c, e) return { definitionID = e + 1 } end,
  GetDefinitionInfo = function(d) return { spellID = d == 9011 and 50 or 51 } end }
function tip() local t = { rows = {} }; function t:AddLine(a) t.rows[#t.rows + 1] = a end; function t:AddDoubleLine(a, b) t.rows[#t.rows + 1] = a .. " | " .. b end; function t:GetOwner() return OWNER end; return t end
function hover(name, kind) local t = tip(); TIPS.ALL(t, { type = kind or 4, lines = { { leftText = name } } }); return table.concat(t.rows, "\n") end
function mob(name, level) MOB = { name, level }; return hover(name, 2) end
LOOT = {}
function GetNumLootItems() return #LOOT end
function GetLootSlotLink(i) return LOOT[i] and "|Hitem:" .. LOOT[i][1] .. "::|h[x]|h" end
function GetLootSlotInfo(i) return 1, "x", LOOT[i] and LOOT[i][2] end
function GetLootSourceInfo() return GUID end
function pick(name, spell, guid, ...) GUID, LOOT = guid, {}; fire("UNIT_SPELLCAST_SENT", "player", name, "g", spell); fire("LOOT_READY"); for _, x in ipairs({ ... }) do LOOT[#LOOT + 1] = x end; fire("LOOT_READY"); fire("LOOT_OPENED") end
"""


@unittest.skipUnless(base.lua51, "lupa is not installed")
class Gather(unittest.TestCase):
    def setUp(self):
        old = base.SUMMARY
        base.SUMMARY = {**old, "gather": gather.load(NAMES), "items": [dict(id=i, name=n, min=PRICE[i], typical=PRICE[i], sold24=900, rate=900, qty=100, signal="Moving") for i, n in NAMES.items()]}
        try: base.Addon.setUp(self)
        finally: base.SUMMARY = old
        self.lua.execute(WORLD)
    def x(self, c): return self.lua.execute(c)
    def e(self, c): return self.lua.eval(c)

    def test_herb(self):
        t = self.e("hover('Dreamfoil')").split("\n")
        # 3.98 x 80s + 10.5% of 40s + 2.5% of 60g, less 5% (herbs per node doubled on 17 December)
        each = (3.98 * 8000 + .105 * 4000 + .025 * 600000) * .95
        self.assertEqual(t[:2], ["Market Trader", f"Worth about | {self.e('ns and 1 or NS').Money(each) if False else self.e(f'NS.Money({int(each + .5)} - {int(each + .5)} % 100)')} a pick"])
        self.assertIn("  4 Dreamfoil | 3g 2s", t); self.assertIn("  11% Stranglevine | 3s 99c", t); self.assertIn("  2.5% Black Lotus | 1g 42s", t)
        self.assertIn("Bountiful Harvest 5/5 | would add 3s 99c", t); self.assertNotIn("Cultiv", "".join(t)); self.assertEqual(t[-1], "Average from player records")

    # The newest price: a live check beats your scan, which beats the hourly file. The age shows, and so does a waiting update.
    def test_newest_price_and_its_age(self):
        t = self.e("hover('Dreamfoil')").split("\n")
        self.assertIn("  Dreamfoil now / usual | 80s / 80s", t); self.assertTrue(any(l.startswith("Price from ") and l.endswith("(hourly prices)") for l in t))
        self.x("NS.Live(13463, { { 5000, 20 } })"); t = self.e("hover('Dreamfoil')").split("\n")
        self.assertIn("  Dreamfoil now / usual | 50s / 80s", t); self.assertIn("Price from 1 min ago (live check)", t); self.assertIn("  4 Dreamfoil | 1g 89s", t)    # worth uses the lower
        self.x("NS.NewPrices = function() return true end"); self.assertIn("Newer prices are ready: /reload", self.e("hover('Dreamfoil')"))

    def test_legacy_talent(self):
        self.x("RANK = 3; fire('TRAIT_CONFIG_UPDATED', 77)"); t = self.e("hover('Dreamfoil')"); self.assertIn("  17% Stranglevine | 6s 38c", t); self.assertIn("Bountiful Harvest 3/5 | +2s 39c, included", t); self.assertIn("Bountiful Harvest 5/5 | would add 1s 60c", t)
        self.x("RANK = 5; fire('TRAIT_CONFIG_UPDATED', 77)"); t = self.e("hover('Dreamfoil')"); self.assertIn("  21% Stranglevine | 7s 98c", t); self.assertIn("5/5 | +3s 99c, included", t); self.assertNotIn("would add", t)
        self.x("NOTREE = true; fire('TRAIT_CONFIG_UPDATED', 77)"); self.assertIn("would add 3s 99c", self.e("hover('Dreamfoil')"))                              # can't be read: assume none

    def test_cultivation(self):
        self.x("RACE = 'Tauren'"); t = self.e("hover('Dreamfoil')"); self.assertIn("Cultivate it first | +4g 48s for the copy", t); self.assertIn("Both | 8g 97s", t)
        self.x("COOL = { startTime = 4900, duration = 900 }"); t = self.e("hover('Dreamfoil')"); self.assertIn("Cultivation | ready in 14 min", t); self.assertNotIn("Both", t)
        self.x("COOL = { startTime = 4999, duration = 1.5 }"); self.assertIn("Cultivate it first", self.e("hover('Dreamfoil')"))                                  # only the pause after a spell
        self.x("COOL = nil"); self.assertIn("Cultivate it first", self.e("hover('Dreamfoil')")); self.x("fire('UNIT_SPELLCAST_SUCCEEDED', 'player', 'g', 20552); CLOCK = CLOCK + 300"); self.assertIn("ready in 10 min", self.e("hover('Dreamfoil')"))
        self.x("COOL = { startTime = 0, duration = 0 }; LEVEL = 50"); self.assertIn("Cultivation | needs level 54", self.e("hover('Dreamfoil')"))
        # No Herbalism: the copy can still be picked, the herb itself can't.
        self.x("LEVEL = 60; PROFS[1] = nil"); t = self.e("hover('Dreamfoil')"); self.assertIn("Cultivate it first", t); self.assertNotIn("Both", t); self.assertIn("Needs Herbalism 270 | you don't have it", t); self.assertNotIn("Cultiv", self.e("hover('Rich Thorium Vein')"))

    def test_vein_counts_swings(self):
        t = self.e("hover('Rich Thorium Vein')"); each = (.9 * 1000 + .78 * 500 + .054 * 60000 + .044 * 2000) * .95; self.assertIn("(43s 87c x 3 swings)", t); self.assertAlmostEqual(each, 4387.1, 1)
        self.assertIn("  13% Pitchblende | 2s 51c", t); self.assertIn("Worth about | 1g 31s", t); self.x("PROFS[2] = { 186, 250 }"); self.assertIn("Needs Mining 275 | you have 250", self.e("hover('Rich Thorium Vein')"))

    def test_zul_gurub(self):
        self.x("ZONE = \"Zul'Gurub\""); t = self.e("hover('Dreamfoil')"); self.assertIn("20% Bloodvine", t); self.assertNotIn("Stranglevine", t); self.assertNotIn("Bountiful", t)

    def test_beasts(self):
        t = self.e("mob('Tyrant Devilsaur', 55)"); self.assertIn("2.1 Devilsaur Leather", t); self.assertIn("a skin", t); self.assertIn("4.3% Pristine Scale", t)
        self.assertIn("Rugged Leather", self.e("mob('Nightshade', 57)")); self.assertEqual(self.e("mob('Defias Bandit', 12)"), ""); self.assertEqual(self.e("mob('Some Spider', 55)"), "")
        self.x("PROFS[4] = { 393, 200 }"); self.assertIn("Needs Skinning 275 | you have 200", self.e("mob('Tyrant Devilsaur', 55)")); self.x("PROFS[4] = nil"); self.assertEqual(self.e("mob('Tyrant Devilsaur', 55)"), "")       # not a skinner: keep quiet

    def test_minimap_and_everything_else(self):
        self.assertEqual(self.e("hover('Dreamfoil\\nRich Thorium Vein\\nMailbox', 21)"), "Market Trader\nDreamfoil | 4g 48s a pick\nRich Thorium Vein | 1g 31s (43s 87c x 3 swings)")
        self.assertEqual(self.e("hover('Dreamfoil', 0)"), ""); self.assertEqual(self.e("hover('Mailbox')"), ""); self.x("MarketTraderDB.ui.herbs = false"); self.assertEqual(self.e("hover('Dreamfoil')"), ""); self.assertIn("Worth", self.e("hover('Rich Thorium Vein')")); self.assertIn("Worth", self.e("mob('Tyrant Devilsaur', 55)"))
        self.assertEqual(self.e("hover('Dreamfoil\\nRich Thorium Vein', 21)").split("\n")[1][:11], "Worth about")                                   # only the vein is left on the minimap
        self.x("MarketTraderDB.ui.veins = false"); self.assertEqual(self.e("hover('Rich Thorium Vein')"), ""); self.x("MarketTraderDB.ui.beasts = false"); self.assertEqual(self.e("mob('Tyrant Devilsaur', 55)"), "")
        self.x("MarketTraderDB.ui = { gather = false }; NS.SetupUI()"); self.assertEqual([self.e(f"MarketTraderDB.ui.{k}") for k in ("herbs", "veins", "beasts", "gather")], [False, False, False, None])          # from 1.12.0
        self.x("MarketTraderDB.ui.herbs = true; MarketTrader_Data.gather = nil"); self.assertEqual(self.e("hover('Dreamfoil')"), "")

    # Classic Era writes the minimap dots' tooltip itself, with no tooltip data for addons.
    def test_minimap_dots_written_by_the_game(self):
        self.x("Minimap = CreateFrame('Frame', 'Minimap', UIParent); OVER = true; function Minimap:IsMouseOver() return OVER end; GameTooltip:Hide()")
        self.x("GameTooltip:SetText('|TInterface\\Minimap\\Tracking\\Herb:0|tDreamfoil')"); t = self.e("GameTooltip:Text()")
        self.assertEqual(t.split("\n")[1:], ["Market Trader", "Worth about | 4g 48s a pick"][:1] + t.split("\n")[2:]); self.assertIn("a pick", t); self.assertEqual(t.count("Market Trader"), 1)
        self.x("GameTooltip:Tick(); GameTooltip:Tick(); GameTooltip:Show()"); self.assertEqual(self.e("GameTooltip:Text()").count("Market Trader"), 1)          # never twice
        self.x("GameTooltip:SetText('Dreamfoil\\nRich Thorium Vein')"); self.assertEqual(self.e("GameTooltip:Text()"), "Dreamfoil\nRich Thorium Vein\nMarket Trader\nDreamfoil | 4g 48s a pick\nRich Thorium Vein | 1g 31s (43s 87c x 3 swings)")
        # The game changed the words without going through SetText: the next tick puts ours back.
        self.x("GameTooltip:ClearLines(); GameTooltip:AddLine('Dreamfoil'); GameTooltip:Tick()"); self.assertEqual(self.e("GameTooltip:Text()").count("Market Trader"), 1)
        self.x("OVER = false; GameTooltip:SetText('Dreamfoil')"); self.assertEqual(self.e("GameTooltip:Text()"), "Dreamfoil")                       # not the minimap
        self.x("OVER = true; MarketTraderDB.ui.herbs = false; GameTooltip:SetText('Dreamfoil')"); self.assertEqual(self.e("GameTooltip:Text()"), "Dreamfoil")
        self.x("GameTooltip:SetText('You have mail')"); self.assertEqual(self.e("GameTooltip:Text()"), "You have mail")

    def test_learns_from_your_own(self):
        self.x("for _ = 1, 30 do pick('Dreamfoil', 1, 'GameObject-0-1', { 13463, 3 }, { 2, 1 }) end"); r = self.e("MarketTraderDB.gather.Dreamfoil"); self.assertEqual((r.n, r["items"][13463], r["items"][2]), (30, 90, 30))
        t = self.e("hover('Dreamfoil')"); self.assertIn("  3.5 Dreamfoil", t); self.assertIn("  55% Stranglevine", t); self.assertIn("From 30 of your own and player records", t)                    # halfway between 3.98 and 3
        # With the talent, what you found is stored as if you didn't have it, so it isn't counted twice.
        self.x("RANK = 5; fire('TRAIT_CONFIG_UPDATED', 1); pick('Sungrass', 1, 'GameObject-0-2', { 2, 1 })"); self.assertEqual(self.e("MarketTraderDB.gather.Sungrass.items[2]"), .5)

    def test_old_herb_counts_go_once(self):
        self.x("MarketTraderDB.gatherFrom = nil; MarketTraderDB.gather = { Dreamfoil = { n = 9, veins = 0, items = {} }, ['Dreamfoil@zg'] = { n = 1, veins = 0, items = {} }, ['Rich Thorium Vein'] = { n = 9, veins = 3, items = {} }, Nightshade = { n = 2, veins = 0, items = {} } }; NS.GatherSince()")
        self.assertEqual(sorted(self.e("MarketTraderDB.gather").keys()), ["Nightshade", "Rich Thorium Vein"]); self.x("MarketTraderDB.gather.Dreamfoil = { n = 1, veins = 0, items = {} }; NS.GatherSince()"); self.assertIsNotNone(self.e("MarketTraderDB.gather.Dreamfoil"))

    def test_swings_and_mixups(self):
        self.x("for v = 1, 10 do for _ = 1, 5 do pick('Rich Thorium Vein', 2, 'GameObject-0-' .. v, { 3, 1 }) end end"); r = self.e("MarketTraderDB.gather['Rich Thorium Vein']"); self.assertEqual((r.n, r.veins), (50, 10)); self.assertIn("x 4 swings", self.e("hover('Rich Thorium Vein')"))
        self.x("pick('Old Chest', 4, 'GameObject-0-9', { 3, 1 }); pick('Nightshade', 4, 'Creature-0-9', { 8, 1 }); pick('Nightshade', 3, 'Creature-0-9', { 8, 2 }); fire('LOOT_READY')")
        self.assertIsNone(self.e("MarketTraderDB.gather['Old Chest']")); self.assertEqual(self.e("MarketTraderDB.gather.Nightshade.n"), 1); self.assertEqual(self.e("MarketTraderDB.gather.Nightshade.items[8]"), 2)
        self.x("fire('UNIT_SPELLCAST_SENT', 'player', 'Dreamfoil', 'g', 1); fire('UNIT_SPELLCAST_INTERRUPTED', 'player', 'g', 1); fire('LOOT_READY')"); self.assertIsNone(self.e("MarketTraderDB.gather.Dreamfoil"))
        self.x("pick('New Forever Herb', 1, 'GameObject-0-11', { 13463, 2 })"); self.assertEqual(self.e("MarketTraderDB.gather['New Forever Herb'].n"), 1)

    def test_table(self):
        raw = json.load(open(gather.FILE, encoding="utf-8")); self.assertEqual(len(raw["scarce"]), 9); self.assertGreater(len(raw["nodes"]), 50)
        for n, v in raw["nodes"].items(): self.assertTrue(v["items"] and 1 <= v["swings"] <= 5 and 1 <= v["skill"] <= 305, n); self.assertTrue(all(0 < q <= 4.5 for q in v["items"].values()), n)
        lua = addon.data_lua({**base.SUMMARY, "gather": gather.load({1234567: "Dreamfoil"})}); self.assertIn("{1234567,3.98}", lua)


if __name__ == "__main__": unittest.main()
