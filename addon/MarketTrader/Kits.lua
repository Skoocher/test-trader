-- Consumable kits for each class and spec, for raids (PvE) and battlegrounds (PvP), in three tiers: the best, the next best for
-- the gold, and a budget kit. Edit the lists below if you want different items; the names must match the game's.
--
-- Sources, checked 19 Dec 2026:
--   Raid kits by role, and the stacking rules: ConquestCapped, "WoW Forever Raid Consumables Guide" (checked against live Forever
--   tooltips on 3 Dec 2026), https://conquestcapped.com/guides/wow-forever/raid-consumables/
--   PvP kit: RankedBoost, "WoW Forever PvP Buffs and Consumables" (checked 10 Nov 2026), https://rankedboost.com/world-of-warcraft/forever/buffs/pvp/
--
-- Stacking in WoW Forever: one flask (2 hours, lasts through death). Elixirs: one per stat; if two raise the same stat only the
-- higher counts, and only one 2% crit elixir counts. One Well Fed food. One oil or stone per weapon. All potions share one
-- 2-minute cooldown. World buffs do nothing in raids. Each item below is tagged with what it takes up, and a kit never holds two
-- things that take up the same place.
local _, ns = ...
local num = ns.num

-- name, how many for one raid (or one evening of battlegrounds), what it takes up, a note
local I = function(name, n, slot, note) return { name = name, n = n, slot = slot, note = note } end
local ROLES = {
    strength = {
        label = "Strength melee",
        best = { I("Flask of Natural Aggression", 1, "flask", "For Mount Hyjal. In Onyxia's Lair, Flask of the Titans."), I("Elixir of the Grizzly", 2, "elixir:strength"), I("Elixir of the Mongoose", 2, "elixir:agility crit"),
            I("Steaming Stag Steak", 2, "food"), I("Elemental Sharpening Stone", 2, "weapon"), I("Mighty Rage Potion", 3, "potion") },
        next = { I("Elixir of the Grizzly", 2, "elixir:strength"), I("Elixir of the Mongoose", 2, "elixir:agility crit"), I("Smoked Desert Dumplings", 2, "food"), I("Dense Sharpening Stone", 2, "weapon"), I("Mighty Rage Potion", 2, "potion") },
        budget = { I("Elixir of the Mongoose", 2, "elixir:agility crit"), I("Smoked Desert Dumplings", 2, "food"), I("Dense Sharpening Stone", 2, "weapon") },
    },
    agility = {
        label = "Agility melee",
        best = { I("Flask of Natural Aggression", 1, "flask", "For Mount Hyjal. In Onyxia's Lair, Flask of the Titans."), I("Elixir of the Mongoose", 2, "elixir:agility crit"), I("Swiftstrike Steak", 2, "food"),
            I("Elemental Sharpening Stone", 2, "weapon", "Or poisons."), I("Major Frenzy Potion", 3, "potion") },
        next = { I("Elixir of the Mongoose", 2, "elixir:agility crit"), I("Swiftstrike Steak", 2, "food"), I("Dense Sharpening Stone", 2, "weapon", "Or poisons."), I("Major Frenzy Potion", 2, "potion") },
        budget = { I("Elixir of the Mongoose", 2, "elixir:agility crit"), I("Dense Sharpening Stone", 2, "weapon", "Or poisons.") },
    },
    hunter = {
        label = "Hunter",
        best = { I("Flask of Natural Aggression", 1, "flask", "For Mount Hyjal. In Onyxia's Lair, Flask of the Titans."), I("Elixir of the Mongoose", 2, "elixir:agility crit"), I("Elixir of Cunning", 2, "elixir:cunning"),
            I("Swiftstrike Steak", 2, "food"), I("Major Frenzy Potion", 3, "potion") },
        next = { I("Elixir of the Mongoose", 2, "elixir:agility crit"), I("Elixir of Cunning", 2, "elixir:cunning"), I("Swiftstrike Steak", 2, "food"), I("Major Frenzy Potion", 2, "potion") },
        budget = { I("Elixir of the Mongoose", 2, "elixir:agility crit"), I("Swiftstrike Steak", 2, "food") },
    },
    caster = {
        label = "Caster",
        best = { I("Flask of Supreme Power", 1, "flask"), I("Greater Arcane Elixir", 2, "elixir:spell power"), I("$school", 2, "elixir:school"), I("Baked Salmon", 2, "food", "Or Lobster Stew."),
            I("Wizard Oil", 2, "weapon"), I("Major Spellblasting Potion", 3, "potion") },
        next = { I("Arcane Elixir", 2, "elixir:spell power"), I("$school", 2, "elixir:school"), I("Lobster Stew", 2, "food"), I("Wizard Oil", 2, "weapon"), I("Major Spellblasting Potion", 2, "potion") },
        budget = { I("Arcane Elixir", 2, "elixir:spell power"), I("Lobster Stew", 2, "food") },
    },
    healer = {
        label = "Healer",
        best = { I("Flask of Distilled Wisdom", 1, "flask"), I("Greater Cleric's Elixir", 2, "elixir:healing"), I("Greater Mageblood Elixir", 2, "elixir:mana regen"), I("Sage's Tea", 2, "food", "Or Soaring Pamplona or Bat Hachee."),
            I("Lesser Mana Oil", 2, "weapon"), I("Major Mana Potion", 3, "potion", "Or Major Mender's Potion.") },
        next = { I("Greater Cleric's Elixir", 2, "elixir:healing"), I("Elixir of Sages", 2, "elixir:intellect spirit", "Does little on top of Arcane Intellect or Divine Spirit."), I("Sage's Tea", 2, "food"), I("Lesser Mana Oil", 2, "weapon"), I("Major Mana Potion", 2, "potion") },
        budget = { I("Elixir of Sages", 2, "elixir:intellect spirit", "Does little on top of Arcane Intellect or Divine Spirit."), I("Lesser Mana Oil", 2, "weapon"), I("Major Mana Potion", 2, "potion") },
    },
    tank = {
        label = "Tank",
        best = { I("Flask of the Titans", 1, "flask"), I("Elixir of the Phalanx", 2, "elixir:armor"), I("Elixir of the Mongoose", 2, "elixir:agility crit", "For threat."), I("Dirge's Kickin' Chimaerok Chops", 2, "food", "Or Savory Turtle Stew."),
            I("$stone", 2, "weapon"), I("Greater Stoneshield Potion", 3, "potion") },
        next = { I("Elixir of the Phalanx", 2, "elixir:armor"), I("Elixir of the Mongoose", 2, "elixir:agility crit", "For threat."), I("Savory Turtle Stew", 2, "food"), I("$stone", 2, "weapon"), I("Greater Stoneshield Potion", 2, "potion") },
        budget = { I("Elixir of the Phalanx", 2, "elixir:armor"), I("Savory Turtle Stew", 2, "food"), I("$stone", 2, "weapon") },
    },
}
local PVP = {
    best = { I("Free Action Potion", 3, "potion", "Immune to stuns and slows."), I("Swiftness Potion", 3, "potion"), I("Major Healing Potion", 5, "potion"), I("Limited Invulnerability Potion", 2, "potion", "Against melee."),
        I("Major Healthstone", 2, "stone", "A warlock makes these: ask one. It has its own cooldown, so use it right after a potion.") },
    next = { I("Free Action Potion", 3, "potion", "Immune to stuns and slows."), I("Swiftness Potion", 2, "potion"), I("Major Healing Potion", 5, "potion"), I("Major Healthstone", 2, "stone", "A warlock makes these: ask one.") },
    budget = { I("Free Action Potion", 2, "potion", "Immune to stuns and slows."), I("Major Healing Potion", 3, "potion") },
}
-- class -> { { spec, role, school elixir or stone } }. Hybrids the guide leaves to their own pages use the closest role.
ns.SPECS = {
    WARRIOR = { { "Arms", "strength" }, { "Fury", "strength" }, { "Protection", "tank", "Dense Sharpening Stone" } },
    PALADIN = { { "Holy", "healer" }, { "Protection", "tank", "Dense Weightstone" }, { "Retribution", "strength" } },
    HUNTER = { { "Beast Mastery", "hunter" }, { "Marksmanship", "hunter" }, { "Survival", "hunter" } },
    ROGUE = { { "Assassination", "agility" }, { "Combat", "agility" }, { "Subtlety", "agility" } },
    PRIEST = { { "Discipline", "healer" }, { "Holy", "healer" }, { "Shadow", "caster", "Elixir of Shadow Power" } },
    SHAMAN = { { "Elemental", "caster", "Elixir of Nature Power" }, { "Enhancement", "strength" }, { "Restoration", "healer" } },
    MAGE = { { "Arcane", "caster", "Elixir of the Owl" }, { "Fire", "caster", "Elixir of the Owl" }, { "Frost", "caster", "Elixir of the Owl" } },
    WARLOCK = { { "Affliction", "caster", "Elixir of Shadow Power" }, { "Demonology", "caster", "Elixir of Shadow Power" }, { "Destruction", "caster", "Elixir of Shadow Power" } },
    DRUID = { { "Balance", "caster", "Elixir of Nature Power" }, { "Feral", "strength" }, { "Feral tank", "tank", "Dense Weightstone" }, { "Restoration", "healer" } },
}
ns.CLASSES = { "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "SHAMAN", "MAGE", "WARLOCK", "DRUID" }
ns.TIERS = { { "best", "Best" }, { "next", "Next best for the gold" }, { "budget", "Budget" } }
local function pretty(c) return c:sub(1, 1) .. c:sub(2):lower() end
ns.ClassName = pretty

-- This character's choice: { class, spec (index), tier, raids }
function ns.KitChoice()
    if type(ns.DB.kit) ~= "table" then ns.DB.kit = {} end
    local k = ns.DB.kit[ns.char or "?"]
    if not k then
        local class = UnitClass and select(2, UnitClass("player")) or "WARRIOR"
        k = { class = ns.SPECS[class] and class or "WARRIOR", spec = 1, tier = "best", raids = 2 }
        ns.DB.kit[ns.char or "?"] = k
    end
    return k
end
function ns.KitSpecName(k) k = k or ns.KitChoice(); local s = ns.SPECS[k.class][k.spec] or ns.SPECS[k.class][1]; return s[1] .. " " .. pretty(k.class), s end

-- Only one of each place: one flask, one food, one weapon oil or stone, one elixir per stat and only one crit elixir.
function ns.KitStack(list)
    local used, out, dropped = {}, {}, {}
    for _, x in ipairs(list) do
        local keys = {}
        if x.slot == "potion" then keys = {}
        elseif x.slot:find("^elixir:") then
            for word in x.slot:sub(8):gmatch("%S+") do keys[#keys + 1] = "elixir:" .. word end
        else keys = { x.slot } end
        local clash
        for _, key in ipairs(keys) do if used[key] then clash = used[key] end end
        if clash then dropped[#dropped + 1] = ("%s left out: it takes the same place as %s."):format(x.name, clash)
        else for _, key in ipairs(keys) do used[key] = x.name end; out[#out + 1] = x end
    end
    return out, dropped
end

local function held(id) local x = id and id > 0 and ns.AllStock()[id]; return x and x.total or 0 end
-- The rows for one kind: "pve" or "pvp". Each row: { id, name, n, each, cost, have, target, short, effect, note, craft = who can make it }
function ns.KitRows(kind, k)
    k = k or ns.KitChoice()
    local _, spec = ns.KitSpecName(k)
    local list = kind == "pvp" and PVP[k.tier] or ROLES[spec[2]][k.tier]
    local named = {}
    for _, x in ipairs(list) do
        local name = x.name == "$school" and (spec[3] or "Elixir of the Owl") or x.name == "$stone" and (spec[3] or "Dense Sharpening Stone") or x.name
        named[#named + 1] = { name = name, n = x.n, slot = x.slot, note = x.note }
    end
    local kept, dropped = ns.KitStack(named)
    local out, total = {}, 0
    for _, x in ipairs(kept) do
        local id = ns.IdFromName(x.name)
        id = id > 0 and id or nil
        local d = id and ns.Item(id)
        local each = d and d.min > 0 and d.min or id and ns.VendorPrice(id) or 0
        local target = x.n * math.max(1, num(k.raids))
        local have = held(id)
        local craft
        if id then for _, way in ipairs(ns.Recipes(id)) do local s, who = ns.RecipeState(way[3], id, way[4]); if s == "known" or s == "unread" then craft = who end end end
        local free = x.slot == "stone"                                        -- healthstones: a warlock makes them, nobody sells them
        local r = { id = id, name = x.name, n = x.n, each = each, have = have, target = target, short = free and 0 or math.max(0, target - have), effect = id and ns.Effect(id), note = x.note, craft = craft, free = free }
        r.cost = each * r.short
        total = total + each * x.n
        out[#out + 1] = r
    end
    return out, total, dropped
end

-- Plans the gap: crafts for what your characters make, a shopping line for the rest. Returns a message.
function ns.KitPlan(k)
    local made, buy, none = {}, {}, {}
    for _, kind in ipairs({ "pve", "pvp" }) do
        for _, r in ipairs((ns.KitRows(kind, k))) do
            if r.short > 0 then
                if r.craft and r.id then ns.AddJob(r.id, r.short); made[#made + 1] = r.short .. " " .. r.name
                elseif r.id and r.each > 0 then buy[#buy + 1] = r.short .. " " .. r.name
                else none[#none + 1] = r.name end
            end
        end
    end
    local t = {}
    if #made > 0 then t[#t + 1] = "Added to your crafting list: " .. table.concat(made, ", ") .. "." end
    if #buy > 0 then t[#t + 1] = "Buy on the auction house: " .. table.concat(buy, ", ") .. "." end
    if #none > 0 then t[#t + 1] = "No price for: " .. table.concat(none, ", ") .. "." end
    return #t > 0 and table.concat(t, " ") or "You have the whole kit already."
end
