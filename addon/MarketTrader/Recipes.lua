-- Which recipes each character knows, and where the rest come from. Read from the game when you open a profession window.
local _, ns = ...
local num, clean = ns.num, ns.clean
local SKILL = { [171] = "alchemy", [164] = "blacksmithing", [165] = "leatherworking", [197] = "tailoring", [202] = "engineering", [333] = "enchanting", [185] = "cooking", [129] = "first-aid", [186] = "mining", [182] = "herbalism" }
local sets, texts, told = {}, nil, {}

-- The game's text has colours, icons and line breaks in it: "Vendor: Name. Zone: Place. Cost: 5g".
function ns.PlainSource(s)
    s = tostring(s or "")
    s = s:gsub("|T[^|]*[Gg]old[^|]*|t", "g "):gsub("|T[^|]*[Ss]ilver[^|]*|t", "s "):gsub("|T[^|]*[Cc]opper[^|]*|t", "c "):gsub("|T.-|t", " "):gsub("|A.-|a", " ")
    s = s:gsub("|H.-|h(.-)|h", "%1"):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|cn[^:]*:", ""):gsub("|r", ""):gsub("|n", "\n")
    s = s:gsub("%s*\n%s*", ". "):gsub("[|\"\\~%^]", " "):gsub("%s+", " "):gsub("^[%s%.]+", ""):gsub("%s+%.", "."):gsub("%s+$", "")
    return s:sub(1, 140)
end

local function call(name, ...)
    local f = C_TradeSkillUI and C_TradeSkillUI[name]
    if not f then return end
    local ok, a = pcall(f, ...)
    if ok then return a end
end

function ns.ReadRecipes()
    if not ns.char or not C_TradeSkillUI then return end
    if call("IsTradeSkillLinked") or call("IsTradeSkillGuild") or call("IsTradeSkillGuildMember") or call("IsNPCCrafting") then return end        -- somebody else's
    if call("IsTradeSkillReady") == false then return end
    local base = call("GetBaseProfessionInfo") or {}
    local prof = SKILL[num(base.professionID)] or SKILL[num(base.parentProfessionID)]
    if not prof then return end
    local ids = call("GetAllRecipeIDs") or call("GetFilteredRecipeIDs") or {}
    local known, from, n, sawNeeds = {}, {}, 0, false
    for _, id in ipairs(ids) do
        local info = call("GetRecipeInfo", id)
        local made = info and call("GetRecipeSchematic", id, false)
        local product = made and num(made.outputItemID) or 0
        if product > 0 then
            -- How long it takes: the recipe's own cast time.
            local cast = GetSpellInfo and select(4, GetSpellInfo(id))
            if num(cast) > 0 then ns.DB.cast[product] = num(cast) / 1000 end
            -- Which workstation it needs, and whether this recipe makes one.
            local req = call("GetRecipeRequirements", id)
            if type(req) == "table" then
                local names = {}
                for _, r in ipairs(req) do local x = type(r) == "table" and clean(r.name) or ""; if x ~= "" then names[#names + 1] = x end end
                ns.SetNeeds(product, names); sawNeeds = true
            end
            if info.name and ns.STATIONS[clean(info.name)] then ns.DB.stationId[clean(info.name)] = product end
            if info.learned then ns.DB.spell[product] = id; known[#known + 1] = product; n = n + 1
            else
                local text = ns.PlainSource(call("GetRecipeSourceText", id))
                if text ~= "" then from[product] = text end
            end
        end
    end
    if not sawNeeds then pcall(ns.ReadOldNeeds) end
    if n == 0 and next(from) == nil then return end
    table.sort(known)
    ns.DB.known[ns.char .. "/" .. prof] = table.concat({ "K", ns.now(), ns.char, prof, table.concat(known, ",") }, "|")
    -- Sources are the same for everybody, so keep one list per profession and add to it.
    for product, text in (ns.DB.source[prof] or ""):gmatch("(%d+)~([^%^]+)") do product = tonumber(product); if not from[product] then from[product] = text end end
    local t = {}
    for product, text in pairs(from) do t[#t + 1] = product .. "~" .. text end
    table.sort(t)
    ns.DB.source[prof] = table.concat({ "R", ns.now(), prof, table.concat(t, "^") }, "|")
    sets, texts = {}, nil
    if told[prof] ~= n then told[prof] = n; ns.Say(("%s knows %d %s recipes. Crafts are now matched to them."):format(ns.char, n, prof:gsub("-", " "))) end
    ns.Refresh()
    pcall(ns.ReadCooldowns)
end

-- The older trade skill window lists the tools and stations each recipe needs.
function ns.ReadOldNeeds()
    if not GetNumTradeSkills or not GetTradeSkillTools then return end
    for i = 1, num(GetNumTradeSkills()) do
        local name, kind = GetTradeSkillInfo(i)
        local link = kind ~= "header" and GetTradeSkillItemLink and GetTradeSkillItemLink(i)
        local product = link and tonumber(tostring(link):match("item:(%d+)"))
        if product then
            local t, names = { GetTradeSkillTools(i) }, {}
            for k = 1, #t, 2 do if t[k] and clean(t[k]) ~= "" then names[#names + 1] = clean(t[k]) end end
            ns.SetNeeds(product, names)
            if ns.STATIONS[clean(name)] then ns.DB.stationId[clean(name)] = product end
        end
    end
end

local function knows(char, prof)
    local key = char .. "/" .. prof
    if sets[key] == nil then
        local line = ns.DB.known[key]
        if not line then sets[key] = false
        else
            local s = {}
            for id in line:match("([^|]*)$"):gmatch("%d+") do s[tonumber(id)] = true end
            sets[key] = s
        end
    end
    return sets[key]
end

function ns.SourceOf(product)
    if not texts then
        texts = {}
        for _, line in pairs(ns.DB.source) do for id, text in line:gmatch("(%d+)~([^%^]+)") do texts[tonumber(id)] = text end end
    end
    return texts[product]
end

-- For one craft: "known", who | "learn", who | "skill", who, their skill | "unread", who | "none"
function ns.RecipeState(prof, product, skill)
    local learn, unread, low, best
    for char, t in pairs(ns.DB.prof) do
        local rank = t[prof]
        if rank then
            local k = knows(char, prof)
            if not k then unread = char
            elseif k[product] then return "known", char
            elseif num(skill) > rank then if not best or rank > best then low, best = char, rank end
            else learn = char end
        end
    end
    if learn then return "learn", learn end
    if unread then return "unread", unread end
    if low then return "skill", low, best end
    return "none"
end
