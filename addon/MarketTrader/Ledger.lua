-- 127. The Ledger: what the whole account is worth now and how that has moved, and every transaction the addon has
-- recorded, with filters. Only the addon's own records are used, kept on your computer.
local _, ns = ...
local num = ns.num
local DAY = 86400

local KIND = { S = "Sale", B = "Purchase", X = "Expired", C = "Cancelled", P = "Posted", W = "Vendor sale", V = "Vendor buy", D = "Disenchanted", M = "Crafted", O = "Mailed" }
ns.LEDGER_KINDS = { "Sale", "Purchase", "Expired", "Cancelled", "Posted", "Vendor sale", "Vendor buy", "Crafted", "Disenchanted", "Mailed" }
local SOURCE = { deal = "Deal", craft = "Craft", vendor = "Vendor flip", timed1 = "Hold a day", timed3 = "Hold 3 days", timed7 = "Hold a week", own = "Price check (yours)",
    cycle = "Daily cycle", timing = "Day of week", trend = "Rising", gap = "Price gap", disenchant = "Disenchant", route = "Other house", kit = "Kits" }

local function split(line) local t = {}; for f in (line .. "|"):gmatch("([^|]*)|") do t[#t + 1] = f end return t end

-- Every record as a row, oldest first, with profit worked out oldest purchase first (as on the Sell page).
local cache, cacheN
function ns.LedgerAll()
    local log = ns.DB.log or {}
    if cache and cacheN == #log then return cache end
    local rows, lots = {}, {}
    local function lot(id) lots[id] = lots[id] or {}; return lots[id] end
    local function use(id, qty)                                               -- what these cost you, and where they came from
        local q, cost, from, known = lot(id), 0, nil, 0
        while qty > 0 and #q > 0 do
            local l = q[1]
            local n = math.min(qty, l.qty)
            cost, known, from = cost + n * l.each, known + n, from or l.from
            l.qty, qty = l.qty - n, qty - n
            if l.qty <= 0 then table.remove(q, 1) end
        end
        return known > 0 and cost or nil, from, known
    end
    for _, line in ipairs(log) do
        local f = split(line)
        local k = f[1]
        if KIND[k] then
            local r = { kind = KIND[k], code = k, at = num(f[2]), who = f[3], id = num(f[4]), name = f[5] or "", qty = math.max(0, num(f[6])) }
            if k == "S" then
                r.total, r.fees = num(f[7]), num(f[8]) + num(f[9])
                local cost, from, known = use(r.id, r.qty)
                r.source = from and (SOURCE[from] or from) or ""
                if cost then r.profit = r.total - r.fees - cost * (r.qty / math.max(1, known)) end
            elseif k == "B" then
                r.total = num(f[7]); r.source = SOURCE[f[8]] or f[8] or ""
                local q = lot(r.id); q[#q + 1] = { qty = r.qty, each = r.qty > 0 and r.total / r.qty or 0, from = f[8] }
            elseif k == "P" then r.total, r.fees = num(f[7]) * r.qty, num(f[8])
            elseif k == "W" then
                r.total = num(f[7]); local cost, from = use(r.id, r.qty); r.source = from and (SOURCE[from] or from) or ""
                if cost then r.profit = r.total - cost end
            elseif k == "V" then r.total = num(f[7]); local q = lot(r.id); q[#q + 1] = { qty = r.qty, each = r.qty > 0 and r.total / r.qty or 0, from = "vendor" }
            elseif k == "D" then use(r.id, 1); r.total = 0
            else r.total = 0 end
            r.each = r.qty > 0 and r.total > 0 and r.total / r.qty or 0
            rows[#rows + 1] = r
        end
    end
    cache, cacheN = rows, #log
    return rows
end

-- F = { from, to, kinds = { [kind] = true } or nil, who, find, source, pl = "profit"|"loss"|nil, least }
local PERIOD = { today = 0, yesterday = 1, week = 7, month = 30 }
function ns.LedgerRange(p)
    local t = ns.now()
    local d = date and date("*t", t) or { hour = 0, min = 0, sec = 0 }
    local midnight = t - (num(d.hour) * 3600 + num(d.min) * 60 + num(d.sec))
    if p == "today" then return midnight, t end
    if p == "yesterday" then return midnight - DAY, midnight end
    if p == "week" then return t - 7 * DAY, t end
    if p == "month30" then return t - 30 * DAY, t end
    if p == "thismonth" then return midnight - (num(d.day) - 1) * DAY, t end
    return 0, t
end
function ns.LedgerRows(F)
    F = F or {}
    local out, sum = {}, { n = 0, sales = 0, gold = 0, spent = 0, fees = 0, profit = 0, expired = 0 }
    local from, to = F.from or 0, F.to or math.huge
    local words = tostring(F.find or ""):lower()
    local all = ns.LedgerAll()
    for i = #all, 1, -1 do
        local r = all[i]
        if r.at >= from and r.at <= to and (not F.kinds or F.kinds[r.kind]) and (not F.who or F.who == r.who) and (not F.source or F.source == r.source)
            and (words == "" or r.name:lower():find(words, 1, true)) and (not F.pl or F.pl == "profit" and num(r.profit) > 0 or F.pl == "loss" and num(r.profit) < 0)
            and (not F.least or r.total >= F.least) then
            out[#out + 1] = r
            sum.n = sum.n + 1
            if r.code == "S" or r.code == "W" then sum.sales, sum.gold = sum.sales + 1, sum.gold + r.total end
            if r.code == "B" or r.code == "V" then sum.spent = sum.spent + r.total end
            if r.code == "S" then sum.fees = sum.fees + num(r.fees) end
            if r.code == "X" then sum.expired = sum.expired + 1 end
            sum.profit = sum.profit + num(r.profit)
        end
    end
    return out, sum
end
function ns.LedgerSources()
    local seen, t = {}, {}
    for _, r in ipairs(ns.LedgerAll()) do if r.source and r.source ~= "" and not seen[r.source] then seen[r.source] = true; t[#t + 1] = r.source end end
    table.sort(t); return t
end
function ns.LedgerCSV(list)
    local t = { "When,Type,Item,Qty,Each,Total,Fees,Profit,Character,Source" }
    for _, r in ipairs(list) do
        t[#t + 1] = table.concat({ date and date("%Y-%m-%d %H:%M", r.at) or r.at, r.kind, '"' .. r.name:gsub('"', "'") .. '"', r.qty, math.floor(r.each), r.total, num(r.fees),
            r.profit and math.floor(r.profit) or "", r.who, r.source or "" }, ",")
    end
    return table.concat(t, "\n")
end

---------------------------------------------------------------------------------------------------
-- What the account is worth now: gold on each character (the last time it was seen), goods at today's prices (or a
-- vendor's, when higher), auctions up and goods in the mail.
local function lastSeen()
    local gold, at = {}, {}
    for k = #(ns.DB.log or {}), 1, -1 do
        local t, who, g = ns.DB.log[k]:match("^N|(%d+)|([^|]*)|(%d+)|")
        if who and not gold[who] then gold[who], at[who] = tonumber(g), tonumber(t) end
    end
    if ns.char and GetMoney then gold[ns.char], at[ns.char] = num(GetMoney()), ns.now() end
    return gold, at
end
function ns.AccountValue()
    local gold, at = lastSeen()
    local chars, total = {}, 0
    local function c(who) chars[who] = chars[who] or { who = who, gold = 0, goods = 0, auctions = 0, mail = 0, at = at[who] }; return chars[who] end
    for who, g in pairs(gold) do c(who).gold = g end
    for id, x in pairs(ns.AllStock()) do
        local each = math.max(ns.PriceOf(id), ns.VendorPays and ns.VendorPays(id) or 0)
        for who, w in pairs(x.who) do
            if who ~= "Shared bank" then
                local r = c(who)
                r.goods, r.mail = r.goods + (w[1] + w[2]) * each, r.mail + w[3] * each
            end
        end
    end
    for who, own in pairs(ns.DB.owned or {}) do if own[3] and ns.now() - own[3] < DAY then c(who).auctions = num(own[2]) end end
    local list = {}
    for _, r in pairs(chars) do
        r.total = r.gold + r.goods + r.auctions + r.mail
        total = total + r.total; list[#list + 1] = r
    end
    table.sort(list, function(a, b) if a.total ~= b.total then return a.total > b.total end return a.who < b.who end)
    return list, total
end
-- The account each day, from the hourly snapshots: every character's last gold that day, its goods at today's prices,
-- and its auctions. Days without a snapshot carry the last one forward. { { day = start, total, gold, goods, auctions } }
function ns.AccountHistory(days)
    days = days or 30
    local t0 = ns.now() - days * DAY
    local per = {}                                                            -- per[day][who] = { gold, stock, auctions }
    for _, line in ipairs(ns.DB.log or {}) do
        local t, who, g, stock, _, av = line:match("^N|(%d+)|([^|]*)|(%d+)|([^|]*)|([^|]*)|(%d*)")
        t = tonumber(t)
        if t and t >= t0 - DAY then
            local day = math.floor(t / DAY)
            per[day] = per[day] or {}
            per[day][who] = { tonumber(g), stock, tonumber(av) or 0 }
        end
    end
    local out, last = {}, {}
    local first = math.floor(t0 / DAY)
    for day = first, math.floor(ns.now() / DAY) do
        for who, x in pairs(per[day] or {}) do last[who] = x end
        local r = { day = day * DAY, total = 0, gold = 0, goods = 0, auctions = 0 }
        for _, x in pairs(last) do
            local goods = 0
            for id, n in x[2]:gmatch("(%d+):(%d+)") do goods = goods + num(n) * ns.PriceOf(tonumber(id)) end
            r.gold, r.goods, r.auctions = r.gold + x[1], r.goods + goods, r.auctions + x[3]
        end
        r.total = r.gold + r.goods + r.auctions
        if next(last) then out[#out + 1] = r end
    end
    return out
end
-- How much it moved: { today, week, month } from the history.
function ns.AccountChange()
    local h = ns.AccountHistory(31)
    local now = h[#h] and h[#h].total or 0
    local function back(n) local r = h[#h - n]; return r and now - r.total or nil end
    return back(1), back(7), back(30)
end
