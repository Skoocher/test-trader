-- A table for suggestions: a row each, headings you can click to sort, and the details when you hover over a line.
-- Drag the edge of a heading to make a column wider or narrower; each table remembers its widths. Spare room is shared out,
-- and text too long for its column goes onto a second line.
local _, ns = ...
local GAP, BUTTON, BOX, ROW, HEAD = 6, 56, 46, 28, 26
local function widths(name) if type(ns.DB.cols) ~= "table" then ns.DB.cols = {} end; if not name then return {} end; ns.DB.cols[name] = ns.DB.cols[name] or {}; return ns.DB.cols[name] end
function ns.ResetColumns() ns.DB.cols = {} end

-- cols: { key, label, wide = width at normal text size, keep = lower ones go first when it's narrow, right = numbers, sort = key, get = function(x) }
--       A column with box = true holds the amount box instead of text.
-- o: { tip = function(x) -> title, { lines }, box = function(x) -> amount or nil, typed = function(x, n), buttons = { { label, show, click } },
--      sorted = function() -> sort key, sort = function(key), name = what its widths are saved under }
function ns.Table(parent, cols, o)
    local T = { rows = {}, head = {}, n = 0 }
    for _, c in ipairs(cols) do c.key, c.label = c.key or c[1], c.label or c[2] end
    for _, b in ipairs(o.buttons or {}) do b.label, b.show, b.click = b.label or b[1], b.show or b[2], b.click or b[3] end
    for k, c in ipairs(cols) do
        local h = CreateFrame("Button", nil, parent)
        h.label = ns.Text(h, "small"); h.label:SetPoint("TOPLEFT"); h.label:SetPoint("BOTTOMRIGHT"); h.label:SetJustifyH(c.right and "RIGHT" or "LEFT"); h.label:SetJustifyV("BOTTOM")
        h.label:SetWordWrap(true); h.label:SetMaxLines(2)
        if c.sort then h:SetScript("OnClick", function() o.sort(c.sort) end) end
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
    local boxCol
    for k, c in ipairs(cols) do if c.box then boxCol = k; c.get = c.get or function() return "" end end end
    if o.box and not boxCol then T.boxHead = ns.Text(parent, "small"); T.boxHead:SetWordWrap(false); T.boxHead:SetText("|cffd8c98aHow many|r") end

    local function tip(r)
        if not r.x or not o.tip then return end
        local title, lines = o.tip(r.x)
        ns.ShowTip(r, "ANCHOR_CURSOR", title, lines)
    end
    local function row(i)
        local r = T.rows[i]
        if r then return r end
        r = CreateFrame("Frame", nil, parent); T.rows[i] = r; r:EnableMouse(true)
        r.shade = r:CreateTexture(nil, "BACKGROUND"); r.shade:SetAllPoints(); r.shade:SetColorTexture(1, 1, 1, i % 2 == 0 and .04 or 0)
        r:SetScript("OnEnter", function() r.shade:SetColorTexture(1, 1, 1, .1); tip(r) end)
        r:SetScript("OnLeave", function() r.shade:SetColorTexture(1, 1, 1, i % 2 == 0 and .04 or 0); GameTooltip:Hide() end)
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
            r.buttons[k]:SetScript("OnEnter", function() tip(r) end); r.buttons[k]:SetScript("OnLeave", function() GameTooltip:Hide() end)
        end
        return r
    end

    -- Places it all in the area; returns how many rows fit. Columns that don't fit are left out, lowest keep first.
    local BUTTON = o.button or BUTTON                                        -- some tables have narrower buttons, to fit three
    function T.layout(x, y, w, h, t)
        T.t = t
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
        T.shown = shown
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
        for i = 1, T.n do
            local r = row(i)
            r:ClearAllPoints(); r:SetPoint("TOPLEFT", x, top - (i - 1) * high); r:SetSize(w, high)
            for k, f in ipairs(r.cells) do
                f:SetShown(shown[k] and (k ~= boxCol or cols[k].plain) or false)
                if shown[k] then f:ClearAllPoints(); f:SetPoint("TOPLEFT", xs[k][1] - x, -1 * t); f:SetSize(xs[k][2], (ROW - 2) * t) end
            end
            local at = w
            for k = #r.buttons, 1, -1 do
                local b = r.buttons[k]; b:ClearAllPoints(); b:SetSize(BUTTON * t, 18 * t); b:SetPoint("TOPRIGHT", at - w, -(ROW - 18) / 2 * t); at = at - (BUTTON + 4) * t
            end
            if r.box then
                r.box:ClearAllPoints(); r.box:SetSize(BOX * t, 16 * t)
                if boxCol then r.box:SetPoint("TOPLEFT", (xs[boxCol] and xs[boxCol][1] or x) - x + 4 * t, -(ROW - 16) / 2 * t); if not xs[boxCol] then r.box:Hide() end else r.box:SetPoint("TOPRIGHT", at - w - 2, -(ROW - 16) / 2 * t) end
            end
        end
        for i = T.n + 1, #T.rows do T.rows[i]:Hide() end
        return T.n
    end

    function T.fill(list, from)
        local sorted = o.sorted and o.sorted()
        for k, h in ipairs(T.head) do
            local c = cols[k]
            h.label:SetText(c.sort and c.sort == sorted and "|cffffffff" .. c.label .. "|r" or "|cffd8c98a" .. c.label .. "|r")
        end
        for i = 1, T.n do
            local r, x = T.rows[i], list[from + i]
            r.x = x; r:SetShown(x ~= nil)
            if x then
                for k, c in ipairs(cols) do if T.shown[k] then r.cells[k]:SetText(c.get(x) or "") end end
                if r.box then
                    local n = o.box(x)
                    r.box:SetShown(n ~= nil and (not boxCol or T.shown[boxCol]) or false)
                    if boxCol and cols[boxCol].plain then                                    -- no box: the number as text
                        r.cells[boxCol]:SetShown(n == nil and T.shown[boxCol] or false); r.cells[boxCol]:SetText(n == nil and cols[boxCol].plain(x) or "")
                    end
                    if n and not r.box:HasFocus() then r.box:SetText(tostring(n)) end
                end
                for k, b in ipairs(o.buttons or {}) do
                    local show = not b.show or b.show(x)
                    r.buttons[k]:SetShown(show and true or false)
                    if show then r.buttons[k]:SetText(type(b.label) == "function" and b.label(x) or b.label) end
                end
            end
        end
    end
    T.tip = o.tip
    function T.hide() for _, h in ipairs(T.head) do h:Hide() end; T.line:Hide(); if T.boxHead then T.boxHead:Hide() end; for _, r in ipairs(T.rows) do r:Hide() end end
    function T.show() T.line:Show(); if T.boxHead then T.boxHead:Show() end end
    return T
end
