-- Works out what to list, how many, and at what price. It prepares one listing at a time; only your click posts it.
local _, ns = ...
local num = ns.num
local DEFAULT_BATCH, FAILED_PER_SALE = 100, .6
local NOW, BANK, WAIT, HOLD, LISTED = 1, 2, 3, 4, 5
ns.STATE = { "List now", "In your bank", "Wait", "Hold", "Listed" }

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
function ns.PaidEach(id, holding)
    local left, cost, got = holding, 0, 0
    for k = #ns.DB.log, 1, -1 do
        if left <= 0 then break end
        local kind, item, qty, paid = ns.DB.log[k]:match("^([BV])|%d+|[^|]*|(%d+)|[^|]*|(%d+)|(%d+)")
        if kind and tonumber(item) == id then
            qty, paid = tonumber(qty), tonumber(paid)
            local take = math.min(left, qty)
            cost = cost + paid / qty * take; got = got + take; left = left - take
        end
    end
    if got > 0 then return cost / got end
end

function ns.Listed(id)
    local units, lowest = 0, nil
    for i, n, p in ((ns.DB.owned[ns.char] or { "" })[1]):gmatch("(%d+):(%d+):(%d+)") do
        if tonumber(i) == id then units = units + tonumber(n); lowest = math.min(lowest or math.huge, tonumber(p)) end
    end
    return units, lowest
end

function ns.Batch(id) return ns.DB.batch[id] or DEFAULT_BATCH end

local function eachSlot(fn)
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
        if c.itemID ~= id or c.isLocked then return end
        local loc = ItemLocation:CreateFromBagAndSlot(bag, slot)
        if C_AuctionHouse.IsSellItemValid(loc, false) and C_AuctionHouse.GetItemCommodityStatus(loc) == Enum.ItemCommodityStatus.Commodity then
            found = loc; return true
        end
    end)
    return found
end

-- The lowest price that gets your money back after the cut and the deposits you can expect to lose.
function ns.BreakEven(paid, deposit) return math.ceil((paid + (deposit or 0) * FAILED_PER_SALE) / cut()) end

-- The price to match. A few odd cheap units are ignored, because they sell out within about an hour.
function ns.MarketPrice(levels, soldPerDay)
    local ignore, seen = math.floor((soldPerDay or 0) * .05), 0
    for _, l in ipairs(levels) do
        seen = seen + l[2]
        if seen > ignore then return l[1] end
    end
    return levels[#levels] and levels[#levels][1]
end

-- Whether now is a good moment to list. Returns a state and the reason.
function ns.Advice(d, price)
    if not d or price <= 0 or d.usual <= 0 then return NOW, "Not enough history to time this one yet." end
    local gap = (price / d.usual - 1) * 100
    if gap <= -10 then
        return HOLD, ("%d%% under its usual %s.%s"):format(math.floor(-gap + .5), ns.Money(d.usual),
            d.trend <= -15 and " Still falling, so holding is a gamble." or " Keep it for now.")
    end
    if gap >= 10 then return NOW, ("%d%% over its usual price."):format(math.floor(gap + .5)) end
    if d.curve then
        local hour = math.floor((ns.now() + (MarketTrader_Data.utc or 0)) / 3600) % 24
        local best = 0
        for k = 1, 23 do best = math.max(best, d.curve[(hour + k) % 24 + 1]) end
        if best >= d.curve[hour + 1] * 1.05 then
            for k = 1, 23 do
                local h = (hour + k) % 24
                if d.curve[h + 1] >= best * .98 then
                    return WAIT, ("Usually %d%% higher around %02d:00."):format(math.floor((best / d.curve[hour + 1] - 1) * 100 + .5), h)
                end
            end
        end
        return NOW, "A good time of day for it."
    end
    return NOW, "Around its usual price."
end

-- The shortest listing that should still sell: longer ones cost a bigger deposit. Returns 1, 2 or 3 and the reason.
function ns.Period(d, qty)
    if not d or d.sold <= 0 then return 2, "8 hours, as its sales aren't known." end
    local hours = qty / (d.sold / 24)
    local about = hours < 1 and "under an hour" or ("about %d hours"):format(math.ceil(hours))
    if hours <= 1 then return 1, "2 hours: this many sell in " .. about .. "." end
    if hours <= 5 then return 2, "8 hours: this many sell in " .. about .. "." end
    return 3, "24 hours: this many take " .. about .. " to sell."
end

-- Everything you could list, with the things to list now at the top.
function ns.SellList()
    local have, names, out = {}, {}, {}
    eachSlot(function(c) have[c.itemID] = (have[c.itemID] or 0) + num(c.stackCount); names[c.itemID] = c.itemName end)
    local function row(id, qty, bank)
        local d = ns.Item(id)
        local listed, mine = ns.Listed(id)
        local paid, price = ns.PaidEach(id, qty), d and d.min or 0
        if not ((d and d.signal ~= "Vendor" and price > 0) or paid) then return end
        local r = { id = id, name = d and d.name or names[id] or ("Item " .. id), have = qty, listed = listed, paid = paid, price = price, bank = bank,
            qty = math.min(qty, math.max(0, ns.Batch(id) - listed)) }
        r.each = price > 0 and price * cut() - (paid or 0) or 0
        r.state, r.why = ns.Advice(d, price)
        if paid and price > 0 and price < ns.BreakEven(paid) then r.state = HOLD; r.why = ("Below what you paid (%s). "):format(ns.Money(paid)) .. (r.why:find("falling") and "Still falling." or "Wait if you can.")
        elseif r.qty == 0 then r.state = LISTED; r.why = ("%d already listed. Holding %d back."):format(listed, qty)
        elseif r.state == NOW then
            if paid and price > 0 then r.why = r.why .. (" Paid %s, about %s profit each."):format(ns.Money(paid), ns.Money(r.each)) end
            if qty > r.qty then r.why = r.why .. (" Keeps %d back."):format(qty - r.qty) end
        end
        local stored = not bank and d and num(C_Item.GetItemCount(id, true, false, true)) - num(C_Item.GetItemCount(id)) or 0
        if stored > 0 then r.why = r.why .. (" %d more in your bank."):format(stored) end
        if mine and price > 0 and price < mine then r.why = ("Undercut: yours %s, cheapest %s. "):format(ns.Money(mine), ns.Money(price)) .. r.why end
        if bank then
            if r.state ~= NOW then return end          -- no need to fetch it yet
            r.state = BANK
        end
        out[#out + 1] = r
    end
    for id, qty in pairs(have) do row(id, qty) end
    for id in pairs(MarketTrader_Data.items) do
        local stored = num(C_Item.GetItemCount(id, true, false, true)) - num(C_Item.GetItemCount(id))
        if stored > 0 and not have[id] then row(id, stored, true) end
    end
    table.sort(out, function(a, b)
        if a.state ~= b.state then return a.state < b.state end
        local x, y = a.each * a.qty, b.each * b.qty
        if x ~= y then return x > y end
        return a.id < b.id
    end)
    return out
end

-- A short reminder at the mailbox or bank, at most once an hour.
function ns.Remind()
    if not ns.char or (ns.reminded and ns.now() - ns.reminded < 3600) then return end
    local t, more = {}, 0
    for _, r in ipairs(ns.SellList()) do
        if r.state <= BANK and r.price > 0 then if #t < 3 then t[#t + 1] = r.name .. " x" .. r.have .. (r.bank and " (bank)" or "") else more = more + 1 end end
    end
    if #t == 0 then return end
    ns.reminded = ns.now()
    ns.Say("good to list now: " .. table.concat(t, ", ") .. (more > 0 and (" and " .. more .. " more") or "") .. ".")
end

---------------------------------------------------------------------------------------------------
-- One prepared listing at a time: ns.sale = { id, name, qty, price, duration, stage, note }

local function tell(note, stage)
    if ns.sale then ns.sale.note = note; ns.sale.stage = stage or ns.sale.stage end
    if ns.ShowSale then ns.ShowSale() end
end

function ns.Prepare(row)
    if not ns.atAuctionHouse then ns.sale = { note = "Open the auction house first.", stage = "idle" }; return tell(ns.sale.note) end
    if row.bank then ns.sale = { note = "Take the " .. row.name .. " out of your bank first.", stage = "idle" }; return tell(ns.sale.note) end
    if not ns.Location(row.id) then ns.sale = { note = row.name .. " isn't a stacking good. List it on the game's own Sell tab" .. (row.price > 0 and " at about " .. ns.Money(math.max(row.price, row.paid and ns.BreakEven(row.paid) or 0)) or "") .. ".", stage = "idle" }; return tell(ns.sale.note) end
    ns.sale = { id = row.id, name = row.name, qty = math.max(1, row.qty > 0 and row.qty or math.min(row.have, ns.Batch(row.id))), have = row.have,
        paid = row.paid, price = row.price, listed = row.listed, duration = 2, stage = "checking" }
    ns.sale.asked = ns.sale.qty
    local period
    ns.sale.duration, period = ns.Period(ns.Item(row.id), ns.sale.qty)
    tell("Checking live prices...")
    local this = ns.sale
    local function ready(levels)
        local s = ns.sale
        if s ~= this or s.stage ~= "checking" then return end
        local d = ns.Item(s.id)
        local market = ns.MarketPrice(levels, d and d.sold)
        local deposit = num(C_AuctionHouse.CalculateCommodityDeposit(s.id, s.duration, 1))
        local floor = s.paid and ns.BreakEven(s.paid, deposit)
        local vendor = num((select(11, C_Item.GetItemInfo(s.id))))
        s.price = market or (d and d.usual > 0 and d.usual) or s.price
        if s.price <= 0 then s.price = floor or vendor * 2 end
        local note = market and ("Matches the live price, %s."):format(ns.Money(market)) or levels.late and "The live check didn't answer, so this price may be out of date. Click the item to try again."
            or "None listed by anyone else, so this is the usual price. Check it."
        if floor and s.price < floor then
            note = ("The price is %s, below your break-even of %s. Set to break-even; it may be better to wait."):format(ns.Money(s.price), ns.Money(floor)); s.price = floor
        end
        if vendor > 0 and s.price * cut() <= vendor then note = ("A vendor pays %s each, which beats this. Sell it there instead."):format(ns.Money(vendor)) end
        local state, why = ns.Advice(d, market or 0)
        if market and (state == WAIT or state == HOLD) then note = note .. " " .. ns.STATE[state] .. ": " .. why end
        note = note .. " " .. period
        if d and d.sold > 0 and s.qty > d.sold / 2 then note = note .. (" Only about %d sell in a day, so consider fewer."):format(d.sold) end
        if not C_AuctionHouse.SupportsCopperValues or not C_AuctionHouse.SupportsCopperValues() then s.price = math.ceil(s.price / 100) * 100 end
        s.fresh, s.wake = true, true
        tell(note, "ready")
    end
    ns.Levels(row.id, ready)
    C_Timer.After(6, function() ready({ late = true }) end)      -- the game sometimes drops a search when it is busy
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
    if not price then return tell("Type a price like 73s or 1g 20s.") end
    if not qty or qty < 1 or qty ~= math.floor(qty) then return tell("Type a whole number to list.") end
    local loc = ns.Location(s.id)
    if not loc then return tell("That item is no longer in your bags.", "idle") end
    local most = num(C_AuctionHouse.GetAvailablePostCount(loc))
    if qty > most then return tell(("You can list at most %d."):format(most)) end
    if s.stage == "confirm" and (qty ~= s.qty or price ~= s.price) then s.stage = "ready" end
    s.qty, s.price = qty, price
    if s.stage == "confirm" then
        C_AuctionHouse.ConfirmPostCommodity(loc, s.duration, qty, price)
        return tell("Listing...", "posting")
    end
    if C_AuctionHouse.PostCommodity(loc, s.duration, qty, price) then
        s.wake = true
        return tell("The game wants you to confirm this price. Check it, then click again.", "confirm")
    end
    tell("Listing...", "posting")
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
    local done = ("Listed %d %s at %s."):format(s.qty, s.name, ns.Money(s.price))
    tell(done .. " Click another item to go on.", "idle")
    if ns.Refresh then ns.Refresh() end
end

function ns.PostFailed()
    if ns.sale and ns.sale.stage == "posting" then tell("The game refused that listing. Nothing was posted. Click the item to try again.", "idle") end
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
