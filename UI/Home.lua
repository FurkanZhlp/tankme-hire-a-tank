-- TankMe: Home: which dungeon, and the tanks for it. GPL-3.0-only (see LICENSE).
-- Contains code from Wuber 2.9.31 by Anita Lift (GPL-3.0-only; UI/Rider/Home, UI/Rider/Cards), changed and extended for TankMe in December 2026.
local _, W = ...
local T, UI = W.Theme, W.UI
local A, Try = T.Animate, T.Try
local K, ui = UI.K, UI.state
local safe, shown, clamp, money = K.safe, K.shown, K.clamp, K.money
local PAD, INNER = K.PAD, K.INNER

local function openCount(list)
	local n = 0
	for _, t in ipairs(list) do if t.state == "open" then n = n + 1 end end
	return n
end
local function ownDungeonLine(id)
	local d = W.Dungeon(id)
	return W.DungeonLevels(id) and W.Lf("Level %s", W.DungeonLevels(id)) or d.zone
end

function UI.SetSearch(text)
	local home = UI.Screen("home")
	ui.list = true
	if ui.screen ~= "home" and not W.RideLive() then UI.Show("home") end
	home.search.edit:SetText(text or "")
	UI.Refresh()
end
-- A dungeon picked: its tanks are listed
function UI.PickDungeon(id, toList)
	ui.dungeon = id
	W.db.lastDungeon = id
	if toList then
		ui.list = true
		UI.Screen("home").search.edit:SetText(W.DungeonName(id))
	end
	UI.Refresh()
end

-- The dungeons the four tiles offer: the last one picked, then those with open tanks that fit your level, then your level's
local function tileDungeons()
	local level, out, have = W.PlayerLevel(), {}, {}
	local function add(d) if d and not have[d.id] and #out < 3 then have[d.id] = true out[#out + 1] = d end end
	add(W.Dungeon(ui.dungeon or W.db.lastDungeon))
	local scored = {}
	for _, d in ipairs(W.DUNGEONS) do
		local n = openCount(W.TanksSorted(d.id))
		if n > 0 and W.FitsLevel(d, level) ~= false then scored[#scored + 1] = { d = d, n = n } end
	end
	table.sort(scored, function(a, b) if a.n ~= b.n then return a.n > b.n end return a.d.order < b.d.order end)
	for _, s in ipairs(scored) do add(s.d) end
	for _, d in ipairs(W.DungeonsFor(level)) do add(d) end
	for _, d in ipairs(W.DUNGEONS) do add(d) end
	table.sort(out, function(a, b) return a.order < b.order end)
	return out
end

local function text(parent, size, colour, justify, weight, w)
	local t = T.Text(parent, size, colour, justify, weight)
	t:SetWidth(w)
	T.Fit(t)
	return t
end

local function buildWhere(sheet)
	local w = CreateFrame("Frame", nil, sheet)
	w:SetPoint("TOPLEFT", sheet, "TOPLEFT", 0, -14) w:SetPoint("BOTTOMRIGHT", sheet, "BOTTOMRIGHT", 0, 0)
	w.heading = text(w, "heading", "white", "LEFT", "bold", INNER)
	w.heading:SetPoint("TOPLEFT", w, "TOPLEFT", PAD, -8)
	w.heading:SetText(W.L["Which dungeon?"])
	w.count = text(w, "sub", "muted", "LEFT", "regular", INNER)
	w.count:SetPoint("TOPLEFT", w.heading, "BOTTOMLEFT", 0, -2)
	local grid = CreateFrame("Frame", nil, w)
	grid:SetSize(INNER, 120)
	grid:SetPoint("TOPLEFT", w.count, "BOTTOMLEFT", 0, -6)
	w.tiles = {}
	local tileW = math.floor((INNER - 8) / 2)
	for i = 1, 4 do
		local t = CreateFrame("Button", nil, grid)
		t:SetSize(tileW, 54)
		t:SetPoint("TOPLEFT", grid, "TOPLEFT", ((i - 1) % 2) * (tileW + 8), -math.floor((i - 1) / 2) * 62)
		t:RegisterForClicks("LeftButtonUp")
		t.bg, t.edge = T.Rounded(t, "card", 14, "BACKGROUND", 0), T.Rounded(t, "line", 15, "BACKGROUND", -1, 1)
		T.Glass(t.bg)
		t.title = text(t, "body", "white", "LEFT", "bold", tileW - 24)
		t.title:SetPoint("TOPLEFT", t, "TOPLEFT", 12, -10)
		t.sub = text(t, "sub", "muted", "LEFT", "regular", tileW - 24)
		t.sub:SetPoint("TOPLEFT", t.title, "BOTTOMLEFT", 0, -3)
		T.Press(t, { fill = t.bg })
		safe(t, "OnClick", function(self)
			if self.dungeon then UI.PickDungeon(self.dungeon) else
				ui.list = true
				UI.RefreshNow()
				UI.Screen("home").search.edit:SetFocus()
			end
		end)
		w.tiles[i] = t
	end
	local go = T.Pill(w, "", "primary", INNER, 52)
	go:SetPoint("TOPLEFT", grid, "BOTTOMLEFT", 0, -6)
	go.label:Hide()
	go.title = text(go, "body", "ctaInk", "CENTER", "bold", INNER - 24)
	go.title:SetPoint("TOP", go, "TOP", 0, -8)
	go.sub = text(go, "sub", "ctaInk", "CENTER", "regular", INNER - 24)
	go.sub:SetPoint("TOP", go.title, "BOTTOM", 0, -2)
	safe(go, "OnClick", function(self)
		if self.tank then ui.dungeon = self.dungeon UI.Show("confirm", self.tank) elseif self.dungeon then UI.ToggleWatch(self.dungeon) end
	end)
	w.go = go
	w.pay1 = text(w, "sub", "muted", "CENTER", "regular", INNER)
	w.pay1:SetPoint("TOP", go, "BOTTOM", 0, -6)
	w.pay2 = text(w, "sub", "muted", "CENTER", "regular", INNER)
	w.pay2:SetPoint("TOP", w.pay1, "BOTTOM", 0, -2)
	-- one thing to know about the dungeon picked, a click for all of them
	local tip = CreateFrame("Button", nil, w)
	tip:SetSize(INNER, 74)
	tip:SetPoint("TOP", w.pay2, "BOTTOM", 0, -12)
	tip.bg = T.Rounded(tip, "well", 12, "BACKGROUND", 0)
	tip.bar = T.Line(tip, "steel", 1, "ARTWORK")
	tip.bar:SetSize(3, 50)
	tip.bar:SetPoint("LEFT", tip, "LEFT", 10, 0)
	tip.head = text(tip, "sub", "white", "LEFT", "bold", INNER - 60)
	tip.head:SetPoint("TOPLEFT", tip, "TOPLEFT", 24, -11)
	tip.body = T.Text(tip, "sub", "muted", "LEFT", "regular")
	tip.body:SetPoint("TOPLEFT", tip.head, "BOTTOMLEFT", 0, -3)
	tip.body:SetWidth(INNER - 60)
	T.Lines(tip.body, 2)
	tip.chev = T.Icon(tip, "chevron", 12, "offText", "OVERLAY")
	tip.chev:SetPoint("RIGHT", tip, "RIGHT", -12, 0)
	tip:RegisterForClicks("LeftButtonUp")
	safe(tip, "OnEnter", function(self) self.bg:SetColor("card") end)
	safe(tip, "OnLeave", function(self) self.bg:SetColor("well") end)
	T.Press(tip, { fill = tip.bg })
	safe(tip, "OnClick", function(self) UI.OpenNotes(self.dungeon) end)
	w.tip = tip
	w.all = T.Pill(w, W.L["See all tanks"], "ghost", 220, 24)
	w.all:SetPoint("BOTTOM", w, "BOTTOM", 0, 6)
	w.all.label:SetTextColor(T.RGB("glow"))
	safe(w.all, "OnClick", function() ui.dungeon = nil UI.SetSearch("") end)

	function w.update()
		local all = W.TanksSorted()
		w.count:SetText(#all == 0 and W.L["No tanks online yet"]
			or W.Lf("%s, %s", W.Plural(openCount(all), "%d tank open", "%d tanks open"), W.Lf("%d online", #all)))
		local tiles = tileDungeons()
		-- nothing picked yet: the last one booked, else the one of the tiles most tanks are open for
		local chosen = ui.dungeon or W.db.lastDungeon
		if not chosen then
			local most = -1
			for i = 1, 3 do
				local n = tiles[i] and openCount(W.TanksSorted(tiles[i].id)) or -1
				if n > most then chosen, most = tiles[i].id, n end
			end
		end
		for i, t in ipairs(w.tiles) do
			local d = tiles[i]
			t.dungeon = d and i < 4 and d.id or nil
			if t.dungeon then
				local open = openCount(W.TanksSorted(d.id))
				t.title:SetText(K.shortName(d.id))
				t.sub:SetText(open > 0 and W.Plural(open, "%d tank open", "%d tanks open") or ownDungeonLine(d.id))
			else
				t.title:SetText(W.L["Another dungeon"])
				t.sub:SetText(W.L["Search all of them"])
			end
			t.edge:SetColor(t.dungeon and t.dungeon == chosen and "accent" or "line")
		end
		local best
		for _, t in ipairs(W.TanksSorted(chosen)) do if t.state == "open" then best = t break end end
		go.tank, go.dungeon = best and best.key, chosen
		local name = W.DungeonName(chosen)
		if best then
			go.title:SetText(W.Lf("Get a tank for %s", name))
			go.sub:SetText(W.Lf("%s with %s", K.price(best, chosen), W.ShowName(best.name)))
			w.pay1:SetText(W.PriceOf(best, chosen) > 0 and W.L["Pay in a trade when the run is over"] or W.L["This tank asks for nothing"])
		else
			go.title:SetText(W.db.watch[chosen] and W.L["We'll tell you when one opens"] or W.L["Tell me when a tank opens"])
			go.sub:SetText(name)
			w.pay1:SetText(W.L["Nobody is open for it right now"])
		end
		local notes = W.NotesFor(chosen)
		shown(tip, notes ~= nil)
		if notes then
			if tip.dungeon ~= chosen then tip.at = math.random(#notes) end
			tip.dungeon = chosen
			local n = notes[tip.at] or notes[1]
			tip.head:SetText(W.Lf("Watch for: %s", W.L[n[1]]))
			tip.body:SetText(W.L[n[2]])
		end
		local inGroup = W.InGroup()
		w.pay2:SetText(inGroup and W.IsLeader() and W.L["You lead a group: the tank joins yours"]
			or inGroup and W.L["Only your group's leader can book"] or W.L["The tank invites you to their group"])
	end
	return w
end

---------------------------------------------------------------------------
-- The list
---------------------------------------------------------------------------
local function buildSearch(sheet)
	local box = CreateFrame("Frame", nil, sheet)
	box:SetSize(INNER, K.SEARCH_H)
	box:SetPoint("TOPLEFT", sheet, "TOPLEFT", PAD, -20)
	box.fill = T.PillFill(box, "card", K.SEARCH_H, "BACKGROUND", 1)
	T.Glass(box.fill)
	box.icon = T.Icon(box, "search", 18, "white", "ARTWORK")
	box.icon:SetPoint("LEFT", box, "LEFT", 18, 0)
	local e = CreateFrame("EditBox", nil, box)
	e:SetPoint("TOPLEFT", box, "TOPLEFT", 46, 0) e:SetPoint("BOTTOMRIGHT", box, "BOTTOMRIGHT", -40, 0)
	e:SetAutoFocus(false)
	Try(e, "SetMaxLetters", 40)
	T.OwnFont(e)
	T.SetFont(e, "heading", "bold")
	e:SetTextColor(T.RGB("white"))
	T.OnTheme(e, function() e:SetTextColor(T.RGB("white")) end)
	box.edit = e
	box.hint = T.Text(box, "heading", "white", "LEFT", "bold")
	box.hint:SetPoint("LEFT", box, "LEFT", 46, 0)
	box.hint:SetText(W.L["Which dungeon?"])
	box.clear = T.RoundButton(box, "close", 26, "line")
	box.clear:SetPoint("RIGHT", box, "RIGHT", -10, 0)
	box.clear:Hide()
	local focus = false
	local function hint()
		local t = e:GetText() or ""
		shown(box.hint, t == "" and not focus)
		shown(box.clear, t ~= "")
	end
	safe(e, "OnEditFocusGained", function() focus = true box.fill:SetColor("hover") hint() end)
	safe(e, "OnEditFocusLost", function() focus = false box.fill:SetColor("card") hint() end)
	safe(e, "OnTextChanged", function(self)
		ui.search = (self:GetText() or ""):match("^%s*(.-)%s*$")
		hint()
		local clip = ui.screens.home and ui.screens.home.clip
		if clip then clip:To(0) end
		UI.Refresh()
	end)
	safe(e, "OnEnterPressed", function(self) self:ClearFocus() end)
	safe(e, "OnEscapePressed", function(self) self:ClearFocus() end)
	safe(box.clear, "OnClick", function() e:SetText("") e:ClearFocus() end)
	T.Tip(e, W.L["Which dungeon?"], W.L["Type a dungeon, like ZF or Scarlet Monastery. Only tanks who go there are listed."])
	T.Tip(box.clear, W.L["Clear"], W.L["Clear the search and show every tank."])
	return box
end

local function tankMenu(t)
	W.db.blocked[t.key] = t.name
	UI.Toast(W.Lf("%s is hidden from your list. Settings can undo it.", W.ShowName(t.name)), "info")
	UI.Refresh()
end

local function buildCard(group)
	local av = CreateFrame("Frame", nil, group)
	av:SetSize(T.ROW.disc, T.ROW.disc)
	av.shield = K.shield(av, 40)
	av.shield:SetPoint("CENTER", av, "CENTER", 0, -8)
	-- the places left and how they tank, under the name
	local more = CreateFrame("Frame", nil, group)
	more:SetSize(INNER - 70, 14)
	more.heal, more.hit = T.Icon(more, "sign_healer", 12, "white", "ARTWORK"), T.Icon(more, "sign_damage", 12, "white", "ARTWORK")
	more.heal:SetPoint("LEFT", more, "LEFT", 0, 0)
	more.hit:SetPoint("LEFT", more, "LEFT", 18, 0)
	more.count = T.Text(more, "caption", "white", "LEFT", "bold")
	more.count:SetPoint("LEFT", more, "LEFT", 33, 0)
	more.text = T.Text(more, "caption", "muted", "LEFT", "regular")
	more.text:SetPoint("LEFT", more, "LEFT", 48, 0)
	more.text:SetWidth(INNER - 70 - 50)
	T.Fit(more.text)
	local c = group:Row({ avatar = av, right = "price", value = "", below = more, onClick = function() end, tip = false })
	local holder = c.rightFrame
	c.price = c.value
	c.chevron = T.Icon(holder, "chevron", 12, "offText", "OVERLAY")
	c.chevron:SetPoint("RIGHT")
	c.heart = K.heart(holder, 13)
	c.heart:SetPoint("RIGHT", holder, "RIGHT", -16, 0)
	c.price:ClearAllPoints()
	c.price:SetPoint("RIGHT", c.heart, "LEFT", -6, 0)
	c:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	safe(c, "OnClick", function(self, button)
		local t = self.tank
		if not t then return end
		if button == "RightButton" then tankMenu(t) return end
		if t.state == "paused" then UI.Toast(W.Lf("%s has paused for now", W.ShowName(t.name)), "info") return end
		UI.Show("confirm", t.key)
	end)
	T.Tip(c, function(self) return self.tank and W.ShowName(self.tank.name) end, function(self)
		local t = self.tank
		if not t then return nil end
		local names = {}
		for _, d in ipairs(W.DUNGEONS) do if t.dungeons[d.id] then names[#names + 1] = d.name end end
		return (t.runs > 0 and W.Plural(t.runs, "%d run with TankMe.", "%d runs with TankMe.") .. " " or "") .. W.Lf("Tanks: %s.", table.concat(names, ", ")) .. (t.note ~= "" and " " .. t.note or "")
			.. (t.state == "open" and "\n" .. (t.healer and t.dps > 0 and W.Plural(t.dps, "Needs a healer and %d damage.", "Needs a healer and %d damage.") or t.healer and W.L["Needs a healer."] or W.Plural(t.dps, "Needs %d damage.", "Needs %d damage.")) or "")
			.. "\n" .. W.L["Click to book. Right-click to hide this tank."]
	end)
	function c.Fill(self, t, dungeon, among)
		self.tank = t
		av.shield:Set(t.class, t.runs)
		self.heart:Set(t.key, t.name)
		self:SetTitle(W.ShowName(t.name))
		local state = t.state == "open" and W.L["Open"]
			or t.state == "paused" and W.L["Paused"] or t.queue > 0 and W.Lf("In a run, %d waiting", t.queue) or W.L["In a run"]
		self:SetSub(W.Lf("%s %d", K.className(t.class), t.level) .. " · " .. (t.rating > 0 and W.Lf("%s stars", string.format("%.1f", t.rating)) or K.stars(t)) .. " · " .. state)
		local open = t.state == "open"
		more.heal:SetVertexColor(T.RGB(open and t.healer and "accent" or "off", open and t.healer and 1 or 0.45))
		more.hit:SetVertexColor(T.RGB(open and t.dps > 0 and "accent" or "off", open and t.dps > 0 and 1 or 0.45))
		more.count:SetText(open and t.dps > 0 and tostring(t.dps) or "")
		local about = {}
		if t.style then about[1] = W.L[W.STYLES[t.style].long] end
		if t.gear > 0 then about[#about + 1] = W.Lf("gear %d", t.gear) end
		if t.hp > 0 then about[#about + 1] = W.Lf("%s health", K.number(t.hp)) end
		if t.reserve ~= "" then about[#about + 1] = W.Lf("keeps %s", t.reserve) end
		more.text:SetText(table.concat(about, " · "))
		local label = K.price(t, dungeon, among)
		self.valueText = label
		self.valueRaw(self.value, label)
		local w = math.ceil(T.MeasureText(label, T.ROW.title, "bold")) + 2
		self.value:SetWidth(w)
		self.rightW = w + 6 + 13 + 16
		holder:SetWidth(self.rightW)
		self:SetAlpha(t.state == "paused" and 0.55 or 1)
	end
	return c
end

local function buildEmpty(parent)
	local f = CreateFrame("Frame", nil, parent)
	f:SetAllPoints(parent)
	f.disc = CreateFrame("Frame", nil, f)
	f.disc:SetSize(56, 56)
	f.disc:SetPoint("TOP", f, "TOP", 0, -24)
	f.pulse = A.Pulse(f.disc, { size = 150, colour = "magenta", alpha = 0.4, period = 2.6, rings = 3, start = false })
	f.circle = T.Circle(f.disc, 56, "card", "ARTWORK")
	f.circle:SetPoint("CENTER")
	f.glyph = T.Icon(f.disc, "ride", 28, "muted", "OVERLAY")
	f.glyph:SetPoint("CENTER")
	f.title = T.Text(f, "body", "white", "CENTER", "bold")
	f.title:SetPoint("TOP", f.disc, "BOTTOM", 0, -16)
	f.title:SetWidth(INNER)
	T.Lines(f.title, 2)
	f.sub = T.Text(f, "sub", "muted", "CENTER", "regular")
	f.sub:SetPoint("TOP", f.title, "BOTTOM", 0, -4)
	f.sub:SetWidth(INNER - 8)
	T.Lines(f.sub, 2)
	f.watch = T.Pill(f, W.L["Tell me when a tank opens"], "primary", INNER, T.MAIN.h)
	f.watch:SetPoint("TOP", f.sub, "BOTTOM", 0, -12)
	safe(f.watch, "OnClick", function(self) if self.dungeon then UI.ToggleWatch(self.dungeon) else UI.SelectTab("Tank") end end)
	f.ping = T.Pill(f, W.L["Ask every tank again"], "ghost", 220, 24)
	f.ping:SetPoint("TOP", f.watch, "BOTTOM", 0, -6)
	f.ping.label:SetTextColor(T.RGB("glow"))
	safe(f.ping, "OnClick", function()
		if not W.Wire.Online() then UI.Toast(W.L["Still connecting. Try again in a moment."], "warn") return end
		local ok, wait = W.AskTanks(true)
		if ok then W.Sound("ping") UI.Toast(W.L["Asked every tank to check in"], "info")
		else UI.Toast(W.Lf("You can ask again in %d s", wait), "info") end
	end)
	return f
end

function UI.build.home(body)
	local s = { frame = CreateFrame("Frame", nil, body) }
	local home = s.frame
	home:SetAllPoints(body)
	s.map = UI.MapPanel(home)
	local sheet = T.Card(home, nil, nil, { colour = "panel", radius = 18, solid = true })
	sheet:SetFrameLevel(s.map:GetFrameLevel() + 10)
	s.sheet = sheet
	K.glassBed("home_sheet", sheet)
	local function place(top)
		s.top = top
		sheet:SetPoint("TOPLEFT", home, "TOPLEFT", 0, -top)
		sheet:SetPoint("BOTTOMRIGHT", home, "BOTTOMRIGHT", 0, 0)
	end
	local function rest() return W.db.homeMapHidden and K.SHEET_HIDDEN or K.SHEET_TOP end
	place(rest())

	-- the handle: a drag moves the sheet over the map, a click hides or shows the map
	local grab = CreateFrame("Button", nil, sheet)
	grab:SetSize(160, 32)
	grab:SetPoint("TOP", sheet, "TOP", 0, 14)
	grab:SetFrameLevel(sheet:GetFrameLevel() + 20)
	grab.pill = CreateFrame("Frame", nil, grab)
	grab.pill:SetSize(36, 5)
	grab.pill:SetPoint("TOP", sheet, "TOP", 0, -9)
	grab.fill = T.PillFill(grab.pill, "raised", 5, "ARTWORK")
	local function hide(on)
		W.db.homeMapHidden = on
		local from, to = s.top, rest()
		T.Glide(sheet, T.ReduceMotion() and 0 or 0.2, function(_, k) place(from + (to - from) * k) end, function() place(to) end, "OUT")
	end
	local function cursor()
		local _, y = GetCursorPosition()
		return (tonumber(y) or 0) / grab:GetEffectiveScale()
	end
	safe(grab, "OnMouseDown", function(self)
		self.drag = { y = cursor(), top = s.top }
		safe(self, "OnUpdate", function()
			local dy = cursor() - self.drag.y
			if math.abs(dy) >= 4 then self.drag.moved = true end
			if self.drag.moved then place(clamp(math.floor(self.drag.top - dy + 0.5), K.SHEET_HIDDEN, K.SHEET_TOP)) end
		end)
	end)
	safe(grab, "OnMouseUp", function(self)
		local d = self.drag
		self.drag = nil
		self:SetScript("OnUpdate", nil)
		if not d then return end
		if d.moved then hide(s.top < (K.SHEET_TOP + K.SHEET_HIDDEN) / 2) else hide(not W.db.homeMapHidden) end
	end)
	safe(grab, "OnEnter", function() grab.fill:SetColor("accent") end)
	safe(grab, "OnLeave", function() grab.fill:SetColor("raised") end)
	T.Tip(grab, function() return W.db.homeMapHidden and W.L["Show the map"] or W.L["Hide the map"] end, W.L["Drag this bar, or click it."])

	-- a booking under way: the pill over the map leads back to it
	s.live = T.Pill(s.map.dots, "", "primary", 230, 30)
	s.live:SetPoint("TOP", s.map, "TOP", 0, -46)
	s.live:SetFrameLevel(s.map.dots:GetFrameLevel() + 4)
	safe(s.live, "OnClick", function() UI.Show(UI.WantedScreen()) end)
	s.where = buildWhere(sheet)
	-- the list page
	local page = CreateFrame("Frame", nil, sheet)
	page:SetAllPoints(sheet)
	s.page = page
	s.search = buildSearch(page)
	s.chips = {}
	for i = 1, 4 do
		local c = CreateFrame("Button", nil, page)
		c:SetSize(60, 26)
		c.tag = T.Tag(c, "", { h = 26, size = "sub", pad = 12, text = "muted" })
		c.tag:SetPoint("LEFT")
		c:RegisterForClicks("LeftButtonUp")
		safe(c, "OnClick", function(self)
			if self.dungeon then UI.PickDungeon(self.dungeon, true) else s.search.edit:SetText("") end
		end)
		T.Press(c, { fill = c.tag.fill })
		s.chips[i] = c
	end
	s.header = T.Text(page, "heading", "white", "LEFT", "bold")
	s.header:SetPoint("TOPLEFT", page, "TOPLEFT", PAD, -(K.LIST_TOP - 14))
	s.header:SetWidth(170)
	T.FitOrWrap(s.header)
	s.back = T.Pill(page, W.L["Back"], "ghost", 56, 24)
	s.back:SetPoint("TOPRIGHT", page, "TOPRIGHT", -PAD, -(K.LIST_TOP - 16))
	safe(s.back, "OnClick", function() ui.list = false s.search.edit:SetText("") s.search.edit:ClearFocus() UI.RefreshNow() end)
	s.count = T.Text(page, "sub", "muted", "RIGHT", "regular")
	s.count:SetPoint("RIGHT", s.back, "LEFT", -6, 0)
	local clip = K.scroller(page, "panel")
	clip:SetPoint("TOPLEFT", page, "TOPLEFT", 0, -(K.LIST_TOP + 14))
	clip:SetPoint("BOTTOMRIGHT", page, "BOTTOMRIGHT", 0, 8)
	s.clip = clip
	local content = clip.content
	s.bell = T.Pill(content, W.L["Tell me when one opens"], "dark", 214, 30)
	s.bell:SetPoint("TOPLEFT", content, "TOPLEFT", PAD, -4)
	s.bell.icon = T.Icon(s.bell, "bell", 14, "white", "OVERLAY")
	s.bell.icon:SetPoint("LEFT", s.bell, "LEFT", 14, 0)
	safe(s.bell, "OnClick", function(self) UI.ToggleWatch(self.dungeon) end)
	s.group = T.FlatCard(T.RowGroup(content, INNER))
	s.cards = {}
	s.empty = buildEmpty(clip)
	s.heard, s.heardRows = T.FlatCard(T.RowGroup(content, INNER)), {}
	s.heard.head = T.RowHeading(content, W.L["Offering in chat"], s.heard)

	local function updateList()
		local text_ = ui.search
		local found = text_ ~= "" and W.FindDungeons(text_) or nil
		local only = found and #found > 0 and found or nil
		-- one dungeon meant: the exact name first, else the only match
		local one
		if only then
			for _, d in ipairs(only) do if d.name:lower() == text_:lower() or d.id == text_:lower() then one = d end end
			if #only == 1 then one = only[1] end
		end
		if one then ui.dungeon = one.id end
		local among = not one and only or nil -- (several match: only what they cost counts)
		local list = found and not only and {} or W.TanksSorted(one and one.id, among)
		-- chips: All, then what was typed or what fits your level
		local pick = only and not one and only or W.DungeonsFor(W.PlayerLevel())
		local x, i = PAD, 1
		local function chip(label, id, on)
			local c = s.chips[i]
			if not c then return end
			c.dungeon = id
			c.tag:SetTag(label, on and "accent" or "card", on and "ink" or "muted")
			local w = c.tag:GetWidth()
			if x + w > K.WIN_W - PAD then return end
			c:SetWidth(w)
			c:SetPoint("TOPLEFT", page, "TOPLEFT", x, -64)
			c:Show()
			x, i = x + w + 6, i + 1
		end
		chip(W.L["All"], nil, text_ == "")
		if one then chip(one.name, one.id, true) end
		for _, d in ipairs(pick) do if d ~= one then chip(d.name, d.id, false) end end
		for k = i, #s.chips do s.chips[k]:Hide() end
		s.header:SetText(one and one.name or W.L["Tanks online"])
		s.count:SetText(#list > 0 and W.Lf("%d open · %d online", openCount(list), #list) or "")

		for k, t in ipairs(list) do
			local c = s.cards[k] or buildCard(s.group)
			s.cards[k] = c
			c:SetShown(true)
			c:Fill(t, one and one.id, among)
		end
		for k = #list + 1, #s.cards do s.cards[k].tank = nil s.cards[k]:SetShown(false) end
		shown(s.group, #list > 0)
		local y = 4
		local bell = one and #list > 0 and openCount(list) == 0
		shown(s.bell, bell)
		if bell then
			s.bell.dungeon = one.id
			s.bell:SetLabel(W.db.watch[one.id] and W.L["We'll tell you"] or W.L["Tell me when one opens"])
			y = y + 38
		end
		s.group:SetPoint("TOPLEFT", content, "TOPLEFT", PAD, -y)
		-- tanks without TankMe who offered themselves in public chat
		local wanted
		if only then wanted = {} for _, d in ipairs(only) do wanted[d.id] = true end end
		if one then wanted = { [one.id] = true } end
		local heard = K.heardRows(s.heard, s.heardRows, (not found or only) and W.db.listenChat and W.Heard("tank", wanted) or {}, 8)
		shown(s.heard.head, heard > 0)
		if #list > 0 then y = y + s.group:LayoutNow() + 14 end
		if heard > 0 then
			y = y + 20
			s.heard:SetPoint("TOPLEFT", content, "TOPLEFT", PAD, -y)
			y = y + s.heard:LayoutNow() + 14
		end
		clip:Set(#list + heard > 0 and y or 1)
		shown(s.empty, #list + heard == 0)
		if #list + heard == 0 then
			local e = s.empty
			e.pulse:Start()
			e.watch.dungeon = one and one.id
			if found and not only then
				e.title:SetText(W.Lf("No dungeon called %s", text_))
				e.sub:SetText(W.L["Try a shorter word, like ZF, BRD or Scarlet."])
				e.watch:Hide()
			else
				e.title:SetText(one and W.Lf("No tank for %s right now", one.name) or W.L["No tanks online yet"])
				e.sub:SetText(W.L["Tanks show up here when they open in TankMe."])
				shown(e.watch, one ~= nil or W.CanTank())
				e.watch:SetLabel(one and (W.db.watch[one.id] and W.L["We'll tell you when one opens"] or W.L["Tell me when a tank opens"])
					or W.L["Tank yourself"])
			end
		else
			s.empty.pulse:Stop()
		end
	end

	function s.update()
		UI.UpdateHomeMap(s.map)
		shown(s.live, W.ride ~= nil)
		if W.ride then s.live:SetLabel(W.Lf("Your run: %s", W.DungeonName(W.ride.dungeon))) end
		shown(s.where, not ui.list)
		shown(page, ui.list)
		if ui.list then updateList() else s.where.update() end
	end
	return s
end
