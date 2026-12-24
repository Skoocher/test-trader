-- The Scan button. Asks the auction house for its item list (every item's cheapest price and amount), then looks closer at the
-- few that might be worth buying. It only reads, and only when you click. The game's own "full scan" isn't used, because on busy
-- realms it can take many minutes and is limited to one every 15 minutes.
local _, ns = ...
local num = ns.num
local CLOSER, WAIT = 40, 60                                      -- items to look at closely; seconds between scans
local NEUTRAL = { ["Booty Bay"] = true, ["Gadgetzan"] = true, ["Everlook"] = true, ["Ratchet"] = true }
local job
ns.scanText = nil

---------------------------------------------------------------------------------------------------
-- Prices: the newer of your scan and the hourly file.

local function fresh()
    local s = ns.DB and ns.DB.scan
    return type(s) == "table" and num(s.ts) > MarketTrader_Data.ts and s or nil
end
function ns.PricesFrom() local s = fresh(); return s and s.ts or MarketTrader_Data.ts, s ~= nil end
function ns.Chances() local s = fresh(); return s and s.chances or MarketTrader_Data.chances end

-- The list you see: sized to the gold you are carrying, and without vendor flips the game says don't pay.
-- No more than a quarter of your gold goes into one thing.
function ns.Shown()
    local out, gold, fit = {}, GetMoney and num(GetMoney()) or 0, ns.DB.ui.fit
    for _, c in ipairs(ns.Chances()) do
        local ok, units, d = true, c[5], ns.Item(c[2])
        if ns.DB.ui.mine and not ns.CanMake(c) then ok = false end
        if ok and c[11] and ns.DB.ui.recipes ~= "all" then
            local state = ns.RecipeState(c[11], c[2], c[12])
            if ns.DB.ui.recipes == "learn" then ok = state == "learn" else ok = state == "known" or state == "unread" or state == "none" end
        end
        if ok and c[1] == "deal" and ns.Raised("deal") and d and d.usual > 0 and c[3] > d.usual * (1 - ns.T("deal") / 100) then ok = false end
        if ok and c[1] ~= "vendor" and c[1] ~= "craft" and c[1] ~= "disenchant" and not ns.SellsEnough(c[2], c[4]) then ok = false end
        local base = num(MarketTrader_Data.rules and MarketTrader_Data.rules.least)
        if ok and base > 0 and ns.T("least") > base and c[6] < ns.T("least") then ok = false end
        if c[1] == "vendor" then
            local pays = select(11, C_Item.GetItemInfo(c[2]))
            if pays and d and d.min > 0 and d.min >= pays then ok = false end
        end
        if ok and fit and c[3] > 0 then
            units = math.min(units, math.max(1, math.floor(gold * ns.T("share") / 100 / c[3])))
            if c[3] > gold then ok = false end
        end
        if ok and units == c[5] then out[#out + 1] = c
        elseif ok then
            local x = {}
            for k, v in pairs(c) do x[k] = v end
            x[5], x[6], x.fewer = units, math.floor(c[6] * units / c[5] + .5), true
            if x[6] >= num(MarketTrader_Data.rules and MarketTrader_Data.rules.least) then out[#out + 1] = x end
        end
    end
    table.sort(out, function(a, b) if a[6] ~= b[6] then return a[6] > b[6] end if a[2] ~= b[2] then return a[2] < b[2] end return a[1] < b[1] end)
    return out
end
function ns.Item(id)
    local d = MarketTrader_Data.items[id]
    if not d then return end
    local s = fresh()
    local at = s and d[6] ~= "Vendor" and (s.items[id] or { 0, 0 })
    return { name = d[1], min = at and at[1] or d[2], usual = d[3], sold = d[4], listed = at and at[2] or d[5], signal = d[6], trend = d[7] or 0,
        curve = d[8] or nil, days = d[9] or 0, pays = d[10] or 0, rate = d[11] or d[4] > 0 and d[4] or nil }
end
-- Also covers things the tracker doesn't follow, as long as you own some.
function ns.PriceOf(id)
    local d, s = ns.Item(id), fresh()
    return d and d.min or s and s.items[id] and s.items[id][1] or 0
end

-- What is for sale, cheapest first: { { price, units }, ... } without your own listings, and whether it is only a rough idea.
-- Best is a live answer from the last quarter of an hour, then the hourly file. After a scan only the cheapest price is known.
local live, books = {}, {}
function ns.Live(id, levels) live[id] = { at = ns.now(), levels = levels }; if ns.Target and ns.Target(id) then pcall(ns.CheckTargets) end end
function ns.IsLive(id) return live[id] and ns.now() - live[id].at < 900 or false end
-- The live levels if they're no older than `most` seconds.
function ns.LiveLevels(id, most) local l = live[id]; if l and ns.now() - l.at <= (most or 120) then return l.levels, l.at end end
function ns.LiveAt(id) return live[id] and live[id].at end
local function mine(id)
    local t = {}
    for _, own in pairs(ns.DB.owned) do
        if own[3] and ns.now() - own[3] < 86400 then
            for i, n, p in own[1]:gmatch("(%d+):(%d+):(%d+)") do if tonumber(i) == id then p = tonumber(p); t[p] = (t[p] or 0) + tonumber(n) end end
        end
    end
    return t
end
-- After a scan only the cheapest price and the total are known, so a big order can look better than it is.
function ns.Rough(id)
    if ns.IsLive(id) or not fresh() then return end
    local d, levels = ns.Item(id), MarketTrader_Data.book and MarketTrader_Data.book[id]
    if not d or d.min == 0 or levels and levels[1] == d.min then return end              -- unchanged since the hourly update, which has the amounts
    local a = { ("from %s"):format(ns.Money(d.min)), ("%d listed"):format(d.listed) }
    if d.rate then a[3] = ("%s sell a day"):format(d.rate >= 10 and "about " .. math.floor(d.rate + .5) or d.rate >= 1 and "only " .. math.floor(d.rate + .5) or "hardly any") end
    return "|cffffb060Rough price:|r " .. table.concat(a, ", ") .. ". Press Check."
end
-- The newest cheapest price: a live check from the last quarter of an hour, then your scan, then the hourly file.
-- price, when it was seen, and where from.
function ns.Newest(id)
    local l = live[id]
    if l and ns.now() - l.at < 900 and l.levels and l.levels[1] then return l.levels[1][1], l.at, "live check" end
    local d, s = ns.Item(id), fresh()
    if not d then return 0, MarketTrader_Data.ts, "hourly prices" end
    if s and s.items[id] then return d.min, s.ts, "your scan" end
    return d.min, MarketTrader_Data.ts, "hourly prices"
end
function ns.Book(id)
    local l, s = live[id], fresh()
    if l and ns.now() - l.at < 900 then return l.levels, false end
    if books.from ~= MarketTrader_Data.book then books = { from = MarketTrader_Data.book } end
    if not books[id] then
        local t, flat = {}, MarketTrader_Data.book and MarketTrader_Data.book[id] or {}
        for k = 1, #flat, 2 do t[#t + 1] = { flat[k], flat[k + 1] } end
        books[id] = t
    end
    local all, own, out = books[id], mine(id), {}
    local at = s and s.items[id]
    if s and not at then return {}, true end
    if at and (not all[1] or all[1][1] ~= at[1]) then all = { { at[1], at[2] } } end
    for _, v in ipairs(all) do
        local left = v[2] - (own[v[1]] or 0)
        if left > 0 then out[#out + 1] = { v[1], left } end
    end
    if not out[1] and not all[1] and (ns.Item(id) or { min = 0 }).min > 0 then local d = ns.Item(id); out[1] = { d.min, math.max(1, d.listed) } end
    return out, all ~= books[id] or #out == 0
end

---------------------------------------------------------------------------------------------------
-- The same rules the dashboard uses (tracker/strategies.py), applied to the fresh prices.

-- Cheap goods earn little each, so many must sell. Dearer ones can move more slowly.
local function sellsEnough(d)
    local R, rate = MarketTrader_Data.rules or {}, d[11] or num(d[4])
    if num(d[3]) < num(R.cheap) then return rate > num(R.busy) end
    return rate >= num(R.slow)
end
local function upTo(levels, limit, most)
    local units, cost = 0, 0
    for _, l in ipairs(levels) do
        if l[1] > limit or units >= most then break end
        local take = math.min(l[2], most - units)
        units, cost = units + take, cost + take * l[1]
    end
    return units, cost
end

function ns.Rework(prices, levels)
    local D, out = MarketTrader_Data, {}
    local R = D.rules or { deal = 15, margin = 10, fee = .12 }
    local cut, need = 1 - D.cut / 100, 1 + R.margin / 100
    local function net(price, id) return price * cut - num(D.items[id] and D.items[id][10]) * R.fee end
    local function add(strat, id, limit, units, cost, sell, gain, why, risk)
        if units < 1 or gain <= 0 or gain < num(R.least) then return end
        out[#out + 1] = { strat, id, math.floor(limit + .5), math.floor(sell + .5), units, math.floor(gain + .5), why, risk }
        return out[#out]
    end
    for id, l in pairs(levels) do
        local d = D.items[id]
        local paused = D.paused and num(D.paused[id]) > ns.now()                    -- Blizzard changed how many there are: its past says little
        if d and l[1] and not (D.plain and D.plain[id]) and not paused then          -- uncommon gear is for disenchanting only
            local known = select(11, C_Item.GetItemInfo(id))                   -- the game's own vendor price, if it has loaded
            local pays, usual, sells = known or num(d[10]), d[3], d[6] == "Moving" or d[6] == "High demand"
            local n, cost = upTo(l, num(pays) - 1, math.huge)
            if n > 0 and (known or n <= math.max(20, num(prices[id] and prices[id][2]) * .5) and not (usual > 0 and usual < pays * .9)) then add("vendor", id, pays - 1, n, cost, pays, pays * n - cost, n .. " listed for less than a vendor pays.", "None") end
            if usual > 0 and sells and sellsEnough(d) then
                local off, share = (1 - l[1][1] / usual) * 100, math.max(1, math.floor(d[4] * .2 + .5))
                if off >= R.deal and d[7] > -25 then
                    local limit = net(usual, id) / need
                    n, cost = upTo(l, limit, share)
                    add("deal", id, limit, n, cost, usual, net(usual, id) * n - cost, ("Cheapest is %d%% below its usual price, and it is still selling."):format(off), "Low")
                end
                local below, total = 0, 0
                for k = 1, #l - 1 do
                    below, total = below + l[k][2], total + l[k][1] * l[k][2]
                    if below > d[4] * .5 then break end
                    local after = l[k + 1][1]
                    if after >= l[k][1] * 1.3 and after <= usual * 1.3 and d[4] >= 4 then
                        local gain = net(after - 1, id) * below - total
                        if gain >= total * (need - 1) then
                            add("gap", id, l[k][1], below, total, after - 1, gain, ("Only %d for sale before the price jumps %d%%."):format(below, 100 * (after / l[k][1] - 1)), "High")
                        end
                        break
                    end
                end
            end
        end
    end
    for _, c in ipairs(D.chances) do
        local strat, id = c[1], c[2]
        if strat == "trend" or strat == "timing" or strat == "cycle" then     -- still there at that price?
            local n, cost = upTo(levels[id] or {}, c[3], c[5])
            add(strat, id, c[3], n, cost, c[4], net(c[4], id) * n - cost, c[7], c[8])
        elseif strat == "craft" or strat == "disenchant" then                 -- move each ingredient by how much its price changed
            local was, is, short = 0, 0, false
            for part, cost in pairs(c[9] or {}) do
                local before, now = num(D.items[part] and D.items[part][2]), prices[part]
                was = was + cost
                if before > 0 then
                    if now then is = is + cost * now[1] / before else short = true end
                else is = is + cost end
            end
            local make, sell, main = c[3], c[4], c[10]
            if was > 0 then make = make * is / was end
            if strat == "craft" then
                local p, usual = prices[id], num(D.items[id] and D.items[id][3])
                if p then sell = usual > 0 and math.min(p[1], usual) or p[1] end
            elseif main and D.items[main] and D.items[main][2] > 0 then
                local usual, p = D.items[main][3], prices[main]
                local cap = function(v) return usual > 0 and math.min(v, usual) or v end
                if p then sell = sell * cap(p[1]) / cap(D.items[main][2]) end
            end
            local each = strat == "craft" and net(sell, id) or sell
            if not short and make > 0 and each >= make * need then
                local row = add(strat, id, make, c[5], 0, sell, (each - make) * c[5], c[7], c[8])
                if row then row[11], row[12], row[13] = c[11], c[12], c[13] end
            end
        elseif strat == "route" then out[#out + 1] = c end                    -- the other house can't be seen from here
    end
    table.sort(out, function(a, b) if a[6] ~= b[6] then return a[6] > b[6] end return a[2] < b[2] end)
    return out
end

---------------------------------------------------------------------------------------------------
-- Asking, one request at a time and only when the auction house is ready for it.

local function status(text) ns.scanText = text; if ns.ScanButtons then ns.ScanButtons() end end
local function stop(why)
    job = nil; status(nil)
    if why then ns.Say(why) end
    pcall(ns.CheckTargets)
end
function ns.Scanning() return job ~= nil end

local function ask(j, send, tries)
    if job ~= j then return end
    if not C_AuctionHouse.IsThrottledMessageSystemReady() then
        if (tries or 0) > 300 then return stop("the auction house is too busy to scan. Try again in a minute.") end
        return C_Timer.After(.1, function() ask(j, send, (tries or 0) + 1) end)
    end
    j.step = (j.step or 0) + 1
    local step = j.step
    C_Timer.After(j.phase == "list" and 25 or 6.5, function()                -- no answer
        if job ~= j or j.step ~= step then return end
        if j.phase == "list" then stop("the auction house didn't answer, so nothing was changed. Try again in a minute.") else j.look() end
    end)
    local ok = pcall(send)
    if not ok and job == j and j.step == step then stop("the game refused the scan, so nothing was changed.") end
end

local function finish(j)
    local chances = ns.Rework(j.prices, j.levels)
    ns.DB.scan = { ts = ns.now(), items = j.prices, chances = chances }
    local n = 0
    for id in pairs(j.prices) do if MarketTrader_Data.items[id] then n = n + 1 end end
    local _, under = ns.Auctions()
    stop(("scan done. %d prices updated, %d chances now%s."):format(n, #chances, under > 0 and (", and %d of your auctions undercut"):format(under) or ""))
    ns.Chime(); ns.Refresh()
end

-- Which items deserve a closer look: existing calls that may still be good, and anything that is suddenly cheap.
local function shortlist(prices)
    local D, want, list = MarketTrader_Data, {}, {}
    local R = D.rules or { deal = 15 }
    for _, c in ipairs(D.chances) do
        local p = prices[c[2]]
        if c[1] ~= "craft" and c[1] ~= "disenchant" and c[1] ~= "route" and p and p[1] <= c[3] then want[c[2]] = num(c[6]) end
    end
    for id, p in pairs(prices) do
        local d = D.items[id]
        if d and d[6] ~= "Vendor" then
            local pays = num(select(11, C_Item.GetItemInfo(id)) or d[10])
            local gain = math.max(0, pays - p[1]) * p[2]
            if d[3] > 0 and (d[6] == "Moving" or d[6] == "High demand") and p[1] <= d[3] * (1 - R.deal / 100) and d[7] > -25 then
                gain = math.max(gain, (d[3] - p[1]) * math.min(p[2], math.max(1, d[4] * .2)))
            end
            if gain > 0 then want[id] = math.max(want[id] or 0, gain) end
        end
    end
    for id, gain in pairs(want) do list[#list + 1] = { id, gain } end
    table.sort(list, function(a, b) if a[2] ~= b[2] then return a[2] > b[2] end return a[1] < b[1] end)
    for k = #list, CLOSER + 1, -1 do list[k] = nil end
    return list
end

local function closer(j)
    j.phase, j.levels, j.list, j.at = "look", {}, shortlist(j.prices), 0
    function j.look()
        if job ~= j then return end
        j.at = j.at + 1
        local x = j.list[j.at]
        if not x then return finish(j) end
        local id = x[1]
        status(("Scanning: checking %d of %d"):format(j.at, #j.list))
        local class = select(6, C_Item.GetItemInfoInstant(id))
        local seen, info = pcall(C_AuctionHouse.GetItemKeyInfo, C_AuctionHouse.MakeItemKey(id))
        if class == 2 or class == 4 or seen and info and info.isCommodity == false then j.levels[id] = { { j.prices[id][1], 1 } }; return j.look() end       -- gear: take the cheapest one
        j.waiting = id
        ask(j, function() C_AuctionHouse.SendSearchQuery(C_AuctionHouse.MakeItemKey(id), { { sortOrder = Enum.AuctionHouseSortOrder.Price, reverseSort = false } }, false) end)
    end
    j.look()
end

local function listed(j)
    local rows = C_AuctionHouse.GetBrowseResults()
    local D, prices, owned, found, expected = MarketTrader_Data, {}, {}, 0, 0
    for _, line in pairs(ns.DB.hold) do for i in line:gmatch("(%d+):%d+:") do owned[tonumber(i)] = true end end
    for _, r in ipairs(rows) do
        local id, price, qty = r.itemKey and num(r.itemKey.itemID) or 0, num(r.minPrice), num(r.totalQuantity)
        if price > 0 and qty > 0 and (D.items[id] or owned[id]) then
            local p = prices[id]
            if p then p[1], p[2] = math.min(p[1], price), p[2] + qty else prices[id] = { price, qty } end
        end
    end
    for id, d in pairs(D.items) do if d[2] > 0 then expected = expected + 1; if prices[id] then found = found + 1 end end end
    if expected >= 10 and found < expected * .4 then
        return stop("this list doesn't look like your own auction house, so nothing was changed. Scan at your faction's auctioneer.")
    end
    j.prices = prices
    closer(j)
end

-- 97: a name that isn't in the price list, looked up on the auction house. done(list of { id, name, min, n }) or done(nil, why).
local lookup
function ns.LookupName(words, done)
    if job then return done(nil, "Wait for the scan to finish, then press Enter again.") end
    if not ns.atAuctionHouse then return done(nil, "It isn't in the price list. Open the auction house and press Enter to look it up there.") end
    local F, filters = Enum.AuctionHouseFilter or {}, {}
    for _, k in ipairs({ "PoorQuality", "CommonQuality", "UncommonQuality", "RareQuality", "EpicQuality", "LegendaryQuality" }) do filters[#filters + 1] = F[k] end
    local this = { words = words, done = done }
    lookup = this
    ns.Trace("lookup", words)
    C_AuctionHouse.SendBrowseQuery({ searchString = words, sorts = { { sortOrder = Enum.AuctionHouseSortOrder.Price, reverseSort = false }, { sortOrder = Enum.AuctionHouseSortOrder.Name, reverseSort = false } },
        minLevel = 0, maxLevel = 0, filters = filters, itemClassFilters = {} })
    C_Timer.After(6, function() if lookup == this then lookup = nil; done(nil, "No answer from the auction house. Press Enter to try again.") end end)
end
function ns.BrowseAnswer()
    if lookup and not job then
        local l, out = lookup, {}
        lookup = nil
        for _, r in ipairs(C_AuctionHouse.GetBrowseResults() or {}) do
            local id = r.itemKey and r.itemKey.itemID
            if id and #out < 8 then
                local name = C_Item.GetItemInfo(id) or ns.GoodName(id)
                out[#out + 1] = { id = id, name = name, min = num(r.minPrice), n = num(r.totalQuantity) }
                if ns.DB.names and name and name ~= "" then ns.DB.names[id] = name end
            end
        end
        return l.done(out)
    end
    local j = job
    if not j or j.phase ~= "list" then return end
    local rows = #C_AuctionHouse.GetBrowseResults()
    if rows < (j.rows or 0) then return stop("the scan stopped because you searched for something. Nothing was changed.") end
    if rows == j.rows and not C_AuctionHouse.HasFullBrowseResults() then return end                          -- the same answer announced twice
    j.rows = rows; j.step = (j.step or 0) + 1
    status(("Scanning: %d items"):format(rows))
    if C_AuctionHouse.HasFullBrowseResults() then return listed(j) end
    ask(j, function() C_AuctionHouse.RequestMoreBrowseResults() end)
end
function ns.BrowseFailed() if lookup and not job then local l = lookup; lookup = nil; return l.done(nil, "The auction house couldn't answer. Try again in a minute.") end; if job and job.phase == "list" then stop("the auction house couldn't send its list. Try again in a minute.") end end
function ns.SearchAnswer(id, levels)
    local j = job
    if not j or j.phase ~= "look" or j.waiting ~= id then return end
    j.waiting = nil; j.step = j.step + 1; j.levels[id] = levels
    j.look()
end

-- One click starts it, another stops it.
function ns.Scan()
    if job then return stop("scan stopped. Nothing was changed.") end
    if not ns.atAuctionHouse then return ns.Say("open the auction house first, then click Scan.") end
    if next(MarketTrader_Data.items) == nil then return ns.Say("install the addon from your dashboard first, so it knows what to look for.") end
    if GetSubZoneText and NEUTRAL[GetSubZoneText() or ""] then return ns.Say("this is the neutral auction house. Scan at your own faction's, so your prices stay right.") end
    local since = ns.now() - num(ns.lastScan)
    if since < WAIT then return ns.Say(("you can scan again in %d seconds."):format(WAIT - since)) end
    ns.lastScan = ns.now()
    local j = { phase = "list" }
    job = j
    status("Scanning...")
    local F, filters = Enum.AuctionHouseFilter or {}, {}
    for _, k in ipairs({ "PoorQuality", "CommonQuality", "UncommonQuality", "RareQuality", "EpicQuality", "LegendaryQuality" }) do filters[#filters + 1] = F[k] end
    ask(j, function()
        C_AuctionHouse.SendBrowseQuery({ searchString = "", sorts = { { sortOrder = Enum.AuctionHouseSortOrder.Price, reverseSort = false }, { sortOrder = Enum.AuctionHouseSortOrder.Name, reverseSort = false } },
            minLevel = 0, maxLevel = 0, filters = filters, itemClassFilters = {} })
    end)
end
function ns.ScanClosed()
    if job then stop("you closed the auction house, so the scan stopped. Nothing was changed.") end
    ns.ScanButtons()
end
