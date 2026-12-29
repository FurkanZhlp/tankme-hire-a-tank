-- TankMe: worn gear on a figure: what a tank, a player or you wear, on a sheet over a page or as a tab. GPL-3.0-only (see LICENSE).
local _, W = ...
local T, UI = W.Theme, W.UI
local K = UI.K
local safe, shown = K.safe, K.shown
local PAD, INNER = K.PAD, K.INNER
local HEAD_H, GAP, FOOT_H = 50, 8, 26
local SLOT, STEP = 42, 47 -- a place on the body, and from one to the next
local BOX_H = 7 * STEP - (STEP - SLOT)
local PAGE_H = HEAD_H + GAP + BOX_H + GAP + FOOT_H
local SHEET_H = PAGE_H + 70
local STAGE_X = SLOT + 8
local HANDS_GAP = 6
local COL_W, ROW_H, ICON = (INNER - GAP) / 2, 36, 30 -- the list
local QUALITY = { [0] = { 0.62, 0.62, 0.62 }, { 1, 1, 1 }, { 0.12, 1, 0 }, { 0, 0.44, 0.87 }, { 0.64, 0.21, 0.93 }, { 1, 0.5, 0 } }
local QUALITY_NAME = { [0] = "poor", "common", "uncommon", "rare", "epic", "legendary" }

local function qualityColour(q)
	local get = type(C_Item) == "table" and C_Item.GetItemQualityColor or GetItemQualityColor
	if type(get) == "function" then
		local ok, r, g, b = pcall(get, q)
		if ok and W.Num(r) and W.Num(g) and W.Num(b) then return r, g, b end
	end
	local c = QUALITY[q] or QUALITY[1]
	return c[1], c[2], c[3]
end
-- Words are lighter than the frame round an icon, blue on black is hard to read; darker on a light look. dark: they stand on black there too
local function wordColour(q, dark)
	local r, g, b = qualityColour(q)
	if not dark and T.IsLight() then
		if q == 1 then return T.RGB("white") end -- (the main text, which is dark there)
		return r * 0.5, g * 0.5, b * 0.5
	end
	return r * 0.7 + 0.3, g * 0.7 + 0.3, b * 0.7 + 0.3
end

---------------------------------------------------------------------------
-- One place on the body. size: of the icon; the list has the piece's name beside it
---------------------------------------------------------------------------
-- The game's own picture for a place where nothing is worn
local GAME_NAME = { [1] = "Head", [2] = "Neck", [3] = "Shoulder", [5] = "Chest", [6] = "Waist", [7] = "Legs", [8] = "Feet", [9] = "Wrist", [10] = "Hands",
	[11] = "Finger0", [12] = "Finger1", [13] = "Trinket0", [14] = "Trinket1", [15] = "Back", [16] = "MainHand", [17] = "SecondaryHand", [18] = "Ranged" }
local function emptyPicture(slot)
	if type(GetInventorySlotInfo) ~= "function" then return nil end
	local ok, _, picture = pcall(GetInventorySlotInfo, GAME_NAME[slot] .. "Slot")
	return ok and W.Plain(picture) or nil
end

local function buildPlace(parent, slot, size)
	local b = CreateFrame("Button", nil, parent)
	b:SetSize(size, size)
	b.slot, b.word = slot[1], W.L[slot[2]]
	b.glow = T.Tex(b, "glow", "BACKGROUND", 0)
	b.glow:SetPoint("CENTER", b, "LEFT", size / 2, 0)
	b.glow:SetSize(size * 1.7, size * 1.7)
	b.glow:SetBlendMode("ADD")
	b.rim = b:CreateTexture(nil, "BACKGROUND", nil, 1)
	b.rim:SetPoint("LEFT", b, "LEFT", 0, 0)
	b.rim:SetSize(size, size)
	b.bed = T.Line(b, "well", 1, "BORDER")
	b.icon = b:CreateTexture(nil, "ARTWORK")
	b.none = b:CreateTexture(nil, "ARTWORK")
	b.none:SetAlpha(0.35)
	for _, t in ipairs({ b.bed, b.icon, b.none }) do
		t:SetSize(size - 4, size - 4)
		t:SetPoint("CENTER", b.rim, "CENTER")
	end
	b.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
	b.shine = b:CreateTexture(nil, "HIGHLIGHT")
	b.shine:SetAllPoints(b.icon)
	b.shine:SetColorTexture(1, 1, 1, 0.18)
	b:RegisterForClicks("LeftButtonUp")
	-- the game's own tooltip for the piece; Shift and Ctrl do with it what they do everywhere in the game
	safe(b, "OnEnter", function(self)
		if type(GameTooltip) ~= "table" then return end
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		if self.link then GameTooltip:SetHyperlink(self.link) else GameTooltip:SetText(self.word) end
		GameTooltip:Show()
	end)
	safe(b, "OnLeave", function() if type(GameTooltip) == "table" then GameTooltip:Hide() end end)
	safe(b, "OnHide", function(self)
		if type(GameTooltip) == "table" and GameTooltip.IsOwned and GameTooltip:IsOwned(self) then GameTooltip:Hide() end
	end)
	safe(b, "OnClick", function(self)
		if not self.link or type(HandleModifiedItemClick) ~= "function" then return end
		local info = type(C_Item) == "table" and C_Item.GetItemInfo or GetItemInfo
		local _, link = info(self.link)
		if W.Str(link) then HandleModifiedItemClick(link) end
	end)
	function b.Piece(self, piece, facts)
		self.link = facts and piece.link or nil
		shown(self.icon, facts ~= nil)
		shown(self.none, facts == nil)
		shown(self.glow, facts ~= nil and facts.quality >= 4)
		if facts then
			local r, g, bl = qualityColour(facts.quality)
			self.icon:SetTexture(facts.icon)
			self.rim:SetColorTexture(r, g, bl, 1)
			self.glow:SetVertexColor(r, g, bl, 0.75)
		else
			local r, g, bl = T.RGB("line")
			self.rim:SetColorTexture(r, g, bl, 1)
			if not self.asked then
				self.asked = true
				self.none:SetTexture(emptyPicture(self.slot))
			end
		end
	end
	return b
end

-- On the figure: the item level stands on the icon, a green corner says that the piece is enchanted
local function buildSlot(parent, slot)
	local b = buildPlace(parent, slot, SLOT)
	b.strip = b:CreateTexture(nil, "ARTWORK", nil, 1)
	b.strip:SetColorTexture(0, 0, 0, 0.62)
	b.strip:SetPoint("BOTTOMLEFT", b.icon, "BOTTOMLEFT") b.strip:SetPoint("BOTTOMRIGHT", b.icon, "BOTTOMRIGHT")
	b.strip:SetHeight(14)
	b.level = T.Text(b, "caption", "white", "CENTER", "bold", "OVERLAY")
	b.level:SetPoint("CENTER", b.strip, "CENTER", 0, 0)
	b.gem = T.Circle(b, 11, "black", "OVERLAY", 0)
	b.gem:SetPoint("CENTER", b.icon, "TOPRIGHT", -5, -5)
	b.gemFill = T.Circle(b, 7, "teal", "OVERLAY", 1)
	b.gemFill:SetPoint("CENTER", b.gem, "CENTER")
	function b.Fill(self, piece, facts)
		self:Piece(piece, facts)
		local on = facts ~= nil
		shown(self.strip, on) shown(self.level, on)
		shown(self.gem, on and piece.enchant > 0) shown(self.gemFill, on and piece.enchant > 0)
		if on then
			self.level:SetText(tostring(facts.level))
			self.level:SetTextColor(wordColour(facts.quality, true))
		end
	end
	return b
end

-- In the list: the icon, the piece's name, its item level
local function buildRow(parent, slot)
	local b = buildPlace(parent, slot, ICON + 4)
	b:SetWidth(COL_W)
	b.shine:Hide()
	b.name = T.Text(b, "caption", "white", "LEFT", "medium")
	b.name:SetPoint("TOPLEFT", b, "TOPLEFT", ICON + 10, -3)
	b.about = T.Text(b, "caption", "muted", "LEFT", "regular")
	b.about:SetPoint("TOPLEFT", b, "TOPLEFT", ICON + 10, -18)
	for _, t in ipairs({ b.name, b.about }) do
		t:SetWidth(COL_W - ICON - 10)
		T.Fit(t)
	end
	-- held: the weapon in the other hand needs this one too
	function b.Fill(self, piece, facts, loading, held)
		self:Piece(piece, facts)
		if facts then
			self.name:SetText(facts.name)
			self.name:SetTextColor(wordColour(facts.quality))
			self.about:SetText(W.Lf("ilvl %d", facts.level) .. (piece.enchant > 0 and ", " .. W.L["enchanted"] or ""))
		else
			self.name:SetText(self.word)
			self.name:SetTextColor(T.RGB("muted"))
			self.about:SetText(piece and loading and W.L["Loading"] or held and W.L["Two-handed weapon"] or W.L["Empty"])
		end
	end
	return b
end

---------------------------------------------------------------------------
-- The figure: the game's own 3D model on a stage in the colour of the class. Without one, the class's shield stands there
---------------------------------------------------------------------------
local DRESS = { 1, 3, 5, 6, 7, 8, 9, 10, 15, 16, 17 } -- what can be seen on somebody
local function unitOf(key) -- somebody near enough for the game to draw them as they are
	for _, unit in ipairs({ "target", "party1", "party2", "party3", "party4", "mouseover" }) do
		local name = W.UnitName(unit)
		if name and W.Key(name) == key then
			local ok, near = pcall(UnitIsVisible, unit)
			return ok and W.Plain(near) == true and unit or nil
		end
	end
end
local function buildFigure(parent, width, height)
	local f = CreateFrame("Frame", nil, parent)
	f:SetSize(width, height)
	f.stage = T.Tex(f, "stage", "BACKGROUND", 1)
	f.stage:SetAllPoints(f)
	f.crest = K.shield(f, 108)
	f.crest:SetPoint("CENTER", f, "CENTER", 0, 8)
	local ok, model = pcall(CreateFrame, "DressUpModel", nil, f)
	model = ok and model or nil
	if model then
		model:SetPoint("TOPLEFT", f, "TOPLEFT", 0, -4)
		model:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", 0, 10)
		model:SetFrameLevel(f.crest:GetFrameLevel() + 2)
		model:Hide()
		-- a drag turns the figure
		local facing = 0
		local function cursor() return (tonumber((GetCursorPosition())) or 0) / model:GetEffectiveScale() end
		model:EnableMouse(true)
		safe(model, "OnMouseDown", function(self)
			local from, start = cursor(), facing
			safe(self, "OnUpdate", function()
				facing = start + (cursor() - from) * 0.013
				self:SetFacing(facing)
			end)
		end)
		safe(model, "OnMouseUp", function(self) self:SetScript("OnUpdate", nil) end)
		safe(model, "OnHide", function(self) self:SetScript("OnUpdate", nil) end)
		T.Tip(model, W.L["Drag to turn"])
		local function dress()
			model:Undress()
			for _, slot in ipairs(DRESS) do
				local p = f.pieces[slot]
				if p then pcall(model.TryOn, model, p.link, slot == 16 and "MAINHANDSLOT" or slot == 17 and "SECONDARYHANDSLOT" or nil) end
			end
		end
		-- A body that loads late comes in its own clothes: dressed again then. (f.late: how often still, so it always comes to an end)
		local function again() if f.late > 0 and model:IsVisible() then pcall(dress) end end
		safe(model, "OnModelLoaded", function()
			if f.late == 0 then return end
			W.After(0, again)
			f.late = f.late - 1
		end)
		-- The game empties a model that is hidden, so it is filled each time it comes on screen
		function f.Wear(self)
			if not self.ready or not model:IsVisible() then return end
			local who = self.who
			local ok = pcall(function()
				local unit = not who and "player" or unitOf(who.key)
				self.late = unit and 0 or 4
				if unit then
					model:SetUnit(unit)
				else
					local g = W.gear[who.key]
					model:SetCustomRace(g.race, g.sex == 3 and 1 or 0)
					dress()
					W.After(0.3, again) -- (in case the client does not say that it has loaded)
				end
				facing = 0
				model:SetFacing(0)
			end)
			if ok then return end
			self.ready, self.late = false, 0
			self:Rest(self.resting)
		end
		safe(model, "OnShow", function() f:Wear() end)
	end
	f.model = model
	local function crest(alpha) f.crest:SetAlpha(alpha) end
	-- who: nil is me. pieces: what they wear; stamp: changes whenever the figure has to be dressed again
	function f.Set(self, who, pieces, stamp)
		local class = who and who.class or W.PlayerClass()
		self.stage:SetVertexColor(K.classColour(class))
		self.stage:SetAlpha(0.6)
		local role = who and who.role or not W.TANK_CLASS[class] and (who and "DAMAGER" or W.db.role) or nil -- (nil: a tank)
		self.crest:Set(class, who and who.runs or W.Char().runCount, role)
		if not model then return end
		if self.stamp == stamp then return end
		local g = who and W.gear[who.key]
		self.stamp, self.who, self.pieces, self.late = stamp, who, pieces, 0
		self.ready = pieces ~= nil and (not who or unitOf(who.key) ~= nil or g ~= nil and g.race ~= nil and model.SetCustomRace ~= nil)
		if model:IsVisible() then self:Wear() end
		self:Rest(self.resting)
	end
	-- The game draws a model over everything while its page still moves, so it shows only when the page is at rest
	function f.Rest(self, on)
		self.resting = on
		local up = model ~= nil and self.ready and on
		if model then shown(model, up) end
		crest(up and 0.14 or 0.9)
	end
	f:Rest(false)
	return f
end

---------------------------------------------------------------------------
-- The page: numbers, the figure or the list, what the set is made of
---------------------------------------------------------------------------
local function buildPage(parent)
	local pg = CreateFrame("Frame", nil, parent)
	pg:SetSize(INNER, PAGE_H)
	pg.top = K.cells(pg, INNER, HEAD_H, { W.L["Gear score"], W.L["Item level"], W.L["Enchanted"], W.L["Your score"] })
	pg.top:SetPoint("TOPLEFT")
	local box = CreateFrame("Frame", nil, pg)
	box:SetSize(INNER, BOX_H)
	box:SetPoint("TOPLEFT", pg, "TOPLEFT", 0, -(HEAD_H + GAP))
	-- the figure with the pieces round it
	local look = CreateFrame("Frame", nil, box)
	look:SetAllPoints(box)
	pg.look = look
	look.bed = CreateFrame("Frame", nil, look)
	look.bed:SetPoint("TOPLEFT", look, "TOPLEFT", STAGE_X, 0) look.bed:SetPoint("BOTTOMRIGHT", look, "BOTTOMRIGHT", -STAGE_X, 0)
	T.Rounded(look.bed, "well", 12, "BACKGROUND", 0)
	pg.figure = buildFigure(look, INNER - 2 * STAGE_X, BOX_H - SLOT - 14)
	pg.figure:SetPoint("TOP", look, "TOP", 0, 0)
	pg.slots = {}
	for col, side in ipairs({ W.GEAR_LEFT, W.GEAR_RIGHT }) do
		for i, slot in ipairs(side) do
			local s = buildSlot(look, slot)
			s:SetPoint(col == 1 and "TOPLEFT" or "TOPRIGHT", look, col == 1 and "TOPLEFT" or "TOPRIGHT", 0, -(i - 1) * STEP)
			pg.slots[#pg.slots + 1] = s
		end
	end
	for i, slot in ipairs(W.GEAR_HANDS) do
		local s = buildSlot(look, slot)
		s:SetFrameLevel(pg.figure:GetFrameLevel() + 6)
		s:SetPoint("BOTTOM", look, "BOTTOM", (i - 2) * (SLOT + HANDS_GAP), 8)
		pg.slots[#pg.slots + 1] = s
	end
	-- the list
	local list = CreateFrame("Frame", nil, box)
	list:SetAllPoints(box)
	pg.list, pg.rows = list, {}
	local left, right = { unpack(W.GEAR_LEFT) }, { unpack(W.GEAR_RIGHT) }
	left[#left + 1], left[#left + 2], right[#right + 1] = W.GEAR_HANDS[1], W.GEAR_HANDS[2], W.GEAR_HANDS[3]
	for col, side in ipairs({ left, right }) do
		for i, slot in ipairs(side) do
			local s = buildRow(list, slot)
			s:SetPoint("TOPLEFT", list, "TOPLEFT", (col - 1) * (COL_W + GAP), -(i - 1) * ROW_H)
			pg.rows[#pg.rows + 1] = s
		end
	end
	-- while there is nothing to show: why
	pg.word = T.Text(pg.figure, "body", "white", "CENTER", "medium")
	pg.word:SetPoint("BOTTOM", look, "BOTTOM", 0, 56)
	pg.word:SetWidth(INNER - 2 * STAGE_X - 24)
	T.Lines(pg.word, 3)
	pg.again = T.Pill(look, W.L["Ask again"], "dark", 120, 30)
	pg.again:SetPoint("BOTTOM", look, "BOTTOM", 0, 14)
	pg.again:SetFrameLevel(pg.figure:GetFrameLevel() + 6)
	safe(pg.again, "OnClick", function() W.AskGear(pg.who.key, pg.who.name) pg:Fill() end)
	-- the foot: how many of each quality, and the two ways to look at it
	pg.sum = T.Text(pg, "caption", "muted", "LEFT", "medium")
	pg.sum:SetPoint("LEFT", pg, "BOTTOMLEFT", 2, FOOT_H / 2)
	pg.sum:SetWidth(INNER - 136)
	T.Fit(pg.sum)
	pg.view = T.Segmented(pg, { { value = "look", label = W.L["Look"] }, { value = "list", label = W.L["List"] } }, W.db.gearView, function(v)
		W.db.gearView = v
		pg:Fill()
	end, 126, FOOT_H)
	pg.view:SetPoint("BOTTOMRIGHT", pg, "BOTTOMRIGHT", 0, 0)

	function pg.Fill(self)
		local who = self.who
		local g = who and (W.gear[who.key] or { state = "silent" }) or { state = "have", pieces = W.MyGear() }
		local pieces = g.pieces
		local rate = pieces and W.RateGear(pieces)
		local facts = rate and rate.facts or {}
		-- (until every piece is loaded, the score they told us)
		local score = rate and not rate.loading and rate.score or who and who.gear or rate and rate.score or 0
		local cells = self.top.cells
		self.top:Spread(who and 4 or 3)
		cells[1].value:SetText(K.number(score))
		if rate and rate.worn > 0 then cells[1].value:SetTextColor(wordColour(rate.quality)) else cells[1].value:SetTextColor(T.RGB("white")) end
		cells[2].value:SetText(rate and rate.level > 0 and tostring(rate.level) or "-")
		cells[3].value:SetText(rate and rate.worn > 0 and tostring(rate.enchants) or "-")
		cells[4].value:SetText(K.number(W.MyGearScore()))
		local asList = W.db.gearView == "list" and pieces ~= nil
		self.view:SetValue(W.db.gearView == "list" and "list" or "look")
		shown(self.view, pieces ~= nil)
		shown(look, not asList) shown(list, asList)
		for _, s in ipairs(self.slots) do s:Fill(pieces and pieces[s.slot], facts[s.slot]) end
		for _, s in ipairs(self.rows) do
			local main = s.slot == 17 and facts[16]
			s:Fill(pieces and pieces[s.slot], facts[s.slot], rate and rate.loading, main and main.kind == "INVTYPE_2HWEAPON")
		end
		-- (while nothing is known: only a hint of the places, and room for the words at the feet)
		for _, s in ipairs(self.slots) do
			s:SetAlpha(pieces and 1 or 0.4)
			if s.slot >= 16 and s.slot <= 18 then shown(s, pieces ~= nil) end
		end
		-- the colours tell the qualities apart, the numbers count them
		local parts = {}
		for q = 5, 0, -1 do
			local n = rate and rate.counts[q] or 0
			if n > 0 and #parts < 3 then
				local r, gr, b = wordColour(q)
				parts[#parts + 1] = string.format("|cff%02x%02x%02x%s|r", r * 255, gr * 255, b * 255, W.Lf("%d " .. QUALITY_NAME[q], n))
			end
		end
		self.sum:SetText(table.concat(parts, "  "))
		-- the figure is dressed again only when something changed
		local stamp = { who and who.key or "me", rate and rate.loading and "loading" or "", tostring(g.race) }
		for _, slot in ipairs(DRESS) do stamp[#stamp + 1] = pieces and pieces[slot] and pieces[slot].link or "-" end
		self.figure:Set(who, pieces, table.concat(stamp, "|"))
		shown(self.word, not pieces)
		shown(self.again, g.state == "silent")
		if not pieces then
			local name = W.ShowName(who.name)
			self.word:SetText(g.state == "hidden" and W.Lf("%s keeps their gear to themselves.", name)
				or g.state == "silent" and W.Lf("%s did not answer. They may be on a loading screen.", name)
				or W.Lf("Asking %s what they wear...", name))
		end
	end
	return pg
end

---------------------------------------------------------------------------
-- The sheet over a page
---------------------------------------------------------------------------
local open = {} -- [sheet] = true: on screen, at most one for each tab
local function build(host)
	local sh = T.Sheet(host, SHEET_H, W.L["Gear"], { head = UI.HEAD_H })
	sh.page = buildPage(sh.body)
	sh.page:SetPoint("TOPLEFT", sh.body, "TOPLEFT", PAD, 0)
	function sh.Fill()
		local who = sh.who
		sh:SetTitle(who and W.ShowName(who.name) or W.L["Your gear"], who and W.Lf("%s %d", K.className(who.class), who.level)
			or W.db.shareGear and W.L["This is what others see"] or W.L["Only you see this"])
		sh.page.who = who
		sh.page:Fill()
	end
	sh.onClose = function()
		open[sh] = nil
		sh.page.figure:Rest(false)
	end
	return sh
end

-- who: { key, name, class, level, gear }, a tank from the list or a player in the queue; nil: my own gear
function UI.ShowGear(host, who)
	host.gearSheet = host.gearSheet or build(host)
	local sh = host.gearSheet
	sh.who = who
	if who then W.AskGear(who.key, who.name) end
	open[sh] = true
	sh.page.figure:Rest(false)
	sh.Fill()
	sh:Open()
	W.After(T.MOTION.sheetUp + 0.05, function() if open[sh] then sh.page.figure:Rest(true) end end)
end

---------------------------------------------------------------------------
-- The Gear tab: for the classes that can't tank it stands where the others have the Tank tab. It shows what a tank sees
---------------------------------------------------------------------------
function UI.build.Gear(body)
	local s = {}
	s.title = T.Text(body, "display", "white", "LEFT", "bold")
	s.title:SetPoint("TOPLEFT", body, "TOPLEFT", PAD, -12)
	s.title:SetText(W.L["Your gear"])
	s.page = buildPage(body)
	s.page:SetPoint("TOPLEFT", body, "TOPLEFT", PAD, -54)
	s.share = T.RowGroup(body, INNER)
	s.share:SetPoint("TOPLEFT", body, "TOPLEFT", PAD, -(54 + PAGE_H + 8))
	s.row = s.share:Row({
		title = W.L["Show it to tanks"], sub = W.L["Only to a tank you book"], right = "switch", on = W.db.shareGear, tip = false,
		onChange = function(on) W.Set("shareGear", on) end,
	})
	s.share:LayoutNow()
	s.page.figure:Rest(true)
	function s.update()
		s.row.switch:SetOn(W.db.shareGear)
		s.page:Fill()
	end
	return s
end

W.Listen("GEAR", function(key)
	for sh in pairs(open) do if key == nil or not sh.who or sh.who.key == key or key == W.myKey then sh.Fill() end end
	UI.Refresh()
end)
W.Listen("SETTINGS", function(key)
	if key ~= "shareGear" and key ~= "theme" then return end
	for sh in pairs(open) do if key == "theme" or not sh.who then sh.Fill() end end
end)
