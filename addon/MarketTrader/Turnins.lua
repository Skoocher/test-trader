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

local memo                                                                  -- 222: listings kept during one planning pass
local function bookCost(id, n, taken)
    -- n more, after `taken` already planned; through the listed auctions, then at the dearest level seen
    local levels = memo and memo[id]
    if not levels then levels = (ns.Book(id)) or {}; if memo then memo[id] = levels end end
    local cost, left, skip, top = 0, n, taken or 0, 0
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

-- 222. Durotar Supply and Logistics. Crates: { crate item, name, Merchant's Favor, { {item, amount}, ... } } (any one option fills it).
-- Favor: 5/10/15/20 for raw goods, 10/20/30/40 for crafted goods (Apprentice/Journeyman/Expert/Artisan), as the guides give it.
-- Left out: options bigger than one stack (40 cloth, 45 Gold Power Cores). The crate window takes a single stack, so they can't be filled.
ns.DSL_CRATES = {
    { 248682, "Apprentice Herbs", 5, { { 2447, 20 }, { 765, 20 }, { 2449, 10 }, { 785, 10 }, { 2450, 10 } } },
    { 248686, "Journeyman Herbs", 10, { { 3820, 10 }, { 2453, 10 }, { 3355, 10 }, { 3369, 10 }, { 3356, 10 } } },
    { 248690, "Earthly Expert Herbs", 15, { { 3357, 20 }, { 3818, 10 }, { 3821, 10 }, { 3358, 10 } } },
    { 248691, "Flowering Expert Herbs", 15, { { 3819, 10 }, { 4625, 10 }, { 8831, 20 }, { 8836, 10 } } },
    { 248695, "Earthly Artisan Herbs", 20, { { 13464, 10 }, { 8838, 20 }, { 8839, 10 }, { 8845, 10 }, { 8846, 10 } } },
    { 248696, "Flowering Artisan Herbs", 20, { { 13463, 20 }, { 13465, 20 }, { 13466, 20 }, { 13467, 20 } } },
    { 248683, "Apprentice Ore", 5, { { 2770, 20 }, { 2771, 20 } } },
    { 248687, "Journeyman Ore", 10, { { 2775, 10 }, { 2772, 20 } } },
    { 248692, "Expert Ore", 15, { { 2776, 10 }, { 3858, 20 } } },
    { 248697, "Artisan Ore", 20, { { 7911, 10 }, { 10620, 20 }, { 11370, 20 } } },
    { 248684, "Apprentice Textiles", 5, { { 2318, 20 } } },
    { 248688, "Journeyman Textiles", 10, { { 2592, 20 }, { 2319, 20 } } },
    { 248693, "Expert Textiles", 15, { { 4234, 20 } } },
    { 248698, "Artisan Textiles", 20, { { 4304, 20 }, { 8170, 20 } } },
    { 248685, "Apprentice Curiosities", 5, { { 10940, 20 }, { 10939, 4 }, { 10978, 6 }, { 11084, 2 } } },
    { 248689, "Journeyman Curiosities", 10, { { 11083, 20 }, { 11082, 4 }, { 11138, 6 }, { 11139, 2 } } },
    { 248694, "Expert Curiosities", 15, { { 11137, 20 }, { 11135, 4 }, { 11177, 6 }, { 11178, 2 } } },
    { 248699, "Artisan Curiosities", 20, { { 11176, 20 }, { 11175, 4 }, { 14343, 6 }, { 14344, 2 } } },
    { 248702, "Apprentice Fabrics", 10, { { 4231, 2 }, { 2996, 20 } } },
    { 248705, "Journeyman Fabrics", 20, { { 2997, 6 }, { 4305, 10 }, { 4233, 2 } } },
    { 248708, "Expert Fabrics", 30, { { 4339, 8 }, { 4236, 2 } } },
    { 248711, "Artisan Fabrics", 40, { { 14048, 8 }, { 8172, 2 } } },
    { 248703, "Apprentice Ingots", 10, { { 2840, 20 }, { 3576, 20 }, { 2841, 10 } } },
    { 248706, "Journeyman Ingots", 20, { { 2842, 10 }, { 3575, 20 } } },
    { 248709, "Expert Ingots", 30, { { 3860, 20 }, { 3859, 15 }, { 3577, 10 } } },
    { 248712, "Artisan Ingots", 40, { { 11371, 2 }, { 6037, 10 }, { 12359, 20 } } },
    { 248704, "Apprentice Parts", 10, { { 4359, 16 }, { 4361, 16 }, { 4363, 4 } } },
    { 248707, "Journeyman Parts", 20, { { 4371, 8 }, { 4375, 7 }, { 4382, 4 } } },
    { 248710, "Expert Parts", 30, { { 4387, 8 }, { 10559, 5 }, { 10560, 12 }, { 10561, 5 } } },
    { 248713, "Artisan Parts", 40, { { 15994, 5 }, { 18631, 5 }, { 16000, 2 } } },
}
-- Writs: { writ item, item it asks for, reputation }. Once per writ per character. Reputation after the 8 December hotfixes
-- (Journeyman 175, Expert 225, Artisan 300).
ns.DSL_WRITS = {
    { 264081, 4392, 225 }, { 264132, 15872, 300 }, { 264049, 7048, 175 }, { 264045, 4254, 175 }, { 264036, 4380, 175 }, { 264027, 3848, 175 },
    { 264100, 8201, 225 }, { 264101, 8200, 225 }, { 264110, 9998, 225 }, { 264072, 7942, 225 }, { 264048, 6263, 175 }, { 264060, 10592, 225 },
    { 264084, 10501, 225 }, { 264157, 22251, 300 }, { 264148, 15075, 300 }, { 264114, 10042, 225 }, { 264053, 10048, 175 }, { 264092, 8174, 225 },
    { 264037, 8069, 175 }, { 264082, 4393, 225 }, { 264106, 7063, 225 }, { 264091, 16005, 225 }, { 264044, 4252, 175 }, { 264041, 2317, 175 },
    { 264130, 20549, 300 }, { 264124, 246948, 300 }, { 264119, 9233, 300 }, { 264019, 5996, 175 }, { 264117, 12190, 300 }, { 264094, 7378, 225 },
    { 264115, 7061, 225 }, { 264133, 7947, 300 }, { 264066, 8949, 225 }, { 264018, 8951, 175 }, { 264016, 3390, 175 }, { 264012, 3383, 175 },
    { 264108, 22246, 225 }, { 264030, 4384, 175 }, { 264156, 14108, 300 }, { 264139, 18232, 300 }, { 264039, 5958, 175 }, { 264087, 10500, 225 },
    { 264063, 6049, 225 }, { 264086, 4852, 225 }, { 264121, 13513, 300 }, { 264015, 5634, 175 }, { 264056, 6050, 225 }, { 264151, 15071, 300 },
    { 264159, 14141, 300 }, { 264120, 9088, 300 }, { 264137, 18645, 300 }, { 264035, 7506, 175 }, { 264138, 18587, 300 }, { 264083, 4395, 225 },
    { 264065, 9061, 225 }, { 264021, 11128, 175 }, { 264074, 3837, 225 }, { 264078, 9366, 225 }, { 264144, 18258, 300 }, { 264061, 5633, 225 },
    { 264054, 6264, 175 }, { 264118, 13457, 300 }, { 264028, 3484, 175 }, { 264026, 3485, 175 }, { 264135, 10504, 300 }, { 264093, 5965, 225 },
    { 264024, 3491, 175 }, { 264038, 18662, 175 }, { 264079, 7941, 225 }, { 264043, 7371, 175 }, { 264149, 15080, 300 }, { 264040, 7349, 175 },
    { 264131, 12775, 300 }, { 264129, 12422, 300 }, { 264069, 9060, 225 }, { 264022, 5541, 175 }, { 264057, 3823, 225 }, { 264013, 3385, 175 },
    { 264058, 4623, 225 }, { 264017, 3388, 175 }, { 264047, 5766, 175 }, { 264136, 15996, 300 }, { 264122, 3387, 300 }, { 264104, 10050, 225 },
    { 264123, 18253, 300 }, { 264062, 3827, 225 }, { 264134, 16023, 300 }, { 264080, 4396, 225 }, { 264090, 11590, 225 }, { 264032, 4381, 175 },
    { 264088, 10514, 225 }, { 264128, 7969, 300 }, { 264031, 4383, 175 }, { 264073, 3853, 225 }, { 264059, 6052, 225 }, { 264099, 8192, 225 },
    { 264112, 10052, 225 }, { 264127, 7929, 300 }, { 264071, 7928, 225 }, { 264029, 5507, 175 }, { 264051, 4317, 175 }, { 264042, 7358, 175 },
    { 264033, 6712, 175 }, { 264097, 8217, 225 }, { 264126, 12416, 300 }, { 264125, 12417, 300 }, { 264111, 10009, 225 }, { 264046, 7284, 175 },
    { 264052, 4313, 175 }, { 264025, 2865, 175 }, { 264153, 14046, 300 }, { 264154, 13864, 300 }, { 264150, 15092, 300 }, { 264146, 15094, 300 },
    { 264034, 4373, 175 }, { 264064, 3824, 225 }, { 264014, 6048, 175 }, { 264105, 10023, 225 }, { 264158, 10025, 300 }, { 264107, 10004, 225 },
    { 264023, 15869, 175 }, { 264050, 4245, 175 }, { 264141, 10548, 300 }, { 264075, 7964, 225 }, { 264160, 21340, 300 }, { 264055, 4321, 175 },
    { 264109, 4329, 225 }, { 264068, 7922, 225 }, { 264070, 6041, 225 }, { 264098, 7391, 225 }, { 264103, 8218, 225 }, { 264142, 21277, 300 },
    { 264077, 11144, 225 }, { 264140, 18631, 300 }, { 264102, 8189, 225 }, { 264155, 10036, 300 }, { 264085, 10560, 225 }, { 264145, 15053, 300 },
    { 264113, 10008, 225 }, { 264147, 15084, 300 }, { 264143, 15087, 300 }, { 264076, 7943, 225 }, { 264095, 8214, 225 }, { 264096, 8210, 225 },
    { 264067, 9144, 225 }, { 264152, 14130, 300 },
    { 264011, 3391, 175 }, { 264020, 5540, 175 }, { 264089, 10498, 225 },   -- names differ slightly from the writs'
}

local DSL_FACTION, SHIPPING_LABEL = 2587, 98248
ns.DSL_STANDINGS = { { 0, "Neutral" }, { 3000, "Friendly" }, { 9000, "Honored" }, { 21000, "Revered" }, { 42000, "Exalted" } }
-- Goals: a standing, or a druid relic recipe from Beneris (Enchanting): standing, Favor and Enchanting skill it needs.
ns.DSL_GOALS = {
    { key = "friendly", name = "Friendly", rep = 3000, favor = 0 },
    { key = "honored", name = "Honored", rep = 9000, favor = 0 },
    { key = "revered", name = "Revered", rep = 21000, favor = 0 },
    { key = "exalted", name = "Exalted", rep = 42000, favor = 0 },
    { key = "mushroom", name = "Mystic Mushroom (druid relic)", rep = 0, favor = 45, skill = 130 },
    { key = "talons", name = "Talons of Wrath (druid relic)", rep = 3000, favor = 120, skill = 210 },
    { key = "dream", name = "Idol of the Dream (druid idol)", rep = 9000, favor = 240, skill = 300 },
}
-- The one-time quests at the camp, in order: reputation and Favor they pay, and what they ask for.
ns.DSL_QUESTS = {
    { key = "label", name = "Shipping Label", rep = 2000, favor = 50, crates = 1 },
    { key = "hired", name = "You're Hired!", rep = 3000, favor = 25, crates = 3 },
    { key = "special", name = "Special Deliveries", rep = 4000, favor = 30, writs = 3 },
}
-- Rough minutes, for comparing ways: one auction house purchase, filling and handing in a crate, handing in a writ,
-- a receipt crate, the trip to Dokimi, and sending one letter to another character.
local MIN = { buy = .5, crate = .5, writ = .75, receipt = .5, trip = 4, mail = 1 }
ns.DSL_MIN = MIN

local function dslRecord(who)
    if type(ns.DB.dsl) ~= "table" then ns.DB.dsl = {} end
    local r = ns.DB.dsl[who]
    if type(r) ~= "table" then r = { rep = 0, favor = 0, q = {}, writs = {} }; ns.DB.dsl[who] = r end
    r.q, r.writs = type(r.q) == "table" and r.q or {}, type(r.writs) == "table" and r.writs or {}
    return r
end
ns.DSLRecord = dslRecord
-- Reads this character's standing, Merchant's Favor and the Shipping Label quest, and keeps them for the page.
function ns.NoteSupply()
    if not ns.char then return end
    local r = dslRecord(ns.char)
    local rep
    if GetFactionInfoByID then
        local ok, name, _, _, _, _, value = pcall(GetFactionInfoByID, DSL_FACTION)
        if ok and name then rep = num(value) end
    end
    if not rep and GetNumFactions then
        local ok, n = pcall(GetNumFactions)
        for i = 1, ok and num(n) or 0 do
            local name, _, _, _, _, value = GetFactionInfo(i)
            if name == "Durotar Supply and Logistics" then rep = num(value) end
        end
    end
    if rep then r.rep, r.seenRep = rep, true end
    pcall(function()
        for i = 1, num(C_CurrencyInfo.GetCurrencyListSize()) do
            local c = C_CurrencyInfo.GetCurrencyListInfo(i)
            if c and c.name == "Merchant's Favor" then r.favor, r.seenFavor = num(c.quantity), true end
        end
    end)
    if C_QuestLog and C_QuestLog.IsQuestFlaggedCompleted and C_QuestLog.IsQuestFlaggedCompleted(SHIPPING_LABEL) then r.q.label = true end
    if r.rep >= 2000 then r.q.label = true end                             -- nothing else gives that much so early
    r.at = ns.now()
end
-- A quest handed in: the camp quests and writs are remembered by name.
function ns.SupplyQuestDone(id)
    if not ns.char then return end
    local title = C_QuestLog and C_QuestLog.GetTitleForQuestID and C_QuestLog.GetTitleForQuestID(id) or ""
    local r = dslRecord(ns.char)
    for _, q in ipairs(ns.DSL_QUESTS) do if title == q.name then r.q[q.key] = true end end
    local w = title:match("^Craftsman's Writ: (.+)$")
    if w then r.writs[w] = true end
    pcall(ns.NoteSupply)
end

-- What this character can use of an item for the plan: everything every character holds (bags, bank, mail), less what a
-- trade you hold or a kit keeps, unless "use anyway" is ticked. Also what was kept back.
local function reserved(id)
    local n = 0
    if ns.Investments then
        local ok, inv = pcall(ns.Investments)
        for _, r in ipairs(ok and inv and inv.rows or {}) do if r.id == id then n = n + num(r.n) end end
    end
    local ok, kits = pcall(function() return ns.KitWants and ns.KitWants() end)
    for _, list in pairs(ok and type(kits) == "table" and kits or {}) do if type(list) == "table" then n = n + num(list[id]) end end
    return n
end
function ns.SupplyOwned(id)
    local all = held(id)
    if ns.DB.ui.dslUseAll then return all, 0 end
    local keepN = math.min(all, reserved(id))
    return all - keepN, keepN
end

local STAND_NAME = function(rep) local n = "Neutral"; for _, s in ipairs(ns.DSL_STANDINGS) do if rep >= s[1] then n = s[2] end end return n end
ns.DSLStanding = STAND_NAME

-- 222. The cheapest way from where `who` stands to the goal, using what you own first: { rows, gold, minutes, rep, favor,
-- goods = { [id] = n }, ways = { {name, gold, minutes} }, warn }.
function ns.SupplyPlan(who, goalKey, only)
    if not memo then memo = {}; local ok, r = pcall(ns.SupplyPlan, who, goalKey, only); memo = nil; if not ok then error(r, 0) end; return r end
    who = who or ns.char
    local goal = ns.DSL_GOALS[1]
    for _, g in ipairs(ns.DSL_GOALS) do if g.key == goalKey then goal = g end end
    local rec = dslRecord(who)
    local plan = { who = who, goal = goal, rep = num(rec.rep), favor = num(rec.favor), startRep = num(rec.rep), startFavor = num(rec.favor),
        rows = {}, gold = 0, minutes = 0, goods = {}, ways = {}, rough = false, seen = rec.at }
    local taken, free = {}, {}
    local function freeOf(id) if free[id] == nil then free[id] = (ns.SupplyOwned(id)) end; return free[id] end
    -- n of an item after what's already planned: from your own first, then bought; gold, how many bought, rough
    local function cost(id, n)
        local t = taken[id] or 0
        local own = math.max(0, math.min(n, freeOf(id) - t))
        local buy = n - own
        if buy == 0 then return 0, 0, false end
        local c, rough = bookCost(id, buy, math.max(0, t - freeOf(id)))
        return c, buy, rough
    end
    local function use(id, n, buy) taken[id] = (taken[id] or 0) + n; plan.goods[id] = (plan.goods[id] or 0) + n end
    -- The cheapest crate now, by gold per Favor (or in all, for the quests): { crate, option, gold, buys }
    local function bestCrate(byTotal)
        local best
        for _, c in ipairs(ns.DSL_CRATES) do
            local cg, cb, cr = cost(c[1], 1)
            if cg then
                for _, o in ipairs(c[4]) do
                    local og, ob, orough = cost(o[1], o[2])
                    if og then
                        local g = cg + og
                        local key = byTotal and g or g / c[3]
                        if not best or key < best.key then best = { crate = c, opt = o, gold = g, key = key, buys = (cb > 0 and 1 or 0) + (ob > 0 and 1 or 0), rough = cr or orough } end
                    end
                end
            end
        end
        return best
    end
    local rows = {}
    local function row(key, fields)
        local r = rows[key]
        if not r then r = { key = key, n = 0, gold = 0, minutes = 0, rep = 0, favor = 0, goods = {}, seq = #plan.rows + 1 }; rows[key] = r; plan.rows[#plan.rows + 1] = r end
        for k, v in pairs(fields) do if type(v) == "number" and k ~= "order" then r[k] = (r[k] or 0) + v else r[k] = v end end
        return r
    end
    local function good(r, id, n, buy) local g = r.goods[id] or { id = id, n = 0, buy = 0 }; r.goods[id] = g; g.n, g.buy = g.n + n, g.buy + buy end
    local function addCrate(why, byTotal)
        local b = bestCrate(byTotal)
        if not b then plan.stuck = true; return false end
        local c, o = b.crate, b.opt
        local _, cb = cost(c[1], 1); local _, ob = cost(o[1], o[2])
        use(c[1], 1); use(o[1], o[2])
        local r = row("crate:" .. c[1] .. ":" .. o[1], { kind = "crate", name = c[2] .. " crate", sub = ("%d %s"):format(o[2], ns.GoodName(o[1])), order = 2,
            n = 1, gold = b.gold, minutes = b.buys * MIN.buy + MIN.crate, favor = c[3] })
        good(r, c[1], 1, cb); good(r, o[1], o[2], ob)
        r.rough = r.rough or b.rough
        plan.favor, plan.gold, plan.minutes = plan.favor + c[3], plan.gold + b.gold, plan.minutes + b.buys * MIN.buy + MIN.crate
        return true
    end
    -- Writs not done yet, cheapest per reputation first (writ and the item it asks for, both bought or yours)
    local function bestWrit()
        local best
        for _, w in ipairs(ns.DSL_WRITS) do
            local name = ns.GoodName(w[2])
            if not rec.writs[name] and not taken[-w[1]] then
                local wg, wb, wr = cost(w[1], 1)
                local ig, ib, ir = cost(w[2], 1)
                if wg and ig then
                    local g = wg + ig
                    if not best or g / w[3] < best.key then best = { w = w, gold = g, key = g / w[3], buys = (wb > 0 and 1 or 0) + (ib > 0 and 1 or 0), rough = wr or ir } end
                end
            end
        end
        return best
    end
    local function addWrit(b)
        local w = b.w
        local _, wb = cost(w[1], 1); local _, ib = cost(w[2], 1)
        taken[-w[1]] = 1; use(w[1], 1); use(w[2], 1)
        local r = row("writ:" .. w[1], { kind = "writ", name = "Writ: " .. ns.GoodName(w[2]), order = 3, n = 1, gold = b.gold, minutes = b.buys * MIN.buy + MIN.writ, rep = w[3] })
        good(r, w[1], 1, wb); good(r, w[2], 1, ib)
        r.rough = b.rough
        plan.rep, plan.gold, plan.minutes = plan.rep + w[3], plan.gold + b.gold, plan.minutes + b.buys * MIN.buy + MIN.writ
    end
    -- A Forged Delivery Receipt (15 Favor, from Friendly) on an empty crate: 50 reputation. The cheapest empty crate.
    local function receiptCrate()
        local best
        for _, c in ipairs(ns.DSL_CRATES) do
            local g, b, rough = cost(c[1], 1)
            if g and (not best or g < best.gold) then best = { crate = c, gold = g, buys = b > 0 and 1 or 0, rough = rough } end
        end
        return best
    end
    local favorEach = (function() local b = bestCrate(false); return b and b.key or 500 end)()   -- what a Favor costs today, in copper
    local function addReceipt(b)
        local c = b.crate
        local _, cb = cost(c[1], 1)
        use(c[1], 1)
        local r = row("receipt", { kind = "receipt", name = "Forged Delivery Receipts", sub = "on empty crates", order = 4, n = 1, gold = b.gold, minutes = b.buys * MIN.buy + MIN.receipt, rep = 50, favor = -15 })
        good(r, c[1], 1, cb)
        plan.rep, plan.favor, plan.gold, plan.minutes = plan.rep + 50, plan.favor - 15, plan.gold + b.gold, plan.minutes + b.buys * MIN.buy + MIN.receipt
        plan.receipts = (plan.receipts or 0) + 1
    end
    local function short() return plan.rep < goal.rep or plan.favor < goal.favor end
    -- 1. The one-time quests: by far the most reputation for the gold.
    for _, q in ipairs(ns.DSL_QUESTS) do
        if not rec.q[q.key] and short() and (q.key ~= "special" or plan.rep < goal.rep) then
            local ok = true
            for _ = 1, q.crates or 0 do ok = addCrate("quest", true) and ok end
            for _ = 1, q.writs or 0 do local b = bestWrit(); if b then addWrit(b) else ok = false end end
            if not ok then break end
            local r = row("quest:" .. q.key, { kind = "quest", name = q.name, sub = q.crates and ("hand in %d filled %s"):format(q.crates, q.crates == 1 and "crate" or "crates") or "hand in 3 different writs",
                order = 1, n = 1, rep = q.rep, favor = q.favor })
            plan.rep, plan.favor = plan.rep + q.rep, plan.favor + q.favor
        end
    end
    -- 2. More reputation: writs or receipts, whichever is cheaper each time (or only one way, to compare).
    local guard = 0
    while plan.rep < goal.rep and guard < 800 do
        guard = guard + 1
        local w = only ~= "receipts" and bestWrit() or nil
        local rc = only ~= "writs" and plan.rep >= 3000 and receiptCrate() or nil
        local wPer = w and w.gold / w.w[3]
        local rPer = rc and (rc.gold + 15 * favorEach) / 50
        if w and (not rPer or wPer <= rPer) then addWrit(w)
        elseif rc then addReceipt(rc)
        elseif w then addWrit(w)
        else plan.stuck = true; break end
    end
    -- 3. Favor: the recipe, and the receipts, paid for with the cheapest crates per Favor.
    guard = 0
    while plan.favor < goal.favor or plan.favor < 0 do
        guard = guard + 1
        if guard > 400 or not addCrate("favor", false) then plan.stuck = true; break end
    end
    if #plan.rows > 0 then plan.minutes = plan.minutes + MIN.trip end
    local sends = 0
    for id, n in pairs(plan.goods) do
        if who ~= ns.char then sends = sends + 1 else
            local mine = 0; for _, h in ipairs(ns.Holders and ns.Holders(id, true) or {}) do if h[1] == who then mine = mine + h[2] end end
            if mine < n then sends = sends + 1 end
        end
    end
    plan.letters = math.ceil(sends / 12)
    plan.minutes = plan.minutes + plan.letters * MIN.mail
    table.sort(plan.rows, function(a, b) if a.order ~= b.order then return a.order < b.order end if a.kind == "quest" or a.gold == b.gold then return a.seq < b.seq end return a.gold > b.gold end)
    for _, r in ipairs(plan.rows) do
        r.list = {}
        for _, g in pairs(r.goods) do r.list[#r.list + 1] = g end
        table.sort(r.list, function(a, b) return a.id < b.id end)
        r.buy = 0; for _, g in ipairs(r.list) do r.buy = r.buy + g.buy end
    end
    local skill = num((ns.DB.prof[who] or {}).enchanting)
    if goal.skill and skill < goal.skill then plan.warn = ("%s needs Enchanting %d to learn it (%s has %d)."):format(goal.name:gsub(" %(.*", ""), goal.skill, who, skill) end
    plan.reached = plan.rep >= goal.rep and plan.favor >= goal.favor
    return plan
end

-- The ways compared for the reputation still needed after the quests: writs only, receipts only, and the plan (cheapest each
-- time). { { name, gold, minutes, extra } }, extra = minutes more than the quickest.
function ns.SupplyWays(who, goalKey)
    if not memo then memo = {}; local ok, r = pcall(ns.SupplyWays, who, goalKey); memo = nil; if not ok then error(r, 0) end; return r end
    local out = {}
    for _, w in ipairs({ { "Cheapest mix", nil }, { "Writs only", "writs" }, { "Receipts only", "receipts" } }) do
        local p = ns.SupplyPlan(who, goalKey, w[2])
        if not p.stuck then out[#out + 1] = { name = w[1], gold = p.gold, minutes = p.minutes } end
    end
    local fast
    for _, w in ipairs(out) do fast = math.min(fast or w.minutes, w.minutes) end
    for _, w in ipairs(out) do w.extra = w.minutes - (fast or w.minutes) end
    return out
end

-- The plan in use: what it needs, for the character it's for. Crafting's steps then fetch, collect, send and buy it like
-- ingredients, and stop once that character has it all in its bags.
function ns.SupplyUse(plan)
    ns.DB.dslPlan = { who = plan.who, goal = plan.goal.key, goods = plan.goods, at = ns.now() }
    return ("Using the plan for %s: anything another character holds goes in the mailbox queue to %s, and the rest is on the buying steps."):format(plan.goal.name, plan.who)
end
function ns.SupplyStop() ns.DB.dslPlan = nil; return "Stopped the Supply plan." end
function ns.SupplyWants()
    local p = ns.DB.dslPlan
    if type(p) ~= "table" or type(p.goods) ~= "table" or not p.who or p.done then return {} end
    if ns.now() - num(p.at) > 14 * 86400 then ns.DB.dslPlan = nil; return {} end
    local x, all = ns.AllStock(), true
    for id, n in pairs(p.goods) do
        local w = x[id] and x[id].who[p.who]
        if not w or w[1] < n then all = false end
    end
    if all then p.done = true; return {} end
    return { [p.who] = p.goods }
end
