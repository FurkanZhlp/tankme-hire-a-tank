-- TankMe: the game's own Group Finder as another way to meet: it knows everybody on every layer, with or without TankMe.
-- TankMe only searches there, after a click of the player (the game allows it nowhere else), and reads the answer: players
-- alone who tank, and groups without a tank. It never makes, changes or removes a listing. GPL-3.0-only (see LICENSE).
-- No frames here. Loads before Net/Chat.lua.
local _, W = ...
local Finder = {}
W.Finder = Finder
local KEEP = 600 -- seconds a listing is shown after it was last seen
local GAP = 8    -- seconds between two searches

-- People who are not on TankMe's network: from the Group Finder and from public chat (Net/Chat.lua)
W.others = {} -- [key] = { key, name, kind = "tank" or "group", class, level, size, text, at, source = "finder" or "chat" }
function W.AddOther(o)
	o.key = o.key or W.Key(o.name)
	if not o.key or o.key == W.myKey or W.db.blocked[o.key] then return false end
	o.at = W.Now()
	W.others[o.key] = o
	return true
end
-- The newest first. Nobody twice: a tank with TankMe, or a player who asks me, stands in the list above
function W.Others(kind)
	local out, t, asks = {}, W.Now(), {}
	for _, c in ipairs(W.queue) do asks[c.key] = true end
	for key, o in pairs(W.others) do
		if t - o.at > KEEP then W.others[key] = nil
		elseif o.kind == kind and not W.db.blocked[key] and not W.tanks[key] and not asks[key] and not W.InMyGroup(key) then out[#out + 1] = o end
	end
	table.sort(out, function(a, b) if a.at ~= b.at then return a.at > b.at end return a.key < b.key end)
	return out
end

---------------------------------------------------------------------------
-- The search
---------------------------------------------------------------------------
local function api(name)
	local L = C_LFGList
	return type(L) == "table" and type(L[name]) == "function" and L[name] or nil
end
local function call(name, ...)
	local fn = api(name)
	if not fn then return nil end
	local r = { pcall(fn, ...) }
	if r[1] then return unpack(r, 2, table.maxn(r)) end
end
-- A table of the game, or nil when it is kept secret (in a fight or a dungeon)
local function tableOf(v)
	v = W.Plain(v)
	return type(v) == "table" and v or nil
end

-- The category of the dungeons: by its name, else the one Blizzard gives them
local function category()
	local list = tableOf(call("GetAvailableCategories"))
	if not list then return nil end
	local has2
	for _, id in ipairs(list) do
		local info = call("GetLfgCategoryInfo", id)
		local name = type(info) == "table" and info.name or info
		if W.Str(name) and (name == DUNGEONS or name:find("Dungeon", 1, true)) then return id end
		has2 = has2 or id == 2
	end
	return has2 and 2 or list[1]
end
local function activities(cat)
	local out, have = {}, {}
	local function add(list)
		for _, id in ipairs(tableOf(list) or {}) do if not have[id] then have[id] = true out[#out + 1] = id end end
	end
	add(call("GetAvailableActivities", cat))
	for _, group in ipairs(tableOf(call("GetAvailableActivityGroups", cat)) or {}) do add(call("GetAvailableActivities", cat, group)) end
	return out
end
-- Without this only listings in the client's own language come back
local function languages()
	local set
	for _, code in ipairs(tableOf(call("GetAvailableLanguageSearchFilter")) or {}) do
		if W.Str(code) then set = set or {} set[code] = true end
	end
	return set
end

local searchedAt, pending = nil, false
local answeredAt           -- the search the game answered last
local told, TELL = 0, 10   -- hidden messages to people found by this search; the most
Finder.read, Finder.code = 0, nil -- (for /tankme status)
function Finder.Pending() return pending end
-- Only from a click. button: the player asked for it -> true, or false and why: "none", "busy", "soon", "open"
function Finder.Search(button)
	if not api("Search") or not api("GetSearchResults") then return false, "none" end
	if W.InCombat() or W.InInstance() then return false, "busy" end
	local t = W.Now()
	if pending or searchedAt and t - searchedAt < (button and GAP or 60) then return false, "soon" end
	-- (the game's own list would lose its rows under the player's eyes)
	local browse = LFGBrowseFrame
	if type(browse) == "table" and browse.IsVisible and browse:IsVisible() then return false, "open" end
	local cat = category()
	if not cat then return false, "none" end
	searchedAt, pending, told = t, true, 0
	local ok, err = pcall(C_LFGList.Search, cat, 0, 0, languages(), false, nil, activities(cat))
	if not ok then
		pending, Finder.code = false, tostring(err)
		return false, "none"
	end
	-- (the listings come in one by one: read a few times)
	for _, delay in ipairs({ 1, 2.5, 5 }) do W.After(delay, function() if searchedAt == t then Finder.Read() end end) end
	W.After(5.5, function()
		if searchedAt ~= t then return end
		pending = false
		-- (a fresh list: who is not on it any more needs nobody. In a fight the game keeps the listings secret, so nobody is taken off then)
		if answeredAt == t and not W.InCombat() and not W.InInstance() then
			for key, o in pairs(W.others) do if o.source == "finder" and o.at < t then W.others[key] = nil end end
		end
		W.Fire("OTHERS")
	end)
	return true
end

local function activityNames(info)
	local names = {}
	for _, id in ipairs(tableOf(info.activityIDs) or {}) do
		local a = tableOf(call("GetActivityInfoTable", id))
		local name = a and (W.Str(a.shortName) or W.Str(a.fullName))
		if name then names[#names + 1] = name end
	end
	if #names > 2 then return names[1] .. ", " .. names[2] .. " +" .. (#names - 2) end
	return table.concat(names, ", ")
end
-- One listing -> who it is, or nil: not for us
local function listing(id)
	local info = tableOf(call("GetSearchResultInfo", id))
	if not info or W.Plain(info.isDelisted) or W.Plain(info.hasSelf) then return nil end
	local size = W.Num(info.numMembers)
	if not size or size > 4 then return nil end
	local o = { name = W.Str(info.leaderName), size = size, source = "finder" }
	local leader, role, class, _, level = call("GetSearchResultLeaderInfo", id)
	leader = W.Plain(leader)
	local tank = W.Plain(role) == "TANK"
	if type(leader) == "table" then -- (one table here, a list of values on other clients)
		o.name = W.Str(leader.name) or o.name
		o.class, o.level = W.Str(leader.classFilename) or W.Str(leader.classFile), W.Num(leader.level)
		local roles = tableOf(leader.lfgRoles)
		tank = W.Plain(leader.soloRoleTank) == true or roles and W.Plain(roles.tank) == true or W.Plain(leader.assignedRole) == "TANK"
	else
		o.name, o.class, o.level = W.Str(leader) or o.name, W.Str(class), W.Num(level)
	end
	if not o.name then return nil end
	local counts = tableOf(call("GetSearchResultMemberCounts", id))
	local tanks = counts and W.Num(counts.TANK)
	if size == 1 then
		if not (tank or (tanks or 0) > 0) then return nil end
		if o.class and not W.TANK_CLASS[o.class] then return nil end
		o.kind = "tank"
	else
		if tanks ~= 0 then return nil end
		o.kind = "group"
	end
	-- (the note of a listing can be a sealed text, |K...|k: shown as it is, never cut)
	local note, place = W.Str(info.comment), activityNames(info)
	if note and not note:find("|K", 1, true) then note = W.Clean(note, 80) end
	o.text = place .. (place ~= "" and note and note ~= "" and ": " or "") .. (note or "")
	return o
end
function Finder.Read()
	local a, b = call("GetSearchResults")
	local ids = tableOf(b) or tableOf(a)
	if not ids then return end
	local found = {}
	for i = 1, math.min(200, #ids) do
		local ok, o = pcall(listing, ids[i])
		if ok and o and W.AddOther(o) then found[#found + 1] = o end
	end
	Finder.read = #ids
	-- (whoever of them has TankMe answers, and can be asked with one click; a group without a tank hears that I am one)
	local kind = W.TankState() == "open" and "group" or "tank"
	for _, o in ipairs(found) do
		if told >= TELL then break end
		if o.kind == kind and W.AskStranger(o.name, kind) then told = told + 1 end
	end
	W.Fire("OTHERS")
end
W.On("LFG_LIST_SEARCH_RESULTS_RECEIVED", function()
	if not pending then return end
	answeredAt = searchedAt
	Finder.Read()
end)
W.On("LFG_LIST_SEARCH_FAILED", function(reason)
	if not pending then return end
	pending, Finder.code = false, W.Str(reason) or "failed"
	W.Fire("OTHERS")
end)
