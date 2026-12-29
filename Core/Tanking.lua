-- TankMe: what makes a tank: rank, toughness, the way they pull, what they reserve. GPL-3.0-only (see LICENSE).
local _, W = ...

---------------------------------------------------------------------------
-- Ranks: earned by runs tanked with TankMe. rim: the metal round the shield
---------------------------------------------------------------------------
W.TANK_RANKS = {
	{ from = 0, name = "Recruit", rim = { 0.52, 0.57, 0.63, 1 } },
	{ from = 5, name = "Guard", rim = { 0.80, 0.52, 0.29, 1 } },
	{ from = 20, name = "Defender", rim = { 0.84, 0.89, 0.94, 1 } },
	{ from = 50, name = "Bulwark", rim = { 0.98, 0.78, 0.30, 1 } },
	{ from = 120, name = "Unbroken", rim = { 1.00, 0.42, 0.24, 1 } },
}
function W.Rank(runs) -- -> the rank, the next one
	local list, at = W.TANK_RANKS, 1
	for i, r in ipairs(list) do if (runs or 0) >= r.from then at = i end end
	return list[at], list[at + 1]
end

---------------------------------------------------------------------------
-- The way they pull, and what else a player wants to know before the first pull
---------------------------------------------------------------------------
W.STYLES = {
	calm = { code = "C", name = "Calm", long = "Calm pulls", tip = "Small pulls, everyone drinks in between." },
	steady = { code = "S", name = "Steady", long = "Steady pulls", tip = "Keeps moving, waits for the healer's mana." },
	fast = { code = "F", name = "Fast", long = "Fast pulls", tip = "Big pulls, little waiting. Know your class." },
}
W.STYLE_ORDER = { "calm", "steady", "fast" }
local byCode = {}
for id, s in pairs(W.STYLES) do byCode[s.code] = id end
function W.StyleOf(code) return byCode[code] end
-- { saved key, letter on the network, the words of the switch, the tag a player reads }
W.TRAITS = {
	{ key = "newbies", code = "n", name = "New players welcome", tag = "New players OK" },
	{ key = "full", code = "f", name = "Full clear", tag = "Full clear" },
	{ key = "quests", code = "q", name = "Time for quests", tag = "Quests OK" },
}
function W.PackTraits(ch)
	local out = ""
	for _, t in ipairs(W.TRAITS) do if ch[t.key] then out = out .. t.code end end
	return out
end
function W.UnpackTraits(text)
	local set = {}
	for _, t in ipairs(W.TRAITS) do set[t.key] = tostring(text or ""):find(t.code, 1, true) ~= nil end
	return set
end

---------------------------------------------------------------------------
-- Toughness: the client's own numbers for my character. A bear is only a bear in its form, so a Druid keeps the best seen.
---------------------------------------------------------------------------
local seen = { hp = 0, armour = 0, defence = 0 }
local function ask(fn, ...)
	if type(fn) ~= "function" then return nil end
	local r = { pcall(fn, ...) }
	if not r[1] then return nil end
	return W.Num(r[2]), W.Num(r[3])
end
function W.MyStats()
	local hp = ask(UnitHealthMax, "player")
	local _, armour = ask(UnitArmor, "player")
	local base, extra = ask(UnitDefenseSkill or UnitDefense, "player")
	local best = W.PlayerClass and W.PlayerClass() == "DRUID"
	local function keep(key, v)
		if not v or v <= 0 then return end -- (secret for the moment, as in combat: the last known one stays)
		v = math.floor(v + 0.5)
		seen[key] = best and math.max(seen[key], v) or v
	end
	keep("hp", hp) keep("armour", armour) keep("defence", base and base + (extra or 0))
	return seen
end

---------------------------------------------------------------------------
-- Ready to tank? { ok, text } for each thing the client tells about
---------------------------------------------------------------------------
local function first(fn, ...)
	if type(fn) ~= "function" then return nil end
	local ok, v = pcall(fn, ...)
	return ok and W.Plain(v) or nil
end
local function shieldOn()
	if type(GetInventoryItemLink) ~= "function" then return nil end
	local link = first(GetInventoryItemLink, "player", 17)
	if not link then return false end
	local fn = type(C_Item) == "table" and C_Item.GetItemInfoInstant or GetItemInfoInstant
	if type(fn) ~= "function" then return nil end
	local ok, _, _, _, slot = pcall(fn, link)
	return ok and slot == "INVTYPE_SHIELD"
end
local function gear() -- the whole set's durability, 0..1
	if type(GetInventoryItemDurability) ~= "function" then return nil end
	local have, full = 0, 0
	for slot = 1, 18 do
		local ok, a, b = pcall(GetInventoryItemDurability, slot)
		a, b = ok and W.Num(a), ok and W.Num(b)
		if a and b and b > 0 then have, full = have + a, full + b end
	end
	return full > 0 and have / full or nil
end
local FURY = 25780 -- Righteous Fury
function W.KitCheck()
	local out, class = {}, W.PlayerClass()
	local function add(ok, good, bad) if ok ~= nil then out[#out + 1] = { ok = ok, text = W.L[ok and good or bad] } end end
	if class == "WARRIOR" or class == "PALADIN" then add(shieldOn(), "Shield", "No shield") end
	local form = first(GetShapeshiftForm)
	if class == "WARRIOR" and form then add(form == 2, "Defensive Stance", "Not in Defensive Stance") end
	if class == "DRUID" and form then add(form == 1, "Bear form", "Not in bear form") end
	if class == "PALADIN" and type(C_UnitAuras) == "table" and type(C_UnitAuras.GetPlayerAuraBySpellID) == "function" then
		local ok, aura = pcall(C_UnitAuras.GetPlayerAuraBySpellID, FURY)
		if ok then add(aura ~= nil, "Righteous Fury", "No Righteous Fury") end
	end
	local g = gear()
	if g then out[#out + 1] = { ok = g >= 0.35, text = W.Lf("Repaired %d%%", math.floor(g * 100 + 0.5)) } end
	return out
end
