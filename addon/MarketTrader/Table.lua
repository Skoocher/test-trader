-- A table for suggestions: a row each, headings you can click to sort, and the details when you hover over a line.
-- Drag the edge of a heading to make a column wider or narrower; each table remembers its widths. Spare room is shared out,
-- and text too long for its column goes onto a second line.
local _, ns = ...
local GAP, BUTTON, BOX, ROW, HEAD = 6, 56, 46, 28, 26
local function widths(name) if type(ns.DB.cols) ~= "table" then ns.DB.cols = {} end; if not name then return {} end; ns.DB.cols[name] = ns.DB.cols[name] or {}; return ns.DB.cols[name] end
function ns.ResetColumns() ns.DB.cols = {}; ns.DB.sorts = {} end

-- 106/107: sort by any heading, stripes, guide lines, and rows and numbers coloured by what they mean.
local function sorts(name) if type(ns.DB.sorts) ~= "table" then ns.DB.sorts = {} end; return name and ns.DB.sorts[name] end
local TINT = { good = { .35, .85, .55 }, warn = { 1, .72, .25 }, bad = { 1, .35, .3 }, sel = { 1, .82, .2 } }
function ns.StripeAlpha() return (ns.DB.ui and tonumber(ns.DB.ui.stripe) or 8) / 100 end
function ns.Guides() return not (ns.DB.ui and ns.DB.ui.guides == false) end
-- A cell's words as something to sort by: money in copper, else the first number, else the words.
local function plainText(t) return tostring(t or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|T.-|t", ""):gsub("^%s+", "") end
function ns.SortValue(text)
    local t = plainText(text)
    if t == "" or t == "–" or t == "-" then return nil end
    local sign = t:match("^([%+%-])") == "-" and -1 or 1
    local money = t:match("^[%+%-]?%s*(%d+[gsc][%d%sgsc]*)")
    if money and ns.ParseMoney then local m = ns.ParseMoney(money); if m then return sign * m end end
    local n = t:match("^[%+%-]?(%d+%.?%d*)")
    if n then return sign * tonumber(n) end
    return t:lower()
end
-- Profit and loss: green with a +, red with a -.
function ns.Signed(copper, exact)
    copper = math.floor((copper or 0) + .5)
    return (copper >= 0 and "|cff8fd0ae+" or "|cffff7060-") .. ns.Money(math.abs(copper), exact) .. "|r"
end
-- A chance, grey when unlikely to green when likely.
function ns.ChanceText(p)
    if not p then return "–" end
    local pct = math.floor(p * 100 + .5)
    local c = pct >= 80 and "8fd0ae" or pct >= 60 and "c8d88a" or pct >= 40 and "ffd100" or "999999"
    return ("|cff%s%d%%|r"):format(c, pct)
end

-- cols: { key, label, wide = width at normal text size, keep = lower ones go first when it's narrow, right = numbers, sort = key, get = function(x) }
--       A column with box = true holds the amount box instead of text.
-- o: { tip = function(x) -> title, { lines }, box = function(x) -> amount or nil, typed = function(x, n), buttons = { { label, show, click } },
--      sorted = function() -> sort key, sort = function(key), name = what its widths are saved under }
function ns.Table(parent, cols, o)
    local T = { rows = {}, head = {}, n = 0 }
    for _, c in ipairs(cols) do c.key, c.label = c.key or c[1], c.label or c[2] end
    -- 144-146: a button may also have look(x) -> "dim" (not suggested, still works) or "warn" (orange), and tip(x) -> title, lines.
    for _, b in ipairs(o.buttons or {}) do b.label, b.show, b.click = b.label or b[1], b.show or b[2], b.click or b[3] end
    for k, c in ipairs(cols) do
        local h = CreateFrame("Button", nil, parent)
        h.label = ns.Text(h, "small"); h.label:SetPoint("TOPLEFT"); h.label:SetPoint("BOTTOMRIGHT"); h.label:SetJustifyH(c.right and "RIGHT" or "LEFT"); h.label:SetJustifyV("BOTTOM")
        h.label:SetWordWrap(true); h.label:SetMaxLines(2)
        h:SetScript("OnClick", function()
            if o.nosort then return end
            local st = sorts(o.name) or {}
            local key = c.sort or c.key
            if o.sort and not c.sort then return end                          -- tables that sort themselves: only their own headings
            st = { key = key, rev = st.key == key and not st.rev or false }
            if o.name then ns.DB.sorts[o.name] = st end
            if o.sort then o.sort(c.sort) end
            if ns.Refresh then ns.Refresh() end
        end)
        -- The grip on the heading's right edge: drag it to resize the column.
        local g = CreateFrame("Frame", nil, h); h.grip = g; g:EnableMouse(true); g:SetPoint("TOPRIGHT", GAP / 2 + 3, 0); g:SetPoint("BOTTOMRIGHT", GAP / 2 + 3, 0); g:SetWidth(GAP + 2)
        g.mark = g:CreateTexture(nil, "OVERLAY"); g.mark:SetColorTexture(1, .82, 0, .6); g.mark:SetAllPoints(); g.mark:Hide()
        g:SetScript("OnEnter", function() g.mark:Show() end); g:SetScript("OnLeave", function() if not g.from then g.mark:Hide() end end)
        g:SetScript("OnMouseDown", function() g.from, g.start = GetCursorPosition() / UIParent:GetEffectiveScale(), h:GetWidth() end)
        g:SetScript("OnMouseUp", function()
            if not g.from then return end
            local t = T.t or 1
            local w = math.max(24, math.min(500, (g.start + GetCursorPosition() / UIParent:GetEffectiveScale() - g.from) / t))
            g.from = nil; g.mark:Hide()
            widths(o.name)[c.key] = math.floor(w + .5)
            if ns.ApplyUI then ns.ApplyUI() end
        end)
        T.head[k] = h
    end
    T.line = parent:CreateTexture(nil, "ARTWORK"); T.line:SetColorTexture(.5, .5, .5, .35); T.line:SetHeight(1)
    T.guides = {}
    for k = 2, #cols do T.guides[k] = parent:CreateTexture(nil, "BORDER"); T.guides[k]:SetColorTexture(1, 1, 1, .07); T.guides[k]:SetWidth(1) end
    local boxCol
    for k, c in ipairs(cols) do if c.box then boxCol = k; c.get = c.get or function() return "" end end end
    if o.box and not boxCol then T.boxHead = ns.Text(parent, "small"); T.boxHead:SetWordWrap(false); T.boxHead:SetText("|cffd8c98aHow many|r") end

    local function tip(r)
        if not r.x or not o.tip then return end
        local title, lines = o.tip(r.x)
        local item                                                              -- 134: the real item tooltip for item rows
        if o.item then item = o.item(r.x) elseif o.item ~= false and not (o.heading and o.heading(r.x)) then item = tonumber(r.x.id) end
        ns.ShowTip(r, "ANCHOR_CURSOR", title, lines, item)
    end
    local function row(i)
        local r = T.rows[i]
        if r then return r end
        r = CreateFrame("Frame", nil, parent); T.rows[i] = r; r:EnableMouse(true)
        r.shade = r:CreateTexture(nil, "BACKGROUND"); r.shade:SetAllPoints()
        r.edge = r:CreateTexture(nil, "ARTWORK"); r.edge:SetPoint("TOPLEFT"); r.edge:SetPoint("BOTTOMLEFT"); r.edge:SetWidth(3); r.edge:Hide()
        function r.paint(hover)
            local c = r.state and TINT[r.state]
            local a = (i % 2 == 0 and ns.StripeAlpha() or 0) + (hover and .08 or 0)
            if c then r.shade:SetColorTexture(c[1], c[2], c[3], .07 + a) else r.shade:SetColorTexture(1, 1, 1, a) end
            r.edge:SetShown(c ~= nil); if c then r.edge:SetColorTexture(c[1], c[2], c[3], .9) end
        end
        r.paint()
        -- 155: Ctrl+click on an item row opens its price history
        r:SetScript("OnMouseUp", function(_, b)
            if not r.x then return end
            local id = o.item ~= false and not (o.heading and o.heading(r.x)) and (o.item and o.item(r.x) or tonumber(r.x.id))
            if id and IsControlKeyDown and IsControlKeyDown() and ns.ShowHistory then return ns.ShowHistory(id) end
            if o.click then o.click(r.x, b, r) end
        end)
        r:SetScript("OnEnter", function() r.paint(true); tip(r) end)
        r:SetScript("OnLeave", function() r.paint(); GameTooltip:Hide() end)
        r.cells = {}
        for k, c in ipairs(cols) do local f = ns.Text(r, "small"); f:SetWordWrap(true); f:SetMaxLines(2); f:SetJustifyH(c.right and "RIGHT" or "LEFT"); f:SetJustifyV("MIDDLE"); r.cells[k] = f end
        if o.box then
            r.box = CreateFrame("EditBox", nil, r, "InputBoxTemplate"); r.box:SetAutoFocus(false); r.box:SetFontObject(ns.Font.small); r.box:SetNumeric(true); r.box:SetMaxLetters(6)
            r.box:SetScript("OnEscapePressed", function(e) e:ClearFocus() end); r.box:SetScript("OnEnterPressed", function(e) e:ClearFocus() end)
            r.box:SetScript("OnTextChanged", function(_, byHand) if byHand and r.x then o.typed(r.x, tonumber(r.box:GetText() or "")) end end)
            r.box:SetScript("OnEnter", function() tip(r) end); r.box:SetScript("OnLeave", function() GameTooltip:Hide() end)
        end
        r.buttons = {}
        for k, b in ipairs(o.buttons or {}) do
            r.buttons[k] = ns.Button(r, "", function() if r.x then b.click(r.x, r) end end)
            r.buttons[k]:SetScript("OnEnter", function()
                if r.x and b.tip then local title, lines = b.tip(r.x); if title then return ns.ShowTip(r.buttons[k], "ANCHOR_TOP", title, lines) end end
                tip(r)
            end)
            r.buttons[k]:SetScript("OnLeave", function() GameTooltip:Hide() end)
        end
        return r
    end

    -- Places it all in the area; returns how many rows fit. Columns that don't fit are left out, lowest keep first.
    local BUTTON = o.button or BUTTON                                        -- some tables have narrower buttons, to fit three
    -- 140: compact rows by default (a little taller where rows hold buttons or a box); Settings > Row height: Comfortable is the old 28.
    local ROW, BH = ROW, 18
    function T.layout(x, y, w, h, t)
        T.t = t
        ROW = ns.DB and ns.DB.ui and ns.DB.ui.rowSize == "comfortable" and 28 or (o.buttons or o.box) and 22 or 20
        BH = ROW >= 28 and 18 or 16
        local high, side = ROW * t, (#(o.buttons or {}) * (BUTTON + 4) + (o.box and not boxCol and BOX + GAP or 0)) * t
        local room, shown, set = w - side, {}, widths(o.name)
        local function wide(k) return (set[cols[k].key] or cols[k].wide) * t end
        local order = {}
        for k in ipairs(cols) do order[k] = k end
        table.sort(order, function(a, b) return (cols[a].keep or 9) > (cols[b].keep or 9) end)
        local used, least = 0, math.min(wide(1), 70 * t) + GAP              -- the first column (the item) always shows
        shown[1] = true
        for _, k in ipairs(order) do
            local need = wide(k) + GAP
            if k ~= 1 and used + need + least <= room then shown[k], used = true, used + need end
        end
        -- Spare room is shared: the item column grows to about a third of the table, and the columns you haven't sized share the rest.
        local spare, grow, give = room - used - GAP - wide(1), 0, {}
        for k in ipairs(cols) do if shown[k] and k ~= 1 and not set[cols[k].key] and not cols[k].box then grow = grow + wide(k) end end
        local item = set[cols[1].key] and 0 or math.max(0, math.min(spare, math.max(wide(1) * 1.2, room * .35 - wide(1))))
        if spare - item > 0 and grow > 0 then
            for k in ipairs(cols) do if shown[k] and k ~= 1 and not set[cols[k].key] and not cols[k].box then give[k] = (spare - item) * wide(k) / grow; used = used + give[k] end end
        end
        local left, xs = x, {}
        T.shown, T.xs, T.x0, T.w, T.side = shown, xs, x, w, side
        for k in ipairs(cols) do
            if shown[k] then
                local width = k == 1 and math.max(20, set[cols[1].key] and math.min(wide(1), room - used - GAP) or room - used - GAP) or wide(k) + (give[k] or 0)
                xs[k] = { left, width }; left = left + width + GAP
            end
        end
        if T.boxHead then
            T.boxHead:ClearAllPoints(); T.boxHead:SetPoint("TOPLEFT", x + w - side, y - (HEAD - 16) * t); T.boxHead:SetSize(BOX * t + GAP * t, 16 * t)
        end
        for k, h in ipairs(T.head) do
            h:SetShown(shown[k] and true or false)
            if shown[k] then h:ClearAllPoints(); h:SetPoint("TOPLEFT", xs[k][1], y); h:SetSize(xs[k][2], HEAD * t) end
        end
        T.line:ClearAllPoints(); T.line:SetPoint("TOPLEFT", x, y - (HEAD + 1) * t); T.line:SetWidth(w)
        local top = y - (HEAD + 4) * t
        T.n = math.max(1, math.floor((h - (HEAD + 4) * t) / high))
        for k, g in pairs(T.guides) do                                     -- guide lines between the columns
            g:SetShown(shown[k] and ns.Guides() or false)
            if shown[k] then g:ClearAllPoints(); g:SetPoint("TOPLEFT", xs[k][1] - GAP / 2, y); g:SetHeight((HEAD + 4) * t + T.n * high) end
        end
        for i = 1, T.n do
            local r = row(i)
            r:ClearAllPoints(); r:SetPoint("TOPLEFT", x, top - (i - 1) * high); r:SetSize(w, high)
            for k, f in ipairs(r.cells) do
                f:SetShown(shown[k] and (k ~= boxCol or cols[k].plain) or false)
                if shown[k] then f:ClearAllPoints(); f:SetPoint("TOPLEFT", xs[k][1] - x, -1 * t); f:SetSize(xs[k][2], (ROW - 2) * t) end
            end
            local at = w
            for k = #r.buttons, 1, -1 do
                local b = r.buttons[k]; b:ClearAllPoints(); b:SetSize(BUTTON * t, BH * t); b:SetPoint("TOPRIGHT", at - w, -(ROW - BH) / 2 * t); at = at - (BUTTON + 4) * t
            end
            if r.box then
                r.box:ClearAllPoints(); r.box:SetSize(BOX * t, 16 * t)
                if boxCol then r.box:SetPoint("TOPLEFT", (xs[boxCol] and xs[boxCol][1] or x) - x + 4 * t, -(ROW - 16) / 2 * t); if not xs[boxCol] then r.box:Hide() end else r.box:SetPoint("TOPRIGHT", at - w - 2, -(ROW - 16) / 2 * t) end
            end
        end
        for i = T.n + 1, #T.rows do T.rows[i]:Hide() end
        return T.n
    end

    -- The list in the order you picked by clicking a heading (worked out once per list and order).
    local function ordered(list)
        local st = sorts(o.name)
        if o.nosort or not st or not st.key then return list end
        if o.sort then                                                     -- sorted by its own code: only the direction is ours
            if not st.rev or (o.sorted and o.sorted() ~= st.key) then return list end
        end
        if T.cacheFor == list and T.cacheKey == st.key and T.cacheRev == st.rev then return T.cache end
        local out = {}
        if o.sort then for i = #list, 1, -1 do out[#out + 1] = list[i] end
        else
            local col
            for _, c in ipairs(cols) do if c.key == st.key then col = c end end
            if not col then return list end
            local vals = {}
            for i, x in ipairs(list) do out[i] = x; local v = col.val and col.val(x); if v == nil then v = ns.SortValue(col.get(x)) end; vals[x] = v end
            local pos = {}; for i, x in ipairs(out) do pos[x] = i end
            table.sort(out, function(a, b)
                local va, vb = vals[a], vals[b]
                if va == nil or vb == nil then if (va == nil) ~= (vb == nil) then return vb == nil end return pos[a] < pos[b] end
                if type(va) ~= type(vb) then va, vb = tostring(va), tostring(vb) end
                if va == vb then return pos[a] < pos[b] end
                if st.rev then return va < vb end
                if type(va) == "number" then return va > vb end                 -- numbers: biggest first; words: A to Z
                return va < vb
            end)
        end
        T.cacheFor, T.cacheKey, T.cacheRev, T.cache = list, st.key, st.rev, out
        return out
    end
    function T.fill(list, from)
        local sorted = o.sorted and o.sorted()
        local st = sorts(o.name)
        list = ordered(list)
        T.list = list
        for k, h in ipairs(T.head) do
            local c = cols[k]
            local on = (c.sort and c.sort == sorted and not (st and st.key and st.key ~= c.sort and not o.sort)) or (not o.sort and st and st.key == (c.sort or c.key))
            local arrow = on and st and st.key == (c.sort or c.key) and (st.rev and " ^" or " v") or ""
            h.label:SetText(on and "|cffffffff" .. c.label .. arrow .. "|r" or "|cffd8c98a" .. c.label .. "|r")
        end
        for i = 1, T.n do
            local r, x = T.rows[i], list[from + i]
            local ok, err = pcall(T.fillRow, r, x)                           -- 197: one bad row never leaves the rest unfilled
            if not ok then r.x = nil; r:SetShown(false); if not T.warned then T.warned = true; print("|cffff7060Market Trader:|r a row couldn't be drawn: " .. tostring(err)) end end
        end
    end
    function T.fillRow(r, x)
        r.x = x; r:SetShown(x ~= nil)
        r.state = x and o.state and o.state(x) or nil
        if x and o.selected then r.state = o.selected(x) and "sel" or r.state end
        r.paint()
        local head = x and o.heading and o.heading(x)
        if x and T.xs[1] then                                                   -- a heading row spans the whole line
            local f = r.cells[1]; f:ClearAllPoints(); f:SetPoint("TOPLEFT", T.xs[1][1] - T.x0, -1 * (T.t or 1))
            f:SetSize(head and T.w - (T.side or 0) - (T.xs[1][1] - T.x0) - 4 or T.xs[1][2], (ROW - 2) * (T.t or 1))
        end
        if head then
            for k, f in ipairs(r.cells) do f:SetShown(k == 1) end
            r.cells[1]:SetText(tostring(head))
            if r.box then r.box:Hide() end
        elseif x then
            for k, c in ipairs(cols) do r.cells[k]:SetShown(T.shown[k] and (k ~= boxCol or cols[k].plain) or false) end
            for k, c in ipairs(cols) do if T.shown[k] then r.cells[k]:SetText(c.get(x) or "") end end
            if r.box then
                local n = o.box(x)
                r.box:SetShown(n ~= nil and (not boxCol or T.shown[boxCol]) or false)
                if boxCol and cols[boxCol].plain then                                    -- no box: the number as text
                    r.cells[boxCol]:SetShown(n == nil and T.shown[boxCol] or false); r.cells[boxCol]:SetText(n == nil and cols[boxCol].plain(x) or "")
                end
                if n and not r.box:HasFocus() then r.box:SetText(tostring(n)) end
            end
        end
        if x then
            for k, b in ipairs(o.buttons or {}) do
                local show = not b.show or b.show(x)
                r.buttons[k]:SetShown(show and true or false)
                if show then
                    local look = b.look and b.look(x)
                    local label = type(b.label) == "function" and b.label(x) or b.label
                    r.buttons[k]:SetText(look == "dim" and "|cff808080" .. label .. "|r" or label)
                    r.buttons[k].face:SetColorTexture(unpack(look == "dim" and { .13, .13, .14, .95 } or look == "warn" and { .58, .32, .06, .95 } or { .24, .25, .27, .95 }))
                    r.buttons[k].look = look
                end
            end
        end

    end
    T.tip = o.tip
    -- 115: a table's guide lines go with it, so another view's lines never show through.
    function T.hide() for _, h in ipairs(T.head) do h:Hide() end; T.line:Hide(); if T.boxHead then T.boxHead:Hide() end; for _, r in ipairs(T.rows) do r:Hide() end; for _, g in pairs(T.guides) do g:Hide() end end
    function T.show() T.line:Show(); if T.boxHead then T.boxHead:Show() end end
    return T
end
