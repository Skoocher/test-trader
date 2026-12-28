-- A stand-in for the game's windows that works out real positions, so layouts can be tested. Unknown functions raise an error.
SCREEN = { 1365, 768 }
ALL = {}
local M = {}
local X = { LEFT = 0, TOPLEFT = 0, BOTTOMLEFT = 0, RIGHT = 1, TOPRIGHT = 1, BOTTOMRIGHT = 1, TOP = .5, BOTTOM = .5, CENTER = .5 }
local Y = { TOP = 1, TOPLEFT = 1, TOPRIGHT = 1, BOTTOM = 0, BOTTOMLEFT = 0, BOTTOMRIGHT = 0, LEFT = .5, RIGHT = .5, CENTER = .5 }
local meta = { __index = function(t, k) if M[k] then return M[k] end; if type(k) == "string" and k:match("^%u%l") and not k:match("^[A-Z][a-z]+$") then error("no such widget function: " .. k, 2) end end }
local function new(kind, parent, name)
    local o = setmetatable({ kind = kind, parent = parent, points = {}, scale = 1, alpha = 1, vis = true, scripts = {}, kids = {}, level = parent and (parent.level or 0) + 1 or 0, order = #ALL }, meta)
    ALL[#ALL + 1] = o; if parent then parent.kids[#parent.kids + 1] = o end
    if name then _G[name] = o end
    return o
end
function M:GetEffectiveScale() return self.scale * (self.parent and self.parent:GetEffectiveScale() or 1) end
function PLAIN(s) return (tostring(s or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
local plain = PLAIN
function M:fontsize() local f = self.font or self.normal; return f and f.size or 10 end
function WIDE(s, size) local n = 0; for c in s:gmatch(".") do n = n + (c:match("[ilI.,:;'|!]") and .28 or c:match("[mwMW]") and .82 or c:match("%u") and .62 or c == " " and .28 or .52) end; return n * size end
local wide = WIDE
function M:lines(w)
    local size, out = self:fontsize(), {}
    for para in (plain(self.text) .. "\n"):gmatch("(.-)\n") do
        local line = ""
        if w and self.wrap ~= false then for word in para:gmatch("%S+") do
            local try = line == "" and word or line .. " " .. word
            if line ~= "" and wide(try, size) > w then out[#out + 1] = line; line = word else line = try end
        end else line = para end
        out[#out + 1] = line
    end
    local cut = self.wrap == false and w and wide(out[1], size) > w or self.maxlines and #out > self.maxlines
    if self.maxlines then while #out > self.maxlines do out[#out] = nil end end
    return out, cut
end
-- left, right, bottom, top in screen units, following the same rules as the game
local busy = {}
function rect(o)
    if o == UIParent then return 0, SCREEN[1], 0, SCREEN[2] end
    if busy[o] then error("anchors go round in a circle") end
    busy[o] = true
    local s, px, py = o:GetEffectiveScale(), {}, {}
    for _, p in ipairs(o.points) do
        local l, r, b, t = rect(p.rel)
        local x, y = l + (r - l) * X[p.rp] + p.x * s, b + (t - b) * Y[p.rp] + p.y * s
        px[#px + 1], py[#py + 1] = { X[p.p], x }, { Y[p.p], y }
    end
    busy[o] = nil
    if #px == 0 then return nil end
    local function axis(list, size, what)
        local a, z
        for _, v in ipairs(list) do for _, u in ipairs(list) do
            if v[1] == u[1] and math.abs(v[2] - u[2]) > .6 then error(what .. " anchors disagree on " .. (o.kind or "?") .. " " .. plain(o.text)) end
            if v[1] < u[1] then a, z = v, u end
        end end
        if a then
            local len = (z[2] - a[2]) / (z[1] - a[1])
            if what == "vertical" and (a[1] == .5 or z[1] == .5) then error("stretched by a middle anchor: " .. o.kind .. " " .. plain(o.text)) end
            return a[2] - a[1] * len, a[2] - a[1] * len + len
        end
        size = size(); return list[1][2] - list[1][1] * size, list[1][2] - list[1][1] * size + size
    end
    local l, r = axis(px, function() return (o.w or o.kind == "Font" and wide(plain(o.text), o:fontsize()) or 0) * s end, "horizontal")
    local b, t = axis(py, function()
        if o.h and o.h > 0 then return o.h * s end
        return o.kind == "Font" and #o:lines((o.w or #px > 1) and (r - l) / s or nil) * o:fontsize() * 1.2 * s or 0 end, "vertical")
    return l, r, b, t
end
local function own(i) return function(self) local v = { rect(self) }; if not v[1] then return nil end; return v[i] / self:GetEffectiveScale() end end
M.GetLeft, M.GetRight, M.GetBottom, M.GetTop = own(1), own(2), own(3), own(4)
function M:GetWidth() if self == UIParent then return SCREEN[1] end; if #self.points > 1 then local l, r = rect(self); return (r - l) / self:GetEffectiveScale() end return self.w or 0 end
function M:GetHeight() if self == UIParent then return SCREEN[2] end; if #self.points > 1 then local _, _, b, t = rect(self); return (t - b) / self:GetEffectiveScale() end return self.h or 0 end
function M:SetPoint(p, a, b, c, d)
    assert(X[p], "bad point " .. tostring(p))
    local rel, rp, x, y = self.parent, p, 0, 0
    if type(a) == "table" then rel = a; if type(b) == "string" then rp, x, y = b, c or 0, d or 0 else x, y = b or 0, c or 0 end
    elseif type(a) == "number" then x, y = a, b or 0 end
    assert(X[rp], "bad point"); assert(x == x and y == y)
    for i = #self.points, 1, -1 do if self.points[i].p == p then table.remove(self.points, i) end end
    self.points[#self.points + 1] = { p = p, rel = rel, rp = rp, x = x, y = y }
end
function M:SetAllPoints() self.points = {}; self:SetPoint("TOPLEFT"); self:SetPoint("BOTTOMRIGHT") end
function M:ClearAllPoints() self.points = {} end
function M:SetSize(w, h) local same = self.w == w and self.h == h; self.w, self.h = w, h; if not same and self.scripts.OnSizeChanged then self.scripts.OnSizeChanged(self, w, h) end end
function M:SetWidth(w) self.w = w end
function M:SetHeight(h) self.h = h end
function M:SetScale(s) assert(s > 0); self.scale = s end
function M:GetScale() return self.scale end
function M:SetAlpha(a) self.alpha = a end
function M:GetAlpha() return self.alpha end
function M:Show() self:SetShown(true) end
function M:Hide() self:SetShown(false) end
function M:SetShown(v) local was = self.vis; self.vis = v and true or false; if was and not self.vis and self.scripts.OnHide then self.scripts.OnHide(self) end end
function M:IsShown() return self.vis end
function M:IsVisible() return self.vis and (not self.parent or self.parent:IsVisible()) end
function M:SetScript(e, f) self.scripts[e] = f end
function M:RegisterEvent(e) FRAME = self end
function M:CreateFontString() return new("Font", self) end
function M:CreateTexture(_, layer) local t = new("Texture", self); t.layer = layer; return t end
function M:SetText(t) if t ~= nil and type(t) ~= "string" and type(t) ~= "number" then error("Usage: SetText(text): text must be a string, got " .. type(t), 2) end; self.text = t; if self.scripts.OnTextChanged then self.scripts.OnTextChanged(self, false) end end      -- like the game: text only
function M:GetText() return self.text end
function M:SetFontObject(f) assert(f, "no font"); self.font = f end
function M:SetNormalFontObject(f) assert(f); self.normal = f end
function M:SetHighlightFontObject(f) assert(f) end
function M:SetDisabledFontObject(f) assert(f); self.off = f end
function M:SetWordWrap(v) self.wrap = v end
function M:SetMaxLines(n) self.maxlines = n end
function M:SetEnabled(v) self.enabled = v and true or false end
function M:IsEnabled() return self.enabled ~= false end
function M:IsMouseOver() return MOUSE == self end
function M:HasFocus() return FOCUS == self end
function M:SetColorTexture(r, g, b, a) self.color = { r, g, b, a } end
function M:SetNormalTexture(f) self.ntex = new("Texture", self); self.ntex:SetAllPoints(); self.ntex.file = f end
function M:GetNormalTexture() return self.ntex end
function M:SetHighlightTexture(f) self.htex = new("Texture", self); self.htex.hover = true; self.htex:SetAllPoints() end
function M:GetHighlightTexture() return self.htex end
function M:SetMinMaxValues(a, b) self.min, self.max = a, b end
function M:SetValue(v) v = math.max(self.min, math.min(self.max, v)); local same = v == self.value; self.value = v; if not same and self.scripts.OnValueChanged then self.scripts.OnValueChanged(self, v) end end
function M:GetValue() return self.value end
function M:GetMinMaxValues() return self.min, self.max end
function M:EnableMouseWheel(on) self.wheel = on end
function M:SetTexture(f) self.file = f end
function M:SetRotation() end
function M:SetParent(p) if self.parent then for i, k in ipairs(self.parent.kids) do if k == self then table.remove(self.parent.kids, i) break end end end self.parent = p; p.kids[#p.kids + 1] = self end
function M:GetParent() return self.parent end
function M:GetFontString() if not self.fs then self.fs = new("Font", self) end; self.fs.text = self.text; return self.fs end
function M:SetChecked(v) self.checked = v and true or false end
function M:GetChecked() return self.checked end
function M:SetScrollChild(c) self.child = c; c.parent = self; c.points = {}; c:SetPoint("TOPLEFT") end
function M:SetResizeBounds(a, b, c, d) assert(a <= c and b <= d, "bad bounds"); self.bounds = { a, b, c, d } end
function M:GetFrameLevel() return self.level end
function M:SetFrameLevel(n) self.level = n end
function M:StartMoving() self.dragging = true end
function M:StartSizing(p) self.sizingFrom = p end
function M:StopMovingOrSizing() self.dragging, self.sizingFrom = nil, nil end
for _, k in ipairs({ "SetJustifyH", "SetJustifyV", "SetFrameStrata", "SetToplevel", "SetClampedToScreen", "SetClampRectInsets", "SetMovable", "SetResizable", "SetDontSavePosition", "EnableMouse", "RegisterForDrag", "RegisterForClicks", "SetVertexColor", "SetTexCoord",
    "SetOrientation", "SetThumbTexture", "SetValueStep", "SetObeyStepOnDrag", "SetHitRectInsets", "SetMultiLine", "SetAutoFocus", "SetMaxLetters", "SetNumeric", "ClearFocus", "SetOwner", "AddLine" }) do M[k] = function() end end
function M:SetAttribute(k, v) self.attr = self.attr or {}; self.attr[k] = v end
function M:GetAttribute(k) return self.attr and self.attr[k] end
UIParent = new("Frame"); UIParent.vis = true
GameTooltip = new("Frame", UIParent, "GameTooltip"); GameTooltip.vis = false
-- Just enough of a tooltip: lines of text, each in its own GameTooltipTextLeftN, and scripts that can be hooked.
do
    local G = GameTooltip
    G.n, G.hooks = 0, {}
    local function line(i) local f = _G["GameTooltipTextLeft" .. i]; if not f then f = { GetText = function(s) return s.text end }; _G["GameTooltipTextLeft" .. i] = f end return f end
    function G:NumLines() return self.n end
    function G:ClearLines() for i = 1, self.n do line(i).text = nil end self.n = 0 end
    function G:AddLine(t) self.n = self.n + 1; line(self.n).text = t end
    function G:AddDoubleLine(a, b) self:AddLine(a .. " | " .. b) end
    function G:SetText(t) self:ClearLines(); self:AddLine(t); self:Show() end
    function G:Show() local was = self.vis; self.vis = true; if not was then for _, f in ipairs(self.hooks.OnShow or {}) do f(self) end end end
    function G:Hide() self.vis = false end
    function G:IsShown() return self.vis end
    function G:GetName() return "GameTooltip" end
    function G:GetOwner() return self.owner end
    function G:HookScript(e, f) self.hooks[e] = self.hooks[e] or {}; table.insert(self.hooks[e], f) end
    function G:Tick(e) for _, f in ipairs(self.hooks.OnUpdate or {}) do f(self, e or 1) end end
    function G:Text() local t = {}; for i = 1, self.n do t[i] = line(i).text end return table.concat(t, "\n") end
end
function CreateFrame(kind, name, parent, template)
    local o = new(kind, parent, name); o.template = template
    return o
end
function CreateFont(name)
    local f = { name = name }
    function f:CopyFontObject(b) self.size, self.color = b.size, b.color end
    function f:GetFont() return "font", self.size, "" end
    function f:SetFont(_, size) self.size = size end
    return f
end
for name, d in pairs({ GameFontNormal = { 12, "#ffd100" }, GameFontNormalLarge = { 16, "#ffd100" }, GameFontHighlight = { 12, "#fff" }, GameFontHighlightSmall = { 10, "#fff" }, GameFontDisableSmall = { 10, "#808080" }, ChatFontSmall = { 12, "#fff" } }) do
    _G[name] = CreateFont(name); _G[name].size, _G[name].color = d[1], d[2]
end
-- Drag a window so its top left corner lands at x, y (screen units, y from the bottom).
function drag(f, x, y)
    f.scripts.OnDragStart(f)
    if f.dragging then f:ClearAllPoints(); f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x / f:GetEffectiveScale(), y / f:GetEffectiveScale()) end
    f.scripts.OnDragStop(f)
end
function tick(f, n) for _ = 1, n or 1 do f.scripts.OnUpdate(f, .06) end end
function find(label) for _, o in ipairs(ALL) do if (o.kind == "Button") and o.text and plain(o.text):find(label, 1, true) == 1 and o:IsVisible() then return o end end error("no visible button: " .. label) end
function click(label) if NS and NS.IsPage and NS.IsPage(label) then NS.OpenTab(label); return true end local b = find(label); assert(b.enabled ~= false, label .. " is off"); b.scripts.OnClick(b); return true end
function M:GetStringHeight() return #self:lines(self.w) * self:fontsize() * 1.2 end
function M:GetTextWidth() local best = 0; for line in (PLAIN(self.text) .. "\n"):gmatch("(.-)\n") do best = math.max(best, WIDE(line, self:fontsize())) end return best end
function M:GetStringWidth() return #(tostring(self.text or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) * 6 end
function M:GetScript(e) return self.scripts and self.scripts[e] end
function IsShiftKeyDown() return SHIFT ~= false end
function M:SetVerticalScroll(v) self.vscroll = v end
function M:GetVerticalScroll() return self.vscroll or 0 end
