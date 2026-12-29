-- TankMe: the dungeons a tank can be booked for. GPL-3.0-only (see LICENSE).
-- Each has one letter for the network (its place in ALPHABET): add new ones at the end only, never reorder.
-- map, x, y: the entrance on its zone's map (from Wuber 2.9.31's place list, by Anita Lift).
local _, W = ...
local ALPHABET = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789"
local LIST = {}
W.DUNGEONS = LIST
local byId, byCode = {}, {}

local function D(id, name, lo, hi, map, x, y, zone, words)
	local d = { id = id, name = name, lo = lo, hi = hi, map = map, x = x, y = y, zone = zone, words = words }
	LIST[#LIST + 1] = d
	d.order, d.code = #LIST, ALPHABET:sub(#LIST, #LIST)
	byId[id], byCode[d.code] = d, d
end

D("rfc", "Ragefire Chasm", 13, 18, 1454, 0.526, 0.490, "Orgrimmar", "ragefire")
D("wc", "Wailing Caverns", 17, 24, 1413, 0.460, 0.360, "The Barrens", "wailing")
D("vc", "The Deadmines", 17, 26, 1436, 0.419, 0.728, "Westfall", "dm deadmines van cleef")
D("sfk", "Shadowfang Keep", 22, 30, 1421, 0.450, 0.680, "Silverpine Forest", "shadowfang")
D("bfd", "Blackfathom Deeps", 24, 32, 1440, 0.140, 0.140, "Ashenvale", "blackfathom")
D("stocks", "Stormwind Stockade", 24, 32, 1453, 0.508, 0.670, "Stormwind", "stockades")
D("gnomer", "Gnomeregan", 29, 38, 1426, 0.240, 0.390, "Dun Morogh", "gnome")
D("rfk", "Razorfen Kraul", 29, 38, 1413, 0.420, 0.900, "The Barrens", "kraul")
D("smgy", "Scarlet Monastery: Graveyard", 28, 38, 1420, 0.825, 0.330, "Tirisfal Glades", "sm gy")
D("smlib", "Scarlet Monastery: Library", 29, 39, 1420, 0.825, 0.330, "Tirisfal Glades", "sm lib")
D("smarm", "Scarlet Monastery: Armory", 32, 42, 1420, 0.825, 0.330, "Tirisfal Glades", "sm arm")
D("smcath", "Scarlet Monastery: Cathedral", 35, 45, 1420, 0.825, 0.330, "Tirisfal Glades", "sm cath")
D("rfd", "Razorfen Downs", 37, 46, 1413, 0.490, 0.940, "The Barrens", "downs")
D("ulda", "Uldaman", 41, 51, 1418, 0.440, 0.120, "Badlands", "uldaman")
D("zf", "Zul'Farrak", 44, 54, 1446, 0.390, 0.200, "Tanaris", "zulfarrak")
D("mara", "Maraudon", 46, 55, 1443, 0.290, 0.620, "Desolace", "princess")
D("st", "Sunken Temple", 50, 56, 1435, 0.700, 0.540, "Swamp of Sorrows", "atalhakkar")
D("brd", "Blackrock Depths", 52, 60, 1428, 0.300, 0.300, "Burning Steppes", "emperor arena")
D("lbrs", "Lower Blackrock Spire", 55, 60, 1428, 0.300, 0.300, "Burning Steppes", "brs")
D("ubrs", "Upper Blackrock Spire", 58, 60, 1428, 0.300, 0.300, "Burning Steppes", "brs")
D("dme", "Dire Maul: East", 55, 60, 1444, 0.590, 0.450, "Feralas", "dm east")
D("dmw", "Dire Maul: West", 57, 60, 1444, 0.590, 0.450, "Feralas", "dm west")
D("dmn", "Dire Maul: North", 57, 60, 1444, 0.590, 0.450, "Feralas", "dm north tribute")
D("scholo", "Scholomance", 58, 60, 1422, 0.690, 0.730, "Western Plaguelands", "scholo")
D("stratl", "Stratholme: Live", 58, 60, 1423, 0.310, 0.150, "Eastern Plaguelands", "strat scarlet")
D("stratu", "Stratholme: Undead", 58, 60, 1423, 0.310, 0.150, "Eastern Plaguelands", "strat ud baron")
-- WoW Forever's own dungeons (their level ranges are not in the data yet: shown without one)
D("dalaran", "City of Dalaran", nil, nil, 1416, 0.088, 0.596, "Alterac Mountains", "dala")
D("alcaz", "Alcaz Prison", nil, nil, 1445, 0.754, 0.139, "Dustwallow Marsh", "island")
D("blackmaw", "Blackmaw Hold", nil, nil, 1447, 0.386, 0.332, "Azshara", "azshara")
D("excav", "Excavation Site: Wetlands", nil, nil, 1437, 0.507, 0.611, "Wetlands", "excavation")
D("kroldok", "Krol'dok Stronghold", nil, nil, 2548, 0.375, 0.382, "The Riverglades", "krol dok")
D("lordaeron", "Ruins of Lordaeron", nil, nil, 1420, 0.632, 0.675, "Tirisfal Glades", "undercity")
D("drowned", "The Drowned City", nil, nil, 1434, 0.216, 0.277, "Stranglethorn Vale", "stv")
D("thanes", "The Hall of Thanes", nil, nil, 1455, 0.283, 0.476, "Ironforge", "ironforge")
D("shaper", "The Shaper's Terrace", nil, nil, 1449, 0.482, 0.055, "Un'Goro Crater", "ungoro")

function W.Dungeon(id) return byId[id] end
function W.DungeonName(id) return byId[id] and byId[id].name or "?" end
function W.DungeonLevels(id)
	local d = byId[id]
	if not d or not d.lo then return nil end
	return d.lo .. "-" .. d.hi
end

-- { rfc = true, wc = true } <-> "AB"
function W.PackDungeons(set)
	local out = {}
	for _, d in ipairs(LIST) do if set[d.id] then out[#out + 1] = d.code end end
	return table.concat(out)
end
function W.UnpackDungeons(text)
	local set = {}
	for c in tostring(text or ""):gmatch(".") do if byCode[c] then set[byCode[c].id] = true end end
	return set
end

-- Whether a character of that level would want it (three levels under the range still counts)
function W.FitsLevel(d, level)
	if not d.lo then return nil end
	return level >= d.lo - 3 and level <= d.hi + 3
end

-- The dungeons that fit a level, best first: the closest range middle; at the top level the highest ones
function W.DungeonsFor(level, count)
	local out = {}
	for _, d in ipairs(LIST) do
		if W.FitsLevel(d, level) then out[#out + 1] = d end
	end
	table.sort(out, function(a, b)
		local da, db = math.abs((a.lo + a.hi) / 2 - level), math.abs((b.lo + b.hi) / 2 - level)
		if da ~= db then return da < db end
		return a.order < b.order
	end)
	while count and #out > count do out[#out] = nil end
	return out
end

-- Free text -> the dungeons it can mean (every typed word must be found)
function W.FindDungeons(text)
	text = tostring(text or ""):lower():gsub("['%-:]", "")
	local out = {}
	for _, d in ipairs(LIST) do
		local hay = (d.id .. " " .. d.name .. " " .. d.zone .. " " .. (d.words or "")):lower():gsub("['%-:]", "")
		local ok = true
		for word in text:gmatch("%S+") do if not hay:find(word, 1, true) then ok = false break end end
		if ok then out[#out + 1] = d end
	end
	return out
end
