"""The addon's windows: layout at many sizes, snapping, collapsing, settings. Positions come from widgets.lua."""
import itertools, os, sys, unittest
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import test_addon
lua51 = test_addon.lua51

CHECK = r"""
-- Every visible thing inside its window, and no two pieces of text or buttons on top of each other.
function problems(win)
    local out, L, R, B, T = {}, rect(win); local things = {}
    L, R, B, T = rect(win)
    local function walk(o, scrolled)
        if not o.vis then return end
        for _, k in ipairs(o.kids) do
            local text = plain_(k.text)
            if k.vis and (k.kind == "Font" and text ~= "" or k.kind == "Button" and (text ~= "" or k.ntex) and not rawget(k, "why") or k.kind == "CheckButton" or k.kind == "Slider" or k.kind == "EditBox" and not scrolled) then
                local l, r, b, t = rect(k)
                if not l then out[#out + 1] = "not placed: " .. text
                else
                    things[#things + 1] = { l, r, b, t, k.kind .. " " .. text:sub(1, 40) }
                    if l < L - 1 or r > R + 1 or not scrolled and (b < B - 1 or t > T + 1) then out[#out + 1] = ("outside: %s (%d %d %d %d in %d %d %d %d)"):format(text:sub(1, 40), l, r, b, t, L, R, B, T) end
                    if k.kind == "Button" and #plain_(k.text) > 0 then local s, widest = k:GetEffectiveScale(), 0; for line in (text .. "\n"):gmatch("(.-)\n") do widest = math.max(widest, width_(line, k:fontsize())) end; if widest * s > r - l then out[#out + 1] = "too narrow for its words: " .. text end end
                end
            end
            walk(k, scrolled or o.kind == "ScrollFrame")
        end
    end
    walk(win)
    for i = 1, #things do for j = i + 1, #things do
        local a, b = things[i], things[j]
        if math.min(a[2], b[2]) - math.max(a[1], b[1]) > 2 and math.min(a[4], b[4]) - math.max(a[3], b[3]) > 2 then out[#out + 1] = "overlap: " .. a[5] .. " / " .. b[5] end
    end end
    return table.concat(out, "\n")
end
"""


@unittest.skipUnless(lua51, "lupa is not installed")
class Windows(unittest.TestCase):
    def setUp(self):
        test_addon.Addon.setUp(self)
        self.lua.execute(CHECK.replace("plain_", "PLAIN").replace("width_", "WIDE"))
        self.lua.execute("function set(k, v) MarketTraderDB.ui[k] = v; NS.ApplyUI() end; AuctionHouseFrame = CreateFrame('Frame', nil, UIParent); AuctionHouseFrame:SetSize(800, 538); AuctionHouseFrame:SetPoint('TOPLEFT', 16, -116); AuctionHouseFrame:Hide()")
        self.lua.execute("""MarketTrader_Data.chances = {}; for i = 1, 30 do MarketTrader_Data.chances[i] = { i % 2 == 0 and 'deal' or 'disenchant', 13463, 221610, 335360, 90, 1023700, 'Leatherworking: Worth more as Dream Dust than sold whole. An average, so it evens out over several.', 'Medium' } end
            MarketTrader_Data.items[13463][1] = 'Greater Shadow Protection Potion'; MarketTrader_Data.items[14227] = { 'Ironweb Spider Silk', 7300, 7000, 800, 400, 'Moving', 0 }
            for i = 1, 14 do BAGS[i] = { itemID = 13463 + i, stackCount = 20, itemName = 'x' }; MarketTrader_Data.items[13463 + i] = { 'Elixir of Greater Shadow Power', 112240, 110000, 800, 400, 'Moving', -12 } end
            MarketTraderDB.owned = { Samplebank = { '13463:60:999999,13464:5:1', 0, T } }
            MarketTraderDB.prof.Tester = { alchemy = 300, enchanting = 300 }; MarketTrader_Data.recipes = {}; for i = 1, 14 do MarketTrader_Data.recipes[i] = { 13463 + i, 1, 'alchemy', 300, 0, { 13463, 12, 14227, 3, 13463 + i % 14 + 1, 1 } } end""")

    def at_ah(self): self.lua.execute("AuctionHouseFrame:Show(); fire('AUCTION_HOUSE_SHOW')")
    def ev(self, code): return self.lua.eval(code)
    def pos(self, name): return [round(v) for v in self.lua.eval(f"{{ rect({name}) }}").values()]

    def test_nothing_overlaps_at_any_size(self):
        self.at_ah(); self.lua.execute("NS.OpenSide(); NS.Open('main'); MarketTraderDB.shop = { id = 13470, n = 20 }; MarketTraderDB.owned.Tester = { '13463:60:999999,13464:5:1', 0, T }")
        self.lua.execute("""MarketTrader_Data.timed, MarketTrader_Data.band, MarketTrader_Data.book, NS.Hold = {}, {}, {}, function() end
            for i = 1, 14 do local id = 13463 + i; MarketTrader_Data.band[id] = { 1200000, 1500000, 12345, 1234 }; MarketTrader_Data.book[id] = { 900000, 900 }; for _, d in ipairs({ 1, 3, 7 }) do MarketTrader_Data.timed[#MarketTrader_Data.timed + 1] = { d, id, 1300000, 900000, 1499999, 120, 88, 1 } end end
            MONEY = 10 ^ 12; local t = {}; for i = 1, 14 do t[i] = (13463 + i) .. ':12345:A rather long name of goods' end; MarketTraderDB.hold = { Tester = 'H|1|Tester|' .. t[1] .. '|' .. table.concat(t, ',') .. '|||' }; MarketTraderDB.pull = { Tester = { [13464] = 9000 } }; MarketTraderDB.trade.low = 120000
            MarketTrader_Data.crafts = {}; for i = 1, 14 do MarketTrader_Data.crafts[i] = { 13463 + i, 1, 120, 900000, 1499999, 7, 9999999, 88, 'Make it now but hold it: it is 12% under its usual price. It usually reaches a better price within a week (88% of the times it was this low). Ingredients are 12% cheaper than usual.', 'alchemy', 300, 1 } end
            NS.AddJob(13465, 20); NS.AddJob(13466, 500); MarketTraderDB.queue[1].made = 40; for i = 1, 9 do NS.Watch(13463 + i, true) end; NS.WatchPurpose(13465); MarketTraderDB.queue[1].cost = 700000; for i = 1, 9 do NS.Log('B', 13463 + i, 'A rather long name of goods', 20, 9000000, i % 2 == 0 and 'timed3' or 'deal', 1600000, T + (i - 5) * 86400) end; MarketTraderDB.cool = { Tester = { [1] = { name = "Transmute: Elemental Earth to Water", ready = T - 5, product = 13465 }, [2] = { name = "Mooncloth", ready = T + 200000, product = 13466 } }, Bankalt = { [3] = { name = "Transmute: Arcanite", ready = T + 900, product = 13467 } } }""")
        self.lua.execute("while NS.SearchBusy() and #LATE > 0 do table.remove(LATE, 1)() end; NS.Prepare(NS.SellList()[1]); fire('COMMODITY_SEARCH_RESULTS_UPDATED', NS.sale.id)"); self.assertEqual(self.ev("NS.sale.stage"), "ready")   # earlier searches had no answer here
        self.lua.execute("""MarketTrader_Data.learnbook = {}; for i = 1, 14 do MarketTrader_Data.learnbook[13463 + i] = { 'Vendor', 'A very long vendor name, Some Long Zone Name', 200000 + i, i % 2 == 0 and 150000 or 0, 5, 14, i % 7, 90000 + i, 'cooking', 400, 'Recipe: A rather long name of goods' } end""")
        self.lua.execute("""MarketTraderDB.ui.greenhouse = true; for i = 1, 9 do NS.SetTarget(13463 + i, 1000000 + i) end; MarketTraderDB.prof.Tester.cooking = 300; MarketTraderDB.stationId['Iron Oven'] = 13470
            MarketTraderDB.needs[13465] = 'Iron Oven'; MarketTraderDB.hold.Samplebank = 'H|' .. (T - 7200) .. '|Samplebank|13464:40:A rather long name of goods|13465:30:x|13466:20:y||'""")
        bad = []
        self.lua.execute("T = MarketTrader_Data.ts + 7200; NS.FreshButtons()"); self.assertTrue(self.ev("MarketTraderFrame.fresh:IsShown() and MarketTraderSideFrame.fresh:IsShown()"))      # the widest title bar
        for text, (w, h), scale in itertools.product((80, 100, 125, 150), ((340, 390), (500, 420), (640, 540), (1000, 700)), (60, 100)):
            self.lua.execute(f"local u = MarketTraderDB.ui; u.text, u.main.w, u.main.h, u.main.scale, u.sell.w, u.sell.h = {text}, {w}, {h}, {scale}, {min(w, 600)}, {h}; NS.ApplyUI()")
            for page in ("Today", "Recipes", "Trades", "Crafting", "Crafting list", "Crafting cooldowns", "Crafting search", "Crafting camp", "Crafting ask", "Bank", "Investments", "Auctions", "Stock", "Watch list", "Targets", "Shopping", "Kits", "Results", "Export", "Settings", "Settings thresholds"):
                self.lua.execute(f"MarketTraderFrame.Shopping.watch, MarketTraderFrame.Shopping.aim = {'true' if page == 'Watch list' else 'false'}, {'true' if page == 'Targets' else 'false'}")
                if page in ("Watch list", "Targets"): page = "Shopping"
                if page.startswith("Settings"): self.lua.execute(f"MarketTraderFrame.Settings.view = '{'thr' if page.endswith('thresholds') else 'general'}'"); page = "Settings"
                view = page
                if page.startswith("Crafting"): self.lua.execute(f"MarketTraderFrame.Crafting.list, MarketTraderFrame.Crafting.cool, MarketTraderFrame.Crafting.asking = {'true' if page.endswith('list') else 'false'}, {'true' if page.endswith('cooldowns') else 'false'}, nil"); page = "Crafting"
                self.lua.execute(f"pcall(click, '{page}')")
                if view in ("Crafting search", "Crafting camp", "Crafting"): self.lua.execute(f"MarketTraderFrame.Crafting.{ {'Crafting search': 'search', 'Crafting camp': 'camp'}.get(view, 'worth') }.scripts.OnClick()")
                if view == "Crafting ask": self.lua.execute("MarketTraderFrame.Crafting.worth.scripts.OnClick(); MarketTraderFrame.Crafting.asking = { id = 13465, n = 20, makes = 20, name = 'Elixir of Greater Shadow Power', make = 90000, buy = 80000, waits = {}, text = 'Buying 20 Elixir of Greater Shadow Power ready-made costs about 8g each. Making them costs about 9g each.' }; NS.Refresh()")
                self.assertTrue(self.ev(f"MarketTraderFrame.{page}:IsVisible()"))
                p = self.ev("problems(MarketTraderFrame)")
                if p: bad.append((text, w, h, scale, page, p))
            p = self.ev("problems(MarketTraderSideFrame)")
            if p: bad.append((text, w, h, "sell", p))
            self.lua.execute(f"MAIL = {{}}; for i = 1, 14 do MAIL[i] = {{ subject = 'x', items = {{ 13463 + i, 5 }}, expires = T + i * 86400 }} end; local u = MarketTraderDB.ui; u.mail.w, u.mail.h = {min(w, 600)}, {h}; NS.OpenMail(); NS.Refresh()")
            if text == 100 and w == 340: self.assertIn("kept in the post", self.ev("PLAIN(MarketTraderMailFrame.note.text)")); self.assertTrue(self.ev("MarketTraderMailFrame.rows[2]:IsShown()"))
            for v in ("mail", "settings"):
                self.lua.execute(f"MarketTraderMailFrame.{'mailView' if v == 'mail' else 'setView'}.scripts.OnClick()")
                p = self.ev("problems(MarketTraderMailFrame)")
                if p: bad.append((text, w, h, "mail " + v, p))
            self.lua.execute("NS.MailAsk({ kind = 'send', to = 'Samplebank', goods = { { 13464, 20 }, { 13465, 40 } } })"); p = self.ev("problems(MarketTraderMailFrame)")
            if p: bad.append((text, w, h, "mail ask", p))
            self.lua.execute("NS.MailConfirm(false); NS.Close('mail')")
        self.assertEqual(bad, [], "\n".join(map(str, bad[:12])))
        self.lua.execute("click('Trades')"); self.assertTrue(self.ev("MarketTraderFrame.Trades.table.rows[1]:IsVisible()"))   # the check above had something to look at
        self.lua.execute("MarketTraderFrame.Settings.view = 'general'; click('Settings')")
        self.lua.execute("MarketTraderFrame.Settings.reset:ClearAllPoints(); MarketTraderFrame.Settings.reset:SetPoint('TOPLEFT', 4, -10)")
        self.assertIn("overlap", self.ev("problems(MarketTraderFrame)"))                            # the check itself works

    # Drag a heading's edge to resize; the width is kept. Spare room is shared rather than all going to the item column.
    def test_columns_resize_and_share_the_room(self):
        self.lua.execute("set('main', { point = 'CENTER', x = 0, y = 0, w = 1100, h = 600, scale = 100 }); NS.Open('main'); click('Trades'); H = MarketTraderFrame.Trades.table.head")
        risk = self.ev("H[9]:GetWidth()"); self.assertGreater(risk, 46)                                  # wider than its 46 when there's room
        self.lua.execute("CURSOR_X = 100; function GetCursorPosition() return CURSOR_X, 0 end; H[2].grip.scripts.OnMouseDown(H[2].grip); CURSOR_X = 160; H[2].grip.scripts.OnMouseUp(H[2].grip)")
        kind = self.ev("MarketTraderDB.cols.trades.kind"); self.assertGreater(kind, 100); self.assertAlmostEqual(self.ev("H[2]:GetWidth()"), kind, delta=1)
        self.lua.execute("NS.ResetUI()"); self.assertIsNone(self.ev("(MarketTraderDB.cols or {}).chances and MarketTraderDB.cols.trades.kind"))

    # Long lists scroll: the mouse wheel moves three rows, the bar follows, and the count says where you are.
    def test_lists_scroll(self):
        self.lua.execute("NS.Open('main'); click('Stock'); P = MarketTraderFrame.Stock")
        self.assertTrue(self.ev("P.scroll:IsShown()")); self.assertIn("1 to", self.ev("PLAIN(P.pages.text)"))
        first = self.ev("P.rows[1].title.text")
        self.lua.execute("P.scripts.OnMouseWheel(P, -1)"); self.assertEqual(self.ev("P.scroll:GetValue()"), 4); self.assertIn("4 to", self.ev("PLAIN(P.pages.text)"))
        self.lua.execute("P.scroll:SetValue(2)"); self.assertIn("2 to", self.ev("PLAIN(P.pages.text)"))
        self.lua.execute("for _ = 1, 50 do P.scripts.OnMouseWheel(P, -1) end")
        self.assertEqual(self.ev("P.scroll:GetValue()"), self.ev("select(2, P.scroll:GetMinMaxValues())"))        # stops at the end
        self.lua.execute("click('Trades')"); self.assertEqual(self.ev("MarketTraderFrame.Trades.scroll:GetValue()"), 1)                      # a new page starts at the top

    def test_bigger_window_shows_more_rows(self):
        count = "MarketTraderFrame.Trades.table.n"                                       # rows it has room for
        self.lua.execute("NS.OpenTab('Trades')"); a = self.ev(count)
        self.lua.execute("MarketTraderFrame.grip.scripts.OnMouseDown(); MarketTraderFrame:SetSize(700, 740); tick(MarketTraderFrame, 2)"); b = self.ev(count)
        self.lua.execute("MarketTraderFrame.grip.scripts.OnMouseUp()")
        self.assertGreater(b, a); self.assertEqual((self.ev("MarketTraderDB.ui.main.w"), self.ev("MarketTraderDB.ui.main.h")), (700, 740))
        self.lua.execute("set('text', 150)"); self.assertLess(self.ev(count), b)

    def test_snaps_to_the_screen_edge_and_is_remembered(self):
        self.lua.execute("NS.Open('main'); drag(MarketTraderFrame, 12, 700)")
        self.assertEqual(self.ev("MarketTraderDB.ui.main.dock"), "LEFT"); self.assertEqual(self.pos("MarketTraderFrame")[0], 0)
        self.lua.execute("drag(MarketTraderFrame, 1365 - 640 - 20, 600)")
        self.assertEqual(self.ev("MarketTraderDB.ui.main.dock"), "RIGHT"); self.assertEqual(self.pos("MarketTraderFrame")[1::2], [1365, 600])
        self.lua.execute("MarketTraderDB.ui.main.scale = 60; NS.ApplyUI()"); self.assertEqual(self.pos("MarketTraderFrame")[1::2], [1365, 600])  # stays put when resized
        self.lua.execute("NS.Close('main'); NS.Open('main')"); self.assertEqual(self.pos("MarketTraderFrame")[1], 1365)
        self.lua.execute("drag(MarketTraderFrame, 400, 600)"); self.assertIsNone(self.ev("MarketTraderDB.ui.main.dock")); self.assertEqual(self.pos("MarketTraderFrame")[0], 400)
        self.lua.execute("set('snap', false); drag(MarketTraderFrame, 5, 600)"); self.assertEqual(self.pos("MarketTraderFrame")[0], 5)

    def test_sell_panel_sticks_to_the_auction_house(self):
        self.at_ah(); self.assertEqual(self.pos("MarketTraderSideFrame")[0], 820)
        self.lua.execute("drag(MarketTraderSideFrame, 900, 700)"); self.assertEqual(self.ev("MarketTraderDB.ui.sell.dock"), None)
        self.lua.execute("drag(MarketTraderSideFrame, 830, 640)"); self.assertEqual((self.ev("MarketTraderDB.ui.sell.dock"), self.pos("MarketTraderSideFrame")[0]), ("AH", 820))
        self.lua.execute("AuctionHouseFrame:ClearAllPoints(); AuctionHouseFrame:SetPoint('TOPLEFT', 450, -116); drag(MarketTraderSideFrame, 450 - 350 + 10, 600)")
        self.assertEqual((self.ev("MarketTraderDB.ui.sell.side"), self.pos("MarketTraderSideFrame")[1]), ("LEFT", 446))

    def test_collapses_to_a_tab_and_back(self):
        self.lua.execute("NS.Open('main'); drag(MarketTraderFrame, 2, 700); click('-')")
        self.assertFalse(self.ev("MarketTraderFrame:IsShown()")); self.lua.execute("TAB = find('MT')")
        l, r, b, t = self.pos("TAB"); self.assertEqual((l, t), (0, 700)); self.assertLessEqual((r - l) * (t - b), 60 * 22)
        self.assertIn("1", self.ev("TAB.text"))                                                     # one auction undercut
        self.lua.execute("fire('ADDON_LOADED', 'MarketTrader'); fire('PLAYER_LOGIN')"); self.assertTrue(self.ev("TAB:IsShown()"))   # still there next time
        self.lua.execute("TAB.scripts.OnEnter(); TAB.scripts.OnDragStart(); TAB:ClearAllPoints(); TAB:SetPoint('TOPLEFT', UIParent, 'BOTTOMLEFT', 1200, 300); TAB.scripts.OnDragStop()")
        self.assertEqual(self.pos("TAB")[1::2], [1365, 300])
        self.lua.execute("click('MT')"); self.assertTrue(self.ev("MarketTraderFrame:IsShown()")); self.assertEqual(self.pos("MarketTraderFrame")[1], 1365); self.assertFalse(self.ev("TAB:IsShown()"))

    def test_sell_panel_stays_collapsed_at_the_next_visit(self):
        self.at_ah(); self.lua.execute("click('-')"); self.assertEqual(self.pos("find('Sell')")[0], 816)
        self.lua.execute("fire('AUCTION_HOUSE_CLOSED'); AuctionHouseFrame:Hide()"); self.assertFalse(self.ev("(pcall(find, 'Sell'))"))
        self.at_ah(); self.assertFalse(self.ev("MarketTraderSideFrame:IsShown()")); self.lua.execute("click('Sell')"); self.assertTrue(self.ev("MarketTraderSideFrame:IsShown()"))

    def test_two_tabs_never_cover_each_other(self):
        self.at_ah(); self.lua.execute("NS.Open('main'); drag(MarketTraderFrame, 1365 - 650, 700); drag(MarketTraderSideFrame, 1365 - 355, 700); NS.Collapse('main'); NS.Collapse('sell')")
        a, b = self.pos("find('MT')"), self.pos("find('Sell')"); self.assertGreaterEqual(a[2], b[3])

    def test_icon(self):
        self.lua.execute("Minimap = CreateFrame('Frame', nil, UIParent); Minimap:SetSize(140, 140); Minimap:SetPoint('TOPRIGHT', -10, -10); NS.ApplyUI(); I = MarketTraderIcon"); self.assertTrue(self.ev("I:IsVisible()")); self.assertEqual(self.pos("I"), [1193, 1223, 596, 626])      # beside the minimap
        self.lua.execute("I.scripts.OnClick(I, 'LeftButton')"); self.assertTrue(self.ev("NS.IsOpen('main')")); self.lua.execute("I.scripts.OnClick(I, 'LeftButton')"); self.assertFalse(self.ev("NS.IsOpen('main')"))
        self.lua.execute("I.scripts.OnClick(I, 'RightButton')"); self.assertTrue(self.ev("NS.IsOpen('sell')")); self.lua.execute("I.scripts.OnClick(I, 'RightButton'); I.scripts.OnEnter(); I.scripts.OnLeave()"); self.assertFalse(self.ev("NS.IsOpen('sell')"))
        self.lua.execute("drag(I, 600, 400); fire('ADDON_LOADED', 'MarketTrader'); fire('PLAYER_LOGIN')"); self.assertEqual(self.pos("I")[::3], [600, 400])                        # stays there next time
        self.lua.execute("set('iconLock', true); drag(I, 100, 100)"); self.assertEqual(self.pos("I")[::3], [600, 400]); self.lua.execute("set('icon', false)"); self.assertFalse(self.ev("I:IsShown()"))
        self.lua.execute("SlashCmdList.MARKETTRADER('reset')"); self.assertTrue(self.ev("I:IsShown()")); self.assertEqual(self.pos("I")[0], 1193)
        self.lua.execute("NS.Open('main'); click('-')"); self.assertTrue(self.ev("I:IsShown()")); self.lua.execute("I.scripts.OnClick(I, 'LeftButton')"); self.assertTrue(self.ev("NS.IsOpen('main')"))                 # also opens it from the small tab

    def test_new_prices(self):
        self.lua.execute("MarketTrader_Data.demo = false; RELOADS = 0; function ReloadUI() RELOADS = RELOADS + 1 end; SAID = {}; local n = MarketTrader_Data.ts; TS = n; function wait(m) T = n + m * 60; for _, f in ipairs(ALL) do if f.scripts.OnUpdate and not f.parent and f ~= UIParent then f.scripts.OnUpdate(f, 11) end end end; NS.Open('main'); click('Bank')")
        seen = "{ MarketTraderFrame.fresh:IsShown(), MarketTraderIcon.dot:IsShown() }"
        for auto, early, late in (("nil", 69, 71), ("true", 73, 75)):
            self.lua.execute(f"MarketTrader_Auto = {auto}; wait({early})"); self.assertEqual(list(self.ev(seen).values()), [False, False]); self.lua.execute(f"wait({late})"); self.assertEqual(list(self.ev(seen).values()), [True, True])
        self.lua.execute("NS.NewPricesTip(MarketTraderFrame.fresh); click('New prices')"); self.assertEqual((self.ev("RELOADS"), self.ev("MarketTraderDB.tried.open")), (1, "Bank"))
        # The folder still had the old prices: say so, and don't offer again for a few minutes.
        again = "NS.Close('main'); SAID = {}; fire('PLAYER_LOGIN'); for _, f in ipairs(LATE) do f() end; LATE = {}"
        self.lua.execute(again); self.assertIn("no newer prices have arrived yet. I'll offer again in 5 minutes", " ".join(self.ev("SAID").values())); self.assertTrue(self.ev("MarketTraderFrame.Bank:IsVisible()"))
        self.lua.execute("wait(76)"); self.assertEqual(list(self.ev(seen).values()), [False, False]); self.lua.execute("wait(81)"); self.assertEqual(list(self.ev(seen).values()), [True, True])
        self.lua.execute("click('New prices'); MarketTrader_Auto = nil"); self.assertEqual(self.ev("MarketTraderDB.tried.again - T"), 600); self.lua.execute(again); self.assertIn('Run "Update prices.bat" first', " ".join(self.ev("SAID").values()))
        self.lua.execute("MarketTrader_Data.ts = TS + 3600;" + again); self.assertIn("new prices loaded, 21 min old", " ".join(self.ev("SAID").values())); self.assertIsNone(self.ev("MarketTraderDB.tried")); self.lua.execute("wait(82)"); self.assertEqual(list(self.ev(seen).values()), [False, False])

    def test_strategy_drop_down(self):
        self.lua.execute("NS.OpenTab('Trades'); MarketTraderFrame.Trades.kind.scripts.OnClick(); click('Disenchant (')")
        self.assertEqual(self.ev("(function() for _, r in ipairs(MarketTraderFrame.Trades.table.rows) do if r:IsVisible() and r.x.kind ~= 'Disenchant' then return r.x.kind end end end)()"), None)
        self.assertGreater(self.ev("(function() local n = 0; for _, r in ipairs(MarketTraderFrame.Trades.table.rows) do if r:IsVisible() then n = n + 1 end end return n end)()"), 0)
        self.assertIn("Disenchant", self.ev("MarketTraderFrame.Trades.kind.text"))
        self.lua.execute("click('Kind: Disenchant')"); self.assertTrue(self.ev("(pcall(find, 'Deal ('))")); self.assertFalse(self.ev("(pcall(find, 'Rising'))"))       # only what exists now
        self.lua.execute("click('Kind: Disenchant')"); self.assertFalse(self.ev("(pcall(find, 'Deal ('))"))                                                         # clicking again closes it
        self.lua.execute("click('Kind: Disenchant'); NS.Close('main'); NS.Open('main')"); self.assertFalse(self.ev("(pcall(find, 'Deal ('))"))

    def test_settings(self):
        self.lua.execute("NS.OpenSettings(); P = MarketTraderFrame.Settings; function slide(i, v) P.sliders[i]:SetValue(v); P.sliders[i].scripts.OnMouseUp() end; function tick_(i, v) P.checks[i]:SetChecked(v); P.checks[i].scripts.OnClick() end")
        self.lua.execute("slide(1, 80); slide(3, 125); slide(4, 40); slide(5, 30)"); u = self.ev("MarketTraderDB.ui")
        self.assertEqual((u.main.scale, u.text, u.back, u.away), (80, 125, 40, 30)); self.assertEqual(self.ev("MarketTraderFrame.back:GetAlpha()"), .4); self.assertEqual(self.ev("NS.Font.title.size"), 15)
        self.assertEqual(self.ev("GameFontNormal.size"), 12)                                        # the game's own text is untouched
        self.lua.execute("tick(MarketTraderFrame, 20)"); self.assertAlmostEqual(self.ev("MarketTraderFrame:GetAlpha()"), .3)
        self.lua.execute("MOUSE = MarketTraderFrame; tick(MarketTraderFrame, 20)"); self.assertEqual(self.ev("MarketTraderFrame:GetAlpha()"), 1)
        self.lua.execute("tick_(1, true); local x = MarketTraderFrame:GetLeft(); drag(MarketTraderFrame, 0, 500); MOVED = x ~= MarketTraderFrame:GetLeft()"); self.assertFalse(self.ev("MOVED"))
        self.lua.execute("tick_(1, false); tick_(3, false); tick_(8, false); tick_(9, false); SAID = {}; NS.Say('hi'); LINES = 0; TIP({ AddDoubleLine = function() LINES = LINES + 1 end }, { id = 13463 })")
        self.assertEqual((self.ev("#SAID"), self.ev("LINES")), (0, 0)); self.at_ah(); self.assertFalse(self.ev("NS.IsOpen('sell')"))
        self.lua.execute("click('Reset to defaults')"); u = self.ev("MarketTraderDB.ui"); self.assertEqual((u.main.scale, u.text, u.back, u.tips), (100, 100, 90, True))
        self.assertIsNotNone(self.ev("MarketTraderDB.owned.Samplebank"))                               # your data isn't touched

    def test_hidden_in_combat_only_when_asked(self):
        self.lua.execute("NS.Open('main'); fire('PLAYER_REGEN_DISABLED')"); self.assertTrue(self.ev("MarketTraderFrame:IsShown()"))
        self.lua.execute("set('combat', true); fire('PLAYER_REGEN_DISABLED')"); self.assertFalse(self.ev("MarketTraderFrame:IsShown()"))
        self.lua.execute("fire('PLAYER_REGEN_ENABLED')"); self.assertTrue(self.ev("MarketTraderFrame:IsShown()"))

    def test_commands_dont_clash_with_the_games_own(self):
        taken = "mt ma mainassist maintank m macro s say y yell p party g guild o officer w whisper t tell r reply ra raid rw bg i inv invite e em me emote c channel join leave who f friend ignore played time random roll rnd trade tr assist a target tar cast use follow fol stopwatch sw run script reload rl camp logout quit exit afk dnd duel ready readycheck calendar tm console dump fstack etrace mtoff maoff".split()
        for k in (1, 2): self.assertNotIn(self.ev(f"SLASH_MARKETTRADER{k}")[1:], taken)

    def test_lost_window_comes_back(self):
        self.lua.execute("MarketTraderDB.ui.main.x, MarketTraderDB.ui.main.y = 5000, -900; NS.Open('main')"); l, r, b, t = self.pos("MarketTraderFrame")
        self.assertTrue(l >= 0 and r <= 1366 and b >= -1 and t <= 768); self.lua.execute("SlashCmdList.MARKETTRADER('reset')"); self.assertIsNone(self.ev("MarketTraderDB.ui.main.x"))


if __name__ == "__main__": unittest.main()
