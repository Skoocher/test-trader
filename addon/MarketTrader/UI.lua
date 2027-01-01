-- What is inside the windows: the main window (/mkt), which opens on its Sell page beside the auction house.
local _, ns = ...
local win, tab, page, filter = nil, "Board", 1, nil
local report                                                       -- 92: a report shown in the Export page's box
local sellPage, drawSell, fitSell, layoutDetail                     -- 118: the Sell page, defined further down
local INVEST_ROWS = 7
local ROWS, AUCTION_ROWS, STOCK_ROWS, SHOP_ROWS, TRADE_ROWS, BANK_ROWS, CRAFT_ROWS = 7, 7, 7, 5, 5, 5, 5                       -- how many fit, worked out from the window's size
local LABEL = { reset = "Buy out", buyde = "Buy to disenchant", vendor = "Vendor flip", deal = "Deal", craft = "Craft", route = "Other house", disenchant = "Disenchant", timing = "Day of week", trend = "Rising", gap = "Price gap", cycle = "Daily cycle", timed = "Buy and hold" }
-- What each kind of trade is, in a line.
local KINDTEXT = {
    timed = "Buy now and sell within the time you pick.",
    deal = "Listed well under its usual price: buy it and relist near the usual.",
    reset = "Only one or two listed, well under usual: buy them out and relist at the usual price. Risky: it fails if someone lists below you.",
    buyde = "Gear listed under what disenchanting it gives at the Arcane Salvager: buy it and disenchant it.",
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
local PAGES = { "Board", "Today", "Trades", "Cycles", "Crafting", "Professions", "Recipes", "Investments", "Auctions", "Bank", "Stock", "Shopping", "Kits", "Results", "Real", "Account", "Ledger", "Sell", "Export", "Settings" }
-- The buttons along the top, and the smaller ones under them for pages that share a button: { label, page, view }.
local GROUPS = {
    { "Action board", { { "Action board", "Board" }, { "Today's steps", "Today" } } }, { "Trades", { { "Suggestions", "Trades" }, { "Weekly cycles", "Cycles" } } },
    { "Crafting", { { "Crafting", "Crafting" }, { "Professions", "Professions" }, { "Recipes", "Recipes" } } },
    { "Shopping", { { "Shopping list", "Shopping", "list" }, { "Alerts", "Shopping", "alerts" }, { "Kits", "Kits" } } },
    { "My goods", { { "Stock", "Stock" }, { "Bank", "Bank" }, { "Auctions", "Auctions" }, { "Account", "Account" }, { "Ledger", "Ledger" } } },
    { "Investments", { { "Holding", "Investments" }, { "Results", "Results" }, { "By kind", "Real" } } },
    { "Sell", { { "Sell", "Sell" } } },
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
local RECIPES = { { "Recipes my characters know", "known" }, { "Recipes this character knows", "mine" }, { "Recipes I can learn", "learn" }, { "Every recipe", "all" } }

local QUALITY = { [0] = "9d9d9d", "ffffff", "1eff00", "0070dd", "a335ee", "ff8000" }
local function nameColour(id) local q = select(3, C_Item.GetItemInfo(id)); return QUALITY[q or 1] or "ffffff" end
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
    local state, who, has
    if x[11] then
        state, who, has = ns.RecipeState(x[11], x[2], x[12])
        local from = ns.SourceOf(x[2]) or x[13] or ""
        local start = state == "known" and who .. " knows this. " or state == "learn" and who .. " can learn it" .. (from ~= "" and ": " .. from .. ". " or ". ")
            or state == "skill" and ("Needs skill %d, %s has %d. "):format(x[12], who, has) or state == "unread" and ("Open %s's %s window to check the recipe. "):format(who, profession(x[11])) or ""
        start = start:gsub("%.%. $", ". ")
        why = start ~= "" and x[1] == "craft" and start:gsub("%s+$", "") or start .. why:gsub("^[%a ]+: ", "")
    end
    local can = x[1] ~= "craft" and x[1] ~= "disenchant" and x[1] ~= "route" and x[1] ~= "buyde"      -- 214: gear is bought on the Browse tab
    local rough = can and ns.Rough(x[2])
    local row = { c = x, strat = x[1], id = x[2], name = d and d.name or ns.GoodName(x[2]), kind = LABEL[x[1]] or x[1], limit = limit, price = limit, sell = x[4], cap = x[5], units = x[5], profit = x[6], risk = x[8], can = can, vendor = x[1] == "vendor",
        key = "c:" .. x[1] .. ":" .. x[2], days = ns.HOLD_DAYS[x[1]] or 3, prof = x[11], recipe = state, who = who,
        held = x[1] == "cycle" and (select(2, ns.NextDayCycle(x[2])) or ns.CycleOf(x[2]) and { held = ns.CycleOf(x[2])[3] } or {}).held or nil,
        evkind = x[1] == "cycle" and "cycle-" .. (x[14] or "wk") or nil,                 -- 164: proof for each kind of day
        deal = (x[1] == "craft" and "Craft %d, cost %s, sell %s" or x[1] == "disenchant" and "Craft %d, cost %s, dust etc. %s" or x[1] == "vendor" and "Buy %d up to %s, vendor %s" or "Buy %d up to %s, sell %s"):format(x[5], ns.Money(x[3]), ns.Money(x[4])),
        why = (rough or why) .. (rough and " Profit up to " or " Profit about ") .. ns.Money(x[6]) .. ". Risk: " .. x[8]:lower() .. "." }
    if can then
        local n, over = ns.Amount(row.key, row)
        if n ~= row.units or ns.DB.amount[row.key] then local e = ns.Expect(row, n); row.units, row.profit, row.over = n, e.profit, over end
    end
    if x[1] == "disenchant" then                                     -- 191: valued beside the Salvager, with your own figure once it's learned
        local _, _, learned = ns.SalvagerBonus("dust")
        local v = learned and ns.DEValue(x[2], true)
        if v then row.sell, row.profit = v, (v - num(x[3])) * num(row.units) end
        row.why = row.why .. " Disenchant at the Arcane Salvager: " .. ns.SalvagerShort() .. "."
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
        -- 188: crafts only when one of your characters knows the recipe (or hasn't had that window read yet); the rest are on
        -- Crafting > Recipes. Make-and-disenchant also needs an enchanter with the skill to disenchant it.
        if (r.strat == "disenchant" or r.strat == "buyde") and not ns.CanDisenchant(r.id) then return end
        if r.strat == "reset" and num(r.limit) * num(r.units) > num(ns.T("maxSpend")) then return end      -- 215: within your Gold limits for one trade
        -- 210: a craft on a cooldown: one use at a time, only when it's ready, and its profit less what the cooldown could earn instead
        if (r.strat == "craft" or r.strat == "disenchant") and ns.CooldownFor then
            local c = ns.CooldownFor(r.id)
            if c then
                if c.ready > ns.now() + 3600 then return end
                local each = num(r.units) > 0 and num(r.profit) / num(r.units) or 0
                r.units = math.min(math.max(1, num(r.units)), c.per)
                r.profit = each * r.units - math.max(0, num(c.alt))
                if r.profit <= 0 then return end
                r.cooldown = c
            end
        end
        -- 160-162: every kind is judged honestly; only proven ones show (early ones at half the amount, after the proven)
        local e = ns.Evidence(r.evkind or (r.strat == "timed" and tostring(r.days) or r.strat), r.id)
        if not ns.EvidenceShows(e) then return end
        r.evidence = e
        if e and e.state == 3 and not r.halved then
            r.halved = true; r.units = math.max(1, math.floor(num(r.units) / 2)); r.profit = num(r.profit) * r.units / math.max(1, num(r.units) * 2)
        end
        if e and e.n >= 3 then r.hit, r.measured = math.floor(e.won / e.n * 100 + .5), true end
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
        local ea, eb = a.evidence and a.evidence.state == 3, b.evidence and b.evidence.state == 3
        if ea ~= eb then return eb end                                          -- early ones never first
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
-- 137: a search the page remembers is shown in its box (it used to stay applied with the box looking empty).
local function showSaved(box, words)
    words = words or ""
    if box and not box:HasFocus() and (box:GetText() or "") ~= words then box:SetText(words) end
end
local function blank(words) return tostring(words or ""):gsub("^%s+", ""):gsub("%s+$", "") == "" end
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
    -- 168: one colour language, with its key at the foot of every list
    local key = "|cff59d98cdo it|r · |cffffb840caution|r · |cffff5a4ddon't|r"
    if p.pane then key = "" end                                                     -- pages with the price check have buttons there
    p.pages:SetText(count > rows and ("%d to %d of %d%s"):format(page, math.min(count, page + rows - 1), count, key ~= "" and " · " .. key or "") or key)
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
    q.hist = button(q, "History", function() if q.id then ns.ShowHistory(q.id) end end)                          -- 155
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
        q.find:ClearAllPoints(); q.find:SetPoint("TOPLEFT", 36 * t, -y); q.find:SetSize(w - 36 * t - 122 * t, 20 * t)
        q.check:ClearAllPoints(); q.check:SetPoint("TOPRIGHT", 0, -y); q.check:SetSize(56 * t, 20 * t)
        q.hist:ClearAllPoints(); q.hist:SetPoint("TOPRIGHT", -60 * t, -y); q.hist:SetSize(56 * t, 20 * t)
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
        local boeU = id and not usual and ns.Boe and ns.Boe(id)                    -- 212: a BoE's usual price
        if boeU then usual = boeU.usual end
        if id and q.name and q.name:find("^Item %d+$") then q.name = ns.GoodName(id) end   -- 213: once the game has loaded it
        if q.colHeads and #q.colHeads == 5 then
            local heads = data and not data.stack and { "Price", "Qty", "Listing", "Cost", "vs usual" } or { "Price each", "Here", "Total", "Cost", "vs usual" }
            for k, h in ipairs(q.colHeads) do h:SetText(heads[k]) end
        end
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
            local boe = ns.BoeAdvice and ns.BoeAdvice(id, levels[1] and levels[1][1] or nil)        -- 212: gearing advice
            if boe then when = when .. "\n" .. boe end
            if invest and q.trade then when = when .. " " .. q.trade.from .. "." end
            q.info:SetText(table.concat(bits, ", ") .. ". " .. when)
        end
        local n = tonumber(q.n:GetText() or "") or 0
        local run, cost = 0, 0
        if data and not data.stack and #levels > 0 then                    -- 213: one row a listing; each is bought on its own
            local one = {}
            for _, l in ipairs(levels) do for _ = 1, math.min(num(l[2]), 10) do if #one < #q.lv then one[#one + 1] = { l[1], 1 } end end end
            levels = one
        end
        for i, r in ipairs(q.lv) do
            local l = levels[i]
            r:SetShown(r.wanted and l ~= nil)
            if l then
                run, cost = run + l[2], cost + l[1] * l[2]
                local vs = usual and (l[1] / usual - 1)
                r.cell[1]:SetText(ns.Money(l[1])); r.cell[2]:SetText(tostring(l[2])); r.cell[3]:SetText(tostring(run)); r.cell[4]:SetText(ns.Money(data.stack and cost or l[1]))
                r.cell[5]:SetText(vs and ((vs <= 0 and "|cff8fd0ae" or "|cffffb060") .. (vs > 0 and "+" or "") .. math.floor(vs * 100 + (vs >= 0 and .5 or -.5)) .. "%|r") or "–")
                local inside = n > 0 and run - l[2] < n
                if inside then r.bg:SetColorTexture(.2, .4, .3, .35) else r.bg:SetColorTexture(1, 1, 1, i % 2 == 0 and .03 or 0) end
            end
        end
        for _, c in ipairs(q.colHeads or {}) do c:SetShown(id ~= nil and #levels > 0) end
        local offer = ns.Offer()
        local mine = offer and offer.id == id
        q.buy:SetText(mine and offer.stage == "offer" and "Confirm" or "Buy")
        q.buy.face:SetColorTexture(unpack(mine and offer.stage == "offer" and offer.warn and { .58, .32, .06, .95 } or { .24, .25, .27, .95 }))   -- 145
        q.buy:SetEnabled(id ~= nil and data and data.stack and not (mine and offer.stage == "buying") or false)
        q.check:SetEnabled(id ~= nil); q.hist:SetEnabled(id ~= nil)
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
    local high = (p.rowHigh or (wide and 48 or p.tall or 62)) * t
    local n = math.max(1, math.floor((height - top - foot) / high))
    for i = 1, n do
        local r = p.row(i)
        at(r, 14, -top - (i - 1) * high, -12); r:SetHeight(high)
        local room = width - 26 - 64 * t
        at(r.title, 0, -2); at(r.deal, wide and room / 2 + 8 or 0, wide and -3 or -17 * t); at(r.why, 0, wide and -18 * t or -31 * t)
        r.title:SetWidth(wide and room / 2 or room); r.deal:SetWidth(wide and room / 2 - 8 or room); r.why:SetWidth(room)
        r.check:ClearAllPoints(); r.check:SetPoint("TOPRIGHT", 0, -2); r.check:SetSize(56 * t, 20 * t)
        r.more:ClearAllPoints(); r.more:SetPoint("TOPRIGHT", 0, -2 - 22 * t); r.more:SetSize(56 * t, 20 * t)
        r.why:SetMaxLines(p.whyLines or (not wide and p.tall and 4 or 2))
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
    { "Text size", 80, 150, 5, function(ui) return ui.text end, function(ui, v) ui.text = v end },
    { "Background opacity", 0, 100, 5, function(ui) return ui.back end, function(ui, v) ui.back = v end, true },
    { "Opacity when the mouse is away", 20, 100, 5, function(ui) return ui.away end, function(ui, v) ui.away = v end, true },
    { "Row stripes", 0, 25, 1, function(ui) return ui.stripe or 8 end, function(ui, v) ui.stripe = v end, false, function(v) return ("Row stripes: |cffffd100%d|r"):format(v) end },
    { "Master Chef rank on this character", 0, 5, 1, function() return (ns.ChefRank()) end, function(_, v) ns.SetChef(v) end, false,
        function(v) local _, from = ns.ChefRank(); return ("Master Chef rank on this character: |cffffd100%d|r%s"):format(v, from == "read" and " (read from your Legacy)" or "") end },
}
local CHECKS = {
    { "Lock the windows in place", "lock" }, { "Snap to the screen edge and auction house", "snap" },
    { "Open Market Trader on the Sell tab with the auction house", function(v) if v == nil then return ns.DB.dock ~= false end; ns.DB.dock = v end },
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
    { "Only show Market Trader tooltips while Alt is held", "tipAlt" },
    { "Lines between table columns", function(v) if v == nil then return ns.DB.ui.guides ~= false end; ns.DB.ui.guides = v end },
    { "Put every table's columns and sorting back to normal", function(v) if v == nil then return false end; if v then ns.ResetColumns(); C_Timer.After(.1, function() ns.Refresh() end) end end },
    { "Show the sell-junk button at vendors", function(v) if v == nil then return ns.DB.ui.junk ~= false end; ns.DB.ui.junk = v end },
    { "Also show trades without a proven record", "unproven" },
    { "Comfortable table rows (taller, fewer to a page)", function(v) if v == nil then return ns.DB.ui.rowSize == "comfortable" end; ns.DB.ui.rowSize = v and "comfortable" or nil; ns.ApplyUI() end },
}
-- 117: Settings in boxed sections, each with a heading and what it's for. Items are named by their label above.
local GENERAL = {
    { "Windows and look", "Size, opacity and where the windows sit.", { "Main window size", "Text size", "Background opacity", "Opacity when the mouse is away" },
        { "Lock the windows in place", "Snap to the screen edge and auction house", "Keep Market Trader behind game windows", "Hide the windows in combat", "Open the Mail panel with the mailbox", "Show the Market Trader icon", "Lock the icon in place" } },
    { "Tables", "How every table looks.", { "Row stripes" }, { "Lines between table columns", "Comfortable table rows (taller, fewer to a page)", "Put every table's columns and sorting back to normal" } },
    { "Selling and suggestions", "What the Sell page and the suggestions include.", {},
        { "Open Market Trader on the Sell tab with the auction house", "Fit chances to the gold I'm carrying", "Only crafts my characters have the profession for", "Sell or craft: include recipes I can learn", "Show the sell-junk button at vendors", "Also show trades without a proven record" } },
    { "Sold alerts and messages", "How you hear about sales and scans.", {},
        { "Tell me in chat when a batch has sold", "Play a sound when a batch has sold", "Mark the icon when a batch has sold", "Play a chime when a scan finishes", "Show chat messages" } },
    { "Tooltips and hover", "Where Market Trader's tooltips open, and extra lines on the game's own tooltips.", {},
        { "Add prices to item tooltips", "Always show full tooltips (otherwise hold Shift)", "Only show Market Trader tooltips while Alt is held", "On hover, show what herbs are worth", "On hover, show what ore veins are worth", "On hover, show what beasts are worth to skin" }, "tips" },
    { "This character and account", "Bonuses that change prices, your bank alt and the Arcane Salvager.", { "Master Chef rank on this character" },
        { "This character has Bartering (5% off vendors)", "I have a Greenhouse" }, "account" },
    { "My playtimes", "When you're usually on, like 19-23 or 18:30-01:00, or off. Leave them all empty to plan as if you're always on.", {}, {}, "play" },
    { "Clean up", "Start again, or clear what the Investments page holds.", {}, {}, "clean" },
}
local THRBOX = {
    { "Presets", "Set every threshold below at once, except the value of your time.", {} },
    { "Crafting: what counts as worth making", "A craft shows under Worth making only if it passes all of these.", { "craftHour", "craftMargin", "craftChance", "craftLeast" } },
    { "Crafting: cooldowns and your time", "Crafts with a cooldown, and what an hour of yours is worth.", { "coolChance", "timeValue" } },
    { "Buying: Trades and deals", "What a trade must promise before it's suggested.", { "chance", "least", "deal" } },
    { "How busy an item must be", "Sales a day needed before anything is suggested for it.", { "busy", "slow" } },
    { "Selling and listing", "How batches are sized and when to hold.", { "sure", "hold", "quick" } },
    { "Gold limits", "How much of your gold goes into one thing.", { "maxSpend", "keep", "share" } },
    { "Weekday and hour timing", "When a day or an hour is named as better.", { "weekGap", "weekHeld", "hourGap" } },
}
local UNIT = { busy = "a day", slow = "a day", weekHeld = "of 4 weeks" }
-- A box drawn on the settings page behind a group: a faint fill, an edge, its heading and what it's for.
local function sectionBox(c, title, purpose)
    local b = { fill = c:CreateTexture(nil, "BACKGROUND"), edge = {} }
    b.fill:SetColorTexture(1, 1, 1, .035)
    for k = 1, 4 do b.edge[k] = c:CreateTexture(nil, "BORDER"); b.edge[k]:SetColorTexture(1, .82, .3, .22) end
    b.title = text(c, "title"); b.title:SetText(title)
    b.purpose = text(c, "dim"); b.purpose:SetText(purpose or "")
    function b.place(x, y, w, h)
        b.fill:ClearAllPoints(); b.fill:SetPoint("TOPLEFT", x, y); b.fill:SetSize(w, h)
        local e = b.edge
        e[1]:ClearAllPoints(); e[1]:SetPoint("TOPLEFT", x, y); e[1]:SetSize(w, 1)
        e[2]:ClearAllPoints(); e[2]:SetPoint("TOPLEFT", x, y - h + 1); e[2]:SetSize(w, 1)
        e[3]:ClearAllPoints(); e[3]:SetPoint("TOPLEFT", x, y); e[3]:SetSize(1, h)
        e[4]:ClearAllPoints(); e[4]:SetPoint("TOPLEFT", x + w - 1, y); e[4]:SetSize(1, h)
    end
    function b.show(on) b.fill:SetShown(on); for _, e in ipairs(b.edge) do e:SetShown(on) end; b.title:SetShown(on); b.purpose:SetShown(on) end
    return b
end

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
    -- 117: the boxes, and what lives in "This character and account": your bank alt and the Arcane Salvager.
    p.gbox, p.tbox = {}, {}
    for k, g in ipairs(GENERAL) do p.gbox[k] = sectionBox(c, g[1], g[2]) end
    for k, g in ipairs(THRBOX) do p.tbox[k] = sectionBox(c, g[1], g[2]) end
    p.slider, p.check = {}, {}
    for i, d in ipairs(SLIDERS) do p.slider[d[1]] = p.sliders[i] end
    for i, d in ipairs(CHECKS) do p.check[d[1]] = p.checks[i] end
    p.altLabel = text(c, "small"); p.altLabel:SetText("Bank alt")
    p.alt = button(c, "", function()
        local options, names = { { "None" } }, {}
        for who in pairs(ns.DB.prof or {}) do names[#names + 1] = who end
        for who in pairs(ns.DB.hold or {}) do local seen = false; for _, n in ipairs(names) do if n == who then seen = true end end; if not seen and who ~= "Shared bank" then names[#names + 1] = who end end
        table.sort(names)
        for _, who in ipairs(names) do options[#options + 1] = { who, who } end
        ns.Menu(p.alt, options, ns.DB.bankAlt, function(v) ns.DB.bankAlt = v; ns.Refresh() end)
    end)
    -- 150: where tooltips open
    p.tipLabel = text(c, "small"); p.tipLabel:SetText("Tooltips open")
    p.tipAt = button(c, "", function()
        ns.Menu(p.tipAt, { { "Beside the window", "window" }, { "Beside the cursor", "cursor" }, { "At a fixed spot", "fixed" } }, ns.DB.ui.tipAt or "window",
            function(v) ns.DB.ui.tipAt = v; if v == "fixed" then ns.MoveTip() end; ns.Refresh() end)
    end)
    p.tipMove = button(c, "Move tooltip", function() ns.MoveTip(); ns.Refresh() end)
    p.altNote = text(c, "dim"); p.altNote:SetText("Slow sellers, investments waiting for their price and anything you tick on My goods are suggested for it. The mailbox prepares the letters.")
    p.salvLabel = text(c, "small"); p.salvLabel:SetText("Salvager bonus to start from (%)")
    p.salvBox = editBox(c, function(words) local v = tonumber((tostring(words):gsub("%%", ""))); if v then ns.DB.ui.salvPct = math.max(0, math.min(100, math.floor(v + .5))) end end)
    p.salvReset = button(c, "Reset", function() ns.ResetSalvager(); p.salvBox:ClearFocus(); ns.Refresh() end)
    p.salvText = text(c, "dim")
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
        r.unit = text(c, "dim"); r.unit:SetText(UNIT[t[1]] or t[8] == "pct" and "%" or "")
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
    for _, sl in ipairs(p.sliders) do sl:SetShown(not thr); sl.label:SetShown(not thr) end
    for _, b in ipairs(p.checks) do b:SetShown(not thr); b.label:SetShown(not thr) end
    for _, x in ipairs({ p.reset, p.help, p.version, p.clearInv, p.invNote, p.altLabel, p.alt, p.altNote, p.salvLabel, p.salvBox, p.salvReset, p.salvText, p.tipLabel, p.tipAt, p.tipMove }) do x:SetShown(not thr) end
    p.playTitle:Hide(); p.playHelp:Hide()
    p.keepInv:SetShown(not thr and p.askInv and true or false)
    for _, b in ipairs(p.play) do b:SetShown(not thr); b.label:SetShown(not thr) end
    for _, name in ipairs(p.heads) do p.heads[name]:Hide() end
    for _, b in ipairs(p.gbox) do b.show(not thr) end
    for _, b in ipairs(p.tbox) do b.show(thr) end
    for _, r in ipairs(p.thr) do for _, x in ipairs({ r.label, r.box, r.reset, r.note, r.unit }) do x:SetShown(thr) end; if r.tick then r.tick:SetShown(thr) end end
    p.thrHelp:SetShown(thr)
    for _, b in ipairs(p.presets) do b:SetShown(thr) end
    local function high(f) return f.GetStringHeight and f:GetStringHeight() or f:GetHeight() end
    -- A box's heading and purpose, then its contents from y; returns where the contents start.
    local function open(b, y)
        at(b.title, 14, -y - 6 * t); b.title:SetWidth(inner - 28)
        at(b.purpose, 14, -y - 22 * t); b.purpose:SetWidth(inner - 28)
        return y + 24 * t + math.max(12 * t, high(b.purpose)) + 4 * t
    end
    if thr then
        at(p.thrHelp, 4, 0); p.thrHelp:SetWidth(inner - 8)
        local y = math.max(30 * t, high(p.thrHelp) + 8 * t)
        local boxW = 80 * t
        for _, r in ipairs(p.thr) do if r.t[8] == "money" then boxW = math.max(boxW, r.box:Needs(20 * t) + 10) end end
        local unitW = 60 * t
        local labelW = inner - 28 - boxW - unitW - 46 * t - 18
        local stacked = labelW < 110 * t                                     -- narrow: the label on its own line, the box under it
        if stacked then labelW = inner - 36 end
        local byKey = {}
        for _, r in ipairs(p.thr) do byKey[r.t[1]] = r end
        for k, g in ipairs(THRBOX) do
            local b, top = p.tbox[k], y
            y = open(b, y)
            if k == 1 then
                for j, pb in ipairs(p.presets) do at(pb, 14 + (j - 1) * (84 * t + 4), -y); pb:SetSize(84 * t, 22 * t) end
                y = y + 28 * t
            end
            for _, key in ipairs(g[3]) do
                local r = byKey[key]
                if r then
                    at(r.label, 18, -y - 4 * t); r.label:SetWidth(labelW - 4 - (r.tick and 22 * t or 0))
                    if r.tick then r.tick:ClearAllPoints(); r.tick:SetPoint("TOPLEFT", 18 + labelW - 22 * t, -y); r.tick:SetSize(20 * t, 20 * t) end
                    local bx = 18 + labelW
                    if stacked then y = y + math.max(22 * t, high(r.label) + 6 * t); bx = 18 end
                    r.box:ClearAllPoints(); r.box:SetPoint("TOPLEFT", bx, -y); r.box:SetSize(r.t[8] == "money" and r.box:Needs(20 * t) + 10 or 60 * t, 20 * t)
                    at(r.unit, bx + boxW + 4, -y - 4 * t); r.unit:SetWidth(unitW)
                    r.reset:ClearAllPoints(); r.reset:SetPoint("TOPLEFT", bx + boxW + unitW + 8, -y); r.reset:SetSize(46 * t, 20 * t)
                    y = y + (stacked and 24 * t or math.max(22 * t, high(r.label) + 8 * t))
                    local note = r.note:GetText()
                    at(r.note, 22, -y); r.note:SetWidth(inner - 40)
                    if note and note ~= "" then y = y + high(r.note) + 6 * t end
                end
            end
            y = y + 6 * t
            b.place(4, -top, inner - 8, y - top)
            y = y + 8 * t
        end
        p.body:SetSize(inner, y + 12)
        return
    end
    local col = two and (inner - 40) / 2 or inner - 24
    local y = 0
    for k, g in ipairs(GENERAL) do
        local b, top = p.gbox[k], y
        y = open(b, y)
        local cy = y
        for i, name in ipairs(g[3]) do                                           -- sliders, two to a line when wide
            local sl = p.slider[name]
            if sl then
                local x = two and (i - 1) % 2 == 1 and col + 30 or 14
                if two and (i - 1) % 2 == 1 then cy = cy - 42 * t end
                at(sl.label, x, -cy - 2); sl:ClearAllPoints(); sl:SetPoint("TOPLEFT", x, -cy - 17 * t); sl:SetSize(math.min(col - 8, 320), 16)
                cy = cy + 42 * t
            end
        end
        y = cy
        local n = 0
        for _, name in ipairs(g[4]) do                                           -- ticks, in two columns when wide
            local cb = p.check[name]
            if cb then
                local x = two and n % 2 == 1 and col + 30 or 14
                placeTick(cb, x, -(y + math.floor(n / (two and 2 or 1)) * 27 * t), col - 4, t)
                n = n + 1
            end
        end
        y = y + math.ceil(n / (two and 2 or 1)) * 27 * t
        if g[5] == "account" then
            at(p.altLabel, 16, -y - 5 * t); p.alt:ClearAllPoints(); p.alt:SetPoint("TOPLEFT", 16 + 70 * t, -y); p.alt:SetSize(math.min(160 * t, inner - 110 * t), 20 * t)
            y = y + 24 * t
            at(p.altNote, 16, -y); p.altNote:SetWidth(inner - 36); y = y + high(p.altNote) + 8 * t
            at(p.salvLabel, 16, -y - 5 * t); p.salvLabel:SetWidth(200 * t)
            p.salvBox:ClearAllPoints(); p.salvBox:SetPoint("TOPLEFT", 20 + 200 * t, -y); p.salvBox:SetSize(46 * t, 20 * t)
            p.salvReset:ClearAllPoints(); p.salvReset:SetPoint("TOPLEFT", 26 + 246 * t, -y); p.salvReset:SetSize(50 * t, 20 * t)
            y = y + 24 * t
            at(p.salvText, 16, -y); p.salvText:SetWidth(inner - 36); y = y + high(p.salvText) + 6 * t
        elseif g[5] == "tips" then
            at(p.tipLabel, 16, -y - 5 * t); p.tipAt:ClearAllPoints(); p.tipAt:SetPoint("TOPLEFT", 16 + 90 * t, -y); p.tipAt:SetSize(math.min(150 * t, inner - 130 * t), 20 * t)
            p.tipMove:ClearAllPoints(); p.tipMove:SetPoint("TOPLEFT", 22 + 240 * t, -y); p.tipMove:SetSize(96 * t, 20 * t)
            p.tipMove:SetShown(p.view ~= "thr" and 22 + 336 * t <= inner)
            y = y + 26 * t
        elseif g[5] == "play" then
            local per = math.max(1, math.min(7, math.floor((inner - 20) / (100 * t))))
            for j, eb in ipairs(p.play) do
                local cx, ry = ((j - 1) % per) * 100 * t, y + math.floor((j - 1) / per) * 24 * t
                at(eb.label, 16 + cx, -ry - 5 * t); eb:ClearAllPoints(); eb:SetPoint("TOPLEFT", 16 + cx + 32 * t, -ry); eb:SetSize(60 * t, 20 * t)
            end
            y = y + math.ceil(7 / per) * 24 * t
        elseif g[5] == "clean" then
            at(p.reset, 16, -y); p.reset:SetSize(130 * t, 22 * t)
            y = y + 28 * t
            at(p.clearInv, 16, -y); p.clearInv:SetSize(math.min(inner - 36, 170 * t), 22 * t)
            local keepAt = 22 + math.min(inner - 36, 170 * t)
            if keepAt + 80 * t > inner - 12 then y = y + 26 * t; at(p.keepInv, 16, -y) else at(p.keepInv, keepAt, -y) end
            p.keepInv:SetSize(80 * t, 22 * t)
            y = y + 26 * t
            at(p.invNote, 16, -y); p.invNote:SetWidth(inner - 36); y = y + high(p.invNote) + 6 * t
        end
        y = y + 6 * t
        b.place(4, -top, inner - 8, y - top)
        y = y + 8 * t
    end
    at(p.help, 4, -y); p.help:SetWidth(inner - 8)
    y = y + high(p.help) + 8 * t
    at(p.version, 4, -y)
    p.body:SetSize(inner, y + 24 * t)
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
    p.alt:SetText(ns.DB.bankAlt or "None")
    p.tipAt:SetText(({ window = "Beside the window", cursor = "Beside the cursor", fixed = "At a fixed spot" })[ns.DB.ui.tipAt or "window"])
    if not p.salvBox:HasFocus() then p.salvBox:SetText(tostring(ns.DB.ui.salvPct or 50)) end
    local stxt = ns.SalvagerText and ns.SalvagerText() or ""
    if p.salvText:GetText() ~= stxt then p.salvText:SetText(stxt) end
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
        local sw = math.min(96 * t, (w - 28 - (#(g[2] or {}) - 1) * 4) / math.max(1, #(g[2] or {})))
        for k, s in ipairs(g[2] or {}) do
            local b = f.subs[g[1] .. "/" .. s[1]]
            if b then at(b, 14 + (k - 1) * (sw + 4), -top + 2); b:SetSize(sw, sh) end
        end
    end
    local subTop = top + sh + 4
    local high = h - subTop
    for _, name in ipairs(PAGES) do
        local g = groupOf(name)
        if f[name] then at(f[name], 0, -((g and #g[2] > 1) and subTop or top)); f[name]:SetPoint("BOTTOMRIGHT") end
    end
    local low = h - top                                                               -- pages with a button of their own
    TRADE_ROWS, BANK_ROWS, CRAFT_ROWS = fitList(f.Trades, w, high, t), fitList(f.Bank, w, high, t), fitList(f.Crafting, w, high, t)
    f.Cycles.rowsFit = fitList(f.Cycles, w, high, t)
    AUCTION_ROWS = fitList(f.Auctions, w, high, t)
    local sw, sh2 = splitPane(f.Shopping, w, high, t)
    local iw, ih = splitPane(f.Investments, w, high, t)
    STOCK_ROWS, SHOP_ROWS, INVEST_ROWS = fitList(f.Stock, w, high, t), fitList(f.Shopping, sw, sh2, t), fitList(f.Investments, iw, ih, t)
    TODAY_ROWS, RECIPE_ROWS = fitList(f.Today, w, high, t), fitList(f.Recipes, w, high, t)
    f.Board.rowsFit, f.Real.rowsFit = fitList(f.Board, w, high, t), fitList(f.Real, w, high, t)
    f.Account.rowsFit, f.Ledger.rowsFit = fitList(f.Account, w, high, t), fitList(f.Ledger, w, high, t)
    fitSell(f.Sell, w, low, t)
    if f.Professions then f.Professions.P.layout(12, 0, w - 24, high - 24, t) end
    fitKits(f.Kits, w, high, t)
    at(f.Results.body, 14, -4, -14)
    local e = f.Export
    at(e.help, 14, -2, -14); at(e.scroll, 14, -36 * t); e.scroll:SetPoint("BOTTOMRIGHT", -32, 14); e.box:SetWidth(w - 50)
    fitSettings(f.Settings, w, high, t)
end

---------------------------------------------------------------------------------------------------
-- 127. The Ledger: Account (what everything is worth, by character, and a bar for each day) and Transactions (every
-- record, with filters and totals, and the filtered rows as CSV to copy).
local LF = {}
local PERIODS = { { "Today", "today" }, { "Yesterday", "yesterday" }, { "7 days", "week" }, { "30 days", "month30" }, { "This month", "thismonth" }, { "All", "all" }, { "From... to...", "custom" } }
local PL = { { "Profit and loss" }, { "Profit only", "profit" }, { "Losses only", "loss" } }
local function dayStart(words)
    local y, m, d = tostring(words or ""):match("(%d%d%d%d)%-(%d%d?)%-(%d%d?)")
    if not y or not time then return nil end
    return time({ year = tonumber(y), month = tonumber(m), day = tonumber(d), hour = 0 })
end
-- 163. The Action board: one table of what to do, when, with the profit after costs and the evidence.
local function boardPage()
    local B = listPage("Board", function() end)
    B.check = button(B, "Check prices", function()
        local rows = {}
        for _, x in ipairs((ns.BoardRows())) do if x.act == "Buy" and not x.dropped then rows[#rows + 1] = { id = x.id } end end
        ns.ShopCheck(rows, say(B))
    end)
    function B.head(w, t)
        B.check:ClearAllPoints(); B.check:SetPoint("TOPRIGHT", -12, 0); B.check:SetSize(100 * t, 20 * t)
        at(B.note, 14, -2 * t, -120 * t)
        return 44 * t
    end
    local function grey(x, s) return (x.dropped or x.stale) and ("|cff777777" .. tostring(s):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "") .. "|r") or s end
    B.table = ns.Table(B, {
        { "when", "When", wide = 82, keep = 7, get = function(x) if x.heading then return "|cffd8c98a" .. x.name .. "|r" end
            if x.fold then return "" end
            if x.speculative then return "|cff999999No date|r" end
            if x.calendar then return x.at <= ns.now() and "|cff8fd0aeOn now|r" or ns.BoardWhen(x.at, ns.now()) end
            if x.held then                                                       -- 198, 200, 202: when to post it, and why now
                local p = x.post or {}
                local away = p.away and ("|cffffb060" .. p.away:gsub("^%l", string.upper) .. "|r · ") or ""
                if p.advice and p.advice.mode == "cut" then                     -- 219: below break-even, by its exit plan
                    if p.ready then return away .. "|cffffb060Sell now at a loss|r |cffaaaaaa· " .. (p.why or "") .. "|r" end
                    return away .. "|cffffb060" .. (p.advice.wait or ("Sell " .. ns.BoardWhen(p.at, ns.now()))) .. "|r"
                end
                if p.advice and not p.ready then return away .. (p.advice.wait or ("Hold to " .. ns.BoardWhen(p.at, ns.now()))) end
                if p.ready then return away .. "|cff8fd0aePost now|r |cffaaaaaa· " .. p.why .. "|r" end
                if x.hold and x.hold.status == "Holding" then return away .. "Hold to " .. ns.BoardWhen(x.at, ns.now()) end
                if p.window and p.window:find("eve") then return away .. "Post " .. p.window end
                return away .. "Post " .. ns.BoardWhen(p.at or x.at, ns.now()) .. (p.window and (" |cffaaaaaa(best " .. p.window .. ")|r") or "")
            end
            return grey(x, x.anyTime and (ns.BoardWhen(x.at, ns.now()):match("^%a+") .. " (any time)") or ns.BoardWhen(x.at, ns.now())) end },
        { "act", "Do", wide = 40, keep = 8, get = function(x) if x.heading or x.fold then return "" end; if x.calendar or x.speculative then return "|cff80c8ff" .. x.act .. "|r" end; return grey(x, (x.act == "Buy" and "|cff8fd0aeBuy|r" or x.act == "Make" and "|cffe0a0ffMake|r" or x.act == "Learn" and "|cff80c8ffLearn|r" or "|cffffd100Post|r")) end },
        { "name", "Item", wide = 130, keep = 99, get = function(x)
            if x.heading then return "" end
            if x.fold then return "|cff999999" .. x.name .. "|r" end
            if x.calendar then return "|cffffffff" .. x.name .. "|r" .. (x.confirmed == true and " |cff8fd0ae(in game calendar)|r" or x.confirmed == false and " |cffffb060(not in game calendar)|r" or "") end
            if x.speculative then return "|cffaaaaaa" .. x.name .. "|r" end
            local unread = x.trade and x.trade.recipe == "unread"
            local who = x.act == "Make" and x.who and (unread and (" |cffffb060(open %s's %s window to check)|r"):format(x.who, x.trade.prof or "profession")
                or " |cffaaaaaa(" .. x.who .. ")|r") or ""                                                                  -- 188: who makes it
            local de = x.trade and (x.trade.strat == "disenchant" or x.trade.strat == "buyde") and " |cffc8a0ff→ disenchant at the Salvager|r" or ""  -- 191, 214
            return grey(x, "|cffffffff" .. x.name .. "|r" .. who .. de .. (x.new and " |cff66ccffNew|r" or "") .. (x.moved and " |cffffb060Moved|r" or "")) end },
        { "n", "Amount", wide = 48, keep = 6, right = true, box = true, plain = function(x) return x.n and grey(x, tostring(x.n)) or "" end },   -- 216: buys have a box
        { "price", "Price", wide = 70, keep = 5, right = true, get = function(x) if x.act == "Learn" then return x.price and "recipe " .. ns.Money(x.price) or "" end; if x.act == "Make" then return x.cost and grey(x, "costs " .. ns.Money(x.cost)) or "" end; if x.act == "Buy" then return x.limit and grey(x, "up to " .. ns.Money(x.limit)) or "" end; return x.price and grey(x, ns.Money(x.price)) or "" end },
        { "profit", "Profit", wide = 64, keep = 9, right = true, val = function(x) return num(x.profit) end, get = function(x) return x.profit and grey(x, ns.Signed(math.floor(x.profit))) or "" end },
        { "evidence", "Evidence", wide = 80, keep = 4, get = function(x) if x.heading or x.calendar or x.fold then return "" end; if x.speculative then return "|cff999999Speculative|r" end
            if x.dropped then return "|cff999999" .. (x.short or "Dropped") .. "|r" end; if x.stale then return "|cff999999Over limit|r" end; if x.held then return "|cffaaaaaapaid " .. ns.Money(math.floor(num(x.hold and x.hold.each) + .5)) .. (x.hold and x.hold.lots and #x.hold.lots > 1 and " avg" or "") .. "|r" end; return ns.EvidenceLabel(x.evidence) end },
    }, { name = "board", button = 60, nosort = true,
        heading = function(x) return x.heading and ("|cffd8c98a" .. tostring(x.name or "") .. "|r") or nil end,       -- 197: words, never true
        click = function(x) if x.fold then ns.DB.ui.showDropped = not ns.DB.ui.showDropped or nil; ns.Refresh() end end,      -- 185
        -- 216: a buy's amount: the recommendation, lowered by you if you like (never above it), shared with the Trades page
        box = function(x) return x.act == "Buy" and not x.dropped and not x.stale and not x.heading and (x.trade or x.cycle) and x.n or nil end,
        typed = function(x, n)
            local key = x.trade and x.trade.key or x.cycle and x.cycle.key
            if not key then return end
            local most = x.cycle and num(x.cycle.suggested) or num(x.trade and (x.trade.cap or x.trade.units))
            if x.trade and ns.DB.amount[key] then most = math.max(most, num(x.trade.cap)) end
            ns.SetAmount(key, n and math.min(n, most > 0 and most or n) or nil); said = nil; ns.Refresh()
        end,
        state = function(x) return (x.dropped or x.stale) and nil or x.act == "Buy" and x.part == 1 and "good" or x.held and x.post and x.post.ready and "warn" or nil end,
        tip = function(x)
            if x.fold then return "Dropped actions", { "Planned actions that stopped paying for a real reason: over the limit, the record stopped paying, or the new prices no longer make it pay. Click to show or hide them." } end
            if x.dropped then return x.name, { x.dropped .. "." } end
            if x.calendar then
                return x.name, { ("%s to %s."):format(date("%A %d %b %H:%M", x.at), date("%A %d %b %H:%M", x.ends)),
                    x.confirmed == true and "The in-game calendar lists it." or x.confirmed == false and "|cffffb060The in-game calendar doesn't list it on that day: check the date.|r" or "Open the in-game calendar once to check this date.",
                    "Buys for it show on the board in the week before, once a past event of this kind has paid." }
            end
            if x.speculative then
                local t = { x.name, "|cffaaaaaaSpeculative: announced or on the test realm, with no live date. Notes only; the board never suggests buying on it, and it's dropped when the change goes live.|r" }
                if x.ids then local names = {}; for k, i in ipairs(x.ids) do if k > 8 then break end; names[#names + 1] = ns.GoodName(i) end; if #names > 0 then t[#t + 1] = "Names: " .. table.concat(names, ", ") end end
                return x.posted and ("Test realm note, " .. date("%d %b", x.posted)) or "Announced", t
            end
            local t = { ("%s %s %s · %s."):format(x.act, x.n or "", x.name, x.act == "Buy" and ("no more than %s each"):format(ns.Money(x.limit or 0)) or x.act == "Make" and ("about %s each to make"):format(ns.Money(x.cost or 0)) or ("at %s each"):format(ns.Money(x.price or 0))) }
            if x.stale then t[#t + 1] = "|cffff7060" .. x.stale .. ".|r" end
            if x.moved then t[#t + 1] = "|cffffb060" .. x.moved .. ".|r" end
            if x.profit then t[#t + 1] = ("Profit after the cut, deposits and usual relists: %s."):format(ns.Signed(math.floor(x.profit))) end
            if x.note and x.note ~= "" then t[#t + 1] = x.note end
            if x.evidence then t[#t + 1] = ns.EvidenceLine(x.evidence) end
            local warn = x.act == "Buy" and x.n and num(x.n) > 0 and ns.RelistWarn(x.id, num(x.profit) / num(x.n)) or nil
            if warn then t[#t + 1] = warn end
            if x.hold and x.hold.lots and #x.hold.lots > 1 then                                   -- 199: each lot
                for _, l in ipairs(x.hold.lots) do t[#t + 1] = ("%d bought for %s each, %s."):format(math.floor(l.n + .5), ns.Money(math.floor(l.each + .5)), l.status) end
            end
            if x.post and x.post.deadline then t[#t + 1] = ("Plan ends %s."):format(date("%A %d %b %H:%M", x.post.deadline)) end
            if x.post and x.post.advice then for _, l in ipairs(x.post.advice.lines) do t[#t + 1] = l end end      -- 219
            if x.held and ns.UsedInBags then                                                      -- 221
                local u, w = ns.UsedInBags(x.id)
                if u > 0 then t[#t + 1] = ("|cffffb060%d partly used (%s): can't be listed, so it's kept for your own use and left out of this trade.|r"):format(u, w or "used") end
            end
            if x.hold and x.hold.exit then for _, l in ipairs(x.hold.exit.lines) do t[#t + 1] = l end end
            for _, l in ipairs(ns.SpeculativeFor(x.id) or {}) do t[#t + 1] = l end
            return x.name, t
        end,
        item = function(x) return not x.heading and not x.fold and num(x.id) > 0 and not x.speculative and x.id or false end,
        buttons = {
            { function(x) local o = ns.Offer(); if x.act == "Buy" then return o and o.id == x.id and o.stage == "offer" and "Confirm" or "Buy" end; return x.act == "Make" and "Make" or "Post" end,
              function(x) return not x.heading and not x.fold and not x.dropped and not x.stale and (x.held or x.part == 1 and (x.act == "Make" or x.act == "Buy" and ns.atAuctionHouse and not (x.trade and x.trade.strat == "buyde"))) end,
              function(x)
                  if x.act == "Make" then said = ns.AddJob(x.id, num(x.n), "Action board"); ns.Refresh()
                  elseif x.act == "Buy" then ns.TradeBuy(x.trade or x.cycle, say(B))
                  else said = ns.ListInvestment(x.id); ns.Refresh() end
              end,
              look = function(x) local o = ns.Offer(); if x.act == "Buy" and o and o.id == x.id and o.stage == "offer" then return o.warn and "warn" or nil end
                  if x.held and x.post and x.post.away then return "dim" end                               -- 204: not in these bags
                  if x.held and not (x.post and x.post.ready) then return "warn" end                        -- posting before its time: you can, in orange
                  if x.held and x.post and x.post.advice and x.post.advice.mode == "cut" then return "warn" end end,   -- 219: at a loss
              tip = function(x) return x.act, { x.act == "Buy" and "First click asks the auction house for the price; Confirm buys." or x.act == "Make" and "Adds it to your crafting list; the shopping list gets what it needs."
                  or x.post and not x.post.ready and ("Puts it on the Sell page at its planned price. |cffffb060Early: its plan says %s; posting now will likely sell below the target or not at all.|r"):format(x.post.window or ns.BoardWhen(x.post.at, ns.now()))
                  or x.post and x.post.price and ("Puts it on the Sell page at %s%s."):format(ns.Money(x.post.price), x.post.advice and x.post.advice.mode == "cut" and ", at a loss, by its exit plan" or "")
                  or "Puts it on the Sell page at its planned price." } end },
            { "Search", function(x) return not x.heading and not x.fold and not x.calendar and not x.speculative and ns.atAuctionHouse end, function(x) said = ns.ShopSearch(x.act == "Learn" and x.recipe and x.recipe.item or x.name); ns.Refresh() end,
              tip = function() return "Search", { "Shows it in the auction house window." } end } } })
end

-- 166, 167. Real results by kind: each sale matched to the purchases it came from, beside the practice record; discipline on top.
local PRACTICE = { timed1 = 1, timed3 = 3, timed7 = 7, week = "week" }
local function realPage()
    local R = listPage("Real", function() end)
    function R.head(w, t) at(R.note, 14, -2 * t, -14); return 44 * t end
    local function pct(v) return v and ((v >= 0 and "+" or "") .. math.floor(v + .5) .. "%") or "–" end
    R.table = ns.Table(R, {
        { "kind", "Kind", wide = 110, keep = 99, get = function(x) return "|cffffffff" .. (ns.KIND_NAME[x.k] or x.k) .. "|r" end },
        { "n", "Trades", wide = 46, keep = 8, right = true, val = function(x) return x.n end, get = function(x) return tostring(x.n) end },
        { "won", "Paid", wide = 40, keep = 5, right = true, val = function(x) return x.won end, get = function(x) return tostring(x.won) end },
        { "profit", "Profit", wide = 70, keep = 9, right = true, val = function(x) return x.profit end, get = function(x) return ns.Signed(math.floor(x.profit)) end },
        { "ret", "Return", wide = 50, keep = 7, right = true, val = function(x) return x.ret end, get = function(x) return pct(x.ret) end },
        { "practice", "Practice", wide = 56, keep = 4, right = true, val = function(x) return x.practice or -999 end, get = function(x) return pct(x.practice) end },
        { "off", "Off plan", wide = 52, keep = 3, right = true, get = function(x) return x.off > 0 and "|cffffb060" .. x.off .. "|r" or "0" end },
    }, { name = "real",
        state = function(x) return x.ret >= 10 and "good" or x.ret < 0 and "bad" or "warn" end,
        tip = function(x)
            local t = { ("%d finished trade%s in 30 days: %d paid, %s on %s spent."):format(x.n, x.n == 1 and "" or "s", x.won, ns.Signed(math.floor(x.profit)), ns.Money(math.floor(x.spent))) }
            if x.practice then t[#t + 1] = ("Practice trades of this kind returned %s after costs."):format(pct(x.practice)) end
            if x.off > 0 then t[#t + 1] = ("|cffffb060%d were bought off plan (not through a Buy button): they don't count for or against a pattern.|r"):format(x.off) end
            for _, it in ipairs(x.top) do t[#t + 1] = ("%s: %s"):format(ns.GoodName(it.id), ns.Signed(math.floor(it.profit))) end
            return ns.KIND_NAME[x.k] or x.k, t
        end })
end
local function drawReal()
    local p = win.Real
    local list = keep("real", function()
        local real, out = ns.RealResults(30 * 86400), {}
        for k, K in pairs(real.kinds) do
            local h = MarketTrader_Data.honest and MarketTrader_Data.honest[PRACTICE[k] or k]
            local top, by = {}, {}
            for _, t in ipairs(real.trades) do if t.kind == k then by[t.id] = (by[t.id] or 0) + t.profit end end
            for id, v in pairs(by) do top[#top + 1] = { id = id, profit = v } end
            table.sort(top, function(a, b) return a.profit > b.profit end)
            out[#out + 1] = { k = k, n = K.n, won = K.won, profit = K.profit, spent = K.spent, off = K.off, ret = K.spent > 0 and K.profit / K.spent * 100 or 0,
                practice = h and num(h[4]) or nil, top = top, id = 0 }
        end
        table.sort(out, function(a, b) return a.profit > b.profit end)
        return out, real
    end)
    local off = span(p, #list, p.rowsFit or 6)
    local d, own = ns.Discipline(30 * 86400), ns.RealResults(30 * 86400).own
    p.note:SetText(("Discipline: %d buys on plan, %d off plan, %d planned buys missed (missed ones don't count against an item).\n|cffaaaaaa%s|r"):format(d.on, d.off, d.missed,
        own.sold + own.back > 0 and ("Your own listings: %d sold, %d came back (%d%% sold). Sale chances elsewhere are estimates."):format(own.sold, own.back, math.floor(own.sold / (own.sold + own.back) * 100 + .5))
        or (#list == 0 and "No finished trades yet: a trade counts once all of it has sold." or "A trade counts once all of it has sold; failed listings' deposits are included.")))
    p.table.fill(list, off)
end

local function drawBoard()
    local p = win.Board
    -- A fault in working out the board must never leave it blank: say so, and show what can be shown.
    local okB, list, spend = pcall(keep, "board", ns.BoardRows)
    if not okB then
        p.note:SetText("|cffff7060The board couldn't be worked out:|r " .. tostring(list):sub(1, 160) .. "\nTrades > Suggestions still lists the buys.")
        p.table.fill({}, 0); return
    end
    local off = span(p, #list, p.rowsFit or 6)
    local gold = num(GetMoney and GetMoney() or 0)
    local nowN = 0; for _, x in ipairs(list) do if not x.heading and x.part == 1 and not x.dropped and not x.stale then nowN = nowN + 1 end end
    p.check:SetEnabled(ns.atAuctionHouse and true or false)
    local coming = "Profit is after the cut, deposits and usual relists. Greyed: no longer pays, with why on hover."
    for _, ev in ipairs(MarketTrader_Data.calendar or {}) do            -- 173: the next event
        if ev[1] > ns.now() then coming = ("Next event: %s, %s."):format(ev[3], date("%a %d %b", ev[1])) .. " Profit is after all costs."; break end
    end
    local unread = {}                                                    -- 188: crafts shown only because a recipe list hasn't been read
    for _, x in ipairs(list) do if x.trade and x.trade.recipe == "unread" and x.who then unread[x.who .. "'s " .. (x.trade.prof or "")] = true end end
    local names = {}; for k in pairs(unread) do names[#names + 1] = k end
    table.sort(names)
    if #names > 0 then coming = "|cffffb060Open " .. table.concat(names, " and ") .. " window once, so crafts you don't know drop off.|r" end
    p.note:SetText(said or ("%d to do now · buys here would use %s of your %s · prices %s old\n|cffaaaaaa%s|r"):format(
        nowN, ns.Money(math.floor(spend)), ns.Money(gold), ns.AgeText and MarketTrader_Data.ts and (ns.AgeText(MarketTrader_Data.ts):gsub(" ago", "")) or "?", coming))
    p.table.fill(list, off)
end

-- 159. Weekly cycles: buy on the cheap weekday, sell on the dear one; only the ones honest practice says have paid.
local function cyclesPage()
    local C = listPage("Cycles", function() end)
    C.all = CreateFrame("CheckButton", nil, C, "UICheckButtonTemplate")
    C.all.label = text(C, "small"); C.all.label:SetText("Also show unproven ones")
    C.all:SetScript("OnClick", function(b) ns.DB.ui.unproven = b:GetChecked() and true or nil; page = 1; ns.Changed(); ns.Refresh() end)
    function C.head(w, t)
        placeTick(C.all, 12, 0, 220 * t, t)
        at(C.note, 14, -26 * t, -12)
        return 54 * t
    end
    C.table = ns.Table(C, {
        { "name", "Item", wide = 130, keep = 99, get = function(x) return "|cffffd100" .. x.name .. "|r " .. (x.proven == 1 and "|cff8fd0aeStrong|r" or x.proven == 3 and "|cffffb060Early|r" or "|cffff7060Not paying|r") end },
        { "now", "Now", wide = 110, keep = 9, val = function(x) return x.rank end, get = function(x) return x.now end },
        { "buy", "Cheap", wide = 64, keep = 6, val = function(x) return x.toBuy end, get = function(x) return ns.WEEKDAYS[x.cheap + 1]:sub(1, 3) .. " " .. ns.Money(x.low) end },
        { "sell", "Dear", wide = 64, keep = 6, val = function(x) return x.toSell end, get = function(x) return ns.WEEKDAYS[x.dear + 1]:sub(1, 3) .. " " .. ns.Money(x.high) end },
        { "swing", "Swing", wide = 44, keep = 8, right = true, val = function(x) return x.swing end, get = function(x) return ("%d%%"):format(math.floor(x.swing + .5)) end },
        { "held", "Weeks", wide = 40, keep = 3, right = true, get = function(x) return ("%d/%d"):format(x.held, x.weeks) end },
        { "hold", "You have", wide = 50, keep = 4, right = true, val = function(x) return x.hold end, get = function(x) return x.hold > 0 and tostring(x.hold) or "|cff555555–|r" end },
        { "n", "Buy", wide = 44, keep = 7, box = true },                                       -- 176: how many, never more than suggested
    }, { name = "cycles", button = 60,
        state = function(x) return x.notCheap and "warn" or x.toBuy == 0 and (x.early and "warn" or "good") or x.hold > 0 and x.toSell <= 2 and "warn" or nil end,
        box = function(x) return x.toBuy == 0 and not x.notCheap and x.units or nil end,
        typed = function(x, n) ns.SetAmount(x.key, n and math.min(n, x.suggested) or nil); said = nil; ns.Refresh() end,
        tip = function(x)
            local t = { ("Usually cheapest on %s (about %s) and dearest on %s (about %s): a %d%% swing, the same way in %d of %d weeks."):format(ns.WEEKDAYS[x.cheap + 1], ns.Money(x.low), ns.WEEKDAYS[x.dear + 1], ns.Money(x.high), math.floor(x.swing + .5), x.held, x.weeks),
                (x.proven == 1 and "|cff8fd0aeHonest practice: %s.|r" or "|cffffb060Honest practice: %s.|r"):format(x.why ~= "" and x.why or "no record yet"),
                ("Buy up to %d, no more than %s each (a twentieth of a day's sales, and no more than the %s usually listed at that price); list them the day before %s or on it."):format(x.suggested, ns.Money(x.limit), x.there > 0 and tostring(x.there) or "number", ns.WEEKDAYS[x.dear + 1]),
                "After the 5% cut and undercutting, a 20% swing leaves about 10-12%." }
            -- 179: why the limit is what it is; 174: today's price; 176: Early's warning
            t[#t + 1] = ("Limit %s: the lower of %s (still makes the margin at %s's price) and %s (doesn't lose if the cycle fails and it sells at its usual price), after the cut and the usual failed listings."):format(
                ns.Money(x.limit), ns.Money(x.worth), ns.WEEKDAYS[x.dear + 1], ns.Money(x.safe))
            if x.today then t[#t + 1] = (x.today > x.limit and "|cffffb060Today: %s%s, over the limit. Don't buy; the cycle may not hold this week.|r" or "|cff8fd0aeToday: %s%s, within the limit.|r"):format(ns.Money(x.today), x.live and " (live)" or "") end
            if x.early then t[#t + 1] = "|cffffb060Early: only checked against the past weeks it was found in, not yet judged on a live week. Half the usual amount; lower it in the Buy box if you like.|r" end
            local potion, day = ns.CycleMakes(x.id)
            if potion then t[#t + 1] = ("Makes %s, which also cycles: dearest on %s."):format(potion, day) end
            return x.name, t
        end,
        item = function(x) return x.id end,
        buttons = {
            { function(x) local o = ns.Offer(); return o and o.id == x.id and o.stage == "offer" and "Confirm" or "Buy" end,
              function(x) return x.toBuy == 0 and not x.notCheap and x.units > 0 end, function(x) ns.TradeBuy(x, say(C)) end,
              look = function(x) local o = ns.Offer(); if o and o.id == x.id and o.stage == "offer" then return o.warn and "warn" or nil end; if x.early then return "warn" end end,
              tip = function(x)
                  local t = { ("Up to %d at no more than %s each. It goes on Investments to sell on %s."):format(x.units, ns.Money(x.limit), ns.WEEKDAYS[x.dear + 1]), "First click asks the auction house for the price; Confirm buys." }
                  if x.early then table.insert(t, 1, "|cffffb060Early: not yet proven on a live week. Buy only what you're happy to risk.|r") end
                  return "Buy", t end },
            { "Search", function() return ns.atAuctionHouse end, function(x) said = ns.ShopSearch(x.name); ns.Refresh() end,
              tip = function(x) return "Search", { "Shows it in the auction house window." } end } } })
end

local function drawCycles()
    local p = win.Cycles
    local list = keep("cycles", ns.CycleRows)
    local off = span(p, #list, p.rowsFit or 6)
    p.all:SetChecked(ns.DB.ui.unproven and true or false)
    local today, buy, sell = ns.Weekday(), 0, 0
    local dear = 0
    for _, x in ipairs(list) do if x.notCheap then dear = dear + 1 elseif x.toBuy == 0 then buy = buy + 1 elseif x.hold > 0 and x.toSell <= 2 then sell = sell + 1 end end
    local h = MarketTrader_Data.honest and MarketTrader_Data.honest.week
    p.note:SetText(said or not MarketTrader_Data.weekly and "Run \"Update prices\" to load these." or ("%s: %d to buy today%s, %d to sell soon, of %d weekly cycles.%s"):format(ns.WEEKDAYS[today + 1], buy,
        dear > 0 and (" (%d more not cheap today)"):format(dear) or "", sell, #list,
        h and h[1] > 0 and (" |cffaaaaaaHonest practice: %d trades, %s%d%% on average.|r"):format(h[1], num(h[4]) >= 0 and "+" or "", math.floor(num(h[4]) + .5)) or ""))
    p.table.fill(list, off)
end

local function ledgerPages()
    -- Account
    local A = listPage("Account", function() end)
    A.bars = {}
    A.chartTitle = text(A, "small")
    function A.bar(i)
        local b = A.bars[i]
        if not b then
            b = CreateFrame("Frame", nil, A); b:EnableMouse(true)
            b.fill = b:CreateTexture(nil, "ARTWORK"); b.fill:SetPoint("BOTTOMLEFT"); b.fill:SetPoint("BOTTOMRIGHT")
            b:SetScript("OnEnter", function()
                local r = b.r; if not r then return end
                ns.ShowTip(b, "ANCHOR_TOP", date("%a %d %b", r.day), { ("Total %s"):format(ns.Money(r.total)), ("Gold %s · goods %s · auctions %s"):format(ns.Money(r.gold), ns.Money(r.goods), ns.Money(r.auctions)), "|cffaaaaaaGoods at today's prices.|r" })
            end)
            b:SetScript("OnLeave", function() GameTooltip:Hide() end)
            A.bars[i] = b
        end
        return b
    end
    A.period = button(A, "", function() ns.Menu(A.period, { { "14 days", 14 }, { "30 days", 30 }, { "90 days", 90 } }, LF.days or 30, function(v) LF.days = v; ns.Refresh() end) end)
    function A.head(w, t)
        at(A.period, 12, 0); A.period:SetSize(90 * t, 20 * t)
        at(A.chartTitle, 110 * t, -4 * t, -12)
        A.chart = { 14, -26 * t, w - 28, 110 * t }
        at(A.note, 14, -142 * t, -12)
        return 166 * t
    end
    A.table = ns.Table(A, {
        { "who", "Character", wide = 100, keep = 99, get = function(x) return "|cffffd100" .. x.who .. "|r" .. (x.who == ns.char and " |cffaaaaaa(you)|r" or "") end },
        { "gold", "Gold", wide = 70, keep = 9, right = true, val = function(x) return x.gold end, get = function(x) return ns.Money(x.gold) end },
        { "goods", "Goods", wide = 70, keep = 8, right = true, val = function(x) return x.goods end, get = function(x) return ns.Money(math.floor(x.goods)) end },
        { "auctions", "Auctions", wide = 66, keep = 7, right = true, val = function(x) return x.auctions end, get = function(x) return x.auctions > 0 and ns.Money(x.auctions) or "|cff555555–|r" end },
        { "mail", "Mail", wide = 60, keep = 6, right = true, val = function(x) return x.mail end, get = function(x) return x.mail > 0 and ns.Money(math.floor(x.mail)) or "|cff555555–|r" end },
        { "total", "Total", wide = 76, keep = 10, right = true, val = function(x) return x.total end, get = function(x) return "|cffffffff" .. ns.Money(math.floor(x.total)) .. "|r" end },
        { "seen", "Seen", wide = 70, keep = 4, val = function(x) return x.at or 0 end, get = function(x) return x.at and ns.AgeText and ns.AgeText(x.at) or "–" end },
    }, { name = "account", item = false,
        tip = function(x) return x.who, { ("Gold %s, last seen %s."):format(ns.Money(x.gold), x.at and date("%a %H:%M", x.at) or "never"), "Goods are valued at today's cheapest price, or a vendor's when that is higher." } end })
    -- Transactions
    local L = listPage("Ledger", function() end)
    L.period = button(L, "", function() ns.Menu(L.period, PERIODS, LF.period or "week", function(v) LF.period, page = v, 1; ns.Refresh() end) end)
    L.kind = button(L, "", function()
        local options = { { "All types" } }
        for _, k in ipairs(ns.LEDGER_KINDS) do options[#options + 1] = { ((LF.kinds and LF.kinds[k]) and "|cff8fd0ae+ |r" or "   ") .. k, k } end
        ns.Menu(L.kind, options, nil, function(v)
            if not v then LF.kinds = nil else LF.kinds = LF.kinds or {}; LF.kinds[v] = not LF.kinds[v] or nil; if not next(LF.kinds) then LF.kinds = nil end end
            page = 1; ns.Refresh()
        end)
    end)
    L.who = button(L, "", function()
        local options, names, seen = { { "Everyone" } }, {}, {}
        for _, r in ipairs(ns.LedgerAll()) do if r.who ~= "" and not seen[r.who] then seen[r.who] = true; names[#names + 1] = r.who end end
        table.sort(names); for _, n in ipairs(names) do options[#options + 1] = { n, n } end
        ns.Menu(L.who, options, LF.who, function(v) LF.who, page = v, 1; ns.Refresh() end)
    end)
    L.source = button(L, "", function()
        local options = { { "Any source" } }
        for _, n in ipairs(ns.LedgerSources()) do options[#options + 1] = { n, n } end
        ns.Menu(L.source, options, LF.source, function(v) LF.source, page = v, 1; ns.Refresh() end)
    end)
    L.pl = button(L, "", function() ns.Menu(L.pl, PL, LF.pl, function(v) LF.pl, page = v, 1; ns.Refresh() end) end)
    L.findLabel = text(L, "small"); L.findLabel:SetText("Item")
    L.find = editBox(L, function(words) LF.find, page = words, 1; ns.Refresh() end)
    L.leastLabel = text(L, "small"); L.leastLabel:SetText("At least")
    L.least = moneyBox(L, function(words) LF.least, page = ns.ParseMoney(words or ""), 1; ns.Refresh() end)
    L.fromLabel, L.toLabel = text(L, "small"), text(L, "small"); L.fromLabel:SetText("From"); L.toLabel:SetText("to")
    L.from = editBox(L, function(words) LF.fromDay, page = words, 1; ns.Refresh() end)
    L.to = editBox(L, function(words) LF.toDay, page = words, 1; ns.Refresh() end)
    L.csv = button(L, "Copy as CSV", function()
        local list = ns.LedgerRows(L.filters())
        report = { text = ns.LedgerCSV(list), name = "the ledger (" .. #list .. " rows)" }
        tab, page, said = "Export", 1, nil; ns.Refresh()
    end)
    function L.filters()
        local f = { kinds = LF.kinds, who = LF.who, source = LF.source, pl = LF.pl, find = LF.find, least = LF.least }
        if LF.period == "custom" then f.from = dayStart(LF.fromDay) or 0; local e = dayStart(LF.toDay); f.to = e and e + 86400 or nil
        else f.from, f.to = ns.LedgerRange(LF.period or "week") end
        return f
    end
    function L.head(w, t)
        local x, y = 12, 0
        local custom = LF.period == "custom"
        local items = { { L.period, 96 }, { L.kind, 110 }, { L.who, 100 }, { L.source, 110 }, { L.pl, 110 }, { L.csv, 92 } }
        for _, o in ipairs(items) do
            local bw = math.min(o[2] * t, w - 24)
            if x > 12 and x + bw > w - 12 then x, y = 12, y - 24 * t end
            at(o[1], x, y); o[1]:SetSize(bw, 20 * t); x = x + bw + 4
        end
        x, y = 12, y - 24 * t
        local fw = math.min(130 * t, w - 24 - 34 * t)
        at(L.findLabel, x + 2, y - 4 * t); L.find:ClearAllPoints(); L.find:SetPoint("TOPLEFT", x + 32 * t, y); L.find:SetSize(fw, 20 * t)
        x = x + 36 * t + fw
        local lw2 = math.max(80 * t, L.least:Needs(20 * t) + 10)
        if x + 52 * t + lw2 > w - 12 then x, y = 12, y - 24 * t end
        at(L.leastLabel, x, y - 4 * t); L.least:ClearAllPoints(); L.least:SetPoint("TOPLEFT", x + 52 * t, y); L.least:SetSize(lw2, 20 * t)
        x = x + 58 * t + lw2
        for _, o in ipairs({ L.fromLabel, L.toLabel, L.from, L.to }) do o:SetShown(custom) end
        if custom then
            if x + 230 * t > w - 12 then x, y = 12, y - 24 * t end
            at(L.fromLabel, x, y - 4 * t); L.from:ClearAllPoints(); L.from:SetPoint("TOPLEFT", x + 34 * t, y); L.from:SetSize(80 * t, 20 * t)
            at(L.toLabel, x + 120 * t, y - 4 * t); L.to:ClearAllPoints(); L.to:SetPoint("TOPLEFT", x + 136 * t, y); L.to:SetSize(80 * t, 20 * t)
        end
        y = y - 24 * t
        at(L.note, 14, y - 1, -12)
        return -y + 40 * t
    end
    L.table = ns.Table(L, {
        { "when", "When", wide = 74, keep = 9, val = function(x) return x.at end, get = function(x) return date("%d %b %H:%M", x.at) end },
        { "kind", "Type", wide = 70, keep = 8, get = function(x) local c = (x.code == "S" or x.code == "W") and "8fd0ae" or (x.code == "B" or x.code == "V") and "7fb8ff" or (x.code == "X" or x.code == "C") and "ffb060" or "aaaaaa"; return "|cff" .. c .. x.kind .. "|r" end },
        { "item", "Item", wide = 110, keep = 99, get = function(x) return x.id > 0 and "|cff" .. nameColour(x.id) .. x.name .. "|r" or x.name end },
        { "qty", "Qty", wide = 36, keep = 7, right = true, get = function(x) return tostring(x.qty) end },
        { "each", "Each", wide = 56, keep = 5, right = true, val = function(x) return x.each end, get = function(x) return x.each > 0 and ns.Money(math.floor(x.each)) or "–" end },
        { "total", "Total", wide = 62, keep = 7, right = true, val = function(x) return x.total end, get = function(x) return x.total > 0 and ns.Money(x.total) or "–" end },
        { "fees", "Fees", wide = 50, keep = 4, right = true, val = function(x) return x.fees or 0 end, get = function(x) return num(x.fees) > 0 and ns.Money(x.fees) or "–" end },
        { "profit", "Profit", wide = 60, keep = 8, right = true, val = function(x) return x.profit end, get = function(x) return x.profit and ns.Signed(x.profit) or "–" end },
        { "who", "Character", wide = 70, keep = 6, get = function(x) return x.who end },
        { "source", "Source", wide = 80, keep = 3, get = function(x) return "|cffaaaaaa" .. (x.source or "") .. "|r" end },
    }, { name = "ledger",
        state = function(x) if x.profit then return x.profit >= 0 and "good" or "bad" end; if x.code == "X" or x.code == "C" then return "warn" end end,
        tip = function(x) return x.kind .. ": " .. x.name, { date("%A %d %B %Y, %H:%M", x.at), ("%d for %s%s."):format(x.qty, ns.Money(x.total), num(x.fees) > 0 and (", fees %s"):format(ns.Money(x.fees)) or ""),
            x.profit and ("Profit %s against what you paid (oldest purchases first)."):format(ns.Money(math.abs(math.floor(x.profit)))) or "", x.source ~= "" and x.source and "From: " .. x.source or "" } end })
end
local function drawAccount()
    local p = win.Account
    local list, total = ns.AccountValue()
    local off = span(p, #list, p.rowsFit or 6)
    local d1, d7, d30 = ns.AccountChange()
    local function ch(v, words) return v and ("%s %s"):format(ns.Signed(v), words) or nil end
    local bits = {}
    for _, b in ipairs({ ch(d1, "today"), ch(d7, "this week"), ch(d30, "this month") }) do bits[#bits + 1] = b end
    p.note:SetText(said or ("Account: |cffffffff%s|r%s"):format(ns.Money(math.floor(total)), #bits > 0 and " · " .. table.concat(bits, " · ") or ""))
    p.period:SetText(("Chart: %d days"):format(LF.days or 30))
    p.table.fill(list, off)
    local h = ns.AccountHistory(LF.days or 30)
    local c = p.chart
    for _, b in ipairs(p.bars) do b:Hide() end
    if not c or #h == 0 then p.chartTitle:SetText("No daily records yet: they build up from the hourly snapshots."); return end
    local top, low = 0, math.huge
    for _, r in ipairs(h) do top = math.max(top, r.total); low = math.min(low, r.total) end
    local base = math.max(0, low - (top - low) * .25)
    p.chartTitle:SetText(("Daily account value · high %s · low %s"):format(ns.Money(math.floor(top)), ns.Money(math.floor(low))))
    local bw = c[3] / #h
    for i, r in ipairs(h) do
        local b = p.bar(i)
        b.r = r; b:Show()
        b:ClearAllPoints(); b:SetPoint("BOTTOMLEFT", p, "TOPLEFT", c[1] + (i - 1) * bw, c[2] - c[4]); b:SetSize(math.max(1, bw - 2), c[4])
        local frac = top > base and (r.total - base) / (top - base) or 1
        b.fill:SetHeight(math.max(1, c[4] * frac))
        b.fill:SetColorTexture(.42, .72, .95, i == #h and .95 or .65)
    end
end
local function drawLedger()
    local p = win.Ledger
    local list, sum = ns.LedgerRows(p.filters())
    local off = span(p, #list, p.rowsFit or 6)
    local pname = "7 days"; for _, o in ipairs(PERIODS) do if o[2] == (LF.period or "week") then pname = o[1] end end
    p.period:SetText(pname)
    local kinds = {}; for k in pairs(LF.kinds or {}) do kinds[#kinds + 1] = k end; table.sort(kinds)
    p.kind:SetText(#kinds == 0 and "All types" or #kinds == 1 and kinds[1] or #kinds .. " types")
    p.who:SetText(LF.who or "Everyone"); p.source:SetText(LF.source or "Any source")
    p.pl:SetText(LF.pl == "profit" and "Profit only" or LF.pl == "loss" and "Losses only" or "Profit and loss")
    p.note:SetText(said or #list == 0 and "Nothing recorded for these filters." or ("%d rows · %d sales · %s in · %s spent · %s fees · %s profit · %d expired"):format(sum.n, sum.sales, ns.Money(sum.gold), ns.Money(sum.spent), ns.Money(sum.fees), ns.Signed(sum.profit), sum.expired))
    p.table.fill(list, off)
end

---------------------------------------------------------------------------------------------------
-- 123. The profession browser: recipes on the left, grouped by kind, with profit a craft coloured; the one you pick on the
-- right with its reagents, what it costs and brings, what disenchanting it gives, what learning it costs and how fast that
-- pays back. In the main window (Crafting > Professions) for any character and profession, and beside the game's
-- profession window, where Create works.
local SHOWS = { { "Recipes they know", "known" }, { "Recipes to learn", "learn" }, { "Every recipe", "all" } }
local function stateWords(x)
    return x.state == "known" and "|cff8fd0ae" .. x.who .. " knows it|r" or x.state == "unread" and "|cffffb060" .. x.who .. "? (open the window once)|r"
        or x.state == "learn" and "|cffffd100" .. x.who .. " can learn it|r" or x.state == "skill" and ("|cffaaaaaa%s needs %d (has %d)|r"):format(x.who, x.skill, num(x.has))
        or "|cffaaaaaaNobody: " .. profession(x.prof) .. "|r"
end
local function profPanel(parent, embedded)
    local P = { F = embedded and {} or (type(ns.DB.ui.profPage) == "table" and ns.DB.ui.profPage or {}), embedded = embedded }
    if not embedded then ns.DB.ui.profPage = P.F end
    local F = P.F
    P.first = 1
    P.who = button(parent, "", function()
        local options, names = { { "All characters" } }, {}
        local seen = {}
        for who, t in pairs(ns.DB.prof or {}) do if next(t) and not seen[who] then seen[who] = true; names[#names + 1] = who end end
        for key in pairs(ns.DB.known or {}) do local who = key:match("^(.-)/"); if who and not seen[who] then seen[who] = true; names[#names + 1] = who end end      -- recipes seen, professions not read yet
        table.sort(names); for _, n in ipairs(names) do options[#options + 1] = { n, n } end
        ns.Menu(P.who, options, F.who, function(v) F.who, P.first = v, 1; ns.Refresh() end)
    end)
    P.prof = button(parent, "", function()                                   -- 129: tick several
        local options = { { "Every profession" } }
        for _, p2 in ipairs(ns.PROFS) do options[#options + 1] = { profession(p2), p2 } end
        ns.Menu(P.prof, options, function() return F.profs or {} end, function(v)
            if v == nil then F.profs = nil else F.profs = F.profs or {}; F.profs[v] = not F.profs[v] or nil; if not next(F.profs) then F.profs = nil end end
            F.prof, P.first = nil, 1; ns.ForgetProfessionRows(); ns.Refresh()
        end, true)
    end)
    P.show = button(parent, "", function() ns.Menu(P.show, SHOWS, F.show or "known", function(v) F.show, P.first = v, 1; ns.Refresh() end) end)
    P.findLabel = text(parent, "small"); P.findLabel:SetText("Find")
    P.find = editBox(parent, function(words) F.find, P.first = words, 1; ns.Refresh() end)
    P.scroll = ns.ScrollBar(parent, function(first) P.first = first; ns.ScrollRefresh() end)
    P.table = ns.Table(parent, {
        { "item", "Recipe", wide = 120, keep = 99, get = function(x) return "|cff" .. nameColour(x.id) .. x.name .. "|r" end },
        { "craft", "/craft", wide = 56, keep = 9, right = true, val = function(x) return x.perCraft end, get = function(x) return x.perCraft and ns.Signed(x.perCraft) or "–" end },
        { "hour", "/hour", wide = 60, keep = 6, right = true, val = function(x) return x.perHour end, get = function(x) return x.perHour and (x.realCast and "" or "|cffaaaaaa~|r") .. ns.Signed(x.perHour) or "–" end },
        -- 191: disenchanting is always valued beside the Arcane Salvager; the figure without it is in the detail line
        { "des", "DE+Salv", wide = 56, keep = 5, right = true, val = function(x) return x.deSalvProfit end, get = function(x) return x.deSalvProfit and ns.Signed(x.deSalvProfit) or "" end },
        { "pay", "Pays back", wide = 64, keep = 3, right = true, val = function(x) return x.payback end, get = function(x) return x.payback and ("%d crafts"):format(x.payback) or "" end },
    }, { name = embedded and "profwin" or "professions", nosort = true,
        heading = function(x) return x.head and ("|cffffd100%s %s|r |cffaaaaaa(%d)|r"):format(x.folded and "+" or "-", x.head, x.n) or nil end,
        selected = function(x) return P.sel == x.id end,
        state = function(x) if x.head then return nil end; if x.perCraft == nil then return nil end; return x.perCraft > 0 and "good" or "bad" end,
        click = function(x) if x.head then ns.ToggleProfFold(x.head) else P.sel = x.id end; ns.Refresh() end,
        tip = function(x)
            if x.head then return x.head, { "Click to fold or open this group." } end
            local t = { stateWords(x) }
            if x.realWords then t[#t + 1] = x.realWords end
            for _, l in ipairs(ns.SourceLines(x.id)) do t[#t + 1] = l end
            return x.name, t
        end })
    -- the recipe you picked
    local d = CreateFrame("Frame", nil, parent); P.detail = d
    d.back = d:CreateTexture(nil, "BACKGROUND"); d.back:SetAllPoints(); d.back:SetColorTexture(1, 1, 1, .03)
    d.icon = d:CreateTexture(nil, "ARTWORK")
    d.name = text(d, "title"); d.name:SetWordWrap(false)
    d.effect = text(d, "dim"); d.effect:SetMaxLines(2)
    d.state = text(d, "small"); d.state:SetWordWrap(false)
    d.regHead = text(d, "small"); d.regHead:SetText("|cffd8c98aReagents|r")
    d.reg = {}
    for i = 1, 8 do d.reg[i] = text(d, "small"); d.reg[i]:SetWordWrap(false) end
    -- 196: the icon and each reagent line show the game's item tooltip; Shift-click links it, Ctrl-click its price history
    local function hit(over)
        local h = CreateFrame("Button", nil, d); h:SetAllPoints(over)
        h:SetScript("OnEnter", function() if h.id then ns.ShowTip(h, nil, ns.GoodName(h.id), {}, h.id) end end)
        h:SetScript("OnLeave", function() GameTooltip:Hide() end)
        h:SetScript("OnClick", function()
            if not h.id then return end
            if IsShiftKeyDown and IsShiftKeyDown() then
                local link = select(2, C_Item.GetItemInfo(h.id))
                if link and ChatEdit_InsertLink then ChatEdit_InsertLink(link) end
            elseif IsControlKeyDown and IsControlKeyDown() and ns.ShowHistory then ns.ShowHistory(h.id) end
        end)
        return h
    end
    d.iconHit = hit(d.icon)
    d.regHit = {}
    for i = 1, 8 do d.regHit[i] = hit(d.reg[i]) end
    d.money = text(d, "small"); d.money:SetMaxLines(3)
    d.deLine = text(d, "small"); d.deLine:SetMaxLines(2)
    d.learn = text(d, "small"); d.learn:SetMaxLines(4)
    d.keepLabel = text(d, "small"); d.keepLabel:SetText("Keep on hand")
    d.keep = editBox(d, function(words) if P.sel then ns.KeepOnHand(P.sel, tonumber(words) or 0) end end)
    d.track = button(d, "Track", function()
        if not P.sel then return end
        local held = num(C_Item.GetItemCount(P.sel, true))
        local want = (ns.KeepOnHand(P.sel) or 0) - held
        local r = (ns.Recipes(P.sel) or {})[1]
        local per = r and math.max(1, num(r[2])) or 1
        said = ns.AddJob(P.sel, math.max(per, want), embedded and "Profession window" or "Professions"); ns.Refresh()
    end)
    d.count = editBox(d, function() end)
    d.create = button(d, "Create", function() if P.sel then said = nil; ns.CraftNow(P.sel, tonumber(d.count:GetText() or "") or 1, function(m) said = m; ns.Refresh() end) end end)
    d.createAll = button(d, "Create all", function() if P.sel then local n = ns.CanMakeNow(P.sel); if n > 0 then ns.CraftNow(P.sel, n, function(m) said = m; ns.Refresh() end) end end end)
    d.said = text(d, "dim"); d.said:SetMaxLines(2)
    d.clear = button(d, "Clear search", function() F.find, P.first = nil, 1; P.find:SetText(""); ns.ForgetProfessionRows(); ns.Refresh() end); d.clear:Hide()
    function P.layout(x0, y0, w, h, t)
        local x, y = x0, y0
        local heads = { { P.who, 120 }, { P.prof, 120 }, { P.show, 130 } }
        for _, o in ipairs(heads) do
            local bw = math.min(o[2] * t, w - 24)
            if x > x0 and x + bw > x0 + w then x, y = x0, y - 24 * t end
            o[1]:ClearAllPoints(); o[1]:SetPoint("TOPLEFT", x, y); o[1]:SetSize(bw, 20 * t); x = x + bw + 4
        end
        local fw = x0 + w - x - 34 * t
        if fw < 100 * t then x, y, fw = x0, y - 24 * t, w - 34 * t end
        P.findLabel:ClearAllPoints(); P.findLabel:SetPoint("TOPLEFT", x + 2, y - 4 * t); P.find:ClearAllPoints(); P.find:SetPoint("TOPLEFT", x + 32 * t, y); P.find:SetSize(fw, 20 * t)
        y = y - 26 * t
        local hh = h - (y0 - y)
        local wide = w >= 600 * t
        local lw = wide and math.floor(math.max(250 * t, w * .48)) or w
        local dh = wide and hh or math.floor(math.min(hh - 100 * t, math.max(hh * .55, 230 * t)))
        if dh < 150 * t then dh = 0 end                                            -- no room for the recipe: the list alone
        local th = wide and hh or hh - dh - (dh > 0 and 6 or 0)
        P.rows = P.table.layout(x0, y, lw - 12, th, t)
        P.scroll:ClearAllPoints(); P.scroll:SetPoint("TOPLEFT", x0 + lw - 10, y - 30 * t); P.scroll:SetHeight(math.max(10, th - 30 * t))
        d:ClearAllPoints()
        if wide then d:SetPoint("TOPLEFT", x0 + lw + 4, y); d:SetSize(w - lw - 4, hh) else d:SetPoint("TOPLEFT", x0, y - th - 6); d:SetSize(w, math.max(1, dh)) end
        P.dh = dh
        local dw = wide and w - lw - 4 or w
        -- top down, as much as fits above the buttons
        local foot = (embedded and 56 or 30) * t
        local room = (wide and hh or dh) - foot - 6
        local yy = -6
        local function fits(need) if -yy + need <= room then return true end return false end
        d.icon:ClearAllPoints(); d.icon:SetPoint("TOPLEFT", 8, yy); d.icon:SetSize(36 * t, 36 * t)
        d.name:ClearAllPoints(); d.name:SetPoint("TOPLEFT", 50 * t, yy - 2); d.name:SetWidth(dw - 58 * t)
        d.state:ClearAllPoints(); d.state:SetPoint("TOPLEFT", 50 * t, yy - 20 * t); d.state:SetWidth(dw - 58 * t)
        yy = yy - 42 * t
        P.lay = {}
        local function block(f, hgt, lines)
            local on = fits(hgt)
            P.lay[f] = on
            if on then f:ClearAllPoints(); f:SetPoint("TOPLEFT", 8, yy); f:SetWidth(dw - 16); f:SetHeight(hgt); if lines then f:SetMaxLines(lines) end; yy = yy - hgt end
            return on
        end
        block(d.effect, 26 * t, 2)
        local regRows = 0
        if fits(16 * t + 15 * t) then
            P.lay[d.regHead] = true
            d.regHead:ClearAllPoints(); d.regHead:SetPoint("TOPLEFT", 8, yy); yy = yy - 16 * t
            regRows = math.min(8, math.floor((room + yy) / (15 * t)))
            regRows = math.max(0, math.min(regRows, 8))
        else P.lay[d.regHead] = false end
        for i, f in ipairs(d.reg) do
            P.lay[f] = i <= regRows
            if i <= regRows then f:ClearAllPoints(); f:SetPoint("TOPLEFT", 14, yy - (i - 1) * 15 * t); f:SetWidth(dw - 22) end
        end
        P.regRows = regRows
        yy = yy - math.min(regRows, 4) * 15 * t - 4                                     -- most recipes have four or fewer
        P.regMore = regRows > 4
        block(d.money, 30 * t, 2)
        block(d.deLine, 28 * t, 2)
        local left = room + yy
        block(d.learn, math.max(0, math.min(56 * t, left)), math.max(1, math.floor(math.min(56 * t, left) / (13 * t))))
        local by = 8
        d.create:ClearAllPoints(); d.create:SetPoint("BOTTOMRIGHT", -6, by); d.create:SetSize(70 * t, 22 * t)
        d.count:ClearAllPoints(); d.count:SetPoint("BOTTOMRIGHT", -80 * t, by + 1); d.count:SetSize(40 * t, 20 * t)
        d.createAll:ClearAllPoints(); d.createAll:SetPoint("BOTTOMRIGHT", -124 * t, by); d.createAll:SetSize(math.min(100 * t, dw - 132 * t), 22 * t)
        local ky = embedded and by + 28 * t or by
        d.clear:ClearAllPoints(); d.clear:SetPoint("BOTTOMLEFT", 8, by); d.clear:SetSize(96 * t, 22 * t)
        d.keepLabel:ClearAllPoints(); d.keepLabel:SetPoint("BOTTOMLEFT", 8, ky + 4 * t)
        d.keep:ClearAllPoints(); d.keep:SetPoint("BOTTOMLEFT", 8 + 84 * t, ky + 1); d.keep:SetSize(46 * t, 20 * t)
        d.track:ClearAllPoints(); d.track:SetPoint("BOTTOMLEFT", 8 + 136 * t, ky); d.track:SetSize(60 * t, 22 * t)
        d.said:ClearAllPoints(); d.said:SetPoint("BOTTOMLEFT", 8 + 200 * t, ky + 2); d.said:SetWidth(math.max(20, dw - 208 * t)); d.said:SetHeight(20 * t)
        d.said:SetShown(dw - 208 * t > 60 * t)
    end
    function P.draw()
        if embedded then F.who, F.prof = ns.char, ns.OpenProfession() end
        local list = ns.ProfessionRows(F)
        local rows = P.rows or 8
        local most = math.max(1, #list - rows + 1)
        P.first = math.min(math.max(1, P.first), most)
        P.scroll.set(P.first, #list, rows)
        P.table.fill(list, P.first - 1)
        P.who:SetText(embedded and (ns.char or "") or F.who or "All characters"); P.who:SetEnabled(not embedded)
        local picked = {}
        if embedded then picked[1] = F.prof and profession(F.prof) or nil
        else for _, p2 in ipairs(ns.PROFS) do if F.profs and F.profs[p2] then picked[#picked + 1] = profession(p2) end end end
        P.prof:SetText(#picked == 0 and "Every profession" or #picked <= 2 and table.concat(picked, ", ") or #picked .. " professions"); P.prof:SetEnabled(not embedded)
        local sname = "Recipes they know"; for _, o in ipairs(SHOWS) do if o[2] == (F.show or "known") then sname = o[1] end end
        P.show:SetText(sname)
        local x
        for _, r in ipairs(list) do if r.id and r.id == P.sel then x = r end end
        if not x then for _, r in ipairs(list) do if r.id then x = r; P.sel = r.id; break end end end
        local show = x ~= nil and (P.dh or 1) > 0
        d:SetShown((P.dh or 1) > 0)
        local lay = P.lay or {}
        for _, f in ipairs({ d.icon, d.iconHit, d.name, d.state, d.keepLabel, d.keep, d.track, d.create, d.count, d.createAll }) do f:SetShown(show) end
        if not show then for _, h in ipairs(d.regHit) do h:Hide() end end
        for _, f in ipairs({ d.effect, d.regHead, d.money, d.deLine, d.learn }) do f:SetShown(show and lay[f] ~= false) end
        for _, f in ipairs(d.reg) do f:SetShown(show and lay[f] or false) end
        showSaved(P.find, F.find)
        local searched = not blank(F.find)
        d.clear:SetShown(not x and searched)
        if not x then
            for _, f in ipairs(d.reg) do f:SetText("") end
            local where = #picked == 0 and "any profession" or table.concat(picked, ", ")
            d.said:SetText(said or searched and ('Nothing matches "%s" in %s.'):format(F.find, where) or "No recipes for these choices.")
            if searched then d.said:Show() end
            return
        end
        ns.ProfFill(x)
        d.icon:SetTexture(C_Item.GetItemIconByID and C_Item.GetItemIconByID(x.id) or (GetItemIcon and GetItemIcon(x.id)) or "Interface\\Icons\\INV_Misc_QuestionMark")
        d.name:SetText("|cff" .. nameColour(x.id) .. x.name .. "|r  |cffaaaaaa" .. profession(x.prof) .. " " .. x.skill .. "|r")
        d.state:SetText(stateWords(x))
        d.effect:SetText(ns.Effect(x.id) or "")
        local reg = ns.Reagents(x.id)
        d.iconHit.id = x.id
        for i, f in ipairs(d.reg) do
            local g = reg[i]
            if i > 4 and #reg <= 4 then g = nil end
            d.regHit[i].id = g and g.id or nil; d.regHit[i]:SetShown(g ~= nil)
            f:SetText(g and ("%s%d/%d|r %s · %s"):format(g.have >= g.need and "|cff8fd0ae" or "|cffffb060", g.have, g.need, g.name, g.from == "none" and "|cffffb060not for sale|r" or ns.Money(g.each) .. " " .. g.from) or "")
        end
        local makes = x.makes > 1 and (" (%d a craft)"):format(x.makes) or ""
        d.money:SetText(("Cost %s · sells %s%s · |cffd8c98a/craft|r %s · |cffd8c98a/hour|r %s"):format(x.cost > 0 and ns.Money(math.floor(x.cost)) or "–", x.sell > 0 and ns.Money(x.sell) or "–", makes,
            x.perCraft and ns.Signed(x.perCraft) or "–", x.perHour and ns.Signed(x.perHour) or "–") .. (x.missing and "\n|cffffb060No price for: " .. table.concat(x.missing, ", ") .. "|r" or ""))
        d.deLine:SetText(x.de and ("Disenchant at the Arcane Salvager: %s (%s), %s. Without it: %s (%s)."):format(ns.Money(math.floor(x.deSalv)), ns.Signed(x.deSalvProfit),
            ns.SalvagerShort(), ns.Money(math.floor(x.de)), ns.Signed(x.deProfit)) or "")
        local learn = {}
        if x.recipeCost then
            learn[#learn + 1] = ("Recipe: %s from the %s%s"):format(ns.Money(x.recipeCost), x.recipeFrom, x.payback and (" · pays back in %d craft%s"):format(x.payback, x.payback == 1 and "" or "s") or " · doesn't pay at today's prices")
        elseif x.state ~= "known" and x.state ~= "unread" then
            learn[#learn + 1] = "Where: " .. (ns.SourceShort(x.id) or "not known yet") .. " (hover the recipe for details)"
        end
        if x.realWords then learn[#learn + 1] = "|cffaaaaaa" .. x.realWords .. (x.paybackDays and (" Pays back in about %d day%s."):format(x.paybackDays, x.paybackDays == 1 and "" or "s") or "") .. "|r" end
        d.learn:SetText(table.concat(learn, "\n"))
        if not d.keep:HasFocus() then d.keep:SetText(tostring(ns.KeepOnHand(x.id) or "")) end
        if not d.count:HasFocus() and (d.count:GetText() or "") == "" then d.count:SetText("1") end
        local mine = embedded and x.state == "known" and ns.ProfOpen(x.prof)
        local can = mine and ns.CanMakeNow(x.id) or 0
        d.create:SetShown(embedded); d.count:SetShown(embedded); d.createAll:SetShown(embedded)
        d.create:SetEnabled(mine and can > 0 or false); d.createAll:SetEnabled(can > 0)
        d.createAll:SetText(("Create all [%d]"):format(can))
        local held = num(C_Item.GetItemCount(x.id, true))
        local keepN = ns.KeepOnHand(x.id)
        d.said:SetText(said or keepN and keepN > held and ("Keep %d on hand: you have %d, so make %d more (Track adds them to My list)."):format(keepN, held, keepN - held) or "")
    end
    function P.show_(on) for _, f in ipairs({ P.who, P.prof, P.show, P.findLabel, P.find, P.scroll, d }) do f:SetShown(on) end; if not on then P.table.hide() else P.table.show() end end
    return P
end
-- Beside the game's profession window: the same browser for this character and the profession that's open.
local profWin
function ns.ShowProfPanel()
    if ns.DB.ui.profPanel == false then return end
    local host = TradeSkillFrame or (ProfessionsFrame) or nil
    if not host or not host.IsShown or not host:IsShown() then return end
    if not profWin then
        local f = CreateFrame("Frame", "MarketTraderProfFrame", UIParent)
        f:SetFrameStrata("HIGH"); f:EnableMouse(true)
        f.back = f:CreateTexture(nil, "BACKGROUND"); f.back:SetAllPoints(); f.back:SetColorTexture(.055, .06, .07, ns.DB.ui.back / 100)
        f.title = text(f, "small"); f.title:SetPoint("TOPLEFT", 10, -6); f.title:SetText("Market Trader")
        f.close = button(f, "x", function() f:Hide() end); f.close:SetPoint("TOPRIGHT", -4, -4); f.close:SetSize(18, 18)
        f.P = profPanel(f, true)
        profWin = f
    end
    local t = ns.TextScale()
    profWin:ClearAllPoints(); profWin:SetPoint("TOPLEFT", host, "TOPRIGHT", 4, 0)
    local hh = host.GetHeight and host:GetHeight() or 500
    profWin:SetSize(math.max(420, 520 * t), math.max(420, hh))
    profWin:Show()
    profWin.P.layout(8, -26, profWin:GetWidth() - 16, profWin:GetHeight() - 34, t)
    profWin.P.draw()
end
function ns.HideProfPanel() if profWin then profWin:Hide() end end
function ns.DrawProfPanel() if profWin and profWin:IsShown() then profWin.P.draw() end end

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
            local last = type(ns.DB.ui.lastSub) == "table" and ns.DB.ui.lastSub[g[1]]
            local to = g[2][1][2]
            for _, s in ipairs(g[2]) do if s[2] == last then to = last end end
            go(to)
        end)
        if g[2] and #g[2] > 1 then
            for _, s in ipairs(g[2]) do win.subs[g[1] .. "/" .. s[1]] = button(win, s[1], function() go(s[2], s[3]) end) end
        end
    end
    local function checkAuction(p, r)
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
    end
    local a = listPage("Auctions", checkAuction)
    a.checkFn = checkAuction
    function a.second(r) ns.Cancel(r.row, say(a)) end                                -- straight from the click: the game insists on that
    -- 122: one line each in a table: your price against the cheapest, how many are under you, and a short verdict.
    local function verdict(x)
        if not x.base then return "|cff777777No price|r" end
        if not x.under then return x.skip > 0 and x.now > 0 and x.now < x.price and ("|cffffd100Leave · %d cheaper|r"):format(x.skip) or "|cff8fd0aeCheapest|r" end
        local a2 = ns.CancelAdvice and ns.CancelAdvice(x)
        if a2 and a2.pick == "cancel" then return "|cffff7060Relist|r" end
        return ("|cffffd100Leave · %d cheaper|r"):format(a2 and a2.ahead or x.skip or 0)
    end
    local function ahead(x)
        if x.aheadN == nil then
            local n = 0
            for _, l in ipairs((ns.Book(x.id))) do if l[1] < x.price then n = n + l[2] end end
            x.aheadN = n
        end
        return x.aheadN
    end
    a.table = ns.Table(a, {
        { "item", "Item", wide = 120, keep = 99, get = function(x) return "|cff" .. nameColour(x.id) .. x.name .. "|r" end },
        { "qty", "Qty", wide = 36, keep = 8, right = true, get = function(x) return tostring(x.qty) end },
        { "who", "Who", wide = 64, keep = 7, get = function(x) return x.who end },
        { "price", "Yours", wide = 58, keep = 9, right = true, val = function(x) return x.price end, get = function(x) return ns.Money(x.price) end },
        { "now", "Cheapest", wide = 58, keep = 8, right = true, val = function(x) return x.base or x.now end, get = function(x) local c = x.base or x.now; return c and c > 0 and ((c < x.price) and "|cffffb060" or "|cff8fd0ae") .. ns.Money(c) .. "|r" or "–" end },
        { "under", "Under you", wide = 50, keep = 6, right = true, val = function(x) return ahead(x) end, get = function(x) local n = ahead(x); return n > 0 and tostring(n) or "|cff555555–|r" end },
        { "value", "Value", wide = 58, keep = 5, right = true, val = function(x) return x.price * x.qty end, get = function(x) return ns.Money(x.price * x.qty) end },
        { "verdict", "Verdict", wide = 96, keep = 9.5, get = verdict },
    }, { name = "auctions", button = 52,
        state = function(x) if not x.base then return nil end; if x.under then local a2 = ns.CancelAdvice and ns.CancelAdvice(x); return a2 and a2.pick == "cancel" and "bad" or "warn" end; return "good" end,
        tip = function(x) return a.tip(x) end,
        buttons = { { "Check", function(x) return x.who == ns.char and ns.atAuctionHouse end, function(x) checkAuction(a, { row = x }) end },
            { "Cancel", function(x) return x.who == ns.char and ns.atAuctionHouse and x.under end, function(x) ns.Cancel(x, say(a)) end } } })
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
            if x.cap and x.units > x.cap then lines[#lines + 1] = ("|cffffb060An estimated %d should sell in time (from the market's sold counts). The other %d are counted at today's price, in case they don't.|r"):format(x.cap, x.units - x.cap) end
            if x.over then lines[#lines + 1] = ("|cffffb060Limited to what your gold buys, keeping 2g back: %d.|r"):format(x.units) end
            if x.strat == "timed" and ns.Rough(x.id) then lines[#lines + 1] = ns.Rough(x.id) end
            if x.evidence then table.insert(lines, 1, ns.EvidenceLine(x.evidence)) end
            if x.halved then table.insert(lines, 2, "|cffffb060Early: half the usual amount until it has more proof.|r") end
            local warn = x.units and num(x.units) > 0 and ns.RelistWarn(x.id, num(x.profit) / num(x.units)) or nil      -- 170
            if warn then lines[#lines + 1] = warn end
            if x.cooldown then lines[#lines + 1] = ("|cffd8c98a%s makes it on a cooldown (%s): one use now. Profit is after what the same cooldown could earn instead%s.|r"):format(
                x.cooldown.who, x.cooldown.name, x.cooldown.altName and (" (%s, %s)"):format(x.cooldown.altName, ns.Signed(math.floor(num(x.cooldown.alt)))) or "") end
            if x.strat == "cycle" and ns.BusyDays(x.id) then lines[#lines + 1] = "|cffaaaaaa" .. ns.BusyDays(x.id) .. "|r" end     -- 164
            if not x.measured then lines[#lines + 1] = "|cffaaaaaaThe chance is a rough guess for this kind of trade: not enough practice trades to measure it yet.|r" end
            if x.strat == "timed" then
                local seen = MarketTrader_Data.honest and MarketTrader_Data.honest[x.days] or MarketTrader_Data.practice and MarketTrader_Data.practice[x.days]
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
            { function(x) local o = ns.Offer(); return o and o.id == x.id and o.stage == "offer" and "Confirm" or "Buy" end, function(x) return (x.strat == "timed" or x.can) and not x.vendorOnly end, function(x) ns.TradeBuy(x, say(g)) end,
              look = function(x) local o = ns.Offer(); return o and o.id == x.id and o.stage == "offer" and o.warn and "warn" or nil end,
              tip = function(x) local o = ns.Offer(); if o and o.id == x.id and o.stage == "offer" then return "Confirm", { ("%d for %s, %s each. Click to buy."):format(o.n, ns.Money(o.total), ns.Money(o.total / o.n)), o.warn and "|cffffb060Dearer than expected.|r" or nil } end
                  return "Buy", { "First click asks the auction house for the price; Confirm buys, never over the trade's limit." } end },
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
    -- List: the Sell page, at the trade's price and its listing length.
    function ns.TradeList(x, sayIt)
        for _, r in ipairs(ns.SellList()) do
            if r.id == x.id and not r.bank and not r.who then
                local row = {}
                for k, v in pairs(r) do row[k] = v end
                row.target, row.hours = x.sell, x.listHours
                ns.OpenSide(); ns.Prepare(row)
                return sayIt(("%s is ready in the Sell page at %s. Check it, then click Post."):format(x.name, ns.Money(x.sell)))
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
    -- 122: the bank as a table: how many are there, how many to take out, the state and the price.
    n.table = ns.Table(n, {
        { "item", "Item", wide = 120, keep = 99, get = function(x) return "|cff" .. nameColour(x.id) .. x.name .. "|r" end },
        { "bank", "In bank", wide = 44, keep = 8, right = true, get = function(x) return tostring(x.bank) end },
        { "take", "Take", wide = 50, keep = 10, box = true, plain = function() return "" end },
        { "state", "State", wide = 70, keep = 7, get = function(x) return x.price and ("|cff%s%s|r"):format(TINT[x.state] or "999999", ns.STATE[x.state] or "") or "|cff777777no price|r" end },
        { "price", "Price", wide = 56, keep = 6, right = true, val = function(x) return x.price end, get = function(x) return x.price and ns.Money(x.price) or "–" end },
        { "worth", "Value", wide = 60, keep = 5, right = true, val = function(x) return x.worth end, get = function(x) return x.worth > 0 and ns.Money(x.worth) or "–" end },
        { "suggest", "Suggest", wide = 50, keep = 4, right = true, val = function(x) return x.suggest end, get = function(x) return x.suggest > 0 and x.state == 1 and "|cff8fd0ae" .. x.suggest .. "|r" or "|cff555555–|r" end },
    }, { name = "bank", button = 50,
        state = function(x) return x.state == 1 and "good" or x.state == 6 and "warn" or nil end,
        box = function(x) return x.take end,
        typed = function(x, v) ns.Pull(x.id, v or 0); said = nil; ns.Refresh() end,
        tip = function(x) return x.name .. " x" .. x.bank, { x.why, ns.BandText(x.id) or "" } end,
        buttons = { { function(x) return x.take > 0 and "Leave" or "Take" end, nil, function(x) ns.Pull(x.id, ns.Pulling(x.id) > 0 and 0 or x.suggest > 0 and x.suggest or x.bank); said = nil; ns.Refresh() end } } })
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
    m.turnins = button(m, "Turn-ins", show("turnins"))
    m.decks = button(m, "Decks", show("decks"))                               -- 156
    m.tickets = button(m, "Tickets", show("tickets"))                         -- 157
    m.supply = button(m, "Supply", show("supply"))                            -- 222
    m.views = { { m.worth, 92 }, { m.known, 70 }, { m.mine, 64 }, { m.cools, 72 }, { m.search, 54 }, { m.turnins, 62 }, { m.decks, 50 }, { m.tickets, 54 }, { m.supply, 54 }, { m.camp, 48 } }
    -- 156: Darkmoon decks, the missing cards against the finished deck
    m.tables.decks = ns.Table(m, {
        { "name", "Deck", wide = 100, keep = 99, get = function(x) return (ns.TurninTracked(x.name) and "|cff8fd0ae* |r" or "") .. "|cffffd100" .. x.name .. "|r" end },
        { "cards", "Cards", wide = 150, keep = 4, get = function(x)
            if x.ready then return x.deckHave > 0 and "|cff8fd0aeDeck in hand|r" or "|cff8fd0aeAll 8: make the deck|r" end
            local miss = {}; for k, c in ipairs(x.cards) do if c.have == 0 then miss[#miss + 1] = (c.each > 0 and "" or "|cffffb060") .. c.name:match("^(%a+)") .. (c.each > 0 and "" or "|r") end end
            return ("%d/8 · need %s"):format(x.have, table.concat(miss, ", "))
        end },
        { "cost", "Cards", wide = 64, keep = 8, right = true, val = function(x) return x.cost end, get = function(x) return x.missing == 0 and "–" or (x.complete and "" or "|cffffb060") .. ns.Money(x.cost) .. (x.complete and "" or "+|r") end },
        { "deckp", "Deck", wide = 64, keep = 7, right = true, val = function(x) return x.deckPrice end, get = function(x) return x.deckPrice > 0 and ns.Money(x.deckPrice) or "|cff777777none|r" end },
        { "best", "Cheapest", wide = 90, keep = 6, get = function(x)
            if x.ready then return "|cff8fd0aeReady|r" end
            if x.best == "none" then return "|cffffb060Not complete|r" end
            return ("|cff8fd0ae%s|r%s"):format(x.best == "cards" and "Cards" or "Deck", x.saving and x.saving > 0 and (" (-%s)"):format(ns.Money(x.saving)) or "")
        end },
        { "trinket", "Trinket", wide = 90, keep = 5, get = function(x) return "|cffa335ee" .. x.trinket:gsub("^Darkmoon Card: ", "") .. "|r" end },
    }, { name = "decks", button = 66,
        state = function(x) return x.ready and "good" or x.best == "none" and "warn" or nil end,
        tip = function(x) return x.name, ns.DeckLines(x) end,
        item = function(x) return x.id end,
        buttons = {
            { function(x) local _, k, n = ns.DeckSearchNext(x); return n and n > 1 and ("Search %d/%d"):format(k, n) or "Search" end,
              function(x) return ns.atAuctionHouse and not x.ready and ns.DeckSearchNext(x) ~= nil end,
              function(x) local c, k, n = ns.DeckSearch(x); if c then said = ("Searching for %s (%d of %d) in the auction house window. Click again for the next."):format(c.name, k, n); ns.Refresh() end end,
              tip = function(x) local c, k, n = ns.DeckSearchNext(x); if c then return "Search", { ("Next: %s (%d of %d)."):format(c.name, k, n), "Goes through the cheapest way's items, then the finished deck to compare." } end end },
            { function(x) return ns.TurninTracked(x.name) and "Untrack" or "Track" end, nil, function(x) said = ns.TrackTurnin(x); ns.Refresh() end,
              tip = function(x) return "Track", { "Keeps it at the top of this list." } end } } })
    -- 157: the cheapest way to a number of Darkmoon tickets
    m.tables.tickets = ns.Table(m, {
        { "name", "Buy", wide = 130, keep = 99, get = function(x) return ("|cffffd100%s|r |cffaaaaaax%d|r"):format(x.name, x.turns * x.per) .. (x.made and " |cff8fd0ae(make it)|r" or "") end },
        { "turns", "Turn-ins", wide = 52, keep = 6, right = true, get = function(x) return tostring(x.turns) end },
        { "tickets", "Tickets", wide = 52, keep = 7, right = true, get = function(x) return tostring(x.tickets) end },
        { "buy", "Still to buy", wide = 60, keep = 5, right = true, get = function(x) return x.buy > 0 and tostring(x.buy) or "|cff8fd0aeHeld|r" end },
        { "cost", "Cost", wide = 70, keep = 8, right = true, val = function(x) return x.cost end, get = function(x) return (x.rough and "about " or "") .. ns.Money(math.floor(x.cost)) end },
    }, { name = "tickets", button = 60,
        tip = function(x)
            return x.name, { ("%d turn-ins of %d for %d tickets each (tier %d)."):format(x.turns, x.per, x.tier.tickets, x.tier.tickets == 1 and 1 or x.tier.tickets == 4 and 2 or x.tier.tickets == 8 and 3 or x.tier.tickets == 12 and 4 or 5),
                x.tier.cut and ("Stops being offered at %d Darkmoon Faire reputation."):format(x.tier.cut) or "Always offered.",
                x.made and "Cheaper to make from Dense Stone: one of your characters has the profession." or nil,
                x.rough and "|cffffb060More than the listings the addon saw: the rest is priced at the dearest it saw.|r" or nil }
        end,
        item = function(x) return x.id end,
        buttons = {
            { function(x) local of = ns.Offer(); return of and x.step and of.id == x.id and of.stage == "offer" and "Confirm" or "Buy" end,
              function(x) return x.step ~= nil end, function(x) ns.DoStep(x.step, say(m)) end,
              look = function(x) local of = x.step and ns.Offer(); if of and of.id == x.id and of.stage == "offer" then return of.warn and "warn" or nil end end,
              tip = function(x) return x.step.title, { x.step.why, "First click asks the auction house for the price; Confirm buys." } end },
            { "Search", function() return ns.atAuctionHouse end, function(x) said = ns.ShopSearch(x.name); ns.Refresh() end,
              tip = function(x) return "Search", { "Shows it in the auction house window." } end } } })
    m.goalLabel = text(m, "small"); m.goalLabel:SetText("Goal")
    m.goal = button(m, "", function()
        local o = {}
        for _, pz in ipairs(ns.TICKET_PRIZES) do o[#o + 1] = { ("%s (%d)"):format(pz[1], pz[2]), pz[2] } end
        ns.Menu(m.goal, o, ns.DB.ui.ticketGoal or 50, function(v) if v then ns.DB.ui.ticketGoal = v; page, said = 1, nil; ns.Refresh() end end)
    end)
    m.goalBox = editBox(m, function(words) local n = tonumber(words); if n and n >= 1 and n <= 100000 and n == math.floor(n) then ns.DB.ui.ticketGoal = n; page, said = 1, nil; ns.RefreshSoon() end end)
    -- 222: Supply: the cheapest way to Durotar Supply and Logistics standing, or a druid relic's Favor, for one character
    local function dslWho() local w = ns.DB.ui.dslWho; return w and ns.Characters()[w] and w or ns.char end
    ns.SupplyWho = dslWho
    local function dslPlan() return ns.SupplyPlan(dslWho(), ns.DB.ui.dslGoal or "friendly") end
    local function nextBuy(x) for _, g in ipairs(x.list or {}) do if g.buy > 0 then local st = ns.BuyStep(g.id, g.buy); st.who = ns.char; return st, g end end end
    m.tables.supply = ns.Table(m, {
        { "name", "Step", wide = 150, keep = 99, get = function(x) return "|cffffd100" .. x.name .. "|r" .. (x.sub and " |cffaaaaaa" .. x.sub .. "|r" or "") end },
        { "n", "Times", wide = 40, keep = 6, right = true, get = function(x) return tostring(x.n) end },
        { "gold", "Cost", wide = 64, keep = 8, right = true, val = function(x) return x.gold end, get = function(x) return x.gold > 0 and ((x.rough and "about " or "") .. ns.Money(math.floor(x.gold))) or (x.kind == "quest" and "|cffaaaaaa–|r" or "|cff8fd0aeYours|r") end },
        { "min", "Min", wide = 36, keep = 5, right = true, get = function(x) return x.minutes > 0 and tostring(math.ceil(x.minutes)) or "" end },
        { "rep", "Rep", wide = 48, keep = 7, right = true, get = function(x) return x.rep > 0 and "+" .. x.rep or "" end },
        { "favor", "Favor", wide = 44, keep = 6.5, right = true, get = function(x) return x.favor ~= 0 and ((x.favor > 0 and "+" or "|cffffb060") .. x.favor .. (x.favor < 0 and "|r" or "")) or "" end },
    }, { name = "supply", button = 60,
        state = function(x) return x.kind == "quest" and "good" or nil end,
        tip = function(x)
            local t = {}
            if x.kind == "quest" then t[#t + 1] = ("One time only, at Dokimi outside the Crossroads: %s."):format(x.sub) end
            if x.kind == "receipt" then t[#t + 1] = "Buy Forged Delivery Receipts from Kurvelk Shadowhoof (15 Favor each, from Friendly) and slap one on each empty crate: 50 reputation each at Dokimi." end
            if x.kind == "writ" then t[#t + 1] = "Buy the writ and the item it asks for; hand both in. Each writ only once per character." end
            for _, g in ipairs(x.list or {}) do
                local where = {}
                for _, h in ipairs(ns.Holders(g.id, true)) do where[#where + 1] = h[1] .. ": " .. h[3] end
                t[#t + 1] = ("%d %s: %s"):format(g.n, ns.GoodName(g.id), g.buy > 0 and ("|cffffb060buy %d|r%s"):format(g.buy, g.n > g.buy and (", yours " .. (g.n - g.buy)) or "") or "|cff8fd0aeyours|r")
                if #where > 0 and g.buy < g.n then t[#t + 1] = "   |cffaaaaaa" .. table.concat(where, "; ") .. "|r" end
            end
            if x.rough then t[#t + 1] = "|cffffb060More than the listings seen: the rest is priced at the dearest seen.|r" end
            return x.name, t
        end,
        item = function(x) local g = x.list and x.list[1]; return g and g.id end,
        buttons = {
            { function(x) local of = ns.Offer(); local st = nextBuy(x); return of and st and of.id == st.id and of.stage == "offer" and "Confirm" or "Buy" end,
              function(x) return nextBuy(x) ~= nil end,
              function(x)
                  local st = nextBuy(x)
                  if not st then return end
                  ns.SupplyUse(dslPlan())                                   -- bought for the plan's character: the mailbox queue sends it there
                  ns.DoStep(st, say(m))
              end,
              look = function(x) local st = nextBuy(x); local of = st and ns.Offer(); if of and of.id == st.id and of.stage == "offer" then return of.warn and "warn" or nil end end,
              tip = function(x) local st, g = nextBuy(x); if st then return st.title, { st.why, "First click asks the auction house for the price; Confirm buys.", dslWho() ~= ns.char and ("Bought for %s: it goes in the mailbox queue to them."):format(dslWho()) or nil } end end },
            { "Search", function() return ns.atAuctionHouse end, function(x) local _, g = nextBuy(x); g = g or (x.list and x.list[1]); if g then said = ns.ShopSearch(ns.GoodName(g.id)); ns.Refresh() end end,
              tip = function() return "Search", { "Shows the next item to buy in the auction house window." } end } } })
    m.dslGoal = button(m, "", function()
        local o = {}
        for _, g in ipairs(ns.DSL_GOALS) do o[#o + 1] = { g.name, g.key } end
        ns.Menu(m.dslGoal, o, ns.DB.ui.dslGoal or "friendly", function(v) if v then ns.DB.ui.dslGoal = v; page, said = 1, nil; ns.Refresh() end end)
    end)
    m.dslWho = button(m, "", function()
        local o, names = {}, {}
        for who in pairs(ns.Characters()) do names[#names + 1] = who end
        table.sort(names)
        for _, who in ipairs(names) do
            local r = ns.DB.dsl and ns.DB.dsl[who]
            o[#o + 1] = { who .. (r and r.at and (" |cffaaaaaa(%s, %d Favor)|r"):format(ns.DSLStanding(num(r.rep)), num(r.favor)) or " |cffaaaaaa(not seen yet)|r"), who }
        end
        ns.Menu(m.dslWho, o, dslWho(), function(v) if v then ns.DB.ui.dslWho = v; page, said = 1, nil; ns.Refresh() end end)
    end)
    m.dslUse = button(m, "Use plan", function()
        local p = ns.DB.dslPlan
        if p and not p.done then said = ns.SupplyStop() else said = ns.SupplyUse(dslPlan()) end
        ns.Refresh()
    end)
    m.dslAll = tickBox(m, "Use held items", function(v) ns.DB.ui.dslUseAll = v; page = 1; ns.Refresh() end)
    -- 135: Librams and Arcanums. One line each; the hover lists every part with what you have and where to get it.
    m.tables.turnins = ns.Table(m, {
        { "name", "Turn-in", wide = 150, keep = 99, get = function(x) return (ns.TurninTracked(x.name) and "|cff8fd0ae* |r" or "") .. "|cffffd100" .. x.name .. "|r" end },
        { "parts", "Parts", wide = 170, keep = 4, get = function(x)
            local t = {}
            for _, pt in ipairs(x.parts) do t[#t + 1] = ("%s%d/%d %s|r"):format(pt.have >= pt.n and "|cff8fd0ae" or pt.buyable and "|cffffffff" or "|cffffb060", pt.have, pt.n, pt.name) end
            return table.concat(t, ", ")
        end },
        { "cost", "To buy", wide = 64, keep = 8, right = true, val = function(x) return x.cost end, get = function(x) return ns.Money(math.floor(x.cost)) end },
        { "bound", "To get", wide = 48, keep = 7, right = true, val = function(x) return x.short end, get = function(x) return x.short > 0 and "|cffffb060" .. x.short .. "|r" or "|cff8fd0ae0|r" end },
        { "sell", "Sells", wide = 60, keep = 6, right = true, val = function(x) return x.sell end, get = function(x) return x.sell and ns.Money(x.sell) or "|cff777777bound|r" end },
        { "charge", "I charge (g)", wide = 64, keep = 7.5, box = true },
        { "profit", "Profit", wide = 60, keep = 6.5, right = true, val = function(x) return x.profit end, get = function(x) return x.profit and ns.Signed(x.profit) or "|cff777777need " .. ns.Money(math.ceil(x.all)) .. "|r" end },
    }, { name = "turnins", button = 66,
        box = function(x) if x.turnin.nosale then return nil end; return x.charge and math.floor(x.charge / 10000) or 0 end,
        typed = function(x, n) ns.Charge(x.name, (n or 0) * 10000); said = nil; ns.Refresh() end,
        state = function(x) return x.ready and "good" or x.short > 0 and "warn" or nil end,
        tip = function(x) return x.name, ns.TurninLines(x) end,
        item = function(x) return x.id end,
        buttons = {
            { function(x) local _, k, n = ns.TurninSearchNext(x); return n and n > 1 and ("Search %d/%d"):format(k, n) or "Search" end,
              function(x) return ns.atAuctionHouse and ns.TurninSearchNext(x) ~= nil end,
              function(x) local pt, _, k, n = ns.TurninSearch(x); if pt then said = ("Searching for %s (%d of %d still to buy) in the auction house window. Click again for the next part."):format(pt.name, k, n); ns.Refresh() end end,
              tip = function(x)
                  local pt, k, n = ns.TurninSearchNext(x)
                  if not pt then return end
                  return "Search", { ("Next: %s (%d of %d), %d needed, %s."):format(pt.name, k, n, pt.need, pt.each > 0 and "about " .. ns.Money(pt.each) .. " each on the auction house" or "no price at the last update") }
              end },
            { function(x) return ns.TurninTracked(x.name) and "Untrack" or "Track" end, nil, function(x) said = ns.TrackTurnin(x); ns.Refresh() end,
              tip = function(x) return ns.TurninTracked(x.name) and "Untrack" or "Track", { ns.TurninTracked(x.name) and "Stops keeping it at the top." or "Keeps it at the top of this list with what's still to buy and get." } end } } })
    m.useTable = function() return true end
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
    local function now(x) if not x.now then x.now = { ns.NowProfit(x.id) } end return x.now end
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
        { "craft", "/craft", wide = 56, keep = 5.5, right = true, sort = "craft", get = function(x) return x.perCraft and ns.Signed(x.perCraft) or "–" end },
        { "hour", "/hour", wide = 60, keep = 5, right = true, sort = "hour", get = function(x) return x.slow and "|cffaaaaaacooldown|r" or x.nowHour and (x.realCast and "" or "|cffaaaaaa~|r") .. ns.Signed(x.nowHour) or "–" end },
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
        { "craft", "/craft", wide = 56, keep = 5.5, right = true, val = function(x) return now(x)[2] end, get = function(x) local n = now(x); return n[2] and ns.Signed(n[2]) or "–" end },
        { "hour", "/hour", wide = 60, keep = 5.4, right = true, val = function(x) return now(x)[3] end, get = function(x) local n = now(x); return n[3] and (n[4] and "" or "|cffaaaaaa~|r") .. ns.Signed(n[3]) or "–" end },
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
            if x.state ~= "known" then for _, l in ipairs(ns.SourceLines(x.id)) do t[#t + 1] = l end end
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
        { "craft", "/craft", wide = 56, keep = 5.5, right = true, val = function(x) return x.profit and x.profit * x.per end, get = function(x) return x.profit and ns.Signed(x.profit * x.per) or "–" end },
        { "hour", "/hour", wide = 60, keep = 5, right = true, val = function(x) return x.profit and x.hour end, get = function(x) local _, real = ns.CastTime(x.id); return x.profit and (real and "" or "|cffaaaaaa~|r") .. ns.Signed(x.hour) or "–" end },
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
        buttons = { { "Add", function(x) return x.state == "known" or x.state == "unread" end, function(x) add(x.id, m.amounts[x.id] or x.per or 1) end,
            tip = function(x) return "Add", { ("Puts %d %s on My list for %s, with its ingredients to buy."):format(m.amounts[x.id] or x.per or 1, x.name, x.who or "whoever knows it") } end } } })
    m.hideLoss = tickBox(m, "Hide losses", function(v) ns.DB.ui.hideLoss = v; page = 1; ns.Refresh() end)
    -- 122: My list and Cooldowns as tables. My list keeps its groups (each character, then where each craft came from) as
    -- heading lines; the first button does the step (or folds a character), the second removes.
    local function asRow(x) return { job = x.job and not x.job.sub and x.job or nil, group = x.group, from = x.from, kit = x.kit, groupKey = x.group and (x.who .. "|" .. x.from) or nil } end
    m.tables.mine = ns.Table(m, {
        { "what", "Step", wide = 150, keep = 99, get = function(x) return x.title end },
        { "where", "Where", wide = 110, keep = 8, get = function(x) return x.deal or "" end },
        { "why", "Details", wide = 150, keep = 5, get = function(x) return x.why and "|cffaaaaaa" .. x.why .. "|r" or "" end },
    }, { name = "mylist", nosort = true, button = 56,
        item = function(x) return not x.head and (x.job and x.job.id or x.step and x.step.id) or nil end,
        heading = function(x) return x.head and x.title or nil end,
        tip = function(x) local t = x.title:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("^%s+", ""); return t, { x.deal or "", x.why or "" } end,
        buttons = {
            { function(x)
                local offer = x.step and x.step.kind == "buy" and ns.Offer()
                return x.head and (ns.folded[x.head] and "Open" or "Fold") or x.step and (offer and offer.id == x.step.id and offer.stage == "offer" and "Confirm" or x.step.label) or "" end,
              function(x) return x.step ~= nil or x.head ~= nil end,
              function(x) if x.head then ns.ToggleFold(x.head); ns.Refresh() elseif x.step then ns.DoStep(x.step, say(m)) end end,
              look = function(x)
                  local o = x.step and ns.Offer()
                  if o and o.id == x.step.id and o.stage == "offer" then return o.warn and "warn" or nil end
                  return x.step and x.step.wait and "dim" or nil end,
              tip = function(x)
                  if x.head then return x.head, { ns.folded[x.head] and "Show this character's steps and crafts." or "Fold this character's steps and crafts away." } end
                  local st = x.step
                  if not st then return end
                  local o = ns.Offer()
                  if o and o.id == st.id and o.stage == "offer" then
                      local t = { ("%d for %s, %s each. Click to buy."):format(o.n, ns.Money(o.total), ns.Money(o.total / o.n)) }
                      if num(o.cost) > 0 and o.total > o.cost then t[#t + 1] = ("|cffffb060%s more than planned.|r"):format(ns.Money(o.total - o.cost)) end
                      if o.note then t[#t + 1] = "|cffffb060" .. o.note .. "|r" end
                      return "Confirm", t
                  end
                  local t = { st.why or "" }
                  if st.warned then table.insert(t, 1, ("|cffffb060Not suggested: %s is below your thresholds (%s). Click to buy anyway.|r"):format(st.jobName or "this craft", st.warned))
                  elseif st.wait then table.insert(t, 1, "|cffffb060Not suggested now: it's usually cheaper later. Click to buy anyway.|r") end
                  if st.kind == "buy" then t[#t + 1] = "First click asks the auction house for the price; Confirm buys." end
                  return st.title or st.label, t
              end },
            { function(x) local r = asRow(x); return ((r.group and m.sure == r.groupKey) or (r.job and m.sure == r.job)) and "Sure?" or "Remove" end,
              function(x) return (x.job ~= nil and not x.job.sub) or x.kit ~= nil or x.group ~= nil end,
              function(x) m.second(asRow(x)) end,
              tip = function(x)
                  if x.group then return "Remove", { ("Takes the %d %s from %s off the list, with the ingredient crafts made for them. Click twice."):format(#x.group, #x.group == 1 and "craft" or "crafts", x.from) } end
                  if x.kit then return "Remove", { "Stops buying for this kit. What you already hold stays yours." } end
                  return "Remove", { ("Takes %s off the list, with the ingredient crafts made for it. Click twice."):format(x.job and x.job.name or "this") }
              end } } })
    m.tables.cools = ns.Table(m, {
        { "name", "Cooldown", wide = 120, keep = 99, get = function(x) return "|cffffd100" .. x.name .. "|r" end },
        { "who", "Who", wide = 64, keep = 8, get = function(x) return x.who end },
        { "ready", "Ready", wide = 90, keep = 9, val = function(x) return x.ready end, get = function(x) return x.ready <= ns.now() and "|cff8fd0aeNow|r" or ns.Until(x.ready) .. date(" |cffaaaaaa%a %H:%M|r", x.ready) end },
        { "worth", "Profit", wide = 60, keep = 7, right = true, val = function(x) return num(x.worth) end, get = function(x) return num(x.worth) ~= 0 and ns.Signed(x.worth) or "–" end },
        { "use", "Best use", wide = 150, keep = 5, get = function(x) return "|cffaaaaaa" .. ns.WorthText(x) .. "|r" end },
    }, { name = "cools", button = 48,
        item = function(x) return x.product end,
        state = function(x) return x.ready <= ns.now() and "good" or nil end,
        tip = function(x) return x.name, { ns.WorthText(x) } end,
        buttons = { { "Add", function(x) return x.ready <= ns.now() and x.who == ns.char and num(x.worth) > 0 and not x.salt end, function(x) said = ns.AddJob(x.product, x.per, "Cooldowns"); ns.Refresh() end,
            tip = function(x) return "Add", { ("Puts %s on My list, with its ingredients to buy."):format(x.name) } end } } })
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
        for _, o in ipairs({ m.find, m.findLabel }) do o:SetShown(view == "search" or view == "turnins" or view == "decks") end
        for _, o in ipairs({ m.goal, m.goalBox, m.goalLabel }) do o:SetShown(view == "tickets") end
        for _, o in ipairs({ m.dslGoal, m.dslWho, m.dslUse }) do o:SetShown(view == "supply") end
        m.dslAll:SetShown(view == "supply"); m.dslAll.label:SetShown(view == "supply")
        m.findLabel:SetText((view == "turnins" or view == "decks") and "Find" or "Recipe")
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
        elseif view == "tickets" then
            at(m.goalLabel, 14, y - 5 * t); m.goal:ClearAllPoints(); m.goal:SetPoint("TOPLEFT", 14 + 36 * t, y); m.goal:SetSize(math.min(240 * t, w - 140 * t), 20 * t)
            m.goalBox:ClearAllPoints(); m.goalBox:SetPoint("TOPLEFT", 20 + 36 * t + math.min(240 * t, w - 140 * t), y); m.goalBox:SetSize(60 * t, 20 * t)
            y = y - 25 * t
        elseif view == "supply" then
            local half = math.floor((w - 28 - 70 * t) / 2)
            at(m.dslWho, 12, y); m.dslWho:SetSize(half, 20 * t)
            at(m.dslGoal, 16 + half, y); m.dslGoal:SetSize(half, 20 * t)
            at(m.dslUse, 20 + 2 * half, y); m.dslUse:SetSize(70 * t, 20 * t)
            y = y - 24 * t
            placeTick(m.dslAll, 12, y + 1, w - 26, t); y = y - 25 * t
        elseif view == "search" or view == "turnins" or view == "decks" then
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
        { "status", "Status", wide = 64, keep = 9, get = function(x) local c = x.good and "|cff8fd0ae" or x.bad and "|cffff7060" or x.status == "Overdue" and "|cffffb060"
            -- 182: with the Sell by column left out (a narrow window), the status carries the day
            local day = v.table and v.table.shown and not v.table.shown[7] and x.status ~= "No plan" and (" · " .. date("%a", x.by)) or ""
            return (c and c .. x.status .. "|r" or x.status) .. day end },
    }, { name = "investments", button = 52,
        state = function(x) return x.bad and "bad" or (x.status == "Overdue" or x.status == "Below break-even" or x.late) and "warn" or (x.good or x.status == "Due") and "good" or nil end,
        tip = function(x)
        local t = { ("%d held, bought or made for %s each, %s in all. From %s."):format(math.floor(x.n + .5), ns.Money(x.each), ns.Money(x.each * x.n), x.kind),
        ("Aiming to sell at %s by %s."):format(ns.Money(x.sell), date("%A %d %b", x.by)), "|cff8fd0aeSells|r " .. ns.SellsWhen(x.id), x.say }
        for _, l in ipairs(x.exit and x.exit.lines or {}) do t[#t + 1] = l end      -- 170: the exit plan
        if x.edited then t[#t + 1] = "* You corrected this purchase. Edit, then Undo, puts back what was recorded." end
        for _, l in ipairs({
        "List opens the Sell page with it ready. Edit corrects what you paid or how many. Remove takes it off this page only; your gold records and weekly report keep it." }) do t[#t + 1] = l end
        return x.name, t end,
        buttons = {
            { function(x) return (x.noPlan or x.attached) and not ns.InvestReady(x) and "Plan" or "List" end,
              function(x) return ns.InvestReady(x) or x.noPlan or x.attached end,
              function(x, b)
                  if ns.InvestReady(x) and not x.noPlan then said = ns.ListInvestment(x.id); ns.Refresh(); return end
                  local opts = {}                                                -- 181: attach a plan to a hand purchase
                  for _, c in ipairs(ns.PlanChoices(x.id)) do opts[#opts + 1] = { c[1], c[2] } end
                  if x.attached then opts[#opts + 1] = { "Take the plan off", false } end
                  ns.Menu(b or v, opts, nil, function(plan) said = ns.AttachPlan(x.key, plan or nil); ns.Refresh() end)
              end,
              tip = function(x) if x.noPlan or x.attached then return "Plan", { "Give this hand purchase a plan: its weekly cycle, or a hold for 1, 3 or 7 days. You get a sell date and an exit plan; it stays marked off plan." } end
                  return "List", { "Opens the Sell page with it ready." } end },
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
    -- 113: My goods as a table you can sort and search; 121: what to send to your bank alt.
    local function n0(v) return v > 0 and tostring(v) or "|cff555555–|r" end
    k.table = ns.Table(k, {
        { "item", "Item", wide = 120, keep = 99, get = function(x) return "|cff" .. nameColour(x.id) .. x.name .. "|r" end },
        { "total", "Total", wide = 40, keep = 9, right = true, get = function(x) return tostring(x.total) end },
        { "bags", "Bags", wide = 36, keep = 5, right = true, val = function(x) return x.bags end, get = function(x) return n0(x.bags) end },
        { "bank", "Bank", wide = 36, keep = 5, right = true, val = function(x) return x.bank end, get = function(x) return n0(x.bank) end },
        { "mail", "Mail", wide = 36, keep = 4, right = true, val = function(x) return x.mail end, get = function(x) return n0(x.mail) end },
        { "listed", "Listed", wide = 40, keep = 4, right = true, val = function(x) return x.listed end, get = function(x) return n0(x.listed) end },
        { "each", "Each", wide = 56, keep = 7, right = true, val = function(x) return math.max(x.each, x.vendor) end, get = function(x) return x.vend and "|cffffd100" .. ns.Money(x.vendor) .. " v|r" or x.each > 0 and ns.Money(x.each) or "|cff777777no price|r" end },
        { "worth", "Value", wide = 60, keep = 8, right = true, val = function(x) return x.worth end, get = function(x) return x.worth > 0 and (x.vend and "|cffffd100" or "") .. ns.Money(x.worth) .. (x.vend and " v|r" or "") or "|cff777777–|r" end },
        { "who", "Who", wide = 90, keep = 6, get = function(x) return "|cffaaaaaa" .. table.concat(x.who, ", ") .. "|r" end },
        { "alt", "Bank alt", wide = 56, keep = 3, get = function(x) if not ns.BankAlt() then return "" end; local a = ns.BankAltAdvice(x.id, x.total); return a == "send" and "|cffffd100Send|r" or "|cff777777Keep|r" end },
    }, { name = "stock", button = 52,
        state = function(x) if x.worth <= 0 then return nil end; if x.vend then return "warn" end; return nil end,
        tip = function(x)
            local t = {}
            for _, h in ipairs(ns.Holders(x.id)) do t[#t + 1] = h[1] .. ": " .. h[3] end
            t[#t + 1] = x.each > 0 and ("Cheapest now %s each%s."):format(ns.Money(x.each), x.vendor > 0 and (", a vendor pays %s"):format(ns.Money(x.vendor)) or "") or "No auction price."
            if ns.BankAlt() then local a, why = ns.BankAltAdvice(x.id, x.total); t[#t + 1] = (a == "send" and "|cffffd100Send to %s|r: " or "|cffaaaaaaKeep|r: "):format(ns.BankAlt()) .. why end
            return x.name .. " x" .. x.total, t
        end,
        buttons = { { function(x) local own = type(ns.DB.toBank) == "table" and ns.DB.toBank[x.id]; return own == true and "Keep" or own == false and "Auto" or "Send" end,
            function() return ns.BankAlt() ~= nil end,
            function(x) if type(ns.DB.toBank) ~= "table" then ns.DB.toBank = {} end; local own = ns.DB.toBank[x.id]
                if own == nil then ns.DB.toBank[x.id] = true elseif own == true then ns.DB.toBank[x.id] = false else ns.DB.toBank[x.id] = nil end; ns.Refresh() end } } })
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
    o.rowHigh, o.whyLines = 84, 4                                                   -- 209, 210: room for when to buy and the cooldown
    o.note:SetMaxLines(3)
    o.find = editBox(o, function(words) o.typed, page, said = words, 1, nil; ns.Refresh() end)
    o.make = editBox(o, function(words)
        local n = tonumber(words)
        if n and n >= 1 and n == math.floor(n) and n <= 10000 then ns.DB.shop.n = n; said = nil; ns.Refresh() end
    end)
    o.label, o.amount = text(o, "small"), text(o, "small"); o.label:SetText("Find a craft"); o.amount:SetText("Make")
    o.full = tickBox(o, "Buy the full amount, whatever I hold", function(v) ns.DB.shop.full = v; said = nil; ns.Refresh() end)
    o.live = button(o, "Add to list", function()                       -- 152: crafts stay on the list until you take them off
        local S = ns.DB.shop
        if o.typed or not S.id then say(o)("Pick a craft first."); return end
        said = ns.ShopAdd(S.id, S.n or 1, S.full); S.id, o.typed, page = nil, nil, 1; o.find:SetText(""); o.find:ClearFocus(); ns.Refresh()
    end)
    o.check = button(o, "Check prices", function()                     -- live prices for the craft you're looking at
        local plan = not o.typed and ns.DB.shop.id and ns.ShopPlan(ns.DB.shop.id, ns.DB.shop.n or 1, ns.DB.shop.full)
        if plan then ns.ShopCheck(plan.rows, say(o)) else say(o)("Pick a craft first.") end
    end)
    o.clearList = button(o, "Clear list", function()
        if o.sureClear then o.sureClear = nil; said = ns.ShopClear() else o.sureClear = true; said = "Press Sure? to take everything off the shopping list." end
        ns.Refresh()
    end)
    o.ltable = ns.Table(o, {
        { "item", "Item", wide = 130, keep = 99, get = function(x)
            if x.heading then return "|cffd8c98a" .. x.name .. "|r" end
            if x.head then return (x.done and "|cff8fd0ae" or "|cffffd100") .. x.name .. "|r" .. (x.done and " |cff8fd0ae(done)|r" or "") end
            return "   " .. (x.buy > 0 and "|cffffffff" or "|cff8fd0ae") .. x.name .. "|r"
        end },
        { "n", "Amount", wide = 50, keep = 10, box = true },
        { "need", "To buy", wide = 60, keep = 8, right = true, get = function(x)
            if x.head then return x.done and "|cff8fd0aeAll bought|r" or ("%d left"):format(x.left) end
            return x.buy > 0 and ("%d of %d"):format(x.buy, x.need) or "|cff8fd0aeHas them|r" end },
        { "cost", "Cost", wide = 62, keep = 7, right = true, get = function(x) return num(x.cost) > 0 and ((x.rough and "about " or "") .. ns.Money(x.cost)) or "–" end },
        { "top", "Pay up to", wide = 62, keep = 5, right = true, get = function(x)
            if x.head then return x.profit and ns.Signed(math.floor(x.profit)) or "" end
            return x.how == "vendor" and "|cffaaaaaavendor|r" or num(x.top) > 0 and ns.Money(x.top) or "–" end },
    }, { name = "shoplist", button = 60,
        heading = function(x) return x.heading and ("|cffd8c98a" .. tostring(x.name or "") .. "|r") or nil end,       -- 197: words, never true
        state = function(x) return x.head and (x.done and "good" or nil) or x.part and x.buy == 0 and "good" or nil end,
        tip = function(x)
            if x.head then return x.name, { ("%d to make; ingredients %s."):format(x.plan and x.plan.makes or x.n, ns.Money(x.cost)), x.profit and ("Sells for about %s after the cut and the ingredients."):format(ns.Signed(math.floor(x.profit))) or "No selling price yet.",
                "Make it moves it to My list. Remove takes it off with its ingredients." } end
            return x.name, { ("For %s."):format(table.concat(x.crafts, ", ")), x.step and x.step.why or "You have all of these.", "× takes this ingredient off the list (you have it elsewhere)." }
        end,
        box = function(x) return x.head and x.n or nil end,
        typed = function(x, n) if x.head and n and n >= 1 then ns.ShopAmount(x.id, n); ns.RefreshSoon() end end,
        buttons = {
            { function(x) if x.head then return "Make it" end; local of = ns.Offer(); return of and of.id == x.id and of.stage == "offer" and "Confirm" or "Buy" end,
              function(x) return x.head or x.step ~= nil end,
              function(x) if x.head then said = ns.AddJob(x.id, x.n, "Shopping list") or ""; ns.ShopRemove(x.id); ns.Refresh() else ns.DoStep(x.step, say(o)) end end,
              look = function(x) local of = x.step and ns.Offer(); if of and of.id == x.id and of.stage == "offer" then return of.warn and "warn" or nil end; return x.step and x.step.wait and "dim" or nil end,
              tip = function(x) if x.head then return "Make it", { ("Puts %d %s on My list and takes it off this list."):format(x.n, x.name) } end
                  local of = ns.Offer(); if of and of.id == x.id and of.stage == "offer" then return "Confirm", { ("%d for %s. Click to buy."):format(of.n, ns.Money(of.total)) } end
                  return x.step.title, { x.step.why, x.step.kind == "buy" and "First click asks the auction house for the price; Confirm buys." or nil } end },
            { function(x) return x.head and (o.sureRemove == x.id and "Sure?" or "Remove") or "×" end,
              function(x) return x.head or x.part end,
              function(x)
                  if x.part then ns.ShopSkip(x.id, true); said = ("Took %s off the list. Clear list brings everything back."):format(x.name)
                  elseif o.sureRemove == x.id then o.sureRemove = nil; said = ns.ShopRemove(x.id)
                  else o.sureRemove = x.id; said = "Press Sure? to take it off." end
                  ns.Refresh()
              end,
              tip = function(x) return x.head and "Remove" or "Take off", { x.head and "Takes this craft off the list, with its ingredients. Click twice." or "Takes just this ingredient off: for when you already have it elsewhere." } end },
            { function(x) return ns.Watched(x.id) and "Unwatch" or "Watch" end, function(x) return x.head end, function(x) said = ns.Watch(x.id, not ns.Watched(x.id)); ns.Refresh() end,
              tip = function(x) return "Watch", { "Tells you when its ingredients are cheap. Separate from this list." } end },
        } })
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
    o.tables = { o.ttable, o.ltable }
    o.watchOne = button(o, "Watch", function()
        local id = ns.DB.shop.id
        if id and not o.typed then said = ns.Watch(id, not ns.Watched(id)); ns.Refresh() end
    end)
    o.useTable = function() return o.watch or o.aim or (not o.typed and not ns.DB.shop.id and #ns.ShopList() > 0) end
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
        o.clearList:ClearAllPoints(); o.clearList:SetPoint("TOPRIGHT", -16 - 96 * t, 0); o.clearList:SetSize(80 * t, 20 * t)
        for _, x in ipairs({ o.label, o.find, o.live, o.amount, o.make, o.full, o.full.label }) do x:SetShown(shop) end
        o.clearList:SetShown(shop and #ns.ShopList() > 0)
        o.check:SetShown(shop and ns.DB.shop.id ~= nil and not o.typed)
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
        placeTick(o.full, 14 + 94 * t, y - 23 * t, w - 14 - 94 * t - 12 - 96 * t, t)
        o.check:ClearAllPoints(); o.check:SetPoint("TOPRIGHT", -12, y - 24 * t); o.check:SetSize(92 * t, 20 * t)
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
                    local mine; for _, a in ipairs(x.all) do if a.name == x.name then mine = a end end
                    local same = {}
                    for _, a in ipairs(x.all) do if mine and a.name ~= x.name and a.buff and a.buff == mine.buff then same[#same + 1] = ("%s %s"):format(a.name, a.each > 0 and ns.Money(a.each) or "no price") end end
                    if #same > 0 then t[#t + 1] = ("Same buff (%s): %s. The cheapest is picked unless you already carry enough of one."):format(mine.buff, table.concat(same, " · ")) end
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
    -- 122: Today as a table: each step, how many are waiting, and what it is.
    td.table = ns.Table(td, {
        { "title", "Step", wide = 130, keep = 99, get = function(x) return x.n == 0 and "|TInterface\\RaidFrame\\ReadyCheck-Ready:0|t |cffaaaaaa" .. x.title .. "|r" or "|cffffd100" .. x.title .. "|r" end },
        { "n", "Waiting", wide = 50, keep = 9, right = true, val = function(x) return x.n end, get = function(x) return x.n > 0 and "|cffffb060" .. x.n .. "|r" or "|cff555555–|r" end },
        { "why", "Details", wide = 220, keep = 8, get = function(x) return (x.n == 0 and "|cffaaaaaa" or "") .. x.why .. (x.n == 0 and "|r" or "") end },
    }, { name = "today", item = false, nosort = true, button = 60,
        state = function(x) return x.n > 0 and "warn" or nil end,
        tip = function(x) return x.title, { x.why } end,
        buttons = { { function(x) return x.label end, function(x) return x.n > 0 end, function(x) td.go(x) end } } })
    function td.go(x)
        if type(x.go) == "function" then x.go() else ns.OpenTab(x.go == "Crafting cooldowns" and "Crafting" or x.go); if x.go == "Crafting cooldowns" then win.Crafting.list, win.Crafting.cool, win.Crafting.asking = false, true, nil; ns.Refresh() elseif x.go == "Crafting" then win.Crafting.list, win.Crafting.cool, win.Crafting.asking = true, false, nil; ns.Refresh() end end
    end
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
    rp.find = editBox(rp, function(words) RF.find, page, said = words, 1, nil; ns.Refresh() end)
    rp.findLabel = text(rp, "small"); rp.findLabel:SetText("Find")
    function rp.head(w, t)
        local x, y = 12, 0
        for _, o in ipairs({ { rp.char, 120 }, { rp.prof, 130 }, { rp.state, 150 }, { rp.sort, 130 } }) do
            local bw = math.min(o[2] * t, w - 24)
            if x > 12 and x + bw > w - 12 then x, y = 12, y - 24 * t end
            at(o[1], x, y); o[1]:SetSize(bw, 20 * t); x = x + bw + 4
        end
        local fw = w - 12 - x - 34 * t
        if fw < 120 * t then x, y, fw = 12, y - 24 * t, w - 24 - 34 * t end
        at(rp.findLabel, x + 2, y - 4 * t); rp.find:ClearAllPoints(); rp.find:SetPoint("TOPLEFT", x + 34 * t, y); rp.find:SetSize(fw, 20 * t)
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
        { "evidence", "Evidence", wide = 70, keep = 7.5, get = function(x) return ns.EvidenceLabel(x.evidence) end },     -- 189
    }, { name = "recipebook",
        tip = function(x)
            local t = {
                x.group == "now" and "|cff8fd0aeWorth making today|r: it passes your crafting thresholds at today's prices." or
                    ("|cffffb060Sometimes worth making|r: on %d of the last %d days%s. Not today. Profit a craft is for a typical good day."):format(x.days, x.of, x.weekday and ", mostly " .. x.weekday or ""),
                "Where: " .. ns.RecipeWhere(x) .. ". Pays back in " .. ns.RecipePayback(x) .. ".",
                x.state == "learn" and x.who .. " can learn it." or x.state == "skill" and ("Needs %s %d. %s has %d."):format(profession(x.prof), x.skill, x.who, num(x.has)) or ("Open %s's %s window to check whether they know it."):format(x.who, profession(x.prof)),
                x.source and "In game: " .. x.source or (x.from ~= "Unknown" and x.info ~= "" and x.from .. ": " .. x.info or ""),
                x.auction and ("The auction house price is the cheapest copy at the last price update (%s old)."):format(ns.PriceAge()) or "",
                x.evidence and ns.EvidenceLine(x.evidence) or "No practice record for this craft yet: Strong ones are the ones worth buying a recipe for.",
            }
            for _, l in ipairs(ns.SourceLines(x.id)) do t[#t + 1] = l end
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
    ledgerPages()
    cyclesPage()
    boardPage()
    realPage()
    sellPage()
    local pp = CreateFrame("Frame", nil, win); win.Professions = pp            -- 123
    pp.P = profPanel(pp, false)
end

---------------------------------------------------------------------------------------------------
-- 118/119. The Sell page, in the main window, opened on its own beside the auction house. Scan once, then Post, Post, Post:
-- the queue on the left (a dot each: green ready, red not this time, a tick when posted, grey skipped), the item you're on
-- on the right with every price level, and big Skip and Post buttons at the bottom. Clicking, sorting and scrolling never
-- search: they only redraw. Posting uses the scan when it's under 5 minutes old. One click (or key press) posts one item.
local DOT = { ready = "|TInterface\\COMMON\\Indicator-Green:0|t", no = "|TInterface\\COMMON\\Indicator-Red:0|t", skip = "|TInterface\\COMMON\\Indicator-Gray:0|t", done = "|TInterface\\RaidFrame\\ReadyCheck-Ready:0|t" }
local SP = { posted = {}, order = {} }                                  -- posted this session: { [id] = { qty, price, name } }
ns.SellState = SP
local function queueRows()
    local out, seen = {}, {}
    for _, r in ipairs(ns.SellList()) do
        if not r.who and not r.bank and ns.SellFilter(r) then
            r.dot = (r.skipped or r.instead) and "skip" or r.ticked and "ready" or SP.posted[r.id] and "done" or "no"
            out[#out + 1] = r; seen[r.id] = true
        end
    end
    for id, x in pairs(SP.posted) do
        if not seen[id] then out[#out + 1] = { id = id, name = x.name, qty = x.qty, have = 0, price = x.price, dot = "done", posted = true, state = 99, why = ("Posted %d at %s."):format(x.qty, ns.Money(x.price)) } end
    end
    return out
end
local function counts(list)
    local ready, skip, total, done = 0, 0, 0, 0
    for _, r in ipairs(list) do
        if r.dot == "ready" then ready = ready + 1; total = total + r.qty * r.price * (1 - (MarketTrader_Data.cut or 5) / 100) elseif r.dot == "skip" then skip = skip + 1 elseif r.dot == "done" then done = done + 1 end
    end
    return ready, skip, total, done
end
-- How far the scan has got: ticked items with a live answer in the last 5 minutes, and how many are still waiting.
local function scanned(list)
    local fresh, want, busy = 0, 0, 0
    for _, r in ipairs(list) do
        if r.dot == "ready" then
            want = want + 1
            local at = ns.LiveAt(r.id)
            if at and ns.now() - at <= 300 then fresh = fresh + 1 end
            if ns.Checking(r.id) then busy = busy + 1 end
        end
    end
    return fresh, want, busy
end
function sellPage()
    local p = CreateFrame("Frame", nil, win); win.Sell = p
    p.scroll = ns.ScrollBar(p, function(first) page = first; ns.ScrollRefresh() end)
    p.pages = text(p, "dim")
    p.top = text(p, "small"); p.top:SetWordWrap(false)
    p.scanB = button(p, "Scan", function()
        if not ns.atAuctionHouse then said = "Open the auction house first."; return ns.Refresh() end
        SP.scanning = true; ns.CheckAllSoon(true); ns.Refresh()
    end)
    p.stopB = button(p, "Stop", function()
        SP.scanning = nil
        for _, r in ipairs(queueRows()) do if ns.Checking(r.id) and ns.CancelSearch then ns.CancelSearch(r.id) end end
        ns.Refresh()
    end)
    p.auctionsB = button(p, "My auctions", function() ns.OpenTab("Auctions") end)
    p.findLabel = text(p, "small"); p.findLabel:SetText("Find")
    p.find = editBox(p, function(words) ns.sellSearch = words; ns.Refresh() end)
    p.invFirst = tickBox(p, "Investments first", function(v) ns.DB.ui.investFirst = v; ns.Refresh() end)
    p.below = tickBox(p, "Post below the cheapest", function(v) ns.DB.ui.below = v; ns.Reprice(); ns.Refresh() end)
    p.queue = ns.Table(p, {
        { "item", "Item", wide = 120, keep = 99, get = function(x) return DOT[x.dot] .. " |cff" .. nameColour(x.id) .. x.name .. "|r" .. (x.tag and " |cffffb060" .. x.tag .. "|r" or "") end },
        { "bags", "Bags", wide = 40, keep = 7, right = true, val = function(x) return x.have end, get = function(x) return tostring(x.have or 0) end },
        { "qty", "Post", wide = 38, keep = 8.5, right = true, val = function(x) return x.qty end, get = function(x) return x.qty > 0 and "|cffffffff" .. x.qty .. "|r" or "|cff555555–|r" end },
        { "listed", "Listed", wide = 42, keep = 5, right = true, val = function(x) return x.listed or 0 end, get = function(x) return num(x.listed) > 0 and tostring(x.listed) or "|cff555555–|r" end },
        { "price", "Your price", wide = 64, keep = 9, right = true, val = function(x) return x.price end, get = function(x) if x.instead then return ("|cffffd100→ %s|r"):format(x.instead == "bank" and "Bank" or x.instead) end; return x.price > 0 and ns.Money(x.price) or "–" end },
    }, { name = "sellqueue",
        selected = function(x) return SP.sel == x.id end,
        state = function(x) return x.dot == "ready" and "good" or nil end,                       -- 168: not posting is grey, not red
        tip = function(x) return x.name, { x.why or "", x.invest and ns.HeldText and ns.HeldText(x.invest) or x.paid and ("Paid %s each."):format(ns.Money(math.floor(x.paid))) or "" } end,
        click = function(x)
            SP.sel, SP.edit = x.id, nil
            if x.dot == "skip" then ns.SetSkip(x.id, false)                            -- grey: click to bring it back
            elseif ns.atAuctionHouse and not x.posted and x.have > 0 then ns.Prepare(x, true) end
            ns.Refresh()
        end })
    -- the item you're on
    local q = CreateFrame("Frame", nil, p); p.detail = q
    q.back = q:CreateTexture(nil, "BACKGROUND"); q.back:SetAllPoints(); q.back:SetColorTexture(1, 1, 1, .03)
    q.name = text(q, "title"); q.name:SetWordWrap(false)
    q.edit = button(q, "Edit", function() SP.edit = not SP.edit; local s = ns.sale; if s then s.fresh = true end; ns.Refresh() end)
    q.labels, q.values = {}, {}
    for i, w in ipairs({ "Price", "Deposit", "Duration", "Quantity", "Paid", "Profit" }) do q.labels[i] = text(q, "small"); q.labels[i]:SetText("|cffd8c98a" .. w .. "|r"); q.values[i] = text(q, "small") end
    q.qty = editBox(q, function() local s = ns.sale; if s and s.stage == "confirm" then s.stage = "ready" end; ns.Refresh() end)
    -- 128: quick amounts, so you don't have to type: the suggested batch, half your bags, all of them. They only fill the box.
    local function setQty(n)
        local s = ns.sale
        if not (s and (s.stage == "ready" or s.stage == "confirm")) then return end
        n = math.max(1, math.min(s.spare or s.have, math.floor(n)))
        SP.edit = true; s.stage = "ready"; s.qty = n; q.qty:SetText(tostring(n)); q.price:SetText(s.price); ns.Refresh()
    end
    q.batch = button(q, "Batch", function() local s = ns.sale; if s then setQty(s.asked or s.qty) end end)
    q.half = button(q, "½", function() local s = ns.sale; if s then setQty((s.spare or s.have) / 2) end end)
    q.all = button(q, "All", function() local s = ns.sale; if s then setQty(s.spare or s.have) end end)
    q.price = moneyBox(q, function() local s = ns.sale; if s and s.stage == "confirm" then s.stage = "ready" end; ns.Refresh() end)
    q.dur = button(q, "", function()
        ns.Menu(q.dur, { { "2 hours", 1 }, { "8 hours", 2 }, { "24 hours", 3 } }, ns.sale and ns.sale.duration, function(v) local s = ns.sale; if s and v then s.duration, s.fresh = v, true; if s.stage == "confirm" then s.stage = "ready" end end; ns.Refresh() end)
    end)
    -- 138: one button per listing length: the recommended one green, ones advised against red. Your click is final.
    q.durs = {}
    for k = 1, 3 do
        local b = button(q, ({ "2h", "8h", "24h" })[k], function()
            local s = ns.sale
            if s and (s.stage == "ready" or s.stage == "confirm") then s.duration, s.stage = k, "ready"; ns.Refresh() end
        end)
        b:SetScript("OnEnter", function() if b.tipLines then ns.ShowTip(b, "ANCHOR_TOP", b.tipTitle, b.tipLines) end end)
        b:SetScript("OnLeave", function() GameTooltip:Hide() end)
        q.durs[k] = b
    end
    q.choice = {}
    for i = 1, 4 do q.choice[i] = button(q, "", function() local c = ns.sale and ns.sale.choices and ns.sale.choices[i]; if c then ns.Choose(c.key) end end) end
    q.note = text(q, "dim"); q.note:SetMaxLines(3)
    -- 148: why the row is coloured, on a line of its own, and the facts behind it at the foot; hover either for all of it
    q.status = text(q, "small"); q.status:SetWordWrap(true); q.status:SetMaxLines(2)
    q.facts = text(q, "dim"); q.facts:SetWordWrap(true); q.facts:SetMaxLines(3)
    local function hit(over, get)
        local f = CreateFrame("Frame", nil, q); f:EnableMouse(true); f:SetAllPoints(over)
        f:SetScript("OnEnter", function() local title, lines = get(); if title then ns.ShowTip(f, "ANCHOR_TOP", title, lines) end end)
        f:SetScript("OnLeave", function() GameTooltip:Hide() end)
        return f
    end
    q.statusHit = hit(q.status, function() return q.statusTitle, q.statusLines end)
    q.noteHit = hit(q.note, function() return q.noteFull and "Advice", q.noteFull and { q.noteFull } end)
    q.factsHit = hit(q.facts, function() return q.factLines and "Facts", q.factLines end)
    q.craft = button(q, "Craft instead", function() ns.CraftInsteadSale() end)
    q.report = button(q, "Report", function() local id = SP.sel or (ns.sale and ns.sale.id); if id then ns.ShowReport(id) end end)
    q.history = button(q, "History", function() local id = SP.sel or (ns.sale and ns.sale.id); if id then ns.ShowHistory(id) end end)     -- 155
    q.head1, q.head2 = text(q, "small"), text(q, "small"); q.head1:SetText("|cffd8c98aUnit price|r"); q.head2:SetText("|cffd8c98aQuantity|r"); q.head2:SetJustifyH("RIGHT")
    q.line = q:CreateTexture(nil, "ARTWORK"); q.line:SetColorTexture(.5, .5, .5, .35); q.line:SetHeight(1)
    q.ladder = {}
    function q.levelRow(i)
        local b = q.ladder[i]
        if not b then
            b = CreateFrame("Button", nil, q); b:EnableMouse(true)
            b.shade = b:CreateTexture(nil, "BACKGROUND"); b.shade:SetAllPoints()
            b.l, b.r = text(b, "small"), text(b, "small"); b.r:SetJustifyH("RIGHT")
            b.l:SetPoint("LEFT", 4, 0); b.r:SetPoint("RIGHT", -4, 0)
            b:SetScript("OnClick", function()                            -- just under this level
                local s = ns.sale
                if not (b.price and s and s.id == SP.sel and (s.stage == "ready" or s.stage == "confirm")) then return end
                s.price = math.max(1, b.price - (b.mine and 0 or 1)); s.pick, s.fresh = nil, true
                if s.stage == "confirm" then s.stage = "ready" end
                ns.Refresh()
            end)
            b:SetScript("OnEnter", function() b.shade:SetColorTexture(1, 1, 1, .08) end)
            b:SetScript("OnLeave", function() b.shade:SetColorTexture(1, 1, 1, b.stripe and ns.StripeAlpha() or 0) end)
            q.ladder[i] = b
        end
        return b
    end
    q.floor = text(q, "dim")
    -- the bottom
    p.bar = p:CreateTexture(nil, "BACKGROUND"); p.bar:SetColorTexture(1, 1, 1, .06)
    p.barFill = p:CreateTexture(nil, "ARTWORK"); p.barFill:SetColorTexture(.42, .72, .95, .5)
    p.progress = text(p, "small"); p.progress:SetJustifyH("CENTER")
    p.status = text(p, "small"); p.status:SetWordWrap(false)
    p.skip = button(p, "Skip", function() if ns.sale and ns.sale.id then ns.SkipSale() elseif SP.sel then ns.SetSkip(SP.sel, true) end; ns.Refresh() end)
    -- 147: instead of posting, send it to one of your characters or put it in the bank
    -- 151: "Keep some…": how many to keep on this character before selling any (the same number as Professions' Keep on hand)
    p.keepAsk = CreateFrame("Frame", nil, p); p.keepAsk:SetFrameStrata("DIALOG"); p.keepAsk:Hide()
    p.keepAsk.back = p.keepAsk:CreateTexture(nil, "BACKGROUND"); p.keepAsk.back:SetAllPoints(); p.keepAsk.back:SetColorTexture(.08, .09, .11, .97)
    p.keepAsk.label = text(p.keepAsk, "small"); p.keepAsk.label:SetPoint("TOPLEFT", 10, -10)
    p.keepAsk.box = editBox(p.keepAsk, function() end); p.keepAsk.box:SetPoint("TOPLEFT", 10, -30); p.keepAsk.box:SetSize(60, 20)
    p.keepAsk.ok = button(p.keepAsk, "OK", function()
        local n = tonumber(p.keepAsk.box:GetText() or "")
        if not n or n < 0 or n ~= math.floor(n) then said = "Type a whole number to keep."; return ns.Refresh() end
        ns.KeepOnHand(p.keepAsk.id, n); p.keepAsk:Hide(); if ns.Changed then ns.Changed() end
        if ns.sale and ns.sale.id == p.keepAsk.id and ns.sale.stage ~= "posting" then ns.sale = nil end
        said = n > 0 and ("Keeping %d %s on this character; only what's above that is offered."):format(n, ns.GoodName(p.keepAsk.id)) or ("No longer keeping any %s back."):format(ns.GoodName(p.keepAsk.id))
        ns.PrepareNext(); ns.Refresh()
    end); p.keepAsk.ok:SetPoint("TOPLEFT", 78, -30); p.keepAsk.ok:SetSize(50, 20)
    p.keepAsk.cancel = button(p.keepAsk, "Cancel", function() p.keepAsk:Hide() end); p.keepAsk.cancel:SetPoint("TOPLEFT", 132, -30); p.keepAsk.cancel:SetSize(60, 20)
    function p.askKeep(id)
        p.keepAsk.id = id
        p.keepAsk.label:SetText(("Keep how many %s before selling?"):format(ns.GoodName(id)))
        p.keepAsk.box:SetText(tostring(ns.KeepOnHand(id) or 10))
        p.keepAsk:ClearAllPoints(); p.keepAsk:SetPoint("BOTTOMLEFT", p.instead, "TOPLEFT", 0, 4); p.keepAsk:SetSize(240, 60); p.keepAsk:Show()
        pcall(function() p.keepAsk.box:SetFocus() end)
    end
    p.instead = button(p, "Instead: Keep", function()
        local id = ns.sale and ns.sale.id or SP.sel
        if not id then said = "Click an item first."; return ns.Refresh() end
        local options, names = { { "Keep: post it", false } }, {}
        local alt = ns.BankAlt and ns.BankAlt()
        for who in pairs(ns.DB.hold or {}) do if who ~= "Shared bank" and who ~= ns.char then names[#names + 1] = who end end
        for who in pairs(ns.DB.prof or {}) do local seen = who == ns.char; for _, n in ipairs(names) do if n == who then seen = true end end; if not seen then names[#names + 1] = who end end
        table.sort(names, function(a, b) if (a == alt) ~= (b == alt) then return a == alt end return a < b end)
        for _, who in ipairs(names) do options[#options + 1] = { (who == alt and "Mail to %s (bank alt)" or "Mail to %s"):format(who), who } end
        options[#options + 1] = { "My bank", "bank" }
        options[#options + 1] = { ns.KeepOnHand(id) and ("Keep some… (now %d)"):format(ns.KeepOnHand(id)) or "Keep some…", "keep" }
        ns.Menu(p.instead, options, ns.Instead(id) or false, function(v)
            if v == "keep" then return p.askKeep(id) end
            said = ns.SetInstead(id, v or nil)
            if not v and ns.KeepOnHand(id) then ns.KeepOnHand(id, 0); said = said .. " No longer keeping any back." end
            ns.Refresh()
        end)
    end)
    p.post = button(p, "Post", function()                                       -- one click, one auction
        local s = ns.sale
        local function go(x)
            local qty = SP.edit and q.qty:GetText() or tostring(x.qty)
            local price = SP.edit and q.price:GetText() or ns.Money(x.price, true)
            ns.Post(qty, price)
        end
        if s and (s.stage == "ready" or s.stage == "confirm") then return go(s) end
        ns.sale = nil; ns.PrepareNext(nil, true)
        s = ns.sale
        if s then SP.sel = s.id end
        if s and s.stage == "ready" then go(s) end                         -- scanned a moment ago: posts now
        ns.Refresh()
    end)
    p.big = { p.skip, p.post }
    for _, b in ipairs(p.big) do if b.label and b.label.SetFontObject then b.label:SetFontObject(ns.Font.title) end end
end
function fitSell(p, w, h, t)
    if not p then return end
    local y = 0
    local bw = 70 * t
    p.stopB:ClearAllPoints(); p.stopB:SetPoint("TOPRIGHT", -12, y); p.stopB:SetSize(bw, 20 * t)
    p.scanB:ClearAllPoints(); p.scanB:SetPoint("TOPRIGHT", -16 - bw, y); p.scanB:SetSize(bw, 20 * t)
    p.auctionsB:ClearAllPoints(); p.auctionsB:SetPoint("TOPRIGHT", -20 - 2 * bw, y); p.auctionsB:SetSize(90 * t, 20 * t)
    at(p.top, 14, y - 4 * t, -(28 + 2 * bw + 90 * t))
    y = y - 24 * t
    local wide = w >= 620 * t
    local lw = wide and math.floor(math.max(260 * t, w * .42)) or w - 24
    at(p.findLabel, 14, y - 4 * t); p.find:ClearAllPoints(); p.find:SetPoint("TOPLEFT", 14 + 30 * t, y); p.find:SetSize(math.max(60 * t, lw - 30 * t - 140 * t), 20 * t)
    placeTick(p.invFirst, 14 + lw - 130 * t, y, 130 * t, t)
    if wide then placeTick(p.below, 12 + lw + 10, y, w - lw - 34, t) end
    p.below:SetShown(wide); p.below.label:SetShown(wide)
    y = y - 24 * t
    -- bottom: progress bar, then Skip and Post
    local foot = 64 * t
    local yb = h - 22 - 30 * t
    p.skip:ClearAllPoints(); p.skip:SetPoint("TOPLEFT", 12, -yb); p.skip:SetSize((w - 32) * .2, 30 * t)
    p.instead:ClearAllPoints(); p.instead:SetPoint("TOPLEFT", 16 + (w - 32) * .2, -yb); p.instead:SetSize((w - 32) * .22, 30 * t)
    p.post:ClearAllPoints(); p.post:SetPoint("TOPRIGHT", -12, -yb); p.post:SetSize((w - 32) * .58, 30 * t)
    local yp = yb - 22 * t
    p.bar:ClearAllPoints(); p.bar:SetPoint("TOPLEFT", 12, -yp); p.bar:SetSize(w - 24, 18 * t)
    p.barFill:ClearAllPoints(); p.barFill:SetPoint("TOPLEFT", 12, -yp); p.barFill:SetHeight(18 * t)
    p.progress:ClearAllPoints(); p.progress:SetPoint("TOPLEFT", 12, -yp - 3 * t); p.progress:SetSize(w - 24, 14 * t)
    at(p.status, 14, -yp + 16 * t, -12); p.status:SetHeight(14 * t)
    local listH = yp - 20 * t + y
    SP.wide, SP.t = wide, t
    p.scroll:ClearAllPoints(); p.scroll:SetPoint("TOPLEFT", 12 + lw - 8, y - 30 * t)
    p.pages:Hide()
    if wide then
        SP.rows = p.queue.layout(12, y, lw - 10, listH, t)
        p.scroll:SetHeight(math.max(10, listH - 30 * t))
        local q = p.detail
        q:ClearAllPoints(); q:SetPoint("TOPLEFT", 12 + lw + 10, y); q:SetSize(w - 34 - lw, listH)
        SP.qw, SP.qh = w - 34 - lw, listH
    else                                                                           -- narrow: the queue on top, the item under it
        local qh = math.floor(math.min(listH - 90 * t, math.max(listH * .55, 220 * t)))
        if qh < 90 * t then qh = 0 end                                             -- no room for the item: the queue alone
        SP.rows = p.queue.layout(12, y, lw - 10, listH - qh - (qh > 0 and 6 or 0), t)
        p.scroll:SetHeight(math.max(10, listH - qh - 36 * t))
        local q = p.detail
        q:SetShown(qh > 0)
        q:ClearAllPoints(); q:SetPoint("TOPLEFT", 12, y - (listH - qh)); q:SetSize(w - 24, math.max(1, qh))
        SP.qw, SP.qh = w - 24, qh
    end
    if wide then p.detail:Show() end
end
function layoutDetail(q, w, h, t, editing, choices)
    -- Top down, as much as fits: the name, the summary, the choices, the advice, then the price levels.
    local y = -4
    q.name:ClearAllPoints(); q.name:SetPoint("TOPLEFT", 8, y)
    q.edit:ClearAllPoints(); q.edit:SetPoint("TOPRIGHT", -6, y); q.edit:SetSize(54 * t, 18 * t)
    q.report:ClearAllPoints(); q.report:SetPoint("TOPRIGHT", -64 * t, y); q.report:SetSize(54 * t, 18 * t)
    q.history:ClearAllPoints(); q.history:SetPoint("TOPRIGHT", -122 * t, y); q.history:SetSize(54 * t, 18 * t)
    q.name:SetPoint("TOPRIGHT", -182 * t, y)
    y = y - 22 * t
    local sh = q.status:IsShown() and math.min(26 * t, math.max(13 * t, (q.status:GetStringHeight() or 12) + 2)) or 0
    q.status:ClearAllPoints(); q.status:SetPoint("TOPLEFT", 8, y); q.status:SetWidth(w - 16); q.status:SetHeight(math.max(1, sh))
    y = y - sh - (sh > 0 and 4 * t or 0)
    local half = (w - 16) / 2
    for i = 1, 6 do
        local col, row = (i - 1) % 2, math.floor((i - 1) / 2)
        local x = 8 + col * half
        q.labels[i]:ClearAllPoints(); q.labels[i]:SetPoint("TOPLEFT", x, y - row * 20 * t - 3 * t); q.labels[i]:SetWidth(60 * t)
        q.values[i]:ClearAllPoints(); q.values[i]:SetPoint("TOPLEFT", x + 62 * t, y - row * 20 * t - 3 * t); q.values[i]:SetWidth(half - 66 * t)
    end
    q.price:SetShown(editing); q.qty:SetShown(editing); q.dur:Hide()
    local dw = math.max(18 * t, math.min(40 * t, (half - 66 * t - 8) / 3))
    for k, b in ipairs(q.durs) do b:ClearAllPoints(); b:SetPoint("TOPLEFT", 8 + 62 * t + (k - 1) * (dw + 4), y - 20 * t); b:SetSize(dw, 18 * t) end
    -- the quick amounts get a line of their own, under the summary
    local qb = 34 * t
    for k, b in ipairs({ q.batch, q.half, q.all }) do
        b:ClearAllPoints(); b:SetPoint("TOPLEFT", 8 + half + 62 * t + (k - 1) * (qb + 4) + (k > 1 and 12 * t or 0), y - 60 * t); b:SetSize(k == 1 and qb + 12 * t or qb, 18 * t)
    end
    q.quickRoom = half - 62 * t >= qb * 3 + 24 * t and h + y - 82 * t >= 0
    if editing then q.values[4]:ClearAllPoints(); q.values[4]:SetPoint("TOPLEFT", 8 + half + 106 * t, y - 23 * t); q.values[4]:SetWidth(math.max(20, half - 110 * t)) end
    q.values[4]:SetWordWrap(false)
    if editing then
        q.price:ClearAllPoints(); q.price:SetPoint("TOPLEFT", 8 + 62 * t, y); q.price:SetSize(math.min(half - 66 * t, q.price:Needs(20 * t) + 10), 20 * t)
        q.dur:ClearAllPoints(); q.dur:SetPoint("TOPLEFT", 8 + 62 * t, y - 20 * t); q.dur:SetSize(math.min(half - 66 * t, 80 * t), 18 * t)
        q.qty:ClearAllPoints(); q.qty:SetPoint("TOPLEFT", 8 + half + 62 * t, y - 20 * t); q.qty:SetSize(40 * t, 18 * t)
    end
    y = y - (q.wantQuick and q.quickRoom and 82 or 62) * t
    local left = h + y                                                              -- room below the summary
    local n = choices or 0
    if left < 24 * t then n = 0 end
    for i, b in ipairs(q.choice) do
        b:SetShown(i <= n)
        if i <= n then local cw = (w - 16 - (n - 1) * 4) / n; b:ClearAllPoints(); b:SetPoint("TOPLEFT", 8 + (i - 1) * (cw + 4), y); b:SetSize(cw, 20 * t) end
    end
    if n > 0 then y = y - 24 * t; left = left - 24 * t end
    local craftOn = q.craft:IsShown() and left >= 22 * t
    q.craft:SetShown(craftOn)
    local noteH = math.max(0, math.min(left - 4 * t, 46 * t, (q.note:GetStringHeight() or 0) + 4))
    q.note:SetShown(noteH >= 12 * t)
    q.note:ClearAllPoints(); q.note:SetPoint("TOPLEFT", 8, y); q.note:SetWidth(w - 16 - (craftOn and 100 * t or 0)); q.note:SetHeight(math.max(1, noteH))
    q.note:SetMaxLines(math.max(1, math.floor(noteH / (12 * t))))
    q.craft:ClearAllPoints(); q.craft:SetPoint("TOPRIGHT", -6, y); q.craft:SetSize(94 * t, 20 * t)
    local used = math.max(noteH, craftOn and 22 * t or 0)
    y, left = y - used, left - used
    local rh = 18 * t
    local fh = 0
    if q.facts:GetText() and q.facts:GetText() ~= "" then
        q.facts:SetWidth(w - 20); fh = math.min(38 * t, (q.facts:GetStringHeight() or 12) + 2)
        if left - fh - 19 * t - 16 * t - 3 < 2 * rh then fh = 0 end                 -- the price levels come first
    end
    q.facts:SetShown(fh > 0)
    q.facts:ClearAllPoints(); q.facts:SetPoint("BOTTOMLEFT", 10, 4 + 16 * t); q.facts:SetWidth(w - 20); q.facts:SetHeight(math.max(1, fh))
    left = left - (fh > 0 and fh + 2 * t or 0)
    local rows = math.floor((left - 19 * t - 16 * t - 3) / rh)                     -- the heading, the vendor line at the foot
    if rows < 2 then rows = 0 end
    for _, f in ipairs({ q.head1, q.head2, q.line, q.floor }) do f:SetShown(rows > 0) end
    q.head1:ClearAllPoints(); q.head1:SetPoint("TOPLEFT", 12, y); q.head2:ClearAllPoints(); q.head2:SetPoint("TOPRIGHT", -12, y)
    y = y - 16 * t
    q.line:ClearAllPoints(); q.line:SetPoint("TOPLEFT", 8, y); q.line:SetWidth(w - 16)
    y = y - 3
    for i = 1, rows do local b = q.levelRow(i); b:ClearAllPoints(); b:SetPoint("TOPLEFT", 8, y - (i - 1) * rh); b:SetSize(w - 16, rh) end
    for i = rows + 1, #q.ladder do q.ladder[i]:Hide() end
    q.rows = rows
    q.floor:ClearAllPoints(); q.floor:SetPoint("BOTTOMLEFT", 10, 4); q.floor:SetWidth(w - 20); q.floor:SetHeight(14 * t)
end
function drawSell()
    local p = win.Sell
    if not p or not p:IsShown() then return end
    local list = keep("sellq", queueRows)
    local ready, skip, total, done = counts(list)
    local fresh, want, busy = scanned(list)
    if busy == 0 then SP.scanning = nil end
    p.top:SetText(("Posting |cffffffff%d|r · Skipping %d · Posted %d · Potential sale |cffffffff%s|r"):format(ready, skip, done, ns.Money(math.floor(total))))
    p.invFirst:SetChecked(ns.DB.ui.investFirst ~= false)
    if not ns.scrolling then fitSell(p, p:GetWidth(), p:GetHeight(), ns.TextScale()) end
    local off = span(p, #list, SP.rows or 6)
    p.queue.fill(list, off)
    local s = ns.sale
    if s and s.id then SP.sel = s.id end
    local row
    for _, r in ipairs(list) do if r.id == SP.sel then row = r end end
    if not row and #list > 0 and not SP.sel then row = list[1]; SP.sel = row.id end
    local q = p.detail
    local live = s and s.id == SP.sel and (s.stage == "ready" or s.stage == "confirm")
    local editing = SP.edit and live and true or false
    q.craft:SetShown(live and s.craft and true or false)
    local nch = live and s.choices and #s.choices > 1 and math.min(4, #s.choices) or 0
    q.edit:SetText(SP.edit and "Done" or "Edit"); q.edit:SetEnabled(live and true or false)
    if live and s.wake then
        s.wake, s.armed = nil, false
        C_Timer.After(.4, function() s.armed = true; if ns.sale == s then ns.Refresh() end end)
    end
    if live and s.fresh then s.fresh = nil; q.qty:SetText(tostring(s.qty)); q.price:SetStep(ns.PriceStep()); q.price:SetText(s.price) end
    local id = row and row.id or (s and s.id)
    local name = row and row.name or s and s.name or nil
    q.name:SetText(name and ("|cff%s%s|r"):format(nameColour(id), name) .. (s and s.id == id and s.stage == "checking" and "  |cffaaaaaachecking...|r" or "") or "|cffaaaaaaClick an item, or press Post for the next one|r")
    local qty = live and (editing and tonumber(q.qty:GetText()) or s.qty) or row and row.qty or 0
    local price = live and (editing and ns.ParseMoney(q.price:GetText()) or s.price) or row and row.price or 0
    local dur = live and s.duration or 2
    local dep = id and qty > 0 and num(C_AuctionHouse.CalculateCommodityDeposit(id, dur, qty)) or 0
    local paid = live and s.paid or row and row.paid
    local back = (price or 0) * qty * (1 - (MarketTrader_Data.cut or 5) / 100)
    local profit = paid and back - paid * qty - dep or nil
    local bags = live and s.have or row and row.have or 0
    local up = live and s.listed or row and row.listed or 0
    local keeping = live and s.keep or row and row.keep
    local qtext = ("|cffffffff%d|r of %d in bags%s%s"):format(qty, bags, keeping and (" · keeping %d"):format(keeping) or "", num(up) > 0 and (" · %d listed"):format(up) or "")
    local vals = { price and price > 0 and ns.Money(price) or "–", ns.Money(dep), HOURS[dur] or "–", qtext, paid and ns.Money(math.floor(paid)) or "–", profit and ns.Signed(profit) or "–" }
    for i = 1, 6 do q.values[i]:SetText((editing and i == 1 or live and i == 3) and "" or vals[i]) end
    -- 138: what each listing length would do at this price and amount
    local rec = live and s.plainDuration
    if live and s.pick and s.choices then for _, c in ipairs(s.choices) do if c.key == s.pick then rec = c.duration end end end
    local cutP = 1 - (MarketTrader_Data.cut or 5) / 100
    for k, b in ipairs(q.durs) do
        b:SetShown(live and true or false)
        if live then
            local hours = ns.LIST_HOURS[k]
            local c = s.levels and ns.SellChance(id, price, qty, hours, s.levels)
            local dk = num(C_AuctionHouse.CalculateCommodityDeposit(id, k, qty))
            local expect = c and c * price * qty * cutP - (1 - c) * dk
            local against = k ~= rec and c and (c < 1 / 3 or expect <= 0)
            b.face:SetColorTexture(unpack(k == rec and { .16, .42, .24, .95 } or against and { .5, .15, .13, .95 } or { .24, .25, .27, .95 }))
            b:SetText((k == dur and "|cffffffff" or "|cffb0b0b0") .. ({ "2h", "8h", "24h" })[k] .. "|r")
            b.tipTitle = ("%d hours%s"):format(hours, k == rec and ": recommended" or against and ": advised against" or "")
            b.tipLines = {
                c and ("About %d%% likely to sell all %d in %d hours."):format(math.floor(c * 100 + .5), qty, hours) or "How fast it sells isn't known.",
                ("Deposit %s, lost if they don't sell."):format(ns.Money(dk)),
                expect and ("Expected: %s after the cut, allowing for the deposit at risk."):format(ns.Signed(math.floor(expect))) or nil,
                k == dur and "|cffaaaaaaThis is the one set.|r" or "|cffaaaaaaClick to list for this long.|r" }
        end
    end
    if editing then q.values[4]:SetText(("of %d%s"):format(bags, num(up) > 0 and (" · %d up"):format(up) or "")) end
    q.dur:SetText(HOURS[dur] or "")
    for i, b in ipairs(q.choice) do
        local c = live and s.choices and s.choices[i]
        if c then b:SetText(("%s %s"):format(c.label, ns.Money(c.price))); if s.pick == c.key then b.face:SetColorTexture(ns.Face()) else b.face:SetColorTexture(.24, .25, .27, .95) end end
    end
    local over = live and qty > 0 and ns.OverListed and ns.OverListed(id, qty, ns.LIST_HOURS[dur] or 24)
    local extra = {}
    local inv = live and s.invest or row and row.invest
    if inv and ns.TargetText then extra[#extra + 1] = ns.TargetText(inv) end
    local pf = id and qty > 0 and ns.PaidFor and ns.PaidFor(id, qty)                          -- 91: exactly what these cost, oldest first
    if pf and pf.covered and pf.covered > 0 then extra[#extra + 1] = ns.PaidText(pf) .. (" Break-even %s each."):format(ns.Money(ns.BreakEven(pf.each))) end
    if live and profit and profit < 0 then extra[#extra + 1] = ("|cffffb060Loses %s against what you paid.|r"):format(ns.Money(math.floor(-profit))) end
    if over then extra[#extra + 1] = "|cffffb060" .. over .. "|r" end
    local first = live and s.note or s and s.id == id and s.note or row and row.why or ""
    if live and (price ~= s.plainPrice or qty ~= (s.noteQty or s.qty) or dur ~= s.plainDuration) then       -- 139: changed since the advice: say what's set now
        local c = s.levels and ns.SellChance(id, price, qty, ns.LIST_HOURS[dur], s.levels)
        first = ("|cffffffffNow: %d at %s for %d hours, deposit %s%s.|r |cff999999Suggested: %d at %s for %d hours.|r"):format(qty, ns.Money(price), ns.LIST_HOURS[dur], ns.Money(dep),
            c and (", about %d%% likely to sell in that time"):format(math.floor(c * 100 + .5)) or "", s.noteQty or s.qty, ns.Money(s.plainPrice or price), ns.LIST_HOURS[s.plainDuration or dur])
    end
    -- 148: the reason for the colour has its own line, so when nothing is being posted the note keeps only the extras
    local r0 = row or {}
    local word, tone
    if r0.instead then word, tone = "Going to " .. (r0.instead == "bank" and "the bank" or r0.instead), "aaaaaa"
    elseif r0.skipped then word, tone = "Skipped this visit", "aaaaaa"
    elseif r0.dot == "done" or r0.posted then word, tone = "Posted", "8fd0ae"
    elseif r0.dot == "ready" then word, tone = "Post now", "8fd0ae"
    elseif row then word, tone = ({ [2] = "In the bank", [3] = "Wait", [4] = "Hold", [5] = "Already listed", [6] = "Vendor it", [7] = "Held elsewhere" })[r0.state] or "Not posting", "ff7060" end
    local reason = (r0.why or ""):gsub("^Set to go to [^:]*: change it in Instead%. ", "")
    q.status:SetShown(word ~= nil)
    q.status:SetText(word and ("|cff%s%s:|r |cffdddddd%s|r"):format(tone, word, reason) or "")
    q.statusTitle, q.statusLines = word, word and { reason } or nil
    local facts = {}
    local d = id and ns.Item(id)
    if d then
        local p1 = {}
        if num(d.usual) > 0 then p1[#p1 + 1] = "Usual " .. ns.Money(d.usual) end
        if num(d.min) > 0 then p1[#p1 + 1] = "cheapest now " .. ns.Money(d.min) end
        if d.trend and math.abs(d.trend) >= 5 then p1[#p1 + 1] = ("%s %d%% over 3 days"):format(d.trend < 0 and "down" or "up", math.floor(math.abs(d.trend) + .5)) end
        if d.rate and d.rate > 0 then p1[#p1 + 1] = ("about %d sold a day"):format(math.floor(d.rate + .5)) end
        if #p1 > 0 then facts[#facts + 1] = table.concat(p1, " · ") end
    end
    if id then
        local p2 = {}
        if inv and ns.HeldText then p2[#p2 + 1] = ns.HeldText(inv):gsub("^%s+", "") elseif paid then p2[#p2 + 1] = ("Paid %s each"):format(ns.Money(math.floor(paid))) end
        local vend = ns.VendorPays and ns.VendorPays(id) or 0
        if vend > 0 then p2[#p2 + 1] = "vendor pays " .. ns.Money(vend) end
        local de = ns.DEValue and ns.DEValue(id, false)
        if de and de > 0 then p2[#p2 + 1] = ("disenchants for %s (%s with a Salvager)"):format(ns.Money(math.floor(de)), ns.Money(math.floor(ns.DEValue(id, true) or de))) end
        if #p2 > 0 then facts[#facts + 1] = table.concat(p2, " · ") end
        local others = {}
        for _, h in ipairs(ns.Holders and ns.Holders(id, true) or {}) do if h[1] ~= ns.char then others[#others + 1] = h[1] .. " " .. h[2] end end
        if #others > 0 or num(up) > 0 then
            facts[#facts + 1] = (#others > 0 and "Also held: " .. table.concat(others, ", ", 1, math.min(4, #others)) or "") .. (num(up) > 0 and ((#others > 0 and " · " or "") .. ("%d listed now"):format(up)) or "")
        end
    end
    q.facts:SetText(table.concat(facts, "\n")); q.factLines = #facts > 0 and facts or nil
    if not live and word and first == (row and row.why or "") then first = "" end
    local text_ = first .. (#extra > 0 and (first ~= "" and "\n" or "") .. table.concat(extra, "\n") or "")
    q.note:SetText(text_); q.noteFull = text_ ~= "" and text_ or nil
    q.report:SetEnabled(id ~= nil); q.history:SetEnabled(id ~= nil)
    q.wantQuick = live and (s.have or 0) > 1
    q.note:SetMaxLines(5); q.note:SetHeight(0)
    if (SP.qh or 1) > 0 then layoutDetail(q, SP.qw or 300, SP.qh or 300, SP.t or 1, editing, nch) end
    for _, b in ipairs({ q.batch, q.half, q.all }) do b:SetShown(q.wantQuick and q.quickRoom and true or false) end
    p.below:SetChecked(ns.DB.ui.below)
    -- the price ladder: every level, yours marked
    local levels = live and s.levels or id and (ns.LiveLevels(id, 900) or (ns.Book(id))) or {}
    local ladder = {}
    for _, l in ipairs(levels or {}) do ladder[#ladder + 1] = { l[1], l[2] } end
    local own = ns.DB.owned[ns.char]
    if id and own and own[1] then
        for i, n, pr in own[1]:gmatch("(%d+):(%d+):(%d+)") do if tonumber(i) == id then ladder[#ladder + 1] = { tonumber(pr), tonumber(n), true } end end
    end
    table.sort(ladder, function(a, b) if a[1] ~= b[1] then return a[1] < b[1] end return (a[3] and 1 or 0) > (b[3] and 1 or 0) end)
    for i = 1, q.rows or 0 do
        local b, l = q.levelRow(i), ladder[i]
        b:SetShown(l ~= nil); b.stripe = i % 2 == 0
        if l then
            b.price, b.mine = l[1], l[3]
            local at = live and l[1] <= (price or 0) and not l[3]
            b.l:SetText((l[3] and "|cff8fd0ae" or at and "|cffffb060" or "|cffffffff") .. ns.Money(l[1]) .. (l[3] and "  (yours)" or "") .. "|r")
            b.r:SetText(tostring(l[2]))
            b.shade:SetColorTexture(1, 1, 1, b.stripe and ns.StripeAlpha() or 0)
        end
    end
    local vf = id and ns.VendorFloor(id, dur) or 0
    q.floor:SetText(vf > 0 and ("Never below vendor: %s"):format(ns.Money(vf)) or (#ladder == 0 and id and "No price levels yet: press Scan." or ""))
    -- bottom
    local st = ns.postStatus
    p.status:SetText(said or st and ("|cff%s%s|r"):format(st.tone == "good" and "8fd0ae" or st.tone == "busy" and "aaaaaa" or "ffb060", st.text) or "")
    local all = ready + done
    if SP.scanning or busy > 0 then
        p.progress:SetText(("Scanning %d / %d"):format(fresh, want))
        p.barFill:SetWidth(math.max(1, (p.bar:GetWidth() or 1) * (want > 0 and fresh / want or 0)))
    else
        p.progress:SetText(all > 0 and ("Posting %d / %d"):format(done, all) or "Nothing to post")
        p.barFill:SetWidth(math.max(1, (p.bar:GetWidth() or 1) * (all > 0 and done / all or 0)))
    end
    p.post:SetText(s and s.stage == "confirm" and "Confirm" or s and s.stage == "posting" and "Posting..." or s and s.stage == "checking" and "Checking..." or "Post")
    p.post:SetEnabled((live and s.armed) or (not live and ready > 0 and ns.atAuctionHouse and not (s and (s.stage == "checking" or s.stage == "posting"))) or false)
    p.skip:SetEnabled((s and s.id and s.stage ~= "posting") or SP.sel ~= nil)
    local dest = id and ns.Instead(id)
    local kept = id and ns.KeepOnHand(id)
    p.instead:SetText(dest and ("Instead: |cffffd100%s|r"):format(dest == "bank" and "Bank" or dest) or kept and ("Instead: |cffffd100keep %d|r"):format(kept) or "Instead: Keep")
    p.instead:SetEnabled(id ~= nil)
    p.scanB:SetEnabled(ns.atAuctionHouse and true or false); p.stopB:SetEnabled(busy > 0)
end
function ns.ShowSale() if win and win.Sell and win.Sell:IsShown() then drawSell() end end
-- 119: the auction house opens the main window on Sell, beside it; closing it puts the window back as it was.
function ns.OpenSide() tab, page, said = "Sell", 1, nil; ns.Open("main") end
function ns.AutoSide()
    ns.ScanButtons()
    if ns.OverdueReminder then pcall(ns.OverdueReminder) end
    if ns.DB.dock == false then return end
    SP.before = { open = ns.IsOpen("main"), tab = tab }
    ns.mainOnAH = true
    SP.posted = {}
    if not SP.before.open then tab, page, said = "Sell", 1, nil end         -- already open on another page (buying, say): it stays there
    ns.Open("main")
    if ns.CheckAllSoon then pcall(ns.CheckAllSoon) end
end
function ns.CloseSide()
    if not ns.mainOnAH then return end
    ns.mainOnAH = nil
    local b = SP.before or {}
    SP.before = nil
    if not b.open then ns.Close("main")
    else if b.tab then tab = b.tab end; ns.Open("main") end
end
function ns.SideOpen() return ns.IsOpen("main") and tab == "Sell" end
function ns.OpenSettings() tab, page = "Settings", 1; ns.Open("main") end
local function toList(list) local n = 0; for _, x in ipairs(list or ns.SellList()) do if x.ticked then n = n + 1 end end return n end
-- Posted: remembered for the session's queue, with a tick.
function ns.MarkPosted(id, qty, price, name) local x = SP.posted[id] or { qty = 0, name = name }; x.qty, x.price = x.qty + qty, price; SP.posted[id] = x end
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
    local send = 0
    if ns.BankAlt() then for _, x in ipairs(list) do if ns.BankAltAdvice(x.id, x.total) == "send" then send = send + 1 end end end
    p.note:SetText(#list == 0 and (words ~= "" and "Nobody holds anything called that." or "Nothing seen yet. Log in on each character once, and open its bank.")
        or ("%d %s · worth %s%s"):format(#list, #list == 1 and "item" or "items", ns.Money(total), ns.BankAlt() and (" · |cffffd100%d to send to %s|r"):format(send, ns.BankAlt()) or " · pick a bank alt in Settings to free space"))
    p.table.fill(list, off)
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
    p.clearList:SetText(p.sureClear and "Sure?" or "Clear list")
    p.check:SetShown(not p.watch and not p.aim and S.id ~= nil and not p.typed); p.clearList:SetShown(not p.watch and not p.aim and #ns.ShopList() > 0)
    if p.useTable() and not p.watch and not p.aim then                                  -- 152: the shopping list
        p.table = p.ltable
        if p.fit then SHOP_ROWS = fitList(p, unpack(p.fit)) end
        local list, skipped = keep("shoplist", ns.ShopListRows)
        local off = span(p, #list, SHOP_ROWS)
        local cost, crafts = 0, 0
        for _, x in ipairs(list) do if x.head then crafts = crafts + 1; cost = cost + x.cost end end
        p.note:SetText(said or ("%d %s on the list, %s still to buy%s. Type a craft above and Add to list for more."):format(crafts, crafts == 1 and "craft" or "crafts", ns.Money(cost),
            skipped > 0 and (" (%d ingredient%s taken off)"):format(skipped, skipped == 1 and "" or "s") or ""))
        p.ltable.fill(list, off)
        return
    end
    p.table = p.watchTable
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
            if x.how == "auction" and ns.Watched(S.id) and not ns.WhenToBuy then why[#why + 1] = ns.CheapText(x.id) end
            if x.how == "auction" and x.buy > 0 then                             -- 209: when to buy, and what that saves on the amount
                local w = ns.WhenToBuy(x.id, x.buy, x.cost > 0 and x.cost / x.buy or nil)
                if w then why[#why + 1] = "|cffd8c98a" .. w .. "|r" end
            end
            local cd = ns.CooldownVerdict and ns.CooldownVerdict(x.id, x.buy > 0 and x.buy or x.need, x.cost > 0 and x.buy > 0 and x.cost / x.buy or (ns.Item(x.id) and ns.Item(x.id).min))
            if cd then why[#why + 1] = cd end                                     -- 210: making it on a cooldown, counted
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
    local SHORT = { known = "Crafts: my characters'", mine = "Crafts: this character's", learn = "Crafts: to learn", all = "Crafts: every recipe" }
    p.recipes:SetText(SHORT[ns.DB.ui.recipes] or "Crafts: any recipe")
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
local function profOverlay(r, step, p, host)
    host = host or r.check
    local want = step and step.kind == "craft" and step.job and not ns.ProfOpen(step.job.prof)
    if InCombatLockdown and InCombatLockdown() then return end
    if want and not r.prof then
        local b = CreateFrame("Button", nil, r, "SecureActionButtonTemplate")
        b:RegisterForClicks("AnyUp", "AnyDown"); b:SetAttribute("type", "spell")
        if host.GetFrameLevel and b.SetFrameLevel then b:SetFrameLevel((host:GetFrameLevel() or 1) + 5) end
        b:SetScript("PostClick", function() if b.step then ns.CraftWhenOpen(b.step, say(p)); said = ("Opening %s: it crafts as soon as the window is ready."):format(ns.ProfSpell(b.step.job.prof)); ns.RefreshSoon() end end)
        r.prof = b
    end
    if not r.prof then return end
    r.prof.step = want and step or nil
    r.prof:SetShown(want and true or false)
    if want then
        r.prof:SetAttribute("spell", ns.ProfSpell(step.job.prof))
        r.prof:ClearAllPoints(); r.prof:SetAllPoints(host)
        host:SetText("Open")
    end
end

local function drawCraft()
    local p, view = win.Crafting, CRAFT_VIEW
    if p.list then view = "mine" elseif p.cool then view = "cools" elseif view == "mine" or view == "cools" then view = "worth" end
    CRAFT_VIEW = view
    p.table = p.tables[view] or p.tables.worth
    if p.fit then CRAFT_ROWS = fitList(p, unpack(p.fit)) end                                  -- the top changes with the view and the question
    local list = keep("craft" .. tostring(view), function() return p.list and ns.JobRows() or p.cool and ns.CooldownRows() or view == "search" and ns.ShopFind(p.find:GetText() or "") or view == "camp" and ns.StationRows() or view == "known" and ns.KnownRecipes() or view == "turnins" and ns.TurninRows(p.find:GetText() or "") or view == "decks" and ns.DeckRows(p.find:GetText() or "") or view == "tickets" and ns.TicketPlan(ns.DB.ui.ticketGoal or 50).rows or view == "supply" and ns.SupplyPlan(ns.SupplyWho(), ns.DB.ui.dslGoal or "friendly").rows or ns.Crafts() end)
    if view == "known" and ns.DB.ui.hideLoss then local keepIt = {}; for _, x in ipairs(list) do if x.profit and x.profit > 0 then keepIt[#keepIt + 1] = x end end; list = keepIt end
    if view == "search" then for _, x in ipairs(list) do x.fav = ns.Favourite(x.id) end end
    if view == "camp" then for _, x in ipairs(ns.SeedRows()) do list[#list + 1] = x end end
    local off = span(p, #list, CRAFT_ROWS)
    local jobs = 0; for _, j in ipairs(ns.DB.queue) do if not j.sub then jobs = jobs + 1 end end
    local ready = ns.CooldownsReady()
    p.mine:SetText("My list" .. (jobs > 0 and " (" .. jobs .. ")" or "")); p.cools:SetText("Cooldowns" .. (ready > 0 and " (" .. ready .. ")" or ""))
    for b, on in pairs({ [p.worth] = view == "worth", [p.known] = view == "known", [p.mine] = view == "mine", [p.cools] = view == "cools", [p.search] = view == "search", [p.camp] = view == "camp", [p.turnins] = view == "turnins", [p.decks] = view == "decks", [p.tickets] = view == "tickets", [p.supply] = view == "supply" }) do if on then b.face:SetColorTexture(ns.Face()) else b.face:SetColorTexture(.24, .25, .27, .95) end end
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
    elseif view == "turnins" then
        local ready = 0; for _, x in ipairs(list) do if x.ready then ready = ready + 1 end end
        p.note:SetText(said or #list == 0 and "No turn-in uses that." or ("%d Librams and Arcanums · %d ready to hand in · hover for every part and where to get it"):format(#list, ready))
        p.table.fill(list, off)
    elseif view == "decks" then
        local ready = 0; for _, x in ipairs(list) do if x.ready then ready = ready + 1 end end
        p.note:SetText(said or not MarketTrader_Data.dmf and "Run \"Update prices\" to load the card and deck prices." or ("4 Darkmoon decks · %d ready to hand in · the trinkets bind on pickup, so a deck is the only way · hover for every card"):format(ready))
        p.table.fill(list, off)
    elseif view == "tickets" then
        local plan = keep("ticketplan", function() return ns.TicketPlan(ns.DB.ui.ticketGoal or 50) end)
        local goal = ns.DB.ui.ticketGoal or 50
        local name; for _, pz in ipairs(ns.TICKET_PRIZES) do if pz[2] == goal then name = pz[1] end end
        p.goal:SetText(name and ("%s (%d)"):format(name, goal) or ("%d tickets"):format(goal))
        if not p.goalBox:HasFocus() then p.goalBox:SetText(tostring(goal)) end
        local where = ns.DarkmoonWhere()
        local head = plan.need == 0 and ("|cff8fd0aeYou have %d tickets: enough for %d.|r"):format(plan.have, goal)
            or ("%d tickets to go (you have %d): %d turn-ins, about %s%s."):format(plan.need, plan.have, plan.turns, ns.Money(math.floor(plan.cost)), plan.stuck and " |cffffb060Not enough listed to reach it.|r" or "")
        p.note:SetText(said or head .. ("\n|cffaaaaaaReputation %d · %d a turn-in%s · level %d.%s|r"):format(plan.rep, plan.per, plan.measured and " (measured)" or " (guide figure until your first turn-in)", plan.level, where and " " .. where or " Turn-ins only work while the Faire is in town."))
        p.table.fill(list, off)
    elseif view == "supply" then
        local who, key = ns.SupplyWho(), ns.DB.ui.dslGoal or "friendly"
        local plan = keep("dslplan", function() return ns.SupplyPlan(who, key) end)
        local ways = keep("dslways", function() return ns.SupplyWays(who, key) end)
        p.dslWho:SetText("For: " .. who); p.dslGoal:SetText("Goal: " .. plan.goal.name)
        local using = ns.DB.dslPlan and not ns.DB.dslPlan.done
        p.dslUse:SetText(using and "Stop plan" or "Use plan")
        p.dslAll:SetChecked(ns.DB.ui.dslUseAll)
        local rec = ns.DSLRecord(who)
        local head
        if #plan.rows == 0 then head = ("|cff8fd0ae%s already has it: %s, %d Favor.|r"):format(who, ns.DSLStanding(plan.startRep), plan.startFavor)
        else head = ("%s %d (%s), %d Favor → %s: about %s, %d min%s."):format(who, plan.startRep, ns.DSLStanding(plan.startRep), plan.startFavor, plan.goal.name,
            ns.Money(math.floor(plan.gold)), math.ceil(plan.minutes), plan.stuck and " |cffffb060Not enough listed to reach it.|r" or "") end
        if not rec.at then head = head .. ("\n|cffffb060%s hasn't been seen since 1.53: planned from Neutral, 0 Favor. Log in on them once to read their standing.|r"):format(who) end
        local w, differ = {}, false
        for _, x in ipairs(ways) do
            w[#w + 1] = ("%s %s, %d min%s"):format(x.name, ns.Money(math.floor(x.gold)), math.ceil(x.minutes), x.extra >= 1 and (" |cffffb060(+%d min)|r"):format(math.ceil(x.extra)) or "")
            if math.floor(x.gold) ~= math.floor(ways[1].gold) or math.ceil(x.minutes) ~= math.ceil(ways[1].minutes) then differ = true end
        end
        if not differ then w = {} end
        p.note:SetText(said or head .. (plan.warn and "\n|cffffb060" .. plan.warn .. "|r" or "") .. (#w > 1 and "\n|cffaaaaaa" .. table.concat(w, " · ") .. "|r" or "")
            .. (who ~= ns.char and "\n|cffaaaaaaBought or held elsewhere: sent to " .. who .. " through the mailbox queue once you click Use plan or Buy.|r" or ""))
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
        p.table.fill(list, off)
        if p.list then for i, r in ipairs(p.table.rows) do local x = r:IsShown() and r.x; profOverlay(r, x and x.step, p, r.buttons[1]) end end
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
    p.table.fill(list, off)
end

-- True while a page that follows your bags and live prices is on screen.
function ns.Watching() return win and win:IsShown() and (tab == "Sell" or tab == "Stock" or tab == "Shopping" or tab == "Kits" or tab == "Auctions" or tab == "Bank" or tab == "Crafting" or tab == "Trades") and true or false end

function ns.Refresh()
    if not ns.scrolling then
        ns.ScanButtons()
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
        -- 153: the honest practice score beside your own last 30 days from the Ledger
        local h, bits = MarketTrader_Data.honest or {}, {}
        for _, dd in ipairs({ 1, 3, 7 }) do local v = h[dd]; if v and v[1] > 0 then bits[#bits + 1] = ("%s %s%d%%"):format(dd == 1 and "1 day" or dd == 3 and "3 days" or "week", num(v[4]) >= 0 and "+" or "", math.floor(num(v[4]) + .5)) end end
        local ok, _, sum = pcall(ns.LedgerRows, { from = ns.now() - 30 * 86400 })
        local real = ok and sum and sum.n > 0 and ("Your last 30 days: %s."):format(ns.Signed(math.floor(sum.profit))) or nil
        local score = #bits > 0 and ("|cffaaaaaaPractice, judged honestly: %s.%s|r"):format(table.concat(bits, " · "), real and " " .. real or "") or nil
        p.note:SetText(said or (left == 0 and "|cff8fd0aeAll done for now.|r Look again after the next price update." or ("%d of %d steps waiting, in order"):format(left, #list)) .. (score and "\n" .. score or ""))
        p.table.fill(list, off)
    elseif tab == "Recipes" then
        local p, RF = win.Recipes, ns.DB.ui.recipesPage or {}
        local list, w = keep("recipes", function() return ns.RecipeRows(RF) end)
        showSaved(p.find, RF.find)
        local miss = #list == 0 and not blank(RF.find) and ('Nothing matches "%s". Clear the Find box to see every recipe.'):format(RF.find)
        local off = span(p, #list, RECIPE_ROWS)
        p.char:SetText("For: " .. (RF.char or "Everyone"))
        p.prof:SetText(RF.prof and profession(RF.prof) or "Every profession")
        p.state:SetText(RF.state == "learn" and "Can learn now" or RF.state == "skill" and "Need more skill" or "Anyone could learn or train")
        p.sort:SetText(RF.sort == "profit" and "Most profit a craft" or RF.sort == "name" and "Name" or "Fastest payback")
        local now = 0; for _, x in ipairs(list) do if x.group == "now" then now = now + 1 end end
        local short = #list < 5 and ns.RecipeWhy(w, RF.prof)
        local whose = RF.char and RF.char .. " doesn't know" or "none of your characters knows"
        p.note:SetText(said or miss or not MarketTrader_Data.learnbook and "Run \"Update prices\" to load recipe sources." or #list == 0 and ("No recipe %s pays right now, or on enough days lately."):format(whose) .. (short and " " .. short or "")
            or ("|cff8fd0ae%d worth making today|r, |cffffb060%d sometimes worth making|r, that %s. Hover for where it comes from."):format(now, #list - now, whose) .. (short and " |cffaaaaaa" .. short .. "|r" or ""))
        p.table.fill(list, off)
    elseif tab == "Trades" then if not ns.scrolling then pcall(ns.HoldSoon) end; drawTrades()
    elseif tab == "Auctions" then
        local a, list, under = win.Auctions, keep("auctions", ns.Auctions)
        local off = span(a, #list, AUCTION_ROWS)
        local worth = 0; for _, x in ipairs(list) do worth = worth + x.price * x.qty end
        a.note:SetText(said or #list == 0 and "No auctions seen in the last day. Open the auction house on each character to record them."
            or ("%d up · %s · worth %s · hover to compare leave vs relist"):format(#list, under == 0 and "none undercut" or ("|cffffb060%d undercut|r"):format(under), ns.Money(worth)))
        a.table.fill(list, off)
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
        lines[#lines + 1] = "This is cash only, so stock you still hold counts as money out."
        lines[#lines + 1] = "|cffaaaaaaInvestments > By kind shows what each kind of trade really made.|r"
        win.Results.body:SetText(table.concat(lines, "\n"))
    elseif tab == "Settings" then fillSettings(win.Settings)
    elseif tab == "Sell" then drawSell()
    elseif tab == "Professions" then win.Professions.P.draw()
    elseif tab == "Account" then drawAccount()
    elseif tab == "Ledger" then drawLedger()
    elseif tab == "Cycles" then drawCycles()
    elseif tab == "Board" then drawBoard()
    elseif tab == "Real" then drawReal()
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
    if not ns.SideOpen() then return ns.OpenSide() end
    local b = win.Sell.post
    if b:IsEnabled() then local click = b:GetScript("OnClick"); if click then click(b) end end
end
function MarketTrader_SkipKey()
    if not (ns.atAuctionHouse and ns.SideOpen()) then return end
    local click = win.Sell.skip:GetScript("OnClick"); if click then click(win.Sell.skip) end
end
function ns.ReadyUI()
    ns.Prepared("main", build, function() return (select(2, ns.Auctions())) end, function()
        local _, under = ns.Auctions()
        return (under > 0 and under .. " of your auctions undercut.\n" or "") .. "Click to open. Drag to move."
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
