-- What is inside the windows: the main window (/mkt) and the Sell panel beside the auction house.
local _, ns = ...
local win, side, tab, page, sidePage, filter = nil, nil, "Today", 1, 1, nil
local report                                                       -- 92: a report shown in the Export page's box
local INVEST_ROWS = 7
local ROWS, AUCTION_ROWS, SELL_ROWS, STOCK_ROWS, SHOP_ROWS, TRADE_ROWS, BANK_ROWS, CRAFT_ROWS = 7, 7, 6, 7, 5, 5, 5, 5                       -- how many fit, worked out from the window's size
local LABEL = { vendor = "Vendor flip", deal = "Deal", craft = "Craft", route = "Other house", disenchant = "Disenchant", timing = "Day of week", trend = "Rising", gap = "Price gap", cycle = "Daily cycle", timed = "Buy and hold" }
-- What each kind of trade is, in a line.
local KINDTEXT = {
    timed = "Buy now and sell within the time you pick.",
    deal = "Listed well under its usual price: buy it and relist near the usual.",
    vendor = "A vendor pays more than it's listed for.",
    gap = "A few cheap ones sit under a big gap: buy those and relist just under the next.",
    cycle = "Cheaper at certain hours: buy at the low hour, sell at the high one.",
    timing = "Cheaper on certain days: buy on the cheap day, sell on the dear one.",
    trend = "The price is climbing: buy before it does.",
    craft = "Make it to sell.",
    disenchant = "Make it and disenchant it, then sell what it gives.",
    route = "Cheaper on the other house.",
}
local KINDCOLOUR = { timed = "8fd0ae", deal = "ffd100", vendor = "c0c0ff", gap = "ffb060", cycle = "80c8ff", timing = "80c8ff", trend = "a0e070", craft = "e0a0ff", disenchant = "e0a0ff" }
ns.KINDTEXT = KINDTEXT
-- A trade's plan in one sentence, for the top of its tooltip.
function ns.TradePlan(x)
    local days = x.days == 1 and "a day" or x.days == 7 and "a week" or x.days .. " days"
    if x.strat == "timed" then
        return ("Buy up to %d at %s or less now, list at %s: sells within %s about %d%% of the time."):format(x.units, ns.Money(x.limit or x.price), ns.Money(x.sell), days, x.chance)
    end
    return (KINDTEXT[x.strat] or "") .. " " .. (x.deal or "") .. "."
end
local ORDER = { "timed", "cycle", "deal", "craft", "disenchant", "vendor", "route", "timing", "trend", "gap" }
local PAGES = { "Today", "Trades", "Crafting", "Recipes", "Investments", "Auctions", "Bank", "Stock", "Shopping", "Kits", "Results", "Export", "Settings" }
-- The buttons along the top, and the smaller ones under them for pages that share a button: { label, page, view }.
local GROUPS = {
    { "Today", { { "Today", "Today" } } }, { "Trades", { { "Trades", "Trades" } } }, { "Crafting", { { "Crafting", "Crafting" } } }, { "Recipes", { { "Recipes", "Recipes" } } },
    { "Shopping", { { "Shopping list", "Shopping", "list" }, { "Alerts", "Shopping", "alerts" }, { "Kits", "Kits" } } },
    { "My goods", { { "Stock", "Stock" }, { "Bank", "Bank" }, { "Auctions", "Auctions" } } },
    { "Investments", { { "Holding", "Investments" }, { "Results", "Results" } } },
    { "Sell" },
    { "Settings", { { "Settings", "Settings" }, { "Export", "Export" } } },
}
local function groupOf(name) for _, g in ipairs(GROUPS) do for _, s in ipairs(g[2] or {}) do if s[2] == name then return g end end end end
function ns.IsPage(name) return name == "Alerts" or name == "Watch list" or name == "Targets" or groupOf(name) ~= nil end
local HOURS, TINT = { "2 hours", "8 hours", "24 hours" }, { "8fd0ae", "7fb8ff", "ffd100", "ffb060", "999999", "c9a0ff", "b4b4ff" }
local KIT_ROWS, CRAFT_VIEW = 5, "worth"
local TODAY_ROWS, RECIPE_ROWS = 6, 6
local FOOD = { ["Smoked Desert Dumplings"] = "Strength", ["Steaming Stag Steak"] = "Strength", ["Bear Bruscitti"] = "Strength", ["Swiftstrike Steak"] = "Agility", ["Grilled Squid"] = "crit", ["Mightfish Steak"] = "attack power",
    ["Lobster Stew"] = "spell damage", ["Baked Salmon"] = "spell damage", ["Dirge's Kickin' Chimaerok Chops"] = "Stamina", ["Savory Turtle Stew"] = "Stamina" }
local STAR = "|TInterface\\TargetingFrame\\UI-RaidTargetingIcon_1:0|t "
local text, button, num = ns.Text, ns.Button, ns.num
local RECIPES = { { "Recipes I know", "known" }, { "Recipes I can learn", "learn" }, { "Every recipe", "all" } }

local function at(o, x, y, right) o:ClearAllPoints(); o:SetPoint("TOPLEFT", x, y); if right then o:SetPoint("TOPRIGHT", right, y) end end
local function profession(p) p = p:gsub("^prof:", ""):gsub("-", " "); return p:sub(1, 1):upper() .. p:sub(2) end
local TESTED = { [1] = { 70, 39, 51 }, [3] = { 354, 270, 288 }, [7] = { 191, 173, 179 } }      -- replayed on past prices: calls, sold in time, made a profit
-- One chance from the tracker, as a row of the Trades page.
local function chanceRow(x)
    local d = ns.Item(x[2])
    local why, limit = x[7], x[3]
    if x[1] == "vendor" then                 -- trust the game's own vendor price, not the list's
        local pays = select(11, C_Item.GetItemInfo(x[2]))
        if pays and pays ~= x[4] then limit = pays - 1; why = "Careful: a vendor really pays " .. ns.Money(pays) .. ", so pay less than that."
        elseif pays then why = "Vendor price confirmed."
        else why = "Vendor price not confirmed yet. Reopen this window in a moment." end
    end
    if x[11] then
        local state, who, has = ns.RecipeState(x[11], x[2], x[12])
        local from = ns.SourceOf(x[2]) or x[13] or ""
        local start = state == "known" and who .. " knows this. " or state == "learn" and who .. " can learn it" .. (from ~= "" and ": " .. from .. ". " or ". ")
            or state == "skill" and ("Needs skill %d, %s has %d. "):format(x[12], who, has) or state == "unread" and ("Open %s's %s window to check the recipe. "):format(who, profession(x[11])) or ""
        start = start:gsub("%.%. $", ". ")
        why = start ~= "" and x[1] == "craft" and start:gsub("%s+$", "") or start .. why:gsub("^[%a ]+: ", "")
    end
    local can = x[1] ~= "craft" and x[1] ~= "disenchant" and x[1] ~= "route"
    local rough = can and ns.Rough(x[2])
    local row = { c = x, strat = x[1], id = x[2], name = d and d.name or ns.GoodName(x[2]), kind = LABEL[x[1]] or x[1], limit = limit, price = limit, sell = x[4], cap = x[5], units = x[5], profit = x[6], risk = x[8], can = can, vendor = x[1] == "vendor",
        key = "c:" .. x[1] .. ":" .. x[2], days = ns.HOLD_DAYS[x[1]] or 3, prof = x[11],
        held = x[1] == "cycle" and MarketTrader_Data.cycle and MarketTrader_Data.cycle[x[2]] and MarketTrader_Data.cycle[x[2]][3] or nil,
        deal = (x[1] == "craft" and "Craft %d, cost %s, sell %s" or x[1] == "disenchant" and "Craft %d, cost %s, dust etc. %s" or x[1] == "vendor" and "Buy %d up to %s, vendor %s" or "Buy %d up to %s, sell %s"):format(x[5], ns.Money(x[3]), ns.Money(x[4])),
        why = (rough or why) .. (rough and " Profit up to " or " Profit about ") .. ns.Money(x[6]) .. ". Risk: " .. x[8]:lower() .. "." }
    if can then
        local n, over = ns.Amount(row.key, row)
        if n ~= row.units or ns.DB.amount[row.key] then local e = ns.Expect(row, n); row.units, row.profit, row.over = n, e.profit, over end
    end
    row.each = row.units > 0 and row.profit / row.units or 0
    row.hit = row.hit or row.held
    if x[1] == "craft" or x[1] == "disenchant" then row.hour = ns.PerHour(x[2], row.each, 1) end
    return row
end
-- Every trade in one list: buy-and-hold trades for a day, 3 days and a week, and every other kind of chance, then the filters.
local RISKY = { None = 95, Low = 80, Medium = 65, High = 45 }
-- 90: the Buy and Sell timing columns, worked out once a redraw.
local SHORTKIND = { ["Hold a day"] = "1 day", ["Hold 3 days"] = "3 days", ["Hold a week"] = "Week", ["Daily cycle"] = "Cycle", ["Day of week"] = "Weekday", ["Vendor flip"] = "Vendor", ["Other house"] = "Other AH", ["Price gap"] = "Gap" }
local function timingOf(x)
    if not x.timing or (x.timingAt or 0) < ns.now() - 300 then
        local ok, t = pcall(ns.TradeTiming, x); x.timing, x.timingAt = ok and t or {}, ns.now()
    end
    return x.timing
end
local function timingText(x, side)
    local o = timingOf(x)[side]
    if not o then return "|cffaaaaaa–|r" end
    return o.tone == "good" and "|cff8fd0ae" .. o.text .. "|r" or o.tone == "warn" and "|cffffb060" .. o.text .. "|r" or o.text
end
ns.TimingText = timingText
local function tradeRows(F)
    local out, all, ids, kinds = {}, 0, {}, {}
    local function keep(r)
        if not ids[r.id] then ids[r.id] = true; all = all + 1 end                 -- items, as there's one row for each
        r.perDay = r.profit / math.max(1, r.days)
        if F.kind and not (F.kind == (r.strat or "timed") or F.kind == "prof:" .. (r.prof or "")) then return end
        if F.hold and r.days > F.hold then return end
        r.chance = r.hit or RISKY[r.risk or "Medium"] or 0
        r.spend = num(r.price) * num(r.units)
        r.exp, r.expDay, r.ret = ns.Expected(r.chance, r.profit, r.spend, r.days)
        if F.chance and r.chance < F.chance then return end
        if (F.low and r.price < F.low) or (F.high and r.price > F.high) or (F.each and r.each < F.each) or (F.total and r.profit < F.total) then return end
        local lines, fits, buyAt, tonight = ns.TradeSteps(r)
        r.steps, r.fits, r.buyAt, r.tonight = lines, fits, buyAt, tonight
        if F.fits and not fits then return end
        out[#out + 1] = r
        kinds[r.strat or "timed"] = (kinds[r.strat or "timed"] or 0) + 1
        if r.prof then kinds["prof:" .. r.prof] = (kinds["prof:" .. r.prof] or 0) + 1 end
    end
    for _, days in ipairs({ 1, 3, 7 }) do
        local list = ns.Timed(days, {})
        for _, r in ipairs(list) do r.strat, r.kind = "timed", days == 1 and "Hold a day" or days == 3 and "Hold 3 days" or "Hold a week"; keep(r) end
    end
    for _, x in ipairs(ns.Shown()) do keep(chanceRow(x)) end
    -- One row per item: its best way to trade by expected profit a day. The others go in its tooltip.
    local by_id, one = {}, {}
    for _, r in ipairs(out) do
        local b = by_id[r.id]
        if not b then by_id[r.id] = r; one[#one + 1] = r
        elseif r.expDay > b.expDay then
            r.alts = b.alts or {}; b.alts = nil; table.insert(r.alts, b)
            by_id[r.id] = r
            for k, x in ipairs(one) do if x == b then one[k] = r end end
        else b.alts = b.alts or {}; table.insert(b.alts, r) end
    end
    out = one
    ns.MarkBest(out)
    local by, up = F.sort or "expDay", F.sort == "price"
    table.sort(out, function(a, b)
        local x, y = a[by] or 0, b[by] or 0
        if x ~= y then if up then return x < y end return x > y end
        if a.profit ~= b.profit then return a.profit > b.profit end
        return a.key < b.key
    end)
    return out, all, kinds
end
ns.TradeRows = tradeRows

local said                                                       -- the last answer on this page, until you move on
local function turn(by) return function() page = page + by; said = nil; ns.Refresh() end end
local function say(p) return function(msg) said = msg; p.note:SetText(msg) end end

-- A box to type in, and a tick box with clickable words.
local function editBox(parent, typed)
    local b = CreateFrame("EditBox", nil, parent, "InputBoxTemplate"); b:SetAutoFocus(false); b:SetFontObject(ns.Font.small)
    b:SetScript("OnEscapePressed", function(e) e:ClearFocus() end); b:SetScript("OnEnterPressed", function(e) e:ClearFocus() end)
    b:SetScript("OnTextChanged", function(_, byHand) if byHand then typed(b:GetText() or "") end end)
    return b
end
-- Gold, silver and copper boxes, each with its coin. SetText takes "1g 20s" or copper; GetText gives the amount back as
-- text ("1g 20s", or "" when all three are empty), so it reads like a single box. Tab moves gold, silver, copper. Silver
-- and copper above 99 carry over when you leave the box; pasting "1g 20s" into any box fills all three.
local COIN = { "Interface\\MoneyFrame\\UI-GoldIcon", "Interface\\MoneyFrame\\UI-SilverIcon", "Interface\\MoneyFrame\\UI-CopperIcon" }
local function exactMoney(c)                                                       -- every coin, even copper on big amounts
    local g, s, k, out = math.floor(c / 10000), math.floor(c / 100) % 100, c % 100, {}
    if g > 0 then out[#out + 1] = g .. "g" end
    if s > 0 then out[#out + 1] = s .. "s" end
    if k > 0 then out[#out + 1] = k .. "c" end
    return #out > 0 and table.concat(out, " ") or "0c"
end
local function moneyBox(parent, typed)
    local m = CreateFrame("Frame", nil, parent)
    m.box, m.coin, m.text = {}, {}, ""
    local function digits(b) return tonumber(((b:GetText() or ""):gsub("%s", ""))) end
    local function read()
        local g, s, c = digits(m.box[1]), digits(m.box[2]), digits(m.box[3])
        if not (g or s or c) then return nil end
        return math.floor((g or 0) * 10000 + (s or 0) * 100 + (m.noCopper and 0 or (c or 0)) + .5)
    end
    local function show(c)
        m.filling = true
        if not c then for i = 1, 3 do m.box[i]:SetText("") end
        else
            local g, s, k = math.floor(c / 10000), math.floor(c / 100) % 100, c % 100
            m.box[1]:SetText(g > 0 and tostring(g) or "")
            m.box[2]:SetText(s > 0 and tostring(s) or "")
            m.box[3]:SetText((k > 0 or c == 0) and not m.noCopper and tostring(k) or "")
        end
        m.filling = false
        m.text = c and exactMoney(c) or ""
    end
    for i = 1, 3 do
        local b = CreateFrame("EditBox", nil, m, "InputBoxTemplate"); b:SetAutoFocus(false); b:SetFontObject(ns.Font.small)
        b:SetMaxLetters(i == 1 and 12 or 8); b:SetJustifyH("RIGHT")
        b:SetScript("OnEscapePressed", function(e) e:ClearFocus() end); b:SetScript("OnEnterPressed", function(e) e:ClearFocus() end)
        b:SetScript("OnTabPressed", function()
            local n = i % 3 + 1
            if n == 3 and m.noCopper then n = 1 end
            m.box[n]:SetFocus()
        end)
        b:SetScript("OnEditFocusGained", function(e) if i == 3 and m.noCopper then e:ClearFocus() end end)
        b:SetScript("OnEditFocusLost", function() if not m.filling then local c = read(); if c then show(c) end end end)   -- 150s becomes 1g 50s
        b:SetScript("OnTextChanged", function(_, byHand)
            if m.filling or not byHand then return end
            local words = b:GetText() or ""
            if words:find("[^%d%s]") then
                local c = words:find("[gscGSC]") and ns.ParseMoney(words)              -- pasted "1g 20s"
                if c then show(c); b:ClearFocus() else typed(words); return end          -- anything else: the page says how to type it
            end
            local c = read(); m.text = c and exactMoney(c) or ""
            typed(m.text)
        end)
        local coin = m:CreateTexture(nil, "ARTWORK"); coin:SetTexture(COIN[i])
        m.box[i], m.coin[i] = b, coin
    end
    function m:GetText() return m.text end
    function m:SetText(words)
        local c = type(words) == "number" and words or ns.ParseMoney(words or "")
        if c and m.noCopper then c = math.floor(c / 100) * 100 end
        show(c)
    end
    -- What typing into it does, in one go (for paste-like changes and tests).
    function m:Type(words)
        m:SetText(words)
        typed(tostring(words or ""):find("%S") and m.text == "" and tostring(words) or m.text)
    end
    function m:HasFocus() for i = 1, 3 do if m.box[i]:HasFocus() then return true end end return false end
    function m:ClearFocus() for i = 1, 3 do m.box[i]:ClearFocus() end end
    -- Items that sell in whole silver: the copper box is greyed out.
    function m:SetStep(step)
        local off = step and step >= 100 or false
        if off == (m.noCopper or false) then return end
        m.noCopper = off or nil
        m.box[3]:EnableMouse(not off); m.box[3]:SetAlpha(off and .35 or 1); m.coin[3]:SetAlpha(off and .35 or 1)
        if off then m.box[3]:ClearFocus(); m.filling = true; m.box[3]:SetText(""); m.filling = false end
    end
    -- Silver and copper boxes hold two digits; gold takes the rest. The box frame's border reaches 5 pixels outside it.
    function m:SetSize(w, h)
        m:SetWidth(w); m:SetHeight(h)
        local icon, pad = math.max(10, h * .6), 7
        local small = math.max(22, h * 1.25)
        local gold = math.max(28, w - 2 * small - 3 * (icon + pad) - 5)
        local x = 5
        for i, bw in ipairs({ gold, small, small }) do
            local b = m.box[i]
            b:ClearAllPoints(); b:SetPoint("TOPLEFT", m, "TOPLEFT", x, 0); b:SetWidth(bw); b:SetHeight(h)
            m.coin[i]:ClearAllPoints(); m.coin[i]:SetPoint("LEFT", b, "RIGHT", 2, 0); m.coin[i]:SetSize(icon, icon)
            x = x + bw + icon + pad
        end
    end
    function m:Needs(h) return 28 + 2 * math.max(22, h * 1.25) + 3 * (math.max(10, h * .6) + 7) + 5 end
    m:SetSize(120, 20)
    return m
end
local function tickBox(parent, words, click)
    local b = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
    b.label = text(parent, "small"); b.label:SetText(words or "")
    b:SetScript("OnClick", function() click(b:GetChecked() and true or false) end)
    return b
end
local function placeTick(b, x, y, wide, t)
    b:ClearAllPoints(); b:SetSize(22 * t, 22 * t); b:SetPoint("TOPLEFT", x, y)
    at(b.label, x + 26 * t, y - 5 * t); b.label:SetWidth(wide - 26 * t)
    b:SetHitRectInsets(0, -(wide - 30 * t), 0, 0)
end

-- A scroll bar beside a list: drag it, or turn the mouse wheel anywhere over the list. onMove(first row shown).
function ns.ScrollBar(parent, onMove)
    local b = CreateFrame("Slider", nil, parent)
    b:SetOrientation("VERTICAL"); b:SetValueStep(1); b:SetObeyStepOnDrag(true); b:SetWidth(8)
    b.back = b:CreateTexture(nil, "BACKGROUND"); b.back:SetAllPoints(); b.back:SetColorTexture(1, 1, 1, .06)
    b.thumb = b:CreateTexture(nil, "OVERLAY"); b.thumb:SetColorTexture(ns.Thumb()); ns.thumbs = ns.thumbs or {}; ns.thumbs[#ns.thumbs + 1] = b.thumb; b.thumb:SetSize(8, 30); b:SetThumbTexture(b.thumb)
    b:SetScript("OnValueChanged", function(_, v) if not b.quiet then onMove(math.floor(v + .5)) end end)
    parent:EnableMouseWheel(true)
    parent:SetScript("OnMouseWheel", function(_, d) if b:IsShown() then local lo, hi = b:GetMinMaxValues(); onMove(math.max(lo, math.min(hi, math.floor(b:GetValue() + .5) - d * 3))) end end)
    function b.set(first, count, rows)
        local most = math.max(1, count - rows + 1)
        b:SetShown(count > rows)
        b.quiet = true; b:SetMinMaxValues(1, most); b:SetValue(first); b.quiet = nil
        b.thumb:SetHeight(math.max(16, (b:GetHeight() or 100) * math.min(1, rows / math.max(1, count))))
    end
    return b
end

-- 108. Scrolling only redraws the rows: the lists come from the last full redraw instead of being worked out again, and
-- the mouse wheel's steps are gathered into one redraw a frame.
local kept = {}
local function keep(key, make)
    if ns.scrolling and kept[key] then return unpack(kept[key]) end
    local r = { make() }
    kept[key] = r
    return unpack(r)
end
local scrollDue
function ns.ScrollRefresh(sidePanel)
    if scrollDue then scrollDue.side = scrollDue.side or sidePanel; return end
    scrollDue = { side = sidePanel }
    C_Timer.After(0, function()
        local d = scrollDue; scrollDue = nil
        ns.scrolling = d.side and "side" or "main"
        local ok, err = pcall(ns.Refresh)
        ns.scrolling = nil
        if not ok then error(err) end
    end)
end

-- Keeps a list's first row in range, sets its scroll bar and count, and gives the offset to start from.
local function span(p, count, rows)
    local most = math.max(1, count - rows + 1)
    page = math.min(math.max(1, page), most)
    p.scroll.set(page, count, rows)
    p.pages:SetText(count > rows and ("%d to %d of %d. Scroll for more."):format(page, math.min(count, page + rows - 1), count) or "")
    return page - 1
end

-- A page that lists things: a line of text on top, rows that scroll, and a count at the bottom.
---------------------------------------------------------------------------------------------------
-- 97/98. The price check pane: beside Shopping (for you; never an investment) and beside Investments (to resell). Type a
-- name (suggestions come up as you type), see the next 10 price levels, click one to fill in "everything up to here",
-- then Buy and Confirm: two clicks, never over your price.
function ns.AgeText(ts)
    local m = math.max(0, math.floor((ns.now() - ts) / 60))
    return m < 2 and "just now" or m < 60 and m .. " min ago" or m < 120 and "an hour ago" or m < 2880 and math.floor(m / 60) .. " hours ago" or math.floor(m / 1440) .. " days ago"
end
local function pricePane(page, invest, host)
    local q = CreateFrame("Frame", nil, host or win)                  -- beside its page; on a small window, in its place
    page.pane, q.invest, q.page = q, invest, page
    page.paneBtn = button(page, invest and "Buy to resell" or "Price check", function() page.paneOnly = true; ns.Refresh() end)
    q.back = button(q, "Back to the list", function() page.paneOnly = false; ns.Refresh() end)
    q.title, q.findLabel, q.info, q.status = text(q, "title"), text(q, "small"), text(q, "small"), text(q, "small")
    q.title:SetText(invest and "Buy to resell" or "Price check, for you"); q.title:SetWordWrap(false)
    q.findLabel:SetText("Item"); q.info:SetMaxLines(3); q.status:SetMaxLines(3)
    local function say(words)
        q.said = words
        if words and words:find("^Bought") then C_Timer.After(2, function() if q.load then q.load() end end) end
        ns.Refresh()
    end
    q.say = say
    function q.pick(id, name, extra)
        q.id, q.name, q.extra, q.sugList, q.said = id, name or ns.GoodName(id), extra, nil, nil
        q.find:SetText(q.name); q.find:ClearFocus(); q.n:SetText(""); q.cap:SetText("")
        if invest then
            q.trade = ns.TradeFor(id)
            local d = ns.Item(id)
            q.days = q.trade and q.trade.days or nil
            q.aim:SetText(q.trade and q.trade.sell or d and d.usual > 0 and d.usual or "")
        end
        q.load()
    end
    function q.load()
        if not q.id then return ns.Refresh() end
        if ns.atAuctionHouse then
            q.checking = true
            ns.Levels(q.id, function(levels) q.checking = nil; if not levels then q.said = "No live answer: these are the last prices the addon has." end; ns.Refresh() end)
        end
        ns.Refresh()
    end
    function q.enter()
        local words = (q.find:GetText() or ""):gsub("^%s+", ""):gsub("%s+$", "")
        if words == "" then return end
        local id = ns.IdFromName(words)
        if id and id > 0 then return q.pick(id) end
        local list = ns.ItemSuggest(words, 6)
        if #list > 0 then return q.pick(list[1].id, list[1].name) end
        say("Looking it up on the auction house...")
        ns.LookupName(words, function(found, why)
            if not found then return say(why) end
            if #found == 0 then return say(("Nothing called %s is for sale."):format(words)) end
            if #found == 1 then return q.pick(found[1].id, found[1].name, found[1]) end
            q.sugList, q.said = found, ("%d things match: pick one."):format(#found); ns.Refresh()
        end)
    end
    q.find = editBox(q, function(words) q.sugList = ns.ItemSuggest(words, 6); q.said = nil; ns.Refresh() end)
    q.find:SetScript("OnEnterPressed", function(e) e:ClearFocus(); q.enter() end)
    q.find:SetScript("OnEscapePressed", function(e) e:ClearFocus(); q.sugList = nil; ns.Refresh() end)
    q.check = button(q, "Check", function() if not ns.atAuctionHouse then say("Open the auction house for live prices.") else q.load() end end)
    q.sugBox = CreateFrame("Frame", nil, q); q.sugBox:SetFrameLevel((q:GetFrameLevel() or 1) + 20)
    q.sugBox.bg = q.sugBox:CreateTexture(nil, "BACKGROUND"); q.sugBox.bg:SetAllPoints(); q.sugBox.bg:SetColorTexture(.08, .09, .1, .98)
    q.sug = {}
    for i = 1, 8 do
        local b = button(q.sugBox, "", function(self) local x = q.sugList and q.sugList[i]; if x then q.pick(x.id, x.name, x.min and x or nil) end end)
        q.sug[i] = b
    end
    q.lv = {}
    for i = 1, 10 do
        local r = CreateFrame("Button", nil, q)
        r.bg = r:CreateTexture(nil, "BACKGROUND"); r.bg:SetAllPoints()
        r:SetHighlightTexture("Interface\\Buttons\\WHITE8X8"); r:GetHighlightTexture():SetVertexColor(1, 1, 1, .1)
        r.cell = {}
        for k = 1, 5 do r.cell[k] = text(r, "small"); r.cell[k]:SetWordWrap(false) end
        r:SetScript("OnClick", function() q.choose(i) end)
        q.lv[i] = r
    end
    function q.choose(i)
        local levels = q.levels or {}
        if not levels[i] then return end
        local run = 0
        for k = 1, i do run = run + levels[k][2] end
        q.n:SetText(tostring(run)); q.cap:SetText(levels[i][1]); q.said = nil
        ns.Refresh()
    end
    q.nLabel, q.capLabel = text(q, "small"), text(q, "small"); q.nLabel:SetText("How many"); q.capLabel:SetText("Most each")
    q.n = editBox(q, function() q.said = nil; ns.Refresh() end)
    q.cap = moneyBox(q, function() q.said = nil; ns.Refresh() end)
    if invest then
        q.aimLabel, q.dayLabel = text(q, "small"), text(q, "small"); q.aimLabel:SetText("Sell at"); q.dayLabel:SetText("Sell within")
        q.aim = moneyBox(q, function() q.said = nil; ns.Refresh() end)
        q.dayB = {}
        for k, d in ipairs({ 1, 3, 7 }) do q.dayB[k] = button(q, d == 1 and "1 day" or d .. " days", function() q.days = d; q.said = nil; ns.Refresh() end); q.dayB[k].days = d end
    end
    -- What typed amounts would cost, cheapest first: cost, units found, the dearest price reached.
    function q.cost(n)
        local cost, got, top = 0, 0, 0
        for _, l in ipairs(q.levels or {}) do
            if got >= n then break end
            local take = math.min(l[2], n - got)
            cost, got, top = cost + take * l[1], got + take, l[1]
        end
        return cost, got, top
    end
    q.buy = button(q, "Buy", function()
        if not q.id then return say("Type an item first.") end
        local n = tonumber(q.n:GetText() or "")
        if not n or n < 1 or n ~= math.floor(n) then return say("Type how many, or click a price level.") end
        local cost, got, top = q.cost(n)
        local cap = ns.ParseMoney(q.cap:GetText()) or top
        if got < n then return say(("Only %d are listed in these levels. Lower How many."):format(got)) end
        if cap <= 0 then return say("Type the most you'd pay for each.") end
        local plan
        if invest then
            local sell = ns.ParseMoney(q.aim:GetText())
            if not sell or sell <= 0 then return say("Type the price you'll sell at.") end
            if not q.days then return say("Pick how long you'll hold it: 1, 3 or 7 days.") end
            plan = { kind = q.trade and q.trade.days == q.days and q.trade.kind or "timed" .. q.days, sell = sell, days = q.days }
        end
        ns.PaneBuy(q.id, n, cap, cost, plan, say)
    end)
    -- Lay it all out in a box w wide and h high.
    function q.layout(w, h, t)
        q.w, q.t = w, t
        at(q.title, 0, -2, 0)
        local y = 22 * t
        at(q.findLabel, 0, -y - 4 * t)
        q.find:ClearAllPoints(); q.find:SetPoint("TOPLEFT", 36 * t, -y); q.find:SetSize(w - 36 * t - 62 * t, 20 * t)
        q.check:ClearAllPoints(); q.check:SetPoint("TOPRIGHT", 0, -y); q.check:SetSize(56 * t, 20 * t)
        q.sugBox:ClearAllPoints(); q.sugBox:SetPoint("TOPLEFT", 32 * t, -y - 21 * t); q.sugBox:SetWidth(w - 32 * t - 62 * t)
        for i, b in ipairs(q.sug) do b:ClearAllPoints(); b:SetPoint("TOPLEFT", 2, -2 - (i - 1) * 19 * t); b:SetSize(w - 32 * t - 62 * t - 4, 18 * t) end
        y = y + 26 * t
        local small = h < 300 * t                                     -- a short box: fewer lines of words
        q.info:SetMaxLines(small and 2 or 3); q.status:SetMaxLines(small and 2 or 3)
        at(q.info, 0, -y, 0); q.info:SetHeight((small and 28 or 40) * t); y = y + (small and 30 or 42) * t
        -- the bottom: amount line(s), invest line(s), Buy, status
        local capW, n1 = q.cap:Needs(20 * t), 56 * t + 46 * t + 10
        local oneLine = n1 + 62 * t + capW <= w
        local aimW = invest and q.aim:Needs(20 * t) or 0
        local investOne = invest and (48 * t + aimW + 10 + 66 * t + 3 * 50 * t <= w)
        local bottom = (oneLine and 24 or 48) * t + (invest and (investOne and 24 or 48) * t or 0) + 24 * t + (small and 28 or 40) * t
        local rowH = 16 * t
        q.rowsShown = math.max(1, math.min(10, math.floor((h - y - 16 * t - bottom) / rowH)))
        local colW = { .27, .13, .17, .25, .18 }
        local function cols(r, cells, yy)
            local x = 0
            for k = 1, 5 do local c = cells[k]; c:ClearAllPoints(); c:SetPoint("TOPLEFT", r, "TOPLEFT", x + 2, yy); c:SetWidth(w * colW[k] - 4); x = x + w * colW[k] end
        end
        q.colHeads = q.colHeads or {}
        if #q.colHeads == 0 then for k, word in ipairs({ "Price each", "Here", "Total", "Cost", "vs usual" }) do q.colHeads[k] = text(q, "dim"); q.colHeads[k]:SetText(word); q.colHeads[k]:SetWordWrap(false) end end
        cols(q, q.colHeads, -y); y = y + 16 * t
        for i, r in ipairs(q.lv) do
            r:ClearAllPoints(); r:SetPoint("TOPLEFT", 0, -y - (i - 1) * rowH); r:SetSize(w, rowH)
            cols(r, r.cell, -1)
            r.wanted = i <= q.rowsShown
        end
        y = y + q.rowsShown * rowH + 6 * t
        at(q.nLabel, 0, -y - 4 * t); q.n:ClearAllPoints(); q.n:SetPoint("TOPLEFT", 56 * t, -y); q.n:SetSize(46 * t, 20 * t)
        if oneLine then at(q.capLabel, n1, -y - 4 * t); q.cap:ClearAllPoints(); q.cap:SetPoint("TOPLEFT", n1 + 62 * t, -y); y = y + 24 * t
        else y = y + 24 * t; at(q.capLabel, 0, -y - 4 * t); q.cap:ClearAllPoints(); q.cap:SetPoint("TOPLEFT", 62 * t, -y); y = y + 24 * t end
        q.cap:SetSize(capW, 20 * t)
        if invest then
            at(q.aimLabel, 0, -y - 4 * t); q.aim:ClearAllPoints(); q.aim:SetPoint("TOPLEFT", 48 * t, -y); q.aim:SetSize(aimW, 20 * t)
            local x = 48 * t + aimW + 10
            if not investOne then y = y + 24 * t; x = 0 end
            at(q.dayLabel, x, -y - 4 * t); x = x + 66 * t
            for k, b in ipairs(q.dayB) do b:ClearAllPoints(); b:SetPoint("TOPLEFT", x + (k - 1) * 50 * t, -y); b:SetSize(46 * t, 20 * t) end
            y = y + 24 * t
        end
        q.buy:ClearAllPoints(); q.buy:SetPoint("TOPLEFT", 0, -y); q.buy:SetSize(80 * t, 20 * t)
        q.back:ClearAllPoints(); q.back:SetPoint("TOPRIGHT", 0, -y); q.back:SetSize(110 * t, 20 * t)
        y = y + 24 * t
        at(q.status, 0, -y, 0); q.status:SetHeight((small and 28 or 40) * t)
    end
    -- Fill it in from the newest prices.
    function q.draw()
        local id, t = q.id, q.t or 1
        local list = q.sugList
        q.sugBox:SetShown(list ~= nil and #list > 0)
        for i, b in ipairs(q.sug) do
            local x = list and list[i]
            b:SetShown(x ~= nil and i <= 6)
            if x then b:SetText(x.name .. (x.min and ("  |cffaaaaaa%s|r"):format(ns.Money(x.min)) or "")) end
        end
        if list then q.sugBox:SetHeight(math.min(#list, 6) * 19 * t + 4) end
        local data = id and ns.PaneLevels(id)
        local levels = data and data.levels or {}
        if id and #levels == 0 and q.extra and q.extra.min > 0 then levels = { { q.extra.min, math.max(1, q.extra.n) } } end
        q.levels = levels
        local d = id and ns.Item(id)
        local usual = d and d.usual > 0 and d.usual or nil
        if not id then
            q.info:SetText(invest and "Type an item to buy to resell. It goes on Investments with the price you'll sell at and when by. Items the Trades page suggests come with its target filled in."
                or "Type an item to see what it costs now and buy it. These buys are for you: they never go on Investments.")
        else
            local held = ns.AllStock and ns.AllStock()[id]
            local bits = { "|cffffd100" .. q.name .. "|r" }
            if usual then bits[#bits + 1] = "usually " .. ns.Money(usual) end
            if d and d.rate then bits[#bits + 1] = ("about %d sell a day"):format(math.floor(d.rate + .5)) end
            if held and held.total > 0 then bits[#bits + 1] = ("you hold %d"):format(held.total) end
            local when = q.checking and "Checking live prices..." or data.from == "live" and ("Live at %s."):format(date("%H:%M", data.at))
                or ("From %s at %s (%s).%s"):format(data.from == "your scan" and "your scan" or "the price update", date("%H:%M", num(data.at)), ns.AgeText(num(data.at)), ns.atAuctionHouse and " Press Check for live prices." or " Live at the auction house.")
            if not data.stack then when = when .. " |cffffb060It doesn't stack: buy it on the game's Browse tab.|r" end
            if invest and q.trade then when = when .. " " .. q.trade.from .. "." end
            q.info:SetText(table.concat(bits, ", ") .. ". " .. when)
        end
        local n = tonumber(q.n:GetText() or "") or 0
        local run, cost = 0, 0
        for i, r in ipairs(q.lv) do
            local l = levels[i]
            r:SetShown(r.wanted and l ~= nil)
            if l then
                run, cost = run + l[2], cost + l[1] * l[2]
                local vs = usual and (l[1] / usual - 1)
                r.cell[1]:SetText(ns.Money(l[1])); r.cell[2]:SetText(tostring(l[2])); r.cell[3]:SetText(tostring(run)); r.cell[4]:SetText(ns.Money(cost))
                r.cell[5]:SetText(vs and ((vs <= 0 and "|cff8fd0ae" or "|cffffb060") .. (vs > 0 and "+" or "") .. math.floor(vs * 100 + (vs >= 0 and .5 or -.5)) .. "%|r") or "–")
                local inside = n > 0 and run - l[2] < n
                if inside then r.bg:SetColorTexture(.2, .4, .3, .35) else r.bg:SetColorTexture(1, 1, 1, i % 2 == 0 and .03 or 0) end
            end
        end
        for _, c in ipairs(q.colHeads or {}) do c:SetShown(id ~= nil and #levels > 0) end
        local offer = ns.Offer()
        local mine = offer and offer.id == id
        q.buy:SetText(mine and offer.stage == "offer" and "Confirm" or "Buy")
        q.buy:SetEnabled(id ~= nil and data and data.stack and not (mine and offer.stage == "buying") or false)
        q.check:SetEnabled(id ~= nil)
        if invest then for _, b in ipairs(q.dayB) do if q.days == b.days then b.face:SetColorTexture(ns.Face()) else b.face:SetColorTexture(.24, .25, .27, .95) end end end
        local line = q.said
        if not line and id and n > 0 then
            local c, got, top = q.cost(n)
            if got < n then line = ("Only %d listed in these levels."):format(got)
            else
                line = ("%d would cost %s, %s each on average, the dearest at %s."):format(n, ns.Money(c), ns.Money(math.floor(c / n + .5)), ns.Money(top))
                local sell = invest and ns.ParseMoney(q.aim:GetText())
                if sell and sell > 0 then
                    local back = sell * n * (1 - (MarketTrader_Data.cut or 5) / 100)
                    line = line .. (" Sold at %s: %s%s after the cut."):format(ns.Money(sell), back >= c and "|cff8fd0ae+" or "|cffff7060-", ns.Money(math.floor(math.abs(back - c) + .5))) .. "|r"
                end
            end
        elseif not line and id then line = #levels > 0 and "Click a price level to buy everything up to it, or type how many." or "None for sale in the last prices." end
        q.status:SetText(line or "")
    end
    return q
end

local function listPage(name, check)
    local p = CreateFrame("Frame", nil, win)
    win[name], p.rows = p, {}
    p.note = text(p, "small"); p.note:SetMaxLines(2)
    p.prev, p.next, p.pages = button(p, "Back", turn(-1)), button(p, "Next", turn(1)), text(p, "dim")
    p.prev:Hide(); p.next:Hide()                                       -- the scroll bar does their job now
    p.scroll = ns.ScrollBar(p, function(first) page = first; ns.ScrollRefresh() end)
    function p.row(i)
        local r = p.rows[i]
        if not r then
            r = CreateFrame("Frame", nil, p); p.rows[i] = r
            r.title, r.deal, r.why = text(r, "title"), text(r, "small"), text(r, "dim")
            r.title:SetWordWrap(false); r.deal:SetWordWrap(false); r.why:SetMaxLines(2)
            r.check = button(r, "Check", function() check(p, r) end)
            r.more = button(r, p.moreText or "Cancel", function() p.second(r) end); r.more:Hide()
            if p.typed then r.box = editBox(r, function(words) p.typed(r, words) end) end
            if p.tip then                                               -- hover a row, or its second button, for more
                local function show(owner)
                    local title, lines = p.tip(r.row); if not title then return end
                    ns.ShowTip(owner, "ANCHOR_RIGHT", title, lines)
                end
                r:EnableMouse(true)
                r:SetScript("OnEnter", function() show(r) end); r:SetScript("OnLeave", function() GameTooltip:Hide() end)
                r.more:SetScript("OnEnter", function() show(r.more) end); r.more:SetScript("OnLeave", function() GameTooltip:Hide() end)
            end
        end
        return r
    end
    return p
end

-- Places everything on a list page and returns how many rows fit.
local fitList
local function refit(p) if p.fit and ((p.table and (not p.useTable or p.useTable()) or false) ~= p.tabled or p.table ~= p.laid) then return fitList(p, unpack(p.fit)) end end
function fitList(p, width, height, t)
    local wide = width >= 560 * t
    local top, foot = (p.filter and not wide and 56 or 34) * t, 30 * t
    if p.head then top = p.head(width, t) end
    for k, b in ipairs({ p.filter, p.recipes }) do at(b, 12 + (k - 1) * 138 * t, 0); b:SetSize(134 * t, 22 * t) end
    if p.head then elseif p.filter and not wide then at(p.note, 14, -27 * t, -12) else at(p.note, p.filter and 14 + 278 * t or 14, -3, -12) end
    p.fit = { width, height, t }
    p.tabled = p.table and (not p.useTable or p.useTable()) or false
    p.laid = p.table
    for _, x in pairs(p.tables or {}) do if x ~= p.table or not p.tabled then x.hide() end end
    if p.tabled then
        for i = 1, #p.rows do p.rows[i]:Hide() end
        p.table.show()
        local n = p.table.layout(14, -top, width - 26, height - top - foot, t)
        p.scroll:ClearAllPoints(); p.scroll:SetPoint("TOPRIGHT", -2, -top - 30 * t); p.scroll:SetPoint("BOTTOMRIGHT", -2, foot)
        p.pages:ClearAllPoints(); p.pages:SetPoint("BOTTOMLEFT", 22, 12)
        return n
    elseif p.table then p.table.hide() end
    local high = (wide and 48 or p.tall or 62) * t
    local n = math.max(1, math.floor((height - top - foot) / high))
    for i = 1, n do
        local r = p.row(i)
        at(r, 14, -top - (i - 1) * high, -12); r:SetHeight(high)
        local room = width - 26 - 64 * t
        at(r.title, 0, -2); at(r.deal, wide and room / 2 + 8 or 0, wide and -3 or -17 * t); at(r.why, 0, wide and -18 * t or -31 * t)
        r.title:SetWidth(wide and room / 2 or room); r.deal:SetWidth(wide and room / 2 - 8 or room); r.why:SetWidth(room)
        r.check:ClearAllPoints(); r.check:SetPoint("TOPRIGHT", 0, -2); r.check:SetSize(56 * t, 20 * t)
        r.more:ClearAllPoints(); r.more:SetPoint("TOPRIGHT", 0, -2 - 22 * t); r.more:SetSize(56 * t, 20 * t)
        r.why:SetMaxLines(not wide and p.tall and 4 or 2)
        if r.box then r.box:ClearAllPoints(); r.box:SetPoint("TOPRIGHT", -2, -3 - 22 * t); r.box:SetSize(50 * t, 18 * t) end
    end
    for i = n + 1, #p.rows do p.rows[i]:Hide() end
    p.scroll:ClearAllPoints(); p.scroll:SetPoint("TOPRIGHT", -2, -top); p.scroll:SetPoint("BOTTOMRIGHT", -2, foot)
    p.pages:ClearAllPoints(); p.pages:SetPoint("BOTTOMLEFT", 22, 12)
    return n
end

---------------------------------------------------------------------------------------------------
-- Settings

local SLIDERS = {
    { "Main window size", 60, 160, 5, function(ui) return ui.main.scale end, function(ui, v) ui.main.scale = v end },
    { "Sell panel size", 60, 160, 5, function(ui) return ui.sell.scale end, function(ui, v) ui.sell.scale = v end },
    { "Text size", 80, 150, 5, function(ui) return ui.text end, function(ui, v) ui.text = v end },
    { "Background opacity", 0, 100, 5, function(ui) return ui.back end, function(ui, v) ui.back = v end, true },
    { "Opacity when the mouse is away", 20, 100, 5, function(ui) return ui.away end, function(ui, v) ui.away = v end, true },
    { "Row stripes", 0, 25, 1, function(ui) return ui.stripe or 8 end, function(ui, v) ui.stripe = v end, false, function(v) return ("Row stripes: |cffffd100%d|r"):format(v) end },
    { "Master Chef rank on this character", 0, 5, 1, function() return (ns.ChefRank()) end, function(_, v) ns.SetChef(v) end, false,
        function(v) local _, from = ns.ChefRank(); return ("Master Chef rank on this character: |cffffd100%d|r%s"):format(v, from == "read" and " (read from your Legacy)" or "") end },
}
local CHECKS = {
    { "Lock the windows in place", "lock" }, { "Snap to the screen edge and auction house", "snap" },
    { "Open the Sell panel with the auction house", function(v) if v == nil then return ns.DB.dock ~= false end; ns.DB.dock = v end },
    { "Open the Mail panel with the mailbox", "mailDock" },
    { "Fit chances to the gold I'm carrying", "fit" }, { "Only crafts my characters have the profession for", "mine" }, { "Hide the windows in combat", "combat" }, { "Add prices to item tooltips", "tips" }, { "Show chat messages", "chat" },
    { "Play a chime when a scan finishes", "chime" }, { "Show the Market Trader icon", "icon" }, { "Lock the icon in place", "iconLock" },
    { "Tell me in chat when a batch has sold", "soldChat" }, { "Play a sound when a batch has sold", "soldSound" }, { "Mark the icon when a batch has sold", "soldIcon" },
    { "On hover, show what herbs are worth", "herbs" }, { "On hover, show what ore veins are worth", "veins" }, { "On hover, show what beasts are worth to skin", "beasts" },
    { "This character has Bartering (5% off vendors)", function(v) if v == nil then return (ns.HasBartering()) end; ns.SetBartering(v) end },
    { "I have a Greenhouse", "greenhouse" },
    { "Sell or craft: include recipes I can learn", "learnable" },
    { "Keep Market Trader behind game windows", function(v) if v == nil then return ns.DB.ui.behind end; ns.DB.ui.behind = v; ns.ApplyLayers() end },
    { "Always show full tooltips (otherwise hold Shift)", "fullTips" },
    { "Lines between table columns", function(v) if v == nil then return ns.DB.ui.guides ~= false end; ns.DB.ui.guides = v end },
    { "Put every table's columns and sorting back to normal", function(v) if v == nil then return false end; if v then ns.ResetColumns(); C_Timer.After(.1, function() ns.Refresh() end) end end },
    { "Compact Sell panel", "compactSell" },
}

-- Thresholds: money typed like 20g or 50s, the rest as plain numbers.
local function threshText(t, v) return t[8] == "money" and ns.Money(v) or t[8] == "pct" and v .. "%" or tostring(v) end
local function threshRead(t, words)
    words = tostring(words or ""):gsub("%%", ""):gsub("^%s+", ""):gsub("%s+$", "")
    if t[8] == "money" then return ns.ParseMoney(words) end
    return tonumber(words)
end
local SURE = { "sure", "Listing", "How sure a batch should be to sell before it expires", 90, 80, 95, 5, "pct" }
local function settingsPage()
    local p = CreateFrame("Frame", nil, win); win.Settings = p
    p.view = "general"
    local function view(v) return function() p.view = v; p.scroll:SetVerticalScroll(0); if p.fitArgs then p.refit() end; ns.Refresh() end end
    p.general = button(p, "General", view("general"))
    p.thresholds = button(p, "Thresholds", view("thr"))
    p.scroll = CreateFrame("ScrollFrame", nil, p, "UIPanelScrollFrameTemplate")
    local c = CreateFrame("Frame", nil, p.scroll); p.body = c; p.scroll:SetScrollChild(c); c:SetSize(300, 300)
    p.sliders, p.checks = {}, {}
    for i, d in ipairs(SLIDERS) do
        local s = CreateFrame("Slider", nil, c)
        s.label = text(c, "small")
        local bar = s:CreateTexture(nil, "BACKGROUND"); bar:SetColorTexture(.35, .36, .39, 1); bar:SetPoint("LEFT"); bar:SetPoint("RIGHT"); bar:SetHeight(3)
        s:SetOrientation("HORIZONTAL"); s:SetThumbTexture("Interface\\Buttons\\UI-SliderBar-Button-Horizontal"); s:EnableMouse(true)
        s:SetMinMaxValues(d[2], d[3]); s:SetValueStep(d[4]); s:SetObeyStepOnDrag(true)
        s:SetScript("OnValueChanged", function(_, v)
            v = math.floor(v / d[4] + .5) * d[4]
            s.label:SetText(d[8] and d[8](v) or ("%s: |cffffd100%d%%|r"):format(d[1], v))
            if not p.filling and d[7] and d[5](ns.DB.ui) ~= v then d[6](ns.DB.ui, v); ns.ApplyBack() end
        end)
        -- Sizes change when you let go, so the slider doesn't move away from the mouse.
        s:SetScript("OnMouseUp", function()
            local v = math.floor(s:GetValue() / d[4] + .5) * d[4]
            if d[5](ns.DB.ui) ~= v then d[6](ns.DB.ui, v); ns.ApplyUI() end
        end)
        p.sliders[i] = s
    end
    for i, d in ipairs(CHECKS) do
        p.checks[i] = tickBox(c, d[1], function(v)
            if type(d[2]) == "function" then d[2](v) else ns.DB.ui[d[2]] = v end
            ns.ApplyUI()
        end)
    end
    -- My playtimes: when you're usually on, for planning trades. "19-23", "18:30-01:00" or "off"; empty means not set.
    p.playTitle = text(c, "title"); p.playTitle:SetText("My playtimes")
    p.playHelp = text(c, "dim"); p.playHelp:SetText("When you're usually on, like 19-23 or 18:30-01:00, or off. Leave them all empty to plan as if you're always on.")
    p.play = {}
    for k, day in ipairs(ns.PLAY_DAYS) do
        local b = editBox(c, function(words) if not ns.SetPlayDay(k, words) then said = "Type hours like 19-23, 18:30-01:00 or off." else said = nil end end)
        b.label = text(c, "small"); b.label:SetText(day)
        p.play[k] = b
    end
    -- The Thresholds view: one row per setting, grouped, each with its own Reset.
    p.thr, p.heads = {}, {}
    local list = {}
    for _, t in ipairs(ns.THRESH) do list[#list + 1] = t end
    table.insert(list, 11, SURE)
    for k, t in ipairs(list) do
        if not p.heads[t[2]] then local h = text(c, "title"); h:SetText(t[2]); p.heads[t[2]] = h; p.heads[#p.heads + 1] = t[2] end
        local r = { t = t }
        r.label = text(c, "small"); r.label:SetText(t[3])
        r.box = (t[8] == "money" and moneyBox or editBox)(c, function(words)
            local v = threshRead(t, words)
            if not v then p.thrSaid = ("Type %s for: %s."):format(t[8] == "money" and "an amount like 20g or 50s" or "a number", t[3]:lower()); return end
            p.thrSaid = nil
            if t[1] == "sure" then ns.DB.ui.sure = math.max(80, math.min(95, math.floor(v / 5 + .5) * 5)) else ns.SetT(t[1], v) end
        end)
        if t.tick then
            r.tick = CreateFrame("CheckButton", nil, c, "UICheckButtonTemplate")
            r.tick:SetScript("OnClick", function() if type(ns.DB.thr) ~= "table" then ns.DB.thr = {} end; ns.DB.thr[t.tick] = r.tick:GetChecked() and true or nil; ns.Refresh() end)
        end
        r.reset = button(c, "Reset", function()
            if t[1] == "sure" then ns.DB.ui.sure = 90 else ns.SetT(t[1], nil) end
            r.box:ClearFocus(); ns.Refresh()
        end)
        r.note = text(c, "dim")
        p.thr[k] = r
    end
    p.thrHelp = text(c, "dim")
    p.presets = {}
    for _, o in ipairs({ { "careful", "Careful" }, { "balanced", "Balanced" }, { "bold", "Bold" } }) do
        local b = button(c, o[2], function() p.thrSaid = ns.ApplyPreset(o[1]); ns.Refresh() end)
        b:SetScript("OnEnter", function()
            ns.ShowTip(b, "ANCHOR_TOP", o[2], { o[1] == "careful" and "Surer, bigger wins: higher chances, margins and profits, less gold on one item." or o[1] == "bold" and "Thinner, riskier wins: lower chances and margins, more gold on one item." or "The standard settings.",
                "Sets every threshold below at once, except the value of your time. You can still change any one after." })
        end)
        b:SetScript("OnLeave", function() GameTooltip:Hide() end)
        b.key = o[1]; p.presets[#p.presets + 1] = b
    end
    p.reset = button(c, "Reset to defaults", function() ns.ResetUI() end)
    p.clearInv = button(c, "Clear investment history", function()
        if p.askInv then local n = ns.ClearInvestments(); p.askInv = nil; p.invSaid = ("Cleared %d investment lines. Your gold records and weekly report keep them."):format(n)
        else p.askInv = true; p.invSaid = nil end
        ns.Refresh()
    end)
    p.keepInv = button(c, "Keep them", function() p.askInv = nil; ns.Refresh() end); p.keepInv:Hide()
    p.invNote = text(c, "dim")
    p.help = text(c, "dim")
    p.help:SetText("Drag a window to move it, or its bottom corner to resize it. Near the left or right of the screen, or the side of the auction house, it snaps into place. "
        .. "The - button collapses it to a small tab.\nLost a window? Type /mkt reset.")
    p.version = text(c, "dim")
end

local fitSettings
function fitSettings(p, width, height, t)
    p.fitArgs = { width, height, t }; p.refit = function() fitSettings(p, unpack(p.fitArgs)) end
    at(p.general, 12, 0); p.general:SetSize(90 * t, 20 * t); at(p.thresholds, 16 + 90 * t, 0); p.thresholds:SetSize(90 * t, 20 * t)
    at(p.scroll, 10, -26 * t); p.scroll:SetPoint("BOTTOMRIGHT", -30, 12)
    local two, inner = width >= 560 * t, width - 46
    local thr = p.view == "thr"
    for _, s in ipairs(p.sliders) do s:SetShown(not thr); s.label:SetShown(not thr) end
    for _, b in ipairs(p.checks) do b:SetShown(not thr); b.label:SetShown(not thr) end
    for _, x in ipairs({ p.playTitle, p.playHelp, p.reset, p.help, p.version, p.clearInv, p.invNote }) do x:SetShown(not thr) end
    p.keepInv:SetShown(not thr and p.askInv and true or false)
    for _, b in ipairs(p.play) do b:SetShown(not thr); b.label:SetShown(not thr) end
    for _, name in ipairs(p.heads) do p.heads[name]:SetShown(thr) end
    for _, r in ipairs(p.thr) do for _, x in ipairs({ r.label, r.box, r.reset, r.note, r.tick }) do x:SetShown(thr) end end
    p.thrHelp:SetShown(thr)
    for _, b in ipairs(p.presets) do b:SetShown(thr) end
    if thr then
        local last
        at(p.thrHelp, 4, 0); p.thrHelp:SetWidth(inner - 8)
        local y = (two and 34 or 62) * t
        for k, b in ipairs(p.presets) do at(b, 4 + (k - 1) * (84 * t + 4), -y); b:SetSize(84 * t, 22 * t) end
        y = y + 28 * t
        local boxW = 80 * t
        for _, r in ipairs(p.thr) do if r.t[8] == "money" then boxW = math.max(boxW, r.box:Needs(20 * t) + 10) end end
        local labelW = inner - 8 - boxW - 46 * t - 14
        local stacked = labelW < 110 * t                                     -- narrow: the label on its own line, the box under it
        if stacked then labelW = inner - 16 end
        for _, r in ipairs(p.thr) do
            if r.t[2] ~= last then last = r.t[2]; y = y + 6 * t; at(p.heads[last], 4, -y); y = y + 20 * t end
            local function high(f) return f.GetStringHeight and f:GetStringHeight() or f:GetHeight() end
            at(r.label, 8, -y - 4 * t); r.label:SetWidth(labelW - 4 - (r.tick and 22 * t or 0))
            if r.tick then r.tick:ClearAllPoints(); r.tick:SetPoint("TOPLEFT", 8 + labelW - 22 * t, -y); r.tick:SetSize(20 * t, 20 * t) end
            local bx = 8 + labelW
            if stacked then y = y + math.max(22 * t, high(r.label) + 6 * t); bx = 8 end
            r.box:ClearAllPoints(); r.box:SetPoint("TOPLEFT", bx, -y); r.box:SetSize(r.t[8] == "money" and r.box:Needs(20 * t) + 10 or 80 * t, 20 * t)
            r.reset:ClearAllPoints(); r.reset:SetPoint("TOPLEFT", bx + 6 + boxW, -y); r.reset:SetSize(46 * t, 20 * t)
            y = y + (stacked and 24 * t or math.max(22 * t, high(r.label) + 8 * t))
            local note = r.note:GetText()
            at(r.note, 12, -y); r.note:SetWidth(inner - 16)
            if note and note ~= "" then y = y + high(r.note) + 6 * t end
        end
        p.body:SetSize(inner, y + 12)
        return
    end
    local col = two and (inner - 24) / 2 or inner
    for i, s in ipairs(p.sliders) do
        local y = -(i - 1) * 42 * t
        at(s.label, 4, y - 2); s:ClearAllPoints(); s:SetPoint("TOPLEFT", 4, y - 17 * t); s:SetSize(math.min(col - 8, 320), 16)
    end
    local below = #p.sliders * 42 * t
    local x, y = two and col + 24 or 0, two and 0 or below + 4
    for i, b in ipairs(p.checks) do
        placeTick(b, x, -(y + (i - 1) * 27 * t), col, t)
    end
    y = math.max(below, y + #p.checks * 27 * t) + 8
    at(p.playTitle, 4, -y); at(p.playHelp, 4, -y - 18 * t); p.playHelp:SetWidth(inner - 8)
    y = y + 18 * t + (two and 18 or 32) * t
    local per = math.max(1, math.min(7, math.floor((inner + 6) / (100 * t))))
    for k, b in ipairs(p.play) do
        local cx, cy = ((k - 1) % per) * 100 * t, y + math.floor((k - 1) / per) * 24 * t
        at(b.label, 4 + cx, -cy - 5 * t); b:ClearAllPoints(); b:SetPoint("TOPLEFT", 4 + cx + 32 * t, -cy); b:SetSize(60 * t, 20 * t)
    end
    y = y + math.ceil(7 / per) * 24 * t + 8
    at(p.reset, 4, -y); p.reset:SetSize(130 * t, 22 * t)
    y = y + 28 * t
    at(p.clearInv, 4, -y); p.clearInv:SetSize(math.min(inner - 8, 170 * t), 22 * t)
    local keepAt = 10 + math.min(inner - 8, 170 * t)
    if keepAt + 80 * t > inner then y = y + 26 * t; at(p.keepInv, 4, -y) else at(p.keepInv, keepAt, -y) end
    p.keepInv:SetSize(80 * t, 22 * t)
    y = y + 26 * t
    at(p.invNote, 4, -y); p.invNote:SetWidth(inner - 8)
    y = y + (two and 32 or 46) * t
    at(p.help, 4, -y); p.help:SetWidth(inner - 8)
    at(p.version, 4, -y - (two and 46 or 86) * t)
    p.body:SetSize(inner, y + (two and 64 or 104) * t)
end

local function fillSettings(p)
    p.version:SetText("Market Trader version " .. ns.Version())
    p.general.face:SetColorTexture(.24, .25, .27, .95); p.thresholds.face:SetColorTexture(.24, .25, .27, .95)
    local lines = #ns.Investments().rows
    p.clearInv:SetText(p.askInv and ("Clear all %d lines?"):format(lines) or "Clear investment history")
    p.invNote:SetText(p.invSaid or p.askInv and "|cffffb060Click again to clear them, or Keep them.|r They leave the Investments page only: your gold records and weekly report keep them." or "Takes everything off the Investments page. Anything you buy afterwards shows up as usual.")
    if p.keepInv:IsShown() ~= (p.askInv and p.view ~= "thr" or false) and p.refit then p.refit() end
    if p.view == "thr" then p.thresholds.face:SetColorTexture(ns.Face()) else p.general.face:SetColorTexture(ns.Face()) end
    local preset = ns.PresetOf()
    for _, b in ipairs(p.presets) do if b.key == preset then b.face:SetColorTexture(ns.Face()) else b.face:SetColorTexture(.24, .25, .27, .95) end end
    p.thrHelp:SetText(p.thrSaid and "|cffffb060" .. p.thrSaid .. "|r" or "These decide what the Trades, Crafting and Sell pages show. The tracker sends looser suggestions too, so lowering a chance or profit shows more straight away.")
    for _, r in ipairs(p.thr) do
        local t = r.t
        local v = t[1] == "sure" and (ns.DB.ui.sure or 90) or ns.T(t[1])
        if not r.box:HasFocus() then r.box:SetText(threshText(t, v)) end
        if r.tick then r.tick:SetChecked(ns.DB.thr and ns.DB.thr[t.tick] and true or false) end
        local def = t[1] == "sure" and 90 or ns.ThreshDefault(t[1])
        local low = t[1] ~= "sure" and ns.ThreshMin(t[1])
        local note = ((v ~= def and ("Standard: %s. "):format(threshText(t, def)) or "") .. (low and low > t[5] and ("The tracker uses %s, so it can't go lower. "):format(threshText(t, low)) or "")
            .. (t[1] == "craftHour" and ("Cast times come from your profession windows; until one is opened, a craft counts as %d seconds."):format(ns.CAST_GUESS) or "")
            .. (t[1] == "timeValue" and (ns.DB.thr and ns.DB.thr.timeOn and "Ticked: crafting time counts at this rate when choosing between making and buying, and between crafting and selling." or "Tick to count crafting time at this rate. Unticked, time isn't counted.") or "")):gsub("%s+$", "")
        r.note:SetText(note)
    end
    for k, b in ipairs(p.play) do if not b:HasFocus() then b:SetText(ns.PlayDay(k) or "") end end
    p.filling = true
    for i, s in ipairs(p.sliders) do s:SetValue(SLIDERS[i][5](ns.DB.ui)) end
    p.filling = false
    for i, b in ipairs(p.checks) do
        local key = CHECKS[i][2]
        if type(key) == "function" then b:SetChecked(key()) else b:SetChecked(ns.DB.ui[key]) end
    end
end

---------------------------------------------------------------------------------------------------
-- The main window

local function fitKits(p, w, h, t)
    local x, y = 12, 0
    for _, o in ipairs({ { p.class, 80 }, { p.spec, 100 }, { p.tier, 148 }, { p.raid, 104 } }) do
        local bw = math.min(o[2] * t, w - 24)
        if x > 12 and x + bw > w - 12 then x, y = 12, y - 24 * t end
        at(o[1], x, y); o[1]:SetSize(bw, 20 * t); x = x + bw + 4
    end
    y = y - 24 * t
    p.plan:ClearAllPoints(); p.plan:SetPoint("TOPLEFT", 12, y); y = y - 24 * t             -- 103: no raid nights or hours
    p.plan:SetSize(70 * t, 20 * t)
    at(p.note, 14, y - 1, -12)
    local top, foot = -y + 58 * t, 30 * t
    local room = h - top - foot
    if w >= 620 * t then                                                   -- side by side
        local half = (w - 26 - 12) / 2
        at(p.pveTitle, 14, -top); at(p.pvpTitle, 14 + half + 12, -top)
        local a = p.pve.layout(14, -top - 18 * t, half, room - 18 * t, t)
        local b = p.pvp.layout(14 + half + 12, -top - 18 * t, half - 8, room - 18 * t, t)
        KIT_ROWS = math.min(a, b)
    else                                                                    -- one at a time, with a button for each
        at(p.pveTab, 12, -top); p.pveTab:SetSize(80 * t, 20 * t); at(p.pvpTab, 16 + 80 * t, -top); p.pvpTab:SetSize(104 * t, 20 * t)
        local show, other = p.pvpShown and p.pvp or p.pve, p.pvpShown and p.pve or p.pvp
        at(p.pveTitle, 14, -top - 24 * t)
        KIT_ROWS = show.layout(14, -top - 42 * t, w - 34, room - 42 * t, t)
        other.hide(); show.show(); p.pvpTitle:Hide(); p.pveTitle:Show()
        p.narrow = true
        p.scroll:ClearAllPoints(); p.scroll:SetPoint("TOPRIGHT", -2, -top - 72 * t); p.scroll:SetPoint("BOTTOMRIGHT", -2, foot)
        p.pages:ClearAllPoints(); p.pages:SetPoint("BOTTOMLEFT", 22, 12)
        return
    end
    p.narrow = false; p.pveTab:Hide(); p.pvpTab:Hide(); p.pvpTitle:Show(); p.pveTitle:Show()
    p.pve.show(); p.pvp.show()
    p.scroll:ClearAllPoints(); p.scroll:SetPoint("TOPRIGHT", -2, -top - 48 * t); p.scroll:SetPoint("BOTTOMRIGHT", -2, foot)
    p.pages:ClearAllPoints(); p.pages:SetPoint("BOTTOMLEFT", 22, 12)
end

-- 97/98: a page with a price check beside it (or under it, when the window is narrow). Returns the room left for the list.
local function splitPane(p, w, h, t)
    local q = p and p.pane
    if not q then return w, h end
    p.paneBtn:ClearAllPoints(); p.paneBtn:SetPoint("BOTTOMRIGHT", -16, 6); p.paneBtn:SetSize(100 * t, 20 * t)
    local ph = math.floor(math.max(260 * t, math.min(h * .5, (q.invest and 380 or 356) * t)))
    q.mode = w >= 640 * t and "side" or h - ph >= 200 * t and "under" or "alone"
    p.paneBtn:SetShown(q.mode == "alone"); q.back:SetShown(q.mode == "alone")
    if q.mode == "alone" then                                          -- too small for both: one at a time
        q:ClearAllPoints(); q:SetPoint("TOPLEFT", p, "TOPLEFT", 14, -4); q:SetSize(w - 28, h - 26)
        q.layout(w - 28, h - 26, t)
        return w, h
    end
    if q.mode == "side" then
        local pw = math.floor(math.min(400 * t, math.max(300 * t, w * .42)))
        p:SetPoint("BOTTOMRIGHT", -pw, 0)
        q:ClearAllPoints(); q:SetPoint("TOPLEFT", p, "TOPRIGHT", 4, 0); q:SetSize(pw - 16, h - 26)
        q.layout(pw - 16, h - 26, t)
        return w - pw, h
    end
    p:SetPoint("BOTTOMRIGHT", 0, ph)
    q:ClearAllPoints(); q:SetPoint("TOPLEFT", p, "BOTTOMLEFT", 14, -2); q:SetSize(w - 28, ph - 26)
    q.layout(w - 28, ph - 26, t)
    return w, h - ph
end

local function layoutMain(f)
    local t, w, h = ns.TextScale(), f:GetWidth(), f:GetHeight()
    local per = math.max(2, math.min(#GROUPS, math.floor((w - 20) / (74 * t))))
    for lines = 2, 6 do                                                                  -- even rows when they don't fit on one
        if per == #GROUPS then break end
        per = math.ceil(#GROUPS / lines)
        if (w - 20 - (per - 1) * 4) / per >= 60 * t then break end
    end
    local bw, bh = math.min(104 * t, (w - 20 - (per - 1) * 4) / per), 22 * t
    for k, g in ipairs(GROUPS) do
        local b = f.groups[g[1]]
        at(b, 10 + (k - 1) % per * (bw + 4), -f.barHeight - 8 - math.floor((k - 1) / per) * (bh + 4)); b:SetSize(bw, bh)
    end
    local top = f.barHeight + 12 + math.ceil(#GROUPS / per) * (bh + 4) + 4
    local sh = 20 * t
    for _, g in ipairs(GROUPS) do                                                       -- the smaller buttons, for pages that share one
        for k, s in ipairs(g[2] or {}) do
            local b = f.subs[g[1] .. "/" .. s[1]]
            if b then at(b, 14 + (k - 1) * (96 * t + 4), -top + 2); b:SetSize(96 * t, sh) end
        end
    end
    local subTop = top + sh + 4
    local high = h - subTop
    for _, name in ipairs(PAGES) do
        local g = groupOf(name)
        if f[name] then at(f[name], 0, -((g and #g[2] > 1) and subTop or top)); f[name]:SetPoint("BOTTOMRIGHT") end
    end
    local low = h - top                                                               -- pages with a button of their own
    TRADE_ROWS, BANK_ROWS, CRAFT_ROWS = fitList(f.Trades, w, low, t), fitList(f.Bank, w, high, t), fitList(f.Crafting, w, low, t)
    AUCTION_ROWS = fitList(f.Auctions, w, high, t)
    local sw, sh2 = splitPane(f.Shopping, w, high, t)
    local iw, ih = splitPane(f.Investments, w, high, t)
    STOCK_ROWS, SHOP_ROWS, INVEST_ROWS = fitList(f.Stock, w, high, t), fitList(f.Shopping, sw, sh2, t), fitList(f.Investments, iw, ih, t)
    TODAY_ROWS, RECIPE_ROWS = fitList(f.Today, w, low, t), fitList(f.Recipes, w, low, t)
    fitKits(f.Kits, w, high, t)
    at(f.Results.body, 14, -4, -14)
    local e = f.Export
    at(e.help, 14, -2, -14); at(e.scroll, 14, -36 * t); e.scroll:SetPoint("BOTTOMRIGHT", -32, 14); e.box:SetWidth(w - 50)
    fitSettings(f.Settings, w, high, t)
end

local function build()
    win = ns.Window("main", "MarketTraderFrame", layoutMain)
    win.tabs, win.groups, win.subs = {}, {}, {}
    for _, name in ipairs(PAGES) do win.tabs[name] = true end
    local function go(name, view)
        tab, page, said, report = name, 1, nil, nil
        if name == "Shopping" and view and win.Shopping then
            if view == "list" then win.Shopping.watch, win.Shopping.aim = false, false
            elseif not (win.Shopping.watch or win.Shopping.aim) then win.Shopping.watch = true end
        end
        ns.DB.ui.lastSub = type(ns.DB.ui.lastSub) == "table" and ns.DB.ui.lastSub or {}
        local g = groupOf(name); if g then ns.DB.ui.lastSub[g[1]] = name end
        if name == "Stock" or name == "Shopping" or name == "Bank" or name == "Crafting" or name == "Kits" or name == "Trades" or name == "Today" then pcall(ns.Hold) end
        ns.Refresh()
    end
    ns.GoPage = go
    for _, g in ipairs(GROUPS) do
        win.groups[g[1]] = button(win, g[1], function()
            if g[1] == "Sell" then return ns.OpenSide() end
            local last = type(ns.DB.ui.lastSub) == "table" and ns.DB.ui.lastSub[g[1]]
            local to = g[2][1][2]
            for _, s in ipairs(g[2]) do if s[2] == last then to = last end end
            go(to)
        end)
        if g[2] and #g[2] > 1 then
            for _, s in ipairs(g[2]) do win.subs[g[1] .. "/" .. s[1]] = button(win, s[1], function() go(s[2], s[3]) end) end
        end
    end
    local a = listPage("Auctions", function(p, r)
        local x = r.row
        said = "Checking..."; p.note:SetText(said)
        ns.Levels(x.id, function(levels)
            if not levels then return say(p)("No answer. Search for it in the auction house window.") end
            local ahead = 0
            for _, l in ipairs(levels) do if l[1] < x.price then ahead = ahead + l[2] end end
            said = x.name .. ": " .. (ahead > 0 and ("%d cheaper than yours. The cheapest is %s."):format(ahead, ns.Money(levels[1][1])) or "yours is still the cheapest.")
            ns.Refresh()
        end)
        C_Timer.After(6, function() if said == "Checking..." then say(p)("No answer. Search for it in the auction house window.") end end)
    end)
    function a.second(r) ns.Cancel(r.row, say(a)) end                                -- straight from the click: the game insists on that
    function a.tip(x)
        if not x then return end
        local lines = { ns.AuctionAdvice(x) }
        if x.under then
            local a2 = ns.CancelAdvice(x)
            if a2 and a2.leave then
                local pct = function(v) return math.floor(v * 100 + .5) .. "%" end
                lines = { ("|cffffb060Undercut|r: %d listed cheaper than yours, the cheapest at %s."):format(a2.ahead, ns.Money(x.base)),
                    ("|cff8fd0aeLeave it|r: about %s chance it all sells %s. About %s back, counting the deposit on what sells."):format(pct(a2.leave.chance),
                        a2.left and ("in the %s left"):format(a2.left < 1 and "under an hour" or math.floor(a2.left + .5) .. " hours") or "in the time left (not known, 12 hours assumed)", ns.Money(math.floor(a2.leave.gold))),
                    ("|cff8fd0aeCancel and relist|r at %s for %d hours: about %s chance, about %s back after the new %s deposit."):format(ns.Money(x.relist), a2.relist.hours, pct(a2.relist.chance), ns.Money(math.floor(a2.relist.gold)), ns.Money(a2.relist.deposit)),
                    ("Cancelling loses the %s deposit you paid. An expired listing loses it too, so the real cost is the chance it would still have sold."):format(ns.Money(a2.lose)),
                    (a2.pick == "cancel" and "|cff8fd0aeAdvice: cancel and relist|r, " or "|cff8fd0aeAdvice: leave it|r, ") .. a2.why .. ".",
                    "Cancelled goods go straight to your mailbox." }
            elseif a2 then lines[#lines + 1] = a2.why end
        end
        return x.name .. " x" .. x.qty, lines
    end

    -- Trades: every kind in one list, with filters.
    local g = listPage("Trades", function(p, r) say(p)("Checking..."); ns.Check(r.row.id, r.row.limit, say(p)) end)
    g.tall, g.moreText, g.boxes = 88, "Take out", {}
    g.note:SetMaxLines(3)
    local F = ns.DB.trade
    -- The four money filters open from the Prices button, over the list, so the header stays short.
    g.pop = CreateFrame("Frame", nil, g); g.pop:SetFrameStrata("DIALOG"); g.pop:Hide()
    g.pop.bg = g.pop:CreateTexture(nil, "BACKGROUND"); g.pop.bg:SetAllPoints(); g.pop.bg:SetColorTexture(.08, .08, .09, .97)
    g.pop.edge = g.pop:CreateTexture(nil, "BORDER"); g.pop.edge:SetPoint("TOPLEFT", -1, 1); g.pop.edge:SetPoint("BOTTOMRIGHT", 1, -1); g.pop.edge:SetColorTexture(ns.Edge())
    g.pop:EnableMouse(true)
    local function price(key, label)
        local b = moneyBox(g.pop, function(words)
            F[key] = ns.ParseMoney(words); page = 1
            said = words:find("%S") and not F[key] and "Type prices like 50s, 2g or 1g 20s." or nil
            ns.Refresh()
        end)
        b.label = text(g.pop, "small"); b.label:SetText(label); g.boxes[key] = b
        return b
    end
    price("low", "Price, at least"); price("high", "Price, at most"); price("each", "Profit each, at least"); price("total", "Profit in all, at least")
    g.pop.done = button(g.pop, "Done", function() g.pop:Hide(); ns.Refresh() end)
    local HOLDS = { { "Any length" }, { "Within a day", 1 }, { "Within 3 days", 3 }, { "Within a week", 7 } }
    local CHANCES = { { "Any chance" }, { "60% or better", 60 }, { "70% or better", 70 }, { "80% or better", 80 } }
    g.kind = button(g, "", function()
        local profs, options = {}, {}
        local all, _, count = tradeRows({})
        for k in pairs(count) do if k:find("^prof:") then profs[#profs + 1] = k end end
        options[1] = { ("Every kind (%d)"):format(#all) }
        for _, k in ipairs(ORDER) do if count[k] or F.kind == k then options[#options + 1] = { ("%s (%d)"):format(LABEL[k], count[k] or 0), k } end end
        table.sort(profs)
        for _, p in ipairs(profs) do options[#options + 1] = { ("%s (%d)"):format(profession(p), count[p]), p } end
        ns.Menu(g.kind, options, F.kind, function(v) F.kind, page, said = v, 1, nil; ns.Refresh() end)
    end)
    g.hold = button(g, "", function() ns.Menu(g.hold, HOLDS, F.hold, function(v) F.hold, page, said = v, 1, nil; ns.Refresh() end) end)
    g.chance = button(g, "", function() ns.Menu(g.chance, CHANCES, F.chance, function(v) F.chance, page, said = v, 1, nil; ns.Refresh() end) end)
    g.play = button(g, "", function()
        ns.Menu(g.play, { { "On until 23:00 tonight", 23 }, { "On until 01:00 tonight", 1 }, { "On until 03:00 tonight", 3 }, { "Off tomorrow", "off" }, { "Back to my usual week", "usual" }, { "Set my week in Settings", "set" } }, nil, function(v)
            if v == "off" then said = ns.PlayOffTomorrow() elseif v == "usual" then said = ns.PlayUsual() elseif v == "set" then tab, page, said = "Settings", 1, nil
            elseif v then said = ns.PlayUntil(v) end
            ns.Refresh()
        end)
    end)
    g.recipes = button(g, "", function()
        ns.Menu(g.recipes, RECIPES, ns.DB.ui.recipes, function(v) ns.DB.ui.recipes = v; page = 1; ns.Refresh() end)
    end)
    g.fits = tickBox(g, "Fits my playtimes", function(v) F.fits, page, said = v or nil, 1, nil; ns.Refresh() end)
    g.prices = button(g, "", function() g.pop:SetShown(not g.pop:IsShown()); ns.Refresh() end)
    g.sort = button(g, "", function() ns.Menu(g.sort, ns.SORTS, F.sort or "perDay", function(v) F.sort = v; page = 1; ns.Refresh() end) end)
    g.clear = button(g, "Reset filters", function()
        for key, b in pairs(g.boxes) do F[key] = nil; b:SetText(""); b:ClearFocus() end
        F.kind, F.hold, F.chance, F.fits = nil, nil, nil, nil
        page, said = 1, nil; ns.Refresh()
    end)
    local function explain(b, title, lines) b:SetScript("OnEnter", function() ns.ShowTip(b, "ANCHOR_TOP", title, type(lines) == "function" and lines() or lines) end); b:SetScript("OnLeave", function() GameTooltip:Hide() end) end
    explain(g.kind, "Kind of trade", function()
        local t = { "Show one kind only, or one profession's crafts. Each kind:" }
        for _, k in ipairs(ORDER) do if KINDTEXT[k] then t[#t + 1] = { ("%s: %s"):format(LABEL[k], KINDTEXT[k]), .85, .85, .85 } end end
        return t
    end)
    explain(g.hold, "How long you'll hold", { "Only trades you'd sell within this time: a day, 3 days or a week." })
    explain(g.chance, "Chance it sells in time", { "Only trades at least this likely to sell before the time is up. Chances are checked against what really sold, so 80% means about 8 times in 10." })
    explain(g.recipes, "Which crafts", { "Crafts from recipes your characters know, ones they could learn, or any recipe." })
    explain(g.sort, "Order", { "Best expected profit a day allows for the chance it doesn't sell. Best return on gold puts small trades that pay well first." })
    explain(g.prices, "Price filters", { "The least and most to pay, and the least profit each and in all." })
    explain(g.clear, "Reset filters", { "Shows everything again: every kind, any length, any chance, no price limits." })
    explain(g.play, "My playtimes", { "When you usually play, so trades fit around it. Pick tonight's finish, a day off, or set your week in Settings." })
    g.pausedHover = CreateFrame("Frame", nil, g); g.pausedHover:EnableMouse(true); g.pausedHover:Hide()
    g.pausedHover:SetAllPoints(g.note)
    g.pausedHover:SetScript("OnEnter", function()
        local t, list = {}, {}
        for id, till in pairs(MarketTrader_Data.paused or {}) do if num(till) > ns.now() then list[#list + 1] = { ns.GoodName(id), till } end end
        table.sort(list, function(a, b) return a[1] < b[1] end)
        for k, x in ipairs(list) do
            if k > 20 then t[#t + 1] = ("and %d more"):format(#list - 20); break end
            t[#t + 1] = { ("%s, until %s"):format(x[1], date("%a %d %H:00", x[2])), .85, .85, .85 }
        end
        table.insert(t, 1, "Blizzard news said these may change, so they're left out of trades until the price settles.")
        ns.ShowTip(g.pausedHover, "ANCHOR_BOTTOM", ("%d goods paused"):format(#list), t)
    end)
    g.pausedHover:SetScript("OnLeave", function() GameTooltip:Hide() end)
    function g.head(w, t)
        local x, y = 12, 0
        local crafts = not F.kind or F.kind == "craft" or F.kind == "disenchant" or tostring(F.kind):find("^prof:")
        g.recipes:SetShown(crafts and true or false)
        local function flow(list)
            for _, o in ipairs(list) do
                local bw = math.min(o[2] * t, w - 24)
                if x > 12 and x + bw > w - 12 then x, y = 12, y - 24 * t end
                at(o[1], x, y); o[1]:SetSize(bw, 20 * t); x = x + bw + 4
            end
        end
        local set = 0
        for _, k in ipairs({ "low", "high", "each", "total" }) do if F[k] then set = set + 1 end end
        g.prices:SetText(set > 0 and ("Prices (%d set)"):format(set) or "Prices...")
        local list = { { g.kind, 140 }, { g.hold, 124 }, { g.chance, 112 } }
        if crafts then list[#list + 1] = { g.recipes, 150 } end
        for _, o in ipairs({ { g.sort, 206 }, { g.prices, 84 }, { g.clear, 88 }, { g.play, 186 } }) do list[#list + 1] = o end
        flow(list)
        if w - 12 - x >= 130 * t then placeTick(g.fits, x, y + 1, w - 12 - x, t)
        else y = y - 24 * t; placeTick(g.fits, 12, y + 1, w - 26, t) end
        y = y - 24 * t
        local p, lw = g.pop, 140 * t
        local bw = g.boxes.low:Needs(20 * t) + 10
        p:ClearAllPoints(); p:SetPoint("TOPLEFT", g.prices, "BOTTOMLEFT", 0, -2); p:SetSize(math.min(w - 24, lw + bw + 20), 4 * 24 * t + 34 * t)
        for i, k in ipairs({ "low", "high", "each", "total" }) do
            local b = g.boxes[k]
            at(b.label, 8, -8 - (i - 1) * 24 * t - 3 * t); b.label:SetWidth(lw)
            b:ClearAllPoints(); b:SetPoint("TOPLEFT", p, "TOPLEFT", 12 + lw, -8 - (i - 1) * 24 * t); b:SetSize(bw, 20 * t)
        end
        p.done:ClearAllPoints(); p.done:SetPoint("BOTTOMRIGHT", -8, 6); p.done:SetSize(56 * t, 20 * t)
        at(g.note, 14, y - 1, -12)
        return -y + 42 * t
    end
    function g.second(r)                                                             -- pick it for the bank, or change your mind
        local x = r.row
        if ns.Pulling(x.id) > 0 then ns.Pull(x.id, 0) else ns.Pull(x.id, math.min(x.units, ns.InBank(x.id))) end
        local _, need, free = ns.PullNeeds()
        said = ns.Pulling(x.id) > 0 and ("%d %s will come out of your bank when you open it.%s"):format(ns.Pulling(x.id), x.name, need > free and (" |cffffb060You need %d more free bag slots.|r"):format(need - free) or "") or x.name .. " stays in the bank."
        ns.Refresh()
    end

    local sorted = function() return F.sort or "perDay" end
    local function sorter(k) F.sort = k; page = 1; ns.Refresh() end
    g.table = ns.Table(g, {
        { "item", "Item", wide = 110, keep = 99, get = function(x) return (x.best and ns.STAR .. " " or "") .. "|cffffd100" .. x.name .. "|r" .. (x.tonight and " |cff8fd0aeovernight|r" or "") .. (x.falling and " |cffffb060falling|r" or "") end },
        { "kind", "Kind", wide = 46, keep = 6, get = function(x) return "|cff" .. (KINDCOLOUR[x.strat] or "8fd0ae") .. (SHORTKIND[x.kind] or x.kind) .. "|r" end },
        { "buyWhen", "Buy", wide = 60, keep = 7, get = function(x) return timingText(x, "buy") end },
        { "sellWhen", "Sell", wide = 72, keep = 6, get = function(x) return timingText(x, "sell") end },
        { "price", "Buy", wide = 56, keep = 8, right = true, sort = "price", get = function(x) return x.strat == "craft" and "–" or (ns.Rough(x.id) and "|cffffb060~|r" or "") .. ns.Money(x.price) end },
        { "sell", "Sell", wide = 56, keep = 7, right = true, get = function(x) return ns.Money(x.sell) end },
        { "each", "Each", wide = 54, keep = 3, right = true, sort = "each", get = function(x) return ns.Signed(x.each) end },
        { "n", "Qty", wide = 50, keep = 10, box = true },
        { "profit", "Profit", wide = 58, keep = 9, right = true, sort = "profit", get = function(x) return ns.Signed(x.profit) end },
        { "exp", "Exp/day", wide = 58, keep = 8, right = true, sort = "expDay", get = function(x) return x.expDay > 0 and "|cff8fd0ae+" .. ns.Money(math.floor(x.expDay)) .. "|r" or "|cffaaaaaa–|r" end },
        { "ret", "Ret", wide = 40, keep = 4, right = true, sort = "ret", get = function(x) return x.spend > 0 and ((x.ret >= 0 and "|cff8fd0ae" or "|cffff7060") .. "%d%%|r"):format(math.floor(x.ret + .5)) or "|cffaaaaaa–|r" end },
        { "hit", "Odds", wide = 42, keep = 5, right = true, sort = "hit", get = function(x) return x.hit and ns.ChanceText(x.hit / 100) or "|cffffb060" .. (x.risk or "") .. " risk|r" end },
    }, { name = "trades", button = 48,
        state = function(x)
            if x.profit < 0 or x.expDay <= 0 then return "bad" end
            local tm = timingOf(x)
            if not x.fits or (tm.buy and tm.buy.tone == "warn") then return "warn" end
            if tm.buy and tm.buy.text == "Now" or not tm.buy or tm.buy.text == "Any time" then return "good" end
            return "warn"
        end,
        sorted = sorted, sort = sorter,
        box = function(x) return (x.strat == "timed" or x.can) and x.units or nil end,
        typed = function(x, n) ns.SetAmount(x.key, n); ns.Intend(x.id, x.strat == "timed" and "timed" .. x.days or x.strat, x.sell, x.days); said = nil; ns.Refresh() end,
        tip = function(x)
            local lines = { ns.TradePlan(x) }
            if x.best then lines[#lines + 1] = "|cffffd100One of the three best right now|r, by expected profit a day." end
            for _, l in ipairs(x.steps or {}) do lines[#lines + 1] = l end
            local tm = timingOf(x)
            if tm.buy then lines[#lines + 1] = "|cff8fd0aeWhen to buy:|r " .. table.concat(tm.buy.lines, " ") end
            if tm.sell then lines[#lines + 1] = "|cff8fd0aeWhen to sell:|r " .. table.concat(tm.sell.lines, " ") end
            for _, a in ipairs(x.alts or {}) do lines[#lines + 1] = ("|cffaaaaaaAlso: %s, %s expected a day, %d%% chance.|r"):format(a.kind, ns.Money(math.floor(math.max(0, a.expDay))), a.chance) end
            if x.strat ~= "timed" then lines[#lines + 1] = x.deal; lines[#lines + 1] = x.why end
            if x.cap and x.units > x.cap then lines[#lines + 1] = ("|cffffb060About %d should sell in time. The other %d are counted at today's price, in case they don't.|r"):format(x.cap, x.units - x.cap) end
            if x.over then lines[#lines + 1] = ("|cffffb060Limited to what your gold buys, keeping 2g back: %d.|r"):format(x.units) end
            if x.strat == "timed" and ns.Rough(x.id) then lines[#lines + 1] = ns.Rough(x.id) end
            if x.strat == "timed" then
                local seen = MarketTrader_Data.practice and MarketTrader_Data.practice[x.days]
                local real = seen and seen[1] >= 20
                local s = real and seen or TESTED[x.days]
                if s then lines[#lines + 1] = ("|cffa0a0a0%s, %d of %d trades like this sold in time and %d made a profit.|r"):format(real and "In practice so far" or "Tested on past prices", s[2], s[1], s[3]) end
            end
            if num(x.allow) > 0 then lines[#lines + 1] = ("Profit allows %s each for deposits on listings that expire before it sells."):format(ns.Money(x.allow)) end
            if x.hour then local secs, real = ns.CastTime(x.id); lines[#lines + 1] = ("About %s an hour of crafting (%g s a craft%s)."):format(ns.Money(math.floor(x.hour)), secs, real and "" or ", estimated") end
            if not x.fits then lines[#lines + 1] = "|cffffb060Doesn't fit your playtimes.|r" end
            lines[#lines + 1] = ns.BandText(x.id) or ""
            local bank, held = ns.InBank(x.id), 0
            for _, h in ipairs(ns.Holders(x.id, true)) do held = held + h[2] end
            if held > 0 then lines[#lines + 1] = ("You hold %d%s."):format(held, bank > 0 and ", " .. bank .. " in this bank" or "") end
            return x.name .. ": " .. x.kind, lines
        end,
        buttons = {
            { "Check", function(x) return x.strat == "timed" or x.can end, function(x) ns.Intend(x.id, x.strat == "timed" and "timed" .. x.days or x.strat, x.sell, x.days); say(g)("Checking..."); ns.Check(x.id, x.limit, say(g)) end },
            { function(x) local o = ns.Offer(); return o and o.id == x.id and o.stage == "offer" and "Confirm" or "Buy" end, function(x) return (x.strat == "timed" or x.can) and not x.vendorOnly end, function(x) ns.TradeBuy(x, say(g)) end },
            { function(x) return num(C_Item.GetItemCount(x.id)) > 0 and "List" or ns.Pulling(x.id) > 0 and "Leave" or "Take out" end,
              function(x) return num(C_Item.GetItemCount(x.id)) > 0 or ns.InBank(x.id) > 0 end,
              function(x) if num(C_Item.GetItemCount(x.id)) > 0 then ns.TradeList(x, say(g)) else g.second({ row = x }) end end },
        },
    })
    function ns.ChanceSort() return F.sort end
    -- Buy: the same two clicks as on My list, never over the trade's limit. Noted as an investment with the trade's target and deadline.
    function ns.TradeBuy(x, sayIt)
        local kind = x.strat == "timed" and "timed" .. x.days or x.strat
        ns.Intend(x.id, kind, x.sell, x.days)
        local note
        if x.buyAt and x.buyAt > ns.now() + 1800 then note = ("Usually cheaper %s."):format(date("at %H:00", x.buyAt)) end
        ns.BuyGoods({ id = x.id, n = math.max(1, math.floor(num(x.units))), cost = num(x.price) * num(x.units), limit = x.limit, note = note }, sayIt)
    end
    -- List: the Sell panel, at the trade's price and its listing length.
    function ns.TradeList(x, sayIt)
        for _, r in ipairs(ns.SellList()) do
            if r.id == x.id and not r.bank and not r.who then
                local row = {}
                for k, v in pairs(r) do row[k] = v end
                row.target, row.hours = x.sell, x.listHours
                ns.OpenSide(); ns.Prepare(row)
                return sayIt(("%s is ready in the Sell panel at %s. Check it, then click Post."):format(x.name, ns.Money(x.sell)))
            end
        end
        sayIt(x.name .. " isn't in your bags.")
    end

    local n = listPage("Bank", function(p, r)
        ns.Pull(r.row.id, ns.Pulling(r.row.id) > 0 and 0 or r.row.suggest > 0 and r.row.suggest or r.row.bank)
        said = nil; r.box:ClearFocus(); ns.Refresh()
    end)
    function n.typed(r, words)
        local v = tonumber(words)
        if v or not words:find("%S") then ns.Pull(r.row.id, v or 0); said = nil; ns.Refresh() end
    end
    n.tall = 76
    n.note:SetMaxLines(3)
    n.all = button(n, "Use suggestions", function()
        for _, x in ipairs(ns.BankList()) do if x.state == 1 and x.suggest > 0 then ns.Pull(x.id, x.suggest) end end
        said = nil; ns.Refresh()
    end)
    n.none = button(n, "Clear", function() ns.ClearPulls(); said = nil; ns.Refresh() end)
    n.go = button(n, "Take out now", function() ns.TakeOut(say(n)) end)
    n.auto = tickBox(n, "Take them out as soon as I open the bank", function(v) ns.DB.autopull = v; ns.Refresh() end)
    function n.head(w, t)
        at(n.all, 12, 0); n.all:SetSize(112 * t, 20 * t); at(n.none, 16 + 112 * t, 0); n.none:SetSize(50 * t, 20 * t); at(n.go, 20 + 162 * t, 0); n.go:SetSize(96 * t, 20 * t)
        placeTick(n.auto, 12, -23 * t, w - 26, t)
        at(n.note, 14, -48 * t, -12)
        return 90 * t
    end

    -- Crafting: what is worth making, the list of jobs on the go, cooldowns, a search of every recipe, and camp workstations and seeds.
    local m = listPage("Crafting", function(p, r)
        if r.head then ns.ToggleFold(r.head); ns.Refresh()
        elseif r.step then ns.DoStep(r.step, say(p))                                       -- straight from the click: buying insists on that
        elseif r.cool then said = ns.AddJob(r.cool.product, r.cool.per, "Cooldowns"); ns.Refresh() end
    end)
    m.tall, m.moreText, m.amounts, m.tables = 88, "Remove", {}, {}
    function m.second(r)
        local what = r.job or (r.group and r.groupKey)
        if (r.job or r.group) and m.sure ~= what then                      -- 110: asks first
            m.sure = what
            said = r.group and ("Click Sure? to remove the %d %s from %s, with the ingredient crafts made for them."):format(#r.group, #r.group == 1 and "craft" or "crafts", r.from)
                or ("Click Sure? to remove %s and the ingredient crafts made only for it."):format(r.job.name)
            return ns.Refresh()
        end
        m.sure = nil
        if r.group then for _, j in ipairs(r.group) do ns.RemoveJob(j) end; said = ("Removed %d from %s."):format(#r.group, r.from)
        elseif r.job then ns.RemoveJob(r.job); said = nil
        elseif r.kit then ns.DB.kitBuy[r.kit] = nil; if type(ns.DB.kitHandin) == "table" then ns.DB.kitHandin[r.kit] = nil end; said = nil end
        ns.Refresh()
    end
    function m.typed() end
    m.note:SetMaxLines(3)
    local function show(view) return function() CRAFT_VIEW, m.list, m.cool, page, said, m.asking = view, view == "mine", view == "cools", 1, nil, nil; ns.Refresh() end end
    m.worth, m.mine, m.cools, m.search, m.camp = button(m, "Worth making", show("worth")), button(m, "My list", show("mine")), button(m, "Cooldowns", show("cools")), button(m, "Search", show("search")), button(m, "Camp", show("camp"))
    m.known = button(m, "All known", show("known"))
    m.views = { { m.worth, 92 }, { m.known, 70 }, { m.mine, 64 }, { m.cools, 72 }, { m.search, 54 }, { m.camp, 48 } }
    m.useTable = function() return CRAFT_VIEW == "worth" or CRAFT_VIEW == "search" or CRAFT_VIEW == "camp" or CRAFT_VIEW == "known" end
    m.find = editBox(m, function() page, said = 1, nil; ns.Refresh() end)
    m.findLabel = text(m, "small"); m.findLabel:SetText("Recipe")
    m.favOnly = tickBox(m, "Favourites only", function(v) ns.DB.ui.favOnly = v; page = 1; ns.Refresh() end)
    -- Asked when buying it ready-made costs less than making it.
    m.ask = CreateFrame("Frame", nil, m); m.ask.text = text(m.ask, "small"); m.ask.text:SetMaxLines(4)
    local function answer(kind) return function()
        local x = m.asking; m.asking = nil
        if x and x.clear then if kind == "buy" then said = ("Cleared %d jobs and the kits' shopping. Anything you already bought stays yours."):format(ns.ClearJobs()) else said = "Nothing was cleared." end
        elseif x then said = ns.CraftAnswer(x, kind) end
        ns.Refresh()
    end end
    m.clear = button(m, "Clear list", function() m.asking = { clear = true }; said = nil; ns.Refresh() end)
    m.ask.buy, m.ask.craft, m.ask.wait = button(m.ask, "Buy instead", answer("buy")), button(m.ask, "Craft anyway", answer("craft")), button(m.ask, "Wait", answer("wait"))
    m.ask:Hide()
    -- Adding a craft: if buying it costs less, ask first.
    local function add(id, n)
        local x = ns.CraftCheck(id, n)
        local from = CRAFT_VIEW == "search" and "Search" or CRAFT_VIEW == "known" and "All known" or "Worth making"
        if x then x.from = from; m.asking = x; said = nil else said = ns.AddJob(id, n, from) end
        m.amounts[id] = nil; ns.Refresh()
    end
    m.add = add
    local function each(x) return x.units > 0 and x.profit / x.units or 0 end
    local function amount(x) return m.amounts[x.id] or x.units or 1 end
    local function can(x) return x.state == "known" or x.state == "unread" end
    local function named(x) return (x.fav and STAR or "") .. "|cffffd100" .. x.name .. "|r" end
    local starButton = { function(x) return x.fav and "Unstar" or "Star" end, function(x) return x.id ~= nil end, function(x) said = ns.ToggleFavourite(x.id); ns.Refresh() end }
    local watchButton = { function(x) return ns.Watched(x.id) and "Unwatch" or "Watch" end, function(x) return x.id ~= nil end, function(x) said = ns.Watch(x.id, not ns.Watched(x.id)); ns.Refresh() end }
    local function mats(x) if x.mats == nil then x.mats = ns.MatsCost(x.id) or false end return x.mats end
    -- Opens the shopping list for it: the ingredients to buy, to make it or to hand to somebody who can.
    local function shopFor(x) ns.DB.shop.id, ns.DB.shop.n, ns.DB.shop.full = x.id, 1, true; tab, page, said = "Shopping", 1, nil; win.Shopping.watch, win.Shopping.aim, win.Shopping.typed = false, false, nil; ns.Refresh() end
    m.tables.worth = ns.Table(m, {
        { "item", "Item", wide = 110, keep = 99, get = function(x) return (x.best and ns.STAR .. " " or "") .. named(x) .. (x.slow and " |cffaaaaaa(cooldown)|r" or "") .. (x.needs and " |cffffb060!|r" or "") end },
        { "effect", "Effect", wide = 96, keep = 2, get = function(x) return x.effect and "|cffaaaaaa" .. x.effect .. "|r" or "" end },
        { "when", "Sell", wide = 64, keep = 9, get = function(x) return x.days == 1 and (x.timing and x.timing.later and "|cffffd100Hold 1d|r" or x.timing and not x.timing.now and "|cffffb060Now, low|r" or "|cff8fd0aeNow|r") or ("|cffffd100Hold %dd|r"):format(x.days) end },
        { "cost", "Cost", wide = 52, keep = 6, right = true, get = function(x) return ns.Money(x.cost) end },
        { "sell", "Sell", wide = 56, keep = 7, right = true, get = function(x) return ns.Money(x.sell) end },
        { "each", "Each", wide = 54, keep = 3, right = true, get = function(x) return ns.Signed(each(x)) end },
        { "n", "Qty", wide = 50, keep = 10, box = true, plain = function(x) return "|cffaaaaaa" .. amount(x) .. "|r" end },
        { "total", "Profit", wide = 58, keep = 8, right = true, get = function(x) return ns.Signed(each(x) * amount(x)) end },
        { "hit", "Odds", wide = 42, keep = 4, right = true, get = function(x) return ns.ChanceText(num(x.odds) / 100) end },
        { "exp", "Exp/day", wide = 58, keep = 4.5, right = true, sort = "exp", get = function(x) return x.expDay > 0 and "|cff8fd0ae+" .. ns.Money(math.floor(x.expDay)) .. "|r" or "|cffaaaaaa–|r" end },
        { "hour", "Gold/h", wide = 56, keep = 5, right = true, sort = "hour", get = function(x) local _, real = ns.CastTime(x.id); return x.slow and "|cffaaaaaacooldown|r" or (real and "" or "|cffaaaaaa~|r") .. ns.Money(math.floor(x.hour or 0)) end },
    }, { name = "crafting", button = 48,
        state = function(x) if each(x) <= 0 then return "bad" end; if x.needs or x.state == "unread" or x.timing and not x.timing.now then return "warn" end; return "good" end,
        sorted = function() return ns.DB.ui.craftSort or "" end,
        sort = function(k) ns.DB.ui.craftSort = ns.DB.ui.craftSort ~= k and k or nil; page = 1; ns.Refresh() end,
        box = function(x) return can(x) and amount(x) or nil end,
        typed = function(x, n) m.amounts[x.id] = n; ns.Refresh() end,
        tip = function(x)
            local days = x.days == 1 and "a day" or x.days == 3 and "3 days" or "a week"
            return x.name, { ("Costs %s each to make, sells at %s, so %s each after the cut."):format(ns.Money(x.cost), ns.Money(x.sell), ns.Money(each(x))),
                ("|cffffd100Done within %s.|r "):format(days) .. x.why,
                ("Suggests %d: what should sell within %s%s."):format(x.units, days, can(x) and "" or ", once somebody learns the recipe"),
                "|cff8fd0aeSells|r " .. ns.SellsWhen(x.id),
                x.state == "known" and x.who .. " knows it." or x.state == "learn" and x.who .. " can learn it." or x.state == "unread" and ("Open %s's window so the addon can check the recipe."):format(x.who) or "",
                x.chef and ("Master Chef is planned at +%d%%, so the cost each is a little lower."):format(math.floor(x.chef * 100 + .5)) or "",
                x.effect and "Effect: " .. x.effect or "", x.needs and "|cffffb060" .. x.needs .. "|r" or "",
                x.slow and "It has a cooldown." or (function() local secs, real = ns.CastTime(x.id); return ("About %s an hour of crafting: %g s a craft%s."):format(ns.Money(math.floor(x.hour or 0)), secs, real and "" or ", an estimate until you open the profession window") end)(),
                x.timing and x.timing.text or "",
                ns.RouteText(x.id, amount(x)) or "",
                ns.TimeValue() > 0 and ("Your time is valued at %s an hour."):format(ns.Money(ns.T("timeValue"))) or "Time not counted.", num(x.allow) > 0 and ("Profit allows %s each for deposits on listings that expire before it sells."):format(ns.Money(x.allow)) or "" }
        end,
        buttons = { starButton, watchButton, { "Add", can, function(x) add(x.id, amount(x)) end } },
    })
    -- Every recipe your characters know or could learn, with the ones you know first.
    m.tables.search = ns.Table(m, {
        { "item", "Recipe", wide = 120, keep = 99, get = function(x) return named(x) .. (x.pays and " |cff8fd0aepays now|r" or "") end },
        { "who", "Who", wide = 80, keep = 8, get = function(x) return x.state == "known" and "|cff8fd0ae" .. x.who .. "|r" or x.state == "unread" and x.who .. "?" or x.state == "learn" and "|cffffd100" .. x.who .. " can learn|r" or x.state == "skill" and ("|cffaaaaaa%s needs %d|r"):format(x.who, x.skill) or "|cffaaaaaaNobody: " .. profession(x.prof) .. "|r" end },
        { "mats", "Ingredients", wide = 70, keep = 7, right = true, get = function(x) local m2 = mats(x); return m2 and (m2.cost > 0 and ns.Money(m2.each) or "–") .. (m2 and #m2.missing > 0 and " |cffffb060+?|r" or "") or "–" end },
        { "ah", "On the AH", wide = 64, keep = 6, right = true, get = function(x) local m2 = mats(x); return m2 and m2.listed and ns.Money(m2.sell) or "|cffaaaaaanot sold|r" end },
        { "effect", "Effect", wide = 96, keep = 2, get = function(x) return ns.Effect(x.id) and "|cffaaaaaa" .. ns.Effect(x.id) .. "|r" or "" end },
        { "n", "Qty", wide = 50, keep = 10, box = true },
    }, { name = "recipes", button = 48,
        box = function(x) return can(x) and (m.amounts[x.id] or 1) or nil end,
        typed = function(x, n) m.amounts[x.id] = n end,
        tip = function(x)
            local m2 = mats(x)
            local t = { x.state == "known" and x.who .. " knows this." or x.state == "unread" and ("Open %s's %s window to check the recipe."):format(x.who, profession(x.prof)) or x.state == "learn" and x.who .. " can learn this: " .. (ns.SourceOf(x.id) or "see the trainer") or
                x.state == "skill" and ("Needs skill %d, %s has %d."):format(x.skill, x.who, x.has) or ("None of your characters can make this. Somebody with %s can: Shop gives the ingredients to hand them."):format(profession(x.prof)) }
            if m2 then
                t[#t + 1] = m2.cost > 0 and ("Ingredients for %d: about %s, bought on the auction house or from vendors."):format(m2.makes, ns.Money(m2.cost)) or "No price for its ingredients yet."
                if #m2.missing > 0 then t[#t + 1] = "|cffffb060No price for: " .. table.concat(m2.missing, ", ") .. ". Nobody is selling them, so they aren't counted.|r" end
                t[#t + 1] = m2.listed and ("On the auction house: %s each.%s"):format(ns.Money(m2.sell), m2.cost > 0 and #m2.missing == 0 and (m2.sell < m2.each and " Cheaper to buy than to make." or " Cheaper to make than to buy.") or "") or "Not sold on the auction house: it may be bound when made, so it has to be made for you."
            end
            t[#t + 1] = ns.Effect(x.id) and "Effect: " .. ns.Effect(x.id) or ""
            t[#t + 1] = ns.NeedsText(x.id) or ""
            return x.name, t
        end,
        buttons = { starButton, watchButton, { function(x) return can(x) and "Add" or "Shop" end, function(x) return x.id ~= nil end, function(x) if can(x) then add(x.id, m.amounts[x.id] or 1) else shopFor(x) end end } },
    })
    -- Workstations your characters can make, and Greenhouse seeds if you have a Greenhouse.
    -- 101. Every recipe your characters know, priced now.
    m.tables.known = ns.Table(m, {
        { "item", "Recipe", wide = 120, keep = 99, get = function(x) return named(x) .. (x.missing and " |cffffb060!|r" or "") end },
        { "who", "Who", wide = 64, keep = 8, get = function(x) return x.state == "unread" and "|cffffb060" .. x.who .. "?|r" or x.who end },
        { "cost", "Cost", wide = 52, keep = 6, right = true, get = function(x) return x.cost > 0 and ns.Money(x.cost) or "–" end },
        { "sell", "Sell", wide = 52, keep = 7, right = true, get = function(x) return x.vendor and "|cffffd100" .. ns.Money(x.back) .. " v|r" or x.sell > 0 and ns.Money(x.sell) or "–" end },
        { "each", "Each", wide = 54, keep = 9, right = true, val = function(x) return x.profit end, get = function(x) return x.profit and ns.Signed(x.profit) or "–" end },
        { "hour", "Gold/h", wide = 56, keep = 5, right = true, val = function(x) return x.hour end, get = function(x) return x.profit and x.profit > 0 and ns.Money(math.floor(x.hour)) or "–" end },
        { "rate", "Sold/day", wide = 50, keep = 4, right = true, get = function(x) return x.rate and tostring(math.floor(x.rate + .5)) or "–" end },
        { "n", "Qty", wide = 44, keep = 10, box = true },
    }, { name = "known", button = 48,
        state = function(x) if not x.profit or x.profit <= 0 then return "bad" end; if x.state == "unread" or x.missing then return "warn" end; return "good" end,
        box = function(x) return m.amounts[x.id] or x.per or 1 end,
        typed = function(x, n) m.amounts[x.id] = n; ns.Refresh() end,
        tip = function(x)
            local t = { ("%s · cost %s · sells %s · %s each after the 5%% cut%s."):format(profession(x.prof), ns.Money(x.cost), ns.Money(x.sell), x.profit and ns.Signed(x.profit) or "?", x.vendor and " (a vendor pays more)" or "") }
            if x.state == "unread" then t[#t + 1] = ("|cffffb060%s has %s, but the addon hasn't seen the recipes: open the window once.|r"):format(x.who, profession(x.prof)) end
            if x.missing then t[#t + 1] = "|cffffb060Not for sale now: " .. table.concat(x.missing, ", ") .. ".|r" end
            if x.rate then t[#t + 1] = ("About %d sell a day."):format(math.floor(x.rate + .5)) end
            return x.name, t
        end,
        buttons = { { "Add", function(x) return x.state == "known" or x.state == "unread" end, function(x) add(x.id, m.amounts[x.id] or x.per or 1) end } } })
    m.hideLoss = tickBox(m, "Hide losses", function(v) ns.DB.ui.hideLoss = v; page = 1; ns.Refresh() end)
    m.tables.camp = ns.Table(m, {
        { "item", "Item", wide = 110, keep = 99, get = function(x) return "|cffffd100" .. x.name .. "|r" end },
        { "kind", "What", wide = 64, keep = 5, get = function(x) return x.seed ~= nil and "Seeds" .. (x.have > 0 and " (" .. x.have .. ")" or "") or profession(x.prof) .. " " .. x.skill end },
        { "cost", "Costs", wide = 56, keep = 6, right = true, get = function(x) local c = x.seed ~= nil and x.seed or x.cost; return c > 0 and ns.Money(c) or "–" end },
        { "worth", "Worth", wide = 56, keep = 7, right = true, get = function(x) local c = x.seed ~= nil and x.grow or x.sell; return c > 0 and ns.Money(c) or "–" end },
        { "advice", "Advice", wide = 150, keep = 9, get = function(x) return x.advice end },
    }, { name = "camp",
        tip = function(x)
            if x.seed ~= nil then return x.name, { "Grows one of: " .. x.herbs .. ".", ("Planned at %s %s a plant (players report this; the Greenhouse holds one seed for 15 minutes, once an hour)."):format(tostring(x.yield), x.yield == 1 and "herb" or "herbs"), x.advice } end
            return x.name, { ("%s %d. %s"):format(profession(x.prof), x.skill, x.who and (x.state == "known" and x.who .. " can make it." or x.state == "learn" and x.who .. " can learn it." or x.who .. " has the skill.") or ""),
                x.cost > 0 and ("Ingredients about %s."):format(ns.Money(x.cost)) or "", x.uses > 0 and ("%d of your queued or favourite crafts need it."):format(x.uses) or "", ns.StationText(x.name), x.advice }
        end,
        buttons = { { "Make", function(x) return x.seed == nil and x.id ~= nil and x.state == "known" end, function(x) add(x.id, 1) end } },
    })
    m.table = m.tables.worth
    m.which = button(m, "", function()
        if m.list then
            local options = { { "Whoever made it" } }
            local names = {}; for who in pairs(ns.Characters()) do names[#names + 1] = who end
            table.sort(names); for _, who in ipairs(names) do options[#options + 1] = { who, who } end
            ns.Menu(m.which, options, ns.DB.seller, function(v) ns.DB.seller = v; ns.Refresh() end)
        else ns.Menu(m.which, RECIPES, ns.DB.ui.recipes, function(v) ns.DB.ui.recipes = v; page = 1; ns.Refresh() end) end
    end)
    function m.head(w, t)
        local x, y = 12, 0                                                                   -- the view buttons, on as many lines as they need
        for _, v in ipairs(m.views) do
            local bw = v[2] * t
            if x > 12 and x + bw > w - 12 then x, y = 12, y - 24 * t end
            at(v[1], x, y); v[1]:SetSize(bw, 20 * t); x = x + bw + 4
        end
        y = y - 24 * t
        local view = CRAFT_VIEW
        m.which:SetShown(view == "worth" or view == "mine")
        m.favOnly:SetShown(view == "worth"); m.favOnly.label:SetShown(view == "worth")
        m.hideLoss:SetShown(view == "known"); m.hideLoss.label:SetShown(view == "known")
        for _, o in ipairs({ m.find, m.findLabel }) do o:SetShown(view == "search") end
        m.clear:SetShown(view == "mine")
        if view == "worth" or view == "mine" then
            local wide = math.min(150 * t, w - 26 - (view == "mine" and 84 * t or 0))
            at(m.which, 12, y); m.which:SetSize(wide, 20 * t)
            if view == "mine" then at(m.clear, 16 + wide, y); m.clear:SetSize(76 * t, 20 * t) end
            if view == "worth" then
                if w - 24 - wide - 8 >= 130 * t then placeTick(m.favOnly, 12 + wide + 8, y + 1, w - 24 - wide - 8, t)
                else y = y - 24 * t; placeTick(m.favOnly, 12, y + 1, w - 26, t) end
            end
            y = y - 25 * t
        elseif view == "known" then
            placeTick(m.hideLoss, 12, y + 1, w - 26, t); y = y - 25 * t
        elseif view == "search" then
            at(m.findLabel, 14, y - 5 * t); m.find:ClearAllPoints(); m.find:SetPoint("TOPLEFT", 14 + 50 * t, y); m.find:SetPoint("TOPRIGHT", -14, y); m.find:SetHeight(20 * t)
            y = y - 25 * t
        end
        if m.asking then                                                                     -- the question replaces the note while it waits
            local two = (84 + 88 + 48) * t + 8 > w - 24                                     -- the three answers, on two lines when narrow
            m.ask:Show(); at(m.ask, 12, y, -12); m.ask:SetHeight((two and 108 or 84) * t)
            at(m.ask.text, 2, 0, -2)
            local x2 = 0
            for k, o in ipairs({ { m.ask.buy, 84 }, { m.ask.craft, 88 }, { m.ask.wait, 48 } }) do
                local row = two and k == 3 and 1 or 0
                if row == 1 and x2 > 0 and k == 3 then x2 = 0 end
                o[1]:ClearAllPoints(); o[1]:SetPoint("TOPLEFT", x2, -(58 + row * 24) * t); o[1]:SetSize(o[2] * t, 20 * t); x2 = x2 + o[2] * t + 4
            end
            m.note:Hide()
            return -y + (two and 112 or 88) * t
        end
        m.ask:Hide(); m.note:Show()
        at(m.note, 14, y - 1, -12)
        return -y + 42 * t
    end
    local v = listPage("Investments", function() end)
    v.table = ns.Table(v, {
        { "item", "Item", wide = 110, keep = 99, get = function(x) return "|cffffd100" .. x.name .. "|r" end },
        { "n", "Held", wide = 36, keep = 6, right = true, get = function(x) return tostring(math.floor(x.n + .5)) end },
        { "kind", "From", wide = 50, keep = 3, get = function(x) return x.kind end },
        { "paid", "Paid", wide = 54, keep = 7, right = true, get = function(x) return ns.Money(math.floor(x.each + .5)) .. (x.edited and "*" or "") end },
        { "now", "Now", wide = 54, keep = 5, right = true, get = function(x) return x.nowEach > 0 and ((x.nowEach >= x.each and "|cff8fd0ae" or "|cffff7060") .. ns.Money(x.nowEach) .. "|r") or "–" end },
        { "aim", "Target", wide = 54, keep = 4, right = true, get = function(x) return ns.Money(x.sell) end },
        { "by", "Sell by", wide = 46, keep = 2, get = function(x) return date("%a %d", x.by) end },
        { "status", "Status", wide = 58, keep = 9, get = function(x) local c = x.good and "|cff8fd0ae" or x.bad and "|cffff7060" or x.status == "Overdue" and "|cffffb060"; return c and c .. x.status .. "|r" or x.status end },
    }, { name = "investments", button = 52,
        state = function(x) return x.bad and "bad" or (x.status == "Overdue" or x.late) and "warn" or (x.good or x.status == "Due") and "good" or nil end,
        tip = function(x) return x.name, { ("%d held, bought or made for %s each, %s in all. From %s."):format(math.floor(x.n + .5), ns.Money(x.each), ns.Money(x.each * x.n), x.kind),
        ("Aiming to sell at %s by %s."):format(ns.Money(x.sell), date("%A %d %b", x.by)), "|cff8fd0aeSells|r " .. ns.SellsWhen(x.id), x.say,
        x.edited and "* You corrected this purchase. Edit, then Undo, puts back what was recorded." or nil,
        "List opens the Sell panel with it ready. Edit corrects what you paid or how many. Remove takes it off this page only; your gold records and weekly report keep it." } end,
        buttons = {
            { "List", function(x) return ns.InvestReady(x) end, function(x) said = ns.ListInvestment(x.id); ns.Refresh() end },
            { function(x) return v.editing and v.editing.key == x.key and "Editing" or "Edit" end, function(x) return x.key ~= nil and not x.key:find("^job:") end, function(x) v.startEdit(x) end },
            { function(x) return v.removing == x.key and "Sure?" or "Remove" end, function(x) return x.key ~= nil end, function(x)
            if v.removing == x.key then ns.HideInvestment(x.key); v.removing, said = nil, nil
            else v.removing = x.key; said = ("Click Sure? to take %d %s off Investments. Your gold records and weekly report keep it."):format(math.floor(x.n + .5), x.name) end
            ns.Refresh()
        end } } })
    -- 93. Correct a purchase: how many, and the price each. Saved apart from the record, so Undo puts it back.
    v.editLabel, v.editHow, v.editEach = text(v, "small"), text(v, "small"), text(v, "small")
    v.editHow:SetText("How many"); v.editEach:SetText("Paid each")
    v.editN = editBox(v, function() v.sure = nil; v.editSave:SetText("Save") end)
    v.editPrice = moneyBox(v, function() v.sure = nil; v.editSave:SetText("Save") end)
    local function stopEdit(words) v.editing, v.sure, said = nil, nil, words; layoutMain(win); ns.Refresh() end
    function v.startEdit(x)
        local n = tonumber(x.key:match(":(%d+)$")) or math.floor(x.n + .5)
        local e = ns.EditOf(x.key)
        v.editing, v.sure, said = { key = x.key, name = x.name, ts = x.ts, n = e and e.n or n, each = x.each, was = e }, nil, nil
        v.editN:SetText(tostring(v.editing.n)); v.editPrice:SetText(math.floor(x.each + .5)); v.editSave:SetText("Save")
        layoutMain(win); ns.Refresh()
    end
    v.editSave = button(v, "Save", function()
        local e = v.editing; if not e then return end
        local n, each = tonumber(v.editN:GetText()), ns.ParseMoney(v.editPrice:GetText())
        if not n or n < 1 or n ~= math.floor(n) or not each or each <= 0 then said = "Type how many you bought, and the price you paid for each."; return ns.Refresh() end
        if not v.sure then
            v.sure = true; v.editSave:SetText("Sure?")
            said = ("Click Sure? to count %s as %d at %s each (%s in all). What was recorded stays, and Undo puts it back."):format(e.name, n, ns.Money(each), ns.Money(n * each))
            return ns.Refresh()
        end
        stopEdit(ns.EditPurchase(e.key, n, each) .. " Break-even and profit use it from now on.")
    end)
    v.editUndo = button(v, "Undo", function() if v.editing then stopEdit(ns.UndoEdit(v.editing.key)) end end)
    pricePane(v, true)
    v.editCancel = button(v, "Cancel", function() stopEdit(nil) end)
    function v.head(width, t)
        local on = v.editing ~= nil
        for _, x in ipairs({ v.editLabel, v.editHow, v.editEach, v.editN, v.editPrice, v.editSave, v.editCancel }) do x:SetShown(on) end
        v.editUndo:SetShown(on and v.editing.was ~= nil)
        at(v.note, 14, -3, -12)
        if not on then return 34 * t end
        local e = v.editing
        at(v.editLabel, 14, -32 * t, -12)
        v.editLabel:SetText(("|cffffd100Correct|r %s, bought %s%s:"):format(e.name, date("%a %d %b %H:%M", e.ts or 0), e.was and " (corrected before)" or ""))
        local y, pw = -50 * t, v.editPrice:Needs(20 * t)
        at(v.editHow, 14, y - 4 * t); v.editN:ClearAllPoints(); v.editN:SetPoint("TOPLEFT", 14 + 56 * t, y); v.editN:SetSize(50 * t, 20 * t)
        local x2 = 14 + 56 * t + 50 * t + 12
        if x2 + 60 * t + pw > width - 14 then y = y - 24 * t; x2 = 14 end
        at(v.editEach, x2, y - 4 * t); v.editPrice:ClearAllPoints(); v.editPrice:SetPoint("TOPLEFT", x2 + 60 * t, y); v.editPrice:SetSize(pw, 20 * t)
        y = y - 26 * t
        local bx = 14
        for _, b in ipairs({ v.editSave, v.editUndo, v.editCancel }) do
            if b:IsShown() then b:ClearAllPoints(); b:SetPoint("TOPLEFT", bx, y); b:SetSize(64 * t, 20 * t); bx = bx + 68 * t end
        end
        return -y + 28 * t
    end

    local k = listPage("Stock", function() end)
    k.find = editBox(k, function() page = 1; ns.Refresh() end)
    k.label = text(k, "small"); k.label:SetText("Search")
    function k.head(_, t)
        at(k.label, 14, -5 * t); k.find:ClearAllPoints(); k.find:SetPoint("TOPLEFT", 14 + 50 * t, 0); k.find:SetPoint("TOPRIGHT", -14, 0); k.find:SetHeight(20 * t)
        at(k.note, 14, -26 * t, -12)
        return 54 * t
    end

    local o = listPage("Shopping", function(p, r)
        if r.pick then
            local S = ns.DB.shop
            S.id, p.typed, page, said = r.pick, nil, 1, nil
            p.find:SetText(ns.GoodName(r.pick)); p.find:ClearFocus(); ns.Refresh()
        elseif r.name then say(p)(ns.ShopSearch(r.name)) end
    end)
    ns.DB.shop = type(ns.DB.shop) == "table" and ns.DB.shop or {}
    o.note:SetMaxLines(3)
    o.find = editBox(o, function(words) o.typed, page, said = words, 1, nil; ns.Refresh() end)
    o.make = editBox(o, function(words)
        local n = tonumber(words)
        if n and n >= 1 and n == math.floor(n) and n <= 10000 then ns.DB.shop.n = n; said = nil; ns.Refresh() end
    end)
    o.label, o.amount = text(o, "small"), text(o, "small"); o.label:SetText("Find a craft"); o.amount:SetText("Make")
    o.full = tickBox(o, "Buy the full amount, whatever I hold", function(v) ns.DB.shop.full = v; said = nil; ns.Refresh() end)
    o.live = button(o, "Check prices", function()
        local plan = not o.typed and ns.DB.shop.id and ns.ShopPlan(ns.DB.shop.id, ns.DB.shop.n or 1, ns.DB.shop.full)
        if plan then ns.ShopCheck(plan.rows, say(o)) else say(o)("Pick a craft first.") end
    end)
    -- Three views: find a craft and its shopping list, the watch list, and price targets.
    local function view(on, aim) return function() o.watch, o.aim, page, said = on, aim, 1, nil; if aim then ns.TargetsSeen() end; ns.Refresh() end end
    o.shop, o.watching, o.aiming = button(o, "Shopping list", view(false)), button(o, "Watch list", view(true)), button(o, "Targets", view(false, true))
    o.aimName, o.aimPrice = editBox(o, function() end), moneyBox(o, function() end)
    o.aimLabel, o.aimAt = text(o, "small"), text(o, "small"); o.aimLabel:SetText("Item"); o.aimAt:SetText("at or under")
    o.aimAdd = button(o, "Set", function()
        local name, price = o.aimName:GetText() or "", ns.ParseMoney(o.aimPrice:GetText())
        local id = ns.IdFromName(name)
        if id == 0 then said = "There's no item called that in the price list. Type its full name." elseif not price then said = "Type a price like 7g or 6g 50s."
        else said = ns.SetTarget(id, price); o.aimName:SetText(""); o.aimPrice:SetText("") end
        o.aimName:ClearFocus(); o.aimPrice:ClearFocus(); ns.Refresh()
    end)
    o.ttable = ns.Table(o, {
        { "item", "Item", wide = 120, keep = 99, get = function(x) return (x.hit and "|cff8fd0ae" or "|cffffd100") .. x.name .. "|r" end },
        { "aim", "Target", wide = 58, keep = 9, right = true, get = function(x) return ns.Money(x.price) end },
        { "now", "Now", wide = 58, keep = 8, right = true, get = function(x) return x.now > 0 and ns.Money(x.now) or "–" end },
        { "state", "", wide = 70, keep = 7, get = function(x) return x.hit and "|cff8fd0aeReached|r" or x.now > 0 and ("%d%% above"):format(math.floor(x.gap * 100 + .5)) or "No price" end },
    }, { name = "targets",
        tip = function(x) return x.name, { ("Your target is %s or less. %s"):format(ns.Money(x.price), x.now > 0 and "The cheapest now is " .. ns.Money(x.now) .. "." or "Nobody is selling it right now."),
            x.hit and "Search shows it in the auction house window, ready to buy." or "You'll get a chat line and a red mark on the icon when it gets there." } end,
        buttons = { { "Search", function(x) return x.hit end, function(x) said = ns.ShopSearch(x.name); ns.Refresh() end }, { "Remove", nil, function(x) said = ns.SetTarget(x.id, nil); ns.Refresh() end } },
    })
    o.tables = { o.ttable }
    o.watchOne = button(o, "Watch", function()
        local id = ns.DB.shop.id
        if id and not o.typed then said = ns.Watch(id, not ns.Watched(id)); ns.Refresh() end
    end)
    o.useTable = function() return o.watch or o.aim end
    local function pm(c) return (c >= 0 and "|cff8fd0ae" or "|cffff7060") .. (c >= 0 and "" or "-") .. ns.Money(math.abs(c)) .. "|r" end
    o.table = ns.Table(o, {
        { "item", "Recipe", wide = 120, keep = 99, get = function(x) return "|cffffd100" .. x.name .. "|r |cffaaaaaafor " .. x.who .. "|r" end },
        { "for", "For", wide = 40, keep = 4, get = function(x) return x.purpose == "me" and "Me" or "Profit" end },
        { "under", "Under usual", wide = 58, keep = 9, right = true, sort = "under", get = function(x) return x.now <= 0 and "–" or (x.alert and "|cff8fd0ae" or "") .. x.under .. "%" .. (x.alert and "|r" or "") end },
        { "saves", "Saves each", wide = 58, keep = 3, right = true, get = function(x) return x.now > 0 and pm(x.saves) or "–" end },
        { "n", "How many", wide = 50, keep = 10, box = true },
        { "total", "Total saved", wide = 62, keep = 6, right = true, sort = "total", get = function(x) return x.alert and x.n > 0 and pm(x.total) or "–" end },
        { "advice", "Advice", wide = 64, keep = 8, get = function(x) return (x.advice == "Buy now" and "|cff8fd0ae" or x.advice == "Could wait" and "|cffffd100" or "|cffaaaaaa") .. x.advice .. "|r" end },
        { "best", "Cheapest", wide = 64, keep = 5, get = function(x) return ns.WatchShort(x) end },
    }, { name = "watch",
        tip = function(x)
            local t = { ns.WatchLine(x), ns.WatchAdvice(x), ns.WatchBest(x),
                x.purpose == "me" and ("For you: keep %d, you hold %d, so %d to make."):format(x.keep, x.have, x.n) or ("For profit: %d usually sell in time%s."):format(x.suggest, x.capped and (", but your gold buys enough for %d"):format(x.n) or "") }
            for _, p in ipairs(x.parts) do if not p.vendor then t[#t + 1] = ("%s x%d: %s each, usually %s. %s"):format(p.name, p.q, ns.Money(p.now), ns.Money(p.usual), p.cheap or "Not enough history yet to say when it's cheapest.") end end
            t[#t + 1] = "Switch changes it between for you and for profit. Get ready adds it to " .. x.who .. "'s list, which buys the ingredients and posts them."
            return x.name, t
        end,
        box = function(x) return x.purpose == "me" and x.keep or x.n end,
        typed = function(x, n) ns.WatchAmount(x.id, n); ns.RefreshSoon() end,
        buttons = {
            { "Switch", function() return true end, function(x) ns.WatchPurpose(x.id); ns.Refresh() end },
            { "Get ready", function(x) return x.n > 0 end, function(x) said = ns.WatchReady(x.id); ns.Refresh() end },
        },
    })
    o.tables = { o.table, o.ttable }
    o.watchTable = o.table
    -- Watch list: type a craft's name and press Watch.
    o.addName, o.addLabel = editBox(o, function() end), text(o, "small"); o.addLabel:SetText("Add a craft")
    o.addWatch = button(o, "Watch", function()
        local words = o.addName:GetText() or ""
        said = ns.WatchByName(words); if said:find("^Watching") then o.addName:SetText("") end
        o.addName:ClearFocus(); ns.Refresh()
    end)
    function o.head(w, t)
        local b = math.min(130 * t, (w - 32) / 3)
        o.shop:Hide()                                                    -- the Shopping list and Alerts buttons above do its job now
        o.watching:SetShown(o.watch or o.aim or false); o.aiming:SetShown(o.watch or o.aim or false)
        at(o.watching, 12, 0); o.watching:SetSize(b, 20 * t); at(o.aiming, 16 + b, 0); o.aiming:SetSize(b, 20 * t)
        local shop, wide = not o.watch and not o.aim, w >= 24 + 4 * b + 16
        o.watchOne:ClearAllPoints(); o.watchOne:SetPoint("TOPRIGHT", -12, 0); o.watchOne:SetSize(96 * t, 20 * t)
        for _, x in ipairs({ o.label, o.find, o.live, o.amount, o.make, o.full, o.full.label }) do x:SetShown(shop) end
        o.watchOne:SetShown(shop and wide)
        for _, x in ipairs({ o.aimName, o.aimPrice, o.aimLabel, o.aimAt, o.aimAdd }) do x:SetShown(o.aim and true or false) end
        for _, x in ipairs({ o.addName, o.addLabel, o.addWatch }) do x:SetShown(o.watch and true or false) end
        if o.watch then
            at(o.addLabel, 14, -31 * t); o.addName:ClearAllPoints(); o.addName:SetPoint("TOPLEFT", 14 + 76 * t, -26 * t); o.addName:SetPoint("TOPRIGHT", -14 - 60 * t, -26 * t); o.addName:SetHeight(20 * t)
            o.addWatch:ClearAllPoints(); o.addWatch:SetPoint("TOPRIGHT", -12, -26 * t); o.addWatch:SetSize(54 * t, 20 * t)
            at(o.note, 14, -50 * t, -12); return 90 * t
        end
        local y = -26 * t
        if o.aim then
            at(o.aimLabel, 14, y - 5 * t); o.aimName:ClearAllPoints(); o.aimName:SetPoint("TOPLEFT", 14 + 36 * t, y); o.aimName:SetPoint("TOPRIGHT", -14, y); o.aimName:SetHeight(20 * t)
            at(o.aimAt, 14, y - 29 * t); o.aimPrice:ClearAllPoints(); o.aimPrice:SetPoint("TOPLEFT", 14 + 76 * t, y - 24 * t); o.aimPrice:SetSize(o.aimPrice:Needs(20 * t), 20 * t)
            o.aimAdd:ClearAllPoints(); o.aimAdd:SetPoint("TOPLEFT", 14 + 76 * t + o.aimPrice:Needs(20 * t) + 6, y - 24 * t); o.aimAdd:SetSize(44 * t, 20 * t)
            at(o.note, 14, y - 48 * t, -12)
            return 114 * t
        end
        at(o.label, 14, y - 5 * t)
        o.find:ClearAllPoints(); o.find:SetPoint("TOPLEFT", 14 + 76 * t, y); o.find:SetSize(w - 14 - 76 * t - 10 - 92 * t - 12, 20 * t)
        o.live:ClearAllPoints(); o.live:SetPoint("TOPRIGHT", -12, y); o.live:SetSize(92 * t, 20 * t)
        at(o.amount, 14, y - 29 * t); o.make:ClearAllPoints(); o.make:SetPoint("TOPLEFT", 14 + 40 * t, y - 24 * t); o.make:SetSize(44 * t, 20 * t)
        placeTick(o.full, 14 + 94 * t, y - 23 * t, w - 14 - 94 * t - 12, t)
        if not wide then                                               -- narrow: Watch gets a line of its own
            o.watchOne:SetShown(shop); o.watchOne:ClearAllPoints(); o.watchOne:SetPoint("TOPLEFT", 12, y - 48 * t); o.watchOne:SetSize(96 * t, 20 * t)
            at(o.note, 14, y - 72 * t, -12)
            return 138 * t
        end
        at(o.note, 14, y - 48 * t, -12)
        return 114 * t
    end
    pricePane(o, false)
    -- Kits: consumables for your class and spec, raids beside battlegrounds.
    local q = CreateFrame("Frame", nil, win); win.Kits = q
    q.note, q.pages, q.pveTitle, q.pvpTitle = text(q, "small"), text(q, "dim"), text(q, "title"), text(q, "title")
    q.note:SetMaxLines(4)
    q.scroll = ns.ScrollBar(q, function(first) page = first; ns.ScrollRefresh() end)
    q.class = button(q, "", function()
        local options = {}
        for _, c in ipairs(ns.CLASSES) do options[#options + 1] = { ns.ClassName(c), c } end
        ns.Menu(q.class, options, ns.KitChoice().class, function(c) if c then local k = ns.KitChoice(); k.class, k.spec, page, said = c, 1, 1, nil; ns.Refresh() end end)
    end)
    q.spec = button(q, "", function()
        local k, options = ns.KitChoice(), {}
        for i, sp in ipairs(ns.SPECS[k.class]) do options[#options + 1] = { sp[1], i } end
        ns.Menu(q.spec, options, k.spec, function(i) if i then k.spec, page, said = i, 1, nil; ns.Refresh() end end)
    end)
    q.tier = button(q, "", function() ns.Menu(q.tier, { { "Best", "best" }, { "Next best for the gold", "next" }, { "Budget", "budget" } }, ns.KitChoice().tier, function(v) if v then ns.KitChoice().tier, page, said = v, 1, nil; ns.Refresh() end end) end)
    q.raid = button(q, "", function()
        local options = {}
        for _, r in ipairs(ns.RAIDS) do options[#options + 1] = { r[2], r[1] } end
        ns.Menu(q.raid, options, ns.KitChoice().raid, function(v) if v then ns.KitChoice().raid, said = v, nil; ns.Refresh() end end)
    end)
    local function count(key, most) return editBox(q, function(words) local n = tonumber(words); if n and n >= 1 and n <= most and n == math.floor(n) then ns.KitChoice()[key] = n; said = nil; ns.Refresh() end end) end

    q.plan = button(q, "Plan it", function() said = ns.KitPlan(); ns.Refresh() end)
    local function kitTable(name, kind)
        local function gone(x) return not x.on and not x.part end
        return ns.Table(q, {
            { "item", "Item", wide = 120, keep = 99, get = function(x)
                if x.part then return "|cffaaaaaa   " .. x.n .. " " .. x.name .. "|r" end
                local c = gone(x) and "|cff777777" or x.get > 0 and "|cffffd100" or "|cff8fd0ae"
                return c .. x.name .. "|r" .. (gone(x) and " |cff777777(left out)|r" or "")
            end },
            { "effect", "Effect", wide = 90, keep = 2, get = function(x) return x.effect and "|cffaaaaaa" .. x.effect .. "|r" or x.stat and "|cffaaaaaa" .. x.stat .. "|r" or "" end },
            { "lasts", "Lasts", wide = 40, keep = 3, right = true, get = function(x) return x.minutes and (x.minutes >= 60 and x.minutes % 60 == 0 and (x.minutes / 60) .. " h" or x.minutes .. " m") or "" end },
            { "each", "Each", wide = 50, keep = 6, right = true, get = function(x) return x.each > 0 and ns.Money(x.each) or "–" end },
            { "have", "Have", wide = 34, keep = 8, right = true, get = function(x) return tostring(x.have) end },
            { "n", "Carry", wide = 46, keep = 10, box = true },
            { "get", "Get", wide = 32, keep = 9, right = true, get = function(x) return x.free and "|cffaaaaaaask|r" or gone(x) and "" or x.get > 0 and "|cffffd100" .. x.get .. "|r" or "|cff8fd0ae0|r" end },
        }, { name = name, button = 48,
            box = function(x) return not x.part and not x.fixed and not x.free and x.carry or nil end,
            typed = function(x, n) ns.KitCarry(x.name, n); ns.RefreshSoon() end,
            tip = function(x)
                if x.part then return x.name, { ("%d for the buff; you hold %d, so %d to buy at about %s each."):format(x.n, x.have, x.get, ns.Money(x.each)) } end
                local t = { x.effect and "Effect: " .. x.effect or x.stat or "", x.minutes and ("Lasts %s%s."):format(x.minutes >= 60 and (x.minutes / 60) .. " hours" or x.minutes .. " minutes", x.read and "" or " (from the guides; the game's own figure replaces it once seen)") or "", x.note or "",
                    x.kind == "flask" and ("Flasks last 2 hours and survive death. Carry %d, hold %d."):format(x.carry, x.have) or
                    x.fixed == "one" and "You can carry only one, so it's one at a time." or ("You want to carry %d and hold %d (every character's bags, bank and mailbox, the post and your crafting list, not auctions)."):format(x.carry, x.have),
                    x.craft and x.craft .. " can make it." or x.id and "Buy it on the auction house." or x.free and "" or "Not in the price list, so it has no price." }
                if x.pairOther and x.pairOther.cost < math.huge then t[#t + 1] = ("This pair costs about %s an hour. %s %s an hour.%s"):format(ns.Money(x.pairCost), table.concat(x.pairOther.names, " with "), ns.Money(x.pairOther.cost), x.pairOther.chosen and " Press Switch to use that one." or "") end
                if x.all and #x.all > 1 then
                    local o = {}
                    for _, a in ipairs(x.all) do o[#o + 1] = ("%s%s %s%s|r"):format(a.name == x.name and "|cff8fd0ae" or "|cffffffff", a.name, a.each > 0 and ns.Money(a.each) or "no price", FOOD[a.name] and ", " .. FOOD[a.name] or "") end
                    t[#t + 1] = "Options: " .. table.concat(o, "; ") .. ". Switch picks the next one."
                elseif (x.options or 1) > 1 then t[#t + 1] = "Switch picks another option." end
                return x.name, t
            end,
            buttons = {
                { function(x) return x.on and "Skip" or "Use" end, function(x) return not x.part and not x.free end, function(x) ns.KitToggle(kind, x.key); said = nil; ns.Refresh() end },
                { "Switch", function(x) return not x.part and (x.options or 1) > 1 end, function(x) ns.KitSwitch(kind, x.key); said = nil; ns.Refresh() end },
                { function(x) return x.craft and "Make" or "Search" end, function(x) return x.get > 0 and x.id ~= nil and (x.on or x.part) and not x.parts end,
                    function(x) if x.craft then said = ns.AddJob(x.id, x.get, "Kits") else said = ns.ShopSearch(x.name) end; ns.Refresh() end },
            },
        })
    end
    q.pve, q.pvp = kitTable("kitpve2", "pve"), kitTable("kitpvp2", "pvp")
    -- In a narrow window the two kits take turns.
    q.pveTab = button(q, "Raids", function() q.pvpShown, page = false, 1; ns.ApplyUI() end)
    q.pvpTab = button(q, "Battlegrounds", function() q.pvpShown, page = true, 1; ns.ApplyUI() end)
    -- Today: the checklist. Go opens the page (or panel) for that step.
    local td = listPage("Today", function(_, r)
        local x = r.row; if not x then return end
        if type(x.go) == "function" then x.go() else ns.OpenTab(x.go == "Crafting cooldowns" and "Crafting" or x.go); if x.go == "Crafting cooldowns" then win.Crafting.list, win.Crafting.cool, win.Crafting.asking = false, true, nil; ns.Refresh() elseif x.go == "Crafting" then win.Crafting.list, win.Crafting.cool, win.Crafting.asking = true, false, nil; ns.Refresh() end end
    end)
    td.tall = 48
    -- Recipes: recipes nobody knows yet that pay, today or on some days, and where to get them.
    local rp = listPage("Recipes", function() end)
    local RF = type(ns.DB.ui.recipesPage) == "table" and ns.DB.ui.recipesPage or {}
    ns.DB.ui.recipesPage = RF
    local RSORT = { { "Fastest payback", "payback" }, { "Most profit a craft", "profit" }, { "Name", "name" } }
    local RSTATE = { { "Anyone could learn or train" }, { "Can learn now", "learn" }, { "Need more skill", "skill" } }
    rp.prof = button(rp, "", function()
        local seen, options = {}, { { "Every profession" } }
        for _, x in ipairs(ns.RecipeRows({})) do if not seen[x.prof] then seen[x.prof] = true; options[#options + 1] = { profession(x.prof), x.prof } end end
        ns.Menu(rp.prof, options, RF.prof, function(v) RF.prof, page, said = v, 1, nil; ns.Refresh() end)
    end)
    rp.state = button(rp, "", function() ns.Menu(rp.state, RSTATE, RF.state, function(v) RF.state, page, said = v, 1, nil; ns.Refresh() end) end)
    rp.char = button(rp, "", function()
        local options, names = { { "Everyone" } }, {}
        for char, t in pairs(ns.DB.prof or {}) do if next(t) then names[#names + 1] = char end end
        table.sort(names)
        for _, char in ipairs(names) do
            local bits = {}
            for prof, rank in pairs(ns.DB.prof[char]) do bits[#bits + 1] = ("%s %d"):format(profession(prof), rank) end
            table.sort(bits)
            options[#options + 1] = { ("%s (%s)"):format(char, table.concat(bits, ", ")), char }
        end
        ns.Menu(rp.char, options, RF.char, function(v) RF.char, page, said = v, 1, nil; ns.Refresh() end)
    end)
    rp.sort = button(rp, "", function() ns.Menu(rp.sort, RSORT, RF.sort or "payback", function(v) RF.sort, page, said = v, 1, nil; ns.Refresh() end) end)
    function rp.head(w, t)
        local x, y = 12, 0
        for _, o in ipairs({ { rp.char, 120 }, { rp.prof, 130 }, { rp.state, 150 }, { rp.sort, 130 } }) do
            local bw = math.min(o[2] * t, w - 24)
            if x > 12 and x + bw > w - 12 then x, y = 12, y - 24 * t end
            at(o[1], x, y); o[1]:SetSize(bw, 20 * t); x = x + bw + 4
        end
        y = y - 24 * t
        at(rp.note, 14, y - 1, -12)
        return -y + 40 * t
    end
    rp.table = ns.Table(rp, {
        { "item", "Recipe for", wide = 120, keep = 99, get = function(x) return "|cffffd100" .. x.name .. "|r" end },
        { "group", "", wide = 70, keep = 10, get = function(x) return x.group == "now" and "|cff8fd0aeWorth making|r" or ("|cffffb060%d of %d days|r"):format(x.days, x.of) end },
        { "who", "Who", wide = 76, keep = 6, get = function(x) return (x.state == "learn" and x.who .. " can learn" or x.state == "skill" and ("|cffaaaaaa%s needs %d|r"):format(x.who, x.skill) or "|cffaaaaaa" .. x.who .. "?|r") .. (x.otherKnows and (" |cff8fd0ae(%s knows it)|r"):format(x.otherKnows) or "") end },
        { "per", "Profit a craft", wide = 62, keep = 8, right = true, get = function(x) return (x.group == "sometimes" and "|cffaaaaaa~|r" or "") .. ns.Money(math.floor(x.per)) end },
        { "where", "Where to get it", wide = 120, keep = 9, get = function(x) return ns.RecipeWhere(x) end },
        { "pays", "Pays back in", wide = 110, keep = 7, get = function(x) return ns.RecipePayback(x) end },
    }, { name = "recipebook",
        tip = function(x)
            local t = {
                x.group == "now" and "|cff8fd0aeWorth making today|r: it passes your crafting thresholds at today's prices." or
                    ("|cffffb060Sometimes worth making|r: on %d of the last %d days%s. Not today. Profit a craft is for a typical good day."):format(x.days, x.of, x.weekday and ", mostly " .. x.weekday or ""),
                "Where: " .. ns.RecipeWhere(x) .. ". Pays back in " .. ns.RecipePayback(x) .. ".",
                x.state == "learn" and x.who .. " can learn it." or x.state == "skill" and ("Needs %s %d. %s has %d."):format(profession(x.prof), x.skill, x.who, num(x.has)) or ("Open %s's %s window to check whether they know it."):format(x.who, profession(x.prof)),
                x.source and "In game: " .. x.source or (x.from ~= "Unknown" and x.info ~= "" and x.from .. ": " .. x.info or ""),
                x.auction and ("The auction house price is the cheapest copy at the last price update (%s old)."):format(ns.PriceAge()) or "",
            }
            return x.name, t
        end,
        buttons = { { "Search", function(x) return x.auction ~= nil and x.item ~= nil end, function(x) said = ns.ShopSearch(x.item); ns.Refresh() end } },
    })
    rp.tables = { rp.table }
    local r = CreateFrame("Frame", nil, win); win.Results = r
    r.body = text(r, "body")
    local e = CreateFrame("Frame", nil, win); win.Export = e
    e.help = text(e, "body")
    e.help:SetText("Click in the box, press Ctrl+A then Ctrl+C, and paste it into My gold on your dashboard.")
    e.scroll = CreateFrame("ScrollFrame", nil, e, "UIPanelScrollFrameTemplate")
    e.box = CreateFrame("EditBox", nil, e.scroll); e.box:SetMultiLine(true); e.box:SetFontObject(ns.Font.chat); e.box:SetAutoFocus(false)
    e.box:SetMaxLetters(0); e.box:SetScript("OnEscapePressed", function(b) b:ClearFocus() end); e.scroll:SetScrollChild(e.box)
    settingsPage()
end

---------------------------------------------------------------------------------------------------
-- The Sell panel: click an item, check it, click Post.

-- The Sell panel in three parts: Now listing (the item and the advice), Your listing (amount, price, length, choices, Post and
-- Skip), and Up next (the tick list). Dividers and headings keep them apart.
-- A listing choice's words, shortened until they fit: the hours, then the chance, then the label's second word. The tooltip has all.
local function fitChoice(b)
    if not b.forms then return end
    local room = (b:GetWidth() or 0) - 6
    for k, f in ipairs(b.forms) do
        b:SetText(f)
        if room <= 0 or not b.GetTextWidth or (b:GetTextWidth() or 0) <= room or k == #b.forms then return end
    end
end
-- 104. The Sell panel, in the style of a sell window beside the auction house: what's ready and worth, three tabs (Sell, Buy,
-- Auctions), a list with each item's amount, price and what you paid, a List button and x on each, and List Next at the bottom.
-- Clicking an item's name opens its choices above the footer.
local SIDE_TAB = "Sell"
local function sideEditor(v) local s = ns.sale; return s and s.id and s.stage ~= "idle" and SIDE_TAB == "Sell" end
local function layoutSide(v)
    local t, w, h = ns.TextScale(), v:GetWidth(), v:GetHeight()
    local y = v.barHeight + 4
    local compact = ns.DB.ui.compactSell
    local function line(l) l:ClearAllPoints(); l:SetPoint("TOPLEFT", 10, -y); l:SetPoint("TOPRIGHT", -10, -y); l:SetHeight(1); y = y + 4 * t end
    -- header: ready to sell and worth, when checked, Scan and Full window
    local bw = 64 * t
    v.full:ClearAllPoints(); v.full:SetPoint("TOPRIGHT", -12, -y); v.full:SetSize(bw, 18 * t)
    v.scanAll:ClearAllPoints(); v.scanAll:SetPoint("TOPRIGHT", -16 - bw, -y); v.scanAll:SetSize(bw, 18 * t)
    at(v.top, 12, -y - 2 * t, -(20 + 2 * bw)); v.top:SetHeight(14 * t)
    y = y + 18 * t
    at(v.age, 12, -y, -12); v.age:SetHeight(12 * t); y = y + 16 * t
    -- tabs
    local tx = 12
    for _, b in ipairs(v.tabs) do b:ClearAllPoints(); b:SetPoint("TOPLEFT", tx, -y); b:SetSize(70 * t, 20 * t); tx = tx + 70 * t + 4 end
    v.compact:ClearAllPoints(); v.compact:SetPoint("TOPRIGHT", -12, -y); v.compact:SetSize(62 * t, 20 * t); v.compact:SetText(compact and "Full" or "Compact")
    v.compact:SetShown(SIDE_TAB == "Sell" and tx + 62 * t + 4 <= w - 12)
    y = y + 24 * t
    line(v.line1)
    local sell = SIDE_TAB == "Sell"
    for _, x in ipairs(v.sellOnly) do x:SetShown(sell) end
    if not sell then
        for _, x in ipairs({ v.skipped, v.filter, v.who, v.show, v.scroll, v.searchX, v.crafted, v.hideLoss, v.invFirst, v.crafted.label, v.hideLoss.label, v.invFirst.label,
            v.name, v.report, v.skip, v.note, v.amount, v.qty, v.each, v.price, v.time, v.sum, v.below, v.below.label, v.line2, v.info, v.craft }) do x:Hide() end
        for _, b in ipairs(v.choice) do b:Hide() end
    end
    v.buyPane:SetShown(SIDE_TAB == "Buy")
    for _, r in ipairs(v.arows) do r:Hide() end
    v.anote:SetShown(SIDE_TAB == "Auctions")
    if SIDE_TAB == "Buy" then
        v.buyPane:ClearAllPoints(); v.buyPane:SetPoint("TOPLEFT", 12, -y); v.buyPane:SetSize(w - 24, h - y - 10)
        v.buyPane.layout(w - 24, h - y - 10, t)
        for _, r in ipairs(v.rows) do r:Hide() end
        return
    end
    if SIDE_TAB == "Auctions" then
        at(v.anote, 12, -y, -12); v.anote:SetHeight(28 * t); y = y + 30 * t
        local high = 30 * t
        v.arowsShown = math.max(1, math.floor((h - y - 10) / high))
        for i = 1, v.arowsShown do
            local r = v.arow(i)
            at(r, 12, -y - (i - 1) * high, -12); r:SetHeight(high - 2)
            r.title:ClearAllPoints(); r.title:SetPoint("TOPLEFT", 4, -2); r.title:SetPoint("TOPRIGHT", -4, -2)
            r.sub:ClearAllPoints(); r.sub:SetPoint("TOPLEFT", 4, -15 * t); r.sub:SetPoint("TOPRIGHT", -4, -15 * t)
        end
        for _, r in ipairs(v.rows) do r:Hide() end
        return
    end
    -- toggles and filters
    if not compact then
        local third = (w - 24) / 3
        if third >= 126 * t then
            placeTick(v.crafted, 12, -y, third - 4, t); placeTick(v.hideLoss, 12 + third, -y, third - 4, t); placeTick(v.invFirst, 12 + 2 * third, -y, third - 4, t); y = y + 22 * t
        else
            placeTick(v.crafted, 12, -y, (w - 24) / 2 - 4, t); placeTick(v.hideLoss, 12 + (w - 24) / 2, -y, (w - 24) / 2 - 4, t); y = y + 22 * t
            placeTick(v.invFirst, 12, -y, w - 26, t); y = y + 22 * t
        end
    end
    for _, x in ipairs({ v.crafted, v.hideLoss, v.invFirst, v.crafted.label, v.hideLoss.label, v.invFirst.label }) do x:SetShown(not compact) end
    local sw = compact and (w - 24 - 70 * t - 4) or math.max(90 * t, (w - 24 - 8) * .34)
    at(v.findLabel, 12, -y - 4 * t); v.findLabel:SetWidth(28 * t)
    at(v.search, 16 + 28 * t, -y); v.search:SetSize(sw - 8 - 48 * t, 20 * t)
    v.searchX:ClearAllPoints(); v.searchX:SetPoint("LEFT", v.search, "RIGHT", 2, 0); v.searchX:SetSize(18 * t, 18 * t)
    v.filter:SetShown(compact and true or false); v.who:SetShown(not compact); v.show:SetShown(not compact)
    if compact then v.filter:ClearAllPoints(); v.filter:SetPoint("TOPRIGHT", -12, -y); v.filter:SetSize(70 * t, 20 * t)
    else
        local rest = (w - 24 - sw - 8) / 2
        v.who:ClearAllPoints(); v.who:SetPoint("TOPLEFT", 12 + sw + 4, -y); v.who:SetSize(rest, 20 * t)
        v.show:ClearAllPoints(); v.show:SetPoint("TOPLEFT", 12 + sw + 8 + rest, -y); v.show:SetSize(rest, 20 * t)
    end
    y = y + 24 * t
    local skipW = v.skipped:IsShown() and math.min(130 * t, (w - 24) * .45) or 0
    at(v.loss, 14, -y - 2 * t); v.loss:SetWidth(w - 28 - skipW - (skipW > 0 and 6 or 0))
    v.skipped:ClearAllPoints(); v.skipped:SetPoint("TOPRIGHT", -12, -y); v.skipped:SetSize(math.max(skipW, 1), 18 * t)
    y = y + 20 * t
    local listTop = y
    -- from the bottom: footer, status, and the opened item
    local yb = h - 20                                                     -- clear of the resize corner
    yb = yb - 24 * t
    v.durAll:ClearAllPoints(); v.durAll:SetPoint("TOPLEFT", 12, -yb); v.durAll:SetSize(66 * t, 22 * t)
    v.post:ClearAllPoints(); v.post:SetPoint("TOPRIGHT", -12, -yb); v.post:SetSize(math.min(150 * t, (w - 24) * .45), 22 * t)
    at(v.depTotal, 16 + 66 * t, -yb - 5 * t); v.depTotal:SetWidth(math.max(20, w - 24 - 66 * t - math.min(150 * t, (w - 24) * .45) - 12))
    yb = yb - 16 * t
    at(v.status, 14, -yb, -12); v.status:SetHeight(14 * t)
    yb = yb - 4 * t
    local edit = sideEditor(v)
    local parts = { v.name, v.report, v.skip, v.note, v.amount, v.qty, v.each, v.price, v.time, v.sum, v.below, v.below.label, v.line2 }
    for _, x in ipairs(parts) do x:SetShown(edit and true or false) end
    if compact then for _, x in ipairs({ v.note, v.sum, v.below, v.below.label }) do x:Hide() end end
    if not edit then v.info:Hide(); v.craft:Hide(); for _, b in ipairs(v.choice) do b:Hide() end end
    for _, x in ipairs({ v.least, v.slide, v.most, v.h1, v.h2, v.h3, v.line3, v.auto, v.pages }) do x:Hide() end
    if edit then
        -- built top-down in a block whose height is known, then placed above the status line
        local blocks, hgt = {}, 0
        local function add(f, hh) blocks[#blocks + 1] = { f, hh }; hgt = hgt + hh end
        add("name", 22 * t)
        if not compact then add("note", 30 * t) end
        if v.info:IsShown() then v.info:SetWidth(w - 26); add("info", math.max(14 * t, math.min(v.info:GetStringHeight() or 0, 44 * t)) + 2 * t) end
        local shown = 0
        for _, b in ipairs(v.choice) do if b:IsShown() then shown = shown + 1 end end
        if shown > 0 then add("choices", 34 * t) end
        add("amount", 26 * t)
        local pw = v.price:Needs(22) + 10
        local used = 14 + (v.amount:GetStringWidth() or 42) + 10 + 46 * t + 8 + (v.each:GetStringWidth() or 26) + 10 + pw
        local timeOwn = used + 6 + 58 * t > w - 12
        if timeOwn then add("time", 26 * t) end
        if not compact then
            add("below", 24 * t)
            v.sum:SetWidth(w - 26)
            local sh = math.max(28 * t, math.min(v.sum:GetStringHeight() or 0, 70 * t)); v.sumH = sh
            add("sum", sh + 2 * t)
        end
        if v.craft:IsShown() then add("craft", 26 * t) end
        local ye = yb - hgt - 6 * t
        local maxTop = listTop + 2 * 30 * t                            -- always room for two items
        if ye < maxTop then ye = maxTop end
        v.line2:ClearAllPoints(); v.line2:SetPoint("TOPLEFT", 10, -ye + 3 * t); v.line2:SetPoint("TOPRIGHT", -10, -ye + 3 * t); v.line2:SetHeight(1)
        local yy = ye
        for _, bl in ipairs(blocks) do
            local k, hh = bl[1], bl[2]
            if k == "name" then
                v.skip:ClearAllPoints(); v.skip:SetPoint("TOPRIGHT", -12, -yy); v.skip:SetSize(44 * t, 18 * t)
                v.report:ClearAllPoints(); v.report:SetPoint("TOPRIGHT", -16 - 44 * t, -yy); v.report:SetSize(52 * t, 18 * t)
                at(v.name, 14, -yy, -(24 + 96 * t)); v.hover:ClearAllPoints(); v.hover:SetPoint("TOPLEFT", 12, -yy); v.hover:SetPoint("TOPRIGHT", -(24 + 96 * t), -yy); v.hover:SetHeight(20 * t)
            elseif k == "note" then at(v.note, 14, -yy, -12); v.note:SetHeight(28 * t)
            elseif k == "info" then at(v.info, 14, -yy, -12); v.info:SetHeight(hh - 2 * t)
            elseif k == "choices" then
                local cw, j = (w - 24 - (shown - 1) * 4) / shown, 0
                for _, b in ipairs(v.choice) do if b:IsShown() then at(b, 12 + j * (cw + 4), -yy); b:SetSize(cw, 30 * t); fitChoice(b); j = j + 1 end end
            elseif k == "amount" then
                at(v.amount, 14, -yy - 5 * t); v.qty:ClearAllPoints(); v.qty:SetPoint("LEFT", v.amount, "RIGHT", 10, 0); v.qty:SetSize(46 * t, 22)
                v.each:ClearAllPoints(); v.each:SetPoint("LEFT", v.qty, "RIGHT", 8, 0)
                v.price:ClearAllPoints(); v.price:SetPoint("LEFT", v.each, "RIGHT", 10, 0); v.price:SetSize(pw, 22)
                v.time:ClearAllPoints(); v.time:SetSize(58 * t, 22 * t)
                if not timeOwn then v.time:SetPoint("LEFT", v.price, "RIGHT", 6, 0) end
            elseif k == "time" then v.time:SetPoint("TOPLEFT", 14, -yy)
            elseif k == "below" then placeTick(v.below, 12, -yy, w - 26, t)
            elseif k == "sum" then at(v.sum, 14, -yy, -12); v.sum:SetHeight(hh - 2 * t)
            elseif k == "craft" then v.craft:ClearAllPoints(); v.craft:SetPoint("TOPLEFT", 12, -yy); v.craft:SetSize(math.min(140 * t, w - 24), 22 * t)
            end
            yy = yy + hh
        end
        yb = ye - 8 * t
    end
    -- the list
    local high = 30 * t
    SELL_ROWS = math.max(1, math.floor((yb - listTop) / high))
    local right = 42 * t + 4 + 46 * t + 4 + 18 * t
    for i = 1, SELL_ROWS do
        local r = v.row(i)
        at(r, 12, -listTop - (i - 1) * high, -22); r:SetHeight(high - 2)
        r.skipB:ClearAllPoints(); r.skipB:SetPoint("RIGHT", -2, 0); r.skipB:SetSize(18 * t, 18 * t)
        r.list:ClearAllPoints(); r.list:SetPoint("RIGHT", r.skipB, "LEFT", -4, 0); r.list:SetSize(46 * t, 20 * t)
        r.qty:ClearAllPoints(); r.qty:SetPoint("RIGHT", r.list, "LEFT", -6, 0); r.qty:SetSize(38 * t, 18 * t)
        r.edge:ClearAllPoints(); r.edge:SetPoint("TOPLEFT"); r.edge:SetPoint("BOTTOMLEFT"); r.edge:SetWidth(3)
        r.title:ClearAllPoints(); r.title:SetPoint("TOPLEFT", 6, -2); r.title:SetWidth(math.max(40, w - 40 - right - 6 - 110 * t))
        r.deal:ClearAllPoints(); r.deal:SetPoint("TOPRIGHT", -right - 8, -2); r.deal:SetWidth(108 * t)
        r.sub:ClearAllPoints(); r.sub:SetPoint("TOPLEFT", 6, -15 * t); r.sub:SetWidth(math.max(40, w - 40 - right - 10))
        r.hit:ClearAllPoints(); r.hit:SetPoint("TOPLEFT"); r.hit:SetPoint("BOTTOMRIGHT", -right - 6, 0)
    end
    for i = SELL_ROWS + 1, #v.rows do v.rows[i]:Hide() end
    v.scroll:ClearAllPoints(); v.scroll:SetPoint("TOPRIGHT", -2, -listTop); v.scroll:SetHeight(math.max(10, SELL_ROWS * high))
end

local function buildSide()
    local v, w = ns.Window("sell", "MarketTraderSideFrame", layoutSide)
    side, v.rows = v, {}
    w.busy = function() return v.qty:HasFocus() or v.price:HasFocus() end           -- don't fade while you type
    -- One item: name and tag, deposit and whether its price is checked; then amount @ price = total, what you paid and the profit
    -- each; an amount box, List (posts it now) and x (skips it this session). Click the name to open its choices.
    function v.row(i)
        local r = v.rows[i]
        if not r then
            r = CreateFrame("Frame", nil, v); v.rows[i] = r; r:EnableMouse(true)
            r.bg = r:CreateTexture(nil, "BACKGROUND"); r.bg:SetAllPoints()
            r.edge = r:CreateTexture(nil, "ARTWORK"); r.edge:Hide()
            r.title, r.deal, r.sub = text(r, "small"), text(r, "dim"), text(r, "dim")
            r.title:SetWordWrap(false); r.deal:SetWordWrap(false); r.sub:SetWordWrap(false); r.deal:SetJustifyH("RIGHT")
            r.tick = CreateFrame("CheckButton", nil, r, "UICheckButtonTemplate"); r.tick:Hide()           -- kept for its state; x does the skipping
            r.tick:SetScript("OnClick", function() if r.row then ns.SetSkip(r.row.id, not r.tick:GetChecked()); ns.Refresh() end end)
            r.hit = CreateFrame("Button", nil, r)                                -- the name and figures: click to open its choices
            r.hit:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight")
            r.hit:SetScript("OnClick", function() if r.row then ns.Prepare(r.row); if ns.sale then ns.sale.open = true end; layoutSide(v); ns.Refresh() end end)
            r.qty = CreateFrame("EditBox", nil, r, "InputBoxTemplate"); r.qty:SetAutoFocus(false); r.qty:SetNumeric(true); r.qty:SetMaxLetters(6); r.qty:SetFontObject(ns.Font.small)
            r.qty:SetScript("OnEscapePressed", function(e) e:ClearFocus() end); r.qty:SetScript("OnEnterPressed", function(e) e:ClearFocus() end)
            r.qty:SetScript("OnTextChanged", function(_, byHand) if byHand and r.row then ns.rowQty[r.row.id] = tonumber(r.qty:GetText() or ""); ns.RefreshSoon() end end)
            r.list = button(r, "List", function() if r.row then ns.ListRow(r.row, ns.rowQty[r.row.id]) end end)
            r.skipB = button(r, "x", function() if r.row then if r.row.skipped then ns.SetSkip(r.row.id, false) else ns.SetSkip(r.row.id, true) end; ns.Refresh() end end)
            local function tip()
                local x = r.row; if not x then return end
                local t = { x.deal or "", { x.why or "", .8, .8, .8 } }
                local pt = ns.PaidText(ns.PaidFor(x.id, math.max(1, x.qty > 0 and x.qty or x.have), x.who ~= nil))
                if pt then t[#t + 1] = { pt, 1, .82, .4 } end
                if x.invest then t[#t + 1] = { ns.TargetText(x.invest), 1, .82, .4 } end
                if x.craft then t[#t + 1] = { x.craft.text, .56, .82, .68 } end
                if x.state == 1 and not x.who then
                    if x.plan and x.plan.hours then t[#t + 1] = { ns.ListWhen(x.id, x.plan.hours), .56, .82, .68 } end
                    t[#t + 1] = { "Sells " .. ns.SellsWhen(x.id), .56, .82, .68 }
                end
                t[#t + 1] = { x.skipped and "Skipped this session: x brings it back." or "Click the name for its choices. List posts it now; x skips it this session.", .6, .6, .6 }
                ns.ShowTip(r, "ANCHOR_LEFT", x.name, t)
            end
            r.hit:SetScript("OnEnter", tip); r.hit:SetScript("OnLeave", function() GameTooltip:Hide() end)
            r:SetScript("OnEnter", tip); r:SetScript("OnLeave", function() GameTooltip:Hide() end)
        end
        return r
    end
    ns.rowQty = ns.rowQty or {}
    -- header, tabs, toggles and footer
    v.age = text(v, "dim"); v.age:SetWordWrap(false)
    v.scanAll = button(v, "Scan", function() if ns.atAuctionHouse then ns.CheckAllSoon(true); ns.RefreshSoon() else ns.Say("Open the auction house first.") end end)
    v.full = button(v, "Full window", function() ns.Open("main") end)
    v.tabs = {}
    for k, name in ipairs({ "Sell", "Buy", "Auctions" }) do
        v.tabs[k] = button(v, name, function() SIDE_TAB = name; layoutSide(v); ns.Refresh() end); v.tabs[k].tab = name
    end
    v.crafted = tickBox(v, "Crafted only", function(on) ns.DB.ui.craftedOnly = on or nil; sidePage = 1; ns.Refresh() end)
    v.hideLoss = tickBox(v, "Hide losses", function(on) ns.DB.ui.hideLosses = on or nil; sidePage = 1; ns.Refresh() end)
    v.invFirst = tickBox(v, "Investments first", function(on) ns.DB.ui.investFirst = on and true or false; if ns.Changed then ns.Changed() end; sidePage = 1; ns.Refresh() end)
    v.loss = text(v, "dim"); v.loss:SetWordWrap(false)
    v.depTotal = text(v, "dim"); v.depTotal:SetWordWrap(false)
    v.durAll = button(v, "", function()
        local cur = ns.DB.ui.sellHours
        ns.DB.ui.sellHours = cur == nil and 1 or cur < 3 and cur + 1 or nil
        if ns.sale and ns.sale.id and ns.DB.ui.sellHours then ns.sale.duration = ns.DB.ui.sellHours; if ns.sale.stage == "confirm" then ns.sale.stage = "ready" end end
        ns.Refresh()
    end)
    v.durAll:SetScript("OnEnter", function() ns.ShowTip(v.durAll, "ANCHOR_TOP", "Listing length", { "Auto picks the length that suits each item. Or click for 2, 8 or 24 hours for everything." }) end)
    v.durAll:SetScript("OnLeave", function() GameTooltip:Hide() end)
    v.line3 = v:CreateTexture(nil, "ARTWORK"); v.line3:Hide()
    -- Buy tab: the price check, for you. Auctions tab: your auctions here, undercut ones marked.
    v.paneBtnHost = CreateFrame("Frame", nil, v); v.paneBtnHost:Hide()
    v.buyPane = pricePane(v.paneBtnHost, false, v)
    v.buyPane.page.paneBtn:Hide()
    v.anote = text(v, "small")
    v.arows = {}
    function v.arow(i)
        local r = v.arows[i]
        if not r then
            r = CreateFrame("Button", nil, v); v.arows[i] = r
            r:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight")
            r.bg = r:CreateTexture(nil, "BACKGROUND"); r.bg:SetAllPoints()
            r.title, r.sub = text(r, "small"), text(r, "dim"); r.title:SetWordWrap(false); r.sub:SetWordWrap(false)
            r:SetScript("OnClick", function() ns.OpenTab("Auctions") end)
        end
        return r
    end
    v.h1, v.h2, v.h3 = text(v, "title"), text(v, "title"), text(v, "title")
    v.h1:SetText("Now listing"); v.h2:SetText("Your listing"); v.h3:SetText("Up next")
    v.line1, v.line2 = v:CreateTexture(nil, "ARTWORK"), v:CreateTexture(nil, "ARTWORK")
    v.line1:SetColorTexture(ns.Edge()); v.line2:SetColorTexture(ns.Edge())
    v.choice = {}
    for i = 1, 4 do
        local b = button(v, "", function() local c = ns.sale and ns.sale.choices and ns.sale.choices[i]; if c then ns.Choose(c.key) end end)
        b:SetScript("OnEnter", function()
            local c = ns.sale and ns.sale.choices and ns.sale.choices[i]; if not c then return end
            GameTooltip:SetOwner(b, "ANCHOR_TOP"); GameTooltip:SetText(c.label)
            GameTooltip:AddLine(("%s each for %d hours."):format(ns.Money(c.price), ns.LIST_HOURS[c.duration]), 1, 1, 1)
            if c.chance then GameTooltip:AddLine(("About %d%% chance it all sells before it ends."):format(math.floor(c.chance * 100 + .5)), 1, 1, 1) end
            GameTooltip:AddLine(("About %s back after the cut, deposit %s."):format(ns.Money(math.floor(c.back)), ns.Money(c.deposit)), 1, 1, 1)
            if c.profit then GameTooltip:AddLine(c.profit >= 0 and ("%s profit on what you paid."):format(ns.Money(math.floor(c.profit))) or ("|cffffb060Loses %s against what you paid.|r"):format(ns.Money(math.floor(-c.profit))), 1, 1, 1) end
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave", function() GameTooltip:Hide() end)
        b:Hide(); v.choice[i] = b
    end
    v.skip = button(v, "Skip", function() ns.SkipSale(); ns.Refresh() end)
    v.report = button(v, "Report", function() if ns.sale and ns.sale.id then ns.ShowReport(ns.sale.id) end end)
    v.report:SetScript("OnEnter", function() ns.ShowTip(v.report, "ANCHOR_BOTTOM", "Report", { "Opens a box with everything about this item: each purchase and sale, the letter it came from, how the price and break-even were worked out, and the last steps the addon took. Copy it and send it if something looks wrong. Character names only." }) end)
    v.report:SetScript("OnLeave", function() GameTooltip:Hide() end)
    v.craft = button(v, "Craft instead", function() ns.CraftInsteadSale(); ns.Refresh() end); v.craft:Hide()
    v.craft:SetScript("OnEnter", function()
        local c = ns.sale and ns.sale.craft; if not c then return end
        GameTooltip:SetOwner(v.craft, "ANCHOR_TOP"); GameTooltip:SetText("Craft instead")
        GameTooltip:AddLine(c.text, 1, 1, 1, true)
        GameTooltip:AddLine(("Adds %d %s to %s's list%s, and skips the %s for this session."):format(math.floor(c.makes + 1e-9), ns.GoodName(c.product), c.who or ns.char, c.who and c.who ~= ns.char and ", starting with sending the goods to " .. c.who or "", ns.sale.name), .8, .8, .8, true)
        GameTooltip:Show()
    end)
    v.craft:SetScript("OnLeave", function() GameTooltip:Hide() end)
    v.info = text(v, "small"); v.info:Hide()
    v.status = text(v, "small"); v.status:SetWordWrap(false)
    v.top = text(v, "small"); v.top:SetWordWrap(false)
    v.skipped = button(v, "", function() ns.Unskip(); ns.Refresh() end); v.skipped:Hide()
    v.prev = button(v, "Back", function() sidePage = sidePage - 1; ns.Refresh() end)
    v.next = button(v, "Next", function() sidePage = sidePage + 1; ns.Refresh() end)
    v.prev:Hide(); v.next:Hide()
    v.scroll = ns.ScrollBar(v, function(first) sidePage = first; ns.ScrollRefresh(true) end)
    -- Search and filters for Up next: where the goods are, which ones, and a name.
    local function whereOptions()
        local options, names = {}, {}
        for _, o in ipairs(ns.WHERE) do options[#options + 1] = o end
        for who in pairs(ns.Characters()) do if who ~= ns.char then names[#names + 1] = who end end
        table.sort(names); for _, who in ipairs(names) do options[#options + 1] = { "On " .. who, "char:" .. who } end
        return options
    end
    local function setWhere(x) ns.DB.ui.sellWhere, ns.DB.ui.sellWho, sidePage = x, nil, 1; ns.Refresh() end
    v.who = button(v, "", function() ns.Menu(v.who, whereOptions(), ns.SellWhere(), setWhere) end)
    v.show = button(v, "", function() ns.Menu(v.show, ns.SHOW, ns.DB.ui.sellShow, function(x) ns.DB.ui.sellShow, sidePage = x, 1; ns.Refresh() end) end)
    v.filter = button(v, "Filter", function()                                       -- compact: both menus in one
        local options = {}
        for _, o in ipairs(whereOptions()) do options[#options + 1] = { "Where: " .. o[1], "w:" .. (o[2] or "") } end
        for _, o in ipairs(ns.SHOW) do options[#options + 1] = { "Show: " .. o[1], "s:" .. (o[2] or "") } end
        ns.Menu(v.filter, options, nil, function(x)
            local kind, val = x:sub(1, 1), x:sub(3); if val == "" then val = nil end
            if kind == "w" then setWhere(val) else ns.DB.ui.sellShow, sidePage = val, 1; ns.Refresh() end
        end)
    end)
    v.search = editBox(v, function(words) ns.sellSearch, sidePage = words, 1; ns.Refresh() end)
    v.findLabel = text(v, "dim"); v.findLabel:SetText("Find")
    v.searchX = button(v, "x", function() ns.sellSearch, sidePage = nil, 1; v.search:SetText(""); v.search:ClearFocus(); ns.Refresh() end)
    v.pages, v.name, v.note, v.sum = text(v, "dim"), text(v, "big"), text(v, "small"), text(v, "dim")
    v.name:SetWordWrap(false)
    v.amount, v.each = text(v, "small"), text(v, "small"); v.amount:SetText("Amount"); v.each:SetText("Each")
    v.qty = editBox(v, function(words) ns.SlideTo(tonumber(words)); ns.ShowSum() end)
    v.price = moneyBox(v, function() ns.ShowSum() end)
    -- The slider runs from 1 to everything in your bags, and moves with the box.
    v.least, v.most = text(v, "dim"), text(v, "dim"); v.least:SetText("1")
    local d = CreateFrame("Slider", nil, v); v.slide = d
    local line = d:CreateTexture(nil, "BACKGROUND"); line:SetColorTexture(.35, .36, .39, 1); line:SetPoint("LEFT"); line:SetPoint("RIGHT"); line:SetHeight(3)
    d:SetOrientation("HORIZONTAL"); d:SetThumbTexture("Interface\\Buttons\\UI-SliderBar-Button-Horizontal"); d:EnableMouse(true)
    d:SetMinMaxValues(1, 1); d:SetValueStep(1); d:SetObeyStepOnDrag(true); d:SetValue(1)
    d:SetScript("OnValueChanged", function(_, n)
        if v.filling then return end
        v.qty:SetText(tostring(math.floor(n + .5))); ns.ShowSum()
    end)
    v.below = tickBox(v, "Post below the cheapest, however few there are", function(on)
        ns.DB.ui.below = on
        local s, n = ns.sale, tonumber(v.qty:GetText())
        if s and s.levels and n then s.qty = n end
        ns.Reprice(); ns.Refresh()
    end)
    v.time = button(v, "", function()
        local s = ns.sale; if not s or not s.id then return end
        s.duration = s.duration % 3 + 1
        if s.stage == "confirm" then s.stage = "ready" end
        ns.ShowSale()
    end)
    v.post = button(v, "List Next", function()                                       -- one click, one auction: the item ready, or the next ticked one
        local s = ns.sale
        if s and (s.stage == "ready" or s.stage == "confirm") then return ns.Post(v.qty:GetText(), v.price:GetText()) end
        ns.sale = nil; ns.PrepareNext(nil, true)
        s = ns.sale
        if s and s.stage == "ready" then ns.Post(v.qty:GetText(), v.price:GetText()) end         -- its price was checked a moment ago: posts now
    end)
    v.auto = button(v, "Settings", function() ns.OpenSettings() end)
    v.compact = button(v, "Compact", function() ns.DB.ui.compactSell = not ns.DB.ui.compactSell; layoutSide(v); ns.Refresh() end)
    v.sellOnly = { v.top, v.loss, v.search, v.findLabel, v.status, v.post, v.durAll, v.depTotal }
    -- Compact: hover the item for the advice, what you paid, the choices and what you'd get back.
    v.hover = CreateFrame("Frame", nil, v); v.hover:EnableMouse(true)
    v.hover:SetScript("OnEnter", function()
        local s = ns.sale
        if not (s and s.id) then return end
        local t = { v.note:GetText() or "", v.info:GetText() or "", v.sum:GetText() or "" }
        for _, c in ipairs(s.choices or {}) do t[#t + 1] = { ("%s: %s each, %dh%s"):format(c.label, ns.Money(c.price), ns.LIST_HOURS[c.duration], c.chance and (", %d%%"):format(math.floor(c.chance * 100 + .5)) or ""), .8, .8, .8 } end
        ns.ShowTip(v.hover, "ANCHOR_LEFT", s.name, t)
    end)
    v.hover:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

-- 104. A row's List button: post that item now, with prices checked in the last 2 minutes; otherwise it's checked first and
-- the button says List again when it's ready. The game may ask to confirm a price: then the same button says Confirm.
function ns.ListRow(row, qty)
    local s = ns.sale
    if not (s and s.id == row.id and (s.stage == "ready" or s.stage == "confirm")) then
        if qty then ns.rowQty[row.id] = qty end
        ns.Prepare(row, true)
        s = ns.sale
        if not (s and s.id == row.id and s.stage == "ready") then return ns.Refresh() end
    end
    ns.Post(tostring(qty or tonumber(side.qty:GetText() or "") or s.qty), side.price:GetText())
end

-- Opens with the auction house, unless you left it collapsed: then only its tab appears.
function ns.OpenSide() sidePage = 1; ns.Open("sell") end
function ns.AutoSide()
    ns.ScanButtons()
    if ns.OverdueReminder then pcall(ns.OverdueReminder) end
    if ns.IsCollapsed("sell") then ns.Tabs() elseif ns.DB.dock ~= false or ns.IsOpen("sell") then ns.OpenSide() end
end
function ns.CloseSide()
    if ns.IsCollapsed("sell") then ns.Tabs() else ns.Close("sell") end
end
function ns.SideOpen() return ns.IsOpen("sell") end
function ns.OpenSettings() tab, page = "Settings", 1; ns.Open("main") end

local function toList(list)
    local n = 0
    for _, x in ipairs(list or ns.SellList()) do if x.ticked then n = n + 1 end end
    return n
end

local VENDOR_STATE = 6
local QUALITY = { [0] = "9d9d9d", "ffffff", "1eff00", "0070dd", "a335ee", "ff8000" }
local function nameColour(id) local q = select(3, C_Item.GetItemInfo(id)); return QUALITY[q or 1] or "ffffff" end
local function sellRows()
    local all, list = ns.SellList(true), {}
    local losses = 0
    for _, x in ipairs(all) do
        local loss = (x.paid and x.price > 0 and x.price < ns.BreakEven(x.paid)) or x.state == VENDOR_STATE
        if loss and not x.who then losses = losses + 1 end
        local made = ns.MadeCost(x.id) ~= nil
        if ns.SellFilter(x) and not (ns.DB.ui.hideLosses and loss) and not (ns.DB.ui.craftedOnly and not made) then list[#list + 1] = x end
    end
    return all, list, losses
end
local function drawAuctions(v)
    local list = {}
    for _, x in ipairs(ns.Auctions()) do if x.who == ns.char then list[#list + 1] = x end end
    local under = 0
    for _, x in ipairs(list) do if x.under then under = under + 1 end end
    v.anote:SetText(#list == 0 and "No auctions seen on this character. Open the game's Auctions tab once." or ("%d up · |cffffb060%d undercut|r. Click one for the Auctions page, to cancel or relist."):format(#list, under))
    for i = 1, v.arowsShown or 0 do
        local r, x = v.arow(i), list[i]
        r:SetShown(x ~= nil)
        if x then
            r.bg:SetColorTexture(1, 1, 1, i % 2 == 0 and ns.StripeAlpha() or 0)
            r.title:SetText(("|cff%s%s|r"):format(nameColour(x.id), x.name) .. (x.under and "  |cffffb060undercut|r" or "  |cff8fd0aecheapest|r"))
            r.sub:SetText(("%d @ %s = %s%s"):format(x.qty, ns.Money(x.price), ns.Money(x.qty * x.price), x.base and x.under and (" · others %s"):format(ns.Money(x.base)) or ""))
        end
    end
end
local function drawSide()
    local v = side
    for _, b in ipairs(v.tabs) do if b.tab == SIDE_TAB then b.face:SetColorTexture(ns.Face()) else b.face:SetColorTexture(.24, .25, .27, .95) end end
    local from = ns.PricesFrom()
    local old = from > 0 and math.floor((ns.now() - from) / 3600) or nil
    ns.Title(v, "Sell" .. (not old and ": no prices loaded" or old >= 3 and ("  |cffffb060prices are %d hours old|r"):format(old) or ""))
    if SIDE_TAB == "Buy" then v.buyPane.draw(); return end
    if SIDE_TAB == "Auctions" then drawAuctions(v); return end
    local all, list, losses = sellRows()
    if ns.atAuctionHouse and not ns.scrolling then pcall(ns.CheckAllSoon) end
    local where = ns.SellWhere()
    if where and where:find("^char:") and not ns.Characters()[where:sub(6)] then ns.DB.ui.sellWhere, ns.DB.ui.sellWho = nil, nil; where = nil end
    local pinned = 0
    for _, x in ipairs(list) do if x.pin then pinned = pinned + 1 end end
    if pinned > 0 and ns.DB.ui.investFirst ~= false then                -- 94: headings for the pinned group and the rest
        table.insert(list, 1, { heading = "Investments to list now" })
        if #list > pinned + 1 then table.insert(list, pinned + 2, { heading = "Everything else" }) end
    end
    local wname = "Everywhere"
    for _, o in ipairs(ns.WHERE) do if o[2] and o[2] == where then wname = o[1] end end
    if where and where:find("^char:") then wname = "On " .. where:sub(6) end
    local sname = "Everything"
    for _, o in ipairs(ns.SHOW) do if o[2] and o[2] == ns.DB.ui.sellShow then sname = o[1] end end
    v.who:SetText("Where: " .. wname); v.show:SetText("Show: " .. sname)
    local searching = ns.sellSearch and ns.sellSearch:find("%S")
    v.searchX:SetShown(searching and true or false)
    v.filter:SetText((where or ns.DB.ui.sellShow) and "Filter (on)" or "Filter")
    v.crafted:SetChecked(ns.DB.ui.craftedOnly and true or false); v.hideLoss:SetChecked(ns.DB.ui.hideLosses and true or false); v.invFirst:SetChecked(ns.DB.ui.investFirst ~= false)
    local ready, gets, deposit, checked, newest = 0, 0, 0, 0, nil
    for _, x in ipairs(list) do
        if x.ticked then
            local q = ns.rowQty[x.id] or x.qty
            ready, gets = ready + 1, gets + q * x.price * (1 - (MarketTrader_Data.cut or 5) / 100)
            deposit = deposit + ns.DepositEach(x.id, ns.DB.ui.sellHours or (x.plan and x.plan.duration) or 2) * q
            local at = ns.LiveAt(x.id)
            if at and ns.now() - at < 900 then checked = checked + 1; newest = math.max(newest or 0, at) end
        end
    end
    v.top:SetText(("|cffffd100Ready to sell: %d|r   %s"):format(ready, ready > 0 and "|cff8fd0ae" .. ns.Money(math.floor(gets)) .. "|r after the cut" or ""))
    v.age:SetText(ready == 0 and "Nothing ticked to list." or ("%d of %d prices checked%s"):format(checked, ready, newest and (", newest " .. ns.AgeText(newest)) or (ns.atAuctionHouse and ", checking..." or ": open the auction house")))
    local skipped = ns.SkipCount()
    local heads = 0
    for _, x in ipairs(list) do if x.heading then heads = heads + 1 end end
    local filtered = #list - heads < #all and ns.SellFilterText() ~= ""
    local filterLine = #list == 0 and (filtered and ("Nothing matches: %s. %d in all."):format(ns.SellFilterText(), #all) or "Nothing in your bags to list.")
        or filtered and ("%d of %d shown, %s."):format(#list - heads, #all, ns.SellFilterText()) or ""
    v.pages:SetText(filterLine)
    local bits = {}
    if losses > 0 then bits[#bits + 1] = ("|cffff7060At a loss: %d|r%s"):format(losses, ns.DB.ui.hideLosses and " (hidden)" or "") end
    if filterLine ~= "" then bits[#bits + 1] = "|cffaaaaaa" .. filterLine .. "|r" end
    v.loss:SetText(table.concat(bits, "  "))
    v.skipped:SetText(("%d skipped: bring back"):format(skipped))
    if v.skipped:IsShown() ~= (skipped > 0) then v.skipped:SetShown(skipped > 0); layoutSide(v) end
    v.durAll:SetText(ns.DB.ui.sellHours and HOURS[ns.DB.ui.sellHours] or "Auto")
    v.depTotal:SetText(deposit > 0 and "Deposits " .. ns.Money(deposit) or "")
    sidePage = math.min(math.max(1, sidePage), math.max(1, #list - SELL_ROWS + 1)); v.scroll.set(sidePage, #list, SELL_ROWS)
    local s = ns.sale
    local cut = 1 - (MarketTrader_Data.cut or 5) / 100
    for i = 1, SELL_ROWS do
        local r = v.row(i)
        local x = list[sidePage - 1 + i]
        r.row = x and not x.heading and x or nil; r:SetShown(x ~= nil)
        r.edge:Hide()
        if x and x.heading then
            r.bg:SetColorTexture(0, 0, 0, 0); r.qty:Hide(); r.list:Hide(); r.skipB:Hide()
            r.title:SetText("|cffffd100" .. x.heading .. "|r"); r.deal:SetText(""); r.sub:SetText("")
        elseif x then
            local picked = s and s.id == x.id and not x.who
            local can = x.state == 1 and not x.who and not x.bank and x.qty > 0
            local q = ns.rowQty[x.id] or x.qty
            local paid = x.paid or (ns.MadeCost(x.id))
            local made = not x.paid and paid ~= nil
            local each = paid and x.price > 0 and x.price * cut - paid
            local state = x.skipped and nil or (each and each < 0 or x.state == VENDOR_STATE) and "bad" or x.pin == 1 and "warn" or can and "good" or nil
            if picked then local cr, cg, cb = ns.Face(); r.bg:SetColorTexture(cr, cg, cb, .45)
            elseif x.skipped then r.bg:SetColorTexture(.5, .5, .5, .10)
            else r.bg:SetColorTexture(1, 1, 1, (sidePage + i) % 2 == 0 and ns.StripeAlpha() or .015) end
            local tint = state == "good" and { .35, .85, .55 } or state == "warn" and { 1, .72, .25 } or state == "bad" and { 1, .35, .3 }
            if tint then r.edge:SetColorTexture(tint[1], tint[2], tint[3], .9); r.edge:Show() end
            r.tick:SetChecked(x.ticked and true or false)
            local held = x.invest and x.invest.days and ("held %dd"):format(x.invest.days)
            local tag = x.pin and x.tag and (held and x.tag .. " · " .. held or x.tag) or held
            r.title:SetText(((x.skipped or x.away) and "|cff888888" or "|cff" .. nameColour(x.id)) .. x.name .. "|r"
                .. (x.who and not x.away and (" |cffaaaaaa(%s)|r"):format(x.who == ns.char and "your " .. (x.where or "mail") or "on " .. x.who) or "")
                .. (tag and (" |cff%s%s|r"):format(x.away and "888888" or (x.pin == 1 or x.invest and x.invest.late) and "ffb060" or "8fd0ae", tag) or "")
                .. (x.craft and not x.skipped and (" |cff8fd0aecraft: +%s%s|r"):format(ns.Money(math.floor(x.craft.gain)), x.craft.state == "unread" and "?" or "") or ""))
            x.deal = (x.who and "Good to sell, " .. (x.who == ns.char and "in your mailbox" or "on " .. x.who) or ns.STATE[x.state]) .. ((x.state == 1 or x.state == 2 or x.who) and (": %d%s"):format(x.qty, x.price > 0 and " at about " .. ns.Money(x.price) or "") or "")
            local live = ns.LiveAt(x.id) and ns.now() - ns.LiveAt(x.id) < 900
            r.deal:SetText(x.skipped and "|cff888888skipped|r" or x.away and "|cff888888" .. (x.bank and "in your bank" or x.who == ns.char and "in your mailbox" or "on " .. (x.who or "?")) .. "|r"
                or can and ((live and "|cff8fd0aechecked|r" or ns.Checking(x.id) and "|cffaaaaaachecking...|r" or "|cffaaaaaalast update|r") .. (" |cffaaaaaadep %s|r"):format(ns.Money(ns.DepositEach(x.id, ns.DB.ui.sellHours or 2) * q)))
                or "|cff" .. TINT[x.state] .. (x.who and (x.who == ns.char and "in your post" or "on " .. x.who) or ns.STATE[x.state]) .. "|r")
            -- 109: what you paid, beside the price
            local fig = x.price > 0 and q > 0 and ("%d @ %s = %s"):format(q, ns.Money(x.price), ns.Money(q * x.price)) or ("x%d%s"):format(x.have, x.listed > 0 and ", " .. x.listed .. " up" or "")
            local paidText = paid and (" · %s %s"):format(made and "made" or "paid", ns.Money(math.floor(paid + .5))) or (x.price > 0 and " · paid –" or "")
            local eachText = each and (" · %s each"):format(ns.Signed(each)) or ""
            r.sub:SetText("|cffbbbbbb" .. fig .. paidText .. "|r" .. eachText)
            r.qty:SetShown(can and not x.skipped and true or false); r.list:SetShown(can and not x.skipped and true or false); r.skipB:SetShown(not x.away and not x.heading and true or false)
            if can and not r.qty:HasFocus() then r.qty:SetText(tostring(q)) end
            r.list:SetText(picked and s.stage == "confirm" and "Confirm" or "List")
            r.list:SetEnabled(ns.atAuctionHouse and not (s and s.stage == "posting") or false)
            r.skipB:SetText(x.skipped and "+" or "x")
        end
    end
    ns.ShowSale()
end

function ns.SlideTo(n)
    local s = ns.sale
    if not n or not s or not s.have then return end
    local v = side
    v.filling = true
    v.slide:SetMinMaxValues(1, math.max(1, s.have)); v.slide:SetValue(math.max(1, math.min(n, s.have)))
    v.filling = false
end

function ns.ShowSum()
    local v, s = side, ns.sale
    if not s or not s.id then return end
    local qty, price = tonumber(v.qty:GetText()), ns.ParseMoney(v.price:GetText())
    local back = qty and price and qty * price * (1 - (MarketTrader_Data.cut or 5) / 100)
    local text = back and ("You get %s if it all sells. Deposit: %s, returned when it sells."):format(ns.Money(back), ns.Money(ns.Deposit(qty))) or "Type an amount, and a price in the gold, silver and copper boxes."
    -- 91: what exactly these goods cost, oldest first.
    local pf = qty and qty > 0 and ns.PaidFor(s.id, qty)
    local paidLine = pf and ns.PaidText(pf)
    if pf and pf.covered > 0 then s.paid = pf.each end
    local cost = back and (pf and pf.covered > 0 and pf.each * qty or s.paid and s.paid * qty)
    if paidLine then text = paidLine .. (" Break-even %s each."):format(ns.Money(ns.BreakEven(pf.each))) .. "\n" .. text
    elseif s.paid and back then text = ("Made for %s each. Break-even %s each."):format(ns.Money(math.floor(s.paid + .5)), ns.Money(ns.BreakEven(s.paid))) .. "\n" .. text end
    if cost and cost > 0 then
        local p = back - cost
        text = text .. "\n" .. (p >= 0 and ("|cff8fd0aeProfit +%s (+%d%%) on what you paid, after the cut.|r"):format(ns.Money(math.floor(p)), math.floor(p / cost * 100 + .5))
            or ("|cffffb060Loses %s (%d%%) against what you paid.|r"):format(ns.Money(math.floor(-p)), math.floor(-p / cost * 100 + .5)))
    end
    local over = qty and ns.OverListed(s.id, qty, ns.LIST_HOURS[s.duration] or 24)
    if over then text = text .. "\n|cffffb060" .. over .. "|r" end
    v.sum:SetText(text)
    local sh = math.max(28 * ns.TextScale(), math.min(v.sum:GetStringHeight() or 0, 70 * ns.TextScale()))
    if v.sumH and math.abs(sh - v.sumH) > 2 and v.barHeight then layoutSide(v) end
end

-- Shows the prepared listing. The Post button wakes a second after a new item appears, so a double click can't post it.
function ns.ShowSale()
    if not side then return end
    local v, s = side, ns.sale
    local id = s and s.id
    v.note:SetText(s and s.note or "It sets the price, amount and listing time. Nothing is listed until you click Post.")
    local info = {}
    if id and s.invest then info[#info + 1] = ns.TargetText(s.invest) end
    if id and s.craft and s.stage ~= "posting" then info[#info + 1] = "|cff8fd0ae" .. s.craft.text .. "|r" end
    local infoText = table.concat(info, "\n")
    local st = ns.postStatus
    v.status:SetText(st and ("|cff%s%s|r"):format(st.tone == "good" and "8fd0ae" or st.tone == "busy" and "aaaaaa" or "ffb060", st.text)
        or s and s.note and (s.stage == "idle" or not s.open) and "|cffaaaaaa" .. s.note:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):sub(1, 160) .. "|r" or "")
    local editNow = sideEditor(v) and true or false
    if v.editShown ~= editNow and v.barHeight then v.editShown = editNow; layoutSide(v) end
    local craftOn = id and s.craft and (s.stage == "ready" or s.stage == "confirm") and true or false
    local relay = v.info:IsShown() ~= (#info > 0 and not ns.DB.ui.compactSell) or v.craft:IsShown() ~= craftOn or (#info > 0 and v.info:GetText() ~= infoText)
    v.info:SetText(infoText); v.info:SetShown(#info > 0 and not ns.DB.ui.compactSell); v.craft:SetShown(craftOn)
    if relay and v.barHeight then layoutSide(v) end
    v.time:SetText(HOURS[id and s.duration or 2])
    local live = id and (s.stage == "ready" or s.stage == "confirm")
    if live then
        if s.fresh then s.fresh = nil; v.qty:SetText(tostring(s.qty)); v.price:SetStep(ns.PriceStep()); v.price:SetText(s.price); ns.SlideTo(s.qty); v.most:SetText(tostring(s.have)) end   -- keep anything you typed
        ns.ShowSum()
    else
        v.sum:SetText("")
        if not (s and s.stage == "posting") then v.qty:SetText(""); v.price:SetText("") end      -- never the last item's figures
    end
    v.name:SetText(id and (s.stage == "checking" and "|cffaaaaaaChecking|r " .. s.name .. "..." or s.name .. "  |cffaaaaaa" .. (s.have or 0) .. " in your bags|r") or "Click an item to prepare it")
    local choices = live and s.choices or {}
    local count = #choices > 1 and #choices or 0
    local changed = false
    for i, b in ipairs(v.choice) do
        local c = i <= count and choices[i]
        if b:IsShown() ~= (c and true or false) then changed = true end
        b:SetShown(c and not ns.DB.ui.compactSell and sideEditor(v) and true or false)
        if c then
            b.forms = { ("%s\n|cffaaaaaa%s, %dh%s|r"):format(c.label, ns.Money(c.price), ns.LIST_HOURS[c.duration], c.chance and (", %d%%"):format(math.floor(c.chance * 100 + .5)) or ""),
                ("%s\n|cffaaaaaa%s%s|r"):format(c.label, ns.Money(c.price), c.chance and (", %d%%"):format(math.floor(c.chance * 100 + .5)) or ""),
                ("%s\n|cffaaaaaa%s|r"):format(c.label, ns.Money(c.price)), ("%s\n|cffaaaaaa%s|r"):format(c.label:match("^%S+"), ns.Money(c.price)) }
            fitChoice(b)
            b.face:SetColorTexture(.24, .25, .27, .95)
            if s.pick == c.key then b.face:SetColorTexture(ns.Face()) end
        end
    end
    if changed and v.barHeight then layoutSide(v) end
    v.skip:SetEnabled(id ~= nil and s.stage ~= "posting")
    v.report:SetEnabled(id ~= nil)
    for _, x in ipairs({ v.slide, v.least, v.most }) do x:Hide() end
    v.below:SetChecked(ns.DB.ui.below)
    local left = 0
    if not live then for _, x in ipairs(ns.SellList()) do if x.ticked and not x.bank then left = left + 1 end end end
    local ticked = 0
    for _, x in ipairs(ns.SellList()) do if x.ticked and not x.bank then ticked = ticked + 1 end end
    v.post:SetText(s and s.stage == "confirm" and "Confirm" or ticked > 0 and ("List Next (%d left)"):format(ticked) or "List Next")
    if live and s.wake then
        s.wake, s.armed = nil, false
        C_Timer.After(1, function() s.armed = true; if ns.sale == s then ns.ShowSale() end end)
    end
    v.post:SetEnabled((live and s.armed) or (not live and left > 0 and ns.atAuctionHouse and not (s and (s.stage == "checking" or s.stage == "posting"))) or false)
end

-- What to do about one of your auctions, using the same rule that sets prices.
local function auctionAdvice(x)
    if not x.base then return "No market price for this one. A scan may find it." end
    if not x.under then
        return x.skip > 0 and x.now > 0 and x.now < x.price and ("|cff8fd0aeLeave it|r: the %d cheaper %s be gone soon."):format(x.skip, x.skip == 1 and "one should" or "ones should") or "|cff8fd0aeCheapest|r, as of the last price update."
    end
    local d, paid = ns.Item(x.id), ns.PaidEach(x.id, x.qty, true)
    local why = ("|cffffb060Undercut|r: others are at %s. "):format(ns.Money(x.base))
    if paid and x.relist < ns.BreakEven(paid) then return why .. "Leave it: relisting would lose money." end
    if x.wait or d and d.usual > 0 and x.base <= d.usual * .9 then return why .. ("Hold: that is %d%% under usual."):format(math.floor((1 - x.base / d.usual) * 100 + .5)) end
    return why .. (ns.CancelText(x, true) or ("Relist at %s to sell soon."):format(ns.Money(x.relist)))
end
ns.AuctionAdvice = auctionAdvice

local TONE = { auction = "7fb8ff", vendor = "ffd100", craft = "c9a0ff", have = "8fd0ae", none = "ffb060" }
local function drawStock()
    local p, words = win.Stock, win.Stock.find:GetText() or ""
    local list, total = keep("stock", function() return ns.StockList(words) end)
    local off = span(p, #list, STOCK_ROWS)
    p.note:SetText(#list == 0 and (words ~= "" and "Nobody holds anything called that." or "Nothing seen yet. Log in on each character once, and open its bank.")
        or ("%d %s held, worth about %s at today's cheapest prices."):format(#list, #list == 1 and "item" or "items", ns.Money(total)))
    for i = 1, STOCK_ROWS do
        local r, x = p.row(i), list[off + i]
        r:SetShown(x ~= nil); r.check:Hide()
        if x then
            local who = {}
            for k, h in ipairs(ns.Holders(x.id)) do who[k] = h[1] .. ": " .. h[3] end
            r.title:SetText(x.name .. "  |cffaaaaaax" .. x.total .. "|r"); r.deal:SetText(x.worth > 0 and "Worth about " .. ns.Money(x.worth) or "No market price")
            r.why:SetText(table.concat(who, ". ") .. ".")
        end
    end
end

local function drawShop()
    local p, S = win.Shopping, ns.DB.shop
    p.table = p.aim and p.ttable or p.watchTable
    if p.fit then SHOP_ROWS = fitList(p, unpack(p.fit)) end                                   -- the top changes with the view
    local count = ns.WatchCount()
    p.watching:SetText("Cheap ingredients" .. (count > 0 and " (" .. count .. ")" or ""))
    local aims = keep("aims", ns.TargetRows)
    p.aiming:SetText("Price targets" .. (#aims > 0 and " (" .. #aims .. ")" or ""))
    for b, on in pairs({ [p.shop] = not p.watch and not p.aim, [p.watching] = p.watch, [p.aiming] = p.aim }) do if on then b.face:SetColorTexture(ns.Face()) else b.face:SetColorTexture(.24, .25, .27, .95) end end
    if p.aim then
        local off = span(p, #aims, SHOP_ROWS)
        local hit = 0; for _, x in ipairs(aims) do if x.hit then hit = hit + 1 end end
        p.note:SetText(said or #aims == 0 and "No price targets yet. Type an item and the price you'd pay, then Set. Or in chat: /mkt target Black Lotus 7g" or
            ("%d of %d at or under target%s. You're told in chat and by a red mark on the icon when one gets there."):format(hit, #aims, hit > 0 and ", shown first" or ""))
        p.ttable.fill(aims, off)
        return
    end
    p.watchOne:SetText(S.id and ns.Watched(S.id) and "Stop watching" or "Watch"); p.watchOne:SetEnabled(S.id ~= nil and not p.typed)
    if p.watch then
        local list = keep("watch", ns.WatchRows)
        local off = span(p, #list, SHOP_ROWS)
        local cheap = 0; for _, x in ipairs(list) do if x.alert then cheap = cheap + 1 end end
        p.note:SetText(said or #list == 0 and "Nothing watched yet. Type a craft above, press Watch on any craft under Crafting, or type /mkt watch Major Healing Potion." or
            ("%d of %d with ingredients %d%%+ under usual. Hover for when they're cheapest."):format(cheap, #list, ns.WATCH_LOW))
        p.table.fill(list, off)
        return
    end
    local plan = keep("plan", function() return not p.typed and S.id and ns.ShopPlan(S.id, S.n or 1, S.full) end)
    if not p.make:HasFocus() then p.make:SetText(tostring(S.n or 1)) end
    if plan and not p.find:HasFocus() then p.find:SetText(ns.GoodName(S.id)) end
    p.full:SetChecked(S.full)
    local list = keep("shop", function() return plan and plan.rows or ns.ShopFind(p.typed) end)
    local off = span(p, #list, SHOP_ROWS)
    if plan then
        local d, t = ns.Item(S.id), {}
        if plan.auction > 0 then t[#t + 1] = ns.Money(plan.auction) .. " auction house" end
        if plan.vendor > 0 then t[#t + 1] = ns.Money(plan.vendor) .. " vendor" end
        local line = plan.total > 0 and ("%s%s to buy%s."):format(plan.rough and "About " or "", ns.Money(plan.total), #t > 1 and " (" .. table.concat(t, ", ") .. ")" or "") or plan.short == 0 and "You have everything." or ""
        if plan.short > 0 then line = line .. (" %d %s be bought in full right now."):format(plan.short, plan.short == 1 and "thing can't" or "things can't") end
        if plan.makes ~= (S.n or 1) then line = line .. (" One go makes several, so you get %d."):format(plan.makes) end
        if d and d.min > 0 then line = line .. (" %d sell for about %s after the cut."):format(plan.makes, ns.Money((d.usual > 0 and math.min(d.min, d.usual) or d.min) * plan.makes * (1 - (MarketTrader_Data.cut or 5) / 100))) end
        p.note:SetText(said and said:find("^Checking") and said or (said and said .. " " or "") .. line)
    else p.note:SetText(said or #list == 0 and "No craft is called that." or (MarketTrader_Data.recipes and "Pick what you want to make. Your own recipes come first." or "Run \"Update prices\" to load the recipes.")) end
    for i = 1, SHOP_ROWS do
        local r, x = p.row(i), list[off + i]
        r:SetShown(x ~= nil); r.pick, r.name = nil, nil
        if x and plan then
            r.name = x.name
            r.title:SetText(("%s  |cffaaaaaax%d|r"):format(x.name, x.buy > 0 and x.buy or x.need))
            r.deal:SetText("|cff" .. TONE[x.how] .. ns.GET[x.how] .. "|r" .. (x.cost > 0 and x.how ~= "craft" and (": %s%s"):format(x.rough and "about " or "", ns.Money(x.cost)) or ""))
            local why = {}
            if x.whose then why[#why + 1] = "For the " .. x.whose .. "." end
            if x.how == "auction" then why[#why + 1] = ns.num(x.short) > 0 and ("Only %d of these are for sale."):format(x.buy - x.short) or ("Pay up to %s each."):format(ns.Money(x.top)) end
            if x.route then why[#why + 1] = ("Bought ready-made: making it would use goods worth %s you could sell%s."):format(ns.Money(math.floor(x.route.held)), ns.TimeValue() > 0 and (" and %d min of your time"):format(math.max(1, math.floor(x.route.secs / 60 + .5))) or "") end
            if x.how == "vendor" then why[#why + 1] = ("%s each%s."):format(ns.Money(x.cost / x.buy), x.real and "" or ", from the price list: open the vendor to confirm") end
            if x.how == "craft" then why[#why + 1] = x.saves and x.saves >= 1 and ("Cheaper by %s. Its parts are on this list."):format(ns.Money(x.saves)) or "Its parts are on this list." end
            if x.how == "none" then why[#why + 1] = "Nobody is selling it, as of the last price update." end
            if x.take > 0 then
                local who, way = {}, ns.OnTheWay(x.id)
                for k, h in ipairs(ns.Holders(x.id, true)) do if k <= 3 then who[k] = h[1] .. " " .. h[2] end end
                if way > 0 then who[#who + 1] = way .. " in the post" end
                why[#why + 1] = ("Uses %d you hold (%s)."):format(x.take, table.concat(who, ", "))
            end
            if x.how == "auction" and ns.Watched(S.id) then why[#why + 1] = ns.CheapText(x.id) end
            r.why:SetText(table.concat(why, " "))
            r.check:SetText("Search"); r.check:SetShown(x.how == "auction" or x.how == "none")
        elseif x then
            r.pick = x.id
            r.title:SetText(x.name)
            r.deal:SetText(profession(x.prof) .. (x.skill > 0 and " " .. x.skill or "") .. (x.pays and "  |cff8fd0aePays right now|r" or ""))
            r.why:SetText(x.state == "known" and x.who .. " knows this." or x.state == "unread" and ("Open %s's %s window to check the recipe."):format(x.who, profession(x.prof)) or x.state == "learn" and x.who .. " can learn this."
                or x.state == "skill" and ("Needs skill %d, %s has %d."):format(x.skill, x.who, x.has) or "None of your characters have this profession.")
            r.check:SetText("Pick"); r.check:Show()
        end
    end
end

local function drawTrades()
    local p, F = win.Trades, ns.DB.trade
    local list, all, kinds = keep("trades", function() return tradeRows(F) end)
    local off = span(p, #list, TRADE_ROWS)
    for key, b in pairs(p.boxes) do if not b:HasFocus() then b:SetText(F[key] or "") end end
    local sortName = "Best expected profit a day"
    for _, o in ipairs(ns.SORTS) do if o[2] == (F.sort or "expDay") then sortName = o[1] end end
    p.sort:SetText("Sort: " .. sortName)
    p.kind:SetText("Kind: " .. (F.kind and (LABEL[F.kind] or profession(F.kind)) or "every kind"))
    p.hold:SetText("Hold for: " .. (F.hold and (F.hold == 1 and "up to a day" or F.hold == 3 and "up to 3 days" or "up to a week") or "any length"))
    p.chance:SetText("Chance: " .. (F.chance and F.chance .. "% or more" or "any"))
    local play = ns.PlayText()
    p.play:SetText("My playtimes: " .. (play == "Playtimes not set" and "not set. Set them..." or play:sub(1, 1):lower() .. play:sub(2)))
    p.recipes:SetText("Crafts: any recipe")
    for _, o in ipairs(RECIPES) do if o[2] == ns.DB.ui.recipes then p.recipes:SetText("Crafts: " .. o[1]:sub(1, 1):lower() .. o[1]:sub(2)) end end
    p.fits:SetChecked(F.fits and true or false)
    local tonight = 0; for _, x in ipairs(list) do if x.tonight then tonight = tonight + 1 end end
    p.note:SetText(said or not MarketTrader_Data.timed and "Run \"Update prices\" to load these." or #list == 0 and (all > 0 and ("Your filters hide all %d. Press Reset filters to see them."):format(all) or "Nothing good enough right now. Look again after the next update.")
        or ("%s · %s first · %s = top 3%s%s"):format(#list < all and ("%d of %d trades"):format(#list, all) or ("%d trades"):format(#list), sortName:lower(), ns.STAR, tonight > 0 and (" · |cff8fd0ae%d overnight|r"):format(tonight) or "",
            ns.Paused() > 0 and (" · |cffffb060%d paused for Blizzard news|r"):format((ns.Paused())) or ""))
    p.pausedHover:SetShown(ns.Paused() > 0)
    p.table.fill(list, off)
end

local CRAFTED = { [1] = { 88, 66, 84 }, [3] = { 112, 78, 97 }, [7] = { 49, 43, 46 } }
-- 100. Over a Craft button whose profession window is shut: a game button that casts the profession, which opens the
-- window; the craft follows when it's ready. Never changed in combat (the game doesn't allow it).
local function profOverlay(r, step, p)
    local want = step and step.kind == "craft" and step.job and not ns.ProfOpen(step.job.prof)
    if InCombatLockdown and InCombatLockdown() then return end
    if want and not r.prof then
        local b = CreateFrame("Button", nil, r, "SecureActionButtonTemplate")
        b:RegisterForClicks("AnyUp", "AnyDown"); b:SetAttribute("type", "spell")
        if r.check.GetFrameLevel and b.SetFrameLevel then b:SetFrameLevel((r.check:GetFrameLevel() or 1) + 5) end
        b:SetScript("PostClick", function() if b.step then ns.CraftWhenOpen(b.step, say(p)); said = ("Opening %s: it crafts as soon as the window is ready."):format(ns.ProfSpell(b.step.job.prof)); ns.RefreshSoon() end end)
        r.prof = b
    end
    if not r.prof then return end
    r.prof.step = want and step or nil
    r.prof:SetShown(want and true or false)
    if want then
        r.prof:SetAttribute("spell", ns.ProfSpell(step.job.prof))
        r.prof:ClearAllPoints(); r.prof:SetAllPoints(r.check)
        r.check:SetText("Open")
    end
end

local function drawCraft()
    local p, view = win.Crafting, CRAFT_VIEW
    if p.list then view = "mine" elseif p.cool then view = "cools" elseif view == "mine" or view == "cools" then view = "worth" end
    CRAFT_VIEW = view
    p.table = p.tables[view] or p.tables.worth
    if p.fit then CRAFT_ROWS = fitList(p, unpack(p.fit)) end                                  -- the top changes with the view and the question
    local list = keep("craft" .. tostring(view), function() return p.list and ns.JobRows() or p.cool and ns.CooldownRows() or view == "search" and ns.ShopFind(p.find:GetText() or "") or view == "camp" and ns.StationRows() or view == "known" and ns.KnownRecipes() or ns.Crafts() end)
    if view == "known" and ns.DB.ui.hideLoss then local keepIt = {}; for _, x in ipairs(list) do if x.profit and x.profit > 0 then keepIt[#keepIt + 1] = x end end; list = keepIt end
    if view == "search" then for _, x in ipairs(list) do x.fav = ns.Favourite(x.id) end end
    if view == "camp" then for _, x in ipairs(ns.SeedRows()) do list[#list + 1] = x end end
    local off = span(p, #list, CRAFT_ROWS)
    local jobs = 0; for _, j in ipairs(ns.DB.queue) do if not j.sub then jobs = jobs + 1 end end
    local ready = ns.CooldownsReady()
    p.mine:SetText("My list" .. (jobs > 0 and " (" .. jobs .. ")" or "")); p.cools:SetText("Cooldowns" .. (ready > 0 and " (" .. ready .. ")" or ""))
    for b, on in pairs({ [p.worth] = view == "worth", [p.known] = view == "known", [p.mine] = view == "mine", [p.cools] = view == "cools", [p.search] = view == "search", [p.camp] = view == "camp" }) do if on then b.face:SetColorTexture(ns.Face()) else b.face:SetColorTexture(.24, .25, .27, .95) end end
    if p.list then p.which:SetText("Sell from: " .. (ns.DB.seller or "its maker"))
    else for _, o in ipairs(RECIPES) do if o[2] == ns.DB.ui.recipes then p.which:SetText(o[1]) end end end
    p.favOnly:SetChecked(ns.DB.ui.favOnly)
    if p.asking and p.asking.clear then
        p.ask.text:SetText("|cffffb060Clear the whole list?|r Every job and the kits' shopping go. Anything you already bought or made stays yours.")
        p.ask.buy:SetText("Clear list"); p.ask.craft:SetText("Keep it"); p.ask.wait:Hide()
    elseif p.asking then
        p.ask.buy:SetText("Buy instead"); p.ask.craft:SetText("Craft anyway"); p.ask.wait:Show()
        p.ask.text:SetText("|cffffb060Cheaper to buy.|r " .. p.asking.text .. " Buy them instead, craft anyway if it's urgent, or wait for a better time (it goes on your watch list).")
    end
    if p.list then p.note:SetText(said or #list == 0 and "Nothing here yet. Add something under Worth making or Search." or "Each character that crafts, with its next steps, then each craft, what goes into it and the ingredients. Fold a character to hide its part.")
    elseif p.cool then p.note:SetText(said or #list == 0 and "No cooldowns seen yet. Log in on each crafter and open their profession window once." or "Every character's crafts with a cooldown. Profit is at today's prices, buying every ingredient.")
    elseif view == "search" then
        p.note:SetText(said or not MarketTrader_Data.recipes and "Run \"Update prices\" to load the recipes." or #list == 0 and "No recipe is called that." or ("%d recipes. What your characters know comes first, favourites at the very top. Set how many, then Add."):format(#list))
        p.table.fill(list, off)
    elseif view == "known" then
        local good, unread = 0, 0
        for _, x in ipairs(list) do if x.profit and x.profit > 0 then good = good + 1 end; if x.state == "unread" then unread = unread + 1 end end
        p.note:SetText(said or #list == 0 and "No recipes known yet. Open each character's profession window once." or ("%d known · |cff8fd0ae%d profit now|r%s. Today's prices, every ingredient bought."):format(#list, good, unread > 0 and (" · |cffffb060%d not read yet|r"):format(unread) or ""))
        p.hideLoss:SetChecked(ns.DB.ui.hideLoss)
        p.table.fill(list, off)
    elseif view == "camp" then
        local seeds = ns.HasGreenhouse()
        p.note:SetText(said or #list == 0 and "None of your characters can make a workstation yet." or ("Workstations your characters can make%s. Hover for where the blueprints come from."):format(seeds and ", then Greenhouse seeds" or ". Tick \"I have a Greenhouse\" in Settings to see seeds"))
        p.table.fill(list, off)
    else
        local real, n, sold = MarketTrader_Data.made or {}, 0, 0
        for _, x in pairs(real) do n, sold = n + x[1], sold + x[2] end
        local live = n >= 20
        if not live then n, sold = 0, 0; for _, x in pairs(CRAFTED) do n, sold = n + x[1], sold + x[2] end end
        p.note:SetText(said or not MarketTrader_Data.crafts and "Run \"Update prices\" to load these." or #list == 0 and (ns.DB.ui.favOnly and "None of your favourites are worth making right now. Untick Favourites only to see the rest." or #MarketTrader_Data.crafts > 0 and "Nothing for the recipes you picked. Try another choice above, or Search for any recipe." or "Nothing is worth making to sell right now. Look again after the next update.")
            or ("%d worth making · sold in time %d of %d (%s)"):format(#list, sold, n, live and "your record" or "past prices"))
        p.table.fill(list, off)
    end
    if p.list or p.cool then
        for i = 1, CRAFT_ROWS do
            local r, x = p.row(i), list[off + i]
            r:SetShown(x ~= nil); r.craft, r.step, r.job, r.cool, r.kit, r.head, r.group, r.from = nil, nil, nil, nil, nil, nil, nil, nil
            if x and p.list then
                r.step, r.job, r.kit, r.head, r.group, r.from = x.step, x.job and not x.job.sub and x.job or nil, x.kit, x.head, x.group, x.from
                r.groupKey = x.group and (x.who .. "|" .. x.from) or nil
                r.title:SetText(x.title); r.deal:SetText(x.deal); r.why:SetText(x.why)
                local offer = x.step and x.step.kind == "buy" and ns.Offer()
                r.check:SetText(x.head and (ns.folded[x.head] and "Open" or "Fold") or x.step and (offer and offer.id == x.step.id and offer.stage == "offer" and "Confirm" or x.step.label) or ""); r.check:SetShown(x.step ~= nil or x.head ~= nil)
                profOverlay(r, x.step, p)
                r.more:SetShown((x.job ~= nil and not x.job.sub) or x.kit ~= nil or x.group ~= nil)
                r.more:SetText(((x.group and p.sure == x.who .. "|" .. x.from) or (x.job and p.sure == x.job)) and "Sure?" or "Remove"); r.box:Hide()
            elseif x then
                local now = x.ready <= ns.now()
                r.cool = x
                r.title:SetText(x.name)
                r.deal:SetText(("%s on %s%s"):format(now and "|cff8fd0aeReady now|r" or ns.Until(x.ready), x.who, now and "" or date(" (%a %H:%M)", x.ready)))
                r.why:SetText(ns.WorthText(x))
                r.check:SetText("Add"); r.check:SetShown(now and x.who == ns.char and num(x.worth) > 0 and not x.salt or false); r.more:Hide(); r.box:Hide()
            end
        end
    end
end

local function kitRows(lines)
    local out = {}
    for _, x in ipairs(lines) do
        out[#out + 1] = x
        if x.parts and x.on then
            for _, pt in ipairs(x.parts) do out[#out + 1] = { part = true, key = x.key, id = pt.id, name = pt.name, n = pt.n * math.max(1, x.get), each = pt.each, have = pt.have, get = pt.get or 0, carry = pt.n, on = true } end
        end
    end
    return out
end
local function drawKits()
    local p, k = win.Kits, ns.KitChoice()
    local spec = ns.KitSpecName(k)
    p.class:SetText(ns.ClassName(k.class)); p.spec:SetText(ns.SPECS[k.class][k.spec] and ns.SPECS[k.class][k.spec][1] or "?")
    for _, o in ipairs(ns.TIERS) do if o[1] == k.tier then p.tier:SetText(o[2]) end end
    p.raid:SetText(ns.RaidName(k))
    local a, ta = ns.KitLines("pve", k)
    local b, tb = ns.KitLines("pvp", k)
    local pve, pvp = kitRows(a), kitRows(b)
    p.pveTitle:SetText(("Raids  |cffaaaaaa%s, %s|r"):format(ns.RaidName(k), ns.Money(ta.now + ta.flasks)))
    p.pvpTitle:SetText(("Battlegrounds  |cffaaaaaa%s|r"):format(ns.Money(tb.now)))
    p.pveTab:SetShown(p.narrow); p.pvpTab:SetShown(p.narrow)
    if p.narrow then
        p.pveTitle:SetText(p.pvpShown and ("Battlegrounds  |cffaaaaaa%s|r"):format(ns.Money(tb.now)) or ("Raids  |cffaaaaaa%s, %s|r"):format(ns.RaidName(k), ns.Money(ta.now + ta.flasks)))
        for btn, on in pairs({ [p.pveTab] = not p.pvpShown, [p.pvpTab] = p.pvpShown }) do if on then btn.face:SetColorTexture(ns.Face()) else btn.face:SetColorTexture(.24, .25, .27, .95) end end
    end
    local most = p.narrow and (p.pvpShown and #pvp or #pve) or math.max(#pve, #pvp)
    local off = math.min(math.max(1, page), math.max(1, most - KIT_ROWS + 1)); page = off
    p.scroll.set(off, most, KIT_ROWS)
    p.pages:SetText(most > KIT_ROWS and ("%d to %d of %d. Scroll for more."):format(off, math.min(most, off + KIT_ROWS - 1), most) or "")
    local now, usual = ta.now + tb.now, ta.usual + tb.usual
    p.note:SetText(said or ("%s, %s. Top up: %s (%s usual). Use/Skip picks; Carry sets how many."):format(spec,
        k.tier == "best" and "best kit" or k.tier == "next" and "next best" or "budget", ns.Money(now), ns.Money(usual)))
    if p.narrow then (p.pvpShown and p.pvp or p.pve).fill(p.pvpShown and pvp or pve, off - 1) else p.pve.fill(pve, off - 1); p.pvp.fill(pvp, off - 1) end
end

local function drawBank()
    local p, list = win.Bank, keep("bank", ns.BankList)
    local off = span(p, #list, BANK_ROWS)
    local kinds, need, free = ns.PullNeeds()
    local good = 0
    for _, x in ipairs(list) do if x.state == 1 then good = good + 1 end end
    p.auto:SetChecked(ns.DB.autopull ~= false)
    p.go:SetEnabled(ns.atBank and kinds > 0 or false)
    p.note:SetText(said or #list == 0 and "Nothing seen in this character's bank yet. Open it once so the addon can read it."
        or kinds == 0 and ("%d good to sell now, shown first. Choose how many to take out."):format(good)
        or need > free and ("|cffffb060Not enough room.|r What you chose needs %d bag %s and you have %d free. Empty %d more, or take out less."):format(need, need == 1 and "slot" or "slots", free, need - free)
        or ("%d chosen. They need %d of your %d free bag slots.%s"):format(kinds, need, free, ns.DB.autopull ~= false and not ns.atBank and " They come out when you open the bank." or ""))
    for i = 1, BANK_ROWS do
        local r, x = p.row(i), list[off + i]
        r.row = x and not x.heading and x or nil; r:SetShown(x ~= nil)
        if x and x.heading then
            r.bg:SetColorTexture(0, 0, 0, 0); r.tick:Hide()
            r.title:SetText("|cffffd100" .. x.heading .. "|r"); r.deal:SetText("")
        elseif x then
            r.title:SetText(("%s  |cffaaaaaax%d|r"):format(x.name, x.bank))
            r.deal:SetText(x.price and ("|cff%s%s|r%s about %s"):format(TINT[x.state] or "999999", ns.STATE[x.state] or "", x.state == 1 and " at" or ", now", ns.Money(x.price)) or "No market price")
            r.why:SetText((x.suggest > 0 and x.state == 1 and ("Take out %d. "):format(x.suggest) or "") .. x.why .. " " .. (ns.BandText(x.id) or ""))
            r.check:SetText(x.take > 0 and "Leave" or "Take")
            if not r.box:HasFocus() then r.box:SetText(tostring(x.take)) end
        end
    end
end

-- True while a page that follows your bags and live prices is on screen.
function ns.Watching() return win and win:IsShown() and (tab == "Stock" or tab == "Shopping" or tab == "Kits" or tab == "Auctions" or tab == "Bank" or tab == "Crafting" or tab == "Trades") and true or false end

function ns.Refresh()
    if ns.scrolling == "side" then if side and side:IsShown() then drawSide() end; return end
    if not ns.scrolling then
        ns.ScanButtons()
        if side and side:IsShown() then drawSide() end
        ns.Tabs()
    end
    if not win or not win:IsShown() then return end
    local here = groupOf(tab)
    local alerts = tab == "Shopping" and win.Shopping and (win.Shopping.watch or win.Shopping.aim) and true or false
    for _, g in ipairs(GROUPS) do
        local b = win.groups[g[1]]
        if g == here then b.face:SetColorTexture(ns.Face()) else b.face:SetColorTexture(.24, .25, .27, .95) end
        for _, s in ipairs(g[2] or {}) do
            local sb = win.subs[g[1] .. "/" .. s[1]]
            if sb then
                sb:SetShown(g == here)
                local on = s[2] == tab and (s[3] == nil or (s[3] == "alerts") == alerts)
                if on then sb.face:SetColorTexture(ns.Face()) else sb.face:SetColorTexture(.18, .19, .21, .95) end
            end
        end
    end
    for _, name in ipairs(PAGES) do if win[name] then win[name]:SetShown(name == tab) end end
    for _, name in ipairs({ "Shopping", "Investments" }) do                -- 97/98: the price check beside, under, or instead of the page
        local p = win[name]
        if p and p.pane then
            local alone = p.pane.mode == "alone"
            if not alone then p.paneOnly = false end
            p.pane:SetShown(name == tab and (not alone or p.paneOnly or false))
            if name == tab and alone and p.paneOnly then p:Hide() end
        end
    end
    local D = MarketTrader_Data
    local from, scanned = ns.PricesFrom()
    local age = ns.PriceAge()
    ns.Title(win, "Market Trader |cff777777v" .. ns.Version() .. "|r   |cffaaaaaa" .. (D.ts == 0 and "No prices loaded yet" or (D.demo and "SAMPLE PRICES. " or "") .. D.house .. (scanned and ", scanned " .. age .. " ago" or ", prices " .. age .. " old")) .. "|r")
    if tab == "Today" then
        local p, list = win.Today, keep("today", ns.TodayList)
        local off = span(p, #list, TODAY_ROWS)
        local left = 0; for _, x in ipairs(list) do if x.n > 0 then left = left + 1 end end
        p.note:SetText(said or left == 0 and "|cff8fd0aeAll done for now.|r Look again after the next price update." or ("%d of %d steps have something waiting, in the order you'd do them."):format(left, #list))
        for i = 1, TODAY_ROWS do
            local r, x = p.row(i), list[off + i]
            r.row = x; r:SetShown(x ~= nil)
            if x then
                local done = x.n == 0
                r.title:SetText((done and "|TInterface\\RaidFrame\\ReadyCheck-Ready:0|t |cffaaaaaa" or "|cffffd100") .. x.title .. "|r")
                r.deal:SetText(done and "" or ("|cffffb060%d waiting|r"):format(x.n))
                r.why:SetText((done and "|cffaaaaaa" or "") .. x.why .. (done and "|r" or ""))
                r.check:SetText(x.label); r.check:SetShown(not done); r.more:Hide()
            end
        end
    elseif tab == "Recipes" then
        local p, RF = win.Recipes, ns.DB.ui.recipesPage or {}
        local list, w = keep("recipes", function() return ns.RecipeRows(RF) end)
        local off = span(p, #list, RECIPE_ROWS)
        p.char:SetText("For: " .. (RF.char or "Everyone"))
        p.prof:SetText(RF.prof and profession(RF.prof) or "Every profession")
        p.state:SetText(RF.state == "learn" and "Can learn now" or RF.state == "skill" and "Need more skill" or "Anyone could learn or train")
        p.sort:SetText(RF.sort == "profit" and "Most profit a craft" or RF.sort == "name" and "Name" or "Fastest payback")
        local now = 0; for _, x in ipairs(list) do if x.group == "now" then now = now + 1 end end
        local short = #list < 5 and ns.RecipeWhy(w, RF.prof)
        local whose = RF.char and RF.char .. " doesn't know" or "none of your characters knows"
        p.note:SetText(said or not MarketTrader_Data.learnbook and "Run \"Update prices\" to load recipe sources." or #list == 0 and ("No recipe %s pays right now, or on enough days lately."):format(whose) .. (short and " " .. short or "")
            or ("|cff8fd0ae%d worth making today|r, |cffffb060%d sometimes worth making|r, that %s. Hover for where it comes from."):format(now, #list - now, whose) .. (short and " |cffaaaaaa" .. short .. "|r" or ""))
        p.table.fill(list, off)
    elseif tab == "Trades" then if not ns.scrolling then pcall(ns.HoldSoon) end; drawTrades()
    elseif tab == "Auctions" then
        local a, list, under = win.Auctions, keep("auctions", ns.Auctions)
        local off = span(a, #list, AUCTION_ROWS)
        a.note:SetText(said or #list == 0 and "No auctions seen in the last day. Open the auction house on each character to record them."
            or under == 0 and ("%d up · none undercut"):format(#list) or ("%d up · |cffffb060%d undercut|r (first) · hover to compare leave vs relist"):format(#list, under))
        for i = 1, AUCTION_ROWS do
            local r = a.row(i)
            local x = list[off + i]
            r.row = x; r:SetShown(x ~= nil)
            if x then
                r.title:SetText(x.name .. "  |cffaaaaaax" .. x.qty .. "|r")
                r.deal:SetText(x.who .. ", at " .. ns.Money(x.price))
                r.why:SetText(auctionAdvice(x))
                local mine = x.who == ns.char and ns.atAuctionHouse
                r.check:SetShown(mine); r.more:SetShown(mine and x.under)
            end
        end
    elseif tab == "Bank" then if not ns.scrolling then pcall(ns.HoldSoon) end; drawBank()
    elseif tab == "Crafting" then if not ns.scrolling then pcall(ns.HoldSoon) end; drawCraft()
    elseif tab == "Stock" then if not ns.scrolling then pcall(ns.HoldSoon) end; drawStock()
    elseif tab == "Shopping" then if not ns.scrolling then pcall(ns.HoldSoon) end; drawShop(); win.Shopping.pane.draw()
    elseif tab == "Kits" then if not ns.scrolling then pcall(ns.HoldSoon) end; drawKits()
    elseif tab == "Investments" then
        local p, I = win.Investments, ns.Investments()
        local off = span(p, #I.rows, INVEST_ROWS)
        p.note:SetText(said or #I.rows == 0 and "Nothing yet. Goods you buy from Daily, 3 days, Weekly or Chances, or make from the Crafting tab, show here until they sell. Empty your mail with the addon on so purchases are recorded."
            or ("Invested %s · %d lots · now %s · at target %s · |cff%s%s%s|r"):format(ns.Money(I.invested), #I.rows, ns.Money(I.now), ns.Money(I.expected),
                I.expected >= I.invested and "8fd0ae" or "ff7060", I.expected >= I.invested and "+" or "-", ns.Money(math.abs(I.expected - I.invested))))
        p.table.fill(I.rows, off)
        p.pane.draw()
    elseif tab == "Results" then
        local lines = {}
        for _, p in ipairs({ { "Last 24 hours", 86400 }, { "Last 7 days", 604800 }, { "Last 30 days", 2592000 } }) do
            local t = ns.Totals(p[2])
            lines[#lines + 1] = ("|cffffd100%s|r\nMoney in: %s.  Money out: %s.  Difference: %s\nSales: %d.  Expired or cancelled: %d\n"):format(
                p[1], ns.Money(t.sales), ns.Money(t.spent), ns.Money(t.sales - t.spent), t.sold, t.failed)
        end
        local months = {}
        for m in pairs(ns.DB.months or {}) do months[#months + 1] = m end
        table.sort(months, function(a, b) return a > b end)
        if #months > 0 then
            lines[#lines + 1] = "|cffffd100Earlier months|r (kept as totals)"
            for k, m in ipairs(months) do
                if k > 6 then break end
                local t = ns.DB.months[m]
                lines[#lines + 1] = ("%s: in %s, out %s, difference %s. Sales: %d. Expired or cancelled: %d"):format(date("%B %Y", time({ year = tonumber(m:sub(1, 4)), month = tonumber(m:sub(6, 7)), day = 1, hour = 12 })), ns.Money(t.sales), ns.Money(t.spent), ns.Money(t.sales - t.spent), t.sold, t.failed)
            end
            lines[#lines + 1] = ""
        end
        lines[#lines + 1] = "This is cash only, so stock you still hold counts as money out.\nYour dashboard shows true profit by strategy and item."
        win.Results.body:SetText(table.concat(lines, "\n"))
    elseif tab == "Settings" then fillSettings(win.Settings)
    else
        win.Export.help:SetText(report and ("|cffffd100Report on %s.|r Click in the box, press Ctrl+A then Ctrl+C, and paste it where you need it."):format(report.name)
            or "Click in the box, press Ctrl+A then Ctrl+C, and paste it into My gold on your dashboard.")
        win.Export.box:SetText(report and report.text or ns.Export())
    end
end
-- 92: the report on one item, in a box you can copy from.
function ns.ShowReport(id)
    if not id then return "Which item? Type /mkt report and its name." end
    local text, name = ns.Report(id)
    report = { text = text, name = name }
    tab, page, said = "Export", 1, nil
    ns.Open("main"); ns.Refresh()
end

function ns.Tab() return tab end
function ns.OpenTargets() tab, page, said = "Shopping", 1, nil; ns.Open("main"); if win and win.Shopping then win.Shopping.watch, win.Shopping.aim = false, true; ns.TargetsSeen(); ns.Refresh() end end
function ns.OpenTab(name)
    if name == "Alerts" or name == "Watch list" or name == "Targets" then
        tab, page, said = "Shopping", 1, nil; ns.Open("main")
        if win and win.Shopping then win.Shopping.watch, win.Shopping.aim = name ~= "Targets", name == "Targets"; ns.Refresh() end
        return
    end
    if win == nil or win.tabs[name] then tab, page, said, report = name, 1, nil, nil end
    ns.Open("main")
end
function MarketTrader_Toggle() if ns.IsOpen("main") then ns.Close("main") else ns.Open("main") end end
-- Key bindings (Key Bindings > AddOns > Market Trader). A key press counts as your click, the same as the buttons.
BINDING_HEADER_MARKETTRADER = "Market Trader"
BINDING_NAME_MARKETTRADER_POST = "Post the prepared listing"
BINDING_NAME_MARKETTRADER_SKIP = "Skip the prepared listing"
BINDING_NAME_MARKETTRADER_TOGGLE = "Open or close Market Trader"
function MarketTrader_PostKey()
    if not ns.atAuctionHouse then return ns.Say("open the auction house first.") end
    if not (side and side:IsShown()) then return ns.OpenSide() end
    local click = side.post:GetScript("OnClick"); if click then click(side.post) end
end
function MarketTrader_SkipKey()
    if not (ns.atAuctionHouse and side and side:IsShown()) then return end
    local click = side.skip:GetScript("OnClick"); if click then click(side.skip) end
end
function ns.ReadyUI()
    ns.Prepared("main", build, function() return (select(2, ns.Auctions())) end, function()
        local _, under = ns.Auctions()
        return (under > 0 and under .. " of your auctions undercut.\n" or "") .. "Click to open. Drag to move."
    end)
    ns.Prepared("sell", buildSide, function() return toList() end, function()
        local n = toList()
        return (n > 0 and n .. " good to list now.\n" or "") .. "Click to open. Drag to move."
    end)
end
SLASH_MARKETTRADER1, SLASH_MARKETTRADER2 = "/mkt", "/markettrader"          -- not /mt: the game uses that for "main tank"
SlashCmdList.MARKETTRADER = function(msg)
    local raw = tostring(msg or "")
    msg = raw:lower()
    if msg:find("^%s*target") then ns.Say(ns.TargetCommand(raw:gsub("^%s*[Tt]arget%s*", "")))
    elseif msg:find("^%s*tip") then for _, line in ipairs(ns.TipReport()) do ns.Say(line) end
    elseif msg:find("^%s*version") then ns.Say("version " .. ns.Version() .. ".")
    elseif msg:find("^%s*repair%s+undo") then ns.Say(ns.UndoRepair()); ns.Refresh()
    elseif msg:find("^%s*report") then
        local words = raw:gsub("^%s*[Rr]eport%s*", "")
        local id = words:find("%S") and ns.FindItem(words) or (ns.sale and ns.sale.id)
        local err = (words:find("%S") and not id) and ("Nothing called %s found."):format(words) or ns.ShowReport(id)
        if err then ns.Say(err) end
    elseif msg:find("^%s*trace") then for k = math.max(1, #(ns.DB.trace or {}) - 9), #(ns.DB.trace or {}) do print("|cff8fd0aeMT|r " .. ns.DB.trace[k]) end
    elseif msg:find("kit") then tab, page, said = "Kits", 1, nil; ns.Open("main")
    elseif msg:find("sell") then ns.OpenSide()
    elseif msg:find("mail") then ns.OpenMail()
    elseif msg:find("setting") then ns.OpenSettings()
    elseif msg:find("shop") or msg:find("stock") then tab, page, said = msg:find("shop") and "Shopping" or "Stock", 1, nil; ns.Open("main"); if win.Shopping then win.Shopping.watch, win.Shopping.aim = false, false; ns.Refresh() end
    elseif msg:find("cool") then tab, page, said = "Crafting", 1, nil; ns.Open("main"); win.Crafting.list, win.Crafting.cool, win.Crafting.asking = false, true, nil; ns.Refresh()
    elseif msg:find("craft") then tab, page, said = "Crafting", 1, nil; ns.Open("main"); win.Crafting.list, win.Crafting.cool, win.Crafting.asking = #ns.DB.queue > 0, false, nil; ns.Refresh()
    elseif msg:find("invest") then tab, page, said = "Investments", 1, nil; ns.Open("main")
    elseif msg:find("^%s*watch%s+%S") then ns.Say(ns.WatchByName(raw:gsub("^%s*[Ww]atch%s+", ""))); ns.Refresh()
    elseif msg:find("watch") then tab, page, said = "Shopping", 1, nil; ns.Open("main"); win.Shopping.watch, win.Shopping.aim = true, false; ns.Refresh()
    elseif msg:find("bank") or msg:find("daily") or msg:find("day") or msg:find("week") then
        tab, page, said = msg:find("bank") and "Bank" or "Trades", 1, nil
        if tab == "Trades" then ns.DB.trade.hold = msg:find("week") and 7 or msg:find("3") and 3 or 1 end
        ns.Open("main")
    elseif msg:find("reset") then ns.ResetUI(); ns.Open("main")
    else MarketTrader_Toggle() end
end
