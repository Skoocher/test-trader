-- The Daily, 3 days and Weekly tabs: things to buy now that should sell within that time, at today's prices and within your filters.
local _, ns = ...
local num = ns.num
ns.PERIOD = { Daily = 1, ["3 days"] = 3, Weekly = 7 }
ns.SORTS = { { "Most profit in all", "profit" }, { "Most profit each", "each" }, { "Cheapest first", "price" }, { "Sold in time most often", "hit" } }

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
local KEEP = 20000
function ns.Spendable() return math.max(0, (GetMoney and num(GetMoney()) or 0) - KEEP) end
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
function ns.Intend(id, kind, sell, days)
    ns.DB.intent[id] = { kind = kind, sell = math.floor(num(sell) + .5), by = ns.now() + math.floor((days or 3) * 86400), at = ns.now() }
end
function ns.IntentFor(id)
    local i = ns.DB.intent[id]
    if i and ns.now() - i.at < 2 * 86400 then return i end
    local best
    for _, c in ipairs(MarketTrader_Data.timed or {}) do if c[2] == id and (not best or c[1] < best[1]) then best = c end end
    if best then return { kind = "timed" .. best[1], sell = best[5], by = ns.now() + best[1] * 86400 } end
end

-- filters: { low, high = price of one, each, total = least profit, sort }. Returns the list and how many there were before your filters.
function ns.Timed(days, f)
    local out, all = {}, 0
    local gold = GetMoney and num(GetMoney()) or 0
    f = f or {}
    for _, c in ipairs(MarketTrader_Data.timed or {}) do
        if c[1] == days then
            local id, d, most = c[2], ns.Item(c[2]), c[6]
            local first, cap = (ns.Book(id))[1], c[6]
            if ns.DB.ui.fit and first then most = math.min(most, math.floor(gold / 4 / first[1])) end
            local n, cost = 0, 0
            if most > 0 then n, cost = buy(id, c[3], most) end
            local allow = c[9] or (d and d.pays or 0) * num(MarketTrader_Data.rules and MarketTrader_Data.rules.fee)     -- deposits likely lost on listings that expire first
            local after = c[5] * cut() - allow
            local each = n > 0 and after - cost / n or 0
            if each > 0 then
                all = all + 1
                local r = { id = id, name = ns.GoodName(id), days = days, limit = c[3], price = cost / n, sell = c[5], units = n, each = each, profit = each * n, hit = c[7], falling = c[8] == 1, cap = cap, key = days .. ":" .. id, allow = allow }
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
