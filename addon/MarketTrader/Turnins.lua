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

---------------------------------------------------------------------------------------------------
-- 156. Darkmoon card decks: buy the cards you're missing, or the finished deck? The trinkets bind on pickup, so they can only be
-- had by handing in a deck at the Faire.

local SUITS = { "Ace", "Two", "Three", "Four", "Five", "Six", "Seven", "Eight" }
ns.DECKS = {
    { suit = "Beasts", deck = 19228, cards = { 19227, 19230, 19231, 19232, 19233, 19234, 19235, 19236 }, trinket = 19288, card = "Darkmoon Card: Blue Dragon" },
    { suit = "Elementals", deck = 19267, cards = { 19268, 19269, 19270, 19271, 19272, 19273, 19274, 19275 }, trinket = 19289, card = "Darkmoon Card: Maelstrom" },
    { suit = "Portals", deck = 19277, cards = { 19276, 19278, 19279, 19280, 19281, 19282, 19283, 19284 }, trinket = 19290, card = "Darkmoon Card: Twisting Nether" },
    { suit = "Warlords", deck = 19257, cards = { 19258, 19259, 19260, 19261, 19262, 19263, 19264, 19265 }, trinket = 19287, card = "Darkmoon Card: Heroism" },
}
local function dmfPrice(id) local p = MarketTrader_Data.dmf and MarketTrader_Data.dmf[id]; return p and p[1] or 0, p and p[2] or 0 end

function ns.DeckRows(words)
    words = tostring(words or ""):lower()
    local out = {}
    for _, D in ipairs(ns.DECKS) do
        local r = { deck = true, id = D.deck, name = D.suit .. " Deck", trinket = D.card, trinketId = D.trinket, cards = {}, have = 0, cost = 0, missing = 0, unlisted = 0, worth = 0 }
        for k, id in ipairs(D.cards) do
            local name = SUITS[k] .. " of " .. D.suit
            local h = held(id)
            local each, listed = dmfPrice(id)
            local c = { id = id, name = name, have = h, each = each, listed = listed }
            r.cards[k] = c
            if h > 0 then r.have = r.have + 1; r.worth = r.worth + each
            else r.missing = r.missing + 1; if each > 0 then r.cost = r.cost + each else r.unlisted = r.unlisted + 1 end end
        end
        r.deckHave = held(D.deck)
        r.deckPrice, r.deckListed = dmfPrice(D.deck)
        r.complete = r.unlisted == 0                                         -- every missing card can be bought now
        if r.deckHave > 0 or r.missing == 0 then r.best, r.ready = "ready", true
        elseif r.complete and (r.deckPrice == 0 or r.cost <= r.deckPrice) then r.best = "cards"
        elseif r.deckPrice > 0 then r.best = "deck"
        else r.best = "none" end
        r.bestCost = r.best == "cards" and r.cost or r.best == "deck" and r.deckPrice or 0
        r.saving = r.best == "cards" and r.deckPrice > 0 and r.deckPrice - r.cost or r.best == "deck" and r.complete and r.cost - r.deckPrice or nil
        local hit = words == "" or r.name:lower():find(words, 1, true) or D.card:lower():find(words, 1, true)
        for _, c in ipairs(r.cards) do if c.name:lower():find(words, 1, true) then hit = true end end
        if hit then out[#out + 1] = r end
    end
    table.sort(out, function(a, b)
        local ta, tb = ns.TurninTracked(a.name), ns.TurninTracked(b.name)
        if ta ~= tb then return ta end
        if (a.ready or false) ~= (b.ready or false) then return a.ready end
        return a.have > b.have
    end)
    return out
end
function ns.DeckLines(r)
    local t = { ("Hand the deck in at the Darkmoon Faire for %s (binds when picked up, so it can't be bought)."):format(r.trinket) }
    if r.ready then t[#t + 1] = r.deckHave > 0 and "|cff8fd0aeYou have the deck: take it to the Faire.|r" or "|cff8fd0aeYou have all eight cards: right-click the Ace to make the deck.|r" end
    t[#t + 1] = (r.complete and "Missing cards: %s in all." or "Missing cards: %s for the ones listed; some aren't listed at all."):format(ns.Money(r.cost))
    t[#t + 1] = r.deckPrice > 0 and ("The finished deck: %s (%d listed)."):format(ns.Money(r.deckPrice), r.deckListed) or "No finished deck listed right now."
    if r.saving and r.saving > 0 then t[#t + 1] = ("|cff8fd0aeCheapest: the %s, saving %s.|r"):format(r.best == "cards" and "cards" or "deck", ns.Money(r.saving)) end
    for _, c in ipairs(r.cards) do
        t[#t + 1] = (c.have > 0 and "|cff8fd0ae%s: you have it|r%s" or c.each > 0 and "%s: %s (%d listed)" or "|cffffb060%s: none listed|r"):format(c.name,
            c.have > 0 and (c.each > 0 and (" (sells for about %s)"):format(ns.Money(c.each)) or "") or ns.Money(c.each), c.listed)
    end
    if r.worth > 0 and not r.ready then t[#t + 1] = ("The cards you hold would sell for about %s, if you'd rather sell than finish the deck."):format(ns.Money(r.worth)) end
    return t
end
-- What Search goes through: the cheapest route's items you still need.
ns.deckAt = ns.deckAt or {}
local function deckList(r)
    if r.best == "deck" then return { { id = r.id, name = r.name } } end
    local t = {}
    for _, c in ipairs(r.cards) do if c.have == 0 then t[#t + 1] = c end end
    if r.deckPrice > 0 then t[#t + 1] = { id = r.id, name = r.name } end           -- then the finished deck, to compare
    return t
end
function ns.DeckSearchNext(r) local l = deckList(r); if #l == 0 then return end; local k = (ns.deckAt[r.name] or 0) % #l + 1; return l[k], k, #l end
function ns.DeckSearch(r) local c, k, n = ns.DeckSearchNext(r); if not c then return end; ns.deckAt[r.name] = k; ns.ShopSearch(c.name); return c, k, n end

---------------------------------------------------------------------------------------------------
-- 157. Darkmoon ticket calculator: the cheapest way to a number of tickets, from your tickets, reputation and level.

ns.TICKET_TIERS = {
    { tickets = 1, level = 1, cut = 500, items = { { 5134, 5 }, { 3240, 10 }, { 4363, 5 }, { 2309, 3 } } },
    { tickets = 4, level = 10, cut = 1100, items = { { 11407, 5 }, { 3486, 7 }, { 4375, 7 }, { 2314, 3 } } },
    { tickets = 8, level = 20, cut = 1700, items = { { 4582, 5 }, { 3835, 3 }, { 9313, 36 }, { 5739, 3 } } },
    { tickets = 12, level = 30, cut = 2500, items = { { 5117, 5 }, { 7945, 1 }, { 11590, 6 }, { 8185, 1 } } },
    { tickets = 20, level = 40, items = { { 11404, 10 }, { 19933, 10 }, { 12644, 8 }, { 15994, 6 }, { 15564, 8 } } },
}
ns.TICKET_PRIZES = { { "Darkmoon Storage Box (14-slot bag)", 50 }, { "Amulet of the Darkmoon", 1200 }, { "Orb of the Darkmoon", 1200 }, { "Darkmoon Flower", 5 } }
local MADE = { [12644] = { 12365, 4, "blacksmithing", 250 } }            -- made cheaper than bought, if you have the profession

function ns.DarkmoonRep()
    local ok, n = pcall(GetNumFactions)
    for i = 1, ok and num(n) or 0 do
        local name, _, _, _, _, value = GetFactionInfo(i)
        if name == "Darkmoon Faire" then return num(value) end
    end
    return ns.DB.dmfRepSeen
end
function ns.TicketsHeld()
    local n = 0
    pcall(function()
        for i = 1, num(C_CurrencyInfo.GetCurrencyListSize()) do
            local c = C_CurrencyInfo.GetCurrencyListInfo(i)
            if c and c.name and c.name:find("Darkmoon Prize Ticket") then n = num(c.quantity) end
        end
    end)
    if n == 0 then n = num(C_Item.GetItemCount(19182, true)) end
    return n
end
-- Learns how much reputation one turn-in gives: when the tickets go up and so does the reputation.
function ns.WatchDarkmoon()
    local rep, tix = ns.DarkmoonRep(), ns.TicketsHeld()
    local last = ns.dmfLast
    if last and rep and last.rep and tix > last.tix and rep > last.rep then
        local per = rep - last.rep
        local turns = math.max(1, math.floor((tix - last.tix) / 20 + .5))        -- most turn-ins are one at a time; never smaller than a step
        if per > 0 and per <= 300 * turns then ns.DB.dmfPer = math.floor(per / turns + .5) end
    end
    if rep then ns.DB.dmfRepSeen = rep end
    ns.dmfLast = { rep = rep, tix = tix }
end
function ns.DarkmoonWhere()
    local ok, text = pcall(function()
        local now = C_DateAndTime.GetCurrentCalendarTime()
        for d = 0, 30 do
            local month, day = 0, now.monthDay + d
            local n = C_Calendar.GetNumDayEvents(month, day)
            for e = 1, num(n) do
                local ev = C_Calendar.GetDayEvent(month, day, e)
                if ev and tostring(ev.title):find("Darkmoon") then
                    local t = ev.endTime
                    return (d == 0 and "%s is on now%s." or "%s starts in %d days%s."):format(ev.title, d == 0 and (t and (", until %02d/%02d"):format(t.monthDay, t.month) or "") or d, d == 0 and "" or "")
                end
            end
        end
    end)
    return ok and text or nil
end

local function bookCost(id, n, taken)
    -- n more, after `taken` already planned; through the listed auctions, then at the dearest level seen
    local levels, cost, left, skip, top = (ns.Book(id)), 0, n, taken or 0, 0
    for _, l in ipairs(levels or {}) do
        local q = l[2]
        if skip >= q then skip = skip - q else
            q = q - skip; skip = 0
            local k = math.min(left, q); cost, left = cost + k * l[1], left - k
        end
        top = l[1]
        if left == 0 then break end
    end
    if left > 0 then
        local d = ns.Item(id)
        local each = top > 0 and top or d and d.min or 0
        if each <= 0 then return nil end
        cost = cost + left * each
    end
    return cost, left > 0
end
local function canMake(prof, skill)
    for _, p in pairs(ns.DB.prof or {}) do if num(p[prof]) >= skill then return true end end
    return false
end
-- The cost of one more turn-in of this item (n items), after `taken` already planned and `free` held.
local function turnCost(item, taken, free)
    local id, n = item[1], item[2]
    local fromStock = math.max(0, math.min(n, free - taken))
    local buy = n - fromStock
    if buy == 0 then return 0, false end
    local m = MADE[id]
    local made = m and canMake(m[3], m[4]) and bookCost(m[1], buy * m[2], (taken - free > 0 and (taken - free) or 0) * m[2])
    local bought, rough = bookCost(id, buy, math.max(0, taken - free))
    if made and (not bought or made < bought) then return made, false, true end
    return bought, rough
end

function ns.TicketPlan(goal)
    goal = math.max(0, math.floor(num(goal)))
    local have = ns.TicketsHeld()
    local need = math.max(0, goal - have)
    local rep, per = ns.DarkmoonRep() or 0, ns.DB.dmfPer or 100
    local level = UnitLevel and num(UnitLevel("player")) or 60
    local plan = { goal = goal, have = have, need = need, rep = rep, per = per, measured = ns.DB.dmfPer ~= nil, level = level, rows = {}, cost = 0, tickets = 0, turns = 0 }
    if need == 0 then return plan end
    local taken, free, by = {}, {}, {}
    local function freeOf(id) if free[id] == nil then free[id] = held(id) end; return free[id] end
    local function cheapest(tier)
        local best
        for _, it in ipairs(tier.items) do
            local c, rough, made = turnCost(it, taken[it[1]] or 0, freeOf(it[1]))
            if c and (not best or c < best.c) then best = { item = it, c = c, rough = rough, made = made } end
        end
        return best
    end
    local function take(tier, b)
        local id = b.item[1]
        taken[id] = (taken[id] or 0) + b.item[2]
        local r = by[id]
        if not r then r = { id = id, name = ns.GoodName(id), per = b.item[2], turns = 0, tickets = 0, cost = 0, tier = tier, rough = false }; by[id] = r; plan.rows[#plan.rows + 1] = r end
        r.turns, r.tickets, r.cost, r.rough, r.made = r.turns + 1, r.tickets + tier.tickets, r.cost + b.c, r.rough or b.rough, r.made or b.made
        plan.cost, plan.tickets, plan.turns = plan.cost + b.c, plan.tickets + tier.tickets, plan.turns + 1
    end
    -- Low tiers: each turn-in uses up the same reputation, so spend those turns where a ticket is cheapest compared with the top tier.
    local cur = rep
    local top = ns.TICKET_TIERS[5]
    while plan.tickets < need do
        local tb = level >= top.level and cheapest(top)
        local topEach = tb and tb.c / top.tickets
        local pick, pickB, pickGain
        for k = 1, 4 do
            local tier = ns.TICKET_TIERS[k]
            if level >= tier.level and cur < tier.cut then
                local b = cheapest(tier)
                if b then
                    local short = need - plan.tickets
                    local gain = topEach and (math.min(tier.tickets, short) * topEach - b.c) or -b.c / tier.tickets   -- what this turn saves on top-tier buying
                    if not pickGain or gain > pickGain then pick, pickB, pickGain = tier, b, gain end
                end
            end
        end
        if pick and (not tb or pickGain > 0) then take(pick, pickB); cur = cur + per
        elseif tb then take(top, tb); cur = cur + per
        else plan.stuck = true; break end
    end
    table.sort(plan.rows, function(a, b) if a.tier.tickets ~= b.tier.tickets then return a.tier.tickets > b.tier.tickets end return a.cost > b.cost end)
    for _, r in ipairs(plan.rows) do
        r.buy = math.max(0, r.turns * r.per - freeOf(r.id))
        if r.buy > 0 and ns.Location and ns.Location(r.id) and not r.made then local st = ns.BuyStep(r.id, r.buy); st.who = ns.char; r.step = st end
    end
    return plan
end
