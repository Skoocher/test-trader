-- Who holds what: bags, bank, mailbox and auctions for every character, plus undercut auctions and disenchants.
local _, ns = ...
local num, clean = ns.num, ns.clean
local DAY = 86400

-- Adds an item to a list kept as { [id] = { count, name } }.
local function put(list, id, n, name)
    local e = list[id]
    if e then e[1] = e[1] + n else list[id] = { n, (clean(name):gsub("[:,]", " ")) } end
end
local function pack(list)
    local t = {}
    for id, e in pairs(list or {}) do if e[1] > 0 then t[#t + 1] = id .. ":" .. e[1] .. ":" .. e[2] end end
    table.sort(t)
    return table.concat(t, ",")
end
local function nameOf(id, link)
    local d = ns.Item(id)
    return d and d.name or link and link:match("%[(.-)%]") or ns.DB.names[id] or C_Item.GetItemInfo(id) or ("Item " .. id)
end
ns.NameOf = nameOf

-- Everything in these bags that could be traded. Soulbound items are left out unless asked for.
local function scan(first, last, bound)
    local out = {}
    for bag = first, last do
        for slot = 1, num(C_Container.GetContainerNumSlots(bag)) do
            local c = C_Container.GetContainerItemInfo(bag, slot)
            if c and c.itemID and (bound or not c.isBound) then put(out, c.itemID, math.max(1, num(c.stackCount)), c.itemName or nameOf(c.itemID, c.hyperlink)) end
        end
    end
    return out
end

-- The bank can only be read while it is open, so remember it and keep the counts right afterwards.
function ns.ScanBank()
    if not ns.atBank or not ns.char then return end
    local B = Enum.BagIndex or {}
    ns.DB.bank[ns.char] = scan(B.CharacterBankTab_1 or 6, B.CharacterBankTab_9 or 14)
    local shared = scan(B.AccountBankTab_1 or 15, B.AccountBankTab_9 or 23)
    ns.DB.hold["Shared bank"] = next(shared) and table.concat({ "H", ns.now(), "Shared bank", "", pack(shared), "", "" }, "|") or nil
end

local function bank()
    local out = {}
    local function check(id, name)
        local n = num(C_Item.GetItemCount(id, true, false, true)) - num(C_Item.GetItemCount(id))
        if n > 0 then out[id] = { n, name } end
    end
    for id, e in pairs(ns.DB.bank[ns.char] or {}) do check(id, e[2]) end
    for id, d in pairs(MarketTrader_Data.items) do if not out[id] then check(id, (clean(d[1]):gsub("[:,]", " "))) end end
    return out
end

function ns.ScanMailGoods()
    local out = {}
    for i = 1, num((GetInboxNumItems())) do
        local _, _, _, _, _, cod, _, items = GetInboxHeaderInfo(i)
        if num(items) > 0 and num(cod) == 0 then
            for a = 1, (ATTACHMENTS_MAX_RECEIVE or 16) do
                local name, id, _, count = GetInboxItem(i, a)
                if id then put(out, id, math.max(1, num(count)), name) end
            end
        end
    end
    ns.DB.mail[ns.char] = pack(out)
    ns.MailArrived(out)
end

-- Each character's professions and skill, so you are only shown crafts that somebody can make.
local SKILL = { [171] = "alchemy", [164] = "blacksmithing", [165] = "leatherworking", [197] = "tailoring", [202] = "engineering", [333] = "enchanting", [185] = "cooking", [129] = "first-aid", [186] = "mining", [182] = "herbalism" }
function ns.ReadProfessions()
    if not ns.char or not GetProfessions or not GetProfessionInfo then return end
    local t, any = {}, false
    for k, index in pairs({ GetProfessions() }) do
        local _, _, rank, _, _, _, line = GetProfessionInfo(index)
        if SKILL[num(line)] then t[SKILL[num(line)]] = math.max(1, num(rank)); any = true end
    end
    if any or ns.DB.prof[ns.char] then ns.DB.prof[ns.char] = t end
end
-- True if one of your characters has the profession. Unknown until at least one character has been read.
function ns.Has(prof)
    local read = false
    for _, t in pairs(ns.DB.prof) do read = true; if t[prof] then return true end end
    return not read
end
function ns.CanMake(c)
    if c[1] == "disenchant" and not ns.Has("enchanting") then return false end
    return not c[11] or ns.Has(c[11])
end

-- One line per character, always replaced: H|time|character|bags|bank|mailbox|on auction|professions. Goods are id:count:name.
local holders
function ns.Hold()
    if not ns.char then return end
    local up = {}
    pcall(ns.ReadProfessions)
    local function skills()
        local t = {}
        for p, rank in pairs(ns.DB.prof[ns.char] or {}) do t[#t + 1] = p .. ":" .. rank end
        table.sort(t); return table.concat(t, ",")
    end
    for i, n in ((ns.DB.owned[ns.char] or { "" })[1]):gmatch("(%d+):(%d+):%d+") do put(up, tonumber(i), tonumber(n), nameOf(tonumber(i))) end
    ns.DB.hold[ns.char] = table.concat({ "H", ns.now(), ns.char, pack(scan(0, Enum.BagIndex and Enum.BagIndex.ReagentBag or 5)), pack(bank()),
        ns.DB.mail[ns.char] or "", pack(up), skills() }, "|")
    holders = nil
end

-- The bags are read again for the pages that show them, but not more than once a second.
local heldAt = 0
function ns.HoldSoon() if ns.now() ~= heldAt then heldAt = ns.now(); ns.Hold() end end

-- { [id] = { name, total, who = { [character] = { bags, bank, mailbox, on auction } } } }
local heldFrom
local PLACES = { "in bags", "in the bank", "in the mailbox", "on auction" }
function ns.AllStock()
    if not holders or heldFrom ~= ns.DB.hold then
        holders, heldFrom = {}, ns.DB.hold
        for who, line in pairs(ns.DB.hold) do
            local k = 0
            for part in (line .. "|"):gmatch("([^|]*)|") do
                k = k + 1
                if k >= 4 and k <= 7 then
                    for i, n, name in part:gmatch("(%d+):(%d+):([^,]*)") do
                        i, n = tonumber(i), tonumber(n)
                        local x = holders[i] or { name = name, total = 0, who = {} }; holders[i] = x
                        local w = x.who[who] or { 0, 0, 0, 0 }; x.who[who] = w
                        w[k - 3] = w[k - 3] + n; x.total = x.total + n
                    end
                end
            end
        end
    end
    return holders
end

-- { { character, count, where }, ... } for one item, most first. free: leave out what is on auction.
function ns.Holders(id, free)
    local t, x = {}, ns.AllStock()[id]
    for who, w in pairs(x and x.who or {}) do
        local n, at = 0, {}
        for k = 1, free and 3 or 4 do if w[k] > 0 then n = n + w[k]; at[#at + 1] = w[k] .. " " .. PLACES[k] end end
        if n > 0 then t[#t + 1] = { who, n, table.concat(at, ", ") } end
    end
    table.sort(t, function(a, b) if a[2] ~= b[2] then return a[2] > b[2] end return a[1] < b[1] end)
    return t
end

-- Everything your characters hold whose name, or holder, contains the search. Most valuable first.
function ns.StockList(search)
    local out, total = {}, 0
    search = tostring(search or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
    for id, x in pairs(ns.AllStock()) do
        local name = x.name ~= "" and x.name or nameOf(id)
        local hit = name:lower():find(search, 1, true)
        for who in pairs(x.who) do hit = hit or who:lower():find(search, 1, true) end
        if hit then
            local worth = ns.PriceOf(id) * x.total
            total = total + worth
            out[#out + 1] = { id = id, name = name, total = x.total, worth = worth }
        end
    end
    table.sort(out, function(a, b) if a.worth ~= b.worth then return a.worth > b.worth end if a.name ~= b.name then return a.name < b.name end return a.id < b.id end)
    return out, total
end

---------------------------------------------------------------------------------------------------
-- Auctions on every character, undercut ones first. Listings last a day at most, so older records are dropped.

function ns.Auctions()
    local out, under = {}, 0
    for who, own in pairs(ns.DB.owned) do
        if own[3] and ns.now() - own[3] < DAY then
            local mine = {}                                  -- same item at the same price is one row
            for i, n, p in own[1]:gmatch("(%d+):(%d+):(%d+)") do
                local key = i .. ":" .. p
                if mine[key] then mine[key].qty = mine[key].qty + tonumber(n)
                else
                    local id = tonumber(i)
                    local r = { id = id, who = who, qty = tonumber(n), price = tonumber(p), name = nameOf(id), now = ns.PriceOf(id), seen = own[3] }
                    -- Cheaper units only count if they won't be gone soon: the same rule that sets your price.
                    local plan = r.price > 0 and ns.PlanPrice(id) or nil
                    r.under = plan and plan.base < r.price or false
                    if plan then r.base, r.skip, r.wait, r.relist = plan.base, plan.skip, plan.wait, plan.price end
                    if r.under and not ns.DB.ui.below then             -- everything ahead of yours sells within two hours: not worth a deposit
                        local d, ahead = ns.Item(id), 0
                        local levels, rough = ns.Book(id)
                        for _, l in ipairs(levels) do if l[1] < r.price then ahead = ahead + l[2] end end
                        if not rough and #levels > 0 and levels[#levels][1] >= r.price and d and d.rate and d.rate > 0 and ahead / d.rate * 24 < 2 then r.under, r.skip = false, ahead end
                    end
                    mine[key] = r; out[#out + 1] = r
                end
            end
        end
    end
    for _, r in ipairs(out) do if r.under then under = under + 1 end end
    table.sort(out, function(a, b)
        if a.under ~= b.under then return a.under end
        if a.who ~= b.who then return a.who < b.who end
        if a.name ~= b.name then return a.name < b.name end
        return a.price < b.price
    end)
    return out, under
end

-- Undercut: leave it, or cancel and relist? Both lose the deposit on whatever doesn't sell, so cancelling costs the chance it
-- would still have sold, plus the new deposit. { leave = { chance, sold, gold, hours }, relist = { ... }, lose, deposit, pick, why }
local function chanceOf(sales, need) if need <= 0 then return 1 end local x = sales / need; return x * x / (1 + x * x) end
function ns.CancelAdvice(r)
    if not r.under or not r.relist then return end
    local d = ns.Item(r.id)
    local rate = d and num(d.rate) or 0
    if rate <= 0 then return { why = "How fast it sells isn't known, so there's no estimate." } end
    local cutP = 1 - (MarketTrader_Data.cut or 5) / 100
    local ends = ns.DB.ownedEnd and ns.DB.ownedEnd[r.who] and ns.DB.ownedEnd[r.who][r.id .. ":" .. r.price]
    local b = ns.DB.lots and ns.DB.lots[r.id]
    if not ends and b and b.price == r.price then ends = b.at + b.hours * 3600 end
    local left = ends and math.max(0, (ends - ns.now()) / 3600) or nil
    local k = b and b.price == r.price and ({ [2] = 1, [8] = 2, [24] = 3 })[b.hours] or 3
    local deposit = ns.DepositEach(r.id, k) * r.qty
    local ahead = 0
    for _, l in ipairs((ns.Book(r.id))) do if l[1] < r.price then ahead = ahead + l[2] end end
    local per = rate / 24 * .75                                       -- new sellers keep arriving, so count three quarters of sales
    local out = { deposit = deposit, ahead = ahead, left = left }
    -- Leave it: everything cheaper has to go first.
    local hours = left or 12
    local sales = per * hours
    local sold = math.max(0, math.min(r.qty, sales - ahead))
    out.leave = { chance = math.min(.97, chanceOf(sales, ahead + r.qty)), sold = sold, hours = hours, gold = sold * r.price * cutP + deposit * sold / r.qty }
    -- Cancel and relist just under the others, for the length the Sell panel would choose.
    local plan = ns.ListPlan(r.id, r.relist, r.qty, ns.PaidEach(r.id, r.qty, true))
    local nk = plan and plan.duration or 2
    local nh = ns.LIST_HOURS[nk]
    local newDep = ns.DepositEach(r.id, nk) * r.qty
    local sales2 = per * nh
    local sold2 = math.min(r.qty, sales2)
    out.relist = { chance = math.min(.97, chanceOf(sales2, r.qty)), sold = sold2, hours = nh, deposit = newDep, gold = sold2 * r.relist * cutP - newDep * (1 - sold2 / r.qty) }
    out.lose = deposit
    local paid = ns.PaidEach(r.id, r.qty, true)
    if paid and r.relist < ns.BreakEven(paid) then out.pick, out.why = "leave", "relisting would be under what you paid"
    elseif out.relist.gold - out.leave.gold > math.max(newDep, r.qty * r.relist * .01) then out.pick, out.why = "cancel", ("about %s more expected"):format(ns.Money(math.floor(out.relist.gold - out.leave.gold)))
    else out.pick, out.why = "leave", out.leave.chance >= .5 and "it should still sell" or "relisting gains too little for the new deposit" end
    return out
end
function ns.CancelText(r, short)
    local a = ns.CancelAdvice(r)
    if not a or not a.leave then return a and a.why end
    local pct = function(x) return math.floor(x * 100 + .5) .. "%" end
    local lines = {
        ("Leave it: about %s chance it all sells in %s%s (%d cheaper ahead), about %s back."):format(pct(a.leave.chance), a.left and (a.left < 1 and "under an hour" or math.floor(a.left + .5) .. " hours") or "the time left",
            a.left and "" or " (time left not known, 12 hours assumed)", a.ahead, ns.Money(math.floor(a.leave.gold))),
        ("Cancel and relist at %s for %d hours: about %s chance, about %s back. Cancelling loses the %s deposit; the new one is %s."):format(ns.Money(r.relist), a.relist.hours, pct(a.relist.chance), ns.Money(math.floor(a.relist.gold)), ns.Money(a.lose), ns.Money(a.relist.deposit)),
        (a.pick == "cancel" and "|cff8fd0aeCancel and relist|r: " or "|cff8fd0aeLeave it|r: ") .. a.why .. ".",
    }
    if short then return lines[3] .. (" Leave %s, relist %s."):format(pct(a.leave.chance), pct(a.relist.chance)) end
    return table.concat(lines, " ")
end

function ns.TellUndercut()
    if ns.toldUndercut then return end
    ns.toldUndercut = true
    local _, under = ns.Auctions()
    if under > 0 then ns.Say(("%d of your auctions %s undercut. Type /mkt and open Auctions."):format(under, under == 1 and "is" or "are")) end
end

---------------------------------------------------------------------------------------------------
-- Disenchants: compares your bags before and after, so the dashboard can work out the real profit.

local DISENCHANT = 13262
local MATS = {}
for _, id in ipairs({ 10940, 11083, 11137, 11176, 16204, 10938, 10939, 10998, 11082, 11134, 11135, 11174, 11175, 16202, 16203,
    10978, 11084, 11138, 11139, 11177, 11178, 14343, 14344, 20725 }) do MATS[id] = true end
local before, finished

local function everything() return scan(0, Enum.BagIndex and Enum.BagIndex.ReagentBag or 5, true) end
function ns.DisenchantStart(spell) if spell == DISENCHANT then before, finished = everything(), nil end end
function ns.DisenchantDone(spell) if spell == DISENCHANT and before then finished = ns.now() end end
function ns.DisenchantStop(spell) if spell == DISENCHANT and not finished then before = nil end end
function ns.DisenchantCheck()
    if not before or not finished then return end
    if ns.now() - finished > 20 then before, finished = nil, nil; return end
    local after, lost, got = everything(), nil, {}
    for id, e in pairs(before) do
        local n = after[id] and after[id][1] or 0
        if n == e[1] - 1 and not MATS[id] then
            local class = select(6, C_Item.GetItemInfoInstant(id))
            if class == 2 or class == 4 then lost = { id, e[2] } end
        end
    end
    for id, e in pairs(after) do
        local n = e[1] - (before[id] and before[id][1] or 0)
        if MATS[id] and n > 0 then got[id] = { n, e[2] } end
    end
    if not lost or not next(got) then return end              -- the loot hasn't landed yet
    before, finished = nil, nil
    ns.Log("D", lost[1], lost[2], 1, pack(got))
end
