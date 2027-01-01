-- TankMe: measures and small helpers of the app window. GPL-3.0-only (see LICENSE).
-- Contains code from Wuber 2.9.31 by Anita Lift (GPL-3.0-only; UI/Rider/Booking, UI/Rider/Cards), changed and extended for TankMe in December 2026.
local _, W = ...
local T = W.Theme
local Try = T.Try
local UI = {}
W.UI = UI

local K = {
	WIN_W = 360, WIN_H = 600, TOP_H = 56, STATUS_H = 26, HOME_H = 15, BEZEL = 8, ISLAND_W = 92, ISLAND_H = 20,
	PAD = 18, INNER = 324,
	SLICE_CAP = 126,
}
K.BODY_H = K.WIN_H - K.TOP_H
UI.K = K
UI.HEAD_H, UI.TABBAR_H = 56, 56
local shown = nil -- (K.shown, set below)
local ui = { tab = "Find", tabs = {} }
UI.state = ui

function K.safe(frame, script, fn)
	frame:SetScript(script, function(...)
		local ok, err = pcall(fn, ...)
		if not ok then W.Error(script, err) end
	end)
end
function K.shown(region, on) if on then region:Show() else region:Hide() end end
shown = K.shown
function K.clamp(v, lo, hi) return math.max(lo, math.min(hi, v)) end
function K.initial(name)
	local ch = tostring(name or ""):match("^[%z\1-\127\194-\244][\128-\191]*") or "?"
	return #ch == 1 and ch:upper() or ch
end
function K.minutes(sec)
	local m = math.max(1, math.floor((sec or 0) / 60 + 0.5))
	if m >= 60 then return math.floor(m / 60) .. "h " .. (m % 60) .. "m" end
	return m .. "m"
end
local CLASS = { WARRIOR = "Warrior", PALADIN = "Paladin", DRUID = "Druid", HUNTER = "Hunter", MAGE = "Mage", ROGUE = "Rogue",
	PRIEST = "Priest", WARLOCK = "Warlock", SHAMAN = "Shaman" }
function K.className(token)
	local names = LOCALIZED_CLASS_NAMES_MALE
	return type(names) == "table" and names[token] or CLASS[token] or W.L["Tank"]
end
-- A background picture in nine pieces, so its round corners never stretch
function K.nine(frame, path, layer, sub, u1, v0, v1, top, bottom)
	local cap, w = K.SLICE_CAP, K.WIN_W
	local h = (frame:GetHeight() > 0 and frame:GetHeight() or K.WIN_H) + top - bottom
	local ku, kv = u1 / w, (v1 - v0) / h
	local U, V = { 0, cap * ku, (w - cap) * ku, u1 }, { v0, v0 + cap * kv, v1 - cap * kv, v1 }
	local parts, P = {}, {}
	for r = 1, 3 do
		for c = 1, 3 do
			local t = frame:CreateTexture(nil, layer, nil, sub)
			t:SetTexture(path)
			t:SetTexCoord(U[c], U[c + 1], V[r], V[r + 1])
			parts[#parts + 1] = t
			P[r .. c] = t
		end
	end
	P["11"]:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, top)
	P["13"]:SetPoint("TOPRIGHT", frame, "TOPRIGHT", 0, top)
	P["31"]:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 0, bottom)
	P["33"]:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 0, bottom)
	for _, k in ipairs({ "11", "13", "31", "33" }) do P[k]:SetSize(cap, cap) end
	local function between(k, a, b, vertical)
		if vertical then
			P[k]:SetPoint("TOPLEFT", P[a], "BOTTOMLEFT") P[k]:SetPoint("BOTTOMRIGHT", P[b], "TOPRIGHT")
		else
			P[k]:SetPoint("TOPLEFT", P[a], "TOPRIGHT") P[k]:SetPoint("BOTTOMRIGHT", P[b], "BOTTOMLEFT")
		end
	end
	between("12", "11", "13") between("32", "31", "33")
	between("21", "11", "31", true) between("23", "13", "33", true)
	between("22", "21", "23")
	T.RegisterBackdrop(frame, { art = parts, top = top, bottom = bottom, layer = layer, sub = sub, round = { 43, 0.25 } })
	return parts
end

function K.glassBed(name, sheet)
	local M = W.FX and W.FX.Motion
	if M and type(M.GlassBed) == "function" then pcall(M.GlassBed, name, sheet) end
end

-- A person on their shield: the class's colour and sign, a steel rim. Who is no tank stands on a round disc with the first
-- letter of their name, or how many they are.
local HUE = { WARRIOR = { 0.78, 0.61, 0.43 }, PALADIN = { 0.96, 0.55, 0.73 }, DRUID = { 1, 0.49, 0.04 }, HUNTER = { 0.67, 0.83, 0.45 },
	MAGE = { 0.25, 0.78, 0.92 }, ROGUE = { 1, 0.96, 0.41 }, PRIEST = { 0.92, 0.92, 0.92 }, WARLOCK = { 0.53, 0.53, 0.93 }, SHAMAN = { 0, 0.44, 0.87 } }
local SIGN = { WARRIOR = "sign_warrior", PALADIN = "sign_paladin", DRUID = "sign_druid" }
function K.shield(parent, size)
	local a = CreateFrame("Frame", nil, parent)
	a:SetSize(size, size)
	a.fill, a.rim, a.sign = T.Tex(a, "shield_fill", "ARTWORK", 0), T.Tex(a, "shield_rim", "ARTWORK", 1), T.Tex(a, "sign_warrior", "ARTWORK", 2)
	for _, t in ipairs({ a.fill, a.rim, a.sign }) do t:SetPoint("CENTER") t:SetSize(size, size) end
	a.sign:SetSize(size * 0.44, size * 0.44)
	a.letter = T.Text(a, "body", { 1, 1, 1, 1 }, "CENTER", "bold", "OVERLAY") -- (the disc is dark in every look)
	a.letter:SetPoint("CENTER")
	function a.Set(self, class, tank, letter)
		local c = HUE[class] or { 0.6, 0.66, 0.72 }
		local r, g, b = c[1], c[2], c[3]
		T.SetIcon(self.fill, tank and "shield_fill" or "circle")
		T.SetIcon(self.rim, tank and "shield_rim" or "ring")
		self.fill:SetSize(tank and size or size * 0.86, tank and size or size * 0.86)
		self.rim:SetSize(tank and size or size * 0.9, tank and size or size * 0.9)
		self.fill:SetVertexColor(r * 0.36 + 0.03, g * 0.36 + 0.03, b * 0.36 + 0.04, 1)
		if tank then
			T.SetIcon(self.sign, SIGN[class] or "ride")
			self.sign:SetVertexColor(r * 0.6 + 0.4, g * 0.6 + 0.4, b * 0.6 + 0.4, 1)
			self.rim:SetVertexColor(0.76, 0.79, 0.84, 1)
		else self.rim:SetVertexColor(r, g, b, 0.9) end
		shown(self.sign, tank)
		self.letter:SetText(tank and "" or letter or "")
	end
	a:Set("?", true)
	return a
end

-- The chat box, filled in: the player presses Enter
function K.openChat(text)
	if type(ChatFrame_OpenChat) == "function" then ChatFrame_OpenChat(text)
	elseif type(ChatFrameUtil) == "table" and ChatFrameUtil.OpenChat then ChatFrameUtil.OpenChat(text) end
end
function K.whisper(name, msg) K.openChat("/w " .. W.Tell(W.Full(name)) .. " " .. msg) end

-- One soft scroll area for a page: .content grows, :Set(height) says how much there is
function K.scroller(parent, colour)
	local clip = CreateFrame("Frame", nil, parent)
	Try(clip, "SetClipsChildren", true)
	clip:EnableMouseWheel(true)
	local c = CreateFrame("Frame", nil, clip)
	c:SetSize(K.WIN_W, 10)
	c:SetPoint("TOPLEFT", clip, "TOPLEFT", 0, 0)
	clip.content, clip.at, clip.goal, clip.max = c, 0, 0, 0
	function clip.Set(self, height)
		c:SetHeight(math.max(1, height))
		self.max = math.max(0, height - (self:GetHeight() or 0))
		self.goal = K.clamp(self.goal, 0, self.max)
	end
	function clip.To(self, y) self.goal = K.clamp(y, 0, self.max) end
	K.safe(clip, "OnMouseWheel", function(self, delta) self:To(self.goal - (tonumber(delta) or 0) * 64) end)
	K.safe(clip, "OnUpdate", function(self, elapsed)
		if math.abs(self.goal - self.at) < 0.3 then
			if self.at == self.goal then return end
			self.at = self.goal
		else
			self.at = self.at + (self.goal - self.at) * math.min(1, (elapsed or 0) * 14)
		end
		c:SetPoint("TOPLEFT", self, "TOPLEFT", 0, self.at)
	end)
	T.EdgeFade(clip, { colour = colour, lift = 12, source = function() return clip.at, clip.max end })
	return clip
end

---------------------------------------------------------------------------
-- One person on a list: their shield, their name, a line about them, their words, and what a click does
---------------------------------------------------------------------------
local ROW_H, TEXT_X, BUTTON_W = 54, 58, 78
-- Rows are used again by their place. For this long after a row shows somebody else, or its button means something else, a
-- click on it was meant for what stood there before: the second half of a double click, or a row that moved up
local SETTLE = 0.4
local function settled(r) return W.Now() - (r.changed or -1) >= SETTLE end
-- what: { class, tank (a shield), letter, name, line, lineColour, words, label (the button), style, go (its click),
--   no (the click on the round x), click (the click on the row), tip (lines) }
local function fillRow(r, what)
	local sign = what.name .. "~" .. (what.label or "")
	if r:IsShown() and r.sign ~= sign then r.changed = W.Now() end
	r.what, r.sign = what, sign
	r.shield:Set(what.class, what.tank, what.letter)
	local room = K.INNER - TEXT_X - 12 - (what.label and BUTTON_W + 6 or 0) - (what.no and 34 or 0)
	r.name:SetWidth(room) r.line:SetWidth(room)
	r.name:SetText(what.name)
	r.line:SetText(what.line)
	r.line:SetTextColor(T.RGB(what.lineColour or "muted"))
	shown(r.no, what.no ~= nil)
	shown(r.go, what.label ~= nil)
	if what.label then
		r.go:SetPoint("TOPRIGHT", r, "TOPRIGHT", what.no and -42 or -10, -12)
		r.go:SetLabel(what.label)
		r.go:SetStyle(what.style or "primary")
		r.go:SetActive(what.go ~= nil)
	end
	local words = what.words or ""
	shown(r.words, words ~= "")
	r.height = ROW_H + (words ~= "" and r.words:SetPara(words) + 4 or 0)
	r:SetHeight(r.height)
	r:Show()
	T.RefreshTip(r)
	return r.height
end
function K.person(parent)
	local r = CreateFrame("Button", nil, parent)
	r:SetSize(K.INNER, ROW_H)
	T.FlatCard(r, T.Rounded(r, "card", 14, "BACKGROUND", 0), {})
	r.shield = K.shield(r, 38)
	r.shield:SetPoint("TOPLEFT", r, "TOPLEFT", 10, -8)
	r.name = T.Text(r, "body", "white", "LEFT", "bold")
	r.name:SetPoint("TOPLEFT", r, "TOPLEFT", TEXT_X, -10)
	T.Fit(r.name)
	r.line = T.Text(r, "caption", "muted", "LEFT", "regular")
	r.line:SetPoint("TOPLEFT", r, "TOPLEFT", TEXT_X, -30)
	T.Fit(r.line)
	r.words = T.Para(r, "sub", "white", K.INNER - 28)
	r.words:SetPoint("TOPLEFT", r, "TOPLEFT", 14, -ROW_H + 2)
	r.go = T.Pill(r, "", "primary", BUTTON_W, 30)
	K.safe(r.go, "OnClick", function(self) if not self.inactive and r.what.go and settled(r) then r.what.go() end end)
	r.no = T.RoundButton(r, "close", 26, "raised")
	r.no:SetPoint("TOPRIGHT", r, "TOPRIGHT", -10, -14)
	K.safe(r.no, "OnClick", function() if r.what.no and settled(r) then r.what.no() end end)
	r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	K.safe(r, "OnClick", function(_, button)
		if not settled(r) then return end
		if button == "RightButton" then if r.what.hide then r.what.hide() end
		elseif r.what.click then r.what.click() end
	end)
	T.Tip(r, function() return r.what and r.what.name end, function() return r.what and r.what.tip end)
	r.Fill = fillRow
	r:Hide()
	return r
end

-- A scrolled list under a page's fixed part: rows of people under headings, and single cards between them
function K.list(parent, top)
	local clip = K.scroller(parent)
	clip:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, -top)
	clip:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", 0, 0)
	local c = clip.content
	clip.rows, clip.heads = {}, {}
	local y, nRow, nHead
	function clip.Begin() y, nRow, nHead = 6, 0, 0 end
	function clip.Head(text)
		nHead = nHead + 1
		local h = clip.heads[nHead] or T.Text(c, "sub", "muted", "LEFT", "medium")
		clip.heads[nHead] = h
		h:SetText(text)
		h:SetPoint("TOPLEFT", c, "TOPLEFT", K.PAD + 4, -(y + 6))
		h:Show()
		y = y + 28
	end
	function clip.Person(what)
		nRow = nRow + 1
		local r = clip.rows[nRow] or K.person(c)
		clip.rows[nRow] = r
		r:SetPoint("TOPLEFT", c, "TOPLEFT", K.PAD, -y)
		y = y + r:Fill(what) + 8
	end
	function clip.Card(frame, on, height)
		shown(frame, on)
		if not on then return end
		frame:SetPoint("TOPLEFT", c, "TOPLEFT", K.PAD, -y)
		y = y + (height or frame:GetHeight()) + 8
	end
	function clip.Done()
		for i = nRow + 1, #clip.rows do clip.rows[i]:Hide() end
		for i = nHead + 1, #clip.heads do clip.heads[i]:Hide() end
		clip:Set(y + 6)
	end
	return clip
end
-- A card with a picture and a few lines of text, for "nobody here yet"
function K.notice(parent)
	local n = CreateFrame("Frame", nil, parent)
	n:SetWidth(K.INNER)
	T.FlatCard(n, T.Rounded(n, "card", 14, "BACKGROUND", 0), {})
	n.icon = T.Icon(n, "ride", 24, "accent", "ARTWORK")
	n.icon:SetPoint("TOPLEFT", n, "TOPLEFT", 16, -16)
	n.head = T.Text(n, "body", "white", "LEFT", "bold")
	n.head:SetPoint("TOPLEFT", n, "TOPLEFT", 54, -12)
	n.head:SetWidth(K.INNER - 68)
	T.Fit(n.head)
	n.body = T.Para(n, "sub", "muted", K.INNER - 68)
	n.body:SetPoint("TOPLEFT", n, "TOPLEFT", 54, -34)
	-- -> its height
	function n.Say(self, head, body, icon)
		self.head:SetText(head)
		T.SetIcon(self.icon, icon or "ride")
		self:SetHeight(34 + self.body:SetPara(body) + 12)
		return self:GetHeight()
	end
	n:Hide()
	return n
end
-- "3 tanks" and the button that looks again, the same on both pages
function K.lookRow(parent, y)
	local r = CreateFrame("Frame", nil, parent)
	r:SetSize(K.INNER, 28)
	r:SetPoint("TOPLEFT", parent, "TOPLEFT", K.PAD, -y)
	r.text = T.Text(r, "sub", "muted", "LEFT", "regular")
	r.text:SetPoint("LEFT", r, "LEFT", 4, 0)
	r.text:SetWidth(K.INNER - 120)
	T.Fit(r.text)
	r.go = T.Pill(r, W.L["Look again"], "dark", 104, 28)
	r.go:SetPoint("RIGHT", r, "RIGHT", 0, 0)
	K.safe(r.go, "OnClick", function() UI.LookAround(true) end)
	T.Tip(r.go, W.L["Look again"], W.L["Asks everyone TankMe can reach, and searches the game's Group Finder."])
	return r
end
-- From a click only: the Group Finder takes a search nowhere else. On the tank's page: here I am, and who needs me?
function UI.LookAround(button)
	local asked
	if button then UI.SaveTyped() end
	if ui.tab == "Tank" then asked = button and W.SignAgain() else asked = W.Look(button) end
	local searched, why = W.Finder.Search(button)
	if button and not asked and not searched then
		UI.Toast(why == "soon" and W.L["Just looked. Try again in a few seconds."] or W.L["The Group Finder can't be searched right now"], "info")
	end
	UI.Refresh()
end
