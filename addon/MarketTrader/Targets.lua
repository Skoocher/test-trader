-- Price targets ("Black Lotus under 7g") and the weekly rush: consumables sell best just before raid nights.
local _, ns = ...
local num = ns.num
local DAY, WEEK = 86400, 7 * 86400

---------------------------------------------------------------------------------------------------
-- Price targets. When the price reaches one: a line in chat, a red mark on the icon until you've seen it,
-- a line on the item's tooltip, and the item at the top of Shopping > Targets ready to search for.

local function list() if type(ns.DB.targets) ~= "table" then ns.DB.targets = {} end return ns.DB.targets end
function ns.Target(id) return list()[id] end
function ns.SetTarget(id, price)
    if not id or id <= 0 then return "There's no item called that in the price list." end
    if not price then list()[id] = nil; return ns.GoodName(id) .. " has no target now." end
    list()[id] = { price = math.floor(price), at = ns.now() }
    ns.CheckTargets()
    return ("Target set: %s at %s or less."):format(ns.GoodName(id), ns.Money(price))
end
-- The best price known now: a live answer, else the hourly file.
local function nowPrice(id)
    local levels = ns.Book(id)
    if levels and levels[1] then return levels[1][1] end
    local d = ns.Item(id)
    return d and d.min or 0
end
-- Looks at every target. Says so once each time a price comes down to its target.
function ns.CheckTargets(quiet)
    local hits = 0
    for id, t in pairs(list()) do
        local p = nowPrice(id)
        if p > 0 and p <= t.price then
            hits = hits + 1
            if not t.hit then
                t.hit, t.seen = ns.now(), false
                if not quiet then ns.Say(("|cffff6060price target|r: %s is %s, at or under your %s. It's ready under Shopping > Targets."):format(ns.GoodName(id), ns.Money(p), ns.Money(t.price))) end
            end
        elseif t.hit and p > t.price then t.hit, t.seen = nil, nil end
    end
    if ns.PlaceIcon then pcall(ns.PlaceIcon) end
    return hits
end
-- Targets reached that you haven't looked at yet: the red mark on the icon.
function ns.TargetsUnseen()
    local t = {}
    for id, x in pairs(list()) do if x.hit and not x.seen then t[#t + 1] = ns.GoodName(id) end end
    table.sort(t)
    return t
end
function ns.TargetsSeen() for _, x in pairs(list()) do if x.hit then x.seen = true end end; if ns.PlaceIcon then pcall(ns.PlaceIcon) end end
-- For the page: reached ones first.
function ns.TargetRows()
    local out = {}
    for id, t in pairs(list()) do
        local p = nowPrice(id)
        out[#out + 1] = { id = id, name = ns.GoodName(id), price = t.price, now = p, hit = p > 0 and p <= t.price, gap = p > 0 and (p - t.price) / t.price or math.huge }
    end
    table.sort(out, function(a, b) if a.hit ~= b.hit then return a.hit end if a.gap ~= b.gap then return a.gap < b.gap end return a.id < b.id end)
    return out
end
-- The line on the item's tooltip.
function ns.TargetLine(id)
    local t = list()[id]
    if not t then return end
    local p = nowPrice(id)
    return ("%s%s|r"):format(p > 0 and p <= t.price and "|cff8fd0ae" or "|cffffffff", ns.Money(t.price) .. (p > 0 and (p <= t.price and ", reached" or (", now %s"):format(ns.Money(p))) or ""))
end
-- "/mkt target Black Lotus 7g" sets one; "/mkt target Black Lotus" clears it.
function ns.TargetCommand(words)
    words = tostring(words or ""):gsub("^%s+", ""):gsub("%s+$", "")
    local name, money = words:match("^(.-)%s+([%d%.]+[gsc][%d%.gsc%s]*)$")
    if not name then name = words end
    local id = ns.IdFromName(name)
    if money and not ns.ParseMoney(money) then return "Type a price like 7g or 6g 50s." end
    return ns.SetTarget(id, money and ns.ParseMoney(money) or nil)
end

---------------------------------------------------------------------------------------------------
-- The weekly rush. Raid nights follow the weekly reset (Wednesday morning in Europe) and raid openings from Blizzard's news.
-- Consumables are listed one or two days before, and held for the day just after, when demand is lower.

local function resets()
    local r = MarketTrader_Data.reset or { 2, 4 }                          -- Monday = 0, hour in UTC
    local now = ns.now()
    local monday = now - ((math.floor(now / DAY) + 3) % 7) * DAY - now % DAY       -- 1 Jan 1970 was a Thursday
    local at = monday + r[1] * DAY + r[2] * 3600
    if at > now then at = at - WEEK end
    return at, at + WEEK                                                     -- the last reset and the next one
end
-- The next and last moments that bring a rush, with a name for each.
function ns.RushTimes()
    local last, next = resets()
    local out = { { at = next, name = "the weekly reset", last = false }, { at = last, name = "the weekly reset", last = true } }
    for _, e in ipairs(MarketTrader_Data.events or {}) do
        out[#out + 1] = { at = e[1], name = e[2], last = e[1] <= ns.now() }
    end
    return out
end
local function consumable(id)
    local class = C_Item.GetItemInfoInstant and select(6, C_Item.GetItemInfoInstant(id))
    return num(class) == 0 and class ~= nil
end
-- "before", why | "after", why | nil, for one item.
function ns.Rush(id)
    if not consumable(id) then return end
    local now = ns.now()
    for _, t in ipairs(ns.RushTimes()) do
        local d = t.at - now
        if not t.last and d > 0 and d <= 2 * DAY then
            return "before", ("Raid nights start with %s %s: list before the rush."):format(t.name, date("%a %H:%M", t.at))
        end
        if t.last and -d < DAY then
            return "after", ("Just after %s demand is usually lower: hold for a day unless the price is high."):format(t.name)
        end
    end
end
