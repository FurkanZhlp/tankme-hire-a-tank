-- TankMe: measures and small helpers of the app window. GPL-3.0-only (see LICENSE).
-- Contains code from Wuber 2.9.31 by Anita Lift (GPL-3.0-only; UI/Rider/Booking, UI/Rider/Cards), changed and extended for TankMe in December 2026.
local _, W = ...
local T = W.Theme
local Try = T.Try
local UI = {}
W.UI = UI

local K = {
	WIN_W = 360, WIN_H = 600, TOP_H = 56, STATUS_H = 26, HOME_H = 15, BEZEL = 8, ISLAND_W = 92, ISLAND_H = 20,
	PAD = 18, INNER = 324, SHEET_TOP = 120, SHEET_HIDDEN = 70, MAP_H = 162, LIST_TOP = 114, SEARCH_H = 38, CHIP_ROW_H = 32,
	SLICE_CAP = 126,
}
K.BODY_H = K.WIN_H - K.TOP_H
UI.K = K
UI.HEAD_ROW, UI.HEAD_H, UI.TABBAR_H = 44, 56, 56
local shown = nil -- (K.shown, set below)
local ui = { tab = "Book", screen = "home", tabs = {}, screens = {}, search = "", list = false, scroll = 0 }
UI.state = ui

function K.safe(frame, script, fn)
	frame:SetScript(script, function(...)
		local ok, err = pcall(fn, ...)
		if not ok then W.Error(script, err) end
	end)
end
function K.shown(region, on) if on then region:Show() else region:Hide() end end
shown = K.shown
function K.clamp(v, lo, hi) return math.max(lo, math.min(hi, v)) end
function K.money(c) return (c or 0) > 0 and W.Money(c) or W.L["Free"] end
-- What a tank asks for that dungeon; with none chosen, where their prices start. among: only these count (entries of W.DUNGEONS)
function K.price(tank, dungeon, among)
	if dungeon and tank.prices[dungeon] then return K.money(tank.prices[dungeon]) end
	local low, high = tank.low, tank.high
	if among then
		local lo, hi = W.PriceRange(tank, among)
		if lo then low, high = lo, hi end
	end
	if low == high then return K.money(low) end
	return low > 0 and W.Lf("from %s", K.money(low)) or W.Lf("up to %s", K.money(high))
end
-- The name of a dungeon where there is little room
function K.shortName(id) return (W.DungeonName(id):gsub("^Scarlet Monastery: ", "SM: "):gsub("^(Excavation Site): .*", "%1")) end
function K.initial(name)
	local ch = tostring(name or ""):match("^[%z\1-\127\194-\244][\128-\191]*") or "?"
	return #ch == 1 and ch:upper() or ch
end
function K.minutes(sec)
	local m = math.max(1, math.floor((sec or 0) / 60 + 0.5))
	if m >= 60 then return math.floor(m / 60) .. "h " .. (m % 60) .. "m" end
	return m .. "m"
end
local CLASS = { WARRIOR = "Warrior", PALADIN = "Paladin", DRUID = "Druid", HUNTER = "Hunter", MAGE = "Mage", ROGUE = "Rogue",
	PRIEST = "Priest", WARLOCK = "Warlock", SHAMAN = "Shaman" }
function K.className(token)
	local names = LOCALIZED_CLASS_NAMES_MALE
	return type(names) == "table" and names[token] or CLASS[token] or W.L["Tank"]
end
function K.stars(tank)
	if tank.runs == 0 then return W.L["New tank"] end
	if tank.rating <= 0 then return W.Plural(tank.runs, "%d run", "%d runs") end
	return W.Lf("%s stars (%d)", string.format("%.1f", tank.rating), tank.runs)
end

-- A background picture in nine pieces, so its round corners never stretch
function K.nine(frame, path, layer, sub, u1, v0, v1, top, bottom)
	local cap, w = K.SLICE_CAP, K.WIN_W
	local h = (frame:GetHeight() > 0 and frame:GetHeight() or K.WIN_H) + top - bottom
	local ku, kv = u1 / w, (v1 - v0) / h
	local U, V = { 0, cap * ku, (w - cap) * ku, u1 }, { v0, v0 + cap * kv, v1 - cap * kv, v1 }
	local parts, P = {}, {}
	for r = 1, 3 do
		for c = 1, 3 do
			local t = frame:CreateTexture(nil, layer, nil, sub)
			t:SetTexture(path)
			t:SetTexCoord(U[c], U[c + 1], V[r], V[r + 1])
			parts[#parts + 1] = t
			P[r .. c] = t
		end
	end
	P["11"]:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, top)
	P["13"]:SetPoint("TOPRIGHT", frame, "TOPRIGHT", 0, top)
	P["31"]:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 0, bottom)
	P["33"]:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 0, bottom)
	for _, k in ipairs({ "11", "13", "31", "33" }) do P[k]:SetSize(cap, cap) end
	local function between(k, a, b, vertical)
		if vertical then
			P[k]:SetPoint("TOPLEFT", P[a], "BOTTOMLEFT") P[k]:SetPoint("BOTTOMRIGHT", P[b], "TOPRIGHT")
		else
			P[k]:SetPoint("TOPLEFT", P[a], "TOPRIGHT") P[k]:SetPoint("BOTTOMRIGHT", P[b], "BOTTOMLEFT")
		end
	end
	between("12", "11", "13") between("32", "31", "33")
	between("21", "11", "31", true) between("23", "13", "33", true)
	between("22", "21", "23")
	T.RegisterBackdrop(frame, { art = parts, top = top, bottom = bottom, layer = layer, sub = sub, round = { 43, 0.25 } })
	return parts
end

function K.glassBed(name, sheet)
	local M = W.FX and W.FX.Motion
	if M and type(M.GlassBed) == "function" then pcall(M.GlassBed, name, sheet) end
end

-- A person on their shield: the class's colour and sign, the rim in the metal of the tank's rank. Healers and damage
-- dealers stand on a round disc.
local HUE = { WARRIOR = { 0.78, 0.61, 0.43 }, PALADIN = { 0.96, 0.55, 0.73 }, DRUID = { 1, 0.49, 0.04 }, HUNTER = { 0.67, 0.83, 0.45 },
	MAGE = { 0.25, 0.78, 0.92 }, ROGUE = { 1, 0.96, 0.41 }, PRIEST = { 0.92, 0.92, 0.92 }, WARLOCK = { 0.53, 0.53, 0.93 }, SHAMAN = { 0, 0.44, 0.87 } }
local SIGN = { WARRIOR = "sign_warrior", PALADIN = "sign_paladin", DRUID = "sign_druid" }
local ROLE_SIGN = { HEALER = "sign_healer", DAMAGER = "sign_damage" }
K.ROLE_SIGN = ROLE_SIGN
function K.classColour(class)
	local c = HUE[class] or { 0.6, 0.66, 0.72 }
	return c[1], c[2], c[3]
end
function K.shield(parent, size)
	local a = CreateFrame("Frame", nil, parent)
	a:SetSize(size, size)
	a.fill, a.rim, a.sign = T.Tex(a, "shield_fill", "ARTWORK", 0), T.Tex(a, "shield_rim", "ARTWORK", 1), T.Tex(a, "sign_warrior", "ARTWORK", 2)
	for _, t in ipairs({ a.fill, a.rim, a.sign }) do t:SetPoint("CENTER") t:SetSize(size, size) end
	local function shape(role)
		if a.role == role then return end
		a.role = role
		local tank = role == "TANK"
		T.SetIcon(a.fill, tank and "shield_fill" or "circle")
		T.SetIcon(a.rim, tank and "shield_rim" or "ring")
		a.fill:SetSize(tank and size or size * 0.86, tank and size or size * 0.86)
		a.rim:SetSize(tank and size or size * 0.9, tank and size or size * 0.9)
		a.sign:SetSize(size * (tank and 0.44 or 0.42), size * (tank and 0.44 or 0.42))
	end
	-- class; runs: the rank's rim; role: nil is a tank
	function a.Set(self, class, runs, role)
		role = role or "TANK"
		shape(role)
		local r, g, b = K.classColour(class)
		self.fill:SetVertexColor(r * 0.36 + 0.03, g * 0.36 + 0.03, b * 0.36 + 0.04, 1)
		T.SetIcon(self.sign, role == "TANK" and (SIGN[class] or "ride") or ROLE_SIGN[role])
		self.sign:SetVertexColor(r * 0.6 + 0.4, g * 0.6 + 0.4, b * 0.6 + 0.4, 1)
		if role == "TANK" then self.rim:SetVertexColor(unpack(W.Rank(runs or 0).rim)) else self.rim:SetVertexColor(r, g, b, 0.9) end
	end
	-- a place nobody stands on
	function a.Empty(self, role)
		shape(role)
		T.SetIcon(self.sign, role == "TANK" and "ride" or ROLE_SIGN[role])
		self.fill:SetVertexColor(T.RGB("well", 0.55))
		self.rim:SetVertexColor(T.RGB("line"))
		self.sign:SetVertexColor(T.RGB("offText", 0.7))
	end
	a:Set("?", 0)
	return a
end

-- Numbers with a word under each, side by side
function K.number(n)
	n = n or 0
	if n <= 0 then return "-" end
	if n >= 10000 then return string.format("%.1fk", n / 1000) end
	if n >= 1000 then return string.format("%d,%03d", math.floor(n / 1000), n % 1000) end
	return tostring(n)
end
function K.cells(parent, width, height, words, colour)
	local f = CreateFrame("Frame", nil, parent)
	f:SetSize(width, height)
	T.Rounded(f, colour or "well", 10, "BACKGROUND", 0)
	f.cells = {}
	for i, word in ipairs(words) do
		local c = CreateFrame("Button", nil, f)
		c:SetHeight(height)
		c:EnableMouse(false)
		c.value = T.Text(c, "body", "white", "CENTER", "bold")
		c.value:SetPoint("TOP", c, "TOP", 0, -math.floor((height - 32) / 2))
		c.word = T.Text(c, "caption", "muted", "CENTER", "regular")
		c.word:SetPoint("TOP", c.value, "BOTTOM", 0, -1)
		c.word:SetText(word)
		if i > 1 then
			c.line = T.Line(c, "line", 1, "ARTWORK")
			c.line:SetSize(1, height - 16)
			c.line:SetPoint("LEFT", c, "LEFT", 0, 0)
		end
		f.cells[i] = c
	end
	-- the first n cells share the width
	function f.Spread(self, n)
		if self.n == n then return end
		self.n = n
		local w = width / n
		for i, c in ipairs(self.cells) do
			shown(c, i <= n)
			c:SetWidth(w)
			c:SetPoint("TOPLEFT", self, "TOPLEFT", (i - 1) * w, 0)
			c.value:SetWidth(w - 8)
		end
	end
	f:Spread(#words)
	return f
end
-- With onGear, a fourth cell holds the gear score and opens the gear page
function K.tough(parent, width, height, onGear)
	local f = K.cells(parent, width, height, { W.L["Health"], W.L["Armour"], W.L["Defence"], W.L["Gear score"] })
	local g = f.cells[4]
	g:EnableMouse(true)
	g:RegisterForClicks("LeftButtonUp")
	g.value:SetTextColor(T.RGB("accent"))
	T.OnTheme(g, function() g.value:SetTextColor(T.RGB("accent")) end)
	g.fill = T.Rounded(g, "hover", 10, "BACKGROUND", 1)
	g.fill:SetShown(false)
	K.safe(g, "OnEnter", function() g.fill:SetShown(true) end)
	K.safe(g, "OnLeave", function() g.fill:SetShown(false) end)
	K.safe(g, "OnClick", function() if onGear then onGear() end end)
	T.Tip(g, W.L["Gear score"], W.L["Item level, quality and slot of every worn piece. 600 is a full set of rare items of level 60. Click to see the pieces."])
	function f.Set(self, hp, armour, defence, gear)
		gear = onGear and gear or 0
		self:Spread(gear > 0 and 4 or 3)
		for i, v in ipairs({ hp, armour, defence, gear }) do self.cells[i].value:SetText(K.number(v)) end
	end
	f:EnableMouse(true)
	T.Tip(f, W.L["Toughness"], W.L["Read from the tank's own game: health, armour and defence skill as they stand now."])
	return f
end

-- A bar the game may fill with a value it keeps secret: only handed on, never read
function K.gauge(parent, width, height, colour)
	local b = CreateFrame("StatusBar", nil, parent)
	b:SetSize(width, height)
	b.bed = T.Line(b, "well", 1, "BACKGROUND")
	b.bed:SetAllPoints(b)
	local function paint()
		local r, g, bl = T.RGB(colour)
		if type(colour) == "table" then r, g, bl = colour[1], colour[2], colour[3] end
		Try(b, "SetStatusBarTexture", "Interface\\Buttons\\WHITE8X8")
		Try(b, "SetStatusBarColor", r, g, bl, 1)
	end
	paint()
	T.OnTheme(b, paint)
	b:SetMinMaxValues(0, 1)
	b:SetValue(0)
	return b
end

-- The chat box, filled in: the player presses Enter
function K.openChat(text)
	if type(ChatFrame_OpenChat) == "function" then ChatFrame_OpenChat(text)
	elseif type(ChatFrameUtil) == "table" and ChatFrameUtil.OpenChat then ChatFrameUtil.OpenChat(text) end
end
-- The game's channel for finding a group has another name in each language
local GROUP_CHANNELS = { "LookingForGroup", "SucheNachGruppe", "RechercheDeGroupe", "BuscarGrupo", "ProcurandoGrupo", "ПоискСпутников",
	"Поиск спутников", "파티찾기", "寻求组队", "尋求組隊" }
function K.advert(msg)
	for _, name in ipairs(GROUP_CHANNELS) do
		local n = type(GetChannelName) == "function" and tonumber((GetChannelName(name))) or 0
		if n > 0 then K.openChat("/" .. n .. " " .. msg) return end
	end
	UI.Toast(W.L["Join the LookingForGroup channel first"], "warn")
end
function K.whisper(name, msg) K.openChat("/w " .. W.Tell(W.Full(name)) .. " " .. msg) end

-- The rows of people heard in public chat (host: a RowGroup). kind: "group" looks for a tank, "tank" offers one
function K.heardRows(group, rows, list, most)
	local n = math.min(#list, most)
	for i = 1, n do
		local h = list[i]
		local r = rows[i]
		if not r then
			r = group:Row({ title = "", sub = "", icon = "note", right = "button", value = W.L["Whisper"], tip = false, onClick = function(self)
				local who = self.heard
				if who.kind == "group" then
					K.whisper(who.name, W.Lf("Hi! I can tank %s (%s %d).", W.DungeonName(who.dungeon), K.className(W.PlayerClass()), W.PlayerLevel()))
				else
					K.whisper(who.name, W.Lf("Hi! Still free to tank %s?", W.DungeonName(who.dungeon)))
				end
			end })
			rows[i] = r
		end
		r.heard = h
		r:SetTitle(K.shortName(h.dungeon))
		r:SetSub(W.ShowName(h.name) .. ", " .. W.Lf("%s ago", K.minutes(W.Now() - h.at)) .. "\n" .. h.text)
		r:SetShown(true)
	end
	for i = n + 1, #rows do rows[i]:SetShown(false) end
	shown(group, n > 0)
	return n
end

-- A heart that keeps a tank as a favourite
function K.heart(parent, size)
	local b = CreateFrame("Button", nil, parent)
	b:SetSize(size, size)
	b.full, b.line = T.Icon(b, "heart", size, "magenta", "ARTWORK"), T.Icon(b, "heart_outline", size, "offText", "ARTWORK")
	b.full:SetPoint("CENTER") b.line:SetPoint("CENTER")
	b:RegisterForClicks("LeftButtonUp")
	Try(b, "SetHitRectInsets", -6, -6, -8, -8)
	function b.Set(self, key, name)
		self.key, self.name = key, name
		local on = key and W.db.favourites[key] ~= nil
		K.shown(self.full, on) K.shown(self.line, not on)
	end
	K.safe(b, "OnClick", function(self)
		if not self.key then return end
		local fav = W.db.favourites
		fav[self.key] = not fav[self.key] and self.name or nil
		self:Set(self.key, self.name)
		W.Sound("click")
		UI.Refresh()
	end)
	T.Tip(b, W.L["Favourite"], W.L["Favourites stand first in the list."])
	T.Press(b)
	return b
end

-- One soft scroll area for a page: .content grows, :Set(height) says how much there is
function K.scroller(parent, colour)
	local clip = CreateFrame("Frame", nil, parent)
	Try(clip, "SetClipsChildren", true)
	clip:EnableMouseWheel(true)
	local c = CreateFrame("Frame", nil, clip)
	c:SetSize(K.WIN_W, 10)
	c:SetPoint("TOPLEFT", clip, "TOPLEFT", 0, 0)
	clip.content, clip.at, clip.goal, clip.max = c, 0, 0, 0
	function clip.Set(self, height)
		c:SetHeight(math.max(1, height))
		self.max = math.max(0, height - (self:GetHeight() or 0))
		self.goal = K.clamp(self.goal, 0, self.max)
	end
	function clip.To(self, y) self.goal = K.clamp(y, 0, self.max) end
	K.safe(clip, "OnMouseWheel", function(self, delta) self:To(self.goal - (tonumber(delta) or 0) * 64) end)
	K.safe(clip, "OnUpdate", function(self, elapsed)
		if math.abs(self.goal - self.at) < 0.3 then
			if self.at == self.goal then return end
			self.at = self.goal
		else
			self.at = self.at + (self.goal - self.at) * math.min(1, (elapsed or 0) * 14)
		end
		c:SetPoint("TOPLEFT", self, "TOPLEFT", 0, self.at)
	end)
	T.EdgeFade(clip, { colour = colour, lift = 12, source = function() return clip.at, clip.max end })
	return clip
end

-- "The Barrens -> Wailing Caverns": the pill over a map strip
function K.route(parent, maxW)
	local h = CreateFrame("Frame", nil, parent)
	h:SetSize(maxW, 32)
	h.fill = T.PillFill(h, "panel", 32, "BACKGROUND", 0)
	h.from = T.Text(h, "sub", "muted", "LEFT", "medium")
	h.from:SetPoint("LEFT", h, "LEFT", 14, 0)
	h.arrow = T.Icon(h, "back", 12, "glow", "ARTWORK")
	T.SetIcon(h.arrow, "back", true)
	h.to = T.Text(h, "body", "white", "LEFT", "bold")
	function h.Set(self, from, to)
		local toW = math.min(math.ceil(T.FitWidth(nil, to, "body", "bold") or 80) + 2, maxW - 110)
		local room = maxW - 14 - 14 - 24 - toW
		local fromW = math.min(room, math.ceil(T.FitWidth(nil, from, "sub", "medium") or 60) + 2)
		self.from:SetWidth(fromW) self.from:SetText(from)
		self.to:SetWidth(toW) self.to:SetText(to)
		T.FitOrWrap(self.from) T.FitOrWrap(self.to)
		self.arrow:ClearAllPoints() self.arrow:SetPoint("LEFT", self, "LEFT", 14 + fromW + 6, 0)
		self.to:ClearAllPoints() self.to:SetPoint("LEFT", self.arrow, "RIGHT", 6, 0)
		self:SetWidth(math.min(maxW, 14 + fromW + 24 + toW + 14))
	end
	return h
end

-- A stat pill (Done page) and the small "tell me" bell of a dungeon
function UI.ToggleWatch(id)
	local w = W.db.watch
	w[id] = not w[id] or nil
	if w[id] then UI.Toast(W.Lf("We'll tell you when a tank for %s opens", W.DungeonName(id)), "bell") end
	W.Sound("click")
	UI.Refresh()
end
