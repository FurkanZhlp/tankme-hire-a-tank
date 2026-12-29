-- TankMe: the window: opening, tabs, pages, splash. GPL-3.0-only (see LICENSE).
-- Contains code from Wuber 2.9.31 by Anita Lift (GPL-3.0-only; UI/Window, UI/Phone), changed and extended for TankMe in December 2026.
local _, W = ...
local T, UI = W.Theme, W.UI
local A, Try = T.Animate, T.Try
local K, ui = UI.K, UI.state
local safe, shown, clamp = K.safe, K.shown, K.clamp
local HEAD = { bar = 56, btn = 32, gap = 8, edge = 16, glyph = 22, level = 72 }
local ORDER = { "Book", "Party", "Runs", "Tank" } -- (a class that can't tank has "Gear" in the place of "Tank", see build)
local GLYPH = { Book = "summon", Party = "sign_party", Runs = "clock", Tank = "ride", Gear = "sign_armour" }
local TIPS = {
	Book = "Pick a dungeon and book a tank.", Party = "Your group in formation: ready check, pull timer, calls and what to watch for.", Runs = "Every run you finished with a TankMe tank.",
	Tank = "Tank for others: your price, your dungeons and who wants you.",
	Gear = "What you wear, the way a tank sees it. Warriors, Paladins and Druids can tank with TankMe, they have their own tab here.",
}
UI.pages, UI.build = {}, {} -- [name] = page table; [name] = builder(body) for the Book tab's screens

---------------------------------------------------------------------------
-- Place and size
---------------------------------------------------------------------------
local function wantedScale()
	local screenH = UIParent:GetHeight() or 768
	local fit = (screenH - 20) / (K.WIN_H + K.STATUS_H + K.HOME_H + K.BEZEL * 2)
	local want = tonumber(W.db.scale) or 1
	return clamp(math.min(want, fit), 0.5, 1.6)
end
function UI.ApplyScale()
	if not ui.win then return end
	ui.win:SetScale(wantedScale())
	if T.Resized then W.Safe("resized", T.Resized, ui.win) end
end
function UI.StopMoving()
	if not ui.moving then return end
	ui.moving = false
	ui.win:StopMovingOrSizing()
	local s = ui.win:GetEffectiveScale() / UIParent:GetEffectiveScale()
	local x, y = ui.win:GetCenter()
	local px, py = UIParent:GetCenter()
	if x and px then W.db.pos = { x = x * s - px, y = y * s - py } end
end
function UI.PlaceWindow()
	local p, s = W.db.pos, ui.win:GetScale()
	ui.win:ClearAllPoints()
	if type(p) == "table" and tonumber(p.x) and tonumber(p.y) then
		ui.win:SetPoint("CENTER", UIParent, "CENTER", p.x / s, p.y / s)
	else
		ui.win:SetPoint("RIGHT", UIParent, "RIGHT", -60, 0)
	end
end

---------------------------------------------------------------------------
-- Tabs
---------------------------------------------------------------------------
local function paintTab(b)
	local active = b.tabName == ui.tab
	local c = active and "accent" or ((b.hover or b.tankmePressed) and "white" or "offText")
	b.glyph:SetVertexColor(T.RGB(c))
	b.label:SetTextColor(T.RGB(c))
	T.SetFont(b.label, "caption", active and "bold" or "medium")
	shown(b.mark, active)
end
local function paintTabs() for _, b in ipairs(ui.tabs) do paintTab(b) end end

local function buildTabs(win)
	local clip = CreateFrame("Frame", nil, win)
	clip:SetPoint("BOTTOMLEFT") clip:SetPoint("BOTTOMRIGHT")
	clip:SetHeight(HEAD.bar)
	clip:SetFrameLevel(win:GetFrameLevel() + 30)
	Try(clip, "SetClipsChildren", true)
	local bar = CreateFrame("Frame", nil, clip)
	bar:SetPoint("BOTTOMLEFT") bar:SetPoint("BOTTOMRIGHT")
	bar:SetHeight(HEAD.bar)
	bar:EnableMouse(true)
	bar.fill = T.Line(bar, "panel", 1, "BACKGROUND")
	bar.fill:SetAllPoints(bar)
	bar.line = T.Line(bar, "line", 1, "BORDER")
	bar.line:SetHeight(1)
	bar.line:SetPoint("TOPLEFT") bar.line:SetPoint("TOPRIGHT")
	ui.tabbar, ui.barClip = bar, clip
	local w = K.WIN_W / #ORDER
	for i, name in ipairs(ORDER) do
		local b = CreateFrame("Button", nil, bar)
		b:SetSize(w, HEAD.bar)
		b:SetPoint("BOTTOMLEFT", bar, "BOTTOMLEFT", (i - 1) * w, 0)
		b:RegisterForClicks("LeftButtonUp")
		b.tabName = name
		b.glyph = T.Icon(b, GLYPH[name], HEAD.glyph, "offText", "ARTWORK")
		b.glyph:SetPoint("TOP", b, "TOP", 0, -8)
		b.label = T.Text(b, "caption", "offText", "CENTER", "medium")
		b.label:SetPoint("BOTTOM", b, "BOTTOM", 0, 8)
		b.label:SetText(W.L[name])
		b.mark = T.Line(b, "accent", 1, "ARTWORK")
		b.mark:SetSize(34, 2)
		b.mark:SetPoint("TOP", b, "TOP", 0, 0)
		b.badge = T.Circle(b, 8, "gold", "OVERLAY")
		b.badge:SetPoint("CENTER", b.glyph, "TOPRIGHT", 2, -1)
		b.badge:Hide()
		safe(b, "OnEnter", function(self) self.hover = true end)
		safe(b, "OnLeave", function(self) self.hover = nil end)
		T.Press(b, { paint = paintTab })
		for _, ev in ipairs({ "OnEnter", "OnLeave", "OnMouseDown", "OnMouseUp" }) do b:HookScript(ev, function(self) pcall(paintTab, self) end) end
		safe(b, "OnClick", function(self) UI.SelectTab(self.tabName) end)
		T.Tip(b, W.L[name], W.L[TIPS[name]], "ANCHOR_TOP")
		ui.tabs[i] = b
	end
	T.OnTheme(bar, paintTabs)
end

-- The bar is away while a run is the page on screen, and the page has its room then
local function syncBar(still)
	local hide = ui.tab == "Book" and ui.screen == "found" and not ui.settingsOpen
	ui.bodies.Book:SetHeight(K.WIN_H - (hide and 0 or HEAD.bar))
	ui.phone.sheetEnd:SetShown(ui.tab == "Book" and (ui.screen == "home" or ui.screen == "confirm") and not ui.settingsOpen)
	if ui.barHidden == hide and not still then return end
	ui.barHidden = hide
	local bar = ui.tabbar
	local function at(p)
		ui.barP = p
		local y = T.ReduceMotion() and 0 or -HEAD.bar * p
		bar:ClearAllPoints()
		bar:SetPoint("BOTTOMLEFT", ui.barClip, "BOTTOMLEFT", 0, y)
		bar:SetPoint("BOTTOMRIGHT", ui.barClip, "BOTTOMRIGHT", 0, y)
		bar:SetAlpha(1 - p)
	end
	local from, to = ui.barP or 0, hide and 1 or 0
	if still or from == to or not ui.win:IsVisible() then
		T.GlideStop(bar)
		at(to)
		shown(bar, not hide)
	else
		bar:Show()
		T.Glide(bar, 0.22, function(_, k) at(from + (to - from) * k) end, function() if ui.barHidden then bar:Hide() end end, "OUT")
	end
end

function UI.SelectTab(name)
	if name == "Tank" and ui.bodies and not ui.bodies.Tank then name = "Gear" end
	if not ui.bodies or not ui.bodies[name] then return end
	if ui.settingsOpen then UI.CloseSettings(true) end
	local old = ui.tab
	ui.tab = name
	if name ~= "Book" and not UI.pages[name] then UI.pages[name] = UI.build[name](ui.bodies[name]) end
	for n, body in pairs(ui.bodies) do shown(body, n == name) end
	if old ~= name then A.FadeIn(ui.bodies[name], 0.15) end
	paintTabs()
	UI.HeadPush()
	UI.RefreshNow()
end

---------------------------------------------------------------------------
-- The Book tab's screens
---------------------------------------------------------------------------
local DEPTH = { home = 1, confirm = 2, finding = 3, found = 4, done = 5, sorry = 5 }
local function screen(name)
	local s = ui.screens[name]
	if not s then
		s = UI.build[name](ui.bodies.Book)
		ui.screens[name] = s
		s.frame:Hide()
	end
	return s
end
UI.Screen = screen

function UI.WantedScreen()
	local r = W.ride
	if not r then return ui.confirmKey and "confirm" or "home" end
	local st = r.state
	if st == "requesting" or st == "queued" then return "finding" end
	if W.RideLive() then return "found" end
	if st == "done" then return "done" end
	return "sorry"
end

function UI.Show(name, arg, instant)
	if not ui.built then UI.Toggle(true) end
	if name == "confirm" then ui.confirmKey = arg or ui.confirmKey elseif name == "home" then ui.confirmKey = nil end
	ui.peek = name == "home" and W.ride ~= nil
	local new = screen(name)
	local oldName = ui.screen
	local old = ui.screens[oldName]
	ui.screen = name
	if ui.tab ~= "Book" then UI.SelectTab("Book") end
	if new.update then W.Safe("screen " .. name, new.update) end
	if old == new or not old then
		new.frame:Show()
		if old ~= new and new.enter then W.Safe("enter", new.enter) end
	else
		if old.leave then W.Safe("leave", old.leave) end
		A.StopPage()
		for n, s in pairs(ui.screens) do if s ~= new and s ~= old then s.frame:Hide() end end
		if instant or not ui.win:IsVisible() or T.FxLevel() == "off" then
			old.frame:Hide()
			new.frame:Show()
		elseif DEPTH[name] < DEPTH[oldName] then
			A.PopPage(old.frame, new.frame, { clip = ui.bodies.Book, width = K.WIN_W })
		else
			A.Push(new.frame, old.frame, { clip = ui.bodies.Book, width = K.WIN_W })
		end
		if new.enter then W.Safe("enter", new.enter) end
	end

	UI.HeadPush()
	syncBar()
end
-- A finished booking put away
function UI.Dismiss()
	ui.confirmKey = nil
	W.DismissRide()
	UI.Show("home")
end

-- On a pushed page (its own back button) the gear steps aside
function UI.HeadPush()
	if not ui.gear then return end
	syncBar()
	local pushed = ui.settingsOpen or (ui.tab == "Book" and (ui.screen == "confirm" or ui.screen == "found"))
	shown(ui.gear, not pushed)
end
-- A sheet with a dim over the page keeps the round buttons above it
function UI.HeadAbove(on)
	if not ui.close then return end
	local lvl = ui.win:GetFrameLevel() + HEAD.level + (on and 2 or 0)
	ui.close:SetFrameLevel(lvl)
	ui.gear:SetFrameLevel(lvl)
end

---------------------------------------------------------------------------
-- Drawing again
---------------------------------------------------------------------------
function UI.Refresh() ui.dirty = true end
function UI.RefreshNow()
	ui.dirty, ui.lastRefresh = false, W.Now()
	if not ui.built or not ui.win:IsShown() then return end
	W.Safe("phone", ui.phone.Refresh)
	if ui.settingsOpen then
		W.Safe("settings", UI.UpdateSettings)
	elseif ui.tab == "Book" then
		if ui.screen == "confirm" and not W.Tank(ui.confirmKey) then UI.Show("home") end
		local s = screen(ui.screen)
		if s.update then W.Safe("screen " .. ui.screen, s.update) end
	else
		local p = UI.pages[ui.tab]
		if p and p.update then W.Safe("tab " .. ui.tab, p.update) end
	end
	local want = W.QueueCount("waiting") > 0
	for _, b in ipairs(ui.tabs) do if b.tabName == "Tank" then shown(b.badge, want and ui.tab ~= "Tank") end end
end

---------------------------------------------------------------------------
-- Building
---------------------------------------------------------------------------
local function buildSplash(win)
	local sp = CreateFrame("Frame", nil, win)
	sp:SetAllPoints(win)
	sp:SetFrameLevel(win:GetFrameLevel() + 80) -- (over a sheet and all that stands on it, under the phone's rim)
	sp:EnableMouse(true)
	K.nine(sp, T.MEDIA .. "winbg", "BACKGROUND", 0, 504 / 512, 0, 840 / 1024, 0, 0)
	sp.badge = T.Tex(sp, "badge", "ARTWORK")
	sp.badge:SetSize(250, 250)
	sp.badge:SetPoint("CENTER", sp, "CENTER", 0, 30)
	sp.word = T.Text(sp, "body", "muted", "CENTER", "medium")
	sp.word:SetPoint("TOP", sp.badge, "BOTTOM", 0, -22)
	sp.word:SetText(W.L["Tanks, on demand"])
	sp:Hide()
	return sp
end

local function build()
	if ui.built then return ui.win end
	local win = CreateFrame("Frame", "TankMeHireFrame", UIParent)
	ui.win = win
	T.scaleHost = win
	win:SetSize(K.WIN_W, K.WIN_H)
	win:SetFrameStrata("HIGH")
	Try(win, "SetToplevel", true)
	win:SetClampedToScreen(true)
	win:SetMovable(true)
	win:EnableMouse(true)
	win:Hide()
	if type(UISpecialFrames) == "table" then table.insert(UISpecialFrames, "TankMeHireFrame") end
	win:SetScale(wantedScale())
	UI.PlaceWindow()
	UI.BuildPhone(win)

	local top = CreateFrame("Frame", nil, win)
	top:SetPoint("TOPLEFT") top:SetPoint("TOPRIGHT")
	top:SetHeight(UI.HEAD_H)
	top:SetFrameLevel(win:GetFrameLevel() + 3)
	UI.DragFrom(top)
	ui.close = T.RoundButton(top, "close", HEAD.btn, "card")
	ui.close:SetPoint("RIGHT", top, "RIGHT", -HEAD.edge, 0)
	safe(ui.close, "OnClick", function() UI.Toggle(false) end)
	T.Tip(ui.close, W.L["Close"], W.L["Hide TankMe. Your booking carries on; type /tankme or /hiretank to open it again."], "ANCHOR_BOTTOM")
	ui.gear = T.RoundButton(top, "gear", HEAD.btn, "card")
	ui.gear:SetPoint("RIGHT", ui.close, "LEFT", -HEAD.gap, 0)
	safe(ui.gear, "OnClick", function() UI.OpenSettings() end)
	T.Tip(ui.gear, W.L["Settings"], W.L["Look, sounds, effects and the window's size."], "ANCHOR_BOTTOM")
	UI.HeadAbove(false)

	ui.bodies = {}
	if not W.CanTank() then ORDER[4] = "Gear" end
	for _, name in ipairs(ORDER) do
		local body = CreateFrame("Frame", nil, win)
		body:SetPoint("TOPLEFT") body:SetSize(K.WIN_W, K.WIN_H - HEAD.bar)
		body:SetFrameLevel(win:GetFrameLevel() + 3)
		Try(body, "SetClipsChildren", true)
		shown(body, name == "Book")
		ui.bodies[name] = body
	end
	buildTabs(win)
	ui.splash = buildSplash(win)
	ui.built = true

	safe(win, "OnShow", function()
		UI.HeadPush()
		syncBar(true)
		paintTabs()
		UI.RefreshNow()
		pcall(T.RefreshText)
		W.After(0.5, function() pcall(T.RefreshText) end)
	end)
	safe(win, "OnHide", function()
		A.StopPage()
		if ui.settingsOpen then UI.CloseSettings(true) end
		UI.StopMoving()
		local home = ui.screens.home
		if home then home.search.edit:ClearFocus() end
	end)
	safe(win, "OnUpdate", function(_, elapsed)
		local t = W.Now()
		local s = ui.tab == "Book" and ui.screens[ui.screen]
		if s and s.frame:IsShown() and s.tick then s.tick(elapsed) end
		local p = ui.tab ~= "Book" and not ui.settingsOpen and UI.pages[ui.tab]
		if p and p.tick then p.tick(elapsed) end
		local gap = t - (ui.lastRefresh or 0)
		if (ui.dirty and gap >= 0.1) or gap >= ((W.RideLive() or ui.tab == "Tank" or ui.tab == "Party") and 1 or 10) then UI.RefreshNow() end
	end)
	ui.screen = "home"
	screen("home").frame:Show()
	return win
end
UI.Build = build

function UI.Toggle(on)
	local win = build()
	if on == nil then on = not win:IsShown() end
	if not on then
		if win:IsShown() then
			W.Sound("close")
			A.FadeOut(win, 0.12, function() win:Hide() win:SetAlpha(1) end)
		end
		return
	end
	if win:IsShown() then return end
	win:SetAlpha(1)
	win:Show()
	W.Sound("open")
	local want = UI.WantedScreen()
	if want ~= ui.screen then UI.Show(want, nil, true) end
	W.AskTanks()
	if not ui.opened then
		ui.opened = true
		if T.FxLevel() ~= "off" then
			ui.splash:Show()
			A.Pop(ui.splash.badge, 0.4)
			W.After(1.2, function() A.FadeOut(ui.splash, 0.25, function() ui.splash:Hide() end) end)
		end
	else
		A.FadeIn(win, 0.12)
	end
end
function UI.IsShown() return ui.win ~= nil and ui.win:IsShown() end

---------------------------------------------------------------------------
-- What happens elsewhere moves the pages
---------------------------------------------------------------------------
W.Listen("TANKS", UI.Refresh)
W.Listen("QUEUE", UI.Refresh)
W.Listen("NETWORK", UI.Refresh)
W.Listen("PARTY", UI.Refresh)
W.Listen("HEARD", UI.Refresh)
W.Listen("RIDE", function(state)
	UI.Refresh()
	if ui.built and state then
		local want = UI.WantedScreen()
		if want ~= ui.screen and not (ui.peek and W.RideLive() and want == "found" and state ~= "accepted") then
			ui.peek = nil
			UI.Show(want, nil, not ui.win:IsVisible())
		end
	end
end)
W.Listen("SETTINGS", function(key) if key == "scale" and ui.win then UI.ApplyScale() UI.PlaceWindow() end UI.Refresh() end)

SLASH_TANKMEHIRE1 = "/tankme"
SLASH_TANKMEHIRE2 = "/hiretank" -- (for when another addon answers to /tankme)
SlashCmdList.TANKMEHIRE = function(text)
	text = tostring(text or ""):lower():match("^%s*(.-)%s*$")
	if text == "tank" or text == "gear" then
		UI.Toggle(true)
		UI.SelectTab("Tank")
		if W.CanTank() then
			for _, sh in pairs(UI.pages.Tank.sheets) do sh:Close(true) end -- (one sheet at a time)
			local gear = ui.bodies.Tank.gearSheet
			if text == "gear" then UI.ShowGear(ui.bodies.Tank) elseif gear then gear:Close(true) end
		elseif text == "tank" then
			UI.Toast(W.L["Only Warriors, Paladins and Druids can tank"], "info")
		end
	elseif text == "party" then UI.Toggle(true) UI.SelectTab("Party")
	elseif text == "ready" then UI.Command("ready")
	elseif text:match("^pull%s*%d*$") then UI.Command("pull", tonumber(text:match("%d+")) or 5)
	elseif text == "settings" then UI.Toggle(true) UI.OpenSettings()
	elseif text == "minimap" then W.Set("minimapHidden", not W.db.minimapHidden)
	elseif text == "" then UI.Toggle()
	else
		UI.Toggle(true)
		UI.SelectTab("Book")
		UI.SetSearch(text)
	end
end
W.OnLogin(function() pcall(T.SetTheme, W.db.theme) end)
