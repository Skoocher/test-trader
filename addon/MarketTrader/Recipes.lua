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
    if ns.NoteProfession then ns.NoteProfession(prof, base.skillLevel) end              -- 130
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

---------------------------------------------------------------------------------------------------
-- The Recipes page: recipes none of your characters know yet that are worth making, today or on some days, where to get
-- each one (a vendor, the auction house, both, or a drop or quest), and how many crafts pay its price back.
-- MarketTrader_Data.learnbook[product] = { from, info, vendor cost, auction price, good days, of days, weekday, profit a craft on a good day, profession, skill, recipe item's name }
local DAYS = { [0] = "Mondays", "Tuesdays", "Wednesdays", "Thursdays", "Fridays", "Saturdays", "Sundays" }
ns.RECIPE_LEAST = 1000                -- "sometimes": at least 10s profit a craft on a good day, or it isn't worth buying a recipe for
local function payback(price, per) if price and price > 0 and per > 0 then return math.ceil(price / per) end end
-- One character's view of a recipe: learn, skill (with their rank), unread, known, or nil without the profession.
function ns.RecipeStateFor(char, prof, product, skill)
    local rank = (ns.DB.prof[char] or {})[prof]
    local k = knows(char, prof)
    if not rank and k then rank = 300 end                                           -- 130: recipes seen but the profession record lost: they have it
    if not rank then return nil end
    if not k then return "unread", char end
    if k[product] then return "known", char end
    if num(skill) > rank then return "skill", char, rank end
    return "learn", char
end
-- Why a short list is short: { known = { who = n }, oneDay = n, small = n, noProf = n }, for recipes that do pay sometimes.
local function why(F, book, shown)
    local w = { known = {}, oneDay = 0, small = 0, noProf = 0 }
    for id, b in pairs(book) do
        if not shown[id] and (not F.prof or F.prof == b[9]) then
            local state, who
            if F.char then state, who = ns.RecipeStateFor(F.char, b[9], id, b[10]) else state, who = ns.RecipeState(b[9], id, b[10]) end
            if not state or state == "none" then w.noProf = w.noProf + 1
            elseif state == "known" then w.known[who] = (w.known[who] or 0) + 1
            elseif num(b[5]) < 2 and num(b[8]) >= ns.RECIPE_LEAST then w.oneDay = w.oneDay + 1
            elseif num(b[8]) < ns.RECIPE_LEAST then w.small = w.small + 1 end
        end
    end
    return w
end
function ns.RecipeWhy(w, prof)
    local t, what = {}, prof and prof:gsub("-", " ") .. " recipes" or "recipes"
    for who, n in pairs(w.known) do t[#t + 1] = ("%d %s that pay are known by %s already"):format(n, what, who) end
    if w.oneDay > 0 then t[#t + 1] = ("%d paid on only 1 day in 14"):format(w.oneDay) end
    if w.small > 0 then t[#t + 1] = ("%d make under %s a craft"):format(w.small, ns.Money(ns.RECIPE_LEAST)) end
    if w.noProf > 0 then t[#t + 1] = ("%d need a profession %s"):format(w.noProf, w.char and w.char .. " doesn't have" or "none of your characters has") end
    if #t == 0 then return nil end
    local s = table.concat(t, ". ") .. "."
    return s:sub(1, 1):upper() .. s:sub(2)
end

-- 114: does a recipe match what you typed: the item it makes, or the recipe's own name ("Transmute")?
function ns.RecipeMatches(id, words)
    words = tostring(words or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
    if words == "" then return true end
    if ns.GoodName(id):lower():find(words, 1, true) then return true end
    local S = ns.SOURCES
    for _, item in ipairs(ns.RecipeItems and ns.RecipeItems(id) or {}) do local n = S and S.n and S.n[item]; if n and n:lower():find(words, 1, true) then return true end end
    return false
end
function ns.RecipeRows(F)
    F = F or {}
    local out, seen, book = {}, {}, MarketTrader_Data.learnbook or {}
    local function add(id, group, per, b, prof, skill)
        local state, who, has
        if F.char then state, who, has = ns.RecipeStateFor(F.char, prof, id, skill) else state, who, has = ns.RecipeState(prof, id, skill) end
        if state ~= "learn" and state ~= "skill" and state ~= "unread" then return end
        if F.prof and F.prof ~= prof then return end
        if F.find and F.find ~= "" and not ns.RecipeMatches(id, F.find) then return end
        if F.state == "learn" and state ~= "learn" or F.state == "skill" and state ~= "skill" then return end
        b = b or {}
        local vendor, auction = num(b[3]) > 0 and b[3] or nil, num(b[4]) > 0 and b[4] or nil
        out[#out + 1] = { id = id, name = ns.GoodName(id), group = group, per = per, state = state, who = who, has = has, prof = prof, skill = num(skill),
            from = b[1] or "Unknown", info = b[2] or "", vendor = vendor, auction = auction, days = num(b[5]), of = num(b[6]), weekday = DAYS[num(b[7])],
            source = ns.SourceOf(id), byVendor = payback(vendor, per), byAuction = payback(auction, per), item = b[11] }
        local r = out[#out]
        r.fastest = math.min(r.byVendor or math.huge, r.byAuction or math.huge)
        r.evidence = ns.Evidence("craft", id) or ns.Evidence("disenchant", id)     -- 189: consistently profitable?
        r.strong = r.evidence and r.evidence.state == 1
        if F.char then local s2, other = ns.RecipeState(prof, id, skill); if s2 == "known" then r.otherKnows = other end end      -- for a second crafter
        seen[id] = true
    end
    for _, c in ipairs(MarketTrader_Data.crafts or {}) do
        if not seen[c[1]] and ns.CraftPasses(c) then add(c[1], "now", (c[3] > 0 and c[7] / c[3] or 0) * c[2], book[c[1]], c[10], c[11]) end
    end
    for id, b in pairs(book) do
        if not seen[id] and num(b[5]) >= 2 and num(b[8]) >= ns.RECIPE_LEAST then add(id, "sometimes", b[8], b, b[9], b[10]) end
    end
    local by = F.sort or "payback"
    table.sort(out, function(a, b)
        if by == "name" then return a.name < b.name end
        if (a.strong or false) ~= (b.strong or false) then return a.strong == true end       -- 189: proven ones first
        if by == "profit" and a.per ~= b.per then return a.per > b.per end
        if by == "payback" and a.fastest ~= b.fastest then return a.fastest < b.fastest end
        if a.group ~= b.group then return a.group == "now" end
        return a.name < b.name
    end)
    local w = why(F, book, seen); w.char = F.char
    return out, w
end
-- How to get one recipe, in a few words: "Vendor 2g, auction house 1g 20s (cheaper)".
function ns.RecipeWhere(r)
    local t = {}
    if r.vendor then t[#t + 1] = "Vendor " .. ns.Money(r.vendor) .. (r.auction and r.vendor <= r.auction and " (cheaper)" or "") end
    if r.auction then t[#t + 1] = "auction house " .. ns.Money(r.auction) .. (r.vendor and r.auction < r.vendor and " (cheaper)" or "") end
    if #t == 0 then return ns.SourceShort and ns.SourceShort(r.id) or r.from == "Trainer" and "Trainer" or r.from == "Drop" and "Drop" or r.from == "Quest" and "Quest" or "Not known yet" end
    t[1] = t[1]:sub(1, 1):upper() .. t[1]:sub(2)
    return table.concat(t, ", ")
end
function ns.RecipePayback(r)
    local t = {}
    if r.vendor then t[#t + 1] = r.per > 0 and ("vendor: %d craft%s"):format(r.byVendor, r.byVendor == 1 and "" or "s") or "vendor: never at today's prices" end
    if r.auction then t[#t + 1] = r.per > 0 and ("auction house: %d craft%s"):format(r.byAuction, r.byAuction == 1 and "" or "s") or "auction house: never at today's prices" end
    if #t == 0 then return r.from == "Trainer" and "trainer fee not known" or "no price" end
    return table.concat(t, ", ")
end

---------------------------------------------------------------------------------------------------
-- 116. Where to get a recipe, in detail: Horde and neutral trainers, vendors (with the reputation they ask for and your
-- standing), the mobs most likely to drop it, and quests. From Sources.lua, made from the public Classic world database,
-- so recipes new in Forever aren't in it.
local RANK = { Hated = 1, Hostile = 2, Unfriendly = 3, Neutral = 4, Friendly = 5, Honored = 6, Revered = 7, Exalted = 8 }
local RANKNAME = { "Hated", "Hostile", "Unfriendly", "Neutral", "Friendly", "Honored", "Revered", "Exalted" }
-- Your standing with a faction on this character: rank number, words, or nil if the game doesn't list it.
function ns.Standing(faction)
    if not GetNumFactions or not GetFactionInfo then return nil end
    for i = 1, num(GetNumFactions()) do
        local ok, name, _, standing, low, high, value = pcall(GetFactionInfo, i)
        if ok and name == faction then
            local text = RANKNAME[num(standing)] or "?"
            if num(high) > num(low) then text = ("%s %s/%s"):format(text, BreakUpLargeNumbers and BreakUpLargeNumbers(num(value) - num(low)) or num(value) - num(low), BreakUpLargeNumbers and BreakUpLargeNumbers(num(high) - num(low)) or num(high) - num(low)) end
            return num(standing), text
        end
    end
end
local function chance(c) c = num(c); if c >= 1 then return ("%d%%"):format(math.floor(c + .5)) elseif c >= .1 then return ("%.1f%%"):format(c) end; return ("%.2f%%"):format(c) end
-- The recipe items that teach a product.
function ns.RecipeItems(product) local S = ns.SOURCES; return S and S.r and S.r[product] or {} end
function ns.SourceLines(product)
    local S, t = ns.SOURCES, {}
    if not S then return t end
    local trainers = S.t and S.t[product]
    if trainers then
        t[#t + 1] = "|cffffd100Trainers|r (Horde and neutral):"
        for _, x in ipairs(trainers) do t[#t + 1] = ("  %s%s · %s · skill %d%s"):format(x[1], x[2] ~= "" and " (" .. x[2] .. ")" or "", x[3], num(x[5]), num(x[4]) > 0 and " · " .. ns.Money(x[4]) or "") end
    end
    for _, item in ipairs(ns.RecipeItems(product)) do
        local o = S.i and S.i[item]
        if o then
            local name = ns.GoodName and ns.GoodName(item) or ("Recipe " .. item)
            if o.v then
                t[#t + 1] = "|cffffd100Vendors|r" .. (#ns.RecipeItems(product) > 1 and " for " .. name or "") .. ":"
                for _, v in ipairs(o.v) do
                    local line = ("  %s · %s · %s%s"):format(v[1], v[2] ~= "" and v[2] or "?", ns.Money(v[3]), num(v[6]) == 1 and " · limited stock" or "")
                    if v[4] ~= "" then
                        local need, have, words = RANK[v[5]] or 5, ns.Standing(v[4])
                        local ok = have and have >= need
                        line = line .. ("\n    %s%s: %s needed|r%s"):format(ok and "|cff8fd0ae" or "|cffffb060", v[4], v[5], have and (" · you're " .. words) or " · you haven't met them on this character")
                    end
                    t[#t + 1] = line
                end
            end
            if o.q then
                t[#t + 1] = "|cffffd100Quests|r:"
                for _, q in ipairs(o.q) do t[#t + 1] = ("  %s (level %d)%s"):format(q[1], num(q[4]), q[2] ~= "" and " from " .. q[2] .. (q[3] ~= "" and ", " .. q[3] or "") or "") end
            end
            if o.d then
                if o.w then t[#t + 1] = ("|cffffd100World drop|r: any mob level %d-%d (%d drop it). Most likely:"):format(o.w[1], o.w[2], o.w[3])
                else t[#t + 1] = "|cffffd100Drops from|r:" end
                for _, d in ipairs(o.d) do t[#t + 1] = ("  %s · %s · level %s%s"):format(d[1], chance(d[2]), d[3], d[4] ~= "" and " · " .. d[4] or "") end
            end
        end
    end
    return t
end
-- In a word or two, for a table cell.
function ns.SourceShort(product)
    local S = ns.SOURCES
    if not S then return nil end
    if S.t and S.t[product] then return "Trainer" end
    for _, item in ipairs(ns.RecipeItems(product)) do
        local o = S.i and S.i[item]
        if o and o.v then return "Vendor" .. (o.v[1][4] ~= "" and " (" .. o.v[1][5] .. ")" or "") end
        if o and o.q then return "Quest" end
        if o and o.w then return "World drop" end
        if o and o.d then return "Drop: " .. o.d[1][1] end
    end
end

-- 112. The crafts filter: "known" (any of your characters knows it, or has the profession but hasn't opened the window yet),
-- "mine" (this character), "learn" (somebody could learn it) or "all". Returns ok, then the recipe's state, who and their skill.
function ns.RecipeFilter(prof, product, skill, want)
    want = want or ns.DB.ui.recipes or "known"
    local state, who, has = ns.RecipeState(prof, product, skill)
    if want == "all" then return true, state, who, has end
    if want == "learn" then return state == "learn", state, who, has end
    if want == "mine" then
        local s2, w2, h2 = ns.RecipeStateFor(ns.char or "", prof, product, skill)
        return s2 == "known" or s2 == "unread", s2 or state, w2 or who, h2 or has
    end
    -- Nobody has the profession: shown only if you unticked "Only crafts my characters have the profession for", or no
    -- character's professions have been seen yet.
    if state == "none" and (ns.DB.ui.mine == false or not next(ns.DB.prof or {})) then return true, state, who, has end
    return state == "known" or state == "unread", state, who, has
end

-- 189: recipes worth buying now: Strong crafts you can learn whose recipe pays back within about a week of the craft's usual
-- sales (a fifth of a day's sales a day). Best payback first, at most two.
function ns.LearnRows()
    local out = {}
    local ok, rows = pcall(ns.RecipeRows, {})
    for _, r in ipairs(ok and rows or {}) do
        if r.strong and r.state == "learn" and r.fastest < math.huge then
            local d = ns.Item(r.id)
            local week = math.max(1, math.floor(num(d and d.rate) * .2 * 7))
            if r.fastest <= week then out[#out + 1] = r end
        end
    end
    table.sort(out, function(a, b) return a.fastest < b.fastest end)
    while #out > 2 do table.remove(out) end
    return out
end
