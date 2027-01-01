-- TankMe: the addon's names, saved settings and value guards. Loads before most of the engine files taken from Wuber.
-- Copyright (C) 2026 Fletch. GPL-3.0-only (see LICENSE). W.Plain, W.Str and W.Num follow Wuber 2.9.31 by Anita Lift.
local ADDON, W = ...
W.ADDON = ADDON
W.VERSION = "0.4.0"
W.PREFIX = "TANKMEHIRE"
W.CHANNELS = { "TankMeHire", "TankMeHireTwo" }
W.PROTO = 2 -- (1: up to 0.3.0, with prices and dungeons)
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
	sound = true, soundMaster = false, reduceMotion = false, listenChat = true,
	scale = false, minimapAngle = 205, minimapHidden = false, toasts = true, bgAlerts = false, streamHide = false,
	blocked = {}, people = {}, chars = {}, -- people: who has TankMe, as far as this player met them
	blockedBuild = {}, provenBuild = {},
}
-- What each character saves of its own. note: the tank's words; want: where the player wants to go; open: when they were
-- last on the list as a tank (time(); 0: not)
W.CHAR_DEFAULTS = { note = "", want = "", open = 0 }
-- Settings of 0.3.0 that nothing reads any more
local RETIRED = { "role", "groupHealer", "homeMapHidden", "shareGear", "gearView", "favourites", "watch", "runs", "lastDungeon" }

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
	for _, key in ipairs(RETIRED) do db[key] = nil end
	for key, char in pairs(db.chars) do
		if type(char) ~= "table" then db.chars[key] = nil
		else for k in pairs(char) do if W.CHAR_DEFAULTS[k] == nil then char[k] = nil end end end
	end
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
