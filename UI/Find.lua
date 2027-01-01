-- TankMe: the first tab: who tanks right now, and one button to ask. GPL-3.0-only (see LICENSE).
local _, W = ...
local T, UI = W.Theme, W.UI
local K, ui = UI.K, UI.state
local safe, shown = K.safe, K.shown

-- What a whisper to a tank starts with: the player finishes it and presses Enter
function UI.PlayerHello()
	UI.SaveTyped()
	local want = W.Char().want
	return want ~= "" and W.Lf("Hi! Can you tank for me? %s", want) or W.L["Hi! Can you tank for me?"]
end
local function hideTip(more) return (more and more .. "\n" or "") .. W.L["Click the row to whisper. Right-click to hide this player."] end
function UI.HidePlayer(key, name)
	W.Hide(key, name)
	UI.Toast(W.Lf("%s is hidden from you. Settings can undo it.", W.ShowName(name)), "info")
end

-- How the last request to somebody ended, for a minute
local ended, SHOW_END = {}, 60
local END_WORD = { no = "Can't right now", closed = "Stopped tanking", away = "Not online any more", timeout = "No answer",
	expired = "The invite ran out", unsent = "Could not be sent" }
W.Listen("ASKEND", function(a, why) ended[a.key] = END_WORD[why] and { word = END_WORD[why], at = W.Now() } or nil end)

W.Listen("TANKS", function(key, isNew) if isNew then ended[key] = nil end end) -- (back on the list: free to ask)

local function who(class, level) return level and W.Lf("%s %d", K.className(class), level) or K.className(class) end
UI.Who = who

-- One tank -> what K.person shows
local function tankRow(t)
	local key, a, why = t.key, W.asks[t.key], W.WhyNot(t)
	local base = who(t.class, t.level)
	local function whisper() K.whisper(t.name, UI.PlayerHello()) end
	local row = { class = t.class, tank = true, name = W.ShowName(t.name, nil, "full"), words = t.note, click = whisper,
		hide = function() UI.HidePlayer(key, t.name) end, tip = hideTip() }
	local function cancel() W.Unask(key) end
	if why == "together" then
		row.line, row.lineColour = base .. " · " .. W.L["in your group"], "teal"
	elseif a then
		if a.state == "yes" then
			row.lineColour = "teal"
			if a.mine then
				row.line, row.label, row.no = W.L["Yes! Invite sent"], W.L["Again"], cancel
				row.go = function() if not W.InviteTank(key) then UI.Toast(W.L["Only your group's leader can invite"], "warn") end end
			else row.line, row.label, row.style, row.go = W.L["Yes! Their invite is on its way"], W.L["Cancel"], "dark", cancel end
		elseif a.state == "silent" then
			row.line, row.lineColour = W.L["No answer yet"], "amber"
			row.label, row.go, row.no = W.L["Whisper"], whisper, cancel
		else
			row.line, row.lineColour = a.state == "got" and W.L["They have your request"] or W.Wire.Locked() and W.L["Waiting to be sent"] or W.L["Asking..."], "accent"
			row.label, row.style, row.go = W.L["Cancel"], "dark", cancel
		end
	else
		local e = ended[key]
		if e and W.Now() - e.at > SHOW_END then ended[key], e = nil, nil end
		local busy = t.state == "busy" and (t.size > 1 and W.L["in a group"] or W.L["busy"]) or t.size > 1 and W.Lf("has a group of %d", t.size) or W.L["free"]
		row.line = base .. " · " .. (e and W.L[e.word] or busy)
		if e then row.lineColour = "amber" end
		if not why then
			row.label = W.L["Ask"]
			row.go = function()
				ended[key] = nil
				UI.SaveTyped()
				W.Ask(key)
			end
		elseif why == "toomany" then row.label, row.tip = W.L["Ask"], hideTip(W.L["You already ask five tanks. Cancel one first."])
		else
			row.label, row.style, row.go = W.L["Whisper"], "dark", whisper
			row.tip = hideTip(why == "notleader" and W.L["Only the leader of your group can ask."] or why == "full" and W.L["Your group is full."]
				or why == "bothgroups" and W.L["You both have a group already."] or nil)
		end
	end
	return row
end
-- Somebody from the Group Finder or from public chat -> what K.person shows
function UI.OtherRow(o, tank, hello)
	local from = o.source == "finder" and W.L["in the Group Finder"] or W.Lf("in chat, %s", W.Ago(W.Now() - o.at))
	local base = tank and (o.class and who(o.class, o.level) or W.L["Tank"]) or (o.size or 0) > 1 and W.Lf("Group of %d", o.size) or W.L["Needs a tank"]
	local function whisper() K.whisper(o.name, hello()) end
	return { class = o.class, tank = tank, letter = (o.size or 0) > 1 and tostring(o.size) or K.initial(W.ShowName(o.name)),
		name = W.ShowName(o.name, nil, "full"), line = base .. " · " .. from, words = o.text, label = W.L["Whisper"], style = "dark",
		go = whisper, click = whisper, hide = function() UI.HidePlayer(o.key, o.name) end, tip = hideTip() }
end

---------------------------------------------------------------------------
-- One player asked by name: whether they have TankMe, and whether they tank
---------------------------------------------------------------------------
local byName -- { key, name, at, answered }
local function nameWord()
	if not byName then return W.L["Know somebody who tanks? Their name is enough."], "muted" end
	local key, name = byName.key, W.ShowName(byName.name, nil, "full")
	if W.tanks[key] then return W.Lf("%s is on the list", W.ShowName(W.tanks[key].name, nil, "full")), "teal" end
	byName.answered = byName.answered or W.answeredAt[key] ~= nil -- (TankMe asks them again by itself: this answer stays true)
	if W.Wire.Locked() and not byName.answered then
		byName.at = W.Now()
		return W.L["Waiting: the game holds messages back in here"], "amber"
	end
	if W.Wire.Away(key) then return W.Lf("%s is not online, or the name is different", name), "amber" end
	if byName.answered then return W.Lf("%s has TankMe and is not tanking now", name), "muted" end
	if W.Now() - byName.at > 8 then return W.Lf("No answer. %s has no TankMe, or an old one.", name), "amber" end
	return W.Lf("Asking %s...", name), "accent"
end
-- The game writes every part of a name with a capital, and lower() knows only A to Z: "\195\182mer" (oe-mer) is the same player
-- as with a capital, in Latin and in Cyrillic letters
local function capitals(name)
	name = " " .. name
	name = name:gsub(" \195([\160-\182\184-\190])", function(c) return " \195" .. string.char(c:byte() - 32) end)
	name = name:gsub(" \208([\176-\191])", function(c) return " \208" .. string.char(c:byte() - 32) end)
	name = name:gsub(" \209([\128-\143])", function(c) return " \208" .. string.char(c:byte() + 32) end)
	return name:sub(2)
end
function UI.AskByName(name)
	name = W.Clean(name, 60):gsub("^@", "")
	if not name:find(" ", 1, true) then name = name:gsub("%-", " ") end -- ("Ana-Smith", the way the chat box writes it)
	name = capitals(name)
	local key = #name >= 2 and W.Key(name) or nil
	if not key then return false end
	if key == W.myKey then UI.Toast(W.L["That is you"], "info") return false end
	if W.db.blocked[key] then
		W.db.blocked[key] = nil -- (asked for by name: the player wants to see them again)
	end
	W.Wire.Back(key)
	byName = { key = key, name = name, at = W.Now() }
	W.AskName(name, true)
	UI.Refresh()
	return true
end

local function buildByName(parent)
	local f = CreateFrame("Frame", nil, parent)
	f:SetSize(K.INNER, 96)
	T.FlatCard(f, T.Rounded(f, "card", 14, "BACKGROUND", 0), {})
	f.head = T.Text(f, "body", "white", "LEFT", "bold")
	f.head:SetPoint("TOPLEFT", f, "TOPLEFT", 14, -10)
	f.head:SetText(W.L["Ask a player by name"])
	f.field = T.Field(f, K.INNER - 28 - 76, 32, { max = 48, placeholder = W.L["Character name"], onEnter = function() if f.Go() then W.Sound("click") end end })
	f.field:SetPoint("TOPLEFT", f, "TOPLEFT", 14, -34)
	f.go = T.Pill(f, W.L["Ask"], "dark", 68, 32)
	f.go:SetPoint("TOPRIGHT", f, "TOPRIGHT", -14, -34)
	f.word = T.Text(f, "caption", "muted", "LEFT", "regular")
	f.word:SetPoint("TOPLEFT", f, "TOPLEFT", 16, -73)
	f.word:SetWidth(K.INNER - 32)
	T.Fit(f.word)
	function f.Go()
		local ok = UI.AskByName(f.field:Text())
		f.field.edit:ClearFocus()
		if ok then f.field:SetText("") end
		return ok
	end
	safe(f.go, "OnClick", function() f.Go() end)
	T.Tip(f.go, W.L["Ask a player by name"], W.L["TankMe asks their TankMe with a hidden message, on any layer. They see nothing of it."])
	return f
end

---------------------------------------------------------------------------
-- The page
---------------------------------------------------------------------------
function UI.build.Find(body)
	local p = {}
	local title = T.Text(body, "display", "white", "LEFT", "bold")
	title:SetPoint("TOPLEFT", body, "TOPLEFT", K.PAD, -12)
	title:SetText(W.L["Find a tank"])
	p.want = T.Field(body, K.INNER, 36, { max = W.WANT_MAX, placeholder = W.L["What for? Like: Zul'Farrak (optional)"], get = function() return W.Char().want end,
		onCommit = function(text) W.SetWant(text) end })
	p.want:SetPoint("TOPLEFT", body, "TOPLEFT", K.PAD, -56)
	T.Tip(p.want.edit, W.L["What for?"], W.L["The tank reads this with your request."])
	p.look = K.lookRow(body, 102)
	local list = K.list(body, 136)
	p.list = list
	p.mute, p.held, p.nobody, p.byName = K.notice(list.content), K.notice(list.content), K.notice(list.content), buildByName(list.content)

	function p.update()
		p.want:Sync()
		local tanks, others = W.TanksSorted(), W.Others("tank")
		local searching = W.Finder.Pending()
		p.look.text:SetText(#tanks > 0 and W.Plural(#tanks, "%d tank with TankMe", "%d tanks with TankMe") or searching and W.L["Looking around..."] or W.L["Tanks for every dungeon"])
		list.Begin()
		local mute = W.Wire.Mute()
		list.Card(p.mute, mute, mute and p.mute:Say(W.L["This account can't use it"], W.L["The game doesn't deliver hidden addon messages of trial and restricted accounts. You can still whisper players from the lists."], "lock") or 0)
		for _, t in ipairs(tanks) do list.Person(tankRow(t)) end
		local held = W.Wire.Locked()
		list.Card(p.held, held, held and p.held:Say(W.L["Messages have to wait"], W.L["The game holds addon messages back in here. TankMe sends them as soon as you're out. You can still whisper."], "lock") or 0)
		local none = #tanks == 0 and not mute and not held
		list.Card(p.nobody, none, none and p.nobody:Say(W.L["No tank on the list yet"],
			W.Wire.Online() and W.L["TankMe keeps asking while this page is open, and tells you when a tank shows up later."]
				or W.L["Still joining TankMe's network. Friends and players you know are asked by whisper already."], "clock") or 0)
		if none then UI.LookedInVain() end
		if #others > 0 then
			list.Head(W.L["Tanks without TankMe"])
			for i = 1, math.min(12, #others) do list.Person(UI.OtherRow(others[i], true, UI.PlayerHello)) end
		end
		local word, colour = nameWord()
		p.byName.word:SetText(word)
		p.byName.word:SetTextColor(T.RGB(colour))
		list.Card(p.byName, true)
		list.Done()
	end
	function p.leave()
		p.want.edit:ClearFocus()
		p.byName.field.edit:ClearFocus()
	end
	return p
end
