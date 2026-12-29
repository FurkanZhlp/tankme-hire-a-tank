-- TankMe: players without TankMe ask in public chat. This reads "LF1M tank ZF" and "Tank LFG Mara" from the channels you
-- are in, from yells and from guild chat, and keeps them for ten minutes. It never writes: a whisper opens in your chat box
-- and you press Enter.
-- GPL-3.0-only (see LICENSE). No frames here.
local _, W = ...
local KEEP, MOST = 600, 40
W.heard = {} -- newest first: { key, name, kind = "group" (needs a tank) or "tank" (offers), dungeon, text, at }

-- What people really type. Whole words, longest first
local WORDS = {
	{ "ragefire chasm", "rfc" }, { "ragefire", "rfc" }, { "rfc", "rfc" }, { "wailing caverns", "wc" }, { "wc", "wc" },
	{ "deadmines", "vc" }, { "vc", "vc" }, { "shadowfang keep", "sfk" }, { "shadowfang", "sfk" }, { "sfk", "sfk" },
	{ "blackfathom deeps", "bfd" }, { "blackfathom", "bfd" }, { "bfd", "bfd" }, { "stockades", "stocks" }, { "stockade", "stocks" },
	{ "stocks", "stocks" }, { "gnomeregan", "gnomer" }, { "gnomer", "gnomer" }, { "razorfen kraul", "rfk" }, { "rfk", "rfk" },
	{ "scarlet monastery graveyard", "smgy" }, { "sm graveyard", "smgy" }, { "sm gy", "smgy" }, { "sm library", "smlib" }, { "sm lib", "smlib" },
	{ "sm armory", "smarm" }, { "sm armoury", "smarm" }, { "sm arm", "smarm" }, { "sm cathedral", "smcath" }, { "sm cath", "smcath" },
	{ "scarlet monastery", "smcath" }, { "sm", "smcath" }, { "razorfen downs", "rfd" }, { "rfd", "rfd" }, { "uldaman", "ulda" }, { "ulda", "ulda" },
	{ "zul farrak", "zf" }, { "zulfarrak", "zf" }, { "zf", "zf" }, { "maraudon", "mara" }, { "mara", "mara" },
	{ "sunken temple", "st" }, { "temple of atal hakkar", "st" }, { "st", "st" }, { "blackrock depths", "brd" }, { "brd", "brd" },
	{ "lower blackrock spire", "lbrs" }, { "lbrs", "lbrs" }, { "upper blackrock spire", "ubrs" }, { "ubrs", "ubrs" },
	{ "dire maul east", "dme" }, { "dm east", "dme" }, { "dm e", "dme" }, { "dme", "dme" }, { "dire maul west", "dmw" }, { "dm west", "dmw" }, { "dmw", "dmw" },
	{ "dire maul north", "dmn" }, { "dm north", "dmn" }, { "dmn", "dmn" }, { "dm tribute", "dmn" }, { "tribute", "dmn" }, { "dm", "vc" },
	{ "scholomance", "scholo" }, { "scholo", "scholo" }, { "strat live", "stratl" }, { "stratholme live", "stratl" },
	{ "strat ud", "stratu" }, { "strat undead", "stratu" }, { "stratholme undead", "stratu" }, { "stratholme", "stratu" }, { "strat", "stratu" },
	{ "city of dalaran", "dalaran" }, { "alcaz prison", "alcaz" }, { "alcaz", "alcaz" }, { "blackmaw hold", "blackmaw" }, { "blackmaw", "blackmaw" },
	{ "excavation site", "excav" }, { "krol dok", "kroldok" }, { "kroldok", "kroldok" }, { "ruins of lordaeron", "lordaeron" },
	{ "drowned city", "drowned" }, { "hall of thanes", "thanes" }, { "shapers terrace", "shaper" }, { "shaper s terrace", "shaper" },
}
table.sort(WORDS, function(a, b) if #a[1] ~= #b[1] then return #a[1] > #b[1] end return a[1] < b[1] end)

local function strip(text) -- links to their words, colours and pictures away
	return (text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|H.-|h%[?(.-)%]?|h", "%1"):gsub("|T.-|t", " "))
end
local function plain(text) -- only letters and numbers, one space each side of a word
	return " " .. strip(text):lower():gsub("[^%w]+", " ") .. " "
end
-- What stands between "need" and "tank" when it is the tank they need: "any", "a good", "a healer and". Not "healer for zf"
local ASKING = {}
for word in ("a an any one another good last new real solid experienced decent more"):gmatch("%a+") do ASKING[word] = true end
local JOINING = { any = true, ["and"] = true, ["or"] = true, need = true, needs = true }
local function asksForIt(gap)
	if JOINING[gap:match("(%w+) $") or ""] then return true end
	for word in gap:gmatch("%w+") do if not ASKING[word] then return false end end
	return true
end
-- "lf tank", "need 1 tank", "looking for a good tank": the word and, soon after it, a tank. Not "need a group, can tank"
local function wants(t, word)
	local gap = t:match(" " .. word .. " (.-)tanks? ")
	if gap and #gap > 2 and (t:find(" tank here ") or t:find(" tank available ")) and not asksForIt(gap) then return false end -- ("lf healer for zf, tank here")
	return gap ~= nil and #gap <= 24 and (gap == "" or gap:sub(-1) == " ") and not (" " .. gap):find(" can $") and not (" " .. gap):find(" as $")
end
-- text -> "group" or "tank", dungeon id; nil when it is about something else
function W.ReadChat(text)
	local t = plain(text)
	if not (t:find(" tanks? ") or t:find(" prot ")) then return nil end
	local kind
	if wants(t, "lf%d*m?") or wants(t, "needs?") or wants(t, "looking for") or wants(t, "missing") then
		kind = "group"
	elseif t:find(" tank lf") or t:find(" tank looking ") or t:find(" tank here ") or t:find(" tank available ") or t:find(" can tank ")
		or t:find(" as tank ") or t:find(" prot %a+ lf") then
		kind = "tank"
	elseif t:find(" lf%d*m ") or t:find(" lf%d* ?a? ?tank") or t:find(" needs? .-tank") or t:find(" looking for .-tank") or t:find(" tank needed ")
		or t:find(" tank wanted ") or t:find(" lf .-tank") or t:find(" missing .-tank") or t:find(" only tank ") then
		kind = "group"
	elseif t:find(" lfg ") then
		kind = "tank"
	end
	if not kind then return nil end
	for _, w in ipairs(WORDS) do
		if t:find(" " .. w[1] .. " ", 1, true) then return kind, w[2] end
	end
end

local function prune()
	local t = W.Now()
	for i = #W.heard, 1, -1 do
		local h = W.heard[i]
		if t - h.at > KEEP or i > MOST or W.db.blocked[h.key] then table.remove(W.heard, i) end
	end
end
function W.Heard(kind, only)
	prune()
	local out = {}
	for _, h in ipairs(W.heard) do
		if h.kind == kind and (not only or only[h.dungeon]) and not (kind == "tank" and W.tanks[h.key]) then out[#out + 1] = h end
	end
	return out
end
-- The class of whoever wrote it, when the client knows them
local function classOf(guid)
	if type(GetPlayerInfoByGUID) ~= "function" or not W.Str(guid) then return nil end
	local ok, _, class = pcall(GetPlayerInfoByGUID, guid)
	return ok and W.Str(class) or nil
end
function W.HearChat(text, name, guid)
	if not W.db or not W.db.listenChat then return end
	text, name = W.Str(text), W.Str(name)
	if not text or not name or #text > 400 then return end
	local key = W.Key(name)
	if not key or key == W.myKey or W.db.blocked[key] then return end
	local kind, dungeon = W.ReadChat(text)
	if not kind or not dungeon then return end
	local class = kind == "tank" and classOf(guid)
	if class and not W.TANK_CLASS[class] then return end
	for i = #W.heard, 1, -1 do if W.heard[i].key == key then table.remove(W.heard, i) end end
	local h = { key = key, name = name, kind = kind, dungeon = dungeon, text = W.Clean(strip(text), 90), at = W.Now() }
	table.insert(W.heard, 1, h)
	prune()
	W.Fire("HEARD", h)
	if kind == "tank" and W.db.watch[dungeon] then
		W.db.watch[dungeon] = nil
		W.Fire("WATCHED", h, dungeon, true)
	end
end
for _, event in ipairs({ "CHAT_MSG_CHANNEL", "CHAT_MSG_YELL", "CHAT_MSG_GUILD" }) do
	W.On(event, function(text, name, ...) W.HearChat(text, name, (select(10, ...))) end) -- (the twelfth value is the writer's GUID)
end
