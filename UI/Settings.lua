-- TankMe: Settings: look, sound, effects, window, hidden players. GPL-3.0-only (see LICENSE).
-- Contains code from Wuber 2.9.31 by Anita Lift (GPL-3.0-only; UI/Settings/Panel), changed and extended for TankMe in December 2026.
local _, W = ...
local T, UI = W.Theme, W.UI
local A = T.Animate
local K, ui = UI.K, UI.state
local safe, shown = K.safe, K.shown
local PAD, INNER = K.PAD, K.INNER
local st = {}

local function themes()
	local out, have = {}, {}
	for _, id in ipairs(T.THEME_ORDER) do out[#out + 1], have[id] = id, true end
	local more = T.Skins and T.Skins.Order and T.Skins.Order()
	for _, id in ipairs(type(more) == "table" and more or {}) do if not have[id] and T.THEMES[id] then out[#out + 1] = id end end
	return out
end

local function build(win)
	local p = CreateFrame("Frame", nil, win)
	p:SetPoint("TOPLEFT") p:SetPoint("BOTTOMRIGHT", win, "BOTTOMRIGHT", 0, UI.TABBAR_H)
	p:SetFrameLevel(win:GetFrameLevel() + 70) -- (over a sheet, under the round buttons)
	p:EnableMouse(true)
	K.nine(p, T.MEDIA .. "winbg", "BACKGROUND", 0, 504 / 512, 0, (1 - K.TOP_H / K.WIN_H) * (840 / 1024), 0, 0)
	p:Hide()
	st.panel = p
	local back = T.RoundButton(p, "back", 32, "card")
	back:SetPoint("TOPLEFT", p, "TOPLEFT", 16, -12)
	safe(back, "OnClick", function() UI.CloseSettings() end)
	T.Tip(back, W.L["Back"], W.L["Back to where you were."])
	local title = T.Text(p, "heading", "white", "LEFT", "bold")
	title:SetPoint("LEFT", back, "RIGHT", 12, 0)
	title:SetText(W.L["Settings"])
	local clip = K.scroller(p)
	clip:SetPoint("TOPLEFT", p, "TOPLEFT", 0, -56) clip:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", 0, 0)
	local c = clip.content
	st.clip, st.groups, st.syncs = clip, {}, {}
	local function group(name)
		local g = T.RowGroup(c, INNER)
		g.head = T.RowHeading(c, name, g)
		st.groups[#st.groups + 1] = g
		return g
	end
	local function toggle(g, key, name, sub, tip, inverse, after)
		local r = g:Row({ title = name, sub = sub, right = "switch", on = false, tip = { body = tip }, onChange = function(on)
			if inverse then on = not on end
			W.Set(key, on)
			if after then after(on) end
		end })
		st.syncs[#st.syncs + 1] = function()
			local v = W.db[key] == true
			if inverse then v = not v end
			if r.switch.on ~= v then r.switch:SetOn(v) end
		end
	end

	-- the look: a tile per theme, its own colours in it
	local look = CreateFrame("Frame", nil, c)
	st.look, st.tiles = look, {}
	look.head = T.RowHeading(c, W.L["Look"], look)
	local tw, th = (INNER - 16) / 3, 62
	for i, id in ipairs(themes()) do
		local info = T.THEMES[id]
		local b = CreateFrame("Button", nil, look)
		b:SetSize(tw, th)
		b:SetPoint("TOPLEFT", look, "TOPLEFT", ((i - 1) % 3) * (tw + 8), -math.floor((i - 1) / 3) * (th + 8))
		b.edge = T.Rounded(b, "line", 13, "BACKGROUND", -1, 2)
		local function rgb(k) local v = info.c[k] return { v[1], v[2], v[3], 1 } end
		b.bg = T.Rounded(b, rgb("panel"), 12, "BACKGROUND", 0)
		for k, name in ipairs({ "accent", info.c.cta and "cta" or "white", "gold" }) do
			T.Circle(b, 14, rgb(name), "ARTWORK"):SetPoint("TOPLEFT", b, "TOPLEFT", 10 + (k - 1) * 18, -10)
		end
		b.name = T.Text(b, "caption", rgb("white"), "LEFT", "bold")
		b.name:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", 10, 9)
		b.name:SetWidth(tw - 16)
		T.Fit(b.name)
		b.name:SetText(info.name)
		b:RegisterForClicks("LeftButtonUp")
		b.id = id
		safe(b, "OnClick", function() T.SetTheme(id) UI.UpdateSettings() end)
		T.Tip(b, info.name, info.desc)
		T.Press(b)
		st.tiles[i] = b
	end
	look:SetSize(INNER, math.ceil(#st.tiles / 3) * (th + 8) - 8)

	local fxg = group(W.L["Effects and sound"])
	local holder = CreateFrame("Frame", nil, fxg)
	holder:SetSize(INNER - 32, 34)
	st.fx = T.Segmented(holder, { { value = "full", label = W.L["Full"] }, { value = "light", label = W.L["Light"] }, { value = "off", label = W.L["Off"] } },
		W.db.fx, function(v) W.Set("fx", v) pcall(T.SetTheme, W.db.theme) end, INNER - 32, 32)
	st.fx:SetPoint("LEFT")
	fxg:Row({ title = W.L["Effects"], sub = W.L["Pulses, sweeps and moving looks"], below = holder, tip = false })
	toggle(fxg, "reduceMotion", W.L["Reduce motion"], "", W.L["Nothing slides, grows, pulses or turns. Pages fade in place instead."])
	toggle(fxg, "sound", W.L["Sounds"], W.L["Pings and chimes"], W.L["A sound when a tank says yes and when a player asks for you."])
	toggle(fxg, "soundMaster", W.L["Sounds on the Master channel"], W.L["Heard with Sound Effects off"], W.L["TankMe's sounds then follow the Master volume."])
	toggle(fxg, "toasts", W.L["Notes on screen"], W.L["Small cards at the top"], W.L["When a tank says yes, a player asks for you, or a tank shows up after you looked for one."])

	local wg = group(W.L["This window"])
	local sh = CreateFrame("Frame", nil, wg)
	sh:SetSize(INNER - 32, 26)
	st.size = T.Slider(sh, INNER - 32, { min = 0.6, max = 1.6, step = 0.05, value = tonumber(W.db.scale) or 1, live = false,
		format = function(v) return math.floor(v * 100 + 0.5) .. "%" end, onChange = function(v) W.Set("scale", v) end })
	st.size.holder:SetPoint("LEFT")
	wg:Row({ title = W.L["Window size"], sub = W.L["let go to apply"], below = sh, tip = false })
	local gh = CreateFrame("Frame", nil, wg)
	gh:SetSize(INNER - 32, 26)
	st.glass = T.Slider(gh, INNER - 32, { min = 0, max = 40, step = 5, value = W.db.glass, format = function(v) return math.floor(v) .. "%" end,
		onChange = function(v) if T.SetGlass then T.SetGlass(v) else W.Set("glass", v) end end })
	st.glass.holder:SetPoint("LEFT")
	wg:Row({ title = W.L["Glass"], sub = W.L["How much a moving look shows through the cards"], below = gh, tip = false })
	toggle(wg, "minimapHidden", W.L["Minimap button"], "", W.L["The shield at the minimap's edge. /tankme or /hiretank opens the app too."], true)
	wg:Row({ title = W.L["Back in place"], sub = W.L["The usual size and spot"], right = "button", value = W.L["Reset"], tip = false, onClick = function()
		W.db.pos = nil
		st.size:Set(1)
		W.Set("scale", 1)
	end })

	local pg = group(W.L["People"])
	toggle(pg, "listenChat", W.L["Read public chat"], W.L["Players without TankMe"], W.L["Lists the tanks and groups that ask in your channels, in yells and in guild chat. TankMe never writes there: it only fills in your chat box."])
	toggle(pg, "streamHide", W.L["Hide names"], W.L["For streaming"], W.L["Other players show as Player 1, Player 2 and so on, only on your screen."])
	st.hidden = pg:Row({ title = W.L["Hidden players"], right = "button", value = W.L["Show all"], tip = false, onClick = function()
		UI.Toast(W.L["Everybody is shown again"], "check")
		W.ShowEverybody()
		UI.UpdateSettings()
	end })
	local ng = group(W.L["Connection"])
	st.net = ng:Row({ title = W.L["TankMe's network"], right = "button", value = W.L["Details"], onClick = UI.PrintStatus,
		tip = { body = W.L["Writes into your chat window how TankMe reaches other players. Only you see it. The same as /tankme status."] } })
	local ag = group(W.L["About"])
	ag:Row({ title = "TankMe " .. W.VERSION, sub = W.L["Built on Wuber by Anita Lift. Free software: GPL version 3 only, without warranty."], tip = false })
end

function UI.UpdateSettings()
	if not st.panel then return end
	for _, f in ipairs(st.syncs) do f() end
	for _, b in ipairs(st.tiles) do b.edge:SetColor(b.id == T.activeTheme and "accent" or "line") end
	local n = 0
	for _ in pairs(W.db.blocked) do n = n + 1 end
	st.hidden:SetSub(W.Plural(n, "%d hidden", "%d hidden"))
	local inside = 0
	for _, channel in ipairs(W.CHANNELS) do if W.Wire.Index(channel) then inside = inside + 1 end end
	st.net:SetSub(W.Lf("%d of %d channels, %s", inside, #W.CHANNELS, W.Plural(#W.Circle(), "%d player to ask by whisper", "%d players to ask by whisper")))
	local y = 28
	st.look:SetPoint("TOPLEFT", st.clip.content, "TOPLEFT", PAD, -y)
	y = y + st.look:GetHeight() + 38
	for _, g in ipairs(st.groups) do
		g:SetPoint("TOPLEFT", st.clip.content, "TOPLEFT", PAD, -y)
		y = y + g:LayoutNow() + 38
	end
	st.clip:Set(y - 18)
end
function UI.OpenSettings()
	if not ui.built then return end
	if not st.panel then build(ui.win) end
	ui.settingsOpen = true
	st.panel:Show()
	A.FadeIn(st.panel, 0.15)
	UI.HeadPush()
	UI.UpdateSettings()
	st.clip:To(0)
end
function UI.CloseSettings(instant)
	if not st.panel then return end
	ui.settingsOpen = false
	if instant then st.panel:Hide() else A.FadeOut(st.panel, 0.12, function() if not ui.settingsOpen then st.panel:Hide() end end) end
	UI.HeadPush()
	UI.Refresh()
end
