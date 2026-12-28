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
    -- 213: the game hasn't loaded it yet: ask, and the window redraws when it arrives
    if C_Item.RequestLoadItemDataByID and not (ns.asked or {})[id] then ns.asked = ns.asked or {}; ns.asked[id] = true; pcall(C_Item.RequestLoadItemDataByID, id) end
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
-- What goods you hold would fetch if sold instead: today's price (or usual) after the cut.
local function worth(id)
    local d = ns.Item(id)
    local p = d and (num(d.min) > 0 and d.min or num(d.usual)) or 0
    return p * (1 - (MarketTrader_Data.cut or 5) / 100)
end
-- Held goods a plan would use up, at what they'd fetch if sold, all the way down.
local function heldWorth(parts)
    local v = 0
    for _, p in ipairs(parts) do v = v + p.take * worth(p.id) + heldWorth(p.parts or {}) end
    return v
end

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
                -- An in-between step: making it uses goods you could sell, and your time if you value it. Buying it ready-made
                -- leaves those goods to sell and saves the crafting.
                local secs = times * ns.CastTime(id)
                local extra = heldWorth(parts) + secs * ns.TimeValue()
                if ok and (total + extra < best or num(r.short) > 0) then
                    if from ~= "craft" then r.saves = best < NONE and num(r.short) == 0 and best - total or nil else r.saves = r.saves and r.saves + best - total end
                    best, from, craft, r.short = total, "craft", { try, parts }, nil
                    r.route = nil
                elseif ok and best < NONE and total < best then
                    r.route = { more = best - total, held = heldWorth(parts), secs = secs }    -- buying it is better once those count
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
                r = { id = p.id, name = ns.GoodName(p.id), how = p.how, need = p.need, take = p.take, buy = p.buy, cost = p.cost, top = p.top, short = p.short, rough = p.rough, real = p.real, saves = p.saves, whose = whose, route = p.route }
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

-- Sell or craft? For goods you're about to list: the best recipe a character of yours knows that uses them, if crafting
-- them first brings in more, by at least your Gold an hour of crafting for the time it takes (and, with your time valued,
-- after that too). Cooldown crafts are left out. Returns nil, or { product, crafts, makes, who, gain, secs, hour, text }.
local insteadCache = {}
function ns.CraftInstead(id, qty)
    local key = ("%d:%d:%s:%s:%d"):format(id, qty, tostring(ns.DB.ui.learnable), tostring(ns.TimeValue()), math.floor(ns.now() / 30))
    local hit = insteadCache[key]
    if hit ~= nil then return hit or nil end
    local got = ns.CraftInsteadNow(id, qty)
    if next(insteadCache) and not insteadCache[key] then for k in pairs(insteadCache) do if not k:find(":" .. math.floor(ns.now() / 30) .. "$") then insteadCache[k] = nil end end end
    insteadCache[key] = got or false
    return got
end
function ns.CraftInsteadNow(id, qty)
    local cutP = 1 - (MarketTrader_Data.cut or 5) / 100
    local rawEach = worth(id)
    local best
    for _, way in ipairs(MarketTrader_Data.recipes or {}) do
        local uses
        for k = 1, #way[6], 2 do if way[6][k] == id then uses = way[6][k + 1] end end
        if uses and way[5] == 0 then
            local state, who = ns.RecipeState(way[3], way[1], way[4])
            local d = ns.Item(way[1])
            if (state == "known" or state == "unread" or state == "learn" and ns.DB.ui.learnable) and d then
                local sell = num(d.min) > 0 and math.min(d.min, d.usual > 0 and d.usual or d.min) or num(d.usual)
                local per = ns.PerCraft(way)
                local crafts = math.floor(qty / uses)
                if d.rate and d.rate > 0 then crafts = math.min(crafts, math.max(1, math.floor(d.rate / per))) end   -- only what sells in a day or so
                if crafts > 0 and sell > 0 then
                    local other = 0
                    for k = 1, #way[6], 2 do
                        if way[6][k] ~= id then
                            local each = ns.VendorPrice(way[6][k])
                            local n = way[6][k + 1] * crafts
                            local c = each and each * n or ns.CostOf(way[6][k], n)
                            if not c or c <= 0 then other = nil; break end
                            other = other + c
                        end
                    end
                    if other then
                        local made = crafts * per
                        local gain = made * sell * cutP - other - crafts * uses * rawEach
                        local secs = crafts * ns.CastTime(way[1])
                        local net = gain - secs * ns.TimeValue()
                        local hour = gain / math.max(1, secs) * 3600
                        if gain > 0 and net > 0 and hour >= ns.T("craftHour") and (not best or net > best.net) then
                            best = { product = way[1], way = way, crafts = crafts, makes = made, uses = crafts * uses, who = who, state = state, prof = way[3], learn = state == "learn" or nil, gain = gain, net = net, secs = secs, hour = hour, other = other }
                        end
                    end
                end
            end
        end
    end
    if not best then return end
    local mins = best.secs / 60
    best.text = ("Craft: +%s · %d %s into %d %s · %s · %s/h.%s"):format(ns.Money(math.floor(best.gain)), best.uses, ns.GoodName(id), math.floor(best.makes + 1e-9), ns.GoodName(best.product),
        mins < 1 and "<1 min" or math.floor(mins + .5) .. " min", ns.Money(math.floor(best.hour)), ns.CrafterText(best))
    return best
end

-- 96. Who makes it, always by name: "Zug (you) knows it.", or that the addon hasn't seen their recipes yet.
function ns.CrafterText(b)
    if not b.who then return "" end
    local name = b.who .. (b.who == ns.char and " (you)" or "")
    if b.state == "learn" then return (" %s can learn it (the trainer's fee isn't counted)."):format(name) end
    if b.state == "unread" then
        local prof = tostring(b.prof or "the profession")
        return (" |cffffb060%s has %s, but the addon hasn't seen %s recipes yet: open %s's %s window to check.|r"):format(name, prof, b.who == ns.char and "your" or b.who .. "'s", b.who, prof)
    end
    return (" %s knows it."):format(name)
end

-- Which in-between steps a plan buys ready-made instead of making, and why. nil if none.
function ns.RouteText(product, amount)
    local plan = ns.ShopPlan(product, amount)
    if not plan then return end
    local out = {}
    for _, r in ipairs(plan.rows) do
        if r.route then
            local mins = r.route.secs / 60
            out[#out + 1] = ("Buy the %s ready-made: making it would cost %s less, but use goods worth %s you could sell%s."):format(r.name, ns.Money(math.floor(r.route.more)), ns.Money(math.floor(r.route.held)),
                ns.TimeValue() > 0 and (" and %s of crafting (your time at %s an hour)"):format(mins < 1 and "under a minute" or math.floor(mins + .5) .. " min", ns.Money(ns.T("timeValue"))) or "")
        end
    end
    if #out == 0 then return end
    return table.concat(out, " ")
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
            local words = name:lower()
            -- 114: the recipe's own name too ("Transmute: Arcanite" makes Arcanite Bar), from the recipe items and the game's spell
            local S = ns.SOURCES
            for _, item in ipairs(ns.RecipeItems and ns.RecipeItems(id) or {}) do local n = S and S.n and S.n[item]; if n then words = words .. "|" .. n:lower() end end
            local spell = ns.DB.spell and ns.DB.spell[id]
            if spell and GetSpellInfo then local n = GetSpellInfo(spell); if n then words = words .. "|" .. tostring(n):lower() end end
            if words:find(search, 1, true) then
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

---------------------------------------------------------------------------------------------------
-- 97/98. The price check: names as you type, the next price levels, and buying for yourself or to resell.
local names, namesFor
local function allNames()
    if names and namesFor == MarketTrader_Data.names then return names end
    names, namesFor = {}, MarketTrader_Data.names
    local seen = {}
    local function add(id, n)
        id = tonumber(id)
        if id and n and n ~= "" and not seen[id] then seen[id] = true; names[#names + 1] = { id = id, name = n, low = n:lower() } end
    end
    for id, n in pairs(MarketTrader_Data.names or {}) do add(id, n) end
    for id, d in pairs(MarketTrader_Data.items or {}) do add(id, type(d) == "table" and d[1]) end
    for id, n in pairs(ns.DB.names or {}) do add(id, tostring(n)) end
    return names
end
function ns.ForgetNames() names = nil end
-- Up to `most` items whose name matches: starting with the words first, then a word starting with them, then anywhere.
function ns.ItemSuggest(words, most)
    words = tostring(words or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
    if #words < 2 then return {} end
    local out = {}
    for _, x in ipairs(allNames()) do
        local at = x.low:find(words, 1, true)
        if at then
            local rank = at == 1 and 0 or x.low:sub(at - 1, at - 1) == " " and 1 or 2
            out[#out + 1] = { id = x.id, name = x.name, rank = rank, priced = ns.Item(x.id) and 0 or 1 }
        end
    end
    table.sort(out, function(a, b)
        if a.rank ~= b.rank then return a.rank < b.rank end
        if a.priced ~= b.priced then return a.priced < b.priced end
        if #a.name ~= #b.name then return #a.name < #b.name end
        return a.name < b.name
    end)
    for k = #out, (most or 6) + 1, -1 do out[k] = nil end
    return out
end
-- 212: what's known about a BoE piece worth 5g or more (price history and gearing only), or nil.
-- { low, n, usual, lo, hi, cheap (weekday, Monday 0, or -1), held, weeks, sold7, days, line = { daily prices } }
function ns.Boe(id)
    local b = MarketTrader_Data.boe and MarketTrader_Data.boe[id]
    if not b then return nil end
    local line = {}
    for v in tostring(b[11] or ""):gmatch("%d+") do line[#line + 1] = tonumber(v) end
    return { low = num(b[1]) > 0 and b[1] or nil, n = b[2], usual = b[3], lo = b[4], hi = b[5], cheap = b[6], held = b[7], weeks = b[8], sold7 = b[9], days = b[10], line = line }
end
-- 212: the gearing advice for one BoE piece, in a sentence or two.
function ns.BoeAdvice(id, now)
    local b = ns.Boe(id)
    if not b then return nil end
    now = now or b.low
    local t = { ("Usually %s; this month %s to %s."):format(ns.Money(b.usual), ns.Money(b.lo), ns.Money(b.hi)) }
    if now and b.usual > 0 then
        local off = now / b.usual - 1
        if off <= -.10 then t[#t + 1] = ("|cff8fd0aeCheapest now %s, %d%% under usual: a good time to buy.|r"):format(ns.Money(now), math.floor(-off * 100 + .5))
        elseif off >= .15 then t[#t + 1] = ("|cffffb060Cheapest now %s, %d%% over usual: wait if you can.|r"):format(ns.Money(now), math.floor(off * 100 + .5))
        else t[#t + 1] = ("Cheapest now %s, about its usual."):format(ns.Money(now)) end
    end
    if num(b.cheap) >= 0 then t[#t + 1] = ("Usually cheapest on %s (held %d of %d weeks)."):format(ns.WEEKDAYS[b.cheap + 1], b.held, b.weeks)
    elseif num(b.days) < 21 then t[#t + 1] = ("Not enough history for its cheapest day yet (%d days seen)."):format(b.days) end
    if num(b.sold7) > 0 then t[#t + 1] = ("About %d sold in the last week; %d listed."):format(b.sold7, num(b.n))
    else t[#t + 1] = ("%d listed; none seen selling this week."):format(num(b.n)) end
    return table.concat(t, " ")
end

-- The levels to show: { levels = { { price, units } }, at = when, from = "live" | "scan" | "hourly", stack = can it be bought here }
function ns.PaneLevels(id)
    local levels, rough = ns.Book(id)
    local _, at, from = ns.Newest(id)
    local stack = select(8, C_Item.GetItemInfo(id))
    return { levels = levels or {}, rough = rough, at = at, from = ns.IsLive(id) and "live" or from, stack = stack == nil and true or num(stack) > 1 }
end
-- The trade the Trades page suggests for it, if any: { kind, sell, days } for an investment buy.
function ns.TradeFor(id)
    local best
    for _, c in ipairs(MarketTrader_Data.timed or {}) do if c[2] == id and (not best or c[1] < best[1]) then best = c end end
    if best then return { kind = "timed" .. best[1], sell = num(best[5]), days = best[1], from = ("Trades: hold %s"):format(best[1] == 1 and "a day" or best[1] == 7 and "a week" or best[1] .. " days") } end
    for _, c in ipairs(ns.Chances and ns.Chances() or {}) do
        if c[2] == id and c[1] ~= "craft" and c[1] ~= "disenchant" and c[1] ~= "route" and num(c[4]) > 0 then
            local days = ns.HOLD_DAYS and ns.HOLD_DAYS[c[1]] or 3
            return { kind = c[1], sell = num(c[4]), days = days, from = ("Trades: %s, sell by %d %s"):format(tostring(c[1]), days, days == 1 and "day" or "days") }
        end
    end
end
-- Buy from the price check. invest = { kind, sell, days } to record it as an investment; nil for your own use, which never
-- goes on Investments.
function ns.PaneBuy(id, n, limit, cost, invest, say)
    if invest then
        local kind = invest.kind
        if not (ns.INVEST_KIND and ns.INVEST_KIND[kind]) then kind = "timed" .. (invest.days <= 1 and 1 or invest.days <= 3 and 3 or 7) end
        ns.Intend(id, kind, invest.sell, invest.days)
    else ns.DB.intent[id] = { kind = "own", sell = 0, by = 0, at = ns.now() } end
    ns.BuyGoods({ id = id, n = n, cost = cost, limit = limit, whose = "your" }, say)
end

-- 111. Profit at today's prices: ingredients at today's cheapest (or vendor), the craft sold at today's cheapest after the cut
-- (or to a vendor if that pays more). Returns each, per craft, per hour, and whether the cast time is real; nil without prices.
function ns.NowProfit(id)
    local m, d = ns.MatsCost(id), ns.Item(id)
    if not m or (m.cost or 0) <= 0 then return nil end
    local cut = 1 - (MarketTrader_Data.cut or 5) / 100
    local sell = d and (d.min > 0 and d.min or d.usual) or 0
    local back = math.max(sell * cut, ns.VendorPays and ns.VendorPays(id) or 0)
    if back <= 0 then return nil end
    local each = back - m.each
    local per = math.max(1, num(m.makes))
    local secs, real = ns.CastTime(id)
    return each, each * per, each * per * 3600 / math.max(.5, num(secs)), real
end

---------------------------------------------------------------------------------------------------
-- 101. Every recipe your characters know, priced now: ingredients bought at today's prices, sold at today's cheapest.
function ns.KnownRecipes()
    local out, done = {}, {}
    local cut = 1 - (MarketTrader_Data.cut or 5) / 100
    for _, r in ipairs(MarketTrader_Data.recipes or {}) do
        local id = r[1]
        if not done[id] then
            done[id] = true
            local state, who = ns.RecipeState(r[3], id, r[4])
            if state == "known" or state == "unread" then
                local m, d = ns.MatsCost(id), ns.Item(id)
                local sell = d and (d.min > 0 and d.min or d.usual) or 0
                local vendor = ns.VendorPays and ns.VendorPays(id) or 0
                local cost = m and m.each or 0
                local back = math.max(sell * cut, vendor)
                local secs = ns.CastTime and ns.CastTime(id) or 3
                local per = m and m.makes or 1
                local profit = m and back - cost or nil
                out[#out + 1] = { id = id, name = ns.GoodName(id), prof = r[3], skill = r[4], who = who, state = state, cost = cost, sell = sell, back = back, profit = profit,
                    hour = profit and profit * per * 3600 / math.max(1, num(secs)) or 0, rate = d and d.rate, missing = m and #m.missing > 0 and m.missing or nil, vendor = vendor > sell * cut, per = per }
            end
        end
    end
    table.sort(out, function(a, b)
        local pa, pb = a.profit or -1e12, b.profit or -1e12
        if (pa > 0) ~= (pb > 0) then return pa > 0 end
        if pa ~= pb then return pa > pb end
        return a.name < b.name
    end)
    return out
end


-- 152. The shopping list: several crafts, each with an amount; their ingredients merged into one list to buy.
function ns.ShopList()
    if type(ns.DB.shopList) ~= "table" then ns.DB.shopList = {} end
    if type(ns.DB.shopSkip) ~= "table" then ns.DB.shopSkip = {} end
    return ns.DB.shopList
end
function ns.ShopAdd(id, n, full)
    local list = ns.ShopList()
    n = math.max(1, math.floor(num(n) > 0 and n or 1))
    for _, e in ipairs(list) do if e.id == id then e.n, e.full = n, full and true or nil; return ("%s on the list: %d now."):format(ns.GoodName(id), n) end end
    list[#list + 1] = { id = id, n = n, full = full and true or nil }
    return ("Added %d %s to the shopping list."):format(n, ns.GoodName(id))
end
function ns.ShopRemove(id)
    local list = ns.ShopList()
    for k, e in ipairs(list) do if e.id == id then table.remove(list, k); return ("Took %s off the shopping list."):format(ns.GoodName(id)) end end
end
function ns.ShopAmount(id, n) for _, e in ipairs(ns.ShopList()) do if e.id == id and num(n) >= 1 then e.n = math.floor(n) end end end
function ns.ShopSkip(id, on) ns.ShopList(); ns.DB.shopSkip[id] = on and true or nil end
function ns.ShopClear() ns.DB.shopList, ns.DB.shopSkip = {}, {}; return "Cleared the shopping list." end

-- Rows: one heading per craft, then the merged ingredients.
function ns.ShopListRows()
    local list, heads, parts, order = ns.ShopList(), {}, {}, {}
    for _, e in ipairs(list) do
        local plan = ns.ShopPlan(e.id, e.n, e.full)
        local h = { head = true, id = e.id, name = ns.GoodName(e.id), n = e.n, plan = plan, cost = 0, left = 0 }
        if plan then
            local d = ns.Item(e.id)
            local sell = d and (d.min > 0 and d.min or d.usual) or 0
            for _, r in ipairs(plan.rows) do
                if r.how ~= "craft" and not ns.DB.shopSkip[r.id] then
                    h.cost = h.cost + num(r.cost)
                    if num(r.buy) > 0 then h.left = h.left + 1 end
                    local p = parts[r.id]
                    if not p then p = { part = true, id = r.id, name = r.name, how = r.how, need = 0, buy = 0, cost = 0, top = 0, short = 0, rough = false, crafts = {} }; parts[r.id] = p; order[#order + 1] = p end
                    p.need, p.buy, p.cost = p.need + num(r.need), p.buy + num(r.buy), p.cost + num(r.cost)
                    p.top, p.short, p.rough = math.max(p.top, num(r.top)), p.short + num(r.short), p.rough or r.rough
                    p.crafts[#p.crafts + 1] = h.name
                end
            end
            h.profit = sell > 0 and sell * plan.makes * (1 - (MarketTrader_Data.cut or 5) / 100) - h.cost or nil
            h.done = h.left == 0
        end
        heads[#heads + 1] = h
    end
    local out = {}
    for _, h in ipairs(heads) do out[#out + 1] = h end
    if #order > 0 then
        out[#out + 1] = { heading = true, name = ("Ingredients for %d %s"):format(#heads, #heads == 1 and "craft" or "crafts") }
        table.sort(order, function(a, b) if (a.buy > 0) ~= (b.buy > 0) then return a.buy > 0 end return a.cost > b.cost end)
        for _, p in ipairs(order) do
            if p.buy > 0 and (p.how == "auction" or p.how == "vendor") then
                local st = ns.BuyStep(p.id, p.buy); st.who = ns.char; p.step = st
            end
            out[#out + 1] = p
        end
    end
    local skipped = 0; for _ in pairs(ns.DB.shopSkip) do skipped = skipped + 1 end
    return out, skipped
end
