-- The Crafting tab: what is worth making, and a list that follows each job from buying to selling on whichever character you are on.
-- Every step waits for your click. Buying takes two: one to ask for the price, one to agree to it.
local _, ns = ...
local num = ns.num
local PLACE = { bank = "At the bank", mail = "At a mailbox", auction = "At the auction house", vendor = "At a vendor", window = "Anywhere", blasted = "In the Blasted Lands" }

local function cut() return 1 - (MarketTrader_Data.cut or 5) / 100 end
local function me() return ns.char or "?" end
local function queue() return ns.DB.queue end
local function pretty(p) p = p:gsub("-", " "); return p:sub(1, 1):upper() .. p:sub(2) end

---------------------------------------------------------------------------------------------------
-- Is now the time to list it? The answer comes from its price, never from how cheap it was to make.
-- Returns { now = true or false, text, price }.
function ns.Timing(id, cost)
    local d, plan = ns.Item(id), ns.PlanPrice(id)
    if not d or not plan then return { now = false, text = "No market price for this one, so check it yourself first.", unknown = true } end
    local base = plan.base
    if cost and base * cut() < cost then
        return { now = false, loss = true, price = plan.price, text = ("Hold. Selling at %s would lose money: each cost %s to make."):format(ns.Money(base), ns.Money(cost)) }
    end
    local later = ns.Later(id, base)
    if later then return { now = false, later = true, price = plan.price, text = ("Hold. The price is %s now. %s"):format(ns.Money(base), later) } end
    local state, why = ns.Advice(d, base)
    if plan.wait then return { now = false, price = plan.price, text = "Hold. " .. plan.why } end
    if state == 1 then return { now = true, price = plan.price, text = ("List it now at %s. %s"):format(ns.Money(plan.price), why) } end
    return { now = false, price = plan.price, text = (state == 3 and "Wait. " or "Hold. ") .. why }
end

-- Does one of the tracker's crafts pass your thresholds today? Also gives what the Crafting page shows with it.
function ns.CraftPasses(c)
    local t = ns.Timing(c[1], c[4])
    local odds, slow = c[14] or c[8], c[12] == 1
    local sell = c[6] == 1 and t.price or c[5]
    local margin = num(c[4]) > 0 and ((sell or c[5]) * cut() / c[4] - 1) * 100 or 100
    local each = c[3] > 0 and c[7] / c[3] or 0
    local hour = ns.PerHour(c[1], each, c[2])
    local strict = c[14] ~= nil                                   -- newer data has looser suggestions too, for your thresholds to pick from
    local ok = (c[6] > 1 or not t.loss) and (not strict or (odds >= (slow and c[6] == 1 and ns.T("coolChance") or ns.T("craftChance")) and margin >= ns.T("craftMargin")
        and c[7] >= ns.T("craftLeast") and (slow or hour >= ns.T("craftHour"))))
    return ok and true or false, t, odds, slow, sell, hour
end

-- What the tracker found worth making, for recipes your characters have. Favourites come first.
function ns.Crafts()
    local out, fav, only = {}, ns.DB.fav or {}, ns.DB.ui.favOnly
    for k, c in ipairs(MarketTrader_Data.crafts or {}) do
        local pass, state, who, has = ns.RecipeFilter(c[10], c[1], c[11])
        if pass and (not only or fav[c[1]]) then
            local ok, t, odds, slow, sell, hour = ns.CraftPasses(c)
            if ok then
                local x = { id = c[1], name = ns.GoodName(c[1]), makes = c[2], units = c[3], cost = c[4], sell = sell, days = c[6], profit = c[7], hit = c[8], why = c[9], prof = c[10], skill = c[11], slow = slow, allow = c[13], state = state, who = who, has = has, at = k,
                    hour = hour, timing = t, odds = odds }
                -- Master Chef: the same ingredients give a little more food, planned at 60% of the real chance.
                local extra = c[10] == "cooking" and ns.ChefExtra(ns.CookOf("cooking", c[1], c[11])) or 0
                if extra > 0 then x.cost = math.floor(c[4] / (1 + extra) + .5); x.profit = c[7] + c[3] * (c[4] - x.cost); x.chef = extra end
                x.fav, x.effect, x.needs = fav[c[1]] or false, ns.Effect(c[1]), ns.NeedsText(c[1])
                x.exp, x.expDay, x.ret = ns.Expected(x.odds, x.profit, x.cost * x.units, x.days)
                x.nowEach, x.perCraft, x.nowHour, x.realCast = ns.NowProfit(c[1])                 -- 111
                out[#out + 1] = x
            end
        end
    end
    local by = ns.DB.ui.craftSort
    table.sort(out, function(a, b)
        if a.fav ~= b.fav then return a.fav end
        if by == "hour" and a.slow ~= b.slow then return b.slow end              -- cooldown crafts can't be repeated, so they come after
        if by == "hour" and (a.nowHour or -1e12) ~= (b.nowHour or -1e12) then return (a.nowHour or -1e12) > (b.nowHour or -1e12) end
        if by == "craft" and (a.perCraft or -1e12) ~= (b.perCraft or -1e12) then return (a.perCraft or -1e12) > (b.perCraft or -1e12) end
        if by ~= "hour" and by ~= "craft" and by ~= "list" and a.expDay ~= b.expDay then return a.expDay > b.expDay end     -- standard: best expected profit a day
        return a.at < b.at
    end)
    ns.MarkBest(out)
    return out
end
function ns.Favourite(id) return ns.DB.fav[id] or false end
function ns.ToggleFavourite(id) ns.DB.fav[id] = not ns.DB.fav[id] or nil; return ns.DB.fav[id] and ns.GoodName(id) .. " is a favourite." or ns.GoodName(id) .. " is no longer a favourite." end

---------------------------------------------------------------------------------------------------
-- The list itself. A job: { id, name, prof, who, left = crafts to go, per = made each time, parts = { id, n, ... }, made, cost, sub = made for another job }

local function crafter(prof, id, skill)
    local chosen = ns.NominatedCrafter and ns.NominatedCrafter(prof, id)         -- the one you picked in the Mail panel's settings
    if chosen then return chosen end
    local line = ns.DB.known[me() .. "/" .. prof]
    if line and ("," .. (line:match("([^|]*)$")) .. ","):find("," .. id .. ",", 1, true) then return me() end
    local state, who = ns.RecipeState(prof, id, skill)
    if state == "known" or state == "unread" then return who, state end
end

local function put(way, crafts, cost, sub)
    local who = crafter(way[3], way[1], way[4])
    if not who then return end
    for _, j in ipairs(queue()) do
        if j.id == way[1] and j.who == who and j.sub == sub then j.left = j.left + crafts; if cost then j.cost = cost end return j end
    end
    local parts = {}
    for k, v in ipairs(way[6]) do parts[k] = v end
    local j = { id = way[1], name = ns.GoodName(way[1]), prof = way[3], who = who, left = crafts, per = ns.PerCraft(way), parts = parts, made = 0, cost = cost, sub = sub, at = ns.now() }
    table.insert(queue(), j)
    return j
end

-- Adds n of a product, and anything your characters should make for it themselves. Returns a message.
-- from: where it was added (110), e.g. "Worth making" or "Craft instead: 64 Elemental Fire".
function ns.AddJob(id, n, from)
    n = math.floor(num(n))
    if n < 1 or n > 100000 then return "Type how many to make, from 1 to 100000." end
    local plan = ns.ShopPlan(id, n, false)
    if not plan then return "There is no recipe for this." end
    local full = ns.ShopPlan(id, n, true)
    local j = put(plan.way, math.ceil(plan.makes / plan.per - 1e-9), full.total > 0 and math.ceil(full.total / full.makes) or nil)
    if not j then return "None of your characters can make this yet." end
    if from then j.from = (j.from == nil or j.from == from) and from or "Several places" end
    for _, r in ipairs(plan.rows) do
        if r.how == "craft" then
            for _, way in ipairs(ns.Recipes(r.id)) do if way[5] == 0 and put(way, math.ceil(r.buy / ns.PerCraft(way)), nil, id) then break end end
        end
    end
    local need = ns.NeedsText(id)
    return ("%d %s added for %s. The steps are under My list.%s%s"):format(plan.makes, j.name, j.who, plan.chef and (" Master Chef is planned at +%d%%, so a few extra are likely."):format(math.floor(plan.chef * 100 + .5)) or "", need and " " .. need or "")
end

-- Before adding: would buying it ready-made cost less than making it? Returns nil if making is fine, else the details.
function ns.CraftCheck(id, n)
    local plan = ns.ShopPlan(id, n, true)
    if not plan or plan.total <= 0 or plan.short > 0 then return end
    local levels = ns.Book(id)
    if not levels or not levels[1] then return end
    local make, buy = plan.total / plan.makes, ns.CostOf(id, plan.makes) / plan.makes
    if buy >= make then return end
    local waits = {}
    for _, r in ipairs(plan.rows) do
        if r.how == "auction" then local a, why = ns.BuyTiming(r.id); if a == "Wait" then waits[#waits + 1] = r.name .. ": " .. why end end
    end
    return { id = id, n = n, makes = plan.makes, name = ns.GoodName(id), make = make, buy = buy, waits = waits,
        text = ("Buying %d %s ready-made costs about %s each. Making them costs about %s each.%s"):format(plan.makes, ns.GoodName(id), ns.Money(buy), ns.Money(make),
            #waits > 0 and " Waiting may help: " .. table.concat(waits, " ") or "") }
end
-- The three answers to that question.
function ns.CraftAnswer(x, answer)
    if answer == "buy" then
        local search = ns.atAuctionHouse and ns.ShopSearch(x.name) or "Open the auction house to buy them."
        return ("Buy %d %s at up to about %s each. %s"):format(x.makes, x.name, ns.Money(math.ceil(x.buy * 1.05)), search)
    elseif answer == "craft" then return ns.AddJob(x.id, x.n, x.from)
    else
        ns.Watch(x.id, true)
        local w = ns.Watched(x.id)
        if w then w.purpose, w.keep = "me", x.makes end
        return ("%s is on your watch list, for you, keeping %d. You'll be told when its ingredients are cheap."):format(x.name, x.makes)
    end
end
function ns.RemoveJob(job)
    for k = #queue(), 1, -1 do if queue()[k] == job or not job.sub and queue()[k].sub == job.id then table.remove(queue(), k) end end
end
local function tidy()
    for k = #queue(), 1, -1 do local j = queue()[k]; if j.left <= 0 and (j.sub or j.made <= 0) then table.remove(queue(), k) end end
end
-- Called when a craft finishes, whoever started it.
function ns.Crafted(spell)
    local id
    for product, s in pairs(ns.DB.spell) do if s == spell then id = product end end
    if not id then return end
    local m = ns.MatsCost and ns.MatsCost(id)
    ns.Log("M", id, ns.GoodName(id), m and m.makes or 1, m and math.floor(m.cost) or 0)            -- 127: for the Ledger
    for _, j in ipairs(queue()) do
        if j.id == id and j.who == me() and j.left > 0 then
            j.left, j.made = j.left - 1, j.made + j.per
            if j.cost then ns.DB.made[id] = { j.cost, ns.now() }; if not j.sub and ns.MadeLot then ns.MadeLot(id, j.per, j.cost, j.at) end end
            tidy()
            if j.left == 0 and not j.sub then ns.Say(("%s finished. %s"):format(j.name, ns.Timing(id, j.cost).text)) end
            return ns.RefreshSoon()
        end
    end
end
function ns.JobListed(id, qty)
    for _, j in ipairs(queue()) do if j.id == id and not j.sub and j.made > 0 then local n = math.min(qty, j.made); j.made, qty = j.made - n, qty - n; if j.made < 1 then j.made = 0 end end end
    tidy()
end
-- What one cost to make in the last month, so it is never listed at a loss.
function ns.MadeCost(id) local m = ns.DB.made[id]; return m and ns.now() - m[2] < 30 * 86400 and m[1] or nil end

---------------------------------------------------------------------------------------------------
-- What each character has to do next, worked out from what everybody holds.

local function sentTo(who, id)
    local n = 0
    for _, s in ipairs(ns.DB.sent) do if s.to == who and s.id == id and s.at > ns.now() - 3 * 86400 then n = n + s.qty end end
    for _, b in ipairs(ns.DB.transit) do if b.char == who and b.id == id and b.at > ns.now() - 3 * 86400 then n = n + b.qty end end
    return n
end
-- bags, bank, mailbox (and on its way there)
local function has(who, id)
    local x = ns.AllStock()[id]
    local w = x and x.who[who] or { 0, 0, 0, 0 }
    return w[1], w[2], w[3] + sentTo(who, id)
end
local function shared(id) local x = ns.AllStock()[id]; local w = x and x.who["Shared bank"]; return w and w[2] or 0 end

-- wants[character][item] = how many its remaining crafts use
local function wants()
    local t, ids = {}, {}
    for _, j in ipairs(queue()) do
        t[j.who] = t[j.who] or {}
        if j.left > 0 then for k = 1, #j.parts, 2 do local id = j.parts[k]; t[j.who][id] = (t[j.who][id] or 0) + j.parts[k + 1] * j.left; ids[id] = true end end
    end
    for who, list in pairs(ns.KitWants and ns.KitWants() or {}) do           -- what your kits should carry: bought or fetched like ingredients
        t[who] = t[who] or {}
        for id, n in pairs(list) do t[who][id] = (t[who][id] or 0) + n; ids[id] = true end
    end
    for who, list in pairs(ns.SupplyWants and ns.SupplyWants() or {}) do     -- 222: the Supply plan's crates, fillings and writs, for its character
        t[who] = t[who] or {}
        for id, n in pairs(list) do t[who][id] = (t[who][id] or 0) + n; ids[id] = true end
    end
    return t, ids
end
local function people() local t = {}; for who in pairs(ns.DB.hold) do if who ~= "Shared bank" then t[who] = true end end; t[me()] = true; return t end
ns.Characters = people
local function words(goods) local t = {}; for k, g in ipairs(goods) do t[k] = g[2] .. " " .. ns.GoodName(g[1]) end return table.concat(t, ", ") end

-- A buying step for n of an item: from a vendor when that's cheaper, otherwise the auction house (now, or wait for its cheap time).
function ns.BuyStep(id, n)
    local levels, cost, left, top = (ns.Book(id)), 0, n, 0
    for _, l in ipairs(levels or {}) do local k = math.min(left, l[2]); if k > 0 then cost, left, top = cost + k * l[1], left - k, l[1] end end
    if left > 0 then cost = cost + left * top end
    local each = ns.VendorPrice(id)
    if each and (top == 0 or each * n <= cost) then
        return { kind = "vendor", place = "vendor", id = id, n = n, cost = each * n, label = "Buy", title = ("Buy %d %s from a vendor"):format(n, ns.GoodName(id)),
            why = ("Vendor: %s each, about %s.%s"):format(ns.Money(each), ns.Money(each * n), ns.BarterCut() > 0 and " Bartering takes 5% off." or ""), where = PLACE.vendor }
    end
    local advice, when = ns.BuyTiming(id)
    local wait = advice == "Wait" and top > 0
    return { kind = "buy", place = "auction", id = id, n = n, cost = cost, label = "Buy", wait = wait, where = PLACE.auction,
        title = (wait and "Wait to buy %d %s" or "Buy %d %s"):format(n, ns.GoodName(id)),
        why = (top == 0 and "Nobody was selling it at the last price update." or ("About %s, up to %s each."):format(ns.Money(cost), ns.Money(top))) .. (when and (" %s: %s"):format(advice, when) or "") }
end

-- 142. Does a craft on My list still pass your Worth making thresholds at today's prices (ingredients bought the cheaper way,
-- deeper listings counted)? nil when it can't be priced; else { ok, each, margin, total, text, why, first }.
local function judge(id, n, per)
    local plan = ns.ShopPlan(id, n, true)
    if not plan or plan.total <= 0 or plan.makes <= 0 then return end
    local d = ns.Item(id)
    local sell = d and (d.min > 0 and d.min or d.usual) or 0
    local back = math.max(sell * (1 - (MarketTrader_Data.cut or 5) / 100), ns.VendorPays and ns.VendorPays(id) or 0)
    if back <= 0 then return end
    local each = back - plan.total / plan.makes
    local secs = ns.CastTime(id)
    local r = { each = each, total = each * plan.makes, margin = each / back * 100, hour = each * math.max(1, num(per)) * 3600 / math.max(.5, num(secs)), makes = plan.makes }
    local fails = {}
    if r.total < ns.T("craftLeast") then fails[#fails + 1] = ("%s in all, under your %s least"):format(ns.Signed(math.floor(r.total)), ns.Money(ns.T("craftLeast"))) end
    if r.margin < ns.T("craftMargin") then fails[#fails + 1] = ("a %d%% margin, under your %d%%"):format(math.floor(r.margin), ns.T("craftMargin")) end
    if r.hour < ns.T("craftHour") then fails[#fails + 1] = ("%s an hour, under your %s"):format(ns.Signed(math.floor(r.hour)), ns.Money(ns.T("craftHour"))) end
    r.ok, r.fails = #fails == 0, fails
    return r
end
function ns.JobVerdict(j)
    if j.sub or j.left <= 0 then return end
    local n = math.max(1, math.floor(j.left * j.per + 1e-9))
    local r = judge(j.id, n, j.per)
    if not r or r.ok then return r end
    r.text = ("|cffffb060%s now: %s each (%d%%)|r"):format(r.each > 0 and "Barely worth it" or "Loses money", ns.Signed(math.floor(r.each)), math.floor(r.margin))
    r.why = "Below your Worth making thresholds: " .. table.concat(r.fails, "; ") .. "."
    -- Fewer might still pay: the most it does at, before dearer listings take over (margin and per hour; the least total waits).
    local lo, hi = 0, n - 1
    while lo < hi do
        local mid = math.ceil((lo + hi) / 2)
        local m = judge(j.id, mid, j.per)
        if m and m.margin >= ns.T("craftMargin") and m.hour >= ns.T("craftHour") then lo = mid else hi = mid - 1 end
    end
    if lo > 0 then r.first = lo; r.why = r.why .. (" Pays on the first %d; after that you're buying dearer ingredients."):format(lo) end
    return r
end

function ns.Steps(who)
    local out, t, ids = {}, wants()
    local mine, everyone, order = t[who] or {}, people(), {}
    for id in pairs(ids) do order[#order + 1] = id end
    table.sort(order)
    local spare, fetch, post, letters = {}, {}, {}, {}
    for _, id in ipairs(order) do
        local bags, bank, mail = has(who, id)
        if who == me() then bank = bank + shared(id) end
        spare[id] = math.max(0, bags - (mine[id] or 0))
        local others = 0
        for c, need in pairs(t) do
            if c ~= who then
                local b, k, m = has(c, id)
                local short = math.max(0, (need[id] or 0) - b - k - m)
                local n = math.min(short, spare[id])
                if n > 0 then post[c] = post[c] or {}; table.insert(post[c], { id, n }); spare[id] = spare[id] - n end
                others = others + short - n
            end
        end
        local take = math.min(bank, math.max(0, (mine[id] or 0) - bags - mail) + others)
        if take > 0 then fetch[#fetch + 1] = { id, take } end
        if mail > 0 then letters[#letters + 1] = { id, mail } end
    end
    local selling = ns.DB.seller
    for _, j in ipairs(queue()) do
        if not j.sub and not ids[j.id] then
            local bags, _, mail = has(who, j.id)
            if mail > 0 and (j.made > 0) then                              -- made to sell: only the next batch, and only once it's time to sell
                local t, pp = ns.Timing(j.id, j.cost), ns.PlanPrice(j.id)
                local lp = t.now and pp and ns.ListPlan(j.id, pp.price, mail + bags, j.cost)
                local n = lp and math.max(0, math.min(mail, (ns.DB.batch[j.id] or lp.batch) - bags)) or 0
                if n > 0 then letters[#letters + 1] = { j.id, n } end
            end
            local n = math.min(bags, math.floor(j.made + 1e-9))
            if n > 0 and selling and selling ~= who and everyone[selling] then post[selling] = post[selling] or {}; table.insert(post[selling], { j.id, n }) end
        end
    end
    if #fetch > 0 then out[#out + 1] = { kind = "fetch", place = "bank", goods = fetch, label = "Take out", title = "Take out of the bank", why = words(fetch) } end
    if #letters > 0 then out[#out + 1] = { kind = "collect", place = "mail", goods = letters, label = "Collect", title = "Collect from the mailbox", why = words(letters) } end
    -- Crafting, with what is in the bags. Things made for another job come first.
    local pool = {}
    for pass = 1, 2 do
        for _, j in ipairs(queue()) do
            if j.who == who and j.left > 0 and (j.sub ~= nil) == (pass == 1) then
                local k = j.left
                for p = 1, #j.parts, 2 do
                    local id = j.parts[p]
                    pool[id] = pool[id] or (has(who, id))
                    k = math.min(k, math.floor(pool[id] / j.parts[p + 1]))
                end
                if k > 0 then
                    for p = 1, #j.parts, 2 do pool[j.parts[p]] = pool[j.parts[p]] - k * j.parts[p + 1] end
                    local need = ns.NeedsText(j.id)
                    out[#out + 1] = { kind = "craft", place = "window", job = j, n = k, label = "Craft", title = ("Craft %d %s"):format(math.floor(k * j.per + 1e-9), j.name),
                        why = pretty(j.prof) .. "." .. (k < j.left and (" %d more need ingredients first."):format(math.floor((j.left - k) * j.per + 1e-9)) or "") .. (need and " |cffffb060" .. need .. "|r" or "") }
                end
            end
        end
    end
    if who == me() and ns.Instead then                                              -- 147: chosen on the Sell page instead of posting
        local banked, bagged = {}, {}
        for bag = 0, 4 do
            for slot = 1, num(C_Container.GetContainerNumSlots(bag)) do
                local c = C_Container.GetContainerItemInfo(bag, slot)
                if c and c.itemID and not c.isBound then bagged[c.itemID] = (bagged[c.itemID] or 0) + math.max(1, num(c.stackCount)) end
            end
        end
        for id, dest in pairs(ns.Instead()) do
            local n = bagged[id] or 0
            local keepN = ns.KeepOnHand and ns.KeepOnHand(id)                       -- 151: the kept amount stays
            if keepN then n = math.max(0, n - math.max(0, keepN - (ns.InBank and ns.InBank(id) or 0))) end
            if n > 0 then
                if dest == "bank" then banked[#banked + 1] = { id, n }
                elseif dest ~= who and everyone[dest] then post[dest] = post[dest] or {}; table.insert(post[dest], { id, n }) end
            end
        end
        if #banked > 0 then table.sort(banked, function(a, b) return a[1] < b[1] end); out[#out + 1] = { kind = "deposit", place = "bank", goods = banked, label = "Deposit", title = "Put in the bank", why = words(banked) } end
    end
    for c, goods in pairs(post) do out[#out + 1] = { kind = "send", place = "mail", to = c, goods = goods, label = "Send", title = "Send to " .. c, why = words(goods) } end
    if who == me() then
        -- Buying: whatever is missing once everybody's goods, letters and the things you are still making are counted.
        for _, id in ipairs(order) do
            local need, got = 0, shared(id)
            for c in pairs(t) do need = need + (t[c][id] or 0) end
            for c in pairs(everyone) do local b, k, m = has(c, id); got = got + b + k + m end
            for _, j in ipairs(queue()) do if j.id == id then got = got + j.left * j.per end end
            local n = need - got
            if n > 0 then
                out[#out + 1] = ns.BuyStep(id, n)
            end
        end
    end
    for _, j in ipairs(queue()) do
        if not j.sub and j.made > 0 then
            local bags = has(who, j.id)
            if bags > 0 and (not selling or selling == who or not everyone[selling]) then
                local when = ns.Timing(j.id, j.cost)
                if when.now then out[#out + 1] = { kind = "list", place = "auction", id = j.id, n = math.min(bags, math.floor(j.made + 1e-9)), label = "List", title = ("List %d %s"):format(math.min(bags, math.floor(j.made + 1e-9)), j.name), why = when.text } end
            end
        end
    end
    for _, r in ipairs(ns.CooldownRows()) do                     -- a cooldown that's ready and pays
        if r.who == who and r.ready <= ns.now() and num(r.worth) > 0 and not r.salt then
            out[#out + 1] = { kind = "cooldown", place = "window", id = r.product, n = r.per, label = "Add", title = r.name .. " is ready", why = ns.WorthText(r) }
        end
    end
    local b, ready
    if ns.KitHandin then b, ready = ns.KitHandin(who) end
    if b and ready then out[#out + 1] = { kind = "handin", place = "blasted", label = "Where?", title = ("Hand the parts to Bloodmage %s for %s"):format(b[3], b[1]), why = ("At the north entrance of the Blasted Lands. %s for an hour."):format(b[2]), giver = b[3], buff = b[1], n = 1, id = ns.IdFromName(b[1]) } end
    for _, s in ipairs(out) do s.who, s.where = who, PLACE[s.place] end
    return out
end
-- Empties My list: every job, and the kits' shopping. Anything already bought stays yours.
function ns.ClearJobs()
    local n = #queue()
    for k = #queue(), 1, -1 do table.remove(queue(), k) end
    if ns.ClearKitBuys then ns.ClearKitBuys() end
    return n
end

-- Everything for the page: your steps, the other characters' steps, then each job and whether to sell it yet.
-- The list as a tree: each character that crafts, then its next steps, then each craft with what goes into it,
-- down to the ingredients. A character's group folds shut when you click its heading (until you log out).
ns.folded = ns.folded or {}
function ns.ToggleFold(who) ns.folded[who] = not ns.folded[who] or nil end
local function heldBy(who, id)
    local x = ns.AllStock()[id]; local w = x and x.who[who]
    return w and w[1] + w[2] + w[3] or 0
end
function ns.JobRows()
    local out = {}
    local function jobRow(j, depth)
        local when = not j.sub and ns.Timing(j.id, j.cost)
        local need, cheaper = ns.NeedsText(j.id), not j.sub and j.made <= 0 and j.left > 0 and ns.CraftCheck(j.id, math.max(1, math.floor(j.left * j.per)))
        local top = j
        while top.sub do local up; for _, q in ipairs(queue()) do if q.id == top.sub and q.who == top.who and not up then up = q end end; if not up then break end; top = up end
        local verdict = ns.JobVerdict(top)
        local warned = verdict and not verdict.ok
        -- 143: a sub-craft that's cheaper to buy ready-made than to make gets a Buy of its own (and its ingredients none)
        local subBuy = j.sub and j.left > 0 and ns.CraftCheck(j.id, math.max(1, math.floor(j.left * j.per + 1e-9)))
        local function buyRow(id, n)
            local st = ns.BuyStep(id, n)
            st.who, st.margin, st.jobName = me(), verdict and verdict.total, ns.GoodName(top.id)
            if warned then st.wait, st.warned, st.why = true, ("%s each, %s"):format(ns.Signed(math.floor(verdict.each)), table.concat(verdict.fails, "; ")), "|cffffb060Not suggested: the " .. ns.GoodName(top.id) .. " is below your thresholds.|r " .. st.why end
            if j.who ~= me() then st.why = st.why .. " Arrives in this character's mailbox, to send on to " .. j.who .. "." end
            return st
        end
        local own = subBuy and math.max(0, math.floor(j.left * j.per + 1e-9) - heldBy(j.who, j.id))
        out[#out + 1] = { job = j, depth = depth, step = own and own > 0 and buyRow(j.id, own) or nil, title = ("%s%s  |cffaaaaaa%s%s|r"):format(("   "):rep(depth), j.name, j.left > 0 and math.floor(j.left * j.per + 1e-9) .. " to make" or "all made", j.made > 0 and ", " .. math.floor(j.made + 1e-9) .. " to sell" or ""),
            deal = subBuy and ("|cffffb060Cheaper to buy: %s vs %s to make|r"):format(ns.Money(subBuy.buy), ns.Money(subBuy.make)) or j.sub and "For the " .. ns.GoodName(j.sub) or warned and verdict.text or cheaper and "|cffffb060Cheaper to buy right now|r" or ("|cff%s%s|r"):format(when.now and "8fd0ae" or "ffd100", when.now and "Good time to sell" or "Not the time to sell"),
            why = (warned and verdict.why .. " " or "") .. (cheaper and cheaper.text .. " " or "") .. (when and (j.cost and ("Costs about %s each. "):format(ns.Money(j.cost)) or "") .. when.text or "Used up by that craft.") .. (need and " |cffffb060" .. need .. "|r" or "") }
        -- What goes into it: each ingredient for the crafts still to do, what this character holds, and what's still needed.
        if j.left > 0 then
            for k = 1, #j.parts, 2 do
                local id, n = j.parts[k], math.ceil(j.parts[k + 1] * j.left - 1e-9)
                local made = false
                for _, s in ipairs(queue()) do if s.sub == j.id and s.id == id and s.who == j.who then made = true end end
                if not made then
                    local have = heldBy(j.who, id)
                    local st = have < n and not subBuy and buyRow(id, n - have) or nil
                    out[#out + 1] = { part = true, depth = depth + 1, title = ("%s|cffffffff%d %s|r"):format(("   "):rep(depth + 1), n, ns.GoodName(id)), step = st,
                        deal = have >= n and "|cff8fd0aeHas them|r" or ("|cffffd100Has %d, needs %d more|r"):format(have, n - have), why = st and st.why or "" }
                end
            end
        end
        for _, s in ipairs(queue()) do if s.sub == j.id and s.who == j.who then jobRow(s, depth + 1) end end
    end
    -- Everybody with something to do: you first, then the others by name.
    local names, seen = {}, {}
    local function add(who) if who and not seen[who] then seen[who] = true; names[#names + 1] = who end end
    for _, j in ipairs(queue()) do add(j.who) end
    for who in pairs(people()) do add(who) end
    for who in pairs(ns.KitWants and ns.KitWants() or {}) do add(who) end
    table.sort(names, function(a, b) if (a == me()) ~= (b == me()) then return a == me() end return a < b end)
    for _, who in ipairs(names) do
        local steps, jobs = ns.Steps(who), {}
        for _, j in ipairs(queue()) do if j.who == who and not j.sub then jobs[#jobs + 1] = j end end
        local kit = ns.KitWants and ns.KitWants()[who]
        if #steps > 0 or #jobs > 0 or (kit and next(kit)) then
            local shut = ns.folded[who]
            out[#out + 1] = { head = who, title = ("|cffffd100%s %s|r"):format(shut and "+" or "-", who == me() and who .. " (you)" or who),
                deal = ("%d %s, %d %s"):format(#jobs, #jobs == 1 and "craft" or "crafts", #steps, #steps == 1 and "step" or "steps"), why = shut and "Click to open." or "" }
            if not shut then
                for _, s in ipairs(steps) do out[#out + 1] = { depth = 1, title = "   " .. s.title, deal = who == me() and s.where or "|cffffd100On " .. who .. "|r, " .. s.where:lower(), why = s.why, step = who == me() and s or nil } end
                if kit then
                    local t = {}
                    for id, n in pairs(kit) do t[#t + 1] = n .. " " .. ns.GoodName(id) end
                    table.sort(t)
                    if #t > 0 then out[#out + 1] = { kit = who, depth = 1, title = ("   Kit  |cffaaaaaacarry %s|r"):format(table.concat(t, ", ")), deal = "|cff8fd0aeBuying only what's missing|r", why = "From the Kits page. Everything your characters hold counts, except what's on auction." } end
                end
                -- 110: grouped by where each craft came from, so a whole group can go at once.
                local groups, order = {}, {}
                for _, j in ipairs(jobs) do
                    local from = j.from or "Added before this update"
                    if not groups[from] then groups[from] = {}; order[#order + 1] = from end
                    table.insert(groups[from], j)
                end
                for _, from in ipairs(order) do
                    local g, value = groups[from], 0
                    for _, j in ipairs(g) do local d = ns.Item(j.id); if d and j.cost and d.min > 0 then value = value + (d.min * (1 - (MarketTrader_Data.cut or 5) / 100) - j.cost) * j.left * j.per end end
                    out[#out + 1] = { group = g, from = from, who = who, depth = 1, title = ("   |cffd8c98aFrom %s|r"):format(from),
                        deal = ("%d %s%s"):format(#g, #g == 1 and "craft" or "crafts", value ~= 0 and " · " .. ns.Signed(value) or ""), why = "Remove takes every craft in this group off the list, with the ingredient crafts made for them." }
                    for _, j in ipairs(g) do jobRow(j, 2) end
                end
            end
        end
    end
    return out
end

---------------------------------------------------------------------------------------------------
-- Doing a step. Each of these starts from your click.

local deal, mailing, collecting
function ns.Offer() return deal end

local waiting
local function buy(s, say, tries)
    if not ns.atAuctionHouse then return say("Open the auction house first.") end
    if ns.Scanning() then return say("Wait for the scan to finish.") end
    -- 177: one request at a time. Asking while a search or the last purchase is still with the auction house gets
    -- "Internal auction error", so wait for it (up to 10 seconds), then send.
    tries = tries or 0
    local busy = (tries < 20 and ns.AHBusy and ns.AHBusy()) or (C_AuctionHouse.IsThrottledMessageSystemReady and not C_AuctionHouse.IsThrottledMessageSystemReady())
        or (ns.lastCancel and GetTime and GetTime() - ns.lastCancel < 1)                 -- a search gets 2 seconds to answer
    if busy and not (deal and deal.id == s.id and deal.stage == "offer") then
        if tries >= 100 then waiting = nil; return say("The auction house is still busy. Press Buy again in a moment.") end
        if tries == 0 then say("Waiting for the auction house...") end
        waiting = s
        return C_Timer.After(.1, function() if waiting == s then buy(s, say, tries + 1) end end)
    end
    waiting = nil
    if deal and deal.id == s.id and deal.stage == "offer" then
        deal.stage = "buying"; say("Buying...")
        return C_AuctionHouse.ConfirmCommoditiesPurchase(deal.id, deal.n)
    end
    if deal and deal.stage == "buying" then return say("Still buying the last one. Try again in a moment.") end
    local stack = select(8, C_Item.GetItemInfo(s.id))
    if num(stack) == 1 then return say(ns.GoodName(s.id) .. " doesn't stack, so it can't be bought from here. Search for it on the game's Browse tab.") end
    if deal then pcall(C_AuctionHouse.CancelCommoditiesPurchase); ns.lastCancel = GetTime and GetTime() or 0 end
    local this = { id = s.id, n = s.n, cost = s.cost, limit = s.limit, note = s.note, whose = s.whose, name = ns.GoodName(s.id), say = say, stage = "asking", margin = s.margin, jobName = s.jobName }
    deal = this
    say("Asking for the price...")
    C_AuctionHouse.StartCommoditiesPurchase(s.id, s.n)
    C_Timer.After(5, function()
        if deal ~= this or this.stage ~= "asking" then return end
        deal = nil
        ns.Levels(s.id, function() ns.Refresh() end)                    -- the game sometimes wants to have looked at the item first
        say("No answer. Press Buy again.")
    end)
end
function ns.DealPrice(total)
    if not deal or deal.stage == "buying" or num(total) <= 0 then return end
    deal.total = num(total)
    if num(deal.limit) > 0 and deal.total / deal.n > deal.limit * 1.001 then              -- dearer than the trade allows: no Confirm
        deal.stage = "dear"
        pcall(C_AuctionHouse.CancelCommoditiesPurchase); ns.lastCancel = GetTime and GetTime() or 0
        if ns.pendingIntent then ns.pendingIntent[deal.id] = nil end
        deal.say(("%d %s would cost %s, %s each: over %s limit of %s each. Nothing was bought. Lower How many, or wait for the price."):format(deal.n, deal.name, ns.Money(deal.total), ns.Money(deal.total / deal.n), deal.whose or "the trade's", ns.Money(deal.limit)))
        deal = nil; ns.Refresh(); return
    end
    deal.stage = "offer"
    if deal.margin and num(deal.cost) > 0 and deal.total > deal.cost and deal.margin - (deal.total - deal.cost) < ns.T("craftLeast") then     -- 143: this price sinks the craft
        deal.note = ("At this price the %s drop below your thresholds (%s more than planned)."):format(deal.jobName or "craft", ns.Money(deal.total - deal.cost))
    end
    local dear = num(deal.cost) > 0 and deal.total > deal.cost * 1.1
    deal.warn = dear or deal.note ~= nil                                                  -- 145: Confirm turns orange
    deal.say(("%d %s for %s, %s each. Press Confirm to buy.%s%s"):format(deal.n, deal.name, ns.Money(deal.total), ns.Money(deal.total / deal.n),
        dear and (" |cffffb060That is %d%% more than expected.|r"):format(math.floor((deal.total / deal.cost - 1) * 100 + .5)) or "", deal.note and " |cffffb060" .. deal.note .. "|r" or ""))
    ns.Refresh()
end
function ns.DealDone(ok)
    local d = deal
    deal = nil
    if d then d.say(ok and ("Bought %d %s. Collect them from your mailbox."):format(d.n, d.name) or "The price changed or there weren't enough. Nothing was bought. Press Buy to try again."); ns.Refresh() end
end
function ns.DealClosed() deal = nil end
ns.BuyGoods = buy

local function vendor(s, say)
    if not ns.atMerchant then return say("Open a vendor who sells it first.") end
    for i = 1, num(GetMerchantNumItems()) do
        if GetMerchantItemID(i) == s.id then
            local m = C_MerchantFrame.GetItemInfo(i) or {}
            local bundle, most = math.max(1, num(m.stackCount)), math.max(1, num(GetMerchantItemMaxStack and GetMerchantItemMaxStack(i)))
            local n = math.ceil(s.n / bundle) * bundle
            if num(m.numAvailable) >= 0 then n = math.min(n, num(m.numAvailable) * bundle) end
            if n <= 0 then return say("This vendor has sold out.") end
            if num(m.price) / bundle * n > num(GetMoney()) then return say(("You need %s for that."):format(ns.Money(num(m.price) / bundle * n))) end
            local left = n
            while left > 0 do
                if most < bundle then BuyMerchantItem(i); left = left - bundle
                else local k = math.min(left, math.floor(most / bundle) * bundle); BuyMerchantItem(i, k); left = left - k end
            end
            return say(("Bought %d %s for %s."):format(n, ns.GoodName(s.id), ns.Money(num(m.price) / bundle * n)))
        end
    end
    say("This vendor doesn't sell it.")
end

local function freeSlots() local n = 0; for bag = 0, 4 do local free, family = C_Container.GetContainerNumFreeSlots(bag); if num(family) == 0 then n = n + num(free) end end return n end

-- Takes only the goods on the list out of the mailbox. Letters that ask for payment are left alone.
local function collect(s, say)
    if not ns.atMail then return say("Open a mailbox first.") end
    if collecting then return end
    local want, got = {}, {}                                         -- how many of each to take; attachments come whole, so it may be a little more
    for _, g in ipairs(s.goods) do want[g[1]] = (want[g[1]] or 0) + g[2] end
    -- n: units still to take, first: the next attachment, all: every unit of these goods in the mailbox
    local function look()
        local n, first, all = 0, nil, 0
        for i = 1, num((GetInboxNumItems())) do
            local _, _, _, _, _, cod, _, items = GetInboxHeaderInfo(i)
            if num(items) > 0 and num(cod) == 0 then
                for a = 1, (ATTACHMENTS_MAX_RECEIVE or 16) do
                    local _, id, _, count = GetInboxItem(i, a)
                    if id and want[id] then
                        all = all + math.max(1, num(count))
                        if (got[id] or 0) < want[id] then n = n + math.max(1, num(count)); first = first or { i, a, id, math.max(1, num(count)) } end
                    end
                end
            end
        end
        return n, first, all
    end
    if look() == 0 then return say("Not here yet. Letters between characters can take an hour.") end
    collecting = true
    local function finish(why)
        collecting = nil
        local taken, short = 0, 0
        for id, n in pairs(want) do taken = taken + (got[id] or 0); short = short + math.max(0, math.min(n - (got[id] or 0), n)) end
        local left = why ~= "" and look() or 0
        pcall(ns.ScanMailGoods); pcall(ns.Hold); ns.Refresh()
        say(("Collected %d.%s"):format(taken, left > 0 and (" %d left: %s."):format(left, why) or ""))
    end
    local function step(tries)
        if not ns.atMail then return finish("the mailbox was closed") end
        local n, at, all = look()
        if n == 0 then return finish("") end
        if freeSlots() == 0 then return finish("your bags are full") end
        if tries >= 3 then return finish("the game didn't answer") end
        TakeInboxItem(at[1], at[2])
        local function wait(k)
            if select(3, look()) < all then got[at[3]] = (got[at[3]] or 0) + at[4]; return step(0) end
            if k >= 10 then return step(tries + 1) end
            C_Timer.After(.3, function() wait(k + 1) end)
        end
        C_Timer.After(.3, function() wait(1) end)
    end
    step(0)
end

-- Puts up to 12 stacks in a letter to one of your own characters and sends it, then carries on until everything is on its way.
local MOST = 12
local function send(s, say)
    if not ns.atMail then return say("Open a mailbox first.") end
    if mailing then return end
    if s.to == me() or not people()[s.to] then return say("That isn't one of your characters.") end
    if InCombatLockdown() or CursorHasItem() then return say("Finish what you're doing first.") end
    for k = 1, MOST do if HasSendMailItem and HasSendMailItem(k) then return say("There is already something attached to a letter. Send or remove it first.") end end
    local left, sent = {}, {}
    for k, g in ipairs(s.goods) do left[k] = { g[1], g[2] } end
    local letter
    local function finish(why)
        mailing = nil
        pcall(ns.Hold); ns.Refresh()
        say((#sent > 0 and ("Sent to %s: %s."):format(s.to, words(sent)) or "Nothing was sent.") .. (why and " " .. why or ""))
    end
    function letter()
        if not ns.atMail then return finish("The mailbox was closed.") end
        local slot, load = 0, {}
        for _, g in ipairs(left) do
            for bag = 0, 5 do
                for x = 1, num(C_Container.GetContainerNumSlots(bag)) do
                    local c = g[2] > 0 and slot < MOST and C_Container.GetContainerItemInfo(bag, x)
                    if c and c.itemID == g[1] and not c.isLocked and not c.isBound then
                        local count = math.max(1, num(c.stackCount))
                        local n = math.min(count, g[2])
                        if n < count then C_Container.SplitContainerItem(bag, x, n) else C_Container.PickupContainerItem(bag, x) end
                        if CursorHasItem() then ClickSendMailItemButton(slot + 1) end
                        if CursorHasItem() then ClearCursor()
                        else slot = slot + 1; g[2] = g[2] - n; load[#load + 1] = { g[1], n } end
                    end
                end
            end
        end
        if slot == 0 then return finish() end
        if num(GetSendMailPrice()) > num(GetMoney()) then if ClearSendMail then ClearSendMail() end return finish("You can't afford the postage.") end
        mailing = { load = load, done = function(ok)
            mailing = { done = function() end }
            if not ok then if ClearSendMail then ClearSendMail() end return finish("The game refused the letter.") end
            for _, g in ipairs(load) do
                table.insert(ns.DB.sent, { to = s.to, id = g[1], qty = g[2], at = ns.now() })
                ns.Log("O", g[1], ns.GoodName(g[1]), g[2], 0, s.to)                         -- 127: for the Ledger
                local same; for _, x in ipairs(sent) do if x[1] == g[1] then x[2] = x[2] + g[2]; same = true end end
                if not same then sent[#sent + 1] = { g[1], g[2] } end
            end
            C_Timer.After(.5, letter)
        end }
        local this = mailing
        say("Sending...")
        SendMail(s.to, "Market Trader", "")
        C_Timer.After(10, function() if mailing == this then this.done(false) end end)
    end
    mailing = { done = function() end }
    letter()
end
function ns.CollectGoods(goods, say) return collect({ goods = goods }, say) end
function ns.MailSent(ok) if mailing then mailing.done(ok) end end
-- Goods that have reached the mailbox are counted there from now on.
function ns.MailArrived(list)
    for k = #ns.DB.sent, 1, -1 do local s = ns.DB.sent[k]; if s.to == me() and list[s.id] or s.at < ns.now() - 3 * 86400 then table.remove(ns.DB.sent, k) end end
end

local LINE = { alchemy = 171, blacksmithing = 164, leatherworking = 165, tailoring = 197, engineering = 202, enchanting = 333, cooking = 185, ["first-aid"] = 129, mining = 186 }
-- 100. The spell that opens each profession's window (Smelting for mining), by its name in your game's language.
local OPENS = { alchemy = 2259, blacksmithing = 2018, leatherworking = 2108, tailoring = 3908, engineering = 4036, enchanting = 7411, cooking = 2550, ["first-aid"] = 3273, mining = 2656 }
local ENGLISH = { alchemy = "Alchemy", blacksmithing = "Blacksmithing", leatherworking = "Leatherworking", tailoring = "Tailoring", engineering = "Engineering", enchanting = "Enchanting", cooking = "Cooking", ["first-aid"] = "First Aid", mining = "Smelting" }
function ns.ProfSpell(prof)
    local id = OPENS[prof]
    local name = id and (C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(id) or GetSpellInfo and (GetSpellInfo(id)))
    return name or ENGLISH[prof] or pretty(prof)
end
-- Is this profession's window open and ready?
function ns.ProfOpen(prof)
    local T = C_TradeSkillUI
    local ok, base = pcall(function() return T.IsTradeSkillReady() ~= false and T.GetBaseProfessionInfo() or {} end)
    local line = LINE[prof]
    return ok and base and (num(base.professionID) == line or num(base.parentProfessionID) == line) or false
end
-- A Craft pressed with the window shut opens it (the button casts the profession), then crafts once it's ready.
ns.craftWhenOpen = nil
function ns.CraftWhenOpen(s, say) ns.craftWhenOpen = { s = s, say = say, at = ns.now() } end
local craft
function ns.ProfWindowReady()
    local w = ns.craftWhenOpen
    if not w or ns.now() - w.at > 20 or not ns.ProfOpen(w.s.job.prof) then return end
    ns.craftWhenOpen = nil
    craft(w.s, w.say)
end
craft = function(s, say)
    local T = C_TradeSkillUI
    if not ns.ProfOpen(s.job.prof) then
        ns.CraftWhenOpen(s, say)
        return say(("Opening %s: it crafts as soon as the window is ready. If it doesn't open, open it yourself and press Craft."):format(ns.ProfSpell(s.job.prof)))
    end
    local spell = ns.DB.spell[s.job.id]
    if not spell then return say("The addon is still reading your recipes. Try again in a moment.") end
    T.CraftRecipe(spell, s.n)
    say(("Crafting %d %s. Stay still until it finishes."):format(s.n * s.job.per, s.job.name))
end

-- 147. Moves these from the bags into the bank, one stack at a time. Only from your click, with the bank open.
local depositing
function ns.Deposit(goods, say)
    say = say or ns.Say
    if not ns.atBank then return say("Open your bank first.") end
    if depositing then return end
    local want, slots = {}, {}
    for _, g in ipairs(goods) do want[g[1]] = true end
    for bag = 0, 4 do
        for slot = 1, num(C_Container.GetContainerNumSlots(bag)) do
            local c = C_Container.GetContainerItemInfo(bag, slot)
            if c and want[c.itemID] and not c.isLocked then slots[#slots + 1] = { bag, slot, c.itemID, math.max(1, num(c.stackCount)) } end
        end
    end
    if #slots == 0 then return say("Nothing to put in the bank.") end
    depositing = true
    local k, moved = 0, {}
    local function step()
        k = k + 1
        if not ns.atBank or k > #slots then
            depositing = nil
            pcall(ns.Hold); ns.Refresh()
            local t = {}; for id, n in pairs(moved) do t[#t + 1] = n .. " " .. ns.GoodName(id) end; table.sort(t)
            return say(#t > 0 and "Put in the bank: " .. table.concat(t, ", ") .. "." or "Nothing was moved.")
        end
        local x = slots[k]
        C_Container.UseContainerItem(x[1], x[2])
        moved[x[3]] = (moved[x[3]] or 0) + x[4]
        C_Timer.After(.15, step)
    end
    step()
end

function ns.DoStep(s, say)
    if s.who ~= me() then return end
    if s.kind == "fetch" then
        for _, g in ipairs(s.goods) do ns.Pull(g[1], math.max(ns.Pulling(g[1]), g[2])) end
        if ns.atBank then return ns.TakeOut(say) end
        local _, need, free = ns.PullNeeds()
        return say("They will come out when you open the bank." .. (need > free and (" |cffffb060You need %d more free bag slots.|r"):format(need - free) or ""))
    elseif s.kind == "buy" then return buy(s, say)
    elseif s.kind == "vendor" then return vendor(s, say)
    elseif s.kind == "collect" then return collect(s, say)
    elseif s.kind == "send" then return send(s, say)
    elseif s.kind == "deposit" then return ns.Deposit(s.goods, say)
    elseif s.kind == "craft" then return craft(s, say)
    elseif s.kind == "cooldown" then return say(ns.AddJob(s.id, s.n, "Cooldowns"))
    elseif s.kind == "handin" then return say(("Talk to Bloodmage %s at the north entrance of the Blasted Lands and hand in the parts. You get %s."):format(s.giver, s.buff))
    elseif s.kind == "list" then
        for _, r in ipairs(ns.SellList()) do
            if r.id == s.id and not r.bank then r.qty = math.min(s.n, r.have); ns.OpenSide(); ns.Prepare(r); return say("It's ready in the Sell page. Check it, then click Post.") end
        end
        say("It isn't in your bags.")
    end
end

-- Arriving somewhere the list needs: chosen goods come out of the bank by themselves, and the rest gets one line in chat.
function ns.ArriveAt(place)
    if #queue() == 0 then return end
    local t = {}
    for _, s in ipairs(ns.Steps(me())) do
        if s.place == place then
            if s.kind == "fetch" and ns.DB.autopull ~= false then for _, g in ipairs(s.goods) do ns.Pull(g[1], math.max(ns.Pulling(g[1]), g[2])) end
            else t[#t + 1] = s.kind == "collect" and "collect " .. s.why or s.title:sub(1, 1):lower() .. s.title:sub(2) .. (s.kind == "send" and ": " .. s.why or "") end
        end
    end
    if #t > 0 then ns.Say(("crafting list: %s. Type /mkt craft."):format(table.concat(t, "; "))) end
end
function ns.TellJobs()
    if #queue() == 0 then return end
    local steps = ns.Steps(me())
    if steps[1] then ns.Say(("%s has %d crafting %s to do. First: %s (%s). Type /mkt craft."):format(me(), #steps, #steps == 1 and "step" or "steps", steps[1].title:sub(1, 1):lower() .. steps[1].title:sub(2), steps[1].where:lower())) end
end
