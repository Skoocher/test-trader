-- The shopping list: pick a craft and an amount, and it works out where to get every ingredient for the least gold.
local _, ns = ...
local num = ns.num
local NONE = math.huge
ns.GET = { auction = "Auction house", vendor = "Buy from a vendor", craft = "Make it yourself", have = "You have enough", none = "None for sale" }
local ORDER = { auction = 1, none = 2, vendor = 3, craft = 4, have = 5 }

local makes
local function recipes(product)
    if not makes then
        makes = {}
        for _, r in ipairs(MarketTrader_Data.recipes or {}) do makes[r[1]] = makes[r[1]] or {}; table.insert(makes[r[1]], r) end
    end
    return makes[product] or {}
end
ns.Recipes = recipes
-- The price file may only know an item by number ("Item 234003"); then the game's own name is used once it has it.
function ns.GoodName(id)
    local n = MarketTrader_Data.names and MarketTrader_Data.names[id]
    if n and not n:find("^Item %d+$") then return n end
    local d = ns.Item(id)
    if d and not d.name:find("^Item %d+$") then return d.name end
    local seen = ns.DB.names[id] or ns.Plain(C_Item.GetItemInfo(id))
    if seen and seen ~= "" then ns.DB.names[id] = ns.clean(seen); return ns.DB.names[id] end
    return n or ns.NameOf(id)
end

-- What it takes to have one go of any recipe made, whoever can make it: ingredients bought (none of yours used),
-- the auction house price of the result, and the ingredients with no price at all.
function ns.MatsCost(product)
    local plan = ns.ShopPlan(product, 1, true)
    if not plan then return end
    local missing = {}
    for _, r in ipairs(plan.rows) do if r.how == "none" then missing[#missing + 1] = r.need .. " " .. r.name end end
    local d = ns.Item(product)
    return { cost = plan.total, makes = plan.makes, each = plan.makes > 0 and plan.total / plan.makes or 0, missing = missing, sell = d and d.min or 0, listed = d ~= nil and d.min > 0 }
end

-- The price a vendor really charged you, or the one that comes with the addon.
-- A price seen at a vendor already has your Bartering discount in it; the list price gets it here.
function ns.VendorPrice(id)
    local seen = ns.DB.vendor[id]
    if seen then return seen, true end
    local listed = MarketTrader_Data.vendor and MarketTrader_Data.vendor[id]
    if not listed then return nil, false end
    local off = ns.BarterCut and ns.BarterCut() or 0
    return off > 0 and math.ceil(listed * (1 - off)) or listed, false
end

-- What n more units cost on the auction house, after the ones this list already takes. Works up from the cheapest.
local function auction(id, n, used)
    local levels, rough = ns.Book(id)
    local skip, cost, top, left = used, 0, 0, n
    for _, l in ipairs(levels) do
        local here = l[2]
        if skip > 0 then local s = math.min(skip, here); skip = skip - s; here = here - s end
        local take = math.min(here, left)
        if take > 0 then cost, top, left = cost + take * l[1], l[1], left - take end
        if left == 0 then return cost, top, 0, rough end
    end
    if top == 0 then return NONE, 0, n, true end
    -- The hourly list only holds the cheapest few prices. If more are listed than that, guess the rest at the dearest of them.
    local d = ns.Item(id)
    local known = 0
    for _, l in ipairs(levels) do known = known + l[2] end
    if rough or d and not ns.IsLive(id) and d.listed >= known + left then return cost + left * top, top, 0, true end
    return cost, top, left, rough
end

local function copy(t) local o = {}; for k, v in pairs(t) do o[k] = v end return o end

-- Bought, but still in the post.
function ns.OnTheWay(id)
    local n = 0
    for _, b in ipairs(ns.DB.transit) do if b.id == id and b.at > ns.now() - 3 * 86400 then n = n + b.qty end end
    return n
end

-- pool: { have = { [id] = units left }, used = { [id] = units already on the list } }
local function plan(id, need, pool, full, depth, path)
    if not pool.have[id] then
        local n = 0
        if not full then
            for _, h in ipairs(ns.Holders(id, true)) do n = n + h[2] end
            n = n + ns.OnTheWay(id)
        end
        pool.have[id] = n
    end
    local take = math.min(need, pool.have[id])
    pool.have[id] = pool.have[id] - take
    local r = { id = id, need = need, take = take, buy = need - take, how = "have", cost = 0, parts = {} }
    if r.buy == 0 then return r end
    local each, real = ns.VendorPrice(id)
    local best, from = NONE, nil
    if each then best, from = each * r.buy, "vendor"; r.real = real end
    local cost, top, short, rough = auction(id, r.buy, pool.used[id] or 0)
    if cost < NONE and (short == 0 and cost < best or not from) then best, from = cost, "auction"; r.top, r.short, r.rough = top, short, rough end
    local craft
    if depth < 3 and not path[id] then
        for _, way in ipairs(recipes(id)) do
            local state = ns.RecipeState(way[3], id, way[4])
            if way[5] == 0 and (state == "known" or state == "unread") then
                local try, total, parts, ok = { have = copy(pool.have), used = copy(pool.used) }, 0, {}, true
                local times = math.ceil(r.buy / ns.PerCraft(way))
                path[id] = true
                for k = 1, #way[6], 2 do
                    local p = plan(way[6][k], way[6][k + 1] * times, try, full, depth + 1, path)
                    if p.how == "none" or num(p.short) > 0 then ok = false end
                    total = total + p.cost; parts[#parts + 1] = p
                end
                path[id] = nil
                if ok and (total < best or num(r.short) > 0) then
                    if from ~= "craft" then r.saves = best < NONE and num(r.short) == 0 and best - total or nil else r.saves = r.saves and r.saves + best - total end
                    best, from, craft, r.short = total, "craft", { try, parts }, nil
                end
            end
        end
    end
    r.how, r.cost = from or "none", from and best or 0
    if from == "craft" then
        pool.have, pool.used, r.parts = craft[1].have, craft[1].used, craft[2]
    elseif from == "auction" then pool.used[id] = (pool.used[id] or 0) + r.buy end
    return r
end

-- The whole list for one product: { rows, total, vendor, auction, saved, short, makes, worth }. full = buy everything, whatever you hold.
function ns.ShopPlan(product, amount, full)
    local best
    for _, way in ipairs(recipes(product)) do
        local per = ns.PerCraft(way)                                  -- cooking plans in the cautious Master Chef share
        local times = math.max(1, math.ceil(amount / per - 1e-9))
        local pool, out = { have = {}, used = {} }, { total = 0, vendor = 0, auction = 0, short = 0, makes = math.floor(times * per + 1e-9), prof = way[3], skill = way[4], way = way, per = per, chef = per > way[2] and per / way[2] - 1 or nil }
        local seen, rows = {}, {}
        local function put(p, whose)
            local key = p.id .. p.how
            local r = seen[key]
            if r then
                r.need, r.take, r.buy, r.cost = r.need + p.need, r.take + p.take, r.buy + p.buy, r.cost + p.cost
                r.top = math.max(num(r.top), num(p.top)); r.short = num(r.short) + num(p.short)
                if whose and not (r.whose or ""):find(whose, 1, true) then r.whose = r.whose and r.whose .. " and " .. whose or whose end
            else
                r = { id = p.id, name = ns.GoodName(p.id), how = p.how, need = p.need, take = p.take, buy = p.buy, cost = p.cost, top = p.top, short = p.short, rough = p.rough, real = p.real, saves = p.saves, whose = whose }
                seen[key] = r; rows[#rows + 1] = r
            end
            if p.how == "vendor" or p.how == "auction" then out[p.how] = out[p.how] + p.cost; out.total = out.total + p.cost end
            if p.how == "none" or num(p.short) > 0 then out.short = out.short + 1 end
            if p.rough then out.rough = true end
            for _, x in ipairs(p.parts) do put(x, r.name) end
        end
        for k = 1, #way[6], 2 do put(plan(way[6][k], way[6][k + 1] * times, pool, full, 1, { [product] = true })) end
        for i, r in ipairs(rows) do r.at = i end
        table.sort(rows, function(a, b) if a.how ~= b.how then return ORDER[a.how] < ORDER[b.how] end return a.at < b.at end)
        out.rows = rows
        if not best or out.short < best.short or out.short == best.short and out.total < best.total then best = out end
    end
    return best
end

-- Crafts whose name contains the search: what you can make comes first, then what you could learn.
local RANK = { known = 1, unread = 2, learn = 3, skill = 4, none = 5 }
function ns.ShopFind(search)
    local out, done = {}, {}
    search = tostring(search or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
    local paying = {}
    for k, c in ipairs(ns.Chances()) do if c[1] == "craft" or c[1] == "disenchant" then paying[c[2]] = paying[c[2]] or k end end
    for _, r in ipairs(MarketTrader_Data.recipes or {}) do
        local id = r[1]
        if not done[id] then
            done[id] = true
            local name = ns.GoodName(id)
            if name:lower():find(search, 1, true) then
                local state, who, has = ns.RecipeState(r[3], id, r[4])
                out[#out + 1] = { id = id, name = name, prof = r[3], skill = r[4], state = state, who = who, has = has, pays = paying[id] }
            end
        end
    end
    local fav = ns.DB.fav or {}
    table.sort(out, function(a, b)
        if (fav[a.id] or false) ~= (fav[b.id] or false) then return fav[a.id] or false end
        if RANK[a.state] ~= RANK[b.state] then return RANK[a.state] < RANK[b.state] end
        if (a.pays or NONE) ~= (b.pays or NONE) then return (a.pays or NONE) < (b.pays or NONE) end
        if a.name ~= b.name then return a.name < b.name end
        return a.id < b.id
    end)
    return out
end

---------------------------------------------------------------------------------------------------

-- Shows an item in the game's own auction window, ready for you to buy. It only searches.
function ns.ShopSearch(name)
    if not ns.atAuctionHouse then return "Open the auction house first." end
    if ns.Scanning() then return "Wait for the scan to finish." end
    local ok = pcall(function()
        AuctionHouseFrame:SetDisplayMode(AuctionHouseFrameDisplayMode.Buy)
        AuctionHouseFrame.SearchBar:SetSearchText(name)
        AuctionHouseFrame.SearchBar:StartSearch()
    end)
    return ok and "Searching for " .. name .. " in the auction house window." or "Search for " .. name .. " in the auction house window."
end

-- Asks for live prices of every item on the list, one after another.
local run
function ns.ShopCheck(rows, say)
    if not ns.atAuctionHouse then return say("Open the auction house to check live prices.") end
    if ns.Scanning() then return say("Wait for the scan to finish.") end
    local list, seen = {}, {}
    for _, r in ipairs(rows) do if r.how ~= "have" and not seen[r.id] and not (r.how == "vendor") then seen[r.id] = true; list[#list + 1] = r.id end end
    local this, k, got = {}, 0, 0
    run = this
    local function step(tries)
        if run ~= this or not ns.atAuctionHouse then return end
        if not C_AuctionHouse.IsThrottledMessageSystemReady() and tries < 100 then return C_Timer.After(.1, function() step(tries + 1) end) end
        k = k + 1
        if not list[k] then
            run = nil; ns.Refresh()
            return say(got == #list and "Prices are live." or got .. " of " .. #list .. " prices are live. The rest didn't answer.")
        end
        say(("Checking live prices: %d of %d"):format(k, #list))
        local answered
        local function on() if answered or run ~= this then return end answered = true; step(0) end
        ns.Levels(list[k], function() if not answered then got = got + 1 end; on() end)
        C_Timer.After(5, on)
    end
    step(0)
end
