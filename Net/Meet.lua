-- TankMe: who is tanking, and bringing a tank and a player together. GPL-3.0-only (see LICENSE). No frames here.
-- A tank switches one thing on and is there for every dungeon; a player asks; the tank says yes, and one of the two
-- invites. Messages (all "KIND~proto~fields"):
--   D state class level size note    the tank's sign: "open" or "busy"; how many they are; a few words
--   X                                the tank is not there any more
--   Q                                "is anybody tanking?"
--   K name name ...                  the answer to a whispered Q of somebody who knows tanks (or none): ask those, too
--   R id class level size note       a player asks the tank (size 1: invite me; more: I lead a group, I invite you)
--   P id      the tank has it     A id      yes     N id reason     no     C id     the player needs nobody any more
-- D, X and Q go over the channels, the guild and the group, and as whispers to the people a player knows. Everything else
-- counts only as a whisper.
local _, W = ...
local Wire = W.Wire
local MAX_GROUP = 5
local STALE, BEACON = 200, 60
W.STALE = STALE

local function num(v, lo, hi)
	v = tonumber(v)
	if not v or v ~= v then return lo end
	return math.max(lo, math.min(hi, math.floor(v)))
end
local function now() return W.Now() end
local function wall() return (type(time) == "function" and time()) or 0 end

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
local function classOf(text) return tostring(text or ""):upper():match("^[A-Z]+$") or "?" end

---------------------------------------------------------------------------
-- The group: is that player with me, how many are we, do I lead
---------------------------------------------------------------------------
function W.InRaid() return type(IsInRaid) == "function" and W.Plain(IsInRaid()) == true end
-- (a battleground's group: its chat is another one)
function W.InInstanceGroup()
	return type(IsInGroup) == "function" and LE_PARTY_CATEGORY_INSTANCE ~= nil and W.Plain(IsInGroup(LE_PARTY_CATEGORY_INSTANCE)) == true
end
function W.GroupSize() return math.max(1, type(GetNumGroupMembers) == "function" and W.Num(GetNumGroupMembers()) or 1) end
function W.InMyGroup(key)
	local n, raid = W.GroupSize(), W.InRaid()
	for i = 1, raid and n or n - 1 do
		local name = W.UnitName((raid and "raid" or "party") .. i)
		if name and W.Key(name) == key then return true end
	end
	return false
end
-- The game can show a new member a moment before it tells their name
local function nameless()
	local n, raid = W.GroupSize(), W.InRaid()
	for i = 1, raid and n or n - 1 do if not W.UnitName((raid and "raid" or "party") .. i) then return true end end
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

---------------------------------------------------------------------------
-- People: whoever I could ask by whisper. The friends who are on, whoever I whispered with, my target, and everybody I met
-- with TankMe before (kept for 14 days)
---------------------------------------------------------------------------
local PEOPLE_MAX, PEOPLE_KEEP, CIRCLE_MAX = 40, 14 * 86400, 25
function W.Met(key, name)
	local p = W.db.people[key]
	if not p then
		p = {}
		W.db.people[key] = p
	end
	p.name, p.at = W.Full(name), wall()
end
local function peopleSorted()
	local out, oldest = {}, wall() - PEOPLE_KEEP
	for key, p in pairs(W.db.people) do
		if type(p) ~= "table" or type(p.name) ~= "string" or type(p.at) ~= "number" or p.at < oldest then W.db.people[key] = nil
		else out[#out + 1] = { key = key, name = p.name, at = p.at, tank = p.tank and 1 or 0 } end
	end
	table.sort(out, function(a, b)
		if a.tank ~= b.tank then return a.tank > b.tank end
		if a.at ~= b.at then return a.at > b.at end
		return a.key < b.key
	end)
	for i = #out, PEOPLE_MAX + 1, -1 do W.db.people[out[i].key], out[i] = nil, nil end
	return out
end

local talkedTo = {} -- newest first: names I whispered with since I logged in
-- [key] = { name, at, told, near }: who asked me lately, or was told: they hear it when something changes. near: they asked
-- over a channel, so they hear my sign there, too
local watchers, WATCH = {}, 600
local function talked(name)
	name = W.Str(name)
	local key = name and W.Key(name)
	if not key or key == W.myKey then return end
	Wire.Back(key)
	for i, t in ipairs(talkedTo) do if t.key == key then table.remove(talkedTo, i) break end end
	table.insert(talkedTo, 1, { key = key, name = name })
	talkedTo[11] = nil
	-- ("I'm on, do you see me?": now they do)
	if W.db.blocked[key] then return end
	if W.tanking and not watchers[key] then W.TellTank(key, name) end
	if W.Looking and W.Looking() then W.AskStranger(name, "tank") end
end
W.On("CHAT_MSG_WHISPER", function(_, name) talked(name) end)
W.On("CHAT_MSG_WHISPER_INFORM", function(_, name) talked(name) end)

local function myFaction()
	local ok, side = pcall(UnitFactionGroup, "player")
	return ok and W.Str(side) or nil
end
local function askFriends() -- (the client's list of friends may be old, or empty right after login)
	if type(C_FriendList) == "table" and type(C_FriendList.ShowFriends) == "function" then pcall(C_FriendList.ShowFriends) end
end
local function friends(add)
	local F, B = C_FriendList, C_BattleNet
	if type(F) == "table" and type(F.GetNumFriends) == "function" and type(F.GetFriendInfoByIndex) == "function" then
		local ok, n = pcall(F.GetNumFriends)
		for i = 1, math.min(100, ok and W.Num(n) or 0) do
			local ok2, info = pcall(F.GetFriendInfoByIndex, i)
			if ok2 and type(info) == "table" and W.Plain(info.connected) == true then add(info.name, true) end
		end
	end
	if type(B) == "table" and type(B.GetFriendAccountInfo) == "function" and type(BNGetNumFriends) == "function" then
		local side, ok, n = myFaction(), pcall(BNGetNumFriends)
		for i = 1, math.min(200, ok and W.Num(n) or 0) do
			local ok2, account = pcall(B.GetFriendAccountInfo, i)
			local game = ok2 and type(account) == "table" and account.gameAccountInfo
			if type(game) == "table" and W.Plain(game.isOnline) == true and W.Str(game.characterName)
				and (WOW_PROJECT_ID == nil or W.Plain(game.wowProjectID) == WOW_PROJECT_ID)
				and (not W.Str(game.factionName) or game.factionName == side) then add(game.characterName) end
		end
	end
end
local function target(add)
	if type(UnitIsPlayer) == "function" and W.Plain(UnitIsPlayer("target")) == true
		and not (type(UnitIsEnemy) == "function" and W.Plain(UnitIsEnemy("player", "target")) == true) then add(W.UnitName("target"), true) end
end
-- -> { { key, name }, ... }, the likeliest first; everybody: without the limit
function W.Circle(everybody)
	local out, have = {}, {}
	local function add(name, online) -- online: the game says they are
		name = W.Str(name)
		local key = name and W.Key(name)
		if key and online then Wire.Back(key, 60) end
		if not key or key == W.myKey or have[key] or #out >= CIRCLE_MAX and not everybody or W.db.blocked[key] or Wire.Away(key) then return end
		have[key] = true
		out[#out + 1] = { key = key, name = name }
	end
	W.Safe("target", target, add)
	W.Safe("friends", friends, add)
	for _, t in ipairs(talkedTo) do add(t.name) end
	for _, p in ipairs(peopleSorted()) do add(p.name) end
	return out
end

---------------------------------------------------------------------------
-- The tanks a player sees
---------------------------------------------------------------------------
local askedAt, answeredAt, toldMe = {}, {}, {} -- [key] = my last whispered question; the answer to it; the names that came with it
W.askedAt, W.answeredAt = askedAt, answeredAt
W.tanks = {} -- [key] = { key, name, state, class, level, size, note, seen, route }
W.NOTE_MAX, W.WANT_MAX = 60, 40 -- letters (a letter can take two bytes)
Wire.On("D", function(f, sender, key, route)
	local state, class = f[1], classOf(f[2])
	if state ~= "open" and state ~= "busy" or not W.TANK_CLASS[class] then return end
	local old = W.tanks[key]
	local freed = state == "open" and not (old and old.state == "open") -- (new and open, or not busy any more)
	W.db.people[key].tank = true
	W.tanks[key] = {
		key = key, name = sender, state = state, class = class, level = num(f[3], 1, 80), size = num(f[4], 1, 40),
		note = W.Clean(f[5] or "", W.NOTE_MAX * 2), seen = now(), route = route,
	}
	W.Fire("TANKS", key, not old, freed)
	if askedAt[key] and not answeredAt[key] then
		answeredAt[key] = now()
		W.Fire("ANSWERED", key)
	end
end)

-- What I asked of a tank. [key] = { id, key, name, state, at, since, sent, size }
-- asking: sent; silent: nothing came back; got: their TankMe has it; yes: they said yes; joined: together
W.asks = {}
local function setAsk(a, state)
	if a.state == state then return end
	a.state, a.since = state, now()
	W.Fire("ASK", a, state)
end
local function endAsk(key, why)
	local a = W.asks[key]
	if not a then return end
	W.asks[key] = nil
	W.Fire("ASKEND", a, why)
end

Wire.On("X", function(_, _, key)
	local tank, a = W.tanks[key], W.asks[key]
	if a and a.state == "yes" then -- (they said yes and switched off: the invite stands, so the row stays until it ends)
		if tank then tank.seen = now() - STALE end
		return
	end
	W.tanks[key] = nil
	if a and a.state ~= "joined" then W.Unask(key, "closed") end -- (a request that still waits to be sent must not go out later)
	if tank then W.Fire("TANKS", key) end
end)
-- Those who can take somebody first, then the nearest level
function W.TanksSorted()
	local out, level = {}, playerLevel()
	for _, t in pairs(W.tanks) do if not W.db.blocked[t.key] then out[#out + 1] = t end end
	table.sort(out, function(a, b)
		if a.state ~= b.state then return a.state == "open" end
		local da, db = math.abs(a.level - level), math.abs(b.level - level)
		if da ~= db then return da < db end
		return a.key < b.key
	end)
	return out
end

-- Looking for tanks. button: the player clicked, so soon again is fine
local lookedAt
local LOOK, LOOK_BUTTON, ASK, ASK_BUTTON = 60, 4, 180, 15 -- (ASK below STALE: nobody is off the list and not asked)
-- typed: the player wrote this name and waits for the answer
function W.AskName(name, typed)
	local key = W.Key(name)
	if not key or key == W.myKey then return false end
	if answeredAt[key] and now() - answeredAt[key] < 5 then return true end -- (they answer once in three seconds: this is still true)
	askedAt[key], answeredAt[key], toldMe[key] = now(), nil, nil
	if typed then Wire.Question(name) else Wire.Around(name, "Q", "Q") end
	return true
end
-- People from the Group Finder and from chat, ten at a time: whoever had no message yet goes first
local function askOthers(kind)
	local seen, n = kind == "group" and watchers or askedAt, 0
	local others = W.Others(kind)
	for turn = 1, 2 do
		for _, o in ipairs(others) do
			if n >= 10 then return end
			if (seen[o.key] == nil) == (turn == 1) and W.AskStranger(o.name, kind) then n = n + 1 end
		end
	end
end
-- Everybody I know. The tanks on the list first, or they would fall off it; then who waited longest, so a long list of friends
-- leaves nobody out; among those the people who tanked before and all others take turns
local function askCircle(button)
	local t, due, nth = now(), {}, { 0, 0 }
	for _, p in ipairs(W.Circle(true)) do
		local known, asked, met = W.tanks[p.key], askedAt[p.key], W.db.people[p.key]
		local again = known and 60 or button and ASK_BUTTON or ASK
		if not (asked and t - asked < again) and not (known and t - known.seen < 60) then
			local g = met and met.tank and 1 or 2
			nth[g] = nth[g] + 1
			due[#due + 1] = { name = p.name, at = known and -2 or asked or -1, i = nth[g] * 2 + g }
		end
	end
	table.sort(due, function(a, b) if a.at ~= b.at then return a.at < b.at end return a.i < b.i end)
	for i = 1, math.min(CIRCLE_MAX, #due) do W.AskName(due[i].name) end
	askOthers("tank")
end
-- -> true: asked around; false, seconds: too soon
function W.Look(button)
	local t, gap = now(), button and LOOK_BUTTON or LOOK
	if lookedAt and t - lookedAt < gap then return false, math.ceil(gap - (t - lookedAt)) end
	lookedAt = t
	askFriends()
	Wire.Ensure()
	Wire.Renew()
	Wire.Broadcast("Q", "Q")
	askCircle(button)
	return true
end
-- The window is closed, and the page promised to tell when a tank shows up: only those a whisper has to reach, now and then
local quietAt
function W.LookQuietly()
	local t = now()
	if quietAt and t - quietAt < ASK or lookedAt and t - lookedAt < LOOK then return end
	quietAt = t
	askFriends()
	askCircle()
end
-- Nobody is hidden any more: ask around at once, whoever was hidden has to say it again
function W.ShowEverybody()
	for key in pairs(W.db.blocked) do askedAt[key] = nil end
	W.db.blocked, lookedAt = {}, nil
	W.Look(true)
end
-- People from public chat and the Group Finder who may have TankMe: asked once in a while. kind "tank": are you? "group": I am
-- -> true: a message goes out
function W.AskStranger(name, kind)
	local key = W.Key(name)
	if not key or key == W.myKey or W.db.blocked[key] or Wire.Away(key) or W.tanks[key] then return false end
	if kind == "group" then return W.TellTank(key, name) end
	if askedAt[key] and now() - askedAt[key] <= ASK then return false end
	return W.AskName(name)
end

---------------------------------------------------------------------------
-- The player asks
---------------------------------------------------------------------------
local serial = math.random(1, 899999)
local RESEND, REMIND, SILENT, ASK_ENDS, YES_ENDS, ASKS_MAX = 8, 45, 20, 600, 300, 5
function W.AskCount()
	local n = 0
	for _ in pairs(W.asks) do n = n + 1 end
	return n
end
-- Why a tank can't be asked now (nil: they can)
function W.WhyNot(tank)
	if not tank then return "gone" end
	if W.InMyGroup(tank.key) then return "together" end
	if tank.state ~= "open" then return "busy" end
	local mine = W.InGroup() and W.GroupSize() or 1
	if mine > 1 and not W.IsLeader() then return "notleader" end
	if mine >= MAX_GROUP then return "full" end
	if mine > 1 and tank.size > 1 then return "bothgroups" end
	if W.AskCount() >= ASKS_MAX and not W.asks[tank.key] then return "toomany" end
end
local function sendAsk(a)
	Wire.Whisper(a.name, "R", a.id, playerClass(), playerLevel(), a.size, W.Char().want)
	a.sent = now()
end
function W.Ask(key)
	local tank = W.tanks[key]
	local why = W.WhyNot(tank)
	if why then return false, why end
	if W.asks[key] then return false, "asked" end
	serial = serial + 1
	local a = { id = tostring(serial), key = key, name = tank.name, size = W.InGroup() and W.GroupSize() or 1, at = now(), since = now() }
	W.asks[key] = a
	sendAsk(a)
	setAsk(a, "asking")
	return true
end
function W.Unask(key, why)
	local a = W.asks[key]
	if not a then return end
	if a.state ~= "joined" then Wire.Whisper(a.name, "C", a.id) end
	endAsk(key, why or "cancelled")
end
local function mine(f, key)
	local a = W.asks[key]
	return a and a.id == f[1] and a.state ~= "joined" and a or nil
end
Wire.On("P", function(f, _, key)
	local a = mine(f, key)
	if a and a.state ~= "yes" then setAsk(a, "got") end
end)
-- One tank is enough: was another one invited a moment ago, and can they still come?
local function another(a)
	for _, b in pairs(W.asks) do
		if b ~= a and b.state == "yes" and b.invited and now() - b.invited < 60 then
			local t = W.tanks[b.key]
			local elsewhere = t and t.state == "busy" and t.size > 1 and not W.InMyGroup(b.key) and not nameless()
			if not elsewhere then return true end
		end
	end
	return false
end
Wire.On("A", function(f, sender, key)
	local a = mine(f, key)
	if not a then
		-- (asked before a /reload. Asked alone and still alone, their invite comes anyway. Otherwise nobody would invite them,
		-- so they need not wait. f[2]: how many we were when I asked)
		if not W.asks[key] and (W.InGroup() or num(f[2], 1, 4) > 1) and not W.InMyGroup(key) then Wire.Answer(sender, nil, "C", f[1] or "") end
		return
	end
	if a.state == "yes" then a.since = now() end
	a.mine = a.size > 1 or W.InGroup() -- (the tank joins my group: the invite is mine)
	if a.mine and W.IsLeader() then
		if another(a) then W.Unask(key, "grouped") return end
		a.invited = now()
		invite(a.name)
	end
	setAsk(a, "yes")
end)
Wire.On("N", function(f, _, key)
	if mine(f, key) then endAsk(key, f[2] == "closed" and "closed" or "no") end
end)
-- The tank said yes and nothing happened: the leader of a group invites again
function W.InviteTank(key)
	local a = W.asks[key]
	if not a or a.state ~= "yes" or not W.IsLeader() then return false end
	a.since, a.invited = now(), now()
	return invite(a.name)
end

---------------------------------------------------------------------------
-- The tank
---------------------------------------------------------------------------
W.tanking = false
W.queue = {} -- who wants me: { id, key, name, class, level, size, note, state = "waiting" or "accepted", at, since }
local QUEUE_MAX = 20
local beaconAt, beaconAsked = -1e9, false
function W.TankBusy()
	return W.InInstance() or W.InGroup() and (W.GroupSize() >= MAX_GROUP or not W.IsLeader())
end
-- "closed", "busy" or "open"
function W.TankState()
	return not W.tanking and "closed" or W.TankBusy() and "busy" or "open"
end
-- Why I can't take a player alone (size 1) or the leader of a group now (nil: I can)
local function cant(size)
	if not W.InGroup() then return nil end
	if size > 1 then return "bothgroups" end
	return not W.IsLeader() and "notleader" or W.GroupSize() >= MAX_GROUP and "full" or nil
end
local function sign() return W.TankState(), playerClass(), playerLevel(), W.GroupSize(), W.Char().note end
local function sendBeacon()
	if not W.tanking then return end
	beaconAt = now()
	W.Char().open = wall()
	Wire.Reword("D", "D", sign())
	Wire.Broadcast("D", "D", sign())
end
-- "I am a tank", to one player, at most once in two minutes -> true: it goes out
function W.TellTank(key, name)
	if not W.tanking then return false end
	local w = watchers[key]
	if w and w.told and now() - w.told < 120 then return false end
	watchers[key] = { name = name, at = now(), told = now(), near = w and w.near }
	Wire.Around(name, "D", "D", sign())
	return true
end
-- The people I know hear it once each since I switched on, also those who log in later
local greeted = {} -- [key] = true
local function greet()
	local n = 0
	for _, p in ipairs(W.Circle(true)) do
		if not greeted[p.key] and n < CIRCLE_MAX then -- (the rest with the next sign: a long list must not hold that up)
			greeted[p.key] = true
			if W.TellTank(p.key, p.name) then n = n + 1 end
		end
	end
end
-- Groups without a tank, from the Group Finder and from chat: one of them may have TankMe
local function tellGroups()
	if W.TankState() ~= "open" then return end
	askOthers("group")
end
-- Everybody who should know at once: who asked me lately, and the people I know. First who asked in vain before I switched on,
-- then those only a whisper reaches
local function tellAll(kind, ...)
	local t, due = now(), {}
	for key, w in pairs(watchers) do
		if t - w.at > WATCH then watchers[key] = nil
		elseif not Wire.Away(key) and (kind == "D" or w.told) then
			due[#due + 1] = { key = key, w = w, rank = not w.told and 1 or w.near and 3 or 2 }
		end
	end
	table.sort(due, function(a, b)
		if a.rank ~= b.rank then return a.rank < b.rank end
		if a.w.at ~= b.w.at then return a.w.at > b.w.at end
		return a.key < b.key
	end)
	for i = 1, math.min(CIRCLE_MAX, #due) do
		greeted[due[i].key], due[i].w.told = true, t
		local send = due[i].rank == 1 and Wire.Answer or Wire.Around -- (the answer to their question, only later)
		send(due[i].w.name, "D", kind, ...)
	end
	if kind == "D" then greet() end
end
-- Soon, once: several changes in a moment make one sign
function W.BeaconSoon(delay)
	if beaconAsked or not W.tanking then return end
	beaconAsked = true
	W.After(delay or 1.5, function()
		beaconAsked = false
		if not W.tanking then return end
		sendBeacon()
		tellAll("D", sign())
	end)
end
local lastSign
local function signChanged()
	local s = table.concat({ sign() }, "~")
	if s == lastSign then return false end
	lastSign = s
	return true
end

-- Who asks gets the answer as a whisper, so it arrives wherever they are
local function goodTanks(asker)
	local out, bytes, t = {}, 0, now()
	for _, tank in ipairs(W.TanksSorted()) do
		local name = W.Full(tank.name)
		if tank.state == "open" and tank.key ~= asker and t - tank.seen < STALE and #out < 6 and bytes + #name < 200 then
			out[#out + 1], bytes = name, bytes + #name + 1
		end
	end
	return out
end
local repliedAt, directAt = {}, {} -- [key] = when they asked everybody; when they asked me by whisper
Wire.On("Q", function(_, sender, key, route)
	local t, direct = now(), route == "WHISPER"
	local public, private, w = repliedAt[key], directAt[key], watchers[key]
	if private and t - private < (direct and 3 or 20) or not direct and public and t - public < 20 then return end
	if W.tanking then watchers[key] = { name = sender, at = t, told = t, near = not direct or w and w.near }
	elseif direct then watchers[key] = { name = sender, at = t, near = w and w.near } -- (they hear it if I switch on soon)
	else return end
	if direct then directAt[key] = t else repliedAt[key] = t end
	-- (at a random moment when everybody was asked at once; a whisper asked only me)
	W.After(direct and 0.1 or 0.2 + math.random() * 2, function()
		if not direct and (directAt[key] or 0) >= t then return end -- (asked both ways at once: the whisper has its answer)
		if W.tanking then (direct and Wire.Answer or Wire.Crowd)(sender, "D", "D", sign()) end
		if direct then
			local known = goodTanks(key)
			if not W.tanking or #known > 0 then Wire.Answer(sender, "K", "K", unpack(known)) end
		end
	end)
end)
-- They have TankMe; the names are tanks they see. Each of them is asked, nobody is listed on somebody else's word
Wire.On("K", function(f, sender, key)
	if not askedAt[key] or toldMe[key] then return end -- (one answer for each question, however long it had to wait)
	toldMe[key], answeredAt[key] = true, answeredAt[key] or now()
	if W.tanking then W.TellTank(key, sender) end
	for i = 1, math.min(6, #f) do
		local name = W.Clean(f[i], 60)
		local other = W.Key(name)
		if other and #name >= 2 and not W.tanks[other] and not W.db.blocked[other] and not Wire.Away(other)
			and not (askedAt[other] and now() - askedAt[other] < 60) then W.AskName(name) end
	end
	W.Fire("ANSWERED", key)
end)

function W.StartTanking()
	if not W.CanTank() then return false, "class" end
	if W.tanking then return true end
	W.tanking, lastSign, greeted = true, nil, {}
	Wire.Ensure()
	Wire.Renew()
	signChanged()
	sendBeacon()
	tellAll("D", sign())
	tellGroups()
	W.Fire("QUEUE")
	return true
end
-- The tank looks around: a sign to everybody who can be reached, also to those told before -> true, or false: just did
local signedAt
function W.SignAgain()
	local t = now()
	if not W.tanking or signedAt and t - signedAt < 15 then return false end
	signedAt, greeted = t, {}
	askFriends()
	Wire.Ensure()
	Wire.Renew()
	sendBeacon()
	tellAll("D", sign())
	tellGroups()
	return true
end
function W.StopTanking()
	if not W.tanking then return end
	-- (whoever has a yes keeps it: the invite is out)
	for _, c in ipairs(W.queue) do if c.state == "waiting" then Wire.Whisper(c.name, "N", c.id, "closed") end end
	W.tanking, W.restoring, W.queue, W.Char().open = false, false, {}, 0
	Wire.Forget("D") -- (no "I am here" after this)
	Wire.Broadcast("D", "X")
	tellAll("X")
	W.Fire("QUEUE")
end
function W.SetNote(text)
	W.Char().note = W.Clean(text, W.NOTE_MAX * 2)
	W.BeaconSoon(1)
	W.Fire("QUEUE")
end
function W.SetWant(text) W.Char().want = W.Clean(text, W.WANT_MAX * 2) end

local function byId(id) for i, c in ipairs(W.queue) do if c.id == id then return c, i end end end
local function drop(c)
	for i, q in ipairs(W.queue) do if q == c then table.remove(W.queue, i) break end end
	W.Fire("QUEUE")
end
function W.Waiting()
	local n = 0
	for _, c in ipairs(W.queue) do if c.state == "waiting" then n = n + 1 end end
	return n
end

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
-- No. A repeated request can be on its way in the same moment: it gets the same answer, and is no new one
local declined = {} -- [key] = the id of their request
local function sayNo(c)
	declined[c.key] = c.id
	Wire.Whisper(c.name, "N", c.id, "no")
end
Wire.On("R", function(f, sender, key)
	local id = tostring(f[1] or ""):sub(1, 12)
	if id == "" or tooMany(key) then return end
	if not W.tanking then
		if not W.restoring then Wire.Answer(sender, nil, "N", id, "closed") end -- (right after a /reload: they ask again in a moment)
		return
	end
	local c
	for _, q in ipairs(W.queue) do if q.key == key then c = q end end
	if c and c.id == id then Wire.Answer(sender, nil, c.state == "accepted" and "A" or "P", id) return end -- (they did not hear me the first time)
	if declined[key] == id then Wire.Answer(sender, nil, "N", id, "no") return end
	if c then drop(c) end
	local size = num(f[4], 1, 4)
	if #W.queue >= QUEUE_MAX or cant(size) then Wire.Answer(sender, nil, "N", id, "no") return end
	c = { id = id, key = key, name = sender, class = classOf(f[2]), level = num(f[3], 1, 80), size = size,
		note = W.Clean(f[5] or "", W.WANT_MAX * 2), state = "waiting", at = now(), since = now() }
	W.queue[#W.queue + 1] = c
	Wire.Answer(sender, nil, "P", id)
	W.Fire("QUEUE")
	W.Fire("REQUESTED", c)
end)
-- Yes: a player alone is invited at once; the leader of a group invites me. Again: the same once more
-- -> true; false and why: "notleader", "full", "bothgroups"
function W.Accept(id)
	local c = byId(id)
	if not c then return false end
	local why = cant(c.size)
	if why then return false, why end
	c.state, c.since = "accepted", now()
	Wire.Whisper(c.name, "A", c.id, c.size)
	if c.size == 1 then invite(c.name) end
	W.Fire("QUEUE")
	return true
end
function W.Decline(id)
	local c = byId(id)
	if not c then return false end
	sayNo(c)
	drop(c)
	return true
end
-- Nothing from that player counts any more, until the settings show everybody again
function W.Hide(key, name)
	W.db.blocked[key] = name
	for _, c in ipairs(W.queue) do if c.key == key then W.Decline(c.id) break end end
	if W.asks[key] then W.Unask(key) end
	W.tanks[key] = nil
	W.Fire("TANKS", key)
end
Wire.On("C", function(f, _, key)
	for _, c in ipairs(W.queue) do
		if c.key == key and c.id == f[1] then
			drop(c)
			W.Fire("CANCELLED", c)
			return
		end
	end
end)

---------------------------------------------------------------------------
-- The game's own events move things on
---------------------------------------------------------------------------
W.Listen("AWAY", function(key)
	askedAt[key] = nil -- (ask again, and tell them again, as soon as they may be back)
	greeted[key] = nil
	if watchers[key] then watchers[key].told = nil end
	if W.asks[key] and W.asks[key].state ~= "joined" then endAsk(key, "away") end
	for i = #W.queue, 1, -1 do
		local c = W.queue[i]
		if c.key == key then
			drop(c)
			W.Fire("CANCELLED", c, "away")
		end
	end
	if W.tanks[key] then
		W.tanks[key] = nil
		W.Fire("TANKS", key)
	end
	W.Fire("ANSWERED", key)
end)
local NAMES = 20 -- seconds: the game may tell who is in the group a moment after the group itself
function W.CheckGroup()
	local grouped, together, late = W.InGroup(), false, {}
	for key, a in pairs(W.asks) do
		local with = W.InMyGroup(key)
		if with then
			together = together or a.state ~= "joined" -- (only the moment they join: the leader may ask for another one later)
			setAsk(a, "joined")
		elseif a.state == "joined" then endAsk(key, "over")
		elseif grouped and W.IsLeader() and W.GroupSize() < MAX_GROUP then -- (asked alone, maybe, and somebody joined me since)
			local tank = W.tanks[key]
			local both = tank and tank.size > 1
			a.cant = both and (a.cant or now()) or nil
			if both then -- (two groups can't become one. After a yes it may be my group they are in: its names come a moment late)
				if a.state ~= "yes" or now() - a.cant > NAMES then W.Unask(key, "grouped") end
			elseif a.state == "yes" and not a.mine then late[#late + 1] = a end
		end
	end
	-- found somebody, or sits in another group now: the other tanks need not wait
	-- (a tank who just said yes may be the one in this group: the game tells the names a moment later)
	if together or grouped and (not W.IsLeader() or W.GroupSize() >= MAX_GROUP) then
		for key, a in pairs(W.asks) do
			if a.state ~= "joined" and (together or a.state ~= "yes" or now() - a.since > NAMES) then W.Unask(key, "grouped") end
		end
	end
	-- (they said yes when I was alone: their invite can't reach me any more, mine does)
	table.sort(late, function(a, b) return a.since < b.since end)
	for _, a in ipairs(late) do
		if W.asks[a.key] == a and not nameless() then -- (the new one may be them)
			if another(a) then W.Unask(a.key, "grouped")
			else
				a.mine, a.since, a.invited = true, now(), now()
				invite(a.name)
			end
		end
	end
	for i = #W.queue, 1, -1 do
		local c = W.queue[i]
		local no = cant(c.size)
		c.cant = no and (c.cant or now()) or nil
		if W.InMyGroup(c.key) then
			table.remove(W.queue, i)
			W.Fire("JOINED", c)
		elseif no and (c.state == "waiting" or now() - c.cant > NAMES) then -- (no place for them any more: they can ask somebody else)
			table.remove(W.queue, i)
			sayNo(c)
		end
	end
	W.Fire("QUEUE")
	if W.tanking and signChanged() then W.BeaconSoon() end
end
W.On("GROUP_ROSTER_UPDATE", W.CheckGroup)
W.On("PARTY_LEADER_CHANGED", W.CheckGroup)
W.On("PLAYER_ENTERING_WORLD", function() W.After(2, W.CheckGroup) end)

local prunedAt = 0
function W.Tick()
	local t = now()
	local held = Wire.Locked()
	if W.InGroup() and (next(W.asks) or #W.queue > 0) then W.CheckGroup() end
	for key, a in pairs(W.asks) do
		if held then a.at, a.sent = t, t -- (nothing goes out now, so nobody can answer: the times start when it does)
		elseif a.state == "asking" or a.state == "silent" then
			if t - a.at > SILENT then setAsk(a, "silent") end
			if not a.again and t - a.sent >= RESEND then a.again = true sendAsk(a) end
		end
		-- (again now and then: a tank's /reload forgets who waits. Who still knows it only says so)
		if (a.state == "got" or a.state == "silent") and t - a.sent >= REMIND then sendAsk(a) end
		if a.state ~= "joined" and t - a.since > (a.state == "yes" and YES_ENDS or ASK_ENDS) then
			W.Unask(key, a.state == "yes" and "expired" or a.state == "asking" and "unsent" or "timeout")
		end
	end
	for i = #W.queue, 1, -1 do
		local c = W.queue[i]
		if t - c.since > (c.state == "accepted" and YES_ENDS or ASK_ENDS + 60) then drop(c) end -- (their own client gave up by now)
	end
	for key, tank in pairs(W.tanks) do
		if t - tank.seen > STALE and not W.asks[key] then
			W.tanks[key] = nil
			W.Fire("TANKS", key)
		end
	end
	for key, a in pairs(asks) do if t - a.at > ASKS * ASK_EVERY then asks[key] = nil end end
	for _, list in ipairs({ repliedAt, directAt }) do
		for key, at in pairs(list) do if t - at > 60 then list[key] = nil end end
	end
	if W.tanking and t - beaconAt >= BEACON then
		Wire.Renew(600)
		sendBeacon()
		greet()
	end
	if t - prunedAt > 120 then
		prunedAt = t
		for key, w in pairs(watchers) do if t - w.at > WATCH then watchers[key] = nil end end
		peopleSorted()
	end
end
local RESTORE = 900 -- seconds: still tanking after a /reload or a short disconnect
W.OnLogin(function()
	askFriends()
	W.Every(4, W.Tick)
	local open = W.Char().open
	W.restoring = open > 0 and wall() - open < RESTORE
	W.After(3, function() -- (the list of friends is not there before)
		if W.restoring then W.StartTanking() end
		W.restoring = false
	end)
end)
W.Listen("NETWORK", function() -- (a question or a sign from before never left)
	if W.tanking then sendBeacon() end
	if W.Looking and W.Looking() then
		lookedAt = nil
		W.Look()
	end
end)

---------------------------------------------------------------------------
-- How the connection is: for /tankme status and the settings
---------------------------------------------------------------------------
local function ago(at) return at and W.Ago(now() - at) or W.L["never"] end
function W.StatusLines()
	local s, out = Wire.stats, {}
	local function add(...) out[#out + 1] = W.Lf(...) end
	add("TankMe %s, %s", W.VERSION, W.tanking and (W.TankState() == "busy" and W.L["tanking, in a group"] or W.L["tanking"]) or W.L["not tanking"])
	if Wire.Locked() then add("The game holds addon messages back right now. They go out when the fight or the dungeon is over.") end
	if Wire.Mute() then add("This is a trial or restricted account: the game does not deliver its addon messages.") end
	for _, channel in ipairs(W.CHANNELS) do
		add("Channel %s: %s", channel, Wire.Index(channel) and W.L["joined"] or (Wire.tries[channel] or 0) > 1 and W.L["refused by the game, trying again"] or W.L["joining"])
	end
	local function heard(route)
		local h = s.heard[route]
		return h and W.Lf("%d (%s, %s)", h.n, W.ShowName(h.name, nil, "full"), ago(h.at)) or "0"
	end
	add("My own message came back on the channel: %s", ago(s.echo))
	add("Heard from others: whisper %s, channel %s, guild %s, group %s", heard("WHISPER"), heard("CHANNEL"), heard("GUILD"), s.heard.PARTY and heard("PARTY") or heard("RAID"))
	add("Sent: whisper %d, channel %d, guild %d", s.sent.WHISPER or 0, s.sent.CHANNEL or 0, s.sent.GUILD or 0)
	for route, f in pairs(s.failed) do add("Refused: %s %d times, last answer %s", route, f.n, tostring(f.code)) end
	add("People I can ask by whisper: %d", #W.Circle())
	add("Tanks on the list: %d", #W.TanksSorted())
	if s.other then add("%s has another version of TankMe", W.ShowName(s.other.name, nil, "full")) end
	return out
end
