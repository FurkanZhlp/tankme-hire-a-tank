-- TankMe: the window: opening, its two tabs, splash, slash commands. GPL-3.0-only (see LICENSE).
-- Contains code from Wuber 2.9.31 by Anita Lift (GPL-3.0-only; UI/Window, UI/Phone), changed and extended for TankMe in December 2026.
local _, W = ...
local T, UI = W.Theme, W.UI
local A, Try = T.Animate, T.Try
local K, ui = UI.K, UI.state
local safe, shown, clamp = K.safe, K.shown, K.clamp
local HEAD = { bar = 56, btn = 32, gap = 8, edge = 16, glyph = 22, level = 72 }
local ORDER = { "Find", "Tank" }
local GLYPH = { Find = "summon", Tank = "ride" }
local NAMES = { Find = "Find a tank", Tank = "Be the tank" }
local TIPS = { Find = "Who tanks right now. One click asks.", Tank = "One switch puts you on everybody's list, for every dungeon." }
UI.pages, UI.build = {}, {} -- [name] = page table; [name] = builder(body)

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
	local bar = CreateFrame("Frame", nil, win)
	bar:SetPoint("BOTTOMLEFT") bar:SetPoint("BOTTOMRIGHT")
	bar:SetHeight(HEAD.bar)
	bar:SetFrameLevel(win:GetFrameLevel() + 30)
	bar:EnableMouse(true)
	bar.fill = T.Line(bar, "panel", 1, "BACKGROUND")
	bar.fill:SetAllPoints(bar)
	bar.line = T.Line(bar, "line", 1, "BORDER")
	bar.line:SetHeight(1)
	bar.line:SetPoint("TOPLEFT") bar.line:SetPoint("TOPRIGHT")
	ui.tabbar = bar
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
		b.label:SetText(W.L[NAMES[name]])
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
		T.Tip(b, W.L[NAMES[name]], W.L[TIPS[name]], "ANCHOR_TOP")
		ui.tabs[i] = b
	end
	T.OnTheme(bar, paintTabs)
end

function UI.SelectTab(name)
	if not ui.bodies or not ui.bodies[name] then return end
	if ui.settingsOpen then UI.CloseSettings(true) end
	local old = ui.tab
	ui.tab = name
	UI.pages[name] = UI.pages[name] or UI.build[name](ui.bodies[name])
	for n, body in pairs(ui.bodies) do shown(body, n == name) end
	if old ~= name then
		A.FadeIn(ui.bodies[name], 0.15)
		if UI.IsShown() then UI.LookAround() end
	end
	paintTabs()
	UI.HeadPush()
	UI.RefreshNow()
end

-- On a pushed page (its own back button) the gear steps aside
function UI.HeadPush()
	if ui.gear then shown(ui.gear, not ui.settingsOpen) end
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
-- A click on a button leaves the cursor in a text field, and the field saves only without it: so do that before the words count
function UI.SaveTyped() for _, p in pairs(UI.pages) do if p.leave then p.leave() end end end
function UI.RefreshNow()
	ui.dirty, ui.lastRefresh = false, W.Now()
	if not ui.built or not ui.win:IsShown() then return end
	W.Safe("phone", ui.phone.Refresh)
	if ui.settingsOpen then
		W.Safe("settings", UI.UpdateSettings)
	else
		local p = UI.pages[ui.tab]
		if p then W.Safe("tab " .. ui.tab, p.update) end
	end
	local want = W.Waiting() > 0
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
	sp.word:SetText(W.L["Tanks meet players"])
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
	T.Tip(ui.close, W.L["Close"], W.L["Hide TankMe. Everything carries on; type /tankme or /hiretank to open it again."], "ANCHOR_BOTTOM")
	ui.gear = T.RoundButton(top, "gear", HEAD.btn, "card")
	ui.gear:SetPoint("RIGHT", ui.close, "LEFT", -HEAD.gap, 0)
	safe(ui.gear, "OnClick", function() UI.OpenSettings() end)
	T.Tip(ui.gear, W.L["Settings"], W.L["Look, sounds, effects and the window's size."], "ANCHOR_BOTTOM")
	UI.HeadAbove(false)

	ui.bodies = {}
	for _, name in ipairs(ORDER) do
		local body = CreateFrame("Frame", nil, win)
		body:SetPoint("TOPLEFT") body:SetSize(K.WIN_W, K.WIN_H - HEAD.bar)
		body:SetFrameLevel(win:GetFrameLevel() + 3)
		Try(body, "SetClipsChildren", true)
		shown(body, name == ui.tab)
		ui.bodies[name] = body
	end
	buildTabs(win)
	ui.splash = buildSplash(win)
	ui.built = true

	safe(win, "OnShow", function()
		UI.HeadPush()
		paintTabs()
		UI.RefreshNow()
		pcall(T.RefreshText)
		W.After(0.5, function() pcall(T.RefreshText) end)
	end)
	safe(win, "OnHide", function()
		if ui.settingsOpen then UI.CloseSettings(true) end
		UI.StopMoving()
		UI.SaveTyped()
	end)
	safe(win, "OnUpdate", function()
		local gap = W.Now() - (ui.lastRefresh or 0)
		if ui.dirty and gap >= 0.1 or gap >= 1 then UI.RefreshNow() end
	end)
	UI.pages[ui.tab] = UI.build[ui.tab](ui.bodies[ui.tab])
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
	UI.LookAround()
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
-- A player looks for a tank right now (Net/Meet.lua asks around again while they do)
function W.Looking() return UI.IsShown() and ui.tab == "Find" end
W.OnLogin(function()
	W.Every(30, function()
		if W.Looking() then W.Look()
		elseif UI.Waits() and not W.tanking then W.LookQuietly() end
	end)
end)

---------------------------------------------------------------------------
-- What happens elsewhere moves the pages
---------------------------------------------------------------------------
for _, event in ipairs({ "TANKS", "QUEUE", "NETWORK", "OTHERS", "ASK", "ASKEND", "ANSWERED" }) do W.Listen(event, UI.Refresh) end
W.Listen("SETTINGS", function(key) if key == "scale" and ui.win then UI.ApplyScale() UI.PlaceWindow() end UI.Refresh() end)

-- /tankme status: every line in the player's own chat window
function UI.PrintStatus() for _, line in ipairs(W.StatusLines()) do W.Print(line) end end

SLASH_TANKMEHIRE1 = "/tankme"
SLASH_TANKMEHIRE2 = "/hiretank" -- (for when another addon answers to /tankme)
SlashCmdList.TANKMEHIRE = function(text)
	local typed = tostring(text or ""):match("^%s*(.-)%s*$")
	text = typed:lower()
	if text == "" then UI.Toggle()
	elseif text == "tank" then UI.Toggle(true) UI.SelectTab("Tank")
	elseif text == "settings" then UI.Toggle(true) UI.OpenSettings()
	elseif text == "minimap" then W.Set("minimapHidden", not W.db.minimapHidden)
	elseif text == "status" then UI.PrintStatus()
	elseif text == "help" then
		W.Print(W.L["/tankme opens and closes the app. /tankme tank, settings, minimap, status. /tankme and a player's name asks that player directly."])
	else
		UI.Toggle(true)
		UI.SelectTab("Find")
		UI.AskByName(typed)
	end
end
W.OnLogin(function() pcall(T.SetTheme, W.db.theme) end)
