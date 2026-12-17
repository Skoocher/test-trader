-- What is inside the windows: the main window (/mt) and the Sell panel beside the auction house.
local _, ns = ...
local win, side, tab, page, sidePage, filter = nil, nil, "Chances", 1, 1, nil
local ROWS, SELL_ROWS = 7, 6                       -- how many fit, worked out from the window's size
local LABEL = { vendor = "Vendor flip", deal = "Deal", craft = "Craft", route = "Other house", disenchant = "Disenchant", timing = "Day of week", trend = "Rising", gap = "Price gap" }
local ORDER = { "deal", "craft", "disenchant", "vendor", "route", "timing", "trend", "gap" }
local PAGES = { "Chances", "Sell", "Auctions", "Results", "Export", "Settings" }
local HOURS, TINT = { "2 hours", "8 hours", "24 hours" }, { "8fd0ae", "7fb8ff", "ffd100", "ffb060", "999999" }
local text, button = ns.Text, ns.Button

local function at(o, x, y, right) o:ClearAllPoints(); o:SetPoint("TOPLEFT", x, y); if right then o:SetPoint("TOPRIGHT", right, y) end end
local function chances()
    local out = {}
    for _, c in ipairs(MarketTrader_Data.chances) do if not filter or c[1] == filter then out[#out + 1] = c end end
    return out
end
local function turn(by) return function() page = page + by; ns.Refresh() end end

-- A page that lists things: a line of text on top, rows, and Back / Next at the bottom.
local function listPage(name, check)
    local p = CreateFrame("Frame", nil, win)
    win[name], p.rows = p, {}
    p.note = text(p, "small"); p.note:SetMaxLines(2)
    p.prev, p.next, p.pages = button(p, "Back", turn(-1)), button(p, "Next", turn(1)), text(p, "dim")
    function p.row(i)
        local r = p.rows[i]
        if not r then
            r = CreateFrame("Frame", nil, p); p.rows[i] = r
            r.title, r.deal, r.why = text(r, "title"), text(r, "small"), text(r, "dim")
            r.title:SetWordWrap(false); r.deal:SetWordWrap(false); r.why:SetMaxLines(2)
            r.check = button(r, "Check", function() check(p, r) end)
        end
        return r
    end
    return p
end

-- Places everything on a list page and returns how many rows fit.
local function fitList(p, width, height, t)
    local top, foot = 34 * t, 30 * t
    if p.filter then at(p.filter, 12, 0); p.filter:SetSize(118 * t, 22 * t) end
    at(p.note, p.filter and 12 + 126 * t or 14, -3, -12)
    local wide = width >= 560 * t
    local high = (wide and 48 or 62) * t
    local n = math.max(1, math.floor((height - top - foot) / high))
    for i = 1, n do
        local r = p.row(i)
        at(r, 14, -top - (i - 1) * high, -12); r:SetHeight(high)
        local room = width - 26 - 64 * t
        at(r.title, 0, -2); at(r.deal, wide and room / 2 + 8 or 0, wide and -3 or -17 * t); at(r.why, 0, wide and -18 * t or -31 * t)
        r.title:SetWidth(wide and room / 2 or room); r.deal:SetWidth(wide and room / 2 - 8 or room); r.why:SetWidth(room)
        r.check:ClearAllPoints(); r.check:SetPoint("TOPRIGHT", 0, -4); r.check:SetSize(56 * t, 20 * t)
    end
    for i = n + 1, #p.rows do p.rows[i]:Hide() end
    for k, b in ipairs({ p.prev, p.next }) do b:ClearAllPoints(); b:SetSize(58 * t, 20 * t); b:SetPoint("BOTTOMLEFT", 22 + (k - 1) * 62 * t, 8) end
    p.pages:ClearAllPoints(); p.pages:SetPoint("LEFT", p.next, "RIGHT", 8, 0)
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
}
local CHECKS = {
    { "Lock the windows in place", "lock" }, { "Snap to the screen edge and auction house", "snap" },
    { "Open the Sell panel with the auction house", function(v) if v == nil then return ns.DB.dock ~= false end; ns.DB.dock = v end },
    { "Hide the windows in combat", "combat" }, { "Add prices to item tooltips", "tips" }, { "Show chat messages", "chat" },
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
        local b = CreateFrame("CheckButton", nil, c, "UICheckButtonTemplate")
        b.label = text(c, "small")
        b:SetScript("OnClick", function()
            local v = b:GetChecked() and true or false
            if type(d[2]) == "function" then d[2](v) else ns.DB.ui[d[2]] = v end
            ns.ApplyUI()
        end)
        p.checks[i] = b
    end
    p.reset = button(c, "Reset to defaults", function() ns.ResetUI() end)
    p.help = text(c, "dim")
    p.help:SetText("Drag a window to move it, or its bottom corner to resize it. Near the left or right of the screen, or the side of the auction house, it snaps into place. "
        .. "The - button collapses it to a small tab.\nLost a window? Type /mt reset.")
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
        local top = y + (i - 1) * 27 * t
        b:ClearAllPoints(); b:SetSize(22 * t, 22 * t); b:SetPoint("TOPLEFT", x, -top)
        at(b.label, x + 26 * t, -top - 5 * t); b.label:SetWidth(col - 26 * t)
        b:SetHitRectInsets(0, -(col - 30 * t), 0, 0)                                  -- the words are clickable too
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
        b.label:SetText(CHECKS[i][1])
    end
end

---------------------------------------------------------------------------------------------------
-- The main window

local function layoutMain(f)
    local t, w, h = ns.TextScale(), f:GetWidth(), f:GetHeight()
    local per = math.max(2, math.min(#PAGES, math.floor((w - 20) / (72 * t))))
    if per < #PAGES then per = math.min(per, 3) end                                  -- two even rows when they don't fit on one
    local bw, bh = math.min(104 * t, (w - 20 - (per - 1) * 4) / per), 22 * t
    for k, name in ipairs(PAGES) do
        at(f.tabs[name], 10 + (k - 1) % per * (bw + 4), -f.barHeight - 8 - math.floor((k - 1) / per) * (bh + 4)); f.tabs[name]:SetSize(bw, bh)
    end
    local top = f.barHeight + 12 + math.ceil(#PAGES / per) * (bh + 4) + 4
    local high = h - top
    for _, name in ipairs(PAGES) do if f[name] then at(f[name], 0, -top); f[name]:SetPoint("BOTTOMRIGHT") end end
    ROWS = fitList(f.Chances, w, high, t); fitList(f.Auctions, w, high, t)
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
            tab = name; page = 1; ns.Refresh()
        end)
    end
    local c = listPage("Chances", function(p, r)
        p.note:SetText("Checking...")
        ns.Check(r.id, r.limit, function(msg) p.note:SetText(msg) end)
    end)
    c.filter = button(c, "All strategies", function()
        local now = 0
        for k, s in ipairs(ORDER) do if s == filter then now = k end end
        filter = ORDER[now + 1]; page = 1; ns.Refresh()
    end)
    listPage("Auctions", function(p, r)
        local x = r.row
        p.note:SetText("Checking...")
        ns.Levels(x.id, function(levels)
            local ahead = 0
            for _, l in ipairs(levels) do if l[1] < x.price then ahead = ahead + l[2] end end
            p.note:SetText(x.name .. ": " .. (ahead > 0 and ("%d cheaper than yours. The cheapest is %s."):format(ahead, ns.Money(levels[1][1])) or "yours is still the cheapest."))
        end)
        C_Timer.After(6, function() if p.note:GetText() == "Checking..." then p.note:SetText("No answer. Search for it in the auction house window.") end end)
    end)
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
    local high, foot = 55 * t, 232 * t + 30                                         -- foot: everything below the list
    SELL_ROWS = math.max(1, math.floor((h - v.barHeight - 6 - foot) / high))
    for i = 1, SELL_ROWS do
        local r = v.row(i)
        at(r, 12, -v.barHeight - 6 - (i - 1) * high, -12); r:SetHeight(high - 1)
        at(r.title, 4, -3); at(r.deal, 4, -18 * t); at(r.why, 4, -31 * t)
        for _, x in ipairs({ r.title, r.deal, r.why }) do x:SetWidth(w - 32) end
    end
    for i = SELL_ROWS + 1, #v.rows do v.rows[i]:Hide() end
    local y = -(h - foot)
    at(v.prev, 12, y); at(v.next, 12 + 56 * t, y); at(v.pages, 20 + 112 * t, y - 5 * t, -12)
    v.prev:SetSize(52 * t, 20 * t); v.next:SetSize(52 * t, 20 * t)
    at(v.name, 14, y - 28 * t, -12); at(v.note, 14, y - 48 * t, -12); v.note:SetHeight(100 * t)
    local row = y - 152 * t
    at(v.amount, 14, row - 5 * t); v.qty:ClearAllPoints(); v.qty:SetPoint("LEFT", v.amount, "RIGHT", 10, 0); v.qty:SetSize(46 * t, 22)
    v.each:ClearAllPoints(); v.each:SetPoint("LEFT", v.qty, "RIGHT", 8, 0)
    v.price:ClearAllPoints(); v.price:SetPoint("LEFT", v.each, "RIGHT", 10, 0); v.price:SetSize(80 * t, 22)
    v.time:ClearAllPoints(); v.time:SetPoint("LEFT", v.price, "RIGHT", 6, 0); v.time:SetSize(66 * t, 22 * t)
    at(v.sum, 14, row - 26 * t, -12)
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
    v.pages, v.name, v.note, v.sum = text(v, "dim"), text(v, "big"), text(v, "small"), text(v, "dim")
    v.name:SetWordWrap(false)
    v.amount, v.each = text(v, "small"), text(v, "small"); v.amount:SetText("Amount"); v.each:SetText("Each")
    local function box()
        local b = CreateFrame("EditBox", nil, v, "InputBoxTemplate"); b:SetAutoFocus(false); b:SetFontObject(ns.Font.small)
        b:SetScript("OnEscapePressed", function(e) e:ClearFocus() end); b:SetScript("OnEnterPressed", function(e) e:ClearFocus() end)
        b:SetScript("OnTextChanged", function(_, typed) if typed then ns.ShowSum() end end)
        return b
    end
    v.qty, v.price = box(), box()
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
    local last = math.max(1, math.ceil(#list / SELL_ROWS)); sidePage = math.min(math.max(1, sidePage), last)
    for i = 1, SELL_ROWS do
        local r = v.row(i)
        local x = list[(sidePage - 1) * SELL_ROWS + i]
        r.row = x; r:SetShown(x ~= nil)
        if x then
            r.title:SetText(x.name .. "  |cffaaaaaax" .. x.have .. (x.listed > 0 and ", " .. x.listed .. " listed" or "") .. "|r")
            r.deal:SetText("|cff" .. TINT[x.state] .. ns.STATE[x.state] .. "|r" .. ((x.state == 1 or x.state == 2) and (": %d%s"):format(x.qty, x.price > 0 and " at about " .. ns.Money(x.price) or "") or ""))
            r.why:SetText(x.why)
        end
    end
    v.prev:SetEnabled(sidePage > 1); v.next:SetEnabled(sidePage < last)
    v.pages:SetText(#list == 0 and "Nothing in your bags to list." or ready .. " to list now. Page " .. sidePage .. " of " .. last)
    local old = MarketTrader_Data.ts > 0 and math.floor((ns.now() - MarketTrader_Data.ts) / 3600) or nil
    v.title:SetText("Sell" .. (not old and ": no prices loaded" or old >= 3 and ("  |cffffb060prices are %d hours old|r"):format(old) or ""))
    ns.ShowSale()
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
        if s.fresh then s.fresh = nil; v.qty:SetText(tostring(s.qty)); v.price:SetText(ns.Money(s.price)) end   -- keep anything you typed
        ns.ShowSum()
    else v.sum:SetText("") end
    v.post:SetText(s and s.stage == "confirm" and "Confirm" or "Post")
    if live and s.wake then
        s.wake, s.armed = nil, false
        C_Timer.After(1, function() s.armed = true; if ns.sale == s then ns.ShowSale() end end)
    end
    v.post:SetEnabled(live and s.armed or false)
end

function ns.Refresh()
    if side and side:IsShown() then drawSide() end
    ns.Tabs()
    if not win or not win:IsShown() then return end
    for name, b in pairs(win.tabs) do
        if name == tab then b.face:SetColorTexture(.16, .40, .31, .95) else b.face:SetColorTexture(.24, .25, .27, .95) end
        if name ~= "Sell" then win[name]:SetShown(name == tab) end
    end
    local D = MarketTrader_Data
    local hours = math.floor(((GetServerTime and GetServerTime() or time()) - D.ts) / 3600)
    win.title:SetText("Market Trader   |cffaaaaaa" .. (D.ts == 0 and "No prices loaded yet" or (D.demo and "SAMPLE PRICES. " or "") .. D.house .. ", prices " .. (hours < 1 and "under an hour" or hours .. " hours") .. " old") .. "|r")
    if tab == "Chances" then
        local c, list = win.Chances, chances()
        local last = math.max(1, math.ceil(#list / ROWS)); page = math.min(math.max(1, page), last)
        c.filter:SetText(filter and LABEL[filter] or "All strategies")
        c.note:SetText(#list == 0 and "Nothing stands out right now." or "Check prices before you buy. Profit is after fees.")
        for i = 1, ROWS do
            local r = c.row(i)
            local x = list[(page - 1) * ROWS + i]
            r:SetShown(x ~= nil)
            if x then
                local d = ns.Item(x[2])
                r.id, r.limit = x[2], x[3]
                r.title:SetText((d and d.name or "Item " .. x[2]) .. "  |cff8fd0ae" .. LABEL[x[1]] .. "|r")
                r.deal:SetText((x[1] == "craft" and "Craft %d, cost %s, sell %s" or x[1] == "disenchant" and "Craft %d, cost %s, dust etc. %s" or x[1] == "vendor" and "Buy %d up to %s, vendor %s" or "Buy %d up to %s, sell %s"):format(x[5], ns.Money(x[3]), ns.Money(x[4])))
                local why = x[7]
                if x[1] == "vendor" then                 -- trust the game's own vendor price, not the list's
                    local pays = select(11, C_Item.GetItemInfo(x[2]))
                    if pays and pays ~= x[4] then
                        r.limit = pays - 1
                        why = "Careful: a vendor really pays " .. ns.Money(pays) .. ", so pay less than that."
                    elseif pays then why = "Vendor price confirmed."
                    else why = "Vendor price not confirmed yet. Reopen this window in a moment." end
                end
                r.why:SetText(why .. " Profit about " .. ns.Money(x[6]) .. ". Risk: " .. x[8]:lower() .. ".")
                r.check:SetShown(x[1] ~= "craft" and x[1] ~= "disenchant" and x[1] ~= "route")
            end
        end
        c.prev:SetEnabled(page > 1); c.next:SetEnabled(page < last); c.pages:SetText("Page " .. page .. " of " .. last)
    elseif tab == "Auctions" then
        local a, list, under = win.Auctions, ns.Auctions()
        local last = math.max(1, math.ceil(#list / ROWS)); page = math.min(math.max(1, page), last)
        a.note:SetText(#list == 0 and "No auctions seen in the last day. Open the auction house on each character to record them."
            or under == 0 and "None of your auctions are undercut." or under .. " undercut, shown first. Cancelling loses the deposit.")
        for i = 1, ROWS do
            local r = a.row(i)
            local x = list[(page - 1) * ROWS + i]
            r.row = x; r:SetShown(x ~= nil)
            if x then
                r.title:SetText(x.name .. "  |cffaaaaaax" .. x.qty .. "|r")
                r.deal:SetText(x.who .. ", at " .. ns.Money(x.price))
                r.why:SetText(x.under and ("|cffffb060Undercut|r: the cheapest is now %s."):format(ns.Money(x.now)) or x.now > 0 and "|cff8fd0aeCheapest|r, as of the last price update." or "No market price for this one.")
                r.check:SetShown(x.who == ns.char and ns.atAuctionHouse and x.now > 0)
            end
        end
        a.prev:SetEnabled(page > 1); a.next:SetEnabled(page < last); a.pages:SetText("Page " .. page .. " of " .. last)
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
SLASH_MARKETTRADER1, SLASH_MARKETTRADER2 = "/mt", "/markettrader"
SlashCmdList.MARKETTRADER = function(msg)
    msg = tostring(msg or ""):lower()
    if msg:find("sell") then ns.OpenSide()
    elseif msg:find("setting") then ns.OpenSettings()
    elseif msg:find("reset") then ns.ResetUI(); ns.Open("main")
    else MarketTrader_Toggle() end
end
