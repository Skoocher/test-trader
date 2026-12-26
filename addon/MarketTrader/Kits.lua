-- Consumable kits for each class and spec: raids (PvE) beside battlegrounds (PvP), in three tiers. Flasks are counted from
-- your raid nights, as they last 2 hours and survive death. Everything else is how many you want to carry.
-- Edit the lists below if you want different items; the names must match the game's.
--
-- Sources, checked 19 Dec 2026. Where they disagree, both items are offered and the cheaper one is picked:
--   RankedBoost, WoW Forever consumables by class (checked 9 Dec 2026), https://rankedboost.com/world-of-warcraft/forever/buffs/consumables/
--   ConquestCapped, WoW Forever Raid Consumables Guide (updated 16 Dec 2026), https://conquestcapped.com/guides/wow-forever/raid-consumables/
--   Icy Veins, WoW Forever Feral Druid and Subtlety Rogue consumables (updated 12 Dec 2026), https://www.icy-veins.com/wow-forever/
--   Warcraft Tavern, WoW Forever Balance Druid consumables, https://www.warcrafttavern.com/forever/guides/balance-druid-enchants-consumables/
--   Item tooltips from the Forever item database (metaforge.app): Mighty Rage Potion is Warrior and Druid only in Forever; durations
--   changed in the 14 and 15 Dec 2026 hotfixes, so the addon reads them from the game and these are only used until it has.
--   Blasted Lands buffs: Gamingcy, WoW Forever Blasted Lands Buffs Guide (9 Dec 2026).
--
-- Stacking: one flask. One elixir per stat; only one 2% crit counts. One Well Fed food. One alcohol. One oil or stone per weapon.
-- One Blasted Lands buff (carry one of each, 1 hour cooldown). Potions share a 2 minute cooldown; runes, healthstones and Thistle Tea
-- share another. Natural flasks give 30 Stamina anywhere and their 2% only on Mount Hyjal, in Hyjal Summit and the Barrow Deeps.
local _, ns = ...
local num = ns.num

-- What each kind lasts (minutes) until the game has told us, and how many to carry until you say.
local LASTS = { flask = 120, elixir = 60, food = 15, alcohol = 15, firewater = 30, weapon = 30, blasted = 60 }
local CARRY = { flask = 2, elixir = 5, food = 10, alcohol = 5, firewater = 5, weapon = 4, potion = 10, rune = 10, tea = 10, stone = 0 }
local SHORT = { ["Elixir of Shadow Power"] = 30, ["Elixir of Nature Power"] = 30, ["Elixir of Fire Power"] = 30, ["Elixir of Frost Power"] = 30, ["Greater Cleric's Elixir"] = 30,
    ["Greater Mageblood Elixir"] = 30, ["Elixir of the Phalanx"] = 30, ["Arcane Elixir"] = 30 }
-- What each food gives, so "cheapest" only compares foods for the same stat.
local FOOD = { ["Smoked Desert Dumplings"] = "Strength", ["Steaming Stag Steak"] = "Strength", ["Bear Bruscitti"] = "Strength", ["Swiftstrike Steak"] = "Agility", ["Flank au Poivre"] = "Agility",
    ["Grilled Squid"] = "crit", ["Mightfish Steak"] = "attack power", ["Lobster Stew"] = "spell damage", ["Baked Salmon"] = "spell damage", ["Sage's Tea"] = "healing",
    ["Sunny Tea"] = "healing", ["Triage Tea"] = "healing", ["Soaring Pamplona"] = "healing", ["Bat Hachee"] = "healing", ["Dirge's Kickin' Chimaerok Chops"] = "Stamina", ["Savory Turtle Stew"] = "Stamina" }
local RAIDS = { { "ony", "Onyxia's Lair" }, { "hyjal", "Hyjal Summit" }, { "barrow", "Barrow Deeps" }, { "mount", "Mount Hyjal" } }
ns.RAIDS = RAIDS
local NATURE = { hyjal = true, barrow = true, mount = true }

-- The Blasted Lands buffs: parts handed to a Bloodmage at the north entrance of the Blasted Lands.
ns.BLASTED = {
    { "R.O.I.D.S.", "+25 Strength", "Drazial", { "Snickerfang Jowl", 3, "Blasted Boar Lung", 2, "Scorpok Pincer", 1 } },
    { "Ground Scorpok Assay", "+25 Agility", "Drazial", { "Scorpok Pincer", 3, "Vulture Gizzard", 2, "Blasted Boar Lung", 1 } },
    { "Lung Juice Cocktail", "+25 Stamina", "Drazial", { "Blasted Boar Lung", 3, "Scorpok Pincer", 2, "Basilisk Brain", 1 } },
    { "Cerebral Cortex Compound", "+25 Intellect", "Lynnore", { "Basilisk Brain", 10, "Vulture Gizzard", 2 } },
    { "Gizzard Gum", "+25 Spirit", "Lynnore", { "Vulture Gizzard", 10, "Snickerfang Jowl", 2 } },
}
local function blasted(name) for i, b in ipairs(ns.BLASTED) do if b[1] == name then return b, i end end end

-- A slot: { key, kind, options = { names }, note, core = in the budget kit, off = left out unless you tick it, only = classes, pair = true }
local function S(key, kind, options, x) x = x or {}; x.key, x.kind, x.options = key, kind, options; return x end
local MELEE_FLASK = { ony = { "Flask of the Titans", "Flask of Natural Aggression" }, nature = { "Flask of Natural Aggression", "Flask of Natural Accuracy", "Flask of Natural Swiftness", "Flask of Natural Precision", "Flask of the Titans" } }
local FLASK = {
    melee = MELEE_FLASK,
    tank = { ony = { "Flask of the Titans", "Flask of Chromatic Resistance", "Flask of Natural Precision" }, nature = { "Flask of Natural Precision", "Flask of the Titans" } },
    caster = { ony = { "Flask of Supreme Power", "Flask of Chromatic Resistance" }, nature = { "Flask of Supreme Power" } },
    healer = { ony = { "Flask of Distilled Wisdom", "Flask of Chromatic Resistance" }, nature = { "Flask of Distilled Wisdom" } },
}
local STRENGTH_PAIR = { { "Elixir of the Mongoose", "Elixir of Greater Strength" }, { "Elixir of the Grizzly", "Elixir of Greater Agility" } }
local WEAPON = { "Elemental Sharpening Stone", "Dense Sharpening Stone", "Dense Weightstone" }
local ROLES = {
    strength = { label = "Strength melee", flask = "melee", slots = {
        S("pair", "elixir", STRENGTH_PAIR, { pair = true, core = true, note = "Strength, Agility and 2% crit. The crit counts once, so the cheaper pair is used." }),
        S("fire", "firewater", { "Distilled Firewater", "Winterfall Firewater" }, { cheap = true, note = "+35 attack power. Both give the same buff." }),
        S("food", "food", { "Smoked Desert Dumplings", "Steaming Stag Steak", "Bear Bruscitti", "Mightfish Steak", "Grilled Squid" }, { core = true }),
        S("alcohol", "alcohol", { "Rumsey Rum Black Label", "Gordok Green Grog" }, { off = true }),
        S("weapon", "weapon", WEAPON, { core = true }),
        S("frenzy", "potion", { "Major Frenzy Potion" }),
        S("rage", "potion", { "Mighty Rage Potion" }, { only = { WARRIOR = true, DRUID = true } }),
    } },
    cat = { label = "Feral cat", flask = "melee", slots = {
        S("pair", "elixir", STRENGTH_PAIR, { pair = true, core = true, note = "Strength, Agility and 2% crit. The crit counts once, so the cheaper pair is used." }),
        S("fire", "firewater", { "Distilled Firewater", "Winterfall Firewater" }, { cheap = true, note = "+35 attack power. Both give the same buff." }),
        S("food", "food", { "Swiftstrike Steak", "Flank au Poivre", "Steaming Stag Steak", "Bear Bruscitti", "Smoked Desert Dumplings", "Grilled Squid", "Mightfish Steak" }, { core = true }),
        S("alcohol", "alcohol", { "Rumsey Rum Black Label", "Gordok Green Grog" }, { off = true }),
        S("weapon", "weapon", { "Dense Sharpening Stone", "Dense Weightstone", "Elemental Sharpening Stone" }, { core = true, note = "Sharpening stone for a polearm, weightstone for a mace or staff." }),
        S("rage", "potion", { "Mighty Rage Potion" }, { note = "In Cat Form only its +60 Strength counts; the rage is wasted." }),
        S("frenzy", "potion", { "Major Frenzy Potion" }),
        S("tea", "tea", { "Thistle Tea" }, { note = "100 energy. It shares a cooldown with runes, not with potions." }),
        S("rune", "rune", { "Demonic Rune", "Dark Rune" }, { off = true, note = "Mana for shifting. Shares the Thistle Tea cooldown." }),
    } },
    agility = { label = "Agility melee", flask = "melee", slots = {
        S("mongoose", "elixir", { "Elixir of the Mongoose" }, { core = true }),
        S("fire", "firewater", { "Distilled Firewater", "Winterfall Firewater" }, { cheap = true, note = "+35 attack power. Both give the same buff." }),
        S("food", "food", { "Swiftstrike Steak", "Flank au Poivre", "Grilled Squid", "Mightfish Steak" }, { core = true }),
        S("alcohol", "alcohol", { "Rumsey Rum Black Label", "Gordok Green Grog" }, { off = true }),
        S("weapon", "weapon", { "Elemental Sharpening Stone", "Dense Sharpening Stone" }, { core = true, note = "A stone and a poison compete for the same hand." }),
        S("frenzy", "potion", { "Major Frenzy Potion" }),
        S("tea", "tea", { "Thistle Tea" }, { note = "100 energy. It shares a cooldown with runes, not with potions." }),
    } },
    hunter = { label = "Hunter", flask = "melee", slots = {
        S("mongoose", "elixir", { "Elixir of the Mongoose" }, { core = true }),
        S("food", "food", { "Swiftstrike Steak", "Flank au Poivre", "Grilled Squid", "Mightfish Steak" }, { core = true }),
        S("alcohol", "alcohol", { "Rumsey Rum Black Label", "Gordok Green Grog" }, { off = true }),
        S("frenzy", "potion", { "Major Frenzy Potion" }),
        S("mana", "potion", { "Major Mana Potion" }),
    } },
    tank = { label = "Tank", flask = "tank", slots = {
        S("phalanx", "elixir", { "Elixir of the Phalanx" }, { core = true }),
        S("troll", "elixir", { "Major Troll's Blood Elixir" }),
        S("brute", "elixir", { "Elixir of Brute Force" }, { core = true }),
        S("food", "food", { "Dirge's Kickin' Chimaerok Chops", "Savory Turtle Stew" }, { core = true }),
        S("alcohol", "alcohol", { "Rumsey Rum Black Label", "Gordok Green Grog" }),
        S("weapon", "weapon", { "Dense Sharpening Stone", "Dense Weightstone", "Elemental Sharpening Stone" }, { off = true }),
        S("stoneshield", "potion", { "Greater Stoneshield Potion" }),
        S("fireprot", "potion", { "Greater Fire Protection Potion" }),
        S("healing", "potion", { "Major Healing Potion" }),
        S("rage", "potion", { "Mighty Rage Potion" }, { only = { WARRIOR = true, DRUID = true } }),
    } },
    caster = { label = "Caster", flask = "caster", slots = {
        S("arcane", "elixir", { "Greater Arcane Elixir", "Arcane Elixir" }, { core = true }),
        S("school", "elixir", {}, { school = true }),
        S("owl", "elixir", { "Elixir of the Owl" }),
        S("food", "food", { "Lobster Stew", "Baked Salmon", "Sage's Tea", "Sunny Tea" }, { core = true, main = 2, note = "Teas give healing power and mana while you eat, not spell damage." }),
        S("weapon", "weapon", { "Brilliant Wizard Oil", "Wizard Oil" }, { core = true }),
        S("spell", "potion", { "Major Spellblasting Potion" }),
        S("mana", "potion", { "Major Mana Potion" }),
        S("rune", "rune", { "Demonic Rune", "Dark Rune" }),
    } },
    healer = { label = "Healer", flask = "healer", slots = {
        S("cleric", "elixir", { "Greater Cleric's Elixir" }, { core = true }),
        S("mageblood", "elixir", { "Greater Mageblood Elixir" }, { core = true }),
        S("owl", "elixir", { "Elixir of the Owl" }),
        S("food", "food", { "Sage's Tea", "Soaring Pamplona", "Bat Hachee", "Sunny Tea", "Triage Tea" }, { core = true }),
        S("weapon", "weapon", { "Brilliant Mana Oil", "Lesser Mana Oil" }, { core = true }),
        S("mender", "potion", { "Major Mender's Potion" }),
        S("mana", "potion", { "Major Mana Potion" }),
        S("rune", "rune", { "Dark Rune", "Demonic Rune" }),
    } },
}
local BLASTED_FOR = { strength = 1, cat = 1, agility = 2, hunter = 2, tank = 3, caster = 4, healer = 4 }
local PVP = { slots = {
    S("free", "potion", { "Free Action Potion" }, { core = true, note = "Immune to stuns and slows." }),
    S("swift", "potion", { "Swiftness Potion" }),
    S("healing", "potion", { "Major Healing Potion" }, { core = true }),
    S("invuln", "potion", { "Limited Invulnerability Potion" }, { note = "Against melee." }),
    S("rage", "potion", { "Mighty Rage Potion" }, { only = { WARRIOR = true, DRUID = true } }),
    S("tea", "tea", { "Thistle Tea" }, { only = { ROGUE = true, DRUID = true }, note = "100 energy." }),
    S("healthstone", "stone", { "Major Healthstone" }, { note = "A warlock makes these: ask one. It shares a cooldown with runes, so use it right after a potion." }),
} }

-- class -> { { spec, role, school elixir } }. Retribution and Enhancement use the strength melee list, as the guides do.
ns.SPECS = {
    WARRIOR = { { "Arms", "strength" }, { "Fury", "strength" }, { "Protection", "tank" } },
    PALADIN = { { "Holy", "healer" }, { "Protection", "tank" }, { "Retribution", "strength" } },
    HUNTER = { { "Beast Mastery", "hunter" }, { "Marksmanship", "hunter" }, { "Survival", "hunter" } },
    ROGUE = { { "Assassination", "agility" }, { "Combat", "agility" }, { "Subtlety", "agility" } },
    PRIEST = { { "Discipline", "healer" }, { "Holy", "healer" }, { "Shadow", "caster", "Elixir of Shadow Power" } },
    SHAMAN = { { "Elemental", "caster", "Elixir of Nature Power" }, { "Enhancement", "strength" }, { "Restoration", "healer" } },
    MAGE = { { "Arcane", "caster" }, { "Fire", "caster", "Elixir of Fire Power" }, { "Frost", "caster", "Elixir of Frost Power" } },
    WARLOCK = { { "Affliction", "caster", "Elixir of Shadow Power" }, { "Demonology", "caster", "Elixir of Shadow Power" }, { "Destruction", "caster", "Elixir of Shadow Power" } },
    DRUID = { { "Balance", "caster", "Elixir of Nature Power" }, { "Feral", "cat" }, { "Feral tank", "tank" }, { "Restoration", "healer" } },
}
ns.CLASSES = { "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "SHAMAN", "MAGE", "WARLOCK", "DRUID" }
ns.TIERS = { { "best", "Best" }, { "next", "Next best for the gold" }, { "budget", "Budget" } }
local function pretty(c) return c:sub(1, 1) .. c:sub(2):lower() end
ns.ClassName = pretty

---------------------------------------------------------------------------------------------------
-- Your choices: class, spec, tier, raid, raid nights and hours. Ticks, switches and carry amounts are kept per character and spec.

function ns.KitChoice()
    if type(ns.DB.kit) ~= "table" then ns.DB.kit = {} end
    local k = ns.DB.kit[ns.char or "?"]
    if not k then
        local class = UnitClass and select(2, UnitClass("player")) or "WARRIOR"
        k = { class = ns.SPECS[class] and class or "WARRIOR", spec = 1, tier = "best", raids = 2 }
        ns.DB.kit[ns.char or "?"] = k
    end
    k.raid, k.hours, k.raids = k.raid or "ony", k.hours or 3, k.raids or 2
    k.set = type(k.set) == "table" and k.set or {}
    return k
end
function ns.KitSpecName(k) k = k or ns.KitChoice(); local s = ns.SPECS[k.class][k.spec] or ns.SPECS[k.class][1]; return s[1] .. " " .. pretty(k.class), s end
function ns.RaidName(k) for _, r in ipairs(RAIDS) do if r[1] == (k or ns.KitChoice()).raid then return r[2] end end return "Onyxia's Lair" end
-- This spec's own settings: { on = { [key] = true/false }, pick = { [key] = option }, carry = { [name] = n } }
local function mine(k)
    local _, spec = ns.KitSpecName(k)
    local key = k.class .. ":" .. spec[1]
    k.set[key] = type(k.set[key]) == "table" and k.set[key] or {}
    local m = k.set[key]
    m.on, m.pick, m.carry = m.on or {}, m.pick or {}, m.carry or {}
    return m
end

-- How long one lasts, in minutes: from the item's own tooltip once the game has it, else the lists above.
function ns.Minutes(id, name, kind)
    local e = id and ns.Effect(id)
    local h, m = e and e:match(", (%d+) h$"), e and e:match(", (%d+) min$")
    if h then return tonumber(h) * 60, true end
    if m then return tonumber(m), true end
    return SHORT[name] or LASTS[kind], false
end
local function gourmand() local L = ns.DB.legacy[ns.char or "?"] or {}; return num(L.gourmand or L.setGourmand) end

-- How many of something this character carries, found by its name (for things the price list doesn't have).
function ns.InBagsByName(name)
    local n = 0
    for bag = 0, 4 do
        for slot = 1, num(C_Container.GetContainerNumSlots(bag)) do
            local c = C_Container.GetContainerItemInfo(bag, slot)
            if c and ns.Plain(c.itemName) == name then n = n + math.max(1, num(c.stackCount)) end
        end
    end
    return n
end
-- What you hold for the kit: every character's bags, bank and mailbox, the post, and crafts on your list. Not what's on auction.
local function held(id)
    if not id then return 0 end
    local n = ns.OnTheWay(id)
    for _, h in ipairs(ns.Holders(id, true)) do n = n + h[2] end
    for _, j in ipairs(ns.DB.queue) do if j.id == id and not j.sub then n = n + math.floor(j.left * j.per + 1e-9) end end
    return n
end
ns.KitHeld = held
local function price(id)
    if not id then return 0, 0 end
    local d = ns.Item(id)
    if d and d.min > 0 then return d.min, d.usual > 0 and d.usual or d.min end
    local v = ns.VendorPrice(id)
    if v then return v, v end
    local m = ns.MatsCost and ns.MatsCost(id)
    if m and m.cost > 0 and #m.missing == 0 then return m.each, m.each end
    return 0, 0
end
-- What each one really costs when you buy n: the listings in order, not just the cheapest one.
local function costEach(id, n)
    local d = id and ns.Item(id)
    if d and d.min > 0 and ns.CostOf then return ns.CostOf(id, math.max(1, n)) / math.max(1, n) end
    return (price(id))
end
local function sells(id) local d = id and ns.Item(id); return d and num(d.rate or d.sold) or 0 end
-- a is the better buy than b: cheaper by more than 5%, or within 5% and it sells more.
local function better(a, b)
    if a.hour < b.hour * .95 then return true end
    if b.hour < a.hour * .95 then return false end
    if a.sold ~= b.sold then return a.sold > b.sold end
    return a.hour < b.hour
end
local function idOf(name)
    local id = ns.IdFromName(name)
    return id > 0 and id or nil
end
local function crafter(id)
    for _, way in ipairs(id and ns.Recipes(id) or {}) do local s, who = ns.RecipeState(way[3], id, way[4]); if s == "known" or s == "unread" then return who end end
end

-- 133. Which items do the same job, worked out from what each one does (the game's own text, "+20 Agility"), so a new
-- food, elixir or stone with the same buff joins a slot without anyone adding it to the lists above.
local function buffKey(id)
    local e = id and ns.Effect(id)
    if not e then return nil end
    e = e:lower():gsub(", %d+ [hmin]+$", ""):gsub("%s+", " "):gsub("^%s+", ""):gsub("%s+$", "")
    return e ~= "" and e or nil
end
local byBuff, byBuffAt
local function sameBuff(id)
    local key = buffKey(id)
    if not key then return {} end
    if not byBuff or byBuffAt ~= MarketTrader_Data.ts then
        byBuff, byBuffAt = {}, MarketTrader_Data.ts
        for i, d in pairs(MarketTrader_Data.items or {}) do
            local class = C_Item.GetItemInfoInstant and select(6, C_Item.GetItemInfoInstant(i))
            if num(class) == 0 then                                                    -- consumables only
                local k = buffKey(i)
                if k then byBuff[k] = byBuff[k] or {}; table.insert(byBuff[k], i) end
            end
        end
    end
    return byBuff[key] or {}
end
ns.KitSameBuff = sameBuff
-- A slot's choices: the lists' names, then anything else with the same buff as one of them.
local function widen(options, kind)
    if kind == "blasted" or kind == "stone" then return options end
    local out, seen = {}, {}
    for _, name in ipairs(options) do out[#out + 1] = name; seen[name] = true end
    for _, name in ipairs(options) do
        local id = ns.IdFromName(name)
        for _, other in ipairs(id and id > 0 and sameBuff(id) or {}) do
            local n2 = ns.GoodName(other)
            if not seen[n2] then seen[n2] = true; out[#out + 1] = n2; if FOOD[name] and not FOOD[n2] then FOOD[n2] = FOOD[name] end end
        end
    end
    return out
end
ns.KitWiden = widen

-- One line of the kit.
local function line(m, slot, name, kind, k, extra)
    local id = idOf(name)
    local each, usual = price(id)
    local mins, read = ns.Minutes(id, name, kind)
    if kind == "food" and mins then mins = math.floor(mins * (1 + .33 * gourmand()) + .5) end
    local r = { key = slot.key, slot = slot, name = name, id = id, kind = kind, each = each, usual = usual, minutes = mins, read = read, note = slot.note, craft = crafter(id), have = held(id), effect = id and ns.Effect(id) }
    if extra then for a, b in pairs(extra) do r[a] = b end end
    if kind == "stone" then r.carry, r.free = 0, true
    else r.carry = m.carry[name] or CARRY[kind] or 5 end
    return r
end

-- The kit's lines for "pve" or "pvp", with what each costs, and totals. Also gives the lines left out and the other elixir pair.
function ns.KitLines(kind, k)
    k = k or ns.KitChoice()
    local m = mine(k)
    local _, spec = ns.KitSpecName(k)
    local role = kind == "pvp" and PVP or ROLES[spec[2]]
    local out, tier = {}, k.tier
    local function on(slot)
        if m.on[(kind == "pvp" and "pvp:" or "") .. slot.key] ~= nil then return m.on[(kind == "pvp" and "pvp:" or "") .. slot.key] end
        if slot.off then return false end
        if tier == "budget" then return slot.core and true or false end
        if tier == "next" and slot.kind == "flask" then return false end
        return true
    end
    local slots = {}
    if kind == "pve" then
        local f = FLASK[role.flask]
        slots[#slots + 1] = S("flask", "flask", NATURE[k.raid] and f.nature or f.ony,
            { note = NATURE[k.raid] and role.flask ~= "caster" and role.flask ~= "healer" and "Natural flasks give their 2% only here, in Hyjal and the Barrow Deeps. Aggression for crit (hit capped), Accuracy if short of hit, Swiftness for haste, Precision for tanks." or nil })
    end
    for _, s in ipairs(role.slots) do
        if (not s.only or s.only[k.class]) and not (s.school and not spec[3]) then
            if s.school then s = S("school", "elixir", { spec[3] }) end
            slots[#slots + 1] = s
        end
    end
    if kind == "pve" then slots[#slots + 1] = S("blasted", "blasted", {}, { off = true }) end
    local other
    for _, s in ipairs(slots) do
        local pkey = (kind == "pvp" and "pvp:" or "") .. s.key
        local isOn = on(s)
        if s.key == "blasted" then
            local b = ns.BLASTED[m.pick[pkey] or BLASTED_FOR[spec[2]]] or ns.BLASTED[1]
            local parts, cost, usual = {}, 0, 0
            for i = 1, #b[4], 2 do
                local pid = idOf(b[4][i])
                local each, u = price(pid)
                parts[#parts + 1] = { id = pid, name = b[4][i], n = b[4][i + 1], each = each, have = held(pid) }
                cost, usual = cost + each * b[4][i + 1], usual + u * b[4][i + 1]
            end
            local r = line(m, s, b[1], "blasted", k, { parts = parts, giver = b[3], stat = b[2], options = #ns.BLASTED })
            if not r.id then r.have = ns.InBagsByName and ns.InBagsByName(b[1]) or 0 end        -- it binds when you get it, so it isn't in the price list
            r.each, r.usual, r.carry, r.fixed = cost, usual, 1, "one"
            r.note = ("%s for an hour. Hand the parts to Bloodmage %s at the north entrance of the Blasted Lands. You can carry one, and it's lost on death."):format(b[2], b[3])
            r.on = isOn; out[#out + 1] = r
        elseif s.pair then
            -- The cheaper pair per hour, or the one you switched to.
            local best, cost = nil, {}
            local rank = {}
            for i, p in ipairs(s.options) do
                local c, ok, sold = 0, true, math.huge
                for _, name in ipairs(p) do
                    local id = idOf(name); local mins = ns.Minutes(id, name, "elixir")
                    local n = math.max(1, (m.carry[name] or CARRY.elixir or 5) - held(id))
                    local each = costEach(id, n)
                    if each <= 0 then ok = false end
                    c = c + each / math.max(1, mins) * 60
                    sold = math.min(sold, sells(id))
                end
                cost[i] = ok and c or math.huge
                rank[i] = { hour = cost[i], sold = sold }
                if not best or better(rank[i], rank[best]) then best = i end
            end
            local pick = m.pick[pkey] or best
            local o = pick == 1 and 2 or 1
            other = { names = s.options[o], cost = cost[o], mine = cost[pick], chosen = pick == best }
            for j, name in ipairs(s.options[pick]) do
                local r = line(m, s, name, "elixir", k, { options = #s.options, pairCost = cost[pick], pairOther = other, pairPart = j, pick = pick })
                r.on = isOn; out[#out + 1] = r
            end
        elseif #s.options > 0 then
            -- One of several: the one you switched to. Otherwise the guides' first choice, except that (132) choices with the
            -- same buff as it go by what you already carry enough of, then the cheapest per hour; foods for the same stat, the
            -- two firewaters, and anything in the budget kit go by the cheapest too.
            local options = widen(s.options, s.kind)
            s = S(s.key, s.kind, options, setmetatable({ key = s.key, kind = s.kind, options = options }, { __index = s }))
            local pick, all = m.pick[pkey], {}
            for i, name in ipairs(s.options) do
                local id = idOf(name); local mins = ns.Minutes(id, name, s.kind) or 60
                local each = costEach(id, math.max(1, (m.carry[name] or CARRY[s.kind] or 5) - held(id)))
                all[i] = { name = name, each = each, hour = each > 0 and each / math.max(1, mins) * 60 or math.huge, sold = sells(id), id = id, buff = buffKey(id),
                    full = held(id) >= (m.carry[name] or CARRY[s.kind] or 5) }
            end
            if not pick then
                pick = 1
                if s.kind == "elixir" and tier == "budget" and #s.options > 1 then pick = 2                  -- budget: Arcane Elixir
                elseif s.kind == "food" or s.cheap or tier == "budget" and s.kind == "weapon" then
                    local want = FOOD[s.options[1]]
                    for i, o in ipairs(all) do
                        if (s.kind ~= "food" or FOOD[o.name] == want) and better(o, all[pick]) then pick = i end
                    end
                end
                -- the same buff as the pick: carry enough of one already? that one. Otherwise the cheapest.
                local key = all[pick] and (all[pick].buff or (s.kind == "food" and FOOD[all[pick].name] and "food:" .. FOOD[all[pick].name]))
                if key then
                    local function same(o) return (o.buff or (s.kind == "food" and FOOD[o.name] and "food:" .. FOOD[o.name])) == key end
                    local full
                    for i, o in ipairs(all) do if same(o) and o.full then full = full or i end end
                    if full then pick = full
                    else for i, o in ipairs(all) do if same(o) and better(o, all[pick]) then pick = i end end end
                end
            end
            pick = math.min(pick, #s.options)
            local r = line(m, s, s.options[pick], s.kind, k, { options = #s.options, pick = pick, all = all, gives = FOOD[s.options[pick]] })
            r.on = isOn; out[#out + 1] = r
        end
    end
    -- Totals: flasks for your raid nights, and topping up what you carry, now and at usual prices.
    local t = { flasks = 0, now = 0, usual = 0 }
    for _, r in ipairs(out) do
        r.get = r.free and 0 or math.max(0, r.carry - r.have)
        if r.parts then
            r.get = math.max(0, 1 - r.have)
            r.cost, r.costUsual = 0, 0
            for _, p in ipairs(r.parts) do p.get = math.max(0, p.n * r.get - p.have); r.cost = r.cost + p.get * p.each end
            r.costUsual = r.get * r.usual
        else
            local d = r.id and ns.Item(r.id)
            r.cost = r.get > 0 and d and d.min > 0 and ns.CostOf(r.id, r.get) or r.get * r.each          -- the listings it takes, not just the cheapest
            r.costUsual = r.get * r.usual
        end
        if r.on then
            if r.kind == "flask" then t.flasks = t.flasks + r.cost else t.now, t.usual = t.now + r.cost, t.usual + r.costUsual end
        end
    end
    return out, t, other
end

-- Changing a line: tick it in or out, switch to the next option, or set how many to carry.
function ns.KitToggle(kind, key, k) k = k or ns.KitChoice(); local m = mine(k); local pk = (kind == "pvp" and "pvp:" or "") .. key
    local cur; for _, r in ipairs((ns.KitLines(kind, k))) do if r.key == key then cur = r.on end end
    m.on[pk] = not cur
end
function ns.KitSwitch(kind, key, k) k = k or ns.KitChoice(); local m = mine(k); local pk = (kind == "pvp" and "pvp:" or "") .. key
    for _, r in ipairs((ns.KitLines(kind, k))) do
        if r.key == key then
            local n = key == "blasted" and #ns.BLASTED or r.options or 1
            local cur = key == "blasted" and (m.pick[pk] or BLASTED_FOR[select(2, ns.KitSpecName(k))[2]]) or r.pick or 1
            m.pick[pk] = cur % n + 1
            return
        end
    end
end
function ns.KitCarry(name, n, k) local m = mine(k or ns.KitChoice()); m.carry[name] = n and math.max(0, math.min(999, math.floor(n))) or nil end

---------------------------------------------------------------------------------------------------
-- Planning: crafts for what your characters make, and buy steps on My list for the rest (only the shortfall), with the
-- Blasted Lands parts and a hand-in step.

local function buys() if type(ns.DB.kitBuy) ~= "table" then ns.DB.kitBuy = {} end ns.DB.kitBuy[ns.char or "?"] = ns.DB.kitBuy[ns.char or "?"] or {}; return ns.DB.kitBuy[ns.char or "?"] end
function ns.KitPlan(k)
    k = k or ns.KitChoice()
    local made, buy, none, B = {}, {}, {}, buys()
    for _, kind in ipairs({ "pve", "pvp" }) do
        for _, r in ipairs((ns.KitLines(kind, k))) do
            if r.on and r.get > 0 then
                if r.parts then
                    for _, p in ipairs(r.parts) do
                        if p.id and p.get > 0 then B[p.id] = math.max(B[p.id] or 0, p.n); buy[#buy + 1] = p.get .. " " .. p.name end
                    end
                    if type(ns.DB.kitHandin) ~= "table" then ns.DB.kitHandin = {} end
                    ns.DB.kitHandin[ns.char or "?"] = r.name
                elseif r.craft and r.id then ns.AddJob(r.id, r.get, "Kits"); made[#made + 1] = r.get .. " " .. r.name
                elseif r.id and r.each > 0 then B[r.id] = math.max(B[r.id] or 0, r.carry); buy[#buy + 1] = r.get .. " " .. r.name
                elseif not r.free then none[#none + 1] = r.name end
            end
        end
    end
    local t = {}
    if #made > 0 then t[#t + 1] = "Added to your crafting list: " .. table.concat(made, ", ") .. "." end
    if #buy > 0 then t[#t + 1] = "To buy, under Crafting > My list: " .. table.concat(buy, ", ") .. "." end
    if #none > 0 then t[#t + 1] = "No price for: " .. table.concat(none, ", ") .. "." end
    return #t > 0 and table.concat(t, " ") or "You carry the whole kit already."
end
-- What each character's kit still wants held: { [character] = { [id] = how many } }. Ones you now hold are dropped.
function ns.KitWants()
    local out = {}
    for who, list in pairs(type(ns.DB.kitBuy) == "table" and ns.DB.kitBuy or {}) do
        for id, n in pairs(list) do
            if held(id) >= n then list[id] = nil else out[who] = out[who] or {}; out[who][id] = n end
        end
    end
    return out
end
-- The hand-in step, once the parts are in your bags.
function ns.KitHandin(who)
    local name = type(ns.DB.kitHandin) == "table" and ns.DB.kitHandin[who]
    local b = name and blasted(name)
    if not b then return end
    local bid = idOf(b[1])
    if who == ns.char and (bid and num(C_Item.GetItemCount(bid)) > 0 or ns.InBagsByName(b[1]) > 0) then ns.DB.kitHandin[who] = nil; return end
    local all = true
    for i = 1, #b[4], 2 do
        local pid = idOf(b[4][i])
        local x = pid and ns.AllStock()[pid]
        local w = x and x.who[who]
        if not w or w[1] < b[4][i + 1] then all = false end
    end
    return b, all
end
function ns.ClearKitBuys() ns.DB.kitBuy, ns.DB.kitHandin = {}, {} end
