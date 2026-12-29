-- TankMe: messages between players. Hidden addon messages only: a shared channel (and the guild) for "who is tanking",
-- whispers for a booking. GPL-3.0-only (see LICENSE). Follows Net/Base.lua and Net/Transport.lua of Wuber 2.9.31 by Anita
-- Lift (GPL-3.0-only), two small functions are taken over from there, changed for TankMe in December 2026. The names, the
-- channel and the protocol are TankMe's own, so the two addons never read each other.
local _, W = ...
local Wire = {}
W.Wire = Wire
local handlers = {}
local SEP = "~"
local MOST = 250 -- the game takes 255

local function clean(v)
	return (tostring(v == nil and "" or v):gsub("[~|%c]", " "))
end
function Wire.Pack(kind, ...)
	local out = { kind, tostring(W.PROTO) }
	for i = 1, select("#", ...) do out[#out + 1] = clean((select(i, ...))) end
	local text = table.concat(out, SEP)
	if #text <= MOST then return text end
	local cut = MOST -- (never in the middle of a letter; free text stands last, so only that gets shorter)
	while cut > 0 and (text:byte(cut + 1) or 0) >= 128 and text:byte(cut + 1) < 192 do cut = cut - 1 end
	return text:sub(1, cut)
end
function Wire.Parse(text)
	local out = {}
	for part in (text .. SEP):gmatch("(.-)" .. SEP) do out[#out + 1] = part end
	if #out < 2 or tonumber(out[2]) ~= W.PROTO then return nil end
	return out[1], { unpack(out, 3) }
end
function Wire.On(kind, fn) handlers[kind] = fn end

---------------------------------------------------------------------------
-- Sending: a queue with a small allowance (8 at once, then one a second). What a player did goes first, then the answers
-- the addon gives by itself, then the messages to everyone.
---------------------------------------------------------------------------
local CLICKED, ANSWER, EVERYONE = 1, 2, 3
local LATE = 10 -- seconds: a message to everyone that waited this long goes next, so many questions can't take a tank off the lists
local LOCKED = 11 -- the game's answer while it holds addon messages back (Enum.SendAddonMessageResult.AddOnMessageLockdown)
local queue, tokens, last = {}, 8, 0
local ticking = false
local function index()
	if type(GetChannelName) ~= "function" then return nil end
	local ok, id = pcall(GetChannelName, W.CHANNEL)
	id = ok and W.Num(id) or nil
	return id and id > 0 and id or nil
end
Wire.Index = index

local function locked()
	local ask = type(C_ChatInfo) == "table" and C_ChatInfo.InChatMessagingLockdown
	if type(ask) ~= "function" then return false end
	local ok, res = pcall(ask)
	return ok and W.Plain(res) == true
end

-- -> true: done with it; false: again in a moment; LOCKED: the game takes nothing now
local function transmit(item)
	if type(C_ChatInfo) ~= "table" or not C_ChatInfo.SendAddonMessage then return true end
	local target = item.to
	if item.route == "CHANNEL" then
		target = index()
		if not target then return true end -- (not in the channel: the next beacon says it again)
	end
	local ok, res = pcall(C_ChatInfo.SendAddonMessage, W.PREFIX, item.text, item.route, target)
	res = ok and W.Plain(res) or nil
	if res == LOCKED then return LOCKED end
	local E = type(Enum) == "table" and Enum.SendAddonMessageResult or nil
	local throttled = E and res ~= nil and (res == E.AddonMessageThrottle or res == E.ChannelThrottle)
	if throttled and (item.tries or 0) < 5 then
		item.tries = (item.tries or 0) + 1
		return false
	end
	return true
end

local function nextUp(t)
	for i, q in ipairs(queue) do if q.rank == EVERYONE and t - q.at > LATE then return i end end
	return 1
end
local function pump()
	local t, wait = W.Now(), 1
	tokens = math.min(8, tokens + (t - last))
	last = t
	while #queue > 0 and tokens >= 1 do
		local i = nextUp(t)
		local done = locked() and LOCKED or transmit(queue[i])
		if done == LOCKED then wait = 2 break end -- (nothing is lost: everything waits for the end of the fight)
		tokens = tokens - 1
		if done then table.remove(queue, i) else tokens = 0 end
	end
	if #queue > 0 and not ticking then
		ticking = true
		W.After(wait, function() ticking = false pump() end)
	end
end
local function put(item)
	local at = 1
	while queue[at] and queue[at].rank <= item.rank do at = at + 1 end
	item.at = W.Now()
	table.insert(queue, at, item)
	pump()
end
-- The game reaches a player by the whole name with its space and without the realm
local function whisper(rank, name, kind, text) put({ rank = rank, route = "WHISPER", name = name, kind = kind, to = W.Full(name), text = text }) end

-- To one player, after something somebody did (a click, the end of a booking): always sent
function Wire.Whisper(name, kind, ...) whisper(CLICKED, name, kind, Wire.Pack(kind, ...)) end
-- To one player, by itself (a place in line, no to a bad request, my gear). Many questions must not hold up everything
-- else, so only so many can wait. A newer place in line replaces one still waiting. -> false: too many, not sent
local MOST_TO_ONE, MOST_WAITING = 8, 60
function Wire.Answer(name, kind, ...)
	local text, toOne, all = Wire.Pack(kind, ...), 0, 0
	for _, q in ipairs(queue) do
		if q.rank == ANSWER then
			all = all + 1
			if q.name == name then
				if kind == "P" and q.kind == "P" then q.text = text return true end
				toOne = toOne + 1
			end
		end
	end
	if toOne >= MOST_TO_ONE or all >= MOST_WAITING then return false end
	whisper(ANSWER, name, kind, text)
	return true
end
-- key: a newer message of the same key replaces one still waiting (only the last beacon matters)
function Wire.Broadcast(key, kind, ...)
	local text = Wire.Pack(kind, ...)
	local routes = { "CHANNEL" }
	if type(IsInGuild) == "function" and W.Plain(IsInGuild()) == true then routes[2] = "GUILD" end
	for _, route in ipairs(routes) do
		local found
		for _, q in ipairs(queue) do if q.key == key and q.route == route then q.text = text found = true end end
		if not found then put({ rank = EVERYONE, route = route, key = key, text = text }) end
	end
end

---------------------------------------------------------------------------
-- Receiving
---------------------------------------------------------------------------
local PUBLIC = { D = true, Q = true, X = true } -- everything else counts only as a whisper
function Wire.Receive(text, route, sender)
	text, sender = W.Str(text), W.Str(sender)
	if not text or not sender then return end
	local key = W.Key(sender)
	if not key or key == W.myKey then return end
	if W.db and W.db.blocked[key] and not (W.RideLive() and W.ride.key == key) then return end -- (hidden, but a booking goes on)
	local kind, f = Wire.Parse(text)
	if route ~= "WHISPER" and not PUBLIC[kind] then return end
	local fn = kind and handlers[kind]
	if fn then W.Safe("message " .. kind, fn, f, sender, key, route) end
end
W.On("CHAT_MSG_ADDON", function(prefix, text, route, sender)
	if W.Str(prefix) ~= W.PREFIX then return end
	Wire.Receive(text, W.Str(route), sender)
end)

---------------------------------------------------------------------------
-- The channel: joined after the game's own, so General and Trade keep their numbers; never shown in chat
---------------------------------------------------------------------------
local tries = 0
local function hide()
	for i = 1, NUM_CHAT_WINDOWS or 10 do
		local f = _G["ChatFrame" .. i]
		if f then
			if type(ChatFrame_RemoveChannel) == "function" then pcall(ChatFrame_RemoveChannel, f, W.CHANNEL)
			elseif type(ChatFrameUtil) == "table" and ChatFrameUtil.RemoveChannel then pcall(ChatFrameUtil.RemoveChannel, f, W.CHANNEL) end
		end
	end
end
local function gameChannelsIn()
	if type(GetChannelName) ~= "function" then return true end
	local ok, id = pcall(GetChannelName, 1)
	return ok and (W.Num(id) or 0) > 0
end
function Wire.Join()
	if index() then
		hide()
		if not Wire.joined then
			Wire.joined = true
			W.Fire("NETWORK", true)
		end
		return
	end
	Wire.joined = false
	tries = tries + 1
	if gameChannelsIn() or tries > 4 then
		local join = JoinTemporaryChannel or JoinChannelByName
		if type(join) == "function" then pcall(join, W.CHANNEL) end
	end
	W.After(math.min(120, 5 * tries), Wire.Join)
end
function Wire.Online() return index() ~= nil end
-- The player opens the window, or is open as a tank: back into the channel if it was left since
function Wire.Ensure()
	if not Wire.joined or index() then return end
	tries = 0
	Wire.Join()
end

W.OnLogin(function()
	if type(C_ChatInfo) == "table" and C_ChatInfo.RegisterAddonMessagePrefix then
		pcall(C_ChatInfo.RegisterAddonMessagePrefix, W.PREFIX)
	end
	W.After(12, Wire.Join)
end)
