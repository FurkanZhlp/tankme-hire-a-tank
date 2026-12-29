-- TankMe: a booking's pages: confirm, finding, the run, done, sorry. GPL-3.0-only (see LICENSE).
-- Contains code from Wuber 2.9.31 by Anita Lift (GPL-3.0-only; UI/Rider/Done, UI/Rider/Confirm, UI/Rider/Ride), changed and extended for TankMe in December 2026.
local _, W = ...
local T, UI = W.Theme, W.UI
local A, Try = T.Animate, T.Try
local K, ui = UI.K, UI.state
local safe, shown, money = K.safe, K.shown, K.money
local PAD, INNER = K.PAD, K.INNER

local function page(body)
	local s = { frame = CreateFrame("Frame", nil, body) }
	s.frame:SetAllPoints(body)
	return s, s.frame
end
local function here()
	local _, _, _, name = UI.PlayerSpot()
	return name or W.L["Here"]
end
local WHY = {
	gone = "This tank is offline", paused = "This tank has paused for now", busy = "You have a booking already",
	notleader = "Only your group's leader can book a tank", together = "You are in a group with this tank already",
	full = "Your group is full", nodungeon = "Pick a dungeon first",
	nohealer = "Their healer's place is taken: come as damage?", nodps = "Only the healer's place is left: can you heal?",
}

-- A list to pick a dungeon from, on a sheet over a page. tank: shows what they ask for each
function UI.DungeonSheet(host, title, list, onPick, tank)
	local sh = host.dungeonSheet
	if not sh then
		sh = T.Sheet(host, 420, title, { head = UI.HEAD_H })
		host.dungeonSheet = sh
		sh.clip = K.scroller(sh.body, "panel")
		sh.clip:SetAllPoints(sh.body)
		sh.group = T.RowGroup(sh.clip.content, INNER)
		sh.group:SetPoint("TOPLEFT", sh.clip.content, "TOPLEFT", PAD, -4)
		sh.rows = {}
	end
	sh:SetTitle(title)
	for i, d in ipairs(list) do
		local r = sh.rows[i]
		if not r then
			r = sh.group:Row({ title = "", sub = "", icon = "summon", right = tank and "price" or "chevron", value = "", tip = false, onClick = function(self)
				sh:Close()
				sh.pick(self.dungeon)
			end })
			sh.rows[i] = r
		end
		r.dungeon = d.id
		r:SetTitle(tank and K.shortName(d.id) or d.name)
		if tank then r:SetValue(money(W.PriceOf(tank, d.id))) end
		r:SetSub((W.DungeonLevels(d.id) and W.Lf("Level %s", W.DungeonLevels(d.id)) .. " · " or "") .. d.zone)
		r:SetShown(true)
	end
	for i = #list + 1, #sh.rows do sh.rows[i]:SetShown(false) end
	sh.pick = onPick
	sh:Open()
	sh.clip:Set(sh.group:LayoutNow() + 18)
	sh.clip:To(0)
end

---------------------------------------------------------------------------
-- Confirm
---------------------------------------------------------------------------
function UI.build.confirm(body)
	local s, f = page(body)
	s.map = UI.MapPanel(f, 146, 132)
	s.map.zone:Hide()
	UI.DestPin(s.map)
	local top = CreateFrame("Frame", nil, f)
	top:SetAllPoints(f)
	top:SetFrameLevel(s.map:GetFrameLevel() + 12)
	s.back = T.RoundButton(top, "back", 36, "card")
	s.back:SetPoint("TOPLEFT", f, "TOPLEFT", 16, -14)
	safe(s.back, "OnClick", function() UI.Show("home") end)
	T.Tip(s.back, W.L["Back"], W.L["Back to the list of tanks."])
	local card = T.Card(top, nil, nil, { colour = "panel", radius = 18, solid = true })
	card:SetPoint("TOPLEFT", f, "TOPLEFT", 0, -118)
	card:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", 0, 0)
	s.card = card
	K.glassBed("confirm_sheet", card)
	local grab = CreateFrame("Frame", nil, card)
	grab:SetSize(36, 5)
	grab:SetPoint("TOP", card, "TOP", 0, -9)
	T.PillFill(grab, "raised", 5, "ARTWORK")
	s.headline = T.Text(card, "title", "white", "LEFT", "bold")
	s.headline:SetPoint("TOPLEFT", card, "TOPLEFT", PAD, -24)
	s.headline:SetWidth(INNER - 92)
	T.FitOrWrap(s.headline)
	s.price = T.Text(card, "display", "gold", "RIGHT", "bold")
	s.price:SetPoint("TOPRIGHT", card, "TOPRIGHT", -PAD, -20)
	s.levels = T.Tag(card, "", { fill = "raised", text = "white", h = 26, size = "sub", pad = 12 })
	s.levels:SetPoint("TOPLEFT", card, "TOPLEFT", PAD, -58)
	s.change = T.Pill(card, W.L["Change dungeon"], "dark", 130, 26)
	safe(s.change, "OnClick", function()
		local t = W.Tank(ui.confirmKey)
		if not t then return end
		local list = {}
		for _, d in ipairs(W.DUNGEONS) do if t.dungeons[d.id] then list[#list + 1] = d end end
		UI.DungeonSheet(body, W.Lf("Where %s tanks", W.ShowName(t.name)), list, function(id) UI.PickDungeon(id) end, t)
	end)
	s.route = K.route(top, INNER)
	s.route:SetPoint("BOTTOMLEFT", card, "TOPLEFT", PAD, 8)

	local row = T.Card(card, INNER, 126, { colour = "card", radius = 16, shadow = false })
	row:SetPoint("TOPLEFT", card, "TOPLEFT", PAD, -94)
	s.avatar = K.shield(row, 52)
	s.avatar:SetPoint("TOPLEFT", row, "TOPLEFT", 12, -8)
	s.name = T.Text(row, "body", "white", "LEFT", "bold")
	s.name:SetPoint("TOPLEFT", row, "TOPLEFT", 74, -11)
	s.name:SetWidth(INNER - 74 - 68)
	s.about = T.Text(row, "caption", "muted", "LEFT", "regular")
	s.about:SetPoint("TOPLEFT", row, "TOPLEFT", 74, -32)
	s.about:SetWidth(INNER - 74 - 68)
	T.FitOrWrap(s.about)
	s.note = T.Text(row, "caption", "muted", "LEFT", "regular")
	s.note:SetPoint("TOPLEFT", row, "TOPLEFT", 74, -50)
	s.note:SetWidth(INNER - 74 - 14)
	T.Fit(s.note)
	s.heart = K.heart(row, 18)
	s.heart:SetPoint("TOPRIGHT", row, "TOPRIGHT", -26, -11)
	s.heart.word = T.Text(s.heart, "caption", "muted", "CENTER", "regular")
	s.heart.word:SetPoint("TOP", s.heart, "BOTTOM", 0, -2)
	s.heart.word:SetText(W.L["Favourite"])
	-- how tough they are, how they pull, what they keep for themselves
	s.tough = K.tough(row, INNER - 24, 46, function()
		local t = W.Tank(ui.confirmKey)
		if t then UI.ShowGear(body, t) end
	end)
	s.tough:SetPoint("TOPLEFT", row, "TOPLEFT", 12, -68)
	s.tags = {}
	for i = 1, 4 do s.tags[i] = T.Tag(card, "", { h = 22, size = "caption", pad = 9, fill = "raised", text = "white" }) end
	local pay = CreateFrame("Frame", nil, card)
	pay:SetSize(INNER, 32)
	pay:SetPoint("TOPLEFT", card, "TOPLEFT", PAD, -254)
	pay.bg = T.Rounded(pay, "hover", 12, "BACKGROUND", 0)
	pay.icon = T.Icon(pay, "coin", 16, "muted", "ARTWORK")
	pay.icon:SetPoint("LEFT", pay, "LEFT", 16, 0)
	s.pay = T.Text(pay, "sub", "white", "LEFT", "medium")
	s.pay:SetPoint("LEFT", pay, "LEFT", 44, 0)
	s.pay:SetWidth(INNER - 56)
	T.FitOrWrap(s.pay)
	pay:EnableMouse(true)
	T.Tip(pay, W.L["How you pay"], W.L["Nothing now. After the run you open a trade with the tank and type the gold yourself."])
	s.role = T.Segmented(card, { { value = "DAMAGER", label = W.L["I do damage"] }, { value = "HEALER", label = W.L["I heal"] } },
		W.db.role, function(v) W.db.role = v UI.Refresh() end, INNER, 32)
	s.role:SetPoint("TOPLEFT", card, "TOPLEFT", PAD, -294)
	s.mine = T.Segmented(card, { { value = 1, label = W.L["We have a healer"] }, { value = 0, label = W.L["We need a healer"] } },
		W.db.groupHealer and 1 or 0, function(v) W.db.groupHealer = v == 1 end, INNER, 32)
	s.mine:SetPoint("TOPLEFT", card, "TOPLEFT", PAD, -294)
	s.hint = T.Text(card, "sub", "muted", "CENTER", "regular")
	s.hint:SetPoint("TOPLEFT", card, "TOPLEFT", PAD, -334)
	s.hint:SetWidth(INNER)
	T.FitOrWrap(s.hint)
	s.request = T.MainButton(card, W.L["Request tank"])
	safe(s.request, "OnClick", function()
		if not s.dungeon then s.change:GetScript("OnClick")(s.change) return end
		local ok, why = W.Request(ui.confirmKey, s.dungeon, W.db.role)
		if ok then W.Sound("ping") else UI.Toast(W.L[WHY[why] or "Couldn't send the request"], "warn") end
	end)
	T.Tip(s.request, W.L["Request tank"], W.L["Asks this tank to take you. Nothing to pay until the run is over."], "ANCHOR_TOP")

	function s.update()
		local t = W.Tank(ui.confirmKey)
		if not t then return end
		local d
		local only, count = nil, 0
		for id in pairs(t.dungeons) do only, count = id, count + 1 end
		if count == 1 then d = only end
		if ui.dungeon and t.dungeons[ui.dungeon] then d = ui.dungeon end
		s.dungeon = d
		-- the price gives way until the name beside it fits on one line
		local head, price, room = d and K.shortName(d) or W.L["Which dungeon?"], K.price(t, d), nil
		for _, size in ipairs({ "display", "title", "heading" }) do
			T.SetFont(s.price, size, "bold")
			room = INNER - 12 - math.ceil(T.FitWidth(nil, price, size, "bold"))
			if T.FitWidth(nil, head, "heading", "bold") <= room then break end
		end
		s.price:SetText(price)
		s.headline:SetWidth(room)
		s.headline:SetText(head)
		s.levels:SetTag(d and (W.DungeonLevels(d) and W.Lf("Level %s", W.DungeonLevels(d)) or W.Dungeon(d).zone) or W.Plural(count, "%d dungeon", "%d dungeons"))
		shown(s.change, count > 1)
		s.change:SetLabel(d and W.L["Change dungeon"] or W.L["Pick a dungeon"])
		s.change:ClearAllPoints()
		s.change:SetPoint("LEFT", s.levels, "RIGHT", 8, 0)
		local map = d or only
		UI.UpdateStrip(s.map, map, K.WIN_W / 2 + 40, 62)
		shown(s.route, d ~= nil)
		if d then s.route:Set(here(), W.DungeonName(d)) end
		s.name:SetText(W.ShowName(t.name))
		s.avatar:Set(t.class, t.runs)
		s.about:SetText(W.Lf("%s %d", K.className(t.class), t.level) .. " · " .. (t.rating > 0 and W.Lf("%s stars", string.format("%.1f", t.rating)) or W.L["New tank"]))
		s.note:SetText(W.Lf("%s, %s", W.L[W.Rank(t.runs).name], W.Plural(t.runs, "%d run", "%d runs")) .. (t.note ~= "" and " · " .. t.note or ""))
		s.tough:Set(t.hp, t.armour, t.defence, t.gear)
		local tags = {}
		if t.style then tags[1] = { W.L[W.STYLES[t.style].long], "accent" } end
		if t.reserve ~= "" then tags[#tags + 1] = { W.Lf("Keeps %s", t.reserve), "gold" } end
		for _, tr in ipairs(W.TRAITS) do if t.traits[tr.key] then tags[#tags + 1] = { W.L[tr.tag], "white" } end end
		local x = 0
		for i, tag in ipairs(s.tags) do
			local w
			if tags[i] then
				tag:SetTag(tags[i][1], "raised", tags[i][2])
				w = tag:GetWidth()
			end
			local fits = w and x + w <= INNER
			shown(tag, fits)
			if fits then
				tag:SetPoint("TOPLEFT", card, "TOPLEFT", PAD + x, -226)
				x = x + w + 6
			end
		end
		s.heart:Set(t.key, t.name)
		local price = W.PriceOf(t, d)
		s.pay:SetText(not d and t.low ~= t.high and W.L["The price depends on the dungeon"]
			or price > 0 and W.Lf("Pay %s in a trade when the run is over", money(price)) or W.L["This tank asks for nothing"])
		local why = W.WhyNot(t)
		local group = W.InGroup() and W.GroupSize() > 1
		shown(s.role, not group) shown(s.mine, group)
		s.hint:SetText(why and W.L[WHY[why]] or t.state == "busy" and W.Lf("In a run now: you'd be number %d in line", t.queue + 1)
			or group and W.Lf("Your group of %d gets a tank: you invite them", W.GroupSize()) or W.L["The tank invites you to their group"])
		s.hint:SetTextColor(T.RGB(why and "red" or "muted"))
		s.request:SetLabel(not d and W.L["Pick a dungeon"] or t.state == "busy" and W.L["Get in line"] or W.L["Request tank"])
		s.request:SetActive(why == nil)
	end
	return s
end

---------------------------------------------------------------------------
-- Finding: asked, no answer yet (or in line)
---------------------------------------------------------------------------
function UI.build.finding(body)
	local s, f = page(body)
	local radar = CreateFrame("Frame", nil, f)
	radar:SetSize(290, 290)
	radar:SetPoint("TOP", f, "TOP", 0, -10)
	for i, size in ipairs({ 280, 190, 100 }) do
		local r = T.Tex(radar, "ring", "BACKGROUND", i)
		r:SetSize(size, size)
		r:SetPoint("CENTER")
		r:SetVertexColor(1, 1, 1, 0.07)
	end
	s.sweep = T.Tex(radar, "radar_vm", "ARTWORK")
	s.sweep:SetSize(280, 280)
	s.sweep:SetPoint("CENTER")
	s.sweep:SetVertexColor(1, 1, 1, 0.6)
	s.pulse = A.Pulse(radar, { size = 290, colour = "magenta", alpha = 0.45, period = 2.4, rings = 3, from = 0.22, start = false })
	local centre = CreateFrame("Frame", nil, radar)
	centre:SetSize(84, 84)
	centre:SetPoint("CENTER")
	centre:SetFrameLevel(s.pulse.frame:GetFrameLevel() + 3)
	T.Circle(centre, 84, "black", "BACKGROUND"):SetPoint("CENTER")
	local art = T.Tex(centre, "crest", "ARTWORK")
	art:SetSize(74, 74)
	art:SetPoint("CENTER")
	s.title = T.Text(f, "display", "white", "CENTER", "bold")
	s.title:SetPoint("TOP", f, "TOP", 0, -310)
	s.title:SetWidth(INNER)
	T.Fit(s.title)
	s.sub = T.Text(f, "body", "muted", "CENTER", "regular")
	s.sub:SetPoint("TOP", s.title, "BOTTOM", 0, -8)
	s.sub:SetWidth(INNER)
	T.Lines(s.sub, 2)
	local track = CreateFrame("Frame", nil, f)
	track:SetSize(260, 4)
	track:SetPoint("TOP", s.sub, "BOTTOM", 0, -10)
	T.PillFill(track, "line", 4, "BACKGROUND")
	s.track = track
	s.fill = CreateFrame("Frame", nil, track)
	s.fill:SetPoint("TOPLEFT")
	s.fill:SetSize(260, 4)
	T.Tex(s.fill, "hgrad", "ARTWORK"):SetAllPoints(s.fill)
	s.left = T.Text(f, "caption", "muted", "CENTER", "regular")
	s.left:SetPoint("TOP", track, "BOTTOM", 0, -4)
	s.cancel = T.Pill(f, W.L["Cancel request"], "dark", INNER, T.MAIN.h)
	s.cancel:ClearAllPoints()
	s.cancel:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", T.MAIN.side, T.MAIN.foot)
	s.cancel:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -T.MAIN.side, T.MAIN.foot)
	safe(s.cancel, "OnClick", function() W.CancelRide() UI.Dismiss() end)
	T.Tip(s.cancel, W.L["Cancel request"], W.L["Take back your request. Nothing to pay."], "ANCHOR_TOP")
	s.route = K.route(f, INNER - 120)
	s.route:SetPoint("TOPLEFT", f, "TOPLEFT", PAD, -12)
	s.route:SetFrameLevel(centre:GetFrameLevel() + 2)
	function s.enter()
		A.Pop(centre, 0.4)
		s.pulse:Start()
		if T.FxLevel() ~= "off" then A.Spin(s.sweep, 2.4, true) end
	end
	function s.leave()
		s.pulse:Stop()
		if s.sweep.tankmeSpin then s.sweep.tankmeSpin:Stop() end
	end
	function s.tick()
		local r = W.ride
		if not r or r.state ~= "requesting" then return end
		local left = math.max(0, W.WAIT.requesting - (W.Now() - r.since))
		s.fill:SetWidth(math.max(1, 260 * left / W.WAIT.requesting))
		local sec = math.ceil(left)
		if s.sec ~= sec then
			s.sec = sec
			s.left:SetText(W.Lf("%d s left to answer", sec))
		end
	end
	function s.update()
		local r = W.ride
		if not r then return end
		local who = W.ShowName(r.name)
		local queued = r.state == "queued"
		s.title:SetText(queued and W.L["You're in line"] or W.L["Asking your tank"])
		s.sub:SetText(queued and W.Lf("Number %d for %s. They take you after their run.", r.place or 1, who)
			or W.Lf("%s gets your request for %s", who, W.DungeonName(r.dungeon)))
		shown(s.track, not queued)
		shown(s.left, not queued)
		s.route:Set(here(), W.DungeonName(r.dungeon))
		s.sec = nil
		s.tick()
	end
	return s
end

---------------------------------------------------------------------------
-- The run: accepted, invite, grouped, inside
---------------------------------------------------------------------------
local STEPS = { "Accepted", "Invite", "Grouped", "Inside", "Done" }
local STEP_OF = { accepted = 1, invited = 2, ingroup = 3, inside = 4, done = 5 }
function UI.build.found(body)
	local s, f = page(body)
	local HEAD_H, X0, GAP = 80, 34, 73
	s.map = UI.MapPanel(f, 156, 156)
	s.map.zone:Hide()
	s.map:SetAlpha(0.85)
	local head = CreateFrame("Frame", nil, f)
	head:SetAllPoints(f)
	head:SetFrameLevel(s.map:GetFrameLevel() + 12)
	local bar = CreateFrame("Frame", nil, head)
	bar:SetPoint("TOPLEFT") bar:SetPoint("TOPRIGHT")
	bar:SetHeight(HEAD_H + 2)
	bar.bg = T.Line(bar, "black", 0.97, "BACKGROUND")
	bar.bg:SetAllPoints(bar)
	s.back = T.RoundButton(bar, "back", 36, "card")
	s.back:SetPoint("TOPLEFT", f, "TOPLEFT", 16, -10)
	safe(s.back, "OnClick", function() UI.Show("home") end)
	T.Tip(s.back, W.L["Back"], W.L["Look at the tanks. Your booking carries on; the pill at the top opens it again."])
	s.route = K.route(bar, INNER)
	s.route:SetPoint("TOPLEFT", f, "TOPLEFT", PAD, -48)
	-- the picture: the shield in a turning ring of light
	local hero = CreateFrame("Frame", nil, head)
	hero:SetSize(116, 116)
	hero:SetPoint("TOP", f, "TOP", 0, -(HEAD_H + 12))
	hero.ring = T.Tex(hero, "gate_ring", "ARTWORK")
	hero.ring:SetAllPoints(hero)
	hero.art = T.Tex(hero, "guard", "ARTWORK", 2)
	hero.art:SetSize(66, 66)
	hero.art:SetPoint("CENTER")
	-- the stepper
	local prog = CreateFrame("Frame", nil, head)
	prog:SetSize(K.WIN_W, 50)
	prog:SetPoint("TOPLEFT", f, "TOPLEFT", 0, -216)
	local track = T.Line(prog, "line", 1, "BACKGROUND")
	track:SetHeight(3)
	track:SetPoint("LEFT", prog, "TOPLEFT", X0, -8)
	track:SetWidth(GAP * 4)
	s.fill = T.Tex(prog, "hgrad", "BORDER")
	s.fill:SetHeight(4)
	s.fill:SetPoint("LEFT", prog, "TOPLEFT", X0, -8)
	s.fill:SetWidth(1)
	s.nodes = {}
	for i, name in ipairs(STEPS) do
		local n = CreateFrame("Frame", nil, prog)
		n:SetSize(16, 16)
		n:SetPoint("CENTER", prog, "TOPLEFT", X0 + (i - 1) * GAP, -8)
		n.dot = T.Circle(n, 14, "line", "ARTWORK")
		n.dot:SetPoint("CENTER")
		n.pulse = A.Pulse(n, { size = 34, colour = "magenta", alpha = 0.6, period = 1.6, rings = 2, start = false })
		n.label = T.Text(prog, "caption", "muted", "CENTER", "medium")
		n.label:SetPoint("TOP", n, "BOTTOM", 0, -12)
		n.label:SetText(W.L[name])
		s.nodes[i] = n
	end
	s.title = T.Text(head, "title", "white", "LEFT", "bold")
	s.title:SetPoint("TOPLEFT", f, "TOPLEFT", PAD, -272)
	s.title:SetWidth(INNER)
	T.Fit(s.title)
	s.sub = T.Text(head, "body", "muted", "LEFT", "regular")
	s.sub:SetPoint("TOPLEFT", s.title, "BOTTOMLEFT", 0, -4)
	s.sub:SetWidth(INNER)
	T.FitOrWrap(s.sub)
	-- the tank
	local card = T.Card(f, INNER, 66, { colour = "card", radius = 16 })
	card:SetPoint("TOPLEFT", f, "TOPLEFT", PAD, -346)
	card.avatar = K.shield(card, 50)
	card.avatar:SetPoint("LEFT", card, "LEFT", 11, 0)
	card.name = T.Text(card, "body", "white", "LEFT", "bold")
	card.name:SetPoint("TOPLEFT", card, "TOPLEFT", 70, -15)
	card.name:SetWidth(150)
	card.about = T.Text(card, "sub", "muted", "LEFT", "regular")
	card.about:SetPoint("TOPLEFT", card, "TOPLEFT", 70, -37)
	card.about:SetWidth(160)
	card.price = T.Text(card, "title", "gold", "RIGHT", "bold")
	card.price:SetPoint("TOPRIGHT", card, "TOPRIGHT", -16, -13)
	card.dest = T.Text(card, "caption", "muted", "RIGHT", "regular")
	card.dest:SetPoint("TOPRIGHT", card, "TOPRIGHT", -16, -39)
	card.dest:SetText(W.L["after the run"])
	s.card = card
	local tip = T.Card(f, INNER, 72, { colour = "panel", radius = 16, shadow = false, border = "line" })
	tip:SetPoint("TOPLEFT", card, "BOTTOMLEFT", 0, -10)
	tip.head = T.Text(tip, "body", "white", "LEFT", "bold")
	tip.head:SetPoint("TOPLEFT", tip, "TOPLEFT", 16, -14)
	tip.head:SetWidth(INNER - 32)
	tip.body = T.Text(tip, "sub", "muted", "LEFT", "regular")
	tip.body:SetPoint("TOPLEFT", tip.head, "BOTTOMLEFT", 0, -5)
	tip.body:SetWidth(INNER - 32)
	T.FitOrWrap(tip.body)
	s.tip = tip
	s.cancel = T.Pill(f, W.L["Cancel booking"], "ghost", 160, 26)
	s.cancel:SetPoint("BOTTOM", f, "BOTTOM", 0, T.MAIN.foot + T.MAIN.h + 8)
	safe(s.cancel, "OnClick", function() W.CancelRide() UI.Dismiss() end)
	s.action = T.MainButton(f, "")
	safe(s.action, "OnClick", function(self)
		if self.what == "invite" then W.InviteTank() UI.Toast(W.L["Invite sent"], "check")
		elseif self.what == "accept" then W.AcceptInvite()
		elseif self.what == "finish" then W.FinishRide() end
	end)
	function s.enter()
		A.Pop(hero, 0.4)
		if T.FxLevel() ~= "off" then A.Spin(hero.ring, 24, false) end
	end
	function s.leave()
		if hero.ring.tankmeSpin then hero.ring.tankmeSpin:Stop() end
		for _, n in ipairs(s.nodes) do n.pulse:Stop() end
	end
	function s.update()
		local r = W.ride
		if not r then return end
		local step, who = STEP_OF[r.state] or 1, W.ShowName(r.name)
		UI.UpdateStrip(s.map, r.dungeon, K.WIN_W / 2, 120)
		s.route:Set(here(), W.DungeonName(r.dungeon))
		for i, n in ipairs(s.nodes) do
			n.dot:SetVertexColor(T.RGB(i <= step and "accent" or "line"))
			n.label:SetTextColor(T.RGB(i == step and "white" or i < step and "accent" or "muted"))
			if i == step then n.pulse:Start() else n.pulse:Stop() end
		end
		local to = math.max(1, (step - 1) * GAP)
		local from = s.fillAt or 1
		if from ~= to then
			s.fillAt = to
			T.Glide(s.fill, T.ReduceMotion() and 0 or 0.4, function(_, k) s.fill:SetWidth(from + (to - from) * k) end, function() s.fill:SetWidth(to) end, "OUT")
		end
		local mineToInvite = r.size > 1
		local title, sub, th, tb, label, what
		if r.state == "accepted" then
			title = W.Lf("%s takes you", who)
			if mineToInvite then
				sub, label, what = W.L["Invite them to your group"], W.Lf("Invite %s", who), "invite"
				th, tb = W.L["Your group, their shield"], W.L["Click the button below. TankMe sends the invite."]
			else
				sub, label = W.L["The invite is on its way"], W.L["Waiting for the invite"]
				th, tb = W.L["Leave no other invite open"], W.Lf("%s sends you a group invite now.", who)
			end
		elseif r.state == "invited" then
			title, sub = W.L["Join up"], mineToInvite and W.Lf("%s has your invite", who) or W.Lf("%s invited you", who)
			th, tb = W.Lf("Meet at %s", W.Dungeon(r.dungeon).zone), W.Lf("%s is there.", W.DungeonName(r.dungeon))
			if mineToInvite then label, what = W.L["Invite again"], "invite"
			elseif W.groupInvite == r.key then label, what = W.L["Accept invite"], "accept"
			else label = W.L["Waiting for the invite"] end
		elseif r.state == "ingroup" then
			title, sub = W.L["You're grouped"], W.Lf("Go to %s", W.DungeonName(r.dungeon))
			th, tb = W.Lf("The way in is in %s", W.Dungeon(r.dungeon).zone), W.L["The run starts when you walk in."]
			label, what = W.L["The run is over"], "finish"
		else
			title, sub = W.L["In the run"], W.Lf("%s since you walked in", K.minutes(W.Now() - (r.insideAt or W.Now()))) .. (W.run and W.run.deaths > 0 and " · " .. W.Plural(W.run.deaths, "%d death", "%d deaths") or "")
			th = r.price > 0 and W.Lf("%s when it's over", money(r.price)) or W.L["Nothing to pay"]
			tb = r.price > 0 and W.L["Open a trade with your tank and type the gold yourself."] or W.L["Say thanks to your tank."]
			label, what = W.L["The run is over"], "finish"
		end
		s.title:SetText(title) s.sub:SetText(sub)
		tip.head:SetText(th) tip.body:SetText(tb)
		card.name:SetText(who)
		card.avatar:Set(r.tank.class, r.tank.runs)
		card.about:SetText(W.Lf("%s %d", K.className(r.tank.class), r.tank.level) .. " · " .. (r.tank.style and W.L[W.STYLES[r.tank.style].long] or W.L[W.Rank(r.tank.runs).name]))
		card.price:SetText(money(r.price))
		shown(card.dest, r.price > 0)
		s.action.what = what
		s.action:SetLabel(label)
		s.action:SetStyle(what and "primary" or "dark")
		s.action:SetActive(what ~= nil)
		shown(s.cancel, r.state == "accepted" or r.state == "invited")
	end
	return s
end

---------------------------------------------------------------------------
-- Done: the stars
---------------------------------------------------------------------------
function UI.build.done(body)
	local s, f = page(body)
	local badge = CreateFrame("Frame", nil, f)
	badge:SetSize(32, 32)
	badge:SetPoint("TOPLEFT", f, "TOPLEFT", 40, -22)
	s.ring = A.Pulse(badge, { size = 70, colour = "magenta", alpha = 0.55, period = 1.4, rings = 1, from = 0.45, start = false })
	local disc = CreateFrame("Frame", nil, badge)
	disc:SetAllPoints(badge)
	disc:SetFrameLevel(s.ring.frame:GetFrameLevel() + 2)
	T.Circle(disc, 32, "accent", "ARTWORK"):SetPoint("CENTER")
	T.Icon(disc, "check", 18, "ink", "OVERLAY"):SetPoint("CENTER")
	s.title = T.Text(f, "heading", "white", "LEFT", "bold")
	s.title:SetPoint("LEFT", badge, "RIGHT", 24, 0)
	s.title:SetWidth(162)
	T.FitOrWrap(s.title)
	local rate = T.Card(f, INNER, 198, { colour = "card", radius = 22 })
	rate:SetPoint("TOP", f, "TOP", 0, -112)
	local av = CreateFrame("Frame", nil, rate)
	av:SetSize(68, 68)
	av:SetPoint("CENTER", rate, "TOP", 0, 0)
	av:SetFrameLevel(rate:GetFrameLevel() + 4)
	T.Circle(av, 68, "panel", "ARTWORK"):SetPoint("CENTER")
	av.art = T.Tex(av, "crest", "ARTWORK", 1)
	av.art:SetSize(62, 62)
	av.art:SetPoint("CENTER")
	rate.q = T.Text(rate, "title", "white", "CENTER", "bold")
	rate.q:SetPoint("TOP", av, "BOTTOM", 0, -8)
	rate.q:SetWidth(INNER - 30)
	T.FitOrWrap(rate.q)
	rate.note = T.Text(rate, "caption", "muted", "CENTER", "regular")
	rate.note:SetPoint("TOP", rate, "TOP", 0, -152)
	s.habit = T.Text(rate, "sub", "muted", "CENTER", "medium")
	s.habit:SetPoint("TOP", rate, "TOP", 0, -172)
	s.habit:SetWidth(INNER - 24)
	T.Fit(s.habit)
	s.stars = {}
	local function paint(n)
		for i, st in ipairs(s.stars) do shown(st.fill, i <= n) shown(st.outline, i > n) end
	end
	local function given() return W.ride and W.ride.record and W.ride.record.stars end
	for i = 1, 5 do
		local st = CreateFrame("Button", nil, rate)
		st:SetSize(42, 42)
		st:SetPoint("TOP", rate, "TOP", (i - 3) * 48, -106)
		st.fill, st.outline = T.Icon(st, "star", 34, "glow", "ARTWORK"), T.Icon(st, "star_outline", 34, "muted", "ARTWORK")
		st.fill:SetPoint("CENTER") st.outline:SetPoint("CENTER")
		st:RegisterForClicks("LeftButtonUp")
		safe(st, "OnEnter", function() if not given() then paint(i) end end)
		safe(st, "OnLeave", function() paint(given() or 0) end)
		T.Press(st)
		safe(st, "OnClick", function()
			if given() or not W.RateRide(i) then return end
			local pops = {}
			for k = 1, i do pops[k] = s.stars[k] end
			A.Stagger(pops, 0.06, "Pop")
			W.Sound("coin")
			s.update()
		end)
		T.Tip(st, W.Plural(i, "%d star", "%d stars"), W.L["Rate your tank. They are told the stars; you see yours in Runs."])
		s.stars[i] = st
	end
	local function stat(icon, y)
		local p = CreateFrame("Frame", nil, f)
		p:SetSize(INNER, 40)
		p:SetPoint("TOP", f, "TOP", 0, y)
		p.bg = T.Rounded(p, "card", 14, "BACKGROUND", 0)
		p.icon = T.Icon(p, icon, 18, "muted", "ARTWORK")
		p.icon:SetPoint("LEFT", p, "LEFT", 16, 0)
		p.text = T.Text(p, "caption", "white", "LEFT", "medium")
		p.text:SetPoint("LEFT", p, "LEFT", 44, 0)
		p.text:SetWidth(INNER - 56)
		T.Lines(p.text, 2)
		return p
	end
	s.time, s.fee = stat("clock", -322), stat("coin", -370)
	s.fav = T.Pill(f, "", "dark", INNER, 40)
	s.fav:SetPoint("TOP", f, "TOP", 0, -418)
	safe(s.fav, "OnClick", function()
		local r = W.ride
		if not r then return end
		W.db.favourites[r.key] = not W.db.favourites[r.key] and r.name or nil
		s.update()
	end)
	s.done = T.MainButton(f, W.L["Done"])
	safe(s.done, "OnClick", UI.Dismiss)
	T.Tip(s.done, W.L["Done"], W.L["Back to the tanks. This run is saved in Runs."], "ANCHOR_TOP")
	function s.enter() A.Pop(badge, 0.4) s.ring:Start() W.After(1.6, function() s.ring:Stop() end) W.Sound("found") end
	function s.leave() s.ring:Stop() end
	function s.update()
		local r = W.ride
		if not r or not r.record then return end
		local who, stars = W.ShowName(r.name), given()
		s.title:SetText(W.DungeonName(r.dungeon))
		rate.q:SetText(W.Lf("How was %s?", who))
		paint(stars or 0)
		rate.note:SetText(stars and W.Plural(stars, "Thanks! You gave %d star.", "Thanks! You gave %d stars.") or W.L["Tap a star"])
		local n = 0
		for _, run in ipairs(W.db.runs) do if run.key == r.key then n = n + 1 end end
		s.habit:SetText(n > 1 and W.Lf("%d runs with %s", n, who) or W.Lf("Your first run with %s", who))
		s.time.text:SetText(r.record.took and W.Lf("%s inside, %s. Saved to your runs.", K.minutes(r.record.took), r.record.deaths and r.record.deaths > 0 and W.Plural(r.record.deaths, "%d death", "%d deaths") or W.L["no deaths"]) or W.L["Saved to your runs"])
		s.fee.text:SetText(r.price > 0 and W.Lf("Trade %s to %s: type the gold yourself", money(r.price), who) or W.L["Nothing to pay"])
		s.fav:SetLabel(W.db.favourites[r.key] and W.L["A favourite of yours"] or W.Lf("Keep %s as a favourite", who))
	end
	return s
end

---------------------------------------------------------------------------
-- Sorry: declined, no answer, cancelled
---------------------------------------------------------------------------
local REASON = {
	closed = "They just closed.", paused = "They paused for now.", dungeon = "They don't tank that dungeon any more.",
	price = "Their price just changed: look again.", full = "Their line is full.", timeout = "It took too long to group up.",
	declined = "They can't take you this time.", left = "The group broke up before the run.",
}
function UI.build.sorry(body)
	local s, f = page(body)
	local icon = CreateFrame("Frame", nil, f)
	icon:SetSize(84, 84)
	icon:SetPoint("TOP", f, "TOP", 0, -64)
	T.Circle(icon, 84, "card", "ARTWORK"):SetPoint("CENTER")
	s.glyph = T.Icon(icon, "close", 34, "white", "OVERLAY")
	s.glyph:SetPoint("CENTER")
	s.title = T.Text(f, "title", "white", "CENTER", "bold")
	s.title:SetPoint("TOP", f, "TOP", 0, -174)
	s.title:SetWidth(INNER)
	T.Lines(s.title, 2)
	s.sub = T.Text(f, "body", "muted", "CENTER", "regular")
	s.sub:SetPoint("TOP", s.title, "BOTTOM", 0, -8)
	s.sub:SetWidth(300)
	T.Lines(s.sub, 2)
	local alt = CreateFrame("Button", nil, f)
	alt:SetSize(INNER, 72)
	alt:SetPoint("TOP", f, "TOP", 0, -290)
	alt.bg = T.Rounded(alt, "card", 16, "BACKGROUND")
	alt.kicker = T.Text(alt, "caption", "muted", "LEFT", "bold")
	alt.kicker:SetPoint("TOPLEFT", alt, "TOPLEFT", 16, -14)
	alt.kicker:SetText(W.L["Next best for the same dungeon"])
	alt.name = T.Text(alt, "body", "white", "LEFT", "bold")
	alt.name:SetPoint("TOPLEFT", alt, "TOPLEFT", 16, -34)
	alt.name:SetWidth(200)
	alt.price = T.Text(alt, "title", "gold", "RIGHT", "bold")
	alt.price:SetPoint("RIGHT", alt, "RIGHT", -16, -6)
	alt:RegisterForClicks("LeftButtonUp")
	safe(alt, "OnEnter", function(self) self.bg:SetColor("hover") end)
	safe(alt, "OnLeave", function(self) self.bg:SetColor("card") end)
	T.Press(alt, { fill = alt.bg })
	safe(alt, "OnClick", function(self)
		local key = self.key
		W.ride = nil
		UI.Show("confirm", key)
	end)
	s.watch = T.Pill(f, "", "dark", INNER, 36)
	s.watch:SetPoint("TOP", f, "TOP", 0, -374)
	safe(s.watch, "OnClick", function() if W.ride then UI.ToggleWatch(W.ride.dungeon) end end)
	s.again = T.MainButton(f, W.L["Try another tank"])
	safe(s.again, "OnClick", UI.Dismiss)
	function s.enter() A.Pop(icon, 0.4) end
	function s.update()
		local r = W.ride
		if not r then return end
		local who = W.ShowName(r.name)
		T.SetIcon(s.glyph, r.state == "timeout" and "clock" or "close")
		s.title:SetText(r.state == "timeout" and W.Lf("%s didn't answer", who) or r.state == "cancelled" and W.L["Booking cancelled"] or W.Lf("%s can't tank you", who))
		s.sub:SetText(r.state == "timeout" and W.L["They may be busy fighting. Nothing to pay."] or W.L[REASON[r.why] or (r.state == "cancelled" and "Nothing to pay." or REASON.declined)])
		local best
		for _, t in ipairs(W.TanksSorted(r.dungeon)) do if t.key ~= r.key and t.state == "open" then best = t break end end
		shown(alt, best ~= nil)
		if best then
			alt.key = best.key
			alt.name:SetText(W.ShowName(best.name))
			alt.price:SetText(K.price(best, r.dungeon))
		end
		shown(s.watch, not best)
		s.watch:SetLabel(W.db.watch[r.dungeon] and W.L["We'll tell you when one opens"] or W.L["Tell me when a tank opens"])
	end
	return s
end
