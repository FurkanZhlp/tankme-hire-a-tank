-- TankMe: the zone map at the top of Home, Confirm and the run page. GPL-3.0-only (see LICENSE).
-- Contains code from Wuber 2.9.31 by Anita Lift (GPL-3.0-only; UI/Rider/HomeMap, UI/Rider/Confirm), changed and extended for TankMe in December 2026.
local _, W = ...
local T, UI = W.Theme, W.UI
local A, Try = T.Animate, T.Try
local K = UI.K
local safe, shown, clamp = K.safe, K.shown, K.clamp
local ZOOM, TINT = 0.42, { 0.42, 0.44, 0.48 }
local arts = {}

local function call(fn, ...)
	if type(fn) ~= "function" then return nil end
	local ok, v = pcall(fn, ...)
	return ok and W.Plain(v) or nil
end
local function mapArt(id)
	if arts[id] ~= nil then return arts[id] or nil end
	if type(C_Map) ~= "table" then return nil end
	local layers = call(C_Map.GetMapArtLayers, id)
	local info = type(layers) == "table" and layers[1]
	local files = info and call(C_Map.GetMapArtLayerTextures, id, 1)
	local lw, lh = info and W.Num(info.layerWidth), info and W.Num(info.layerHeight)
	local tw, th = info and W.Num(info.tileWidth), info and W.Num(info.tileHeight)
	if type(files) ~= "table" or not (lw and lh and tw and th) or tw <= 0 or th <= 0 then return nil end
	local cols, rows = math.ceil(lw / tw), math.ceil(lh / th)
	if cols * rows < 1 or cols * rows > 64 or #files < cols * rows then arts[id] = false return nil end
	arts[id] = { lw = lw, lh = lh, tw = tw, th = th, cols = cols, rows = rows, files = files }
	return arts[id]
end
function UI.PlayerSpot()
	if type(C_Map) ~= "table" then return nil end
	local id = W.Num(call(C_Map.GetBestMapForUnit, "player"))
	if not id then return nil end
	local x, y
	local pos = call(C_Map.GetPlayerMapPosition, id, "player")
	if pos then
		local ok, px, py = pcall(pos.GetXY, pos)
		if ok then x, y = W.Num(px), W.Num(py) end
	end
	local info = call(C_Map.GetMapInfo, id)
	return id, x, y, type(info) == "table" and W.Str(info.name) or nil
end

-- height, visible: a strip's own size (nil: Home's)
function UI.MapPanel(parent, height, visible)
	local m = CreateFrame("Frame", nil, parent)
	m:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, 0)
	m.mapH, m.visH = height or K.MAP_H, visible or K.SHEET_TOP
	m:SetSize(K.WIN_W, m.mapH + (height and 0 or 40))
	Try(m, "SetClipsChildren", true)
	m.noEdgeFade = "map"
	m.hero = T.Tex(m, "header", "BACKGROUND", -2)
	m.hero:SetAllPoints(m)
	m.hero:SetVertexColor(0.8, 0.78, 0.76)
	local v0, v1 = 0.04, 0.70
	local cut = (1 - (512 * (v1 - v0) * K.WIN_W / m:GetHeight()) / 1024) / 2
	m.hero:SetTexCoord(cut, 1 - cut, v0, v1)
	m.canvas = CreateFrame("Frame", nil, m)
	m.canvas:SetSize(K.WIN_W, m.mapH)
	m.canvas:SetPoint("TOPLEFT", m, "TOPLEFT", 0, 0)
	m.tiles = {}
	m.shade = CreateFrame("Frame", nil, m)
	m.shade:SetPoint("TOPLEFT") m.shade:SetPoint("TOPRIGHT")
	m.shade:SetHeight(height and m.mapH or m.visH)
	m.shade:SetFrameLevel(m.canvas:GetFrameLevel() + 2)
	local top = T.Tex(m.shade, "fade", "ARTWORK")
	top:SetPoint("TOPLEFT") top:SetPoint("TOPRIGHT")
	top:SetHeight(56)
	top:SetTexCoord(0, 1, 1, 0)
	local bottom = T.Tex(m.shade, "fade", "ARTWORK")
	bottom:SetPoint("BOTTOMLEFT") bottom:SetPoint("BOTTOMRIGHT")
	bottom:SetHeight(64)
	local function paint()
		top:SetVertexColor(T.RGB("black", 0.8))
		bottom:SetVertexColor(T.RGB("black", 1))
	end
	paint()
	T.OnTheme(m.shade, paint)
	m.dots = CreateFrame("Frame", nil, m)
	m.dots:SetAllPoints(m)
	m.dots:SetFrameLevel(m.canvas:GetFrameLevel() + 4)
	m.zone = T.Tag(m.dots, "", { fill = { 0.96, 0.94, 0.91, 0.96 }, text = { 0.09, 0.10, 0.12, 1 }, dot = "accent", h = 26, size = "sub", pad = 12 })
	m.zone:SetPoint("TOPLEFT", m, "TOPLEFT", 16, -12)
	m.net = T.Chip(m.dots, W.L["Connecting"], "amber")
	m.net:SetPoint("TOPRIGHT", m, "TOPRIGHT", -16, -56)
	m.net:Hide()
	m.me = CreateFrame("Frame", nil, m.dots)
	m.me:SetSize(14, 14)
	m.me.dot = T.Circle(m.me, 14, "white", "OVERLAY")
	m.me.dot:SetPoint("CENTER")
	m.me.pulse = A.Pulse(m.me, { size = 64, colour = "glow", alpha = 0.3, period = 3, rings = 1, texture = "ring" })
	m.me:Hide()
	m.pins = {}

	-- the map id drawn so that the spot x, y (0..1) stands at sx, sy of the panel
	function m.Draw(self, id, x, y, sx, sy)
		local art = id and mapArt(id)
		shown(self.canvas, art ~= nil)
		self.art = art
		if not art then return false end
		local w, h = art.lw * ZOOM, art.lh * ZOOM
		self.ox = clamp(x * w - sx, 0, math.max(0, w - K.WIN_W))
		self.oy = clamp(y * h - sy, 0, math.max(0, h - self.mapH))
		self.cw, self.ch = w, h
		self.canvas:SetSize(w, h)
		self.canvas:SetPoint("TOPLEFT", self, "TOPLEFT", -self.ox, self.oy)
		for i = 1, art.cols * art.rows do
			local t = self.tiles[i]
			if not t then
				t = self.canvas:CreateTexture(nil, "BACKGROUND")
				Try(t, "SetDesaturated", true)
				t:SetVertexColor(unpack(TINT))
				self.tiles[i] = t
			end
			local c, r = (i - 1) % art.cols, math.floor((i - 1) / art.cols)
			t:SetTexture(art.files[i])
			t:SetSize(art.tw * ZOOM, art.th * ZOOM)
			t:SetPoint("TOPLEFT", self.canvas, "TOPLEFT", c * art.tw * ZOOM, -r * art.th * ZOOM)
			t:Show()
		end
		for i = art.cols * art.rows + 1, #self.tiles do self.tiles[i]:Hide() end
		return true
	end
	-- where a spot of the drawn map stands on the panel; nil when it is out of sight
	function m.Spot(self, x, y, top_, foot)
		if not self.art or not x then return nil end
		local sx, sy = x * self.cw - self.ox, y * self.ch - self.oy
		if sx < 14 or sx > K.WIN_W - 14 or sy < (top_ or 14) or sy > (foot or self.visH) - 14 then return nil end
		return sx, sy
	end
	function m.PlaceMe(self, id, x, y)
		local mine, px, py = UI.PlayerSpot()
		local sx, sy
		if mine == id then sx, sy = self:Spot(x or px, y or py) end
		if sx then self.me:SetPoint("CENTER", self, "TOPLEFT", sx, -sy) end
		shown(self.me, sx ~= nil)
	end
	return m
end

local function pinOf(m, i)
	local p = m.pins[i]
	if p then return p end
	p = CreateFrame("Button", nil, m.dots)
	p:SetSize(22, 22)
	p.halo = T.Tex(p, "glow", "BACKGROUND")
	p.halo:SetSize(48, 48)
	p.halo:SetPoint("CENTER")
	p.halo:SetVertexColor(T.RGB("accent", 0.7))
	Try(p.halo, "SetBlendMode", "ADD")
	p.ring = T.Circle(p, 20, "white", "ARTWORK", 0)
	p.ring:SetPoint("CENTER")
	p.dot = T.Circle(p, 14, "accent", "ARTWORK", 1)
	p.dot:SetPoint("CENTER")
	p.glyph = T.Icon(p, "summon", 10, "white", "OVERLAY")
	p.glyph:SetPoint("CENTER")
	p.pulse = A.Pulse(p, { size = 60, colour = "magenta", alpha = 0.4, period = 3, rings = 1, start = false })
	p:RegisterForClicks("LeftButtonUp")
	safe(p, "OnClick", function(self) UI.PickDungeon(self.dungeon, true) end)
	T.Tip(p, function(self) return self.where end, function(self) return self.words end, "ANCHOR_RIGHT")
	T.Press(p)
	m.pins[i] = p
	return p
end

-- Home's map: where you are, and the entrances of this zone with how many tanks go there
function UI.UpdateHomeMap(m)
	local id, x, y, name = UI.PlayerSpot()
	m.zone:SetTag(name or W.L["Azeroth"])
	shown(m.net, not W.Wire.Online())
	m:Draw(id, x or 0.5, y or 0.5, K.WIN_W / 2, m.visH / 2 + 16)
	m:PlaceMe(id)
	local n, seen = 0, {}
	for _, d in ipairs(W.DUNGEONS) do
		if d.map == id and not seen[d.x .. "," .. d.y] then
			local sx, sy = m:Spot(d.x, d.y, 44)
			if sx then
				seen[d.x .. "," .. d.y] = true
				n = n + 1
				local p = pinOf(m, n)
				local open = 0
				for _, t in ipairs(W.TanksSorted(d.id)) do if t.state == "open" then open = open + 1 end end
				p.dungeon, p.where = d.id, d.name
				p.words = W.Plural(open, "%d tank open. Click to see them.", "%d tanks open. Click to see them.")
				p.dot:SetVertexColor(T.RGB(open > 0 and "accent" or "off"))
				shown(p.halo, open > 0)
				if open > 0 then p.pulse:Start() else p.pulse:Stop() end
				p:SetPoint("CENTER", m, "TOPLEFT", sx, -sy)
				p:Show()
			end
		end
	end
	for i = n + 1, #m.pins do m.pins[i]:Hide() end
end

-- A strip with one dungeon's entrance on it (Confirm, the run page)
function UI.UpdateStrip(m, dungeon, sx, sy)
	local d = W.Dungeon(dungeon)
	if not d then return end
	local ok = m:Draw(d.map, d.x, d.y, sx, sy)
	m:PlaceMe(d.map)
	local pin = m.destPin
	if not pin then return end
	local px, py = m:Spot(d.x, d.y, 0, m.mapH + 20)
	if not ok or not px then px, py = sx, sy end
	pin:ClearAllPoints()
	pin:SetPoint("BOTTOM", m, "TOPLEFT", px, -py)
	pin:Show()
end
function UI.DestPin(m)
	local pin = CreateFrame("Frame", nil, m.dots)
	pin:SetSize(46, 54)
	pin.halo = T.Tex(pin, "glow", "BACKGROUND")
	pin.halo:SetSize(96, 96)
	pin.halo:SetPoint("CENTER", pin, "TOP", 0, -23)
	pin.halo:SetVertexColor(T.RGB("accent", 0.9))
	Try(pin.halo, "SetBlendMode", "ADD")
	pin.tail = T.Circle(pin, 10, "glow", "ARTWORK")
	pin.tail:SetPoint("BOTTOM")
	pin.disc = T.Circle(pin, 46, "glow", "ARTWORK", 1)
	pin.disc:SetPoint("TOP")
	pin.art = T.Tex(pin, "guard", "OVERLAY")
	pin.art:SetSize(34, 34)
	pin.art:SetPoint("CENTER", pin.disc, "CENTER")
	m.destPin = pin
	return pin
end
