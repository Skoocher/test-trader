-- The Mail panel: beside the mailbox, what to take out, what to send and to whom, and what to leave in the post.
-- Take: ingredients for crafts on this character's list, and goods good to sell now (only the next batch).
-- Send: letters for crafts already decided, with exactly what they need, and made goods for the trading character.
--       Each one asks first, and nothing goes without your click.
-- Kept here: everything else, such as goods bought as investments, until it's time to sell.
local _, ns = ...
local num = ns.num
local view, said, first, ask = "mail", nil, 1, nil
local panel

function ns.MailSet()
    local m = type(ns.DB.mailSet) == "table" and ns.DB.mailSet or {}
    ns.DB.mailSet = m
    m.crafter = type(m.crafter) == "table" and m.crafter or {}
    if m.keep == nil then m.keep = true end
    return m
end
-- The trading character is the one the crafting list calls the seller.
function ns.Trader() return ns.DB.seller end
local PRETTY = function(p) p = p:gsub("-", " "); return p:sub(1, 1):upper() .. p:sub(2) end

-- Does this character know how to make it? (From the recipes read in its profession window.)
function ns.KnowsRecipe(who, prof, id)
    local line = ns.DB.known[who .. "/" .. prof]
    return line and ("," .. (line:match("([^|]*)$") or "") .. ","):find("," .. id .. ",", 1, true) ~= nil or false
end
-- The crafter you nominated for a profession, if they know this recipe.
function ns.NominatedCrafter(prof, id)
    local who = ns.MailSet().crafter[prof]
    return who and ns.KnowsRecipe(who, prof, id) and who or nil
end

-- Days until a letter holding this is deleted, the soonest of them.
local function daysLeft(id)
    local soon
    for i = 1, num((GetInboxNumItems())) do
        local _, _, _, _, _, cod, days, items = GetInboxHeaderInfo(i)
        if num(items) > 0 and num(cod) == 0 then
            for a = 1, (ATTACHMENTS_MAX_RECEIVE or 16) do
                local _, got = GetInboxItem(i, a)
                if got == id then soon = math.min(soon or 99, num(days)) end
            end
        end
    end
    return soon
end
-- What is in this character's mailbox now: { [id] = count }.
local function inMail()
    local t = {}
    for i = 1, num((GetInboxNumItems())) do
        local _, _, _, _, _, cod, _, items = GetInboxHeaderInfo(i)
        if num(items) > 0 and num(cod) == 0 then
            for a = 1, (ATTACHMENTS_MAX_RECEIVE or 16) do
                local _, id, _, count = GetInboxItem(i, a)
                if id then t[id] = (t[id] or 0) + math.max(1, num(count)) end
            end
        end
    end
    return t
end
local function bags(id) local x = ns.AllStock()[id]; local w = x and x.who[ns.char]; return w and w[1] or 0 end

-- { take = { {id, n, why} }, send = { step }, keep = { {id, n, why, warn} } }
-- Letters with gold in them (sales, refunds, outbid money): { n, total }.
local function goldLetters()
    local n, total = 0, 0
    for i = 1, num((GetInboxNumItems())) do
        local _, _, _, _, money, cod = GetInboxHeaderInfo(i)
        if num(money) > 0 and num(cod) == 0 then n, total = n + 1, total + num(money) end
    end
    return n, total
end
ns.GoldLetters = goldLetters
-- One click takes the gold from every letter, one letter at a time so the mailbox keeps up.
function ns.TakeGold()
    local list = {}
    for i = num((GetInboxNumItems())), 1, -1 do
        local _, _, _, _, money, cod = GetInboxHeaderInfo(i)
        if num(money) > 0 and num(cod) == 0 then list[#list + 1] = i end
    end
    local n, total = goldLetters()
    for k, i in ipairs(list) do C_Timer.After(.35 * (k - 1), function() if ns.atMail ~= false then pcall(TakeInboxMoney, i) end end) end
    return n > 0 and ("Taking %s from %d %s."):format(ns.Money(total), n, n == 1 and "letter" or "letters") or "No gold waiting."
end

function ns.MailPlan()
    local out, taken, mail = { take = {}, send = {}, keep = {} }, {}, inMail()
    out.gold, out.goldTotal = goldLetters()
    local invest = {}
    if ns.Investments then for _, r in ipairs(ns.Investments().rows) do invest[r.id] = true end end
    -- 206: what you hold whose plan says post now or within a day: first out, whatever the keep-in-the-post setting.
    -- Only as many as fit in your bags (whole stacks), the most urgent first.
    do
        local free = 0
        for bag = 0, 4 do local f, family = C_Container.GetContainerNumFreeSlots(bag); if num(family) == 0 then free = free + num(f) end end
        local due = {}
        for id, n in pairs(mail) do
            local why = ns.DueToPost and ns.DueToPost(id)
            if why then due[#due + 1] = { id = id, n = n, why = why } end
        end
        table.sort(due, function(a, b) return (a.why.ready and 1 or 0) > (b.why.ready and 1 or 0) end)
        for _, g in ipairs(due) do
            local stack = math.max(1, num((select(8, C_Item.GetItemInfo(g.id)))))
            local fits = math.min(g.n, free * stack)
            if fits > 0 then
                out.take[#out.take + 1] = { id = g.id, n = fits, why = (g.why.ready and "Due to post now (%s)." or "Due to post within a day (%s).")
                    :format(g.why.ready and g.why.why or ns.BoardWhen(g.why.at, ns.now())) .. (fits < g.n and (" Only %d fit in your bags."):format(fits) or "") }
                taken[g.id] = fits; free = free - math.ceil(fits / stack)
            elseif free <= 0 then
                out.keep[#out.keep + 1] = { id = g.id, n = g.n, warn = true, why = "Due to post, but your bags are full: make room, then take them out." }
                taken[g.id] = g.n
            end
        end
    end
    -- Cancelled at the auction house a moment ago: first out, to relist.
    for id, c in pairs(ns.DB.cancelled or {}) do
        if ns.now() - num(c.at) > 86400 then ns.DB.cancelled[id] = nil
        elseif (mail[id] or 0) > 0 and not taken[id] then
            out.take[#out.take + 1] = { id = id, n = mail[id], why = "Cancelled at the auction house: take them to relist" .. (num(c.price) > 0 and " at about " .. ns.Money(c.price) or "") .. "." }
            taken[id] = mail[id]
        end
    end
    for _, s in ipairs(ns.Steps(ns.char)) do
        if s.kind == "collect" then
            for _, g in ipairs(s.goods) do
                local made = false
                for _, j in ipairs(ns.DB.queue) do if j.id == g[1] and not j.sub and j.made > 0 then made = true end end
                out.take[#out.take + 1] = { id = g[1], n = g[2], why = made and "Made to sell: the next batch." or "For a craft on your list." }
                taken[g[1]] = (taken[g[1]] or 0) + g[2]
            end
        elseif s.kind == "send" then out.send[#out.send + 1] = s end
    end
    -- Good to sell now: the next batch, unless a vendor pays more or the price isn't right.
    for id, n in pairs(mail) do
        local left = n - (taken[id] or 0)
        local d = ns.Item(id)
        if left > 0 and d and d.signal ~= "Vendor" and not ns.Skipped(id) then
            local plan = ns.PlanPrice(id)
            local price = plan and plan.price or d.min
            local paid = ns.PaidEach(id, n) or ns.MadeCost(id)
            local state, why = ns.Advice(d, plan and plan.base or price)
            if plan and plan.wait then state = 4 end
            if paid and price < ns.BreakEven(paid) then state = 4 end
            local lp = state == 1 and ns.ListPlan(id, price, left + bags(id), paid)
            local vc = lp and ns.VendorCheck(id, left, price, lp)
            if lp and not (vc and vc.vendor) then
                local listed = ns.Listed(id)
                local k = math.min(left, math.max(0, (ns.DB.batch[id] or lp.batch) - bags(id) - num(listed)))
                if k > 0 then
                    out.take[#out.take + 1] = { id = id, n = k, why = "Good to sell now. " .. why }
                    taken[id] = (taken[id] or 0) + k; left = left - k
                end
            end
        end
        if left > 0 and invest[id] and not ns.MailSet().keep then
            out.take[#out.take + 1] = { id = id, n = left, why = "Bought as an investment. You chose not to keep these in the post." }
            taken[id] = (taken[id] or 0) + left; left = 0
        end
        if left > 0 then
            local days = daysLeft(id)
            local k = { id = id, n = left, why = invest[id] and "Bought as an investment: kept here until it's time to sell." or "Not needed for anything yet." }
            if days and days < 5 then
                k.warn = true
                k.why = ("Deleted in %s. Take it, then put it in the bank%s."):format(days < 1 and "under a day" or days < 2 and "1 day" or ("%d days"):format(math.floor(days)),
                    ns.Trader() and ns.Trader() ~= ns.char and " or send it to " .. ns.Trader() or "")
            elseif days then k.why = k.why .. (" %d days left in the post."):format(math.floor(days)) end      -- 5 or more, so always "days"
            out.keep[#out.keep + 1] = k
        end
    end
    table.sort(out.keep, function(a, b) if (a.warn or false) ~= (b.warn or false) then return a.warn or false end return a.id < b.id end)
    return out
end

local function words(goods) local t = {}; for k, g in ipairs(goods) do t[k] = g[2] .. " " .. ns.GoodName(g[1]) end return table.concat(t, ", ") end
-- What a letter is for, in the words of the confirmation box.
local function purpose(s)
    local for_ = {}
    for _, j in ipairs(ns.DB.queue) do if j.who == s.to and j.left > 0 then for_[#for_ + 1] = ("%d %s"):format(j.left * j.per, j.name) end end
    if #for_ > 0 then return " for " .. table.concat(for_, " and ", 1, math.min(2, #for_)) .. (#for_ > 2 and " and more" or "") end
    if s.to == ns.Trader() then return " to sell" end
    return ""
end
function ns.MailQuestion(s) return ("Send %s to %s%s?"):format(words(s.goods), s.to, purpose(s)) end

---------------------------------------------------------------------------------------------------
-- The panel.

local function say(text) said = text; ns.Refresh() end
function ns.MailTake(goods) return ns.CollectGoods(goods, say) end
function ns.MailAsk(s) ask = s; ns.Refresh() end
function ns.MailConfirm(yes)
    local s = ask
    ask = nil
    if yes and s then ns.DoStep(s, say) else ns.Refresh() end
end

local function rowsFor(plan)
    local out = {}
    local function head(text, button) out[#out + 1] = { head = text, button = button } end
    if view == "settings" then
        local m, chars = ns.MailSet(), {}
        for who in pairs(ns.Characters()) do chars[#chars + 1] = who end
        table.sort(chars)
        head("Who gets what")
        out[#out + 1] = { title = "Trading character: " .. (ns.Trader() or "|cffffb060none chosen|r"), why = "Lists and stores goods for sale. Made goods are sent here.", pick = { chars = chars, set = function(v) ns.DB.seller = v end, now = ns.Trader() } }
        local profs = {}
        for who, t in pairs(ns.DB.prof) do for p in pairs(t) do if p ~= "mining" and p ~= "herbalism" and p ~= "skinning" and p ~= "fishing" then profs[p] = profs[p] or {}; table.insert(profs[p], who) end end end
        local order = {}
        for p in pairs(profs) do order[#order + 1] = p end
        table.sort(order)
        for _, p in ipairs(order) do
            table.sort(profs[p])
            out[#out + 1] = { title = PRETTY(p) .. ": " .. (m.crafter[p] or "|cffaaaaaawhoever knows the recipe|r"), why = "Crafts of this kind go to this character when they know the recipe.",
                pick = { chars = profs[p], set = function(v) m.crafter[p] = v end, now = m.crafter[p], any = true } }
        end
        out[#out + 1] = { title = (m.keep and "|cff8fd0aeOn|r" or "|cffaaaaaaOff|r") .. ": keep investments in the mailbox", why = "Goods bought to resell stay in the post until it's time to sell them. Letters are deleted after 30 days; you're warned first.",
            toggle = function() m.keep = not m.keep end }
        return out
    end
    if plan.gold > 0 then
        head("Gold", { "Take all the gold", function() say(ns.TakeGold()) end })
        out[#out + 1] = { title = ns.Money(plan.goldTotal) .. " in " .. plan.gold .. (plan.gold == 1 and " letter" or " letters"), why = "Sales, refunds and outbid money." }
    end
    if #plan.take > 0 then
        head("Take", { "Take all of these", function() local g = {}; for _, r in ipairs(plan.take) do g[#g + 1] = { r.id, r.n } end ns.MailTake(g) end })
        for _, r in ipairs(plan.take) do out[#out + 1] = { title = r.n .. " " .. ns.GoodName(r.id), why = r.why, act = { "Take", function() ns.MailTake({ { r.id, r.n } }) end } } end
    end
    if #plan.send > 0 then
        head("Send")
        for _, s in ipairs(plan.send) do out[#out + 1] = { title = "To " .. s.to, why = words(s.goods) .. purpose(s) .. ".", act = { "Send...", function() ns.MailAsk(s) end } } end
    end
    if #plan.keep > 0 then
        head("Kept here")
        for _, r in ipairs(plan.keep) do out[#out + 1] = { title = r.n .. " " .. ns.GoodName(r.id), why = (r.warn and "|cffffb060" or "") .. r.why .. (r.warn and "|r" or ""), act = r.warn and { "Take", function() ns.MailTake({ { r.id, r.n } }) end } } end
    end
    if #out == 0 then out[1] = { title = "Nothing to do here", why = "Nothing in this mailbox is needed for a craft or good to sell now, and nothing needs sending." } end
    return out
end

local ROW = 40
local function layout(f)
    local t, w, h = ns.TextScale(), f:GetWidth(), f:GetHeight()
    local top = f.barHeight + 8
    f.mailView:ClearAllPoints(); f.mailView:SetPoint("TOPLEFT", 12, -top); f.mailView:SetSize(96 * t, 20 * t)
    f.setView:ClearAllPoints(); f.setView:SetPoint("TOPLEFT", 16 + 96 * t, -top); f.setView:SetSize(96 * t, 20 * t)
    f.note:ClearAllPoints(); f.note:SetPoint("TOPLEFT", 14, -top - 26 * t); f.note:SetPoint("TOPRIGHT", -14, -top - 26 * t); f.note:SetHeight(30 * t)
    local y = top + 60 * t
    f.rowsTop, f.n = y, math.max(1, math.floor((h - y - 30) / (ROW * t)))
    for i = 1, f.n do
        local r = f.row(i)
        r:ClearAllPoints(); r:SetPoint("TOPLEFT", 12, -y - (i - 1) * ROW * t); r:SetPoint("TOPRIGHT", -14, -y - (i - 1) * ROW * t); r:SetHeight(ROW * t - 2)
        r.title:ClearAllPoints(); r.title:SetPoint("TOPLEFT", 2, -2); r.title:SetPoint("TOPRIGHT", r, "TOPRIGHT", -92 * t, -2)
        r.why:ClearAllPoints(); r.why:SetPoint("TOPLEFT", 2, -16 * t); r.why:SetPoint("TOPRIGHT", r, "TOPRIGHT", -92 * t, -16 * t)
        r.act:ClearAllPoints(); r.act:SetPoint("TOPRIGHT", 0, -4); r.act:SetSize(86 * t, 20 * t)
    end
    for i = f.n + 1, #f.rows do f.rows[i]:Hide() end
    f.scroll:ClearAllPoints(); f.scroll:SetPoint("TOPRIGHT", -2, -y); f.scroll:SetHeight(math.max(10, f.n * ROW * t))
    f.count:ClearAllPoints(); f.count:SetPoint("BOTTOMLEFT", 14, 10)
    -- The confirmation box sits over the bottom of the panel.
    f.ask:ClearAllPoints(); f.ask:SetPoint("BOTTOMLEFT", 8, 8); f.ask:SetPoint("BOTTOMRIGHT", -8, 8); f.ask:SetHeight(96 * t)
    f.ask.text:ClearAllPoints(); f.ask.text:SetPoint("TOPLEFT", 10, -8); f.ask.text:SetPoint("TOPRIGHT", -10, -8); f.ask.text:SetHeight(48 * t)
    f.ask.yes:ClearAllPoints(); f.ask.yes:SetPoint("BOTTOMRIGHT", -10, 8); f.ask.yes:SetSize(80 * t, 22 * t)
    f.ask.no:ClearAllPoints(); f.ask.no:SetPoint("RIGHT", f.ask.yes, "LEFT", -6, 0); f.ask.no:SetSize(80 * t, 22 * t)
end

local function build()
    local f = ns.Window("mail", "MarketTraderMailFrame", layout)
    panel, f.rows = f, {}
    f.mailView = ns.Button(f, "Mail", function() view, said, first = "mail", nil, 1; ns.Refresh() end)
    f.setView = ns.Button(f, "Settings", function() view, said, first = "settings", nil, 1; ns.Refresh() end)
    f.note, f.count = ns.Text(f, "small"), ns.Text(f, "dim"); f.note:SetMaxLines(2)
    f.scroll = ns.ScrollBar(f, function(v) first = v; ns.Refresh() end)
    function f.row(i)
        local r = f.rows[i]
        if not r then
            r = CreateFrame("Frame", nil, f); f.rows[i] = r
            r.title, r.why = ns.Text(r, "title"), ns.Text(r, "dim")
            r.title:SetWordWrap(false); r.why:SetMaxLines(2)
            r.act = ns.Button(r, "", function() if r.x and r.x.act then r.x.act[2]() elseif r.x and r.x.button then r.x.button[2]() end end)
        end
        return r
    end
    f.ask = CreateFrame("Frame", nil, f); f.ask:SetFrameLevel(f:GetFrameLevel() + 20)
    f.ask.back = f.ask:CreateTexture(nil, "BACKGROUND"); f.ask.back:SetAllPoints(); f.ask.back:SetColorTexture(.08, .09, .1, .97)
    f.ask.text = ns.Text(f.ask, "body"); f.ask.text:SetMaxLines(3)
    f.ask.yes = ns.Button(f.ask, "Send", function() ns.MailConfirm(true) end)
    f.ask.no = ns.Button(f.ask, "Not now", function() ns.MailConfirm(false) end)
    f.ask:Hide()
end

local function pick(r, p)
    local opts = {}
    if p.any then opts[#opts + 1] = { "Whoever knows the recipe", false } end
    for _, c in ipairs(p.chars) do opts[#opts + 1] = { c, c } end
    ns.Menu(r.act, opts, p.now or false, function(v) p.set(v or nil); ns.Refresh() end)
end

function ns.DrawMail()
    local f = panel
    if not f or not f:IsShown() then return end
    ns.Title(f, "Mail: " .. (ns.char or ""))
    for b, on in pairs({ [f.mailView] = view == "mail", [f.setView] = view == "settings" }) do if b.face then if on then b.face:SetColorTexture(ns.Face()) else b.face:SetColorTexture(.24, .25, .27, .95) end end end
    local plan = view == "mail" and ns.MailPlan() or nil
    local list = rowsFor(plan)
    first = math.min(math.max(1, first), math.max(1, #list - f.n + 1))
    f.scroll.set(first, #list, f.n)
    f.note:SetText(said or view == "settings" and "Choose who gets what. Ingredients go to whoever makes the craft, and only what it needs." or
        (plan.gold > 0 and ns.Money(plan.goldTotal) .. " of gold, " or "") .. ("%d to take, %d %s to send, %d kept in the post."):format(#plan.take, #plan.send, #plan.send == 1 and "letter" or "letters", #plan.keep))
    local hidden = ask and math.ceil((96 * ns.TextScale() + 16) / (ROW * ns.TextScale())) or 0       -- rows the question box covers
    for i = 1, f.n do
        local r, x = f.row(i), list[first - 1 + i]
        if i > f.n - hidden then x = nil end
        r.x = x; r:SetShown(x ~= nil)
        if x then
            if x.head then r.title:SetText("|cffffd100" .. x.head .. "|r"); r.why:SetText("")
            else r.title:SetText(x.title); r.why:SetText(x.why or "") end
            local label = x.act and x.act[1] or x.button and x.button[1] or x.pick and "Change" or x.toggle and "Switch"
            r.act:SetShown(label ~= nil); r.act:SetText(label or "")
            if x.pick then r.act:SetScript("OnClick", function() pick(r, x.pick) end)
            elseif x.toggle then r.act:SetScript("OnClick", function() x.toggle(); ns.Refresh() end)
            else r.act:SetScript("OnClick", function() if x.act then x.act[2]() elseif x.button then x.button[2]() end end) end
        end
    end
    f.count:SetText(ask and "" or #list > f.n and ("%d to %d of %d: scroll for more."):format(first, math.min(#list, first + f.n - 1), #list) or "")
    f.ask:SetShown(ask ~= nil)
    if ask then f.ask.text:SetText(ns.MailQuestion(ask) .. "\n|cffaaaaaaPostage is paid by this character.|r") end
end

-- Opens with the mailbox, unless you turned that off or left it collapsed.
function ns.AutoMail()
    if not ns.DB.ui.mailDock then return end
    view, said, first, ask = "mail", nil, 1, nil
    local ok, plan = pcall(ns.MailPlan)
    local useful = ok and (plan.gold > 0 or #plan.take > 0)
    if ns.IsCollapsed("mail") and not useful then ns.Tabs() else ns.Open("mail") end            -- something worth taking: open, even if you'd folded it
end
-- The letters arrive a moment after the mailbox opens: if there's gold or goods worth taking, open a folded panel then.
function ns.AutoMailAgain()
    if not ns.DB.ui.mailDock or ns.mailRaised or not ns.IsCollapsed("mail") then return end
    local ok, plan = pcall(ns.MailPlan)
    if ok and (plan.gold > 0 or #plan.take > 0) then ns.mailRaised = true; view, said, first, ask = "mail", nil, 1, nil; ns.Open("mail") end
end
function ns.CloseMail() ask = nil; if ns.IsCollapsed("mail") then ns.Tabs() else ns.Close("mail") end end
function ns.OpenMail() view, said, first = "mail", nil, 1; ns.Open("mail") end

function ns.ReadyMail()
    ns.Prepared("mail", build, function() local ok, p = pcall(ns.MailPlan); return ok and #p.take + #p.send or 0 end, function()
        return "Click to open. Drag to move."
    end)
    local refresh = ns.Refresh
    function ns.Refresh(...) return ns.MemoScope(function(...) refresh(...); pcall(ns.DrawMail) end, ...) end
end
