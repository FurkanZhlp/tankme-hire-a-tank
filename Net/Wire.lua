-- TankMe: hidden addon messages between players. Whispers carry everything; the channels, the guild and the group only
-- help to meet people. GPL-3.0-only (see LICENSE). Follows Net/Base.lua and Net/Transport.lua of Wuber 2.9.31 by Anita
-- Lift (GPL-3.0-only), two small functions are taken over from there, changed for TankMe in December 2026. The names, the
-- channels and the protocol are TankMe's own, so the two addons never read each other.
--
-- Why whispers: WoW Forever runs on several servers at once. A custom channel can be refused, or a client can sit in a copy
-- of it where nobody else hears it. A whisper reaches a player on every layer and every server.
local _, W = ...
local Wire = {}
W.Wire = Wire
local handlers = {}
local SEP = "~"
local MOST = 250 -- the game takes 255

local function clean(v) -- (not %c: in some languages of the system it matches half of a Cyrillic letter)
	return (tostring(v == nil and "" or v):gsub("[~|%z\1-\31\127]", " "))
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
-- -> kind, fields; nil, their protocol: a message of another version of TankMe; nil: no message of TankMe
function Wire.Parse(text)
	local out = {}
	for part in (text .. SEP):gmatch("(.-)" .. SEP) do out[#out + 1] = part end
	local proto = #out >= 2 and tonumber(out[2]) or nil
	if proto ~= W.PROTO then return nil, proto end
	return out[1], { unpack(out, 3) }
end
function Wire.On(kind, fn) handlers[kind] = fn end

---------------------------------------------------------------------------
-- What the network did so far: /tankme status shows it
---------------------------------------------------------------------------
local stats = { sent = {}, failed = {}, heard = {} } -- by route; failed: { n, code }; heard: { n, at }
Wire.stats = stats
local PUBLIC_ROUTE = { CHANNEL = true, GUILD = true, PARTY = true, RAID = true }
function Wire.HeardOnChannel() return stats.heard.CHANNEL and stats.heard.CHANNEL.at or nil end

-- A trial, a restricted or a lapsed account: the game takes its addon messages and delivers none of them
function Wire.Mute()
	for _, name in ipairs({ "IsTrialAccount", "IsRestrictedAccount", "IsVeteranTrialAccount" }) do
		local fn = _G[name]
		if type(fn) == "function" then
			local ok, is = pcall(fn)
			if ok and W.Plain(is) == true then return true end
		end
	end
	return false
end

---------------------------------------------------------------------------
-- Players who are not there. The game answers a whisper to them with "No player named ...": for a whisper of ours that
-- line is kept out of the chat, and the player is left alone for a while.
---------------------------------------------------------------------------
local BOUNCE, LEFT_ALONE = 10, 300
local whispered, away = {}, {} -- [key] = { at, n: whispers whose answer may still come }; [key] = when
local notFound
local function bounced(text)
	text = W.Str(text)
	local fmt = ERR_CHAT_PLAYER_NOT_FOUND_S
	if not text or type(fmt) ~= "string" or not fmt:find("%s", 1, true) then return nil end
	notFound = notFound or "^" .. fmt:gsub("[%^%$%(%)%%%.%[%]%*%+%-%?]", "%%%0"):gsub("%%%%s", "(.+)", 1) .. "$"
	local name = text:match(notFound)
	local key = name and W.Key(name)
	local w = key and whispered[key]
	if w and w.n > 0 and W.Now() - w.at <= BOUNCE then return key end
end
Wire.Bounced = bounced
function Wire.Away(key) return away[key] ~= nil and W.Now() - away[key] < LEFT_ALONE end
-- There is a reason to try again: asked for by name, a whisper from them, the game shows them online. age: only when the
-- miss is at least so many seconds old
function Wire.Back(key, age)
	if away[key] and W.Now() - away[key] >= (age or 0) then away[key] = nil end
end
local function gone(key)
	if Wire.Away(key) then return end
	away[key] = W.Now()
	W.Fire("AWAY", key)
end
W.On("CHAT_MSG_SYSTEM", function(text)
	local key = bounced(text)
	if not key then return end
	-- (every chat window asks the filter about the same line, before or after this: it counts from the next frame on)
	local w = whispered[key]
	W.After(0, function() w.n = w.n - 1 end)
	gone(key)
end)
local addFilter = type(ChatFrameUtil) == "table" and ChatFrameUtil.AddMessageEventFilter or ChatFrame_AddMessageEventFilter
if type(addFilter) == "function" then
	pcall(addFilter, "CHAT_MSG_SYSTEM", function(_, _, text) return bounced(text) ~= nil end)
end

---------------------------------------------------------------------------
-- Sending: a queue with a small allowance (8 at once, then one a second). What a player did goes first, then the answers
-- the addon gives by itself, then the answers to a question everybody heard, then the looking around.
---------------------------------------------------------------------------
local CLICKED, ANSWER, CROWD, AROUND = 1, 2, 3, 4
local LATE = 10 -- seconds: every third answer lets a message of the looking around go first that waited this long, so many
-- questions can't take a tank off the lists. What a player clicked never waits for either
-- The game's answers (Enum.SendAddonMessageResult): not in that channel; it holds addon messages back; nobody there
local NOT_IN, LOCKED, OFFLINE = 7, 11, 12
local ANSWERS = 3 -- seconds: the game answers a join in a quarter of a second, sometimes not before 2.6
local queue, tokens, last = {}, 8, 0
local ticking = false
local function listed(channel) -- its number in the player's list of channels
	if type(GetChannelName) ~= "function" then return nil end
	local ok, id = pcall(GetChannelName, channel)
	id = ok and W.Num(id) or nil
	return id and id > 0 and id or nil
end
-- A channel the game refuses stays in that list with its number, through a /reload too, and takes nothing (measured by
-- Wuber on this client, December 2026). So the number alone does not say that a client is in
local refused, open = {}, {}                -- [channel] = true: the game said no; it did not answer my join yet
local asked, tries, joinedAt = {}, {}, {}   -- [channel] = when I asked to join; how often; since when I am in
Wire.tries = tries
local function index(channel) return not refused[channel] and not open[channel] and listed(channel) or nil end
local function refuse(channel)
	refused[channel], open[channel], joinedAt[channel] = true, nil, nil
end

local function locked()
	local ask = type(C_ChatInfo) == "table" and C_ChatInfo.InChatMessagingLockdown
	if type(ask) ~= "function" then return false end
	local ok, res = pcall(ask)
	return ok and W.Plain(res) == true
end
Wire.Locked = locked -- (a boss fight, and maybe a whole dungeon: everything waits)

-- -> true: done with it; false: again in a moment; LOCKED: the game takes nothing now
local function transmit(item)
	if type(C_ChatInfo) ~= "table" or not C_ChatInfo.SendAddonMessage then return true end
	local target = item.to
	if item.route == "CHANNEL" then
		target = index(item.channel)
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
	if ok and (res == nil or res == 0 or res == true) then
		stats.sent[item.route] = (stats.sent[item.route] or 0) + 1
		if item.channel then tries[item.channel] = nil end
		if item.key then
			local t, w = W.Now(), whispered[item.key]
			whispered[item.key] = { at = t, n = (w and t - w.at <= BOUNCE and w.n or 0) + 1 }
		end
	else
		local f = stats.failed[item.route] or { n = 0 }
		stats.failed[item.route] = f
		f.n, f.code = f.n + 1, res
		if res == OFFLINE and item.key then gone(item.key) end
		-- (only once I count as in: in the first seconds after a /reload even a good channel can give a message back)
		if res == NOT_IN and item.channel and joinedAt[item.channel] and W.Now() - (asked[item.channel] or -ANSWERS) >= ANSWERS then
			refuse(item.channel)
			W.After(0, Wire.Ensure)
		end
	end
	return true
end

local turn = 0
local function nextUp(t)
	if queue[1].rank ~= ANSWER and queue[1].rank ~= CROWD then return 1 end
	turn = turn + 1
	if turn % 3 == 0 then
		for i, q in ipairs(queue) do if q.rank == AROUND and t - q.at > LATE then return i end end
	end
	return 1
end
local function pump()
	local t, wait = W.Now(), 1
	tokens = math.min(8, tokens + (t - last))
	last = t
	while #queue > 0 and tokens >= 1 do
		local i = nextUp(t)
		local item = queue[i]
		local done = locked() and LOCKED or transmit(item)
		if done == LOCKED then wait = 2 break end -- (nothing is lost: everything waits for the end of the fight)
		tokens = tokens - 1
		if done then
			for k, q in ipairs(queue) do if q == item then table.remove(queue, k) break end end -- (an answer may have moved it)
		else tokens = 0 end
	end
	if #queue > 0 and not ticking then
		ticking = true
		W.After(wait, function() ticking = false pump() end)
	end
end
-- mark: a newer message with the same mark, by the same way, replaces one still waiting (only the last beacon matters)
local function put(item)
	if item.mark then
		for i, q in ipairs(queue) do
			if q.mark == item.mark and q.route == item.route and q.key == item.key and q.channel == item.channel then
				if q.rank <= item.rank then
					q.text, q.kind = item.text, item.kind
					return
				end
				table.remove(queue, i) -- (the newer one is more urgent: it takes its own place)
				break
			end
		end
	end
	local at = 1
	while queue[at] and queue[at].rank <= item.rank do at = at + 1 end
	item.at = W.Now()
	table.insert(queue, at, item)
	pump()
end
-- Of everything with this mark that still waits, none goes out any more
function Wire.Forget(mark)
	for i = #queue, 1, -1 do if queue[i].mark == mark then table.remove(queue, i) end end
end
-- ... or says what is true now
function Wire.Reword(mark, kind, ...)
	local text = Wire.Pack(kind, ...)
	for _, q in ipairs(queue) do if q.mark == mark and q.kind == kind then q.text = text end end
end
-- The game reaches a player by the whole name with its space and without the realm
local function whisper(rank, name, mark, kind, ...)
	local key = W.Key(name)
	if not key or key == W.myKey then return end
	put({ rank = rank, route = "WHISPER", key = key, mark = mark, kind = kind, to = W.Full(name), text = Wire.Pack(kind, ...) })
end

-- To one player, after something somebody did: always sent. A request and its end share a mark: of those that still wait
-- only the last one goes out
local ASKING = { R = "ask", C = "ask" }
function Wire.Whisper(name, kind, ...) whisper(CLICKED, name, ASKING[kind], kind, ...) end
-- "Are you tanking?", to somebody the player typed in: goes before everything that goes by itself
function Wire.Question(name) whisper(CLICKED, name, "Q", "Q") end
-- To one player, by itself. Many questions must not hold up everything else, so only so many can wait.
-- -> false: too many, not sent
local MOST_TO_ONE, MOST_WAITING = 6, 60
local function answer(rank, name, mark, kind, ...)
	local key, toOne, all = W.Key(name), 0, 0
	for _, q in ipairs(queue) do
		if q.rank == rank then
			all = all + 1
			if q.key == key then toOne = toOne + 1 end
		end
	end
	if toOne >= MOST_TO_ONE or all >= MOST_WAITING then return false end
	whisper(rank, name, mark, kind, ...)
	return true
end
function Wire.Answer(name, mark, kind, ...) return answer(ANSWER, name, mark, kind, ...) end
-- The same for a question that everybody heard: behind the other answers, so a crowd that looks can't hold up a request
function Wire.Crowd(name, mark, kind, ...) return answer(CROWD, name, mark, kind, ...) end
-- To one player, looking around: who is there, I am here
function Wire.Around(name, mark, kind, ...) whisper(AROUND, name, mark, kind, ...) end
-- To everyone who can be reached at once
function Wire.Broadcast(mark, kind, ...)
	local text = Wire.Pack(kind, ...)
	for _, channel in ipairs(W.CHANNELS) do
		if index(channel) then put({ rank = AROUND, route = "CHANNEL", channel = channel, mark = mark, kind = kind, text = text }) end
	end
	if type(IsInGuild) == "function" and W.Plain(IsInGuild()) == true then
		put({ rank = AROUND, route = "GUILD", mark = mark, kind = kind, text = text })
	end
	if W.InGroup() and not W.InInstanceGroup() then
		put({ rank = AROUND, route = W.InRaid() and "RAID" or "PARTY", mark = mark, kind = kind, text = text })
	end
end

---------------------------------------------------------------------------
-- Receiving
---------------------------------------------------------------------------
local PUBLIC = { D = true, Q = true, X = true } -- everything else counts only as a whisper
local told = false -- (about another version: once)
function Wire.Receive(text, route, sender)
	text, sender = W.Str(text), W.Str(sender)
	if not text or not sender then return end
	local key = W.Key(sender)
	if not key then return end
	local kind, f = Wire.Parse(text)
	if key == W.myKey then
		if route == "CHANNEL" then stats.echo = W.Now() end -- (my own message came back: the channel takes what I say)
		return
	end
	local h = stats.heard[route] or { n = 0 }
	stats.heard[route] = h
	h.n, h.at, h.name = h.n + 1, W.Now(), sender
	away[key] = nil
	if W.db and W.db.blocked[key] then return end
	if not kind then
		if f and not told then
			told = true
			stats.other = { name = sender, proto = f }
			W.Fire("VERSION", sender, f < W.PROTO)
		end
		return
	end
	if route ~= "WHISPER" and not (PUBLIC_ROUTE[route] and PUBLIC[kind]) then return end
	W.Met(key, sender)
	local fn = handlers[kind]
	if fn then W.Safe("message " .. kind, fn, f, sender, key, route) end
end
W.On("CHAT_MSG_ADDON", function(prefix, text, route, sender)
	if W.Str(prefix) ~= W.PREFIX then return end
	Wire.Receive(text, W.Str(route), sender)
end)

---------------------------------------------------------------------------
-- The channels: joined after the game's own, so General and Trade keep their numbers; never shown in chat. Two names,
-- because the game sometimes refuses one of them
---------------------------------------------------------------------------
local renewedAt
local function hide(channel)
	for i = 1, NUM_CHAT_WINDOWS or 10 do
		local f = _G["ChatFrame" .. i]
		if f then
			if type(ChatFrame_RemoveChannel) == "function" then pcall(ChatFrame_RemoveChannel, f, channel)
			elseif type(ChatFrameUtil) == "table" and ChatFrameUtil.RemoveChannel then pcall(ChatFrameUtil.RemoveChannel, f, channel) end
		end
	end
end
local function gameChannelsIn()
	if type(GetChannelName) ~= "function" then return true end
	local ok, id = pcall(GetChannelName, 1)
	return ok and (W.Num(id) or 0) > 0
end
local waiting, left = {}, {} -- [channel] = true: its next try is on its way; a refused one was left before that try
local lockedUntil = {}       -- [channel] = when to try again: somebody put a password on it
local LOCK = 1800
local join
local function later(channel, seconds)
	waiting[channel] = true
	W.After(seconds, function()
		waiting[channel], open[channel] = nil, nil -- (no answer in all that time: the list alone has to do)
		join(channel)
	end)
end
local function joined(channel)
	hide(channel)
	left[channel], lockedUntil[channel] = nil, nil
	if joinedAt[channel] then return end
	joinedAt[channel] = W.Now()
	W.Fire("NETWORK")
end
function join(channel)
	if index(channel) then return joined(channel) end
	joinedAt[channel] = nil
	if waiting[channel] then return end
	local locked = (lockedUntil[channel] or 0) - W.Now()
	if locked > 0 then return later(channel, locked) end
	if W.InBattleground() then return later(channel, 10) end -- (refused there, with an error on the screen)
	if listed(channel) then -- (refused: asking again does nothing before it is out of the list, and that can take a while)
		local again = left[channel]
		left[channel] = true
		if type(LeaveChannelByName) == "function" then pcall(LeaveChannelByName, channel) end
		if again then tries[channel] = (tries[channel] or 0) + 1 end
		return later(channel, again and math.min(300, 4 * tries[channel]) or 2)
	end
	refused[channel], left[channel] = nil, nil
	tries[channel] = (tries[channel] or 0) + 1
	if gameChannelsIn() or tries[channel] > 4 then
		local fn = JoinTemporaryChannel or JoinChannelByName
		asked[channel], open[channel] = W.Now(), true
		if type(fn) == "function" then pcall(fn, channel) end
	end
	later(channel, tries[channel] == 1 and ANSWERS or math.min(300, 4 * tries[channel]))
end
-- The name the game uses ("5. TankMeHire") -> one of ours
local function ours(name)
	name = W.Str(name)
	name = name and name:gsub("^%d+%.%s*", ""):lower()
	for _, channel in ipairs(W.CHANNELS) do if channel:lower() == name then return channel end end
end
W.On("CHAT_MSG_CHANNEL_NOTICE", function(kind, _, _, full, _, _, _, _, base)
	local channel = ours(base) or ours(full)
	kind = W.Str(kind)
	if not channel then return end
	if kind == "NOT_ALLOWED_IN_CHANNEL" or kind == "BANNED" then refuse(channel)
	elseif (kind == "YOU_CHANGED" or kind == "YOU_JOINED") and listed(channel) then
		refused[channel], open[channel], tries[channel] = nil, nil, nil
		joined(channel)
	end
end)
-- A channel belongs to whoever was there first, and that player can put a password on it. The game would ask everybody for
-- it at every try: its question about our own channels is closed, and the next try is half an hour later
W.On("CHANNEL_PASSWORD_REQUEST", function(name)
	local channel = ours(name)
	if not channel then return end
	lockedUntil[channel], tries[channel] = W.Now() + LOCK, (tries[channel] or 0) + 1
	local function close() if type(StaticPopup_Hide) == "function" then pcall(StaticPopup_Hide, "CHAT_CHANNEL_PASSWORD", name) end end
	W.AfterCombat(close)
	W.After(0, function() W.AfterCombat(close) end) -- (the game's own handler may come after this one)
end)
local started, leaving = false, false
function Wire.Join()
	started, leaving = true, false
	for _, channel in ipairs(W.CHANNELS) do join(channel) end
end
-- A channel can be lost later on: the player left it, the game dropped it or takes nothing there any more, or it took longer
-- to leave than to join again
function Wire.Ensure()
	if not started or leaving then return end
	for _, channel in ipairs(W.CHANNELS) do
		if not index(channel) and not waiting[channel] then
			if not refused[channel] then tries[channel] = nil end
			join(channel)
		end
	end
end
function Wire.Index(channel) return index(channel) end
-- In one of the channels at least
function Wire.Online()
	for _, channel in ipairs(W.CHANNELS) do if index(channel) then return true end end
	return false
end
-- Nobody else was ever heard on a channel I sit in for minutes: it may be a copy of its own. Out and in again brings a
-- client back to the others. Only while the player looks for somebody or tanks, at most once in five minutes
local RENEW = 300
function Wire.Renew(gap)
	local t, heard = W.Now(), Wire.HeardOnChannel()
	if leaving or W.InBattleground() or renewedAt and t - renewedAt < (gap or RENEW) or heard and t - heard < RENEW then return false end
	local leave, any = LeaveChannelByName, false
	if type(leave) ~= "function" then return false end
	for _, channel in ipairs(W.CHANNELS) do
		if index(channel) and joinedAt[channel] and t - joinedAt[channel] > RENEW then
			pcall(leave, channel)
			joinedAt[channel], any = nil, true
		end
	end
	if not any then return false end
	renewedAt, leaving = t, true
	W.After(2, Wire.Join)
	return true
end

W.OnLogin(function()
	if type(C_ChatInfo) == "table" and C_ChatInfo.RegisterAddonMessagePrefix then
		pcall(C_ChatInfo.RegisterAddonMessagePrefix, W.PREFIX)
	end
	W.After(12, Wire.Join)
	W.Every(60, Wire.Ensure)
end)
