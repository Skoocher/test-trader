-- 123/124/125. The profession browser: every recipe for a character (or all of them) and a profession (or all, including
-- ones none of your characters has), grouped by kind, with profit at today's prices, what learning a recipe costs and how
-- many crafts pay it back, a realistic idea of how many you could sell, and for gear what it disenchants into, with and
-- without the Arcane Salvager. The same panel sits beside the game's profession window, where Create works.
local _, ns = ...
local num = ns.num
ns.PROFS = { "alchemy", "blacksmithing", "cooking", "enchanting", "engineering", "first-aid", "leatherworking", "mining", "tailoring" }
local SHARE = .15                                                      -- the most of a slow day's sales you'd expect to take

-- The recipe's kind, for grouping: the game's own subtype ("Potion", "Cloth"), else its type, else Other.
local function kindOf(id)
    local _, _, _, _, _, kind, sub = C_Item.GetItemInfo(id)
    sub, kind = tostring(sub or ""), tostring(kind or "")
    return sub ~= "" and sub or kind ~= "" and kind or "Other"
end
ns.KindOf = kindOf

-- What learning it costs: the vendor's price (from the price file or the Classic list) or the cheapest copy on the auction
-- house, and where. nil when it's trained or unknown.
function ns.RecipeCost(id)
    local b = MarketTrader_Data.learnbook and MarketTrader_Data.learnbook[id]
    local vendor, auction = b and num(b[3]) > 0 and b[3] or nil, b and num(b[4]) > 0 and b[4] or nil
    if not vendor then
        local S = ns.SOURCES
        for _, item in ipairs(ns.RecipeItems(id)) do
            local o = S and S.i and S.i[item]
            if o and o.v and o.v[1] then vendor = num(o.v[1][3]) end
            if not auction then local p = ns.PriceOf(item); if p > 0 then auction = p end end
        end
    end
    if vendor and auction then return math.min(vendor, auction), vendor <= auction and "vendor" or "auction house" end
    if vendor then return vendor, "vendor" end
    if auction then return auction, "auction house" end
end

-- 124. How many you could really sell: a slow day's sales (not the average day), your share of them (about 15%, less when
-- many are selling), and only near the usual price. Returns per day, the slow day's sales, sellers, and the words.
function ns.RealisticSales(id)
    local d = ns.Item(id)
    if not d or not d.rate or d.rate <= 0 then return nil end
    local slow = MarketTrader_Data.slow and MarketTrader_Data.slow[id] or d.rate * .6
    local levels = ns.Book(id)
    local sellers, top = 0, (d.usual > 0 and d.usual or d.min) * 1.1
    for _, l in ipairs(levels or {}) do if l[1] <= top then sellers = sellers + 1 end end
    local share = math.min(SHARE, 1 / (sellers + 1))
    local mine = math.max(0, slow * share)
    local words = ("Sells about %d a day, %d on a slow day. With %d other seller%s near the usual price, expect to sell about %s a day at %s without pushing it down.")
        :format(math.floor(d.rate + .5), math.floor(slow + .5), sellers, sellers == 1 and "" or "s", mine >= 1 and tostring(math.floor(mine + .5)) or "less than 1", ns.Money(d.usual > 0 and d.usual or d.min))
    return mine, slow, sellers, words
end

-- Everything needed for one row of the browser (worked out when first asked for, then kept for this list).
local function fill(x)
    if x.filled then return x end
    x.filled = true
    x.each, x.perCraft, x.perHour, x.realCast = ns.NowProfit(x.id)
    local m = ns.MatsCost(x.id)
    x.cost = m and m.each or 0
    x.makes = m and m.makes or 1
    x.missing = m and #m.missing > 0 and m.missing or nil
    local d = ns.Item(x.id)
    x.sell = d and (d.min > 0 and d.min or d.usual) or 0
    x.de, x.deSalv = ns.DEValue(x.id, false), ns.DEValue(x.id, true)
    if x.de then x.deProfit, x.deSalvProfit = x.de - x.cost, x.deSalv - x.cost end
    if x.state ~= "known" and x.state ~= "unread" then
        x.recipeCost, x.recipeFrom = ns.RecipeCost(x.id)
        if x.recipeCost and x.perCraft and x.perCraft > 0 then x.payback = math.ceil(x.recipeCost / x.perCraft) end
    end
    x.realDay, x.slowDay, x.sellers, x.realWords = ns.RealisticSales(x.id)
    if x.payback and x.realDay and x.realDay > 0 then x.paybackDays = math.ceil(x.payback * x.makes / x.realDay) end
    return x
end
ns.ProfFill = fill

-- F = { who = character or nil (everyone), prof = one profession or profs = { [prof] = true } (nil: every one), show = "known" | "learn" | "all" }.
-- Rows are grouped by kind under heading rows { head = kind, n = count }; folded kinds show only their heading.
local cache = {}
function ns.ProfessionRows(F)
    F = F or {}
    local profs = {}
    for p2 in pairs(F.profs or {}) do profs[#profs + 1] = p2 end
    table.sort(profs)
    local key = table.concat({ F.who or "", F.prof or "", table.concat(profs, ","), F.show or "", F.find or "", tostring(MarketTrader_Data.ts) }, "|")
    for k in pairs(type(ns.DB.profFold) == "table" and ns.DB.profFold or {}) do key = key .. "|" .. k end
    if cache.key == key and ns.now() - cache.at < 30 then return cache.rows end
    local groups, order, seen = {}, {}, {}
    local words = tostring(F.find or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
    for _, r in ipairs(MarketTrader_Data.recipes or {}) do
        local id, prof, skill = r[1], r[3], r[4]
        if not seen[id] and (not F.prof or F.prof == prof) and (not F.profs or F.profs[prof]) then
            seen[id] = true
            local state, who, has
            if F.who then state, who, has = ns.RecipeStateFor(F.who, prof, id, skill) else state, who, has = ns.RecipeState(prof, id, skill) end
            state = state or "none"
            local ok = F.show == "all" or (F.show == "learn" and (state == "learn" or state == "skill" or state == "none")) or ((F.show or "known") == "known" and (state == "known" or state == "unread"))
            if ok and words ~= "" and not (ns.RecipeMatches and ns.RecipeMatches(id, words)) then ok = false end
            if ok then
                local kind = kindOf(id)
                if not groups[kind] then groups[kind] = {}; order[#order + 1] = kind end
                table.insert(groups[kind], { id = id, name = ns.GoodName(id), prof = prof, skill = num(skill), state = state, who = who, has = has, kind = kind })
            end
        end
    end
    table.sort(order)
    local fold = type(ns.DB.profFold) == "table" and ns.DB.profFold or {}
    local out = {}
    for _, kind in ipairs(order) do
        local list = groups[kind]
        for _, x in ipairs(list) do fill(x) end
        table.sort(list, function(a, b) local pa, pb = a.perCraft or -1e12, b.perCraft or -1e12; if pa ~= pb then return pa > pb end return a.name < b.name end)
        out[#out + 1] = { head = kind, n = #list, folded = fold[kind] or false }
        if not fold[kind] then for _, x in ipairs(list) do out[#out + 1] = x end end
    end
    cache = { key = key, at = ns.now(), rows = out }
    return out
end
function ns.ForgetProfessionRows() cache = {} end
function ns.ToggleProfFold(kind) if type(ns.DB.profFold) ~= "table" then ns.DB.profFold = {} end; ns.DB.profFold[kind] = not ns.DB.profFold[kind] or nil; cache = {} end

-- The reagents for one craft: { { id, name, need, have, each, from } }; have counts this character's bags.
function ns.Reagents(id)
    local r = (ns.Recipes(id) or {})[1]
    local out = {}
    if not r or not r[6] then return out end
    for i = 1, #r[6], 2 do
        local m, need = r[6][i], r[6][i + 1]
        local vendor = ns.VendorPrice and ns.VendorPrice(m)
        local ah = ns.PriceOf(m)
        local each, from = ah, "AH"
        if vendor and (ah <= 0 or vendor < ah) then each, from = vendor, "vendor" end
        out[#out + 1] = { id = m, name = ns.GoodName(m), need = need, have = num(C_Item.GetItemCount(m)), each = each, from = ah <= 0 and not vendor and "none" or from }
    end
    return out
end
-- How many times this character can make it from what's in its bags.
function ns.CanMakeNow(id)
    local n = math.huge
    for _, g in ipairs(ns.Reagents(id)) do n = math.min(n, math.floor(g.have / math.max(1, g.need))) end
    return n == math.huge and 0 or n
end
-- Keep on hand: how many you want in stock; the browser offers to make the difference.
function ns.KeepOnHand(id, n) if type(ns.DB.keepOnHand) ~= "table" then ns.DB.keepOnHand = {} end; if n ~= nil then ns.DB.keepOnHand[id] = n > 0 and n or nil end; return ns.DB.keepOnHand[id] end
-- Create, from the profession window: only for this character's recipes, with the window open.
function ns.CraftNow(id, n, say)
    say = say or ns.Say
    local r = (ns.Recipes(id) or {})[1]
    if not r then return say("There is no recipe for this.") end
    if not ns.ProfOpen(r[3]) then return say(("Open your %s window first."):format(ns.ProfSpell(r[3]))) end
    local spell = ns.DB.spell[id]
    if not spell then return say("This character doesn't know that recipe.") end
    n = math.max(1, math.floor(num(n)))
    C_TradeSkillUI.CraftRecipe(spell, n)
    return say(("Crafting %d %s. Stay still until it finishes."):format(n * math.max(1, num(r[2])), ns.GoodName(id)))
end
-- The profession open in the game's window, if any.
function ns.OpenProfession()
    for _, p in ipairs(ns.PROFS) do if ns.ProfOpen(p) then return p end end
end
