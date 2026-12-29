-- TankMe: notes on screen and the minimap button. GPL-3.0-only (see LICENSE).
-- The look follows Wuber 2.9.31 by Anita Lift; rewritten for booking a dungeon tank.
local _, W = ...
local T, UI = W.Theme, W.UI
local A = T.Animate
local K = UI.K
local safe, shown = K.safe, K.shown
local ICON = { info = "bell", warn = "note", bell = "bell", check = "check", coin = "coin", tank = "ride" }
local list, frame, busy = {}, nil, false

local function build()
	local f = T.Card(UIParent, 300, 50, { colour = "card", radius = 18, solid = true })
	f:SetFrameStrata("FULLSCREEN_DIALOG")
	f:SetPoint("TOP", UIParent, "TOP", 0, -90)
	f.disc = T.Circle(f, 30, "accent", "ARTWORK")
	f.disc:SetPoint("LEFT", f, "LEFT", 12, 0)
	f.icon = T.Icon(f, "bell", 16, "ink", "OVERLAY")
	f.icon:SetPoint("CENTER", f.disc, "CENTER")
	f.text = T.Text(f, "body", "white", "LEFT", "medium")
	f.text:SetPoint("LEFT", f, "LEFT", 54, 0)
	f:EnableMouse(true)
	f:Hide()
	safe(f, "OnMouseUp", function(self)
		local fn = self.fn
		self.serial = (self.serial or 0) + 1
		self:Hide()
		busy = false
		if fn then W.Safe("toast", fn) end
	end)
	return f
end
local function nextToast()
	local t = table.remove(list, 1)
	if not t then busy = false return end
	busy = true
	frame = frame or build()
	frame:SetScale(UI.state.win and UI.state.win:GetScale() or 1)
	frame.fn = t.fn
	frame.text:SetText(t.text)
	T.SetIcon(frame.icon, ICON[t.kind] or "bell")
	frame.disc:SetVertexColor(T.RGB(t.kind == "warn" and "amber" or "accent"))
	frame:SetWidth(math.min(460, math.ceil(T.FitWidth(frame.text, t.text) or 200) + 76))
	frame:SetAlpha(1)
	frame:Show()
	A.FadeIn(frame, 0.18)
	frame.serial = (frame.serial or 0) + 1
	local mine = frame.serial
	W.After(3.6, function()
		if frame.serial ~= mine then return end
		A.FadeOut(frame, 0.2, function()
			if frame.serial ~= mine then return end
			frame:Hide()
			nextToast()
		end)
	end)
end
-- important: shown even when the player turned notes off (the answer to their own click)
function UI.Toast(text, kind, fn, quiet)
	if quiet and not W.db.toasts then return end
	for _, t in ipairs(list) do if t.text == text then return end end
	list[#list + 1] = { text = text, kind = kind, fn = fn }
	if not busy then nextToast() end
end

---------------------------------------------------------------------------
-- What is worth a note
---------------------------------------------------------------------------
local function openApp(tab) return function() UI.Toggle(true) UI.SelectTab(tab) end end
W.Listen("RIDE", function(state)
	local r = W.ride
	if not r or not state then return end
	local who = W.ShowName(r.name)
	if state == "accepted" then
		W.Sound("found")
		UI.Toast(W.Lf("%s takes you to %s", who, W.DungeonName(r.dungeon)), "tank", openApp("Book"), true)
	elseif state == "declined" or state == "timeout" then
		W.Sound("close")
		if not UI.IsShown() then UI.Toast(state == "timeout" and W.Lf("%s didn't answer", who) or W.Lf("%s can't tank you", who), "warn", openApp("Book"), true) end
	elseif state == "done" and not UI.IsShown() then
		UI.Toast(W.Lf("How was %s? Click to give stars", who), "check", openApp("Book"), true)
	end
end)
local RING_AGAIN = 30 -- one note in half a minute for each player, however often they ask; a later request gets its note then
local rang = {} -- [key] = when
W.Listen("REQUESTED", function(c)
	UI.FlashMinimap(true)
	local function note()
		if c.state ~= "waiting" then return end
		rang[c.key], c.noted = W.Now(), true
		W.Sound("alert")
		UI.Toast(W.Lf("%s wants a tank for %s", W.ShowName(c.name), W.DungeonName(c.dungeon)), "tank", openApp("Tank"), true)
	end
	local left = rang[c.key] and RING_AGAIN - (W.Now() - rang[c.key]) or 0
	if left > 0 then W.After(left, note) else note() end
end)
W.Listen("CANCELLED", function(c)
	if not c.noted and not c.since then return end -- (the tank never heard of them)
	UI.Toast(W.Lf("%s cancelled", W.ShowName(c.name)), "info", nil, true)
end)
W.Listen("RATED", function(l)
	W.Sound("coin")
	UI.Toast(W.Plural(l.stars, "%2$s gave you %1$d star", "%2$s gave you %1$d stars", W.ShowName(l.name)), "check", openApp("Tank"), true)
end)
W.Listen("WATCHED", function(t, id, chat)
	W.Sound("found")
	if chat then
		UI.Toast(W.Lf("%s offers to tank %s in chat. Click to whisper.", W.ShowName(t.name), W.DungeonName(id)), "bell", function()
			K.whisper(t.name, W.Lf("Hi! Still free to tank %s?", W.DungeonName(id)))
		end, true)
		return
	end
	UI.Toast(W.Lf("%s is open for %s", W.ShowName(t.name), W.DungeonName(id)), "bell", function()
		UI.Toggle(true)
		UI.PickDungeon(id)
		if W.Tank(t.key) and not W.RideLive() then UI.Show("confirm", t.key) end
	end, true)
end)

-- A group asks for a tank in public chat, for a dungeon I tank, while I am free: once in five minutes for each player
local told = {}
W.Listen("HEARD", function(h)
	if h.kind ~= "group" or W.TankState() ~= "open" or not W.Char().dungeons[h.dungeon] then return end
	local t = W.Now()
	if told[h.key] and t - told[h.key] < 300 then return end
	told[h.key] = t
	UI.Toast(W.Lf("%s looks for a tank: %s. Click to whisper.", W.ShowName(h.name), W.DungeonName(h.dungeon)), "tank", function()
		K.whisper(h.name, W.Lf("Hi! I can tank %s (%s %d).", W.DungeonName(h.dungeon), K.className(W.PlayerClass()), W.PlayerLevel()))
	end, true)
end)

---------------------------------------------------------------------------
-- The minimap button
---------------------------------------------------------------------------
local mm
local function place()
	local a = math.rad(W.db.minimapAngle or 205)
	local r = (Minimap:GetWidth() or 140) / 2 + 8
	mm:ClearAllPoints()
	mm:SetPoint("CENTER", Minimap, "CENTER", math.cos(a) * r, math.sin(a) * r)
	shown(mm, not W.db.minimapHidden)
end
local function buildMinimap()
	if not Minimap then return end
	mm = CreateFrame("Button", "TankMeHireMinimapButton", Minimap)
	mm:SetSize(32, 32)
	mm:SetFrameStrata("MEDIUM")
	mm:SetFrameLevel((Minimap:GetFrameLevel() or 1) + 8)
	mm.shadow = T.Circle(mm, 36, { 0, 0, 0, 0.45 }, "BACKGROUND")
	mm.shadow:SetPoint("CENTER")
	mm.face = T.Tex(mm, "crest", "ARTWORK")
	mm.face:SetSize(30, 30)
	mm.face:SetPoint("CENTER")
	mm.ring = T.Tex(mm, "ring", "OVERLAY")
	mm.ring:SetSize(33, 33)
	mm.ring:SetPoint("CENTER")
	mm.ring:SetVertexColor(T.RGB("accent"))
	mm.ring:Hide()
	mm.badge = T.Circle(mm, 9, "gold", "OVERLAY")
	mm.badge:SetPoint("CENTER", mm, "TOPRIGHT", -5, -5)
	mm.badge:Hide()
	mm.pulse = A.Pulse(mm, { size = 58, colour = "magenta", alpha = 0.5, period = 1.8, rings = 2, start = false })
	mm:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	mm:RegisterForDrag("LeftButton")
	safe(mm, "OnEnter", function(self) self.ring:Show() end)
	safe(mm, "OnLeave", function(self) self.ring:Hide() end)
	T.Tip(mm, "TankMe", function()
		local n = #W.TanksSorted()
		return W.Plural(n, "%d tank online", "%d tanks online") .. "\n" .. (W.CanTank() and W.L["Click: open. Right-click: the Tank tab. Drag: move."] or W.L["Click: open. Right-click: your gear. Drag: move."])
	end, "ANCHOR_LEFT")
	safe(mm, "OnClick", function(_, button)
		UI.FlashMinimap(false)
		if button == "RightButton" then UI.Toggle(true) UI.SelectTab("Tank") else UI.Toggle() end
	end)
	safe(mm, "OnDragStart", function(self)
		safe(self, "OnUpdate", function()
			local x, y = GetCursorPosition()
			local s = Minimap:GetEffectiveScale()
			local cx, cy = Minimap:GetCenter()
			W.db.minimapAngle = math.deg(math.atan2(y / s - cy, x / s - cx)) % 360
			place()
		end)
	end)
	safe(mm, "OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)
	place()
end
function UI.FlashMinimap(on)
	if not mm then return end
	shown(mm.badge, on)
	if on and not UI.IsShown() then mm.pulse:Start() else mm.pulse:Stop() end
end
W.OnLogin(function() W.Safe("minimap", buildMinimap) end)
W.Listen("SETTINGS", function(key) if key == "minimapHidden" and mm then place() end end)
