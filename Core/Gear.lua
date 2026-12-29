-- TankMe: a character's worn gear: the pieces, a score for them, and how they travel. GPL-3.0-only (see LICENSE).
-- The score is TankMe's own: ten times the item level a full set of rare (blue) pieces would need to be as good.
-- 600 is a full set of blue item level 60. Each piece counts by its slot and its quality; an empty slot counts as nothing.
local _, W = ...

-- { slot, name, weight, the client's names for what fits }: left, right and at the feet of the figure on the gear page
W.GEAR_LEFT = {
	{ 1, "Head", 1, { "INVTYPE_HEAD" } },
	{ 2, "Neck", 0.55, { "INVTYPE_NECK" } },
	{ 3, "Shoulders", 0.75, { "INVTYPE_SHOULDER" } },
	{ 15, "Back", 0.55, { "INVTYPE_CLOAK" } },
	{ 5, "Chest", 1, { "INVTYPE_CHEST", "INVTYPE_ROBE" } },
	{ 9, "Wrists", 0.55, { "INVTYPE_WRIST" } },
	{ 10, "Hands", 0.75, { "INVTYPE_HAND" } },
}
W.GEAR_RIGHT = {
	{ 6, "Waist", 0.75, { "INVTYPE_WAIST" } },
	{ 7, "Legs", 1, { "INVTYPE_LEGS" } },
	{ 8, "Feet", 0.75, { "INVTYPE_FEET" } },
	{ 11, "Ring", 0.55, { "INVTYPE_FINGER" } },
	{ 12, "Ring", 0.55, { "INVTYPE_FINGER" } },
	{ 13, "Trinket", 0.55, { "INVTYPE_TRINKET" } },
	{ 14, "Trinket", 0.55, { "INVTYPE_TRINKET" } },
}
W.GEAR_HANDS = {
	{ 16, "Main hand", 1, { "INVTYPE_WEAPON", "INVTYPE_WEAPONMAINHAND", "INVTYPE_2HWEAPON" } },
	{ 17, "Off hand", 0.55, { "INVTYPE_WEAPON", "INVTYPE_WEAPONOFFHAND", "INVTYPE_SHIELD", "INVTYPE_HOLDABLE", "INVTYPE_2HWEAPON" } },
	{ 18, "Ranged", 0.35, { "INVTYPE_RANGED", "INVTYPE_RANGEDRIGHT", "INVTYPE_THROWN", "INVTYPE_RELIC" } },
}
local SLOT, FITS = {}, {}
for _, side in ipairs({ W.GEAR_LEFT, W.GEAR_RIGHT, W.GEAR_HANDS }) do
	for _, s in ipairs(side) do
		SLOT[s[1]], FITS[s[1]] = s, {}
		for _, kind in ipairs(s[4]) do FITS[s[1]][kind] = true end
	end
end
local OFF_WEIGHT = SLOT[17][3]
local QUALITY = { [0] = 0.5, 0.7, 0.9, 1, 1.1, 1.2 } -- poor, common, uncommon, rare, epic, legendary
W.GEAR_SCORE_MAX = 9999

---------------------------------------------------------------------------
-- What the client knows of an item: { name, quality, level, icon, kind }; nil while it still loads
---------------------------------------------------------------------------
local function api(name)
	return type(C_Item) == "table" and type(C_Item[name]) == "function" and C_Item[name] or _G[name]
end
function W.ItemFacts(link)
	local info, detailed = api("GetItemInfo"), api("GetDetailedItemLevelInfo")
	if type(info) ~= "function" then return nil end
	local ok, name, _, quality, level, _, _, _, _, kind, icon = pcall(info, link)
	name, quality, level = ok and W.Str(name), ok and W.Num(quality), ok and W.Num(level)
	if not name or not quality then return nil end
	if type(detailed) == "function" then
		local good, exact = pcall(detailed, link)
		exact = good and W.Num(exact) or nil
		if exact and exact > 0 then level = exact end
	end
	return { name = name, quality = quality, level = level or 0, icon = icon, kind = W.Str(kind) or "" }
end

---------------------------------------------------------------------------
-- A piece: { id, enchant, suffix, bonus = {...}, link }
---------------------------------------------------------------------------
local MOST_BONUS = 6
local function linkOf(p)
	local f = { p.id, p.enchant > 0 and p.enchant or "", "", "", "", "", p.suffix > 0 and p.suffix or "", "", "", "", "", "",
		#p.bonus > 0 and #p.bonus or "" }
	for _, b in ipairs(p.bonus) do f[#f + 1] = b end
	return "item:" .. table.concat(f, ":")
end
function W.ReadLink(link)
	local body = W.Str(link) and link:match("item:([%-%d:]+)")
	if not body then return nil end
	local f = {}
	for part in (body .. ":"):gmatch("([^:]*):") do f[#f + 1] = tonumber(part) or 0 end
	if not f[1] or f[1] <= 0 then return nil end
	local p = { id = f[1], enchant = math.max(0, f[2] or 0), suffix = math.max(0, f[7] or 0), bonus = {} }
	for i = 1, math.min(MOST_BONUS, f[13] or 0) do if (f[13 + i] or 0) > 0 then p.bonus[#p.bonus + 1] = f[13 + i] end end
	p.link = linkOf(p)
	return p
end

-- pieces: { [slot] = piece } -> { score, loading, facts = { [slot] = ... }, and of what is worn: how many (worn), the
-- average level and quality, how many of each quality (counts), how many enchanted (enchants) }
function W.RateGear(pieces)
	local sum, all, levels, worn, qualities = 0, 0, 0, 0, 0
	local out = { facts = {}, loading = false, counts = {}, enchants = 0 }
	for slot, s in pairs(SLOT) do
		all = all + s[3]
		local p = pieces[slot]
		if p then
			local facts = W.ItemFacts(p.link)
			if not facts then
				out.loading = true
			elseif FITS[slot][facts.kind] then
				out.facts[slot] = facts
				-- (a two-handed weapon fills both hands)
				local weight = s[3] + (slot == 16 and facts.kind == "INVTYPE_2HWEAPON" and not pieces[17] and OFF_WEIGHT or 0)
				sum = sum + weight * facts.level * (QUALITY[facts.quality] or 1)
				levels, worn, qualities = levels + facts.level, worn + 1, qualities + facts.quality
				out.counts[facts.quality] = (out.counts[facts.quality] or 0) + 1
				if p.enchant > 0 then out.enchants = out.enchants + 1 end
			end
		end
	end
	out.score = math.min(W.GEAR_SCORE_MAX, math.floor(sum / all * 10 + 0.5))
	out.worn = worn
	out.level = worn > 0 and math.floor(levels / worn + 0.5) or 0
	out.quality = worn > 0 and math.floor(qualities / worn + 0.5) or 1
	return out
end

---------------------------------------------------------------------------
-- My own
---------------------------------------------------------------------------
local mine, rated
function W.MyGear()
	if mine then return mine end
	local list = {}
	if type(GetInventoryItemLink) == "function" then
		for slot in pairs(SLOT) do
			local ok, link = pcall(GetInventoryItemLink, "player", slot)
			list[slot] = ok and W.ReadLink(link) or nil
		end
	end
	mine, rated = list, nil
	return mine
end
function W.MyGearScore()
	local list = W.MyGear()
	if not rated or rated.loading then rated = W.RateGear(list) end
	return rated.score
end
local function changed()
	mine, rated = nil, nil
	W.Fire("GEAR", W.myKey)
end
W.On("PLAYER_EQUIPMENT_CHANGED", changed)
W.On("PLAYER_ENTERING_WORLD", changed)
-- An enchant on a worn piece comes only with this event, which the game also sends for wear and tear and for procs
local looking = false
W.On("UNIT_INVENTORY_CHANGED", function(unit)
	if looking or not mine or W.Str(unit) ~= "player" then return end
	looking = true
	W.After(0.5, function()
		looking = false
		local before, score = mine, rated
		if not before then return end
		mine = nil
		local after = W.MyGear()
		for slot in pairs(SLOT) do
			local a, b = before[slot], after[slot]
			if (a and W.PackPiece(slot, a)) ~= (b and W.PackPiece(slot, b)) then changed() return end
		end
		mine, rated = before, score
	end)
end)
-- The body it is worn on: the client's number for the race; 2 male, 3 female
function W.MyBody()
	local race, sex
	if type(UnitRace) == "function" then
		local ok, _, _, id = pcall(UnitRace, "player")
		race = ok and W.Num(id) or nil
	end
	if type(UnitSex) == "function" then
		local ok, v = pcall(UnitSex, "player")
		sex = ok and W.Num(v) or nil
	end
	return race or 0, sex == 3 and 3 or 2
end
-- What others hear of it: 0 when it is not shown to them
function W.SharedScore() return W.db.shareGear and W.MyGearScore() or 0 end

---------------------------------------------------------------------------
-- On the network: "<slot><item>.<enchant>.<suffix>.<bonus>...", base-36, with ";" between the pieces
---------------------------------------------------------------------------
function W.PackPiece(slot, p)
	local f = { W.ToBase36(slot) .. W.ToBase36(p.id), p.enchant > 0 and W.ToBase36(p.enchant) or "", p.suffix > 0 and W.ToBase36(p.suffix) or "" }
	for _, b in ipairs(p.bonus) do f[#f + 1] = W.ToBase36(b) end
	return (table.concat(f, "."):gsub("%.+$", ""))
end
function W.UnpackPiece(text)
	local slot, rest = W.FromBase36(text:sub(1, 1)), text:sub(2)
	if not slot or not SLOT[slot] then return nil end
	local f = {}
	for part in (rest .. "."):gmatch("([^%.]*)%.") do f[#f + 1] = part == "" and 0 or W.FromBase36(part) or 0 end
	if not f[1] or f[1] <= 0 or f[1] > 9999999 then return nil end
	local p = { id = f[1], enchant = math.min(999999, f[2] or 0), suffix = math.min(999999, f[3] or 0), bonus = {} }
	for i = 4, math.min(#f, 3 + MOST_BONUS) do if f[i] > 0 and f[i] <= 9999999 then p.bonus[#p.bonus + 1] = f[i] end end
	p.link = linkOf(p)
	return slot, p
end
