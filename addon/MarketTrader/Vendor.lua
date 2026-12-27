-- 120. Sell junk to a vendor in one click. At any vendor, a button on the vendor's window offers everything on this
-- character that is grey, has no auction price, or is worth more to a vendor than on the auction house after the cut
-- and deposit. It never offers My list or kit goods, investments, quest items, keys or pet carriers. Hover it for the
-- list; the arrow beside it opens the list with ticks, to keep anything. It sells only when you click, one item at a time,
-- and the vendor's buyback tab can still undo a mistake.
local _, ns = ...
local num = ns.num
local QUEST, KEY, MISC = 12, 13, 15

local function keepSet() if type(ns.DB.vendorKeep) ~= "table" then ns.DB.vendorKeep = {} end return ns.DB.vendorKeep end

-- 149: the junk check used to rebuild your investments and the Sell queue for every item in your bags, on every bag
-- change at a vendor. Now they are worked out once per look (shared, as the main window does), and the cheap tests
-- come first.
local function scoped(fn)
    if ns.memo then return fn() end
    ns.memo = {}
    local r = { pcall(fn) }
    ns.memo = nil
    if not r[1] then error(r[2], 0) end
    return unpack(r, 2)
end

-- Why this goes to a vendor, or nil to keep it.
local function junkWhy(id, count, bound)
    local name, _, quality, _, _, _, _, _, _, _, price, class, sub = C_Item.GetItemInfo(id)
    price = num(price)
    if price <= 0 then return nil end
    class, sub = num(class), num(sub)
    if class == QUEST or class == KEY then return nil end
    if ns.KeepOnHand and ns.KeepOnHand(id) then return nil end                    -- 151: you keep some: never offered as junk
    if class == MISC and sub == 2 or tostring(name or ""):find("Carrier") then return nil end
    local each = num(quality) ~= 0 and ns.PriceOf(id) or 0
    local cut = 1 - (MarketTrader_Data.cut or 5) / 100
    if num(quality) ~= 0 and each > 0 and price < each * cut - ns.DepositEach(id, 2) then return nil end     -- worth more at auction: no need to look further
    if ns.InvestIndex and ns.InvestIndex()[id] then return nil end
    if ns.BankAltAdvice then local a, why = ns.BankAltAdvice(id, count); if a == "keep" and why == "My list or a kit needs it." then return nil end end
    if num(quality) == 0 then return "grey" end
    if each <= 0 then return bound and "bound, no auction price" or "no auction price" end
    return "a vendor pays more"
end

-- { { id, name, count, each, why, keep } } for this character's bags, and the total the ticked ones bring.
local junkMade
local function junkList()
    local seen, out, total, keep = {}, {}, 0, keepSet()
    for bag = 0, 4 do
        for slot = 1, num(C_Container.GetContainerNumSlots(bag)) do
            local c = C_Container.GetContainerItemInfo(bag, slot)
            if c and c.itemID and not c.isLocked then
                local id = c.itemID
                local r = seen[id]
                if not r then
                    local why = junkWhy(id, num(c.stackCount), c.isBound)
                    if why then
                        r = { id = id, name = ns.GoodName(id), count = 0, each = ns.VendorPays(id), why = why, keep = keep[id] or false }
                        seen[id] = r; out[#out + 1] = r
                    else seen[id] = false end
                end
                if r then r.count = r.count + math.max(1, num(c.stackCount)) end
            end
        end
    end
    for _, r in ipairs(out) do if not r.keep then total = total + r.each * r.count end end
    table.sort(out, function(a, b) if a.each * a.count ~= b.each * b.count then return a.each * a.count > b.each * b.count end return a.id < b.id end)
    return out, total
end
function ns.JunkList()
    if ns.memo and ns.memo.junk then return unpack(ns.memo.junk) end
    return scoped(function()
        local out, total = junkList()
        ns.memo.junk = { out, total }
        return out, total
    end)
end
-- One redraw for a burst of bag changes (a sale changes the bags and the vendor's buyback list; selling junk does it per stack).
local junkSoon
function ns.JunkSoon()
    if junkSoon or not ns.atMerchant then return end
    junkSoon = true
    C_Timer.After(.5, function() junkSoon = nil; if ns.atMerchant then pcall(ns.DrawJunk) end end)
end

-- Sells the ticked ones, one stack at a time so the vendor keeps up. Only from your click.
local selling
function ns.SellJunk(say)
    say = say or ns.Say
    if not ns.atMerchant then return say("Open a vendor first.") end
    if selling then return end
    local list = ns.JunkList()
    local want = {}
    for _, r in ipairs(list) do if not r.keep then want[r.id] = true end end
    local slots = {}
    for bag = 0, 4 do
        for slot = 1, num(C_Container.GetContainerNumSlots(bag)) do
            local c = C_Container.GetContainerItemInfo(bag, slot)
            if c and want[c.itemID] and not c.isLocked then slots[#slots + 1] = { bag, slot } end
        end
    end
    if #slots == 0 then return say("Nothing to sell to the vendor.") end
    local _, total = ns.JunkList()
    selling = true
    local k = 0
    local function step()
        k = k + 1
        if not ns.atMerchant or k > #slots then
            selling = nil
            pcall(ns.Hold)
            say(("Sold %d stacks to the vendor for about %s. The vendor's buyback tab can undo it."):format(k - 1, ns.Money(total)))
            return ns.Refresh()
        end
        C_Container.UseContainerItem(slots[k][1], slots[k][2])
        C_Timer.After(.15, step)
    end
    step()
end

-- The button on the vendor's window, and the list with ticks.
local btn, more, panel
local function tip(owner)
    return scoped(function()
    local list, total = ns.JunkList()
    local lines = {}
    for i, r in ipairs(list) do
        if i > 25 then lines[#lines + 1] = ("...and %d more."):format(#list - 25); break end
        lines[#lines + 1] = ("%s%d %s · %s · %s|r"):format(r.keep and "|cff777777" or "|cffffffff", r.count, r.name, ns.Money(r.each * r.count), r.keep and "kept" or r.why)
    end
    if #list == 0 then lines[1] = "Nothing here is junk." end
    lines[#lines + 1] = "|cffaaaaaaThe arrow beside the button opens the list, to keep anything.|r"
    ns.ShowTip(owner, "ANCHOR_TOP", ("Sell to vendor: %s"):format(ns.Money(total)), lines)
    end)
end
local function drawPanel()
    if not panel or not panel:IsShown() then return end
    local list = ns.JunkList()
    for i = 1, #panel.rows do panel.rows[i]:Hide() end
    for i, r in ipairs(list) do
        if i > 20 then break end
        local row = panel.rows[i]
        if not row then
            row = CreateFrame("CheckButton", nil, panel, "UICheckButtonTemplate"); row:SetSize(20, 20)
            row.label = ns.Text(panel, "small"); row.label:SetPoint("LEFT", row, "RIGHT", 2, 0); row.label:SetWidth(240); row.label:SetWordWrap(false)
            row:SetScript("OnClick", function(b) keepSet()[b.id] = not b:GetChecked() or nil; ns.DrawJunk() end)
            panel.rows[i] = row
        end
        row:ClearAllPoints(); row:SetPoint("TOPLEFT", 8, -8 - (i - 1) * 20)
        row.id = r.id; row:SetChecked(not r.keep); row:Show(); row.label:Show()
        row.label:SetText(("%d %s · %s"):format(r.count, r.name, ns.Money(r.each * r.count)))
    end
    for i = #list + 1, #panel.rows do panel.rows[i].label:Hide() end
    panel:SetHeight(16 + math.max(1, math.min(20, #list)) * 20)
end
function ns.DrawJunk() return scoped(function()
    if not btn or not btn:IsShown() or (MerchantFrame and MerchantFrame.IsShown and not MerchantFrame:IsShown()) then return end
    local list, total = ns.JunkList()
    local n = 0; for _, r in ipairs(list) do if not r.keep then n = n + 1 end end
    btn:SetText(n > 0 and ("Sell %d to vendor · %s"):format(n, ns.Money(total)) or "No junk to sell")
    btn:SetEnabled(n > 0)
    drawPanel()
end) end
function ns.ShowJunkButton()
    if ns.DB.ui.junk == false then return end
    local host = MerchantFrame
    if not host then return end
    if not btn then
        btn = ns.Button(host, "", function() ns.SellJunk() end); btn:SetSize(190, 22)
        btn:SetPoint("TOPRIGHT", host, "BOTTOMRIGHT", -24, -2)
        btn:SetScript("OnEnter", function() tip(btn) end); btn:SetScript("OnLeave", function() GameTooltip:Hide() end)
        more = ns.Button(host, "v", function() if panel:IsShown() then panel:Hide() else panel:Show(); drawPanel() end end); more:SetSize(22, 22)
        more:SetPoint("LEFT", btn, "RIGHT", 2, 0)
        panel = CreateFrame("Frame", nil, host, "BackdropTemplate"); panel:SetSize(280, 60); panel:SetPoint("TOPLEFT", btn, "BOTTOMLEFT", 0, -2); panel:Hide(); panel.rows = {}
        if panel.SetBackdrop then panel:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8" }); panel:SetBackdropColor(.06, .06, .07, .95) end
    end
    btn:Show(); more:Show()
    ns.DrawJunk()
end
function ns.HideJunkButton() if btn then btn:Hide(); more:Hide(); panel:Hide() end end
