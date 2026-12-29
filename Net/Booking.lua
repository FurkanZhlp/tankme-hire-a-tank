-- TankMe: who is tanking, and a booking from request to the end of the run. GPL-3.0-only (see LICENSE).
-- Two sides: the player who books (W.ride) and the tank (W.queue). No frames here.
-- Messages (all "KIND~proto~fields"):
--   channel (and guild)
--            D state class level queue seats runs rating health armour defence style traits healer dps gear offers reserve note
--              the tank's beacon (healer 1: still needs one; dps: places left for damage; gear: their score, 0: not shown;
--              offers: the dungeons and what each costs, see Core/Prices.lua)
--            Q                                                              "tanks, please say so again"
--            X                                                              the tank closed, or has no dungeon left
--   whisper  R id dungeon price class level role size healer gear
--              request (size 1: invite me; more: I lead a group, I invite you; healer 1: that group has one; gear: my score)
--            P id place     you are in line        A id     accepted       N id reason   declined
--            I id           the invite is sent     C id     cancelled      F id          the run is over
--            S id stars     the player's rating
local _, W = ...
local Wire = W.Wire
local MAX_GROUP = 5
local STALE, BEACON = 200, 60
W.STALE = STALE
local WAIT = { requesting = 60, accepted = 600, invited = 300, queued = 3600 }
local UNTOLD = 90 -- a player who never heard a place in line gave up after 60 seconds: their row goes a little later
local LOOK_AGAIN = 20 -- somebody missing from the group: a disconnect or a zone change can blink, so it is looked at again
W.WAIT = WAIT

local function num(v, lo, hi)
	v = tonumber(v)
	if not v or v ~= v then return lo end
	return math.max(lo, math.min(hi, math.floor(v)))
end
local function now() return W.Now() end
local function wall() return (type(time) == "function" and time()) or 0 end
local serial = math.random(1, 899999)
local function newId()
	serial = serial + 1
	return tostring(serial)
end

local function playerClass()
	local ok, _, class = pcall(UnitClass, "player")
	return ok and W.Str(class) or "?"
end
local function playerLevel()
	local ok, l = pcall(UnitLevel, "player")
	return ok and W.Num(l) or 1
end
W.PlayerClass, W.PlayerLevel = playerClass, playerLevel

-- Who can tank with TankMe: the classes with a taunt and talents for it. (A Shaman has neither.)
W.TANK_CLASS = { WARRIOR = true, PALADIN = true, DRUID = true }
function W.CanTank() return W.TANK_CLASS[playerClass()] == true end

---------------------------------------------------------------------------
-- The group: is that player with me, how many are we, do I lead
---------------------------------------------------------------------------
local function groupUnits()
	local n = type(GetNumGroupMembers) == "function" and W.Num(GetNumGroupMembers()) or 0
	local raid = type(IsInRaid) == "function" and W.Plain(IsInRaid()) == true
	return n or 0, raid
end
function W.GroupSize() return math.max(1, (groupUnits())) end
function W.InMyGroup(key)
	local n, raid = groupUnits()
	for i = 1, raid and n or math.max(0, n - 1) do
		local name = W.UnitName((raid and "raid" or "party") .. i)
		if name and W.Key(name) == key then return true end
	end
	return false
end
function W.IsLeader()
	if not W.InGroup() then return true end
	return type(UnitIsGroupLeader) == "function" and W.Plain(UnitIsGroupLeader("player")) == true
end
local function invite(name)
	local fn = type(C_PartyInfo) == "table" and C_PartyInfo.InviteUnit or InviteUnit
	if type(fn) ~= "function" then return false end
	return (pcall(fn, W.Full(name)))
end
local function inDungeon()
	if type(IsInInstance) ~= "function" then return false end
	local ok, inside, kind = pcall(IsInInstance)
	return ok and W.Plain(inside) == true and W.Plain(kind) == "party"
end
W.InDungeon = inDungeon

---------------------------------------------------------------------------
-- The tanks online (what the player's list shows)
---------------------------------------------------------------------------
W.tanks = {}
Wire.On("D", function(f, sender, key)
	local old = W.tanks[key]
	local state = f[1]
	if state ~= "open" and state ~= "busy" and state ~= "paused" then return end
	local class = tostring(f[2] or ""):upper()
	if not W.TANK_CLASS[class] then return end
	local prices, low, high = W.UnpackOffers(f[16])
	if not prices then return end
	local t = {
		key = key, name = sender, state = state, seen = now(),
		class = class, level = num(f[3], 1, 80),
		queue = num(f[4], 0, 40), seats = num(f[5], 0, 4), runs = num(f[6], 0, 99999), rating = num(f[7], 0, 50) / 10,
		hp = num(f[8], 0, 99999), armour = num(f[9], 0, 99999), defence = num(f[10], 0, 999),
		style = W.StyleOf(f[11]), traits = W.UnpackTraits(f[12]), healer = f[13] ~= "0", dps = num(f[14], 0, 4),
		gear = num(f[15], 0, W.GEAR_SCORE_MAX), prices = prices, dungeons = prices, low = low, high = high,
		reserve = W.Clean(f[17] or "", 30), note = W.Clean(f[18] or "", 40),
	}
	W.tanks[key] = t
	W.Fire("TANKS", key)
	if state == "open" and not (old and old.state == "open") then
		for id in pairs(t.dungeons) do
			if W.db.watch[id] then
				W.db.watch[id] = nil
				W.Fire("WATCHED", t, id)
				break
			end
		end
	end
end)
Wire.On("X", function(_, _, key)
	if W.tanks[key] then
		W.tanks[key] = nil
		W.Fire("TANKS", key)
	end
end)

function W.Tank(key) return W.tanks[key] end
-- The list: open first, favourites before the rest, then the lower price. dungeon: only tanks for that one; among: for
-- any of these (entries of W.DUNGEONS)
local RANK = { open = 1, busy = 2, paused = 3 }
function W.TanksSorted(dungeon, among)
	local out, fav = {}, W.db.favourites
	local function price(t)
		if among then return (W.PriceRange(t, among)) end
		return W.PriceOf(t, dungeon)
	end
	for _, t in pairs(W.tanks) do
		if not W.db.blocked[t.key] and (not dungeon or t.dungeons[dungeon]) and (not among or price(t)) then out[#out + 1] = t end
	end
	table.sort(out, function(a, b)
		if a.state ~= b.state then return RANK[a.state] < RANK[b.state] end
		local fa, fb = fav[a.key] and 1 or 0, fav[b.key] and 1 or 0
		if fa ~= fb then return fa > fb end
		local pa, pb = price(a), price(b)
		if pa ~= pb then return pa < pb end
		if a.rating ~= b.rating then return a.rating > b.rating end
		return a.key < b.key
	end)
	return out
end

local askedAt
function W.AskTanks(force)
	local t = now()
	Wire.Ensure()
	if askedAt and t - askedAt < (force and 20 or 90) then return false, math.ceil((force and 20 or 90) - (t - askedAt)) end
	askedAt = t
	Wire.Broadcast("Q", "Q")
	return true
end

---------------------------------------------------------------------------
-- The player's booking
---------------------------------------------------------------------------
local LIVE = { requesting = true, queued = true, accepted = true, invited = true, ingroup = true, inside = true }
function W.RideLive() return W.ride ~= nil and LIVE[W.ride.state] == true end

local function setRide(state, why)
	local r = W.ride
	if not r or r.state == state then return end
	r.state, r.why, r.since = state, why, now()
	W.Fire("RIDE", state)
end
W._setRide = setRide

-- Why a request can't be sent now (nil: it can)
function W.WhyNot(tank)
	if W.RideLive() then return "busy" end
	if not tank then return "gone" end
	if tank.state == "paused" then return "paused" end
	if W.InGroup() and not W.IsLeader() then return "notleader" end
	if W.InMyGroup(tank.key) then return "together" end
	if W.InGroup() and W.GroupSize() >= MAX_GROUP then return "full" end
	if W.InGroup() and W.GroupSize() > 1 then return nil end -- (they join my group: my places count, not theirs)
	if tank.state == "open" and W.db.role == "HEALER" and not tank.healer then return "nohealer" end
	if tank.state == "open" and W.db.role ~= "HEALER" and tank.dps <= 0 then return "nodps" end
	return nil
end

function W.Request(key, dungeon, role)
	local tank = W.tanks[key]
	local why = W.WhyNot(tank)
	if why then return false, why end
	local price = tank.prices[dungeon]
	if not price then return false, "nodungeon" end
	local size = W.InGroup() and W.GroupSize() or 1
	W.ride = {
		id = newId(), key = key, name = tank.name, tank = tank, dungeon = dungeon, price = price, size = size,
		role = role or "DAMAGER", state = "new", at = now(), wall = wall(),
	}
	setRide("requesting")
	Wire.Whisper(tank.name, "R", W.ride.id, dungeon, price, playerClass(), playerLevel(), W.ride.role, size, size > 1 and W.db.groupHealer and 1 or 0,
		W.SharedScore())
	return true
end

function W.CancelRide()
	local r = W.ride
	if not W.RideLive() then return end
	Wire.Whisper(r.name, "C", r.id)
	setRide("cancelled")
end
function W.DismissRide()
	if W.RideLive() then return end
	W.ride = nil
	W.Fire("RIDE", nil)
end

local function mine(f, key)
	local r = W.ride
	return r and r.key == key and r.id == f[1] and LIVE[r.state] and r or nil
end
Wire.On("P", function(f, _, key)
	local r = mine(f, key)
	if not r or (r.state ~= "requesting" and r.state ~= "queued") then return end
	r.place = num(f[2], 1, 40)
	if r.state == "queued" then W.Fire("RIDE", "queued") else setRide("queued") end
end)
Wire.On("A", function(f, _, key)
	local r = mine(f, key)
	if r and (r.state == "requesting" or r.state == "queued") then setRide("accepted") end
end)
Wire.On("N", function(f, _, key)
	if mine(f, key) then setRide("declined", W.Clean(f[2] or "", 40)) end
end)

-- The leader of a waiting group invites the tank (a click)
function W.InviteTank()
	local r = W.ride
	if not r or r.size < 2 or (r.state ~= "accepted" and r.state ~= "invited") then return false end
	invite(r.name)
	Wire.Whisper(r.name, "I", r.id)
	setRide("invited")
	return true
end

local function finishRide(stay)
	local r = W.ride
	if not r then return end
	local run = W.run or W.lastRun
	table.insert(W.db.runs, 1, { at = wall(), tank = r.name, key = r.key, class = r.tank.class, dungeon = r.dungeon,
		price = r.price, took = r.insideAt and math.floor((r.missing or now()) - r.insideAt) or nil,
		deaths = r.insideAt and run and run.deaths or nil, role = r.role })
	while #W.db.runs > 200 do table.remove(W.db.runs) end
	r.record = W.db.runs[1]
	if not stay then Wire.Whisper(r.name, "F", r.id) end
	setRide("done")
end
-- The player says the run is over
function W.FinishRide()
	local r = W.ride
	if r and (r.state == "ingroup" or r.state == "inside") then finishRide(false) return true end
	return false
end
function W.RateRide(stars)
	local r = W.ride
	if not r or r.state ~= "done" or not r.record or r.record.stars then return false end
	r.record.stars = num(stars, 1, 5)
	Wire.Whisper(r.name, "S", r.id, r.record.stars)
	W.Fire("RIDE", "done")
	return true
end

---------------------------------------------------------------------------
-- The tank's side
---------------------------------------------------------------------------
W.queue = {}
W.service = { open = false, paused = false }
local QLIVE = { waiting = true, accepted = true, invited = true, joined = true }

local function reindex() -- the ones still waiting hear their place in line when it changes
	local place = 0
	local running = W.TankBusy()
	for _, c in ipairs(W.queue) do
		if c.state == "waiting" then
			place = place + 1
			if running and c.told ~= place and Wire.Answer(c.name, "P", c.id, place) then c.told = place end
		end
	end
end
function W.QueueCount(state)
	local n = 0
	for _, c in ipairs(W.queue) do if (state and c.state == state) or (not state and QLIVE[c.state]) then n = n + 1 end end
	return n
end
-- Seats left for players who come alone
function W.Seats()
	local held = 0
	for _, c in ipairs(W.queue) do if c.state == "accepted" or c.state == "invited" then held = held + 1 end end
	return math.max(0, MAX_GROUP - W.GroupSize() - held)
end
function W.TankBusy()
	return inDungeon() or (W.InGroup() and (W.Seats() <= 0 or not W.IsLeader()))
end
function W.TankState()
	if not W.service.open then return "closed" end
	if W.service.paused then return "paused" end
	return W.TankBusy() and "busy" or "open"
end
function W.TankRating()
	local c = W.Char()
	return c.starCount > 0 and c.starSum / c.starCount or 0
end

local beaconAt, beaconAsked = -1e9, false
function W.SendBeacon()
	if not W.service.open then return end
	Wire.Ensure()
	local c, my = W.Char(), W.MyStats()
	local healer, dps = W.Needs()
	beaconAt = now()
	W.Reprice()
	local offers = W.PackOffers()
	if offers == "" then Wire.Broadcast("D", "X") return end -- (no dungeon left: off the lists until there is one)
	-- (the free words stand last: a long list of prices makes them shorter, nothing else)
	Wire.Broadcast("D", "D", W.TankState(), playerClass(), playerLevel(), W.QueueCount("waiting"), W.TankBusy() and 0 or math.min(4, W.Seats()),
		c.runCount, math.floor(W.TankRating() * 10 + 0.5), my.hp, my.armour, my.defence, (W.STYLES[c.style] or W.STYLES.steady).code,
		W.PackTraits(c), healer and 1 or 0, dps, W.SharedScore(), offers, c.reserve, c.note)
end
-- Soon, once: several changes in a moment make one beacon
local function beaconSoon(delay)
	if beaconAsked or not W.service.open then return end
	beaconAsked = true
	W.After(delay or 1.5, function() beaconAsked = false W.SendBeacon() end)
end
W.BeaconSoon = beaconSoon
-- Somebody asks, or has an old beacon. Once in 15 seconds is enough, and at a random moment, so not all tanks answer at once
local function sayAgain()
	if W.service.open and now() - beaconAt > 15 then beaconSoon(0.5 + math.random() * 4) end
end
Wire.On("Q", sayAgain)

function W.OpenService()
	local c = W.Char()
	if not W.CanTank() then return false, "class" end
	if next(c.dungeons) == nil then return false, "nodungeon" end
	Wire.Ensure()
	W.service.open, W.service.paused = true, false
	c.setUp = true
	W.SendBeacon()
	W.Fire("QUEUE")
	return true
end
function W.CloseService()
	if not W.service.open then return end
	for _, c in ipairs(W.queue) do
		if c.state == "waiting" or c.state == "accepted" or c.state == "invited" then
			c.state = "gone"
			Wire.Whisper(c.name, "N", c.id, "closed")
		end
	end
	W.service.open, W.service.paused = false, false
	Wire.Broadcast("D", "X")
	W.Prune()
end
function W.PauseService(on)
	if not W.service.open then return end
	W.service.paused = on and true or false
	W.SendBeacon()
	W.Fire("QUEUE")
end

function W.Prune()
	for i = #W.queue, 1, -1 do if W.queue[i].state == "gone" then table.remove(W.queue, i) end end
	if W.QueueCount("joined") == 0 then W.runStarted = nil end
	reindex()
	beaconSoon()
	W.Fire("QUEUE")
end
local function byId(id, key)
	for _, c in ipairs(W.queue) do if c.id == id and (not key or c.key == key) then return c end end
end
function W.Customer(id) return byId(id) end

-- One player's requests: three at once, then one in five seconds. The rest get no answer
local ASKS, ASK_EVERY = 3, 5
local asks = {} -- [key] = { left, at }
local function tooMany(key)
	local t, a = now(), asks[key]
	if not a then
		a = { left = ASKS, at = t }
		asks[key] = a
	end
	a.left, a.at = math.min(ASKS, a.left + (t - a.at) / ASK_EVERY), t
	if a.left < 1 then return true end
	a.left = a.left - 1
	return false
end
Wire.On("R", function(f, sender, key)
	local id, dungeon = tostring(f[1] or ""):sub(1, 12), f[2]
	if id == "" or tooMany(key) then return end
	local ch = W.Char()
	if not W.service.open or W.service.paused then Wire.Answer(sender, "N", id, W.service.open and "paused" or "closed") return end
	if not W.Dungeon(dungeon) or not ch.dungeons[dungeon] then Wire.Answer(sender, "N", id, "dungeon") return end
	local price = num(f[3], 0, W.PRICE_MAX)
	if not W.HonoursPrice(dungeon, price) then -- (an old beacon: tell everyone the new price, take no booking at a wrong one)
		Wire.Answer(sender, "N", id, "price")
		sayAgain()
		return
	end
	for _, c in ipairs(W.queue) do -- a new request replaces that player's earlier one
		if c.key == key and c.state ~= "joined" then c.state = "gone" end
	end
	if W.QueueCount() >= 20 then Wire.Answer(sender, "N", id, "full") return end
	W.queue[#W.queue + 1] = {
		id = id, key = key, name = sender, dungeon = dungeon, price = price,
		class = tostring(f[4] or ""):upper():match("^[A-Z]+$") or "?", level = num(f[5], 1, 80),
		role = f[6] == "HEALER" and "HEALER" or "DAMAGER", size = num(f[7], 1, 4), healer = f[8] == "1", gear = num(f[9], 0, W.GEAR_SCORE_MAX),
		state = "waiting", at = now(),
	}
	W.Prune()
	W.Fire("REQUESTED", W.queue[#W.queue])
end)

function W.Accept(id)
	local c = byId(id)
	if not c or c.state ~= "waiting" then return false end
	c.state, c.since = "accepted", now()
	Wire.Whisper(c.name, "A", c.id)
	W.Prune()
	return true
end
function W.Decline(id, reason)
	local c = byId(id)
	if not c or c.state == "joined" then return false end
	c.state = "gone"
	Wire.Whisper(c.name, "N", c.id, reason or "declined")
	W.Prune()
	return true
end
-- Turned down for good: nothing from that player counts any more, until the settings show everybody again
function W.HideCustomer(id)
	local c = byId(id)
	if not c or c.state == "joined" then return false end
	W.db.blocked[c.key] = c.name
	return W.Decline(id)
end
-- The tank invites a player who came alone (a click)
function W.InviteCustomer(id)
	local c = byId(id)
	if not c or c.size > 1 or (c.state ~= "accepted" and c.state ~= "invited") then return false end
	invite(c.name)
	c.state, c.since = "invited", now()
	Wire.Whisper(c.name, "I", c.id)
	W.Fire("QUEUE")
	return true
end
local function logRun(c)
	local ch, run = W.Char(), W.run or W.lastRun
	if run and (run.seen or run.start) < (c.since or 0) then run = nil end -- (an earlier run, before this player joined)
	table.insert(ch.log, 1, { id = c.id, key = c.key, at = wall(), name = c.name, dungeon = c.dungeon, price = c.price, size = c.size,
		role = c.role, deaths = run and run.deaths })
	while #ch.log > 300 do table.remove(ch.log) end
	c.state = "gone"
	if W.QueueCount("joined") == 0 then ch.runCount = ch.runCount + 1 end -- (the last one of the group: one run)
end
-- The tank says the run is over: everyone in it hears it
function W.FinishRun()
	local any = false
	for _, c in ipairs(W.queue) do
		if c.state == "joined" then
			Wire.Whisper(c.name, "F", c.id)
			logRun(c)
			any = true
		end
	end
	if not any then return false end
	W.Prune()
	return true
end

-- What the tank's big card says and does now: { act, title, sub, id, colour }
function W.TankPlan()
	if not W.service.open then return { act = "open", colour = "off" } end
	local waiting, wait, joined
	for _, c in ipairs(W.queue) do
		if c.state == "accepted" and c.size == 1 then return { act = "invite", customer = c, colour = "go" } end
		if c.state == "waiting" then waiting = waiting or c end
		if c.state == "invited" or c.state == "accepted" then wait = wait or c end
		if c.state == "joined" then joined = (joined or 0) + 1 end
	end
	if W.groupInvite and wait and wait.key == W.groupInvite then return { act = "join", customer = wait, colour = "go" } end
	if waiting and not W.TankBusy() then return { act = "accept", customer = waiting, colour = "go" } end
	if joined and inDungeon() then return { act = "finish", count = joined, colour = "wait", inside = true } end
	if wait then return { act = "wait", customer = wait, colour = "wait" } end
	if joined then return { act = "finish", count = joined, colour = "wait" } end
	return { act = "idle", colour = "off" }
end

---------------------------------------------------------------------------
-- Messages both sides can get
---------------------------------------------------------------------------
Wire.On("I", function(f, _, key)
	local r = mine(f, key)
	if r and (r.state == "accepted" or r.state == "invited") then setRide("invited") return end
	local c = byId(f[1], key)
	if c and c.state == "accepted" then
		c.state, c.since = "invited", now()
		W.Fire("QUEUE")
	end
end)
Wire.On("C", function(f, _, key)
	local c = byId(f[1], key)
	if c then
		c.state = "gone"
		W.Prune()
		W.Fire("CANCELLED", c)
	end
end)
Wire.On("F", function(f, _, key)
	local r = mine(f, key)
	if r and (r.state == "ingroup" or r.state == "inside") then finishRide(true) return end
	local c = byId(f[1], key)
	if c and c.state == "joined" then
		logRun(c)
		W.Prune()
	end
end)
Wire.On("S", function(f, _, key)
	local ch, stars = W.Char(), tonumber(f[2])
	if stars ~= 1 and stars ~= 2 and stars ~= 3 and stars ~= 4 and stars ~= 5 then return end
	for _, l in ipairs(ch.log) do -- one rating, for a run that is in the log, from the player who was in it
		if l.id == f[1] and l.key == key and not l.stars then
			l.stars = stars
			ch.starSum, ch.starCount = ch.starSum + l.stars, ch.starCount + 1
			W.Fire("RATED", l)
			beaconSoon()
			W.Fire("QUEUE")
			return
		end
	end
end)

---------------------------------------------------------------------------
-- The game's own events move a booking on
---------------------------------------------------------------------------
local INVITE_STANDS = 60 -- the game's own box is gone by then; when the player turns it down, no event may tell
local inviteAt = 0
local function inviteGone()
	if not W.groupInvite then return end
	W.groupInvite = nil
	W.Fire("QUEUE")
end
W.On("PARTY_INVITE_CANCEL", inviteGone)
W.On("PARTY_INVITE_REQUEST", function(name)
	name = W.Str(name)
	W.groupInvite, inviteAt = name and W.Key(name) or nil, now()
	W.After(INVITE_STANDS, function() if now() - inviteAt >= INVITE_STANDS - 1 then inviteGone() end end)
	local r = W.ride
	if r and r.key == W.groupInvite and (r.state == "accepted" or r.state == "invited") then
		setRide("invited")
		W.Fire("RIDE", "invited")
	end
	W.Fire("QUEUE")
end)
-- The game's box is put away. It turns the invite down when it is hidden without this mark
local function closeInviteBox()
	local box = type(StaticPopup_FindVisible) == "function" and StaticPopup_FindVisible("PARTY_INVITE")
	if type(box) ~= "table" or type(StaticPopup_Hide) ~= "function" then return end
	box.inviteAccepted = 1
	StaticPopup_Hide("PARTY_INVITE")
end
-- A click on "Accept invite": only an invite from the tank or player of this booking
function W.AcceptInvite()
	local from = W.groupInvite
	if not from or type(AcceptGroup) ~= "function" then return false end
	local known = W.RideLive() and W.ride.key == from
	for _, c in ipairs(W.queue) do known = known or c.key == from end
	if not known then return false end
	if not pcall(AcceptGroup) then return false end -- (the game's box stays: it is the way that is left)
	pcall(closeInviteBox)
	W.groupInvite = nil
	return true
end

function W.CheckGroup()
	if W.InGroup() then W.groupInvite = nil end
	local r = W.ride
	if W.RideLive() then
		local with = W.InMyGroup(r.key)
		if with and (r.state == "accepted" or r.state == "invited" or r.state == "queued" or r.state == "requesting") then
			setRide("ingroup")
		end
		if with and r.state == "ingroup" and inDungeon() then
			r.insideAt = now()
			setRide("inside")
		elseif not with and (r.state == "ingroup" or r.state == "inside") and not r.missing then
			r.missing = now()
			W.After(LOOK_AGAIN, function()
				local gone = (r.state == "ingroup" or r.state == "inside") and not W.InMyGroup(r.key)
				if gone and r.state == "inside" then finishRide(false)
				elseif gone then
					Wire.Whisper(r.name, "C", r.id)
					setRide("cancelled", "left")
				end
				r.missing = nil
			end)
		end
	end
	local changed = false
	for _, c in ipairs(W.queue) do
		local with = W.InMyGroup(c.key)
		if with and (c.state == "accepted" or c.state == "invited") then
			c.state, c.since, changed = "joined", now(), true
			W.runStarted = W.runStarted or now()
		elseif not with and c.state == "joined" and not c.missing then
			c.missing = true
			W.After(LOOK_AGAIN + 10, function() -- (their own client looks again earlier: its C or F knows better how it ended)
				c.missing = nil
				if c.state == "joined" and not W.InMyGroup(c.key) then
					if W.runStarted and now() - W.runStarted > 300 then logRun(c) else c.state = "gone" end
					W.Prune()
				end
			end)
		end
	end
	if changed then W.Prune() else reindex() W.Fire("QUEUE") end
	beaconSoon()
end
W.On("GROUP_ROSTER_UPDATE", W.CheckGroup)
W.On("PLAYER_ENTERING_WORLD", function() W.After(2, W.CheckGroup) end)

function W.TickBooking()
	local t = now()
	local r = W.ride
	if W.RideLive() and WAIT[r.state] and t - r.since > WAIT[r.state] then
		Wire.Whisper(r.name, "C", r.id)
		setRide("timeout")
	end
	local gone = false
	for _, c in ipairs(W.queue) do
		if (c.state == "accepted" or c.state == "invited") and t - (c.since or c.at) > 600 then
			Wire.Whisper(c.name, "N", c.id, "timeout")
			c.state, gone = "gone", true
		elseif c.state == "waiting" and t - c.at > (c.told and WAIT.queued or UNTOLD) then -- (their own client gave up by now, or is gone)
			c.state, gone = "gone", true
		end
	end
	if gone then W.Prune() end
	for key, a in pairs(asks) do if t - a.at > ASKS * ASK_EVERY then asks[key] = nil end end
	local dropped = false
	for key, tank in pairs(W.tanks) do
		if t - tank.seen > STALE then W.tanks[key], dropped = nil, true end
	end
	if dropped then W.Fire("TANKS") end
	if W.service.open and t - beaconAt >= BEACON then W.SendBeacon() end
end
W.OnLogin(function() W.Every(5, W.TickBooking) end)
W.Listen("NETWORK", function(on)
	if on then
		askedAt = nil -- (a question from before never left)
		W.After(2, function() W.AskTanks() W.SendBeacon() end)
	end
end)
