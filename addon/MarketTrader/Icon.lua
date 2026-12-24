-- The icon that opens the window, and noticing when newer prices should be in the addon folder.
local _, ns = ...
local num = ns.num
local SIZE, EVERY = 30, 10

---------------------------------------------------------------------------------------------------
-- New prices. The game only reads the price file at login or /reload, and an addon can't look at the file itself, so this goes by
-- the time: Blizzard publishes hourly, and they reach the folder a few minutes later. MarketTrader_Auto is written at the end of
-- Data.lua when Windows does the downloading.

function ns.NewPrices()
    local D, tried = MarketTrader_Data, ns.DB.tried
    if num(D.ts) == 0 or D.demo then return false end
    if ns.now() < D.ts + 3600 + (MarketTrader_Auto and 14 or 10) * 60 then return false end
    return not (type(tried) == "table" and tried.ts == D.ts and ns.now() < num(tried.again))
end
function ns.LoadPrices()
    local D, tried = MarketTrader_Data, type(ns.DB.tried) == "table" and ns.DB.tried or {}
    local n = tried.ts == D.ts and num(tried.n) + 1 or 1
    ns.DB.tried = { ts = D.ts, n = n, again = ns.now() + math.min(30, 5 * n) * 60, open = ns.IsOpen("main") and ns.Tab() or nil }
    ReloadUI()
end
-- After the reload: say what happened, and put the window back.
function ns.AfterReload()
    local tried, D = ns.DB.tried, MarketTrader_Data
    if type(tried) ~= "table" then return end
    local open = tried.open; tried.open = nil
    if num(tried.ts) ~= num(D.ts) then
        ns.DB.tried = nil
        ns.Say("new prices loaded, " .. ns.PriceAge() .. " old.")
    elseif num(tried.again) > ns.now() then
        local mins = math.ceil((tried.again - ns.now()) / 60)
        ns.Say(MarketTrader_Auto and ("no newer prices have arrived yet. I'll offer again in %d minutes."):format(mins)
            or "the prices in the folder haven't changed. Run \"Update prices.bat\" first, or turn on \"Automatic updates.bat\" in the addon folder.")
    end
    if open then ns.OpenTab(open) end
end
function ns.PriceAge()
    local mins = math.max(0, math.floor((ns.now() - (ns.PricesFrom())) / 60))
    return mins < 60 and mins .. " min" or math.floor(mins / 60) .. (mins < 120 and " hour" or " hours")
end
function ns.NewPricesTip(b)
    GameTooltip:SetOwner(b, "ANCHOR_CURSOR"); GameTooltip:SetText("New prices should be ready")
    if not MarketTrader_Auto then GameTooltip:AddLine("Run \"Update prices.bat\" in the addon folder first. \"Automatic updates.bat\" does this for you.", 1, .82, 0, true) end
    GameTooltip:AddLine("Click to load them. The screen reloads for a few seconds, which closes the auction house window.", 1, 1, 1, true); GameTooltip:Show()
end

---------------------------------------------------------------------------------------------------

local icon
local function tip()
    GameTooltip:SetOwner(icon, "ANCHOR_CURSOR"); GameTooltip:SetText("Market Trader  |cff888888v" .. ns.Version() .. "|r")
    local D, _, under = MarketTrader_Data, ns.Auctions()
    GameTooltip:AddLine(num(D.ts) == 0 and "No prices loaded yet" or "Prices are " .. ns.PriceAge() .. " old", 1, 1, 1)
    if num(under) > 0 then GameTooltip:AddLine(under == 1 and "1 of your auctions is undercut" or under .. " of your auctions are undercut", 1, .69, .38) end
    if ns.NewPrices() then GameTooltip:AddLine("New prices are ready: open the window and press New prices", .56, .82, .68) end
    local ready = ns.ReadyNow()
    if #ready > 0 then GameTooltip:AddLine("Cooldowns ready: " .. table.concat(ready, ", "), 1, .82, 0, true) end
    for _, t in ipairs(ns.soldWaiting or {}) do GameTooltip:AddLine(t, .5, .72, 1, true) end
    local hit = ns.TargetsUnseen()
    if #hit > 0 then GameTooltip:AddLine("Price target reached: " .. table.concat(hit, ", "), 1, .38, .38, true) end
    GameTooltip:AddLine("Click to open or close. Right-click for the Sell panel." .. (ns.DB.ui.iconLock and "" or " Drag to move."), .6, .6, .6)
    GameTooltip:Show()
end
local function make()
    icon = CreateFrame("Button", "MarketTraderIcon", UIParent)
    icon:SetSize(SIZE, SIZE); icon:SetFrameStrata("MEDIUM"); icon:SetFrameLevel(20); icon:SetMovable(true); icon:SetClampedToScreen(true); icon:SetDontSavePosition(true)
    icon.edge = icon:CreateTexture(nil, "BACKGROUND"); icon.edge:SetColorTexture(.05, .06, .07, 1); icon.edge:SetAllPoints()
    icon.face = icon:CreateTexture(nil, "ARTWORK"); icon.face:SetTexture("Interface\\Icons\\INV_Misc_Coin_01"); icon.face:SetTexCoord(.07, .93, .07, .93)
    icon.face:SetPoint("TOPLEFT", 2, -2); icon.face:SetPoint("BOTTOMRIGHT", -2, 2)
    icon:SetHighlightTexture("Interface\\Buttons\\WHITE8X8"); icon:GetHighlightTexture():SetVertexColor(1, 1, 1, .2)
    icon.dot = icon:CreateTexture(nil, "OVERLAY"); icon.dot:SetColorTexture(.30, .90, .55, 1); icon.dot:SetSize(9, 9); icon.dot:SetPoint("TOPRIGHT", 2, 2)
    icon.cd = icon:CreateTexture(nil, "OVERLAY"); icon.cd:SetColorTexture(1, .82, 0, 1); icon.cd:SetSize(9, 9); icon.cd:SetPoint("BOTTOMRIGHT", 2, -2)
    icon.sold = icon:CreateTexture(nil, "OVERLAY"); icon.sold:SetColorTexture(.5, .72, 1, 1); icon.sold:SetSize(9, 9); icon.sold:SetPoint("BOTTOMLEFT", -2, -2)
    icon.target = icon:CreateTexture(nil, "OVERLAY"); icon.target:SetColorTexture(1, .25, .25, 1); icon.target:SetSize(9, 9); icon.target:SetPoint("TOPLEFT", -2, 2)
    icon:RegisterForClicks("LeftButtonUp", "RightButtonUp"); icon:RegisterForDrag("LeftButton")
    icon:SetScript("OnClick", function(_, button)
        GameTooltip:Hide()
        ns.soldWaiting = {}; icon.sold:Hide()                                  -- seen: the batch-sold mark goes
        local hit = #ns.TargetsUnseen() > 0
        if hit then ns.TargetsSeen() end                                   -- and the price-target mark, which opens the targets
        if hit and button ~= "RightButton" then ns.OpenTargets(); return end
        if button ~= "RightButton" then MarketTrader_Toggle() elseif ns.IsOpen("sell") then ns.Close("sell") else ns.OpenSide() end
    end)
    icon:SetScript("OnEnter", tip); icon:SetScript("OnLeave", function() GameTooltip:Hide() end)
    icon:SetScript("OnDragStart", function() if not ns.DB.ui.iconLock then icon.moving = true; GameTooltip:Hide(); icon:StartMoving() end end)
    icon:SetScript("OnDragStop", function()
        if not icon.moving then return end
        icon.moving = false; icon:StopMovingOrSizing()
        ns.DB.ui.spot = { x = math.floor((icon:GetLeft() or 0) + .5), y = math.floor((icon:GetTop() or 0) + .5) }
        ns.PlaceIcon()
    end)
end
function ns.PlaceIcon()
    if not icon then make() end
    local s = ns.DB.ui.spot
    icon:ClearAllPoints()
    if type(s) == "table" and tonumber(s.x) and tonumber(s.y) then icon:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", s.x, s.y)
    elseif Minimap then icon:SetPoint("TOPRIGHT", Minimap, "BOTTOMLEFT", 8, 8)
    else icon:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", -220, -20) end
    icon:SetShown(ns.DB.ui.icon and true or false); icon.dot:SetShown(ns.NewPrices()); icon.cd:SetShown(#ns.ReadyNow() > 0); icon.sold:SetShown(#(ns.soldWaiting or {}) > 0); icon.target:SetShown(#ns.TargetsUnseen() > 0)
end

-- Checks the time now and then, so the marker and the button appear by themselves.
local passed, last = 0, nil
local clock = CreateFrame("Frame")
clock:SetScript("OnUpdate", function(_, t)
    passed = passed + t
    if passed < EVERY or not ns.DB or not icon then return end
    passed = 0
    local new = ns.NewPrices()
    if new ~= last then last = new; icon.dot:SetShown(new); ns.FreshButtons() end
    icon.cd:SetShown(#ns.ReadyNow() > 0); icon.sold:SetShown(#(ns.soldWaiting or {}) > 0); icon.target:SetShown(#ns.TargetsUnseen() > 0)
end)

---------------------------------------------------------------------------------------------------
-- Speed: while the windows redraw, the sell list, investments, auctions and the mail plan are each worked out once and
-- shared, instead of again for every panel and badge that asks. Anything that changes them starts afresh.
function ns.MemoScope(fn, ...)
    if ns.memo then return fn(...) end
    ns.memo = {}
    local ok, err = pcall(fn, ...)
    ns.memo = nil
    if not ok then error(err, 0) end
end
function ns.Changed() if ns.memo then ns.memo = {} end end
for _, name in ipairs({ "SellList", "Investments", "InvestIndex", "MailPlan", "Auctions", "PaidLots", "KnownRecipes" }) do
    local f = ns[name]
    if f then
        ns[name] = function(...)
            local m = ns.memo
            if not m then return f(...) end
            local key = name .. ":" .. tostring((...))
            local hit = m[key]
            if not hit then hit = { f(...) }; m[key] = hit end
            return unpack(hit)
        end
    end
end
for _, name in ipairs({ "Prepare", "PrepareNext", "SetSkip", "SkipSale", "Post", "Posted", "Choose", "Log", "AddJob", "SetT", "HideInvestment", "ClearInvestments", "CraftInsteadSale", "CheckSaleStillHere", "Hold", "EditPurchase", "UndoEdit", "MadeLot", "RepairLetters", "UndoLetterRepair" }) do
    local f = ns[name]
    if f then ns[name] = function(...) ns.Changed(); return (function(...) ns.Changed(); return ... end)(f(...)) end end
end
local refresh = ns.Refresh
function ns.Refresh(...) return ns.MemoScope(refresh, ...) end
