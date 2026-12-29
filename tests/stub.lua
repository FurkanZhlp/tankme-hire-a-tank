-- TankMe tests: a small stand-in for the game, so the addon can run without it. GPL-3.0-only (see LICENSE).
-- tests/client.py runs this file first, then every file of the .toc, and paints what the frames hold.
--
-- Simulated, because the addon's pages depend on it:
--   anchors, sizes and scales; text widths and line breaks (measured by Python with the real fonts);
--   textures, layers, strata and levels; scripts, events, timers, OnUpdate and animation groups that finish;
--   a player with a place, a group, a class, health and gear; the chat box, party chat and addon messages.
-- Not simulated, because no test needs it:
--   * a real mouse and keyboard: a test calls Click() or runs OnEnter itself, IsMouseOver() is always false
--   * masks, rotation, desaturation, atlases, the game's own pictures and fonts: remembered or ignored, never painted
--   * animations in between: a group waits for its length, sets the last alpha and calls OnFinished
--   * OnSizeChanged for a size that comes from anchors: only SetSize, SetWidth and SetHeight call it
--   * combat, protected functions, secret values and message throttling
-- A game function that is missing here is nil for the addon, as on a client that does not have it.
--
-- Given by client.py before this file runs:
--   ME            the player: name, class, level, map, zone, x, y, locale. A test may also set leader, inside, instance,
--                 instanceID, hp, armour, shield, form and wear (see "The player" below)
--   BIT           the functions of the bit library
--   MeasureText   (text, font, size) -> width
--   WrapCount     (text, font, size, width) -> number of lines

---------------------------------------------------------------------------
-- What a test sets and reads
---------------------------------------------------------------------------
NOW = 100 -- the game's clock in seconds; only Tick() moves it
SCREEN_W, SCREEN_H = 1366, 768

GROUP = {}  -- the names of the other group members, party1 first
PEOPLE = {} -- [name] = { class, role, hp, mana, dead, off, threat }: what the group's members are like

ERRORS = {} -- every Lua error of a script or timer, and whatever the addon reports through W.Error
ALL = {}    -- every frame ever made, oldest first
EVENTS = {} -- [event] = { [frame] = true }
TIMERS = {} -- timers that still have to run
SENT = {}   -- addon messages: { prefix, text, route, target }
SAID = {}   -- chat messages, as "PARTY: text"
CHAT = {}   -- lines the addon printed for the player only
-- Set when the addon calls the game: TIP_LINK (the item in the game's tooltip), INVITED (name), ACCEPTED, CHECKED (true), COUNTED (seconds), OPENCHAT (text),
-- CHANNEL (the channel it joined)

-- The game's xpcall passes arguments on; Lua 5.1's does not
local plainXpcall = xpcall
function xpcall(fn, handler, ...)
	local count, args = select("#", ...), { ... }
	return plainXpcall(function() return fn(unpack(args, 1, count)) end, handler)
end

local function noop() end
local function report(where, problem)
	ERRORS[#ERRORS + 1] = where .. ": " .. tostring(problem)
end

---------------------------------------------------------------------------
-- Where a region is on the screen
---------------------------------------------------------------------------
-- The part of the width and the height at which each anchor point sits, from the bottom left corner
local FRACTION = {
	TOPLEFT = { 0, 1 }, TOP = { .5, 1 }, TOPRIGHT = { 1, 1 },
	LEFT = { 0, .5 }, CENTER = { .5, .5 }, RIGHT = { 1, .5 },
	BOTTOMLEFT = { 0, 0 }, BOTTOM = { .5, 0 }, BOTTOMRIGHT = { 1, 0 },
}

-- A rectangle is kept until anything moves anywhere: every change starts a new layout
local layout = 0
local function moved() layout = layout + 1 end

local function effectiveScale(region)
	local scale = 1
	while region do
		scale = scale * (region._scale or 1)
		region = region._parent
	end
	return scale
end

-- One direction: edges[0], edges[.5] and edges[1] are the known low edge, middle and high edge.
-- Returns the low edge (nil when nothing holds it) and the size
local function solve(edges, size)
	local low, middle, high = edges[0], edges[.5], edges[1]
	if low and high then return low, high - low end
	if low and middle and not size then return low, (middle - low) * 2 end
	if high and middle and not size then return middle * 2 - high, (high - middle) * 2 end
	size = size or 0
	if low then return low, size end
	if high then return high - size, size end
	if middle then return middle - size / 2, size end
	return nil, size
end

local solving = {}
-- Left, bottom, width and height in screen units; y grows upwards. Left or bottom is nil without an anchor
function Rect(region)
	if region._layout == layout then return region._left, region._bottom, region._rectWidth, region._rectHeight end
	if solving[region] then
		report("anchors", (region._name or region._type) .. " is anchored to something that is anchored to it")
		return 0, 0, 0, 0
	end
	solving[region] = true

	local scale = effectiveScale(region)
	local across, up = {}, {}
	for _, anchor in ipairs(region._points) do
		local point, relative, relativePoint, x, y = anchor[1], anchor[2], anchor[3], anchor[4], anchor[5]
		local left, bottom, width, height = 0, 0, SCREEN_W, SCREEN_H
		if relative then left, bottom, width, height = Rect(relative) end
		if left then
			local from, to = FRACTION[relativePoint], FRACTION[point]
			across[to[1]] = left + width * from[1] + x * scale
			up[to[2]] = bottom + height * from[2] + y * scale
		end
	end

	local width = region._width and region._width > 0 and region._width * scale or nil
	local height = region._height and region._height > 0 and region._height * scale or nil
	local left, rectWidth = solve(across, width)
	if region._isText then -- text without a size is as wide and as high as its words
		if not width and not (across[0] and across[1]) then
			left, rectWidth = solve(across, region:GetStringWidth() * scale)
		end
		if not height then
			height = region:TextLines(rectWidth / scale) * region._fontSize * 1.2 * scale
		end
	end
	local bottom, rectHeight = solve(up, height)

	region._layout = layout
	region._left, region._bottom, region._rectWidth, region._rectHeight = left, bottom, rectWidth, rectHeight
	solving[region] = nil
	return left, bottom, rectWidth, rectHeight
end

---------------------------------------------------------------------------
-- What frames, textures and font strings have in common
---------------------------------------------------------------------------
-- Fields that client.py reads while painting:
--   _type _parent _seq (order of creation) _shown _alpha
--   frames:   _children _regions _level _strata _clips
--   regions:  _layer _sublevel _isText
local Region = {}

local function sizeChanged(region)
	if region._scripts and region._scripts.OnSizeChanged then
		region:Run("OnSizeChanged", region:GetWidth(), region:GetHeight())
	end
end

function Region:SetPoint(point, a, b, c, d)
	local relative, relativePoint, x, y
	if type(a) == "table" then
		relative = a
		if type(b) == "string" then
			relativePoint, x, y = b, c, d
		else
			relativePoint, x, y = point, b, c
		end
	elseif type(a) == "string" then
		relative, relativePoint, x, y = _G[a], b, c, d
	elseif type(a) == "number" then
		relative, relativePoint, x, y = self._parent, point, a, b
	elseif a == nil and type(b) == "string" then -- (nil: the screen itself)
		relative, relativePoint, x, y = nil, b, c, d
	else
		relative, relativePoint, x, y = self._parent, point, 0, 0
	end
	assert(FRACTION[point] and FRACTION[relativePoint], "bad point " .. tostring(point) .. " " .. tostring(relativePoint))
	assert(relative ~= self, "anchored to itself")

	local anchor = { point, relative, relativePoint, tonumber(x) or 0, tonumber(y) or 0 }
	local at = #self._points + 1
	for i, old in ipairs(self._points) do
		if old[1] == point then at = i break end
	end
	self._points[at] = anchor
	moved()
end
function Region:SetAllPoints(other)
	other = type(other) == "table" and other or self._parent
	self._points = {}
	self:SetPoint("TOPLEFT", other, "TOPLEFT", 0, 0)
	self:SetPoint("BOTTOMRIGHT", other, "BOTTOMRIGHT", 0, 0)
end
function Region:ClearAllPoints()
	self._points = {}
	moved()
end
function Region:GetPoint(index)
	local anchor = self._points[index or 1]
	if anchor then return anchor[1], anchor[2], anchor[3], anchor[4], anchor[5] end
end
function Region:GetNumPoints() return #self._points end

function Region:SetSize(width, height)
	assert(type(width) == "number" and type(height or width) == "number", "SetSize")
	self._width, self._height = width, height or width
	moved()
	sizeChanged(self)
end
function Region:SetWidth(width)
	assert(type(width) == "number", "SetWidth")
	self._width = width
	moved()
	sizeChanged(self)
end
function Region:SetHeight(height)
	assert(type(height) == "number", "SetHeight")
	self._height = height
	moved()
	sizeChanged(self)
end
function Region:GetWidth()
	local _, _, width = Rect(self)
	return (width or 0) / effectiveScale(self)
end
function Region:GetHeight()
	local _, _, _, height = Rect(self)
	return (height or 0) / effectiveScale(self)
end
function Region:GetSize() return self:GetWidth(), self:GetHeight() end

function Region:GetLeft()
	local left = Rect(self)
	return left and left / effectiveScale(self)
end
function Region:GetRight()
	local left, _, width = Rect(self)
	return left and (left + width) / effectiveScale(self)
end
function Region:GetBottom()
	local _, bottom = Rect(self)
	return bottom and bottom / effectiveScale(self)
end
function Region:GetTop()
	local _, bottom, _, height = Rect(self)
	return bottom and (bottom + height) / effectiveScale(self)
end
function Region:GetCenter()
	local left, bottom, width, height = Rect(self)
	if not left or not bottom then return nil end
	local scale = effectiveScale(self)
	return (left + width / 2) / scale, (bottom + height / 2) / scale
end
function Region:GetRect()
	local left, bottom, width, height = Rect(self)
	if not left or not bottom then return nil end
	local scale = effectiveScale(self)
	return left / scale, bottom / scale, width / scale, height / scale
end

function Region:SetScale(scale)
	assert(type(scale) == "number" and scale > 0)
	self._scale = scale
	moved()
end
function Region:GetScale() return self._scale or 1 end
function Region:GetEffectiveScale() return effectiveScale(self) end

function Region:SetAlpha(alpha)
	assert(type(alpha) == "number", "SetAlpha")
	self._alpha = alpha
end
function Region:GetAlpha() return self._alpha or 1 end
function Region:GetEffectiveAlpha()
	local alpha, region = 1, self
	while region do
		alpha = alpha * (region._alpha or 1)
		region = region._parent
	end
	return alpha
end

function Region:Show() self._shown = true end
function Region:Hide() self._shown = false end
function Region:SetShown(on)
	if on then self:Show() else self:Hide() end
end
function Region:IsShown() return self._shown end
function Region:IsVisible()
	local region = self
	while region do
		if not region._shown then return false end
		region = region._parent
	end
	return true
end

function Region:GetParent() return self._parent end
function Region:SetParent(parent)
	self._parent = parent
	if parent and parent._children then parent._children[#parent._children + 1] = self end
	moved()
end
function Region:GetName() return self._name end
function Region:GetDebugName() return self._name or "anon" end
function Region:GetObjectType() return self._type end
function Region:IsObjectType(kind) return self._type == kind end
function Region:IsForbidden() return false end
function Region:IsMouseOver() return false end

function Region:SetDrawLayer(layer, sublevel) self._layer, self._sublevel = layer, sublevel or 0 end
function Region:GetDrawLayer() return self._layer, self._sublevel or 0 end
Region.SetIgnoreParentAlpha = noop
Region.SetIgnoreParentScale = noop

---------------------------------------------------------------------------
-- Animation groups and their animations (one table serves both)
---------------------------------------------------------------------------
local Animation = {}

function Region:CreateAnimationGroup()
	return setmetatable({ _parent = self, _animations = {}, _scripts = {} }, { __index = Animation })
end
function Animation:CreateAnimation(kind)
	local animation = setmetatable({ _parent = self, _scripts = {}, kind = kind }, { __index = Animation })
	self._animations[#self._animations + 1] = animation
	return animation
end

function Animation:Play()
	self._playing = true
	self._serial = (self._serial or 0) + 1
	if self._loops then return end
	local animations, length, serial = self._animations or {}, 0, self._serial
	for _, animation in ipairs(animations) do
		length = math.max(length, (animation._duration or 0) + (animation._delay or 0))
	end
	C_Timer.After(length, function()
		if self._serial ~= serial or not self._playing then return end -- (stopped, or played again since)
		self._playing = false
		for _, animation in ipairs(animations) do
			if animation.kind == "Alpha" and animation._toAlpha and self._keepsFinalAlpha then
				self._parent:SetAlpha(animation._toAlpha)
			end
		end
		if self._scripts and self._scripts.OnFinished then self._scripts.OnFinished(self) end
	end)
end
function Animation:Stop() self._playing = false end
function Animation:Finish() self._playing = false end
function Animation:IsPlaying() return self._playing == true end
function Animation:GetProgress() return 0 end
function Animation:GetParent() return self._parent end

function Animation:SetDuration(seconds) self._duration = seconds end
function Animation:SetStartDelay(seconds) self._delay = seconds end
function Animation:SetToAlpha(alpha) self._toAlpha = alpha end
function Animation:SetToFinalAlpha(on) self._keepsFinalAlpha = on end
function Animation:SetLooping(mode) self._loops = mode ~= "NONE" end
function Animation:SetScript(name, fn) self._scripts[name] = fn end
function Animation:GetScript(name) return self._scripts[name] end

for _, name in ipairs({
	"SetFromAlpha", "SetOffset", "SetOrder", "SetEndDelay", "SetSmoothing", "SetScale", "SetScaleFrom", "SetScaleTo",
	"SetFromScale", "SetToScale", "SetDegrees", "SetOrigin", "SetTarget", "SetChildKey", "Restart", "Pause",
	"SetFlipBookRows", "SetFlipBookColumns", "SetFlipBookFrames", "SetFlipBookFrameWidth", "SetFlipBookFrameHeight",
}) do
	Animation[name] = noop
end

---------------------------------------------------------------------------
-- Textures
---------------------------------------------------------------------------
-- Painted: _file (a path, or a number for one of the game's own pictures) or _color, with _texCoord { left, right,
-- top, bottom }, _vertexColor, _gradient { orientation, r, g, b, a, r, g, b, a } and _blend
local Texture = {}

function Texture:SetTexture(file)
	local problem = type(file) == "string" and MissingPicture(file) -- (client.py looks it up)
	if problem then ERRORS[#ERRORS + 1] = problem end
	self._file, self._color = file, nil
	return true
end
function Texture:GetTexture() return self._file end
function Texture:SetAtlas() self._file = nil end
function Texture:SetColorTexture(r, g, b, a) self._color, self._file = { r, g, b, a or 1 }, nil end

function Texture:SetTexCoord(a, b, c, d, e, f, g, h)
	assert(type(d) == "number", "SetTexCoord")
	if h then -- (the four corners: only upright pieces are painted right)
		self._texCoord = { a, g, b, f }
	else
		self._texCoord = { a, b, c, d }
	end
end
function Texture:GetTexCoord()
	local left, right, top, bottom = unpack(self._texCoord or { 0, 1, 0, 1 })
	return left, top, left, bottom, right, top, right, bottom
end

function Texture:SetVertexColor(r, g, b, a)
	assert(type(r) == "number" and type(b) == "number", "SetVertexColor")
	self._vertexColor, self._gradient = { r, g, b, a or 1 }, nil
end
function Texture:GetVertexColor()
	return unpack(self._vertexColor or { 1, 1, 1, 1 })
end
function Texture:SetGradient(orientation, from, to)
	self._gradient = { orientation, from.r, from.g, from.b, from.a, to.r, to.g, to.b, to.a }
end

function Texture:SetBlendMode(mode) self._blend = mode end
function Texture:GetBlendMode() return self._blend or "BLEND" end
function Texture:SetDesaturated(on) self._desaturated = on end
function Texture:SetDesaturation(amount) self._desaturated = amount > 0 end
function Texture:SetRotation(radians) self._rotation = radians end

for _, name in ipairs({
	"AddMaskTexture", "RemoveMaskTexture", "SetSnapToPixelGrid", "SetTexelSnappingBias", "SetHorizTile", "SetVertTile",
	"SetVertexOffset",
}) do
	Texture[name] = noop
end

---------------------------------------------------------------------------
-- Text: what font strings and edit boxes share
---------------------------------------------------------------------------
-- Painted: _text, _font, _fontSize, _textColor, _justifyH, _justifyV
local Text = {}

function Text:SetFont(file, size, flags)
	assert(type(file) == "string" and type(size) == "number" and size > 0, "SetFont")
	self._font, self._fontSize, self._fontFlags = file, size, flags
	moved()
	return true
end
function Text:GetFont() return self._font, self._fontSize, self._fontFlags or "" end

function Text:SetText(text)
	self._text = text == nil and "" or tostring(text)
	moved()
	if self._scripts then self:Run("OnTextChanged", false) end
end
function Text:SetFormattedText(pattern, ...) self:SetText(pattern:format(...)) end
function Text:GetText() return self._text or "" end

function Text:SetTextColor(r, g, b, a)
	assert(type(r) == "number" and type(b) == "number", "SetTextColor")
	self._textColor = { r, g, b, a or 1 }
end
function Text:GetTextColor()
	return unpack(self._textColor or { 1, 1, 1, 1 })
end
function Text:SetJustifyH(side) self._justifyH = side end
function Text:GetJustifyH() return self._justifyH or "CENTER" end
function Text:SetJustifyV(side) self._justifyV = side end
function Text:GetJustifyV() return self._justifyV or "MIDDLE" end
function Text:SetSpacing(spacing) self._spacing = spacing end
function Text:GetSpacing() return self._spacing or 0 end

for _, name in ipairs({ "SetFontObject", "GetFontObject", "SetShadowColor", "SetShadowOffset", "SetTextHeight" }) do
	Text[name] = noop
end

---------------------------------------------------------------------------
-- Font strings: line breaks and measures. A line is 1.2 times as high as its font
---------------------------------------------------------------------------
-- Painted: _wrap (false: one line), _maxLines
local FontString = { _isText = true }

function FontString:GetUnboundedStringWidth()
	return MeasureText(self._text or "", self._font or "", self._fontSize or 12)
end
function FontString:GetStringWidth() return self:GetUnboundedStringWidth() end
function FontString:GetWrappedWidth()
	local width = self:GetUnboundedStringWidth()
	if self._width and self._width > 0 then width = math.min(width, self._width) end
	return width
end

function FontString:SetWordWrap(on)
	self._wrap = on
	moved()
end
function FontString:CanWordWrap() return self._wrap ~= false end
FontString.SetNonSpaceWrap = noop
function FontString:SetMaxLines(count)
	self._maxLines = count
	moved()
end
function FontString:GetMaxLines() return self._maxLines or 0 end

-- (not in the game: the number of lines the text takes in this width)
function FontString:TextLines(width)
	if (self._text or "") == "" then return 1 end
	if self._wrap == false or self._maxLines == 1 or not width or width <= 0 then return 1 end
	local lines = WrapCount(self._text, self._font or "", self._fontSize or 12, width)
	if self._maxLines and self._maxLines > 0 then lines = math.min(lines, self._maxLines) end
	return lines
end
function FontString:GetNumLines()
	local _, _, width = Rect(self)
	return self:TextLines((width or 0) / effectiveScale(self))
end
function FontString:GetLineHeight() return (self._fontSize or 12) * 1.2 end
function FontString:GetStringHeight() return self:GetNumLines() * self:GetLineHeight() end
function FontString:IsTruncated()
	local _, _, width = Rect(self)
	width = width / effectiveScale(self)
	return self:GetUnboundedStringWidth() > (width + 0.5) * self:GetNumLines()
end

---------------------------------------------------------------------------
-- Frames, buttons, edit boxes and status bars (one table serves them all)
---------------------------------------------------------------------------
-- Painted for a status bar: _barColor, _value, _high
local Frame = {}

-- Scripts. Run is not in the game: it calls a script and keeps its error for the test
function Frame:SetScript(name, fn) self._scripts[name] = fn end
function Frame:GetScript(name) return self._scripts[name] end
function Frame:HasScript() return true end
function Frame:HookScript(name, fn)
	local old = self._scripts[name]
	if not old then
		self._scripts[name] = fn
		return
	end
	self._scripts[name] = function(...)
		old(...)
		fn(...)
	end
end
function Frame:Run(name, ...)
	local fn = self._scripts[name]
	if not fn then return end
	local ok, problem = xpcall(fn, debug.traceback, self, ...)
	if not ok then report(name, problem) end
end
function Frame:Click(button)
	if self._disabled then return end
	self:Run("OnClick", button or "LeftButton")
end

-- Shown and hidden: every visible child hears it before its parent
local function runForTree(frame, name)
	for _, child in ipairs(frame._children) do
		if child._shown and child._parent == frame and child._children then runForTree(child, name) end
	end
	frame:Run(name)
	if name == "OnHide" then frame._body, frame._wears = nil, nil end
end
function Frame:Show()
	if self._shown then return end
	self._shown = true
	if self:IsVisible() then runForTree(self, "OnShow") end
end
function Frame:Hide()
	if not self._shown then return end
	local wasVisible = self:IsVisible()
	self._shown = false
	if wasVisible then runForTree(self, "OnHide") end
end

-- What is inside. SetParent leaves a frame in its old parent's list, so the parent is asked too
function Frame:CreateTexture(name, layer, _, sublevel)
	return NewRegion("Texture", self, name, layer or "ARTWORK", sublevel or 0)
end
function Frame:CreateMaskTexture(name, layer) return NewRegion("MaskTexture", self, name, layer or "ARTWORK", 0) end
function Frame:CreateFontString(name, layer) return NewRegion("FontString", self, name, layer or "ARTWORK", 0) end
function Frame:GetRegions() return unpack(self._regions) end
function Frame:GetNumChildren() return #self._children end
function Frame:GetChildren()
	local children = {}
	for _, child in ipairs(self._children) do
		if child._parent == self then children[#children + 1] = child end
	end
	return unpack(children)
end

-- Level and strata: a frame takes its children along to a new level
local function raise(frame, by)
	frame._level = frame._level + by
	for _, child in ipairs(frame._children) do
		if child._parent == frame then raise(child, by) end
	end
end
function Frame:SetFrameLevel(level)
	assert(type(level) == "number")
	raise(self, level - self._level)
end
function Frame:GetFrameLevel() return self._level end
function Frame:SetFrameStrata(strata) self._strata = strata end
function Frame:GetFrameStrata()
	local frame = self
	while frame do
		if frame._strata then return frame._strata end
		frame = frame._parent
	end
	return "MEDIUM"
end
function Frame:SetClipsChildren(on) self._clips = on end
function Frame:DoesClipChildren() return self._clips == true end

-- Events
function Frame:RegisterEvent(event)
	EVENTS[event] = EVENTS[event] or {}
	EVENTS[event][self] = true
end
function Frame:RegisterUnitEvent(event) self:RegisterEvent(event) end
function Frame:UnregisterEvent(event)
	if EVENTS[event] then EVENTS[event][self] = nil end
end
function Frame:UnregisterAllEvents()
	for _, frames in pairs(EVENTS) do frames[self] = nil end
end

-- State
function Frame:Enable() self._disabled = nil end
function Frame:Disable() self._disabled = true end
function Frame:SetEnabled(on) self._disabled = not on end
function Frame:IsEnabled() return not self._disabled end
function Frame:EnableMouse(on) self._mouse = on ~= false end
function Frame:IsMouseEnabled() return self._mouse == true end
function Frame:IsMovable() return true end
function Frame:SetAttribute(name, value)
	self._attributes = self._attributes or {}
	self._attributes[name] = value
end
function Frame:GetAttribute(name) return self._attributes and self._attributes[name] end

-- Edit boxes
local typing -- the edit box with the cursor: only one has it
function Frame:SetFocus()
	if typing and typing ~= self then typing:ClearFocus() end
	typing = self
	self._focus = true
	self:Run("OnEditFocusGained")
end
function Frame:ClearFocus()
	if not self._focus then return end
	self._focus = nil
	if typing == self then typing = nil end
	self:Run("OnEditFocusLost")
end
function Frame:HasFocus() return self._focus == true end
function Frame:GetCursorPosition() return 0 end
function Frame:GetNumLetters() return #(self._text or "") end
function Frame:GetMaxLetters() return 0 end

-- 3D figures. _body: whose it is, "player" or "race 2 3"; _wears: the pieces that were tried on. Nothing stays in one that is hidden
function Frame:SetUnit(unit)
	if not self:IsVisible() then return end
	self._body, self._wears = unit, {}
	C_Timer.After(0.1, function() self:Run("OnModelLoaded") end)
end
function Frame:SetCustomRace(race, sex)
	assert(self._type == "DressUpModel" and (sex == 0 or sex == 1))
	if not self:IsVisible() then return end
	self._body, self._wears = "race " .. race .. " " .. sex, { "own clothes" }
	C_Timer.After(BODY_LOADS or 0.1, function()
		if not self._body then return end
		self._wears = { "own clothes" }
		self:Run("OnModelLoaded")
	end)
end
function Frame:Undress() self._wears = {} end
function Frame:TryOn(link)
	assert(link:match("^item:%d+"))
	self._wears[#self._wears + 1] = tonumber(link:match("item:(%d+)"))
end
function Frame:SetFacing(facing) self._facing = facing end

-- Status bars
function Frame:SetStatusBarTexture() self._barColor = self._barColor or { 1, 1, 1, 1 } end
function Frame:SetStatusBarColor(r, g, b, a) self._barColor = { r, g, b, a or 1 } end
function Frame:SetMinMaxValues(low, high) self._low, self._high = low, high end
function Frame:GetMinMaxValues() return self._low or 0, self._high or 1 end
function Frame:SetValue(value) self._value = value end
function Frame:GetValue() return self._value or 0 end

-- Accepted without any effect
for _, name in ipairs({
	"EnableKeyboard", "EnableMouseWheel", "HighlightText", "Lower", "Raise", "RegisterForClicks", "RegisterForDrag",
	"SetAutoFocus", "SetBackdrop", "SetBlinkSpeed", "SetClampRectInsets", "SetClampedToScreen",
	"SetCountInvisibleLetters", "SetCursorPosition", "SetDontSavePosition", "SetFixedFrameLevel", "SetFixedFrameStrata",
	"SetFlattensRenderLayers", "SetHighlightTexture", "SetHitRectInsets", "SetHyperlinksEnabled", "SetIsFrameBuffer",
	"SetMaxLetters", "SetMotionScriptsWhileDisabled", "SetMouseClickEnabled", "SetMouseMotionEnabled", "SetMovable",
	"SetMultiLine", "SetNormalTexture", "SetNumeric", "SetObeyStepOnDrag", "SetOrientation",
	"SetPropagateKeyboardInput", "SetPropagateMouseClicks", "SetPropagateMouseMotion", "SetPushedTextOffset",
	"SetPushedTexture", "SetResizable", "SetTextInsets", "SetThumbTexture", "SetToplevel", "SetUserPlaced",
	"SetValueStep", "StartMoving", "StopMovingOrSizing",
}) do
	Frame[name] = noop
end

---------------------------------------------------------------------------
-- Making them
---------------------------------------------------------------------------
local function join(...)
	local methods = {}
	for _, source in ipairs({ ... }) do
		for name, value in pairs(source) do methods[name] = value end
	end
	return { __index = methods }
end
local frameMeta, editBoxMeta = join(Region, Frame), join(Region, Frame, Text)
local textureMeta, fontStringMeta = join(Region, Texture), join(Region, Text, FontString)

local made = 0
function NewRegion(kind, parent, name, layer, sublevel)
	assert(type(sublevel) == "number" and sublevel >= -8 and sublevel <= 7, "sublevel " .. tostring(sublevel))
	made = made + 1
	local region = {
		_type = kind, _name = name, _parent = parent, _seq = made,
		_points = {}, _shown = true, _layer = layer, _sublevel = sublevel,
	}
	if kind == "FontString" then region._font, region._fontSize = "", 12 end
	parent._regions[#parent._regions + 1] = region
	return setmetatable(region, kind == "FontString" and fontStringMeta or textureMeta)
end

function CreateFrame(kind, name, parent)
	made = made + 1
	local frame = {
		_type = kind, _name = name, _parent = parent, _seq = made,
		_points = {}, _shown = true, _level = parent and parent._level + 1 or 0,
		_scripts = {}, _children = {}, _regions = {},
	}
	if kind == "EditBox" then frame._font, frame._fontSize = "", 12 end
	if parent then parent._children[#parent._children + 1] = frame end
	if name then _G[name] = frame end
	ALL[#ALL + 1] = frame
	return setmetatable(frame, kind == "EditBox" and editBoxMeta or frameMeta)
end

---------------------------------------------------------------------------
-- Time and events
---------------------------------------------------------------------------
C_Timer = {}
function C_Timer.After(delay, fn) TIMERS[#TIMERS + 1] = { at = NOW + delay, fn = fn } end
function C_Timer.NewTicker(delay, fn, count)
	local timer = { at = NOW + delay, fn = fn, every = delay, left = count }
	function timer.Cancel() timer.cancelled = true end
	function timer.IsCancelled() return timer.cancelled end
	TIMERS[#TIMERS + 1] = timer
	return timer
end
function C_Timer.NewTimer(delay, fn) return C_Timer.NewTicker(delay, fn, 1) end

local function runTimers()
	local timers = TIMERS
	TIMERS = {} -- (a timer made now runs in the next step at the earliest)
	for _, timer in ipairs(timers) do
		if timer.cancelled then
			-- dropped
		elseif timer.at > NOW then
			TIMERS[#TIMERS + 1] = timer
		else
			local ok, problem = xpcall(timer.fn, debug.traceback, timer)
			if not ok then report("timer", problem) end
			if timer.every and timer.left ~= 1 then
				timer.left = timer.left and timer.left - 1
				timer.at = NOW + timer.every
				TIMERS[#TIMERS + 1] = timer
			end
		end
	end
end

-- Lets time pass: timers, then OnUpdate of every visible frame, once each step
function Tick(seconds, step)
	step = step or 0.05
	local stop = NOW + seconds
	while NOW < stop - 1e-9 do
		NOW = NOW + step
		runTimers()
		for i = 1, #ALL do
			local frame = ALL[i]
			if frame._scripts.OnUpdate and frame:IsVisible() then frame:Run("OnUpdate", step) end
		end
	end
end

-- A game event for every frame that registered it
function Fire(event, ...)
	for frame in pairs(EVENTS[event] or {}) do frame:Run("OnEvent", event, ...) end
end

function GetTime() return NOW end
function debugprofilestop() return NOW * 1000 end
time, date = os.time, os.date -- (the real clock: only for "today" and the day of a run)
function GetGameTime() return 21, 34 end
function GetFramerate() return 60 end

---------------------------------------------------------------------------
-- The game's own frames
---------------------------------------------------------------------------
local function screenFrame(name)
	local frame = CreateFrame("Frame", name)
	frame:SetSize(SCREEN_W, SCREEN_H)
	frame:SetPoint("BOTTOMLEFT", nil, "BOTTOMLEFT", 0, 0)
end
screenFrame("UIParent")
screenFrame("WorldFrame")

CreateFrame("Frame", "Minimap", UIParent)
Minimap:SetSize(140, 140)
Minimap:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", -20, -20)

CreateFrame("GameTooltip", "GameTooltip", UIParent)
GameTooltip:Hide()
GameTooltip.SetOwner = noop
GameTooltip.AddLine, GameTooltip.SetText = noop, noop
GameTooltip.ClearLines = noop
function GameTooltip:SetHyperlink(link) TIP_LINK = link end

DEFAULT_CHAT_FRAME = {}
function DEFAULT_CHAT_FRAME.AddMessage(_, text) CHAT[#CHAT + 1] = text end
NUM_CHAT_WINDOWS = 10
STANDARD_TEXT_FONT = "Fonts\\FRIZQT__.TTF"
RAID_CLASS_COLORS = {}
UISpecialFrames, SlashCmdList = {}, {}

function GetPhysicalScreenSize() return SCREEN_W, SCREEN_H end
function GetScreenWidth() return SCREEN_W end
function GetScreenHeight() return SCREEN_H end
function GetCursorPosition() return 0, 0 end
function IsShiftKeyDown() return false end
function IsControlKeyDown() return false end
function IsAltKeyDown() return false end
function IsMouseButtonDown() return false end

---------------------------------------------------------------------------
-- The client and its settings
---------------------------------------------------------------------------
function GetBuildInfo() return "1.60.1", "1", "x", 16001 end
function GetLocale() return ME.locale end
function GetRealmName() return "Forever" end
function GetNormalizedRealmName() return "Forever" end
function GetCVar() return "1" end
function GetCVarBool() return true end
SetCVar = noop
C_CVar = { GetCVar = GetCVar, GetCVarBool = GetCVarBool }
C_AddOns = { GetAddOnMetadata = noop, IsAddOnLoaded = function() return true end }

function PlaySound() return true end
function PlaySoundFile() return true end
StopSound = noop

function geterrorhandler()
	return function(problem) ERRORS[#ERRORS + 1] = tostring(problem) end
end
function securecallfunction(fn, ...) return fn(...) end
hooksecurefunc = noop
-- The game's box for a group invite. A test puts it up with POPUP = { which = "PARTY_INVITE" }; DECLINED tells if the
-- invite was turned down, which hiding the box does unless it is marked as accepted
function StaticPopup_FindVisible(which) if POPUP and POPUP.which == which then return POPUP end end
function StaticPopup_Hide(which)
	if not POPUP or POPUP.which ~= which then return end
	if not POPUP.inviteAccepted then DECLINED = true end
	POPUP = nil
end

-- There, but empty: the addon finds no function in them
C_Texture, C_UnitAuras, C_FriendList = {}, {}, {}

---------------------------------------------------------------------------
-- The player, set through ME
---------------------------------------------------------------------------
--   leader               leads the group
--   inside               is in a dungeon
--   instance, instanceID the dungeon's name and map id, as the game tells them (nil: the game says nothing)
--   hp, armour           numbers of the character
--   shield               carries one
--   form                 stance or form: 2 is a warrior's Defensive Stance, 1 a druid's bear form
--   wear                 durability of the gear, 0 to 100
--   locked               the game holds addon messages back
function UnitIsGroupLeader() return ME.leader == true end
function IsInInstance() return ME.inside == true, ME.inside and "party" or "none" end
function GetInstanceInfo()
	if ME.instance then return ME.instance, "party", 1, "", 5, 0, false, ME.instanceID end
end
function UnitArmor() return ME.armour or 3000, ME.armour or 3000 end
function UnitDefenseSkill() return 300, 40 end
function GetShapeshiftForm() return ME.form or 1 end
function GetInventoryItemDurability(slot)
	if slot < 11 then return ME.wear or 80, 100 end
end

---------------------------------------------------------------------------
-- Worn gear. Wear("plate") dresses the player in one of the sets; ME.shield = false takes the shield off again.
---------------------------------------------------------------------------
LOADING = {} -- [item id] = true: the client has not loaded this item yet
WORN = {}    -- [slot] = item link
local ITEMS = {} -- [item id] = { name, quality, item level, kind }
local SETS = { -- { slot, item id, name, quality, item level, kind, enchant }
	plate = {
		{ 1, 12640, "Lionheart Helm", 4, 61, "INVTYPE_HEAD", 1503 },
		{ 2, 18404, "Onyxia Tooth Pendant", 4, 74, "INVTYPE_NECK" },
		{ 3, 12557, "Ebonsteel Spaulders", 3, 57, "INVTYPE_SHOULDER" },
		{ 5, 11195, "Deathbone Chestplate", 3, 61, "INVTYPE_CHEST" },
		{ 6, 14620, "Deathbone Girdle", 3, 61, "INVTYPE_WAIST" },
		{ 7, 14623, "Deathbone Legguards", 3, 61, "INVTYPE_LEGS" },
		{ 8, 14621, "Deathbone Sabatons", 3, 61, "INVTYPE_FEET" },
		{ 9, 12550, "Runed Golem Shackles", 3, 58, "INVTYPE_WRIST" },
		{ 10, 13072, "Stonegrip Gauntlets", 3, 52, "INVTYPE_HAND" },
		{ 11, 11669, "Naglering", 3, 54, "INVTYPE_FINGER" },
		{ 12, 10795, "Drakeclaw Band", 3, 56, "INVTYPE_FINGER" },
		{ 13, 10779, "Demon's Blood", 2, 51, "INVTYPE_TRINKET" },
		{ 15, 13397, "Stoneskin Gargoyle Cape", 3, 61, "INVTYPE_CLOAK" },
		{ 16, 12584, "Quel'Serrar", 4, 71, "INVTYPE_WEAPONMAINHAND", 1900 },
		{ 17, 12602, "Draconian Deflector", 3, 63, "INVTYPE_SHIELD", 929 },
		{ 18, 12651, "Blackcrow", 3, 59, "INVTYPE_RANGEDRIGHT" },
	},
	cloth = {
		{ 1, 9429, "Miner's Hat of the Deep", 2, 46, "INVTYPE_HEAD" },
		{ 5, 6622, "Robes of the Lich", 3, 44, "INVTYPE_ROBE" },
		{ 7, 7554, "Wizard's Pantaloons", 2, 42, "INVTYPE_LEGS" },
		{ 8, 9936, "Aboriginal Footwraps", 1, 38, "INVTYPE_FEET" },
		{ 16, 9452, "Hydrocane", 3, 45, "INVTYPE_2HWEAPON", 1903 },
	},
}
for _, set in pairs(SETS) do
	for _, item in ipairs(set) do ITEMS[item[2]] = { item[3], item[4], item[5], item[6] } end
end
function Wear(name)
	WORN = {}
	for _, item in ipairs(SETS[name]) do
		WORN[item[1]] = "|cffffffff|Hitem:" .. item[2] .. ":" .. (item[7] or "") .. ":::::::60:::::::|h[" .. item[3] .. "]|h|r"
	end
	Fire("PLAYER_EQUIPMENT_CHANGED", 1)
end
function GetInventoryItemLink(_, slot)
	if slot ~= 17 or ME.shield ~= false then return WORN[slot] end
end
function IconKind(icon) return ITEMS[icon - 130000] and ITEMS[icon - 130000][4] end
local function itemOf(link)
	local id = tonumber(link:match("item:(%d+)"))
	return ITEMS[id], id
end
C_Item = {}
function C_Item.GetItemInfo(link)
	local item, id = itemOf(link)
	if not item or LOADING[id] then return nil end
	return item[1], "|Hitem:" .. id .. "|h[" .. item[1] .. "]|h", item[2], item[3], 0, "Armor", "", 1, item[4], 130000 + id
end
function C_Item.GetItemInfoInstant(link)
	local item, id = itemOf(link)
	if item then return id, "Armor", "", item[4], 130000 + id end
end
function C_Item.GetDetailedItemLevelInfo(link)
	local item = itemOf(link)
	return item and item[3]
end

C_Map = {}
function C_Map.GetBestMapForUnit() return ME.map end
function C_Map.GetMapInfo(id) return { name = ME.zone, mapID = id } end
function C_Map.GetPlayerMapPosition()
	return { GetXY = function() return ME.x, ME.y end }
end
function C_Map.GetMapArtLayers()
	return { { layerWidth = 1002, layerHeight = 668, tileWidth = 256, tileHeight = 256 } }
end
function C_Map.GetMapArtLayerTextures() -- (numbers, so client.py paints plain tiles)
	local tiles = {}
	for i = 1, 12 do tiles[i] = 9000 + i end
	return tiles
end

---------------------------------------------------------------------------
-- The group, set through GROUP and PEOPLE
---------------------------------------------------------------------------
local function nameOf(unit)
	if unit == "player" then return ME.name end
	local index = tostring(unit):match("^party(%d)$")
	return index and GROUP[tonumber(index)]
end
local function person(unit)
	local name = nameOf(unit)
	return name and PEOPLE[name] or {}
end

function IsInGroup() return #GROUP > 0 end
function IsInRaid() return false end
function IsInGuild() return false end
function GetNumGroupMembers() return #GROUP > 0 and #GROUP + 1 or 0 end

function UnitExists(unit) return nameOf(unit) ~= nil end
function UnitIsUnit(a, b) return nameOf(a) == nameOf(b) end
function UnitName(unit) return nameOf(unit) end
function UnitNameUnmodified(unit) return nameOf(unit) end
function GetUnitName(unit) return nameOf(unit) end
function UnitFullName(unit) return nameOf(unit), "Forever" end
function UnitGUID(unit) return nameOf(unit) and "Player-1-" .. nameOf(unit) end

function UnitClass(unit)
	local class = unit == "player" and ME.class or person(unit).class or "ROGUE"
	return class, class
end
function UnitLevel() return ME.level end
function UnitRace() return "Orc", "Orc", 2 end
function UnitSex() return ME.sex or 2 end
function UnitIsVisible(unit) return NEAR == true and unit ~= "target" end -- (NEAR: the group is close enough to be drawn)
function GetInventorySlotInfo(name) return 1, "Interface\\PaperDoll\\UI-PaperDoll-Slot-" .. name end
-- Everybody the client knows by GUID: PLAYERS[guid] = class
PLAYERS = {}
function GetPlayerInfoByGUID(guid) if PLAYERS[guid] then return PLAYERS[guid], PLAYERS[guid] end end
function UnitFactionGroup() return "Horde", "Horde" end
function UnitGroupRolesAssigned(unit) return person(unit).role or "NONE" end

function UnitHealth(unit) return unit == "player" and (ME.hp or 4200) or person(unit).hp or 80 end
function UnitHealthMax(unit) return unit == "player" and (ME.hp or 4200) or 100 end
function UnitPower(unit) return person(unit).mana or 70 end
function UnitPowerMax() return 100 end
function UnitIsDeadOrGhost(unit) return person(unit).dead == true end
function UnitIsConnected(unit) return not person(unit).off end
function UnitThreatSituation(unit) return person(unit).threat end
function UnitIsAFK() return false end
function UnitAffectingCombat() return false end
function InCombatLockdown() return false end

C_PartyInfo = {}
function C_PartyInfo.InviteUnit(name) INVITED = name end
function C_PartyInfo.DoReadyCheck() CHECKED = true end
function C_PartyInfo.DoCountdown(seconds) COUNTED = seconds end
function AcceptGroup() ACCEPTED = true end

---------------------------------------------------------------------------
-- Chat and addon messages. flow.py carries SENT to the other clients
---------------------------------------------------------------------------
CHANNELS = { LookingForGroup = 4 } -- the game's own, by name
function GetChannelName(channel)
	if channel == 1 then return 1, "General" end
	if channel == CHANNEL then return 5, channel end
	if CHANNELS[channel] then return CHANNELS[channel], channel end
	return 0
end
function JoinTemporaryChannel(name) CHANNEL = name end
function ChatFrame_OpenChat(text) OPENCHAT = text end

C_ChatInfo = {}
function C_ChatInfo.RegisterAddonMessagePrefix() return true end
function C_ChatInfo.SendAddonMessage(prefix, text, route, target)
	assert(#text <= 255)
	if ME.locked then return 11 end -- (as in some boss fights: Enum.SendAddonMessageResult.AddOnMessageLockdown)
	SENT[#SENT + 1] = { prefix, text, route, tostring(target) }
	return 0
end
function C_ChatInfo.SendChatMessage(text, route) SAID[#SAID + 1] = route .. ": " .. text end

---------------------------------------------------------------------------
-- Small helpers the game adds to Lua
---------------------------------------------------------------------------
function CreateColor(r, g, b, a)
	return { r = r, g = g, b = b, a = a or 1, GetRGBA = function() return r, g, b, a end }
end
function GetCoinTextureString(copper) return copper .. "c" end

function wipe(t)
	for key in pairs(t) do t[key] = nil end
	return t
end
table.wipe = wipe

function strsplit(separator, text)
	local parts = {}
	local pattern = "(.-)" .. separator:gsub("%p", "%%%0")
	for part in (text .. separator):gmatch(pattern) do parts[#parts + 1] = part end
	return unpack(parts)
end
function strtrim(text)
	return (text:gsub("^%s+", ""):gsub("%s+$", ""))
end

tinsert, tremove = table.insert, table.remove
format, strlower, strupper = string.format, string.lower, string.upper
floor, max, min = math.floor, math.max, math.min
bit = BIT
