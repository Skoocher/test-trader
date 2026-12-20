-- Your investments: goods you bought to resell, or made to sell, that you still hold. What each cost, what it fetches today,
-- the price it's waiting for and when it should have sold by.
local _, ns = ...
local num = ns.num
local KIND = { timed1 = "Daily", timed3 = "3 days", timed7 = "Weekly", deal = "Deal", trend = "Rising", timing = "Day of week", gap = "Price gap", vendor = "Vendor flip", route = "Other house", crafted = "Crafted" }
local function cut() return 1 - (MarketTrader_Data.cut or 5) / 100 end
local function days(kind) return kind == "timed1" and 1 or kind == "timed7" and 7 or 3 end

-- Bought lots still open, oldest first, after sales, vendor sales and disenchanting. Only what you meant to resell counts.
-- Cleared lines leave the Investments page only: the log keeps them, so gold records and the weekly report still count them.
local function hidden(key, ts)
    local db = ns.DB
    return (num(db.investClearAt) > 0 and num(ts) <= num(db.investClearAt)) or (type(db.investHide) == "table" and db.investHide[key]) or false
end
function ns.HideInvestment(key) if type(ns.DB.investHide) ~= "table" then ns.DB.investHide = {} end; ns.DB.investHide[key] = true end
function ns.ClearInvestments()
    local rows = ns.Investments().rows
    for _, r in ipairs(rows) do if r.key then ns.HideInvestment(r.key) end end           -- every line showing now, and anything older
    local last = ns.now()
    for _, line in ipairs(ns.DB.log) do if line:sub(1, 2) == "B|" then last = math.max(last, num(tonumber(line:match("^B|(%d+)")))) end end
    ns.DB.investClearAt = last
    return #rows
end
local function lots()
    local open = {}
    for _, line in ipairs(ns.DB.log) do
        local f = { strsplit("|", line) }
        local k, id, n = f[1], tonumber(f[4]) or 0, tonumber(f[6]) or 0
        if k == "B" and KIND[f[8] or ""] and n > 0 then
            open[id] = open[id] or {}
            local key = f[2] .. ":" .. id .. ":" .. n
            table.insert(open[id], { n = n, each = num(f[7]) / n, ts = tonumber(f[2]), kind = f[8], sell = tonumber(f[9]) or 0, by = tonumber(f[10]) or 0, who = f[3], key = key, hidden = hidden(key, f[2]) })
        elseif (k == "S" or k == "W" or k == "D") and open[id] then
            local left = n
            for _, l in ipairs(open[id]) do local t = math.min(l.n, left); l.n, left = l.n - t, left - t; if left <= 0 then break end end
        end
    end
    return open
end

-- { rows, invested, now, expected }. Each row: id, name, n, each, kind, sell, by, nowEach, status, say, good.
-- Investments by item, oldest lot first (sold oldest first, as on the Investments page): what you paid, when, the target
-- and its sell-by. { [id] = { lots, n, each (oldest), ts, days, sell, by, status, late } }
function ns.InvestIndex()
    local out = {}
    for _, r in ipairs(ns.Investments().rows) do
        local x = out[r.id]
        if not x then x = { lots = {}, n = 0 }; out[r.id] = x end
        x.lots[#x.lots + 1] = r; x.n = x.n + r.n
    end
    for _, x in pairs(out) do
        table.sort(x.lots, function(a, b) return num(a.ts) < num(b.ts) end)
        local o = x.lots[1]
        x.each, x.ts, x.sell, x.by, x.status = o.each, num(o.ts), o.sell, o.by, o.status
        x.days = x.ts > 0 and math.floor((ns.now() - x.ts) / 86400) or nil
        x.late = ns.now() > num(o.by) and true or nil
    end
    return out
end
function ns.HeldAgo(ts)
    local d = math.floor((ns.now() - num(ts)) / 86400)
    if num(ts) <= 0 then return "a while ago" end
    return d <= 0 and "today" or d == 1 and "yesterday" or d .. " days ago"
end
-- "Paid 21s 98c each, 3 days ago. Target 32s 97c by Wed 23, on track."
function ns.HeldText(x)
    local tone = x.late and "|cffffb060" or ""
    return ("Paid %s each, %s. %sTarget %s by %s, %s.%s"):format(ns.Money(x.each), ns.HeldAgo(x.ts), tone, ns.Money(x.sell or 0), date("%a %d", num(x.by)), (x.status or ""):lower(), x.late and "|r" or "")
end
function ns.InvestInfo(id) return ns.InvestIndex()[id] end
-- What the first n of them cost, oldest lots first.
function ns.InvestCost(x, n)
    local left, cost = n, 0
    for _, l in ipairs(x.lots) do
        local take = math.min(left, l.n); cost = cost + take * l.each; left = left - take
        if left <= 0 then break end
    end
    return cost + math.max(0, left) * x.lots[#x.lots].each
end
-- Once each visit to the auction house: investments past their sell-by.
function ns.OverdueReminder()
    local late = {}
    for id, x in pairs(ns.InvestIndex()) do if x.late then late[#late + 1] = x end end
    if #late == 0 then return end
    table.sort(late, function(a, b) return a.ts < b.ts end)
    local names = {}
    for i, x in ipairs(late) do
        if i > 4 then names[#names + 1] = ("and %d more"):format(#late - 4); break end
        names[#names + 1] = ("%s (held %d day%s)"):format(x.lots[1].name, x.days or 0, x.days == 1 and "" or "s")
    end
    ns.Say(("%d investment%s past %s sell-by date: %s."):format(#late, #late == 1 and " is" or "s are", #late == 1 and "its" or "their", table.concat(names, ", ")))
    return #late
end
function ns.Investments()
    local out, t = { rows = {}, invested = 0, now = 0, expected = 0 }, ns.now()
    local held = {}
    for id, x in pairs(ns.AllStock()) do held[id] = x.total end
    local function add(id, n, each, kind, sell, by, ts, key)
        local d = ns.Item(id)
        local today = d and num(d.min) * cut() or 0
        if sell <= 0 then sell = d and num(d.usual) > 0 and d.usual or d and d.min or 0 end
        if by <= 0 then by = ts + days(kind) * 86400 end
        local aim = sell * cut()
        local r = { id = id, name = ns.GoodName(id), n = n, each = each, kind = KIND[kind] or kind, sell = sell, by = by, nowEach = today, key = key, ts = ts }
        local later = MarketTrader_Data.hold and MarketTrader_Data.hold[id]
        if today > 0 and today >= aim * .98 then r.status, r.good, r.say = "Due", true, ("Today's price reaches the target. List it now at about %s."):format(ns.Money(sell))
        elseif t < by then
            r.status = "On track"
            r.say = today > 0 and ("Today's price is %d%% under the target, with %s left."):format(math.floor((1 - today / aim) * 100 + .5), ns.Until(by):gsub("^Ready in ", "")) or "No price for it today."
        elseif later then r.status, r.say = "Overdue", ("Overdue, but it usually reaches %s within %d days (%d%% of the times). Holding should pay."):format(ns.Money(later[1]), later[2], later[3])
        elseif today >= each then r.status, r.say = "Overdue", ("Overdue. Selling at today's price still makes %s each."):format(ns.Money(today - each))
        else r.status, r.bad, r.say = "Overdue", true, ("Overdue. Selling at today's price loses %s each. Cut your losses, or hold if you can wait."):format(ns.Money(each - today)) end
        out.rows[#out.rows + 1] = r
        out.invested, out.now, out.expected = out.invested + each * n, out.now + today * n, out.expected + aim * n
    end
    for id, list in pairs(lots()) do
        local open = 0
        for _, l in ipairs(list) do open = open + l.n end
        local extra = math.max(0, open - (held[id] or 0))                       -- used up some other way, such as crafting: the oldest go first
        for _, l in ipairs(list) do
            local gone = math.min(l.n, extra); extra = extra - gone
            if l.n - gone > 0 and not l.hidden then add(id, l.n - gone, l.each, l.kind, l.sell, l.by, l.ts, l.key) end      -- a cleared lot still counts as held
        end
        held[id] = math.max(0, (held[id] or 0) - open)
    end
    for _, j in ipairs(ns.DB.queue) do                                          -- made to sell, and not sold yet
        local key = "job:" .. tostring(j.at) .. ":" .. j.id
        if not j.sub and j.made > 0 and j.cost and not hidden(key, j.at or t) then
            local h = MarketTrader_Data.hold and MarketTrader_Data.hold[j.id]
            add(j.id, math.min(j.made, held[j.id] or j.made), j.cost, "crafted", h and h[1] or 0, h and j.at + h[2] * 86400 or (j.at or t) + 86400, j.at or t, key)
        end
    end
    local order = { Due = 1, Overdue = 2, ["On track"] = 3 }
    table.sort(out.rows, function(a, b) if a.status ~= b.status then return order[a.status] < order[b.status] end if a.by ~= b.by then return a.by < b.by end return a.id < b.id end)
    return out
end
