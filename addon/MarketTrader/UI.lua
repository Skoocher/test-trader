-- What is inside the windows: the main window (/mkt) and the Sell panel beside the auction house.
local _, ns = ...
local win, side, tab, page, sidePage, filter = nil, nil, "Chances", 1, 1, nil
local INVEST_ROWS = 7
local ROWS, AUCTION_ROWS, SELL_ROWS, STOCK_ROWS, SHOP_ROWS, TRADE_ROWS, BANK_ROWS, CRAFT_ROWS = 7, 7, 6, 7, 5, 5, 5, 5                       -- how many fit, worked out from the window's size
local LABEL = { vendor = "Vendor flip", deal = "Deal", craft = "Craft", route = "Other house", disenchant = "Disenchant", timing = "Day of week", trend = "Rising", gap = "Price gap" }
local ORDER = { "deal", "craft", "disenchant", "vendor", "route", "timing", "trend", "gap" }
local PAGES = { "Daily", "3 days", "Weekly", "Crafting", "Chances", "Investments", "Sell", "Auctions", "Bank", "Stock", "Shopping", "Results", "Export", "Settings" }
local HOURS, TINT = { "2 hours", "8 hours", "24 hours" }, { "8fd0ae", "7fb8ff", "ffd100", "ffb060", "999999", "c9a0ff" }
local text, button, num = ns.Text, ns.Button, ns.num
local RECIPES = { { "Recipes I know", "known" }, { "Recipes I can learn", "learn" }, { "Every recipe", "all" } }

local function at(o, x, y, right) o:ClearAllPoints(); o:SetPoint("TOPLEFT", x, y); if right then o:SetPoint("TOPRIGHT", right, y) end end
local function profession(p) p = p:gsub("^prof:", ""):gsub("-", " "); return p:sub(1, 1):upper() .. p:sub(2) end
local function chances()
    local out = {}
    for _, c in ipairs(ns.Shown()) do if not filter or c[1] == filter or filter == "prof:" .. (c[11] or "") then out[#out + 1] = c end end
    return out
end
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
    b.thumb = b:CreateTexture(nil, "OVERLAY"); b.thumb:SetColorTexture(.56, .82, .68, .8); b.thumb:SetSize(8, 30); b:SetThumbTexture(b.thumb)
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

-- Keeps a list's first row in range, sets its scroll bar and count, and gives the offset to start from.
local function span(p, count, rows)
    local most = math.max(1, count - rows + 1)
    page = math.min(math.max(1, page), most)
    p.scroll.set(page, count, rows)
    p.pages:SetText(count > rows and ("%d to %d of %d. Scroll for more."):format(page, math.min(count, page + rows - 1), count) or "")
    return page - 1
end

-- A page that lists things: a line of text on top, rows that scroll, and a count at the bottom.
local function listPage(name, check)
    local p = CreateFrame("Frame", nil, win)
    win[name], p.rows = p, {}
    p.note = text(p, "small"); p.note:SetMaxLines(2)
    p.prev, p.next, p.pages = button(p, "Back", turn(-1)), button(p, "Next", turn(1)), text(p, "dim")
    p.prev:Hide(); p.next:Hide()                                       -- the scroll bar does their job now
    p.scroll = ns.ScrollBar(p, function(first) page = first; ns.Refresh() end)
    function p.row(i)
        local r = p.rows[i]
        if not r then
            r = CreateFrame("Frame", nil, p); p.rows[i] = r
            r.title, r.deal, r.why = text(r, "title"), text(r, "small"), text(r, "dim")
            r.title:SetWordWrap(false); r.deal:SetWordWrap(false); r.why:SetMaxLines(2)
            r.check = button(r, "Check", function() check(p, r) end)
            r.more = button(r, p.moreText or "Cancel", function() p.second(r) end); r.more:Hide()
            if p.typed then r.box = editBox(r, function(words) p.typed(r, words) end) end
        end
        return r
    end
    return p
end

-- Places everything on a list page and returns how many rows fit.
local fitList
local function refit(p) if p.fit and (p.table and (not p.useTable or p.useTable()) or false) ~= p.tabled then return fitList(p, unpack(p.fit)) end end
function fitList(p, width, height, t)
    local wide = width >= 560 * t
    local top, foot = (p.filter and not wide and 56 or 34) * t, 30 * t
    if p.head then top = p.head(width, t) end
    for k, b in ipairs({ p.filter, p.recipes }) do at(b, 12 + (k - 1) * 138 * t, 0); b:SetSize(134 * t, 22 * t) end
    if p.head then elseif p.filter and not wide then at(p.note, 14, -27 * t, -12) else at(p.note, p.filter and 14 + 278 * t or 14, -3, -12) end
    p.fit = { width, height, t }
    p.tabled = p.table and (not p.useTable or p.useTable()) or false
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
    { "How sure a batch should be to sell before it expires", 80, 95, 5, function(ui) return ui.sure or 90 end, function(ui, v) ui.sure = v end, true },
}
local CHECKS = {
    { "Lock the windows in place", "lock" }, { "Snap to the screen edge and auction house", "snap" },
    { "Open the Sell panel with the auction house", function(v) if v == nil then return ns.DB.dock ~= false end; ns.DB.dock = v end },
    { "Open the Mail panel with the mailbox", "mailDock" },
    { "Fit chances to the gold I'm carrying", "fit" }, { "Only crafts my characters have the profession for", "mine" }, { "Hide the windows in combat", "combat" }, { "Add prices to item tooltips", "tips" }, { "Show chat messages", "chat" },
    { "Play a chime when a scan finishes", "chime" }, { "Show the Market Trader icon", "icon" }, { "Lock the icon in place", "iconLock" },
    { "Tell me in chat when a batch has sold", "soldChat" }, { "Play a sound when a batch has sold", "soldSound" }, { "Mark the icon when a batch has sold", "soldIcon" },
    { "On hover, show what herbs are worth", "herbs" }, { "On hover, show what ore veins are worth", "veins" }, { "On hover, show what beasts are worth to skin", "beasts" },
}

local function settingsPage()
    local p = CreateFrame("Frame", nil, win); win.Settings = p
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
            s.label:SetText(("%s: |cffffd100%d%%|r"):format(d[1], v))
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
    p.reset = button(c, "Reset to defaults", function() ns.ResetUI() end)
    p.help = text(c, "dim")
    p.help:SetText("Drag a window to move it, or its bottom corner to resize it. Near the left or right of the screen, or the side of the auction house, it snaps into place. "
        .. "The - button collapses it to a small tab.\nLost a window? Type /mkt reset.")
end

local function fitSettings(p, width, height, t)
    at(p.scroll, 10, 0); p.scroll:SetPoint("BOTTOMRIGHT", -30, 12)
    local two, inner = width >= 560 * t, width - 46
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
    at(p.reset, 4, -y); p.reset:SetSize(130 * t, 22 * t)
    at(p.help, 4, -y - 30 * t); p.help:SetWidth(inner - 8)
    p.body:SetSize(inner, y + 30 * t + (two and 44 or 84) * t)
end

local function fillSettings(p)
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

local function layoutMain(f)
    local t, w, h = ns.TextScale(), f:GetWidth(), f:GetHeight()
    local per = math.max(2, math.min(#PAGES, math.floor((w - 20) / (74 * t))))
    for lines = 2, 6 do                                                                  -- even rows when they don't fit on one
        if per == #PAGES then break end
        per = math.ceil(#PAGES / lines)
        if (w - 20) / per >= 62 * t then break end
    end
    local bw, bh = math.min(104 * t, (w - 20 - (per - 1) * 4) / per), 22 * t
    for k, name in ipairs(PAGES) do
        at(f.tabs[name], 10 + (k - 1) % per * (bw + 4), -f.barHeight - 8 - math.floor((k - 1) / per) * (bh + 4)); f.tabs[name]:SetSize(bw, bh)
    end
    local top = f.barHeight + 12 + math.ceil(#PAGES / per) * (bh + 4) + 4
    local high = h - top
    for _, name in ipairs(PAGES) do if f[name] then at(f[name], 0, -top); f[name]:SetPoint("BOTTOMRIGHT") end end
    at(f.Trades, 0, -top); f.Trades:SetPoint("BOTTOMRIGHT")
    TRADE_ROWS, BANK_ROWS, CRAFT_ROWS = fitList(f.Trades, w, high, t), fitList(f.Bank, w, high, t), fitList(f.Crafting, w, high, t)
    ROWS, AUCTION_ROWS = fitList(f.Chances, w, high, t), fitList(f.Auctions, w, high, t)
    STOCK_ROWS, SHOP_ROWS, INVEST_ROWS = fitList(f.Stock, w, high, t), fitList(f.Shopping, w, high, t), fitList(f.Investments, w, high, t)
    at(f.Results.body, 14, -4, -14)
    local e = f.Export
    at(e.help, 14, -2, -14); at(e.scroll, 14, -36 * t); e.scroll:SetPoint("BOTTOMRIGHT", -32, 14); e.box:SetWidth(w - 50)
    fitSettings(f.Settings, w, high, t)
end

local function build()
    win = ns.Window("main", "MarketTraderFrame", layoutMain)
    win.tabs = {}
    for _, name in ipairs(PAGES) do
        win.tabs[name] = button(win, name, function()
            if name == "Sell" then return ns.OpenSide() end
            tab, page, said = name, 1, nil
            if name == "Stock" or name == "Shopping" or name == "Bank" or name == "Crafting" or ns.PERIOD[name] then pcall(ns.Hold) end
            ns.Refresh()
        end)
    end
    local c = listPage("Chances", function(p, r)
        p.note:SetText("Checking...")
        ns.Check(r.id, r.limit, function(msg) p.note:SetText(msg) end)
    end)
    c.filter = button(c, "All strategies", function()
        local count, options = {}, {}
        local all = ns.Shown()
        local profs = {}
        for _, x in ipairs(all) do
            count[x[1]] = (count[x[1]] or 0) + 1
            if x[11] then local p = "prof:" .. x[11]; if not count[p] then count[p] = 0; profs[#profs + 1] = p end; count[p] = count[p] + 1 end
        end
        options[1] = { ("All strategies (%d)"):format(#all) }
        for _, s in ipairs(ORDER) do if count[s] or s == filter then options[#options + 1] = { ("%s (%d)"):format(LABEL[s], count[s] or 0), s } end end
        table.sort(profs)
        for _, p in ipairs(profs) do options[#options + 1] = { ("%s (%d)"):format(profession(p), count[p]), p } end
        ns.Menu(c.filter, options, filter, function(s) filter = s; page = 1; ns.Refresh() end)
    end)
    c.recipes = button(c, "", function()
        ns.Menu(c.recipes, RECIPES, ns.DB.ui.recipes, function(v) ns.DB.ui.recipes = v; page = 1; ns.Refresh() end)
    end)
    for _, b in ipairs({ c.filter, c.recipes }) do
        local arrow = b:CreateTexture(nil, "ARTWORK")
        arrow:SetTexture("Interface\\ChatFrame\\ChatFrameExpandArrow"); arrow:SetRotation(-math.pi / 2); arrow:SetPoint("RIGHT", -2, 0); arrow:SetSize(13, 13)
    end
    local csort
    c.table = ns.Table(c, {
        { "item", "Item", wide = 110, keep = 99, get = function(x) return "|cffffd100" .. x.name .. "|r" end },
        { "kind", "Kind", wide = 62, keep = 6, get = function(x) return "|cff8fd0ae" .. x.kind .. "|r" end },
        { "limit", "Buy up to", wide = 56, keep = 7, right = true, get = function(x) return x.c[1] == "craft" and "–" or ns.Money(x.limit) end },
        { "sell", "Sell at", wide = 56, keep = 5, right = true, get = function(x) return ns.Money(x.sell) end },
        { "n", "How many", wide = 50, keep = 10, box = true },
        { "profit", "Total profit", wide = 62, keep = 9, right = true, sort = "profit", get = function(x) return (x.profit >= 0 and "|cff8fd0ae+" or "|cffff7060-") .. ns.Money(math.abs(x.profit)) .. "|r" end },
        { "risk", "Risk", wide = 44, keep = 3, get = function(x) return x.risk end },
    }, { name = "chances",
        sorted = function() return csort end, sort = function(k) csort = csort ~= k and k or nil; page = 1; ns.Refresh() end,
        box = function(x) return x.can and x.units or nil end,
        typed = function(x, n) ns.SetAmount(x.key, n); ns.Intend(x.id, x.c[1], x.sell, 3); ns.Refresh() end,
        tip = function(x)
            local lines = { x.deal, x.why, x.can and x.over and ("|cffffb060Limited to what your gold buys, keeping 2g back: %d.|r"):format(x.units) or "" }
            if x.can and x.cap and x.units > x.cap then lines[#lines + 1] = ("|cffffb060About %d should sell. The other %d are counted at today's price.|r"):format(x.cap, x.units - x.cap) end
            return x.name .. ": " .. x.kind, lines
        end,
        buttons = { { "Check", function(x) return x.can end, function(x) ns.Intend(x.id, x.c[1], x.sell, 3); c.note:SetText("Checking..."); ns.Check(x.id, x.limit, function(msg) c.note:SetText(msg) end) end } },
    })
    function ns.ChanceSort() return csort end

    local a = listPage("Auctions", function(p, r)
        local x = r.row
        said = "Checking..."; p.note:SetText(said)
        ns.Levels(x.id, function(levels)
            local ahead = 0
            for _, l in ipairs(levels) do if l[1] < x.price then ahead = ahead + l[2] end end
            said = x.name .. ": " .. (ahead > 0 and ("%d cheaper than yours. The cheapest is %s."):format(ahead, ns.Money(levels[1][1])) or "yours is still the cheapest.")
            ns.Refresh()
        end)
        C_Timer.After(6, function() if said == "Checking..." then say(p)("No answer. Search for it in the auction house window.") end end)
    end)
    function a.second(r) ns.Cancel(r.row, say(a)) end                                -- straight from the click: the game insists on that

    -- Daily, 3 days and Weekly share one page and one set of filters.
    local g = listPage("Trades", function(p, r) say(p)("Checking..."); ns.Check(r.row.id, r.row.limit, say(p)) end)
    g.tall, g.moreText, g.boxes = 88, "Take out", {}
    g.note:SetMaxLines(3)
    local F = ns.DB.trade
    local function price(key, label)
        local b = editBox(g, function(words)
            F[key] = ns.ParseMoney(words); page = 1
            said = words:find("%S") and not F[key] and "Type prices like 50s, 2g or 1g 20s." or nil
            ns.Refresh()
        end)
        b.label = text(g, "small"); b.label:SetText(label); g.boxes[key] = b
        return b
    end
    price("low", "Price"); price("high", "to"); price("each", "Profit each, min"); price("total", "In all, min")
    g.sort = button(g, "", function() ns.Menu(g.sort, ns.SORTS, F.sort or "profit", function(v) F.sort = v; page = 1; ns.Refresh() end) end)
    g.clear = button(g, "Clear", function()
        for key, b in pairs(g.boxes) do F[key] = nil; b:SetText(""); b:ClearFocus() end
        page, said = 1, nil; ns.Refresh()
    end)
    function g.head(w, t)
        local x = 14
        for _, o in ipairs({ { "low", 30, 48 }, { "high", 14, 48 }, { "each", 82, 48 } }) do
            local b = g.boxes[o[1]]
            at(b.label, x, -5 * t); b:ClearAllPoints(); b:SetPoint("TOPLEFT", x + o[2] * t + 4, 0); b:SetSize(o[3] * t, 20 * t)
            x = x + (o[2] + o[3] + 6) * t + 4
        end
        local b = g.boxes.total
        at(b.label, 14, -29 * t); b:ClearAllPoints(); b:SetPoint("TOPLEFT", 14 + 56 * t + 4, -24 * t); b:SetSize(48 * t, 20 * t)
        at(g.sort, 26 + 108 * t, -24 * t); g.sort:SetSize(128 * t, 20 * t)
        at(g.clear, 32 + 236 * t, -24 * t); g.clear:SetSize(44 * t, 20 * t)
        at(g.note, 14, -48 * t, -12)
        return 90 * t
    end
    function g.second(r)                                                             -- pick it for the bank, or change your mind
        local x = r.row
        if ns.Pulling(x.id) > 0 then ns.Pull(x.id, 0) else ns.Pull(x.id, math.min(x.units, ns.InBank(x.id))) end
        local _, need, free = ns.PullNeeds()
        said = ns.Pulling(x.id) > 0 and ("%d %s will come out of your bank when you open it.%s"):format(ns.Pulling(x.id), x.name, need > free and (" |cffffb060You need %d more free bag slots.|r"):format(need - free) or "") or x.name .. " stays in the bank."
        ns.Refresh()
    end

    local function by(days) return date("%a %d", ns.now() + days * 86400) end
    local function sortBy(key) return function() local F = ns.DB.trade; return F.sort or "profit" end, function(k) ns.DB.trade.sort = k; page = 1; ns.Refresh() end end
    local sorted, sorter = sortBy()
    g.table = ns.Table(g, {
        { "item", "Item", wide = 110, keep = 99, get = function(x) return "|cffffd100" .. x.name .. "|r" .. (x.falling and " |cffffb060falling|r" or "") end },
        { "price", "Buy at", wide = 56, keep = 8, right = true, sort = "price", get = function(x) return (ns.Rough(x.id) and "|cffffb060~|r" or "") .. ns.Money(x.price) end },
        { "sell", "Sell at", wide = 56, keep = 7, right = true, get = function(x) return ns.Money(x.sell) end },
        { "each", "Profit each", wide = 58, keep = 3, right = true, sort = "each", get = function(x) return ns.Money(x.each) end },
        { "n", "How many", wide = 50, keep = 10, box = true },
        { "profit", "Total profit", wide = 62, keep = 9, right = true, sort = "profit", get = function(x) return (x.profit >= 0 and "|cff8fd0ae+" or "|cffff7060-") .. ns.Money(math.abs(x.profit)) .. "|r" end },
        { "hit", "Chance", wide = 42, keep = 5, right = true, sort = "hit", get = function(x) return x.hit .. "%" end },
        { "by", "Sell by", wide = 44, keep = 2, get = function(x) return by(x.days) end },
    }, { name = "trades",
        sorted = sorted, sort = sorter,
        box = function(x) return x.units end,
        typed = function(x, n) ns.SetAmount(x.key, n); ns.Intend(x.id, "timed" .. x.days, x.sell, x.days); said = nil; ns.Refresh() end,
        tip = function(x)
            local lines = { ("Buy %d at about %s each, %s in all. Pay no more than %s each."):format(x.units, ns.Money(x.price), ns.Money(x.price * x.units), ns.Money(x.limit)),
                ("Aim to sell at %s by %s. It sold in time %d%% of the times it was this cheap."):format(ns.Money(x.sell), date("%A", ns.now() + x.days * 86400), x.hit) }
            if x.cap and x.units > x.cap then lines[#lines + 1] = ("|cffffb060About %d should sell in time. The other %d are counted at today's price, in case they don't.|r"):format(x.cap, x.units - x.cap) end
            if x.over then lines[#lines + 1] = ("|cffffb060Limited to what your gold buys, keeping 2g back: %d.|r"):format(x.units) end
            if ns.Rough(x.id) then lines[#lines + 1] = ns.Rough(x.id) end
            if num(x.allow) > 0 then lines[#lines + 1] = ("Profit allows %s each for deposits on listings that expire before it sells."):format(ns.Money(x.allow)) end
            lines[#lines + 1] = ns.BandText(x.id) or ""
            local bank, held = ns.InBank(x.id), 0
            for _, h in ipairs(ns.Holders(x.id, true)) do held = held + h[2] end
            if held > 0 then lines[#lines + 1] = ("You hold %d%s."):format(held, bank > 0 and ", " .. bank .. " in this bank" or "") end
            return x.name, lines
        end,
        buttons = {
            { "Check", nil, function(x) ns.Intend(x.id, "timed" .. x.days, x.sell, x.days); say(g)("Checking..."); ns.Check(x.id, x.limit, say(g)) end },
            { function(x) return ns.Pulling(x.id) > 0 and "Leave" or "Take out" end, function(x) return ns.InBank(x.id) > 0 end, function(x) g.second({ row = x }) end },
        },
    })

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

    -- Crafting: what is worth making, and the list of jobs on the go.
    local m = listPage("Crafting", function(p, r)
        if r.craft then
            local id = r.craft.id
            said = ns.AddJob(id, tonumber(r.box:GetText()) or r.craft.units); p.amounts[id] = nil
            r.box:ClearFocus(); ns.Refresh()
        elseif r.step then ns.DoStep(r.step, say(p))                                  -- straight from the click: buying insists on that
        elseif r.cool then said = ns.AddJob(r.cool.product, r.cool.per); ns.Refresh() end
    end)
    m.tall, m.moreText, m.amounts = 88, "Remove", {}
    function m.typed(r, words) if r.craft then m.amounts[r.craft.id] = tonumber(words) end end
    function m.second(r) if r.job then ns.RemoveJob(r.job); said = nil; ns.Refresh() end end
    m.note:SetMaxLines(3)
    local function show(list, cool) return function() m.list, m.cool, page, said = list, cool, 1, nil; ns.Refresh() end end
    m.worth, m.mine, m.cools = button(m, "Worth making", show(false, false)), button(m, "My list", show(true, false)), button(m, "Cooldowns", show(false, true))
    m.useTable = function() return not m.list and not m.cool end
    local function each(x) return x.units > 0 and x.profit / x.units or 0 end
    local function amount(x) return m.amounts[x.id] or x.units end
    local function can(x) return x.state == "known" or x.state == "unread" end
    m.table = ns.Table(m, {
        { "item", "Item", wide = 110, keep = 99, get = function(x) return "|cffffd100" .. x.name .. "|r" .. (x.slow and " |cffaaaaaa(cooldown)|r" or "") end },
        { "when", "When to sell", wide = 74, keep = 9, get = function(x) return x.days == 1 and "|cff8fd0aeList when made|r" or ("|cffffd100Hold %s|r"):format(x.days == 7 and "a week" or x.days .. " days") end },
        { "cost", "Cost", wide = 52, keep = 6, right = true, get = function(x) return ns.Money(x.cost) end },
        { "sell", "Sell at", wide = 56, keep = 7, right = true, get = function(x) return ns.Money(x.sell) end },
        { "each", "Profit each", wide = 58, keep = 3, right = true, get = function(x) return ns.Money(each(x)) end },
        { "n", "How many", wide = 50, keep = 10, box = true },
        { "total", "Total profit", wide = 62, keep = 8, right = true, get = function(x) return "|cff8fd0ae+" .. ns.Money(each(x) * amount(x)) .. "|r" end },
        { "hit", "Sold in time", wide = 52, keep = 4, right = true, get = function(x) return x.hit .. "%" end },
    }, { name = "crafting",
        box = function(x) return can(x) and amount(x) or nil end,
        typed = function(x, n) m.amounts[x.id] = n; ns.Refresh() end,
        tip = function(x)
            local days = x.days == 1 and "a day" or x.days == 3 and "3 days" or "a week"
            return x.name, { ("Costs %s each to make, sells at %s, so %s each after the cut."):format(ns.Money(x.cost), ns.Money(x.sell), ns.Money(each(x))),
                (x.days > 1 and ("Hold for %s, up to %s. "):format(ns.Money(x.sell), days) or "") .. x.why,
                x.state == "known" and x.who .. " knows it." or x.state == "learn" and x.who .. " can learn it." or x.state == "unread" and ("Open %s's window so the addon can check the recipe."):format(x.who) or "",
                x.slow and "It has a cooldown." or "", num(x.allow) > 0 and ("Profit allows %s each for deposits on listings that expire before it sells."):format(ns.Money(x.allow)) or "" }
        end,
        buttons = { { "Add", can, function(x) said = ns.AddJob(x.id, amount(x)); m.amounts[x.id] = nil; ns.Refresh() end } },
    })
    m.which = button(m, "", function()
        if m.list then
            local options = { { "Whoever made it" } }
            local names = {}; for who in pairs(ns.Characters()) do names[#names + 1] = who end
            table.sort(names); for _, who in ipairs(names) do options[#options + 1] = { who, who } end
            ns.Menu(m.which, options, ns.DB.seller, function(v) ns.DB.seller = v; ns.Refresh() end)
        else ns.Menu(m.which, RECIPES, ns.DB.ui.recipes, function(v) ns.DB.ui.recipes = v; page = 1; ns.Refresh() end) end
    end)
    function m.head(w, t)
        at(m.worth, 12, 0); m.worth:SetSize(92 * t, 20 * t); at(m.mine, 16 + 92 * t, 0); m.mine:SetSize(64 * t, 20 * t); at(m.cools, 20 + 156 * t, 0); m.cools:SetSize(72 * t, 20 * t)
        local one = w - 34 - 232 * t >= 120 * t                                             -- the choice beside them, or on the next line
        if one then at(m.which, 24 + 228 * t, 0); m.which:SetSize(math.min(150 * t, w - 36 - 228 * t), 20 * t)
        else at(m.which, 12, -24 * t); m.which:SetSize(math.min(170 * t, w - 26), 20 * t) end
        m.which:SetShown(not m.cool)
        local y = one and 25 * t or 49 * t
        at(m.note, 14, -y, -12)
        return y + 41 * t
    end

    local v = listPage("Investments", function() end)
    v.table = ns.Table(v, {
        { "item", "Item", wide = 110, keep = 99, get = function(x) return "|cffffd100" .. x.name .. "|r" end },
        { "n", "Held", wide = 36, keep = 6, right = true, get = function(x) return tostring(math.floor(x.n + .5)) end },
        { "kind", "From", wide = 50, keep = 3, get = function(x) return x.kind end },
        { "paid", "Paid", wide = 54, keep = 7, right = true, get = function(x) return ns.Money(x.each) end },
        { "now", "Today", wide = 54, keep = 5, right = true, get = function(x) return x.nowEach > 0 and ns.Money(x.nowEach) or "–" end },
        { "aim", "Target", wide = 54, keep = 4, right = true, get = function(x) return ns.Money(x.sell) end },
        { "by", "Sell by", wide = 46, keep = 2, get = function(x) return date("%a %d", x.by) end },
        { "status", "Status", wide = 58, keep = 9, get = function(x) local c = x.good and "|cff8fd0ae" or x.bad and "|cffff7060" or x.status == "Overdue" and "|cffffb060"; return c and c .. x.status .. "|r" or x.status end },
    }, { name = "investments", tip = function(x) return x.name, { ("%d held, bought or made for %s each, %s in all. From %s."):format(math.floor(x.n + .5), ns.Money(x.each), ns.Money(x.each * x.n), x.kind),
        ("Aiming to sell at %s by %s."):format(ns.Money(x.sell), date("%A %d %b", x.by)), x.say } end })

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
    -- Two views: find a craft and its shopping list, or the watch list.
    local function view(on) return function() o.watch, page, said = on, 1, nil; ns.Refresh() end end
    o.shop, o.watching = button(o, "Shopping list", view(false)), button(o, "Watch list", view(true))
    o.watchOne = button(o, "Watch", function()
        local id = ns.DB.shop.id
        if id and not o.typed then said = ns.Watch(id, not ns.Watched(id)); ns.Refresh() end
    end)
    o.useTable = function() return o.watch end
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
    function o.head(w, t)
        local b = 96 * t
        at(o.shop, 12, 0); o.shop:SetSize(b, 20 * t); at(o.watching, 16 + b, 0); o.watching:SetSize(b, 20 * t)
        o.watchOne:ClearAllPoints(); o.watchOne:SetPoint("TOPRIGHT", -12, 0); o.watchOne:SetSize(96 * t, 20 * t)
        for _, x in ipairs({ o.label, o.find, o.live, o.amount, o.make, o.full, o.full.label }) do x:SetShown(not o.watch) end
        o.watchOne:SetShown(not o.watch and w >= 20 + 3 * b + 16 and true or false)
        if o.watch then at(o.note, 14, -26 * t, -12); return 66 * t end
        local y = -26 * t
        at(o.label, 14, y - 5 * t)
        o.find:ClearAllPoints(); o.find:SetPoint("TOPLEFT", 14 + 76 * t, y); o.find:SetSize(w - 14 - 76 * t - 10 - 92 * t - 12, 20 * t)
        o.live:ClearAllPoints(); o.live:SetPoint("TOPRIGHT", -12, y); o.live:SetSize(92 * t, 20 * t)
        at(o.amount, 14, y - 29 * t); o.make:ClearAllPoints(); o.make:SetPoint("TOPLEFT", 14 + 40 * t, y - 24 * t); o.make:SetSize(44 * t, 20 * t)
        if w < 20 + 3 * b + 16 then                                    -- narrow: Watch goes beside the amount instead
            o.watchOne:SetShown(true); o.watchOne:ClearAllPoints(); o.watchOne:SetPoint("TOPRIGHT", -12, y - 24 * t); o.watchOne:SetSize(64 * t, 20 * t)
            placeTick(o.full, 14 + 94 * t, y - 23 * t, w - 14 - 94 * t - 12 - 70 * t, t)
        else placeTick(o.full, 14 + 94 * t, y - 23 * t, w - 14 - 94 * t - 12, t) end
        at(o.note, 14, y - 48 * t, -12)
        return 114 * t
    end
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

local function layoutSide(v)
    local t, w, h = ns.TextScale(), v:GetWidth(), v:GetHeight()
    local high, foot = 55 * t, 282 * t + 30                                         -- foot: everything below the list
    SELL_ROWS = math.max(1, math.floor((h - v.barHeight - 6 - foot) / high))
    for i = 1, SELL_ROWS do
        local r = v.row(i)
        at(r, 12, -v.barHeight - 6 - (i - 1) * high, -12); r:SetHeight(high - 1)
        at(r.title, 4, -3); at(r.deal, 4, -18 * t); at(r.why, 4, -31 * t)
        for _, x in ipairs({ r.title, r.deal, r.why }) do x:SetWidth(w - 32) end
    end
    for i = SELL_ROWS + 1, #v.rows do v.rows[i]:Hide() end
    local y = -(h - foot)
    at(v.pages, 14, y - 5 * t, -12)
    v.scroll:ClearAllPoints(); v.scroll:SetPoint("TOPRIGHT", -2, -v.barHeight - 6); v.scroll:SetHeight(math.max(10, -y - v.barHeight - 10))
    at(v.name, 14, y - 28 * t, -12); at(v.note, 14, y - 48 * t, -12); v.note:SetHeight(100 * t)
    local row = y - 152 * t
    at(v.amount, 14, row - 5 * t); v.qty:ClearAllPoints(); v.qty:SetPoint("LEFT", v.amount, "RIGHT", 10, 0); v.qty:SetSize(46 * t, 22)
    v.each:ClearAllPoints(); v.each:SetPoint("LEFT", v.qty, "RIGHT", 8, 0)
    v.price:ClearAllPoints(); v.price:SetPoint("LEFT", v.each, "RIGHT", 10, 0); v.price:SetSize(80 * t, 22)
    v.time:ClearAllPoints(); v.time:SetPoint("LEFT", v.price, "RIGHT", 6, 0); v.time:SetSize(66 * t, 22 * t)
    at(v.least, 14, row - 29 * t); v.slide:ClearAllPoints(); v.slide:SetPoint("TOPLEFT", 14 + 14 * t, row - 27 * t); v.slide:SetSize(w - 28 - 66 * t, 16 * t)
    at(v.most, w - 14 - 46 * t, row - 29 * t)
    placeTick(v.below, 12, row - 48 * t, w - 26, t)
    at(v.sum, 14, row - 74 * t, -12)
    v.post:ClearAllPoints(); v.post:SetPoint("BOTTOMLEFT", 22, 12); v.post:SetSize((w - 48) * .62, 24 * t)
    v.auto:ClearAllPoints(); v.auto:SetPoint("BOTTOMRIGHT", -22, 12); v.auto:SetSize((w - 48) * .38 - 6, 24 * t)
end

local function buildSide()
    local v, w = ns.Window("sell", "MarketTraderSideFrame", layoutSide)
    side, v.rows = v, {}
    w.busy = function() return v.qty:HasFocus() or v.price:HasFocus() end           -- don't fade while you type
    function v.row(i)
        local r = v.rows[i]
        if not r then
            r = CreateFrame("Button", nil, v); v.rows[i] = r
            r:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight")
            r.title, r.deal, r.why = text(r, "title"), text(r, "small"), text(r, "dim")
            r.title:SetWordWrap(false); r.deal:SetWordWrap(false); r.why:SetMaxLines(2)
            r:SetScript("OnClick", function() if r.row then ns.Prepare(r.row) end end)
        end
        return r
    end
    v.prev = button(v, "Back", function() sidePage = sidePage - 1; ns.Refresh() end)
    v.next = button(v, "Next", function() sidePage = sidePage + 1; ns.Refresh() end)
    v.prev:Hide(); v.next:Hide()
    v.scroll = ns.ScrollBar(v, function(first) sidePage = first; ns.Refresh() end)
    v.pages, v.name, v.note, v.sum = text(v, "dim"), text(v, "big"), text(v, "small"), text(v, "dim")
    v.name:SetWordWrap(false)
    v.amount, v.each = text(v, "small"), text(v, "small"); v.amount:SetText("Amount"); v.each:SetText("Each")
    v.qty = editBox(v, function(words) ns.SlideTo(tonumber(words)); ns.ShowSum() end)
    v.price = editBox(v, function() ns.ShowSum() end)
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
    v.post = button(v, "Post", function() ns.Post(v.qty:GetText(), v.price:GetText()) end)
    v.auto = button(v, "Settings", function() ns.OpenSettings() end)
end

-- Opens with the auction house, unless you left it collapsed: then only its tab appears.
function ns.OpenSide() sidePage = 1; ns.Open("sell") end
function ns.AutoSide()
    ns.ScanButtons()
    if ns.IsCollapsed("sell") then ns.Tabs() elseif ns.DB.dock ~= false or ns.IsOpen("sell") then ns.OpenSide() end
end
function ns.CloseSide()
    if ns.IsCollapsed("sell") then ns.Tabs() else ns.Close("sell") end
end
function ns.SideOpen() return ns.IsOpen("sell") end
function ns.OpenSettings() tab, page = "Settings", 1; ns.Open("main") end

local function toList(list)
    local n = 0
    for _, x in ipairs(list or ns.SellList()) do if x.state == 1 then n = n + 1 end end
    return n
end

local function drawSide()
    local v, list = side, ns.SellList()
    local ready = toList(list)
    sidePage = math.min(math.max(1, sidePage), math.max(1, #list - SELL_ROWS + 1)); v.scroll.set(sidePage, #list, SELL_ROWS)
    for i = 1, SELL_ROWS do
        local r = v.row(i)
        local x = list[sidePage - 1 + i]
        r.row = x; r:SetShown(x ~= nil)
        if x then
            r.title:SetText(x.name .. "  |cffaaaaaax" .. x.have .. (x.listed > 0 and ", " .. x.listed .. " listed" or "") .. "|r")
            r.deal:SetText("|cff" .. TINT[x.state] .. ns.STATE[x.state] .. "|r" .. ((x.state == 1 or x.state == 2) and (": %d%s"):format(x.qty, x.price > 0 and " at about " .. ns.Money(x.price) or "") or ""))
            r.why:SetText(x.why)
        end
    end
    v.pages:SetText(#list == 0 and "Nothing in your bags to list." or ready .. " to list now." .. (#list > SELL_ROWS and (" %d to %d of %d: scroll for more."):format(sidePage, math.min(#list, sidePage + SELL_ROWS - 1), #list) or ""))
    local from = ns.PricesFrom()
    local old = from > 0 and math.floor((ns.now() - from) / 3600) or nil
    ns.Title(v, "Sell" .. (not old and ": no prices loaded" or old >= 3 and ("  |cffffb060prices are %d hours old|r"):format(old) or ""))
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
    v.sum:SetText(qty and price and ("You get %s if it all sells. Deposit: %s, returned when it sells."):format(
        ns.Money(qty * price * (1 - (MarketTrader_Data.cut or 5) / 100)), ns.Money(ns.Deposit(qty))) or "Type an amount, and a price like 73s or 1g 20s.")
end

-- Shows the prepared listing. The Post button wakes a second after a new item appears, so a double click can't post it.
function ns.ShowSale()
    if not side then return end
    local v, s = side, ns.sale
    local id = s and s.id
    v.name:SetText(id and s.name or "Click an item to prepare it")
    v.note:SetText(s and s.note or "It sets the price, amount and listing time. Nothing is listed until you click Post.")
    v.time:SetText(HOURS[id and s.duration or 2])
    local live = id and (s.stage == "ready" or s.stage == "confirm")
    if live then
        if s.fresh then s.fresh = nil; v.qty:SetText(tostring(s.qty)); v.price:SetText(ns.Money(s.price)); ns.SlideTo(s.qty); v.most:SetText(tostring(s.have)) end   -- keep anything you typed
        ns.ShowSum()
    else v.sum:SetText("") end
    for _, x in ipairs({ v.slide, v.least, v.most }) do x:SetShown(live and true or false) end
    v.below:SetChecked(ns.DB.ui.below)
    v.post:SetText(s and s.stage == "confirm" and "Confirm" or "Post")
    if live and s.wake then
        s.wake, s.armed = nil, false
        C_Timer.After(1, function() s.armed = true; if ns.sale == s then ns.ShowSale() end end)
    end
    v.post:SetEnabled(live and s.armed or false)
end

-- What to do about one of your auctions, using the same rule that sets prices.
local function auctionAdvice(x)
    if not x.base then return "No market price for this one. A scan may find it." end
    if not x.under then
        return x.skip > 0 and x.now > 0 and x.now < x.price and ("|cff8fd0aeLeave it|r: the %d cheaper %s be gone soon."):format(x.skip, x.skip == 1 and "one should" or "ones should") or "|cff8fd0aeCheapest|r, as of the last price update."
    end
    local d, paid = ns.Item(x.id), ns.PaidEach(x.id, x.qty)
    local why = ("|cffffb060Undercut|r: others are at %s. "):format(ns.Money(x.base))
    if paid and x.relist < ns.BreakEven(paid) then return why .. "Leave it: relisting would lose money." end
    if x.wait or d and d.usual > 0 and x.base <= d.usual * .9 then return why .. ("Hold: that is %d%% under usual."):format(math.floor((1 - x.base / d.usual) * 100 + .5)) end
    return why .. ("Relist at %s to sell soon."):format(ns.Money(x.relist))
end

local TONE = { auction = "7fb8ff", vendor = "ffd100", craft = "c9a0ff", have = "8fd0ae", none = "ffb060" }
local function drawStock()
    local p, words = win.Stock, win.Stock.find:GetText() or ""
    local list, total = ns.StockList(words)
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
    SHOP_ROWS = refit(p) or SHOP_ROWS
    local count = ns.WatchCount()
    p.watching:SetText("Watch list" .. (count > 0 and " (" .. count .. ")" or ""))
    for b, on in pairs({ [p.shop] = not p.watch, [p.watching] = p.watch }) do if on then b.face:SetColorTexture(.16, .40, .31, .95) else b.face:SetColorTexture(.24, .25, .27, .95) end end
    p.watchOne:SetText(S.id and ns.Watched(S.id) and "Stop watching" or "Watch"); p.watchOne:SetEnabled(S.id ~= nil and not p.typed)
    if p.watch then
        local list = ns.WatchRows()
        local off = span(p, #list, SHOP_ROWS)
        local cheap = 0; for _, x in ipairs(list) do if x.alert then cheap = cheap + 1 end end
        p.note:SetText(said or #list == 0 and "Nothing watched yet. Find a craft under Shopping list and press Watch." or
            ("%d of %d have ingredients more than %d%% under usual. Hover over a line for how much, whether to wait, and when they're usually cheapest."):format(cheap, #list, ns.WATCH_LOW))
        p.table.fill(list, off)
        return
    end
    local plan = not p.typed and S.id and ns.ShopPlan(S.id, S.n or 1, S.full)
    if not p.make:HasFocus() then p.make:SetText(tostring(S.n or 1)) end
    if plan and not p.find:HasFocus() then p.find:SetText(ns.GoodName(S.id)) end
    p.full:SetChecked(S.full)
    local list = plan and plan.rows or ns.ShopFind(p.typed)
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

local TESTED = { [1] = { 70, 39, 51 }, [3] = { 354, 270, 288 }, [7] = { 191, 173, 179 } }      -- replayed on past prices: calls, sold in time, made a profit
local function drawTrades(days)
    local p, F = win.Trades, ns.DB.trade
    local list, all = ns.Timed(days, F)
    local off = span(p, #list, TRADE_ROWS)
    for key, b in pairs(p.boxes) do if not b:HasFocus() then b:SetText(F[key] and ns.Money(F[key]) or "") end end
    for _, o in ipairs(ns.SORTS) do if o[2] == (F.sort or "profit") then p.sort:SetText(o[1]) end end
    local seen = MarketTrader_Data.practice and MarketTrader_Data.practice[days]
    local real = seen and seen[1] >= 20
    local s = real and seen or TESTED[days]
    local span = days == 1 and "a day" or days == 3 and "3 days" or "a week"
    p.note:SetText(said or not MarketTrader_Data.timed and "Run \"Update prices\" to load these." or #list == 0 and (all > 0 and ("Your filters hide all %d. Press Clear to see them."):format(all) or "Nothing good enough for " .. span .. " right now. Look again after the next update.")
        or ("Buy now, sell within %s. Hover over a line for details. %s %d of %d sold in time and %d made a profit.%s%s"):format(span, real and "In practice so far," or "Tested on past prices,", s[2], s[1], s[3], #list < all and (" Showing %d of %d."):format(#list, all) or "",
            ns.Paused() > 0 and (" |cffffb060%d goods paused for Blizzard news.|r"):format((ns.Paused())) or ""))
    p.table.fill(list, off)
end

local CRAFTED = { [1] = { 88, 66, 84 }, [3] = { 112, 78, 97 }, [7] = { 49, 43, 46 } }
local function drawCraft()
    local p = win.Crafting
    CRAFT_ROWS = refit(p) or CRAFT_ROWS
    local list = p.list and ns.JobRows() or p.cool and ns.CooldownRows() or ns.Crafts()
    local off = span(p, #list, CRAFT_ROWS)
    local jobs = 0; for _, j in ipairs(ns.DB.queue) do if not j.sub then jobs = jobs + 1 end end
    local ready = ns.CooldownsReady()
    p.mine:SetText("My list" .. (jobs > 0 and " (" .. jobs .. ")" or "")); p.cools:SetText("Cooldowns" .. (ready > 0 and " (" .. ready .. ")" or ""))
    for b, on in pairs({ [p.worth] = not p.list and not p.cool, [p.mine] = p.list, [p.cools] = p.cool }) do if on then b.face:SetColorTexture(.16, .40, .31, .95) else b.face:SetColorTexture(.24, .25, .27, .95) end end
    if p.list then p.which:SetText("Sell from: " .. (ns.DB.seller or "its maker"))
    else for _, o in ipairs(RECIPES) do if o[2] == ns.DB.ui.recipes then p.which:SetText(o[1]) end end end
    p.which:SetShown(not p.cool)
    if p.list then p.note:SetText(said or #list == 0 and "Nothing here yet. Add something under Worth making." or "Your own steps come first, then your other characters' steps, then each job and whether it's time to sell.")
    elseif p.cool then p.note:SetText(said or #list == 0 and "No cooldowns seen yet. Log in on each crafter and open their profession window once." or "Every character's crafts with a cooldown. Profit is at today's prices, buying every ingredient.")
    else
        local real, n, sold = MarketTrader_Data.made or {}, 0, 0
        for _, x in pairs(real) do n, sold = n + x[1], sold + x[2] end
        local live = n >= 20
        if not live then n, sold = 0, 0; for _, x in pairs(CRAFTED) do n, sold = n + x[1], sold + x[2] end end
        p.note:SetText(said or not MarketTrader_Data.crafts and "Run \"Update prices\" to load these." or #list == 0 and (#MarketTrader_Data.crafts > 0 and "Nothing for the recipes you picked. Try another choice above." or "Nothing is worth making to sell right now. Look again after the next update.")
            or ("Only things that usually sell in time. %s %d of %d did. Hover for details, set how many, then press Add."):format(live and "In practice so far," or "Tested on past prices,", sold, n))
        p.table.fill(list, off)
    end
    if p.list or p.cool then
        for i = 1, CRAFT_ROWS do
            local r, x = p.row(i), list[off + i]
            r:SetShown(x ~= nil); r.craft, r.step, r.job, r.cool = nil, nil, nil, nil
            if x and p.list then
                r.step, r.job = x.step, x.job
                r.title:SetText(x.title); r.deal:SetText(x.deal); r.why:SetText(x.why)
                local offer = x.step and x.step.kind == "buy" and ns.Offer()
                r.check:SetText(x.step and (offer and offer.id == x.step.id and offer.stage == "offer" and "Confirm" or x.step.label) or ""); r.check:SetShown(x.step ~= nil)
                r.more:SetShown(x.job ~= nil); r.box:Hide()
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

local function drawBank()
    local p, list = win.Bank, ns.BankList()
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
        r.row = x; r:SetShown(x ~= nil)
        if x then
            r.title:SetText(("%s  |cffaaaaaax%d|r"):format(x.name, x.bank))
            r.deal:SetText(x.price and ("|cff%s%s|r%s about %s"):format(TINT[x.state] or "999999", ns.STATE[x.state] or "", x.state == 1 and " at" or ", now", ns.Money(x.price)) or "No market price")
            r.why:SetText((x.suggest > 0 and x.state == 1 and ("Take out %d. "):format(x.suggest) or "") .. x.why .. " " .. (ns.BandText(x.id) or ""))
            r.check:SetText(x.take > 0 and "Leave" or "Take")
            if not r.box:HasFocus() then r.box:SetText(tostring(x.take)) end
        end
    end
end

-- True while a page that follows your bags and live prices is on screen.
function ns.Watching() return win and win:IsShown() and (tab == "Stock" or tab == "Shopping" or tab == "Auctions" or tab == "Bank" or tab == "Crafting" or ns.PERIOD[tab]) and true or false end

function ns.Refresh()
    ns.ScanButtons()
    if side and side:IsShown() then drawSide() end
    ns.Tabs()
    if not win or not win:IsShown() then return end
    for name, b in pairs(win.tabs) do
        if name == tab then b.face:SetColorTexture(.16, .40, .31, .95) else b.face:SetColorTexture(.24, .25, .27, .95) end
        if name ~= "Sell" and not ns.PERIOD[name] then win[name]:SetShown(name == tab) end
    end
    win.Trades:SetShown(ns.PERIOD[tab] ~= nil)
    local D = MarketTrader_Data
    local from, scanned = ns.PricesFrom()
    local age = ns.PriceAge()
    ns.Title(win, "Market Trader   |cffaaaaaa" .. (D.ts == 0 and "No prices loaded yet" or (D.demo and "SAMPLE PRICES. " or "") .. D.house .. (scanned and ", scanned " .. age .. " ago" or ", prices " .. age .. " old")) .. "|r")
    if tab == "Chances" then
        local c, list = win.Chances, chances()
        local off = span(c, #list, ROWS)
        c.filter:SetText(filter and (LABEL[filter] or profession(filter)) or "All strategies")
        for _, o in ipairs(RECIPES) do if o[2] == ns.DB.ui.recipes then c.recipes:SetText(o[1]) end end
        local hiding = #list == 0 and #ns.Chances() > 0
        c.note:SetText(hiding and "Nothing here fits your gold or professions right now. You can change that in Settings." or #list == 0 and "Nothing stands out right now."
            or ns.DB.ui.fit and "Sized to your gold: at most a quarter in each. Check prices before you buy." or "Check prices before you buy. Profit is after fees.")
        local rows = {}
        for _, x in ipairs(list) do
            local d = ns.Item(x[2])
            local why = x[7]
            local limit = x[3]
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
            local row = { c = x, id = x[2], name = d and d.name or "Item " .. x[2], kind = LABEL[x[1]], limit = limit, sell = x[4], cap = x[5], units = x[5], profit = x[6], risk = x[8], can = can, vendor = x[1] == "vendor", key = "c:" .. x[1] .. ":" .. x[2],
                deal = (x[1] == "craft" and "Craft %d, cost %s, sell %s" or x[1] == "disenchant" and "Craft %d, cost %s, dust etc. %s" or x[1] == "vendor" and "Buy %d up to %s, vendor %s" or "Buy %d up to %s, sell %s"):format(x[5], ns.Money(x[3]), ns.Money(x[4])),
                why = (rough or why) .. (rough and " Profit up to " or " Profit about ") .. ns.Money(x[6]) .. ". Risk: " .. x[8]:lower() .. "." }
            if can then
                local n, over = ns.Amount(row.key, row)
                if n ~= row.units or ns.DB.amount[row.key] then local e = ns.Expect(row, n); row.units, row.profit, row.over = n, e.profit, over end
            end
            rows[#rows + 1] = row
        end
        if ns.ChanceSort() == "profit" then table.sort(rows, function(a, b) if a.profit ~= b.profit then return a.profit > b.profit end return a.id < b.id end) end
        c.table.fill(rows, off)
    elseif tab == "Auctions" then
        local a, list, under = win.Auctions, ns.Auctions()
        local off = span(a, #list, AUCTION_ROWS)
        a.note:SetText(said or #list == 0 and "No auctions seen in the last day. Open the auction house on each character to record them."
            or under == 0 and "None of your auctions are undercut." or under .. " undercut, shown first. Cancelling loses the deposit, and the goods come back by mail.")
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
    elseif ns.PERIOD[tab] then pcall(ns.HoldSoon); drawTrades(ns.PERIOD[tab])
    elseif tab == "Bank" then pcall(ns.HoldSoon); drawBank()
    elseif tab == "Crafting" then pcall(ns.HoldSoon); drawCraft()
    elseif tab == "Stock" then pcall(ns.HoldSoon); drawStock()
    elseif tab == "Shopping" then pcall(ns.HoldSoon); drawShop()
    elseif tab == "Investments" then
        local p, I = win.Investments, ns.Investments()
        local off = span(p, #I.rows, INVEST_ROWS)
        p.note:SetText(#I.rows == 0 and "Nothing yet. Goods you buy from Daily, 3 days, Weekly or Chances, or make from the Crafting tab, show here until they sell. Empty your mail with the addon on so purchases are recorded."
            or ("Invested %s in %d. Worth %s at today's prices, %s at their targets: |cff%s%s%s|r expected. Hover over a line for advice."):format(ns.Money(I.invested), #I.rows, ns.Money(I.now), ns.Money(I.expected),
                I.expected >= I.invested and "8fd0ae" or "ff7060", I.expected >= I.invested and "+" or "-", ns.Money(math.abs(I.expected - I.invested))))
        p.table.fill(I.rows, off)
    elseif tab == "Results" then
        local lines = {}
        for _, p in ipairs({ { "Last 24 hours", 86400 }, { "Last 7 days", 604800 }, { "Last 30 days", 2592000 } }) do
            local t = ns.Totals(p[2])
            lines[#lines + 1] = ("|cffffd100%s|r\nMoney in: %s.  Money out: %s.  Difference: %s\nSales: %d.  Expired or cancelled: %d\n"):format(
                p[1], ns.Money(t.sales), ns.Money(t.spent), ns.Money(t.sales - t.spent), t.sold, t.failed)
        end
        lines[#lines + 1] = "This is cash only, so stock you still hold counts as money out.\nYour dashboard shows true profit by strategy and item."
        win.Results.body:SetText(table.concat(lines, "\n"))
    elseif tab == "Settings" then fillSettings(win.Settings)
    else
        win.Export.box:SetText(ns.Export())
    end
end

function ns.Tab() return tab end
function ns.OpenTab(name) if win == nil or win.tabs[name] then tab, page, said = name, 1, nil end; ns.Open("main") end
function MarketTrader_Toggle() if ns.IsOpen("main") then ns.Close("main") else ns.Open("main") end end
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
    msg = tostring(msg or ""):lower()
    if msg:find("sell") then ns.OpenSide()
    elseif msg:find("mail") then ns.OpenMail()
    elseif msg:find("setting") then ns.OpenSettings()
    elseif msg:find("shop") or msg:find("stock") then tab, page, said = msg:find("shop") and "Shopping" or "Stock", 1, nil; ns.Open("main"); if win.Shopping then win.Shopping.watch = false; ns.Refresh() end
    elseif msg:find("cool") then tab, page, said = "Crafting", 1, nil; ns.Open("main"); win.Crafting.list, win.Crafting.cool = false, true; ns.Refresh()
    elseif msg:find("craft") then tab, page, said = "Crafting", 1, nil; ns.Open("main"); win.Crafting.list, win.Crafting.cool = #ns.DB.queue > 0, false; ns.Refresh()
    elseif msg:find("invest") then tab, page, said = "Investments", 1, nil; ns.Open("main")
    elseif msg:find("watch") then tab, page, said = "Shopping", 1, nil; ns.Open("main"); win.Shopping.watch = true; ns.Refresh()
    elseif msg:find("bank") or msg:find("daily") or msg:find("day") or msg:find("week") then
        tab, page, said = msg:find("bank") and "Bank" or msg:find("week") and "Weekly" or msg:find("3") and "3 days" or "Daily", 1, nil; ns.Open("main")
    elseif msg:find("reset") then ns.ResetUI(); ns.Open("main")
    else MarketTrader_Toggle() end
end
