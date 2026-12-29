-- TankMe: the Runs tab: every run you finished. GPL-3.0-only (see LICENSE).
-- Contains code from Wuber 2.9.31 by Anita Lift (GPL-3.0-only; UI/Rider/Trips), changed and extended for TankMe in December 2026.
local _, W = ...
local T, UI = W.Theme, W.UI
local K = UI.K
local safe, shown, money = K.safe, K.shown, K.money
local PAD, INNER, ROW_H = K.PAD, K.INNER, 58
local LEVELS = { { 25, "Gold", "tier_gold" }, { 10, "Silver", "tier_silver" }, { 3, "Bronze", "tier_bronze" } }

local function day(at)
	local ok, text = pcall(date, "%d %b", at)
	return ok and text:gsub("^0", "") or ""
end
local function buildRow(parent)
	local r = CreateFrame("Frame", nil, parent)
	r:SetSize(INNER, ROW_H - 6)
	r.bg = T.Rounded(r, "card", 12, "BACKGROUND", 0)
	r.icon = T.Icon(r, "summon", 18, "glow", "ARTWORK")
	r.icon:SetPoint("LEFT", r, "LEFT", 14, 0)
	r.dest = T.Text(r, "body", "white", "LEFT", "bold")
	r.dest:SetPoint("TOPLEFT", r, "TOPLEFT", 44, -9)
	r.dest:SetWidth(190)
	T.Fit(r.dest)
	r.sub = T.Text(r, "caption", "muted", "LEFT", "regular")
	r.sub:SetPoint("TOPLEFT", r, "TOPLEFT", 44, -29)
	r.sub:SetWidth(200)
	r.price = T.Text(r, "body", "gold", "RIGHT", "bold")
	r.price:SetPoint("TOPRIGHT", r, "TOPRIGHT", -12, -9)
	r.stars = {}
	for i = 1, 5 do
		local st = T.Icon(r, "star", 10, "glow", "ARTWORK")
		st:SetPoint("TOPRIGHT", r, "TOPRIGHT", -12 - (5 - i) * 11, -31)
		r.stars[i] = st
	end
	return r
end

function UI.build.Runs(body)
	local s = { rows = {} }
	local clip = K.scroller(body)
	clip:SetPoint("TOPLEFT", body, "TOPLEFT", 0, -UI.HEAD_ROW)
	clip:SetPoint("BOTTOMRIGHT", body, "BOTTOMRIGHT", 0, 0)
	local c = clip.content
	s.title = T.Text(c, "display", "white", "LEFT", "bold")
	s.title:SetPoint("TOPLEFT", c, "TOPLEFT", PAD, -4)
	s.title:SetText(W.L["Runs"])
	-- the big number that counts up
	local h = CreateFrame("Frame", nil, c)
	h:SetSize(INNER, 128)
	h:SetPoint("TOP", c, "TOP", 0, -48)
	h.kicker = T.Text(h, "sub", "muted", "CENTER", "bold")
	h.kicker:SetPoint("TOP", h, "TOP", 0, -8)
	h.kicker:SetText(W.L["Runs with a tank"])
	h.big = T.Text(h, "hero", "white", "CENTER", "bold")
	h.big:SetPoint("TOP", h, "TOP", 0, -38)
	h.big:SetWidth(INNER)
	h.cap = T.Text(h, "sub", "muted", "CENTER", "regular")
	h.cap:SetPoint("TOP", h, "TOP", 0, -98)
	h.cap:SetWidth(INNER)
	T.Fit(h.cap)
	-- the level card
	local lv = T.Card(c, INNER, 100, { colour = "card", radius = 22 })
	lv:SetPoint("TOPLEFT", c, "TOPLEFT", PAD, -184)
	lv.disc = T.Circle(lv, 66, "raised", "ARTWORK")
	lv.disc:SetPoint("CENTER", lv, "LEFT", 53, 0)
	lv.icon = T.Icon(lv, "trophy", 34, "muted", "OVERLAY")
	lv.icon:SetPoint("CENTER", lv.disc, "CENTER")
	lv.tier = T.Tex(lv, "tier_bronze", "OVERLAY")
	lv.tier:SetSize(70, 70)
	lv.tier:SetPoint("CENTER", lv.disc, "CENTER")
	lv.title = T.Text(lv, "title", "white", "LEFT", "bold")
	lv.title:SetPoint("TOPLEFT", lv, "TOPLEFT", 106, -22)
	lv.title:SetWidth(INNER - 124)
	T.Fit(lv.title)
	lv.bar = T.Bar(lv, INNER - 126, 8, "accent")
	lv.bar:SetPoint("TOPLEFT", lv, "TOPLEFT", 106, -54)
	lv.sub = T.Text(lv, "sub", "muted", "LEFT", "regular")
	lv.sub:SetPoint("TOPLEFT", lv, "TOPLEFT", 106, -70)
	lv.sub:SetWidth(INNER - 124)
	lv:EnableMouse(true)
	T.Tip(lv, W.L["Your level"], W.L["Bronze from 3 runs, Silver from 10, Gold from 25."])
	s.head = T.Text(c, "heading", "white", "LEFT", "bold")
	s.head:SetPoint("TOPLEFT", c, "TOPLEFT", PAD, -304)
	s.head:SetText(W.L["Your runs"])
	s.count = T.Text(c, "sub", "muted", "RIGHT", "regular")
	s.count:SetPoint("TOPRIGHT", c, "TOPRIGHT", -PAD, -308)
	s.empty = T.Text(c, "sub", "muted", "CENTER", "regular")
	s.empty:SetPoint("TOP", c, "TOP", 0, -346)
	s.empty:SetWidth(INNER)
	s.empty:SetText(W.L["No runs yet. Your first one shows up here."])
	local MAX = 50
	function s.update()
		local runs = W.db.runs
		local n, spent, seen, who, best = #runs, 0, {}, nil, 0
		for _, r in ipairs(runs) do
			spent = spent + (r.price or 0)
			seen[r.key] = (seen[r.key] or 0) + 1
			if seen[r.key] > best then best, who = seen[r.key], r.tank end
		end
		if s.shownN ~= n then
			local from = s.shownN or 0
			s.shownN = n
			T.Glide(h, T.ReduceMotion() and 0 or 0.9, function(_, k) h.big:SetText(tostring(math.floor(from + (n - from) * k + 0.5))) end, function() h.big:SetText(tostring(n)) end, "OUT")
		end
		h.cap:SetText(n == 0 and W.L["Book a tank and it counts here"] or W.Lf("%s to tanks", money(spent)) .. (best > 1 and " · " .. W.Lf("most with %s", W.ShowName(who)) or ""))
		local name, pic, nextAt, nextName
		for i, l in ipairs(LEVELS) do
			if n >= l[1] then name, pic = l[2], l[3] break end
			nextAt, nextName = l[1], l[2]
		end
		shown(lv.tier, pic ~= nil) shown(lv.icon, pic == nil)
		if pic then lv.tier:SetTexture(T.MEDIA .. pic) end
		lv.title:SetText(name and W.L[name] or W.L["New player"])
		lv.bar:SetValue(nextAt and n / nextAt or 1)
		lv.sub:SetText(nextAt and W.Plural(nextAt - n, "%d run to %s", "%d runs to %s", W.L[nextName]) or W.L["The top level"])
		shown(s.empty, n == 0)
		s.count:SetText(n > 0 and W.Plural(n, "%d run", "%d runs") or "")
		local count = math.min(n, MAX)
		for i = 1, count do
			local r = s.rows[i] or buildRow(c)
			s.rows[i] = r
			local run = runs[i]
			r:SetPoint("TOPLEFT", c, "TOPLEFT", PAD, -(334 + (i - 1) * ROW_H))
			r.dest:SetText(W.DungeonName(run.dungeon))
			r.sub:SetText(W.Lf("%s, %s", W.ShowName(run.tank), day(run.at)) .. (run.took and " · " .. K.minutes(run.took) or "") .. (run.deaths and " · " .. (run.deaths == 0 and W.L["no deaths"] or W.Plural(run.deaths, "%d death", "%d deaths")) or ""))
			r.price:SetText(money(run.price))
			for k, st in ipairs(r.stars) do shown(st, run.stars ~= nil) st:SetVertexColor(T.RGB(k <= (run.stars or 0) and "glow" or "line")) end
			r:Show()
		end
		for i = count + 1, #s.rows do s.rows[i]:Hide() end
		clip:Set(n == 0 and 390 or 334 + count * ROW_H + 10)
	end
	return s
end
