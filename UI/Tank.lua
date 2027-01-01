-- TankMe: the second tab: one switch, a few words, and who wants you. GPL-3.0-only (see LICENSE).
-- The big card's fill comes from Wuber 2.9.31 by Anita Lift (GPL-3.0-only; UI/Driver/Build), changed for TankMe in December 2026.
local _, W = ...
local T, UI = W.Theme, W.UI
local A = T.Animate
local K = UI.K
local safe, shown = K.safe, K.shown
local HERO_H = 84

function UI.TankHello() return W.Lf("Hi! I can tank for you (%s).", UI.Who(W.PlayerClass(), W.PlayerLevel())) end

-- The accent, bright at the left, darker towards the foot
local COL = { TL = 1, L = 1, BL = 1, T = 2, M = 2, B = 2, TR = 3, R = 3, BR = 3 }
local ROWS = { TL = 1, T = 1, TR = 1, L = 2, M = 2, R = 2, BL = 3, B = 3, BR = 3 }
local function ramp(t, orient, c, a1, a2)
	local r, g, b = T.RGB(c)
	local ok = type(CreateColor) == "function" and t.SetGradient
		and pcall(t.SetGradient, t, orient, CreateColor(r, g, b, a1), CreateColor(r, g, b, a2))
	if not ok then t:SetVertexColor(r, g, b, (a1 + a2) / 2) end
end
local function heroFill(frame, w, h, r)
	local f = { violet = T.NineSlice(frame, "rounded", r, 0.25, "BACKGROUND", 1), night = T.NineSlice(frame, "rounded", r, 0.25, "BACKGROUND", 2) }
	local xs, ys = { 0, r / w, 1 - r / w, 1 }, { 0, r / h, 1 - r / h, 1 }
	function f.Paint(self, lit)
		for k, t in pairs(self.violet.parts) do ramp(t, "HORIZONTAL", "cta", lit * (0.95 - 0.78 * xs[COL[k]]), lit * (0.95 - 0.78 * xs[COL[k] + 1])) end
		for k, t in pairs(self.night.parts) do ramp(t, "VERTICAL", "card", 0.6 * ys[ROWS[k] + 1], 0.6 * ys[ROWS[k]]) end
	end
	return f
end
-- { glow, its strength, rim, its strength, how lit the card is }
local LOOK = { open = { "cta", 0.5, "ctaLight", 0.95, 1 }, busy = { "amber", 0.22, "amber", 0.6, 0.75 }, closed = { "cta", 0.16, "ctaLight", 0.35, 0.5 } }

function UI.SwitchTank(on)
	if on == nil then on = not W.tanking end
	UI.SaveTyped() -- (the note goes out with the first sign)
	if on then
		local ok = W.StartTanking()
		if ok then
			W.Sound("open")
			W.Finder.Search() -- (groups without a tank; this is a click)
		end
	else
		W.StopTanking()
		W.Sound("close")
	end
	UI.RefreshNow()
end

local function buildHero(body)
	local w = K.INNER
	local hero = CreateFrame("Button", nil, body)
	hero:SetPoint("TOPLEFT", body, "TOPLEFT", K.PAD, -56)
	hero:SetSize(w, HERO_H)
	hero.glow = T.StateGlow(hero, "accent", 1, 14)
	hero.rim = T.Rounded(hero, "glow", 17, "BACKGROUND", -2, 1.5)
	hero.bg = T.Rounded(hero, "hover", 16, "BACKGROUND", 0)
	hero.fill = heroFill(hero, w, HERO_H, 16)
	hero.guard = T.Tex(hero, "guard", "ARTWORK", 1)
	hero.guard:SetSize(62, 62)
	hero.guard:SetPoint("LEFT", hero, "LEFT", 10, 0)
	hero.title = T.Text(hero, "title", "white", "LEFT", "bold")
	hero.title:SetPoint("TOPLEFT", hero, "TOPLEFT", 82, -17)
	hero.title:SetWidth(w - 82 - 66)
	T.Fit(hero.title)
	hero.sub = T.Text(hero, "sub", "white", "LEFT", "medium")
	hero.sub:SetPoint("TOPLEFT", hero, "TOPLEFT", 82, -46)
	hero.sub:SetWidth(w - 82 - 66)
	T.Fit(hero.sub)
	hero.switch = T.Toggle(hero, false, function() UI.SwitchTank() end)
	hero.switch:SetPoint("RIGHT", hero, "RIGHT", -14, 0)
	hero.switch:SetFrameLevel(hero:GetFrameLevel() + 3)
	hero:RegisterForClicks("LeftButtonUp")
	safe(hero, "OnClick", function() UI.SwitchTank() end)
	T.Tip(hero, W.L["I'm tanking"], W.L["On: every player with TankMe can see and ask you, for any dungeon. Off: you leave their lists. You can close the window, it stays on."])
	T.Press(hero, { paint = function(self) self.bg:SetColor(self.tankmePressed and "line" or "hover") end })
	return hero
end

-- Why a player can't be taken now
local CANT = { notleader = "Only your group's leader can invite", full = "Your group is full.", bothgroups = "You both have a group already." }
-- One player who wants me -> what K.person shows
local function queueRow(c)
	local group = c.size > 1
	local function accept()
		local _, why = W.Accept(c.id)
		if CANT[why] then UI.Toast(W.L[CANT[why]], "warn") end
	end
	local function whisper() K.whisper(c.name, UI.TankHello()) end
	local row = { class = c.class, letter = group and tostring(c.size) or K.initial(W.ShowName(c.name)), name = W.ShowName(c.name, nil, "full"), words = c.note,
		click = whisper, go = accept, no = function() W.Decline(c.id) end, hide = function() UI.HidePlayer(c.key, c.name) end,
		tip = W.L["Click the row to whisper. Right-click to hide this player."] }
	local base = group and W.Lf("Group of %d", c.size) or UI.Who(c.class, c.level)
	if c.state == "accepted" then
		row.line, row.lineColour = group and W.L["Accepted, they invite you"] or W.L["Accepted, invite sent"], "teal"
		row.label, row.style = W.L["Again"], "dark"
	else row.line, row.label = base .. " · " .. W.L["wants you"], W.L["Accept"] end
	return row
end

---------------------------------------------------------------------------
-- The page
---------------------------------------------------------------------------
function UI.build.Tank(body)
	local p = {}
	local title = T.Text(body, "display", "white", "LEFT", "bold")
	title:SetPoint("TOPLEFT", body, "TOPLEFT", K.PAD, -12)
	title:SetText(W.L["Be the tank"])
	if not W.CanTank() then
		p.other = K.notice(body)
		p.other:SetPoint("TOPLEFT", body, "TOPLEFT", K.PAD, -62)
		function p.update()
			p.other:Say(W.L["Warriors, Paladins and Druids"], W.Lf("Those three can tank with TankMe. As a %s you find them on the other page.", K.className(W.PlayerClass())))
			p.other:Show()
		end
		return p
	end
	local hero = buildHero(body)
	p.hero = hero
	p.note = T.Field(body, K.INNER, 36, { max = W.NOTE_MAX, placeholder = W.L["Your note, like: chill runs, EN/DE (optional)"], get = function() return W.Char().note end,
		onCommit = function(text) W.SetNote(text) end })
	p.note:SetPoint("TOPLEFT", body, "TOPLEFT", K.PAD, -(56 + HERO_H + 12))
	T.Tip(p.note.edit, W.L["Your note"], W.L["Players read it under your name. Enter saves it."])
	local top = 56 + HERO_H + 12 + 36 + 10
	p.look = K.lookRow(body, top)
	local list = K.list(body, top + 34)
	p.list = list
	p.mute, p.held, p.nobody, p.tip = K.notice(list.content), K.notice(list.content), K.notice(list.content), K.notice(list.content)

	function p.update()
		local state = W.TankState()
		local l = LOOK[state]
		hero.glow:SetColor(l[1], l[2])
		hero.rim:SetColor(l[3], l[4])
		hero.fill:Paint(l[5])
		if hero.switch.on ~= W.tanking then hero.switch:SetOn(W.tanking, true) end
		local inside = W.InInstance()
		-- (no channel yet, no guild, no group: only a whisper reaches somebody)
		local joining = state == "open" and not W.Wire.Online() and not W.InGroup() and not (type(IsInGuild) == "function" and W.Plain(IsInGuild()) == true)
		hero.title:SetText(state == "closed" and W.L["I'm tanking"] or state == "busy" and (inside and W.L["Busy"] or W.L["In a group"]) or W.L["On the list"])
		hero.sub:SetText(state == "closed" and W.L["Switch on, players find you"] or state == "busy" and (inside and W.L["Until you're outside again"] or W.L["Shown as busy until you're free"])
			or joining and W.L["Joining TankMe's network..."] or W.L["Players can ask you now"])
		p.note:Sync()
		local groups = state ~= "busy" and W.Others("group") or {}
		local waiting = W.Waiting()
		p.look.text:SetText(waiting > 0 and W.Plural(waiting, "%d player wants you", "%d players want you") or W.Finder.Pending() and W.L["Looking around..."]
			or #groups > 0 and W.Plural(#groups, "%d group needs a tank", "%d groups need a tank") or W.L["Nobody waits right now"])
		list.Begin()
		local mute = W.Wire.Mute()
		list.Card(p.mute, mute, mute and p.mute:Say(W.L["This account can't use it"], W.L["The game doesn't deliver hidden addon messages of trial and restricted accounts. You can still whisper players from the lists."], "lock") or 0)
		for _, c in ipairs(W.queue) do list.Person(queueRow(c)) end
		local held = W.tanking and W.Wire.Locked()
		list.Card(p.held, held, held and p.held:Say(W.L["Messages have to wait"], W.L["The game holds addon messages back in here. TankMe sends them as soon as you're out. You can still whisper."], "lock") or 0)
		local none = #W.queue == 0 and state == "open" and not mute and not held
		list.Card(p.nobody, none, none and p.nobody:Say(W.L["You're on the list"], joining and W.L["Still joining the network for everybody. Friends and players you know are told already."]
			or W.L["You can close this window. TankMe rings when a player wants you."], joining and "clock" or "check") or 0)
		if #groups > 0 then
			list.Head(W.L["Groups that need a tank"])
			for i = 1, math.min(12, #groups) do list.Person(UI.OtherRow(groups[i], false, UI.TankHello)) end
		end
		list.Card(p.tip, true, p.tip:Say(W.L["Be found by everyone"], W.L["List yourself as a tank in the game's Group Finder, too. TankMe shows you from there to players on every layer, even to those who don't know you."], "summon"))
		list.Done()
	end
	function p.leave() p.note.edit:ClearFocus() end
	T.OnTheme(hero, function() UI.Refresh() end)
	return p
end
