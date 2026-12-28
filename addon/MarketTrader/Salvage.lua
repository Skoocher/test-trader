-- 125/126. What gear disenchants into, with and without the Arcane Salvager, and what the Salvager really adds, learned
-- from your own disenchants. The table is the collector's (tracker/disenchant.py): Classic's item-level brackets with
-- community chances. The Salvager is a Forever camp station; its tooltip gives no figure, and the community's is a 50%
-- chance of one extra dust or essence (never a shard). That is where it starts, counted as if it were 50 disenchants.
local _, ns = ...
local num = ns.num
local WEAPON, ARMOR, UNCOMMON, RARE, EPIC, NEXUS = 2, 4, 2, 3, 4, 20725
local GREEN = {
    { 15, { 10940, 1, 2 }, { 10938, 1, 2 }, nil, { .80, .20, 0 }, { .20, .80, 0 } },
    { 20, { 10940, 2, 3 }, { 10939, 1, 2 }, 10978, { .75, .20, .05 }, { .20, .75, .05 } },
    { 25, { 10940, 4, 6 }, { 10998, 1, 2 }, 10978, { .75, .15, .10 }, { .15, .75, .10 } },
    { 30, { 11083, 1, 2 }, { 11082, 1, 2 }, 11084, { .75, .20, .05 }, { .20, .75, .05 } },
    { 35, { 11083, 2, 5 }, { 11134, 1, 2 }, 11138, { .75, .20, .05 }, { .20, .75, .05 } },
    { 40, { 11137, 1, 2 }, { 11135, 1, 2 }, 11139, { .75, .20, .05 }, { .20, .75, .05 } },
    { 45, { 11137, 2, 5 }, { 11174, 1, 2 }, 11177, { .75, .20, .05 }, { .20, .75, .05 } },
    { 50, { 11176, 1, 2 }, { 11175, 1, 2 }, 11178, { .75, .20, .05 }, { .20, .75, .05 } },
    { 55, { 11176, 2, 5 }, { 16202, 1, 2 }, 14343, { .75, .20, .05 }, { .22, .75, .03 } },
    { 60, { 16204, 1, 2 }, { 16203, 1, 2 }, 14344, { .75, .20, .05 }, { .22, .75, .03 } },
    { 65, { 16204, 2, 5 }, { 16203, 2, 3 }, 14344, { .75, .20, .05 }, { .22, .75, .03 } },
}
local BLUE = { { 25, 10978 }, { 30, 11084 }, { 35, 11138 }, { 40, 11139 }, { 45, 11177 }, { 50, 11178 }, { 55, 14343 }, { 65, 14344 } }
local PURPLE = { { 45, 11177, 2, 4 }, { 50, 11178, 2, 4 }, { 55, 14343, 2, 4 }, { 60, NEXUS, 1, 1 }, { 999, NEXUS, 1, 2 } }
local DUST = { [10940] = true, [11083] = true, [11137] = true, [11176] = true, [16204] = true }
local ESSENCE = { [10938] = true, [10939] = true, [10998] = true, [11082] = true, [11134] = true, [11135] = true, [11174] = true, [11175] = true, [16202] = true, [16203] = true }
function ns.MaterialKind(id) return DUST[id] and "dust" or ESSENCE[id] and "essence" or nil end

-- { { material, chance, from, to } } for gear of this quality, item level and class, or {}.
function ns.DEResults(quality, level, class)
    quality, level, class = num(quality), num(level), num(class)
    if (class ~= WEAPON and class ~= ARMOR) or level < 1 then return {} end
    if quality == UNCOMMON then
        for _, b in ipairs(GREEN) do
            if level <= b[1] then
                local c = class == ARMOR and b[5] or b[6]
                local t = { { b[2][1], c[1], b[2][2], b[2][3] }, { b[3][1], c[2], b[3][2], b[3][3] } }
                if b[4] then t[3] = { b[4], c[3], 1, 1 } end
                return t
            end
        end
    elseif quality == RARE then
        for _, b in ipairs(BLUE) do if level <= b[1] then return level > 55 and { { b[2], .995, 1, 1 }, { NEXUS, .005, 1, 1 } } or { { b[2], 1, 1, 1 } } end end
    elseif quality == EPIC then
        for _, b in ipairs(PURPLE) do if level >= 40 and level <= b[1] then return { { b[2], 1, b[3], b[4] } } end end
    end
    return {}
end

-- The Salvager bonus in use, for dust or essence: your setting (50% unless you change it) until you have done 100
-- disenchants beside a Salvager, then what your own disenchants show. Returns the chance, how many with it, and whether learned.
local PRIOR = 50
local function stats() if type(ns.DB.salv) ~= "table" then ns.DB.salv = {} end; local s = ns.DB.salv
    for _, k in ipairs({ "dust", "essence", "base" }) do s[k] = type(s[k]) == "table" and s[k] or { n = 0, x = 0 } end
    return s end
function ns.SalvagerUses() local s = stats(); return s.dust.n + s.essence.n end
function ns.SalvagerBonus(kind)
    local set = (tonumber(ns.DB.ui.salvPct) or 50) / 100
    local s = stats()
    local uses = s.dust.n + s.essence.n
    if uses < 100 then return set, uses, false end
    local base = s.base.n >= 20 and s.base.x / s.base.n or 0            -- your luck without it, so only the Salvager's part counts
    local k = s[kind or "dust"] or s.dust
    local learned = (set * PRIOR + k.x - base * k.n) / (PRIOR + k.n)
    return math.max(0, math.min(1, learned)), uses, true
end
function ns.SalvagerText()
    local b, uses, learned = ns.SalvagerBonus("dust")
    if not learned then return ("Salvager bonus: %d%% (from %d disenchants with it; your own figure takes over at 100)"):format(math.floor(b * 100 + .5), uses) end
    local e = ns.SalvagerBonus("essence")
    local both = (b * stats().dust.n + e * stats().essence.n) / math.max(1, uses)
    return ("Salvager bonus: %d%% (from %d disenchants: dust %d%%, essence %d%%)"):format(math.floor(both * 100 + .5), uses, math.floor(b * 100 + .5), math.floor(e * 100 + .5))
end
function ns.ResetSalvager() ns.DB.salv = {}; ns.DB.ui.salvPct = nil end

-- Expected value of disenchanting one: each result's chance x its average amount x today's price, after the cut.
-- salvager adds the bonus unit on dust and essence. Nexus Crystals are left out (luck, not profit). nil if it can't be valued.
function ns.DEValue(id, salvager)
    local _, _, quality, level, _, _, _, _, _, _, _, class = C_Item.GetItemInfo(id)
    if not quality then return nil end
    local list = ns.DEResults(quality, level, class)
    if #list == 0 then return nil end
    local cut, total = 1 - (MarketTrader_Data.cut or 5) / 100, 0
    for _, r in ipairs(list) do
        if r[1] ~= NEXUS then
            local avg = (r[3] + r[4]) / 2
            local kind = ns.MaterialKind(r[1])
            if salvager and kind then avg = avg + ns.SalvagerBonus(kind) end
            total = total + r[2] * avg * ns.PriceOf(r[1]) * cut
        end
    end
    return total
end
function ns.HasSalvager() return true end          -- 191: disenchanting is always valued beside the Salvager
-- "+50% (community figure)" or "+34% (your 212 disenchants)": the bonus a value was worked out with.
function ns.SalvagerShort()
    local b, uses, learned = ns.SalvagerBonus("dust")
    return learned and ("Salvager +%d%% (your %d disenchants)"):format(math.floor(b * 100 + .5), uses) or ("Salvager +%d%% (community figure)"):format(math.floor(b * 100 + .5))
end

-- 126. Is the Salvager's buff on you? ("Boosted Disenchanting" while you stand near one.)
local BUFF = "Boosted Disenchanting"
function ns.SalvagerActive()
    if C_UnitAuras and C_UnitAuras.GetAuraDataByIndex then
        for i = 1, 40 do
            local a = C_UnitAuras.GetAuraDataByIndex("player", i, "HELPFUL")
            if not a then break end
            if a.name == BUFF then return true end
        end
    elseif UnitBuff then
        for i = 1, 40 do local name = UnitBuff("player", i); if not name then break end; if name == BUFF then return true end end
    end
    return false
end
-- After a disenchant: what came out against what the table says, kept per kind, with and without the Salvager.
function ns.LearnDisenchant(item, got, salvager)
    local _, _, quality, level, _, _, _, _, _, _, _, class = C_Item.GetItemInfo(item)
    local list = ns.DEResults(quality, level, class)
    local s = stats()
    for id, n in pairs(got) do
        local kind = ns.MaterialKind(id)
        if kind then
            for _, r in ipairs(list) do
                if r[1] == id then
                    local extra = num(type(n) == "table" and n[1] or n) - (r[3] + r[4]) / 2
                    if salvager then s[kind].n, s[kind].x = s[kind].n + 1, s[kind].x + extra
                    else s.base.n, s.base.x = s.base.n + 1, s.base.x + extra end
                end
            end
        end
    end
end

-- 188: the enchanting skill Classic asks for to disenchant gear of this item level, and whether one of your characters has it.
local DE_SKILL = { { 20, 1 }, { 25, 25 }, { 30, 50 }, { 35, 75 }, { 40, 100 }, { 45, 125 }, { 50, 150 }, { 55, 175 }, { 60, 200 }, { 999, 225 } }
function ns.DESkill(level)
    for _, b in ipairs(DE_SKILL) do if num(level) <= b[1] then return b[2] end end
    return 225
end
function ns.CanDisenchant(id)
    local level = C_Item and C_Item.GetItemInfo and select(4, C_Item.GetItemInfo(id))
    local need, best, read = ns.DESkill(level or 0), 0, false
    for _, t in pairs(ns.DB.prof or {}) do read = true; best = math.max(best, num(t.enchanting)) end
    if not read then return true end                                        -- professions not read yet: don't hide it
    return best >= need, need, best
end
