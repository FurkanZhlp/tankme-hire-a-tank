-- TankMe: the group as a formation: who tanks, who heals, who deals damage; the run's clock and deaths; the tank's
-- commands (ready check, pull timer, calls in party chat). GPL-3.0-only (see LICENSE). No frames here.
local _, W = ...
local ROLE = { TANK = true, HEALER = true, DAMAGER = true }

---------------------------------------------------------------------------
-- Roles: what the player set by hand, then the booking, then the game's own role
---------------------------------------------------------------------------
W.roles = {} -- [key] = role, set by a click on the board; forgotten when the group ends
function W.RoleOf(key, unit)
	if W.roles[key] then return W.roles[key] end
	local r = W.ride
	if W.RideLive() and r.key == key then return "TANK" end
	if key == W.myKey then
		if W.RideLive() then return r.role end
		if W.service.open then return "TANK" end
	end
	for _, c in ipairs(W.queue) do if c.key == key and c.state ~= "waiting" then return c.role end end
	if unit and type(UnitGroupRolesAssigned) == "function" then
		local ok, role = pcall(UnitGroupRolesAssigned, unit)
		role = ok and W.Str(role) or nil
		if role and ROLE[role] then return role end
	end
	return "DAMAGER"
end
local NEXT = { DAMAGER = "HEALER", HEALER = "TANK", TANK = "DAMAGER" }
function W.CycleRole(key)
	local now = W.RoleOf(key)
	W.roles[key] = NEXT[now] or "HEALER"
	W.Fire("PARTY")
	W.NeedsChanged()
end

local RANK = { TANK = 1, HEALER = 2, DAMAGER = 3 }
-- The people of a five-player group: { unit, name, key, class, role }, tank first
function W.Party()
	local out, n = {}, 0
	if type(GetNumGroupMembers) == "function" and not (type(IsInRaid) == "function" and W.Plain(IsInRaid()) == true) then
		n = W.Num(GetNumGroupMembers()) or 0
	end
	local units = { "player" }
	for i = 1, math.min(4, n - 1) do units[#units + 1] = "party" .. i end
	for i, unit in ipairs(units) do
		local name = W.UnitName(unit)
		if i == 1 then name = name or W.Me and W.Me() end
		if name then
			local ok, _, class = pcall(UnitClass, unit)
			local key = i == 1 and W.myKey or W.Key(name)
			out[#out + 1] = { unit = unit, name = name, key = key, class = ok and W.Str(class) or "?", role = W.RoleOf(key, unit), order = i }
		end
	end
	table.sort(out, function(a, b)
		if a.role ~= b.role then return RANK[a.role] < RANK[b.role] end
		return a.order < b.order
	end)
	return out
end
function W.Healer()
	for _, m in ipairs(W.Party()) do if m.role == "HEALER" then return m end end
end

---------------------------------------------------------------------------
-- What the tank's group still needs (in the beacon, and on the player's list)
---------------------------------------------------------------------------
function W.Needs()
	local seats, healer = W.Seats(), W.Healer() ~= nil
	for _, c in ipairs(W.queue) do
		if (c.state == "accepted" or c.state == "invited") and (c.role == "HEALER" or c.healer) then healer = true end
	end
	local want = not healer and seats > 0
	return want, math.max(0, seats - ((want and W.Char().keepHealer) and 1 or 0))
end
function W.NeedsChanged() if W.service.open then W.BeaconSoon() end end

---------------------------------------------------------------------------
-- The run: from walking in to walking out
---------------------------------------------------------------------------
local LEFT = 240 -- out that long: the run is over (a run back from the graveyard is shorter)
-- The game's own map ids. The ones with several wings (Scarlet Monastery, Blackrock Spire, Dire Maul, Stratholme) don't
-- say which wing it is: the game's name for the place is shown then
local BY_MAP = { [389] = "rfc", [43] = "wc", [36] = "vc", [33] = "sfk", [48] = "bfd", [34] = "stocks", [90] = "gnomer", [47] = "rfk", [129] = "rfd",
	[70] = "ulda", [209] = "zf", [349] = "mara", [109] = "st", [230] = "brd", [289] = "scholo" }
local function instance()
	if type(GetInstanceInfo) ~= "function" then return nil end
	local ok, name, _, _, _, _, _, _, id = pcall(GetInstanceInfo)
	if not ok then return nil end
	return W.Str(name), W.Num(id)
end
function W.InstanceName() return W.InDungeon() and (instance()) or nil end
local function instanceDungeon()
	local name, id = instance()
	if id and BY_MAP[id] then return BY_MAP[id] end
	if not name then return nil end
	name = name:lower()
	for _, d in ipairs(W.DUNGEONS) do if d.name:lower() == name then return d.id end end
end
-- The dungeon this group is about: the booking's, else the one I am in
function W.GroupDungeon()
	if W.RideLive() then return W.ride.dungeon end
	for _, c in ipairs(W.queue) do if c.state == "joined" or c.state == "accepted" or c.state == "invited" then return c.dungeon end end
	return W.InDungeon() and instanceDungeon() or nil
end
function W.TickRun()
	local t = W.Now()
	if W.InDungeon() then
		local run = W.run
		if not run then
			run = { start = t, deaths = 0, down = {} }
			W.run = run
			W.Fire("PARTY")
		end
		run.seen, run.dungeon = t, W.GroupDungeon() or run.dungeon
		for _, m in ipairs(W.Party()) do
			local ok, dead = pcall(UnitIsDeadOrGhost, m.unit)
			dead = ok and W.Plain(dead)
			if dead == true and not run.down[m.key] then
				run.down[m.key], run.deaths = true, run.deaths + 1
				W.Fire("PARTY")
			elseif dead == false then
				run.down[m.key] = nil
			end
		end
	elseif W.run and t - (W.run.seen or t) > LEFT then
		W.lastRun, W.run = W.run, nil
		W.Fire("PARTY")
	end
end
W.OnLogin(function() W.Every(1, W.TickRun) end)

---------------------------------------------------------------------------
-- Commands. Each returns true, or false and why ("alone", "leader", "locked", "missing")
---------------------------------------------------------------------------
local function locked() -- the game takes no chat (a countdown travels as chat) in a fight
	local C = C_ChatInfo
	if type(C) ~= "table" or type(C.InChatMessagingLockdown) ~= "function" then return false end
	local ok, on = pcall(C.InChatMessagingLockdown)
	return ok and W.Plain(on) == true
end
W.ready = {} -- [key] = true / false while a ready check runs
function W.ReadyCheck()
	if not W.InGroup() then return false, "alone" end
	if not W.IsLeader() then return false, "leader" end
	local fn = type(C_PartyInfo) == "table" and C_PartyInfo.DoReadyCheck or DoReadyCheck
	if type(fn) ~= "function" then return false, "missing" end
	return (pcall(fn))
end
-- seconds 0: stop it. A boss mod's own timer is started too, so everyone sees the one they know
function W.Pull(seconds)
	if not W.InGroup() then return false, "alone" end
	local done = false
	local mod = type(SlashCmdList) == "table" and (SlashCmdList.BIGWIGSPULL or SlashCmdList.DEADLYBOSSMODSPULL)
	if type(mod) == "function" then done = pcall(mod, tostring(seconds)) end
	if locked() then return done, "locked" end
	if type(C_PartyInfo) == "table" and type(C_PartyInfo.DoCountdown) == "function" then
		done = pcall(C_PartyInfo.DoCountdown, seconds) or done
	elseif not done then
		local why
		done, why = W.Say(seconds > 0 and "Pull in " .. seconds or "Hold: no pull")
		if not done then return false, why end
	end
	W.pullAt = seconds > 0 and W.Now() + seconds or nil
	W.Fire("PARTY")
	return done
end
function W.Say(text)
	if not W.InGroup() then return false, "alone" end
	if locked() then return false, "locked" end
	local fn = type(C_ChatInfo) == "table" and C_ChatInfo.SendChatMessage or SendChatMessage
	if type(fn) ~= "function" then return false, "missing" end
	return (pcall(fn, text, "PARTY"))
end

W.On("READY_CHECK", function(from)
	W.ready = {}
	from = W.Str(from)
	if from and W.Key(from) then W.ready[W.Key(from)] = true end
	W.readyAt = W.Now()
	W.Fire("PARTY")
end)
W.On("READY_CHECK_CONFIRM", function(unit, ok)
	local name = W.Str(unit) and W.UnitName(unit)
	if name then W.ready[W.Key(name)] = W.Plain(ok) == true end
	W.Fire("PARTY")
end)
W.On("READY_CHECK_FINISHED", function()
	W.After(6, function()
		if W.readyAt and W.Now() - W.readyAt < 5 then return end
		W.ready, W.readyAt = {}, nil
		W.Fire("PARTY")
	end)
end)
W.On("GROUP_ROSTER_UPDATE", function()
	if not W.InGroup() then W.roles, W.ready = {}, {} end
	W.Fire("PARTY")
end)
