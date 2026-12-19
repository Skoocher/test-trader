-- Crafts with a cooldown, such as transmutes, on every character. The game says how long is left; this remembers it per character,
-- so the others keep counting while you play someone else.
local _, ns = ...
local num, clean = ns.num, ns.clean
local NAMED = { "^Transmute", "^Mooncloth$" }                    -- known to have one. Others are learned the first time you make them.
local SALT, SALTED = 15846, 15409                                -- the Salt Shaker, and the Refined Deeprock Salt it makes
local LONG = 60                                                  -- seconds: shorter than this is only the pause after any spell

local function mine() ns.DB.cool[ns.char or "?"] = ns.DB.cool[ns.char or "?"] or {}; return ns.DB.cool[ns.char or "?"] end
local function call(t, name, ...)
    local f = t and t[name]
    if not f then return end
    local ok, a, b = pcall(f, ...)
    if ok then return ns.Plain(a), ns.Plain(b) end
end
local function named(name) for _, p in ipairs(NAMED) do if name:find(p) then return true end end end
-- Seconds left, or nil if the game won't say.
local function left(start, long)
    start, long = num(start), num(long)
    if long <= LONG then return 0 end
    return math.max(0, start + long - (GetTime and GetTime() or 0))
end
local function known()
    local out = {}
    for key, line in pairs(ns.DB.known) do
        if key:match("^(.-)/") == ns.char then for id in (line:match("|([%d,]*)$") or ""):gmatch("%d+") do out[tonumber(id)] = true end end
    end
    return out
end

function ns.ReadCooldowns()
    if not ns.char then return end
    local t, list = ns.now(), mine()
    for product in pairs(known()) do
        local spell = ns.DB.spell[product]
        local name = spell and clean(call(C_Spell, "GetSpellName", spell)) or ""
        if spell and (named(name) or ns.DB.coolSpells[spell]) then
            local c = call(C_Spell, "GetSpellCooldown", spell)
            if type(c) == "table" then
                local s = left(c.startTime, c.duration)
                if s > 0 and num(c.duration) > LONG then ns.DB.coolSpells[spell] = math.floor(num(c.duration) + .5) end
                list[spell] = { name = name ~= "" and name or ns.GoodName(product), ready = t + math.floor(s + .5), product = product }
            end
        end
    end
    if num(C_Item.GetItemCount(SALT)) > 0 then
        local start, long = call(C_Container, "GetItemCooldown", SALT)
        if start then list["salt"] = { name = "Salt Shaker", ready = t + math.floor(left(start, long) + .5), product = SALTED, salt = true } end
    else list["salt"] = nil end
    -- Crafts that run out together share one timer.
    local by = {}
    for spell, c in pairs(list) do if c.ready > t + LONG then local k = math.floor(c.ready / 5); by[k] = by[k] or {}; table.insert(by[k], spell) end end
    for _, group in pairs(by) do if #group > 1 then table.sort(group, function(a, b) return tostring(a) < tostring(b) end); for _, s in ipairs(group) do ns.DB.coolGroup[s] = tostring(group[1]) end end end
end

-- After a craft: if it started a cooldown, remember that this recipe has one.
function ns.CooldownCast(spell)
    for _, s in pairs(ns.DB.spell) do
        if s == spell then
            C_Timer.After(1, function()
                local c = call(C_Spell, "GetSpellCooldown", spell)
                if type(c) == "table" and num(c.duration) > LONG then ns.DB.coolSpells[spell] = math.floor(num(c.duration) + .5) end
                pcall(ns.ReadCooldowns); ns.PlaceIcon()
            end)
            return
        end
    end
end

-- What one go makes and is worth at today's prices, buying every ingredient.
function ns.CooldownWorth(product)
    local plan = ns.ShopPlan(product, 1, true)
    if not plan then return nil, 1 end
    return ns.SellsFor(product) * plan.makes - plan.total, plan.makes
end

-- Every character's cooldowns: { who, name, product, ready, worth, per, shared = n }. Ready ones first, then the soonest.
function ns.CooldownRows()
    local out, t = {}, ns.now()
    for who, list in pairs(ns.DB.cool) do
        local groups = {}
        for spell, c in pairs(list) do
            local worth, per = ns.CooldownWorth(c.product)
            local row = { who = who, spell = spell, name = c.name, product = c.product, ready = c.ready, worth = worth, per = per, salt = c.salt }
            local g = ns.DB.coolGroup[spell]
            if g then
                local best = groups[g]
                if not best then groups[g] = row; row.shared = 1; out[#out + 1] = row
                else
                    best.shared = best.shared + 1
                    if num(worth) > num(best.worth) then for k, v in pairs(row) do if k ~= "shared" then best[k] = v end end end
                end
            else out[#out + 1] = row end
        end
    end
    table.sort(out, function(a, b)
        local ra, rb = a.ready <= t, b.ready <= t
        if ra ~= rb then return ra end
        if a.ready ~= b.ready then return a.ready < b.ready end
        if a.who ~= b.who then return a.who < b.who end
        return a.name < b.name
    end)
    return out
end
-- Cheap enough to ask every few seconds: names of what's ready, on any character.
function ns.ReadyNow()
    local t, out = ns.now(), {}
    for who, list in pairs(ns.DB.cool) do for _, c in pairs(list) do if c.ready <= t then out[#out + 1] = who .. ": " .. c.name end end end
    table.sort(out)
    return out
end
function ns.CooldownsReady()
    local n = 0
    for _, r in ipairs(ns.CooldownRows()) do if r.ready <= ns.now() then n = n + 1 end end
    return n
end

function ns.Until(ts)
    local s = ts - ns.now()
    if s <= 0 then return "Ready now" end
    if s < 3600 then return ("Ready in %d min"):format(math.ceil(s / 60)) end
    if s < 86400 then return ("Ready in %dh %dm"):format(math.floor(s / 3600), math.floor(s % 3600 / 60)) end
    return ("Ready in %dd %dh"):format(math.floor(s / 86400), math.floor(s % 86400 / 3600))
end
function ns.WorthText(r)
    if not r.worth then return "No price for it yet." end
    local per = r.per > 1 and (" for %d"):format(r.per) or ""
    local s = r.worth > 0 and ("Worth about |cff8fd0ae+%s|r%s at today's prices."):format(ns.Money(r.worth), per) or ("Loses %s%s at today's prices, buying the ingredients."):format(ns.Money(-r.worth), per)
    if r.shared and r.shared > 1 then s = s .. (" Shares its timer with %d other craft%s: this is the best of them."):format(r.shared - 1, r.shared > 2 and "s" or "") end
    return s
end

function ns.TellCooldowns()
    pcall(ns.ReadCooldowns)
    local t, me, others = ns.now(), {}, {}
    for _, r in ipairs(ns.CooldownRows()) do
        if r.ready <= t then
            if r.who == ns.char then me[#me + 1] = ("%s (%s)"):format(r.name, r.worth and (r.worth >= 0 and "+" or "-") .. ns.Money(math.abs(r.worth)) or "no price")
            else others[#others + 1] = r.who .. ": " .. r.name end
        end
    end
    if #me > 0 then ns.Say("ready to craft: " .. table.concat(me, ", ") .. ". Type /mkt craft.") end
    if #others > 0 then ns.Say("also ready on your other characters: " .. table.concat(others, ", ") .. ".") end
end
