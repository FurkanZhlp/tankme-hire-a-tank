-- TankMe: the Tank tab: your price, your dungeons, who wants you. GPL-3.0-only (see LICENSE).
-- Contains code from Wuber 2.9.31 by Anita Lift (GPL-3.0-only; UI/Driver/Build), changed and extended for TankMe in December 2026.
local _, W = ...
local T, UI = W.Theme, W.UI
local A, Try = T.Animate, T.Try
local K, ui = UI.K, UI.state
local safe, shown, money = K.safe, K.shown, K.money
local PAD, SLOT_W, STRIP_H, SLOT_H, PILL_H, ROW_IN, GAP = 10, 340, 34, 72, 34, 6, 6
local HERO_H = SLOT_H + 4 + PILL_H + ROW_IN
local ROW_H, MAX_ROWS = 48, 20

---------------------------------------------------------------------------
-- The big card's fill: the accent, bright at the left, darker towards the foot
---------------------------------------------------------------------------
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
local LOOK = { go = { "cta", 0.5, "ctaLight", 0.95, 1 }, wait = { "amber", 0.22, "amber", 0.6, 0.75 }, off = { "cta", 0.16, "ctaLight", 0.35, 0.5 } }
local STATUS = { open = { "Open", "teal" }, busy = { "In a run", "amber" }, paused = { "Paused", "amber" }, closed = { "Closed", "off" } }

local function today(ch)
	local gold, runs, now = 0, 0, date("*t")
	local start = time() - now.hour * 3600 - now.min * 60 - now.sec
	for _, l in ipairs(ch.log) do
		if l.at < start then break end
		gold, runs = gold + l.price, runs + 1
	end
	return gold, runs
end

---------------------------------------------------------------------------
-- The first sheet: what you ask and where you tank
---------------------------------------------------------------------------
local PRICES = { 0, 5000, 10000, 20000, 50000 }
local FIELD_W = 98 -- (room for "100g 50s")
-- What was typed -> copper; nil: nothing typed; false: not a price
local function typed(text)
	text = tostring(text or ""):lower():match("^%s*(.-)%s*$")
	if text == "" then return nil end
	if text == "free" or text == W.L["Free"]:lower() then return 0 end
	local v = W.ParseMoney(text)
	return v and W.CleanPrice(v) or false
end
local function notAPrice() UI.Toast(W.L["Type a price like 2g 50s"], "warn") end

local function buildPrices(body)
	local sh = T.Sheet(body, 484, W.L["Price and dungeons"], { head = UI.HEAD_H })
	local clip = K.scroller(sh.body, "panel")
	clip:SetAllPoints(sh.body)
	local c = clip.content
	local function save() -- the prices changed by hand: everyone hears the new ones
		W.Reprice(true)
		W.BeaconSoon(1)
		sh.Fill()
	end
	local head = T.Text(c, "caption", "muted", "LEFT", "regular")
	head:SetPoint("TOPLEFT", c, "TOPLEFT", K.PAD + 4, -4)
	head:SetText(W.L["What each booking pays you, after the run"])
	sh.mode = T.Segmented(c, {
		{ value = "one", label = W.L["One price"], tip = W.L["Every dungeon costs the same."] },
		{ value = "each", label = W.L["By dungeon"], tip = W.L["You set a price for each dungeon."] },
		{ value = "auto", label = W.L["Auto"], tip = W.L["TankMe works out a price for each dungeon."] },
	}, "one", function(v) W.Char().pricing = v save() clip:To(0) end, K.INNER, 34)
	sh.mode:SetPoint("TOPLEFT", c, "TOPLEFT", K.PAD, -24)
	-- one price, or the one for dungeons without their own
	local quick = {}
	for i, v in ipairs(PRICES) do quick[i] = { value = v, label = money(v) } end
	sh.quick = T.Segmented(c, quick, 0, function(v) W.Char().price = v save() end, K.INNER, 34)
	sh.quick:SetPoint("TOPLEFT", c, "TOPLEFT", K.PAD, -66)
	sh.price = T.Field(c, K.INNER, 34, { max = 14, placeholder = W.L["Another price, like 2g 50s"], onCommit = function(text)
		local v = typed(text)
		if v == false then notAPrice() else W.Char().price = v or 0 end
		save()
	end, onEscape = function() sh.Fill() end })
	sh.suggest = T.Pill(c, W.L["Suggest"], "dark", 92, 34)
	sh.suggest:SetPoint("TOPRIGHT", c, "TOPLEFT", K.PAD + K.INNER, -66)
	safe(sh.suggest, "OnClick", function()
		local ch = W.Char()
		for id in pairs(ch.dungeons) do if W.Dungeon(id) then ch.prices[id] = W.WorkOutPrice(id, "fair") end end
		save()
	end)
	T.Tip(sh.suggest, W.L["Suggest"], W.L["Fills in the prices TankMe would ask. You can change each one."])
	-- the automatic price
	local levels = {}
	for i, l in ipairs({ { "low", "Low" }, { "fair", "Fair" }, { "high", "High" } }) do levels[i] = { value = l[1], label = W.L[l[2]] } end
	sh.auto = T.Segmented(c, levels, "fair", function(v) W.Char().autoLevel = v save() end, K.INNER, 34)
	sh.auto:SetPoint("TOPLEFT", c, "TOPLEFT", K.PAD, -66)
	sh.word = T.Text(c, "caption", "muted", "LEFT", "regular")
	sh.word:SetPoint("TOPLEFT", c, "TOPLEFT", K.PAD + 4, -108)
	sh.word:SetWidth(K.INNER - 8)
	T.Lines(sh.word, 3)
	-- the dungeons, the ones for your level first
	sh.group = T.RowGroup(c, K.INNER)
	T.RowHeading(c, W.L["Dungeons you tank"], sh.group)
	local level, order = W.PlayerLevel(), {}
	for _, d in ipairs(W.DungeonsFor(level)) do order[#order + 1] = d end
	for _, d in ipairs(W.DUNGEONS) do if not W.FitsLevel(d, level) then order[#order + 1] = d end end
	sh.rows = {}
	local function nextField(from)
		for i = 1, #sh.rows do
			local r = sh.rows[(from + i - 1) % #sh.rows + 1]
			if r.field and r.field:IsShown() then
				r.field.edit:SetFocus()
				local top, at = c:GetTop(), r:GetTop()
				if top and at then clip:To(top - at - 60) end -- (never typing into a row that can't be seen)
				return
			end
		end
	end
	for i, d in ipairs(order) do
		local r = sh.group:Row({
			title = K.shortName(d.id), sub = "", right = "switch", on = false, tip = false,
			onChange = function(on)
				W.Char().dungeons[d.id] = on or nil
				W.Reprice()
				W.BeaconSoon(1)
				sh.Fill()
			end,
		})
		r.dungeon = d.id
		r.about = (W.DungeonLevels(d.id) and W.Lf("Level %s", W.DungeonLevels(d.id)) .. " · " or "") .. d.zone
		r.cost = T.Text(r, "body", "gold", "RIGHT", "bold")
		r.cost:SetPoint("RIGHT", r.switch, "LEFT", -10, 0)
		function r.Field(self)
			if not self.field then
				self.field = T.Field(self, FIELD_W, 28, { max = 12, placeholder = "-", onCommit = function(text)
					local v = typed(text)
					if v == false then notAPrice() else W.Char().prices[d.id] = v end
					save()
				end, onEscape = function() sh.Fill() end })
				self.field:SetPoint("RIGHT", self.switch, "LEFT", -8, 0)
				safe(self.field.edit, "OnTabPressed", function() nextField(i) end)
			end
			return self.field
		end
		sh.rows[i] = r
	end
	sh:MainButton(W.L["Done"], function()
		sh.price.edit:ClearFocus()
		for _, r in ipairs(sh.rows) do if r.field then r.field.edit:ClearFocus() end end
		sh:Close()
	end)
	local function fillRow(r, ch, mode)
		local id = r.dungeon
		local on = ch.dungeons[id] == true
		r.switch:SetOn(on)
		local field, cost = on and mode == "each", on and mode == "auto"
		shown(r.cost, cost)
		if cost then r.cost:SetText(money(W.MyPrice(id))) end
		if field then
			local f = r:Field()
			local own = tonumber(ch.prices[id])
			f.hint:SetText(money(W.CleanPrice(ch.price)))
			if not f.focused then f:SetText(own and money(W.CleanPrice(own)) or "") end
			f:Show()
		elseif r.field then r.field:Hide() end
		local about = r.about
		if on and mode ~= "one" then
			local market, count = W.MarketPrice(id)
			about = count > 0 and W.Plural(count, "%d other asks %s", "%d others ask about %s", money(W.CleanPrice(market)))
				or mode == "auto" and W.Lf("About %d minutes", W.RunMinutes(id))
				or W.DungeonLevels(id) and W.Lf("Level %s", W.DungeonLevels(id)) or about
		end
		r.rightW = 44 + ((field or cost) and FIELD_W + 8 or 0)
		r:SetSub(about)
	end
	function sh.Fill()
		local ch = W.Char()
		local mode = ch.pricing
		sh.mode:SetValue(mode)
		shown(sh.quick, mode == "one") shown(sh.price, mode ~= "auto") shown(sh.suggest, mode == "each") shown(sh.auto, mode == "auto")
		sh.quick:SetValue(ch.price)
		sh.auto:SetValue(ch.autoLevel)
		sh.price:SetWidth(mode == "each" and K.INNER - 100 or K.INNER)
		sh.price:SetPoint("TOPLEFT", c, "TOPLEFT", K.PAD, mode == "each" and -66 or -108)
		if not sh.price.focused then sh.price:SetText(ch.price > 0 and W.Money(ch.price) or "") end
		shown(sh.word, mode ~= "one")
		sh.word:SetText(mode == "each" and W.L["The price above counts for every dungeon whose own box is empty."]
			or W.L["From the length and level of the dungeon, what other tanks ask and how many look for one. Checked again every 5 minutes."])
		T.LayoutsHeld(function() for _, r in ipairs(sh.rows) do fillRow(r, ch, mode) end end)
		local y = (mode == "one" and 142 or 108 + math.ceil(sh.word:GetStringHeight() or 14)) + 34
		sh.group:SetPoint("TOPLEFT", c, "TOPLEFT", K.PAD, -y)
		sh.listY = y
		clip:Set(y + sh.group:LayoutNow() + 14)
		UI.Refresh()
	end
	-- the automatic prices move while the sheet is open
	function sh.Prices()
		local ch = W.Char()
		if not sh.open or ch.pricing ~= "auto" then return end
		T.LayoutsHeld(function() for _, r in ipairs(sh.rows) do fillRow(r, ch, "auto") end end)
		clip:Set(sh.listY + sh.group:LayoutNow() + 14) -- (a longer line under a name makes its row taller)
	end
	function sh.Start()
		W.Reprice()
		sh.Fill()
		sh:Open()
		clip:To(0)
	end
	sh.onClose = function() UI.Refresh() end
	return sh
end

---------------------------------------------------------------------------
-- The second sheet: how you tank
---------------------------------------------------------------------------
local function buildHow(body)
	local sh = T.Sheet(body, 470, W.L["How you tank"], { head = UI.HEAD_H })
	local clip = K.scroller(sh.body, "panel")
	clip:SetAllPoints(sh.body)
	local c = clip.content
	-- the way you pull
	local ways = {}
	for i, id in ipairs(W.STYLE_ORDER) do ways[i] = { value = id, label = W.L[W.STYLES[id].name] } end
	sh.style = T.Segmented(c, ways, "steady", function(v) W.Char().style = v W.BeaconSoon(1) sh.Fill() end, K.INNER, 34)
	sh.style:SetPoint("TOPLEFT", c, "TOPLEFT", K.PAD, -4)
	local way = T.Text(c, "caption", "muted", "LEFT", "regular")
	way:SetPoint("TOPLEFT", c, "TOPLEFT", K.PAD + 4, -44)
	local function words(key, max, hint, y)
		local f = T.Field(c, K.INNER, 34, { max = max, placeholder = hint, onCommit = function(text)
			W.Char()[key] = W.Clean(text, max)
			W.BeaconSoon(1)
		end, onEscape = function() sh.Fill() end })
		f:SetPoint("TOPLEFT", c, "TOPLEFT", K.PAD, -y)
		return f
	end
	sh.reserve = words("reserve", 30, W.L["Loot you keep, like Ironfoe (optional)"], 70)
	sh.note = words("note", 40, W.L["A few words for players (optional)"], 112)
	sh.how = T.RowGroup(c, K.INNER)
	sh.how:SetPoint("TOPLEFT", c, "TOPLEFT", K.PAD, -162)
	sh.traits = {}
	local function trait(key, name, sub)
		local r = sh.how:Row({ title = name, sub = sub, right = "switch", on = false, tip = false, onChange = function(on)
			W.Char()[key] = on
			W.BeaconSoon(1)
			UI.Refresh()
		end })
		r.key = key
		sh.traits[#sh.traits + 1] = r
	end
	trait("keepHealer", W.L["Keep a place for a healer"], W.L["Damage can't take the last one"])
	for _, t in ipairs(W.TRAITS) do trait(t.key, W.L[t.name]) end
	sh:MainButton(W.L["Done"], function() sh.note.edit:ClearFocus() sh.reserve.edit:ClearFocus() sh:Close() end)
	function sh.Fill()
		local ch = W.Char()
		sh.note:SetText(ch.note)
		sh.reserve:SetText(ch.reserve)
		sh.style:SetValue(ch.style)
		way:SetText(W.L[(W.STYLES[ch.style] or W.STYLES.steady).tip])
		for _, r in ipairs(sh.traits) do r.switch:SetOn(ch[r.key] == true) end
		UI.Refresh()
	end
	function sh.Start()
		sh.Fill()
		sh:Open()
		clip:Set(162 + sh.how:LayoutNow() + 14)
		clip:To(0)
	end
	sh.onClose = function() UI.Refresh() end
	return sh
end

---------------------------------------------------------------------------
-- What a player's row says and does
---------------------------------------------------------------------------
local ROW_STATE = {
	waiting = { "wants you", "accent", "Accept" }, accepted = { "accepted", "accent", "Invite" }, invited = { "invited", "amber", "Again" },
	joined = { "in your group", "teal" },
}
local function act(c)
	if c.state == "waiting" then W.Accept(c.id)
	elseif c.state == "accepted" and c.size == 1 or c.state == "invited" and c.size == 1 then
		if W.InGroup() and not W.IsLeader() then UI.Toast(W.L["Only your group's leader can invite"], "warn") return end
		W.InviteCustomer(c.id)
	end
end
local function buildRow(v)
	local r = CreateFrame("Frame", nil, v.queue)
	r:SetSize(SLOT_W, ROW_H)
	T.FlatCard(r, T.Rounded(r, "card", 14, "BACKGROUND", 0), {})
	r.ring = T.Circle(r, 34, "accent", "ARTWORK", 0)
	r.ring:SetPoint("LEFT", r, "LEFT", 9, 0)
	r.disc = T.Circle(r, 32, "panel", "ARTWORK", 1)
	r.disc:SetPoint("CENTER", r.ring, "CENTER")
	r.sign = T.Icon(r, "sign_damage", 17, "white", "OVERLAY")
	r.sign:SetPoint("CENTER", r.ring, "CENTER")
	r.initial = T.Text(r, "body", "white", "CENTER", "bold", "OVERLAY")
	r.initial:SetPoint("CENTER", r.ring, "CENTER")
	r.name = T.Text(r, "body", "white", "LEFT", "bold")
	r.name:SetPoint("TOPLEFT", r, "TOPLEFT", 54, -8)
	r.name:SetWidth(150)
	T.Fit(r.name)
	-- the score of what they wear (of a group: its leader); a click on it, or on their name, shows the pieces
	r.gear = T.Text(r, "caption", "accent", "LEFT", "bold")
	r.gear:SetPoint("LEFT", r.name, "RIGHT", 6, 0)
	r.look = CreateFrame("Button", nil, r)
	r.look:SetPoint("TOPLEFT", r, "TOPLEFT", 4, -4)
	r.look:SetPoint("BOTTOMLEFT", r, "BOTTOMLEFT", 4, 4)
	r.look:SetWidth(206)
	r.look:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	safe(r.look, "OnEnter", function() if (r.score or 0) > 0 then r.gear:SetTextColor(T.RGB("white")) end end)
	safe(r.look, "OnLeave", function() r.gear:SetTextColor(T.RGB("accent")) end)
	safe(r.look, "OnClick", function(_, button)
		local who = r.customer
		if not who then return end
		if button == "RightButton" then
			if W.HideCustomer(who.id) then UI.Toast(W.Lf("%s is hidden from you. Settings can undo it.", W.ShowName(who.name)), "info") end
		elseif r.score > 0 then v.ShowGear(who) end
	end)
	T.Tip(r.look, function() return r.customer and W.ShowName(r.customer.name) end, function()
		local c, lines = r.customer, {}
		if not c then return nil end
		if r.score > 0 then
			lines[1] = c.size > 1 and W.Lf("The group's leader has gear score %d. Click to see what they wear.", r.score)
				or W.Lf("Gear score %d. Click to see what they wear.", r.score)
		end
		if c.state ~= "joined" then lines[#lines + 1] = W.L["Right-click to turn them down and never hear from them again."] end
		return table.concat(lines, "\n")
	end)
	r.what = T.Text(r, "caption", "muted", "LEFT", "regular")
	r.what:SetPoint("TOPLEFT", r, "TOPLEFT", 54, -27)
	r.what:SetWidth(170)
	T.Fit(r.what)
	r.no = T.RoundButton(r, "close", 28, "raised")
	r.no:SetPoint("RIGHT", r, "RIGHT", -8, 0)
	safe(r.no, "OnClick", function() if r.customer then W.Decline(r.customer.id) end end)
	T.Tip(r.no, W.L["Turn down"], W.L["This player is told you can't take them."])
	r.go = T.Pill(r, "", "primary", 70, 28)
	r.go:SetPoint("RIGHT", r.no, "LEFT", -6, 0)
	safe(r.go, "OnClick", function() if r.customer then act(r.customer) end end)
	function r.Fill(self, c)
		self.customer = c
		local st = ROW_STATE[c.state]
		self.ring:SetVertexColor(T.RGB(st[2]))
		self.initial:SetText(c.size > 1 and tostring(c.size) or "")
		shown(self.sign, c.size == 1)
		T.SetIcon(self.sign, K.ROLE_SIGN[c.role])
		local cr, cg, cb = K.classColour(c.class)
		self.sign:SetVertexColor(cr * 0.6 + 0.4, cg * 0.6 + 0.4, cb * 0.6 + 0.4)
		self.name:SetText(W.ShowName(c.name))
		-- (the sign shows the role, or how many they are)
		local who = c.size == 1 and W.Lf("%s %d", K.className(c.class), c.level) or c.healer and W.L["with a healer"]
		self.what:SetText(money(c.price) .. " · " .. K.shortName(c.dungeon) .. (who and " · " .. who or "")) -- (what counts most comes first: the end can be cut)
		local label = st[3]
		if c.size > 1 and c.state ~= "waiting" then label = nil end
		shown(self.go, label ~= nil)
		if label then self.go:SetLabel(W.L[label]) self.go:SetStyle(c.state == "invited" and "dark" or "primary") end
		shown(self.no, c.state ~= "joined")
		self.score = c.gear
		self.gear:SetText(self.score > 0 and W.Lf("GS %d", self.score) or "")
		local room = (label and 160 or 230) - (self.score > 0 and 6 + math.ceil(T.FitWidth(nil, self.gear:GetText(), "caption", "bold") or 40) or 0)
		self.name:SetWidth(self.score > 0 and math.min(room, math.ceil(T.FitWidth(nil, W.ShowName(c.name), "body", "bold") or room) + 2) or room)
		self.what:SetWidth(label and 172 or 230)
		self:Show()
		T.RefreshTip(self.look) -- (the row can hold somebody else now)
	end
	return r
end

---------------------------------------------------------------------------
-- The first look: what tanking here means
---------------------------------------------------------------------------
local function buildWelcome(body, start)
	local w = CreateFrame("Frame", nil, body)
	w:SetAllPoints(body)
	w.art = T.Tex(w, "badge", "ARTWORK")
	w.art:SetSize(88, 88)
	w.art:SetPoint("TOP", w, "TOP", 0, -52)
	w.title = T.Text(w, "title", "white", "CENTER", "bold")
	w.title:SetPoint("TOP", w.art, "BOTTOM", 0, -14)
	w.title:SetText(W.L["Tank with TankMe"])
	w.sub = T.Text(w, "body", "muted", "CENTER", "regular")
	w.sub:SetPoint("TOP", w.title, "BOTTOM", 0, -6)
	w.sub:SetWidth(300)
	T.Lines(w.sub, 2)
	w.sub:SetText(W.L["Players find you, you pick who comes along."])
	for i, line in ipairs({ "Your price, your dungeons, your pace", "One click takes, the next one invites", "Ready check, pull timer, party calls" }) do
		local y = -244 - (i - 1) * 34
		local d = T.Circle(w, 24, { T.C.accent[1], T.C.accent[2], T.C.accent[3], 0.2 }, "ARTWORK")
		d:SetPoint("LEFT", w, "TOPLEFT", 44, y)
		T.Icon(w, "check", 13, "accent", "OVERLAY"):SetPoint("CENTER", d, "CENTER")
		local t = T.Text(w, "body", "white", "LEFT", "medium")
		t:SetPoint("LEFT", d, "RIGHT", 12, 0)
		t:SetText(W.L[line])
	end
	local need = T.Card(w, 336, 74, { colour = "card", radius = 16, shadow = false })
	need:SetPoint("TOP", w, "TOP", 0, -354)
	need.icon = T.Icon(need, "ride", 26, "accent", "ARTWORK")
	need.icon:SetPoint("LEFT", need, "LEFT", 18, 0)
	need.head = T.Text(need, "body", "white", "LEFT", "bold")
	need.head:SetPoint("TOPLEFT", need, "TOPLEFT", 60, -16)
	need.head:SetText(W.L["What you need"])
	need.body = T.Text(need, "sub", "muted", "LEFT", "regular")
	need.body:SetPoint("TOPLEFT", need.head, "BOTTOMLEFT", 0, -4)
	need.body:SetWidth(262)
	T.FitOrWrap(need.body)
	need.body:SetText(W.L["A shield, or bear form, and a steady hand"])
	w.go = T.MainButton(w, W.L["Set up tanking"])
	safe(w.go, "OnClick", start)
	return w
end

---------------------------------------------------------------------------
-- The console
---------------------------------------------------------------------------
function UI.build.Tank(body)
	local s = {}
	local sheets = {}
	local function openPrices()
		sheets.prices = sheets.prices or buildPrices(body)
		sheets.prices.Start()
	end
	local function openHow()
		sheets.how = sheets.how or buildHow(body)
		sheets.how.Start()
	end
	s.sheets, s.OpenPrices, s.OpenHow = sheets, openPrices, openHow
	s.welcome = buildWelcome(body, function()
		local ch = W.Char()
		ch.setUp = true
		if next(ch.dungeons) == nil then for _, d in ipairs(W.DungeonsFor(W.PlayerLevel(), 3)) do ch.dungeons[d.id] = true end end
		UI.RefreshNow()
		openPrices()
	end)
	local v = CreateFrame("Frame", nil, body)
	v:SetAllPoints(body)
	s.view = v
	v.title = T.Text(v, "display", "white", "LEFT", "bold")
	v.title:SetPoint("TOPLEFT", v, "TOPLEFT", K.PAD, -12)
	v.title:SetText(W.L["Tank"])
	local top = 50
	-- the status line
	local st = CreateFrame("Frame", nil, v)
	st:SetPoint("TOPLEFT", v, "TOPLEFT", PAD, -top) st:SetPoint("TOPRIGHT", v, "TOPRIGHT", -PAD, -top)
	st:SetHeight(STRIP_H)
	st.dot = T.Circle(st, 10, "off", "ARTWORK")
	st.dot:SetPoint("LEFT", st, "LEFT", 4, 0)
	st.word = T.Text(st, "body", "white", "LEFT", "bold")
	st.word:SetPoint("LEFT", st.dot, "RIGHT", 8, 0)
	local fare = CreateFrame("Button", nil, st)
	fare:SetPoint("LEFT", st.word, "RIGHT", 8, 0)
	fare:SetSize(150, 26)
	fare:RegisterForClicks("LeftButtonUp")
	fare.fill = T.PillFill(fare, "card", 26, "BACKGROUND", 0)
	fare.text = T.Text(fare, "body", "white", "LEFT", "regular")
	fare.text:SetPoint("LEFT", fare, "LEFT", 10, 0)
	T.Fit(fare.text)
	fare.chev = T.Icon(fare, "chevron", 9, "muted", "OVERLAY")
	fare.chev:SetPoint("RIGHT", fare, "RIGHT", -8, 0)
	safe(fare, "OnEnter", function(self) self.fill:SetColor("hover") end)
	safe(fare, "OnLeave", function(self) self.fill:SetColor("card") end)
	T.Press(fare, { fill = fare.fill })
	safe(fare, "OnClick", openPrices)
	T.Tip(fare, W.L["Price and dungeons"], W.L["What a booking pays you and where you tank. Click to change them."])
	st.runs = T.Text(st, "body", "muted", "RIGHT", "regular")
	st.runs:SetPoint("RIGHT", st, "RIGHT", -2, 0)
	st.gold = T.Text(st, "heading", "gold", "RIGHT", "bold")
	st.gold:SetPoint("RIGHT", st.runs, "LEFT", -3, 0)
	local line = T.Line(v, "line", 0.7)
	line:SetHeight(1)
	line:SetPoint("TOPLEFT", v, "TOPLEFT", PAD, -(top + STRIP_H + 2)) line:SetPoint("TOPRIGHT", v, "TOPRIGHT", -PAD, -(top + STRIP_H + 2))

	-- the big card
	local hero = CreateFrame("Button", nil, v)
	hero:SetPoint("TOPLEFT", v, "TOPLEFT", PAD, -(top + STRIP_H + GAP + 4))
	hero:SetSize(SLOT_W, HERO_H)
	hero.glow = T.StateGlow(hero, "accent", 1, 14)
	hero.rim = T.Rounded(hero, "glow", 17, "BACKGROUND", -2, 1.5)
	hero.bg = T.Rounded(hero, "hover", 16, "BACKGROUND", 0)
	hero.fill = heroFill(hero, SLOT_W, HERO_H, 16)
	hero.shine = T.Tex(hero, "shimmer", "ARTWORK")
	hero.shine:SetSize(90, HERO_H - 6)
	hero.shine:SetPoint("LEFT")
	hero.shine:Hide()
	hero.guard = T.Tex(hero, "guard", "ARTWORK", 1)
	hero.guard:SetSize(62, 62)
	hero.guard:SetPoint("TOPLEFT", hero, "TOPLEFT", 10, -8)
	hero.title = T.Text(hero, "display", "white", "LEFT", "bold")
	hero.title:SetPoint("TOPLEFT", hero, "TOPLEFT", 80, -14)
	hero.title:SetWidth(SLOT_W - 92)
	T.Fit(hero.title)
	hero.sub = T.Text(hero, "sub", "white", "LEFT", "medium")
	hero.sub:SetPoint("TOPLEFT", hero, "TOPLEFT", 81, -47)
	hero.sub:SetWidth(SLOT_W - 92)
	T.Fit(hero.sub)
	hero:RegisterForClicks("LeftButtonUp")
	local function openShop()
		local ok = W.OpenService()
		if not ok then openPrices() UI.Toast(W.L["Pick at least one dungeon first"], "info") else W.Sound("open") end
		UI.Refresh()
	end
	safe(hero, "OnClick", function()
		local p = W.TankPlan()
		if p.act == "open" then openShop()
		elseif p.act == "accept" or p.act == "invite" then act(p.customer)
		elseif p.act == "idle" and #v.names == 0 then openPrices()
		elseif p.act == "join" then W.AcceptInvite()
		elseif p.act == "finish" then if W.FinishRun() then W.Sound("coin") UI.Toast(W.L["Run finished. Good tanking!"], "check") end end
	end)
	T.Tip(hero, W.L["The big button"], W.L["Always the next thing to do: open, take a player, invite them, finish the run."])
	T.Press(hero, { paint = function(self) self.bg:SetColor(self.tankmePressed and "line" or "hover") end })
	local pw = (SLOT_W - 2 * ROW_IN - 2 * 6) / 3
	local function control(i, label, tip, fn)
		local p = T.Pill(hero, label, "dark", pw, PILL_H)
		p:SetPoint("BOTTOMLEFT", hero, "BOTTOMLEFT", ROW_IN + (i - 1) * (pw + 6), ROW_IN)
		p:SetFrameLevel(hero:GetFrameLevel() + 3)
		safe(p, "OnClick", function(self) if not self.inactive then fn() end end)
		T.Tip(p, function(self) return self.label:GetText() end, tip)
		return p
	end
	v.open = control(1, W.L["Open"], W.L["Open: players see you and can book you. Close: you leave the list."], function()
		if W.service.open then W.CloseService() W.Sound("close") else openShop() end
	end)
	v.pause = control(2, W.L["Pause"], W.L["Take nobody new for now. The ones you accepted stay."], function() W.PauseService(not W.service.paused) end)
	v.ad = control(3, W.L["Advertise"], W.L["Writes a line for the LookingForGroup channel into your chat box. You press Enter to send it."], function()
		local names = {}
		for _, d in ipairs(W.DUNGEONS) do if W.Char().dungeons[d.id] and #names < 3 then names[#names + 1] = d.name end end
		local msg = W.Lf("Tank LFG: %s. Book me in the addon TankMe - Hire a Tank, or whisper.", table.concat(names, ", "))
		K.advert(msg)
	end)
	v.hero = hero

	-- the players and the business rows, on one scrolled page
	local clip = K.scroller(v)
	clip:SetPoint("TOPLEFT", v, "TOPLEFT", 0, -(top + STRIP_H + GAP + 4 + HERO_H + 10))
	clip:SetPoint("BOTTOMRIGHT", v, "BOTTOMRIGHT", 0, 0)
	local c = clip.content
	v.queue = c
	function v.ShowGear(customer) UI.ShowGear(body, customer) end
	v.head = T.Text(c, "heading", "white", "LEFT", "bold")
	v.head:SetPoint("TOPLEFT", c, "TOPLEFT", K.PAD, -2)
	v.head:SetText(W.L["Players"])
	v.count = T.Text(c, "sub", "muted", "RIGHT", "regular")
	v.count:SetPoint("TOPRIGHT", c, "TOPRIGHT", -K.PAD, -6)
	v.empty = CreateFrame("Frame", nil, c)
	v.empty:SetSize(SLOT_W, 64)
	v.empty:SetPoint("TOPLEFT", c, "TOPLEFT", PAD, -30)
	T.FlatCard(v.empty, T.Rounded(v.empty, "card", 14, "BACKGROUND", 0), {})
	local spot = CreateFrame("Frame", nil, v.empty)
	spot:SetSize(28, 28)
	spot:SetPoint("LEFT", v.empty, "LEFT", 20, 0)
	v.empty.pulse = A.Pulse(spot, { size = 56, colour = "magenta", alpha = 0.4, period = 2.6, rings = 2, start = false })
	T.Icon(spot, "ride", 24, "accent", "OVERLAY"):SetPoint("CENTER")
	v.empty.text = T.Text(v.empty, "body", "muted", "LEFT", "regular")
	v.empty.text:SetPoint("LEFT", v.empty, "LEFT", 66, 0)
	v.empty.text:SetWidth(SLOT_W - 84)
	T.FitOrWrap(v.empty.text)
	v.rows = {}
	-- groups that ask for a tank in public chat, with or without TankMe
	v.asked, v.askedRows = T.FlatCard(T.RowGroup(c, SLOT_W)), {}
	v.asked.head = T.RowHeading(c, W.L["Asking in chat"], v.asked)
	-- your shield: the rank, the numbers players see, and whether you are dressed for it
	local sc = T.Card(c, SLOT_W, 166, { colour = "card", radius = 16, shadow = false })
	v.shield = sc
	sc.avatar = K.shield(sc, 64)
	sc.avatar:SetPoint("TOPLEFT", sc, "TOPLEFT", 10, -10)
	sc.rank = T.Text(sc, "title", "white", "LEFT", "bold")
	sc.rank:SetPoint("TOPLEFT", sc, "TOPLEFT", 86, -14)
	sc.bar = T.Bar(sc, SLOT_W - 102, 7, "accent")
	sc.bar:SetPoint("TOPLEFT", sc, "TOPLEFT", 86, -44)
	sc.next = T.Text(sc, "caption", "muted", "LEFT", "regular")
	sc.next:SetPoint("TOPLEFT", sc, "TOPLEFT", 86, -57)
	sc.next:SetWidth(SLOT_W - 100)
	sc.tough = K.tough(sc, SLOT_W - 24, 46, function() UI.ShowGear(body) end)
	sc.tough:SetPoint("TOPLEFT", sc, "TOPLEFT", 12, -82)
	sc.lamps = {}
	for i = 1, 4 do
		local l = CreateFrame("Frame", nil, sc)
		l:SetSize(80, 20)
		l.dot = T.Circle(l, 8, "teal", "ARTWORK")
		l.dot:SetPoint("LEFT")
		l.text = T.Text(l, "caption", "white", "LEFT", "medium")
		l.text:SetPoint("LEFT", l, "LEFT", 13, 0)
		sc.lamps[i] = l
	end
	local biz = T.FlatCard(T.RowGroup(c, SLOT_W))
	v.biz = biz
	v.bizHead = T.RowHeading(c, W.L["Your business"], biz)
	v.where = biz:Row({ title = W.L["Price and dungeons"], icon = "coin", right = "chevron", onClick = openPrices, tip = false })
	v.how = biz:Row({ title = W.L["How you tank"], icon = "ride", right = "chevron", onClick = openHow, tip = false })
	v.earned = biz:Row({ title = W.L["Earned"], icon = "trophy", right = "price", value = "", tip = { body = W.L["The prices of every booking you finished. TankMe counts what was agreed, not what was traded."] } })
	v.rated = biz:Row({ title = W.L["Your stars"], icon = "star", right = "value", value = "", tip = { body = W.L["What players gave you after a run."] } })
	v.last = biz:Row({ title = W.L["Last player"], icon = "clock", right = "value", value = "", tip = false })

	local function sweep()
		if T.FxLevel() == "off" then return end
		local travel = SLOT_W - 90
		hero.shine:Show()
		T.Glide(hero.shine, 0.65, function(_, k)
			hero.shine:SetPoint("LEFT", hero, "LEFT", travel * k, 0)
			hero.shine:SetAlpha(0.25 * math.sin(math.pi * k))
		end, function() hero.shine:Hide() end, "LINEAR")
	end

	local function words(p)
		local who = p.customer and W.ShowName(p.customer.name)
		local c_ = p.customer
		if p.act == "open" then return W.L["Open for players"], W.L["You're not on the list yet"] end
		if p.act == "accept" then return W.Lf("Take %s", who), (c_.size > 1 and W.Lf("Group of %d", c_.size) or W.Lf("%s %d", K.className(c_.class), c_.level)) .. (c_.gear > 0 and " · " .. W.Lf("GS %d", c_.gear) or "") .. " · " .. K.shortName(c_.dungeon) end
		if p.act == "invite" then return W.Lf("Invite %s", who), W.L["Accepted: bring them into your group"] end
		if p.act == "join" then return W.Lf("Join %s", who), W.L["Their group invited you"] end
		if p.act == "wait" then return W.Lf("Waiting for %s", who), c_.size > 1 and W.L["They invite you to their group"] or W.L["Your invite is with them"] end
		if p.act == "finish" then return W.L["Finish the run"], W.Plural(p.count, "%d booking with you. Click when it's over.", "%d bookings with you. Click when it's over.") end
		if #v.names == 0 then return W.L["No dungeon picked"], W.L["Pick one, and players can book you again"] end
		if W.service.paused then return W.L["Paused"], W.L["Nobody new can book you"] end
		return W.L["Waiting for players"], W.Lf("Open for %s", W.Plural(#v.names, "%d dungeon", "%d dungeons"))
	end

	function s.update()
		local ch = W.Char()
		shown(s.welcome, not ch.setUp)
		shown(v, ch.setUp)
		if not ch.setUp then return end
		if sheets.prices then sheets.prices.Prices() end
		v.names = {}
		for _, d in ipairs(W.DUNGEONS) do if ch.dungeons[d.id] then v.names[#v.names + 1] = d.name end end
		local state = W.TankState()
		local look = STATUS[state]
		st.dot:SetVertexColor(T.RGB(look[2]))
		st.word:SetText(W.L[look[1]])
		st.word:SetTextColor(T.RGB(state == "closed" and "muted" or "white"))
		local gold, runs = today(ch)
		local earned, count = gold > 0 and W.Money(gold) or "0g", "(" .. runs .. ")"
		st.gold:SetText(earned)
		st.runs:SetText(count)
		-- what is asked, in the room between the state and today's gold: first the number of dungeons goes, then the word Auto
		local lo, hi = W.MyPrices()
		local asks = money(lo) .. (hi > lo and " - " .. money(hi) or "")
		local function wide(text, size, weight) return math.ceil(T.FitWidth(nil, text, size or "body", weight or "regular")) end
		local room = SLOT_W - 22 - wide(W.L[look[1]], "body", "bold") - 8 - 32 - 8 - wide(earned, "heading", "bold") - 3 - wide(count) - 2
		local auto, places = ch.pricing == "auto" and W.L["Auto"] .. " " or "", ", " .. W.Plural(#v.names, "%d dungeon", "%d dungeons")
		if wide(auto .. asks .. places) > room then places = "" end
		if wide(auto .. asks .. places) > room then auto = "" end
		local width = math.min(room, wide(auto .. asks .. places))
		fare.text:SetWidth(width + 2)
		fare.text:SetText(T.Code("gold") .. auto .. asks .. "|r" .. places)
		fare:SetWidth(width + 32)
		local p = W.TankPlan()
		local t1, t2 = words(p)
		hero.title:SetText(t1)
		hero.sub:SetText(t2)
		local l = LOOK[p.colour] or LOOK.off
		hero.glow:SetColor(l[1], l[2])
		hero.rim:SetColor(l[3], l[4])
		hero.fill:Paint(l[5])
		local due = p.colour == "go" and p.customer and p.act .. p.customer.id
		if due and s.due ~= due then sweep() end
		s.due = due
		v.open:SetLabel(W.service.open and W.L["Close"] or W.L["Open"])
		v.open:SetStyle(W.service.open and "dark" or "primary")
		v.pause:SetLabel(W.service.paused and W.L["Resume"] or W.L["Pause"])
		v.pause:SetActive(W.service.open)

		local n = 0
		local y = 30
		for _, q in ipairs(W.queue) do
			if ROW_STATE[q.state] and n < MAX_ROWS then
				n = n + 1
				local r = v.rows[n] or buildRow(v)
				v.rows[n] = r
				r:SetPoint("TOPLEFT", c, "TOPLEFT", PAD, -y)
				r:Fill(q)
				y = y + ROW_H + 8
			end
		end
		for i = n + 1, #v.rows do v.rows[i].customer = nil v.rows[i]:Hide() end
		v.count:SetText(n > 0 and tostring(n) or "")
		shown(v.empty, n == 0)
		if n == 0 then
			v.empty.text:SetText(state == "closed" and W.L["Open, and players who need a tank can book you"]
				or not W.Wire.Online() and W.L["Not connected to TankMe's network. Trying again."]
				or #v.names == 0 and W.L["You're on nobody's list: no dungeon is switched on"]
				or W.L["You're on the list. Players who book you show up here."])
			if state ~= "closed" then v.empty.pulse:Start() else v.empty.pulse:Stop() end
			y = y + 64 + 8
		else v.empty.pulse:Stop() end
		v.where:SetSub(#v.names > 0 and table.concat(v.names, ", ", 1, math.min(2, #v.names)) .. (#v.names > 2 and W.Lf(" and %d more", #v.names - 2) or "") or W.L["None yet"])
		v.how:SetSub(W.L[(W.STYLES[ch.style] or W.STYLES.steady).long] .. (ch.reserve ~= "" and " · " .. W.Lf("Keeps %s", ch.reserve) or ""))
		local sum = 0
		for _, e in ipairs(ch.log) do sum = sum + e.price end
		v.earned:SetValue(sum > 0 and W.Money(sum) or "0g")
		v.earned:SetSub(W.Plural(ch.runCount, "%d run", "%d runs"))
		v.rated:SetValue(ch.starCount > 0 and string.format("%.1f", W.TankRating()) or W.L["None yet"])
		v.rated:SetSub(W.Plural(ch.starCount, "%d rating", "%d ratings"))
		local e = ch.log[1]
		v.last:SetShown(e ~= nil)
		if e then
			v.last:SetValue(e.stars and W.Plural(e.stars, "%d star", "%d stars") or "")
			v.last:SetSub(W.ShowName(e.name) .. " · " .. W.DungeonName(e.dungeon))
		end
		local asked = K.heardRows(v.asked, v.askedRows, W.db.listenChat and W.Heard("group", ch.dungeons) or {}, 6)
		shown(v.asked.head, asked > 0)
		if asked > 0 then
			y = y + 24
			v.asked:SetPoint("TOPLEFT", c, "TOPLEFT", PAD, -y)
			y = y + v.asked:LayoutNow()
		end
		y = y + 8
		local rank, nxt = W.Rank(ch.runCount)
		local my = W.MyStats()
		sc:SetPoint("TOPLEFT", c, "TOPLEFT", PAD, -y)
		sc.avatar:Set(W.PlayerClass(), ch.runCount)
		sc.rank:SetText(W.L[rank.name])
		sc.bar:SetValue(nxt and (ch.runCount - rank.from) / (nxt.from - rank.from) or 1)
		sc.next:SetText(nxt and W.Plural(nxt.from - ch.runCount, "%d run to %s", "%d runs to %s", W.L[nxt.name]) or W.L["The highest rank"])
		sc.tough:Set(my.hp, my.armour, my.defence, W.SharedScore())
		local kit, x = W.KitCheck(), 14
		for i, l in ipairs(sc.lamps) do
			local k = kit[i]
			shown(l, k ~= nil)
			if k then
				l.dot:SetVertexColor(T.RGB(k.ok and "teal" or "amber"))
				l.text:SetText(k.text)
				l.text:SetTextColor(T.RGB(k.ok and "white" or "amber"))
				l:SetPoint("TOPLEFT", sc, "TOPLEFT", x, -137)
				x = x + 13 + math.ceil(T.MeasureText(k.text, "caption", "medium")) + 14
			end
		end
		local tall = #kit > 0 and 166 or 140
		sc:SetHeight(tall)
		y = y + tall + 30
		biz:SetPoint("TOPLEFT", c, "TOPLEFT", PAD, -y)
		clip:Set(y + biz:LayoutNow() + 14)
	end
	T.OnTheme(hero, function() s.due = nil UI.Refresh() end)
	return s
end
