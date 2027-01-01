-- Market Trader: records your own trades and holds the price data. It never buys, and only lists or cancels when you click the button for it.
local _, ns = ...
local DB, char
local HOUR, MAX_LOG = 3600, 20000

-- The modern client can hand addons "secret" values that error when used. Treat those as missing.
local function plain(v)
    if v ~= nil and issecretvalue and issecretvalue(v) then return nil end
    return v
end
local function num(v) return tonumber(plain(v)) or 0 end
local function clean(s) return (tostring(plain(s) or ""):gsub("[|\"\\\r\n]", " ")) end
local function now() return (GetServerTime and GetServerTime()) or time() end
ns.num, ns.clean, ns.now, ns.Plain = num, clean, now, plain

function ns.Money(c)
    c = math.floor(num(c) + .5)
    local sign = c < 0 and "-" or ""
    c = math.abs(c)
    local g, s, k = math.floor(c / 10000), math.floor(c / 100) % 100, c % 100
    local out = {}
    if g > 0 then out[#out + 1] = g .. "g" end
    if s > 0 then out[#out + 1] = s .. "s" end
    if k > 0 and g < 10 then out[#out + 1] = k .. "c" end
    return sign .. (#out > 0 and table.concat(out, " ") or "0c")
end

-- Blizzard's changes that move the market, once each.
local WAY = { more = "more supply, so prices usually fall", less = "less supply, so prices usually rise", demand = "more demand, so prices usually rise", need = "less demand, so prices usually fall" }
function ns.Paused()
    local n, till = 0, 0
    for _, t in pairs(MarketTrader_Data.paused or {}) do if t > now() then n, till = n + 1, math.max(till, t) end end
    return n, till
end
function ns.TellNews()
    local seen, last = num(DB.newsSeen), num(DB.newsSeen)
    for _, e in ipairs(MarketTrader_Data.news or {}) do
        if e[1] > seen then
            last = math.max(last, e[1])
            ns.Say(("Blizzard news, %s: %s |cffffd100%s.|r%s"):format(date("%d %b", e[1]), e[2], WAY[e[3]] or "a change", e[5] and (" Prices since: %+d%%."):format(e[5]) or ""))
        end
    end
    local n, till = ns.Paused()
    if last > seen and n > 0 then ns.Say(("%d goods are left out of the trade tabs until %s, while their prices settle."):format(n, date("%a %d %b", till))) end
    DB.newsSeen = last
end

-- Which strategy currently recommends this item, so a purchase can be credited to it.
function ns.Strategy(id)
    for _, c in ipairs(ns.Chances()) do
        if c[2] == id and c[1] ~= "craft" and c[1] ~= "disenchant" then return c[1] end
    end
    return ""
end

local idByName, namesFrom
function ns.IdFromName(name)
    if not idByName or namesFrom ~= MarketTrader_Data.names then
        idByName, namesFrom = {}, MarketTrader_Data.names
        for id, n in pairs(DB and DB.names or {}) do idByName[tostring(n):lower()] = id end
        for id, n in pairs(MarketTrader_Data.names or {}) do idByName[n:lower()] = id end
        for id, d in pairs(MarketTrader_Data.items) do idByName[d[1]:lower()] = id end
    end
    return idByName[clean(name):lower():gsub("^%s+", ""):gsub("%s+$", "")] or 0
end
-- The version the game has loaded, from the addon's own file.
function ns.Version()
    local meta = C_AddOns and C_AddOns.GetAddOnMetadata or GetAddOnMetadata
    return meta and plain(meta("MarketTrader", "Version")) or MarketTrader_Data.version or "?"
end

-- One line per event: kind|time|character|item id|name|amount|...
function ns.Log(kind, ...)
    local t = { kind, now(), char }
    for i = 1, select("#", ...) do t[#t + 1] = clean((select(i, ...))) end
    local line, same = table.concat(t, "|"), 0
    -- Two identical sales in the same second are still two sales, so number the repeats.
    for k = #DB.log, math.max(1, #DB.log - 100), -1 do
        if DB.log[k] == line or DB.log[k]:sub(1, #line + 2) == line .. "|#" then same = same + 1 end
    end
    if same > 0 then line = line .. "|#" .. same + 1 end
    DB.log[#DB.log + 1] = line
    if #DB.log > MAX_LOG then table.remove(DB.log, 1) end
    if ns.Refresh then ns.Refresh() end
end

---------------------------------------------------------------------------------------------------
-- Mail: the game's own invoices give exact sale prices, cuts and deposits.

local function subjectName(subject, pattern)
    if not pattern or type(subject) ~= "string" then return end
    local p = pattern:gsub("[%^%$%(%)%.%[%]%*%+%-%?]", "%%%0"):gsub("%%s", "(.+)")
    return subject:match("^" .. p .. "$")
end

local function attachments(index)
    local id, qty = nil, 0
    for a = 1, (ATTACHMENTS_MAX_RECEIVE or 16) do
        local _, itemID, _, count = GetInboxItem(index, a)
        itemID = plain(itemID)
        if itemID then
            id = id or itemID
            if itemID == id then qty = qty + math.max(1, num(count)) end
        end
    end
    return id, qty
end

-- Mail has no ID, so a letter is recognised by its contents and its expiry time. The game sends "days left" when the
-- mailbox opens and doesn't change it while you stay, so the expiry is worked out from when it was sent (95), not now.
local function isNew(sig, expires, used)
    for k, s in ipairs(DB.seen) do
        if not used[k] and s[1] == sig and math.abs(s[2] - expires) <= 120 then used[k] = true; return false end
    end
    DB.seen[#DB.seen + 1] = { sig, expires }
    used[#DB.seen] = true
    return true
end

-- A sale, an expiry or a cancellation means those goods are no longer listed.
local function unlist(id, qty, gross)
    local own = DB.owned[char]
    if not own or not id or id == 0 then return end
    if gross and own[2] >= gross then own[2] = own[2] - gross; return end      -- already counted as sold, now paid
    local out = {}
    for i, n, p in own[1]:gmatch("(%d+):(%d+):(%d+)") do
        n = tonumber(n)
        if tonumber(i) == id and qty > 0 then local take = math.min(n, qty); n = n - take; qty = qty - take end
        if n > 0 then out[#out + 1] = i .. ":" .. n .. ":" .. p end
    end
    own[1] = table.concat(out, ",")
end

-- When the game last sent the inbox: set as the mailbox opens, and again if a letter's days left has changed since.
local inbox = { at = 0, days = {} }
function ns.InboxFetched() inbox.at, inbox.days = now(), {} end
function ns.InboxAt() return inbox.at end
function ns.ScanMail()
    local t, used = now(), {}
    for k = #DB.seen, 1, -1 do if DB.seen[k][2] < t - 86400 then table.remove(DB.seen, k) end end
    local count = num((GetInboxNumItems()))
    local fresh, seenNow = inbox.at <= 0 or not ns.atMail or t - inbox.at > 6 * 3600, {}
    for i = 1, count do
        local _, _, sender, subject, money, _, days = GetInboxHeaderInfo(i)
        local key = tostring(plain(sender)) .. "|" .. tostring(plain(subject)) .. "|" .. num(money)
        local d = tostring(num(days))
        seenNow[key] = seenNow[key] or {}; seenNow[key][d] = true
    end
    for key, set in pairs(seenNow) do                                    -- sent again: none of a letter's days left still match
        local old = inbox.days[key]
        if old then
            local same = false
            for d in pairs(set) do if old[d] then same = true end end
            if not same then fresh = true end
        end
    end
    if fresh then inbox.at = t; inbox.days = {} end
    for key, set in pairs(seenNow) do inbox.days[key] = inbox.days[key] or {}; for d in pairs(set) do inbox.days[key][d] = true end end
    for i = 1, count do
        local _, _, _, subject, money, _, days, items = GetInboxHeaderInfo(i)
        subject, money, items = plain(subject), num(money), num(items)
        local expires = inbox.at + math.floor(num(days) * 86400)
        local kind, name, _, bid, buyout, deposit, cut, _, _, _, count = GetInboxInvoiceInfo(i)
        kind, name = plain(kind), plain(name)
        if kind == "seller" and money > 0 then
            local gross, qty = money - num(deposit) + num(cut), math.max(1, num(count))
            if isNew(table.concat({ "S", clean(name), qty, money }, "|"), expires, used) then
                unlist(ns.IdFromName(name), qty, gross)
                ns.Log("S", ns.IdFromName(name), name, qty, gross, num(deposit), num(cut))
            end
        elseif kind == "buyer" and items > 0 then
            local id, qty = attachments(i)
            if qty == 0 then qty = math.max(1, num(count)) end
            id = id or ns.IdFromName(name)
            local paid = num(bid) > 0 and num(bid) or num(buyout)
            -- A letter is known by its item, price and expiry, not by how many are left in it: taking a stack out is not a new purchase.
            if isNew(table.concat({ "B", id, paid }, "|"), expires, used) then
                local i = ns.IntentFor(id)
                local strat, sell, by = i and i.kind or ns.Strategy(id), i and i.sell or 0, i and i.by or 0
                local plan = i and i.at and 1 or 0                -- 166: bought through a Buy button with a plan, or off plan
                local best                               -- the price agreed at the auction house is the most reliable
                for k, b in ipairs(DB.transit) do
                    if b.id == id and b.char == char and b.qty >= qty and (not best or b.qty == qty and DB.transit[best].qty ~= qty) then best = k end
                end
                if best then                             -- a big purchase can arrive in several letters
                    local b = DB.transit[best]
                    paid, strat, sell, by, plan = math.floor(b.paid * qty / b.qty + .5), b.strat, b.sell or sell, b.by or by, b.plan or plan
                    b.paid, b.qty = b.paid - paid, b.qty - qty
                    if b.qty <= 0 then table.remove(DB.transit, best) end
                end
                ns.Log("B", id, name, qty, paid, strat, sell or 0, by or 0, plan)
                if plan == 1 and type(DB.board) == "table" and DB.board["Buy:" .. id] then DB.board["Buy:" .. id].bought = now() end
            end
        elseif not kind and items > 0 then
            local gone = subjectName(subject, AUCTION_EXPIRED_MAIL_SUBJECT)
            local pulled = not gone and subjectName(subject, AUCTION_REMOVED_MAIL_SUBJECT)
            if gone or pulled then
                local id, qty = attachments(i)
                if isNew(table.concat({ "X", id or 0, subject }, "|"), expires, used) then
                    if gone then unlist(id, qty) end      -- a cancelled one was already taken off when you cancelled it
                    ns.Log(gone and "X" or "C", id or 0, ((gone or pulled):gsub("%s+%(%d+%)$", "")), qty)
                end
            end
        end
    end
end

---------------------------------------------------------------------------------------------------
-- Auction house: what you agreed to pay, what you post, and what you have listed.

local buying, posting

local function hook(tbl, name, fn)
    if tbl and tbl[name] then hooksecurefunc(tbl, name, function(...) pcall(fn, ...) end) end
end

local function notePost(kind)
    return function(location, duration, qty, a, b)
        local id = C_Item.GetItemID(location)
        local deposit = kind == "commodity" and C_AuctionHouse.CalculateCommodityDeposit(id, duration, qty)
            or kind == "item" and C_AuctionHouse.CalculateItemDeposit(location, duration, qty)
        posting = { id = id, qty = qty, unit = kind == "commodity" and a or b or a, deposit = num(deposit), at = now() }
    end
end

function ns.ReadOwned()
    local list, pending, ids, ends = {}, 0, {}, {}
    for _, o in ipairs(C_AuctionHouse.GetOwnedAuctions() or {}) do
        local id, price = plain(o.itemKey and o.itemKey.itemID), num(o.buyoutAmount)
        if o.status == (Enum.AuctionStatus and Enum.AuctionStatus.Sold or 1) then pending = pending + price
        elseif id then
            list[#list + 1] = id .. ":" .. num(o.quantity) .. ":" .. price
            local key = id .. ":" .. price
            ids[key] = ids[key] or {}
            if num(o.auctionID) > 0 then table.insert(ids[key], { num(o.auctionID), num(o.quantity) }) end
            if num(o.timeLeftSeconds) > 0 then ends[key] = math.max(ends[key] or 0, now() + num(o.timeLeftSeconds)) end      -- when it expires
            if o.itemLink and not ns.Item(id) then DB.names[id] = clean(o.itemLink:match("%[(.-)%]") or "") end
        end
    end
    ns.ids = ids                                         -- what Cancel needs; only good while the auction house is open
    DB.owned[char] = { table.concat(list, ","), pending, now() }
    if type(DB.ownedEnd) ~= "table" then DB.ownedEnd = {} end
    DB.ownedEnd[char] = ends
end

---------------------------------------------------------------------------------------------------
-- Net worth: gold, tracked goods in bags and bank, and goods on auction. One record an hour.

function ns.Snapshot()
    if not char then return end
    local t, count, stock = now(), {}, {}
    for id in pairs(MarketTrader_Data.items) do
        local n = num(C_Item.GetItemCount(id, true, false, true))
        if n > 0 then count[id] = n end
    end
    for k = #DB.transit, 1, -1 do                        -- bought but still in the post
        local b = DB.transit[k]
        if b.at < t - 3 * 86400 then table.remove(DB.transit, k)
        elseif b.char == char then count[b.id] = (count[b.id] or 0) + b.qty end
    end
    for id, n in pairs(count) do stock[#stock + 1] = id .. ":" .. n end
    table.sort(stock)
    local own = DB.owned[char] or { "", 0 }
    local line = table.concat({ "N", t, char, num(GetMoney()), table.concat(stock, ","), own[1], own[2] }, "|")
    for k = #DB.log, math.max(1, #DB.log - 200), -1 do
        local at, who = DB.log[k]:match("^N|(%d+)|([^|]*)|")
        if at and who == char then
            if math.floor(tonumber(at) / HOUR) == math.floor(t / HOUR) then table.remove(DB.log, k) end
            break
        end
    end
    DB.log[#DB.log + 1] = line
    pcall(ns.Hold)
end

---------------------------------------------------------------------------------------------------
-- Totals for the in-game Results tab.

function ns.Totals(seconds)
    local from, r = now() - seconds, { sales = 0, spent = 0, sold = 0, failed = 0 }
    for _, line in ipairs(DB.log) do
        local f = { strsplit("|", line) }
        if tonumber(f[2]) >= from then
            local k = f[1]
            if k == "S" then r.sales = r.sales + num(f[7]) - num(f[9]); r.sold = r.sold + 1
            elseif k == "W" then r.sales = r.sales + num(f[7])
            elseif k == "B" or k == "V" then r.spent = r.spent + num(f[7])
            elseif k == "X" or k == "C" then r.failed = r.failed + 1 end
        end
    end
    return r
end

-- Keeps the saved file small: records over 90 days old become monthly totals (money in and out, sales, failed listings).
-- Kept as they are: purchases still held as investments, and each character's newest gear line.
ns.KEEP_DAYS = 90
function ns.Tidy()
    local cutoff = now() - ns.KEEP_DAYS * 86400
    local open, newestGear = {}, {}
    if ns.Investments then
        local ok, I = pcall(ns.Investments)
        if ok then for _, r in ipairs(I.rows) do if r.ts then open[r.ts .. ":" .. r.id] = true end end end
    end
    for k, line in ipairs(DB.log) do if line:sub(1, 2) == "G|" then local who = line:match("^G|%d+|([^|]*)"); newestGear[who or ""] = k end end
    if type(DB.months) ~= "table" then DB.months = {} end
    local keep, folded = {}, 0
    for k, line in ipairs(DB.log) do
        local f = { strsplit("|", line) }
        local ts = tonumber(f[2]) or now()
        local kind = f[1]
        local stays = ts >= cutoff or (kind == "B" or kind == "V") and open[ts .. ":" .. (tonumber(f[4]) or 0)] or kind == "G" and newestGear[f[3] or ""] == k
        if stays then keep[#keep + 1] = line
        else
            local m = date("%Y-%m", ts)
            local t = DB.months[m] or { sales = 0, spent = 0, sold = 0, failed = 0 }
            DB.months[m] = t
            if kind == "S" then t.sales = t.sales + num(f[7]) - num(f[9]); t.sold = t.sold + 1
            elseif kind == "W" then t.sales = t.sales + num(f[7])
            elseif kind == "B" or kind == "V" then t.spent = t.spent + num(f[7])
            elseif kind == "X" or kind == "C" then t.failed = t.failed + 1 end
            folded = folded + 1
        end
    end
    if folded > 0 then DB.log = keep end
    if #DB.trace > 50 then while #DB.trace > 50 do table.remove(DB.trace, 1) end end
    return folded
end

function ns.Export()
    local t = {}
    for _, list in ipairs({ DB.hold, DB.known, DB.source }) do for _, line in pairs(list) do t[#t + 1] = line end end
    for who, list in pairs(DB.cool) do                      -- Q|time|character|spell~ready~product~name^...
        local c = {}
        for spell, x in pairs(list) do c[#c + 1] = table.concat({ spell, x.ready, x.product, clean(x.name):gsub("[~%^]", " ") }, "~") end
        table.sort(c)
        if #c > 0 then t[#t + 1] = table.concat({ "Q", now(), clean(who), table.concat(c, "^") }, "|") end
    end
    local w = {}                                             -- L|time|all|id~crafter~me or profit~keep~how many^...: the watch list
    for id, x in pairs(DB.watch) do w[#w + 1] = table.concat({ id, tostring(x.who or ""):gsub("[~%^|]", ""), x.purpose or "profit", x.keep or 0, x.n or "" }, "~") end
    if #w > 0 then table.sort(w); t[#t + 1] = table.concat({ "L", now(), "all", table.concat(w, "^") }, "|") end
    local ok, I = pcall(ns.Investments)                     -- I|time|all|id~held~paid each~from~target~sell by^...
    if ok and #I.rows > 0 then
        local v = {}
        for _, r in ipairs(I.rows) do v[#v + 1] = table.concat({ r.id, math.floor(r.n + .5), math.floor(r.each + .5), r.kind:gsub("[~%^|]", " "), math.floor(r.sell + .5), r.by }, "~") end
        t[#t + 1] = table.concat({ "I", now(), "all", table.concat(v, "^") }, "|")
    end
    local g = {}                                             -- T|time|all|id~target^...: price targets
    for id, x in pairs(DB.targets) do g[#g + 1] = id .. "~" .. math.floor(num(x.price)) end
    if #g > 0 then table.sort(g); t[#t + 1] = table.concat({ "T", now(), "all", table.concat(g, "^") }, "|") end
    local e = {}                                             -- E|time|all|id~what it does^...: consumables' effects
    for id, text in pairs(DB.effect) do if text ~= "" then e[#e + 1] = id .. "~" .. clean(text):gsub("[~%^]", " ") end end
    if #e > 0 then table.sort(e); t[#t + 1] = table.concat({ "E", now(), "all", table.concat(e, "^") }, "|") end
    table.sort(t)
    return table.concat(DB.log, "\n") .. "\n" .. table.concat(t, "\n")
end

---------------------------------------------------------------------------------------------------
-- Live check: asks the auction house for one item's current prices.

-- A record of the listing steps: what was searched, what came back, each click and each game error (the last 50).
function ns.Trace(kind, text)
    if type(DB.trace) ~= "table" then DB.trace = {} end
    table.insert(DB.trace, ("%s %s %s"):format(date("%H:%M:%S", now()), kind, tostring(text or "")))
    while #DB.trace > 50 do table.remove(DB.trace, 1) end
end
-- Searches wait their turn: one at a time, each answer matched to its own item, asked again once if nothing comes back, and
-- never sent while the auction house is still busy with the last request. done(levels), or done(nil) when there was no answer.
local queue, checking = {}, nil
local function ready() return not (C_AuctionHouse.IsThrottledMessageSystemReady and C_AuctionHouse.IsThrottledMessageSystemReady() == false) end
local pump
local function send(req)
    checking = req
    req.tries = req.tries + 1
    if not req.bg then ns.Trace("search", ns.GoodName and ns.GoodName(req.id) or req.id) end
    C_AuctionHouse.SendSearchQuery(C_AuctionHouse.MakeItemKey(req.id), { { sortOrder = Enum.AuctionHouseSortOrder.Price, reverseSort = false } }, false)
    C_Timer.After(5, function()
        if checking ~= req then return end
        if req.tries < 2 then send(req); return end                       -- asked again once
        ns.Trace("search", "no answer for " .. (ns.GoodName and ns.GoodName(req.id) or req.id))
        checking = nil
        for _, d in ipairs(req.done) do pcall(d, nil) end
        pump()
    end)
end
function pump()
    if checking or #queue == 0 then return end
    if ns.Offer and ns.Offer() then C_Timer.After(1, pump); return end     -- 177: no searches while a purchase is being asked for or made
    if not ready() then C_Timer.After(.5, pump); return end
    send(table.remove(queue, 1))
end
-- bg: a background check for the Sell list (104). Yours always go first: a background check in the way waits its turn again.
function ns.Levels(id, done, bg)
    if checking and checking.id == id then table.insert(checking.done, done); if not bg then checking.bg = nil end; return end
    for k, q in ipairs(queue) do
        if q.id == id then
            table.insert(q.done, done)
            if not bg and q.bg then q.bg = nil; table.remove(queue, k); table.insert(queue, 1, q) end
            if not bg and checking and checking.bg then local old = checking; checking = nil; old.tries = 0; queue[#queue + 1] = old end
            pump(); return
        end
    end
    local req = { id = id, done = { done }, tries = 0, bg = bg or nil }
    if bg then queue[#queue + 1] = req
    else
        local at = 1
        while queue[at] and not queue[at].bg do at = at + 1 end
        table.insert(queue, at, req)
        if checking and checking.bg then local old = checking; checking = nil; old.tries = 0; queue[#queue + 1] = old end
    end
    pump()
end
function ns.AHBusy() return checking ~= nil end          -- 177: a search waiting for its answer
function ns.SearchBusy()
    if checking and not checking.bg then return true end
    for _, q in ipairs(queue) do if not q.bg then return true end end
    return false
end
function ns.Checking(id)
    if checking and checking.id == id then return true end
    for _, q in ipairs(queue) do if q.id == id then return true end end
    return false
end
-- You moved on to another item: stop waiting for the old one's answer.
function ns.CancelSearch(id)
    for k = #queue, 1, -1 do if queue[k].id == id then table.remove(queue, k) end end
    if checking and checking.id == id then checking = nil; pump() end
end
function ns.Check(id, limit, done)
    if not ns.atAuctionHouse then return done("Open the auction house first.") end
    local answered
    C_Timer.After(6, function() if not answered then answered = true; done("No answer. Search for it in the auction house window.") end end)
    ns.Levels(id, function(levels)
        if answered then return end
        answered = true
        if not levels then return done("No answer. Search for it in the auction house window.") end
        local units = 0
        for _, l in ipairs(levels) do if l[1] <= limit then units = units + l[2] end end
        local cheapest = levels[1] and levels[1][1]
        if not cheapest then done("None for sale right now.")
        elseif units > 0 then done(("Still there: %d at or below %s. Cheapest is %s."):format(units, ns.Money(limit), ns.Money(cheapest)))
        else done(("Gone: the cheapest is now %s."):format(ns.Money(cheapest))) end
    end)
end

local function read(id)
    local levels = {}
    for i = 1, num(C_AuctionHouse.GetNumCommoditySearchResults(id)) do
        local r = C_AuctionHouse.GetCommoditySearchResultInfo(id, i)
        -- your own listings are left out, so you never compete with yourself
        if r then
            local others = num(r.quantity) - num(r.numOwnerItems)
            if others > 0 then levels[#levels + 1] = { num(r.unitPrice), others } end
        end
    end
    table.sort(levels, function(a, b) return a[1] < b[1] end)
    return levels
end
local function answered(id)
    local levels = read(id)
    ns.Live(id, levels); ns.SearchAnswer(id, levels)
    if ns.Watching() then ns.RefreshSoon() end
    if not checking or checking.id ~= id then return end
    local req = checking
    checking = nil
    ns.Trace("answer", ("%s: %d prices, cheapest %s"):format(ns.GoodName and ns.GoodName(id) or id, #levels, levels[1] and ns.Money(levels[1][1]) or "none"))
    for _, d in ipairs(req.done) do pcall(d, levels) end
    pump()
end

---------------------------------------------------------------------------------------------------
-- Cancelling: one click, one auction, and only for the character you are on.

local cancelling
function ns.Cancel(row, say)
    local own = ns.ids and ns.ids[row.id .. ":" .. row.price]
    local x = own and own[1]
    if not ns.atAuctionHouse or row.who ~= char then return say("Open the auction house on " .. row.who .. " to cancel this.") end
    if not x then return say("The game hasn't listed your auctions yet. Open its own Auctions tab once, then try again.") end
    if not C_AuctionHouse.CanCancelAuction(x[1]) then return say("The game won't let this one be cancelled. It may have just sold.") end
    cancelling = { id = x[1], say = say, text = ("Cancelled %d %s. They're in your mailbox now: collect them, and the Sell page lines up the relist."):format(x[2], row.name) }
    DB.cancelled = DB.cancelled or {}; DB.cancelled[row.id] = { at = now(), price = row.relist }
    say("Cancelling...")
    C_AuctionHouse.CancelAuction(x[1])
end

---------------------------------------------------------------------------------------------------
-- What vendors really charge, read whenever you open one. Better than the list that comes with the addon.

local wanted
function ns.ReadVendor()
    if not GetMerchantNumItems then return end
    if not wanted then
        wanted = {}
        for _, r in ipairs(MarketTrader_Data.recipes or {}) do for k = 1, #r[6], 2 do wanted[r[6][k]] = true end end
    end
    for i = 1, num(GetMerchantNumItems()) do
        local id, m = GetMerchantItemID(i), C_MerchantFrame.GetItemInfo(i)
        if id and m and wanted[id] and num(m.price) > 0 and num(m.numAvailable) < 0 and not m.hasExtendedCost then
            DB.vendor[id] = math.ceil(num(m.price) / math.max(1, num(m.stackCount)))
        end
    end
end

---------------------------------------------------------------------------------------------------

local on = {}
function on.ADDON_LOADED(name)
    if name ~= "MarketTrader" then return end
    MarketTraderDB = type(MarketTraderDB) == "table" and MarketTraderDB or {}
    DB = MarketTraderDB
    for _, k in ipairs({ "log", "seen", "transit", "owned", "batch", "gear", "bank", "mail", "hold", "names", "prof", "known", "source", "vendor", "pull", "trade", "queue", "sent", "spell", "made", "gather", "cool", "coolSpells", "coolGroup", "amount", "intent", "watch", "watchSaid", "lots", "legacy", "fav", "targets", "needs", "effect", "stationId", "kit", "cast", "thr", "cancelled", "ownedEnd", "investHide", "trace", "mailSeen", "months", "lastOn" }) do DB[k] = DB[k] or {} end
    ns.DB = DB
    ns.SetupUI(); ns.ReadyUI(); ns.ReadyMail()

    hook(C_AuctionHouse, "StartCommoditiesPurchase", function(id, qty) buying = { id = id, qty = qty } end)
    hook(C_AuctionHouse, "PostCommodity", notePost("commodity"))
    hook(C_AuctionHouse, "ConfirmPostCommodity", notePost("commodity"))
    hook(C_AuctionHouse, "PostItem", notePost("item"))
    if BuyMerchantItem then
        hooksecurefunc("BuyMerchantItem", function(index, qty)
            pcall(function()
                local m = C_MerchantFrame.GetItemInfo(index)
                local id, pack = GetMerchantItemID(index), math.max(1, num(m.stackCount))
                qty = num(qty) > 0 and num(qty) or pack
                if ns.Item(id) and num(m.price) > 0 then ns.Log("V", id, m.name, qty, math.floor(num(m.price) * qty / pack + .5)) end
            end)
        end)
    end
    hook(C_Container, "UseContainerItem", function(bag, slot)
        if not ns.atMerchant then return end
        local c = C_Container.GetContainerItemInfo(bag, slot)
        local name, _, _, _, _, _, _, _, _, _, price = C_Item.GetItemInfo(c.itemID)
        if num(price) > 0 then ns.Log("W", c.itemID, name, num(c.stackCount), num(price) * num(c.stackCount)) end
    end)
    ns.WatchTooltips()
    if TooltipDataProcessor then
        TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tip, data)
            local ok, id = pcall(function() return plain(data.id) end)
            if not ok or not id or not tip.AddDoubleLine or not DB.ui.tips then return end
            local d, who = ns.Item(id), {}
            for k, h in ipairs(ns.Holders(id)) do if k <= 5 then who[k] = h[1] .. " " .. h[2] end end
            if #who > 0 then tip:AddDoubleLine("Held by", table.concat(who, ", "), .56, .82, .68, 1, 1, 1) end
            local aim = ns.TargetLine(id)
            if aim then tip:AddDoubleLine("Your price target", aim, 1, .38, .38, 1, 1, 1) end
            local boe = (not d or d.min == 0) and ns.Boe and ns.Boe(id)          -- 212: gear worth 5g or more: price and when it's cheaper
            if boe then
                tip:AddLine(" ")
                tip:AddDoubleLine("|cffd8c98aMarket Trader|r", boe.low and ("cheapest %s"):format(ns.Money(boe.low)) or "none listed", 1, 1, 1, 1, 1, 1)
                tip:AddLine(ns.BoeAdvice(id), .8, .8, .8, true)
                return
            end
            if not d or d.min == 0 then return end
            tip:AddDoubleLine("Market Trader", d.signal, .56, .82, .68, 1, 1, 1)
            tip:AddDoubleLine("Cheapest / usual", ns.Money(d.min) .. " / " .. (d.usual > 0 and ns.Money(d.usual) or "?"), .7, .7, .7, 1, 1, 1)
            tip:AddDoubleLine("Sold in 24h / listed", d.sold .. " / " .. d.listed, .7, .7, .7, 1, 1, 1)
        end)
    end
end
function on.PLAYER_LOGIN()
    if C_Calendar and C_Calendar.OpenCalendar then pcall(C_Calendar.OpenCalendar) end
    if ns.ApplyTheme then pcall(ns.ApplyTheme) end
    pcall(ns.Tidy)
    local ok, removed = pcall(ns.RepairPurchases)
    if ok and num(removed) > 0 then C_Timer.After(8, function() ns.Say(("removed %d purchase and return lines that were one letter read again as you emptied it. Type /mkt repair undo to put them back."):format(removed)) end) end
    local ok2, again = pcall(ns.RepairLetters)
    if ok2 and num(again) > 0 then C_Timer.After(9, function() ns.Say(("removed %d purchase %s recorded twice from one letter. Type /mkt repair undo to put %s back."):format(again, again == 1 and "line" or "lines", again == 1 and "it" or "them")) end) end
    char = clean(UnitName("player"))
    ns.char, ns.loginAt, ns.toldAway = char, now(), nil
    local lastOn = DB.lastOn[char]
    ns.PlaceIcon(); pcall(ns.GatherSince); C_Timer.After(1, function() pcall(ns.AfterReload) end)
    C_Timer.After(6, function() if ns.NoteSupply then pcall(ns.NoteSupply) end end)          -- 222
    C_Timer.After(8, function()
        if MarketTrader_Data.ts ~= 0 then local ok, line = pcall(ns.LoginSummary, lastOn); if ok then ns.Say(line) end end
        ns.Snapshot(); ns.Gear(); ns.Tabs(); pcall(ns.Hold); pcall(ns.TellJobs); pcall(ns.TellNews); pcall(ns.TellCooldowns); pcall(ns.TellWatch); pcall(ns.ReadLegacy); pcall(ns.CheckTargets)
    end)
    if MarketTrader_Data.ts == 0 then ns.Say("no prices yet. Install the addon from your dashboard.") end
    local meta = C_AddOns and C_AddOns.GetAddOnMetadata
    local v = meta and plain(meta("MarketTrader", "Version"))
    if v and MarketTrader_Data.version and v ~= MarketTrader_Data.version then ns.Say(("version %s was installed while the game was running. Close the game completely and start it again."):format(MarketTrader_Data.version)) end
    local h = MarketTrader_Data.history
    if h and h[1] < h[2] then ns.Say(("older prices are still loading on your dashboard: %d of %d items so far. Run \"Update prices\" again later for better advice."):format(h[1], h[2])) end
end
function on.PLAYER_LOGOUT() ns.Snapshot(); pcall(ns.Gear); if char then DB.lastOn[char] = now() end end
function on.MAIL_INBOX_UPDATE()
    ns.ScanMail(); pcall(ns.ScanMailGoods)
    if ns.atMail and ns.AutoMailAgain then pcall(ns.AutoMailAgain) end
    if ns.atMail and not ns.toldAway then ns.toldAway = true; pcall(ns.TellAway, ns.loginAt) end      -- once the sale letters are read
    if ns.Watching() then ns.RefreshSoon() end
end
function on.MAIL_SEND_SUCCESS() ns.MailSent(true) end
function on.MAIL_FAILED() ns.MailSent(false) end
function on.MAIL_CLOSED() ns.atMail = false; ns.Snapshot(); pcall(ns.CloseMail) end
function on.MERCHANT_SHOW() ns.atMerchant = true; pcall(ns.ReadVendor); pcall(ns.ShowJunkButton); ns.Refresh() end
function on.MERCHANT_UPDATE() if ns.atMerchant then pcall(ns.ReadVendor); ns.JunkSoon() end end
function on.MERCHANT_CLOSED() ns.atMerchant = false; pcall(ns.HideJunkButton); ns.Snapshot() end
function on.AUCTION_HOUSE_SHOW()
    ns.atAuctionHouse, ns.toldUndercut = true, false
    pcall(ns.TellWatch, true)
    C_Timer.After(.1, function() if ns.atAuctionHouse then ns.AutoSide() end end)
    C_Timer.After(2, function() if ns.atAuctionHouse then pcall(C_AuctionHouse.QueryOwnedAuctions, {}); pcall(ns.Hold); pcall(ns.ArriveAt, "auction"); pcall(ns.PrepareNext) end end)
end
function on.AUCTION_HOUSE_CLOSED() ns.atAuctionHouse = false; ns.DealClosed(); checking, cancelling, ns.ids, ns.sale = nil, nil, nil, nil; ns.ScanClosed(); ns.Snapshot(); ns.CloseSide() end
-- 157: learn how much reputation a Darkmoon turn-in gives
function on.UPDATE_FACTION() if ns.WatchDarkmoon then pcall(ns.WatchDarkmoon) end; if ns.NoteSupply then pcall(ns.NoteSupply) end end
function on.CURRENCY_DISPLAY_UPDATE() if ns.WatchDarkmoon then pcall(ns.WatchDarkmoon) end; if ns.NoteSupply then pcall(ns.NoteSupply) end end
function on.QUEST_TURNED_IN(id) if ns.SupplyQuestDone then pcall(ns.SupplyQuestDone, id) end end          -- 222: camp quests and writs
function on.MODIFIER_STATE_CHANGED() if ns.TipShift then ns.TipShift() end end
function on.GLOBAL_MOUSE_DOWN() if ns.ClickedSomewhere then pcall(ns.ClickedSomewhere) end end
function on.PLAYER_REGEN_DISABLED() ns.Combat(true) end
function on.PLAYER_REGEN_ENABLED() ns.Combat(false) end
function on.DISPLAY_SIZE_CHANGED() if DB then ns.ApplyUI() end end
function on.UI_SCALE_CHANGED() if DB then ns.ApplyUI() end end
function on.MAIL_SHOW()
    ns.atMail, ns.mailRaised = true, nil; ns.InboxFetched(); ns.Remind(); pcall(ns.AutoMail)
    if type(DB.mailSeen) ~= "table" then DB.mailSeen = {} end
    DB.mailSeen[char or "?"] = now()                                        -- for Today: what has ended since
    C_Timer.After(2, function()
        if not ns.atMail then return end
        pcall(ns.Hold); pcall(ns.ArriveAt, "mail"); pcall(ns.MailExpiry)
        ns.Refresh()
    end)
end
function on.BANKFRAME_OPENED()
    ns.atBank = true
    C_Timer.After(.5, function() pcall(ns.ScanBank); pcall(ns.Hold); pcall(ns.ArriveAt, "bank"); ns.BankOpened(); ns.Refresh() end)
    ns.Remind()
end
function on.BANKFRAME_CLOSED() ns.atBank = false; ns.Snapshot() end
-- Spell events can carry hidden values during fights, so read them carefully.
local function spell(fn) return function(unit, _, id) if plain(unit) == "player" then pcall(fn, plain(id)) end end end
on.UNIT_SPELLCAST_START = spell(function(id) ns.DisenchantStart(id) end)
on.UNIT_SPELLCAST_SUCCEEDED = spell(function(id) ns.DisenchantDone(id); ns.Crafted(id); ns.Grown(id); ns.CooldownCast(id) end)
on.UNIT_SPELLCAST_INTERRUPTED = spell(function(id) ns.DisenchantStop(id); ns.GatherStop() end)
function on.UNIT_SPELLCAST_SENT(unit, target, _, id) if plain(unit) == "player" then pcall(ns.GatherStart, plain(target), plain(id)) end end
function on.LOOT_READY() pcall(ns.GatherLoot) end
on.LOOT_OPENED = on.LOOT_READY
function on.TRAIT_CONFIG_UPDATED() ns.HarvestChanged(); ns.LegacyChanged(); pcall(ns.ReadLegacy) end
on.TRAIT_CONFIG_LIST_UPDATED = on.TRAIT_CONFIG_UPDATED
function on.LOOT_CLOSED() C_Timer.After(.5, function() pcall(ns.DisenchantCheck) end) end
local redraw
function ns.RefreshSoon()
    if redraw then return end
    redraw = true
    C_Timer.After(.3, function() redraw = false; ns.Refresh() end)
end
function on.BAG_UPDATE_DELAYED()                         -- keep the Sell page in step with your bags
    pcall(ns.DisenchantCheck)
    if ns.atBank then pcall(ns.ScanBank) end
    if ns.atAuctionHouse and ns.CheckSaleStillHere then pcall(ns.CheckSaleStillHere) end
    if ns.atMerchant then ns.JunkSoon() end
    if ns.DrawProfPanel then pcall(ns.DrawProfPanel) end
    if ns.Watching() then ns.RefreshSoon() end
end
function on.SKILL_LINES_CHANGED() if ns.char then pcall(ns.ReadProfessions) end end
local reading
local function readSoon()                                -- the window fills in over a moment, and announces it several times
    if reading then return end
    reading = true
    C_Timer.After(.6, function() reading = false; pcall(ns.ReadRecipes); if ns.ProfWindowReady then pcall(ns.ProfWindowReady) end; if ns.ShowProfPanel then pcall(ns.ShowProfPanel) end end)
end
on.TRADE_SKILL_SHOW, on.TRADE_SKILL_LIST_UPDATE, on.NEW_RECIPE_LEARNED = readSoon, readSoon, readSoon
function on.TRADE_SKILL_CLOSE() if ns.HideProfPanel then pcall(ns.HideProfPanel) end end
function on.OWNED_AUCTIONS_UPDATED()
    ns.ReadOwned(); pcall(ns.Hold); ns.TellUndercut()
    local left = {}                                          -- what is still up, for the batches you listed
    for _, o in ipairs(C_AuctionHouse.GetOwnedAuctions() or {}) do
        local id = plain(o.itemKey and o.itemKey.itemID)
        if id and o.status ~= (Enum.AuctionStatus and Enum.AuctionStatus.Sold or 1) then left[id] = (left[id] or 0) + num(o.quantity) end
    end
    for id, b in pairs(DB.lots) do if b.who == char and not left[id] then left[id] = 0 end end
    pcall(ns.OwnedNow, left)
    if ns.Refresh then ns.Refresh() end
end
function on.CHAT_MSG_SYSTEM(msg) pcall(ns.SoldMessage, msg); pcall(ns.WonMessage, msg) end
-- "You won an auction for [Elemental Fire]x65 for 14g 28s 99c": the true amount and total, however you bought it.
function ns.WonMessage(msg)
    if type(msg) ~= "string" then return end
    local s = msg:gsub("|T[^|]*[Gg]old[^|]*|t", "g"):gsub("|T[^|]*[Ss]ilver[^|]*|t", "s"):gsub("|T[^|]*[Cc]opper[^|]*|t", "c"):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
    s = s:gsub("|H.-|h(.-)|h", "%1")
    local name, qty, money = s:match("^You won an auction for %[?([^%]]-)%]?%s*x(%d+) for (.+)$")
    if not name then name, money = s:match("^You won an auction for %[?([^%]]-)%]? for (.+)$"); qty = 1 end
    if not name then return end
    local paid = ns.ParseMoney and ns.ParseMoney((money:gsub("%.$", "")))
    local id = ns.IdFromName(clean(name))
    qty = num(tonumber(qty))
    if not paid or not id or qty < 1 then return end
    for _, b in ipairs(DB.transit) do                          -- already noted from the purchase itself: the chat has what was charged
        if b.id == id and b.char == char and b.qty == qty and now() - num(b.at) < 120 then b.paid, b.chat = paid, true; return end
    end
    local i = ns.IntentFor(id)
    DB.transit[#DB.transit + 1] = { id = id, qty = qty, paid = paid, strat = i and i.kind or ns.Strategy(id), sell = i and i.sell, by = i and i.by, plan = i and i.at and 1 or 0, char = char, at = now(), chat = true }
end

-- Before 1.23 a letter could be recorded again each time a stack was taken out of it (65, then 45, 25 and 5 left), and the 1.22
-- repair then shared the price over all of those. Once: put back what 1.22 changed, then keep only the first reading of each
-- letter, the same item at the same price within 15 minutes with fewer left each time. /mkt repair undo puts it all back.
local function firstReadings(lines, kind, priced)
    local open, drop = {}, {}
    for k, line in ipairs(lines) do
        local f = { strsplit("|", line) }
        if f[1] == kind then
            local key = f[3] .. "|" .. f[4] .. (priced and "|" .. tostring(f[7]) or "")
            local ts, n = num(tonumber(f[2])), num(tonumber(f[6]))
            local g = open[key]
            if g and ts - g.last <= 900 and n < g.n then drop[k] = true; g.n, g.last = n, ts
            else open[key] = { n = n, last = ts } end
        end
    end
    return drop
end
function ns.RepairPurchases()
    if DB.repaired123 then return 0, 0 end
    DB.repaired123 = true
    local before = {}
    for k, line in ipairs(DB.log) do before[k] = line end
    local put = 0
    for _, x in ipairs(DB.repairBackup or {}) do                 -- 1.22's changes, back as they were
        if DB.log[x[1]] and DB.log[x[1]]:sub(1, 2) == "B|" then DB.log[x[1]] = x[2]; put = put + 1 end
    end
    local dropB, dropX = firstReadings(DB.log, "B", true), firstReadings(DB.log, "X", false)
    local keep, removed = {}, 0
    for k, line in ipairs(DB.log) do if dropB[k] or dropX[k] then removed = removed + 1 else keep[#keep + 1] = line end end
    if put == 0 and removed == 0 then return 0, 0 end
    DB.log = keep
    DB.repairBefore = before
    DB.repairBackup = nil
    return removed, put
end
-- 95. Before 1.27 a letter read again a minute or more later, while the mailbox stayed open, could be recorded again, at the
-- whole letter's price for what was left in it. Once: drop a purchase line that repeats an earlier one from another reading
-- (same character, item and price paid, within 15 minutes, no more goods). Two purchases read together are kept (#2 lines).
function ns.RepairLetters()
    if DB.repaired127 then return 0 end
    DB.repaired127 = true
    local first, drop = {}, {}
    for k, line in ipairs(DB.log) do
        local f = { strsplit("|", line) }
        if f[1] == "B" then
            local key = table.concat({ f[3] or "", f[4] or "", f[7] or "" }, "|")
            local ts, n = num(tonumber(f[2])), num(tonumber(f[6]))
            local list = first[key] or {}; first[key] = list
            for _, e in ipairs(list) do
                if ts > e.ts and ts - e.ts <= 900 and n <= e.n then drop[k] = true; break end
            end
            list[#list + 1] = { ts = ts, n = n }
        end
    end
    local keep, removed = {}, 0
    for k, line in ipairs(DB.log) do if drop[k] then removed = removed + 1 else keep[#keep + 1] = line end end
    if removed == 0 then return 0 end
    local before = {}
    for k, line in ipairs(DB.log) do before[k] = line end
    DB.letterBefore, DB.log = before, keep
    return removed
end
function ns.UndoLetterRepair()
    local b = DB.letterBefore
    if not b then return nil end
    local last = 0
    for _, line in ipairs(b) do last = math.max(last, num(tonumber(line:match("^%a|(%d+)")))) end
    for _, line in ipairs(DB.log) do if num(tonumber(line:match("^%a|(%d+)"))) > last then b[#b + 1] = line end end
    DB.log, DB.letterBefore = b, nil
    return "Put back the purchase lines the 1.27 repair removed."
end
function ns.UndoRepair()
    if DB.letterBefore then return ns.UndoLetterRepair() end
    local b = DB.repairBefore
    if not b then return "There's nothing to undo." end
    local last = 0
    for _, line in ipairs(b) do last = math.max(last, num(tonumber(line:match("^%a|(%d+)")))) end
    for _, line in ipairs(DB.log) do if num(tonumber(line:match("^%a|(%d+)"))) > last then b[#b + 1] = line end end   -- anything recorded since stays
    DB.log, DB.repairBefore = b, nil
    return "Put your purchase records back as they were before the repair."
end
function on.AUCTION_CANCELED(id)
    if cancelling and (num(id) == 0 or num(id) == cancelling.id) then
        for _, t in pairs(ns.ids or {}) do for k = #t, 1, -1 do if t[k][1] == cancelling.id then table.remove(t, k) end end end
        cancelling.say(cancelling.text); cancelling = nil
    end
    C_Timer.After(1, function() if ns.atAuctionHouse then pcall(C_AuctionHouse.QueryOwnedAuctions, {}) end end)
end
function on.UI_ERROR_MESSAGE(_, message)                     -- the game's red messages: a listing it refused says why here
    if posting or (ns.sale and (ns.sale.stage == "posting" or ns.sale.stage == "confirm")) then
        ns.Trace("error", message)
        if ns.sale and ns.sale.stage == "posting" then posting = nil; ns.PostFailed(message) end
    end
end
function on.AUCTION_HOUSE_THROTTLED_SYSTEM_READY() pump() end
function on.AUCTION_HOUSE_SHOW_ERROR()
    ns.Trace("error", "auction house error")
    posting = nil; ns.PostFailed()
    if cancelling then cancelling.say("The game refused to cancel that one. Nothing was changed."); cancelling = nil end
end
function on.COMMODITY_PRICE_UPDATED(_, total) if buying then buying.paid = num(total) end; ns.DealPrice(total) end
function on.COMMODITY_PURCHASE_FAILED() buying = nil; ns.DealDone(false) end
function on.COMMODITY_PRICE_UNAVAILABLE() buying = nil; ns.DealDone(false) end
function on.COMMODITY_PURCHASE_SUCCEEDED()
    if buying and type(DB.amount) == "table" then                               -- 216: a buy that's done goes back to the recommendation
        for k in pairs(DB.amount) do if tostring(k):match(":" .. buying.id .. "$") then DB.amount[k] = nil end end
    end
    if buying and ns.pendingIntent and ns.pendingIntent[buying.id] then         -- 180: the plan counts once the purchase has gone through
        DB.intent[buying.id] = ns.pendingIntent[buying.id]; DB.intent[buying.id].at = now(); ns.pendingIntent[buying.id] = nil
    end
    if buying and buying.paid then
        local i = ns.IntentFor(buying.id)
        DB.transit[#DB.transit + 1] = { id = buying.id, qty = buying.qty, paid = buying.paid, strat = i and i.kind or ns.Strategy(buying.id), sell = i and i.sell, by = i and i.by, plan = i and i.at and 1 or 0, char = char, at = now() }
    end
    buying = nil
    ns.DealDone(true)
    if ns.Watching() then ns.RefreshSoon() end
end
function on.AUCTION_HOUSE_AUCTION_CREATED()
    ns.Trace("listed", posting and (ns.GoodName(posting.id) .. " x" .. posting.qty) or "")
    if posting and now() - posting.at < 60 then
        local d = ns.Item(posting.id)
        ns.Log("P", posting.id, d and d.name or "", posting.qty, posting.unit, posting.deposit)
        ns.Posted(posting.id); ns.JobListed(posting.id, posting.qty)
    end
    posting = nil
end
on.COMMODITY_SEARCH_RESULTS_UPDATED = answered
function on.AUCTION_HOUSE_BROWSE_RESULTS_UPDATED() ns.BrowseAnswer() end
function on.AUCTION_HOUSE_BROWSE_RESULTS_ADDED() ns.BrowseAnswer() end
function on.AUCTION_HOUSE_BROWSE_FAILURE() ns.BrowseFailed() end

local f = CreateFrame("Frame")
-- 213: an item the game has just loaded: redraw, so its name shows (once a second at most)
local nameWait
function on.GET_ITEM_INFO_RECEIVED()
    if nameWait then return end
    nameWait = true
    C_Timer.After(1, function() nameWait = nil; if ns.Refresh then pcall(ns.Refresh) end end)
end
-- 173: the in-game calendar confirms the event list (the game loads it after you ask once)
function on.CALENDAR_UPDATE_EVENT_LIST() if ns.ReadCalendar then ns.ReadCalendar() end end
for e in pairs(on) do pcall(f.RegisterEvent, f, e) end              -- an event this client lacks is skipped, not an error
f:SetScript("OnEvent", function(_, e, ...) on[e](...) end)
