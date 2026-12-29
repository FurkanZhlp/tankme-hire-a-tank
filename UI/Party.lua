-- TankMe: the Party tab, a tank's war room: the group in formation, the healer's mana, ready check, pull timer, calls,
-- the run's clock and what to watch for. Works in any five-player group. Copyright (C) 2026 Fletch. GPL-3.0-only (see LICENSE).
local _, W = ...
local T, UI = W.Theme, W.UI
local A, Try = T.Animate, T.Try
local K, ui = UI.K, UI.state
local safe, shown = K.safe, K.shown
local SIDE, WIDE = 10, 340
local SLOT_W, SLOT_H, AVATAR = 106, 76, 48
local MANA = { 0.33, 0.62, 0.96 }

-- What a click says in party chat
W.CALLS = {
	{ "Wait for mana", "Wait for mana, then we go on." },
	{ "Skull first", "Skull first, then cross." },
	{ "Big pull", "Big pull coming. Stay behind me, damage when they stand." },
	{ "Behind me", "Stay behind me and let me get a few hits in first." },
}
local NO = {
	alone = "You're not in a group", leader = "Only the group's leader can do that",
	locked = "The game takes no chat in this fight", missing = "The game doesn't offer that here",
}
function UI.Command(what, arg)
	local ok, why
	if what == "ready" then ok, why = W.ReadyCheck()
	elseif what == "pull" then ok, why = W.Pull(arg)
	else ok, why = W.Say(arg) end
	if ok then W.Sound("ping") else UI.Toast(W.L[NO[why] or NO.missing], "warn") end
	return ok
end

local function clock(sec)
	sec = math.max(0, math.floor(sec))
	if sec >= 3600 then return string.format("%d:%02d:%02d", math.floor(sec / 3600), math.floor(sec / 60) % 60, sec % 60) end
	return string.format("%d:%02d", math.floor(sec / 60), sec % 60)
end
local function ask(fn, ...)
	if type(fn) ~= "function" then return nil end
	local ok, v = pcall(fn, ...)
	if ok then return v end
end
-- Health or mana into a bar. The numbers may be secret: the bar takes them, Lua never compares them
local function pour(bar, now, most)
	if type(now) == "nil" or type(most) == "nil" then return end
	pcall(bar.SetMinMaxValues, bar, 0, most)
	pcall(bar.SetValue, bar, now)
end

---------------------------------------------------------------------------
-- One place in the formation
---------------------------------------------------------------------------
local WANTED = { TANK = "Tank wanted", HEALER = "Healer wanted", DAMAGER = "Damage wanted" }
local ROLE_NAME = { TANK = "Tank", HEALER = "Healer", DAMAGER = "Damage" }
local NEED = { HEALER = "a healer", DAMAGER = "damage" }
local function buildSlot(board, home)
	local b = CreateFrame("Button", nil, board)
	b:SetSize(SLOT_W, SLOT_H)
	b.home = home
	b:RegisterForClicks("LeftButtonUp")
	b.hover = T.Rounded(b, { 1, 1, 1, 0 }, 12, "BACKGROUND", 1)
	b.avatar = K.shield(b, AVATAR)
	b.avatar:SetPoint("TOP", b, "TOP", 0, -2)
	b.alarm = T.Tex(b, "pulse", "BORDER")
	b.alarm:SetSize(AVATAR + 26, AVATAR + 26)
	b.alarm:SetPoint("CENTER", b.avatar, "CENTER")
	b.alarm:SetVertexColor(1, 0.25, 0.2, 0.9)
	b.alarm:Hide()
	b.name = T.Text(b, "caption", "white", "CENTER", "bold")
	b.name:SetPoint("TOP", b.avatar, "BOTTOM", 0, -3)
	b.name:SetWidth(SLOT_W - 6)
	T.Fit(b.name)
	b.health = K.gauge(b, 76, 5, "teal")
	b.health:SetPoint("TOP", b.name, "BOTTOM", 0, -3)
	b.state = T.Text(b, "caption", "red", "CENTER", "medium")
	b.state:SetPoint("TOP", b.name, "BOTTOM", 0, 0)
	-- the answer to a ready check
	b.answer = CreateFrame("Frame", nil, b)
	b.answer:SetSize(20, 20)
	b.answer:SetPoint("CENTER", b.avatar, "TOPRIGHT", -5, -7)
	b.answer:SetFrameLevel(b:GetFrameLevel() + 4)
	b.answer.disc = T.Circle(b.answer, 20, "teal", "ARTWORK")
	b.answer.disc:SetPoint("CENTER")
	b.answer.glyph = T.Icon(b.answer, "check", 12, "ink", "OVERLAY")
	b.answer.glyph:SetPoint("CENTER")
	b.answer:Hide()
	safe(b, "OnEnter", function(self) self.hover:SetColor({ 1, 1, 1, 0.05 }) end)
	safe(b, "OnLeave", function(self) self.hover:SetColor({ 1, 1, 1, 0 }) end)
	safe(b, "OnClick", function(self)
		if self.member then W.Sound("click") W.CycleRole(self.member.key)
		elseif self.home == "TANK" then UI.SelectTab("Book")
		else
			local d = W.GroupDungeon() or ui.dungeon
			K.advert(d and W.Lf("LFM %s, need %s.", W.DungeonName(d), W.L[NEED[self.home]]) or W.Lf("LFM, need %s.", W.L[NEED[self.home]]))
		end
	end)
	T.Tip(b, function(self) return self.member and W.ShowName(self.member.name) or W.L[WANTED[self.home]] end, function(self)
		local m = self.member
		if m then return W.Lf("%s, %s.", K.className(m.class), W.L[ROLE_NAME[m.role]]) .. "\n" .. W.L["Click to change what they do: tank, healer or damage."] end
		if self.home == "TANK" then return W.L["Click to book one."] end
		return W.L["Click to write a line for the LookingForGroup channel into your chat box. You press Enter to send it."]
	end)
	function b.Fill(self, m)
		self.member = m
		shown(self.health, m ~= nil)
		if not m then
			self.avatar:Empty(self.home)
			self.name:SetText(W.L[WANTED[self.home]])
			self.name:SetTextColor(T.RGB("offText"))
			self.state:Hide() self.answer:Hide() self.alarm:Hide()
			self:SetAlpha(1)
			return
		end
		local runs = 0
		if m.role == "TANK" then
			local t = m.key == W.myKey and { runs = W.Char().runCount } or W.Tank(m.key) or W.ride and W.ride.key == m.key and W.ride.tank
			runs = t and t.runs or 0
		end
		self.avatar:Set(m.class, runs, m.role)
		self.name:SetText(W.ShowName(m.name))
		self.name:SetTextColor(T.RGB("white"))
		local yes = W.ready[m.key]
		local asked = W.readyAt ~= nil
		shown(self.answer, asked)
		if asked then
			self.answer.disc:SetVertexColor(T.RGB(yes == true and "teal" or yes == false and "red" or "muted"))
			T.SetIcon(self.answer.glyph, yes == true and "check" or yes == false and "close" or "clock")
		end
		self:Pulse()
	end
	-- several times a second: health, who is down, who has a monster on them
	function b.Pulse(self)
		local m = self.member
		if not m then return end
		pour(self.health, ask(UnitHealth, m.unit), ask(UnitHealthMax, m.unit))
		local away = W.Plain(ask(UnitIsConnected, m.unit)) == false
		local dead = W.Plain(ask(UnitIsDeadOrGhost, m.unit)) == true
		local word = away and "Offline" or dead and "Dead" or nil
		shown(self.state, word ~= nil) shown(self.health, word == nil)
		if word then self.state:SetText(W.L[word]) end
		self:SetAlpha(word and 0.55 or 1)
		local threat = W.Num(ask(UnitThreatSituation, m.unit))
		shown(self.alarm, m.role ~= "TANK" and not word and threat ~= nil and threat >= 2)
	end
	return b
end

---------------------------------------------------------------------------
-- The page
---------------------------------------------------------------------------
function UI.build.Party(body)
	local s = {}
	local clip = K.scroller(body)
	clip:SetPoint("TOPLEFT", body, "TOPLEFT", 0, -50)
	clip:SetPoint("BOTTOMRIGHT", body, "BOTTOMRIGHT", 0, 0)
	local c = clip.content
	s.clip = clip
	local title = T.Text(body, "display", "white", "LEFT", "bold")
	title:SetPoint("TOPLEFT", body, "TOPLEFT", K.PAD, -12)
	title:SetText(W.L["Party"])

	-- the run: where, how long, how many died
	local run = T.Card(c, WIDE, 52, { colour = "card", radius = 14, shadow = false })
	run:SetPoint("TOPLEFT", c, "TOPLEFT", SIDE, -2)
	run.icon = T.Icon(run, "summon", 20, "accent", "ARTWORK")
	run.icon:SetPoint("LEFT", run, "LEFT", 14, 0)
	run.name = T.Text(run, "body", "white", "LEFT", "bold")
	run.name:SetPoint("TOPLEFT", run, "TOPLEFT", 46, -9)
	run.name:SetWidth(196)
	T.Fit(run.name)
	run.sub = T.Text(run, "caption", "muted", "LEFT", "regular")
	run.sub:SetPoint("TOPLEFT", run, "TOPLEFT", 46, -29)
	run.sub:SetWidth(280)
	T.Fit(run.sub)
	run.clock = T.Text(run, "title", "white", "RIGHT", "bold")
	run.clock:SetPoint("TOPRIGHT", run, "TOPRIGHT", -14, -6)
	run.deaths = T.Text(run, "caption", "muted", "RIGHT", "medium")
	run.deaths:SetPoint("TOPRIGHT", run, "TOPRIGHT", -14, -32)

	-- the formation: the shield in front, damage behind it, the healer at the back
	local board = CreateFrame("Frame", nil, c)
	board:SetSize(WIDE, 240)
	board:SetPoint("TOPLEFT", run, "BOTTOMLEFT", 0, -8)
	T.FlatCard(board, T.Rounded(board, "card", 16, "BACKGROUND", 0), {})
	board.mark = T.Tex(board, "shield_line", "BORDER")
	board.mark:SetSize(252, 252)
	board.mark:SetPoint("CENTER", board, "CENTER", 0, 0)
	local function tint() board.mark:SetVertexColor(T.RGB("line", 0.55)) end
	tint()
	T.OnTheme(board, tint)
	s.slots = {}
	for i, at in ipairs({ { "TANK", 0, 7 }, { "DAMAGER", -112, 83 }, { "DAMAGER", 0, 83 }, { "DAMAGER", 112, 83 }, { "HEALER", 0, 159 } }) do
		local b = buildSlot(board, at[1])
		b:SetPoint("TOP", board, "TOP", at[2], -at[3])
		s.slots[i] = b
	end

	-- the healer's mana: what a tank looks at before every pull
	local mana = T.Card(c, WIDE, 40, { colour = "card", radius = 12, shadow = false })
	mana:SetPoint("TOPLEFT", board, "BOTTOMLEFT", 0, -8)
	mana.icon = T.Icon(mana, "sign_healer", 16, "white", "ARTWORK")
	mana.icon:SetPoint("LEFT", mana, "LEFT", 14, 0)
	mana.name = T.Text(mana, "sub", "white", "LEFT", "medium")
	mana.name:SetPoint("LEFT", mana, "LEFT", 40, 0)
	mana.bar = K.gauge(mana, 116, 10, MANA)
	mana.bar:SetPoint("RIGHT", mana, "RIGHT", -58, 0)
	mana.word = T.Text(mana, "sub", "white", "RIGHT", "bold")
	mana.word:SetPoint("RIGHT", mana, "RIGHT", -14, 0)
	mana:EnableMouse(true)
	T.Tip(mana, W.L["Healer's mana"], W.L["Look here before you pull."])
	s.mana = mana

	-- a tank who forgot something
	local warn = CreateFrame("Frame", nil, c)
	warn:SetSize(WIDE, 28)
	warn.bg = T.Rounded(warn, "card", 10, "BACKGROUND", 0)
	warn.dot = T.Circle(warn, 8, "amber", "ARTWORK")
	warn.dot:SetPoint("LEFT", warn, "LEFT", 16, 0)
	warn.text = T.Text(warn, "sub", "amber", "LEFT", "medium")
	warn.text:SetPoint("LEFT", warn, "LEFT", 34, 0)
	warn.text:SetWidth(WIDE - 48)
	T.Fit(warn.text)

	-- commands
	local cmd = CreateFrame("Frame", nil, c)
	cmd:SetSize(WIDE, 118)
	local wide, slim, half = 128, 100, (WIDE - 6) / 2
	local function pill(label, style, w, x, y, tip, fn)
		local p = T.Pill(cmd, W.L[label], style, w, 34)
		p:SetPoint("TOPLEFT", cmd, "TOPLEFT", x, -y)
		safe(p, "OnClick", fn)
		T.Tip(p, function(self) return self.label:GetText() end, tip)
		return p
	end
	s.check = pill("Ready check", "primary", wide, 0, 0, W.L["Asks everyone. Their answers show on the board. Only the leader can."], function() UI.Command("ready") end)
	s.pulls = {}
	for i, sec in ipairs({ 5, 10 }) do
		s.pulls[i] = pill("Pull", "dark", slim, wide + 6 + (i - 1) * (slim + 6), 0, W.L["A countdown everyone sees, and the boss mod's own timer when you have one. Click again to stop it."], function()
			UI.Command("pull", W.pullAt and W.pullAt > W.Now() and 0 or sec)
		end)
		s.pulls[i].sec = sec
	end
	for i, call in ipairs(W.CALLS) do
		pill(call[1], "dark", half, ((i - 1) % 2) * (half + 6), 42 + math.floor((i - 1) / 2) * 40, function() return W.Lf("Says in party chat: %s", W.L[call[2]]) end, function()
			UI.Command("say", W.L[call[2]])
		end)
	end

	-- what to watch for
	local head = CreateFrame("Frame", nil, c)
	head:SetSize(WIDE, 44)
	head.title = T.Text(head, "heading", "white", "LEFT", "bold")
	head.title:SetPoint("TOPLEFT", head, "TOPLEFT", 8, 0)
	head.title:SetWidth(210)
	T.Fit(head.title)
	head.sub = T.Text(head, "caption", "muted", "LEFT", "regular")
	head.sub:SetPoint("TOPLEFT", head, "TOPLEFT", 8, -23)
	head.sub:SetText(W.L["From the classic dungeons. Forever may have changed a fight."])
	s.other = T.Pill(head, W.L["Another"], "ghost", 84, 24)
	s.other:SetPoint("TOPRIGHT", head, "TOPRIGHT", 0, 2)
	safe(s.other, "OnClick", function()
		local list = {}
		for _, d in ipairs(W.DUNGEONS) do if W.NotesFor(d.id) then list[#list + 1] = d end end
		UI.DungeonSheet(body, W.L["What to watch for"], list, function(id) s.pick = id UI.RefreshNow() end)
	end)
	T.Tip(s.other, W.L["Another dungeon"], W.L["Read the notes of any dungeon."])
	local notes = T.FlatCard(T.RowGroup(c, WIDE))
	s.notes, s.rows = notes, {}

	-- who stands where: by role first, anyone left over takes a free place
	local function seat(party)
		local at, left = {}, {}
		for _, m in ipairs(party) do
			local put
			for i, b in ipairs(s.slots) do if b.home == m.role and not at[i] then at[i], put = m, true break end end
			if not put then left[#left + 1] = m end
		end
		for _, m in ipairs(left) do
			for _, i in ipairs({ 2, 3, 4, 5, 1 }) do if not at[i] then at[i] = m break end end
		end
		for i, b in ipairs(s.slots) do b:Fill(at[i]) end
	end
	local function myRole() return W.RoleOf(W.myKey, "player") end

	local function manaNow()
		local h = s.healer
		if not h then return end
		local now, most = ask(UnitPower, h.unit, 0), ask(UnitPowerMax, h.unit, 0)
		pour(mana.bar, now, most)
		now, most = W.Num(now), W.Num(most)
		local pct = now and most and most > 0 and math.floor(now / most * 100 + 0.5)
		mana.word:SetText(pct and pct .. "%" or "")
		mana.word:SetTextColor(T.RGB(pct and pct < 35 and "red" or "white"))
	end
	local function pullNow()
		local left = W.pullAt and W.pullAt - W.Now()
		if left and left <= 0 then W.pullAt, left = nil, nil end
		for _, p in ipairs(s.pulls) do
			local label = left and W.Lf("Stop (%d)", math.ceil(left)) or W.Lf("Pull in %d", p.sec)
			if p.said ~= label then
				p.said = label
				p:SetLabel(label)
				p:SetStyle(left and "primary" or "dark")
			end
		end
	end
	local function clockNow()
		local r = W.run
		run.clock:SetText(r and clock(W.Now() - r.start) or "")
	end

	local since = 0
	function s.tick(elapsed)
		since = since + (tonumber(elapsed) or 0)
		if since < 0.2 then return end
		since = 0
		for _, b in ipairs(s.slots) do b:Pulse() end
		manaNow()
		pullNow()
		clockNow()
	end

	function s.update()
		local party = W.Party()
		seat(party)
		s.healer = W.Healer()
		shown(mana.bar, s.healer ~= nil)
		mana.name:SetWidth(s.healer and 118 or WIDE - 56)
		mana.name:SetText(s.healer and W.ShowName(s.healer.name) or W.L["No healer yet. Click a player to set one."])
		mana.name:SetTextColor(T.RGB(s.healer and "white" or "muted"))
		if not s.healer then mana.word:SetText("") end
		-- the run
		local r, d = W.run, W.GroupDungeon()
		run.name:SetText(d and W.DungeonName(d) or r and (W.InstanceName() or W.L["In a dungeon"]) or #party > 1 and W.L["Your group"] or W.L["No group yet"])
		run.name:SetWidth(r and 196 or 280)
		local last = W.lastRun
		run.sub:SetText(r and W.L["The clock runs while you're inside"]
			or last and W.Lf("Last run: %s, %s", K.minutes((last.seen or last.start) - last.start), W.Plural(last.deaths, "%d death", "%d deaths"))
			or W.L["The clock starts when you walk in"])
		run.sub:SetWidth(r and 196 or 280)
		run.deaths:SetText(r and (r.deaths == 0 and W.L["no deaths"] or W.Plural(r.deaths, "%d death", "%d deaths")) or "")
		run.deaths:SetTextColor(T.RGB(r and r.deaths > 0 and "red" or "muted"))
		clockNow() manaNow() pullNow()
		-- the kit
		local y = 2 + 52 + 8 + 240 + 8 + 40 + 8
		local bad = {}
		if myRole() == "TANK" then for _, k in ipairs(W.KitCheck()) do if not k.ok then bad[#bad + 1] = k.text end end end
		shown(warn, #bad > 0)
		if #bad > 0 then
			warn.text:SetText(table.concat(bad, " · "))
			warn:SetPoint("TOPLEFT", c, "TOPLEFT", SIDE, -y)
			y = y + 28 + 8
		end
		cmd:SetPoint("TOPLEFT", c, "TOPLEFT", SIDE, -y)
		y = y + 116 + 20
		-- the notes
		local about = s.pick or d or r and r.dungeon or ui.dungeon or W.db.lastDungeon
		if not about then local fit = W.DungeonsFor(W.PlayerLevel(), 1)[1] about = fit and fit.id or "rfc" end
		if s.about and d ~= s.inside then s.pick = nil about = d or about end -- (a new dungeon: its own notes)
		s.inside, s.about = d, about
		local list = W.NotesFor(about)
		head.title:SetText(K.shortName(about))
		head:SetPoint("TOPLEFT", c, "TOPLEFT", SIDE, -y)
		y = y + 46
		list = list or { { W.L["No notes yet"], W.L["This dungeon is new in WoW Forever."] } }
		for i, n in ipairs(list) do
			local row = s.rows[i] or notes:Row({ title = "", sub = "", tip = false })
			s.rows[i] = row
			row:SetTitle(W.L[n[1]]) row:SetSub(W.L[n[2]]) row:SetShown(true)
		end
		for i = #list + 1, #s.rows do s.rows[i]:SetShown(false) end
		notes:SetPoint("TOPLEFT", c, "TOPLEFT", SIDE, -y)
		clip:Set(y + notes:LayoutNow() + 14)
	end
	s.Notes = function(id) s.pick = id UI.RefreshNow() clip:To(9999) end
	return s
end
function UI.OpenNotes(id)
	UI.SelectTab("Party")
	UI.pages.Party.Notes(id)
end
