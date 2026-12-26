-- How many to list at once and for how long, whether a vendor pays more, and telling you when a batch has sold.
-- A batch should sell before it expires 9 times out of 10 (Settings can make that 4 in 5 or 19 in 20). Shorter listings and smaller
-- batches come first, and never one where losing the deposit would cost more than selling makes.
local _, ns = ...
local num = ns.num
local HOURS = { 2, 8, 24 }
local PCT = { .05, .20, .60 }                                    -- the deposit, as a part of what a vendor pays, for 2, 8 and 24 hours
local SHARE = .25                                                -- of everything sold at your price or above, what one seller can hope for
ns.LIST_HOURS = HOURS

local function cut() return 1 - (MarketTrader_Data.cut or 5) / 100 end
function ns.Sure() return math.max(80, math.min(95, num(ns.DB.ui.sure) > 0 and ns.DB.ui.sure or 90)) end
local function which() local s = ns.Sure(); return s >= 95 and 1 or s >= 90 and 2 or 3 end        -- 19 in 20, 9 in 10, 4 in 5
local function inTen() local s = ns.Sure(); return s >= 95 and "19 times in 20" or s >= 90 and "9 times in 10" or "4 times in 5" end

-- What a vendor pays for one.
function ns.VendorPays(id)
    local v = num((select(11, C_Item.GetItemInfo(id))))
    if v > 0 then return v end
    local d = ns.Item(id)
    return d and num(d.pays) or 0
end
-- The deposit for one, for listing length k (1, 2 or 3): the game's own figure when it can give one.
function ns.DepositEach(id, k)
    local ok, d = pcall(C_AuctionHouse.CalculateCommodityDeposit, id, k, 1)
    if ok and num(d) > 0 then return num(d) end
    return math.floor(ns.VendorPays(id) * PCT[k] + .5)
end

-- { qty, duration (1 to 3), hours, batch, deposit, left, rough, why } for listing `have` at `price`, or nil and the reason.
-- cost: what each cost you, when known. Without it, a sale is worth its price after the cut.
function ns.ListPlan(id, price, have, cost)
    if not price or price <= 0 or not have or have < 1 then return nil, "No price to work from." end
    local t, d = MarketTrader_Data.lots and MarketTrader_Data.lots[id], ns.Item(id)
    local row, dearer
    if t then
        for _, r in ipairs(t) do if r[1] >= price and (not row or r[1] < row[1]) then row = r end end      -- the nearest price at or above yours: fewer sell there, so it's the careful choice
        if not row then row, dearer = t[#t], true end
    end
    -- 99. Busy goods priced at or under the cheapest are first in line: half of what sells in the listing time on a slow day.
    local slow = MarketTrader_Data.slow and num(MarketTrader_Data.slow[id])
    local front
    if slow and slow > 0 then
        local levels = ns.Book and ns.Book(id)
        local cheapest = levels and levels[1] and levels[1][1] or d and d.min or 0
        front = cheapest <= 0 or price <= cheapest
    end
    local per, best = price * cut() - num(cost), nil
    for k = 1, 3 do
        local n
        if row then n = row[k + 1][which()]; if dearer then n = math.floor(n / 2) end              -- dearer than anything seen: half as many
        elseif d and num(d.rate) > 0 then n = math.floor(d.rate / 24 * HOURS[k] * SHARE) end       -- only a rough idea: a quarter of all sales in that time
        if front then n = math.max(n or 0, math.floor(slow / 24 * HOURS[k] * .5)) end
        local dep = ns.DepositEach(id, k)
        if n and n >= 1 and dep <= per and (not best or n / HOURS[k] > best.n / HOURS[best.k] * 1.1) then best = { k = k, n = n, dep = dep } end
    end
    if not best then
        if per <= 0 then return nil, "Selling at this price wouldn't make anything." end
        return nil, row and "Too few sell at this price to list any safely." or "Not enough is known about its sales to suggest a batch."
    end
    local qty = math.min(have, best.n)
    local ok, whole = pcall(C_AuctionHouse.CalculateCommodityDeposit, id, best.k, qty)                 -- 139: the game's own figure for the lot
    local out = { qty = qty, duration = best.k, hours = HOURS[best.k], batch = best.n, deposit = ok and num(whole) > 0 and num(whole) or best.dep * qty, each = best.dep, left = have - qty, rough = not row, front = front }
    out.why = ("List %d for %d hours, deposit %s: %s."):format(qty, out.hours, ns.Money(out.deposit),
        front and best.n >= math.floor(slow / 24 * out.hours * .5) and ("you're the cheapest, so first in line: half of a slow day's %d sales in %d hours"):format(slow, out.hours) or row and ("that many of yours would have sold within %d hours %s when the price was like this"):format(out.hours, inTen())
        or "a rough guess from how many sell a day, so watch how it goes")
    if out.left > 0 then out.why = out.why .. (" %d more to list after that."):format(out.left) end
    return out
end

-- Auction house or vendor, for the whole amount: { vendor = true when a vendor pays more, safer = true when it's a close call, ah, shop, why }.
-- 102. The least to ask each so the auction house brings at least what a vendor pays, after the cut and the deposits on
-- listings that don't sell. 0 when no vendor buys it.
function ns.VendorFloor(id, k)
    local each = ns.VendorPays(id)
    if each <= 0 then return 0 end
    local loss = (1 - ns.Sure() / 100) * ns.DepositEach(id, k or 2)
    return math.ceil((each + loss) / cut())
end
function ns.VendorCheck(id, qty, price, plan)
    local each = ns.VendorPays(id)
    if each <= 0 or not price or price <= 0 then return { ah = (price or 0) * cut() * qty, shop = 0 } end
    local k = plan and plan.duration or 2
    local loss = (1 - ns.Sure() / 100) * ns.DepositEach(id, k)            -- a batch that doesn't sell loses its deposit
    local ah, shop = (price * cut() - loss) * qty, each * qty
    local out = { ah = ah, shop = shop }
    if shop >= ah then out.vendor, out.why = true, ("A vendor pays %s for %d, more than the %s the auction house would bring after the cut and deposits."):format(ns.Money(shop), qty, ns.Money(math.max(0, ah)))
    elseif ah - shop <= math.max(qty * 2, shop * .05) then out.safer, out.why = true, ("Vendor: safer. The auction house brings only %s more for %d, and a vendor sale can't expire."):format(ns.Money(ah - shop), qty) end
    return out
end

---------------------------------------------------------------------------------------------------
-- Batches you've listed, and telling you when one has sold. The game says "A buyer has been found" each time, wherever you are,
-- but not how many; that is guessed from how many each buyer has usually taken, and checked at the auction house.

local function batches() if type(ns.DB.lots) ~= "table" then ns.DB.lots = {} end return ns.DB.lots end
function ns.ListedBatch(id, name, qty, price, k)
    batches()[id] = { name = name, qty = qty, price = price, hours = HOURS[k] or 8, at = ns.now(), buyers = 0, who = ns.char, told = false }
end
-- How many one buyer usually takes, from your recent sales of it.
local function perBuyer(id)
    local seen = {}
    for k = #ns.DB.log, 1, -1 do
        local f = { strsplit("|", ns.DB.log[k]) }
        if f[1] == "S" and tonumber(f[4]) == id then seen[#seen + 1] = num(tonumber(f[6])) end
        if #seen >= 20 then break end
    end
    if #seen == 0 then return nil end
    table.sort(seen)
    return math.max(1, seen[math.floor((#seen + 1) / 2)])
end
function ns.BatchSold(b, id)
    if b.exact then return b.exact, true end                         -- counted at the auction house
    local each = perBuyer(id) or math.max(1, math.floor(b.qty / 5))
    return math.min(b.qty, b.buyers * each), perBuyer(id) ~= nil
end

local function holding(id)                                       -- in bags, banks and the post, not what is still up
    local n = 0
    for _, h in ipairs(ns.Holders(id, true)) do n = n + h[2] end
    return n
end

-- Checks one batch: told once, when most of it has gone well before it would expire, and only while the price is still good.
local function check(id, b)
    if b.told then return end
    local sold, sure = ns.BatchSold(b, id)
    local took = ns.now() - b.at
    if sold < b.qty * .8 or took > b.hours * 3600 * .75 then return end
    local d = ns.Item(id)
    local now = d and d.min or 0
    local left = holding(id)
    b.told = true
    if now > 0 and now < b.price * .97 then
        return ns.SoldNews(("%s: %s%d of your %d sold in %s, but the price has dropped to %s. Hold for now."):format(b.name, sure and "" or "about ", sold, b.qty, ns.Ago(took), ns.Money(now)), false)
    end
    local plan = left > 0 and not ns.Skipped(id) and ns.ListPlan(id, b.price, left)
    ns.SoldNews(("%s: %s%d of your %d sold in %s. %s"):format(b.name, sure and "" or "about ", sold, b.qty, ns.Ago(took),
        plan and ("List the next %d for %d hours. You have %d left."):format(plan.qty, plan.hours, left) or left > 0 and ("You have %d left."):format(left) or "That was the last of them."), plan ~= nil)
end
function ns.Ago(s) return s < 3600 and ("%d minutes"):format(math.max(1, math.floor(s / 60))) or s < 172800 and ("%d hours"):format(math.floor(s / 3600 + .5)) or ("%d days"):format(math.floor(s / 86400)) end

-- "A buyer has been found for your auction of X."
function ns.SoldMessage(msg)
    local pattern = ERR_AUCTION_SOLD_S
    if type(msg) ~= "string" or type(pattern) ~= "string" then return end
    local p = pattern:gsub("[%^%$%(%)%.%[%]%*%+%-%?]", "%%%0"):gsub("%%s", "(.+)")
    local name = msg:match("^" .. p .. "$")
    if not name then return end
    for id, b in pairs(batches()) do
        if b.name == name and b.who == ns.char then
            b.buyers = b.buyers + 1
            if b.exact then b.exact = math.min(b.qty, b.exact + (perBuyer(id) or math.max(1, math.floor(b.qty / 5)))) end
            check(id, b)
        end
    end
end

-- At the auction house the game says exactly what is still up, so batches are checked against that.
function ns.OwnedNow(left)
    for id, b in pairs(batches()) do
        if b.who == ns.char and left[id] ~= nil then
            b.exact = b.qty - math.min(b.qty, left[id])
            check(id, b)
        end
    end
    for id, b in pairs(batches()) do if ns.now() - b.at > 3 * 86400 then batches()[id] = nil end end
end

-- Chat, a chime and a mark on the icon, each as you chose in Settings.
ns.soldWaiting = {}
function ns.SoldNews(text, more)
    local ui = ns.DB.ui
    if ui.soldChat ~= false then ns.Say(text) end
    if more and ui.soldSound ~= false and PlaySound then pcall(PlaySound, SOUNDKIT and SOUNDKIT.AUCTION_WINDOW_OPEN or 5274) end
    if more and ui.soldIcon ~= false then ns.soldWaiting[#ns.soldWaiting + 1] = text end
    if ns.FreshButtons then pcall(ns.FreshButtons) end
end

-- At the first mailbox of the session, once the sale letters are read: what sold while you were away, and what's worth listing next.
function ns.TellAway(since)
    local got, sold = {}, 0
    since = num(since)
    for _, line in ipairs(ns.DB.log) do
        local f = { strsplit("|", line) }
        if f[1] == "S" and num(tonumber(f[2])) >= since then
            local id = tonumber(f[4])
            got[id] = got[id] or { name = f[5], n = 0, money = 0 }
            got[id].n, got[id].money = got[id].n + num(tonumber(f[6])), got[id].money + num(tonumber(f[7]))
            sold = sold + num(tonumber(f[7]))
        end
    end
    local t = {}
    for _, x in pairs(got) do t[#t + 1] = ("%d %s"):format(x.n, x.name) end
    if #t > 0 then table.sort(t); ns.Say(("Sold while you were away: %s, for %s in all."):format(table.concat(t, ", "), ns.Money(sold))) end
    local next = {}
    for _, r in ipairs(ns.SellList()) do if r.ticked and r.plan and #next < 3 then next[#next + 1] = ("%d %s for %d hours"):format(r.qty, r.name, r.plan.hours) end end
    if #next > 0 then ns.Say("Worth listing next: " .. table.concat(next, ", ") .. ".") end
end

-- Letters with goods are deleted after 30 days. Says so once a session when any have under 5 days left.
function ns.MailExpiry()
    if ns.toldExpiry then return end
    local n, soonest = 0, 99
    for i = 1, num((GetInboxNumItems())) do
        local _, _, _, _, _, cod, days, items = GetInboxHeaderInfo(i)
        if num(items) > 0 and num(cod) == 0 and num(days) < 5 then n, soonest = n + 1, math.min(soonest, num(days)) end
    end
    if n == 0 then return end
    ns.toldExpiry = true
    ns.Say(("%d %s with goods will be deleted in %s. Take what's in %s."):format(n, n == 1 and "letter" or "letters", soonest < 1 and "under a day" or soonest < 2 and "1 day" or ("%d days"):format(math.floor(soonest)), n == 1 and "it" or "them"))
end

---------------------------------------------------------------------------------------------------
-- Today: one checklist in the order you'd do things. Each line says what's waiting and where to go; a line with
-- nothing waiting is ticked off. { key, title, n, why, go = page or function, label }
-- When you log in: one line on what happened since this character was last on.
function ns.LoginSummary(since)
    since = num(since)
    local t, me = {}, ns.char or ""
    if since > 0 then
        local n, money = 0, 0
        for _, line in ipairs(ns.DB.log) do
            local f = { strsplit("|", line) }
            if f[1] == "S" and num(tonumber(f[2])) >= since then n, money = n + 1, money + num(tonumber(f[7])) - num(tonumber(f[9])) end
        end
        if n > 0 then t[#t + 1] = ("sold %d for %s"):format(n, ns.Money(money)) end
        local ended = 0
        for _, at in pairs((ns.DB.ownedEnd or {})[me] or {}) do if at > since and at <= ns.now() then ended = ended + 1 end end
        if ended > 0 then t[#t + 1] = ("%d of your listings ended (the mailbox has the results)"):format(ended) end
    end
    local late = 0
    for _, x in pairs(ns.InvestIndex and ns.InvestIndex() or {}) do if x.late then late = late + 1 end end
    if late > 0 then t[#t + 1] = ("%d investment%s past %s sell-by date"):format(late, late == 1 and "" or "s", late == 1 and "its" or "their") end
    local hours = math.floor((ns.now() - (ns.PricesFrom())) / 3600)
    t[#t + 1] = hours < 1 and "prices under an hour old" or ("prices %d hour%s old"):format(hours, hours == 1 and "" or "s")
    local away = since > 0 and (ns.now() - since) / 3600 or nil
    local head = away and (away >= 1 and ("Since you were last on (%d hours): "):format(math.floor(away)) or "Since you were last on: ") or ""
    local text = head .. table.concat(t, ", ") .. "." .. (hours > 6 and " Run \"Update prices\" and /reload, or click Scan at the auction house." or "") .. " Type /mkt for today's list."
    return text:sub(1, 1):upper() .. text:sub(2)
end

function ns.TodayList()
    local out, me = {}, ns.char or ""
    local function add(key, title, n, why, go, label) out[#out + 1] = { key = key, title = title, n = n, why = why, go = go, label = label or "Go" } end
    local steps = {}
    local ok, list = pcall(ns.Steps, me)
    if ok then for _, s in ipairs(list) do steps[s.kind] = steps[s.kind] or {}; table.insert(steps[s.kind], s) end end
    local function count(kind) return #(steps[kind] or {}) end
    -- 1. The mailbox: listings that ended since your last visit, goods for crafts, purchases in the post.
    local seen = num(ns.DB.mailSeen and ns.DB.mailSeen[me])
    local ended = 0
    for _, t in pairs((ns.DB.ownedEnd or {})[me] or {}) do if t > seen and t <= ns.now() then ended = ended + 1 end end
    local posted = 0
    for _, b in ipairs(ns.DB.transit or {}) do if b.char == me then posted = posted + 1 end end
    local sold = #(ns.soldWaiting or {})
    local bits = {}
    if sold > 0 then bits[#bits + 1] = ("%d sold"):format(sold) end
    if ended > 0 then bits[#bits + 1] = ("%d listing%s ended"):format(ended, ended == 1 and "" or "s") end
    if posted > 0 then bits[#bits + 1] = ("%d purchase%s in the post"):format(posted, posted == 1 and "" or "s") end
    if count("collect") > 0 then bits[#bits + 1] = "goods for your crafts" end
    add("mail", "Collect your mail", sold + ended + posted + count("collect"), #bits > 0 and table.concat(bits, ", ") .. ". The Mail panel opens with the mailbox." or "Nothing known to be waiting.",
        function() ns.OpenMail() end, "Mail panel")
    -- 2. Buying: what My list still needs, from the auction house and vendors.
    local buy = count("buy") + count("vendor")
    add("buy", "Buy the shopping list", buy, buy > 0 and ("%d thing%s to buy for your crafts."):format(buy, buy == 1 and "" or "s") or "Nothing to buy for My list.", "Crafting")
    -- 3. Crafting.
    local crafts = 0
    for _, s in ipairs(steps.craft or {}) do crafts = crafts + math.floor(s.n * s.job.per + 1e-9) end
    add("craft", "Craft", count("craft"), count("craft") > 0 and ("%d item%s ready to make."):format(crafts, crafts == 1 and "" or "s") or "Nothing on My list can be made yet.", "Crafting")
    -- 4. The bank.
    local okP, kinds = pcall(ns.PullNeeds)
    local fetch = math.max(count("fetch"), okP and num(kinds) or 0)
    add("bank", "Take goods out of the bank", fetch, fetch > 0 and "Goods to sell or craft with are in the bank." or "Nothing needed from the bank.", "Bank")
    -- 5. Listing.
    local list2 = 0
    for _, r in ipairs(ns.SellList()) do if r.ticked and not r.bank and not r.who then list2 = list2 + 1 end end
    add("list", "List at the auction house", list2, list2 > 0 and ("%d item%s good to list now."):format(list2, list2 == 1 and "" or "s") or "Nothing in your bags is worth listing right now.",
        function() ns.OpenSide() end, "Sell page")
    -- 6. Cooldowns.
    local cool = num(select(2, pcall(ns.CooldownsReady)))
    add("cool", "Cooldowns", cool, cool > 0 and ("%d ready to use."):format(cool) or "None ready.", "Crafting cooldowns")
    -- 7. Your auctions.
    local _, under = ns.Auctions()
    add("under", "Undercut auctions", num(under), num(under) > 0 and ("%d of your auctions have cheaper ones listed."):format(under) or "None undercut.", "Auctions")
    -- 8. Investments.
    local late = 0
    for _, x in pairs(ns.InvestIndex and ns.InvestIndex() or {}) do if x.late then late = late + 1 end end
    add("invest", "Investments past their sell-by", late, late > 0 and ("%d to sell or rethink."):format(late) or "All on track.", "Investments")
    -- 9. Alerts.
    local hits = #(ns.TargetsUnseen and ns.TargetsUnseen() or {})
    local cheap = 0
    local okW, rows = pcall(ns.WatchRows)
    if okW then for _, x in ipairs(rows) do if x.alert then cheap = cheap + 1 end end end
    add("alerts", "Alerts", hits + cheap, hits + cheap > 0 and ("%s%s%s."):format(hits > 0 and hits .. " price target" .. (hits == 1 and "" or "s") .. " reached" or "", hits > 0 and cheap > 0 and ", " or "", cheap > 0 and cheap .. " cheap ingredient" .. (cheap == 1 and "" or "s") or "") or "Nothing new.", "Alerts")
    return out
end
