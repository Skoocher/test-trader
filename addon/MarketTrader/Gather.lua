-- What a herb, an ore vein or a skin is worth, shown when you hover over it. Averages start from player records and Classic's
-- tables (tracker/gather.py) and move towards your own as you gather.
local _, ns = ...
local num, clean = ns.num, ns.clean
local CULTIVATE, HARVEST_TREE, HARVEST, PER_RANK = 20552, 1187, "Bountiful Harvest", .2     -- each rank: 20% more chance of a Scarce material
local LINE = { herbalism = 182, mining = 186, skinning = 393 }
local OWN, TAPS = 30, 10
local HOTFIX = 1797555840                                       -- 18 Dec 2026 01:04 UTC: twice as many herbs per node                                         -- your own gathers count as much as the starting averages after this many
local function cut() return 1 - (MarketTrader_Data.cut or 5) / 100 end
local function G() return MarketTrader_Data.gather end
local function call(t, name, ...)
    local f = t and t[name]
    if not f then return end
    local ok, a = pcall(f, ...)
    if ok then return ns.Plain(a) end
end

---------------------------------------------------------------------------------------------------
-- Who you are: gathering skill, Legacy talent and the Tauren racial.

local function skill(prof)
    if not GetProfessions then return 0 end
    for _, index in pairs({ GetProfessions() }) do
        local _, _, rank, _, _, _, line = GetProfessionInfo(index)
        if num(line) == LINE[prof] then return math.max(1, num(rank)) end
    end
    return 0
end

local harvest                                                    -- { points, most }, or false when the game won't say
function ns.HarvestChanged() harvest = nil end
function ns.Harvest()
    if harvest == nil then
        harvest = false
        local config = call(C_Traits, "GetConfigIDByTreeID", HARVEST_TREE)
        for _, node in ipairs(config and call(C_Traits, "GetTreeNodes", HARVEST_TREE) or {}) do
            local n = call(C_Traits, "GetNodeInfo", config, node)
            local entry = n and (n.activeEntry and n.activeEntry.entryID or n.entryIDs and n.entryIDs[1])
            local e = entry and call(C_Traits, "GetEntryInfo", config, entry)
            local d = e and e.definitionID and call(C_Traits, "GetDefinitionInfo", e.definitionID)
            local name = d and (d.overrideName and d.overrideName ~= "" and d.overrideName or d.spellID and call(C_Spell, "GetSpellName", d.spellID))
            if clean(name) == HARVEST then harvest = { num(n.activeRank), math.max(1, num(n.maxRanks)) }; break end
        end
    end
    return harvest or nil
end

-- Seconds until Cultivation is ready, or nil if this character doesn't have it.
local grown
function ns.Grown(id) if id == CULTIVATE and GetTime then grown = GetTime() end end
function ns.Cultivation()
    if not UnitRace or select(2, UnitRace("player")) ~= "Tauren" then return end
    local c, t = call(C_Spell, "GetSpellCooldown", CULTIVATE), GetTime and GetTime() or 0
    local start, long = c and ns.Plain(c.startTime), c and ns.Plain(c.duration)
    if start and long then return long > 2 and math.max(0, start + long - t) or 0 end      -- under 2 seconds is only the pause after any spell
    return grown and math.max(0, grown + 900 - t) or 0
end
local function levelFor(need) return need > 300 and 60 or math.max(1, math.ceil(need / 5)) end

---------------------------------------------------------------------------------------------------
-- Averages for one gather (one swing for a vein).

local function inGurub() return GetRealZoneText and clean(GetRealZoneText()) == "Zul'Gurub" end
local function keyOf(name) return inGurub() and G() and G().nodes[name] and G().nodes[name][5] and name .. "@zg" or name end
local function start(name, level)
    local g = G() or { nodes = {}, skins = {}, beasts = {} }
    local n = g.nodes[name]
    if n then return inGurub() and n[5] or n[4], n end
    if g.beasts[name] then return g.beasts[name] end
    if not level then return end
    local best
    for _, t in ipairs(g.skins) do if level >= t[1] then best = t[2] end end
    return best
end

-- { { id, average }, ... } without any Legacy talent, how many of your own are in it, and swings per vein.
-- Your own herb counts from before the hotfix would drag the averages down, so they're dropped once.
function ns.GatherSince()
    if num(ns.DB.gatherFrom) >= HOTFIX then return end
    for name, r in pairs(ns.DB.gather) do
        local node = G() and G().nodes[(name:gsub("@zg$", ""))]
        if node and node[1] == "herbalism" then ns.DB.gather[name] = nil end
    end
    ns.DB.gatherFrom = HOTFIX
end
function ns.Yield(name, level)
    local base, node = start(name, level)
    local own = ns.DB.gather[keyOf(name)]
    if not base and not own then return end
    local n, t, out = own and own.n or 0, {}, {}
    local known = base and OWN or 0
    for k = 1, #(base or {}), 2 do t[base[k]] = base[k + 1] * known end
    for id, q in pairs(own and own.items or {}) do t[id] = (t[id] or 0) + q end
    for id, q in pairs(t) do out[#out + 1] = { id, q / (known + n) } end
    local swings = node and node[3] or 1
    if node and own and num(own.veins) > 0 and node[1] == "mining" then swings = (swings * TAPS + n) / (TAPS + own.veins) end
    return out, n, swings, node
end

-- What one unit brings in: the lower of today's and the usual price after the cut, or what a vendor pays.
function ns.SellsFor(id)
    local d, pays = ns.Item(id), num((select(11, C_Item.GetItemInfo(id))))
    if pays == 0 and d then pays = num(d.pays) end
    local p, now = 0, d and ns.Newest(id) or 0
    if d and (not d.rate or d.rate >= 1) then p = (now > 0 and d.usual > 0 and math.min(now, d.usual) or math.max(now, d.usual)) * cut() end
    return math.max(p, pays)
end

-- { each, rows, scarce = value from Scarce materials at no talent, rank, most, own, swings, node }
function ns.GatherWorth(name, level)
    local list, own, swings, node = ns.Yield(name, level)
    if not list then return end
    local h, r = ns.Harvest(), { each = 0, scarce = 0, rows = {}, own = own, swings = swings, node = node }
    r.rank, r.most = h and h[1] or 0, h and h[2] or 5
    for _, x in ipairs(list) do
        local id, avg, one = x[1], x[2], ns.SellsFor(x[1])
        if G() and G().scarce[id] then r.scarce = r.scarce + avg * one; avg = avg * (1 + PER_RANK * r.rank) end
        r.each = r.each + avg * one
        if avg * one > 0 then r.rows[#r.rows + 1] = { id = id, avg = avg, worth = avg * one } end
    end
    table.sort(r.rows, function(a, b) if a.worth ~= b.worth then return a.worth > b.worth end return a.id < b.id end)
    return r
end

---------------------------------------------------------------------------------------------------
-- The words.

local function amount(avg) return avg >= .95 and ("%.1f"):format(avg):gsub("%.0$", "") or avg >= .095 and ("%d%%"):format(avg * 100 + .5) or ("%.1f%%"):format(avg * 100) end
local function wait(s) return s >= 60 and math.ceil(s / 60) .. " min" or math.ceil(s) .. " sec" end
-- "1g 20s" rather than "1g 20s 37c": the odd coppers mean nothing in an average.
local function about(c) c = math.floor(num(c) + .5); if c >= 10000 then c = c - c % 100 end return ns.Money(c) end
local TITLE = { herbalism = "Herbalism", mining = "Mining", skinning = "Skinning" }

-- Lines for a tooltip: { left, right, dim }.
function ns.GatherLines(name, level, short)
    local w = ns.GatherWorth(name, level)
    if not w or w.each <= 0 then return end
    local prof, out = w.node and w.node[1] or "skinning", {}
    local function add(a, b, dim) out[#out + 1] = { a, b, dim } end
    if w.swings > 1 then add("Worth about", ("%s (%s x %s swings)"):format(about(w.each * w.swings), about(w.each), (amount(w.swings))))
    else add("Worth about", about(w.each) .. (prof == "skinning" and " a skin" or prof == "herbalism" and " a pick" or "")) end
    if short then return out end
    for k, r in ipairs(w.rows) do
        if k <= (prof == "skinning" and 3 or 4) or G().scarce[r.id] and r.worth > 0 then add("  " .. (amount(r.avg * w.swings)) .. " " .. ns.GoodName(r.id), about(r.worth * w.swings), true) end
    end
    if w.scarce > 0 then
        local now, full = w.scarce * PER_RANK * w.rank * w.swings, w.scarce * PER_RANK * w.most * w.swings
        if w.rank > 0 then add(("%s %d/%d"):format(HARVEST, w.rank, w.most), "+" .. about(now) .. ", included") end
        if w.rank < w.most then add(("%s %d/%d"):format(HARVEST, w.most, w.most), "would add " .. about(full - now), true) end
    end
    local have, need = skill(prof), w.node and w.node[2] or level and (level > 20 and level * 5 or level > 10 and (level - 10) * 10 or 1) or 1
    local ready = prof == "herbalism" and ns.Cultivation()
    if ready then
        local lvl = levelFor(need)
        if num(UnitLevel("player")) < lvl then add("Cultivation", "needs level " .. lvl, true)
        elseif ready > 0 then add("Cultivation", "ready in " .. wait(ready), true)
        else
            add("Cultivate it first", "+" .. about(w.each) .. " for the copy")
            if have >= need then add("Both", about(w.each * 2)) end
        end
    end
    if have < need then add("Needs " .. TITLE[prof] .. " " .. need, have > 0 and "you have " .. have or "you don't have it", true) end
    local top = w.rows[1]
    if top then                                                    -- the main find: today's price and the usual one; worth uses the lower
        local d, now, at, from = ns.Item(top.id), ns.Newest(top.id)
        if d and (now > 0 or d.usual > 0) then add("  " .. ns.GoodName(top.id) .. " now / usual", (now > 0 and about(now) or "–") .. " / " .. (d.usual > 0 and about(d.usual) or "–"), true) end
        local age = math.max(0, ns.now() - num(at))
        add(("Price from %s ago (%s)"):format(age < 3600 and math.max(1, math.floor(age / 60)) .. " min" or math.floor(age / 3600 + .5) .. " hr", from), "", true)
    end
    if ns.NewPrices and ns.NewPrices() then add("|cff8fd0aeNewer prices are ready: /reload|r", "", true) end
    add(w.own > 0 and ("From %d of your own and player records"):format(w.own) or "Average from player records", "", true)
    return out
end

---------------------------------------------------------------------------------------------------
-- The tooltips: things in the world, dots on the minimap, and beasts.

local function show(tip, lines)
    tip:AddLine("Market Trader", .56, .82, .68)
    for _, l in ipairs(lines) do
        local c = l[3] and .7 or 1
        if l[2] ~= "" then tip:AddDoubleLine(l[1], l[2], c, c, c, c, c, c) else tip:AddLine(l[1], .55, .55, .55) end
    end
end
local function names(data)
    local out, seen = {}, {}
    for _, l in ipairs(data.lines or {}) do
        local s = ns.Plain(l.leftText)
        for part in tostring(s or ""):gmatch("[^\n]+") do
            part = part:gsub("|T.-|t", ""):gsub("|A.-|a", ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("^%s+", ""):gsub("%s+$", "")
            if G() and G().nodes[part] and not seen[part] and ns.DB.ui[G().nodes[part][1] == "mining" and "veins" or "herbs"] then seen[part] = true; out[#out + 1] = part end
        end
    end
    return out
end
local skinnable
function ns.Skinnable(name)
    if not G() then return false end
    if not skinnable then skinnable = {}; for s in (G().skinnable or ""):gmatch("[^,]+") do skinnable[s] = true end end
    return skinnable[name] or G().beasts[name] ~= nil or ns.DB.gather[name] ~= nil
end
local hovered
local function onTip(tip, data)
    if not ns.DB or not G() or not tip.AddDoubleLine then return end
    local T, kind = Enum.TooltipDataType, ns.Plain(data.type)
    if kind == T.Unit then
        if not ns.DB.ui.beasts or skill("skinning") == 0 then return end
        local name, level = ns.Plain((UnitName("mouseover"))), num(UnitLevel("mouseover"))
        if not name or UnitIsPlayer and ns.Plain(UnitIsPlayer("mouseover")) then return end
        if not ns.Skinnable(clean(name)) then return end
        local lines = ns.GatherLines(clean(name), level < 0 and 63 or level)
        if lines then show(tip, lines) end
        return
    end
    local owner = tip.GetOwner and tip:GetOwner()
    if kind ~= T.Object and kind ~= T.MinimapMouseover and not (kind == nil and owner == UIParent) then return end
    local found = names(data)
    local seen = {}                                               -- for /mkt tip: what the tooltip said, and what came of it
    for _, l in ipairs(data.lines or {}) do seen[#seen + 1] = tostring(ns.Plain(l.leftText) or "") end
    ns.lastTip = { at = ns.now(), kind = kind == T.Object and "in the world" or kind == T.MinimapMouseover and "on the minimap" or "other", lines = seen, found = found }
    if #found == 1 then
        if kind == T.Object then hovered = found[1] end
        local lines = ns.GatherLines(found[1])
        ns.lastTip.worth = lines and lines[1] and lines[1][2] or nil
        if lines then show(tip, lines) end
    elseif #found > 1 then                                       -- several dots at once on the minimap
        tip:AddLine("Market Trader", .56, .82, .68)
        for k, name in ipairs(found) do
            local l = k <= 5 and ns.GatherLines(name, nil, true)
            if l then tip:AddDoubleLine(name, l[1][2], 1, 1, 1, 1, 1, 1) end
        end
    end
end
-- In Classic Era the game writes the minimap dots' tooltip itself, without tooltip data, so the hook above never sees it.
-- Read what it wrote while the mouse is over the minimap, and add our lines once each time the game rewrites it.
local MARK = "Market Trader"
local function minimapTip(tip)
    if not ns.DB or not G() or not Minimap or not tip:IsShown() or not (Minimap.IsMouseOver and Minimap:IsMouseOver()) then return end
    local n, lines, name = tip:NumLines(), {}, tip:GetName()
    for i = 1, n do
        local fs = _G[name .. "TextLeft" .. i]
        local s = fs and fs:GetText()
        if ns.Plain(s) == MARK then return end                     -- ours are already there
        lines[#lines + 1] = { leftText = s }
    end
    if n == 0 then return end
    onTip(tip, { type = Enum.TooltipDataType.MinimapMouseover, lines = lines })
    if tip:NumLines() > n then tip:Show() end                       -- makes the tooltip big enough for the new lines
end
ns.MinimapTip = minimapTip
-- /mkt tip: what the last herb or vein tooltip said and what the addon made of it, to find out why one shows nothing.
function ns.TipReport()
    local t, x = {}, ns.lastTip
    if not x then t[1] = "no herb or vein tooltip seen yet. Hover over one, then type /mkt tip again."
    else
        t[1] = ("last tooltip, %s ago, %s: \"%s\"."):format(ns.Ago(ns.now() - x.at), x.kind, table.concat(x.lines, " / "):gsub("|", "||"))
        if #x.found == 0 then
            local near = {}
            for _, line in ipairs(x.lines) do
                for part in line:gmatch("[^\n]+") do
                    local p = part:gsub("|T.-|t", ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("^%s+", ""):gsub("%s+$", "")
                    for name in pairs(G() and G().nodes or {}) do if p ~= "" and (name:lower():find(p:lower(), 1, true) or p:lower():find(name:lower(), 1, true)) then near[#near + 1] = name end end
                end
            end
            t[2] = #near > 0 and ("no exact match. Close: %s."):format(table.concat(near, ", ")) or "no herb or vein of that name in the price file."
            if not ns.DB.ui.herbs or not ns.DB.ui.veins then t[#t + 1] = "Check Settings: herb or vein tooltips may be turned off." end
        else t[2] = ("matched %s. Worth: %s."):format(table.concat(x.found, ", "), x.worth or "no price, so nothing was added") end
    end
    if ns.tipError then t[#t + 1] = ("the last tooltip error, %s ago: %s"):format(ns.Ago(ns.now() - ns.tipError[1]), ns.tipError[2]) end
    return t
end
function ns.WatchTooltips()
    if TooltipDataProcessor then TooltipDataProcessor.AddTooltipPostCall(TooltipDataProcessor.AllTypes or "ALL", function(tip, data)
        if tip == GameTooltip and data and ns.Plain(data.type) == Enum.TooltipDataType.MinimapMouseover then return end
        local ok, err = pcall(onTip, tip, data); if not ok then ns.tipError = { ns.now(), tostring(err) } end
    end) end
    if GameTooltip then
        local wait = 0
        local function try(tip) local ok, err = pcall(minimapTip, tip); if not ok then ns.tipError = { ns.now(), tostring(err) } end end
        hooksecurefunc(GameTooltip, "SetText", try)
        GameTooltip:HookScript("OnShow", try)
        GameTooltip:HookScript("OnUpdate", function(tip, e) wait = wait - (e or 0); if wait <= 0 then wait = .2; try(tip) end end)
    end
end

---------------------------------------------------------------------------------------------------
-- Your own gathers. The game names the target when a gathering spell starts; the loot window then shows what came out.

local job, lastVein
function ns.GatherStart(target, spell)
    job = nil
    local what = clean(call(C_Spell, "GetSpellName", spell))
    local name = clean(target)
    if name == "" then name = hovered or "" end
    local node = G() and G().nodes[name]
    if what:find("Skinning") then
        if name ~= "" and not node then job = { name = name, at = ns.now() } end
    elseif node or (what:find("Herb") or what:find("Mining")) and name ~= "" then job = { name = keyOf(name), node = true, vein = node and node[1] == "mining", at = ns.now() } end
end
function ns.GatherStop() job = nil end
function ns.GatherLoot()
    if not job then return end
    if ns.now() - job.at > 15 then job = nil; return end
    local slots, got = num(GetNumLootItems and GetNumLootItems()), {}
    if slots == 0 then return end                                -- announced again in a moment, with the contents
    for s = 1, slots do
        local id = tonumber(tostring(ns.Plain(GetLootSlotLink(s)) or ""):match("item:(%d+)"))
        local _, _, q = GetLootSlotInfo(s)
        if id then got[id] = (got[id] or 0) + math.max(1, num(q)) end
    end
    if not next(got) then return end
    local guid = GetLootSourceInfo and ns.Plain((GetLootSourceInfo(1)))
    if guid then                                                 -- a beast's ordinary loot, or a chest, isn't a gather
        if (job.node or false) ~= (tostring(guid):find("^GameObject") ~= nil) then return end
    end
    local r, h = ns.DB.gather[job.name] or { n = 0, veins = 0, items = {} }, ns.Harvest()
    r.n = r.n + 1
    if job.vein and (not guid or guid ~= lastVein) then r.veins = r.veins + 1 end
    if job.vein then lastVein = guid end
    local more = 1 + PER_RANK * (h and h[1] or 0)
    for id, q in pairs(got) do r.items[id] = (r.items[id] or 0) + (G() and G().scarce[id] and q / more or q) end      -- stored as if without the talent
    ns.DB.gather[job.name] = r
    job = nil
end
