-- The watch list: recipes whose ingredients you want to buy when they're cheap. It says how cheap, whether they're likely to get
-- cheaper still, and when they're usually cheapest. "Get ready" adds the craft to My list, which buys and posts the ingredients.
local _, ns = ...
local num = ns.num
local LOW = 5                                                      -- tell you when the ingredients cost more than this % under usual
local DAY = { "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday" }
local SHORT = { "Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun" }
ns.WATCH_LOW = LOW

local function list() if type(ns.DB.watch) ~= "table" then ns.DB.watch = {} end return ns.DB.watch end
function ns.Watched(id) return list()[id] end
function ns.WatchCount() local n = 0; for _ in pairs(list()) do n = n + 1 end return n end

-- Starts or stops watching a craft. New ones are for profit; press the button on the line to make it for yourself.
function ns.Watch(id, on)
    local W = list()
    if not on then W[id] = nil; return ("Stopped watching %s."):format(ns.GoodName(id)) end
    local way = ns.Recipes(id)[1]
    if not way then return "There is no recipe for this." end
    local _, who = ns.RecipeState(way[3], id, way[4])
    W[id] = W[id] or { at = ns.now(), purpose = "profit", keep = 5 }
    W[id].who = who
    return ("Watching %s. You'll be told when its ingredients cost more than %d%% under usual."):format(ns.GoodName(id), LOW)
end
-- From a name typed in the Watch list or in chat: "Major Healing Potion".
function ns.WatchByName(words)
    words = tostring(words or ""):gsub("^%s+", ""):gsub("%s+$", "")
    if words == "" then return "Type the name of something that is crafted." end
    local id = ns.IdFromName(words)
    if id == 0 then
        for _, x in ipairs(ns.ShopFind(words)) do id = x.id; break end         -- the closest recipe by name
    end
    if not id or id == 0 or not ns.Recipes(id)[1] then return ("No recipe makes \"%s\". Type the full name of a crafted item."):format(words) end
    return ns.Watch(id, true)
end
function ns.WatchPurpose(id)
    local w = list()[id]
    if w then w.purpose = w.purpose == "me" and "profit" or "me"; w.n = nil end
end
-- For yourself: how many to keep. For profit: how many to make this time (nil goes back to the suggestion).
function ns.WatchAmount(id, n)
    local w = list()[id]
    if not w then return end
    if w.purpose == "me" then w.keep = math.max(0, math.floor(num(n))) else w.n = n and math.max(0, math.floor(n)) or nil end
end

-- Your local hour, and weekday with Monday = 0.
local function clock(t)
    t = (t or ns.now()) + (MarketTrader_Data.utc or 0)
    return math.floor(t / 3600) % 24, (math.floor(t / 86400) + 3) % 7
end

-- Today's and the usual price of one, and whether it comes from a vendor.
local function price(id)
    local v = ns.VendorPrice(id)
    if v then return v, v, true end
    local d = ns.Item(id)
    if not d or d.min <= 0 then return end
    return d.min, d.usual > 0 and d.usual or d.min, false
end

-- When one thing is usually cheapest. { hour = {24}, week = {7}, hbest, wbest, hheld, wheld (0 to 1), days, weeks, market } or nil.
local function pattern(id)
    local c = MarketTrader_Data.cheap and MarketTrader_Data.cheap[id]
    local out = {}
    if c then
        if c[4] then out.week, out.wbest, out.weeks, out.wheld = c[4], c[1] + 1, c[2], c[2] > 0 and c[3] / c[2] or 0 end
        if c[8] then out.hour, out.hbest, out.days, out.hheld = c[8], c[5], c[6], c[6] > 0 and c[7] / c[6] or 0 end
    end
    if not out.hour and MarketTrader_Data.market then out.hour, out.market = MarketTrader_Data.market, true end
    return (out.hour or out.week) and out or nil
end

-- The best time from a weekday curve and an hour curve: { day, hour, gain (0 to 1 off today's price), wait (seconds), held }.
local function best(week, hour, heldW, heldH)
    local h, wd = clock()
    local bh, bw = h, wd + 1
    if hour then for k = 0, 23 do if hour[k + 1] < hour[bh + 1] then bh = k end end end
    if week then for k = 1, 7 do if week[k] < week[bw] then bw = k end end end
    local dayGain = week and 1 - week[bw] / week[wd + 1] or 0
    if dayGain < .01 then bw, dayGain = wd + 1, 0 end              -- today is as good as any day
    local hourGain = hour and math.max(0, 1 - hour[bh + 1] / hour[h + 1]) or 0
    local ahead = bw - 1 == wd and (bh - h) % 24 or ((bw - 1 - wd) % 7) * 24 + bh - h
    if ahead < 0 then ahead = ahead + 168 end
    return { day = bw, hour = bh, gain = 1 - (1 - dayGain) * (1 - hourGain), wait = ahead * 3600, held = heldW or heldH, hours = hour ~= nil }
end

-- "Tuesday around 06:00", and a short form for the table.
local function when(b)
    if b.wait < 3600 then return "now", "Now" end
    local at = ("%02d:00"):format(b.hour)
    local _, then_ = clock(ns.now() + b.wait)
    local days = math.floor(((ns.now() + (MarketTrader_Data.utc or 0)) % 86400 + b.wait) / 86400)
    local name = days == 0 and "today" or days == 1 and "tomorrow" or DAY[then_ + 1]
    local short = days == 0 and at or days == 1 and "Tmrw " .. at or SHORT[then_ + 1] .. " " .. at
    if not b.hours then return name, days == 0 and "Today" or days == 1 and "Tmrw" or SHORT[then_ + 1] end
    return name .. " around " .. at, short
end
local function held(b) return b.held and (" That held %d%% of the time."):format(math.floor(b.held * 100 + .5)) or "" end
local function soon(s) return s < 86400 and ("in %d hours"):format(math.max(1, math.floor(s / 3600 + .5))) or ("in %d days"):format(math.floor(s / 86400 + .5)) end

-- One material: when it is usually cheapest, as a sentence. nil if there isn't enough history.
function ns.CheapText(id)
    local p = pattern(id)
    if not p or not p.days and not p.weeks then return nil end
    local b = best(p.week, p.hour, p.wheld, p.hheld)
    local w = when(b)
    if b.gain < .01 then return ("Now is about as cheap as it usually gets.%s"):format(held(b)) end
    return ("Usually cheapest %s, about %d%% under now (%s).%s"):format(w, math.floor(b.gain * 100 + .5), soon(b.wait), held(b))
end

-- Is now a good time to buy one ingredient? Returns "Buy now" or "Wait", and why.
function ns.BuyTiming(id)
    local now, usual, vendor = price(id)
    if not now then return "Buy now", nil end
    if vendor then return "Buy now", "From a vendor, always the same price." end
    local under = usual > 0 and 1 - now / usual or 0
    local p, d = pattern(id), ns.Item(id)
    local b = p and (p.days or p.weeks) and best(p.week, p.hour, p.wheld, p.hheld)
    if under >= .05 then return "Buy now", ("%d%% under its usual %s."):format(math.floor(under * 100 + .5), ns.Money(usual)) end
    if b and b.gain >= .05 and b.wait >= 3600 then return "Wait", ("Usually about %d%% cheaper %s (%s).%s"):format(math.floor(b.gain * 100 + .5), (when(b)), soon(b.wait), held(b)) end
    if under <= -.10 then return "Wait", ("%d%% over its usual %s."):format(math.floor(-under * 100 + .5), ns.Money(usual)) end
    if d and d.trend <= -10 then return "Wait", ("Falling: down %d%% over 3 days."):format(math.floor(-d.trend + .5)) end
    return "Buy now", under > 0 and "A little under its usual price." or "Around its usual price."
end

-- Everything about one watched craft.
function ns.WatchInfo(id)
    local w, way = list()[id], ns.Recipes(id)[1]
    if not w or not way then return end
    local x = { id = id, name = ns.GoodName(id), who = w.who or "whoever makes it", purpose = w.purpose, makes = way[2], parts = {}, now = 0, usual = 0, missing = 0 }
    local auction, trend, weekC, hourC, known, heldW, heldH, sw, sh = 0, 0, {}, {}, 0, 0, 0, 0, 0
    for k = 1, #way[6], 2 do
        local pid, q = way[6][k], way[6][k + 1]
        local now, usual, vendor = price(pid)
        if not now then x.missing = x.missing + 1
        else
            x.now, x.usual = x.now + now * q, x.usual + usual * q
            x.parts[#x.parts + 1] = { id = pid, name = ns.GoodName(pid), q = q, now = now, usual = usual, vendor = vendor }
        end
    end
    if x.now <= 0 then return x end
    for _, p in ipairs(x.parts) do
        local share = p.now * p.q / x.now
        if not p.vendor then
            auction = auction + share
            local d = ns.Item(p.id)
            trend = trend + share * (d and d.trend or 0)
            local c = pattern(p.id)
            p.cheap = ns.CheapText(p.id)
            if c then
                known = known + share
                for h = 1, 24 do hourC[h] = (hourC[h] or 0) + share * (c.hour and c.hour[h] / 1000 or 1) end
                for d7 = 1, 7 do weekC[d7] = (weekC[d7] or 0) + share * (c.week and c.week[d7] / 1000 or 1) end
                if c.wheld then heldW, sw = heldW + share * c.wheld, sw + share end
                if c.hheld then heldH, sh = heldH + share * c.hheld, sh + share end
                x.anyWeek, x.anyHour = x.anyWeek or c.week ~= nil, x.anyHour or (c.hour ~= nil and not c.market)
            end
            local sup = MarketTrader_Data.supply and MarketTrader_Data.supply[p.id]
            if sup and ns.now() - sup < 14 * 86400 then x.supply = x.supply or { p.name, sup } end
        end
    end
    for h = 1, 24 do hourC[h] = (hourC[h] or 0) + (1 - known) end
    for d7 = 1, 7 do weekC[d7] = (weekC[d7] or 0) + (1 - known) end
    x.under = math.floor((1 - x.now / x.usual) * 1000 + .5) / 10
    x.saves = x.usual - x.now
    x.alert = x.under > LOW
    x.trend = auction > 0 and trend / auction or 0
    if known > .3 then x.best = best(x.anyWeek and weekC or nil, hourC, sw > 0 and heldW / sw or nil, sh > 0 and heldH / sh or nil) end
    -- How many: for yourself, enough to bring you up to the number you keep; for profit, what usually sells in time.
    if w.purpose == "me" then
        local have = 0
        for _, h in ipairs(ns.Holders(id)) do have = have + h[2] end
        for _, j in ipairs(ns.DB.queue) do if j.id == id and not j.sub then have = have + j.left * j.per end end
        x.keep, x.have = w.keep or 0, have
        x.n = math.max(0, (w.keep or 0) - have)
    else
        local units
        for _, c in ipairs(MarketTrader_Data.crafts or {}) do if c[1] == id then units = c[3] end end
        local d = ns.Item(id)
        x.suggest = units or math.max(way[2], math.floor((d and d.sold or 0) * .05 * 3))
        x.n = w.n or x.suggest
        local most = math.floor(ns.Spendable() / (x.now / way[2]))
        if x.n > most then x.n, x.capped = most, true end
    end
    x.crafts = math.ceil(x.n / way[2])
    x.total = x.saves * x.crafts
    -- Likely to get cheaper?
    local wait = {}
    if x.best and x.best.gain >= .03 and x.best.wait >= 3600 then wait[#wait + 1] = ("usually about %d%% cheaper %s (%s)"):format(math.floor(x.best.gain * 100 + .5), (when(x.best)), soon(x.best.wait)) end
    if x.trend <= -5 then wait[#wait + 1] = ("down %d%% over 3 days and may keep falling"):format(math.floor(-x.trend + .5)) end
    if x.supply then wait[#wait + 1] = ("Blizzard raised the supply of %s on %s"):format(x.supply[1], date("%d %b", x.supply[2])) end
    x.wait = wait
    x.advice = not x.alert and "Not yet" or #wait > 0 and "Could wait" or "Buy now"
    return x
end

function ns.WatchRows()
    local out = {}
    for id in pairs(list()) do local x = ns.WatchInfo(id); if x then out[#out + 1] = x end end
    table.sort(out, function(a, b)
        if (a.alert or false) ~= (b.alert or false) then return a.alert or false end
        if (a.under or 0) ~= (b.under or 0) then return (a.under or 0) > (b.under or 0) end
        return a.id < b.id
    end)
    return out
end

-- Sentences for the tooltip and chat.
function ns.WatchLine(x)
    if x.now <= 0 then return x.name .. ": no prices for its ingredients yet." end
    local s = x.under > 0 and ("Ingredients %s%% under usual: %s instead of %s a craft, saving %s."):format(x.under, ns.Money(x.now), ns.Money(x.usual), ns.Money(x.saves))
        or ("Ingredients %s%% over usual: %s a craft against %s."):format(-x.under, ns.Money(x.now), ns.Money(x.usual))
    if x.alert and x.crafts > 0 then s = s .. (" %s saved on %d."):format(ns.Money(x.total), x.n) end
    return s
end
function ns.WatchAdvice(x)
    if x.advice == "Buy now" then return "Buy now: it isn't expected to get much cheaper soon." end
    if x.advice == "Could wait" then return "Could wait: " .. table.concat(x.wait, "; ") .. "." end
    return ("Not yet: you'll be told when it's more than %d%% under usual."):format(LOW)
end
function ns.WatchBest(x)
    if not x.best then return "Not enough history yet to say when it's cheapest." end
    local w = when(x.best)
    if x.best.gain < .01 then return "Now is about as cheap as these usually get." .. held(x.best) end
    return ("Usually cheapest %s: about %s a craft, %d%% under now.%s"):format(w, ns.Money(x.now * (1 - x.best.gain)), math.floor(x.best.gain * 100 + .5), held(x.best))
end
function ns.WatchShort(x) if not x.best then return "–" end if x.best.gain < .01 then return "Now" end return select(2, when(x.best)) end

-- At login, and when you open the auction house (once for each price update).
function ns.TellWatch(atHouse)
    ns.DB.watchSaid = type(ns.DB.watchSaid) == "table" and ns.DB.watchSaid or {}
    for _, x in ipairs(ns.WatchRows()) do
        if x.alert and not (atHouse and ns.DB.watchSaid[x.id] == MarketTrader_Data.ts) then
            if atHouse then ns.DB.watchSaid[x.id] = MarketTrader_Data.ts end
            ns.Say(("Watch list: %s for %s. %s %s %s"):format(x.name, x.who, ns.WatchLine(x), ns.WatchAdvice(x), x.best and x.best.gain >= .01 and ns.WatchBest(x) or ""))
        end
    end
end

-- Adds it to My list, which buys and posts the ingredients to the crafter.
function ns.WatchReady(id)
    local x = ns.WatchInfo(id)
    if not x or x.n <= 0 then return x and x.purpose == "me" and ("You already hold %d, and keep %d."):format(x.have, x.keep) or "Type how many first." end
    return ns.AddJob(id, x.n, "Cheap ingredients")
end

---------------------------------------------------------------------------------------------------
-- 209. When to buy one thing on the shopping list, in a sentence, with what it saves for the amount: the cheapest weekday
-- (only when it held in at least 3 of the weeks seen, 3 weeks at least), the cheapest hour (held on most days), and today's
-- price against usual. Savings under 3% aren't mentioned. nil if there's nothing worth saying.
function ns.WhenToBuy(id, qty, each)
    qty = math.max(1, num(qty))
    local now, usual, vendor = price(id)
    if vendor then return nil end
    local live = ns.TodayPrice and ns.TodayPrice(id)
    now = live or now
    if not now or now <= 0 then return nil end
    each = num(each) > 0 and num(each) or now
    local p = pattern(id)
    local out = {}
    local function save(f) return ns.Money(math.floor(each * qty * f + .5)) end
    local h, wd = clock()
    local weekly = p and p.week and num(p.weeks) >= 3 and num(p.wheld) >= .75
    if weekly then
        local week = p.week
        local bw = 1
        for k = 2, 7 do if week[k] < week[bw] then bw = k end end
        local sorted = {}; for k = 1, 7 do sorted[k] = week[k] end; table.sort(sorted)
        local mid = sorted[4]
        local today = wd + 1
        local ahead = (bw - today) % 7
        local vsToday = 1 - week[bw] / week[today]
        local below = 1 - week[bw] / mid
        if ahead == 0 or vsToday < .03 then
            if below >= .03 then out[#out + 1] = ("Buy today: %s is usually its cheapest day, about %d%% below the rest of the week (saves ~%s on %d)."):format(DAY[bw], math.floor(below * 100 + .5), save(below), qty)
            else out[#out + 1] = "Today is about as cheap as its week gets." end
        elseif ahead <= 2 then
            out[#out + 1] = ("Cheapest on %s, %s: about %d%% under today, saving ~%s on %d. Wait if the craft can wait."):format(DAY[bw], ahead == 1 and "tomorrow" or "in 2 days", math.floor(vsToday * 100 + .5), save(vsToday), qty)
        elseif vsToday >= .10 then
            out[#out + 1] = ("Cheapest on %s, in %d days: about %d%% under today (~%s on %d), worth waiting for if you can."):format(DAY[bw], ahead, math.floor(vsToday * 100 + .5), save(vsToday), qty)
        else
            out[#out + 1] = ("Cheapest was %s; waiting %d days for the next one saves only about %d%%, so buy now."):format(DAY[bw], ahead, math.floor(vsToday * 100 + .5))
        end
    end
    if p and p.hour and not p.market and num(p.hheld) >= .6 then
        local hour = p.hour
        local bh = h
        for k = h, 23 do if hour[k + 1] < hour[bh + 1] then bh = k end end                  -- later today only
        local gain = 1 - hour[bh + 1] / hour[h + 1]
        if bh ~= h and gain >= .03 then out[#out + 1] = ("Usually cheapest around %02d:00, about %d%% less than now (~%s on %d)."):format(bh, math.floor(gain * 100 + .5), save(gain), qty) end
    end
    if usual and usual > 0 then
        local off = now / usual - 1
        if math.abs(off) >= .03 then out[#out + 1] = ("Now %s for %d, %d%% %s its usual%s."):format(ns.Money(now * qty), qty, math.floor(math.abs(off) * 100 + .5), off < 0 and "under" or "over", live and " (live)" or "") end
    end
    if #out == 0 and not weekly then return "No reliable weekly pattern: buy when you need it." end
    return table.concat(out, " ")
end
