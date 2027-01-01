-- TankMe: players without TankMe ask in public chat. This reads "LF1M tank ZF" and "Tank LFG" from the channels you are
-- in, from yells and from guild chat, and keeps them for ten minutes (W.others, Net/Finder.lua). It never writes: a whisper
-- opens in your chat box and you press Enter. GPL-3.0-only (see LICENSE). No frames here.
local _, W = ...

-- A line counts when it names a dungeon, or asks in so many words (see plainly)
local PLACES = {
	"scarlet monastery graveyard", "lower blackrock spire", "temple of atal hakkar", "upper blackrock spire", "ruins of lordaeron",
	"blackfathom deeps", "scarlet monastery", "stratholme undead", "blackrock depths", "shaper s terrace", "city of dalaran",
	"dire maul north", "excavation site", "shadowfang keep", "shapers terrace", "stratholme live", "wailing caverns",
	"dire maul east", "dire maul west", "hall of thanes", "ragefire chasm", "razorfen downs", "razorfen kraul", "blackmaw hold",
	"sunken temple", "alcaz prison", "drowned city", "sm cathedral", "sm graveyard", "strat undead", "blackfathom", "scholomance",
	"dm tribute", "gnomeregan", "shadowfang", "sm armoury", "sm library", "strat live", "stratholme", "zul farrak", "deadmines",
	"sm armory", "stockades", "zulfarrak", "blackmaw", "dm north", "krol dok", "maraudon", "ragefire", "stockade", "strat ud",
	"dm east", "dm west", "kroldok", "sm cath", "tribute", "uldaman", "gnomer", "scholo", "sm arm", "sm lib", "stocks", "alcaz",
	"sm gy", "strat", "dm e", "lbrs", "mara", "ubrs", "ulda", "bfd", "brd", "dme", "dmn", "dmw", "rfc", "rfd", "rfk", "sfk", "dm",
	"sm", "st", "vc", "wc", "zf",
}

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
local function place(t)
	for _, w in ipairs(PLACES) do if t:find(" " .. w .. " ", 1, true) then return true end end
	return false
end
local function plainly(t) return t:find(" lfg ") or t:find(" lf%d+m ") or t:find(" lf %a* ?tanks? ") or t:find(" tanks? lf ") end
-- text -> "group" (needs a tank) or "tank" (is one); nil when it is about something else
function W.ReadChat(text)
	local t = plain(text)
	if not (t:find(" tanks? ") or t:find(" prot ")) then return nil end
	if not (place(t) or plainly(t)) or t:find(" wt[bs] ") then return nil end
	if wants(t, "lf%d*m?") or wants(t, "needs?") or wants(t, "looking for") or wants(t, "missing") then return "group" end
	if t:find(" tank lf") or t:find(" tank looking ") or t:find(" tank here ") or t:find(" tank available ") or t:find(" can tank ")
		or t:find(" as tank ") or t:find(" prot %a+ lf") then return "tank" end
	if t:find(" lf%d*m ") or t:find(" lf%d* ?a? ?tank") or t:find(" needs? .-tank") or t:find(" looking for .-tank") or t:find(" tank needed ")
		or t:find(" tank wanted ") or t:find(" lf .-tank") or t:find(" missing .-tank") or t:find(" only tank ") then return "group" end
	if t:find(" lfg ") then return "tank" end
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
	if not key or key == W.myKey then return end
	local kind = W.ReadChat(text)
	if not kind then return end
	local class = classOf(guid)
	if kind == "tank" and class and not W.TANK_CLASS[class] then return end
	local o = { key = key, name = name, kind = kind, class = class, text = W.Clean(strip(text), 90), source = "chat" }
	if not W.AddOther(o) then return end
	-- (they may have TankMe, too)
	if kind == "tank" and W.Looking and W.Looking() or kind == "group" and W.TankState() == "open" then W.AskStranger(name, kind) end
	W.Fire("OTHERS")
	W.Fire("HEARD", o)
end
for _, event in ipairs({ "CHAT_MSG_CHANNEL", "CHAT_MSG_YELL", "CHAT_MSG_GUILD" }) do
	W.On(event, function(text, name, ...) W.HearChat(text, name, (select(10, ...))) end) -- (the twelfth value is the writer's GUID)
end
