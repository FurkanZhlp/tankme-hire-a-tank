-- TankMe: what a tank asks: one price, a price for each dungeon, or prices TankMe works out. GPL-3.0-only (see LICENSE).
-- Prices are copper in the app and whole silver on the network (three base-36 digits, so at most 466g 55s).
local _, W = ...

W.PRICE_MAX = 46655 * 100
W.PRICINGS = { one = true, each = true, auto = true }

-- A price as it may be asked: whole silver, never below nothing, never above what the network can carry
function W.CleanPrice(copper)
	copper = tonumber(copper)
	if not copper or copper ~= copper or copper <= 0 then return 0 end
	return math.max(100, math.min(W.PRICE_MAX, math.floor(copper / 100 + 0.5) * 100))
end

---------------------------------------------------------------------------
-- What others ask and how many are looking
---------------------------------------------------------------------------
-- The middle price of the other tanks for that dungeon -> copper, how many. Tanks who ask for nothing are left out.
function W.MarketPrice(id)
	local list = {}
	for _, t in pairs(W.tanks) do
		local price = t.prices[id]
		if price and price > 0 and not W.db.blocked[t.key] then list[#list + 1] = price end
	end
	if #list == 0 then return nil, 0 end
	table.sort(list)
	local mid = math.floor((#list + 1) / 2)
	return #list % 2 == 1 and list[mid] or (list[mid] + list[mid + 1]) / 2, #list
end
-- Players who wait for me and groups that asked for a tank in chat
function W.Demand(id)
	local n = 0
	for _, c in ipairs(W.queue) do if c.state == "waiting" and c.dungeon == id then n = n + 1 end end
	return n + #W.Heard("group", { [id] = true })
end

---------------------------------------------------------------------------
-- The automatic price: the length of the dungeon times what an hour is worth at its level, then half way to what
-- others ask, then a little more when many are looking.
---------------------------------------------------------------------------
-- How long a run takes, in minutes. Rough values for a normal group; only the automatic price uses them.
local MINUTES = {
	rfc = 30, wc = 75, vc = 50, sfk = 50, bfd = 60, stocks = 30, gnomer = 90, rfk = 60, smgy = 30, smlib = 30, smarm = 30,
	smcath = 40, rfd = 60, ulda = 90, zf = 75, mara = 90, st = 90, brd = 120, lbrs = 100, ubrs = 90, dme = 45, dmw = 60,
	dmn = 60, scholo = 75, stratl = 60, stratu = 50,
}
local MINUTES_ELSE = 60
local HOUR_AT_60 = 40000 -- an hour of tanking at level 60, "Fair"
W.AUTO_LEVELS = { low = 0.6, fair = 1, high = 1.6 }
W.AUTO_ORDER = { "low", "fair", "high" }
local MARKET_LEAST = 2 -- tanks it takes to call it a market
local KEEP = 300 -- an automatic price stands this long, so it does not flicker

function W.RunMinutes(id) return MINUTES[id] or MINUTES_ELSE end

local function base(id)
	local d = W.Dungeon(id)
	local level = d and d.lo and (d.lo + d.hi) / 2 or W.PlayerLevel()
	return HOUR_AT_60 * (math.min(60, level) / 60) ^ 2.5 * W.RunMinutes(id) / 60
end
local function neat(copper) -- to a price people type
	local step = copper < 10000 and 500 or copper < 50000 and 2500 or copper < 200000 and 5000 or 10000
	return math.max(step, math.floor(copper / step + 0.5) * step)
end
function W.WorkOutPrice(id, level)
	local own = base(id)
	local price = own
	local market, count = W.MarketPrice(id)
	if count >= MARKET_LEAST then
		price = (own + math.max(own * 0.5, math.min(own * 2, market))) / 2
	end
	price = price * (1 + math.min(0.25, 0.05 * W.Demand(id))) * (W.AUTO_LEVELS[level] or 1)
	return W.CleanPrice(neat(price)), count
end

local auto = {} -- [dungeon] = { price, others (how many tanks it looked at), at, level, was, wasUntil }
local function marketIsNew(id, a) -- (right after login nobody else is known yet: that price need not stand for long)
	return a.others < MARKET_LEAST and select(2, W.MarketPrice(id)) >= MARKET_LEAST
end
-- Looks at the automatic prices again. force: the tank changed the setting, so an earlier price is not kept for anybody.
function W.Reprice(force)
	local ch = W.Char()
	if ch.pricing ~= "auto" then return end
	local t = W.Now()
	for id in pairs(ch.dungeons) do
		local a = auto[id]
		if W.Dungeon(id) and (force or not a or a.level ~= ch.autoLevel or t - a.at > KEEP or marketIsNew(id, a)) then
			local price, others = W.WorkOutPrice(id, ch.autoLevel)
			local kept = not force and a and a.level == ch.autoLevel and a.price ~= price
			auto[id] = { price = price, others = others, at = t, level = ch.autoLevel, was = kept and a.price or nil, wasUntil = t + W.STALE }
		end
	end
end

---------------------------------------------------------------------------
-- My prices
---------------------------------------------------------------------------
function W.MyPrice(id)
	local ch = W.Char()
	if ch.pricing == "auto" then
		local a = auto[id]
		if not a or a.level ~= ch.autoLevel then
			local price, others = W.WorkOutPrice(id, ch.autoLevel)
			a = { price = price, others = others, at = W.Now(), level = ch.autoLevel }
			auto[id] = a
		end
		return a.price
	end
	local own = ch.pricing == "each" and tonumber(ch.prices[id])
	return W.CleanPrice(own or ch.price)
end
-- Is that what I ask, or asked a moment ago? An automatic price that moved by itself is honoured until every list knows the new one.
function W.HonoursPrice(id, price)
	if price == W.MyPrice(id) then return true end
	local a = W.Char().pricing == "auto" and auto[id]
	return a and a.was == price and W.Now() < a.wasUntil or false
end
-- The lowest and the highest of the dungeons I tank
function W.MyPrices()
	local lo, hi
	for id in pairs(W.Char().dungeons) do
		if W.Dungeon(id) then
			local p = W.MyPrice(id)
			lo, hi = math.min(lo or p, p), math.max(hi or p, p)
		end
	end
	return lo or W.CleanPrice(W.Char().price), hi or W.CleanPrice(W.Char().price)
end

---------------------------------------------------------------------------
-- Another tank's prices
---------------------------------------------------------------------------
-- What that tank asks for the dungeon; with none chosen, the lowest they ask
function W.PriceOf(tank, id) return id and tank.prices[id] or tank.low end
-- The lowest and the highest they ask for any of these (list: entries of W.DUNGEONS); nil: they tank none of them
function W.PriceRange(tank, list)
	local lo, hi
	for _, d in ipairs(list) do
		local p = tank.prices[d.id]
		if p then lo, hi = math.min(lo or p, p), math.max(hi or p, p) end
	end
	return lo, hi
end

---------------------------------------------------------------------------
-- On the network: "<three digits of silver><the letters of its dungeons>", one group for each price, with commas
---------------------------------------------------------------------------
local DIGITS = "0123456789abcdefghijklmnopqrstuvwxyz"
function W.ToBase36(n, width)
	n = math.max(0, math.floor(tonumber(n) or 0))
	local out = ""
	repeat
		local d = n % 36
		out = DIGITS:sub(d + 1, d + 1) .. out
		n = (n - d) / 36
	until n == 0
	return ("0"):rep((width or 1) - #out) .. out
end
function W.FromBase36(text)
	text = tostring(text or "")
	if #text > 8 or not text:match("^[0-9a-z]+$") then return nil end
	return tonumber(text, 36)
end

function W.PackOffers()
	local groups, order = {}, {}
	for _, d in ipairs(W.DUNGEONS) do
		if W.Char().dungeons[d.id] then
			local price = W.MyPrice(d.id)
			if not groups[price] then
				groups[price] = {}
				order[#order + 1] = price
			end
			table.insert(groups[price], d.code)
		end
	end
	for i, price in ipairs(order) do order[i] = W.ToBase36(price / 100, 3) .. table.concat(groups[price]) end
	return table.concat(order, ",")
end
-- -> { [dungeon] = copper }, the lowest, the highest; nil when nothing in it can be read
function W.UnpackOffers(text)
	local prices, lo, hi = {}, nil, nil
	for group in tostring(text or ""):gmatch("[^,]+") do
		local silver = W.FromBase36(group:sub(1, 3))
		if silver and #group > 3 then
			for id in pairs(W.UnpackDungeons(group:sub(4))) do prices[id] = silver * 100 end
		end
	end
	for _, p in pairs(prices) do lo, hi = math.min(lo or p, p), math.max(hi or p, p) end
	if not lo then return nil end
	return prices, lo, hi
end
