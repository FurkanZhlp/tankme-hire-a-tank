-- TankMe: asking another player what they wear, and answering. GPL-3.0-only (see LICENSE).
-- Messages (whispers):  G                     "what do you wear?"
--                       E part parts pieces race sex   a part of the answer (pieces: see Core/Gear.lua; race and sex are for
--                                                      the figure that wears them); E 0 0: not shown to others
-- A tank who is open or paused answers everyone; a player answers only the tank of their own booking.
local _, W = ...
local Wire = W.Wire
local FRESH, WAIT, ASK_AGAIN = 300, 12, 12
local ANSWER_AGAIN, ANSWERS_A_MINUTE = 10, 12
local PART_SIZE, MOST_PARTS = 200, 4
local MOST_KEPT = 40

W.gear = {} -- [key] = { state = "asked" | "have" | "hidden" | "silent", waiting = no answer yet, at, pieces, race, sex, parts }

---------------------------------------------------------------------------
-- Asking
---------------------------------------------------------------------------
-- What is known of that player's gear; asks them when it is not known or old
function W.AskGear(key, name)
	local g, t = W.gear[key], W.Now()
	if g and (g.state == "have" and t - g.at < FRESH or g.state ~= "have" and t - g.at < ASK_AGAIN) then return g end
	local count, oldest = 0, nil
	for k, other in pairs(W.gear) do
		count = count + 1
		if not oldest or other.at < W.gear[oldest].at then oldest = k end
	end
	if count >= MOST_KEPT and not g then W.gear[oldest] = nil end
	g = { state = "asked", waiting = true, at = t, pieces = g and g.pieces, race = g and g.race, sex = g and g.sex, parts = {} }
	W.gear[key] = g
	Wire.Whisper(name, "G")
	W.After(WAIT, function()
		if g.state == "asked" then
			g.state = g.pieces and "have" or "silent"
			W.Fire("GEAR", key)
		end
	end)
	return g
end

Wire.On("E", function(f, _, key, route)
	local g = W.gear[key]
	if not g or not g.waiting or route ~= "WHISPER" then return end -- (only what was asked for; a late answer counts too)
	local part, parts = tonumber(f[1]), tonumber(f[2])
	if part == 0 and parts == 0 then
		g.state, g.pieces, g.waiting = "hidden", nil, nil
		W.Fire("GEAR", key)
		return
	end
	if not part or not parts or parts < 1 or parts > MOST_PARTS or part < 1 or part > parts or part % 1 ~= 0 or parts % 1 ~= 0 then return end
	if g.count ~= parts then g.count, g.parts = parts, {} end
	g.parts[part] = f[3] or ""
	local race = tonumber(f[4])
	g.race, g.sex = race and race % 1 == 0 and race > 0 and race < 1000 and race or nil, f[5] == "3" and 3 or 2
	for i = 1, parts do if not g.parts[i] then return end end
	g.pieces = {}
	for _, text in ipairs(g.parts) do
		for piece in text:gmatch("[^;]+") do
			local slot, p = W.UnpackPiece(piece)
			if slot then g.pieces[slot] = p end
		end
	end
	g.state, g.at, g.parts, g.count, g.waiting = "have", W.Now(), {}, nil, nil
	W.Fire("GEAR", key)
end)

---------------------------------------------------------------------------
-- Answering
---------------------------------------------------------------------------
local answered, minute, inMinute = {}, 0, 0
local function mayAsk(key)
	return W.service.open or W.RideLive() and W.ride.key == key
end
Wire.On("G", function(_, sender, key, route)
	if route ~= "WHISPER" or not mayAsk(key) then return end
	local t = W.Now()
	if answered[key] and t - answered[key] < ANSWER_AGAIN then return end
	if t - minute >= 60 then
		minute, inMinute = t, 0
		for k, at in pairs(answered) do if t - at > ANSWER_AGAIN then answered[k] = nil end end
	end
	if inMinute >= ANSWERS_A_MINUTE then return end
	answered[key], inMinute = t, inMinute + 1
	if not W.db.shareGear then Wire.Answer(sender, "E", 0, 0) return end
	local parts, at = { "" }, 1
	for slot, p in pairs(W.MyGear()) do
		local piece = W.PackPiece(slot, p)
		if #parts[at] + #piece + 1 > PART_SIZE and at < MOST_PARTS then
			at = at + 1
			parts[at] = ""
		end
		parts[at] = parts[at] .. (parts[at] ~= "" and ";" or "") .. piece
	end
	local race, sex = W.MyBody()
	for i, text in ipairs(parts) do Wire.Answer(sender, "E", i, #parts, text, race, sex) end
end)

-- An item's name can arrive a moment after it was asked for. (No success: there is no such item. Asking again would never end.)
local soon = false
W.On("GET_ITEM_INFO_RECEIVED", function(_, success)
	if soon or not W.Plain(success) then return end
	soon = true
	W.After(0.2, function()
		soon = false
		W.Fire("GEAR")
	end)
end)
