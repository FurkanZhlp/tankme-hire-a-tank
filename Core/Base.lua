-- TankMe: the addon's names, saved settings and value guards. Loads before most of the engine files taken from Wuber.
-- Copyright (C) 2026 Fletch. GPL-3.0-only (see LICENSE). W.Plain, W.Str and W.Num follow Wuber 2.9.31 by Anita Lift.
local ADDON, W = ...
W.ADDON = ADDON
W.VERSION = "0.3.0"
W.PREFIX = "TANKMEHIRE"
W.CHANNEL = "TankMeHire"
W.PROTO = 1
_G.TankMeHire = W

---------------------------------------------------------------------------
-- Values the client may keep secret: asked before anything else is done with them
---------------------------------------------------------------------------
local function secret(v)
	if type(v) == "nil" or not issecretvalue then return false end
	local ok, is = pcall(issecretvalue, v)
	return not ok or is == true
end
function W.Plain(v)
	if secret(v) then return nil end
	return v
end
function W.Str(v)
	if type(v) ~= "string" or secret(v) or v == "" then return nil end
	return v
end
function W.Num(v)
	if type(v) ~= "number" or secret(v) or v ~= v then return nil end
	return v
end

---------------------------------------------------------------------------
-- Saved settings (TankMeHireDB)
---------------------------------------------------------------------------
W.DEFAULTS = {
	fx = "full", theme = "bulwark", glass = 20,
	sound = true, soundMaster = false, reduceMotion = false, listenChat = true, role = "DAMAGER", groupHealer = false,
	scale = false, minimapAngle = 205, minimapHidden = false, homeMapHidden = false, shareGear = true, gearView = "look",
	toasts = true, bgAlerts = false, streamHide = false,
	favourites = {}, blocked = {}, watch = {}, runs = {}, chars = {},
	blockedBuild = {}, provenBuild = {},
}
-- What each character saves of its own: the tank's side of the app
W.CHAR_DEFAULTS = {
	price = 0, pricing = "one", prices = {}, autoLevel = "fair", -- (see Core/Prices.lua)
	dungeons = {}, setUp = false, note = "", log = {}, starSum = 0, starCount = 0, runCount = 0,
	style = "steady", reserve = "", newbies = true, full = false, quests = false, keepHealer = true,
}

local function fill(db, defaults)
	for k, v in pairs(defaults) do
		if type(v) == "table" then
			if type(db[k]) ~= "table" then db[k] = {} end
			fill(db[k], v)
		elseif db[k] == nil or type(db[k]) ~= type(v) and v ~= false then
			db[k] = v
		end
	end
	return db
end

local FX_LEVELS = { full = true, light = true, off = true }
function W.InitDB()
	if type(_G.TankMeHireDB) ~= "table" then _G.TankMeHireDB = {} end
	local db = fill(_G.TankMeHireDB, W.DEFAULTS)
	if not FX_LEVELS[db.fx] then db.fx = W.DEFAULTS.fx end
	db.glass = math.max(0, math.min(40, db.glass))
	W.db = db
	return db
end

-- This character's own table
function W.Char()
	local db = W.db or W.InitDB()
	local key = W.myKey
	if not key or key == "?" then key = "?" end
	if type(db.chars[key]) ~= "table" then db.chars[key] = {} end
	return fill(db.chars[key], W.CHAR_DEFAULTS)
end

function W.Set(key, value)
	local db = W.db or W.InitDB()
	db[key] = value
	W.Fire("SETTINGS", key)
end

-- Parts of Wuber that TankMe leaves out; the engine asks for them by name
function W.SaveCharFacts() end
function W.Advanced() return true end
function W.CleanService(s) return s end
W.BADGES, W.RANKS = {}, {}
