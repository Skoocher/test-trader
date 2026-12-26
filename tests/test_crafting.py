"""The crafting list, played through from buying to selling on two characters with a small working model of bags, bank, post, vendor and auction house."""
import os, sys, unittest
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
from tests import test_addon as base

WORLD = r"""
NAME = { [700] = "Flask", [701] = "Herb", [702] = "Oil", [703] = "Vial", [704] = "Eel", [705] = "Odd" }
STACK, CURSOR, WHO, SAID_, MONEY = 20, nil, "Bankalt", {}, 10 ^ 8
WORLD, INBOX, ATTACHED, LETTERS, ASKED, PAID, MADE = {}, {}, {}, {}, {}, {}, {}
for _, c in ipairs({ "Bankalt", "Alch" }) do WORLD[c] = { [0] = { size = 8 }, [1] = { size = 4, family = 32 }, [6] = { size = 8 } }; INBOX[c] = {} end
SHARED = { size = 4 }
function UnitName() return WHO end
local function bag(b) if b == 15 then return SHARED end return WORLD[WHO][b] end
local function info(b, s) return bag(b) and bag(b)[s] end
function count(who, a, z, id) local n = 0; for b = a, z do local t = WORLD[who][b]; for s = 1, t and t.size or 0 do if t[s] and t[s][1] == id then n = n + t[s][2] end end end return n end
function give(who, b, id, n) local t = b == 15 and SHARED or WORLD[who][b]
    for s = 1, t.size do if t[s] and t[s][1] == id and t[s][2] < STACK and n > 0 then local k = math.min(n, STACK - t[s][2]); t[s][2] = t[s][2] + k; n = n - k end end
    for s = 1, t.size do if not t[s] and n > 0 then local k = math.min(n, STACK); t[s] = { id, k }; n = n - k end end
    return n end
function use(who, id, n) for b = 0, 4 do local t = WORLD[who][b]; for s = 1, t and t.size or 0 do local x = t[s]; if x and x[1] == id and n > 0 then local k = math.min(n, x[2]); x[2] = x[2] - k; n = n - k; if x[2] == 0 then t[s] = nil end end end end assert(n == 0, "used more than there was") end
C_Container.GetContainerNumSlots = function(b) return bag(b) and bag(b).size or 0 end
C_Container.GetContainerNumFreeSlots = function(b) local n = bag(b) and bag(b).size or 0; for s = 1, n do if bag(b)[s] then n = n - 1 end end return n, bag(b) and bag(b).family or 0 end
C_Container.GetContainerItemInfo = function(b, s) local x = info(b, s); return x and { itemID = x[1], stackCount = x[2], isLocked = x.locked, itemName = NAME[x[1]] } end
C_Container.SplitContainerItem = function(b, s, n) local x = info(b, s); assert(not CURSOR and not x.locked and n < x[2]); CURSOR = { x[1], n, b, s } end
C_Container.PickupContainerItem = function(b, s) local x = info(b, s)
    if not CURSOR then assert(x and not x.locked); CURSOR = { x[1], x[2], b, s }; return end
    assert(not x or x[1] == CURSOR[1] and x[2] + CURSOR[2] <= STACK); local from = info(CURSOR[3], CURSOR[4]); from[2] = from[2] - CURSOR[2]; if from[2] == 0 then bag(CURSOR[3])[CURSOR[4]] = nil end
    bag(b)[s] = { CURSOR[1], (x and x[2] or 0) + CURSOR[2] }; CURSOR = nil end
CursorHasItem, ClearCursor, InCombatLockdown = function() return CURSOR ~= nil end, function() CURSOR = nil end, function() return false end
C_Item.GetItemInfo = function(id) return NAME[id], nil, 1, 1, 1, "", "", STACK, "", 0, 5 end
C_Item.GetItemCount = function(id, bank) return count(WHO, 0, 5, id) + (bank and count(WHO, 6, 14, id) or 0) end
GetMoney = function() return MONEY end
-- the post
function GetInboxNumItems() return #INBOX[WHO] end
function GetInboxHeaderInfo(i) local m = INBOX[WHO][i]; return nil, nil, m.from, m.subject or "", 0, m.cod or 0, m.days or 29, #m.items end
function GetInboxInvoiceInfo(i) local m = INBOX[WHO][i]; if m.bid then return "buyer", NAME[m.items[1][1]], "X", m.bid, m.bid, 0, 0, 0, 0, 0, m.items[1][2] end end
function GetInboxItem(i, a) local x = INBOX[WHO][i] and INBOX[WHO][i].items[a]; if x then return NAME[x[1]], x[1], 0, x[2] end end
function TakeInboxItem(i, a) local m = INBOX[WHO][i]; assert((m.cod or 0) == 0); local x = table.remove(m.items, a); assert(give(WHO, 0, x[1], x[2]) == 0, "bags full"); if #m.items == 0 then table.remove(INBOX[WHO], i) end fire("MAIL_INBOX_UPDATE") end
function HasSendMailItem(k) return ATTACHED[k] ~= nil end
function ClickSendMailItemButton(k) assert(CURSOR and not ATTACHED[k] and k <= 12); info(CURSOR[3], CURSOR[4]).locked = true; ATTACHED[k] = CURSOR; CURSOR = nil end
function ClearSendMail() for _, x in pairs(ATTACHED) do info(x[3], x[4]).locked = nil end ATTACHED = {} end
function GetSendMailPrice() return 30 end
function SendMail(to, subject) if REFUSE then return fire("MAIL_FAILED") end
    local m = { from = WHO, subject = subject, items = {} }
    for k = 1, 12 do local x = ATTACHED[k]; if x then local from = info(x[3], x[4]); from.locked = nil; from[2] = from[2] - x[2]; if from[2] == 0 then bag(x[3])[x[4]] = nil end m.items[#m.items + 1] = { x[1], x[2] } end end
    ATTACHED = {}; MONEY = MONEY - 30; LETTERS[#LETTERS + 1] = to .. ":" .. #m.items; if SLOW then SLOW[#SLOW + 1] = { to, m } else table.insert(INBOX[to], m) end; fire("MAIL_SEND_SUCCESS") end
-- the auction house
AH = { [701] = 100, [704] = 50, [702] = 900 }
QUOTE = function(id, n) ASKED[#ASKED + 1] = { id, n }; if not NOANSWER then PENDING = { AH[id], AH[id] * n } end end      -- the answer comes a moment later, as it does in the game
function pump() local p = PENDING; PENDING = nil; if p then fire("COMMODITY_PRICE_UPDATED", p[1], p[2]) end end
C_AuctionHouse.ConfirmCommoditiesPurchase = function(id, n) PAID[#PAID + 1] = id .. "x" .. n; MONEY = MONEY - AH[id] * n; table.insert(INBOX[WHO], { from = "AH", subject = "Auction won", bid = AH[id], items = { { id, n } } }); fire("COMMODITY_PURCHASE_SUCCEEDED") end
C_AuctionHouse.CancelCommoditiesPurchase = function() end
ItemLocation.CreateFromBagAndSlot = function(_, b, s) return { id = C_Container.GetContainerItemInfo(b, s).itemID } end
C_AuctionHouse.GetAvailablePostCount = function(l) return count(WHO, 0, 5, l.id) end
LIVE = { { unitPrice = 5000, quantity = 300 } }
C_AuctionHouse.GetNumCommoditySearchResults, C_AuctionHouse.GetCommoditySearchResultInfo = function() return #LIVE end, function(_, i) return LIVE[i] end
-- a vendor
GetMerchantNumItems = function() return 2 end
GetMerchantItemID = function(i) return ({ 705, 703 })[i] end
GetMerchantItemMaxStack = function() return 20 end
C_MerchantFrame.GetItemInfo = function() return { price = 25, stackCount = 5, numAvailable = -1 } end
BUYVENDOR = function(i, n) MONEY = MONEY - n * 5; give(WHO, 0, GetMerchantItemID(i), n) end
-- crafting
WAYS = { [9700] = { 700, { 701, 2, 702, 1, 703, 1 } }, [9702] = { 702, { 704, 2 } } }
C_TradeSkillUI = { IsTradeSkillReady = function() return WINDOW ~= nil end, GetBaseProfessionInfo = function() return { professionID = WINDOW } end,
    CraftRecipe = function(spell, n) MADE[#MADE + 1] = spell .. "x" .. n; for _ = 1, n do local w = WAYS[spell]; for k = 1, #w[2], 2 do use(WHO, w[2][k], w[2][k + 1]) end give(WHO, 0, w[1], 1); fire("UNIT_SPELLCAST_SUCCEEDED", "player", "x", spell) end end }
function switch(who) fire("PLAYER_LOGOUT"); WHO = who; WINDOW = nil; fire("PLAYER_LOGIN"); NS.Hold(); NS.Refresh() end
function bank(first) fire("BANKFRAME_OPENED"); fire("BANKFRAME_CLOSED") end
function steps(who) local t = {}; for _, s in ipairs(NS.Steps(who or WHO)) do t[#t + 1] = s.kind .. ":" .. (s.goods and s.why or s.job and s.n .. " " .. s.job.name or (s.n .. " " .. NAME[s.id])) end table.sort(t); return table.concat(t, " / ") end
function go(kind) NS.Hold(); for _, s in ipairs(NS.Steps(WHO)) do if s.kind == kind then NS.DoStep(s, function(m) LAST = m end); pump(); NS.Hold(); return LAST end end error("no step: " .. kind .. " in " .. steps()) end

MarketTrader_Data.items = { [700] = { "Flask", 5000, 5000, 400, 900, "Moving", 0, false, 28, 5, 400 }, [701] = { "Herb", 100, 100, 900, 900, "Moving", 0, false, 28, 1, 900 }, [702] = { "Oil", 900, 900, 90, 90, "Moving", 0, false, 28, 1, 90 },
    [703] = { "Vial", 0, 0, 0, 0, "Vendor" }, [704] = { "Eel", 50, 50, 900, 900, "Moving", 0, false, 28, 1, 900 } }
MarketTrader_Data.book = { [700] = { 5000, 300 }, [701] = { 100, 900 }, [702] = { 900, 90 }, [704] = { 50, 900 } }
MarketTrader_Data.vendor, MarketTrader_Data.hold, MarketTrader_Data.timed, MarketTrader_Data.rules = { [703] = 6 }, {}, {}, { fee = 0 }
MarketTrader_Data.recipes = { { 700, 1, "alchemy", 300, 0, { 701, 2, 702, 1, 703, 1 } }, { 702, 1, "alchemy", 200, 0, { 704, 2 } } }
MarketTrader_Data.crafts = { { 700, 1, 12, 310, 4999, 1, 50000, 95, "List it now: it is around its usual price.", "alchemy", 300, 0 } }
MarketTraderDB.prof = { Alch = { alchemy = 300 } }; MarketTraderDB.known = { ["Alch/alchemy"] = "K|1|Alch|alchemy|700,702" }; MarketTraderDB.spell = { [700] = 9700, [702] = 9702 }
MarketTraderDB.hold, MarketTraderDB.bank, MarketTraderDB.mail, MarketTraderDB.transit, MarketTraderDB.log = {}, {}, {}, {}, {}
"""
GAME = base.GAME.replace("StartCommoditiesPurchase = function() end", "StartCommoditiesPurchase = function(id, n) if QUOTE then QUOTE(id, n) end end").replace("function BuyMerchantItem() end", "function BuyMerchantItem(i, n) if BUYVENDOR then BUYVENDOR(i, n) end end")


@unittest.skipUnless(base.lua51, "lupa is not installed")
class Crafting(unittest.TestCase):
    def setUp(self):
        old, base.GAME = base.GAME, GAME
        try: base.Addon.setUp(self)
        finally: base.GAME = old
        self.x(WORLD + "switch('Alch'); switch('Bankalt')")
    def x(self, code): return self.lua.execute(code)
    def e(self, code): return self.lua.eval(code)
    def n(self, who, item, first=0, last=5): return self.e(f"count('{who}', {first}, {last}, {item})")

    def test_from_buying_to_selling_on_two_characters(self):
        self.x("give('Bankalt', 6, 701, 6); bank(); MarketTraderDB.seller = 'Bankalt'")
        self.assertIn("5 Flask added for Alch", self.e("NS.AddJob(700, 5)"))
        self.assertEqual([(j.name, j.left, j.sub) for j in self.e("MarketTraderDB.queue").values()], [("Flask", 5, None), ("Oil", 5, 700)])    # the oil is far cheaper to make
        self.assertEqual(self.e("steps()"), "buy:10 Eel / buy:4 Herb / fetch:6 Herb / vendor:5 Vial")
        self.assertEqual(self.e("steps('Alch')"), "")
        self.x("bank()"); self.assertEqual(self.n("Bankalt", 701), 6)                                                                          # the bank gives it up by itself
        self.assertIn("Open the auction house first", self.e("go('buy')"))
        self.x("fire('AUCTION_HOUSE_SHOW')")
        self.assertIn("4 Herb for 4s, 1s each. Press Confirm", self.e("go('buy')")); self.assertEqual(self.e("#PAID"), 0)                      # asking is not buying
        self.assertIn("Bought 4 Herb", self.e("go('buy')")); self.x("go('buy'); go('buy')"); self.assertEqual(list(self.e("PAID").values()), ["701x4", "704x10"])
        self.assertEqual(self.e("steps()"), "collect:4 Herb, 10 Eel / send:6 Herb / vendor:5 Vial")                                             # nothing is bought twice while it is in the post
        self.x("fire('AUCTION_HOUSE_CLOSED'); fire('MERCHANT_SHOW')"); self.assertIn("Bought 5 Vial for 25c", self.e("go('vendor')")); self.x("fire('MERCHANT_CLOSED')")
        self.x("fire('MAIL_SHOW'); fire('MAIL_INBOX_UPDATE')"); self.assertIn("Collected 14.", self.e("go('collect')"))
        self.assertEqual(self.e("steps()"), "send:10 Herb, 5 Vial, 10 Eel"); self.assertIn("Sent to Alch: 10 Herb, 5 Vial, 10 Eel.", self.e("go('send')")); self.assertEqual(self.e("steps()"), "")
        self.assertEqual(self.e("steps('Alch')"), "collect:10 Herb, 5 Vial, 10 Eel")
        self.x("fire('MAIL_CLOSED'); SAID = {}; switch('Alch')"); self.assertTrue(any("Alch has 1 crafting step to do. First: collect from the mailbox" in s for s in self.e("SAID").values()), list(self.e("SAID").values()))
        self.x("fire('MAIL_SHOW'); fire('MAIL_INBOX_UPDATE')"); self.assertIn("Collected 25.", self.e("go('collect')")); self.x("fire('MAIL_CLOSED')")
        self.assertEqual(self.e("steps()"), "craft:5 Oil"); self.assertIn("Opening Alchemy", self.e("go('craft')")); self.assertEqual(self.e("#MADE"), 0)
        self.x("WINDOW = 171; fire('TRADE_SKILL_SHOW'); pump(); NS.Hold()"); self.assertEqual(self.e("steps()"), "craft:5 Flask")      # 100: crafts once the window is open
        self.x("SAID = {}; go('craft')"); self.assertEqual(list(self.e("MADE").values()), ["9702x5", "9700x5"]); self.assertTrue(any("Flask finished. List it now" in s for s in self.e("SAID").values()))
        self.assertEqual(self.e("steps()"), "send:5 Flask"); self.assertEqual([(j.name, j.left, j.made) for j in self.e("MarketTraderDB.queue").values()], [("Flask", 0, 5)])
        self.x("fire('MAIL_SHOW'); go('send'); fire('MAIL_CLOSED'); switch('Bankalt'); fire('MAIL_SHOW'); fire('MAIL_INBOX_UPDATE'); go('collect'); fire('MAIL_CLOSED')")
        self.assertEqual(self.e("steps()"), "list:5 Flask"); self.assertEqual(self.n("Bankalt", 700), 5)
        self.x("fire('AUCTION_HOUSE_SHOW'); go('list'); fire('COMMODITY_SEARCH_RESULTS_UPDATED', 700)"); self.assertEqual((self.e("NS.sale.id"), self.e("NS.sale.qty")), (700, 5)); self.assertEqual(self.e("#POSTS"), 0)
        self.x("NS.Post('5', NS.Money(NS.sale.price)); fire('AUCTION_HOUSE_AUCTION_CREATED', 1)"); self.assertEqual(self.e("#MarketTraderDB.queue"), 0)                         # listed: the job is done

    def test_hold_says_so_and_is_not_offered_for_listing(self):
        self.x("MarketTraderDB.queue = { { id = 700, name = 'Flask', prof = 'alchemy', who = 'Bankalt', left = 0, per = 1, parts = { 701, 2 }, made = 5, cost = 310, at = T } }; give('Bankalt', 0, 700, 5); NS.Hold()")
        self.assertEqual(self.e("steps()"), "list:5 Flask"); self.assertTrue(self.e("NS.Timing(700, 310).now"))
        self.x("MarketTrader_Data.hold = { [700] = { 6000, 3, 88 } }"); self.assertEqual(self.e("steps()"), ""); self.assertEqual(self.e("NS.Timing(700, 310).text"), "Hold. The price is 50s now. It usually reaches 60s within 3 days, so waiting should pay.")
        row = self.e("NS.JobRows()[3]"); self.assertEqual(self.e("NS.JobRows()[1].head"), "Bankalt"); self.assertIn("From", self.e("NS.JobRows()[2].title")); self.assertIn("Not the time to sell", row.deal); self.assertIn("Costs about 3s 10c each. Hold.", row.why)
        # Well under its usual price, even though it cost next to nothing to make.
        self.x("MarketTrader_Data.hold = {}; MarketTrader_Data.items[700][3] = 6500"); self.assertFalse(self.e("NS.Timing(700, 10).now")); self.assertIn("Hold.", self.e("NS.Timing(700, 10).text"))
        self.x("MarketTrader_Data.items[700][3] = 5000"); self.assertIn("would lose money", self.e("NS.Timing(700, 4900).text")); self.assertFalse(self.e("NS.Timing(700, 4900).now"))
        self.x("MarketTraderDB.made[700] = { 4900, T }"); self.assertEqual(next(r.state for r in self.e("NS.SellList()").values() if r.id == 700), 4)          # the Sell page agrees

    def test_buying_never_happens_without_the_second_click(self):
        self.x("NS.AddJob(700, 5); fire('AUCTION_HOUSE_SHOW'); AH[701] = 200"); m = self.e("go('buy')"); self.assertIn("10 Herb for 20s, 2s each.", m); self.assertIn("100% more than expected", m)
        self.x("fire('AUCTION_HOUSE_CLOSED'); fire('AUCTION_HOUSE_SHOW'); go('buy')"); self.assertEqual(self.e("#PAID"), 0)                                       # closing the window forgets the offer
        self.x("fire('COMMODITY_PRICE_UNAVAILABLE')"); self.assertIn("Nothing was bought", self.e("LAST")); self.assertIsNone(self.e("NS.Offer()"))
        self.x("NOANSWER = true; go('buy')"); self.x("for _, f in ipairs(LATE) do f() end"); self.assertIn("Press Buy again", self.e("LAST")); self.assertEqual(self.e("#PAID"), 0)

    def test_post_problems(self):
        self.x("NS.AddJob(700, 5); give('Bankalt', 0, 701, 30); NS.Hold()"); self.assertIn("Open a mailbox first", self.e("go('send')"))
        self.x("fire('MAIL_SHOW'); REFUSE = true"); self.assertIn("Nothing was sent. The game refused", self.e("go('send')")); self.assertEqual(self.n("Bankalt", 701), 30); self.assertFalse(self.e("HasSendMailItem(1)")); self.assertFalse(self.e("CursorHasItem()"))
        self.x("REFUSE = nil; ATTACHED[1] = { 705, 1, 0, 1 }"); self.assertIn("already something attached", self.e("go('send')")); self.x("ATTACHED = {}; MONEY = 5"); self.assertIn("can't afford", self.e("go('send')"))
        # Only what Alch needs goes: 10 of the 30. A slow letter counts as on its way, so it isn't sent or bought again.
        self.x("MONEY = 10 ^ 8; SLOW = {}"); self.assertIn("Sent to Alch: 10 Herb.", self.e("go('send')")); self.assertEqual(self.n("Bankalt", 701), 20); self.assertNotIn("Herb", self.e("steps()")); self.assertEqual(self.e("steps('Alch')"), "collect:10 Herb")
        self.x("switch('Alch'); fire('MAIL_SHOW')"); self.assertIn("Not here yet", self.e("go('collect')"))
        self.x("table.insert(INBOX.Alch, SLOW[1][2]); table.insert(INBOX.Alch, 1, { from = 'Stranger', cod = 500, items = { { 701, 20 } } }); fire('MAIL_INBOX_UPDATE')"); self.assertIn("Collected 10.", self.e("go('collect')")); self.assertEqual((self.n("Alch", 701), self.e("#INBOX.Alch")), (10, 1))    # not the one that asks for money
        self.x("NS.Hold()"); self.assertEqual(self.e("#MarketTraderDB.sent"), 0)

    def test_many_stacks_take_several_letters(self):
        self.x("WORLD.Bankalt[0].size = 30; NS.AddJob(700, 150); give('Bankalt', 0, 701, 300); NS.Hold(); fire('MAIL_SHOW')"); self.assertIn("300 Herb", self.e("go('send')")); self.assertEqual(list(self.e("LETTERS").values()), ["Alch:12", "Alch:3"])

    def test_adding_and_removing(self):
        self.assertIn("from 1 to 100000", self.e("NS.AddJob(700, 0)")); self.x("NS.AddJob(700, 5); NS.AddJob(700, 5)"); self.assertEqual([(j.name, j.left) for j in self.e("MarketTraderDB.queue").values()], [("Flask", 10), ("Oil", 10)])
        self.x("NS.RemoveJob(MarketTraderDB.queue[1])"); self.assertEqual(self.e("#MarketTraderDB.queue"), 0)
        self.setUp(); self.x("MarketTraderDB.known = { ['Alch/alchemy'] = 'K|1|Alch|alchemy|702' }; MarketTraderDB.spell = {}"); self.assertIn("None of your characters can make this yet", self.e("NS.AddJob(700, 5)"))

    def test_ammunition_made_200_at_a_time(self):
        self.x("MarketTrader_Data.recipes[1][2] = 200"); self.assertIn("15600 Flask added", self.e("NS.AddJob(700, 15600)")); self.assertEqual((self.e("MarketTraderDB.queue[1].left"), self.e("MarketTraderDB.queue[1].per")), (78, 200))
        self.assertIn("buy:156 Herb", self.e("steps()"))

    # 142: a craft that no longer passes your thresholds says so; 143: Buy on each ingredient line, two clicks.
    def test_buy_from_the_list_and_threshold_warning(self):
        self.x("NS.AddJob(700, 3)")
        rows = lambda: list(self.e("NS.JobRows()").values())
        herb = next(r for r in rows() if r.part and "Herb" in r.title)
        self.assertEqual((herb.step.kind, herb.step.n, herb.step.label), ("buy", 6, "Buy"))
        vial = next(r for r in rows() if r.part and "Vial" in r.title); self.assertEqual(vial.step.kind, "vendor")
        job = next(r for r in rows() if r.job and not r.job.sub); self.assertNotIn("now:", job.deal)
        self.x("MarketTraderDB.thr = { craftLeast = 1000000 }")
        job = next(r for r in rows() if r.job and not r.job.sub); self.assertIn("now:", job.deal); self.assertIn("under your 100g least", job.why)
        herb = next(r for r in rows() if r.part and "Herb" in r.title); self.assertEqual((herb.step.label, herb.step.wait), ("Buy", True)); self.assertIn("each", herb.step.warned)
        self.x("NS.Open('main'); click('Crafting'); MarketTraderFrame.Crafting.mine.scripts.OnClick(); fire('AUCTION_HOUSE_SHOW')")
        self.x("for _, r in ipairs(MarketTraderFrame.Crafting.table.rows) do if r:IsShown() and r.x and r.x.part and r.x.title:find('Herb') then r.buttons[1].scripts.OnClick() end end; pump()")
        self.assertIn("Press Confirm", self.e("MarketTraderFrame.Crafting.note.text")); self.assertEqual(self.e("#PAID"), 0)
        # 144: the Buy that isn't suggested is dim but works; 145: a Confirm that sinks the craft is orange; 146: buttons explain themselves
        self.x("NS.DealPrice(800); NS.Refresh(); for _, r in ipairs(MarketTraderFrame.Crafting.table.rows) do if r:IsShown() and r.x and r.x.part and r.x.title:find('Herb') then B = r.buttons[1] end end")
        self.assertEqual(self.e("B.look"), "warn"); self.assertEqual(self.e("PLAIN(B.text)"), "Confirm")      # 2s dearer than planned sinks the craft under the 100g least
        self.x("GameTooltip.lines = nil; B.scripts.OnEnter(B)")
        self.x("NS.DealClosed(); NS.Refresh(); for _, r in ipairs(MarketTraderFrame.Crafting.table.rows) do if r:IsShown() and r.x and r.x.part and r.x.title:find('Herb') then B = r.buttons[1] end end")
        self.assertEqual(self.e("B.look"), "dim"); self.assertEqual(self.e("PLAIN(B.text)"), "Buy")
        self.x("local real = NS.ShowTip; NS.ShowTip = function(_, _, a, b) TIPT, TIPL = a, b end; B.scripts.OnEnter(B); NS.ShowTip = real")
        self.assertIn("Not suggested", " ".join(self.e("TIPL").values())); self.assertIn("Buy 6 Herb", self.e("TIPT"))

    def test_page(self):
        self.x("""NS.Open('main'); click('Crafting'); P = MarketTraderFrame.Crafting; function typed(b, s) if b.Type then b:Type(s) else b.text = s; b.scripts.OnTextChanged(b, true) end end; W = P.table.rows
            function cells(i) local t = {}; for _, c in ipairs(W[i].cells) do if c:IsShown() then t[#t + 1] = PLAIN(c.text) end end return table.concat(t, ' | ') end""")
        self.assertTrue(self.e("cells(1)").endswith("Flask | Now | 3s 10c | 49s 99c | +5g | +44s 44c")); self.assertTrue(self.e("W[1].x.best")); self.assertEqual(self.e("W[1].box.text"), "12")
        self.assertIn("Alch knows it.", self.e("table.concat(select(2, P.table.tip(W[1].x)), ' ')"))
        self.x("typed(W[1].box, '3')"); self.assertIn("+1g 25s", self.e("cells(1)")); self.x("click('Add')"); self.assertEqual(self.e("MarketTraderDB.queue[1].left"), 3); self.assertIn("3 Flask added for Alch", self.e("P.note.text"))
        self.x("P.mine.scripts.OnClick()"); self.assertEqual(self.e("P.mine.label and P.mine.label.text or P.mine.text"), "My list (1)"); t = [self.e(f"PLAIN(P.table.rows[{i}].cells[1].text)") for i in range(1, 5)]; self.assertEqual(t, ["- Bankalt (you)", "   Buy 6 Herb", "   Buy 3 Vial from a vendor", "   Buy 6 Eel"])
        tree = [self.e(f"PLAIN(NS.JobRows()[{i}].title)") for i in range(1, self.e("#NS.JobRows()") + 1)]; self.assertIn("   From Worth making", tree); self.assertIn("      Flask  3 to make", tree); self.assertIn("         6 Herb", tree[tree.index("      Flask  3 to make"):])
        self.x("fire('AUCTION_HOUSE_SHOW'); click('Buy'); pump()"); self.assertIn("Press Confirm", self.e("P.note.text")); self.x("click('Confirm')"); self.assertEqual(list(self.e("PAID").values()), ["701x6"])
        self.x("click('Remove')"); self.assertIn("Click Sure? to remove the 1 craft from Worth making", self.e("P.note.text")); self.assertEqual(self.e("#MarketTraderDB.queue"), 2)   # 110: asks first
        self.x("click('Sure?')"); self.assertEqual(self.e("#MarketTraderDB.queue"), 0); self.assertIn("Removed 1 from Worth making.", self.e("P.note.text"))
        self.x("P.worth.scripts.OnClick(); MarketTrader_Data.hold = { [700] = { 6000, 3, 88 } }; NS.Refresh()"); self.assertIn("Hold 1d", self.e("cells(1)"))            # a better price is coming: still offered, with the hold advice


    def test_cooldowns(self):
        self.x("""COOLS = {}; function GetTime() return T - 1797000000 end
            C_Spell = { GetSpellName = function(id) return ({ [9700] = "Transmute: Flask", [9702] = "Oil" })[id] end, GetSpellCooldown = function(id) return COOLS[id] or { startTime = 0, duration = 0 } end }
            switch('Alch'); COOLS[9700] = { startTime = GetTime() - 100, duration = 172800 }; NS.ReadCooldowns()""")
        self.assertEqual(self.e("MarketTraderDB.cool.Alch[9700].ready - T"), 172700); self.assertIsNone(self.e("MarketTraderDB.cool.Alch[9702]"))      # only ones known to have a cooldown
        self.x("switch('Bankalt')"); r = self.e("NS.CooldownRows()[1]"); self.assertEqual((r.who, r.name, self.e("NS.Until(NS.CooldownRows()[1].ready)")), ("Alch", "Transmute: Flask", "Ready in 1d 23h"))
        self.assertIn("Worth about +", self.e("PLAIN(NS.WorthText(NS.CooldownRows()[1]))")); self.assertNotIn("cooldown", self.e("steps('Alch')"))
        self.assertIn("Q|", self.e("NS.Export()")); self.assertIn("|Alch|9700~", self.e("NS.Export()"))
        # Two days on, it's ready: said at login, marked on the icon, and offered on that character's list.
        self.x("T = T + 2 * 86400; COOLS = {}; SAID = {}; switch('Alch'); NS.TellCooldowns()"); self.assertTrue(any("ready to craft: Transmute: Flask (+" in x for x in self.e("SAID").values()))
        self.assertEqual(list(self.e("NS.ReadyNow()").values()), ["Alch: Transmute: Flask"]); self.assertIn("cooldown:", self.e("steps()"))
        self.x("for _, s in ipairs(NS.Steps('Alch')) do if s.kind == 'cooldown' then NS.DoStep(s, function(m) LAST = m end) end end"); self.assertIn("1 Flask added for Alch", self.e("LAST"))
        # A recipe that turns out to have one is remembered after the first craft.
        self.x("COOLS[9702] = { startTime = GetTime(), duration = 3600 }; NS.CooldownCast(9702)"); self.assertEqual(self.e("MarketTraderDB.coolSpells[9702]"), 3600); self.assertEqual(self.e("MarketTraderDB.cool.Alch[9702].ready - T"), 3600)
        # Crafts that share a timer show once, as the one that pays best.
        self.x("COOLS[9700] = { startTime = GetTime(), duration = 3600 }; NS.ReadCooldowns()"); rows = [r for r in self.e("NS.CooldownRows()").values() if r.who == "Alch"]
        self.assertEqual(len(rows), 1); self.assertEqual(rows[0].shared, 2); self.assertIn("Shares its timer with 1 other craft", self.e("NS.WorthText(NS.CooldownRows()[1])"))
        self.x("NS.Open('main'); click('Crafting'); MarketTraderFrame.Crafting.cools.scripts.OnClick()"); R = "MarketTraderFrame.Crafting.table.rows[1]"; self.assertEqual(self.e(f"{R}.cells[2].text"), "Alch"); self.assertIn("1h 0m", self.e(f"PLAIN({R}.cells[3].text)"))

    # Recipes to buy for when their ingredients are cheap: how cheap, whether to wait, and when they're usually cheapest.
    def test_watch_list(self):
        self.x("MarketTrader_Data.utc = 0")                                                        # T is a Wednesday at midnight
        self.assertIn("Watching Flask", self.e("NS.Watch(700, true)")); x = self.e("NS.WatchInfo(700)")
        self.assertEqual((x.now, x.usual, x.under, x.alert, x.advice, x.who, x.n), (1106, 1106, 0, False, "Not yet", "Alch", 12))     # 2 Herb, 1 Oil and a Vial from the vendor
        self.x("MarketTrader_Data.items[701][2] = 50; MarketTrader_Data.items[702][2] = 700"); x = self.e("NS.WatchInfo(700)")
        self.assertEqual((x.now, x.under, x.saves, x.total, x.advice), (806, 27.1, 300, 3600, "Buy now"))
        self.assertEqual(self.e("NS.WatchLine(NS.WatchInfo(700))"), "Ingredients 27.1% under usual: 8s 6c instead of 11s 6c a craft, saving 3s. 36s saved on 12.")
        self.assertEqual(self.e("NS.WatchBest(NS.WatchInfo(700))"), "Not enough history yet to say when it's cheapest.")
        # Both are usually 10% cheaper at 06:00, and on Fridays.
        self.x("""local h = {}; for k = 1, 24 do h[k] = k == 7 and 900 or 1000 end
            MarketTrader_Data.cheap = { [701] = { 4, 4, 3, { 1000, 1000, 1000, 1000, 900, 1000, 1000 }, 6, 20, 18, h }, [702] = { 4, 4, 4, { 1000, 1000, 1000, 1000, 900, 1000, 1000 }, 6, 20, 19, h } }""")
        x = self.e("NS.WatchInfo(700)"); self.assertEqual(x.advice, "Could wait")
        self.assertIn("Could wait: usually about 19% cheaper Friday around 06:00 (in 2 days).", self.e("NS.WatchAdvice(NS.WatchInfo(700))"))
        self.assertIn("Usually cheapest Friday around 06:00: about 6s 54c a craft, 19% under now. That held 97% of the time.", self.e("NS.WatchBest(NS.WatchInfo(700))"))
        self.assertEqual(self.e("NS.CheapText(701)"), "Usually cheapest Friday around 06:00, about 19% under now (in 2 days). That held 75% of the time.")
        self.x("MarketTrader_Data.items[702][7] = -12; MarketTrader_Data.supply = { [701] = T - 86400 }"); a = self.e("NS.WatchAdvice(NS.WatchInfo(700))")
        self.assertIn("down 11% over 3 days and may keep falling", a); self.assertIn("Blizzard raised the supply of Herb on 15 Dec", a)       # 11%: the vial never changes
        # Told at login, and at the auction house once for each price update.
        self.x("SAID = {}; switch('Alch')"); said = [s for s in self.e("SAID").values() if "Watch list" in s]; self.assertEqual(len(said), 1); self.assertIn("Watch list: Flask for Alch. Ingredients 27.1% under usual", said[0])
        self.x("SAID = {}; fire('AUCTION_HOUSE_SHOW'); fire('AUCTION_HOUSE_CLOSED'); fire('AUCTION_HOUSE_SHOW')"); self.assertEqual(sum("Watch list" in s for s in self.e("SAID").values()), 1)
        # For yourself: keep 5, and 2 are already held.
        self.x("NS.WatchPurpose(700); give('Alch', 0, 700, 2); NS.Hold()"); x = self.e("NS.WatchInfo(700)"); self.assertEqual((x.purpose, x.keep, x.have, x.n), ("me", 5, 2, 3))
        self.assertIn("|all|700~Alch~me~5~", self.e("NS.Export()"))
        # On the Shopping page.
        self.x("""MarketTraderDB.ui.main.w = 1300; NS.Open('main'); NS.ApplyUI(); click('Shopping'); P = MarketTraderFrame.Shopping; P.watching.scripts.OnClick(); W = P.table.rows
            function cells(i) local t = {}; for _, c in ipairs(W[i].cells) do if c:IsShown() then t[#t + 1] = PLAIN(c.text) end end return table.concat(t, ' | ') end""")
        self.assertEqual(self.e("cells(1)"), "Flask for Alch | Me | 27.1% | 3s | 9s | Could wait | Fri 06:00"); self.assertEqual(self.e("W[1].box.text"), "5")
        self.assertIn("1 of 1 with ingredients 5%+ under usual", self.e("PLAIN(P.note:GetText())"))
        self.assertIn("Herb x2: 50c each, usually 1s.", self.e("PLAIN(table.concat(select(2, P.table.tip(W[1].x)), ' '))"))
        self.x("W[1].box.text = '8'; W[1].box.scripts.OnTextChanged(W[1].box, true); NS.Refresh()"); self.assertEqual(self.e("NS.WatchInfo(700).n"), 6)
        self.x("W[1].buttons[2].scripts.OnClick()"); self.assertIn("6 Flask added for Alch", self.e("PLAIN(P.note:GetText())"))
        self.assertEqual(self.e("NS.WatchInfo(700).n"), 0)                                         # what's on My list counts as held
        self.x("W[1].buttons[1].scripts.OnClick()"); self.assertEqual(self.e("NS.WatchInfo(700).purpose"), "profit")
        # Its shopping list says when each ingredient is usually cheapest; Stop watching takes it off.
        self.x("P.shop.scripts.OnClick(); NS.DB.shop.id = 700; NS.Refresh()"); self.assertIn("Usually cheapest Friday around 06:00", self.e("(function() for _, r in ipairs(P.rows) do if r:IsShown() and PLAIN(r.title.text):find('Herb') then return PLAIN(r.why.text) end end end)()"))
        self.x("SlashCmdList.MARKETTRADER('watch')"); self.assertTrue(self.e("P.watch")); self.x("SlashCmdList.MARKETTRADER('shop')"); self.assertFalse(self.e("P.watch"))
        self.assertEqual(self.e("PLAIN(P.watchOne.text)"), "Stop watching"); self.x("P.watchOne.scripts.OnClick()"); self.assertIsNone(self.e("MarketTraderDB.watch[700]")); self.assertEqual(self.e("PLAIN(P.watchOne.text)"), "Watch")

    # Made to sell: only the next batch comes out of the mailbox. Attachments come whole, so it takes the first letter of 20.
    def test_mailbox_gives_only_the_next_batch(self):
        self.x("""MarketTraderDB.seller = 'Bankalt'; NS.AddJob(700, 40); MarketTraderDB.queue[1].made, MarketTraderDB.queue[1].left = 40, 0; MarketTraderDB.queue[2] = nil
            for _ = 1, 2 do table.insert(INBOX.Bankalt, { from = 'Alch', subject = 'Flask', items = { { 700, 20 } } }) end
            fire('MAIL_SHOW'); fire('MAIL_INBOX_UPDATE'); NS.Hold()""")
        self.assertIn("collect:8 Flask", self.e("steps()"))                                       # a quarter of what sells in 2 hours: 8
        self.assertIn("Collected 20.", self.e("go('collect')")); self.assertEqual(self.e("#INBOX.Bankalt"), 1); self.assertEqual(self.n("Bankalt", 700), 20)

    # The Mail panel opens with the mailbox: what to take, what to send (after asking), and what stays in the post.
    def test_mail_panel(self):
        self.x("""MailFrame = CreateFrame('Frame', 'MailFrame', UIParent); MailFrame:SetSize(340, 420); MailFrame:SetPoint('TOPLEFT', 20, -100)
            MarketTraderDB.seller = 'Bankalt'; NS.AddJob(700, 5); give('Bankalt', 0, 701, 30); give('Bankalt', 0, 702, 10)
            table.insert(INBOX.Bankalt, { from = 'AH', subject = 'Auction won', items = { { 704, 3 } } })
            NS.Log('B', 14227, 'Silk', 4, 4000, 'timed3', 9000, T + 3 * 86400); table.insert(INBOX.Bankalt, { from = 'AH', subject = 'Auction won', items = { { 14227, 4 } } })
            MailFrame:Show(); fire('MAIL_SHOW'); fire('MAIL_INBOX_UPDATE'); M = MarketTraderMailFrame
            function rows() local t = {}; for _, r in ipairs(M.rows) do if r:IsShown() then t[#t + 1] = PLAIN(r.title.text) .. (r.act:IsShown() and ' [' .. PLAIN(r.act.text) .. ']' or '') end end return table.concat(t, ' / ') end""")
        self.assertTrue(self.e("NS.IsOpen('mail')")); r = self.e("rows()")
        self.assertIn("Send / To Alch [Send...]", r); self.assertIn("Kept here / 4 Item 14227", r)
        self.assertIn("Take [Take all of these] / 3 Eel [Take]", r)                                   # good to sell now
        self.assertEqual("10 Herb, 5 Oil for 5 Flask and 5 Oil.", self.e("(function() for _, x in ipairs(M.rows) do if PLAIN(x.title.text) == 'To Alch' then return PLAIN(x.why.text) end end end)()"))
        # Sending asks first; Not now sends nothing.
        self.x("for _, x in ipairs(M.rows) do if PLAIN(x.title.text) == 'To Alch' then x.act.scripts.OnClick() end end"); self.assertTrue(self.e("M.ask:IsShown()"))
        self.assertEqual(self.e("PLAIN(M.ask.text.text)").split("\n")[0], "Send 10 Herb, 5 Oil to Alch for 5 Flask and 5 Oil?")
        self.x("M.ask.no.scripts.OnClick()"); self.assertFalse(self.e("M.ask:IsShown()")); self.assertEqual(self.e("#LETTERS"), 0)
        self.x("for _, x in ipairs(M.rows) do if PLAIN(x.title.text) == 'To Alch' then x.act.scripts.OnClick() end end; M.ask.yes.scripts.OnClick(); pump()")
        self.assertEqual(self.e("LETTERS[1]"), "Alch:2"); self.assertIn("Sent to Alch: 10 Herb, 5 Oil.", self.e("PLAIN(M.note.text)"))
        # Take only what's listed; the investment stays in the post.
        self.x("for _, x in ipairs(M.rows) do if PLAIN(x.title.text) == '3 Eel' then x.act.scripts.OnClick() end end; pump()"); self.assertIn("Collected 3.", self.e("PLAIN(M.note.text)"))
        self.assertEqual(self.e("#INBOX.Bankalt"), 1)
        # Settings: who gets what. A nominated crafter is used when they know the recipe.
        self.x("M.setView.scripts.OnClick()"); self.assertIn("Trading character: Bankalt [Change]", self.e("rows()")); self.assertIn("Alchemy: whoever knows the recipe [Change]", self.e("rows()"))
        self.x("NS.MailSet().keep = false; M.mailView.scripts.OnClick()"); self.assertIn("4 Item 14227 [Take]", self.e("rows()"))
        self.x("fire('MAIL_CLOSED')"); self.assertFalse(self.e("NS.IsOpen('mail')"))
        self.x("MarketTraderDB.ui.mailDock = false; fire('MAIL_SHOW')"); self.assertFalse(self.e("NS.IsOpen('mail')"))
        # A nominated crafter makes it when they know the recipe; otherwise whoever knows it.
        self.x("MarketTraderDB.queue = {}; MarketTraderDB.prof.Bankalt = { alchemy = 300 }; MarketTraderDB.known['Bankalt/alchemy'] = 'K|1|Bankalt|alchemy|700'; NS.MailSet().crafter.alchemy = 'Bankalt'")
        self.assertIn("added for Bankalt", self.e("NS.AddJob(700, 1)"))
        self.x("MarketTraderDB.queue = {}; MarketTraderDB.known['Bankalt/alchemy'] = 'K|1|Bankalt|alchemy|702'"); self.assertIn("added for Alch", self.e("NS.AddJob(700, 1)"))

    def test_rough_prices_after_a_scan(self):
        self.x("MarketTrader_Data.timed = { { 3, 701, 100, 90, 160, 400, 80, 0 } }; MarketTrader_Data.book[701] = { 90, 50, 95, 900 }; MarketTrader_Data.items[701][2] = 90; MarketTraderDB.trade.kind = 'timed'; NS.Open('main'); click('Trades'); local P = MarketTraderFrame.Trades; R = function() local r = P.table.rows[1]; return PLAIN(r.cells[5].text), PLAIN(table.concat(select(2, P.table.tip(r.x)), ' ')) end")
        deal, why = self.e("R()"); self.assertEqual(deal, "94c"); self.assertNotIn("Rough", why)
        self.x("MarketTraderDB.scan = { ts = T, items = { [701] = { 80, 3400 } }, chances = {} }; T = T + 60; MarketTraderDB.scan.ts = T; NS.Refresh()"); deal, why = self.e("R()")
        self.assertTrue(deal.startswith("~")); self.assertIn("at no more than 1s each.", why); self.assertIn("Rough price: from 80c, 3400 listed, about 900 sell a day. Press Check.", why)
        self.x("NS.Live(701, { { 80, 10 }, { 95, 3390 } }); NS.Refresh()"); deal, why = self.e("R()"); self.assertNotIn("~", deal); self.assertNotIn("Rough", why)                           # checked: the real amounts

    def test_scan_follows_the_same_sales_rule(self):
        self.x("MarketTrader_Data.rules = { deal = 15, margin = 10, fee = 0, cheap = 2000, busy = 100, slow = 10 }; D = MarketTrader_Data.items; function strats(rate, usual) D[701][3], D[701][4], D[701][11] = usual, rate, rate; local n = 0; for _, c in ipairs(NS.Rework({ [701] = { usual * .5, 500 } }, { [701] = { { usual * .5, 500 } } })) do if c[1] == 'deal' then n = n + 1 end end return n end")
        self.assertEqual([self.e(f"strats({n}, {u})") for n, u in ((100, 1900), (101, 1900), (9, 2000), (10, 2000))], [0, 1, 0, 1])
        self.x("MarketTrader_Data.plain = { [701] = true }"); self.assertEqual(self.e("strats(500, 5000)"), 0)                                                                                  # uncommon gear


if __name__ == "__main__": unittest.main()
