-- TankMe: the handset drawn round the window: bezel, status bar, home strip. GPL-3.0-only (see LICENSE).
-- Contains code from Wuber 2.9.31 by Anita Lift (GPL-3.0-only; UI/Phone), changed and extended for TankMe in December 2026.
local _, W = ...
local T, UI = W.Theme, W.UI
local K, ui = UI.K, UI.state
local safe, shown = K.safe, K.shown
local BEZEL, STATUS_H, HOME_H = K.BEZEL, K.STATUS_H, K.HOME_H

local function clock()
	if type(GetGameTime) == "function" then
		local ok, h, m = pcall(GetGameTime)
		h, m = ok and W.Num(h) or nil, ok and W.Num(m) or nil
		if h and m then return string.format("%d:%02d", h, m) end
	end
	return "--:--"
end

function UI.DragFrom(f)
	f:EnableMouse(true)
	f:RegisterForDrag("LeftButton")
	safe(f, "OnDragStart", function() ui.win:StartMoving() ui.moving = true end)
	safe(f, "OnDragStop", function() UI.StopMoving() end)
end

local STATE_WORD = { requesting = "Asking", queued = "In line", accepted = "Accepted", invited = "Invited", ingroup = "Grouped", inside = "In the run" }

function UI.BuildPhone(win)
	local base = win:GetFrameLevel()
	local ph = CreateFrame("Frame", nil, win)
	ph:SetPoint("TOPLEFT", win, "TOPLEFT", -BEZEL, STATUS_H + BEZEL)
	ph:SetPoint("BOTTOMRIGHT", win, "BOTTOMRIGHT", BEZEL, -(HOME_H + BEZEL))
	ph:SetFrameLevel(base + 1)
	ph:EnableMouse(false)
	ui.phone = ph
	win:SetClampRectInsets(-BEZEL, BEZEL, STATUS_H + BEZEL, -(HOME_H + BEZEL))

	win.shadow = T.NineSlice(win, "shadow", 40, 31 / 64, "BACKGROUND", -8, 22, ph)
	win.shadow:SetColor({ 0, 0, 0, 0.75 })
	for _, t in pairs(win.shadow.parts) do
		local p, rel, rp, x, y = t:GetPoint(1)
		if p and rel == ph then t:SetPoint(p, rel, rp, x, (y or 0) + (p:sub(1, 3) == "TOP" and -6 or 6)) end
	end
	win.aura = T.NineSlice(win, "edge", 44, 0.4, "BACKGROUND", -7, 14, ph)
	win.aura:SetColor("accent", 0.22)
	win.slices = K.nine(win, T.MEDIA .. "screen", "BACKGROUND", -4, 504 / 512, 0, 898 / 1024, STATUS_H, -HOME_H)
	-- the sheet carries on under the home strip
	local foot = CreateFrame("Frame", nil, win)
	foot:SetPoint("TOPLEFT", win, "BOTTOMLEFT", 0, 90)
	foot:SetPoint("BOTTOMRIGHT", win, "BOTTOMRIGHT", 0, -HOME_H)
	ph.sheetEnd = T.NineSlice(win, "rounded", 43, 0.25, "BACKGROUND", -3, 0, foot)
	ph.sheetEnd:SetColor("panel")

	local bezel = CreateFrame("Frame", nil, win)
	bezel:SetAllPoints(ph)
	bezel:SetFrameLevel(base + 85)
	bezel:EnableMouse(false)
	ph.bezel = bezel
	ph.ring = T.NineSlice(bezel, "phone", 56, 112 / 256, "ARTWORK", 0)
	ph.ring.parts.M:Hide()
	ph.ring:SetColor({ 1, 1, 1, 1 })
	function ph.paintArt()
		local M = W.FX and W.FX.Motion
		local skinned = M and type(M.PhoneSkin) == "function" and M.PhoneSkin(T.activeTheme) ~= nil
		win.aura:SetShown(not skinned)
		if ph.art then
			if type(ph.art.Refresh) == "function" then pcall(ph.art.Refresh, ph.art) end
		elseif skinned and type(M.AttachPhoneArt) == "function" then
			local ok, art = pcall(M.AttachPhoneArt, win, ph)
			if ok then ph.art = art end
		end
	end
	ph.paintArt()

	local bar = CreateFrame("Frame", nil, win)
	bar:SetPoint("BOTTOMLEFT", win, "TOPLEFT", 0, 0)
	bar:SetPoint("BOTTOMRIGHT", win, "TOPRIGHT", 0, 0)
	bar:SetHeight(STATUS_H)
	bar:SetFrameLevel(base + 86)
	UI.DragFrom(bar)
	local earW, midY = (K.WIN_W - K.ISLAND_W) / 2, -2
	local island = CreateFrame("Button", nil, bar)
	ph.island = island
	island:SetSize(K.ISLAND_W, K.ISLAND_H)
	island:SetPoint("CENTER", bar, "CENTER", 0, midY)
	island.fill = T.PillFill(island, { 0, 0, 0, 1 }, K.ISLAND_H, "ARTWORK", 0)
	island.lens = T.Circle(island, 8, { 0.06, 0.07, 0.08, 1 }, "OVERLAY")
	island.lens:SetPoint("RIGHT", island, "RIGHT", -7, 0)
	island.glint = T.Circle(island, 3, { 0.42, 0.48, 0.55, 0.7 }, "OVERLAY")
	island.glint:SetPoint("CENTER", island.lens, "CENTER", -1, 1)
	island.live = T.Circle(island, 6, "glow", "OVERLAY")
	island.live:SetPoint("LEFT", island, "LEFT", 9, 0)
	island.words = T.Text(island, "caption", "accent", "LEFT", "medium")
	island.words:SetPoint("LEFT", island, "LEFT", 20, 0)
	island.live:Hide()
	UI.DragFrom(island)
	island:RegisterForClicks("LeftButtonUp")
	safe(island, "OnClick", function() if W.RideLive() then UI.SelectTab("Book") UI.Show(UI.WantedScreen()) end end)
	T.Tip(island, W.L["Your run"], W.L["Click to open your booking."], "ANCHOR_BOTTOM")
	island:EnableMouse(false)
	ph.clock = T.Text(bar, "body", "white", "CENTER", "bold")
	ph.clock:SetPoint("CENTER", bar, "LEFT", earW / 2 - 4, midY)

	local right = CreateFrame("Frame", nil, bar)
	right:SetSize(50, 14)
	right:SetPoint("CENTER", bar, "RIGHT", -(earW / 2 - 6), midY)
	ph.signal = CreateFrame("Frame", nil, right)
	ph.signal:SetSize(20, 12)
	ph.signal:SetPoint("LEFT", right, "LEFT", 0, 0)
	ph.signal:EnableMouse(true)
	ph.signal.dim = T.Tex(ph.signal, "signal", "ARTWORK")
	ph.signal.dim:SetAllPoints(ph.signal)
	ph.signal.dim:SetVertexColor(1, 1, 1, 0.28)
	ph.signal.lit = T.Tex(ph.signal, "signal", "OVERLAY")
	ph.signal.lit:SetPoint("TOPLEFT") ph.signal.lit:SetPoint("BOTTOMLEFT")
	T.Tip(ph.signal, W.L["Network"], function()
		if not W.Wire.Online() then return W.L["Joining TankMe's network. This takes a moment after login."] end
		local n = #W.TanksSorted()
		return W.Plural(n, "Connected. %d tank online.", "Connected. %d tanks online.")
	end, "ANCHOR_BOTTOM")
	ph.battery = T.Icon(right, "battery", 26, "white", "ARTWORK")
	ph.battery:SetSize(26, 13)
	ph.battery:SetPoint("LEFT", ph.signal, "RIGHT", 5, 0)
	ph.battery:SetVertexColor(1, 1, 1, 0.5)
	ph.charge = T.Tex(right, "battery_fill", "OVERLAY")
	ph.charge:SetPoint("TOPLEFT", ph.battery, "TOPLEFT") ph.charge:SetPoint("BOTTOMLEFT", ph.battery, "BOTTOMLEFT")
	ph.charge:SetWidth(26 * 0.72)
	ph.charge:SetTexCoord(0, 0.72, 0, 1)
	ph.charge:SetVertexColor(T.RGB("white"))

	local home = CreateFrame("Button", nil, win)
	home:SetSize(150, HOME_H + 4)
	home:SetPoint("TOP", win, "BOTTOM", 0, 2)
	home:SetFrameLevel(base + 86)
	home:RegisterForClicks("LeftButtonUp")
	home.bar = CreateFrame("Frame", nil, home)
	home.bar:SetSize(124, 5)
	home.bar:SetPoint("CENTER", home, "CENTER", 0, -1)
	home.bar.fill = T.PillFill(home.bar, { 1, 1, 1, 0.78 }, 5, "ARTWORK", 0)
	local function rest()
		if T.activeTheme == T.DEFAULT_THEME then return { 1, 1, 1, 0.78 } end
		return "white", 0.55
	end
	safe(home, "OnEnter", function(self) self.bar.fill:SetColor("white", 1) end)
	safe(home, "OnLeave", function(self) self.bar.fill:SetColor(rest()) end)
	T.Press(home, { fill = home.bar.fill })
	safe(home, "OnClick", function() UI.Toggle(false) end)
	T.Tip(home, W.L["Close TankMe"], W.L["Hides the app. Your booking carries on; the minimap button, /tankme or /hiretank opens it again."], "ANCHOR_BOTTOM")
	T.OnTheme(ph, function()
		ph.paintArt()
		ph.signal.dim:SetVertexColor(T.RGB("white", 0.28))
		ph.battery:SetVertexColor(T.RGB("white", 0.5))
		ph.charge:SetVertexColor(T.RGB("white"))
		home.bar.fill:SetColor(rest())
	end)

	local function strip(p1, x1, y1, p2, x2, y2)
		local f = CreateFrame("Frame", nil, win)
		f:SetPoint(p1, ph, p1, x1, y1)
		f:SetPoint(p2, ph, p2, x2, y2)
		f:SetFrameLevel(base + 2)
		UI.DragFrom(f)
	end
	strip("TOPLEFT", 0, 0, "BOTTOMLEFT", BEZEL, 0)
	strip("TOPRIGHT", -BEZEL, 0, "BOTTOMRIGHT", 0, 0)
	strip("BOTTOMLEFT", 0, 0, "BOTTOMRIGHT", 0, BEZEL)
	strip("TOPLEFT", 0, 0, "TOPRIGHT", 0, -BEZEL)

	function ph.Refresh()
		ph.clock:SetText(clock())
		local n = W.Wire.Online() and math.min(4, 1 + #W.TanksSorted()) or 0
		shown(ph.signal.lit, n > 0)
		if n > 0 then
			ph.signal.lit:SetWidth(20 * n / 4)
			ph.signal.lit:SetTexCoord(0, n / 4, 0, 1)
		end
		ph.signal.lit:SetVertexColor(T.RGB("white"))
		local live = W.RideLive()
		local word = live and W.L[STATE_WORD[W.ride.state] or "Asking"] or ""
		island.words:SetText(word)
		shown(island.live, live)
		island:SetWidth(live and math.max(K.ISLAND_W, 20 + (T.FitWidth(nil, word, "caption", "medium") or 50) + 24) or K.ISLAND_W)
		island:EnableMouse(live)
	end
	return ph
end
