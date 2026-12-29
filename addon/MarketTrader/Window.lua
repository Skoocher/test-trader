-- The windows themselves: size, transparency, text size, snapping to an edge, and collapsing to a small tab.
local _, ns = ...
local SNAP = 30
local DEFAULT = { mailDock = true, text = 100, back = 90, away = 100, lock = false, snap = true, fit = true, mine = true, recipes = "known", combat = false, tips = true, herbs = true, veins = true, beasts = true, icon = true, iconLock = false, chat = true, chime = true, below = false, sure = 90, soldChat = true, soldSound = true, soldIcon = true, fullTips = false, behind = false }
local SHAPE = { main = { w = 640, h = 540, minW = 340, minH = 390, x = 0, label = "MT", title = "Market Trader" },
                mail = { w = 360, h = 560, minW = 340, minH = 400, x = 300, label = "Mail", title = "Mail panel", dock = "MAIL" } }
local ORDER, W, Font, hidden = { "main", "mail" }, {}, {}, false
ns.Font, ns.Shape = Font, SHAPE

-- Settings are shared by all characters and saved with the addon's other data.
function ns.SetupUI()
    local ui = type(ns.DB.ui) == "table" and ns.DB.ui or {}
    ns.DB.ui = ui
    if ui.gather == false then ui.herbs, ui.veins, ui.beasts = false, false, false end              -- 1.12.0 had one tick for all three
    ui.gather = nil
    for k, v in pairs(DEFAULT) do if type(ui[k]) ~= type(v) then ui[k] = v end end
    for k, d in pairs(SHAPE) do
        if type(ui[k]) ~= "table" then ui[k] = { scale = 100, dock = d.dock } end
        ui[k].scale = tonumber(ui[k].scale) or 100
        W[k] = W[k] or { key = k }
    end
end
-- Tooltips: the first few lines, and the rest while Shift is held (or always, if you ticked that in Settings).
-- Lines are text, or { text, r, g, b } for a coloured one; empty lines are skipped.
ns.TIP_SHORT = 3
local hover
-- 134: with an item, the game's own tooltip for it comes first, and the addon's lines go underneath. Holding Ctrl over
-- something crafted shows the recipe (pattern, formula) that teaches it instead.
-- 150. Where our tooltips go: beside the Market Trader window (the default, so they never cover its menus), beside the
-- cursor, or a fixed spot you place. With "Only while Alt is held" nothing shows until Alt is down.
local function topOf(f)
    local top = f
    while top and top.GetParent and top:GetParent() and top:GetParent() ~= UIParent do top = top:GetParent() end
    return top or f
end
local function overlaps(a, l, r)
    return a and a.IsShown and a:IsShown() and a.GetLeft and a:GetLeft() and l < (a:GetRight() or 0) and r > a:GetLeft()
end
local function place(owner)
    local where = ns.DB.ui.tipAt or "window"
    if where == "cursor" then return end
    GameTooltip:ClearAllPoints()
    if where == "fixed" and type(ns.DB.ui.tipXY) == "table" then
        GameTooltip:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", ns.DB.ui.tipXY[1], ns.DB.ui.tipXY[2]); return
    end
    local win = topOf(owner)
    -- 178: everything in the screen's own units (the window can be scaled), and never off the screen
    local function k(f) return (f.GetEffectiveScale and f:GetEffectiveScale() or 1) / (UIParent.GetEffectiveScale and UIParent:GetEffectiveScale() or 1) end
    local tw, sw = (GameTooltip:GetWidth() or 300) * k(GameTooltip), UIParent:GetWidth() or 1920
    local wl, wr = (win:GetLeft() or 0) * k(win), (win:GetRight() or 0) * k(win)
    local ah = AuctionHouseFrame or AuctionFrame
    local function ahOver(l, r) if not ah then return false end; local a = k(ah); return overlaps(ah, l / a, r / a) end
    local right = wr + 4 + tw <= sw and not ahOver(wr, wr + 4 + tw)
    local left = wl - 4 - tw >= 0 and not ahOver(wl - 4 - tw, wl)
    if not right and not left then right = wr + 4 + tw <= sw; left = not right and wl - 4 - tw >= 0 end      -- over the auction house rather than off the screen
    local dy = math.min(0, (owner:GetTop() or 0) - (win:GetTop() or 0))
    if GameTooltip.SetClampedToScreen then GameTooltip:SetClampedToScreen(true) end
    if right or not left then GameTooltip:SetPoint("TOPLEFT", win, "TOPRIGHT", 4, dy) else GameTooltip:SetPoint("TOPRIGHT", win, "TOPLEFT", -4, dy) end
end
function ns.ShowTip(owner, anchor, title, lines, item)
    hover = { owner, anchor, title, lines, item }
    if ns.MenuShown and ns.MenuShown() then return end                           -- an open menu is never covered
    if ns.DB.ui.tipAlt and not (IsAltKeyDown and IsAltKeyDown()) then GameTooltip:Hide(); return end
    local where = ns.DB.ui.tipAt or "window"
    GameTooltip:SetOwner(owner, where == "cursor" and (anchor or "ANCHOR_CURSOR") or "ANCHOR_NONE")
    local id = tonumber(item)
    if id and id > 0 and IsControlKeyDown and IsControlKeyDown() and ns.RecipeItems then id = ns.RecipeItems(id)[1] or id end
    local shown = false
    if id and id > 0 and GameTooltip.SetItemByID then shown = pcall(GameTooltip.SetItemByID, GameTooltip, id) end
    if shown and GameTooltip.NumLines and GameTooltip:NumLines() > 0 then
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine("|cffd8c98aMarket Trader|r" .. (title and title ~= "" and ": " .. title or ""), 1, 1, 1, true)
    else GameTooltip:SetText(title) end
    local full = ns.DB.ui.fullTips or (IsShiftKeyDown and IsShiftKeyDown())
    local n, more = 0, 0
    for _, l in ipairs(lines or {}) do
        local words, r, g, b = l, 1, 1, 1
        if type(l) == "table" then words, r, g, b = l[1], l[2] or 1, l[3] or 1, l[4] or 1 end
        if words and words ~= "" then
            n = n + 1
            if full or n <= ns.TIP_SHORT then GameTooltip:AddLine(words, r, g, b, true) else more = more + 1 end
        end
    end
    if more > 0 then GameTooltip:AddLine(("Hold Shift for %d more line%s."):format(more, more == 1 and "" or "s"), .55, .55, .55) end
    GameTooltip:Show()
    pcall(place, owner)
end
-- Pressing or letting go of Shift (or Alt, when tooltips wait for it) over something of ours redraws its tooltip.
function ns.TipShift()
    if not hover then return end
    local owner = hover[1]
    local over = owner and owner.IsMouseOver and owner:IsMouseOver() and owner:IsVisible()
    if GameTooltip:IsShown() and GameTooltip:GetOwner() == owner or (ns.DB.ui.tipAlt and over) then ns.ShowTip(unpack(hover)) else hover = nil end
end
-- Shows a box you drag to where tooltips should open (Settings > Tooltips > Fixed spot).
local mover
function ns.MoveTip()
    if not mover then
        mover = CreateFrame("Frame", nil, UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
        mover:SetSize(260, 70); mover:SetFrameStrata("TOOLTIP"); mover:SetMovable(true); mover:EnableMouse(true); mover:RegisterForDrag("LeftButton"); mover:SetClampedToScreen(true)
        mover.back = mover:CreateTexture(nil, "BACKGROUND"); mover.back:SetAllPoints(); mover.back:SetColorTexture(.1, .25, .4, .85)
        mover.text = mover:CreateFontString(nil, "OVERLAY", "GameFontHighlight"); mover.text:SetPoint("TOPLEFT", 8, -8); mover.text:SetPoint("BOTTOMRIGHT", -8, 26)
        mover.text:SetText("Market Trader tooltips open here.\nDrag me where you want them.")
        mover.done = ns.Button(mover, "Done", function() mover:Hide() end); mover.done:SetSize(60, 18); mover.done:SetPoint("BOTTOMRIGHT", -6, 6)
        mover:SetScript("OnDragStart", function() mover:StartMoving() end)
        mover:SetScript("OnDragStop", function()
            mover:StopMovingOrSizing()
            ns.DB.ui.tipXY = { math.floor(mover:GetLeft() or 0), math.floor(mover:GetBottom() or 0) }; ns.DB.ui.tipAt = "fixed"
            if ns.Refresh then ns.Refresh() end
        end)
    end
    local xy = type(ns.DB.ui.tipXY) == "table" and ns.DB.ui.tipXY or { 400, 300 }
    ns.DB.ui.tipXY, ns.DB.ui.tipAt = xy, "fixed"
    mover:ClearAllPoints(); mover:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", xy[1], xy[2]); mover:Show()
end

function ns.Chime() if ns.DB.ui.chime and PlaySound then pcall(PlaySound, SOUNDKIT and SOUNDKIT.IG_QUEST_LIST_COMPLETE or 878) end end
function ns.Say(msg) if ns.DB.ui.chat then print("|cff8fd0aeMarket Trader|r: " .. msg) end end
local function set(w) return ns.DB.ui[w.key] end
function ns.TextScale() return ns.DB.ui.text / 100 end

-- Our own copies of the game's fonts, so changing the text size only changes this addon.
local BASE = { title = "GameFontNormal", big = "GameFontNormalLarge", body = "GameFontHighlight", small = "GameFontHighlightSmall", dim = "GameFontDisableSmall", chat = "ChatFontSmall" }
local function fonts()
    local t = ns.TextScale()
    for k, name in pairs(BASE) do
        local base = _G[name]
        Font[k] = Font[k] or CreateFont("MarketTraderFont" .. k)
        Font[k]:CopyFontObject(base)
        local file, size, flags = base:GetFont()
        if t ~= 1 and file then Font[k]:SetFont(file, math.max(6, math.floor(size * t + .5)), flags) end
    end
end

-- The window theme follows the logged-in character's class colour. Button faces and the title bar are dark shades of it,
-- so white text stays easy to read; without a class colour it keeps the original green.
local CLASS = { WARRIOR = { .78, .61, .43 }, PALADIN = { .96, .55, .73 }, HUNTER = { .67, .83, .45 }, ROGUE = { 1, .96, .41 }, PRIEST = { 1, 1, 1 },
    SHAMAN = { 0, .44, .87 }, MAGE = { .25, .78, .92 }, WARLOCK = { .53, .53, .93 }, DRUID = { 1, .49, .04 }, DEATHKNIGHT = { .77, .12, .23 } }
local accent
local function classColour()
    local file = UnitClass and select(2, UnitClass("player"))
    if not file then return end
    local c = C_ClassColor and C_ClassColor.GetClassColor and C_ClassColor.GetClassColor(file)
    if c and c.r then return { c.r, c.g, c.b } end
    c = RAID_CLASS_COLORS and RAID_CLASS_COLORS[file]
    if c and c.r then return { c.r, c.g, c.b } end
    return CLASS[file]
end
function ns.Accent()
    if accent == nil then accent = classColour() or false end
    return accent or nil
end
-- r, g, b, a for each part of the theme.
function ns.Face()                                                        -- a chosen button
    local c = ns.Accent()
    if not c then return .16, .40, .31, .95 end
    return c[1] * .42, c[2] * .42, c[3] * .42, .95
end
function ns.Bar()
    local c = ns.Accent()
    if not c then return .12, .13, .15, 1 end
    return .09 + c[1] * .12, .09 + c[2] * .12, .09 + c[3] * .12, 1
end
function ns.Edge()
    local c = ns.Accent()
    if not c then return .35, .36, .39, 1 end
    return .2 + c[1] * .4, .2 + c[2] * .4, .2 + c[3] * .4, 1
end
function ns.Thumb()
    local c = ns.Accent()
    if not c then return .56, .82, .68, .8 end
    return .25 + c[1] * .6, .25 + c[2] * .6, .25 + c[3] * .6, .8
end
-- On login: the character may differ from the one the windows were made for.
function ns.ApplyTheme()
    accent = nil
    for _, w in pairs(W) do
        local f = w.frame
        if f then
            f.bar:SetColorTexture(ns.Bar())
            for _, e in ipairs(f.edge) do e:SetColorTexture(ns.Edge()) end
            if f.fresh then f.fresh.face:SetColorTexture(ns.Face()) end
        end
    end
    for _, t in ipairs(ns.thumbs or {}) do t:SetColorTexture(ns.Thumb()) end
    if ns.Refresh then pcall(ns.Refresh) end
end

local function fill(f, layer, r, g, b, a)
    local t = f:CreateTexture(nil, layer)
    t:SetColorTexture(r, g, b, a or 1)
    return t
end
function ns.Text(parent, font)
    local t = parent:CreateFontString(nil, "OVERLAY")
    t:SetFontObject(Font[font]); t:SetJustifyH("LEFT"); t:SetJustifyV("TOP")
    return t
end
function ns.Button(parent, label, click)
    local b = CreateFrame("Button", nil, parent)
    b.face = fill(b, "BACKGROUND", .24, .25, .27, .95); b.face:SetAllPoints()
    b:SetHighlightTexture("Interface\\Buttons\\WHITE8X8"); b:GetHighlightTexture():SetVertexColor(1, 1, 1, .12)
    b:SetNormalFontObject(Font.small); b:SetHighlightFontObject(Font.small); b:SetDisabledFontObject(Font.dim)
    b:SetText(label); b:SetScript("OnClick", click)
    return b
end

---------------------------------------------------------------------------------------------------
-- Where a window sits: free, on the left or right of the screen, or beside the auction house.

local function auctionHouse()
    local f = AuctionHouseFrame
    return ns.atAuctionHouse and f and f:IsShown() and f or nil
end
-- The game window a panel sits beside: the auction house for the Sell page, the mailbox for the Mail panel.
local function host(kind)
    if kind == "AH" then return auctionHouse() end
    if kind == "MAIL" then local f = MailFrame; return ns.atMail and f and f:IsShown() and f or nil end
end
local function docked(s) return s.dock == "AH" or s.dock == "MAIL" end
local function within(v, lo, hi) return math.max(lo, math.min(v, math.max(lo, hi))) end

local function place(w)
    local f, s, d, t = w.frame, set(w), SHAPE[w.key], ns.TextScale()
    local k, high, wide, ah = s.scale / 100, UIParent:GetHeight(), UIParent:GetWidth(), docked(s) and host(s.dock)
    local onAH = w.key == "main" and ns.mainOnAH and auctionHouse()                -- 119: beside the auction house while it's open
    if onAH then ah = onAH end
    local minW, minH = d.minW * math.max(1, t), d.minH * math.max(1, t)
    f:SetScale(k)
    f:SetResizeBounds(minW, minH, math.max(minW, wide / k), math.max(minH, high / k))
    f:SetSize(within(s.w or d.w, minW, wide / k), within(s.h or d.h, minH, high / k))
    f:ClearAllPoints()
    -- 207: a free window can go mostly off the screen; a strip of its title bar always stays on it to pull it back
    local KEEP = 80
    local free = not onAH and not ah and not s.dock
    local y = s.y and (free and within(s.y, 30, high) or within(s.y, math.min(high, f:GetHeight() * k), high)) / k
    local fw, fh = f:GetWidth(), f:GetHeight()
    if f.SetClampRectInsets then
        if free then f:SetClampRectInsets(math.max(0, fw - KEEP), -math.max(0, fw - KEEP), 0, math.max(0, fh - 30)) else f:SetClampRectInsets(0, 0, 0, 0) end
    end
    if onAH and ah.GetHeight and ah:GetHeight() then                          -- the auction house's full height, and room for the queue and the item
        local hh = ah:GetHeight() * (ah:GetEffectiveScale() / f:GetEffectiveScale())
        if hh and hh > 0 then f:SetHeight(math.max(minH, hh)) end
        f:SetWidth(math.max(f:GetWidth(), math.min(760, wide / k)))
    end
    if onAH then f:SetPoint("TOPLEFT", ah, "TOPRIGHT", 4, 0)
    elseif ah and s.side == "LEFT" then f:SetPoint("TOPRIGHT", ah, "TOPLEFT", -4, 0)
    elseif ah then f:SetPoint("TOPLEFT", ah, "TOPRIGHT", 4, 0)
    elseif s.dock == "LEFT" and y then f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", 0, y)
    elseif s.dock == "RIGHT" and y then f:SetPoint("TOPRIGHT", UIParent, "BOTTOMRIGHT", 0, y)
    elseif s.x and y then f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", within(s.x, -(f:GetWidth() * k - KEEP), wide - KEEP) / k, y)
    elseif w.key ~= "main" and ns.IsOpen("main") then f:SetPoint("TOPLEFT", W.main.frame, "TOPRIGHT", 4, 0)
    else f:SetPoint("CENTER", UIParent, "CENTER", d.x / k, 0) end
    -- The grip sits on the free side, so a window on the right grows to the left.
    w.leftGrip = s.dock == "RIGHT" or (ah and s.side == "LEFT") or false
    f.grip:ClearAllPoints(); f.grip:SetPoint(w.leftGrip and "BOTTOMLEFT" or "BOTTOMRIGHT", w.leftGrip and 2 or -2, 2)
    f.grip:GetNormalTexture():SetTexCoord(w.leftGrip and 1 or 0, w.leftGrip and 0 or 1, 0, 1)
    f.grip:SetShown(not ns.DB.ui.lock)
end

local function dropped(w)
    local f, s = w.frame, set(w)
    if not w.moving then return end
    w.moving = false; f:StopMovingOrSizing()
    if w.key == "main" then ns.mainOnAH = nil end                                    -- moved by hand: it stays where you put it
    local k = s.scale / 100
    local l, t = (f:GetLeft() or 0) * k, (f:GetTop() or 0) * k
    local r, b = l + f:GetWidth() * k, t - f:GetHeight() * k
    s.x, s.y, s.dock, s.side, s.tab = l, t, nil, nil, nil
    if ns.DB.ui.snap then
        local kind = SHAPE[w.key].dock
        local ah = host(kind)
        if ah and ah:GetLeft() then
            local a = ah:GetEffectiveScale() / UIParent:GetEffectiveScale()
            if b < ah:GetTop() * a and t > ah:GetBottom() * a then
                if math.abs(l - ah:GetRight() * a) < SNAP then s.dock, s.side = kind, "RIGHT"
                elseif math.abs(r - ah:GetLeft() * a) < SNAP then s.dock, s.side = kind, "LEFT" end
            end
        end
        if not s.dock then s.dock = l < SNAP and "LEFT" or UIParent:GetWidth() - r < SNAP and "RIGHT" or nil end
    end
    place(w)
end

local function sized(w)
    if not w.sizing then return end
    local f, s = w.frame, set(w)
    w.sizing = false; f:StopMovingOrSizing()
    local onAH = w.key == "main" and ns.mainOnAH                                    -- beside the auction house: only the width is kept
    s.w = f:GetWidth()
    if not onAH then s.h = f:GetHeight() end
    if not docked(s) and not onAH then s.x, s.y = (f:GetLeft() or 0) * s.scale / 100, (f:GetTop() or 0) * s.scale / 100 end
    place(w); w.layout(f); ns.Refresh()
end

function ns.Window(key, name, layout)
    if not Font.title then fonts() end
    local w, f = W[key], CreateFrame("Frame", name, UIParent)
    w.frame, w.layout = f, layout
    f:Hide()
    f:SetFrameStrata("MEDIUM"); w.layer = "MEDIUM"; f:SetToplevel(true); f:SetClampedToScreen(true); f:SetMovable(true); f:SetResizable(true); f:SetDontSavePosition(true)
    f:EnableMouse(true); f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function() if not ns.DB.ui.lock then w.moving = true; f:StartMoving() end end)
    f:SetScript("OnDragStop", function() dropped(w) end)
    f:SetScript("OnHide", function() dropped(w); sized(w); ns.CloseMenu() end)
    UISpecialFrames[#UISpecialFrames + 1] = name                                    -- Escape closes it
    f.back, f.bar = fill(f, "BACKGROUND", .055, .06, .07), fill(f, "BORDER", ns.Bar())
    f.back:SetAllPoints(); f.bar:SetPoint("TOPLEFT"); f.bar:SetPoint("TOPRIGHT")
    f.edge = {}
    for i, p in ipairs({ { "TOPLEFT", "TOPRIGHT" }, { "BOTTOMLEFT", "BOTTOMRIGHT" }, { "TOPLEFT", "BOTTOMLEFT" }, { "TOPRIGHT", "BOTTOMRIGHT" } }) do
        local e = fill(f, "ARTWORK", ns.Edge())
        e:SetPoint(p[1]); e:SetPoint(p[2]); if i < 3 then e:SetHeight(1) else e:SetWidth(1) end
        f.edge[i] = e
    end
    f.title = ns.Text(f, "small"); f.title:SetWordWrap(false)
    f.close = ns.Button(f, "x", function() ns.Close(key) end)
    f.fold = ns.Button(f, "-", function() ns.Collapse(key) end)
    f.scan = ns.Button(f, "Scan", function() ns.Scan() end)
    f.backBtn = ns.Button(f, "Back", function() w.sentBack = true; ns.Layer(key) end)
    f.backBtn:SetScript("OnEnter", function() ns.ShowTip(f.backBtn, "ANCHOR_BOTTOM", "Send to the back", { "Puts this window behind the game's own windows. Click anywhere on it to bring it forward again." }) end)
    f.backBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)
    f:SetScript("OnMouseDown", function() ns.Raise(key) end)
    f.fresh = ns.Button(f, "New prices", function() ns.LoadPrices() end); f.fresh.face:SetColorTexture(ns.Face()); f.fresh:Hide()
    f.fresh:SetScript("OnEnter", ns.NewPricesTip); f.fresh:SetScript("OnLeave", function() GameTooltip:Hide() end)
    f.grip = CreateFrame("Button", nil, f); f.grip:SetSize(16, 16); f.grip:SetFrameLevel(f:GetFrameLevel() + 20)
    f.grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
    f.grip:SetScript("OnMouseDown", function() if not ns.DB.ui.lock then w.sizing = true; f:StartSizing(w.leftGrip and "BOTTOMLEFT" or "BOTTOMRIGHT") end end)
    f.grip:SetScript("OnMouseUp", function() sized(w) end)
    f:SetScript("OnSizeChanged", function() w.dirty = true end)
    f:SetScript("OnUpdate", function(_, passed)
        w.clock = (w.clock or 0) + passed
        if w.clock < .05 then return end
        w.clock = 0
        -- 131: any change of size (your dragging, or docking beside the auction house) lays the window out again,
        -- so tables get as many rows as now fit.
        if w.dirty then w.dirty = false; if f:IsShown() then w.layout(f); ns.Refresh() end end
        local away = ns.DB.ui.away / 100                                             -- fade while the mouse is elsewhere
        local goal = (away >= 1 or w.moving or w.sizing or f:IsMouseOver() or w.busy and w.busy()) and 1 or away
        local a = f:GetAlpha()
        if math.abs(a - goal) > .01 then f:SetAlpha(a < goal and math.min(goal, a + .2) or math.max(goal, a - .1)) end
    end)
    return f, w
end

local function dress(w)
    local f, t, back = w.frame, ns.TextScale(), ns.DB.ui.back / 100
    f.back:SetAlpha(back); f.bar:SetAlpha(back)
    for _, e in ipairs(f.edge) do e:SetAlpha(math.max(.15, back)) end
    f.barHeight = math.floor(8 + 16 * t + .5)
    local b = f.barHeight - 6
    f.bar:SetHeight(f.barHeight)
    f.close:ClearAllPoints(); f.close:SetSize(b, b); f.close:SetPoint("TOPRIGHT", -3, -3)
    f.fold:ClearAllPoints(); f.fold:SetSize(b, b); f.fold:SetPoint("TOPRIGHT", -6 - b, -3)
    f.title:ClearAllPoints(); f.title:SetPoint("LEFT", f.bar, "LEFT", 8, 0); f.title:SetPoint("RIGHT", f.fresh:IsShown() and f.fresh or f.scan, "LEFT", -6, 0)
    f.backBtn:ClearAllPoints(); f.backBtn:SetSize(38 * t, b); f.backBtn:SetPoint("TOPRIGHT", -9 - 2 * b, -3)
    f.scan:ClearAllPoints(); f.scan:SetSize(44 * t, b); f.scan:SetPoint("TOPRIGHT", -13 - 2 * b - 38 * t, -3)
    f.fresh:ClearAllPoints(); f.fresh:SetSize(72 * t, b); f.fresh:SetPoint("RIGHT", f.scan, "LEFT", -4, 0)
end
function ns.FreshButtons()
    local new = ns.NewPrices()
    for _, key in ipairs(ORDER) do
        local f = W[key].frame
        if f and (f.fresh:IsShown() and true or false) ~= new then f.fresh:SetShown(new); dress(W[key]) end
    end
end

-- The Scan buttons: grey away from the auction house, and Stop while one is running.
function ns.ScanButtons()
    for _, key in ipairs(ORDER) do
        local f = W[key].frame
        if f then
            f.scan:SetText(ns.Scanning() and "Stop" or "Scan"); f.scan:SetEnabled(ns.atAuctionHouse and true or false)
            if ns.scanText then f.title:SetText(ns.scanText) elseif f.plainTitle then f.title:SetText(f.plainTitle) end
        end
    end
end
function ns.Title(f, text) f.plainTitle = text; if not ns.scanText then f.title:SetText(text) end end

-- A drop-down list. options = { { text, value }, ... }
local menu
-- multi (129): current is a set { [value] = true }; a click ticks or unticks and the menu stays open (a click elsewhere closes it).
local TICK = "|TInterface\\Buttons\\UI-CheckBox-Check:0|t "
function ns.MenuShown() return menu ~= nil and menu:IsShown() end
function ns.Menu(anchor, options, current, pick, multi)
    if menu and menu:IsShown() then menu:Hide(); return end
    if not menu then
        menu = CreateFrame("Button", nil, anchor)                                     -- covers the screen, so a click elsewhere closes it
        menu.box = CreateFrame("Frame", nil, menu); menu.rows = {}
        menu.back = fill(menu.box, "BACKGROUND", .09, .10, .11, .98); menu.back:SetAllPoints()
        menu:SetScript("OnClick", function() menu:Hide() end)
    end
    local t = ns.TextScale()
    menu:SetParent(anchor); menu:ClearAllPoints(); menu:SetPoint("TOPLEFT", UIParent, "TOPLEFT"); menu:SetPoint("BOTTOMRIGHT", UIParent, "BOTTOMRIGHT")
    menu:SetFrameStrata("TOOLTIP"); menu.box:SetFrameStrata("TOOLTIP"); menu.box:SetFrameLevel(menu:GetFrameLevel() + 5)      -- 150: above tooltips
    GameTooltip:Hide()
    for i, o in ipairs(options) do
        local b = menu.rows[i]
        if not b then b = ns.Button(menu.box, "", function(x) if not menu.multi then menu:Hide() end; menu.pick(x.value); if menu.multi then menu.paint() end end); menu.rows[i] = b end
        b.value, b.words = o[2], o[1]
        b:Show()
    end
    for i = #options + 1, #menu.rows do menu.rows[i]:Hide() end
    menu.pick, menu.multi, menu.current = pick, multi, current
    -- 195: as wide as the longest option (170 at least), left-aligned, and on the screen
    local wide = 170 * t
    for i = 1, #options do
        local b = menu.rows[i]
        b:SetText(b.words)
        local fs = b.GetFontString and b:GetFontString()
        if fs and fs.GetStringWidth then wide = math.max(wide, (fs:GetStringWidth() or 0) + 24 + (multi and 16 or 0)) end
    end
    local sw = UIParent.GetWidth and UIParent:GetWidth() or 1920
    wide = math.min(wide, sw - 20)
    menu.box:ClearAllPoints()
    local left = (anchor.GetLeft and anchor:GetLeft() or 0) * ((anchor.GetEffectiveScale and anchor:GetEffectiveScale() or 1) / (UIParent.GetEffectiveScale and UIParent:GetEffectiveScale() or 1))
    if left + wide > sw then menu.box:SetPoint("TOPRIGHT", anchor, "BOTTOMRIGHT", 0, -2) else menu.box:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -2) end
    menu.box:SetSize(wide, #options * 22 * t + 6)
    if menu.box.SetClampedToScreen then menu.box:SetClampedToScreen(true) end
    for i = 1, #options do
        local b = menu.rows[i]
        b:ClearAllPoints(); b:SetPoint("TOPLEFT", 3, -3 - (i - 1) * 22 * t); b:SetSize(wide - 6, 21 * t)
    end
    function menu.paint()
        for i = 1, #options do
            local b = menu.rows[i]
            local on
            if menu.multi then local set = type(menu.current) == "function" and menu.current() or menu.current or {}; on = b.value == nil and not next(set) or b.value ~= nil and set[b.value] else on = b.value == menu.current end
            b:SetText((menu.multi and b.value ~= nil and on and TICK or "") .. b.words)
            local fs = b.GetFontString and b:GetFontString()
            if fs then fs:ClearAllPoints(); fs:SetPoint("LEFT", b, "LEFT", 8, 0); if fs.SetJustifyH then fs:SetJustifyH("LEFT") end end
            if on then b.face:SetColorTexture(ns.Face()) else b.face:SetColorTexture(.16, .17, .19, .95) end
        end
    end
    menu.paint(); menu:Show()
end
function ns.CloseMenu() if menu then menu:Hide() end end
function ns.MenuBox() return menu and menu.box end

---------------------------------------------------------------------------------------------------
-- The small tab a collapsed window leaves at the edge of the screen, or on the auction house.

local function makeTab(w)
    local b = ns.Button(UIParent, "", function() ns.Open(w.key) end)
    w.tab = b
    b:SetFrameStrata("HIGH"); b:SetClampedToScreen(true); b:SetMovable(true); b:SetDontSavePosition(true); b:RegisterForDrag("LeftButton"); b:SetAlpha(.55)
    b:SetScript("OnEnter", function()
        b:SetAlpha(1)
        GameTooltip:SetOwner(b, "ANCHOR_CURSOR"); GameTooltip:SetText(SHAPE[w.key].title)
        GameTooltip:AddLine(w.hint and w.hint() or "Click to open. Drag to move.", 1, 1, 1); GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() b:SetAlpha(.55); GameTooltip:Hide() end)
    b:SetScript("OnDragStart", function() if not ns.DB.ui.lock then w.tabMoving = true; b:StartMoving() end end)
    b:SetScript("OnDragStop", function()
        if not w.tabMoving then return end
        w.tabMoving = false; b:StopMovingOrSizing()
        local s, x = set(w), ((b:GetLeft() or 0) + (b:GetRight() or 0)) / 2
        local side = x < UIParent:GetWidth() / 2 and "LEFT" or "RIGHT"
        s.tab = { side = side, y = b:GetTop() or 400 }
        if s.dock == "LEFT" or s.dock == "RIGHT" then s.dock = side end             -- a snapped window follows its tab
        ns.Tabs()
    end)
    b:Hide()
end

function ns.Tabs()
    local used, t = {}, ns.TextScale()
    for _, key in ipairs(ORDER) do
        local w, s, d = W[key], set(W[key]), SHAPE[key]
        local want = s.collapsed and not hidden and (key == "main" or d.dock == "AH" and ns.atAuctionHouse or d.dock == "MAIL" and ns.atMail or w.byHand)
        if want then
            if not Font.title then fonts() end
            if not w.tab then makeTab(w) end
            local b, n, ah = w.tab, w.count and w.count() or 0, docked(s) and not s.tab and host(s.dock)
            b:SetText(d.label .. (n > 0 and " |cffffd100" .. n .. "|r" or ""))
            b:SetSize(math.floor((n > 0 and 52 or 38) * t), math.floor(8 + 12 * t)); b:ClearAllPoints()
            local side = s.tab and s.tab.side or (s.dock == "LEFT" or s.dock == "RIGHT") and s.dock or (s.x or UIParent:GetWidth()) < UIParent:GetWidth() / 2 and "LEFT" or "RIGHT"
            local y = within(s.tab and s.tab.y or s.y or UIParent:GetHeight() * .7, 60, UIParent:GetHeight())
            if ah then
                side = s.dock .. (s.side == "LEFT" and "LEFT" or "RIGHT"); y = -40
                if used[side] then y = used[side] - b:GetHeight() - 4 end
                b:SetPoint(s.side == "LEFT" and "TOPRIGHT" or "TOPLEFT", ah, s.side == "LEFT" and "TOPLEFT" or "TOPRIGHT", 0, y)
            else
                if used[side] and math.abs(used[side] - y) < b:GetHeight() + 4 then y = used[side] - b:GetHeight() - 4 end   -- never on top of each other
                b:SetPoint("TOP" .. side, UIParent, "BOTTOM" .. side, 0, y)
            end
            used[side] = y
        end
        if w.tab then w.tab:SetShown(want and true or false) end
    end
end

---------------------------------------------------------------------------------------------------

-- In front of or behind the game's windows. Behind: sent back with its Back button, or always with "Keep Market Trader
-- behind game windows" ticked, coming forward while you use it (a click on it) until you click somewhere else.
-- 211: normally in the game windows' own layer (MEDIUM), so whichever was clicked or opened last is in front; panels beside
-- the auction house or mailbox stay in front of them.
local function layerOf(w)
    if w.sentBack or ns.DB.ui.behind and not w.raised then return "LOW" end
    local s = set(w)
    if docked(s) or w.key == "main" and ns.mainOnAH then return "HIGH" end
    return "MEDIUM"
end
function ns.Layer(key)
    local w = W[key]
    if not w.frame then return end
    local want = layerOf(w)
    if want ~= w.layer then w.layer = want; w.frame:SetFrameStrata(want) end
    if want ~= "LOW" and w.frame.Raise then w.frame:Raise() end
end
function ns.Raise(key)
    local w = W[key]
    if not w then return end
    w.sentBack, w.raised = nil, true
    ns.Layer(key)
end
-- A click anywhere: windows you aren't clicking on go behind again, if you keep them behind.
function ns.ClickedSomewhere()
    for _, key in ipairs(ORDER) do
        local w = W[key]
        local f = w.frame
        if f and f:IsShown() then
            if f:IsMouseOver() then if w.sentBack or ns.DB.ui.behind then ns.Raise(key) end
            elseif ns.DB.ui.behind and w.raised then w.raised = nil; ns.Layer(key) end
        end
    end
end
function ns.ApplyLayers() for _, key in ipairs(ORDER) do W[key].raised = nil; ns.Layer(key) end end
function ns.LayerOf(key) return W[key] and W[key].layer end

function ns.Open(key)
    local w = W[key]
    if not w.frame then w.build() end
    set(w).collapsed, hidden = nil, false
    w.frame.fresh:SetShown(ns.NewPrices())
    w.raised = true                                                               -- just opened: in front until you click elsewhere
    place(w); dress(w); w.layout(w.frame); w.frame:SetAlpha(1); w.frame:Show(); ns.Layer(key)
    ns.Tabs(); ns.Refresh()
end
function ns.Close(key)
    local w = W[key]
    set(w).collapsed, w.again = nil, nil
    if w.frame then w.frame:Hide() end
    ns.Tabs()
end
function ns.Collapse(key)
    local w = W[key]
    if w.frame then w.frame:Hide() end
    set(w).collapsed = true; w.byHand = not host(SHAPE[key].dock)
    ns.Tabs()
end
function ns.IsOpen(key) local f = W[key] and W[key].frame; return f and f:IsShown() or false end
function ns.IsCollapsed(key) return ns.DB.ui[key].collapsed and true or false end
function ns.Prepared(key, build, count, hint) local w = W[key]; w.build, w.count, w.hint = build, count, hint end

-- Call after any setting changes.
function ns.ApplyUI()
    fonts(); ns.PlaceIcon()
    for _, key in ipairs(ORDER) do
        local w = W[key]
        if w.frame then place(w); dress(w); w.layout(w.frame) end
    end
    ns.Tabs(); ns.Refresh()
end
function ns.ApplyBack() for _, key in ipairs(ORDER) do if W[key].frame then dress(W[key]) end end end
function ns.ResetUI()
    local open = { main = ns.IsCollapsed("main"), mail = ns.IsCollapsed("mail") }
    ns.DB.ui, ns.DB.dock, ns.DB.cols = nil, nil, nil                   -- column widths go back to their defaults too
    ns.SetupUI()
    for key, was in pairs(open) do ns.DB.ui[key].collapsed = was or nil end
    ns.ApplyUI()
end

-- Optional: out of the way in a fight, and back afterwards.
function ns.Combat(fighting)
    if fighting and not ns.DB.ui.combat then return end
    for _, key in ipairs(ORDER) do
        local w = W[key]
        if fighting then w.again = ns.IsOpen(key) or nil; if w.again then w.frame:Hide() end
        elseif w.again then w.again = nil; w.frame:Show() end
    end
    hidden = fighting
    ns.Tabs(); if not fighting then ns.Refresh() end
end

---------------------------------------------------------------------------------------------------
-- 155. Price history in game: the lowest price (bars) and how many were listed (thin bars) every 2 hours for 7 days, or the day's
-- middle price for 4 weeks; the usual price band, today's price, and your own buys and sales from the Ledger marked on it.

local num = ns.num
local B36 = {}
for i = 0, 35 do B36[("0123456789abcdefghijklmnopqrstuvwxyz"):sub(i + 1, i + 1)] = i end
local function unb36(s) if not s or s == "" then return nil end; local n = 0; for k = 1, #s do n = n * 36 + (B36[s:sub(k, k)] or 0) end; return n end
local function list(s) local t, k = {}, 0; for v in (s .. ","):gmatch("([^,]*),") do k = k + 1; t[k] = unb36(v) end; return t, k end
function ns.History(id)
    local raw = MarketTrader_Data.hist and MarketTrader_Data.hist[id]
    if not raw then                                                       -- 212: a BoE piece: its daily cheapest, for 4 weeks
        local b = ns.Boe and ns.Boe(id)
        if not b or #b.line == 0 then return nil end
        local daily = {}
        for k = 1, 28 do daily[k] = b.line[#b.line - 28 + k] end
        return { start = (MarketTrader_Data.ts or ns.now()) - 7 * 86400, price = {}, qty = {}, daily = daily, boe = true }
    end
    local start, p, q, d = raw:match("^(%d+)[|/]([^|/]*)[|/]([^|/]*)[|/]([^|/]*)$")   -- the data file turns | into /
    if not start then return nil end
    local price, qty, daily = list(p), list(q), list(d)
    return { start = tonumber(start), price = price, qty = qty, daily = daily }
end

local hw
local function marks(id, from, to)
    local out = {}
    local ok, all = pcall(ns.LedgerAll)
    for _, r in ipairs(ok and all or {}) do
        if r.id == id and r.at >= from and r.at <= to and (r.kind == "Sale" or r.kind == "Purchase") then out[#out + 1] = r end
    end
    return out
end
function ns.ShowHistory(id, range)
    if not id then return end
    if not hw then
        hw = CreateFrame("Frame", "MarketTraderHistory", UIParent)
        hw:SetSize(520, 260); hw:SetPoint("CENTER"); hw:SetFrameStrata("DIALOG"); hw:SetMovable(true); hw:EnableMouse(true); hw:RegisterForDrag("LeftButton"); hw:SetClampedToScreen(true)
        hw:SetScript("OnDragStart", function() hw:StartMoving() end); hw:SetScript("OnDragStop", function() hw:StopMovingOrSizing() end)
        hw.back = hw:CreateTexture(nil, "BACKGROUND"); hw.back:SetAllPoints(); hw.back:SetColorTexture(.06, .07, .09, .96)
        hw.title = hw:CreateFontString(nil, "OVERLAY", "GameFontNormal"); hw.title:SetPoint("TOPLEFT", 10, -8)
        hw.close = ns.Button(hw, "x", function() hw:Hide() end); hw.close:SetSize(20, 18); hw.close:SetPoint("TOPRIGHT", -6, -6)
        hw.week = ns.Button(hw, "7 days", function() ns.ShowHistory(hw.id, "week") end); hw.week:SetSize(60, 18); hw.week:SetPoint("TOPRIGHT", -94, -6)
        hw.month = ns.Button(hw, "4 weeks", function() ns.ShowHistory(hw.id, "month") end); hw.month:SetSize(64, 18); hw.month:SetPoint("TOPRIGHT", -28, -6)
        hw.plot = CreateFrame("Frame", nil, hw); hw.plot:SetPoint("TOPLEFT", 54, -32); hw.plot:SetPoint("BOTTOMRIGHT", -10, 40)
        hw.bars, hw.qbars, hw.ticks = {}, {}, {}
        hw.band = hw.plot:CreateTexture(nil, "BORDER"); hw.band:SetColorTexture(.2, .5, .35, .18)
        hw.now = hw.plot:CreateTexture(nil, "OVERLAY"); hw.now:SetColorTexture(1, .82, 0, .7)
        hw.top = hw:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"); hw.top:SetPoint("TOPRIGHT", hw.plot, "TOPLEFT", -4, 0)
        hw.low = hw:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"); hw.low:SetPoint("BOTTOMRIGHT", hw.plot, "BOTTOMLEFT", -4, 0)
        hw.note = hw:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall"); hw.note:SetPoint("BOTTOMLEFT", 10, 8); hw.note:SetPoint("BOTTOMRIGHT", -10, 8); hw.note:SetJustifyH("LEFT")
        hw.note:SetWordWrap(true)
        hw.axis = hw:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall"); hw.axis:SetPoint("TOPLEFT", hw.plot, "BOTTOMLEFT", 0, -2); hw.axis:SetPoint("TOPRIGHT", hw.plot, "BOTTOMRIGHT", 0, -2)
    end
    local h, d = ns.History(id), ns.Item(id)
    hw.id, hw.range = id, range or (h and h.boe and "month") or hw.range or "week"            -- 212: BoEs have days, not hours
    hw.title:SetText(ns.GoodName(id) .. " |cffaaaaaaprice history|r")
    hw.week.face:SetColorTexture(unpack(hw.range == "week" and { ns.Face() } or { .24, .25, .27, .95 }))
    hw.month.face:SetColorTexture(unpack(hw.range == "month" and { ns.Face() } or { .24, .25, .27, .95 }))
    for _, t in ipairs(hw.bars) do t:Hide() end; for _, t in ipairs(hw.qbars) do t:Hide() end; for _, t in ipairs(hw.ticks) do t:Hide() end
    hw.band:Hide(); hw.now:Hide()
    if not h then
        hw.top:SetText(""); hw.low:SetText(""); hw.axis:SetText("")
        hw.note:SetText("No history for this item in the price data yet: it's kept for items that sold in the last day. Run Update prices after the next update.")
        hw:Show(); return
    end
    local week = hw.range == "week"
    local vals = week and h.price or h.daily
    local n = week and 84 or 28
    local step = week and 7200 or 86400
    local from = week and h.start or (MarketTrader_Data.ts or ns.now()) - 28 * 86400
    local lo, hi, mostQ = math.huge, 0, 0
    for k = 1, n do local v = vals[k]; if v then lo, hi = math.min(lo, v), math.max(hi, v) end end
    if week then for k = 1, n do mostQ = math.max(mostQ, h.qty[k] or 0) end end
    if hi == 0 then hw.note:SetText("No prices in this range."); hw:Show(); return end
    if d and d.usual > 0 then hi = math.max(hi, d.usual * 1.1); lo = math.min(lo, d.usual * .9) end
    lo = math.max(0, lo * .95); hi = hi * 1.02
    local W, H = hw.plot:GetWidth() or 456, hw.plot:GetHeight() or 188
    if W <= 0 then W = 456 end; if H <= 0 then H = 188 end
    local bw = W / n
    local function y(v) return (v - lo) / math.max(1, hi - lo) * H end
    for k = 1, n do
        local v = vals[k]
        if week and h.qty[k] and mostQ > 0 then
            local q = hw.qbars[k] or hw.plot:CreateTexture(nil, "BORDER"); hw.qbars[k] = q
            q:SetColorTexture(.5, .55, .65, .25); q:ClearAllPoints(); q:SetPoint("BOTTOMLEFT", (k - 1) * bw, 0); q:SetSize(math.max(1, bw - 1), math.max(1, h.qty[k] / mostQ * H * .3)); q:Show()
        end
        if v then
            local b = hw.bars[k] or hw.plot:CreateTexture(nil, "ARTWORK"); hw.bars[k] = b
            b:SetColorTexture(.45, .7, .95, .85); b:ClearAllPoints(); b:SetPoint("BOTTOMLEFT", (k - 1) * bw, math.max(0, y(v) - 2)); b:SetSize(math.max(1, bw - 1), 3); b:Show()
        end
    end
    if d and num(d.usual) > 0 then
        hw.band:ClearAllPoints(); hw.band:SetPoint("BOTTOMLEFT", 0, y(d.usual * .95)); hw.band:SetSize(W, math.max(1, y(d.usual * 1.05) - y(d.usual * .95))); hw.band:Show()
    end
    if d and num(d.min) > 0 then hw.now:ClearAllPoints(); hw.now:SetPoint("BOTTOMLEFT", 0, y(d.min)); hw.now:SetSize(W, 1); hw.now:Show() end
    local m = marks(id, from, from + n * step)
    for k, r in ipairs(m) do
        local t = hw.ticks[k] or hw.plot:CreateTexture(nil, "OVERLAY"); hw.ticks[k] = t
        local sale = r.kind == "Sale"
        t:SetColorTexture(sale and 1 or .4, sale and .82 or .9, sale and 0 or .5, .9)
        local each = r.qty > 0 and num(r.total or 0) / r.qty or 0
        t:ClearAllPoints(); t:SetPoint("BOTTOMLEFT", (r.at - from) / step * bw - 2, each > 0 and math.max(0, math.min(H - 5, y(each) - 2)) or H - 6); t:SetSize(5, 5); t:Show()
    end
    hw.top:SetText(ns.Money(math.floor(hi))); hw.low:SetText(ns.Money(math.floor(lo)))
    hw.axis:SetText(week and "7 days ago                                                                                              now" or "4 weeks ago                                                                                           now")
    local buys, sales = 0, 0; for _, r in ipairs(m) do if r.kind == "Sale" then sales = sales + 1 else buys = buys + 1 end end
    hw.note:SetText(("|cff73b3f2Bars|r: lowest price%s. |cff8fd0aeBand|r: usual price%s. |cffffd100Line|r: today's cheapest. Dots: your |cff66e680buys|r (%d) and |cffffd100sales|r (%d)."):format(
        week and " every 2 hours; faint bars below: how many were listed" or " each day", d and num(d.usual) > 0 and " (" .. ns.Money(d.usual) .. ")" or "", buys, sales))
    hw:Show()
end
