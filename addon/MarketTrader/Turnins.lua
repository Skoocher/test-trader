-- 135. Librams and Arcanums: quest turn-ins that make head and leg enchants. What each takes, what the parts cost today, which
-- parts can be bought and where the bound ones come from, how many you already hold, and what the arcanum sells for.
-- Turn-ins from the public Classic world database (quests 4463, 4481-4484, 7483-7485), checked against WoW Forever guides
-- (ConquestCapped, Librams and Arcanums, checked 25 Dec 2026): unchanged, plus Forever's new Libram of Binding.
local _, ns = ...
local num = ns.num
local LYDROS = { "Lorekeeper Lydros", "The Athenaeum, Dire Maul (west)" }
local MATHREDIS = { "Mathredis Firestar", "Flame Crest, Burning Steppes" }
ns.TURNINS = {
    { name = "Arcanum of Rapidity", ids = { 18329 }, effect = "+1% haste on a head or leg item", giver = LYDROS, gold = 0, parts = { 18332, 1, 18335, 1, 14344, 2, 12938, 2 } },
    { name = "Arcanum of Focus", ids = { 18330 }, effect = "+8 spell damage and healing on a head or leg item", giver = LYDROS, gold = 0, parts = { 18333, 1, 18335, 1, 14344, 4, 12753, 2 } },
    { name = "Arcanum of Protection", ids = { 18331 }, effect = "+1% dodge on a head or leg item", giver = LYDROS, gold = 0, parts = { 18334, 1, 18335, 1, 14344, 2, 12735, 1 } },
    { name = "Arcanum of Binding", ids = {}, effect = "No stats: a step of the Dawn Waker quest line (goes on the Ancient Hilt). New in Forever.", giver = LYDROS, gold = 0, libram = "Libram of Binding", parts = { 18335, 1, 14344, 2, 12363, 1 }, nosale = true },
    { name = "Lesser Arcanum of Constitution", ids = { 11642 }, effect = "+100 health on a head or leg item", giver = MATHREDIS, gold = 300000, parts = { 11733, 1, 11754, 1, 11952, 4, 8411, 1 } },
    { name = "Lesser Arcanum of Resilience", ids = { 11644 }, effect = "+20 Fire resistance on a head or leg item", giver = MATHREDIS, gold = 300000, parts = { 11736, 1, 11754, 1, 11567, 4, 11751, 1 } },
    { name = "Lesser Arcanum of Rumination", ids = { 11622 }, effect = "+150 mana on a head or leg item", giver = MATHREDIS, gold = 300000, parts = { 11732, 1, 11754, 1, 11752, 1, 8424, 1 } },
    { name = "Lesser Arcanum of Tenacity", ids = { 11643 }, effect = "+125 armor on a head or leg item", giver = MATHREDIS, gold = 300000, parts = { 11734, 1, 11754, 1, 11564, 4, 11753, 1 } },
    { name = "Lesser Arcanum of Voracity", ids = { 11645, 11646, 11647, 11648, 11649 }, effect = "+8 Strength, Agility, Stamina, Intellect or Spirit (you choose) on a head or leg item", giver = MATHREDIS, gold = 300000, parts = { 11737, 1, 11754, 1, 11951, 4, 11563, 4 } },
}
-- How to get the bound parts the database doesn't explain well.
local HOW = {
    [12938] = "Picked up from small piles on the ground in Eastern Plaguelands. Binds when picked up, so it can't be bought.",
    [11952] = "Picked from Night Dragon's Breath plants in Felwood. Binds when picked up.",
    [11951] = "Picked from Whipper Root plants in Felwood. Binds when picked up.",
    [11563] = "Made by J.D. Collie at Marshal's Refuge, Un'Goro Crater, from Un'Goro power crystals. Binds.",
    [11564] = "Made by J.D. Collie at Marshal's Refuge, Un'Goro Crater, from Un'Goro power crystals. Binds.",
    [11567] = "Made by J.D. Collie at Marshal's Refuge, Un'Goro Crater, from Un'Goro power crystals. Binds.",
    [8424] = "Made by Bloodmage Lynnore in the Blasted Lands from Vulture Gizzards and Snickerfang Jowls. Binds.",
    [8411] = "Made by Bloodmage Drazial in the Blasted Lands from Blasted Boar Lungs, Scorpok Pincers and a Basilisk Brain. Binds.",
    [11752] = "From the Dark Coffer in Blackrock Depths (opened with the Relic Coffer Key from Dark Keepers). Binds.",
    [11753] = "From the Dark Coffer in Blackrock Depths (opened with the Relic Coffer Key from Dark Keepers). Binds.",
    [11751] = "From the Dark Coffer in Blackrock Depths (opened with the Relic Coffer Key from Dark Keepers). Binds.",
}
local NAMES = { [18332] = "Libram of Rapidity", [18333] = "Libram of Focus", [18334] = "Libram of Protection", [18335] = "Pristine Black Diamond", [14344] = "Large Brilliant Shard",
    [12938] = "Blood of Heroes", [12753] = "Skin of Shadow", [12735] = "Frayed Abomination Stitching", [12363] = "Arcane Crystal", [11754] = "Black Diamond",
    [11752] = "Black Blood of the Tormented", [8424] = "Gizzard Gum", [11732] = "Libram of Rumination", [8411] = "Lung Juice Cocktail", [11733] = "Libram of Constitution",
    [11952] = "Night Dragon's Breath", [11734] = "Libram of Tenacity", [11564] = "Crystal Ward", [11753] = "Eye of Kajal", [11567] = "Crystal Spire", [11751] = "Burning Essence",
    [11736] = "Libram of Resilience", [11737] = "Libram of Voracity", [11951] = "Whipper Root Tuber", [11563] = "Crystal Force" }
-- Parts that bind when picked up: never on the auction house.
local BOUND = { [12938] = true, [12753] = true, [12735] = true, [11752] = true, [8424] = true, [8411] = true, [11952] = true, [11564] = true, [11753] = true, [11567] = true, [11751] = true, [11951] = true, [11563] = true }
local function nameOf(id) local n = ns.GoodName(id); if n:find("^Item %d+$") or n == "" then return NAMES[id] or n end return n end
ns.TurninPartName = nameOf

-- 136. What you charge to apply one (copper), remembered per arcanum.
function ns.Charge(name, copper)
    if type(ns.DB.charge) ~= "table" then ns.DB.charge = {} end
    if copper ~= nil then ns.DB.charge[name] = copper > 0 and copper or nil end
    return ns.DB.charge[name]
end

-- How many you hold across your characters (bags, bank, mail).
local function held(id) local n = 0; for _, h in ipairs(ns.Holders and ns.Holders(id, true) or {}) do n = n + num(h[2]) end return n end

-- One part: { id, name, n, have, need, each, buyable, how }
local function part(id, n)
    local each = ns.PriceOf(id)
    local how = HOW[id]
    return { id = id, name = nameOf(id), n = n, have = held(id), need = math.max(0, n - held(id)), each = each, buyable = each > 0, bound = BOUND[id] or false, how = how }
end
-- Every turn-in, priced: rows { name, effect, parts, cost (buyable parts still needed + gold), sell, profit, ready (have every part), missing (bound parts short) }
function ns.TurninRows(words)
    words = tostring(words or ""):lower()
    local out = {}
    for _, t in ipairs(ns.TURNINS) do
        local r = { turnin = t, name = t.name, effect = t.effect, gold = t.gold, parts = {}, cost = t.gold, all = t.gold, bound = 0, short = 0 }
        if t.libram then r.parts[#r.parts + 1] = { name = t.libram, n = 1, have = 0, need = 1, each = 0, buyable = false, bound = false, how = "Drops in Dire Maul's west wing (about 30% from Arcane Feedback, 13-14% from several others). New in Forever." } end
        for i = 1, #t.parts, 2 do r.parts[#r.parts + 1] = part(t.parts[i], t.parts[i + 1]) end
        local hit = words == "" or t.name:lower():find(words, 1, true)
        for _, p in ipairs(r.parts) do
            if p.name:lower():find(words, 1, true) then hit = true end
            r.all = r.all + p.n * p.each
            if p.buyable then r.cost = r.cost + p.need * p.each
            elseif p.need > 0 then r.short = r.short + 1 end
            if not p.buyable then r.bound = r.bound + 1 end
        end
        if hit then
            local best = 0
            for _, id in ipairs(t.ids) do best = math.max(best, ns.PriceOf(id)) end
            r.sell = not t.nosale and best > 0 and best or nil
            r.id = t.ids[1]
            -- 136: bound arcanums earn as a service (applied to someone else's helm or legs): your price, no auction cut
            r.charge = ns.Charge(t.name)
            if r.charge then r.profit = r.charge - r.all
            elseif r.sell then r.profit = r.sell * (1 - (MarketTrader_Data.cut or 5) / 100) - r.all end
            r.ready = r.short == 0
            out[#out + 1] = r
        end
    end
    table.sort(out, function(a, b)
        local ta, tb = ns.TurninTracked(a.name) and 1 or 0, ns.TurninTracked(b.name) and 1 or 0
        if ta ~= tb then return ta > tb end
        local pa, pb = a.profit or -1e12, b.profit or -1e12; if pa ~= pb then return pa > pb end return a.name < b.name end)
    return out
end
-- The lines for a hover: each part, what you have, its price or how to get it.
function ns.TurninLines(r)
    local t = { r.effect, ("Hand in to %s, %s%s."):format(r.turnin.giver[1], r.turnin.giver[2], r.gold > 0 and (" with %s"):format(ns.Money(r.gold)) or "") }
    if not r.turnin.nosale then
        t[#t + 1] = r.charge and ("You charge %s to apply it: %s %s after the parts (no auction cut)."):format(ns.Money(r.charge), r.profit >= 0 and "|cff8fd0ae+" or "|cffff7060-", ns.Money(math.abs(math.floor(r.profit)))) .. "|r"
            or ("Charge at least %s to cover the parts. Type your price (gold) in I charge."):format(ns.Money(math.ceil(r.all)))
    end
    for _, p in ipairs(r.parts) do
        t[#t + 1] = ("%s%d/%d|r %s · %s"):format(p.have >= p.n and "|cff8fd0ae" or "|cffffb060", p.have, p.n, p.name, p.buyable and ns.Money(p.each) .. " each on the auction house" or p.bound and "|cffffd100binds: can't be bought|r" or "|cffffb060none on the auction house now|r")
        if not p.buyable then
            if p.how then t[#t + 1] = "    " .. p.how end
            local S = ns.SOURCES and ns.SOURCES.i and p.id and ns.SOURCES.i[p.id]
            if S and S.o then for k, o in ipairs(S.o) do if k > 3 then break end; t[#t + 1] = ("    %s · %s%s"):format(o[1], o[2] >= 100 and "always" or ("%.1f%%"):format(o[2]), o[3] ~= "" and " · " .. o[3] or "") end end
            if S and S.d then for k, d in ipairs(S.d) do if k > 5 then break end; t[#t + 1] = ("    %s · %.1f%% · level %s%s"):format(d[1], d[2], d[3], d[4] ~= "" and " · " .. d[4] or "") end end
            if S and S.q and not p.how then for _, q in ipairs(S.q) do t[#t + 1] = ("    Quest: %s%s"):format(q[1], q[2] ~= "" and " from " .. q[2] or "") end end
        end
    end
    return t
end
-- Track: keeps it at the top of the Turn-ins view with what's still to buy and to gather; Search finds the next part to buy.
function ns.TurninTracked(name) return type(ns.DB.turninTrack) == "table" and ns.DB.turninTrack[name] or false end
function ns.TrackTurnin(r)
    if type(ns.DB.turninTrack) ~= "table" then ns.DB.turninTrack = {} end
    if ns.DB.turninTrack[r.name] then ns.DB.turninTrack[r.name] = nil; return ("Stopped tracking %s."):format(r.name) end
    ns.DB.turninTrack[r.name] = true
    local buy, gather = {}, {}
    for _, p in ipairs(r.parts) do
        if p.need > 0 then if p.buyable then buy[#buy + 1] = p.need .. " " .. p.name else gather[#gather + 1] = p.need .. " " .. p.name end end
    end
    return ("Tracking %s: %s%s Then hand them to %s."):format(r.name, #buy > 0 and "buy " .. table.concat(buy, ", ") .. "." or "nothing to buy.",
        #gather > 0 and " Get " .. table.concat(gather, ", ") .. "." or "", r.turnin.giver[1])
end
function ns.NextTurninBuy(r) for _, p in ipairs(r.parts) do if p.buyable and p.need > 0 then return p end end end
-- 141: the parts Search goes through, in order: everything still needed that can be bought, priced today or not.
local function buyList(r) local t = {}; for _, p in ipairs(r.parts) do if p.need > 0 and not p.bound then t[#t + 1] = p end end return t end
ns.searchAt = ns.searchAt or {}
function ns.TurninSearchNext(r)
    local list = buyList(r)
    if #list == 0 then return end
    local k = (ns.searchAt[r.name] or 0) % #list + 1
    return list[k], k, #list
end
function ns.TurninSearch(r)
    local p, k, n = ns.TurninSearchNext(r)
    if not p then return end
    ns.searchAt[r.name] = k
    return p, ns.ShopSearch(p.name), k, n
end
