-- The Trades page: buy-and-hold trades for a day, 3 days and a week, with your filters, playtimes and the steps for each trade.
local _, ns = ...
local num = ns.num
ns.PERIOD = { Daily = 1, ["3 days"] = 3, Weekly = 7 }
ns.SORTS = { { "Best expected profit a day", "expDay" }, { "Best return on gold", "ret" }, { "Most profit a day", "perDay" }, { "Most gold an hour (crafts)", "hour" }, { "Most profit in all", "profit" }, { "Most profit each", "each" }, { "Cheapest first", "price" }, { "Sold in time most often", "hit" } }

local function cut() return 1 - (MarketTrader_Data.cut or 5) / 100 end
-- Where it sells in good numbers: { from, to, sold a day, sold a day at the top price }.
function ns.Band(id) return MarketTrader_Data.band and MarketTrader_Data.band[id] end
local function aDay(n) return n >= 10 and math.floor(n + .5) or math.floor(n * 10 + .5) / 10 end
function ns.BandText(id)
    local b = ns.Band(id)
    if not b then return end
    if b[1] == b[2] then return ("Sells well at about %s (%s a day)."):format(ns.Money(b[1]), aDay(b[3])) end
    return ("Sells well from %s (%s a day) to %s (%s a day)."):format(ns.Money(b[1]), aDay(b[3]), ns.Money(b[2]), aDay(b[4]))
end

-- For goods you already own: if the tabs expect a clearly better price soon, it's worth waiting for. Returns a reason, or nil.
function ns.Later(id, price)
    local h = MarketTrader_Data.hold and MarketTrader_Data.hold[id]
    local function say(to, days) return ("It usually reaches %s within %s, so waiting should pay."):format(ns.Money(to), days == 1 and "a day" or days == 3 and "3 days" or "a week") end
    if h and price > 0 and h[1] >= price * 1.08 then return say(h[1], h[2]) end
    for _, c in ipairs(MarketTrader_Data.timed or {}) do                        -- shortest period first
        if c[2] == id and price > 0 and c[5] >= price * 1.08 then return say(c[5], c[1]) end
    end
end

-- Works up from the cheapest listing: how many you can get at or under the limit, and what they cost.
local function buy(id, limit, most)
    local got, cost = 0, 0
    for _, l in ipairs((ns.Book(id))) do
        if l[1] > limit or got >= most then break end
        local n = math.min(l[2], most - got)
        got, cost = got + n, cost + n * l[1]
    end
    return got, cost
end

-- Gold you can use: what this character carries, less 2g kept back.
---------------------------------------------------------------------------------------------------
-- Your thresholds (Settings > Thresholds). The tracker sends looser suggestions too, and these decide what you see.
-- { key, group, label, default, min, max, step, kind }  kinds: money (copper), pct, n
local THRESH = {
    { "craftHour", "Crafting", "Gold an hour of crafting, at least", 200000, 0, 5000000, 10000, "money" },
    { "craftMargin", "Crafting", "Margin after the cut, at least", 10, 0, 100, 1, "pct" },
    { "craftChance", "Crafting", "Chance of selling in time, at least", 70, 50, 95, 5, "pct" },
    { "coolChance", "Crafting", "Cooldown crafts: chance within a day, at least", 60, 50, 95, 5, "pct" },
    { "craftLeast", "Crafting", "Total profit, at least", 5000, 1000, 1000000, 1000, "money" },
    { "timeValue", "Crafting", "Value my time at, an hour", 400000, 0, 100000000, 10000, "money", tick = "timeOn" },
    { "chance", "Trades", "Chance of selling in time, at least", 70, 50, 95, 5, "pct" },
    { "least", "Trades", "Profit per trade, at least", 3000, 1000, 1000000, 1000, "money" },
    { "deal", "Trades", "Deals: under the usual price by at least", 15, 15, 60, 1, "pct" },
    { "busy", "Sales needed", "Goods under 20s: sold a day, at least", 50, 50, 5000, 10, "n" },
    { "slow", "Sales needed", "Goods 20s or more: sold a day, at least", 10, 10, 1000, 1, "n" },
    { "hold", "Listing", "Hold when the price is under its usual by", 10, 3, 50, 1, "pct" },
    { "quick", "Listing", "Quick profit: margin at least", 5, 0, 50, 1, "pct" },
    { "maxSpend", "Gold", "Most to spend on one item", 500000, 10000, 100000000, 10000, "money" },
    { "keep", "Gold", "Gold kept back", 20000, 0, 10000000, 10000, "money" },
    { "share", "Gold", "Share of your gold for one item", 25, 5, 100, 5, "pct" },
    { "weekGap", "Timing", "Name a weekday when it's cheaper or dearer by", 8, 3, 30, 1, "pct" },
    { "weekHeld", "Timing", "...and that held in this many of the last 4 weeks", 3, 2, 4, 1, "n" },
    { "hourGap", "Timing", "Name the hours when they're better by", 5, 2, 30, 1, "pct" },
}
ns.THRESH = THRESH
local DEFAULT = {}
for _, t in ipairs(THRESH) do DEFAULT[t[1]] = t end
-- The lowest the tracker sends: you can't go below what it filtered with.
local function floorOf(k)
    local r = MarketTrader_Data.rules or {}
    if k == "deal" then return num(r.deal) > 0 and r.deal or 15 end
    if k == "busy" then return num(r.busy) > 0 and r.busy or 50 end
    if k == "slow" then return num(r.slow) > 0 and r.slow or 10 end
    return DEFAULT[k][5]
end
function ns.ThreshMin(k) return floorOf(k) end
function ns.T(k)
    local t, v = DEFAULT[k], ns.DB.thr and ns.DB.thr[k]
    if v == nil then v = t[4] end
    return math.max(floorOf(k), math.min(t[6], v))
end
function ns.SetT(k, v)
    if type(ns.DB.thr) ~= "table" then ns.DB.thr = {} end
    if v == nil then ns.DB.thr[k] = nil; return end
    local t = DEFAULT[k]
    ns.DB.thr[k] = math.max(floorOf(k), math.min(t[6], v))
end
function ns.ThreshDefault(k) return DEFAULT[k][4] end
-- Presets: Careful asks for surer, bigger wins; Bold takes thinner, riskier ones. Balanced is the standard settings.
-- Your time value is left as it is.
ns.PRESETS = {
    careful = { craftHour = 300000, craftMargin = 20, craftChance = 80, coolChance = 75, craftLeast = 10000, chance = 80, least = 5000, deal = 20, busy = 150, slow = 15, hold = 15, quick = 8, maxSpend = 250000, keep = 50000, share = 15, sure = 95 },
    balanced = { sure = 90 },
    bold = { craftHour = 100000, craftMargin = 5, craftChance = 60, coolChance = 50, craftLeast = 2500, chance = 60, least = 1500, deal = 15, busy = 100, slow = 10, hold = 5, quick = 3, maxSpend = 1000000, keep = 10000, share = 40, sure = 80 },
}
function ns.ApplyPreset(name)
    local p = ns.PRESETS[name]
    if not p then return end
    for _, t in ipairs(THRESH) do if t[1] ~= "timeValue" then ns.SetT(t[1], p[t[1]]) end end
    ns.DB.ui.sure = p.sure or 90
    return ("%s settings in use."):format(name:sub(1, 1):upper() .. name:sub(2))
end
-- Which preset the settings match now, if any.
function ns.PresetOf()
    for name, p in pairs(ns.PRESETS) do
        local same = (ns.DB.ui.sure or 90) == (p.sure or 90)
        for _, t in ipairs(THRESH) do
            if t[1] ~= "timeValue" then
                local want = p[t[1]] or t[4]
                want = math.max(floorOf(t[1]), math.min(t[6], want))
                if ns.T(t[1]) ~= want then same = false end
            end
        end
        if same then return name end
    end
end
function ns.Raised(k) return ns.T(k) > floorOf(k) end
-- Sells enough a day for its price? The tracker already checked its own minimum, so this only bites when you've raised yours.
function ns.SellsEnough(id, price)
    local d = ns.Item(id)
    if not (ns.Raised("busy") or ns.Raised("slow")) or not d or not d.rate then return true end
    local cheap = num(MarketTrader_Data.rules and MarketTrader_Data.rules.cheap); if cheap == 0 then cheap = 2000 end
    return d.rate >= (num(price) < cheap and ns.T("busy") or ns.T("slow"))
end

-- How long a craft takes: its cast time, read from the profession window, or an estimate until then.
ns.CAST_GUESS = 5
function ns.CastTime(id) local s = ns.DB.cast and ns.DB.cast[id]; return s and s > 0 and s or ns.CAST_GUESS, s ~= nil and s > 0 end
-- Your time, when you've ticked "Value my time": copper per second of crafting, else 0.
function ns.TimeValue() return ns.DB.thr and ns.DB.thr.timeOn and ns.T("timeValue") / 3600 or 0 end
-- Gold an hour of crafting: profit per item x items per craft, over the seconds a craft takes.
function ns.PerHour(id, eachProfit, makes)
    local secs = ns.CastTime(id)
    return num(eachProfit) * math.max(1, num(makes)) / math.max(.5, secs) * 3600
end

function ns.Spendable() return math.max(0, (GetMoney and num(GetMoney()) or 0) - ns.T("keep")) end
-- What n cost, cheapest first. Past the last listing, the dearest price is assumed.
function ns.CostOf(id, n)
    local got, cost, top = 0, 0, 0
    for _, l in ipairs((ns.Book(id))) do
        if got >= n then break end
        local k = math.min(l[2], n - got)
        got, cost, top = got + k, cost + k * l[1], l[1]
    end
    if got < n then cost = cost + (n - got) * (top > 0 and top or num(ns.Item(id) and ns.Item(id).min)) end
    return cost
end
-- The most you can buy with gold.
function ns.MostFor(id, gold)
    local got, left = 0, gold
    if not (ns.Book(id))[1] then local d = ns.Item(id); return d and d.min > 0 and math.floor(gold / d.min) or 0 end
    for _, l in ipairs((ns.Book(id))) do
        local k = math.min(l[2], math.floor(left / l[1]))
        got, left = got + k, left - k * l[1]
        if k < l[2] then return got end
    end
    return got
end
-- Buying n of a suggestion: { n, cost, price = each, intime, extra, value, profit }. Up to x.cap should sell in time at x.sell;
-- any more are counted at what they'd fetch today, since they may not sell in time.
function ns.Expect(x, n)
    n = math.max(0, math.floor(num(n)))
    local d = ns.Item(x.id)
    local after = x.vendor and x.sell or x.sell * cut() - (x.allow or (d and d.pays or 0) * num(MarketTrader_Data.rules and MarketTrader_Data.rules.fee))
    local cost = n > 0 and ns.CostOf(x.id, n) or 0
    local intime = math.min(n, x.cap or n)
    local extra = n - intime
    local value = intime * after + extra * num(d and d.min) * cut()
    return { n = n, cost = cost, price = n > 0 and cost / n or 0, intime = intime, extra = extra, value = value, profit = value - cost }
end
-- Your amount for a row: what you typed, kept within your gold, or the suggestion.
function ns.Amount(key, x)
    local most = ns.MostFor(x.id, ns.Spendable())
    local typed = ns.DB.amount[key]
    if typed then return math.min(typed, most), typed > most end
    return math.min(x.units, most), false
end
function ns.SetAmount(key, n) ns.DB.amount[key] = n and math.max(0, math.floor(n)) or nil end

-- Remembers what you meant to do with something, so a purchase can be followed as an investment.
-- 180: a Buy click only holds the plan; it's recorded when the purchase goes through, so a refused Buy never makes a later
-- hand purchase count as on plan.
ns.pendingIntent = {}
function ns.Intend(id, kind, sell, days)
    ns.pendingIntent[id] = { kind = kind, sell = math.floor(num(sell) + .5), by = ns.now() + math.floor((days or 3) * 86400), at = ns.now() }
end
function ns.IntentFor(id)
    local i = ns.DB.intent[id]
    if i and ns.now() - i.at < 2 * 86400 then return i end
    local best
    for _, c in ipairs(MarketTrader_Data.timed or {}) do if c[2] == id and (not best or c[1] < best[1]) then best = c end end
    if best then return { kind = "timed" .. best[1], sell = best[5], by = ns.now() + best[1] * 86400 } end
end

-- filters: { low, high = price of one, each, total = least profit, sort }. Returns the list and how many there were before your filters.
-- Expected profit, allowing for the chance it doesn't sell in time (a miss costs about 15% of what you spent, as the tracker
-- reckons): in all, a day, and as a share of the gold it ties up.
function ns.Expected(odds, profit, spend, days)
    local p = math.max(0, math.min(1, num(odds) / 100))
    local e = p * num(profit) - (1 - p) * .15 * num(spend)
    return e, e / math.max(1, num(days)), num(spend) > 0 and e / spend * 100 or 0
end
-- The three best by expected profit a day get a star.
ns.STAR = "|TInterface\\TargetingFrame\\UI-RaidTargetingIcon_1:0|t"
function ns.MarkBest(list)
    local order = {}
    for _, x in ipairs(list) do x.best = nil; if num(x.expDay) > 0 then order[#order + 1] = x end end
    table.sort(order, function(a, b) return a.expDay > b.expDay end)
    for k = 1, math.min(3, #order) do order[k].best = true end
end

function ns.Timed(days, f)
    local out, all = {}, 0
    local gold = GetMoney and num(GetMoney()) or 0
    f = f or {}
    for _, c in ipairs(MarketTrader_Data.timed or {}) do
        -- 154: only trades the honest practice record says have paid (c[11]: 1 proven, 0 losing or paused, 2 no record yet), unless you ask for the rest
        local proven = c[11]
        if c[1] == days and (proven == nil or proven == 1 or proven == 3 or ns.DB.ui.unproven) then
            local id, d, most = c[2], ns.Item(c[2]), c[6]
            local first, cap = (ns.Book(id))[1], c[6]
            if ns.DB.ui.fit and first then most = math.min(most, math.floor(gold * ns.T("share") / 100 / first[1])) end
            if first then most = math.min(most, math.max(1, math.floor(ns.T("maxSpend") / first[1]))) end
            local n, cost = 0, 0
            if most > 0 then n, cost = buy(id, c[3], most) end
            local allow = c[9] or (d and d.pays or 0) * num(MarketTrader_Data.rules and MarketTrader_Data.rules.fee)     -- deposits likely lost on listings that expire first
            local after = c[5] * cut() - allow
            local each = n > 0 and after - cost / n or 0
            local strict = c[10] ~= nil                                   -- newer data carries the marked-down chance; older data was already filtered
            if each > 0 and (not strict or (c[10] >= ns.T("chance") and each * n >= ns.T("least"))) and ns.SellsEnough(id, c[5]) then
                all = all + 1
                local r = { id = id, name = ns.GoodName(id), days = days, limit = c[3], price = cost / n, sell = c[5], units = n, each = each, profit = each * n, hit = c[10] or c[7], seen = c[7], falling = c[8] == 1, cap = cap, key = days .. ":" .. id, allow = allow, proven = proven, whyProven = c[12] }
                local amount, over = ns.Amount(r.key, r)
                if amount ~= n or ns.DB.amount[r.key] then
                    local e = ns.Expect(r, amount)
                    r.units, r.price, r.profit, r.over, r.intime = amount, e.price, e.profit, over, e.intime
                    r.each = amount > 0 and e.profit / amount or 0
                end
                if (not f.low or r.price >= f.low) and (not f.high or r.price <= f.high) and (not f.each or each >= f.each) and (not f.total or r.profit >= f.total) then out[#out + 1] = r end
            end
        end
    end
    local by, up = f.sort or "profit", f.sort == "price"
    table.sort(out, function(a, b)
        if a[by] ~= b[by] then if up then return a[by] < b[by] end return a[by] > b[by] end
        if a.profit ~= b.profit then return a.profit > b.profit end
        return a.id < b.id
    end)
    return out, all
end

---------------------------------------------------------------------------------------------------
-- The bank: choose how many to take out, and they move to your bags when you open it.

local B = Enum.BagIndex or {}
local OWN, SHARED = { B.CharacterBankTab_1 or 6, B.CharacterBankTab_9 or 14 }, { B.AccountBankTab_1 or 15, B.AccountBankTab_9 or 23 }
local function pulls() ns.DB.pull[ns.char or "?"] = ns.DB.pull[ns.char or "?"] or {}; return ns.DB.pull[ns.char or "?"] end
-- Where there is room: only ordinary bags, as special ones don't take everything.
local function ordinary()
    local out = {}
    for bag = 0, 4 do
        local free, family = C_Container.GetContainerNumFreeSlots(bag)
        if num(C_Container.GetContainerNumSlots(bag)) > 0 and num(family) == 0 then out[#out + 1] = { bag, num(free) } end
    end
    return out
end
local function stackOf(id) return num((select(8, C_Item.GetItemInfo(id)))) end
local function each(first, last, id, fn)
    for bag = first, last do
        for slot = 1, num(C_Container.GetContainerNumSlots(bag)) do
            local c = C_Container.GetContainerItemInfo(bag, slot)
            if c and c.itemID == id then if fn(bag, slot, math.max(1, num(c.stackCount)), c) then return true end end
        end
    end
end
local function inBags(id) local n = 0; each(0, 5, id, function(_, _, k) n = n + k end); return n end

function ns.InBank(id)
    local x = ns.AllStock()[id]
    local own, shared = x and x.who[ns.char], x and x.who["Shared bank"]
    return (own and own[2] or 0) + (shared and shared[2] or 0)
end
function ns.Pulling(id) return pulls()[id] or 0 end
function ns.Pull(id, n)
    n = math.max(0, math.min(math.floor(num(n)), ns.InBank(id)))
    pulls()[id] = n > 0 and n or nil
    return n
end
function ns.ClearPulls() ns.DB.pull[ns.char or "?"] = {} end

-- How many goods are chosen, the bag slots they need and the slots that are free.
function ns.PullNeeds()
    local kinds, need, free = 0, 0, 0
    local bags = ordinary()
    for _, b in ipairs(bags) do free = free + b[2] end
    for id, n in pairs(pulls()) do
        n = math.min(n, ns.InBank(id))
        if n > 0 then
            kinds = kinds + 1
            local stack, room = stackOf(id), 0
            if stack < 1 then stack = 20 end                        -- the game hasn't loaded this item yet
            for _, b in ipairs(bags) do each(b[1], b[1], id, function(_, _, k) room = room + math.max(0, stack - k) end) end
            need = need + math.ceil(math.max(0, n - room) / stack)
        end
    end
    return kinds, need, free
end

-- What is in this character's bank and the shared one, with the best moments to sell first.
function ns.BankList()
    local out = {}
    for id, x in pairs(ns.AllStock()) do
        local n = ns.InBank(id)
        if n > 0 then
            local d, own = ns.Item(id), x.who[ns.char] or { 0, 0, 0, 0 }
            local r = { id = id, name = x.name ~= "" and x.name or ns.NameOf(id), bank = n, take = ns.Pulling(id), state = 9, why = "No market price for this one.", worth = 0, suggest = 0 }
            local plan = d and d.signal ~= "Vendor" and ns.PlanPrice(id)
            if plan then
                r.price, r.worth = plan.price, plan.price * n
                r.state, r.why = ns.Advice(d, plan.base)
                if plan.wait then r.state, r.why = 4, plan.why end
                local later = r.state == 1 and ns.Later(id, plan.base)
                if later then r.state, r.why = 3, later end
                -- Only the next batch to list: the cautious one, or the size you chose before, less what is in your bags or already up.
                local lp, lwhy = ns.ListPlan(id, plan.price, n + own[1], ns.PaidEach(id, n + own[1]) or ns.MadeCost(id))
                local most = ns.DB.batch[id] or lp and lp.batch or 0
                if plan.most then most = math.min(most, plan.most) end
                r.suggest = math.max(0, math.min(n, most - own[1] - own[4]))
                if r.state == 1 and not lp then r.state, r.why, r.suggest = 4, lwhy, 0 end
                local vc = ns.VendorCheck(id, n, plan.price, lp)
                if vc.vendor then r.state, r.why, r.suggest = 6, vc.why, 0 elseif vc.safer then r.why = vc.why .. " " .. r.why end
                if ns.Skipped(id) and r.suggest > 0 then r.suggest, r.why = 0, "Skipped in the Sell page until you log out or /reload. " .. r.why end
            end
            out[#out + 1] = r
        end
    end
    table.sort(out, function(a, b) if a.state ~= b.state then return a.state < b.state end if a.worth ~= b.worth then return a.worth > b.worth end return a.id < b.id end)
    return out
end

-- Moves the chosen goods, one stack at a time, and waits for the game to confirm each one. It stops if you run out of room.
local taking
function ns.TakeOut(say)
    if taking then return end
    if not ns.atBank then return say("Open your bank first.") end
    if InCombatLockdown() or CursorHasItem() then return say("Finish what you're doing first, then open the bank again.") end
    local goal, start, order = {}, {}, {}
    for id, n in pairs(pulls()) do
        local there = 0
        for _, t in ipairs({ OWN, SHARED }) do each(t[1], t[2], id, function(_, _, k) there = there + k end) end
        n = math.min(n, there)
        if n > 0 then start[id] = inBags(id); goal[id] = start[id] + n; order[#order + 1] = id else pulls()[id] = nil end
    end
    table.sort(order)
    if #order == 0 then return say("None of the goods you chose are in this bank.") end
    taking = true
    local k, misses, full = 1, 0, false
    local function finish(closed)
        taking = nil
        local got, left = {}, 0
        for _, id in ipairs(order) do
            local n = inBags(id) - start[id]
            if n > 0 then got[#got + 1] = n .. " " .. ns.NameOf(id) end
            local rest = math.max(0, goal[id] - inBags(id))
            pulls()[id] = rest > 0 and rest or nil; left = left + rest
        end
        local msg = #got > 0 and "Taken out of the bank: " .. table.concat(got, ", ") .. "." or "Nothing was taken out."
        if left > 0 then msg = msg .. (" %d more %s still chosen%s."):format(left, left == 1 and "is" or "are", full and ", but your bags are full" or closed and ", because the bank was closed" or "") end
        pcall(ns.ScanBank); pcall(ns.Hold); ns.Refresh(); say(msg)
    end
    local step
    local function wait(id, before, tries)
        if inBags(id) > before then misses = 0; return step() end
        if tries >= 15 then misses = misses + 1; return step() end
        C_Timer.After(.2, function() wait(id, before, tries + 1) end)
    end
    function step()
        while order[k] and (inBags(order[k]) >= goal[order[k]] or misses >= 3) do k, misses = k + 1, 0 end
        local id = order[k]
        if not id then return finish() end
        if not ns.atBank then return finish(true) end
        local bag, slot, count
        local function find(b, s, n, c) if not c.isLocked then bag, slot, count = b, s, n; return true end end
        if not each(OWN[1], OWN[2], id, find) then each(SHARED[1], SHARED[2], id, find) end
        local before = inBags(id)
        if not bag then return wait(id, before, 0) end
        -- Top up a stack you already carry, or else use an empty slot.
        local n, stack, toBag, toSlot = math.min(goal[id] - before, count), stackOf(id), nil, nil
        for _, b in ipairs(ordinary()) do
            if not toBag then each(b[1], b[1], id, function(x, s, have, c) if not c.isLocked and have < stack then toBag, toSlot = x, s; n = math.min(n, stack - have); return true end end) end
        end
        if not toBag then
            for _, b in ipairs(ordinary()) do
                for s = 1, num(C_Container.GetContainerNumSlots(b[1])) do if not toBag and not C_Container.GetContainerItemInfo(b[1], s) then toBag, toSlot = b[1], s end end
            end
        end
        if not toBag then full = true; return finish() end
        if n < count then C_Container.SplitContainerItem(bag, slot, n) else C_Container.PickupContainerItem(bag, slot) end
        if CursorHasItem() then C_Container.PickupContainerItem(toBag, toSlot) end
        if CursorHasItem() then ClearCursor() end                   -- it didn't fit there: put it back
        wait(id, before, 0)
    end
    step()
end
-- Runs when the bank opens.
function ns.BankOpened()
    if ns.DB.autopull == false or not next(pulls()) then return end
    local kinds, need, free = ns.PullNeeds()
    if kinds > 0 and need > free then ns.Say(("your bags need %d more free %s for everything you chose. Taking out what fits."):format(need - free, need - free == 1 and "slot" or "slots")) end
    ns.TakeOut(ns.Say)
end

---------------------------------------------------------------------------------------------------
-- My playtimes: when you're usually on, day by day, with changes on the fly. Deals are planned around them: buying needs
-- you there, selling doesn't (a listing sells while you're away), and a listing should end when you're back to relist it.

local DAYS = { "Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun" }
ns.PLAY_DAYS = DAYS
local function play()
    if type(ns.DB.play) ~= "table" then ns.DB.play = {} end
    local p = ns.DB.play
    p.week, p.off = type(p.week) == "table" and p.week or {}, type(p.off) == "table" and p.off or {}
    return p
end
-- "19-23", "19:30-01:00" or "off". Returns from and to in minutes after midnight (to may be past midnight), false for off, nil if unreadable.
function ns.ParseHours(words)
    words = tostring(words or ""):lower():gsub("%s", "")
    if words == "off" or words == "-" then return false end
    local a, b, c, d = words:match("^(%d%d?):?(%d?%d?)%-(%d%d?):?(%d?%d?)$")
    if not a then return nil end
    local from, to = tonumber(a) * 60 + (tonumber(b) or 0), tonumber(c) * 60 + (tonumber(d) or 0)
    if from >= 1440 or to > 1440 then return nil end
    if to <= from then to = to + 1440 end                                   -- past midnight
    return from, to
end
function ns.PlayDay(k) return play().week[k] end
function ns.SetPlayDay(k, words)
    if not words or words:gsub("%s", "") == "" then play().week[k] = nil; return true end
    if ns.ParseHours(words) == nil then return false end
    play().week[k] = words:gsub("%s", ""); return true
end
function ns.HasPlaytimes() for k = 1, 7 do if play().week[k] then return true end end return false end
local function dayKey(ts) return date("%Y-%m-%d", ts) end
local function weekday(ts) return (tonumber(date("%w", ts)) + 6) % 7 + 1 end          -- Monday = 1
-- Are you on at this moment? With no playtimes set, always.
function ns.Active(ts)
    local p = play()
    if p["until"] and ts <= p["until"] and ts >= (p.from or 0) then return true end
    if not ns.HasPlaytimes() then return true end
    local t = date("*t", ts)
    local mins = t.hour * 60 + t.min
    for back = 0, 1 do                                                      -- today's hours, or yesterday's running past midnight
        local day = ts - back * 86400
        if not p.off[dayKey(day)] then
            local from, to = ns.ParseHours(p.week[weekday(day)])
            if from and mins + back * 1440 >= from and mins + back * 1440 < to then return true end
        end
    end
    return false
end
-- The first hour you're on from ts, up to a week ahead, or nil.
function ns.NextActive(ts)
    for k = 0, 7 * 24 do local at = ts + k * 3600; if ns.Active(at) then return at end end
end
-- Quick changes from the Trades page.
function ns.PlayUntil(hour)
    local now, p = ns.now(), play()
    local t = date("*t", now)
    local at = now - (t.hour * 3600 + t.min * 60 + t.sec) + hour * 3600
    if at <= now then at = at + 86400 end
    p["until"], p.from = at, now
    return ("Planning as if you're on until %s tonight."):format(date("%H:%M", at))
end
function ns.PlayOffTomorrow() play().off[dayKey(ns.now() + 86400)] = true; return ("Planning as if you're off on %s."):format(date("%A", ns.now() + 86400)) end
function ns.PlayUsual() local p = play(); p["until"], p.from, p.off = nil, nil, {}; return "Back to your usual week." end
function ns.PlayText()
    local p = play()
    if p["until"] and p["until"] > ns.now() then return "On until " .. date("%H:%M", p["until"]) end
    if not ns.HasPlaytimes() then return "Playtimes not set" end
    return ns.Active(ns.now()) and "On now" or "Off now"
end

---------------------------------------------------------------------------------------------------
-- When to buy, list and sell: plain steps for a trade's tooltip, from the item's usual daily cycle and your playtimes.

ns.HOLD_DAYS = { reset = 3, buyde = 1, vendor = 1, disenchant = 1, deal = 3, craft = 2, route = 2, timing = 7, trend = 3, gap = 2, cycle = 1 }
local function when(ts)
    local today, d = dayKey(ns.now()), dayKey(ts)
    local word = d == today and "today" or d == dayKey(ns.now() + 86400) and "tomorrow" or date("%A", ts)
    local h = tonumber(date("%H", ts))
    if word == "today" and h >= 18 then word = "tonight" end
    return word .. " " .. date("%H:00", ts)
end
-- The next time it's this hour (local), from ts.
-- The daily pattern over every day, or nil when there's none (an item can have patterns for some kinds of day only).
function ns.CycleOf(id)
    local c = MarketTrader_Data.cycle and MarketTrader_Data.cycle[id]
    if not c or (num(c[3]) == 0 and num(c[5]) == 0) then return nil end
    return c
end
-- 164. The daily swing for the kind of day `at` falls on: its own weekday when that holds on 70% of days, else Monday to
-- Thursday, Friday and Saturday, or Sunday. { buy hour, sell hour, held %, swing %, days seen, group, own } or nil.
ns.DAY_GROUP = { [0] = "wk", "wk", "wk", "wk", "fs", "fs", "su" }
ns.GROUP_NAME = { wk = "Monday to Thursday", fs = "Fridays and Saturdays", su = "Sundays" }
for k, d in ipairs({ "Mondays", "Tuesdays", "Wednesdays", "Thursdays", "Fridays", "Saturdays", "Sundays" }) do ns.GROUP_NAME["d" .. (k - 1)] = d end
function ns.DayCycle(id, at)
    local c = MarketTrader_Data.cycle and MarketTrader_Data.cycle[id]
    local g = c and type(c[6]) == "table" and c[6]
    if not g then return nil end
    local wd = ns.Weekday(at or ns.now())
    for _, key in ipairs({ ns.DAY_GROUP[wd], "d" .. wd }) do             -- its kind of day first; a single weekday must hold on 80%
        local p = g[key]
        if p and num(p[3]) >= (key:sub(1, 1) == "d" and 80 or 70) then return { buy = p[1], sell = p[2], held = p[3], swing = p[4], days = p[5], group = ns.DAY_GROUP[wd], own = key } end
    end
end
-- The next buy hour from now whose day has the pattern (today's if it's still ahead, else tomorrow's): time, pattern.
function ns.NextDayCycle(id, now)
    now = now or ns.now()
    for ahead = 0, 1 do
        local day = now + ahead * 86400
        local p = ns.DayCycle(id, day)
        if p then
            local t = date("*t", day); t.hour, t.min, t.sec = p.buy, 0, 0
            local at = time(t)
            if at + 3599 >= now then return math.max(at, now), p end
        end
    end
end
-- How busy each weekday is for this item, in words, for the hover.
function ns.BusyDays(id)
    local c = MarketTrader_Data.cycle and MarketTrader_Data.cycle[id]
    local b = c and type(c[7]) == "table" and c[7]
    if not b or #b < 7 then return nil end
    local out = {}
    for k, d in ipairs(ns.WEEKDAYS) do out[#out + 1] = ("%s %d%%"):format(d:sub(1, 3), b[k]) end
    return "Sales by day, against the average day: " .. table.concat(out, " · ") .. "."
end

local function nextHour(ts, hour)
    local t = date("*t", ts)
    local at = ts - (t.min * 60 + t.sec) + ((hour - t.hour) % 24) * 3600
    return at
end
-- When it sells during the day, in words: "usually 11:00–14:00 (41% of its sales), and it's dearest around 13:00 on 82% of days."
function ns.SellsWhen(id)
    local c = ns.CycleOf(id)
    local dear = c and num(c[3]) >= 50 and ("dearest around %02d:00 on %d%% of days"):format(c[2], c[3])
    if c and num(c[5]) > 0 then return ("usually %02d:00–%02d:00 (%d%% of its sales)%s."):format(c[4], (c[4] + 3) % 24, c[5], dear and ", and it's " .. dear or "") end
    if dear then return ("best around %02d:00, %s."):format(c[2], dear) end
    return "at any time: no reliable daily pattern."
end
-- Is this one of its three busiest selling hours (local time)?
function ns.SellsBestNow(id)
    local c = ns.CycleOf(id)
    if not (c and num(c[5]) > 0) then return false end
    local h = tonumber(date("%H", ns.now()))
    return (h - c[4]) % 24 < 3
end
-- Listing now: does a listing of this many hours cover the busy hours and end while you're on?
function ns.ListWhen(id, hours)
    local c = ns.CycleOf(id)
    local ends = ns.now() + hours * 3600
    local covers = not c or ends >= nextHour(ns.now() + 1800, c[4]) + 3 * 3600
    return ("A %d-hour listing ends %s%s%s."):format(hours, when(ends), ns.Active(ends) and ns.HasPlaytimes() and ", while you're on" or ns.HasPlaytimes() and ", while you're away" or "",
        c and (covers and " and covers its busy hours" or ", before its busy hours") or "")
end
---------------------------------------------------------------------------------------------------
-- 90. When to buy and when to sell, for the Trades table: "Now", "03–05 tonight", "Tue 18–20", "within 3 days, best 20–23".
-- A weekday only when it's clearly cheaper (or dearer) than the rest of the week, held in most of the last 4 weeks, beats
-- the best hours, can be reached in time and while you're on, and is worth the wait. Hours only when they're clearly better
-- and held on most days. Local time. tone: good (now), warn (outside your playtimes: the nearest time you're on that pays).
local SHORTDAY = { "Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun" }
local LONGDAY = { "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday" }
local function mean(t, from, to) local s, n = 0, 0; for k = from or 1, to or #t do s, n = s + t[k], n + 1 end return n > 0 and s / n or 0 end
-- The best stretch of hours (start, end, gain): around the best hour, while within 1.5% of it, at most 4 hours.
local function window(curve, dear)
    local avg = mean(curve)
    if avg <= 0 then return end
    local b = 0
    for h = 0, 23 do if (dear and curve[h + 1] > curve[b + 1]) or (not dear and curve[h + 1] < curve[b + 1]) then b = h end end
    local gain = dear and curve[b + 1] / avg - 1 or 1 - curve[b + 1] / avg
    local function close(h) return math.abs(curve[h % 24 + 1] - curve[b + 1]) <= curve[b + 1] * .015 end
    local from, to = b, b
    while to - from < 3 and close(from - 1) do from = from - 1 end
    while to - from < 3 and close(to + 1) do to = to + 1 end
    return from % 24, (to + 1) % 24, gain, b
end
local function hours(from, to) return ("%02d–%02d"):format(from, to) end
-- The next time it's this hour from ts, and whether you're on for any of the window.
local function nextAt(ts, hour) local t = date("*t", ts); return ts - (t.min * 60 + t.sec) + ((hour - t.hour) % 24) * 3600 end
local function dayWord(at)
    local now = ns.now()
    local h = tonumber(date("%H", at))
    local today, d = date("%Y-%m-%d", now), date("%Y-%m-%d", at)
    if d == today then return h >= 18 and "tonight" or "today" end
    if d == date("%Y-%m-%d", now + 86400) then return h < 6 and tonumber(date("%H", now)) >= 18 and "tonight" or "tmrw" end
    return SHORTDAY[(tonumber(date("%w", at)) + 6) % 7 + 1]
end
local function weekday(ts) return (tonumber(date("%w", ts)) + 6) % 7 + 1 end
-- Is any hour of the window [at, at + len hours) while you're on?
local function onFor(at, len) for k = 0, math.max(0, len - 1) do if ns.Active(at + k * 3600) then return at + k * 3600 end end end
function ns.TradeTiming(x)
    local d, c = ns.Item(x.id), ns.CycleOf(x.id)
    local cheap = MarketTrader_Data.cheap and MarketTrader_Data.cheap[x.id]
    local now, days = ns.now(), math.max(1, num(x.days))
    local wg, wh, hg = ns.T("weekGap") / 100, ns.T("weekHeld"), ns.T("hourGap") / 100
    local out = {}
    local curve = d and d.curve
    local heldDays = c and num(c[3]) or 0
    for _, side in ipairs({ "buy", "sell" }) do
        local dear = side == "sell"
        local o = { lines = {} }
        out[side] = o
        -- Hours: clearly better, on most days.
        local from, to, hgain, best
        if curve and #curve == 24 then from, to, hgain, best = window(curve, dear) end
        local hourOK = from and hgain >= hg and heldDays >= 50
        if from and not hourOK then
            o.lines[#o.lines + 1] = hgain < hg and ("No hours clearly %s: the best, %s, is only %d%% %s than the day's average."):format(dear and "dearer" or "cheaper", hours(from, to), math.floor(hgain * 100 + .5), dear and "dearer" or "cheaper")
                or ("%s %s by %d%%, but that held on only %d%% of days."):format(dear and "Dearest" or "Cheapest", hours(from, to), math.floor(hgain * 100 + .5), heldDays)
        elseif hourOK then
            o.lines[#o.lines + 1] = ("%s %s: %d%% %s than the day's average, on %d%% of days."):format(dear and "Dearest" or "Cheapest", hours(from, to), math.floor(hgain * 100 + .5), dear and "dearer" or "cheaper", heldDays)
        else o.lines[#o.lines + 1] = "Not enough history for a daily pattern." end
        -- A weekday: clearly better than the rest of the week, held in most of the last 4 weeks, and better than the hours.
        local wday, wgain
        local week = cheap and cheap[4]
        if week and #week == 7 then
            local k = dear and cheap[9] or cheap[1]
            local hits, weeks = dear and num(cheap[10]) or num(cheap[3]), num(cheap[2])
            if k then
                k = k + 1
                local rest = 0
                for j = 1, 7 do if j ~= k then rest = rest + week[j] end end
                rest = rest / 6
                wgain = rest > 0 and (dear and week[k] / rest - 1 or 1 - week[k] / rest) or 0
                local name = LONGDAY[k]
                if weeks < 4 then o.lines[#o.lines + 1] = ("%ss look %d%% %s, but there are only %d weeks of history (4 needed)."):format(name, math.floor(wgain * 100 + .5), dear and "dearer" or "cheaper", weeks)
                elseif wgain < wg then o.lines[#o.lines + 1] = ("No weekday clearly %s: %ss are %d%% %s than the rest of the week."):format(dear and "dearer" or "cheaper", name, math.floor(wgain * 100 + .5), dear and "dearer" or "cheaper")
                elseif hits < wh then o.lines[#o.lines + 1] = ("%ss are %d%% %s, but that held in only %d of the last %d weeks."):format(name, math.floor(wgain * 100 + .5), dear and "dearer" or "cheaper", hits, weeks)
                elseif hourOK and wgain <= hgain then o.lines[#o.lines + 1] = ("%ss are %d%% %s, less than the best hours give."):format(name, math.floor(wgain * 100 + .5), dear and "dearer" or "cheaper")
                else
                    -- Reachable: buying, within a week (it's worth the wait only if the saving beats what the trade makes meanwhile);
                    -- selling, within the hold time from now.
                    local reach = dear and days or 7
                    local at
                    for j = 0, reach do local t = now + j * 86400; if weekday(t) == k then at = t; break end end
                    local start
                    if at then
                        local t = date("*t", at)
                        start = at - (t.hour * 3600 + t.min * 60 + t.sec) + (hourOK and from * 3600 or 0)
                        if start < now then start = now end
                    end
                    local len = hourOK and ((to - from) % 24 == 0 and 24 or (to - from) % 24) or 24
                    local on = start and onFor(start, len)
                    local wait = start and math.max(0, (start - now) / 86400) or 0
                    local worth = dear or num(x.expDay) <= 0 or wgain * num(x.spend) >= num(x.expDay) * wait
                    if not at then o.lines[#o.lines + 1] = ("%ss are %d%% %s, but the next one is after the %d-day hold."):format(name, math.floor(wgain * 100 + .5), dear and "dearer" or "cheaper", days)
                    elseif not on then o.lines[#o.lines + 1] = ("%ss are %d%% %s, but you're not on then."):format(name, math.floor(wgain * 100 + .5), dear and "dearer" or "cheaper")
                    elseif not worth then o.lines[#o.lines + 1] = ("%ss are %d%% cheaper, but waiting %d days costs more than it saves."):format(name, math.floor(wgain * 100 + .5), math.ceil(wait))
                    else
                        wday = k
                        o.lines[#o.lines + 1] = ("%s on %ss: %d%% %s than the rest of the week, in %d of the last %d weeks."):format(dear and "Dearest" or "Cheapest", name, math.floor(wgain * 100 + .5), dear and "dearer" or "cheaper", hits, weeks)
                        o.at = start
                    end
                end
            end
        end
        -- The words for the table.
        local nowH = tonumber(date("%H", now))
        local inWindow = hourOK and ((nowH - from) % 24 < ((to - from) % 24 == 0 and 24 or (to - from) % 24))
        if wday then
            local today = weekday(now) == wday
            local label = hourOK and (today and hours(from, to) .. " " .. dayWord(nextAt(now, from)) or SHORTDAY[wday] .. " " .. hours(from, to)) or (today and "Today" or SHORTDAY[wday])
            if today and (not hourOK or inWindow) then label = "Now" end
            o.text, o.tone = label, label == "Now" and "good" or nil
        elseif hourOK then
            local at = inWindow and now or nextAt(now, from)
            o.at = at
            if inWindow then o.text, o.tone = "Now", "good"
            elseif dear and days > 1 then o.text = ("within %d days, best %s"):format(days, hours(from, to))
            else o.text = hours(from, to) .. " " .. dayWord(at) end
        else
            o.text = "Any time"
        end
        -- Outside your playtimes: the nearest time you're on that still pays.
        if o.tone ~= "good" and ns.HasPlaytimes() and o.at and not onFor(o.at, hourOK and ((to - from) % 24 == 0 and 24 or (to - from) % 24) or 1) then
            local alt
            if curve and #curve == 24 then
                local avg = mean(curve)
                for k = 0, dear and days * 24 or 23 do
                    local t = now + k * 3600
                    local h = tonumber(date("%H", t))
                    if ns.Active(t) and ((dear and curve[h + 1] > avg) or (not dear and curve[h + 1] < avg)) then alt = t; break end
                end
            end
            o.tone = "warn"
            if alt then
                o.text = alt - now < 3600 and "Now" or ("%02d:00 %s"):format(tonumber(date("%H", alt)), dayWord(alt))
                o.lines[#o.lines + 1] = ("|cffffb060The best time is while you're away. %s is the nearest time you're on that still pays.|r"):format(alt - now < 3600 and "Now" or date("%A %H:00", alt))
            else o.lines[#o.lines + 1] = "|cffffb060The best time is while you're away, and no time you're on clearly pays more.|r" end
        end
    end
    return out
end

-- { lines, fits = can you do it in your playtimes, buyAt = when to buy (nil = now), tonight = a buy-tonight, sell-tomorrow trade }
function ns.TradeSteps(x)
    local c = ns.CycleOf(x.id)
    local d = ns.Item(x.id)
    local now, days = ns.now(), x.days or 1
    local out, fits = {}, true
    out[1] = ("|cffffd100A deal that's done within %s.|r"):format(days <= 1 and "a day" or days == 3 and "3 days" or days == 2 and "2 days" or days == 7 and "a week" or days .. " days")
    -- 1. Buy
    local buyAt
    local raw = MarketTrader_Data.cycle and MarketTrader_Data.cycle[x.id]
    local byDay = raw and type(raw[6]) == "table" and next(raw[6]) ~= nil
    if x.kind == "Daily cycle" and byDay then                         -- 164: the hours for the kind of day it's bought on
        local _, p = ns.NextDayCycle(x.id, now)
        if p then c = { p.buy, p.sell, p.held, c and c[4] or p.sell, c and c[5] or 0 }; x.dayCycle = p else c = nil end
    end
    if c and x.kind == "Daily cycle" then
        local at = nextHour(now, c[1])
        if ns.Active(at) then buyAt = at
        elseif d and d.curve then                                          -- its cheap hour is outside your playtimes: the cheapest hour you're on
            local best
            for k = 0, 23 do local t = now + k * 3600; if ns.Active(t) then local h = tonumber(date("%H", t)); if not best or d.curve[h + 1] < d.curve[best[2] + 1] then best = { t, h } end end end
            if best and d.curve[c[2] + 1] * cut() >= d.curve[best[2] + 1] * 1.08 then buyAt = best[1] else fits = false end
        else fits = false end
        if buyAt then
            local hh = tonumber(date("%H", buyAt))
            out[#out + 1] = ("|cff8fd0ae1. Buy|r %s, %s. Up to %d at no more than %s each."):format(when(buyAt), hh == c[1] and "when it's usually cheapest" or "the cheapest hour while you're on", x.units or 0, ns.Money(x.limit or 0))
        else out[#out + 1] = ("|cffffb0601. Buy|r around %02d:00, when it's usually cheapest, but that's outside your playtimes."):format(c[1]) end
    else
        local extra = ""
        if c and d and d.curve then                                         -- cheaper later while you're on?
            for k = 1, 6 do
                local t = now + k * 3600; local h = tonumber(date("%H", t))
                if ns.Active(t) and d.curve[h + 1] <= d.curve[tonumber(date("%H", now)) + 1] * .95 then extra = (" Usually %d%% cheaper at %s."):format(math.floor((1 - d.curve[h + 1] / d.curve[tonumber(date("%H", now)) + 1]) * 100 + .5), date("%H:00", t)); break end
            end
        end
        local first = "now"
        if not ns.Active(now) then                                          -- you're not on now: when you next are
            buyAt = ns.NextActive(now)
            if buyAt then first = "when you're next on, " .. when(buyAt) else fits = false end
        end
        if x.strat == "craft" or x.strat == "disenchant" then
            out[#out + 1] = ("|cff8fd0ae1. Make|r %s: buy the ingredients for %d, about %s each.%s"):format(first, x.units or 0, ns.Money(x.limit or x.price or 0), extra)
        else out[#out + 1] = ("|cff8fd0ae1. Buy|r %s, up to %d at no more than %s each.%s"):format(first, x.units or 0, ns.Money(x.limit or x.price or 0), extra) end
    end
    if x.strat == "vendor" then                                               -- a vendor flip: no listing at all
        out[#out + 1] = ("|cff8fd0ae2. Sell|r to any vendor straight away, for %s each."):format(ns.Money(x.sell or 0))
        return out, fits, buyAt, false
    end
    -- 2. List: up through the busiest selling hours, ending when you're on to relist.
    local start = buyAt or now
    local peak = c and c[4]
    local length = 24
    if peak then
        local p = nextHour(start + 1800, peak)
        for _, hours in ipairs({ 8, 24 }) do
            local ends = start + hours * 3600
            if ends >= p + 3 * 3600 and (ns.Active(ends) or hours == 24) then length = hours; break end
        end
    end
    local ends = start + length * 3600
    out[#out + 1] = ("|cff8fd0ae2. List|r %s straight after, for %d hours%s. It ends %s%s."):format(x.strat == "disenchant" and "the materials" or "it", length, x.strat == "disenchant" and "" or ", at " .. ns.Money(x.sell or 0),
        when(ends), ns.Active(ends) and ", while you're on" or ns.HasPlaytimes() and ", while you're away; relist when you're back" or "")
    -- 3. Sells
    out[#out + 1] = "|cff8fd0ae3. Sells|r " .. ns.SellsWhen(x.id)
    if x.hit and not x.held then out[#out + 1] = ("Sold in time %d%% of the times it was this cheap."):format(x.hit) end
    -- Fits your playtimes: you can buy and list while you're on, and you're back at least once before it's due, to relist or collect.
    if fits and ns.HasPlaytimes() then
        local back = ns.NextActive(start + 3600)
        if not back or back > now + days * 86400 + 86400 then fits = false end
    end
    x.listHours = length
    local tonight = c and x.kind == "Daily cycle" and buyAt and dayKey(buyAt) == dayKey(now) and c[2] < tonumber(date("%H", buyAt)) or false
    if tonight then out[#out + 1] = "|cff8fd0aeBuy today, sell tomorrow.|r" end
    return out, fits, buyAt, tonight
end

---------------------------------------------------------------------------------------------------
-- 159. Weekly cycles: cheap on one weekday and dear on another, the same way every week (Data.weekly, from the collector).
local WD = { "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday" }
ns.WEEKDAYS = WD
function ns.Weekday(ts) return (tonumber(date("%w", ts or ns.now())) + 6) % 7 end       -- Monday 0
-- 174: today's cheapest: the live auction house answer when there's a recent one, else the last price update's.
function ns.TodayPrice(id)
    local levels = ns.LiveLevels and ns.LiveLevels(id, 1800)
    if levels and levels[1] then return levels[1][1], true end
    local d = ns.Item(id)
    if d and num(d.min) > 0 then return num(d.min), false end
end
-- 179: the most worth paying for a weekly cycle: the lower of what still makes the margin at the dear day's price and what
-- doesn't lose if the cycle fails and it sells only at its usual price. Both after the cut and the usual failed listings.
-- Returns the limit, the first figure and the second.
function ns.CycleLimit(id, c)
    local cut = 1 - (MarketTrader_Data.cut or 5) / 100
    local margin = (MarketTrader_Data.rules and num(MarketTrader_Data.rules.margin) > 0 and MarketTrader_Data.rules.margin or 10) / 100
    local relist = (ns.DepositEach and ns.DepositEach(id, 2) or 0) * (ns.RelistRate and ns.RelistRate(id) or .6)
    local d = ns.Item(id)
    local usual = d and num(d.usual) > 0 and num(d.usual) or num(c[6])
    local worth = math.floor((num(c[7]) * cut - relist) / (1 + margin))
    local safe = math.floor(usual * cut - relist)
    return math.max(0, math.min(worth, safe)), worth, safe
end
function ns.CycleRows()
    local out, today = {}, ns.Weekday()
    for id, c in pairs(MarketTrader_Data.weekly or {}) do
        local proven = c[8]
        if proven == 1 or proven == 3 or ns.DB.ui.unproven then
            local cheap, dear = c[1], c[2]
            local toBuy, toSell = (cheap - today) % 7, (dear - today) % 7
            local hold = 0
            for _, h in ipairs(ns.Holders and ns.Holders(id) or {}) do hold = hold + num(h[2]) end
            local want = num(c[11]) > 0 and num(c[11]) or num(ns.Item(id) and ns.Item(id).rate or 0) * .05      -- 165: no more than are usually there at that price
            local units = math.max(1, math.floor(want * (proven == 3 and .5 or 1) + .5))   -- early: half
            local limit, worth, safe = ns.CycleLimit(id, c)
            local r = { id = id, name = ns.GoodName(id), cheap = cheap, dear = dear, swing = num(c[3]), weeks = c[4], held = c[5], low = c[6], high = c[7], proven = proven, why = c[9],
                hold = hold, toBuy = toBuy, toSell = toSell, units = units, suggested = units, there = num(c[10]), strat = "week", days = (dear - cheap) % 7 == 0 and 7 or (dear - cheap) % 7, sell = c[7], price = c[6],
                limit = limit, worth = worth, safe = safe, key = "w:" .. id }
            local typed = ns.DB.amount and ns.DB.amount[r.key]                    -- 176: your own amount, never more than suggested
            if typed then r.units = math.max(0, math.min(typed, units)) end
            r.today, r.live = ns.TodayPrice(id)
            r.early = proven == 3
            if toBuy == 0 and r.today and r.today > limit then                 -- 174: the cheap day, but it isn't cheap today
                r.notCheap = true
                r.now, r.rank = ("|cffffb060Not cheap today: %s, limit %s|r"):format(ns.Money(r.today), ns.Money(limit)), 0.5
            elseif toBuy == 0 then r.now, r.rank = "|cff8fd0aeBuy today|r" .. (r.early and " |cffffb060(Early)|r" or ""), 0
            elseif hold > 0 and toSell <= 2 then r.now, r.rank = toSell == 0 and "|cffffd100Sell today|r" or ("|cffffd100Sell %s|r"):format(WD[dear + 1]), 1
            else r.now, r.rank = ("Next buy: %s%s"):format(WD[cheap + 1], toBuy == 1 and " (tomorrow)" or (" (in %d days)"):format(toBuy)), 2 + toBuy end
            out[#out + 1] = r
        end
    end
    table.sort(out, function(a, b) if a.rank ~= b.rank then return a.rank < b.rank end; if (a.proven == 1) ~= (b.proven == 1) then return a.proven == 1 end; if a.swing ~= b.swing then return a.swing > b.swing end; return a.id < b.id end)
    return out
end
-- Herbs: a potion made from it that also cycles, dear around when the herb is cheap's sell day.
function ns.CycleMakes(id)
    local w = MarketTrader_Data.weekly or {}
    for _, r in ipairs(MarketTrader_Data.recipes or {}) do
        local p = r[1]
        if w[p] and type(r[6]) == "table" then
            for m in pairs(r[6]) do if m == id then return ns.GoodName(p), WD[w[p][2] + 1] end end
        end
    end
end

---------------------------------------------------------------------------------------------------
-- 160-162, 172. Evidence: how a kind of trade has done on this item in honest practice (verdicts kept a year, no prices).
-- MarketTrader_Data.evidence["kind:id"] = { state, trades, paid, average %, tight, risky, why }
-- state: 1 proven, 0 losing / paused / under the margin, 2 no record, 3 early (paying, too few trades yet)
local NOKIND = { vendor = true, route = true }          -- not judged: a vendor price is fixed; 190: disenchants are judged now
function ns.Evidence(kind, id)
    if NOKIND[kind] then return nil end
    local paused = ns.RealPause and ns.RealPause(kind, id)                -- 166: real losses on plan count first
    if paused then return { state = 0, n = 2, won = 0, ret = 0, why = "paused for a week: " .. paused, real = true } end
    if not MarketTrader_Data.evidence or next(MarketTrader_Data.evidence) == nil then return nil end   -- no judging in this price data
    local e = MarketTrader_Data.evidence[kind .. ":" .. id]
    if not e then return { state = 2, n = 0, won = 0, ret = 0, why = "no practice record yet" } end
    local weekly = kind == "w" or kind == "7" or kind == "timing"
    return { state = e[1], n = e[2], won = e[3], ret = e[4], tight = e[5] == 1, risky = e[6] == 1 or kind == "reset", why = e[7], need = weekly and 2 or 5, kind = kind }   -- 215: buy-outs are always Risky
end
function ns.EvidenceLabel(e)
    if not e then return "|cffaaaaaaNot judged|r" end
    if e.state == 1 then return ("|cff8fd0aeStrong (%d)|r"):format(e.n) .. (e.tight and " |cffffb060Tight|r" or "") .. (e.risky and " |cffffb060Risky|r" or "")
    elseif e.state == 3 then return (e.n == 0 and "|cffffb060Early: untested|r" or ("|cffffb060Early (%d of %d)|r"):format(e.n, e.need or 5)) .. (e.risky and " |cffff7060Risky|r" or "")
    elseif e.state == 0 then return "|cffff7060Not paying|r"
    else return "|cffaaaaaaUnproven|r" end
end
function ns.EvidenceLine(e)
    if not e then return nil end
    local t = ("%s: %s."):format(ns.EvidenceLabel(e), e.why)
    if e.tight then t = t .. " |cffffb060Tight: less than 5% over the margin after costs.|r" end
    if e.risky then t = t .. (e.kind == "reset" and " |cffffb060Risky: a buy-out fails if someone lists below you.|r" or " |cffffb060Risky: it lost money in at least one week.|r") end
    return t
end
-- Shown by default: proven, and early ones at half the amount (never first). The rest only with "show unproven".
function ns.EvidenceShows(e) return not e or e.state == 1 or e.state == 3 or ns.DB.ui.unproven end

---------------------------------------------------------------------------------------------------
-- 163, 169. The Action board: every action in one table, in three parts: Now, Next 24 hours, This week.
-- Planned actions stay booked (ns.DB.board); one that stops paying or moves still shows, with why. Holdings stay until sold.
local DAYNAME = { "Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun" }
local function whenText(at, now)
    if at <= now + 900 then return "Now" end
    local today = date("%Y%m%d", now) == date("%Y%m%d", at)
    local tomorrow = date("%Y%m%d", now + 86400) == date("%Y%m%d", at)
    return (today and "Today " or tomorrow and "Tomorrow " or DAYNAME[ns.Weekday(at) + 1] .. " ") .. date("%H:%M", at)
end
ns.BoardWhen = whenText
local function part(at, now) return at <= now + 900 and 1 or at <= now + 86400 and 2 or 3 end
-- Midnight at the start of the next occurrence of a weekday (Monday 0), today included.
local function nextDay(wd, now)
    local t = date("*t", now); t.hour, t.min, t.sec = 0, 0, 0
    local start = time(t)
    return start + ((wd - ns.Weekday(now)) % 7) * 86400
end
local function cheapestLive(id)
    local levels = ns.LiveLevels and ns.LiveLevels(id, 1800)
    return levels and levels[1] and levels[1][1] or nil
end

function ns.BoardRows()
    local now, out, cut = ns.now(), {}, 1 - (MarketTrader_Data.cut or 5) / 100
    if type(ns.DB.board) ~= "table" then ns.DB.board = {} end
    local seen = {}
    local function add(r)
        r.key = r.act .. ":" .. r.id
        if seen[r.key] then return end
        seen[r.key] = true
        local b = ns.DB.board[r.key]
        if not b then b = { due = r.at, first = now }; ns.DB.board[r.key] = b end
        if math.abs((b.due or r.at) - r.at) > 3600 and part(r.at, now) < 3 then r.moved = ("Moved from %s"):format(whenText(b.due, now)) end
        b.due, b.seen, b.limit, b.name, b.act, b.id = r.at, now, r.limit, r.name, r.act, r.id
        b.n, b.price, b.profit, b.cost, b.ek = r.n, r.price, r.profit, r.cost, r.ek            -- 184: kept, to show if it's dropped
        b.akey = r.trade and r.trade.key or r.cycle and r.cycle.key                          -- 216: its amount box
        r.new = not r.held and now - (b.first or now) < 2 * 3600                     -- 203: not on your own goods
        r.part = r.held and 0 or part(r.at, now)                       -- 198: what you hold comes first, whenever it sells
        if r.act == "Buy" then
            local live = cheapestLive(r.id)
            if live and r.limit and live > r.limit then r.stale = ("Live price %s, over the %s limit: no longer pays"):format(ns.Money(live), ns.Money(r.limit)) end
        end
        out[#out + 1] = r
    end
    -- 198: everything you hold with a plan, at the top, by when it sells (locked until you've sold it)
    local ok, inv = pcall(ns.Investments)
    local byItem, order = {}, {}                                         -- 199: one row an item, its lots added together
    for _, h in ipairs(ok and inv and inv.rows or {}) do                  -- 205: every lot of it, planned or not, once one has a plan
        local g = byItem[h.id]
        if not g then g = { lots = {} }; byItem[h.id] = g; order[#order + 1] = h.id end
        g.lots[#g.lots + 1] = h
        if not h.noPlan then g.planned = true end
    end
    for k = #order, 1, -1 do if not byItem[order[k]].planned then table.remove(order, k) end end
    local RANK = { Overdue = 1, Due = 2, ["Below break-even"] = 3, ["On track"] = 4, Holding = 5 }
    for _, id in ipairs(order) do
        local lots = byItem[id].lots
        local first = lots[1]
        local n, paid, profit, by = 0, 0, 0, math.huge
        for _, h in ipairs(lots) do
            n, paid = n + h.n, paid + num(h.each) * h.n
            profit = profit + (num(h.sell) * cut - num(h.each)) * h.n
            by = math.min(by, num(h.by))
            if first.noPlan or not h.noPlan and (RANK[h.status] or 9) < (RANK[first.status] or 9) then first = h end
        end
        local h = {}
        for k, v in pairs(first) do h[k] = v end
        h.n, h.each, h.by, h.lots = n, n > 0 and paid / n or 0, by, lots
        local post = ns.PostPlan(h)                                      -- 200-202: when to post, and why now
        local here, _, words = ns.WhereHeld(id)                           -- 204: where they are
        post.here, post.away = here, here == 0 and words or nil
        if post.advice then profit = post.advice.loss end                    -- 219: what selling this way makes or loses
        add({ act = "Post", id = id, name = h.name, n = n, price = post.price or h.sell, at = post.ready and now or post.at, profit = profit,
            note = h.say, overdue = h.status == "Overdue", evidence = nil, held = true, hold = h, post = post })
    end
    -- Buys from the suggestions (only those with evidence that shows)
    local okT, trades = pcall(ns.TradeRows, {})
    for _, r in ipairs(okT and trades or {}) do                              -- 187: every suggestion that passes the evidence check
        local make = r.strat == "craft" or r.strat == "disenchant"
        add({ act = make and "Make" or "Buy", id = r.id, name = r.name, n = r.units, limit = not make and r.limit or nil, at = math.max(now, r.buyAt or now), profit = r.profit, evidence = r.evidence,
            trade = r, note = r.kind and (r.kind .. ". ") or "", cost = make and r.limit or nil, who = r.who,
            ek = r.evkind or (r.strat == "timed" and tostring(r.days) or r.strat) })
    end
    -- Weekly cycles: buy on the cheap day, from its start
    for _, c in ipairs(ns.CycleRows and ns.CycleRows() or {}) do
        local at = c.toBuy == 0 and now or nextDay(c.cheap, now)
        if not c.notCheap and c.units > 0 then                                   -- 174: not cheap today: no buy (it shows as Dropped, with the price)
        add({ act = "Buy", id = c.id, name = c.name, n = c.units, limit = c.limit, at = at, profit = (c.high * cut - math.min(c.limit, c.today or c.low)) * c.units,
            evidence = { state = c.proven, n = 0, won = 0, ret = 0, why = c.why }, cycle = c, note = ("Weekly cycle: sell %s. "):format(ns.WEEKDAYS[c.dear + 1]) .. (c.early and "|cffffb060Early: not yet proven on a live week.|r " or ""), anyTime = c.toBuy ~= 0 })
        end
    end
    -- 189: a recipe worth buying (Strong, and it pays back within about a week of the craft's sales)
    for _, l in ipairs(ns.LearnRows and ns.LearnRows() or {}) do
        local price = math.min(l.vendor or math.huge, l.auction or math.huge)
        add({ act = "Learn", id = l.id, name = l.name, n = 1, price = price < math.huge and price or nil, at = now + 86400 + 3600, profit = l.per * 7,
            evidence = l.evidence, who = l.who, recipe = l, note = ("Recipe for %s: %s. %s can learn it. Pays back in %s."):format(l.name, ns.RecipeWhere(l), l.who or "?", ns.RecipePayback(l)) })
    end
    -- 173: events coming up. What paid at past events of the same kind: buy in the 3 days before, sell in its first days.
    for _, ev in ipairs(MarketTrader_Data.calendar or {}) do
        local start, kind = ev[1], ev[4]
        if start > now and start - now <= 7 * 86400 then
            for _, p in ipairs((MarketTrader_Data.evplans or {})[kind] or {}) do
                local id, seen, paid, ret, strong = p[1], p[2], p[3], p[4], p[5] == 1
                local d = ns.Item(id)
                local usual = d and num(d.usual) > 0 and d.usual or d and num(d.min) or 0
                if usual > 0 then
                    local units = math.max(1, math.floor(num(d.rate) * .05 * (strong and 1 or .5) + .5))
                    add({ act = "Buy", id = id, name = ns.GoodName(id), n = units, limit = math.floor(usual * 1.02), at = math.max(now, start - 3 * 86400),
                        profit = usual * ret / 100 * units, evidence = { state = strong and 1 or 3, n = seen, won = paid, ret = ret, why = ("rose %d%% on average at %d past %s"):format(math.floor(ret + .5), seen, ev[3]) },
                        note = ("For %s, from %s: sell in its first days."):format(ev[3], date("%a %d %b %H:%M", start)), event = ev })
                end
            end
        end
    end
    -- 183, 184: planned actions that dropped off, for a day after they were due, with the figures they were booked with and
    -- the real reason. A sale that's done just leaves the board.
    for key, b in pairs(ns.DB.board) do
        if not seen[key] then
            if (b.due or 0) < now - 7 * 86400 or b.act == "Post" then ns.DB.board[key] = nil
            elseif (b.due or 0) <= now + 86400 and (b.due or 0) >= now - 86400 and b.act then
                if b.akey and ns.DB.amount then ns.DB.amount[b.akey] = nil end          -- 216: dropped: back to the recommendation
                local live = b.act == "Buy" and ns.TodayPrice(b.id)
                local e = b.ek and ns.Evidence(b.ek, b.id)
                local short, why
                if live and b.limit and live > b.limit then short, why = "Over limit", ("now %s, over the %s limit"):format(ns.Money(live), ns.Money(b.limit))
                elseif e and e.state == 0 then short, why = "Stopped paying", e.why
                elseif b.bought then short, why = "Bought", "you bought it"
                else short, why = "Not suggested", "the new prices no longer make it pay after costs" end
                out[#out + 1] = { act = b.act, id = b.id, name = b.name or ns.GoodName(b.id), at = b.due, part = part(b.due, now), dropped = "Dropped: " .. why, short = short, key = key,
                    n = b.n, limit = b.limit, price = b.price, profit = b.profit, cost = b.cost }
            end
        end
    end
    table.sort(out, function(a, b)
        if a.part ~= b.part then return a.part < b.part end
        if (a.dropped ~= nil) ~= (b.dropped ~= nil) then return b.dropped ~= nil end
        if a.at ~= b.at then return a.at < b.at end
        return num(a.profit) > num(b.profit)
    end)
    -- the three parts as headings
    local rows, last = {}, nil
    local TITLE = { [0] = "Your goods", "Now", "Next 24 hours", "This week", "Coming up" }
    local spend = 0
    local open = ns.DB.ui and ns.DB.ui.showDropped
    local function fold(p, dropped)                                         -- 185: "15 dropped (show)", at the end of its part
        if #dropped == 0 then return end
        rows[#rows + 1] = { fold = true, part = p, id = 0, name = ("%d dropped (%s)"):format(#dropped, open and "hide" or "show") }
        if open then for _, d in ipairs(dropped) do rows[#rows + 1] = d end end
    end
    local dropped = {}
    for _, r in ipairs(out) do
        if r.part ~= last then
            if last then fold(last, dropped) end
            dropped = {}
            rows[#rows + 1] = { heading = true, name = TITLE[r.part], id = 0 }; last = r.part
        end
        if r.dropped then dropped[#dropped + 1] = r else rows[#rows + 1] = r end
        if r.act == "Buy" and r.part <= 2 and not r.dropped and not r.stale then spend = spend + num(r.limit) * num(r.n) end
    end
    if last then fold(last, dropped) end
    -- 173: the calendar, then announced content and test realm notes (Speculative: notes only, never a buy)
    local coming = {}
    for _, ev in ipairs(MarketTrader_Data.calendar or {}) do
        if ev[2] > now then coming[#coming + 1] = { act = "Event", id = 0, name = ev[3], at = ev[1], ends = ev[2], part = 4, calendar = ev, confirmed = ns.CalendarConfirms and ns.CalendarConfirms(ev) } end
    end
    for _, a in ipairs(MarketTrader_Data.announced or {}) do coming[#coming + 1] = { act = "Watch", id = 0, name = a[1], at = now + 365 * 86400, part = 4, speculative = true } end
    for _, e in ipairs(MarketTrader_Data.speculative or {}) do
        coming[#coming + 1] = { act = "Watch", id = e[4] and e[4][1] or 0, name = e[2], at = now + 366 * 86400, part = 4, speculative = true, ids = e[4], way = e[3], posted = e[1] }
    end
    if #coming > 0 then
        table.sort(coming, function(a, b) return a.at < b.at end)
        rows[#rows + 1] = { heading = true, name = TITLE[4], id = 0 }
        for _, r in ipairs(coming) do rows[#rows + 1] = r end
    end
    return rows, spend
end
-- 219. The last week, two hours at a time, from the price history: each day's best cheapest price, the usual cheapest for each
-- two hours of the day (local time), the week's middle and the last day's. nil with too little.
local function median(t) if #t == 0 then return nil end; local c = {}; for k, v in ipairs(t) do c[k] = v end; table.sort(c); return c[math.floor((#c + 1) / 2)] end
ns.Median = median
function ns.HourStats(id)
    local h = ns.History and ns.History(id)
    if not h or not h.start or h.boe then return nil end
    local days, order, slots, all, last = {}, {}, {}, {}, {}
    local newest = h.start + 83 * 7200
    for k = 1, 84 do
        local v = h.price[k]
        if v and v > 0 then
            local t = h.start + (k - 1) * 7200 + 3600
            local d = date("%Y%m%d", t)
            if not days[d] then days[d] = { max = 0, n = 0 }; order[#order + 1] = d end
            days[d].max, days[d].n = math.max(days[d].max, v), days[d].n + 1
            local slot = math.floor(tonumber(date("%H", t)) / 2)
            slots[slot] = slots[slot] or {}; table.insert(slots[slot], v)
            all[#all + 1] = v
            if t >= newest - 86400 then last[#last + 1] = v end
        end
    end
    if #all < 24 then return nil end
    local full = {}
    for _, d in ipairs(order) do if days[d].n >= 6 then full[#full + 1] = days[d].max end end
    local med = {}
    for k, v in pairs(slots) do med[k] = median(v) end
    return { days = full, slots = slots, med = med, mid = median(all), last = median(last) }
end
-- On how many of those days the cheapest price reached `price`, and the two hours it most often did (start hour, local).
function ns.Reached(st, price)
    local n = 0
    for _, v in ipairs(st.days) do if v >= price then n = n + 1 end end
    local best, hits = nil, -1
    for slot, v in pairs(st.slots) do
        local c = 0
        for _, x in ipairs(v) do if x >= price then c = c + 1 end end
        if c > hits or c == hits and (st.med[slot] or 0) > (st.med[best] or 0) then best, hits = slot, c end
    end
    return n, #st.days, best and best * 2 or nil
end
-- 219 rule 5: is now usually a cheap, dear or ordinary two hours for it? "low", "high" or "normal", the dearest two hours, and
-- how much dearer they usually are than now.
function ns.HourNow(st, now)
    local slot = math.floor(tonumber(date("%H", now or ns.now())) / 2)
    local here = st.med[slot]
    local dear, top = nil, 0
    for k, v in pairs(st.med) do if v > top then dear, top = k, v end end
    if not here or not st.mid then return "normal", dear and dear * 2, 0 end
    local more = here > 0 and top / here - 1 or 0
    if here < st.mid * .97 then return "low", dear and dear * 2, more end
    if here > st.mid * 1.03 then return "high", dear and dear * 2, more end
    return "normal", dear and dear * 2, more
end
local function nextHourAt(hour, now)                                     -- the next time it's this hour (local), from now
    local t = date("*t", now); t.min, t.sec = 0, 0; t.hour = hour
    local at = time(t)
    if at <= now then at = at + 86400 end
    return at
end
local SHORT = { Daily = true, ["3 days"] = true, ["Daily cycle"] = true }
-- 219. What to do with goods below break-even, tested on a month of losing practice trades:
--  1. Short bounces (daily cycles, 1 and 3 day holds) usually come back: list at break-even in the hours it most often gets
--     there, for up to a week (or, when it reaches break-even on fewer than half the days, at the price it reached on half of
--     them, for 3 days); then sell at the going price. If it's falling and rarely gets there, sell now.
--  2. Weekly cycles: list at break-even in the dear-day window; once that has passed for the week, sell at the going price.
--  3. Everything else: sell at the going price; waiting usually loses more.
--  5. Selling at the going price waits for its usual dearest hours if now is usually a cheap time, and posts now otherwise.
-- Returns nil when it's not below break-even, else { mode ("recover", "ladder", "cut"), price, ready, at, why, wait, loss, lines }.
function ns.SellAdvice(h, missed)
    local now, id = ns.now(), h.id
    local be = h.exit and num(h.exit.breakEven) or 0
    local today = ns.TodayPrice(id)
    if type(ns.DB.recover) ~= "table" then ns.DB.recover = {} end
    if be <= 0 or not today or today >= be then ns.DB.recover[id] = nil; return nil end
    local cut = 1 - (MarketTrader_Data.cut or 5) / 100
    local st = ns.HourStats(id)
    local d = ns.Item(id)
    local since = ns.DB.recover[id] or now
    ns.DB.recover[id] = since
    local a = { be = be, today = today, lines = {} }
    local reached, seen, best = 0, 0, nil
    if st then reached, seen, best = ns.Reached(st, be) end
    local p = seen > 0 and reached / seen or 0
    local falling = d and d.signal == "Falling" or st and st.last and st.mid and st.last < st.mid * .9
    if h.kind == "Weekly cycle" then
        if not missed then return nil end                               -- before or in its window: the cycle's own plan
        a.mode, a.why = "cut", "missed its dear day this week"
        a.lines[#a.lines + 1] = "Its dear day has passed this week without reaching break-even. Holding a broken weekly cycle for another week lost about twice as much in practice, so sell at the going price."
    elseif SHORT[h.kind] and st and not (falling and p < .3) then
        if p >= .5 and now < since + 7 * 86400 then
            a.mode, a.price = "recover", be
            a.why = ("back at break-even on %d of the last %d days"):format(reached, seen)
        elseif p < .5 and now < since + 3 * 86400 then
            local tops = {}
            for _, v in ipairs(st.days) do tops[#tops + 1] = v end
            a.mode, a.price = "ladder", math.min(be, median(tops) or be)
            local _, _, at = ns.Reached(st, a.price); best = at or best
            a.why = ("reached %s on half the last %d days"):format(ns.Money(a.price), seen)
        else
            a.mode = "cut"
            a.why = ("tried for %d days"):format(math.floor((now - since) / 86400 + .5))
        end
        if a.mode ~= "cut" then
            local start = best and (best - 2) % 24 or 18                   -- an 8-hour listing round the hours it usually gets there
            local hr = tonumber(date("%H", now))
            a.ready = best == nil or (hr - start) % 24 < 6
            a.at = a.ready and now or nextHourAt(start, now)
            a.hours = 8
            a.wait = ("Hold · usually above %s around %02d:00 (%s)"):format(ns.Money(a.price), best or 20, a.why)
            a.lines[#a.lines + 1] = ("Below break-even (%s), but it usually comes back: %s. List at %s for 8 hours around %02d:00; if it hasn't sold within %s, sell at the going price."):format(
                ns.Money(be), a.why, ns.Money(a.price), best or 20, a.mode == "recover" and "a week" or "3 days")
            a.lines[#a.lines + 1] = "|cffaaaaaaIn practice, waiting like this lost about a quarter less than selling at once on items that bounce back within days.|r"
        end
    else
        a.mode = "cut"
        a.why = SHORT[h.kind] and (falling and "falling, and rarely back at break-even" or "no price history") or "sell at the going price"
        if not SHORT[h.kind] then a.lines[#a.lines + 1] = "Below break-even. For this kind, waiting for the price to come back lost more than selling at the going price in a month of practice trades." end
    end
    if a.mode == "cut" then
        a.price = today
        local when, dear, more = "normal", nil, 0
        if st then when, dear, more = ns.HourNow(st, now) end
        if when == "low" and dear and more >= .02 then
            a.ready, a.at = false, nextHourAt(dear, now)
            a.price = math.floor(today * (1 + more))
            a.wait = ("Sell %02d:00 · usually %d%% dearer then"):format(dear, math.floor(more * 100 + .5))
            a.lines[#a.lines + 1] = ("Now is usually a cheap time for it: around %02d:00 it's usually %d%% dearer, so the loss below uses that price."):format(dear, math.floor(more * 100 + .5))
        else
            a.ready, a.at = true, now
            if when == "high" then a.why = a.why .. ", good hour" end
        end
    end
    a.loss = math.floor((a.price * cut - num(h.each)) * num(h.n))
    if a.mode == "cut" then a.lines[#a.lines + 1] = ("|cffffb060Selling at about %s each loses %s in all.|r"):format(ns.Money(a.price), ns.Money(-math.min(0, a.loss))) end
    return a
end

-- 200-202. When to post something you hold, and whether now is the time and why.
-- Weekly cycles: from 18:00 the evening before the dear day until 22:00 on it, so a listing is live on the day; that
-- window makes it due whatever today's price (unless it's below break-even, then the exit plan says hold). Others: due,
-- overdue or below break-even by its plan, or one of its best-selling hours with the deadline still ahead; otherwise the
-- last of its best hours before the deadline, or a day before it.
-- Returns { ready, why ("due", "overdue", "below break-even", "good hour"), at, window (words), deadline }.
function ns.PostPlan(h)
    local now = ns.now()
    local out = { deadline = h.by }
    local w = MarketTrader_Data.weekly and MarketTrader_Data.weekly[h.id]
    if h.kind == "Weekly cycle" and w then
        local t = date("*t", now); t.hour, t.min, t.sec = 18, 0, 0
        local eve = time(t) + (((num(w[2]) - 1) - ns.Weekday(now)) % 7) * 86400     -- 18:00 the evening before the dear day
        local close = eve + 28 * 3600                                                   -- 22:00 on the dear day
        if now >= eve - 7 * 86400 and now < close - 7 * 86400 then eve, close = eve - 7 * 86400, close - 7 * 86400 end
        out.window = ("%s eve–%s"):format(ns.WEEKDAYS[(num(w[2]) - 1) % 7 + 1]:sub(1, 3), ns.WEEKDAYS[num(w[2]) + 1]:sub(1, 3))
        local below = h.exit and h.exit.below and not h.exit.holdTo
        if now >= eve and now < close then out.ready, out.why, out.at = true, below and "dear day, at break-even" or "due", now
        else out.at = eve end
        if h.status == "Overdue" and not out.ready then out.ready, out.why = true, "overdue" end
        if h.status == "Holding" then out.ready, out.why, out.at = false, nil, h.by end
        -- 219 rule 2: its first window after buying has closed, still under break-even: sell at the going price
        local t2 = date("*t", num(h.ts) > 0 and num(h.ts) or now); t2.hour, t2.min, t2.sec = 18, 0, 0
        local firstEve = time(t2) + (((num(w[2]) - 1) - ns.Weekday(num(h.ts) > 0 and num(h.ts) or now)) % 7) * 86400
        if firstEve + 28 * 3600 <= num(h.ts) then firstEve = firstEve + 7 * 86400 end
        if out.ready and out.why == "dear day, at break-even" then out.price = h.exit and h.exit.breakEven
        elseif h.status ~= "Holding" then
            local a = ns.SellAdvice(h, now >= firstEve + 28 * 3600)
            if a then out.advice, out.ready, out.why, out.at, out.price = a, a.ready, a.ready and a.why or nil, a.at, a.price end
        end
        return out
    end
    if h.status == "Due" then out.ready, out.why = true, "due"
    elseif h.status == "Overdue" then out.ready, out.why = true, "overdue"
    elseif h.status == "Below break-even" then out.ready, out.why = true, "below break-even"
    elseif ns.SellsBestNow and ns.SellsBestNow(h.id) then out.ready, out.why = true, "good hour" end
    local c = ns.CycleOf(h.id)
    if c and num(c[5]) > 0 then                                      -- the last best hour before the deadline
        local t = date("*t", h.by); t.hour, t.min, t.sec = num(c[4]), 0, 0
        local at = time(t)
        if at > h.by then at = at - 86400 end
        out.at = math.max(now, at); out.window = ("%02d:00–%02d:00"):format(num(c[4]), (num(c[4]) + 3) % 24)
    else out.at = math.max(now, h.by - 86400) end
    if out.ready then out.at = now end
    local a = h.status ~= "Holding" and ns.SellAdvice(h) or nil                    -- 219: below break-even
    if a then out.advice, out.ready, out.why, out.at, out.price = a, a.ready, a.ready and a.why or nil, a.at, a.price end
    return out
end
-- 219: the advice for something you hold, for the Sell page: the PostPlan's advice, or nil.
function ns.AdviceFor(id)
    local ok, inv = pcall(ns.Investments)
    local best
    for _, h in ipairs(ok and inv and inv.rows or {}) do
        if h.id == id and not h.noPlan then
            local p = ns.PostPlan(h)
            if p.advice or p.price then best = p; break end
        end
    end
    return best
end

-- 206: whether something you hold is due to post now or within a day, by its plan: the PostPlan, or nil.
function ns.DueToPost(id)
    local ok, inv = pcall(ns.Investments)
    for _, h in ipairs(ok and inv and inv.rows or {}) do
        if h.id == id and not h.noPlan then
            local p = ns.PostPlan(h)
            if p.ready or num(p.at) <= ns.now() + 86400 then return p end
        end
    end
end

-- 173: test realm notes that name this item, for hovers. A list of lines, or nil.
function ns.SpeculativeFor(id)
    local out
    for _, e in ipairs(MarketTrader_Data.speculative or {}) do
        for _, i in ipairs(e[4] or {}) do if i == id then out = out or {}; out[#out + 1] = ("|cffaaaaaaSpeculative (test realm, %s): %s|r"):format(date("%d %b", e[1]), e[2]); break end end
    end
    return out
end
-- 173: the in-game calendar confirms an event when it lists a holiday with the same first word on its first day.
local seenHolidays
function ns.ReadCalendar()
    if not (C_Calendar and C_Calendar.GetNumDayEvents and C_Calendar.GetDayEvent) then return end
    local ok = pcall(function()
        seenHolidays = {}
        local t = C_DateAndTime and C_DateAndTime.GetCurrentCalendarTime and C_DateAndTime.GetCurrentCalendarTime()
        if not t then return end
        for month = 0, 1 do
            for day = 1, 31 do
                for k = 1, num(C_Calendar.GetNumDayEvents(month, day)) do
                    local e = C_Calendar.GetDayEvent(month, day, k)
                    if e and e.title and e.startTime then
                        local at = time({ year = e.startTime.year, month = e.startTime.month, day = e.startTime.monthDay, hour = 12 })
                        seenHolidays[#seenHolidays + 1] = { title = e.title:lower(), day = date("%Y%m%d", at) }
                    end
                end
            end
        end
    end)
    return ok
end
function ns.CalendarConfirms(ev)
    if not seenHolidays then return nil end
    local word = (ev[3]:match("^(%a+)") or ""):lower()
    if word == "feast" then word = "winter" end
    for _, h in ipairs(seenHolidays) do if h.day == date("%Y%m%d", ev[1]) and h.title:find(word, 1, true) then return true end end
    return false
end
