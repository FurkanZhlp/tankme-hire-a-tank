-- TankMe: notes on screen and the minimap button. GPL-3.0-only (see LICENSE).
-- The look follows Wuber 2.9.31 by Anita Lift; rewritten for meeting a dungeon tank.
local _, W = ...
local T, UI = W.Theme, W.UI
local A = T.Animate
local K = UI.K
local safe, shown = K.safe, K.shown
local ICON = { info = "bell", warn = "note", bell = "bell", check = "check", tank = "ride" }
-- list: the notes that wait, { text, kind, fn, still, shown, chat }; busy: the one on screen
local list, frame, busy = {}, nil, nil
local WIDE = 390
local nextToast

local function build()
	local f = T.Card(UIParent, 300, 50, { colour = "card", radius = 18, solid = true })
	f:SetFrameStrata("FULLSCREEN_DIALOG")
	f:SetPoint("TOP", UIParent, "TOP", 0, -90)
	f.disc = T.Circle(f, 30, "accent", "ARTWORK")
	f.disc:SetPoint("LEFT", f, "LEFT", 12, 0)
	f.icon = T.Icon(f, "bell", 16, "ink", "OVERLAY")
	f.icon:SetPoint("CENTER", f.disc, "CENTER")
	f.text = T.Para(f, "body", "white", WIDE, "medium")
	f.text:SetPoint("LEFT", f, "LEFT", 54, 0)
	f:EnableMouse(true)
	f:Hide()
	safe(f, "OnMouseUp", function(self)
		local fn = self.fn
		self.serial = (self.serial or 0) + 1
		self:Hide()
		if fn then W.Safe("toast", fn) end
		nextToast()
	end)
	return f
end
function nextToast()
	local t
	repeat t = table.remove(list, 1) until not t or not t.still or t.still() -- (not true any more: nobody needs to read it)
	busy = t
	if not t then return end
	if t.shown then t.shown() end
	frame = frame or build()
	frame:SetScale(UI.state.win and UI.state.win:GetScale() or 1)
	frame.fn = t.fn
	T.SetIcon(frame.icon, ICON[t.kind] or "bell")
	frame.disc:SetVertexColor(T.RGB(t.kind == "warn" and "amber" or "accent"))
	local wide = math.min(WIDE, math.ceil(T.FitWidth(frame.text, t.text) or 200) + 6)
	frame.text.paraW = wide
	frame.text:SetWidth(wide)
	frame:SetSize(wide + 70, math.max(50, frame.text:SetPara(t.text) + 24))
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
-- quiet: not shown when the player turned notes off (without it: the answer to their own click)
-- more: { still = a function, false when the note is not true any more; shown = called when it is on screen; chat = true: about
-- somebody in public chat, waits behind all others, and only the newest of them }
function UI.Toast(text, kind, fn, quiet, more)
	if quiet and not W.db.toasts then return end
	if busy and busy.text == text then return end
	for _, t in ipairs(list) do if t.text == text then return end end
	local t = { text = text, kind = kind, fn = fn, still = more and more.still, shown = more and more.shown, chat = more and more.chat }
	local last = list[#list]
	if last and last.chat then
		if t.chat then list[#list] = t else table.insert(list, #list, t) end
	else list[#list + 1] = t end
	if not busy then nextToast() end
end

---------------------------------------------------------------------------
-- What is worth a note
---------------------------------------------------------------------------
local function openApp(tab) return function() UI.Toggle(true) UI.SelectTab(tab) end end
-- Where the page already shows it, no note is needed
local function onPage(tab) return UI.IsShown() and UI.state.tab == tab and not UI.state.settingsOpen end
W.Listen("ASK", function(a, state)
	if state ~= "yes" then return end
	W.Sound("found")
	UI.Toast(W.Lf(a.mine and "%s says yes. Your invite is on its way to them." or "%s says yes and invites you", W.ShowName(a.name)), "tank", openApp("Find"), true)
end)
local ENDS = { no = "%s can't tank for you now", closed = "%s stopped tanking", away = "%s is not online any more", timeout = "%s didn't answer",
	expired = "The invite from %s ran out", unsent = "Your request to %s could not be sent" }
W.Listen("ASKEND", function(a, why)
	local text = why == "expired" and a.mine and "Your invite to %s ran out" or ENDS[why]
	if not text then return end
	W.Sound("close")
	-- (after a "no" the tank's row stays and says so; all others may leave the list in the same moment)
	if why ~= "no" or not onPage("Find") then UI.Toast(W.Lf(text, W.ShowName(a.name)), "warn", openApp("Find"), true) end
end)
local RING_AGAIN = 30 -- one note in half a minute for each player, however often they ask; a later request gets its note then
local rang = {} -- [key] = when
W.Listen("REQUESTED", function(c)
	UI.FlashMinimap(true)
	local function waits()
		for _, q in ipairs(W.queue) do if q == c then return c.state == "waiting" end end
		return false
	end
	local function note()
		if not waits() then return end
		rang[c.key] = W.Now()
		W.Sound("alert")
		local who = W.ShowName(c.name)
		UI.Toast(c.note ~= "" and W.Lf("%s wants you as tank: %s", who, c.note) or W.Lf("%s wants you as tank", who), "tank", openApp("Tank"), true,
			{ still = waits, shown = function() c.noted = true end })
	end
	local left = rang[c.key] and RING_AGAIN - (W.Now() - rang[c.key]) or 0
	if left > 0 then W.After(left, note) else note() end
end)
W.Listen("CANCELLED", function(c, why)
	if not c.noted then return end -- (the tank never heard of them)
	UI.Toast(W.Lf(why == "away" and "%s is not online any more" or "%s doesn't need you any more", W.ShowName(c.name)), "info", nil, true)
end)
-- Nobody waits any more: the dot on the minimap goes
W.Listen("QUEUE", function() if W.Waiting() == 0 then UI.FlashMinimap(false) end end)
W.Listen("VERSION", function(name, older)
	local text = W.Lf(older and "%s has an older TankMe, so you can't see each other. They need %s or newer." or "%s has a newer TankMe than your %s. Update it, or you can't see each other.",
		W.ShowName(name, nil, "full"), older and "0.4.0" or W.VERSION)
	W.Print(text)
	UI.Toast(text, "warn", nil, true)
end)

-- Somebody looked for a tank and found none: the first one who shows up in the next quarter of an hour gets a note
local WAITS = 900
local lookedFor
function UI.LookedInVain() lookedFor = W.Now() end
function UI.Waits() return lookedFor ~= nil and W.Now() - lookedFor <= WAITS end
W.Listen("ASK", function(_, state) if state == "joined" then lookedFor = nil end end) -- (found one)
W.Listen("TANKS", function(key, _, freed)
	local t = freed and W.tanks[key]
	if not t or not lookedFor or W.InMyGroup(key) then return end
	if onPage("Find") or W.tanking or W.GroupSize() >= 5 or not W.IsLeader() then return end -- (sees it, or needs none)
	local late = W.Now() - lookedFor > WAITS
	lookedFor = nil
	if late then return end
	W.Sound("found", true)
	UI.Toast(W.Lf("%s is tanking now. Click to ask.", W.ShowName(t.name)), "bell", openApp("Find"), true)
end)

-- A group asks for a tank in public chat while I am on the list: once in five minutes for each player
local told = {}
W.Listen("HEARD", function(o)
	if o.kind ~= "group" or W.TankState() ~= "open" or onPage("Tank") then return end
	for _, c in ipairs(W.queue) do if c.key == o.key then return end end -- (asked me already)
	local t = W.Now()
	if told[o.key] and t - told[o.key] < 300 then return end
	told[o.key] = t
	UI.Toast(W.Lf("%s looks for a tank in chat. Click to whisper.", W.ShowName(o.name)), "tank", function() K.whisper(o.name, UI.TankHello()) end, true, { chat = true })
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
		return W.Plural(n, "%d tank on the list", "%d tanks on the list") .. "\n" .. W.L["Click: open. Right-click: be the tank. Drag: move."]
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
