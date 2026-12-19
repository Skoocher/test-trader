-- Camp things: Legacy talents that change crafting (Master Chef, Bartering), the workstations some recipes need, which of them
-- are worth making, Greenhouse seeds, and what a consumable does.
local _, ns = ...
local num, clean = ns.num, ns.clean
local LEGACY_TREE = 1187
local CHEF_EACH, CHEF_PLAN, BARTER = .10, .6, .05           -- Master Chef: 10% a rank to cook double; planned at 60% of that. Bartering: 5% off vendors.

local function call(t, name, ...)
    local f = t and t[name]
    if not f then return end
    local ok, a = pcall(f, ...)
    if ok then return ns.Plain(a) end
end

---------------------------------------------------------------------------------------------------
-- Legacy talents, read from the game where it lets us, otherwise what you set in Settings.

local talents
function ns.LegacyChanged() talents = nil end
-- { [name] = { rank, most } } for this character. Empty when the game won't say.
function ns.LegacyTalents()
    if not talents then
        talents = {}
        local config = call(C_Traits, "GetConfigIDByTreeID", LEGACY_TREE)
        for _, node in ipairs(config and call(C_Traits, "GetTreeNodes", LEGACY_TREE) or {}) do
            local n = call(C_Traits, "GetNodeInfo", config, node)
            local entry = n and (n.activeEntry and n.activeEntry.entryID or n.entryIDs and n.entryIDs[1])
            local e = entry and call(C_Traits, "GetEntryInfo", config, entry)
            local d = e and e.definitionID and call(C_Traits, "GetDefinitionInfo", e.definitionID)
            local name = d and (d.overrideName and d.overrideName ~= "" and d.overrideName or d.spellID and call(C_Spell, "GetSpellName", d.spellID))
            if name and clean(name) ~= "" then talents[clean(name)] = { num(n.activeRank), math.max(1, num(n.maxRanks)) } end
        end
    end
    return talents
end
local function mine(who) ns.DB.legacy[who or ns.char or "?"] = ns.DB.legacy[who or ns.char or "?"] or {}; return ns.DB.legacy[who or ns.char or "?"] end
-- Remembers this character's ranks, so planning for another character knows them too.
function ns.ReadLegacy()
    if not ns.char then return end
    local t, L = ns.LegacyTalents(), mine()
    if not next(t) then return end
    L.chef = t["Master Chef"] and t["Master Chef"][1] or 0
    L.barter = t["Bartering"] and t["Bartering"][1] or 0
    L.gourmand = t["Gourmand"] and t["Gourmand"][1] or 0                    -- food lasts longer: 33% (as shown on the BlizzCon demo)
    L.read = ns.now()
end
-- Master Chef rank, and where it came from: "read" or "set".
function ns.ChefRank(who)
    local L = ns.DB.legacy[who or ns.char or "?"] or {}
    if L.read and L.chef then return L.chef, "read" end
    return num(L.setChef), "set"
end
function ns.SetChef(n) mine().setChef = math.max(0, math.min(5, math.floor(num(n) + .5))) end
-- How many to plan from one cook: the extra comes at 60% of the real chance, so there's always a little over.
function ns.ChefExtra(who) return CHEF_EACH * CHEF_PLAN * (ns.ChefRank(who)) end
function ns.HasBartering(who)
    local L = ns.DB.legacy[who or ns.char or "?"] or {}
    if L.read and L.barter then return L.barter > 0, "read" end
    return L.setBarter and true or false, "set"
end
function ns.SetBartering(on) mine().setBarter = on and true or nil end
function ns.BarterCut() return ns.HasBartering() and BARTER or 0 end

-- Who would cook it: the one you picked in the Mail panel, else whoever knows it.
function ns.CookOf(prof, product, skill)
    local chosen = ns.NominatedCrafter and ns.NominatedCrafter(prof, product)
    if chosen then return chosen end
    local state, who = ns.RecipeState(prof, product, skill)
    if state == "known" or state == "unread" then return who end
    return ns.char
end
-- Made per craft for planning: cooking gains the cautious Master Chef share.
function ns.PerCraft(way)
    if way[3] ~= "cooking" then return way[2] end
    return way[2] * (1 + ns.ChefExtra(ns.CookOf(way[3], way[1], way[4])))
end

---------------------------------------------------------------------------------------------------
-- Workstations. The game says which station a recipe needs when its profession window is open.

-- name -> profession, skill to make it, where its blueprint comes from when the game hasn't told us
ns.STATIONS = {
    ["Iron Oven"] = { "cooking", 300, "Blueprint drops from Quartermaster Zigris in Lower Blackrock Spire." },
    ["Fermenter"] = { "alchemy", 140 }, ["Alchemy Laboratory"] = { "alchemy", 300 },
    ["Anvil"] = { "blacksmithing", 140, nil, "Towns have anvils too." }, ["Master Forge"] = { "blacksmithing", 300 },
    ["Arcane Forge"] = { "enchanting", 300 }, ["Arcane Salvager"] = { "enchanting", 140 },
    ["Anarchist's Workbench"] = { "engineering", 300 },
    ["Tanning Rack"] = { "leatherworking", 125 }, ["Sewing Machine"] = { "leatherworking", 300 },
    ["Spinning Wheel"] = { "tailoring", 140 }, ["Loom"] = { "tailoring", 300 },
    ["Molten Foundry"] = { "mining", 300 },
    ["Greenhouse"] = { "herbalism", 140, "Blueprint drops from Shadetooth in Excavation Site, Wetlands." }, ["Seed Hybridizer"] = { "herbalism", 300 },
}
local function needs() if type(ns.DB.needs) ~= "table" then ns.DB.needs = {} end return ns.DB.needs end
function ns.SetNeeds(product, list) needs()[product] = #list > 0 and table.concat(list, ", ") or nil end
-- The stations one product needs, as a list of names.
function ns.NeedsOf(product)
    local t = {}
    for s in (needs()[product] or ""):gmatch("[^,]+") do t[#t + 1] = (s:gsub("^%s+", ""):gsub("%s+$", "")) end
    return t
end
-- The item that is the station, or its blueprint, by name.
function ns.StationItem(name) local id = ns.DB.stationId and ns.DB.stationId[name]; return id end
local function blueprint(name)
    local id = ns.IdFromName("Blueprint: " .. name)
    if id == 0 then id = ns.IdFromName("Schematic: " .. name) end
    return id > 0 and id or nil
end
-- One line about a station: how to get it, and what it costs.
function ns.StationText(name)
    local s = ns.STATIONS[name]
    local t = {}
    local id = ns.StationItem(name)
    local from = id and ns.SourceOf(id) or s and s[3]
    if s then
        local state, who = "none", nil
        if id then state, who = ns.RecipeState(s[1], id, s[2]) end
        if state == "known" then t[#t + 1] = who .. " can make one." elseif state == "learn" then t[#t + 1] = who .. " can learn to make one." end
        if s[4] then t[#t + 1] = s[4] end
    end
    if from then t[#t + 1] = from:sub(-1) == "." and from or from .. "." end
    local bp = blueprint(name)
    local d = bp and ns.Item(bp)
    if d and d.min > 0 then t[#t + 1] = ("Blueprint on the auction house: %s."):format(ns.Money(d.min)) end
    local own = id and ns.Item(id)
    if own and own.min > 0 then t[#t + 1] = ("A %s on the auction house: %s."):format(name, ns.Money(own.min)) end
    return table.concat(t, " ")
end
-- For a job: "Needs an Iron Oven nearby. ..." or nil.
function ns.NeedsText(product)
    local list = ns.NeedsOf(product)
    if #list == 0 then return nil end
    local t = {}
    for _, name in ipairs(list) do
        local article = name:match("^[AEIOUaeiou]") and "an" or "a"
        t[#t + 1] = ("Needs %s %s nearby. %s"):format(article, name, ns.StationText(name))
    end
    return (table.concat(t, " "):gsub("%s+$", ""))
end

-- Stations your characters can make: what one costs to make, what it sells for, and how many of your crafts need it.
function ns.StationRows()
    local out, uses = {}, {}
    for _, j in ipairs(ns.DB.queue) do for _, n in ipairs(ns.NeedsOf(j.id)) do uses[n] = (uses[n] or 0) + 1 end end
    for id in pairs(ns.DB.fav or {}) do for _, n in ipairs(ns.NeedsOf(id)) do uses[n] = (uses[n] or 0) + 1 end end
    for name, s in pairs(ns.STATIONS) do
        local id = ns.StationItem(name)
        local state, who, has = "none", nil, nil
        if id then state, who, has = ns.RecipeState(s[1], id, s[2])
        else                                                     -- not read yet: somebody with the skill could make it
            for c, t in pairs(ns.DB.prof) do if num(t[s[1]]) >= s[2] then state, who = "unread", c end end
        end
        if state == "known" or state == "learn" or state == "unread" then
            local plan = id and ns.ShopPlan(id, 1, true)
            local d = id and ns.Item(id)
            local r = { id = id, name = name, prof = s[1], skill = s[2], state = state, who = who, cost = plan and plan.total or 0, sell = d and d.min or 0, uses = uses[name] or 0 }
            r.profit = r.sell > 0 and r.cost > 0 and math.floor(r.sell * (1 - (MarketTrader_Data.cut or 5) / 100) - r.cost) or nil
            if state == "unread" and not id then r.advice = ("Open %s's %s window so the addon can read the recipe."):format(who, s[1])
            elseif state == "learn" then r.advice = ("%s can learn it. %s"):format(who, ns.StationText(name))
            elseif r.profit and r.profit > 0 then r.advice = ("Worth making to sell: about %s profit each."):format(ns.Money(r.profit))
            elseif r.uses > 0 then r.advice = ("%d of your crafts need it. Make one to keep."):format(r.uses)
            else r.advice = r.sell > 0 and "Not worth making to sell right now." or "Nobody is selling one, so its price isn't known." end
            out[#out + 1] = r
        end
    end
    table.sort(out, function(a, b)
        local x, y = a.profit or -math.huge, b.profit or -math.huge
        if (a.uses > 0) ~= (b.uses > 0) then return a.uses > 0 end
        if x ~= y then return x > y end
        return a.name < b.name
    end)
    return out
end

---------------------------------------------------------------------------------------------------
-- Greenhouse seeds. Each tier grows one herb of that tier; yields are players' reports, planned on the cautious side.

ns.SEEDS = {
    { "Commonplace Herb Seeds", { "Peacebloom", "Earthroot", "Silverleaf" }, 1 },
    { "Uncommon Herb Seeds", { "Briarthorn", "Wild Steelbloom", "Stranglekelp", "Kingsblood" }, 1 },
    { "Unusual Herb Seeds", { "Wintersbite" }, 2 },
    { "Scarce Herb Seeds", { "Sungrass", "Dreamfoil", "Blindweed", "Golden Sansam", "Ghost Mushroom" }, 1.5 },
}
function ns.HasGreenhouse()
    if ns.DB.ui.greenhouse then return true end
    local id = ns.StationItem("Greenhouse")
    if id and ns.RecipeState("herbalism", id, 140) == "known" then return true end
    return false
end
local function heldAll(id) local x = id and id > 0 and ns.AllStock()[id]; return x and x.total or 0 end
function ns.SeedRows()
    if not ns.HasGreenhouse() then return {} end
    local out, cut = {}, 1 - (MarketTrader_Data.cut or 5) / 100
    for _, s in ipairs(ns.SEEDS) do
        local id, worth, n, names = ns.IdFromName(s[1]), 0, 0, {}
        for _, herb in ipairs(s[2]) do
            local h = ns.IdFromName(herb)
            if h > 0 then worth = worth + (ns.SellsFor and ns.SellsFor(h) or 0); n = n + 1 end
            names[#names + 1] = herb
        end
        local grow = n > 0 and worth / n * s[3] or 0
        local d = id > 0 and ns.Item(id)
        local seed = d and d.min > 0 and d.min * cut or 0
        local r = { id = id > 0 and id or nil, name = s[1], herbs = table.concat(names, ", "), yield = s[3], grow = math.floor(grow + .5), seed = math.floor(seed + .5), have = heldAll(id) }
        if grow <= 0 then r.advice = "Its herbs have no market price yet."
        elseif seed > grow then r.advice = ("Sell the seeds: %s each beats about %s a plant."):format(ns.Money(seed), ns.Money(grow))
        else r.advice = ("Plant them: about %s a plant%s."):format(ns.Money(grow), seed > 0 and (", a seed sells for %s"):format(ns.Money(seed)) or "") end
        out[#out + 1] = r
    end
    table.sort(out, function(a, b) if a.grow ~= b.grow then return a.grow > b.grow end return a.name < b.name end)
    return out
end

---------------------------------------------------------------------------------------------------
-- What a consumable does: the main effect and how long it lasts, from the item's own spell.

local function effects() if type(ns.DB.effect) ~= "table" then ns.DB.effect = {} end return ns.DB.effect end
local function short(s)
    s = clean(s):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("%s+", " ")
    local long = s:match("[Ff]or (%d+ %a+)%.?")
    local main = s:gsub("%s*[Ff]or %d+ %a+%.?", ""):gsub("^Increases? ", ""):gsub("^Restores ", "Restores "):gsub("[%.%s]+$", "")
    main = main:sub(1, 1):upper() .. main:sub(2)
    if #main > 70 then main = main:sub(1, 67) .. "..." end
    if long then long = long:gsub(" hours?", " h"):gsub(" minutes?", " min"):gsub(" min%.?$", " min"):gsub(" seconds?", " sec"):gsub(" sec%.?$", " sec") end
    return main .. (long and ", " .. long or "")
end
ns.ShortEffect = short
-- "Agility by 25 and critical strike chance by 2%, 1 h", or nil when it isn't a consumable or the game hasn't loaded it yet.
function ns.Effect(id)
    if not id then return end
    local e = effects()[id]
    if e then return e ~= "" and e or nil end
    local class = C_Item.GetItemInfoInstant and select(6, C_Item.GetItemInfoInstant(id))
    if class ~= nil and num(class) ~= 0 then effects()[id] = ""; return end
    local spell = GetItemSpell and select(2, GetItemSpell(id))
    if not spell then return end
    local text = call(C_Spell, "GetSpellDescription", spell) or (GetSpellDescription and ns.Plain(GetSpellDescription(spell)))
    if not text or clean(text) == "" then return end
    e = short(text)
    effects()[id] = e
    return e
end
