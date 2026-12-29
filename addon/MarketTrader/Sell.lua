-- Works out what to list, how many, and at what price. It prepares one listing at a time; only your click posts it.
local _, ns = ...
local num = ns.num
local DEFAULT_BATCH, FAILED_PER_SALE = 100, .6
local NOW, BANK, WAIT, HOLD, LISTED, VENDOR, AWAY = 1, 2, 3, 4, 5, 6, 7
ns.STATE = { "List now", "In your bank", "Wait", "Hold", "Listed", "Sell to a vendor", "Elsewhere" }

local function cut() return 1 - (MarketTrader_Data.cut or 5) / 100 end

-- "73s", "1g 20s" or "1g20s50c" in copper. A bare number is refused, because 73 could mean gold or silver.
function ns.ParseMoney(s)
    s = tostring(s or ""):lower():gsub("[%s,]", "")
    if s == "" then return end
    local total, rest = 0, s
    for _, u in ipairs({ { "g", 10000 }, { "s", 100 }, { "c", 1 } }) do
        local n, after = rest:match("^(%d+%.?%d*)" .. u[1] .. "(.*)$")
        if n then total = total + tonumber(n) * u[2]; rest = after end
    end
    if rest ~= "" or total <= 0 then return end
    return math.floor(total + .5)
end

-- What your current stock cost you: the newest purchases that add up to what you hold.
-- What these goods cost you: the oldest purchases you still hold first (see ns.PaidFor). nil if there's no record.
function ns.PaidEach(id, holding, auction)
    local p = ns.PaidFor and ns.PaidFor(id, holding, auction)
    return p and p.covered > 0 and p.each or nil
end

-- Over-listing: how many of this item all your characters have listed, against how many usually sell in the listing time.
-- Returns a warning, or nil.
function ns.OverListed(id, qty, hours)
    local d = ns.Item(id)
    if not d or num(d.rate) <= 0 or num(qty) <= 0 then return end
    local listed = 0
    for _, own in pairs(ns.DB.owned or {}) do
        if own[3] and ns.now() - own[3] < 86400 then
            for i, n in (own[1] or ""):gmatch("(%d+):(%d+):%d+") do if tonumber(i) == id then listed = listed + tonumber(n) end end
        end
    end
    local sells = d.rate / 24 * hours
    if listed + qty <= math.max(1, sells) then return end
    return ("That makes %d listed across your characters%s, but about %d usually sell in %d hours. The rest may expire and lose the deposit."):format(listed + qty,
        listed > 0 and (" (%d already)"):format(listed) or "", math.floor(sells + .5), hours)
end

function ns.Listed(id)
    local units, lowest = 0, nil
    for i, n, p in ((ns.DB.owned[ns.char] or { "" })[1]):gmatch("(%d+):(%d+):(%d+)") do
        if tonumber(i) == id then units = units + tonumber(n); lowest = math.min(lowest or math.huge, tonumber(p)) end
    end
    return units, lowest
end

function ns.Batch(id) return ns.DB.batch[id] or DEFAULT_BATCH end

local eachSlot
-- 221. Items with charges, such as wizard and mana oils: one with a charge used can't go on the auction house, so it's never
-- counted or posted from here. Full charges: what's known for oils, or the most seen on that item. Tooltips are only read for
-- items that have charges (once a session for any other item).
local FULL = { [20744] = 5, [20746] = 5, [20750] = 5, [20749] = 5, [20745] = 5, [20747] = 5, [20748] = 5 }   -- wizard and mana oils
local noCharges = {}
local scanTip
local function tipLines(bag, slot)
    local out = {}
    if C_TooltipInfo and C_TooltipInfo.GetBagItem then
        local d = C_TooltipInfo.GetBagItem(bag, slot)
        for _, l in ipairs(d and d.lines or {}) do out[#out + 1] = l.leftText end
        return out
    end
    if not scanTip then scanTip = CreateFrame("GameTooltip", "MarketTraderScanTip", nil, "GameTooltipTemplate") end
    scanTip:SetOwner(WorldFrame, "ANCHOR_NONE"); scanTip:ClearLines(); scanTip:SetBagItem(bag, slot)
    for k = 1, num(scanTip:NumLines()) do local f = _G["MarketTraderScanTipTextLeft" .. k]; out[#out + 1] = f and f:GetText() end
    scanTip:Hide()
    return out
end
-- The charges left on the item in this bag slot and its full charges, or nil for an item without charges.
function ns.Charges(id, bag, slot)
    if noCharges[id] and not FULL[id] then return nil end
    local ok, lines = pcall(tipLines, bag, slot)
    local n
    for _, l in ipairs(ok and lines or {}) do
        local c = type(l) == "string" and tonumber(l:match("^(%d+) [Cc]harges?$"))
        if c then n = c; break end
    end
    if not n then if not FULL[id] then noCharges[id] = true end; return nil end
    if type(ns.DB.charges) ~= "table" then ns.DB.charges = {} end
    ns.DB.charges[id] = math.max(num(ns.DB.charges[id]), n)
    return n, math.max(FULL[id] or 0, ns.DB.charges[id])
end
local function used(c, bag, slot)
    local n, full = ns.Charges(c.itemID, bag, slot)
    return n and full and n < full, n, full
end
-- Partly used ones in these bags: how many, and the charges on one ("4 of 5").
function ns.UsedInBags(id)
    local n, words = 0, nil
    eachSlot(function(c, bag, slot)
        if c.itemID ~= id then return end
        local u, left, full = used(c, bag, slot)
        if u then n = n + num(c.stackCount); words = words or ("%d of %d charges"):format(left, full) end
    end)
    return n, words
end
-- Recorded for this character, so a used one leaves the trade at what you paid (kept for your own use).
function ns.NoteUsed()
    if not ns.char then return end
    if type(ns.DB.used) ~= "table" then ns.DB.used = {} end
    local t = {}
    eachSlot(function(c, bag, slot) if used(c, bag, slot) then t[c.itemID] = (t[c.itemID] or 0) + num(c.stackCount) end end)
    ns.DB.used[ns.char] = next(t) and t or nil
end
function ns.UsedCount(id)
    local n = 0
    for _, t in pairs(type(ns.DB.used) == "table" and ns.DB.used or {}) do n = n + num(t[id]) end
    return n
end
-- How many are in this character's bags, slot by slot, as the Sell page counts them: never a partly used one.
local function bagCount(id) local n = 0; eachSlot(function(c, bag, slot) if c.itemID == id and not used(c, bag, slot) then n = n + num(c.stackCount) end end); return n end
ns.BagCount = bagCount
function eachSlot(fn)
    for bag = 0, (Enum.BagIndex and Enum.BagIndex.ReagentBag or 5) do
        for slot = 1, num(C_Container.GetContainerNumSlots(bag)) do
            local c = C_Container.GetContainerItemInfo(bag, slot)
            if c and c.itemID and not c.isBound then if fn(c, bag, slot) then return end end
        end
    end
end

function ns.Location(id)
    local found
    eachSlot(function(c, bag, slot)
        if c.itemID ~= id or c.isLocked or used(c, bag, slot) then return end              -- 221: a full one
        local loc = ItemLocation:CreateFromBagAndSlot(bag, slot)
        if C_AuctionHouse.IsSellItemValid(loc, false) and C_AuctionHouse.GetItemCommodityStatus(loc) == Enum.ItemCommodityStatus.Commodity then
            found = loc; return true
        end
    end)
    return found
end

-- The lowest price that gets your money back after the cut and the deposits you can expect to lose.
function ns.BreakEven(paid, deposit) return math.ceil((paid + (deposit or 0) * FAILED_PER_SALE) / cut()) end

-- The price to list at. Units at least 10% cheaper than the next block are skipped when they will be gone soon: in under two
-- hours at the rate this item sells, or within six when they are no more than a tenth of the block above them. A pile that
-- would take longer isn't skipped. The dashboard uses the same rule (postPrice in web/index.html), so change both together.
local GAP, QUICK, LATER, FEW, USUAL, DEAR = .9, 2, 6, .1, .9, 1.5
local function step() return C_AuctionHouse.SupportsCopperValues and C_AuctionHouse.SupportsCopperValues() and 1 or 100 end
ns.PriceStep = step
local function below(price) local s = step(); return math.max(s, math.ceil(price / s) * s - s) end
local function about(h) return h < 1 and "under an hour" or h < 1.5 and "about an hour" or h < 36 and ("about %d hours"):format(math.floor(h + .5)) or ("about %d days"):format(math.floor(h / 24 + .5)) end

-- levels: { { price, units }, ... } cheapest first. rate: sold per day, nil if unknown. usual: 0 if unknown.
-- Returns { price, base = the price it sits just under, skip = units skipped, most = units to list, wait = true to hold, why, buy } or nil.
function ns.PostPrice(levels, rate, usual, cheapest)
    if not levels or not levels[1] then return end
    local first = levels[1][1]
    if cheapest then return { price = below(first), base = first, skip = 0, why = "Just below the cheapest, as you ticked." } end
    local from, skip, gone, units, cost, wall = 1, 0, nil, 0, 0, nil
    for k = 1, #levels - 1 do
        local here, next = levels[k][1], levels[k + 1][1]
        units, cost = units + levels[k][2], cost + here * levels[k][2]
        if here <= next * GAP then
            if next > (usual > 0 and usual * DEAR or first * 2) then break end                     -- nobody would pay that
            local block = 0
            for j = k + 1, #levels do if levels[j][1] <= next * 1.1 then block = block + levels[j][2] end end
            local hours, few = rate and (rate > 0 and units / rate * 24 or math.huge), units <= block * FEW
            if hours and (hours < QUICK or hours <= LATER and few) or not hours and few then from, skip, gone = k + 1, units, hours
            else wall = { units = units, cost = cost, next = next, hours = hours }; break end
        end
    end
    local base = levels[from][1]
    local r = { price = below(base), base = base, skip = skip }
    if wall then
        local here, long = wall.units - skip, wall.hours and (wall.hours == math.huge and "None have sold lately" or "They would take " .. about(wall.hours) .. " to sell")
        r.most = rate and math.max(1, math.ceil(rate)) or nil
        if usual == 0 or base >= usual * USUAL then
            r.why = ("%d at %s are too many to skip. %s, so this goes just below them%s."):format(here, ns.Money(base), long or "How fast they sell isn't known", r.most and ", at most a day's worth" or "")
        else
            r.wait = true
            r.why = ("%d at %s are too many to skip, and that is %d%% under usual. %s. Better to hold%s."):format(here, ns.Money(base), math.floor((1 - base / usual) * 100 + .5), long or "How fast they sell isn't known",
                r.most and ". If you want to sell anyway, list at most a day's worth just below them" or "")
        end
        local sell = below(wall.next)
        local gain = sell * cut() * wall.units - wall.cost
        if usual > 0 and wall.hours and wall.hours <= 72 and sell <= usual * 1.1 and gain >= math.max(5000, wall.cost * .1) then
            r.buy = { units = wall.units, cost = wall.cost, sell = sell, gain = math.floor(gain) }
        end
    elseif skip > 0 then
        r.why = ("Skips %d cheaper %s, %s. This goes just below the next block at %s."):format(skip, skip == 1 and "unit" or "units",
            gone and "which should sell in " .. about(gone) or "too few to matter, though how fast they sell isn't known", ns.Money(base))
    else r.why = ("Goes just below the cheapest listing (theirs at %s)."):format(ns.Money(base)) end
    return r
end

-- The rule applied to one item with what is known right now.
function ns.PlanPrice(id, levels)
    local d = ns.Item(id)
    local rough
    if not levels then levels, rough = ns.Book(id) end
    local r = ns.PostPrice(levels, d and d.rate, d and d.usual or 0, ns.DB.ui.below)
    if r then r.rough = rough end
    return r
end

-- Whether now is a good moment to list. Returns a state and the reason.
function ns.Advice(d, price)
    if not d or price <= 0 then return NOW, "No price for this one yet." end
    -- An item's own daily pattern needs two weeks of prices. Until then, go by how the whole market moves.
    local curve, own = d.curve, d.curve ~= nil
    if not curve and d.days < 14 then curve = MarketTrader_Data.market end
    local gap, about = 0, d.usual > 0 and "Around its usual price." or "Too new to know its usual price."
    if d.usual > 0 then gap = (price / d.usual - 1) * 100 end
    if gap <= -(ns.T and ns.T("hold") or 10) then
        return HOLD, ("%d%% under its usual %s.%s"):format(math.floor(-gap + .5), ns.Money(d.usual),
            d.trend <= -15 and " Still falling, so holding is a gamble." or " Keep it for now.")
    end
    if gap >= 10 then return NOW, ("%d%% over its usual price."):format(math.floor(gap + .5)) end
    if curve then
        local hour = math.floor((ns.now() + (MarketTrader_Data.utc or 0)) / 3600) % 24
        local best = 0
        for k = 1, 23 do best = math.max(best, curve[(hour + k) % 24 + 1]) end
        if best >= curve[hour + 1] * 1.05 then
            for k = 1, 23 do
                local h = (hour + k) % 24
                if curve[h + 1] >= best * .98 then
                    return WAIT, (own and "Usually %d%% higher around %02d:00." or "The whole market is usually %d%% higher around %02d:00."):format(math.floor((best / curve[hour + 1] - 1) * 100 + .5), h)
                end
            end
        end
        return NOW, own and "A good time of day for it." or about .. " A good time of day to sell."
    end
    return NOW, d.usual > 0 and d.days >= 14 and "Around its usual price, and that hardly changes through the day." or about
end

-- The shortest listing that should still sell: longer ones cost a bigger deposit. Returns 1, 2 or 3 and the reason.
function ns.Period(d, qty)
    if not d or not d.rate or d.rate <= 0 then return 2, "8 hours, as its sales aren't known." end
    local hours = qty / (d.rate / 24)
    local about = hours < 1 and "under an hour" or ("about %d hours"):format(math.ceil(hours))
    if hours <= 1 then return 1, "2 hours: this many sell in " .. about .. "." end
    if hours <= 5 then return 2, "8 hours: this many sell in " .. about .. "." end
    return 3, "24 hours: this many take " .. about .. " to sell."
end

-- Goods you unticked in the Sell page: kept until you log out or /reload. No listing, no fetching from the bank or post, no "list more".
ns.sessionSkip = ns.sessionSkip or {}
ns.pendingPost = ns.pendingPost or {}                                -- just listed, until the bags catch up
function ns.Skipped(id) return ns.sessionSkip[id] and true or false end
function ns.SetSkip(id, on)
    ns.sessionSkip[id] = on and true or nil
    local s = ns.sale
    if on and s and s.id == id and (s.stage == "ready" or s.stage == "confirm" or s.stage == "checking") then
        ns.sale = { note = s.name .. " is skipped until you log out or /reload.", stage = "idle" }
        ns.PrepareNext()
    elseif not on then ns.PrepareNext() end
end
function ns.SkipCount() local n = 0; for _ in pairs(ns.sessionSkip) do n = n + 1 end return n end
function ns.Unskip() ns.sessionSkip = {}; ns.PrepareNext() end

-- Is it ticked to list now?
-- 147. Where something goes instead of the auction house: a character's name, "bank", or nil to keep posting it. Remembered per item.
function ns.Instead(id)
    if type(ns.DB.instead) ~= "table" then ns.DB.instead = {} end
    if id == nil then return ns.DB.instead end
    return ns.DB.instead[id]
end
function ns.SetInstead(id, dest)
    ns.Instead()[id] = dest
    if ns.Changed then ns.Changed() end
    local s = ns.sale
    if dest and s and s.id == id and (s.stage == "ready" or s.stage == "confirm" or s.stage == "idle") then ns.sale = nil end
    if dest == nil then return ("%s goes back in the posting queue."):format(ns.GoodName(id)) end
    return ("%s will go to %s instead: %s."):format(ns.GoodName(id), dest == "bank" and "your bank" or dest,
        dest == "bank" and "a Deposit step waits for your next bank visit" or "a Send step waits for your next mailbox")
end

function ns.InSellList(id) for _, r in ipairs(ns.SellList()) do if r.id == id and r.ticked then return true end end return false end

-- Everything you could list, with the things to list now at the top. all: add goods held elsewhere (see AwayList).
function ns.SellList(all)
    local have, names, out = {}, {}, {}
    local held = ns.InvestIndex and ns.InvestIndex() or {}
    eachSlot(function(c, bag, slot) names[c.itemID] = c.itemName; if not used(c, bag, slot) then have[c.itemID] = (have[c.itemID] or 0) + num(c.stackCount) end end)   -- 221
    local function row(id, qty, bank)
        local d = ns.Item(id)
        -- 151: keep some on this character (bags and bank) before selling any; only what's above it is offered
        local keepN = not bank and ns.KeepOnHand and ns.KeepOnHand(id)
        local total = keepN and qty + (ns.InBank and ns.InBank(id) or 0)
        local spare = keepN and math.max(0, math.min(qty, total - keepN)) or qty
        local listed, mine = ns.Listed(id)
        local plan = d and d.signal ~= "Vendor" and ns.PlanPrice(id)
        local paid, price = ns.PaidEach(id, math.min(qty, ns.DB.batch[id] or DEFAULT_BATCH)) or ns.MadeCost(id), plan and plan.price or d and d.min or 0
        if not ((d and d.signal ~= "Vendor" and price > 0) or paid) then return end
        -- How many: the cautious batch (or one you chose before), less what is already up.
        local lp, lwhy = ns.ListPlan(id, price, math.max(1, spare), paid)
        local r = { id = id, name = d and d.name or names[id] or ("Item " .. id), have = qty, listed = listed, paid = paid, price = price, bank = bank, plan = lp, invest = held[id],
            qty = math.min(spare, math.max(0, (ns.DB.batch[id] or lp and lp.batch or DEFAULT_BATCH) - listed)), spare = spare, keep = keepN or nil, keepTotal = total }
        r.each = price > 0 and price * cut() - (paid or 0) or 0
        r.state, r.why = ns.Advice(d, plan and plan.base or price)
        if not bank then                                                    -- 221
            local u, words = ns.UsedInBags(id)
            if u > 0 then r.used, r.usedWords = u, words end
        end
        if plan and plan.wait then r.state, r.why = HOLD, plan.why
        elseif plan and plan.skip > 0 then r.why = r.why .. (" Skips %d cheaper."):format(plan.skip) end
        local later = r.state == NOW and ns.Later(id, plan and plan.base or price)
        if later then r.state, r.why = WAIT, later end
        if r.used then r.why = (r.why or "") .. (" |cffffb060%d %s partly used (%s), can't be listed: kept for your own use.|r"):format(r.used, r.name, r.usedWords or "used") end
        -- Raid nights: consumables go up a day or two before, and are held for the day after.
        local rush, rwhy = ns.Rush(id)
        if rush == "before" and r.state == WAIT and not later then r.state, r.why = NOW, rwhy
        elseif rush == "before" and r.state == NOW then r.why = rwhy .. " " .. r.why
        elseif rush == "after" and r.state == NOW and not (d and d.usual > 0 and price >= d.usual * 1.1) then r.state, r.why = WAIT, rwhy end
        if plan and plan.most and not plan.wait then r.qty = math.min(r.qty, math.max(0, plan.most - listed)) end
        if paid and price > 0 and price < ns.BreakEven(paid) then r.state = HOLD; r.why = ("Below what you paid (%s). "):format(ns.Money(paid)) .. (r.why:find("falling") and "Still falling." or "Wait if you can.")
        elseif r.qty == 0 then r.state = LISTED; r.why = ("%d already listed. Holding %d back."):format(listed, qty)
        elseif r.state == NOW and not lp and price > 0 then r.state = HOLD; r.why = lwhy
        elseif r.state == NOW then
            if lp then r.why = r.why .. " " .. ("%d for %d hours (deposit %s)."):format(r.qty, lp.hours, ns.Money(ns.DepositEach(id, lp.duration) * r.qty)) end
            if paid and price > 0 then r.why = r.why .. (" Paid %s, about %s profit each."):format(ns.Money(paid), ns.Money(r.each)) end
            if qty > r.qty then r.why = r.why .. (" Keeps %d back."):format(qty - r.qty) end
        end
        local stored = not bank and d and num(C_Item.GetItemCount(id, true, false, true)) - num(C_Item.GetItemCount(id)) or 0
        if stored > 0 then r.why = r.why .. (" %d more in your bank."):format(stored) end
        if mine and plan and plan.base < mine then r.why = ("Undercut: yours %s, others %s. "):format(ns.Money(mine), ns.Money(plan.base)) .. r.why end
        local vc = price > 0 and ns.VendorCheck(id, qty, price, lp)                   -- would a vendor pay more for the lot?
        if vc and vc.vendor then r.state, r.why, r.qty = VENDOR, vc.why, qty
        elseif vc and vc.safer then r.why = vc.why .. " " .. r.why end
        if bank then
            if r.state ~= NOW or ns.sessionSkip[id] then return end          -- no need to fetch it yet
            r.state = BANK
        end
        r.skipped = ns.sessionSkip[id] and true or nil
        if r.state == NOW and not bank and ns.CraftInstead then local ok, c = pcall(ns.CraftInstead, id, qty); r.craft = ok and c or nil end
        if keepN and spare <= 0 then r.state, r.qty, r.why = HOLD, 0, ("Keeping all: %d of the %d you keep on this character."):format(total, keepN)
        elseif keepN then r.why = ("Keeping %d · %d to sell. "):format(keepN, spare) .. (r.why or "") end
        local dest = not bank and ns.Instead(id)                                -- 147: set to go to a character or the bank instead
        if dest then r.instead = dest; r.why = ("Set to go to %s: change it in Instead. "):format(dest == "bank" and "your bank" or dest) .. (r.why or "") end
        r.ticked = r.state == NOW and not r.skipped and not dest and r.qty > 0 or nil
        out[#out + 1] = r
    end
    for id, p in pairs(ns.pendingPost) do                                         -- just listed: the bags may not have caught up yet
        if (have[id] or 0) < p.bags or ns.now() - p.at > 30 then ns.pendingPost[id] = nil
        elseif have[id] then have[id] = have[id] - p.qty; if have[id] <= 0 then have[id] = nil end end
    end
    for id, qty in pairs(have) do row(id, qty) end
    for id in pairs(MarketTrader_Data.items) do
        local stored = num(C_Item.GetItemCount(id, true, false, true)) - num(C_Item.GetItemCount(id))
        if stored > 0 and not have[id] then row(id, stored, true) end
    end
    if all then for _, r in ipairs(ns.AwayList()) do if not ns.sessionSkip[r.id] then out[#out + 1] = r end end end
    if ns.DB.ui.investFirst ~= false then ns.PinInvestments(out, held, all) end
    -- 94: investments to list now at the top; then this character's goods (by state, then profit), this character's
    -- mailbox, and the other characters' goods, most profitable first.
    local function group(r) return r.pin and 0 or not r.who and 1 or r.who == ns.char and 2 or 3 end
    table.sort(out, function(a, b)
        if group(a) ~= group(b) then return group(a) < group(b) end
        if a.pin and b.pin then
            if a.pin ~= b.pin then return a.pin < b.pin end
            local ga, gb = (a.away and 1 or 0), (b.away and 1 or 0)
            if ga ~= gb then return ga < gb end
        end
        if a.state ~= b.state then return a.state < b.state end
        local x, y = a.each * a.qty, b.each * b.qty
        if x ~= y then return x > y end
        if a.id ~= b.id then return a.id < b.id end
        return (a.who or "") < (b.who or "")
    end)
    return out
end

-- 94. Investments to list now: at their target, past their sell-by, or in their best selling hours. Pinned to the top of
-- Up next and ticked when they're in your bags; elsewhere (bank, mailbox, another character) greyed and never lined up.
local PIN = { "overdue", "at target", "sells best now" }
local function readiness(x, id)
    if not x then return end
    if x.late then
        local d = math.floor((ns.now() - num(x.by)) / 86400)
        return 1, d >= 1 and ("%d day%s overdue"):format(d, d == 1 and "" or "s") or "overdue"
    end
    if x.status == "Due" then return 2, "at target" end
    if ns.SellsBestNow and ns.SellsBestNow(id) then return 3, "sells best now" end
end
ns.PIN = PIN
function ns.PinInvestments(out, held, all)
    local mine = {}
    for _, r in ipairs(out) do
        local order, tag = readiness(r.invest or held[r.id], r.id)
        if order and r.state ~= VENDOR and r.state ~= LISTED and not r.skipped then
            r.pin, r.tag, r.invest = order, tag, r.invest or held[r.id]
            if r.who or r.bank then
                r.away, r.ticked = true, nil
                r.tag = tag .. ", " .. (r.bank and "in your bank" or r.who == ns.char and "in your mailbox" or "on " .. r.who)
            elseif r.qty > 0 and r.price > 0 and not (r.paid and r.price < ns.BreakEven(r.paid)) then
                if r.state ~= NOW then r.why = ("Investment %s: list it now. "):format(tag) .. (r.why or "") end
                r.state, r.ticked = NOW, true
            else
                r.tag = tag .. (r.qty == 0 and ", all listed" or ", below what you paid")
            end
            if not r.who and not r.bank then mine[r.id] = true end
        end
    end
    -- Ready investments that aren't in your bags and didn't make the list: show where they are.
    if not all then return end
    for id, x in pairs(held) do
        local order, tag = readiness(x, id)
        local there = false
        for _, r in ipairs(out) do if r.id == id and r.pin then there = true end end
        if order and not there and not mine[id] and not ns.sessionSkip[id] then
            local s = ns.AllStock()[id]
            for who, w in pairs(s and s.who or {}) do
                if who ~= "Shared bank" then
                    for k = who == ns.char and 2 or 1, 3 do
                        if num(w[k]) > 0 then
                            local d = ns.Item(id)
                            local where = who == ns.char and (k == 2 and "in your bank" or "in your mailbox") or "on " .. who
                            out[#out + 1] = { id = id, name = d and d.name or ns.GoodName(id), have = w[k], listed = 0, paid = x.each, price = d and d.min or 0, qty = 0,
                                state = AWAY, who = (who ~= ns.char or k == 3) and who or nil, bank = who == ns.char and k == 2 or nil, where = ({ "bags", "bank", "mailbox" })[k], invest = x,
                                pin = order, tag = tag .. ", " .. where, away = true, each = 0,
                                why = ("Investment %s, %s. %s"):format(tag, where, who == ns.char and (k == 2 and "Take it out of the bank to list it." or "Take it from the mailbox to list it.") or ("Log on to %s to list it, or send it here."):format(who)) }
                        end
                    end
                end
            end
        end
    end
end

-- An Investments line that's ready to list: at its target, overdue, or in its best selling hours now.
function ns.InvestReady(x) return x.status == "Due" or x.status == "Overdue" or x.status == "Below break-even" or (ns.SellsBestNow and ns.SellsBestNow(x.id)) or false end
-- The Investments page's List button: open the Sell page with it prepared (or say where it is).
function ns.ListInvestment(id)
    local here, away = ns.WhereHeld(id)
    if here == 0 and away[1] then                                         -- 204: say where they are, and stay put
        local a = away[1]
        local name = ns.GoodName(id)
        if a.who == ns.char and a.where == "mailbox" then return ("%s: %d in your mailbox. Take them out first (the mailbox lists them at the top)."):format(name, a.n) end
        if a.who == ns.char then return ("%s: %d in your %s. Take them out first."):format(name, a.n, a.where) end
        local seen = a.seen and (" (seen %s)"):format(ns.AgeText(a.seen)) or ""
        local to = ns.Trader and ns.Trader() or ""
        return ("%s: %d %s%s. Log on to %s to post them%s."):format(name, a.n, a.who == "Shared bank" and "in the shared bank" or ("in %s's %s"):format(a.who, a.where), seen,
            a.who == "Shared bank" and "any character" or a.who, a.who ~= "Shared bank" and (", or mail them to " .. (to ~= "" and to or ns.char)) or "")
    end
    ns.OpenSide()
    for _, r in ipairs(ns.SellList(true)) do
        if r.id == id and not r.who and not r.bank and r.have > 0 then
            if not ns.atAuctionHouse then return ("Open the auction house: %s is ready to list from the Sell page."):format(r.name) end
            ns.Prepare(r); return nil
        end
    end
    for _, r in ipairs(ns.SellList(true)) do if r.id == id then return ("%s isn't in your bags: %s."):format(r.name, r.tag or r.why or "elsewhere") end end
    return ("%s isn't in your bags."):format(ns.GoodName(id))
end

local PLACE = { "bags", "bank", "mailbox" }
local function seenAt(who) local line = ns.DB.hold[who]; return line and tonumber(line:match("^H|(%d+)|")) or nil end
-- 204: where your goods are: how many in this character's bags, and everywhere else as last seen ("Miké's bags").
-- Returns bags here, { { who, where, n, seen }, ... }, and a short phrase for the biggest pile elsewhere.
function ns.WhereHeld(id)
    local x = ns.AllStock()[id]
    local here, away = 0, {}
    for who, w in pairs(x and x.who or {}) do
        for k = 1, 3 do
            local n = num(w[k])
            if n > 0 then
                if who == ns.char and k == 1 then here = here + n
                else away[#away + 1] = { who = who, where = PLACE[k], n = n, seen = who ~= ns.char and seenAt(who) or nil } end
            end
        end
    end
    local mine = type(ns.DB.used) == "table" and ns.DB.used[ns.char]                -- 221: partly used ones can't be posted
    if mine and mine[id] then here = math.max(0, here - num(mine[id])) end
    table.sort(away, function(a, b) return a.n > b.n end)
    local a = away[1]
    local words = a and (a.who == ns.char and ("in your " .. a.where) or a.who == "Shared bank" and "in the shared bank" or ("on %s (%s)"):format(a.who, a.where)) or nil
    return here, away, words
end

-- Goods that are good to sell now but sit somewhere you can't post from: this character's mailbox, and every other
-- character's bags, bank and mailbox as they were when last seen. Only advice: posting is from this character's bags.
function ns.AwayList()
    local out, trader = {}, ns.Trader and ns.Trader()
    local to = trader and trader ~= "" and trader or ns.char
    for id, x in pairs(ns.AllStock()) do
        local d = ns.Item(id)
        if d and d.signal ~= "Vendor" then
            for who, w in pairs(x.who) do
                if who ~= "Shared bank" then
                    for k = who == ns.char and 3 or 1, 3 do
                        local qty = w[k]
                        if qty > 0 then
                            local plan = ns.PlanPrice(id)
                            local price = plan and plan.price or d.min
                            local paid = ns.PaidEach(id, qty) or ns.MadeCost(id)
                            local state, why = ns.Advice(d, plan and plan.base or price)
                            local lp = price > 0 and ns.ListPlan(id, price, qty, paid)
                            local vc = lp and ns.VendorCheck(id, qty, price, lp)
                            if price > 0 and state == NOW and not (plan and plan.wait) and not ns.Later(id, plan and plan.base or price) and not (paid and price < ns.BreakEven(paid)) and lp and not (vc and vc.vendor) then
                                local at = seenAt(who)
                                local r = { id = id, name = d.name, have = qty, listed = 0, paid = paid, price = price, qty = math.min(qty, lp.batch), plan = lp, state = AWAY, who = who, where = PLACE[k], at = at }
                                r.each = price * cut() - (paid or 0)
                                local go
                                if who == ns.char then go = "In your mailbox: take it out, then list it."
                                elseif k == 1 then go = to ~= who and ("Log on to %s and send it to %s."):format(who, to) or ("Log on to %s and list it."):format(who)
                                elseif k == 2 then go = ("Log on to %s, take it out of the bank%s."):format(who, to ~= who and " and send it to " .. to or " and list it")
                                else go = ("Log on to %s and take it from the mailbox%s."):format(who, to ~= who and ", then send it to " .. to or ", then list it") end
                                r.why = go .. " " .. why .. (at and who ~= ns.char and (" As of %s ago."):format(ns.Ago(ns.now() - at)) or "")
                                out[#out + 1] = r
                            end
                        end
                    end
                end
            end
        end
    end
    return out
end

-- A short reminder at the mailbox or bank, at most once an hour.
function ns.Remind()
    if not ns.char or (ns.reminded and ns.now() - ns.reminded < 3600) then return end
    local t, more = {}, 0
    for _, r in ipairs(ns.SellList()) do
        if r.state <= BANK and r.price > 0 and not r.skipped then if #t < 3 then t[#t + 1] = r.name .. " x" .. r.have .. (r.bank and " (bank)" or "") else more = more + 1 end end
    end
    if #t == 0 then return end
    ns.reminded = ns.now()
    ns.Say("good to list now: " .. table.concat(t, ", ") .. (more > 0 and (" and " .. more .. " more") or "") .. ".")
end

---------------------------------------------------------------------------------------------------
-- One prepared listing at a time: ns.sale = { id, name, qty, price, duration, stage, note }

local function tell(note, stage)
    if ns.sale then if note then ns.sale.note = note end; ns.sale.stage = stage or ns.sale.stage end
    if ns.ShowSale then ns.ShowSale() end
end
-- What happened to the last post, under the Post button: good (listed), warn (not listed, or why not) or busy (waiting).
-- The item advice stays at the top; this line is only about posting.
local function status(text, tone, stage)
    ns.postStatus = text and { text = text, tone = tone or "warn", at = ns.now() } or nil
    tell(nil, stage)
end
ns.PostStatus = status

-- Works out the price again from the last live answer. Also runs when you tick or untick "Post below the cheapest".
function ns.Reprice()
    local s = ns.sale
    if not s or not s.levels or (s.stage ~= "ready" and s.stage ~= "confirm") then return end
    local d, plan = ns.Item(s.id), ns.PlanPrice(s.id, s.levels)
    local deposit = num(C_AuctionHouse.CalculateCommodityDeposit(s.id, s.duration, 1))
    local function paidNow()                                            -- 91: the cost of exactly these, oldest first
        local pf = ns.PaidFor(s.id, s.qty)
        if pf and pf.covered > 0 then s.paid = pf.each end
    end
    paidNow()
    local floor = s.paid and ns.BreakEven(s.paid, deposit)
    local vendor = num((select(11, C_Item.GetItemInfo(s.id))))
    local note, state, why
    s.price = plan and plan.price or (d and d.usual > 0 and d.usual) or s.guess
    if s.price <= 0 then s.price = floor or vendor * 2 end
    if plan then
        note = plan.why
        if plan.most and plan.most < s.qty and s.qty == s.asked then s.qty = plan.most; s.asked = s.qty end
        if plan.buy and plan.buy.cost <= num(GetMoney()) then note = note .. (" Or buy all %d for %s and sell at %s: about %s profit if they all sell. High risk."):format(plan.buy.units, ns.Money(plan.buy.cost), ns.Money(plan.buy.sell), ns.Money(plan.buy.gain)) end
        state, why = ns.Advice(d, plan.base)
    else
        note = s.nolive and "|cffffb060No live price: this is the last update's price.|r Click the item to try again." or "None listed by anyone else, so this is the usual price. Check it."
    end
    if floor and s.price < floor then
        note = ("The price is %s, below your break-even of %s. Set to break-even; it may be better to wait."):format(ns.Money(s.price), ns.Money(floor)); s.price = floor
    end
    local later = plan and not plan.wait and ns.Later(s.id, plan.base)
    if later then state, why = NOW, nil; note = note .. " " .. later .. " You can also type that price, list it and leave it." end
    local period
    local lp, lwhy = ns.ListPlan(s.id, s.price, s.have, s.paid)                       -- the cautious batch and listing length
    if lp then
        s.duration, period = lp.duration, lp.why
        if s.qty == s.asked and not ns.DB.batch[s.id] then s.qty = math.max(1, math.min(lp.qty, lp.batch - num(s.listed))); s.asked = s.qty end
    else
        s.duration, period = ns.Period(d, s.qty)
        period = (lwhy and lwhy .. " " or "") .. period
    end
    if ns.DB.ui.sellHours then s.duration = ns.DB.ui.sellHours end           -- 104: one listing length for everything, if you picked one
    local was = s.paid
    paidNow()
    if s.paid and s.paid ~= was then                                      -- a different amount: a different set of goods
        floor = ns.BreakEven(s.paid, deposit)
        if s.price < floor then note = ("The price is %s, below your break-even of %s for these %d. Set to break-even; it may be better to wait."):format(ns.Money(s.price), ns.Money(floor), s.qty); s.price = floor end
    end
    local adv = s.invest and ns.AdviceFor and ns.AdviceFor(s.id)            -- 219: something you hold, by its exit plan
    if adv and adv.price then
        local a = adv.advice
        if a and a.mode == "cut" then                                     -- at the going price, under break-even
            s.price = plan and plan.price or a.today or adv.price
            note = ("|cffffb060Below break-even: at the going price, %s, these lose about %s (exit plan: %s).|r "):format(ns.Money(s.price), ns.Money(math.max(0, math.floor((num(s.paid) - s.price * (1 - (MarketTrader_Data.cut or 5) / 100)) * s.qty))), a.why or "sell") .. note
        else
            s.price = adv.price
            if a and a.hours then s.duration = 2 end
            note = ("Listed at %s by its exit plan%s. "):format(ns.Money(s.price), a and (": " .. a.why) or ", on its dear day") .. note
        end
    end
    local vf = ns.VendorFloor(s.id, s.duration)
    s.vendorFloor = vf > 0 and vf or nil
    if vf > 0 and s.price < vf then                                   -- 102: never suggested below what a vendor pays
        note = ("Never below vendor: a vendor pays %s each, so %s here after the cut and deposits. Or sell it to a vendor."):format(ns.Money(ns.VendorPays(s.id)), ns.Money(vf)) .. " " .. note
        s.price = vf
    end
    local vc = ns.VendorCheck(s.id, s.have, s.price, lp)
    if vc.vendor then note = vc.why .. " " .. note elseif vc.safer then note = note .. " " .. vc.why end
    if plan and not plan.wait and (state == WAIT or state == HOLD) then note = note .. " " .. ns.STATE[state] .. ": " .. why end
    note = note .. " " .. period
    if not lp and d and d.rate and d.rate > 0 and s.qty > d.rate / 2 and not (plan and plan.most) then note = note .. (" Only about %d sell in a day, so consider fewer."):format(math.max(1, math.floor(d.rate + .5))) end
    if s.target and s.target > 0 then                                   -- listed from a trade: its price and listing length
        s.price = math.max(s.target, floor or 0)
        if s.hours then s.duration = s.hours >= 24 and 3 or s.hours >= 8 and 2 or 1 end
        note = ("The trade's price, %s, for %d hours. "):format(ns.Money(s.price), ns.LIST_HOURS[s.duration]) .. note
    end
    s.price = math.ceil(s.price / step()) * step()
    s.plainPrice, s.plainDuration, s.noteQty = s.price, s.duration, s.qty
    s.choices = ns.Choices(s)
    s.pick = "usual"
    s.fresh, s.wake = true, true
    tell(note, "ready")
end

-- Goods still in the bank: choose them, so they come out when you open it.
function ns.Fetch(row)
    pcall(ns.Hold)
    local n = ns.Pull(row.id, row.qty > 0 and row.qty or row.have)
    ns.sale = { note = ("%d %s will come out when you open your bank. Change how many on the Bank page."):format(n, row.name), stage = "idle" }
    if ns.atBank then ns.TakeOut(tell) else tell(ns.sale.note) end
end

-- quick: the List buttons (104), which use prices checked in the last 2 minutes rather than asking again.
function ns.Prepare(row, quick)
    if row.state == AWAY then ns.sale = { note = row.name .. " x" .. row.have .. ": " .. row.why, stage = "idle" }; return tell(ns.sale.note) end
    if row.bank then return ns.Fetch(row) end
    if not ns.atAuctionHouse then ns.sale = { note = "Open the auction house first.", stage = "idle" }; return tell(ns.sale.note) end
    local old = ns.sale
    if old and old.stage == "checking" and old.id and old.id ~= row.id then ns.CancelSearch(old.id) end
    if not ns.Location(row.id) then ns.sale = { note = row.name .. " isn't a stacking good. List it on the game's own Sell tab" .. (row.price > 0 and " at about " .. ns.Money(math.max(row.price, row.paid and ns.BreakEven(row.paid) or 0)) or "") .. ".", stage = "idle" }; return tell(ns.sale.note) end
    local want = ns.rowQty and ns.rowQty[row.id]                          -- 104: an amount typed on the row
    ns.sale = { id = row.id, name = row.name, qty = want and want > 0 and math.min(want, row.spare or row.have) or math.max(1, row.qty > 0 and row.qty or math.min(row.spare or row.have, ns.Batch(row.id))), have = row.have, spare = row.spare, keep = row.keep,
        paid = row.paid, price = row.price, guess = row.price, listed = row.listed, duration = 2, stage = "checking", target = row.target, hours = row.hours, craft = row.craft, invest = row.invest }
    ns.sale.asked = not (want and want > 0) and ns.sale.qty or nil
    ns.Trace("prepare", row.name .. " x" .. ns.sale.qty)
    if ns.postStatus and ns.postStatus.tone ~= "good" then ns.postStatus = nil end        -- a problem with the last item isn't one with this
    tell("Checking live prices for " .. row.name .. "...")
    local this = ns.sale
    local function ready(levels)
        if ns.sale ~= this or this.stage ~= "checking" then return end      -- an answer for an item you've moved on from
        this.levels, this.stage, this.nolive = levels or {}, "ready", not levels
        ns.Reprice()
    end
    local fresh = quick and ns.LiveLevels(row.id, 300)                   -- 118: scanned in the last 5 minutes: ready at once
    if fresh then return ready(fresh) end
    ns.Levels(row.id, ready)
end

-- 104. While the Sell page is open at the auction house, the prices of what's ticked are checked in the background, one at
-- a time, so posting never waits. Your own searches always go first.
function ns.CheckAllSoon(force)
    if not ns.atAuctionHouse or (ns.Scanning and ns.Scanning()) then return end
    local n = 0
    for _, r in ipairs(ns.SellList()) do
        if r.ticked and not r.who and not r.bank then
            n = n + 1
            local at = ns.LiveAt(r.id)
            if (force or not at or ns.now() - at > 300) and not ns.Checking(r.id) then ns.Levels(r.id, function() ns.RefreshSoon() end, true) end
        end
    end
end

-- Craft instead: the crafts go on My list, and the raw goods are skipped for the session.
function ns.CraftInsteadSale()
    local s = ns.sale
    local c = s and s.craft
    if not c then return end
    local said = ns.AddJob(c.product, math.floor(c.makes + 1e-9), ("Craft instead: %d %s"):format(math.floor(num(c.uses) + .5), ns.sale and ns.sale.name or "goods"))
    ns.Trace("craft", ("%s into %s"):format(s.name, ns.GoodName(c.product)))
    ns.SetSkip(s.id, true)
    ns.Say(said)
end

-- Skip: leave this one for the session (like unticking it) and line up the next.
function ns.SkipSale()
    local s = ns.sale
    if not s or not s.id then return end
    ns.Trace("skip", s.name)
    ns.SetSkip(s.id, true)
end

-- How likely a listing is to sell before it ends: everything cheaper goes first, and new sellers keep arriving, so three quarters
-- of the usual sales count. Same model as the cancel advice.
local function chanceOf(sales, need) if need <= 0 then return 1 end local x = sales / need; return x * x / (1 + x * x) end
function ns.SellChance(id, price, qty, hours, levels)
    local d = ns.Item(id)
    local rate = d and num(d.rate) or 0
    if rate <= 0 then return nil end
    local ahead = 0
    for _, l in ipairs(levels or {}) do if l[1] < price then ahead = ahead + l[2] end end
    -- Buyers thin out above the usual price: past 1.5 times it, sales fall away fast, however few are listed below.
    local usual = d and num(d.usual) or 0
    if usual > 0 and price > usual * DEAR then rate = rate * (usual * DEAR / price) ^ 4 end
    return math.min(.97, chanceOf(rate / 24 * .75 * hours, ahead + qty))
end
-- The choices: with what you paid known, Most profit, Quick profit and Fastest; otherwise the usual price and, when it's
-- realistic, a Higher price. Each is { key, label, price, duration, chance, back, profit }.
function ns.Choices(s)
    if not s or not s.levels or not s.id then return {} end
    local cutP = 1 - (MarketTrader_Data.cut or 5) / 100
    local qty, levels, out = math.max(1, num(s.qty)), s.levels, {}
    local function option(key, label, price, k)
        price = math.max(1, math.floor(price))
        local dep = num(C_AuctionHouse.CalculateCommodityDeposit(s.id, k, qty))
        local c = ns.SellChance(s.id, price, qty, ns.LIST_HOURS[k], levels)
        local back = qty * price * cutP
        return { key = key, label = label, price = price, duration = k, chance = c, deposit = dep, back = back,
            profit = s.paid and (back - s.paid * qty - dep) or nil }
    end
    local cheapest = levels[1] and levels[1][1]
    local function shortest(price, want)                       -- the shortest listing that reaches the chance wanted
        for k = 1, 3 do local c = ns.SellChance(s.id, price, qty, ns.LIST_HOURS[k], levels); if c and c >= want then return k end end
        return 3
    end
    -- The highest price still likely to sell: try just under each level, and the usual and target prices.
    local likely = ns.T and ns.T("chance") / 100 or .7
    local best
    local tries = {}
    for _, l in ipairs(levels) do tries[#tries + 1] = l[1] - 1 end
    local d = ns.Item(s.id)
    if d and d.usual > 0 then tries[#tries + 1] = d.usual end
    if s.target and s.target > 0 then tries[#tries + 1] = s.target end
    -- Never above a price it has really sold at: 1.3 times the usual (or the cheapest listing, with no usual yet), or your target.
    local ceiling = (d and d.usual > 0 and d.usual or cheapest or 0) * 1.3
    for _, p in ipairs(tries) do if p > ceiling and p ~= s.target then p = nil end if p then
        for _, k in ipairs({ 2, 3 }) do
            local c = ns.SellChance(s.id, p, qty, ns.LIST_HOURS[k], levels)
            if c and c >= likely and (not best or p > best[1]) then best = { p, k } end
        end
    end end
    out[#out + 1] = option("usual", "Suggested", s.plainPrice or s.price, s.plainDuration or s.duration)
    local usual = out[1]
    if s.paid then
        local sure = (ns.DB.ui.sure or 90) / 100
        local even = ns.BreakEven(s.paid)
        if best and best[1] >= even and best[1] > usual.price then out[#out + 1] = option("most", "Most profit", best[1], best[2]) end
        local floor = math.ceil(s.paid * (1 + (ns.T and ns.T("quick") or 5) / 100) / cutP + num(C_AuctionHouse.CalculateCommodityDeposit(s.id, 2, qty)) / qty / cutP)
        local quick = math.max(floor, cheapest and cheapest - 1 or floor)
        out[#out + 1] = option("quick", "Quick profit", quick, shortest(quick, sure))
        if cheapest and cheapest - 1 < quick then
            local f = option("fast", "Fastest", cheapest - 1, shortest(cheapest - 1, sure))
            local q = out[#out]
            if not (q.chance and q.chance >= sure) then out[#out + 1] = f end
        end
    elseif best then
        local h = option("higher", "Higher price", best[1], best[2])
        if (h.back - h.deposit) >= (usual.back - usual.deposit) * 1.03 then out[#out + 1] = h end
    end
    return out
end
function ns.Choose(key)
    local s = ns.sale
    if not s or not s.choices then return end
    for _, c in ipairs(s.choices) do
        if c.key == key then
            s.pick, s.price, s.duration = key, c.price, c.duration
            if s.stage == "confirm" then s.stage = "ready" end
            s.fresh = true
            ns.Trace("choose", c.label .. " " .. ns.Money(c.price) .. " " .. ns.LIST_HOURS[c.duration] .. "h")
            ns.ShowSale()
        end
    end
end

function ns.Deposit(qty)
    local s = ns.sale
    return s and s.id and num(C_AuctionHouse.CalculateCommodityDeposit(s.id, s.duration, qty)) or 0
end

-- Runs only from the Post button's click. One click posts one listing.
function ns.Post(qtyText, priceText)
    local s = ns.sale
    if not s or (s.stage ~= "ready" and s.stage ~= "confirm") then return end
    local qty, price = tonumber(qtyText), ns.ParseMoney(priceText)
    if not price then return status("Type a price in the gold, silver and copper boxes.") end
    if not qty or qty < 1 or qty ~= math.floor(qty) then return status("Type a whole number to list.") end
    local loc = ns.Location(s.id)
    if not loc then return status("That item is no longer in your bags.", "warn", "idle") end
    local most = num(C_AuctionHouse.GetAvailablePostCount(loc))
    if qty > most then return status(("You can list at most %d."):format(most)) end
    local inBags = bagCount(s.id)
    if ns.pendingPost[s.id] and inBags >= ns.pendingPost[s.id].bags then inBags = inBags - ns.pendingPost[s.id].qty end
    if inBags < qty then
        ns.Trace("post", ("only %d in bags"):format(math.max(0, inBags)))
        if inBags <= 0 then ns.sale = nil; status("That item is no longer in your bags."); ns.RefreshSoon(); return end
        return status(("Only %d %s left in your bags: change the amount, then click Post."):format(inBags, s.name))
    end
    if s.stage == "confirm" and (qty ~= s.qty or price ~= s.price) then s.stage = "ready" end
    -- 102: a typed price under the vendor floor needs a second click.
    local vf = ns.VendorFloor(s.id, s.duration)
    if vf > 0 and price < vf and s.belowVendor ~= price then
        s.belowVendor = price
        return status(("Sell to a vendor instead: a vendor pays %s each, more than %s brings after the cut. Click Post again to list anyway."):format(ns.Money(ns.VendorPays(s.id)), ns.Money(price)))
    end
    s.qty, s.price, s.bagsAtPost = qty, price, inBags
    if C_AuctionHouse.IsThrottledMessageSystemReady and C_AuctionHouse.IsThrottledMessageSystemReady() == false then
        return status("The auction house is still busy with the last request. Click Post again in a moment.")
    end
    ns.Trace("post", ("%s x%d at %s, %dh"):format(s.name, qty, ns.Money(price), ns.LIST_HOURS[s.duration]))
    local function watch()                                            -- no answer in 10 seconds: back to ready, nothing assumed
        C_Timer.After(10, function()
            if ns.sale == s and s.stage == "posting" then ns.Trace("post", "no answer"); status("Not listed: the auction house didn't answer. Check your auctions, then click Post to try again.", "warn", "ready") end
        end)
    end
    if s.stage == "confirm" then
        C_AuctionHouse.ConfirmPostCommodity(loc, s.duration, qty, price)
        watch()
        return status("Listing " .. s.name .. "...", "busy", "posting")
    end
    if C_AuctionHouse.PostCommodity(loc, s.duration, qty, price) then
        s.wake = true
        return status("The game wants you to confirm this price. Check it, then click again.", "warn", "confirm")
    end
    watch()
    status("Listing " .. s.name .. "...", "busy", "posting")
end

-- Called when the game confirms a listing. Lines up the next item, but never posts it.
function ns.Posted(id)
    local s = ns.sale
    if not s or s.id ~= id or s.stage ~= "posting" then return end
    if s.qty ~= s.asked and s.qty < s.have and s.listed == 0 then ns.DB.batch[id] = s.qty end      -- you chose a batch size: remember it
    local own = ns.DB.owned[ns.char] or { "", 0 }
    own[3] = ns.now()
    own[1] = (own[1] ~= "" and own[1] .. "," or "") .. id .. ":" .. s.qty .. ":" .. s.price
    ns.DB.owned[ns.char] = own
    pcall(ns.ListedBatch, id, s.name, s.qty, s.price, s.duration)
    ns.pendingPost[id] = { qty = s.qty, bags = num(s.bagsAtPost) > 0 and s.bagsAtPost or bagCount(id), at = ns.now() }
    if ns.DB.cancelled then ns.DB.cancelled[id] = nil end
    local done = ("Listed %d %s at %s."):format(s.qty, s.name, ns.Money(s.price))
    if ns.MarkPosted then ns.MarkPosted(id, s.qty, s.price, s.name) end
    s.note = "Click another item to go on."
    status(done, "good", "idle")
    if ns.Refresh then ns.Refresh() end
    ns.PrepareNext(nil, true)                                          -- 118: the next one from the scan, without asking again
end

-- When your bags change: an item prepared but no longer there is dropped, and a smaller pile shrinks the amount.
function ns.CheckSaleStillHere()
    local s = ns.sale
    if not s or not s.id or s.who or not (s.stage == "ready" or s.stage == "confirm" or s.stage == "checking") then return end
    local n = bagCount(s.id)
    local p = ns.pendingPost[s.id]
    if p and n >= p.bags then n = n - p.qty end
    if n <= 0 then ns.Trace("bags", s.name .. " gone"); ns.sale = nil; ns.PrepareNext(); return true end
    if n < num(s.have) then s.have = n; if num(s.qty) > n then s.qty = n; s.fresh = true end end
end

-- Lines up the first thing that's ready to list, so the panel is filled in when you arrive and after each post. It never posts.
-- The Sell page's search and filters: where the goods are, which ones, and a name search. Remembered, apart from the search.
ns.WHERE = { { "Everywhere" }, { "In my bags", "bags" }, { "In my bank", "bank" }, { "In my mailbox", "mail" }, { "Other characters", "other" } }
ns.SHOW = { { "Everything" }, { "Good to list now", "ready" }, { "Investments", "invest" }, { "Worth crafting instead", "craft" }, { "Skipped this session", "skipped" } }
function ns.SellWhere() return ns.DB.ui.sellWhere or (ns.DB.ui.sellWho and "char:" .. ns.DB.ui.sellWho) end
function ns.SellFilter(x)
    local where = ns.SellWhere()
    if where == "bags" and (x.who or x.bank) then return false end
    if where == "bank" and not x.bank then return false end
    if where == "mail" and x.who ~= ns.char then return false end
    if where == "other" and (not x.who or x.who == ns.char) then return false end
    if where and where:find("^char:") and (x.who or ns.char) ~= where:sub(6) then return false end
    local show = ns.DB.ui.sellShow
    if show == "ready" and not (x.state == 1 and not x.who and not x.bank) then return false end
    if show == "invest" and not x.invest then return false end
    if show == "craft" and not x.craft then return false end
    if show == "skipped" and not x.skipped then return false end
    local q = ns.sellSearch
    if q and q:find("%S") and not (x.name or ""):lower():find(q:lower():gsub("^%s+", ""):gsub("%s+$", ""), 1, true) then return false end
    return true
end
function ns.SellFilterText()
    local t = {}
    local where = ns.SellWhere()
    for _, o in ipairs(ns.WHERE) do if o[2] and o[2] == where then t[#t + 1] = o[1]:lower() end end
    if where and where:find("^char:") then t[#t + 1] = "on " .. where:sub(6) end
    for _, o in ipairs(ns.SHOW) do if o[2] and o[2] == ns.DB.ui.sellShow then t[#t + 1] = o[1]:lower() end end
    if ns.sellSearch and ns.sellSearch:find("%S") then t[#t + 1] = ('"%s"'):format(ns.sellSearch) end
    return table.concat(t, ", ")
end

function ns.PrepareNext(done, quick)
    if not ns.atAuctionHouse or (ns.sale and ns.sale.stage ~= "idle") then return end
    local list = ns.SellList()
    for _, r in ipairs(list) do                                       -- goods you just cancelled to relist come first
        if r.ticked and not r.bank and ns.SellFilter(r) and ns.DB.cancelled and ns.DB.cancelled[r.id] then
            ns.Prepare(r, quick)
            if done and ns.sale then ns.sale.done = done end
            return
        end
    end
    for _, r in ipairs(list) do
        if r.ticked and not r.bank and ns.SellFilter(r) then
            ns.Prepare(r, quick)
            if done and ns.sale then ns.sale.done = done end
            return
        end
    end
end

function ns.PostFailed(message)
    local m = tostring(message or ""):lower()
    if ns.sale and ns.sale.stage == "posting" and (m:find("charge") or (ERR_AUCTION_USED_CHARGES and message == ERR_AUCTION_USED_CHARGES)) then   -- 221
        return status(("Not listed: the game won't take a partly used %s. Put the used one in your bank (or use it up), then click Post again."):format(ns.sale.name or "item"), "warn", "ready")
    end
    if ns.sale and ns.sale.stage == "posting" then
        status(("Not listed%s. Nothing was posted: fix that, then click Post to try again."):format(message and ": " .. tostring(message):gsub("%.$", "") or ""), "warn", "ready")
    end
end

---------------------------------------------------------------------------------------------------
-- Worn gear, so the dashboard knows what each character still needs.

function ns.Gear()
    local t = {}
    for slot = 1, 19 do
        local link = GetInventoryItemLink("player", slot)
        local id = link and tonumber(link:match("item:(%d+)"))
        if id and slot ~= 4 then
            local name = (C_Item.GetItemInfo(link)) or link:match("%[(.-)%]") or ""
            t[#t + 1] = slot .. ":" .. id .. ":" .. num((C_Item.GetDetailedItemLevelInfo(link))) .. ":" .. ns.clean(name):gsub("[:,]", " ")
        end
    end
    local line = table.concat(t, ",")
    if line == "" or ns.DB.gear[ns.char] == line then return end
    ns.DB.gear[ns.char] = line
    ns.Log("G", (select(2, UnitClass("player"))) or "", num(UnitLevel("player")), line)
end
