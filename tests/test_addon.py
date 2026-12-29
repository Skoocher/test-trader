"""Runs the real addon files in Lua 5.1 against a small stand-in for the game. Needs: pip install lupa"""
import json, os, sys, unittest
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
try: from lupa import lua51
except ImportError: lua51 = None
from tracker import addon, analysis

DIR = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "addon", "MarketTrader")
GAME = r"""
T, MONEY, MAIL, HAVE, OWNED, SAID, HOOKS = 1797379200, 500000, {}, {}, {}, {}, {}
function GetServerTime() return T end
time, GetMoney = function(t) if not t then return GetServerTime() end; return os.time(t) - os.time(os.date("!*t", 0)) end, function() return MONEY end   -- like the game: a table gives its time
date = function(f, t) return os.date("!" .. f, t or T) end
function UnitName() return "Tester" end
function strsplit(sep, s) local o = {}; for p in (s .. sep):gmatch("(.-)%" .. sep) do o[#o + 1] = p end; return unpack(o) end
function print(...) SAID[#SAID + 1] = tostring((...)) end
function hooksecurefunc(a, b, c)
  if type(a) == "string" then a, b, c = _G, a, b end
  local old = a[b]; a[b] = function(...) local r = { old(...) }; c(...); return unpack(r) end
end
UISpecialFrames, SlashCmdList = {}, {}
function fire(e, ...) FRAME.scripts.OnEvent(FRAME, e, ...) end
LATE = {}
C_Timer = { After = function(d, f) if d >= 5 and d ~= 8 then LATE[#LATE + 1] = f else f() end end }
Enum = { AuctionStatus = { Active = 0, Sold = 1 }, AuctionHouseSortOrder = { Price = 0 }, TooltipDataType = { Item = 0, Unit = 2, Object = 4, MinimapMouseover = 21 } }
TIPS = {}
TooltipDataProcessor = { AllTypes = "ALL", AddTooltipPostCall = function(t, f) TIPS[t] = f; if t == 0 then TIP = f end end }
AUCTION_EXPIRED_MAIL_SUBJECT, AUCTION_REMOVED_MAIL_SUBJECT = "Auction expired: %s", "Auction canceled: %s"
function GetInboxNumItems() return #MAIL end
function GetInboxHeaderInfo(i) local m = MAIL[i]; return nil, nil, "AH", m.subject or "", m.money or 0, 0, m.days or (m.expires - T) / 86400, m.items and 1 or nil end
function GetInboxInvoiceInfo(i) local m = MAIL[i]; if m.kind then return m.kind, m.name, "X", m.bid, m.bid, m.deposit, m.cut, 0, 0, 0, m.count end end
function GetInboxItem(i, a) local m = MAIL[i]; if a == 1 and m.items then return "n", m.items[1], 0, m.items[2] end end
C_Item = { GetItemCount = function(id) return (HAVE[id] or 0) + 0 end, GetItemID = function(l) return l.id end,
  GetItemInfo = function(id) return "Thing", nil, 1, 1, 1, "", "", 20, "", 0, 25 end }
C_AuctionHouse = { StartCommoditiesPurchase = function() end, PostCommodity = function() end, PostItem = function() end, GetOwnedAuctions = function() return OWNED end,
  QueryOwnedAuctions = function() end, CalculateCommodityDeposit = function() return 40 end, MakeItemKey = function(id) return id end,
  SendSearchQuery = function(k) SEARCHED = k end, GetNumCommoditySearchResults = function() return 2 end,
  GetCommoditySearchResultInfo = function(_, i) return ({ { unitPrice = 900, quantity = 7 }, { unitPrice = 2000, quantity = 5 } })[i] end }
C_MerchantFrame = { GetItemInfo = function() return { name = "Crystal Vial", price = 2500, stackCount = 5 } end }
BAGS = {}
Enum.BagIndex, Enum.ItemCommodityStatus = { ReagentBag = 5 }, { Item = 1, Commodity = 2 }
ItemLocation = { CreateFromBagAndSlot = function(_, b, s) return { id = BAGS[s].itemID, bag = b, slot = s } end }
C_AuctionHouse.IsSellItemValid = function() return true end
C_AuctionHouse.GetItemCommodityStatus = function(l) return l.id == 777 and 1 or 2 end
C_AuctionHouse.GetAvailablePostCount = function(l) local n = 0; for _, c in ipairs(BAGS) do if c.itemID == l.id then n = n + c.stackCount end end; return n end
C_AuctionHouse.SupportsCopperValues = function() return true end
C_AuctionHouse.IsThrottledMessageSystemReady = function() return true end
C_AuctionHouse.CanCancelAuction = function(id) return id ~= 13 end
CANCELLED, PLAYED = {}, {}
CursorHasItem, ClearCursor, InCombatLockdown = function() return false end, function() end, function() return false end
C_AuctionHouse.CancelAuction = function(id) CANCELLED[#CANCELLED + 1] = id end
function PlaySound(id) PLAYED[#PLAYED + 1] = id end
POSTS = {}
C_AuctionHouse.PostCommodity = function(l, d, q, u) if CONFIRM then return true end; POSTS[#POSTS + 1] = l.id .. "x" .. q .. "@" .. u .. "/" .. d; return false end
C_AuctionHouse.ConfirmPostCommodity = function(l, d, q, u) POSTS[#POSTS + 1] = "confirmed " .. l.id .. "x" .. q .. "@" .. u end
function GetInventoryItemLink(_, s) return s == 1 and "|Hitem:12640:|h[Lionheart: Helm]|h" or nil end
C_Item.GetItemInfoInstant = function(id) return id, "", "", "", 0, (id >= 900 and id < 1000) and 4 or 7 end
C_Item.GetDetailedItemLevelInfo = function() return 61 end
function UnitClass() return "Warrior", "WARRIOR" end
function UnitLevel() return 60 end
function GetMerchantItemID() return 8925 end
function BuyMerchantItem() end
C_Container = { UseContainerItem = function() end, GetContainerNumFreeSlots = function(b) return b == 0 and 4 or 0, 0 end, SplitContainerItem = function() end, PickupContainerItem = function() end, GetContainerNumSlots = function(b) return b == 0 and #BAGS or 0 end, GetContainerItemInfo = function(_, s) return BAGS[s] or { itemID = 55, stackCount = 4 } end }
function click_tick(words, on) for _, o in ipairs(ALL) do if o.kind == "CheckButton" and o.label and o.label.text:find(words, 1, true) and o:IsVisible() then o:SetChecked(on); o.scripts.OnClick(); return end end error("no tick box: " .. words) end
function log() return table.concat(MarketTraderDB.log, "\n") end
"""
SUMMARY = dict(updated=1797379200, house="EU PvP Horde", tz="Europe/London", cut=5, demo=False, vendor={8925: 500}, lots={14227: [[7300, [15, 20, 22], [90, 100, 110], [150, 200, 250]]]},
               names={8925: "Crystal Vial", 13463: "Dreamfoil", 99: 'Odd "|" name'},
               items=[dict(id=13463, name="Dreamfoil", min=1000, typical=1500, sold24=80, qty=200, signal="Moving"),
                      dict(id=99, name='Odd "|" name', min=None, typical=None, sold24=0, qty=0, signal="Surplus")],
               chances=[dict(strat="deal", id=13463, buy=1200, sell=1500, units=16, profit=4000, why="30% below", risk="Low"),
                        dict(strat="vendor", id=99, buy=29, sell=30, units=5, profit=50, why="x", risk="None")])


@unittest.skipUnless(lua51, "lupa is not installed")
class Addon(unittest.TestCase):
    def setUp(self):
        self.lua = lua51.LuaRuntime(unpack_returned_tuples=True)
        self.lua.execute(GAME)
        with open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "widgets.lua"), encoding="utf-8") as h: self.lua.execute(h.read())
        self.lua.execute("NS = {}")
        load = self.lua.eval("function(src, name) return assert(loadstring(src, name))('MarketTrader', NS) end")
        load(addon.data_lua(SUMMARY), "Data.lua")
        for f in [l.strip() for l in open(os.path.join(DIR, "MarketTrader.toc")) if l.strip().endswith(".lua") and l.strip() != "Data.lua"]:        # in the game's order
            with open(os.path.join(DIR, f), encoding="utf-8") as h: load(h.read(), f)
        self.lua.execute("fire('ADDON_LOADED', 'MarketTrader'); fire('PLAYER_LOGIN')")

    def log(self, kinds=None):
        lines = [l for l in self.lua.eval("log()").split("\n") if l]
        return [l for l in lines if not kinds or l[0] in kinds]

    def test_history_survives_the_data_file(self):
        # The collector writes the line, the data file makes it safe for the game (| becomes /), the addon must still read it.
        now = SUMMARY["updated"]
        line = analysis.history_line([[now - k * 3600, 1000 + k, 0, 0, 50, 5, 1, 0, 0, 0] for k in range(24 * 28)], now)
        self.lua.execute(addon.data_lua({**SUMMARY, "hist": {13463: line}}))
        h = self.lua.eval("NS.History(13463)")
        self.assertIsNotNone(h); self.assertEqual(len(list(h.price.values())), 84); self.assertEqual(h.qty[84], 50)

    def test_sale_is_logged_once_with_true_price(self):
        self.lua.execute("""MAIL = { { kind = "seller", name = "Dreamfoil", money = 9540, deposit = 40, cut = 500, count = 10, bid = 10000, expires = T + 2592000 } }
            fire('MAIL_INBOX_UPDATE'); T = T + 20; fire('MAIL_INBOX_UPDATE'); MAIL[1].money = 0; fire('MAIL_INBOX_UPDATE')""")
        self.assertEqual([l.split("|", 3)[3] for l in self.log("S")], ["13463|Dreamfoil|10|10000|40|500"])

    def test_two_identical_sales_are_both_logged(self):
        self.lua.execute("""local m = function() return { kind = "seller", name = "Dreamfoil", money = 950, deposit = 0, cut = 50, count = 1, expires = T + 2592000 } end
            MAIL = { m(), m() }; fire('MAIL_INBOX_UPDATE'); fire('MAIL_INBOX_UPDATE')""")
        s = self.log("S"); self.assertEqual(len(s), 2); self.assertEqual(len(set(s)), 2)     # and stay distinct for the dashboard

    def test_purchase_uses_agreed_price_and_credits_strategy(self):
        self.lua.execute("""C_AuctionHouse.StartCommoditiesPurchase(13463, 16); fire('COMMODITY_PRICE_UPDATED', 1100, 17600); fire('COMMODITY_PURCHASE_SUCCEEDED')
            fire('MAIL_CLOSED')""")
        self.assertIn("13463:16", self.log("N")[-1])                     # in the post still counts as yours
        self.lua.execute("""MAIL = { { kind = "buyer", name = "Dreamfoil", bid = 1100, count = 16, items = { 13463, 16 }, expires = T + 2592000 } }
            fire('MAIL_INBOX_UPDATE'); fire('MAIL_INBOX_UPDATE')""")
        self.assertEqual([l.split("|", 3)[3] for l in self.log("B")], ["13463|Dreamfoil|16|17600|deal|0|0|0"])

    def test_failed_purchase_is_not_logged(self):
        self.lua.execute("C_AuctionHouse.StartCommoditiesPurchase(13463, 16); fire('COMMODITY_PRICE_UPDATED', 1, 9); fire('COMMODITY_PURCHASE_FAILED'); fire('MAIL_CLOSED')")
        self.assertNotIn("13463", self.log("N")[-1])

    def test_expired_posted_and_vendor(self):
        self.lua.execute("""MAIL = { { subject = "Auction expired: Dreamfoil (4)", items = { 13463, 4 }, expires = T + 2592000 } }; fire('MAIL_INBOX_UPDATE')
            C_AuctionHouse.PostCommodity({ id = 13463 }, 2, 10, 1500); fire('AUCTION_HOUSE_AUCTION_CREATED', 1)
            fire('MERCHANT_SHOW'); BuyMerchantItem(1, 10); C_Container.UseContainerItem(0, 1); fire('MERCHANT_CLOSED'); C_Container.UseContainerItem(0, 1)""")
        self.assertEqual([l.split("|")[0] + "|" + l.split("|", 3)[3] for l in self.log("XPVW")],
                         ["X|13463|Dreamfoil|4", "P|13463|Dreamfoil|10|1500|40", "V|8925|Crystal Vial|10|5000", "W|55|Thing|4|100"])

    def test_net_worth_snapshot_once_an_hour(self):
        self.lua.execute("""HAVE = { [13463] = 30 }; OWNED = { { itemKey = { itemID = 13463 }, quantity = 5, buyoutAmount = 1400, status = 0 }, { itemKey = { itemID = 13463 }, quantity = 1, buyoutAmount = 7000, status = 1 } }
            fire('OWNED_AUCTIONS_UPDATED'); fire('PLAYER_LOGOUT'); MONEY = 600000; fire('PLAYER_LOGOUT'); T = T + 3600; fire('PLAYER_LOGOUT')""")
        n = self.log("N")
        self.assertEqual(len(n), 2); self.assertEqual(n[0].split("|")[2:], ["Tester", "600000", "13463:30", "13463:5:1400", "7000"])

    # 400 silk bought at 40s, 73s now: the example this tab was designed around.
    def silk(self, log="B|1797379000|Tester|14227|Ironweb Spider Silk|400|1600000|"):
        self.lua.execute("""MarketTrader_Data.items[14227] = { "Ironweb Spider Silk", 7300, 7000, 900, 500, "Moving" }
            BAGS = { { itemID = 14227, stackCount = 200 }, { itemID = 14227, stackCount = 200 }, { itemID = 13463, stackCount = 5, isBound = true } }
            LIVE = { { unitPrice = 7300, quantity = 300 } }
            C_AuctionHouse.GetNumCommoditySearchResults = function() return #LIVE end
            C_AuctionHouse.GetCommoditySearchResultInfo = function(_, i) return LIVE[i] end
            C_Item.GetItemInfo = function() return "x", nil, 1, 1, 1, "", "", 20, "", 0, 2500 end
            MarketTraderDB.log = { "%s" }; fire('AUCTION_HOUSE_SHOW')""" % log)

    def prepare(self): self.lua.execute("NS.Prepare(NS.SellList()[1]); fire('COMMODITY_SEARCH_RESULTS_UPDATED', 14227)")
    def posts(self): return list(self.lua.eval("POSTS").values())

    # 118: the Sell page's queue: everything good to sell is ready (green); Skip greys it for the session; clicking it brings it back.
    def test_sell_ticks_and_session_skip(self):
        self.silk()
        self.lua.execute("""NS.sale = nil; SlashCmdList.MARKETTRADER('sell'); V = MarketTraderFrame.Sell; R = V.queue.rows[1]""")
        self.assertTrue(self.lua.eval("NS.SellList()[1].ticked")); self.assertIn("Indicator-Green", self.lua.eval("R.cells[1].text"))
        self.assertIn("Posting 1 · Skipping 0", self.lua.eval("PLAIN(V.top.text)")); self.assertEqual(self.lua.eval("V.post.text"), "Post")
        self.lua.execute("V.post.scripts.OnClick(); fire('COMMODITY_SEARCH_RESULTS_UPDATED', 14227)"); self.assertEqual(self.lua.eval("NS.sale.id"), 14227); self.assertEqual(self.lua.eval("NS.sale.stage"), "ready")
        self.lua.execute("V.skip.scripts.OnClick()")
        self.assertEqual(self.lua.eval("NS.sale.stage"), "idle"); self.assertIn("skipped until you log out", self.lua.eval("(NS.postStatus and NS.postStatus.text or '') .. ' | ' .. (NS.sale and NS.sale.note or '')"))
        self.assertTrue(self.lua.eval("NS.SellList()[1].skipped")); self.assertIsNone(self.lua.eval("NS.SellList()[1].ticked")); self.assertIn("Indicator-Gray", self.lua.eval("R.cells[1].text"))
        self.assertIn("Posting 0 · Skipping 1", self.lua.eval("PLAIN(V.top.text)"))
        self.lua.execute("NS.sale = { stage = 'idle' }; NS.PrepareNext()"); self.assertEqual(self.lua.eval("NS.sale.stage"), "idle")            # not lined up again
        self.lua.execute("SAID = {}; NS.reminded = nil; NS.Remind()"); self.assertEqual(self.lua.eval("#SAID"), 0)                               # no reminders for it
        self.lua.execute("R.scripts.OnMouseUp(R, 'LeftButton')"); self.assertTrue(self.lua.eval("NS.SellList()[1].ticked")); self.assertEqual(self.lua.eval("NS.sale.id"), 14227)

    def test_lists_100_of_400_and_holds_the_rest(self):
        self.silk()
        r = self.lua.eval("NS.SellList()[1]")
        self.assertEqual((r.have, r.qty, r.paid, r.state, self.lua.eval("#NS.SellList()")), (400, 100, 4000, 1, 1))
        self.assertEqual(r.why, "Around its usual price. 100 for 8 hours (deposit 40s). Paid 40s, about 29s 34c profit each. Keeps 300 back.")
        self.prepare()
        self.assertEqual(self.posts(), [])                                              # preparing never posts
        self.lua.execute("NS.Post('100', '73s')")
        self.assertEqual(self.posts(), ["14227x100@7300/2"])
        self.lua.execute("NS.Post('100', '73s')")                                       # a second click does nothing
        self.assertEqual(len(self.posts()), 1)
        self.lua.execute("BAGS[1].stackCount = 100; fire('AUCTION_HOUSE_AUCTION_CREATED', 1)")
        r = self.lua.eval("NS.SellList()[1]")
        self.assertEqual((r.have, r.listed, r.qty, r.state), (300, 100, 0, 5)); self.assertIn("100 already listed. Holding 300 back.", r.why)
        self.assertEqual(self.log("P")[-1].split("|", 3)[3], "14227|Ironweb Spider Silk|100|7300|40")
        self.assertEqual(len(self.posts()), 1)

    def hold(self, who="Tester"): return (self.lua.eval("MarketTraderDB.hold['%s']" % who) or "").split("|")[3:]

    def test_who_holds_what(self):
        self.silk()
        self.lua.execute("""BANK = { { itemID = 13463, stackCount = 40 }, { itemID = 901, stackCount = 1, itemName = 'Hood, of: Doom' } }
            local slots, info = C_Container.GetContainerNumSlots, C_Container.GetContainerItemInfo
            C_Container.GetContainerNumSlots = function(b) if b == 6 then return #BANK end return slots(b) end
            C_Container.GetContainerItemInfo = function(b, s) if b == 6 then return BANK[s] end return info(b, s) end
            C_Item.GetItemCount = function(id, bank) return (id == 14227 and 400 or 0) + (bank and (id == 13463 and 40 or id == 901 and 1) or 0) end
            MarketTraderDB.owned.Tester = { '14227:100:7300', 0, T }; MarketTraderDB.hold.Alt = 'H|1|Alt|14227:60:Ironweb Spider Silk|||'
            MAIL = { { subject = 'hi', items = { 13463, 7 }, expires = T + 900000 } }; fire('MAIL_INBOX_UPDATE'); fire('BANKFRAME_OPENED'); fire('BANKFRAME_CLOSED')""")
        bags, bank, mail, up, skills = self.hold(); self.assertEqual(skills, "")
        self.assertEqual((bags, up), ("14227:400:Ironweb Spider Silk", "14227:100:Ironweb Spider Silk")); self.assertTrue(mail.startswith("13463:7:"))
        self.assertEqual(sorted(bank.split(",")), ["13463:40:Dreamfoil", "901:1:Hood  of  Doom"])
        self.lua.execute("LINES = {}; TIP({ AddDoubleLine = function(_, a, b) LINES[#LINES + 1] = a .. ': ' .. b end }, { id = 14227 })")
        self.assertEqual(self.lua.eval("LINES[1]"), "Held by: Tester 500, Alt 60")
        self.assertIn("H|1|Alt|", self.lua.eval("NS.Export()"))
        self.lua.execute("C_Item.GetItemCount = function() return 0 end; NS.Snapshot()"); self.assertEqual(self.hold()[1], "")       # taken out since

    def test_undercut_auctions_on_every_character(self):
        self.silk(); self.lua.execute("""SAID = {}; MarketTraderDB.owned = { Alt = { '13463:20:1500,13463:5:1500,13463:9:1000', 0, T - 3600 }, Old = { '13463:1:9999', 0, T - 90000 } }
            OWNED = { { itemKey = { itemID = 14227 }, quantity = 100, buyoutAmount = 7300, status = 0 }, { itemKey = { itemID = 901 }, quantity = 1, buyoutAmount = 5, status = 0, itemLink = '|h[Odd Hood]|h' } }
            fire('AUCTION_HOUSE_SHOW'); fire('OWNED_AUCTIONS_UPDATED'); fire('OWNED_AUCTIONS_UPDATED')""")
        rows = [(r.who, r.name, r.qty, r.price, r.under) for r in self.lua.eval("(NS.Auctions())").values()]
        self.assertEqual(rows, [("Alt", "Dreamfoil", 25, 1500, True), ("Alt", "Dreamfoil", 9, 1000, False), ("Tester", "Ironweb Spider Silk", 100, 7300, False), ("Tester", "Odd Hood", 1, 5, False)])
        self.assertEqual(list(self.lua.eval("SAID").values()), ["|cff8fd0aeMarket Trader|r: 1 of your auctions is undercut. Type /mkt and open Auctions."])

    def test_disenchant_is_recorded(self):
        self.silk(); self.lua.execute("""BAGS = { { itemID = 900, stackCount = 1, itemName = 'Gloves', isBound = true }, { itemID = 901, stackCount = 1, itemName = 'Hood' }, { itemID = 16204, stackCount = 3, itemName = 'Illusion Dust' } }
            fire('UNIT_SPELLCAST_START', 'player', 'g', 13262); fire('UNIT_SPELLCAST_SUCCEEDED', 'player', 'g', 13262); fire('BAG_UPDATE_DELAYED')
            BAGS = { { itemID = 901, stackCount = 1, itemName = 'Hood' }, { itemID = 16204, stackCount = 5, itemName = 'Illusion Dust' } }; fire('LOOT_CLOSED'); fire('BAG_UPDATE_DELAYED')
            fire('UNIT_SPELLCAST_START', 'player', 'g', 13262); fire('UNIT_SPELLCAST_INTERRUPTED', 'player', 'g', 13262); BAGS = {}; fire('LOOT_CLOSED')""")
        self.assertEqual([l.split("|", 3)[3] for l in self.log("D")], ["900|Gloves|1|16204:2:Illusion Dust"])

    MARKET = """MarketTrader_Data = { ts = T - 7200, house = 'H', cut = 5, utc = 0, demo = false, rules = { deal = 15, margin = 10, fee = .12 }, items = {
            [1] = { 'Dust', 1000, 1000, 100, 50, 'Moving', 0, false, 20, 0 }, [2] = { 'Hide', 500, 500, 900, 50, 'Moving', 0, false, 20, 0 }, [3] = { 'Gloves', 0, 0, 0, 0, 'Surplus', 0, false, 0, 0 },
            [4] = { 'Cloth', 300, 300, 40, 9, 'Surplus', 0, false, 20, 100 }, [5] = { 'Bar', 900, 1000, 10, 9, 'Moving', 0, false, 20, 0 }, [6] = { 'Thread', 0, 0, 0, 0, 'Vendor' } },
            chances = { { 'disenchant', 3, 1500, 2000, 10, 5000, 'w', 'Medium', { [2] = 1000, [6] = 500 }, 1 }, { 'trend', 5, 950, 1200, 4, 99, 'up', 'High' }, { 'deal', 2, 400, 500, 9, 99, 'old', 'Low' } } }
        C_Item.GetItemInfo = function(id) return 'n' end; PAGES, SENT, SEARCHES, READY = {}, 0, {}, true
        C_AuctionHouse.IsThrottledMessageSystemReady = function() return READY end
        C_AuctionHouse.SendBrowseQuery = function(q) SENT, QUERY = 1, q end; C_AuctionHouse.RequestMoreBrowseResults = function() SENT = SENT + 1 end
        C_AuctionHouse.HasFullBrowseResults = function() return SENT >= #PAGES end
        C_AuctionHouse.GetBrowseResults = function() local o = {}; for p = 1, math.min(SENT, #PAGES) do for _, r in ipairs(PAGES[p]) do o[#o + 1] = { itemKey = { itemID = r[1] }, minPrice = r[2], totalQuantity = r[3] } end end return o end
        BOOK = {}; C_AuctionHouse.SendSearchQuery = function(k) SEARCHES[#SEARCHES + 1] = k end
        C_AuctionHouse.GetNumCommoditySearchResults = function(id) return #(BOOK[id] or {}) end; C_AuctionHouse.GetCommoditySearchResultInfo = function(id, i) return { unitPrice = BOOK[id][i][1], quantity = BOOK[id][i][2] } end
        function answer() fire('AUCTION_HOUSE_BROWSE_RESULTS_UPDATED') end
        function finish() local k = 0; while NS.Scanning() and k < 99 do k = k + 1; fire('COMMODITY_SEARCH_RESULTS_UPDATED', SEARCHES[#SEARCHES]) end end
        fire('AUCTION_HOUSE_SHOW'); SAID = {} """

    def test_scan_refreshes_prices_and_chances(self):
        self.lua.execute(self.MARKET + """; MarketTraderDB.hold.Alt = 'H|1|Alt|77:5:Odd Gem|||'; MarketTraderDB.owned.Alt = { '1:5:750', 0, T }
            PAGES = { { { 1, 600, 300 }, { 2, 520, 90 } }, { { 4, 60, 90 }, { 5, 940, 6 }, { 77, 12345, 2 }, { 88, 5, 5 } } }
            BOOK = { [1] = { { 600, 5 }, { 700, 100 }, { 1000, 99 } }, [4] = { { 60, 30 } }, [5] = { { 940, 3 }, { 1000, 9 } } }
            NS.Scan(); answer(); answer(); answer(); finish()""")
        self.assertEqual(self.lua.eval("SENT"), 2); self.assertIn("scan done. 4 prices updated", self.lua.eval("SAID[1]")); self.assertIn("1 of your auctions undercut", self.lua.eval("SAID[1]"))
        self.assertEqual(sorted(self.lua.eval("SEARCHES").values()), [1, 4, 5])                     # only looks closer where it might pay
        self.assertEqual([self.lua.eval(f"NS.Item({i}).min") for i in (1, 2, 4, 5)], [600, 520, 60, 940]); self.assertEqual(self.lua.eval("NS.Item(3).listed"), 0)
        self.assertEqual((self.lua.eval("NS.PriceOf(77)"), self.lua.eval("NS.PriceOf(88)")), (12345, 0))
        rows = {(c[1], c[2]): (c[3], c[4], c[5], c[6]) for c in self.lua.eval("NS.Chances()").values()}
        # Dust: usual 1000, so 950 after the cut and 863 at most. A fifth of 100 sold = 20: 5 at 600 and 15 at 700 cost 13,500. 20 x 950 - 13,500.
        self.assertEqual(rows[("deal", 1)], (864, 1000, 20, 5500)); self.assertEqual(rows[("vendor", 4)], (99, 100, 30, 1200))
        self.assertEqual(rows[("trend", 5)][2:], (3, 3 * 1140 - 3 * 940)); self.assertNotIn(("deal", 2), rows)            # the old hide deal has gone
        self.assertEqual(list(self.lua.eval("PLAYED").values()), [878])                             # the chime, once
        self.assertNotIn(("disenchant", 3), rows)                                                                        # dust fell 40%, so it no longer pays
        self.lua.execute("MarketTrader_Data.ts = T + 60"); self.assertEqual(self.lua.eval("NS.Item(1).min"), 1000)        # a newer hourly file takes over

    def test_chances_fit_your_gold(self):
        self.lua.execute("""MarketTrader_Data.rules = { least = 5000 }; MarketTrader_Data.chances = { { 'deal', 13463, 400000, 500000, 50, 3700000, 'w', 'Low' }, { 'deal', 13463, 1000, 1500, 20, 9000, 'w', 'Low' },
            { 'disenchant', 5, 900000, 1, 9, 99999, 'w', 'Medium' }, { 'vendor', 99, 29, 30, 5, 9000, 'w', 'None' }, { 'deal', 1, 40000, 1, 50, 6000, 'w', 'Low' } }
            MarketTrader_Data.items[99][2] = 26; C_Item.GetItemInfo = function(id) return 'x', nil, 1, 1, 1, '', '', 20, '', 0, 25 end""")
        rows = lambda: [(c[1], c[3], c[5], c[6]) for c in self.lua.eval("NS.Shown()").values()]
        # 50g in hand: 12g 50s each at most. One at 40g is the least you can buy; 90g is out of reach; the vendor really pays 25c, not 30c; 3 of 50 isn't worth a click.
        self.assertEqual(rows(), [("deal", 400000, 1, 74000), ("deal", 1000, 20, 9000)])
        self.lua.execute("MONEY = 100000000"); self.assertEqual(rows()[0], ("deal", 400000, 50, 3700000))
        self.lua.execute("MONEY = 0; MarketTraderDB.ui.fit = false"); self.assertEqual(len(rows()), 4)

    def test_only_crafts_your_characters_can_make(self):
        self.lua.execute("""MONEY = 10 ^ 9; MarketTrader_Data.chances = { { 'craft', 13463, 1000, 1500, 20, 9000, 'Tailoring: x', 'Medium', { [99] = 5 }, 0, 'tailoring' }, { 'craft', 13463, 1000, 1500, 20, 8000, 'Cooking: x', 'Medium', { [99] = 5 }, 0, 'cooking' },
            { 'disenchant', 13463, 1000, 1500, 20, 7000, 'Tailoring: x', 'Medium', { [99] = 5 }, 16204, 'tailoring' }, { 'deal', 13463, 1000, 1500, 20, 6000, 'w', 'Low' } }
            function shown() local t = {}; for _, c in ipairs(NS.Shown()) do t[#t + 1] = c[6] end return table.concat(t, ',') end""")
        self.assertEqual(self.lua.eval("shown()"), "9000,8000,7000,6000")                                        # nothing known yet, so nothing hidden
        self.lua.execute("""PROF = { [1] = { 'Schneiderei', 'i', 300, 300, 1, 1, 197 }, [5] = { 'Angeln', 'i', 75, 300, 1, 1, 356 } }
            function GetProfessions() return 1, nil, nil, 5, nil end; function GetProfessionInfo(i) return unpack(PROF[i]) end; fire('SKILL_LINES_CHANGED')""")
        self.assertEqual(self.lua.eval("shown()"), "9000,6000")                                                   # tailor, but no cook and nobody to disenchant
        self.lua.execute("MarketTraderDB.prof.Alt = { enchanting = 225 }"); self.assertEqual(self.lua.eval("shown()"), "9000,7000,6000")
        self.lua.execute("NS.Snapshot(); fire('PLAYER_LOGOUT')"); self.assertEqual(self.lua.eval("MarketTraderDB.hold.Tester:match('[^|]*$')"), "tailoring:300")
        self.lua.execute("MarketTraderDB.ui.mine = false"); self.assertEqual(self.lua.eval("shown()"), "9000,8000,7000,6000")
        self.lua.execute("MarketTraderDB.ui.mine = true; NS.OpenTab('Trades'); MarketTraderFrame.Trades.kind.scripts.OnClick(); click('Tailoring (2)')"); self.assertEqual(self.lua.eval("MarketTraderFrame.Trades.kind.text"), "Kind: Tailoring")

    WINDOW = """function GetProfessions() return 1 end; function GetProfessionInfo() return 'Tailoring', 'i', 260, 300, 1, 1, 197 end
        LIST = { [501] = { 13463, true }, [502] = { 99, false, "|cFFFFD200Vendor:|r Nergal|n|cFFFFD200Zone:|r Un'Goro Crater|n|cFFFFD200Cost:|r 1|TInterface\\\\MoneyFrame\\\\UI-GoldIcon:0|t 60|TInterface\\\\MoneyFrame\\\\UI-SilverIcon:0|t" }, [503] = { 0, true } }
        C_TradeSkillUI = { IsTradeSkillReady = function() return true end, IsTradeSkillLinked = function() return LINKED end, GetBaseProfessionInfo = function() return { professionID = 197 } end,
            GetAllRecipeIDs = function() return { 501, 502, 503 } end, GetRecipeInfo = function(id) return { learned = LIST[id][2] } end, GetRecipeSchematic = function(id) return { outputItemID = LIST[id][1] } end, GetRecipeSourceText = function(id) return LIST[id][3] end }
        fire('SKILL_LINES_CHANGED'); SAID = {} """

    def test_reads_known_recipes_and_where_the_rest_come_from(self):
        self.lua.execute(self.WINDOW + "; fire('TRADE_SKILL_SHOW'); fire('TRADE_SKILL_LIST_UPDATE')")
        self.assertEqual(self.lua.eval("MarketTraderDB.known['Tester/tailoring']").split("|")[2:], ["Tester", "tailoring", "13463"])
        self.assertEqual(self.lua.eval("NS.SourceOf(99)"), "Vendor: Nergal. Zone: Un'Goro Crater. Cost: 1g 60s")
        self.assertEqual(list(self.lua.eval("SAID").values()), ["|cff8fd0aeMarket Trader|r: Tester knows 1 tailoring recipes. Crafts are now matched to them."])
        out = self.lua.eval("NS.Export()"); self.assertIn("|Tester|tailoring|13463", out); self.assertIn("|tailoring|99~Vendor: Nergal", out)
        state = lambda i, skill: self.lua.eval(f"table.concat({{ NS.RecipeState('tailoring', {i}, {skill}) }}, ',')")
        self.assertEqual((state(13463, 300), state(99, 250), state(99, 300)), ("known,Tester", "learn,Tester", "skill,Tester,260"))
        self.lua.execute("MarketTraderDB.prof.Alt = { tailoring = 300 }"); self.assertEqual(state(99, 300), "unread,Alt")

    def test_somebody_elses_window_is_ignored(self):
        self.lua.execute(self.WINDOW + "; LINKED = true; fire('TRADE_SKILL_SHOW')"); self.assertIsNone(self.lua.eval("MarketTraderDB.known['Tester/tailoring']"))

    def test_recipe_filter_in_the_chances_list(self):
        self.lua.execute(self.WINDOW + """; MONEY = 10 ^ 9; local function c(id, skill, from) return { 'craft', id, 1000, 1500, 20, 9000 + id, 'Tailoring: pays.', 'Medium', { [99] = 5 }, 0, 'tailoring', skill, from } end
            MarketTrader_Data.chances = { c(13463, 200, 'Trainer'), c(99, 250, 'Drop'), c(8925, 300, 'Trainer'), { 'deal', 13463, 1000, 1500, 20, 6000, 'w', 'Low' } }
            function shown() local t = {}; for _, c in ipairs(NS.Shown()) do t[#t + 1] = c[1] .. c[2] end table.sort(t); return table.concat(t, ',') end
            function why(id) for _, r in ipairs(MarketTraderFrame.Trades.table.rows) do if r:IsVisible() and r.x.id == id and not r.x.can then return r.x.why end end end; NS.OpenTab('Trades')""")
        self.assertEqual(self.lua.eval("shown()"), "craft13463,craft8925,craft99,deal13463"); self.assertIn("Open Tester's Tailoring window", self.lua.eval("why(99)"))       # not checked yet
        self.lua.execute("fire('TRADE_SKILL_SHOW')"); self.assertEqual(self.lua.eval("shown()"), "craft13463,deal13463"); self.assertIn("Tester knows this. Profit about", self.lua.eval("why(13463)"))
        self.lua.execute("click('Crafts: '); click('Recipes I can learn')"); self.assertEqual(self.lua.eval("shown()"), "craft99,deal13463")
        self.assertIn("Tester can learn it: Vendor: Nergal. Zone: Un'Goro Crater. Cost: 1g 60s. Profit about", self.lua.eval("why(99)"))
        self.lua.execute("click('Crafts: '); click('Every recipe')"); self.assertIn("Needs skill 300, Tester has 260.", self.lua.eval("why(8925)"))

    def test_craft_follows_its_ingredients(self):
        self.lua.execute(self.MARKET + "; PAGES = { { { 1, 1000, 300 }, { 2, 400, 90 }, { 4, 300, 1 }, { 5, 940, 1 } } }; NS.Scan(); answer(); finish()")
        c = [c for c in self.lua.eval("NS.Chances()").values() if c[1] == "disenchant"][0]; self.assertEqual((c[3], c[4], c[6]), (1300, 2000, 7000))       # hides down a fifth, thread the same

    def test_scan_stops_safely(self):
        def said(code): self.lua.execute("NS.lastScan = 0; SAID = {}; LATE = {}; " + code); self.assertIsNone(self.lua.eval("MarketTraderDB.scan")); self.assertFalse(self.lua.eval("NS.Scanning()")); return self.lua.eval("SAID[1]")
        self.lua.execute(self.MARKET + "; GOOD = { { { 1, 1000, 1 } }, { { 2, 500, 1 } } }; PAGES = GOOD")
        self.assertIn("you searched", said("NS.Scan(); answer(); PAGES = { {}, {} }; SENT = 1; answer()"))
        self.assertIn("didn't answer", said("PAGES = GOOD; NS.Scan(); LATE[1]()"))
        self.assertIn("couldn't send", said("NS.Scan(); fire('AUCTION_HOUSE_BROWSE_FAILURE')"))
        self.assertIn("scan stopped", said("NS.Scan(); NS.Scan()"))
        self.assertIn("closed the auction house", said("NS.Scan(); fire('AUCTION_HOUSE_CLOSED')"))
        self.assertIn("open the auction house", said("NS.Scan()"))
        self.assertIn("neutral", said("fire('AUCTION_HOUSE_SHOW'); GetSubZoneText = function() return 'Booty Bay' end; SAID = {}; NS.Scan()"))
        self.lua.execute("GetSubZoneText = nil; for i = 100, 120 do MarketTrader_Data.items[i] = { 'x', 5, 5, 5, 5, 'Moving', 0 } end")
        self.assertIn("doesn't look like your own", said("PAGES = { { { 1, 1000, 1 } } }; NS.Scan(); answer()"))
        self.lua.execute("SAID = {}; NS.Scan(); NS.Scan()"); self.assertIn("scan again in", self.lua.eval("SAID[1]"))

    def test_a_silent_item_is_skipped(self):
        self.lua.execute(self.MARKET + "; PAGES = { { { 1, 600, 300 }, { 2, 500, 1 }, { 5, 940, 6 }, { 4, 300, 1 } } }; BOOK = { [1] = { { 600, 5 }, { 700, 100 } } }; NS.Scan(); answer(); while NS.Scanning() do table.remove(LATE)() end")
        self.assertEqual(self.lua.eval("NS.Item(1).min"), 600)

    def test_advice_for_items_without_history(self):
        self.lua.execute("local m = {}; for h = 1, 24 do m[h] = 1000 end; m[21] = 1100; MarketTrader_Data.market = m; MarketTrader_Data.utc = 0; T = 1797379200 + 10 * 3600; function adv(usual, days, curve) return table.concat({ NS.Advice({ usual = usual, trend = 0, days = days, curve = curve }, 1000) }, '|') end")
        self.assertEqual(self.lua.eval("adv(0, 0)"), "3|The whole market is usually 10% higher around 20:00.")
        self.lua.execute("T = T + 10 * 3600"); self.assertEqual(self.lua.eval("adv(0, 0)"), "1|Too new to know its usual price. A good time of day to sell.")
        self.assertEqual(self.lua.eval("adv(1000, 20)"), "1|Around its usual price, and that hardly changes through the day.")
        self.lua.execute("MarketTrader_Data.market = nil"); self.assertEqual(self.lua.eval("adv(0, 3)"), "1|Too new to know its usual price.")

    def test_waits_for_the_right_hour(self):
        self.silk()                                                                     # the game clock starts at midnight
        curve = "{" + ",".join("1100" if h in (19, 20, 21) else "980" for h in range(24)) + "}"
        self.lua.execute("MarketTrader_Data.items[14227][8] = %s" % curve)
        r = self.lua.eval("NS.SellList()[1]"); self.assertEqual((r.state, r.why), (3, "Usually 12% higher around 19:00."))
        self.prepare(); self.assertIn("Wait: Usually 12% higher around 19:00.", self.lua.eval("(NS.postStatus and NS.postStatus.text or '') .. ' | ' .. (NS.sale and NS.sale.note or '')"))
        self.lua.execute("T = T + 19 * 3600"); r = self.lua.eval("NS.SellList()[1]")
        self.assertEqual(r.state, 1); self.assertIn("A good time of day", r.why)
        self.lua.execute("T = T - 3600; MarketTrader_Data.utc = 3600"); self.assertEqual(self.lua.eval("NS.SellList()[1].state"), 1)      # summer time

    def test_holds_when_well_under_average(self):
        self.silk(); self.lua.execute("MarketTrader_Data.items[14227][3] = 8600")
        r = self.lua.eval("NS.SellList()[1]"); self.assertEqual((r.state, r.why), (4, "15% under its usual 86s. Keep it for now."))
        self.lua.execute("MarketTrader_Data.items[14227][7] = -20"); self.assertIn("a gamble", self.lua.eval("NS.SellList()[1].why"))
        self.lua.execute("MarketTrader_Data.items[14227][3] = 6000"); r = self.lua.eval("NS.SellList()[1]")
        self.assertEqual(r.state, 1); self.assertIn("22% over its usual price", r.why)

    def test_listing_period_follows_how_fast_it_sells(self):
        self.silk()
        for sold, qty, want in ((2400, 100, 1), (900, 100, 2), (200, 100, 3), (0, 100, 2)):
            self.lua.execute("MarketTrader_Data.items[14227][4] = %d" % sold); self.assertEqual(self.lua.eval("(NS.Period(NS.Item(14227), %d))" % qty), want)
        self.lua.execute("MarketTrader_Data.items[14227][4] = 200"); self.prepare()
        self.assertIn("List 100 for 8 hours, deposit 40c: that many of yours would have sold within 8 hours 9 times in 10 when the price was like this. 300 more to list after that.", self.lua.eval("(NS.postStatus and NS.postStatus.text or '') .. ' | ' .. (NS.sale and NS.sale.note or '')"))
        self.lua.execute("NS.Post(tostring(NS.sale.qty), '73s')"); self.assertEqual(self.posts(), ["14227x100@7300/2"])           # the batch table says 100 sell within 8 hours 9 times in 10
        # Without a batch table it's a rough guess from sales: a quarter of what sells in 2 hours, so 4 of 200 a day.
        self.lua.execute("MarketTrader_Data.lots = nil; POSTS = {}; fire('AUCTION_HOUSE_AUCTION_CREATED', 1); MarketTraderDB.owned = {}"); self.prepare(); self.assertIn("a rough guess from how many sell a day", self.lua.eval("(NS.postStatus and NS.postStatus.text or '') .. ' | ' .. (NS.sale and NS.sale.note or '')"))
        self.lua.execute("NS.Post(tostring(NS.sale.qty), '73s')"); self.assertEqual(self.posts()[-1], "14227x4@7300/1")

    def test_bank_goods_and_mailbox_reminder(self):
        self.silk(); self.lua.execute("""BAGS = {}; C_Item.GetItemCount = function(id, bank) return id == 14227 and bank and 400 or 0 end""")
        r = self.lua.eval("NS.SellList()[1]"); self.assertEqual((r.state, r.have, r.bank), (2, 400, True))
        self.lua.execute("NS.Prepare(NS.SellList()[1])"); self.assertIn("will come out when you open your bank", self.lua.eval("(NS.postStatus and NS.postStatus.text or '') .. ' | ' .. (NS.sale and NS.sale.note or '')"))
        self.lua.execute("NS.ClearPulls(); SAID = {}; fire('MAIL_SHOW'); fire('BANKFRAME_OPENED')")
        self.assertEqual(list(self.lua.eval("SAID").values()), ["|cff8fd0aeMarket Trader|r: good to list now: Ironweb Spider Silk x400 (bank)."])

    def test_topping_up_keeps_the_batch_size(self):
        self.silk(); self.lua.execute("MarketTraderDB.owned.Tester = { '14227:60:7300', 0 }"); self.prepare()
        self.lua.execute("NS.Post(tostring(NS.sale.qty), '73s'); fire('AUCTION_HOUSE_AUCTION_CREATED', 1)")
        self.assertEqual(self.posts(), ["14227x40@7300/2"]); self.assertEqual(self.lua.eval("NS.Batch(14227)"), 100)

    def test_a_chosen_batch_size_is_remembered(self):
        self.silk(); self.prepare(); self.lua.execute("NS.Post('50', '73s'); fire('AUCTION_HOUSE_AUCTION_CREATED', 1)")
        self.assertEqual(self.lua.eval("NS.Batch(14227)"), 50)

    def test_sold_and_returned_goods_stop_counting_as_listed(self):
        self.silk(); self.lua.execute("""MarketTraderDB.owned.Tester = { '14227:100:7300,13463:8:900', 0 }
            MAIL = { { kind = 'seller', name = 'Ironweb Spider Silk', money = 693500, deposit = 0, cut = 36500, count = 100, expires = T + 2592000 },
                     { subject = 'Auction expired: Dreamfoil', items = { 13463, 5 }, expires = T + 2592000 } }; fire('MAIL_INBOX_UPDATE'); fire('MAIL_INBOX_UPDATE')""")
        self.assertEqual(self.lua.eval("MarketTraderDB.owned.Tester[1]"), "13463:3:900")
        self.assertEqual(self.lua.eval("NS.SellList()[1].qty"), 100)                    # the next batch is ready

    def test_sale_already_waiting_is_not_counted_twice(self):
        self.lua.execute("""MarketTraderDB.owned.Tester = { '13463:5:1000', 9540 + 460 }
            MAIL = { { kind = 'seller', name = 'Dreamfoil', money = 9540, deposit = 40, cut = 500, count = 10, expires = T + 2592000 } }; fire('MAIL_INBOX_UPDATE')""")
        self.assertEqual((self.lua.eval("MarketTraderDB.owned.Tester[1]"), self.lua.eval("MarketTraderDB.owned.Tester[2]")), ("13463:5:1000", 0))

    def test_big_purchase_in_two_letters(self):
        self.lua.execute("""C_AuctionHouse.StartCommoditiesPurchase(13463, 300); fire('COMMODITY_PRICE_UPDATED', 100, 30000); fire('COMMODITY_PURCHASE_SUCCEEDED')
            MAIL = { { kind = 'buyer', name = 'Dreamfoil', bid = 1, count = 200, items = { 13463, 200 }, expires = T + 2592000 }, { kind = 'buyer', name = 'Dreamfoil', bid = 1, count = 100, items = { 13463, 100 }, expires = T + 2592000 } }; fire('MAIL_INBOX_UPDATE')""")
        self.assertEqual([l.split("|")[6] for l in self.log("B")], ["20000", "10000"]); self.assertEqual(self.lua.eval("#MarketTraderDB.transit"), 0)

    # Your real case: one letter of 65 Elemental Fire for 14g 28s 99c, emptied a stack at a time. One purchase, not four.
    def test_a_letter_emptied_stack_by_stack_is_one_purchase(self):
        for left in (65, 45, 25, 5):
            self.lua.execute(f"MAIL = {{ {{ kind = 'buyer', name = 'Dreamfoil', bid = 142899, items = {{ 13463, {left} }}, expires = T + 2592000 }} }}; fire('MAIL_INBOX_UPDATE')")
        self.assertEqual(self.log("B"), [self.log("B")[0]]); self.assertEqual(self.log("B")[0].split("|")[5:7], ["65", "142899"])
        # Two different letters at the same price are still two purchases.
        self.lua.execute("MAIL = { { kind = 'buyer', name = 'Dreamfoil', bid = 30000, items = { 13463, 20 }, expires = T + 2592000 }, { kind = 'buyer', name = 'Dreamfoil', bid = 30000, items = { 13463, 20 }, expires = T + 2592000 } }; fire('MAIL_INBOX_UPDATE')")
        self.assertEqual(len(self.log("B")), 3)
        # The chat line gives the real total, however you bought it.
        self.lua.execute("fire('CHAT_MSG_SYSTEM', 'You won an auction for [Dreamfoil]x65 for 14g 28s 99c')")
        self.assertEqual((self.lua.eval("MarketTraderDB.transit[1].qty"), self.lua.eval("MarketTraderDB.transit[1].paid")), (65, 142899))

    def test_old_rereadings_are_repaired_once_and_can_be_undone(self):
        self.lua.execute("""MarketTraderDB.repaired123 = nil
            MarketTraderDB.log = { 'B|1797725843|Zug|7068|Elemental Fire|65|66346|deal|3297|0', 'B|1797725844|Zug|7068|Elemental Fire|45|45932|deal|3297|0',
                'B|1797725845|Zug|7068|Elemental Fire|25|25518|deal|3297|0', 'B|1797725846|Zug|7068|Elemental Fire|5|5104|deal|3297|0',
                'B|1797726000|Zug|13463|Dreamfoil|20|30000|deal|0|0', 'B|1797726005|Zug|13463|Dreamfoil|20|30000|deal|0|0',
                'X|1797726100|Zug|13467|Icecap|20', 'X|1797726102|Zug|13467|Icecap|12' }
            MarketTraderDB.repairBackup = { { 1, 'B|1797725843|Zug|7068|Elemental Fire|65|142899|deal|3297|0' }, { 2, 'B|1797725844|Zug|7068|Elemental Fire|45|142899|deal|3297|0' },
                { 3, 'B|1797725845|Zug|7068|Elemental Fire|25|142899|deal|3297|0' }, { 4, 'B|1797725846|Zug|7068|Elemental Fire|5|142899|deal|3297|0' } }
            REMOVED = NS.RepairPurchases()""")
        self.assertEqual(self.lua.eval("REMOVED"), 4)
        self.assertEqual([l.split("|")[3] + ":" + l.split("|")[5] + ":" + l.split("|")[6] for l in self.log("B")], ["7068:65:142899", "13463:20:30000", "13463:20:30000"])   # two real buys of 20 stay
        self.assertEqual(len(self.log("X")), 1); self.assertEqual(self.lua.eval("(NS.RepairPurchases())"), 0)
        self.lua.execute("table.insert(MarketTraderDB.log, 'B|1797800000|Zug|13463|Dreamfoil|5|1000|deal|0|0')")
        self.assertIn("as they were", self.lua.eval("NS.UndoRepair()")); self.assertEqual(len(self.log("B")), 7)                    # back, and the new one kept

    # Choices: Suggested is filled in; an investment also gets Most profit, Quick profit and, when it's different, Fastest.
    def test_listing_choices(self):
        self.silk(); self.lua.execute("LIVE = { { unitPrice = 7300, quantity = 300 }, { unitPrice = 8000, quantity = 20 } }"); self.prepare()
        keys = lambda: [c["key"] for c in self.lua.eval("NS.sale.choices").values()]
        self.assertEqual(keys()[0], "usual"); self.assertIn("most", keys()); self.assertIn("quick", keys())
        self.assertEqual(self.lua.eval("NS.sale.pick"), "usual"); self.assertEqual(self.lua.eval("NS.sale.price"), 7299)
        self.lua.execute("NS.Choose('most')"); self.assertEqual((self.lua.eval("NS.sale.price"), self.lua.eval("NS.sale.duration")), (7999, 3))
        self.lua.execute("NS.Refresh()"); self.assertEqual(self.lua.eval("MarketTraderFrame.Sell.detail.price.text"), "79s 99c")
        self.lua.execute("MarketTraderFrame.Sell.detail.choice[1].scripts.OnClick()"); self.assertEqual(self.lua.eval("NS.sale.price"), 7299)          # back to Suggested
        self.assertTrue(all(c["price"] >= 4000 * 1.05 / .95 for c in self.lua.eval("NS.sale.choices").values() if c["key"] == "quick"))
        # A loss is shown as one: Fastest under what you paid.
        self.silk(log="B|1797379000|Tester|14227|Ironweb Spider Silk|400|4000000|"); self.lua.execute("LIVE = { { unitPrice = 7300, quantity = 300 } }"); self.prepare()
        fast = [c for c in self.lua.eval("NS.sale.choices").values() if c["key"] == "fast"]
        self.assertTrue(fast and fast[0]["profit"] < 0)

    # 70: a key press posts the prepared listing, the same as clicking Post; another skips it.
    def test_keys_post_and_skip(self):
        self.silk(); self.prepare(); self.lua.execute("NS.sale.armed = true; NS.Refresh(); MarketTrader_PostKey()"); self.assertEqual(self.posts(), ["14227x100@7299/2"])
        self.lua.execute("BAGS = { { itemID = 14227, stackCount = 100 }, { itemID = 13463, stackCount = 5 } }; NS.ShowSale(); NS.sale = nil; NS.Prepare(NS.SellList()[1]); MarketTrader_SkipKey()")
        self.assertTrue(self.lua.eval("NS.sessionSkip[14227] or NS.sessionSkip[13463]"))
        self.lua.execute("fire('AUCTION_HOUSE_CLOSED'); SAID = {}; MarketTrader_PostKey()"); self.assertEqual(len(self.posts()), 1); self.assertIn("open the auction house first", self.lua.eval("SAID[1]"))

    # 71: the Mail panel puts the gold first, and one click takes it from every letter.
    def test_mail_gold_first(self):
        self.lua.execute("""TAKEN = {}; function TakeInboxMoney(i) TAKEN[#TAKEN + 1] = i end
            MAIL = { { subject = 'Sold', money = 120000, expires = T + 86400 * 20 }, { subject = 'x', items = { 13463, 5 }, expires = T + 86400 * 20 }, { subject = 'Outbid', money = 5000, expires = T + 86400 * 20 } }
            fire('MAIL_SHOW'); fire('MAIL_INBOX_UPDATE'); P = NS.MailPlan()""")
        self.assertEqual((self.lua.eval("P.gold"), self.lua.eval("P.goldTotal")), (2, 125000))
        self.assertTrue(self.lua.eval("MarketTraderMailFrame and MarketTraderMailFrame:IsShown() or NS.IsOpen('mail')"))
        self.assertEqual(self.lua.eval("NS.TakeGold()"), "Taking 12g 50s from 2 letters."); self.assertEqual(list(self.lua.eval("TAKEN").values()), [3, 1])      # last first, so the numbers don't shift

    # 77: listing more than usually sells in the listing time, across your characters, is pointed out first.
    def test_warns_before_over_listing(self):
        self.silk(); self.lua.execute("MarketTraderDB.owned = { Alt = { '14227:300:7400', 0, T - 60 } }"); self.prepare()
        self.lua.execute("V = MarketTraderFrame.Sell; NS.sale.qty = 100; NS.Refresh()")
        self.assertIn("That makes 400 listed across your characters (300 already)", self.lua.eval("V.detail.note.text"))
        self.lua.execute("MarketTraderDB.owned = {}; NS.sale.qty = 5; NS.Refresh()"); self.assertNotIn("listed across", self.lua.eval("V.detail.note.text"))

    # A lone listing far above the usual price is no reason to suggest it: buyers don't pay ten times the going rate.
    def test_higher_price_stays_near_what_sells(self):
        self.silk(log="X|1|Tester|0|x"); self.lua.execute("LIVE = { { unitPrice = 7300, quantity = 30 }, { unitPrice = 103900, quantity = 5 } }"); self.prepare()
        self.assertTrue(all(c["price"] <= 7000 * 1.3 for c in self.lua.eval("NS.sale.choices").values()), [(c["key"], c["price"]) for c in self.lua.eval("NS.sale.choices").values()])
        self.assertLess(self.lua.eval("NS.SellChance(14227, 103899, 100, 24, { { 7300, 30 } })"), .1)

    # Just listed: the bags take a moment to catch up, so the same goods aren't offered again, and a post can't ask for more than is left.
    def test_just_listed_goods_are_not_offered_again(self):
        self.silk(); self.lua.execute("BAGS = { { itemID = 14227, stackCount = 100 } }; MarketTraderDB.batch[14227] = 200"); self.prepare()
        self.lua.execute("NS.Post('100', '73s')"); self.assertEqual(self.posts(), ["14227x100@7300/2"])
        self.lua.execute("fire('AUCTION_HOUSE_AUCTION_CREATED', 1)")                      # the bags still show 100
        self.assertEqual([r.id for r in self.lua.eval("NS.SellList()").values()], []); self.assertEqual(self.lua.eval("NS.sale.stage"), "idle")
        self.lua.execute("BAGS = { { itemID = 14227, stackCount = 30 } }; NS.SellList()"); self.assertIsNone(self.lua.eval("NS.pendingPost[14227]"))   # caught up
        self.prepare(); self.lua.execute("BAGS[1].stackCount = 10; C_AuctionHouse.GetAvailablePostCount = function() return 100 end; NS.Post('30', '73s')")
        self.assertEqual(len(self.posts()), 1); self.assertIn("Only 10 Ironweb Spider Silk left", self.lua.eval("(NS.postStatus and NS.postStatus.text or '') .. ' | ' .. (NS.sale and NS.sale.note or '')"))
        self.lua.execute("BAGS = {}; fire('BAG_UPDATE_DELAYED')"); self.assertIsNone(self.lua.eval("NS.sale"))

    # Reliability: never the last item's figures, a refused listing says why, no answer means back to ready, and Skip moves on.
    def test_listing_is_reliable(self):
        self.silk(); self.lua.execute("BAGS[3] = { itemID = 13463, stackCount = 5 }; MarketTrader_Data.items[13463][2] = 2000"); self.prepare()
        self.assertEqual(self.lua.eval("PLAIN(MarketTraderFrame.Sell.detail.values[1].text)"), "72s 99c")
        self.lua.execute("NS.Prepare(NS.SellList()[2])"); self.assertNotIn("72s 99c", self.lua.eval("PLAIN(MarketTraderFrame.Sell.detail.values[1].text)"))
        self.assertIn("checking", self.lua.eval("MarketTraderFrame.Sell.detail.name.text")); self.assertFalse(self.lua.eval("MarketTraderFrame.Sell.post.enabled"))
        self.lua.execute("fire('COMMODITY_SEARCH_RESULTS_UPDATED', 14227)"); self.assertEqual(self.lua.eval("NS.sale.stage"), "checking")      # an answer for another item
        self.prepare(); self.lua.execute("NS.Post(tostring(NS.sale.qty), '73s')"); self.assertEqual(self.lua.eval("NS.sale.stage"), "posting")
        self.lua.execute("fire('UI_ERROR_MESSAGE', 0, 'Not enough money for the deposit.')")
        self.assertEqual(self.lua.eval("NS.sale.stage"), "ready"); self.assertIn("Not listed: Not enough money for the deposit", self.lua.eval("(NS.postStatus and NS.postStatus.text or '') .. ' | ' .. (NS.sale and NS.sale.note or '')"))
        self.lua.execute("NS.Post(tostring(NS.sale.qty), '73s'); LATE[#LATE]()")
        self.assertEqual(self.lua.eval("NS.sale.stage"), "ready"); self.assertIn("didn't answer", self.lua.eval("(NS.postStatus and NS.postStatus.text or '') .. ' | ' .. (NS.sale and NS.sale.note or '')"))
        self.lua.execute("MarketTraderFrame.Sell.skip.scripts.OnClick()"); self.assertTrue(self.lua.eval("NS.Skipped(14227)"))
        trace = " ".join(self.lua.eval("MarketTraderDB.trace").values())
        for bit in ("prepare Ironweb Spider Silk", "search", "post Ironweb Spider Silk", "error Not enough money", "skip Ironweb Spider Silk"): self.assertIn(bit, trace)

    def test_list_from_a_trade(self):
        self.silk()
        self.lua.execute("""MarketTrader_Data.timed = { { 1, 14227, 7400, 7300, 8600, 100, 90, 0, 0, 80 } }; HAVE = { [14227] = 400 }; MarketTraderDB.trade.kind = 'timed'
            NS.Open('main'); click('Trades'); P = MarketTraderFrame.Trades; R = P.table.rows[1]""")
        self.assertEqual(self.lua.eval("R.buttons[3].label and R.buttons[3].label.text or R.buttons[3].text"), "List")
        self.lua.execute("R.buttons[3].scripts.OnClick(); fire('COMMODITY_SEARCH_RESULTS_UPDATED', 14227)")
        self.assertIn("ready in the Sell page at 86s", self.lua.eval("P.note.text"))
        self.assertEqual((self.lua.eval("NS.sale.price"), self.lua.eval("NS.sale.duration")), (8600, 3)); self.assertIn("The trade's price, 86s, for 24 hours.", self.lua.eval("(NS.postStatus and NS.postStatus.text or '') .. ' | ' .. (NS.sale and NS.sale.note or '')"))
        self.assertEqual(self.lua.eval("#POSTS"), 0)                                            # still waits for your Post click

    def test_unanswered_live_check_does_not_get_stuck(self):
        self.silk(); self.lua.execute("NS.Prepare(NS.SellList()[1]); LATE[#LATE]()"); self.assertEqual(self.lua.eval("NS.sale.stage"), "checking")      # asked again once
        self.lua.execute("LATE[#LATE]()"); self.assertEqual(self.lua.eval("NS.sale.stage"), "ready"); self.assertIn("No live price: this is the last update's price.", self.lua.eval("(NS.postStatus and NS.postStatus.text or '') .. ' | ' .. (NS.sale and NS.sale.note or '')"))
        self.prepare(); self.lua.execute("LATE[#LATE]()"); self.assertIn("Goes just below the cheapest listing (theirs at 73s).", self.lua.eval("(NS.postStatus and NS.postStatus.text or '') .. ' | ' .. (NS.sale and NS.sale.note or '')"))
        self.assertFalse(self.lua.eval("NS.SearchBusy()"))

    def test_bank_stock_is_mentioned_beside_bag_stock(self):
        self.silk(); self.lua.execute("C_Item.GetItemCount = function(id, bank) return bank and 700 or 400 end")
        self.assertIn("300 more in your bank.", self.lua.eval("NS.SellList()[1].why"))

    def test_price_rule(self):                                                          # the same cases run against the dashboard in test_plan.js
        with open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "pricing.json"), encoding="utf-8") as f: cases = json.load(f)
        for c in cases:
            levels = "{" + ",".join("{%d,%d}" % tuple(l) for l in c["levels"]) + "}"
            r = self.lua.eval("NS.PostPrice(%s, %s, %s, %s)" % (levels, "nil" if c["rate"] is None else c["rate"], c["usual"], "true" if c.get("below") else "false"))
            got = dict(price=r.price, base=r.base, skip=r.skip, most=r.most, wait=bool(r.wait), gain=r.buy and r.buy.gain)
            self.assertEqual(got, {**dict(skip=0, most=None, wait=False, gain=None), **c["want"]}, c["name"])
        self.lua.execute("C_AuctionHouse.SupportsCopperValues = function() return false end")
        self.assertEqual(self.lua.eval("NS.PostPrice({ { 5000, 1 } }, nil, 0).price"), 4900)                     # silver steps where the game wants them

    def test_posting_explains_itself_and_the_tick_box_overrides(self):
        self.silk(); self.lua.execute("LIVE = { { unitPrice = 5000, quantity = 4 }, { unitPrice = 7300, quantity = 300 } }"); self.prepare()
        self.assertEqual(self.lua.eval("NS.sale.price"), 7299); self.assertIn("Skips 4 cheaper units, which should sell in under an hour. This goes just below the next block at 73s.", self.lua.eval("(NS.postStatus and NS.postStatus.text or '') .. ' | ' .. (NS.sale and NS.sale.note or '')"))
        self.lua.execute("click_tick('Post below the cheapest', true)"); self.assertEqual(self.lua.eval("NS.sale.price"), 4999); self.assertEqual(self.lua.eval("MarketTraderFrame.Sell.detail.price.text"), "49s 99c")
        self.lua.execute("click_tick('Post below the cheapest', false)"); self.assertEqual(self.lua.eval("NS.sale.price"), 7299)
        # 300 at 50s of something selling 100 a day, usually 70s: too many to skip, and too cheap to join.
        self.lua.execute("MarketTrader_Data.items[14227][4] = 100; LIVE = { { unitPrice = 5000, quantity = 300 }, { unitPrice = 7300, quantity = 300 } }"); self.prepare()
        n = self.lua.eval("(NS.postStatus and NS.postStatus.text or '') .. ' | ' .. (NS.sale and NS.sale.note or '')"); self.assertIn("300 at 50s are too many to skip, and that is 29% under usual. They would take about 3 days to sell. Better to hold.", n)
        self.assertEqual((self.lua.eval("NS.sale.price"), self.lua.eval("NS.sale.qty")), (4999, 100)); self.assertNotIn("Or buy", n); self.assertEqual(self.lua.eval("NS.SellList()[1].state"), 4)
        self.lua.execute("MONEY = 2000000"); self.prepare(); self.assertIn("Or buy all 300 for 150g and sell at 72s 99c: about 58g 2s profit if they all sell. High risk.", self.lua.eval("(NS.postStatus and NS.postStatus.text or '') .. ' | ' .. (NS.sale and NS.sale.note or '')"))     # only when you can afford it
        self.assertEqual(self.posts(), [])

    # 118: Edit turns the summary into boxes; the amount you type is what Post lists.
    def test_edit_amount_then_post(self):
        self.silk(); self.prepare(); self.lua.execute("V = MarketTraderFrame.Sell; function typed(box, s) if box.Type then box:Type(s) else box.text = s; box.scripts.OnTextChanged(box, true) end end; NS.Refresh()")
        self.lua.execute("V.detail.edit.scripts.OnClick()"); self.assertTrue(self.lua.eval("V.detail.qty:IsShown()")); self.assertEqual(self.lua.eval("V.detail.qty.text"), "100")
        self.lua.execute("typed(V.detail.qty, '')"); self.assertEqual(self.lua.eval("V.detail.qty.text"), "")                  # you can clear it to type a new number
        self.lua.execute("typed(V.detail.qty, '1'); NS.sale.armed = true; NS.Refresh(); V.post.scripts.OnClick()"); self.assertEqual(self.posts(), ["14227x1@7299/2"])

    OWN = """SAID = {}; OWNED = { { auctionID = 11, itemKey = { itemID = 14227 }, quantity = 60, buyoutAmount = 7500, status = 0, timeLeftSeconds = 7200 }, { auctionID = 12, itemKey = { itemID = 14227 }, quantity = 40, buyoutAmount = 7500, status = 0, timeLeftSeconds = 7200 },
            { auctionID = 13, itemKey = { itemID = 13463 }, quantity = 5, buyoutAmount = 9000, status = 0 } }; MarketTraderDB.owned.Alt = { '14227:9:9000', 0, T }
            MarketTrader_Data.book = { [14227] = { 7300, 300 } }; fire('OWNED_AUCTIONS_UPDATED'); NS.Open('main'); click('Auctions')
            function row(i) return MarketTraderFrame.Auctions.table.rows[i] end; function note() return MarketTraderFrame.Auctions.note.text end"""
    def test_cancel_is_one_click_per_auction(self):
        self.silk(); self.lua.execute(self.OWN)
        rows = {(r.who, r.id): r.under for r in self.lua.eval("(NS.Auctions())").values()}
        self.assertEqual(rows, {("Alt", 14227): True, ("Tester", 14227): True, ("Tester", 13463): True})
        self.assertEqual(self.lua.eval("#CANCELLED"), 0)                                # never by itself
        self.lua.execute("""for _, r in ipairs(MarketTraderFrame.Auctions.table.rows) do if r:IsVisible() then if r.x.who == 'Alt' then ALT = r elseif r.x.id == 14227 then MINE = r else GONE = r end end end""")
        self.assertFalse(self.lua.eval("ALT.buttons[2]:IsShown()")); self.assertTrue(self.lua.eval("MINE.buttons[2]:IsShown()"))
        self.assertIn("Relist", self.lua.eval("PLAIN(MINE.cells[8].text)")); self.assertEqual(self.lua.eval("MINE.state"), "bad")
        self.assertIn("Undercut|r: others are at 73s. |cff8fd0aeCancel and relist|r: about", self.lua.eval("NS.AuctionAdvice(MINE.x)")); self.assertIn("Leave 2%, relist 84%.", self.lua.eval("NS.AuctionAdvice(MINE.x)"))
        tip = self.lua.eval("(function() local t, l = MarketTraderFrame.Auctions.tip(MINE.x); return PLAIN(table.concat(l, ' / ')) end)()")
        for bit in ("300 listed cheaper than yours", "Leave it: about 2% chance it all sells in the 2 hours left", "Cancel and relist at 72s 99c for 8 hours: about 84% chance", "Cancelling loses the", "An expired listing loses it too", "Advice: cancel and relist", "straight to your mailbox"):
            self.assertIn(bit, tip)
        self.lua.execute("MINE.buttons[2].scripts.OnClick()"); self.assertEqual(list(self.lua.eval("CANCELLED").values()), [11])
        self.lua.execute("OWNED = { OWNED[2], OWNED[3] }; fire('AUCTION_CANCELED', 11); fire('OWNED_AUCTIONS_UPDATED')")
        self.assertIn("Cancelled 60 Ironweb Spider Silk. They're in your mailbox now", self.lua.eval("note()"))
        self.assertEqual(self.lua.eval("MarketTraderDB.cancelled[14227].price"), 7299)
        self.lua.execute("MAIL = { { subject = 'Auction cancelled', items = { 14227, 60 }, expires = T + 86400 } }; PLAN = NS.MailPlan()")
        self.assertEqual(self.lua.eval("PLAN.take[1].id"), 14227); self.assertIn("Cancelled at the auction house: take them to relist at about 72s 99c", self.lua.eval("PLAN.take[1].why"))
        self.assertEqual(self.lua.eval("MarketTraderDB.owned.Tester[1]"), "14227:40:7500,13463:5:9000")
        # The letter that brings them back must not take the other auction off as well.
        self.lua.execute("MAIL = { { subject = 'Auction canceled: Ironweb Spider Silk (60)', items = { 14227, 60 }, expires = T + 2592000 } }; fire('MAIL_INBOX_UPDATE')")
        self.assertEqual(self.lua.eval("MarketTraderDB.owned.Tester[1]"), "14227:40:7500,13463:5:9000"); self.assertEqual(len(self.log("C")), 1)
        self.lua.execute("for _, r in ipairs(MarketTraderFrame.Auctions.table.rows) do if r:IsVisible() and r.x.id == 13463 then r.buttons[2].scripts.OnClick() end end"); self.assertIn("won't let this one be cancelled", self.lua.eval("note()"))
        self.lua.execute("fire('AUCTION_HOUSE_CLOSED'); NS.Refresh()"); self.assertFalse(self.lua.eval("row(1).buttons[2]:IsShown()")); self.assertEqual(self.lua.eval("#CANCELLED"), 1)

    def test_a_few_cheap_units_dont_count_as_undercut(self):
        self.silk(); self.lua.execute(self.OWN.replace("{ 7300, 300 }", "{ 5000, 20, 7500, 400 }") + "; NS.PriceOf = function() return 5000 end; NS.Refresh()")
        r = next(r for r in self.lua.eval("(NS.Auctions())").values() if r.who == "Tester" and r.id == 14227); self.assertFalse(r.under); self.assertEqual(r.skip, 20)      # 800 sell a day
        self.assertTrue(self.lua.eval("(function() for _, r in ipairs(MarketTraderFrame.Auctions.table.rows) do if r:IsVisible() and r.x.who == 'Tester' and r.x.id == 14227 and PLAIN(r.cells[8].text) == 'Leave · 20 cheaper' then return true end end end)()"))

    def test_slightly_cheaper_ones_that_go_soon_are_left_alone(self):
        for units, under in ((20, False), (200, True)):
            self.setUp(); self.silk(); self.lua.execute(self.OWN.replace("{ 7300, 300 }", "{ 7300, %d, 7500, 400 }" % units))
            r = next(r for r in self.lua.eval("(NS.Auctions())").values() if r.who == "Tester" and r.id == 14227); self.assertEqual(r.under, under)

    SHOP = """MarketTraderDB.prof.Tester = { alchemy = 300 }; MarketTraderDB.known['Tester/alchemy'] = 'K|1|Tester|alchemy|500,501'
            MarketTrader_Data.items = { [500] = { 'Big Flask', 90000, 90000, 5, 9, 'Moving', 0, false, 20, 0, 5 }, [501] = { 'Odd Oil', 9000, 9000, 5, 9, 'Moving', 0, false, 20, 0, 5 }, [502] = { 'Lotus', 1000, 1000, 5, 30, 'Moving', 0, false, 20, 0, 5 },
              [503] = { 'Weed', 100, 100, 50, 400, 'Moving', 0, false, 20, 0, 50 }, [504] = { 'Vial', 900, 0, 0, 5, 'Moving', 0, false, 0, 0 }, [505] = { 'Rare Root', 0, 0, 0, 0, 'Surplus', 0, false, 0, 0 } }
            MarketTrader_Data.names = { [506] = 'Hidden Helm' }; MarketTrader_Data.vendor = { [504] = 500 }
            MarketTrader_Data.book = { [500] = { 90000, 9 }, [501] = { 9000, 9 }, [502] = { 1000, 10, 2000, 20 }, [503] = { 100, 400 }, [504] = { 900, 5 } }
            MarketTrader_Data.recipes = { { 500, 1, 'alchemy', 300, 0, { 502, 3, 501, 1, 504, 1 } }, { 501, 2, 'alchemy', 200, 0, { 503, 10 } }, { 506, 1, 'blacksmithing', 290, 0, { 505, 2 } } }
            MarketTraderDB.hold = { Alt = 'H|1|Alt|502:4:Lotus||502:2:Lotus|502:50:Lotus|' }"""
    def plan(self, n, full=False): return self.lua.eval(f"NS.ShopPlan(500, {n}, {'true' if full else 'false'})")
    def test_shopping_list_finds_the_cheapest_way(self):
        self.lua.execute(self.SHOP + "; NS.Hold = function() end")
        p = self.plan(5); rows = {r.name: (r.how, r.need, r.take, r.buy, r.cost) for r in p.rows.values()}
        # 15 Lotus, 6 held by Alt (not the 50 on auction). 9 at 10s. Oil: two from 10 Weed for 10s beats 90s each. Vials: 5s at a vendor, not 9s.
        self.assertEqual(rows, {"Lotus": ("auction", 15, 6, 9, 9000), "Weed": ("auction", 30, 0, 30, 3000), "Vial": ("vendor", 5, 0, 5, 2500), "Odd Oil": ("craft", 5, 0, 5, 3000)})
        self.assertEqual((p.total, p.vendor, p.auction, p.short), (14500, 2500, 12000, 0))
        p = self.plan(5, True); rows = {r.name: (r.take, r.buy, r.cost, r.top) for r in p.rows.values()}
        self.assertEqual(rows["Lotus"], (0, 15, 20000, 2000))                           # everything bought: 10 at 10s, then 5 at 20s
        p = self.plan(20, True); self.assertEqual((p.short, [r.short for r in p.rows.values() if r.name == "Lotus"]), (1, [30]))
        self.assertEqual({r.name: r.how for r in self.plan(1).rows.values()}["Lotus"], "have")
        self.lua.execute("MarketTraderDB.transit = { { id = 502, qty = 9, at = T, char = 'Tester', paid = 1 } }"); self.assertEqual({r.name: r.how for r in self.plan(5).rows.values()}["Lotus"], "have")     # bought, still in the post

    def test_shopping_list_doesnt_rely_on_recipes_nobody_knows(self):
        self.lua.execute(self.SHOP.replace("500,501", "500") + "; NS.Hold = function() end"); self.assertEqual({r.name: r.how for r in self.plan(5).rows.values()}["Odd Oil"], "auction")                  # can't make what nobody knows

    def test_shopping_page(self):
        self.lua.execute(self.SHOP + """; NS.Hold = function() end; NS.Open('main'); click('Shopping'); P = MarketTraderFrame.Shopping; function typed(box, s) if box.Type then box:Type(s) else box.text = s; box.scripts.OnTextChanged(box, true) end end
            function shown() local t = {}; for _, r in ipairs(P.rows) do if r:IsVisible() then t[#t + 1] = PLAIN(r.title.text) .. ' / ' .. PLAIN(r.deal.text) .. ' / ' .. PLAIN(r.why.text) end end return table.concat(t, '\\n') end""")
        self.assertEqual(self.lua.eval("shown()").split("\n")[0], "Big Flask / Alchemy 300 / Tester knows this."); self.assertIn("Hidden Helm / Blacksmithing 290 / None of your characters", self.lua.eval("shown()"))
        self.lua.execute("typed(P.find, 'flask')"); self.assertEqual(len(self.lua.eval("shown()").split("\n")), 1)
        self.lua.execute("click('Pick'); typed(P.make, '5')"); out = self.lua.eval("shown()")
        self.assertIn("Lotus  x9 / Auction house: 90s / Pay up to 10s each. Uses 6 you hold (Alt 6).", out); self.lua.execute("for i = 1, 3 do P.scripts.OnMouseWheel(P, -1) end"); self.assertIn("Odd Oil  x5 / Make it yourself / Cheaper by 4g 20s. Its parts are on this list.", out + self.lua.eval("shown()")); self.lua.execute("for i = 1, 3 do P.scripts.OnMouseWheel(P, 1) end")
        self.assertIn("Weed  x30 / Auction house: 30s / For the Odd Oil. Pay up to 1s each.", out); self.assertIn("Vial  x5 / Buy from a vendor: 25s / 5s each, from the price list", out)
        self.assertEqual(self.lua.eval("P.note.text"), "1g 45s to buy (1g 20s auction house, 25s vendor). 5 sell for about 42g 75s after the cut.")
        self.lua.execute("click_tick('Buy the full amount', true)"); self.assertIn("Lotus  x15 / Auction house: 2g / Pay up to 20s each.", self.lua.eval("shown()")); self.assertNotIn("you hold", self.lua.eval("shown()"))
        # At the auction house: live prices, one item at a time, and the game's own search.
        self.lua.execute("""ASKED = {}; C_AuctionHouse.SendSearchQuery = function(k) ASKED[#ASKED + 1] = k end; C_AuctionHouse.GetNumCommoditySearchResults = function() return 1 end; C_AuctionHouse.GetCommoditySearchResultInfo = function() return { unitPrice = 300, quantity = 500 } end
            fire('AUCTION_HOUSE_SHOW'); click('Check prices'); local k = 0; while k < 9 and ASKED[k + 1] do k = k + 1; fire('COMMODITY_SEARCH_RESULTS_UPDATED', ASKED[k]) end""")
        self.assertEqual(sorted(self.lua.eval("ASKED").values()), [501, 502, 503]); self.assertIn("Prices are live.", self.lua.eval("P.note.text")); self.assertIn("Lotus  x15 / Auction house: 45s", self.lua.eval("shown()"))
        self.lua.execute("""AuctionHouseFrameDisplayMode = { Buy = 1 }; AuctionHouseFrame = { SetDisplayMode = function() end, SearchBar = { SetSearchText = function(_, s) FOUND = s end, StartSearch = function() WENT = true end } }; click('Search')""")
        self.assertTrue(self.lua.eval("WENT")); self.assertIn(self.lua.eval("FOUND"), ("Lotus", "Odd Oil")); self.assertEqual(self.lua.eval("MarketTraderDB.shop.n"), 5)

    # 152: a real shopping list: several crafts, merged ingredients, Buy, × and Remove.
    def test_shopping_list(self):
        self.lua.execute(self.SHOP + """; NS.Hold = function() end; NS.Open('main'); click('Shopping'); P = MarketTraderFrame.Shopping
            function typed(box, s) if box.Type then box:Type(s) else box.text = s; box.scripts.OnTextChanged(box, true) end end
            typed(P.find, 'flask'); click('Pick'); typed(P.make, '5'); click('Add to list')""")
        self.assertEqual(len(self.lua.eval("NS.ShopList()")), 1); self.assertTrue(self.lua.eval("P.ltable.shown or P.useTable()"))
        rows = list(self.lua.eval("(NS.ShopListRows())").values())
        self.assertTrue(rows[0].head); self.assertEqual(rows[0].n, 5)
        names = [r.name for r in rows if r.part]; self.assertIn("Lotus", names); self.assertIn("Vial", names)
        lotus = next(r for r in rows if r.part and r.name == "Lotus"); self.assertEqual(lotus.step.kind, "buy")
        self.lua.execute("NS.ShopSkip(504, true)")
        self.assertNotIn("Vial", [r.name for r in self.lua.eval("(NS.ShopListRows())").values() if r.part])
        self.lua.execute("NS.Refresh(); click('Remove'); click('Sure?')"); self.assertEqual(len(self.lua.eval("NS.ShopList()")), 0)
        self.lua.execute("NS.ShopAdd(700, 2); NS.Refresh(); click('Clear list'); click('Sure?')"); self.assertEqual(len(self.lua.eval("NS.ShopList()")), 0)

    def test_real_vendor_prices_are_remembered(self):
        self.lua.execute(self.SHOP + """; GetMerchantNumItems = function() return 3 end; GetMerchantItemID = function(i) return ({ 504, 503, 777 })[i] end
            C_MerchantFrame.GetItemInfo = function(i) return ({ { price = 2000, stackCount = 5, numAvailable = -1 }, { price = 10, stackCount = 1, numAvailable = 2 }, { price = 5, stackCount = 1, numAvailable = -1 } })[i] end; fire('MERCHANT_SHOW')""")
        self.assertEqual(dict(self.lua.eval("MarketTraderDB.vendor").items()), {504: 400})                      # not the limited one, and nothing no recipe needs
        self.assertEqual({r.name: r.cost for r in self.plan(5).rows.values()}["Vial"], 2000)

    TRADES = """NS.Hold = function() end; MONEY = 10 ^ 9; MarketTraderDB.hold = { Tester = 'H|1|Tester||601:500:Weed|||', ['Shared bank'] = 'H|1|Shared bank||601:40:Weed|||' }
            MarketTrader_Data.items = { [601] = { 'Weed', 1000, 1100, 900, 2000, 'Moving', 0, false, 20, 0, 900 }, [602] = { 'Gem', 50000, 60000, 9, 40, 'Moving', 0, false, 20, 0, 9 }, [603] = { 'Fur', 200, 230, 500, 400, 'Moving', 0, false, 20, 0, 500 } }
            MarketTrader_Data.rules = { fee = 0 }; MarketTrader_Data.book = { [601] = { 1000, 30, 1100, 500, 1500, 99 }, [602] = { 50000, 5 }, [603] = { 200, 400 } }; MarketTrader_Data.band = { [601] = { 950, 1300, 880, 140 } }
            MarketTrader_Data.timed = { { 1, 601, 1200, 1050, 1300, 50, 88, 1 }, { 1, 602, 55000, 50000, 60000, 2, 91, 0 }, { 1, 603, 210, 200, 250, 100, 95, 0 }, { 3, 601, 1200, 1050, 1300, 100, 90, 0 } }"""
    def timed(self, days, f="{}"): return [(r.name, r.units, round(r.price), round(r.each), round(r.profit)) for r in self.lua.eval(f"(NS.Timed({days}, {f}))").values()]
    # 154: only proven trades show, unless you ask for the rest; the hover says why.
    def test_only_proven_trades(self):
        self.lua.execute(self.TRADES + """; MarketTrader_Data.timed = { { 1, 601, 1200, 1050, 1300, 50, 88, 1, 0, 88, 1, '3 of 3 practice trades paid' }, { 1, 602, 55000, 50000, 60000, 2, 91, 0, 0, 91, 0, 'lost the last two times' }, { 1, 603, 210, 200, 250, 100, 95, 0, 0, 95, 2, 'no practice record yet' } }""")
        self.assertEqual([x[0] for x in self.timed(1)], ["Weed"])
        self.lua.execute("MarketTraderDB.ui.unproven = true"); self.assertEqual(sorted(x[0] for x in self.timed(1)), ["Fur", "Gem", "Weed"])

    def test_timed_trades_and_filters(self):
        self.lua.execute(self.TRADES)
        # Weed: 30 at 10s and 20 at 11s cost 520s for 50. It sells at 13s, 12s 35c after the cut.
        self.assertEqual(self.timed(1), [("Gem", 2, 50000, 7000, 14000), ("Weed", 50, 1040, 195, 9750), ("Fur", 100, 200, 38, 3750)])
        self.assertEqual([x[0] for x in self.timed(3)], ["Weed"]); self.assertEqual(self.timed(7), [])
        self.assertEqual([x[0] for x in self.timed(1, "{ low = 500 }")], ["Gem", "Weed"]); self.assertEqual([x[0] for x in self.timed(1, "{ low = 500, high = 5000 }")], ["Weed"])
        self.assertEqual([x[0] for x in self.timed(1, "{ each = 100 }")], ["Gem", "Weed"]); self.assertEqual([x[0] for x in self.timed(1, "{ total = 5000, sort = 'each' }")], ["Gem", "Weed"])
        self.assertEqual([x[0] for x in self.timed(1, "{ sort = 'price' }")], ["Fur", "Weed", "Gem"]); self.assertEqual([x[0] for x in self.timed(1, "{ sort = 'hit' }")], ["Fur", "Gem", "Weed"])
        self.lua.execute("MONEY = 100000"); self.assertEqual([x[:2] for x in self.timed(1)], [("Weed", 25), ("Fur", 100)])           # no more than a quarter of your gold in each
        self.lua.execute("MarketTraderDB.ui.fit = false; NS.Live(601, { { 1250, 900 } })"); self.assertEqual([x[0] for x in self.timed(1)], ["Gem", "Fur"])      # a live price over the limit takes it off the list

    def test_goods_you_own_wait_for_a_price_the_tabs_expect(self):
        self.silk(); self.lua.execute("MarketTrader_Data.timed = { { 3, 14227, 7400, 7300, 8200, 10, 95, 0 } }")
        r = self.lua.eval("NS.SellList()[1]"); self.assertEqual(r.state, 3); self.assertIn("It usually reaches 82s within 3 days, so waiting should pay.", r.why)
        self.prepare(); self.assertEqual(self.lua.eval("NS.sale.price"), 7299); self.assertIn("You can also type that price, list it and leave it.", self.lua.eval("(NS.postStatus and NS.postStatus.text or '') .. ' | ' .. (NS.sale and NS.sale.note or '')"))
        self.lua.execute("MarketTrader_Data.timed[1][5] = 7600"); self.assertNotEqual(self.lua.eval("NS.SellList()[1].state"), 3)                                             # hardly better: not worth the wait
        self.setUp(); self.lua.execute(self.BAGS + "; MarketTrader_Data.timed = { { 1, 601, 1000, 1000, 1300, 9, 90, 0 } }"); r = next(x for x in self.lua.eval("NS.BankList()").values() if x.id == 601); self.assertEqual(r.state, 3)

    # 160-162: every kind of trade is judged; only proven ones show, early ones at half the amount and after the proven.
    def test_evidence_gates_every_kind(self):
        self.lua.execute(self.TRADES + """; MarketTrader_Data.evidence = { ['1:601'] = { 1, 6, 5, 18, 0, 0, '5 of 6 practice trades paid, 18% on average' },
            ['1:602'] = { 3, 1, 1, 25, 0, 0, '1 of 1 practice trades paid, 25% on average; needs 5' }, ['1:603'] = { 0, 4, 1, -6, 0, 0, '4 practice trades lost 6% on average' } }""")
        rows = {r.name: r for r in self.lua.eval("(NS.TradeRows({ kind = 'timed', hold = 1 }))").values()}
        self.assertEqual(sorted(rows), ["Gem", "Weed"])                                # Fur lost money in practice
        self.assertEqual(rows["Weed"].hit, 83); self.assertTrue(rows["Weed"].measured)   # 5 of 6, measured
        self.assertTrue(rows["Gem"].halved); self.assertEqual(rows["Gem"].units, 1)       # early: half of 2
        self.assertEqual([r.name for r in self.lua.eval("(NS.TradeRows({ kind = 'timed', hold = 1 }))").values()][-1], "Gem")    # early ones last
        self.lua.execute("MarketTraderDB.ui.unproven = true"); self.assertEqual(len(self.lua.eval("(NS.TradeRows({ kind = 'timed', hold = 1 }))")), 3)

    def test_timed_page(self):
        self.lua.execute(self.TRADES + """; MarketTraderDB.trade.kind, MarketTraderDB.trade.hold = 'timed', 1; NS.Open('main'); click('Trades'); P = MarketTraderFrame.Trades; function typed(box, s) if box.Type then box:Type(s) else box.text = s; box.scripts.OnTextChanged(box, true) end end
            R = P.table.rows; function names() local t = {}; for _, r in ipairs(R) do if r:IsVisible() then t[#t + 1] = r.x.name end end return table.concat(t, ',') end
            function cells(i) local t = {}; for k, c in ipairs(R[i].cells) do if c:IsShown() then t[#t + 1] = PLAIN(c.text) end end return table.concat(t, ' | ') end
            function tip(i) local title, lines = P.table.tip(R[i].x); return title .. ': ' .. PLAIN(table.concat(lines, ' ')) end""")
        self.assertEqual(self.lua.eval("names()"), "Gem,Weed,Fur"); self.assertIn("3 of 5 trades · best expected profit a day first", self.lua.eval("P.note.text"))
        self.assertTrue(self.lua.eval("cells(2)").endswith("Weed falling | Any time | 10s 40c | 13s | +97s 50c | +76s 44c")); self.assertEqual(self.lua.eval("R[2].box.text"), "50")
        self.assertTrue(self.lua.eval("R[2].x.best"))                                                   # one of the three best
        t = self.lua.eval("tip(2)")
        for bit in ("Weed: Hold a day: Buy up to 50 at 12s or less now, list at 13s: sells within a day about 88% of the time.", "A deal that's done within a day.", "1. Buy now, up to 50 at no more than 12s each.", "2. List it straight after, for 24 hours, at 13s.", "3. Sells at any time",
                    "Sold in time 88% of the times it was this cheap.", "Sells well from 9s 50c (880 a day) to 13s (140 a day).", "You hold 540, 540 in this bank.", "Tested on past prices, 39 of 70 trades like this sold in time and 51 made a profit."):
            self.assertIn(bit, t)
        # Your own amount: what it costs and should bring in, kept within your gold less 2g.
        self.lua.execute("function weed() for i, r in ipairs(R) do if r:IsVisible() and r.x.id == 601 then return i end end end")            # it moves as its profit changes
        self.lua.execute("typed(R[2].box, '20')"); self.assertIn("| 10s | 13s | +47s |", self.lua.eval("cells(weed())")); self.assertEqual(self.lua.eval("NS.pendingIntent[601].kind"), "timed1")
        self.lua.execute("MONEY = 20000 + 5000; typed(R[weed()].box, '400')"); self.assertEqual(self.lua.eval("R[weed()].x.units"), self.lua.eval("NS.MostFor(601, 5000)"))
        self.assertIn("Limited to what your gold buys, keeping 2g back: %d." % self.lua.eval("NS.MostFor(601, 5000)"), self.lua.eval("tip(weed())"))
        self.lua.execute("MONEY = 10 ^ 9; typed(R[weed()].box, '200')"); self.assertIn("An estimated 50 should sell in time (from the market's sold counts). The other 150 are counted at today's price", self.lua.eval("tip(weed())"))
        self.lua.execute("NS.SetAmount('1:601', nil); NS.Refresh()")
        self.lua.execute("typed(P.boxes.low, '5s'); typed(P.boxes.total, '95s')"); self.assertEqual(self.lua.eval("names()"), "Gem,Weed"); self.assertIn("2 of 5 trades", self.lua.eval("P.note.text"))
        self.lua.execute("P.hold.scripts.OnClick(); click('Within 3 days')"); self.assertEqual(self.lua.eval("names()"), "Gem,Weed")                  # one row for Weed...
        self.assertIn("Also: Hold ", self.lua.eval("tip(2)"))                                                                                      # ...the other way in its tooltip
        self.lua.execute("typed(P.boxes.each, 'lots')"); self.assertIn("Type prices like", self.lua.eval("P.note.text"))
        self.lua.execute("typed(P.boxes.low, '900g')"); self.assertIn("Your filters hide all 5", self.lua.eval("P.note.text")); self.lua.execute("click('Reset filters')"); self.assertEqual(self.lua.eval("names()"), "Gem,Weed,Fur,Thing,Thing")
        self.lua.execute("MarketTraderDB.trade.kind, MarketTraderDB.trade.hold = 'timed', 1; NS.Refresh()")
        self.assertFalse(self.lua.eval("R[1].buttons[3]:IsShown()")); self.lua.execute("R[2].buttons[3].scripts.OnClick()"); self.assertEqual(self.lua.eval("MarketTraderDB.pull.Tester[601]"), 50)
        self.assertEqual(self.lua.eval("R[2].buttons[3].label and R[2].buttons[3].label.text or R[2].buttons[3].text"), "Leave")
        # Buy: two clicks, never over the trade's limit, and noted as an investment.
        self.lua.execute("""CONFIRMED = {}; C_AuctionHouse.ConfirmCommoditiesPurchase = function(id, n) CONFIRMED[#CONFIRMED + 1] = id .. 'x' .. n end; C_AuctionHouse.CancelCommoditiesPurchase = function() end
            fire('AUCTION_HOUSE_SHOW'); R[2].buttons[2].scripts.OnClick(); fire('COMMODITY_PRICE_UPDATED', 1100, 55000)""")
        self.assertIn("50 Weed for 5g 50s, 11s each. Press Confirm to buy.", self.lua.eval("P.note.text")); self.assertEqual(self.lua.eval("R[2].buttons[2].label and R[2].buttons[2].label.text or R[2].buttons[2].text"), "Confirm")
        self.lua.execute("R[2].buttons[2].scripts.OnClick()"); self.assertEqual(list(self.lua.eval("CONFIRMED").values()), ["601x50"]); self.assertEqual(self.lua.eval("NS.pendingIntent[601].kind"), "timed1")
        self.lua.execute("NS.DealDone(true); R[2].buttons[2].scripts.OnClick(); fire('COMMODITY_PRICE_UPDATED', 1300, 65000)")
        self.assertIn("over the trade's limit of 12s each. Nothing was bought.", self.lua.eval("P.note.text")); self.assertEqual(len(self.lua.eval("CONFIRMED")), 1)
        self.lua.execute("MarketTrader_Data.practice = { [1] = { 30, 20, 22, 4 } }; NS.Refresh()"); self.assertIn("In practice so far, 20 of 30 trades like this sold in time", self.lua.eval("tip(2)"))
        self.lua.execute("SlashCmdList.MARKETTRADER('week')"); self.assertEqual(self.lua.eval("MarketTraderDB.trade.hold"), 7)

    # A small working model of bags and the bank: 0-4 bags, 5 reagents, 6 bank, 15 shared bank. STACK is how many fit in one slot.
    BAGS = """STACK, CURSOR, MOVES = 20, nil, 0; CT = { [0] = { size = 4 }, [1] = { size = 2, family = 32 }, [6] = { size = 8 }, [15] = { size = 4 } }
            local function info(b, s) return CT[b] and CT[b][s] end
            C_Container.GetContainerNumSlots = function(b) return CT[b] and CT[b].size or 0 end
            C_Container.GetContainerNumFreeSlots = function(b) local n = CT[b] and CT[b].size or 0; for s = 1, n do if CT[b][s] then n = n - 1 end end return n, CT[b] and CT[b].family or 0 end
            C_Container.GetContainerItemInfo = function(b, s) local x = info(b, s); return x and { itemID = x[1], stackCount = x[2], isLocked = x.locked, itemName = ({ [601] = 'Weed', [602] = 'Gem' })[x[1]] or 'Odd' } end
            C_Container.SplitContainerItem = function(b, s, n) local x = info(b, s); assert(not CURSOR and n < x[2]); CURSOR = { x[1], n, b, s } end
            C_Container.PickupContainerItem = function(b, s)
                local x = info(b, s); if not CURSOR then assert(x and not x.locked); CURSOR = { x[1], x[2], b, s }; return end
                if STUCK then return end
                assert(not x or x[1] == CURSOR[1] and x[2] + CURSOR[2] <= STACK, 'bad drop'); assert(b < 5)
                local from = CT[CURSOR[3]][CURSOR[4]]; from[2] = from[2] - CURSOR[2]; if from[2] == 0 then CT[CURSOR[3]][CURSOR[4]] = nil end
                CT[b][s] = { CURSOR[1], (x and x[2] or 0) + CURSOR[2] }; CURSOR = nil; MOVES = MOVES + 1
                if ONMOVE then ONMOVE() end
            end
            CursorHasItem = function() return CURSOR ~= nil end; ClearCursor = function() CURSOR = nil end; InCombatLockdown = function() return false end
            C_Item.GetItemInfo = function(id) return 'Item' .. id, nil, 1, 1, 1, '', '', STACK end
            function count(a, z, id) local n = 0; for b = a, z do for s = 1, CT[b] and CT[b].size or 0 do local x = CT[b][s]; if x and x[1] == id then n = n + x[2] end end end return n end
            C_Item.GetItemCount = function(id, bank) return count(0, 5, id) + (bank and count(6, 14, id) or 0) end
            CT[0][1] = { 601, 15 }; CT[0][2] = { 999, 1 }; CT[6][1] = { 601, 20 }; CT[6][2] = { 601, 20 }; CT[6][3] = { 602, 7 }; CT[15][2] = { 601, 12 }
            MarketTrader_Data.items = { [601] = { 'Weed', 1000, 1000, 900, 2000, 'Moving', 0, false, 20, 0, 900 }, [602] = { 'Gem', 50000, 60000, 9, 40, 'Moving', 0, false, 20, 0, 9 } }; fire('BANKFRAME_OPENED'); fire('BANKFRAME_CLOSED'); SAID = {}"""
    def said(self): return " / ".join(self.lua.eval("SAID").values())
    def test_bank_goods_come_out_when_the_bank_opens(self):
        self.lua.execute(self.BAGS); self.assertEqual((self.lua.eval("NS.InBank(601)"), self.lua.eval("NS.InBank(602)")), (52, 7))
        self.lua.execute("NS.Pull(601, 28); NS.Pull(602, 3)"); self.assertEqual(self.lua.eval("{ NS.PullNeeds() }")[2], 3)          # 5 top up a stack, 23 need two slots, the gems one
        self.assertEqual(self.lua.eval("{ NS.PullNeeds() }")[3], 2)                                                                 # the herb bag doesn't count
        self.lua.execute("CT[0].size = 6; fire('BANKFRAME_OPENED')")
        self.assertEqual((self.lua.eval("count(0, 5, 601)"), self.lua.eval("count(6, 15, 601)"), self.lua.eval("count(0, 5, 602)"), self.lua.eval("count(6, 6, 602)")), (43, 24, 3, 4))
        self.assertIn("Taken out of the bank: 28 Weed, 3 Gem.", self.said()); self.assertFalse(self.lua.eval("next(MarketTraderDB.pull.Tester) ~= nil")); self.assertFalse(self.lua.eval("CursorHasItem()"))
        n = self.lua.eval("MOVES"); self.lua.execute("fire('BANKFRAME_CLOSED'); fire('BANKFRAME_OPENED')"); self.assertEqual(self.lua.eval("MOVES"), n)        # nothing more the next time

    def test_bank_warns_and_stops_when_bags_are_full(self):
        self.lua.execute(self.BAGS + "; NS.Pull(601, 52); NS.Pull(602, 7); NS.Open('main'); click('Bank')")
        self.assertIn("Not enough room.|r What you chose needs 4 bag slots and you have 2 free. Empty 2 more", self.lua.eval("MarketTraderFrame.Bank.note.text"))
        self.lua.execute("fire('BANKFRAME_OPENED')"); self.assertIn("need 2 more free slots", self.said()); self.assertIn("14 more are still chosen, but your bags are full", self.said())
        self.assertEqual(self.lua.eval("count(0, 5, 601)"), 60); self.assertEqual(self.lua.eval("count(0, 15, 601)"), 67); self.assertEqual((self.lua.eval("MarketTraderDB.pull.Tester[601]"), self.lua.eval("MarketTraderDB.pull.Tester[602]")), (7, 7))

    def test_bank_survives_locks_closing_and_goods_that_wont_move(self):
        self.lua.execute(self.BAGS + "; CT[0].size = 9; CT[6][1].locked = true; NS.Pull(601, 20); fire('BANKFRAME_OPENED')"); self.assertEqual(self.lua.eval("count(0, 5, 601)"), 35)                      # uses the other stacks
        self.setUp(); self.lua.execute(self.BAGS + "; CT[0].size = 9; NS.Pull(601, 40); ONMOVE = function() fire('BANKFRAME_CLOSED') end; fire('BANKFRAME_OPENED')")
        self.assertIn("because the bank was closed", self.said()); self.assertEqual(self.lua.eval("count(0, 15, 601)"), 67); self.assertEqual(self.lua.eval("MarketTraderDB.pull.Tester[601]"), 35)
        self.setUp(); self.lua.execute(self.BAGS + "; STUCK = true; NS.Pull(601, 5); fire('BANKFRAME_OPENED')"); self.assertIn("Nothing was taken out.", self.said()); self.assertFalse(self.lua.eval("CursorHasItem()")); self.assertEqual(self.lua.eval("MOVES"), 0)
        self.setUp(); self.lua.execute(self.BAGS + "; NS.Pull(601, 5); InCombatLockdown = function() return true end; fire('BANKFRAME_OPENED')"); self.assertEqual(self.lua.eval("MOVES"), 0)
        self.setUp(); self.lua.execute(self.BAGS + "; MarketTraderDB.autopull = false; NS.Pull(601, 5); fire('BANKFRAME_OPENED')"); self.assertEqual(self.lua.eval("MOVES"), 0)
        self.lua.execute("NS.Open('main'); click('Bank'); click('Take out now')"); self.assertEqual(self.lua.eval("count(0, 5, 601)"), 20); self.assertIn("Taken out of the bank: 5 Weed.", self.lua.eval("MarketTraderFrame.Bank.note.text"))

    def test_bank_page_picks_amounts(self):
        self.lua.execute(self.BAGS + "; NS.Open('main'); click('Bank'); P = MarketTraderFrame.Bank; function typed(box, s) if box.Type then box:Type(s) else box.text = s; box.scripts.OnTextChanged(box, true) end end")
        R = "P.table.rows[1]"
        self.assertEqual(self.lua.eval(f"PLAIN({R}.cells[1].text)"), "Weed"); self.assertEqual(self.lua.eval(f"{R}.cells[2].text"), "52"); self.assertIn("List now", self.lua.eval(f"{R}.cells[4].text"))
        self.assertEqual(self.lua.eval(f"PLAIN({R}.cells[7].text)"), "3")      # only the next batch (a quarter of what sells in 2 hours: 18), less the 15 in your bags
        self.lua.execute("click('Use suggestions')"); self.assertEqual(dict(self.lua.eval("MarketTraderDB.pull.Tester").items()), {601: 3}); self.assertEqual(self.lua.eval(f"{R}.box.text"), "3")
        self.lua.execute(f"typed({R}.box, '9')"); self.assertEqual(self.lua.eval("NS.Pulling(601)"), 9); self.lua.execute(f"typed({R}.box, '999')"); self.assertEqual(self.lua.eval("NS.Pulling(601)"), 52)
        self.lua.execute(f"typed({R}.box, '9')"); self.assertIn("1 chosen. They need 1 of your 2 free bag slots. They come out when you open the bank.", self.lua.eval("P.note.text")); self.lua.execute(f"{R}.buttons[1].scripts.OnClick()"); self.assertEqual(self.lua.eval("NS.Pulling(601)"), 0)

    def test_stock_page(self):
        self.lua.execute("""HOLD = NS.Hold; NS.Hold = function() end; MarketTraderDB.hold = { Alt = 'H|1|Alt|13463:20:Dreamfoil|13463:5:Dreamfoil|99:3:Odd name|', Bob = 'H|1|Bob||||13463:7:Dreamfoil|' }
            NS.Open('main'); click('Stock'); P = MarketTraderFrame.Stock""")
        R = "P.table.rows[1]"
        self.assertEqual(self.lua.eval(f"PLAIN({R}.cells[1].text)"), "Dreamfoil"); self.assertEqual([self.lua.eval(f"PLAIN({R}.cells[{k}].text)") for k in range(2, 7)], ["32", "20", "5", "–", "7"])
        self.assertEqual(self.lua.eval(f"PLAIN({R}.cells[9].text)"), "Alt, Bob")
        self.assertIn("Alt: 20 in bags, 5 in the bank", self.lua.eval(f"table.concat(select(2, P.table.tip({R}.x)), ' ')"))
        self.assertIn("2 items · worth 3g 20s", self.lua.eval("P.note.text"))
        self.lua.execute("P.find.text = 'odd'; P.find.scripts.OnTextChanged(P.find, true)"); self.assertEqual(self.lua.eval(f"PLAIN({R}.cells[1].text)"), "Odd name"); self.assertFalse(self.lua.eval("P.table.rows[2]:IsShown()"))
        self.lua.execute("P.find.text = 'bob'; P.find.scripts.OnTextChanged(P.find, true)"); self.assertIn("Dreamfoil", self.lua.eval(f"{R}.cells[1].text"))
        self.lua.execute("NS.Hold = HOLD; MarketTraderDB.toBank = {}; MarketTraderDB.bankAlt = 'Bob'; NS.Refresh()"); self.assertTrue(self.lua.eval(f"{R}.buttons[1]:IsShown()"))       # 121: a bank alt adds Send
        self.lua.execute(f"{R}.buttons[1].scripts.OnClick()"); self.assertTrue(self.lua.eval("MarketTraderDB.toBank[13463]")); self.assertEqual(self.lua.eval("(NS.BankAltAdvice(13463, 32))"), "send")

    def test_new_version_needs_a_restart(self):
        self.lua.execute("SAID = {}; C_AddOns = { GetAddOnMetadata = function() return '1.8.0' end }; MarketTrader_Data.version = '1.9.0'; fire('PLAYER_LOGIN')")
        self.assertTrue(any("Close the game completely" in x for x in self.lua.eval("SAID").values()))
        self.lua.execute("SAID = {}; MarketTrader_Data.version = '1.8.0'; fire('PLAYER_LOGIN')"); self.assertFalse(any("Close the game" in x for x in self.lua.eval("SAID").values()))

    def test_own_listing_is_not_competition(self):
        self.silk(); self.lua.execute("LIVE = { { unitPrice = 6000, quantity = 100, numOwnerItems = 100 }, { unitPrice = 7300, quantity = 300 } }"); self.prepare()
        self.assertEqual(self.lua.eval("NS.sale.price"), 7299)

    def test_never_suggests_a_loss(self):
        self.silk(); self.lua.execute("LIVE = { { unitPrice = 3000, quantity = 900 } }"); self.prepare()
        self.assertEqual(self.lua.eval("NS.sale.price"), 4236)                          # (4000 + 60% of a 40c deposit) / 0.95
        self.assertIn("below your break-even", self.lua.eval("(NS.postStatus and NS.postStatus.text or '') .. ' | ' .. (NS.sale and NS.sale.note or '')"))

    def test_confirm_bad_input_and_failure(self):
        self.silk(); self.prepare()
        for q, p in (("100", "73"), ("0", "73s"), ("1.5", "73s"), ("999", "73s")): self.lua.execute("NS.Post('%s', '%s')" % (q, p))
        self.assertEqual(self.posts(), [])
        self.lua.execute("CONFIRM = true; NS.Post('100', '73s')"); self.assertEqual(self.posts(), [])
        self.lua.execute("NS.Post('100', '73s')"); self.assertEqual(self.posts(), ["confirmed 14227x100@7300"])
        self.lua.execute("fire('AUCTION_HOUSE_SHOW_ERROR', 1)"); self.assertIn("Nothing was posted", self.lua.eval("(NS.postStatus and NS.postStatus.text or '') .. ' | ' .. (NS.sale and NS.sale.note or '')"))
        self.assertEqual(self.log("P"), [])

    def test_sell_tab_draws_and_money_is_read(self):
        self.silk()
        self.lua.execute("SlashCmdList.MARKETTRADER(); NS.Refresh(); NS.ShowSale()"); self.prepare()
        for text, want in (("73s", 7300), ("1g 20s", 12000), ("1g20s5c", 12005), ("1.5g", 15000), ("73", None), ("", None), ("abc", None)):
            self.assertEqual(self.lua.eval("NS.ParseMoney('%s')" % text), want)

    def test_every_tab_draws_and_post_button_works(self):
        self.silk()                                                                     # opening the auction house opens the panel
        self.lua.execute("""SlashCmdList.MARKETTRADER()
            for _, n in ipairs({ 'Results', 'Export', 'Settings', 'Auctions', 'Trades', 'Sell' }) do click(n) end
            SlashCmdList.MARKETTRADER('sell'); NS.CloseSide(); fire('AUCTION_HOUSE_SHOW')
            V = MarketTraderFrame.Sell; local r = V.queue.rows[1]; r.scripts.OnMouseUp(r, 'LeftButton')
            fire('COMMODITY_SEARCH_RESULTS_UPDATED', 14227); V.detail.edit.scripts.OnClick(); V.detail.durs[3].scripts.OnClick()
            NS.sale.armed = true; NS.Refresh(); V.post.scripts.OnClick()""")
        self.assertEqual(self.posts(), ["14227x100@7299/3"])

    def test_gear_is_recorded_when_it_changes(self):
        self.lua.execute("fire('PLAYER_LOGOUT')")
        self.assertEqual([l.split("|", 3)[3] for l in self.log("G")], ["WARRIOR|60|1:12640:61:Thing"])

    # Bought to resell, sold some, the rest still held: what each cost, what it fetches, and whether it's late.
    def test_investments(self):
        self.silk(log="B|1797379000|Tester|14227|Ironweb Spider Silk|400|1600000|timed3|9000|1897638200")
        self.lua.execute("""table.insert(MarketTraderDB.log, "B|1797379500|Tester|13463|Dreamfoil|20|20000|timed1|2000|" .. (T - 3600))
            table.insert(MarketTraderDB.log, "B|1797379600|Tester|13464|Lotus|5|50000|own|0|0")
            table.insert(MarketTraderDB.log, "S|1797380000|Tester|14227|Ironweb Spider Silk|100|900000|0|0")
            BAGS = { { itemID = 14227, stackCount = 300 }, { itemID = 13463, stackCount = 20 }, { itemID = 13464, stackCount = 5 } }; NS.Hold(); I = NS.Investments()""")
        rows = list(self.lua.eval("I.rows").values()); self.assertEqual([(r.name, r.n, r.status, r.kind) for r in rows], [("Dreamfoil", 20, "Overdue", "Daily"), ("Ironweb Spider Silk", 300, "On track", "3 days")])   # not the Lotus: that was for yourself
        self.assertEqual(self.lua.eval("I.invested"), 300 * 4000 + 20000); self.assertIn("Cut your losses", rows[0].say)
        self.lua.execute("MarketTrader_Data.items[14227][2] = 9500; I = NS.Investments()"); self.assertEqual(self.lua.eval("I.rows[1].status"), "Due")
        self.lua.execute("BAGS = { { itemID = 14227, stackCount = 50 } }; NS.Hold(); I = NS.Investments()"); self.assertEqual(list((r.name, r.n) for r in self.lua.eval("I.rows").values()), [("Ironweb Spider Silk", 50)])   # used up or moved elsewhere
        self.lua.execute("SlashCmdList.MARKETTRADER('invest')"); self.assertTrue(self.lua.eval("MarketTraderFrame.Investments:IsShown()"))
        self.lua.execute("SlashCmdList.MARKETTRADER('cooldowns')"); self.assertTrue(self.lua.eval("MarketTraderFrame.Crafting:IsShown() and MarketTraderFrame.Crafting.cool"))
        self.lua.execute("NS.Open('main'); click('Investments')"); self.assertIn("Invested 20g · 1 lots · now 45g 12s · at target 42g 75s · +22g 75s", self.lua.eval("PLAIN(MarketTraderFrame.Investments.note:GetText())"))
        self.assertTrue(self.lua.eval("PLAIN(MarketTraderFrame.Investments.table.rows[1].cells[8].text)").startswith("Due"))
        self.assertIn("\nI|%d|all|14227~50~4000~3 days~9000~1897638200" % self.lua.eval("T"), self.lua.eval("NS.Export()"))
        # Remove one line (two clicks), then clear the rest from Settings (two clicks). The log keeps them.
        self.lua.execute("NS.Open('main'); click('Investments'); V = MarketTraderFrame.Investments; R = V.table.rows[1]; R.buttons[3].scripts.OnClick()")
        self.assertEqual(self.lua.eval("R.buttons[3].label and R.buttons[3].label.text or R.buttons[3].text"), "Sure?"); self.assertEqual(self.lua.eval("#NS.Investments().rows"), 1)
        self.lua.execute("R.buttons[3].scripts.OnClick()"); self.assertEqual(self.lua.eval("#NS.Investments().rows"), 0)
        self.lua.execute("MarketTraderDB.investHide = {}")
        self.lua.execute("NS.OpenSettings(); P = MarketTraderFrame.Settings; P.clearInv.scripts.OnClick()"); self.assertEqual(self.lua.eval("P.clearInv.text"), "Clear all 1 lines?"); self.assertTrue(self.lua.eval("P.keepInv:IsShown()"))
        self.lua.execute("P.keepInv.scripts.OnClick()"); self.assertEqual(self.lua.eval("#NS.Investments().rows"), 1)
        self.lua.execute("P.clearInv.scripts.OnClick(); P.clearInv.scripts.OnClick()"); self.assertEqual(self.lua.eval("#NS.Investments().rows"), 0); self.assertIn("Cleared 1", self.lua.eval("P.invNote.text"))
        self.assertEqual(len(self.log("B")), 3)                                                   # the records stay
        self.lua.execute("T = 1797379700; table.insert(MarketTraderDB.log, 'B|' .. T .. '|Tester|13463|Dreamfoil|20|20000|timed1|2000|' .. (T + 86400)); BAGS = { { itemID = 14227, stackCount = 50 }, { itemID = 13463, stackCount = 40 } }; NS.Hold()")
        self.assertEqual(self.lua.eval("#NS.Investments().rows"), 1)                             # new purchases show as usual

    # The auction house only when it beats a vendor for the whole lot, after the cut and the deposits likely lost.
    def test_vendor_or_auction_house(self):
        self.silk(); self.lua.execute("C_Item.GetItemInfo = function() return 'x', nil, 1, 1, 1, '', '', 20, '', 0, 7000 end")      # a vendor pays 70s each
        r = self.lua.eval("NS.SellList()[1]"); self.assertEqual((r.state, r.qty), (6, 400)); self.assertIn("A vendor pays 280g for 400, more than the 277g 20s the auction house would bring after the cut and deposits.", r.why)
        self.assertEqual(self.lua.eval("NS.STATE[6]"), "Sell to a vendor")
        self.lua.execute("C_Item.GetItemInfo = function() return 'x', nil, 1, 1, 1, '', '', 20, '', 0, 6800 end")                     # a close call: 1s 31c more each
        r = self.lua.eval("NS.SellList()[1]"); self.assertEqual(r.state, 1); self.assertIn("Vendor: safer. The auction house brings only 5g 20s 20c more for 400", r.why)
        self.prepare(); self.assertIn("Vendor: safer.", self.lua.eval("(NS.postStatus and NS.postStatus.text or '') .. ' | ' .. (NS.sale and NS.sale.note or '')"))

    # Filled in when you arrive and after each post; never posted for you.
    def test_sell_panel_fills_itself_in(self):
        self.silk(); self.lua.execute("fire('AUCTION_HOUSE_SHOW'); fire('COMMODITY_SEARCH_RESULTS_UPDATED', 14227)")
        self.assertEqual((self.lua.eval("NS.sale.id"), self.lua.eval("NS.sale.qty"), self.lua.eval("NS.sale.duration")), (14227, 100, 2)); self.assertEqual(self.posts(), [])
        self.lua.execute("NS.Post('100', '73s'); BAGS[1].stackCount = 100; fire('AUCTION_HOUSE_AUCTION_CREATED', 1)"); self.assertEqual(self.posts(), ["14227x100@7300/2"])
        self.lua.execute("NS.Refresh()"); self.assertIn("Listed 100 Ironweb Spider Silk at 73s.", self.lua.eval("MarketTraderFrame.Sell.status.text")); self.assertIn("Click another item", self.lua.eval("MarketTraderFrame.Sell.detail.note.text"))          # nothing else ready: it waits
        self.assertIn("ReadyCheck-Ready", self.lua.eval("MarketTraderFrame.Sell.queue.rows[1].cells[1].text")); self.assertIn("Posted 1", self.lua.eval("PLAIN(MarketTraderFrame.Sell.top.text)"))      # ticked off

    # Told when a batch has sold early, while the price is still good: chat, a sound and a mark on the icon.
    def test_batch_sold(self):
        self.silk(); self.lua.execute("""ERR_AUCTION_SOLD_S = 'A buyer has been found for your auction of %s.'; SOUNDS = {}; PlaySound = function(s) SOUNDS[#SOUNDS + 1] = s end
            fire('AUCTION_HOUSE_SHOW'); fire('COMMODITY_SEARCH_RESULTS_UPDATED', 14227); NS.Post('100', '73s'); BAGS[1].stackCount = 100; fire('AUCTION_HOUSE_AUCTION_CREATED', 1); fire('AUCTION_HOUSE_CLOSED'); SAID = {}""")
        self.lua.execute("T = T + 3600; for _ = 1, 3 do fire('CHAT_MSG_SYSTEM', 'A buyer has been found for your auction of Ironweb Spider Silk.') end")
        self.assertEqual(len(self.lua.eval("SAID")), 0)                                     # about 60 of 100: not yet
        self.lua.execute("fire('CHAT_MSG_SYSTEM', 'A buyer has been found for your auction of Ironweb Spider Silk.'); fire('CHAT_MSG_SYSTEM', 'A buyer has been found for your auction of Ironweb Spider Silk.')")
        said = list(self.lua.eval("SAID").values()); self.assertEqual(len(said), 1)
        self.assertIn("Ironweb Spider Silk: about 80 of your 100 sold in 1 hours. List the next 100 for 8 hours. You have 300 left.", said[0])
        self.assertEqual(self.lua.eval("#SOUNDS"), 1); self.assertEqual(self.lua.eval("#NS.soldWaiting"), 1)
        self.lua.execute("MarketTraderIcon.scripts.OnClick(MarketTraderIcon, 'LeftButton')"); self.assertEqual(self.lua.eval("#NS.soldWaiting"), 0)      # seen
        # The price has dropped since: hold. At the auction house it knows exactly what's left.
        self.lua.execute("""SAID = {}; NS.ListedBatch(14227, 'Ironweb Spider Silk', 100, 7300, 2); MarketTrader_Data.items[14227][2] = 6000
            OWNED = { { auctionID = 11, itemKey = { itemID = 14227 }, quantity = 5, buyoutAmount = 7300, status = 0 } }; fire('OWNED_AUCTIONS_UPDATED')""")
        said = " ".join(self.lua.eval("SAID").values()); self.assertIn("Ironweb Spider Silk: 95 of your 100 sold in", said); self.assertIn("but the price has dropped to 60s. Hold for now.", said)
        self.lua.execute("MarketTraderDB.ui.soldChat = false; SAID = {}; NS.ListedBatch(14227, 'Ironweb Spider Silk', 100, 6000, 2); fire('OWNED_AUCTIONS_UPDATED')"); self.assertNotIn("sold in", " ".join(self.lua.eval("SAID").values()))

    # At the first mailbox, once sale letters are read: what sold while you were away. And letters about to be deleted.
    def test_away_and_old_letters(self):
        self.silk(); self.lua.execute("""SAID = {}; MAIL = { { kind = 'seller', name = 'Ironweb Spider Silk', money = 693500, deposit = 0, cut = 36500, count = 100, expires = T + 2592000 },
            { subject = 'Auction expired: Dreamfoil', items = { 13463, 5 }, expires = T + 2 * 86400 } }; fire('MAIL_SHOW'); fire('MAIL_INBOX_UPDATE'); fire('MAIL_SHOW')""")
        said = " ".join(self.lua.eval("SAID").values())
        self.assertIn("Sold while you were away: 100 Ironweb Spider Silk, for 73g in all.", said); self.assertIn("1 letter with goods will be deleted in 2 days.", said)
        self.assertEqual(said.count("Sold while you were away"), 1)

    def test_how_sure_a_batch_should_be(self):
        self.silk(); self.lua.execute("MarketTraderDB.ui.sure = 95"); self.assertEqual(self.lua.eval("NS.SellList()[1].qty"), 90)
        self.lua.execute("MarketTraderDB.ui.sure = 80"); self.assertEqual(self.lua.eval("NS.SellList()[1].qty"), 110)

    def test_window_theme_follows_the_class_colour(self):
        self.lua.execute("SlashCmdList.MARKETTRADER(); F = { NS.Face() }")
        self.assertEqual([round(x, 3) for x in self.lua.eval("F").values()], [round(.78 * .42, 3), round(.61 * .42, 3), round(.43 * .42, 3), .95])         # a warrior's tan, darkened
        self.lua.execute("RAID_CLASS_COLORS = { MAGE = { r = .25, g = .78, b = .92 } }; UnitClass = function() return 'Mage', 'MAGE' end; NS.ApplyTheme()")
        self.assertAlmostEqual(self.lua.eval("(select(3, NS.Face()))"), .92 * .42); self.assertAlmostEqual(self.lua.eval("(select(3, NS.Bar()))"), .09 + .92 * .12)
        self.lua.execute("UnitClass = function() return nil end; NS.ApplyTheme()"); self.assertEqual([round(x, 2) for x in self.lua.eval("{ NS.Face() }").values()], [.16, .40, .31, .95])     # unknown: the old green

    def test_wrong_vendor_price_is_flagged(self):
        self.lua.execute("NS.OpenTab('Trades'); OUT = ''; for _, r in ipairs(MarketTraderFrame.Trades.table.rows) do if r.x then OUT = OUT .. r.x.why .. '/' end end")
        self.assertIn("a vendor really pays 25c", self.lua.eval("OUT"))

    def test_window_tooltip_and_live_check(self):
        self.lua.execute("""SlashCmdList.MARKETTRADER(); fire('AUCTION_HOUSE_SHOW'); NS.Check(13463, 1200, function(m) MSG = m end); fire('COMMODITY_SEARCH_RESULTS_UPDATED', 13463)
            LINES = {}; TIP({ AddDoubleLine = function(_, a, b) LINES[#LINES + 1] = a .. ": " .. b end }, { id = 13463 })""")
        self.assertIn("Still there: 7 at or below 12s", self.lua.eval("MSG"))
        self.assertEqual(self.lua.eval("LINES[2]"), "Cheapest / usual: 10s / 15s")
        self.assertIn("Type /mkt", self.lua.eval("SAID[1]"))


if __name__ == "__main__": unittest.main()


class DataLoads(unittest.TestCase):
    # The data file must load whatever the practice kinds are called: a bare word as a key breaks the whole file in game.
    def test_practice_kinds_are_quoted(self):
        import lupa
        lua = addon.data_lua({**SUMMARY, "honest": {1: dict(n=1, sold=1, won=1, ret=2), "craft": dict(n=1, sold=1, won=1, ret=2), "week": dict(n=1, sold=1, won=1, ret=2)}})
        L = lupa.LuaRuntime(); L.execute(lua)
        self.assertEqual(L.eval("MarketTrader_Data.honest.craft[1]"), 1); self.assertEqual(L.eval("MarketTrader_Data.honest[1][1]"), 1)
