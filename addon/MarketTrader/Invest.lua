-- Your investments: goods you bought to resell, or made to sell, that you still hold. What each cost, what it fetches today,
-- the price it's waiting for and when it should have sold by.
local _, ns = ...
local num = ns.num
local KIND = { reset = "Buy out", buyde = "Buy to disenchant", week = "Weekly cycle", timed1 = "Daily", timed3 = "3 days", timed7 = "Weekly", deal = "Deal", trend = "Rising", timing = "Day of week", gap = "Price gap", vendor = "Vendor flip", route = "Other house", crafted = "Crafted", cycle = "Daily cycle" }
ns.INVEST_KIND = KIND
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
-- 181: a hand purchase shows as "No plan" only for goods the addon suggests trading (a weekly cycle, a buy-and-hold or
-- another chance), so ingredients bought for your own crafting stay off the page.
local function tradable(id)
    if MarketTrader_Data.weekly and MarketTrader_Data.weekly[id] then return true end
    for _, c in ipairs(MarketTrader_Data.timed or {}) do if c[2] == id then return true end end
    for _, c in ipairs(MarketTrader_Data.chances or {}) do if c[2] == id and c[1] ~= "craft" and c[1] ~= "disenchant" then return true end end
    return false
end
local function lots()
    local open = {}
    for _, line in ipairs(ns.DB.log) do
        local f = { strsplit("|", line) }
        local k, id, n = f[1], tonumber(f[4]) or 0, tonumber(f[6]) or 0
        local key = k == "B" and n > 0 and f[2] .. ":" .. id .. ":" .. n
        local attached = key and type(ns.DB.attach) == "table" and ns.DB.attach[key]          -- 181: a plan you attached to a hand purchase
        local recent = key and ns.now() - (tonumber(f[2]) or 0) < 7 * 86400 and tradable(id)
        if key and (KIND[f[8] or ""] or attached or recent) then
            open[id] = open[id] or {}
            local e = type(ns.DB.investEdit) == "table" and ns.DB.investEdit[key]
            local kind, sell, by = f[8], tonumber(f[9]) or 0, tonumber(f[10]) or 0
            local none = not KIND[kind or ""]
            if attached then kind, sell, by = attached.kind, attached.sell, attached.by end
            table.insert(open[id], { n = e and e.n or n, each = e and e.each or num(f[7]) / n, ts = tonumber(f[2]), kind = (none and not attached) and "none" or kind, sell = sell, by = by, who = f[3], key = key,
                hidden = hidden(key, f[2]), edited = e and true or nil, noPlan = none and not attached or nil, attached = attached and true or nil, offPlan = f[11] == "0" or nil })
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
-- paid: the paid line for the goods in question (ns.PaidText), in place of the oldest lot's.
function ns.HeldText(x, paid)
    local tone = x.late and "|cffffb060" or ""
    return ("%s %sTarget %s by %s, %s.%s"):format(paid or ("Paid %s each, %s."):format(ns.Money(x.each), ns.HeldAgo(x.ts)), tone, ns.Money(x.sell or 0), date("%a %d", num(x.by)), (x.status or ""):lower(), x.late and "|r" or "")
end
function ns.TargetText(x)
    return ("%sTarget %s by %s, %s.%s"):format(x.late and "|cffffb060" or "", ns.Money(x.sell or 0), date("%a %d", num(x.by)), (x.status or ""):lower(), x.late and "|r" or "")
end
function ns.InvestInfo(id) return ns.InvestIndex()[id] end

---------------------------------------------------------------------------------------------------
-- 91. One paid price everywhere: every purchase (at the auction house or a vendor) is a lot. Sales, vendor sales and
-- disenchanting use up the oldest first, then what you have listed now; a new listing takes the next oldest. So the price
-- always belongs to the goods in front of you. 93: a purchase you corrected counts at your figures.
local function edits() return type(ns.DB.investEdit) == "table" and ns.DB.investEdit or {} end
-- Every lot of one item still held, oldest first: { n, each, ts, key, edited, made }.
function ns.PaidLots(id)
    local events, fix = {}, edits()
    for k, line in ipairs(ns.DB.log) do
        local kind, ts, item = line:match("^(%a)|(%d+)|[^|]*|(%d+)|")
        if item and tonumber(item) == id and (kind == "B" or kind == "V" or kind == "S" or kind == "W" or kind == "D") then
            local f = { strsplit("|", line) }
            events[#events + 1] = { kind = kind, ts = tonumber(ts), n = tonumber(f[6]) or 0, paid = num(f[7]), k = k }
        end
    end
    for k, m in ipairs(type(ns.DB.madeLots) == "table" and ns.DB.madeLots[id] or {}) do       -- crafted: a lot at that craft's cost
        events[#events + 1] = { kind = "M", ts = num(m.ts), n = num(m.n), each = num(m.each), k = 1e9 + k }
    end
    table.sort(events, function(a, b) if a.ts ~= b.ts then return a.ts < b.ts end return a.k < b.k end)
    local open = {}
    for _, e in ipairs(events) do
        if e.kind == "B" or e.kind == "V" or e.kind == "M" then
            local key = e.ts .. ":" .. id .. ":" .. e.n
            local fixed = e.kind ~= "M" and fix[key]
            local n, each = e.n, e.each or (e.n > 0 and e.paid / e.n or 0)
            if fixed then n, each = fixed.n, fixed.each end
            if n > 0 then open[#open + 1] = { n = n, each = each, ts = e.ts, key = key, edited = fixed and true or nil, made = e.kind == "M" or nil } end
        else
            local left = e.n
            for _, l in ipairs(open) do local t = math.min(l.n, left); l.n, left = l.n - t, left - t; if left <= 0 then break end end
        end
    end
    -- Used up some other way (crafting, a trade, the bin): the oldest go first, as on the Investments page.
    local x = ns.AllStock and ns.AllStock()[id]
    if x then
        local total = 0
        for _, l in ipairs(open) do total = total + l.n end
        local extra = math.max(0, total - x.total)
        for _, l in ipairs(open) do local t = math.min(l.n, extra); l.n, extra = l.n - t, extra - t end
    end
    local still = {}
    for _, l in ipairs(open) do if l.n > 0 then still[#still + 1] = l end end
    return still
end
-- How many are up for sale now, on every character (this one's from the live list).
local function onSale(id)
    local n = ns.Listed and (ns.Listed(id)) or 0
    local x = ns.AllStock and ns.AllStock()[id]
    for who, w in pairs(x and x.who or {}) do if who ~= ns.char then n = n + num(w[4]) end end
    return n
end
-- The cost of the next `qty` you list: the oldest you hold that aren't up for sale already (those were the oldest).
-- auction: the goods in one of your auctions, so the oldest. { each (average), covered, cost, parts = { { n, each, ts } } }
function ns.PaidFor(id, qty, auction)
    qty = num(qty)
    if qty <= 0 then return nil end
    local skip = auction and 0 or onSale(id)
    local parts, cost, got = {}, 0, 0
    for _, l in ipairs(ns.PaidLots(id)) do
        local n = l.n
        if skip > 0 then local t = math.min(n, skip); n, skip = n - t, skip - t end
        if n > 0 and got < qty then
            local take = math.min(n, qty - got)
            local last = parts[#parts]
            if last and math.abs(last.each - l.each) < .5 then last.n = last.n + take              -- same price: one part
            else parts[#parts + 1] = { n = take, each = l.each, ts = l.ts, edited = l.edited, made = l.made } end
            cost, got = cost + take * l.each, got + take
        end
    end
    if got == 0 then return { covered = 0, parts = {}, cost = 0 } end
    return { each = cost / got, covered = got, parts = parts, cost = cost }
end
-- "Paid 73c each for 100 today, 1s 10c each for 49 yesterday (85c on average)."
function ns.PaidText(p)
    if not p or p.covered == 0 then return nil end
    local function one(x) return ("%s each%s%s"):format(ns.Money(math.floor(x.each + .5)), x.made and " to make" or "", x.edited and " (corrected)" or "") end
    if #p.parts == 1 then return ("Paid %s, %s."):format(one(p.parts[1]), ns.HeldAgo(p.parts[1].ts)) end
    local t = {}
    for k, x in ipairs(p.parts) do
        if k > 3 then t[#t + 1] = ("and %d more"):format(#p.parts - 3); break end
        t[#t + 1] = ("%s for %d %s"):format(one(x), x.n, ns.HeldAgo(x.ts))
    end
    return ("Paid %s (%s on average)."):format(table.concat(t, ", "), ns.Money(math.floor(p.each + .5)))
end
-- A craft finished: its goods are a lot at that craft's cost. Kept 60 days.
function ns.MadeLot(id, n, each, job)
    if type(ns.DB.madeLots) ~= "table" then ns.DB.madeLots = {} end
    local list = ns.DB.madeLots[id] or {}; ns.DB.madeLots[id] = list
    local last = list[#list]
    if last and last.job == job and math.abs(last.each - each) < .5 then last.n = last.n + n
    else list[#list + 1] = { ts = ns.now(), n = n, each = each, job = job } end
    while list[1] and ns.now() - num(list[1].ts) > 60 * 86400 do table.remove(list, 1) end
end

-- 93. Correct a purchase: your figures are kept apart from the record, so Undo puts it back.
function ns.EditPurchase(key, n, each)
    if type(ns.DB.investEdit) ~= "table" then ns.DB.investEdit = {} end
    n, each = math.floor(num(n)), num(each)
    if n < 1 or each <= 0 then return "Type how many, and the price each." end
    ns.DB.investEdit[key] = { n = n, each = each, at = ns.now() }
    return ("Saved: %d at %s each."):format(n, ns.Money(math.floor(each + .5)))
end
function ns.UndoEdit(key) if type(ns.DB.investEdit) == "table" then ns.DB.investEdit[key] = nil end; return "Put back as recorded." end
function ns.EditOf(key) return edits()[key] end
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
    for id, x in pairs(ns.AllStock()) do held[id] = math.max(0, x.total - (ns.UsedCount and ns.UsedCount(id) or 0)) end   -- 221: a used one is yours to use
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
        r.exit = ns.ExitPlan(r, kind)                                  -- 170
        if r.exit and r.exit.holdTo and r.status == "Overdue" then
            r.status, r.bad, r.good, r.by = "Holding", nil, nil, r.exit.holdTo
            r.say = r.exit.why
        end
        out.rows[#out.rows + 1] = r
        out.invested, out.now, out.expected = out.invested + each * n, out.now + today * n, out.expected + aim * n
    end
    for id, list in pairs(lots()) do
        local open = 0
        for _, l in ipairs(list) do open = open + l.n end
        local extra = math.max(0, open - (held[id] or 0))                       -- used up some other way, such as crafting: the oldest go first
        for _, l in ipairs(list) do
            local gone = math.min(l.n, extra); extra = extra - gone
            if l.n - gone > 0 and not l.hidden then
                add(id, l.n - gone, l.each, l.kind, l.sell, l.by, l.ts, l.key)
                local r = out.rows[#out.rows]
                r.edited, r.noPlan, r.attached, r.offPlan = l.edited, l.noPlan, l.attached, l.offPlan
                if l.noPlan then                                                  -- 181: bought by hand with no plan
                    r.status, r.good, r.bad, r.kind = "No plan", nil, nil, "No plan"
                    r.say = "Bought by hand, with no plan. Plan gives it a sell date and an exit plan (it stays marked off plan); Remove if it's for your own use."
                    out.invested, out.now, out.expected = out.invested - r.each * r.n, out.now - r.nowEach * r.n, out.expected - r.sell * cut() * r.n
                end
            end      -- a cleared lot still counts as held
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
    local order = { Due = 1, Overdue = 2, ["Below break-even"] = 2, ["On track"] = 3, Holding = 4, ["No plan"] = 5 }
    table.sort(out.rows, function(a, b) if a.status ~= b.status then return order[a.status] < order[b.status] end if a.by ~= b.by then return a.by < b.by end return a.id < b.id end)
    return out
end

---------------------------------------------------------------------------------------------------
-- 92. A report on one item, to copy and send when something looks wrong: every purchase and sale line, the letter each
-- purchase came from, how the suggested price and break-even were worked out, and the last 20 trace lines. Character
-- names only: nothing about your account.
function ns.FindItem(words)
    words = tostring(words or ""):gsub("^%s+", ""):gsub("%s+$", "")
    if words == "" then return nil end
    local id = tonumber(words) or ns.IdFromName(words)
    if id and id > 0 then return id end
    local low, best = words:lower(), nil
    for i, d in pairs(MarketTrader_Data.items or {}) do
        local n = tostring(d[1] or ""):lower()
        if n:find(low, 1, true) and (not best or #n < #best[2]) then best = { i, n } end
    end
    if best then return best[1] end
    for _, line in ipairs(ns.DB.log) do
        local i, n = line:match("^%a|%d+|[^|]*|(%d+)|([^|]*)|")
        if n and n:lower():find(low, 1, true) then return tonumber(i) end
    end
end
local WORD = { B = "Bought", V = "Bought from a vendor", S = "Sold", W = "Sold to a vendor", D = "Disenchanted", X = "Expired", C = "Cancelled", P = "Listed", N = "Not listed", G = "Got" }
function ns.Report(id)
    local d, name = ns.Item(id), ns.GoodName(id)
    local t = {}
    local function add(s) t[#t + 1] = s end
    local function when(ts) return date("%a %d %b %H:%M:%S", num(ts)) end
    local v = ns.Version and ns.Version() or ""
    add(("Market Trader report on %s (%d), version %s, %s, on %s."):format(name, id, v ~= "" and v or "?", date("%d %b %Y %H:%M", ns.now()), tostring(ns.char)))
    local x = ns.AllStock and ns.AllStock()[id]
    local held = {}
    for who, w in pairs(x and x.who or {}) do held[#held + 1] = ("%s: %d bags, %d bank, %d mail, %d listed"):format(who, num(w[1]), num(w[2]), num(w[3]), num(w[4])) end
    table.sort(held)
    add("Held (as last seen): " .. (#held > 0 and table.concat(held, "; ") or "none") .. ". Listed by " .. tostring(ns.char) .. " now: " .. tostring((ns.Listed(id))) .. ".")
    add("")
    add("Purchases and sales, oldest first:")
    local n = 0
    for _, line in ipairs(ns.DB.log) do
        local f = { strsplit("|", line) }
        if tonumber(f[4]) == id then
            n = n + 1
            local k, qty, paid = f[1], num(tonumber(f[6])), num(tonumber(f[7]))
            local s = ("  %s %s %s %d"):format(when(f[2]), f[3] or "?", WORD[k] or k, qty)
            if k == "B" or k == "V" or k == "S" or k == "W" then s = s .. (" for %s (%s each)"):format(ns.Money(paid), ns.Money(qty > 0 and paid / qty or 0)) end
            if k == "P" then s = s .. (" at %s"):format(ns.Money(paid)) end
            if k == "B" then
                s = s .. (" [%s]"):format(f[8] ~= "" and f[8] or "no strategy")
                local key = f[2] .. ":" .. id .. ":" .. qty
                local e = ns.EditOf(key)
                if e then s = s .. (" corrected to %d at %s each"):format(e.n, ns.Money(e.each)) end
                s = s .. (" from the letter %s"):format(table.concat({ "B", id, paid }, "|"))
            end
            if line:find("|#%d+$") then s = s .. " (a second letter read at the same moment)" end
            add(s)
        end
    end
    if n == 0 then add("  none recorded") end
    local letters = {}
    for _, s in ipairs(ns.DB.seen or {}) do if tostring(s[1]):find("^B|" .. id .. "|") then letters[#letters + 1] = ("  %s, expires %s"):format(s[1], when(s[2])) end end
    if #letters > 0 then add("Letters still remembered:"); for _, l in ipairs(letters) do add(l) end end
    for _, tr in ipairs(ns.DB.transit or {}) do if tr.id == id then add(("Waiting for a letter: %d for %s (%s), %s."):format(num(tr.qty), ns.Money(tr.paid), tr.char or "?", when(tr.at))) end end
    add("")
    local lots = ns.PaidLots(id)
    add("Still held, oldest first (sales, listings and goods used up come off the oldest):")
    if #lots == 0 then add("  no purchases left on record") end
    for _, l in ipairs(lots) do add(("  %d at %s each, %s%s%s"):format(l.n, ns.Money(l.each), when(l.ts), l.made and ", crafted" or "", l.edited and ", corrected" or "")) end
    local s = ns.sale and ns.sale.id == id and ns.sale
    local qty = s and num(s.qty) > 0 and s.qty or math.min(math.max(1, x and x.total or 1), ns.Batch and ns.Batch(id) or 20)
    local pf = ns.PaidFor(id, qty)
    local paid = pf and pf.covered > 0 and pf.each or ns.MadeCost(id)
    add(("Paid for the next %d to list: %s"):format(qty, ns.PaidText(pf) or (paid and ("made for %s each"):format(ns.Money(paid)) or "no record, so no break-even")))
    if paid then
        local dep = num(C_AuctionHouse.CalculateCommodityDeposit(id, s and s.duration or 2, 1))
        add(("Break-even: (paid %s + deposit %s x 0.6 for listings that don't sell) / (1 - %d%% cut) = %s each."):format(ns.Money(math.floor(paid + .5)), ns.Money(dep), MarketTrader_Data.cut or 5, ns.Money(ns.BreakEven(paid, dep))))
    end
    add("")
    if d then add(("Prices: cheapest %s, usual %s, sells about %s a day, signal %s. Prices from %s."):format(ns.Money(d.min), ns.Money(d.usual), tostring(d.rate and math.floor(d.rate + .5) or "?"), tostring(d.signal), date("%d %b %H:%M", num(ns.PricesFrom and ns.PricesFrom() or 0)))) end
    local plan = ns.PlanPrice(id, s and s.levels or nil)
    if plan then
        add(("Suggested price: %s, from the %s (%s). %s"):format(ns.Money(plan.price), s and s.levels and "live auction house answer" or "last price update", plan.rough and "rough" or "full list", plan.why or ""))
        if plan.base then add(("  Others' cheapest that counts: %s; %d cheaper skipped."):format(ns.Money(plan.base), num(plan.skip))) end
    else add("Suggested price: none (no prices for it).") end
    if s then add(("On the Sell page: %d at %s for %d hours, stage %s. %s"):format(num(s.qty), ns.Money(s.price), ns.LIST_HOURS[s.duration] or 0, tostring(s.stage), (s.note or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""))) end
    local inv = ns.InvestIndex()[id]
    if inv then add(("Investment: %d held, target %s by %s, %s."):format(inv.n, ns.Money(inv.sell or 0), date("%a %d %b", num(inv.by)), tostring(inv.status))) end
    add("")
    add("Last 20 trace lines:")
    local tr = ns.DB.trace or {}
    for k = math.max(1, #tr - 19), #tr do add("  " .. tr[k]) end
    return table.concat(t, "\n"), name
end

---------------------------------------------------------------------------------------------------
-- 166. Real results by kind: each sale matched to the purchases it came from (oldest first), with the kind of trade each
-- purchase was for and whether it was on plan (bought through a Buy button, at or under the plan's price) or off plan.
-- 167. Your own listings: how many sold against how many came back, to set beside the estimates.
local EVKIND = { timed1 = "1", timed3 = "3", timed7 = "7", week = "w" }
function ns.EvidenceKind(strat, ts)
    if strat == "cycle" then return "cycle-" .. ns.DAY_GROUP[ns.Weekday(ts)] end
    return EVKIND[strat] or strat
end
ns.KIND_NAME = KIND
local realCache = {}
function ns.RealResults(span)
    local key = (span or 0) .. ":" .. #(ns.DB.log or {}) .. ":" .. math.floor(ns.now() / 300)          -- worked out again only when the log grows
    if realCache[key] then return realCache[key] end
    local res = ns.RealResultsNow(span)
    local n = 0; for _ in pairs(realCache) do n = n + 1 end
    if n >= 4 then realCache = {} end
    realCache[key] = res
    return res
end
function ns.RealResultsNow(span)
    local now = ns.now()
    local from = now - (span or 30 * 86400)
    local buys, out = {}, { kinds = {}, items = {}, trades = {}, own = { sold = 0, back = 0 }, plan = { on = 0, off = 0 } }
    local deposit = {}
    for _, line in ipairs(ns.DB.log or {}) do
        local f = { strsplit("|", line) }
        local k, ts, id, n = f[1], tonumber(f[2]) or 0, tonumber(f[4]) or 0, tonumber(f[6]) or 0
        local att = k == "B" and n > 0 and type(ns.DB.attach) == "table" and ns.DB.attach[f[2] .. ":" .. id .. ":" .. n]
        if k == "B" and n > 0 and (KIND[f[8] or ""] or att) then
            local q = buys[id] or {}; buys[id] = q
            q[#q + 1] = { n = n, each = num(f[7]) / n, kind = KIND[f[8] or ""] and f[8] or att.kind, ts = ts, plan = f[11] ~= "0", left = n, got = 0, sold = 0, lost = 0 }
            if ts >= from then if f[11] == "0" then out.plan.off = out.plan.off + 1 else out.plan.on = out.plan.on + 1 end end
        elseif k == "P" and n > 0 then deposit[id] = num(f[8]) / n
        elseif k == "X" then
            if ts >= from then out.own.back = out.own.back + n end
            local lose, q = (deposit[id] or 0) * n, buys[id] or {}
            for _, b in ipairs(q) do if b.left > 0 then b.lost = b.lost + lose; break end end        -- a failed listing costs the deposit
        elseif k == "S" and n > 0 then
            if ts >= from then out.own.sold = out.own.sold + n end
            local each, left = (num(f[7]) - num(f[9])) / n, n
            for _, b in ipairs(buys[id] or {}) do
                if left <= 0 then break end
                local t = math.min(b.left, left)
                if t > 0 then b.left, b.got, b.sold, b.last, left = b.left - t, b.got + t * each, b.sold + t, ts, left - t end
            end
        end
    end
    out.lostOpen = {}
    for id, q in pairs(buys) do
        for _, b in ipairs(q) do
            if b.left > 0 and b.lost > 0 then out.lostOpen[id] = (out.lostOpen[id] or 0) + b.lost end
            if b.left == 0 and b.last and b.last >= from then                -- closed: every one bought has sold
                local profit = b.got - b.lost - b.n * b.each
                local t = { id = id, kind = b.kind, ek = ns.EvidenceKind(b.kind, b.ts), plan = b.plan, profit = profit, spent = b.n * b.each, ts = b.ts, closed = b.last,
                    ret = b.n * b.each > 0 and profit / (b.n * b.each) * 100 or 0 }
                out.trades[#out.trades + 1] = t
                local K = out.kinds[b.kind] or { n = 0, won = 0, spent = 0, profit = 0, off = 0 }; out.kinds[b.kind] = K
                K.n, K.won, K.spent, K.profit = K.n + 1, K.won + (profit > 0 and 1 or 0), K.spent + t.spent, K.profit + profit
                if not b.plan then K.off = K.off + 1 end
                local I = out.items[id] or { n = 0, profit = 0, spent = 0 }; out.items[id] = I
                I.n, I.profit, I.spent = I.n + 1, I.profit + profit, I.spent + t.spent
            end
        end
    end
    table.sort(out.trades, function(a, b) return a.closed > b.closed end)
    return out
end
-- Two real losses in a row on plan pause that item and kind for a week (off-plan buys and missed windows don't count).
function ns.RealPause(ek, id)
    local r = ns.RealResults(14 * 86400)
    local seen = 0
    for _, t in ipairs(r.trades) do
        if t.id == id and t.ek == ek and t.plan then
            if t.profit > 0 then return nil end
            seen = seen + 1
            if seen == 2 then return ns.now() - t.closed < 7 * 86400 and "your last two real trades of it, on plan, lost" or nil end
        end
    end
end
-- 166. Discipline: planned buys you followed, missed or did off plan, from the Action board and the purchases.
function ns.Discipline(span)
    local now, from = ns.now(), ns.now() - (span or 30 * 86400)
    local r = ns.RealResults(span)
    local missed = 0
    for key, b in pairs(ns.DB.board or {}) do
        if b.act == "Buy" and num(b.due) >= from and num(b.due) < now - 86400 and not b.bought then missed = missed + 1 end
    end
    return { on = r.plan.on, off = r.plan.off, missed = missed }
end

-- 167. How your own listings fail against the market's usual (0.6 failed listings for each sale): 1 until there are 20.
function ns.OwnRelistFactor()
    local own = ns.RealResults(30 * 86400).own
    if own.sold + own.back < 20 or own.sold == 0 then return 1, nil end
    local f = math.max(.5, math.min(2, (own.back / own.sold) / .6))
    return f, ("your own listings: %d sold, %d came back"):format(own.sold, own.back)
end
-- How many failed listings each sale of this item costs: the market's rate for it (from the price data), scaled by your own.
function ns.RelistRate(id)
    local r = MarketTrader_Data.relist and MarketTrader_Data.relist[id]
    return (r and num(r) > 0 and num(r) or .6) * (ns.OwnRelistFactor())
end
-- 170. The exit plan for something you hold: break-even, how many relists still beat selling lower or vendoring, and whether
-- to hold a weekly-cycle buy for next week's dear day instead of relisting at a loss (up to 2 extra weeks).
function ns.ExitPlan(r, kind)
    local id, n, each = r.id, math.max(1, num(r.n)), num(r.each)
    local c = cut()
    local dep = ns.DepositEach and ns.DepositEach(id, 2) or 0
    local rate = ns.RelistRate(id)
    local be = (each + dep * rate) / c
    local now = num(r.nowEach) / c                                       -- nowEach is after the cut
    local vendor = ns.VendorPays and ns.VendorPays(id) or 0
    local aim = num(r.sell) * c
    local fallback = math.max(num(r.nowEach), vendor)
    local relists = dep > 0 and math.floor((aim - fallback) / dep) or 3  -- each relist costs one deposit a unit
    relists = math.max(0, math.min(5, relists))
    local lost = (ns.RealResults(30 * 86400).lostOpen or {})[id] or 0
    local out = { breakEven = math.ceil(be), deposit = dep, rate = rate, relists = relists, lost = lost, below = num(r.nowEach) > 0 and num(r.nowEach) < each + dep * rate }
    out.oneOnly = dep > 0 and aim - each - dep <= 0 or relists == 0
    if kind == "week" then
        local w = MarketTrader_Data.weekly and MarketTrader_Data.weekly[id]
        local d = ns.Item(id)
        local next = w and num(w[7]) * c                                  -- next dear day's usual price after the cut
        if w and num(w[8]) == 1 and not out.below and next >= each + dep * rate and next > num(r.nowEach) and not (d and d.signal == "Falling") and ns.now() < num(r.ts) + 21 * 86400 then   -- 219: never for one under break-even
            local t = date("*t", ns.now()); t.hour, t.min, t.sec = 0, 0, 0
            local at = time(t) + ((num(w[2]) - ns.Weekday(ns.now())) % 7) * 86400
            if at <= ns.now() then at = at + 7 * 86400 end
            out.holdTo = at
            out.why = ("Hold for %s: its dear day usually pays %s each after the cut, more than selling now (%s) and over break-even (%s)."):format(date("%A %d %b", at), ns.Money(math.floor(next)), ns.Money(num(r.nowEach)), ns.Money(out.breakEven))
        end
    end
    local lines = { ("Break-even %s each: what you paid, plus a %s deposit for the %.1f failed listings each sale usually takes, before the %d%% cut."):format(ns.Money(out.breakEven), ns.Money(dep), rate, MarketTrader_Data.cut or 5) }
    if out.oneOnly then lines[#lines + 1] = "|cffffb060One listing only: one failed listing would wipe out the margin. If it comes back, sell at the going price.|r"
    else lines[#lines + 1] = ("Relist up to %d time%s at the target; after that, selling at the going price or to a vendor pays more."):format(relists, relists == 1 and "" or "s") end
    if lost > 0 then lines[#lines + 1] = ("Deposits lost on it so far: %s."):format(ns.Money(math.floor(lost))) end
    if out.holdTo then lines[#lines + 1] = "|cff8fd0ae" .. out.why .. "|r" end
    local _, own = ns.OwnRelistFactor()
    if own then lines[#lines + 1] = "|cffaaaaaaFailed listings scaled by " .. own .. ".|r" end
    out.lines = lines
    return out
end
-- Before buying: is a failed listing a big part of the margin? A warning line, or nil.
function ns.RelistWarn(id, marginEach)
    local dep = ns.DepositEach and ns.DepositEach(id, 2) or 0
    local rate = ns.RelistRate(id)
    if dep <= 0 or num(marginEach) <= 0 then return nil end
    local share = dep * rate / num(marginEach)
    if share < .3 and dep < num(marginEach) / 2 then return nil end
    return ("|cffffb060Costly to relist: each failed listing costs %s a unit and it usually takes %.1f a sale, %d%% of the margin.|r"):format(ns.Money(dep), rate, math.floor(share * 100 + .5))
end

-- 181: plans you can attach to a hand purchase: the item's weekly cycle (sell on its dear day), or a hold for 1, 3 or 7 days.
function ns.PlanChoices(id)
    local out, d = {}, ns.Item(id)
    local usual = d and num(d.usual) > 0 and num(d.usual) or d and num(d.min) or 0
    local w = MarketTrader_Data.weekly and MarketTrader_Data.weekly[id]
    if w then
        local t = date("*t", ns.now()); t.hour, t.min, t.sec = 23, 0, 0
        local by = time(t) + ((num(w[2]) - ns.Weekday(ns.now())) % 7) * 86400
        if by < ns.now() + 3600 then by = by + 7 * 86400 end
        out[#out + 1] = { ("Weekly cycle: sell %s at %s"):format(ns.WEEKDAYS[num(w[2]) + 1], ns.Money(num(w[7]))), { kind = "week", sell = num(w[7]), by = by } }
    end
    for _, k in ipairs({ { 1, "timed1", "Sell within a day" }, { 3, "timed3", "Sell within 3 days" }, { 7, "timed7", "Sell within a week" } }) do
        out[#out + 1] = { ("%s at %s"):format(k[3], ns.Money(usual)), { kind = k[2], sell = usual, by = ns.now() + k[1] * 86400 } }
    end
    return out
end
function ns.AttachPlan(key, plan)
    if type(ns.DB.attach) ~= "table" then ns.DB.attach = {} end
    ns.DB.attach[key] = plan
    return plan and "Plan attached. It's still marked off plan, so it doesn't count for or against a pattern." or "Plan taken off."
end
