--[[--------------------------------------------------------------------------
	HUDini - Options: the controls

	A switch, a choice, a slider, a color, a text box and a button, in the
	HUD's own skin (Look/Skin.lua). A control knows how it looks and feels; it
	knows no setting. Its owner gives it a value (Set) and hears of a change
	(OnPick).

	Every control has the same five looks, so a player learns them once:
		at rest     a dim gold line
		pointed at  a bright gold line
		held        one step darker
		chosen      gold ground (a tab, a page), green ground (a switch)
		off         see-through, and it takes no click

	A click makes the game's own soft click, as its options do.
----------------------------------------------------------------------------]]

local ADDON, ns = ...

local Theme = ns.Theme
local MEDIA = "Interface\\AddOns\\" .. ADDON .. "\\Media\\"

local W = {}
ns.Widgets = W

W.HEIGHT = 22          -- a control
W.WIDTH = 170          -- a choice, a slider, a text box
W.GRAY = 0.38          -- how much of an off control shows

local G = _G -- the game's names that a client may lack

local function Click(on)
	local kit = G.SOUNDKIT
	local id = kit and (on == false and kit.IG_MAINMENU_OPTION_CHECKBOX_OFF or kit.IG_MAINMENU_OPTION_CHECKBOX_ON)
	if id and PlaySound then PlaySound(id) end
end
W.Click = Click

function W.Text(parent, font, justify)
	local fs = parent:CreateFontString(nil, "OVERLAY", font or "GameFontHighlightSmall")
	fs:SetJustifyH(justify or "LEFT")
	fs:SetWordWrap(false)
	return fs
end

local function Art(parent, file, layer, w, h)
	local t = parent:CreateTexture(nil, layer)
	t:SetTexture(MEDIA .. file)
	t:SetSize(w, h)
	return t
end
W.Art = Art

-- The dark ground with its gold line, that shows a pointer over it.
local function Face(b)
	b.ground = b:CreateTexture(nil, "BACKGROUND")
	b.ground:SetAllPoints()
	b.ground:SetColorTexture(unpack(Theme.control))
	b.edge = ns.SkinEdge(b, Theme.edgeSoft, 1, "BORDER")
	local function Paint()
		local lit = b.over and b.live ~= false
		b.edge:SetVertexColor(unpack(b.chosen and Theme.gold or lit and Theme.edge or Theme.edgeSoft))
		b.ground:SetColorTexture(unpack(b.chosen and Theme.chosen or b.held and Theme.held or Theme.control))
	end
	b.Paint = Paint
	b:HookScript("OnEnter", function() b.over = true Paint() end)
	b:HookScript("OnLeave", function() b.over = false b.held = false Paint() end)
	b:HookScript("OnMouseDown", function() b.held = b.live ~= false Paint() end)
	b:HookScript("OnMouseUp", function() b.held = false Paint() end)
	return b
end
W.Face = Face

-- Off: see-through, and deaf.
local function SetLive(self, live)
	self.live = live and true or false
	self:SetAlpha(live and 1 or W.GRAY)
	self:EnableMouse(self.live)
	if self.Paint then self.Paint() end
end

--------------------------------------------------------------------------------
-- A button, a tab
--------------------------------------------------------------------------------

function W.Button(parent, width, click)
	local b = CreateFrame("Button", nil, parent)
	b:SetSize(width or W.WIDTH, W.HEIGHT)
	Face(b)
	b.label = W.Text(b, "GameFontHighlightSmall", "CENTER")
	b.label:SetPoint("LEFT", 6, 0)
	b.label:SetPoint("RIGHT", -6, 0)
	b.SetLive = SetLive
	function b:Say(text) self.label:SetText(text) end
	-- As wide as its words.
	function b:Fit(text, least)
		self:Say(text)
		self:SetWidth(math.max(least or 0, self.label:GetStringWidth() + 22))
		return self:GetWidth()
	end
	function b:Choose(on)
		self.chosen = on and true or false
		self.label:SetFontObject(on and "GameFontNormalSmall" or "GameFontHighlightSmall")
		self.Paint()
	end
	b:SetScript("OnClick", function(self)
		Click()
		if self.OnPick then self.OnPick(self) elseif click then click(self) end
	end)
	return b
end

-- A page of a tab: a button with no frame until you point at it or are on it,
-- so it does not look like a button that does something.
function W.Page(parent, width)
	local b = W.Button(parent, width)
	local Paint = b.Paint
	b.Paint = function()
		Paint()
		b.ground:SetShown(b.chosen or b.held or false)
		b.edge:SetShown(b.chosen or b.over or false)
	end
	for _, event in ipairs({ "OnEnter", "OnLeave", "OnMouseDown", "OnMouseUp" }) do -- locale: skip event names
		b:HookScript(event, function() b.Paint() end)
	end
	b.Paint()
	return b
end

-- A tab: words alone, larger, with a gold line under the one you are on.
function W.Tab(parent)
	local b = CreateFrame("Button", nil, parent)
	b:SetHeight(26)
	b.label = W.Text(b, "GameFontHighlight", "CENTER")
	b.label:SetPoint("CENTER", 0, 1)
	b.under = b:CreateTexture(nil, "ARTWORK")
	b.under:SetPoint("BOTTOMLEFT")
	b.under:SetPoint("BOTTOMRIGHT")
	b.under:SetHeight(2)
	b.under:SetColorTexture(unpack(Theme.gold))
	b.Paint = function()
		b.label:SetFontObject(b.chosen and "GameFontNormal" or "GameFontHighlight")
		b.label:SetAlpha((b.chosen or b.over) and 1 or 0.7)
		b.under:SetShown(b.chosen or b.over or false)
		b.under:SetAlpha(b.chosen and 1 or 0.35)
	end
	b:SetScript("OnEnter", function() b.over = true b.Paint() end)
	b:SetScript("OnLeave", function() b.over = false b.Paint() end)
	function b:Fit(text)
		self.label:SetText(text)
		self:SetWidth(self.label:GetStringWidth() + 24)
	end
	function b:Choose(on)
		self.chosen = on and true or false
		self.Paint()
	end
	b:SetScript("OnClick", function(self)
		Click()
		if self.OnPick then self.OnPick(self) end
	end)
	return b
end

--------------------------------------------------------------------------------
-- A switch
--------------------------------------------------------------------------------

function W.Switch(parent)
	local b = CreateFrame("Button", nil, parent)
	b:SetSize(34, 18)
	b.rim = Art(b, "Pill", "BACKGROUND", 34, 18) -- locale: skip a file name
	b.rim:SetPoint("CENTER")
	b.pill = Art(b, "Pill", "BORDER", 32, 16) -- locale: skip a file name
	b.pill:SetPoint("CENTER")
	b.knob = Art(b, "Knob", "ARTWORK", 14, 14) -- locale: skip a file name
	b.Paint = function()
		b.rim:SetVertexColor(unpack(b.over and b.live ~= false and Theme.edge or Theme.edgeSoft))
		b.pill:SetVertexColor(unpack(b.on and Theme.on or Theme.control))
		b.knob:SetVertexColor(unpack(b.on and Theme.knob or Theme.knobOff))
		b.knob:ClearAllPoints()
		b.knob:SetPoint(b.on and "RIGHT" or "LEFT", b.on and -2 or 2, 0)
	end
	b:SetScript("OnEnter", function() b.over = true b.Paint() end)
	b:SetScript("OnLeave", function() b.over = false b.Paint() end)
	function b:Set(on)
		self.on = on and true or false
		self.Paint()
	end
	b.SetLive = SetLive
	b:SetScript("OnClick", function(self)
		if self.live == false then return end
		Click(not self.on)
		if self.OnPick then self.OnPick(not self.on) end
	end)
	b:Set(false)
	return b
end

--------------------------------------------------------------------------------
-- A choice: its face says what is picked, a click opens the game's menu
--------------------------------------------------------------------------------

-- fill: function(root), which fills the menu.
function W.OpenMenu(owner, fill)
	if GameTooltip then GameTooltip:Hide() end
	local menu = G.MenuUtil
	if menu and menu.CreateContextMenu then menu.CreateContextMenu(owner, function(_, root) fill(root) end) end
end

function W.Choice(parent, width)
	local b = W.Button(parent, width)
	b.label:SetJustifyH("LEFT")
	b.label:SetPoint("LEFT", 8, 0)
	b.label:SetPoint("RIGHT", -20, 0)
	b.arrow = Art(b, "Arrow", "ARTWORK", 12, 12) -- locale: skip a file name
	b.arrow:SetPoint("RIGHT", -6, 0)
	b.arrow:SetVertexColor(unpack(Theme.edge))
	b.OnPick = function(self)
		if self.Fill then W.OpenMenu(self, self.Fill) end
	end
	return b
end

--------------------------------------------------------------------------------
-- A slider: its value stands at its right
--------------------------------------------------------------------------------

local VALUE = 46 -- the room for the value

function W.Slider(parent, width)
	local s = CreateFrame("Slider", nil, parent)
	s:SetSize(width or W.WIDTH, W.HEIGHT)
	s:SetOrientation("HORIZONTAL")
	s:SetHitRectInsets(0, 0, 0, 0)
	s:SetObeyStepOnDrag(true)
	s.track = s:CreateTexture(nil, "BACKGROUND")
	s.track:SetHeight(4)
	s.track:SetPoint("LEFT", 0, 0)
	s.track:SetPoint("RIGHT", 0, 0)
	s.track:SetColorTexture(unpack(Theme.track))
	local thumb = Art(s, "Knob", "OVERLAY", 14, 14) -- locale: skip a file name
	s:SetThumbTexture(thumb)
	s.thumb = thumb
	s.fill = s:CreateTexture(nil, "BORDER")
	s.fill:SetHeight(4)
	s.fill:SetPoint("LEFT", s.track, "LEFT", 0, 0)
	s.fill:SetPoint("RIGHT", thumb, "CENTER", 0, 0)
	s.fill:SetColorTexture(unpack(Theme.edge))
	s.value = W.Text(s, "GameFontHighlightSmall", "RIGHT")
	s.value:SetPoint("LEFT", s, "RIGHT", 4, 0)
	s.value:SetWidth(VALUE - 4)

	s.Paint = function()
		thumb:SetVertexColor(unpack(s.over and s.live ~= false and Theme.gold or Theme.knob))
	end
	s:SetScript("OnEnter", function() s.over = true s.Paint() end)
	s:SetScript("OnLeave", function() s.over = false s.Paint() end)

	-- The whole width with the value; the track ends before it.
	function s:Wide(all) self:SetWidth(all - VALUE) end
	-- range: { low, high, step, format }.
	function s:Range(range)
		self.quiet, self.range = true, range
		self:SetMinMaxValues(range.low, range.high)
		self:SetValueStep(range.step)
		self.quiet = false
	end
	local function Say(v)
		local range = s.range
		s.value:SetText(range and range.format and range.format(v) or tostring(v))
	end
	function s:Set(v)
		self.quiet = true
		self:SetValue(v)
		self.quiet = false
		self.last = v
		Say(v)
	end
	-- The game gives a drag's value between two steps and in floating
	-- point: HUDini keeps the step itself.
	s:SetScript("OnValueChanged", function(self, v)
		if self.quiet or not self.range then return end
		local r = self.range
		v = r.low + math.floor((v - r.low) / r.step + 0.5) * r.step
		v = tonumber(("%.4f"):format(math.min(r.high, math.max(r.low, v))))
		if v == self.last then return end
		self.last = v
		Say(v)
		if self.OnPick then self.OnPick(v) end
	end)
	s.SetLive = SetLive
	s.Paint()
	return s
end

--------------------------------------------------------------------------------
-- A color, a text
--------------------------------------------------------------------------------

function W.Color(parent)
	local b = CreateFrame("Button", nil, parent)
	b:SetSize(44, 18)
	Face(b)
	b.swatch = b:CreateTexture(nil, "ARTWORK")
	b.swatch:SetPoint("TOPLEFT", 3, -3)
	b.swatch:SetPoint("BOTTOMRIGHT", -3, 3)
	function b:Set(hex)
		local ok, c = pcall(CreateColorFromHexString, hex)
		if ok and c then self.swatch:SetColorTexture(c.r, c.g, c.b) end
	end
	b.SetLive = SetLive
	b:SetScript("OnClick", function(self)
		Click()
		if self.OnPick then self.OnPick() end
	end)
	return b
end

-- Saved on Enter and when the box loses the keyboard, only when the player
-- changed it; Escape puts the saved text back.
function W.TextBox(parent, width)
	local e = CreateFrame("EditBox", nil, parent)
	e:SetSize(width or W.WIDTH, W.HEIGHT)
	Face(e)
	e:SetFontObject("GameFontHighlightSmall")
	e:SetTextInsets(8, 8, 0, 0)
	e:SetAutoFocus(false)
	function e:Set(text)
		self.saved = text or ""
		if not self:HasFocus() then self:SetText(self.saved) end
	end
	e.SetLive = SetLive
	local function Save(self)
		local text = self:GetText()
		if text ~= self.saved and self.OnPick then
			self.saved = text
			self.OnPick(text)
		end
	end
	e:SetScript("OnEnterPressed", function(self)
		Save(self)
		self:ClearFocus()
	end)
	e:SetScript("OnEscapePressed", function(self)
		self:SetText(self.saved or "")
		self:ClearFocus()
	end)
	e:SetScript("OnEditFocusLost", function(self)
		-- A box that adds (a buff's name) adds on Enter alone.
		if self.enterOnly then self:SetText(self.saved or "") else Save(self) end
	end)
	return e
end

--------------------------------------------------------------------------------
-- A window
--------------------------------------------------------------------------------

-- A tooltip for a control that has no row: its name, then what it does.
function W.Explain(frame, title, line)
	frame:HookScript("OnEnter", function(self)
		if not GameTooltip then return end
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:SetText(ns.Text(title), 1, 1, 1)
		if line then GameTooltip:AddLine(ns.Text(line), nil, nil, nil, true) end
		GameTooltip:Show()
	end)
	frame:HookScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
end

-- The cross that closes a window, or takes a line away.
function W.Cross(parent, size)
	local b = CreateFrame("Button", nil, parent)
	b:SetSize(size or 22, size or 22)
	b.x = Art(b, "Cross", "ARTWORK", (size or 22) - 2, (size or 22) - 2) -- locale: skip a file name
	b.x:SetPoint("CENTER")
	b.x:SetVertexColor(unpack(Theme.edge))
	b:SetScript("OnEnter", function() b.x:SetVertexColor(unpack(Theme.badText)) end)
	b:SetScript("OnLeave", function() b.x:SetVertexColor(unpack(Theme.edge)) end)
	return b
end

-- A window of words over everything else (setup, About): the plate of the
-- HUD on a solid ground, its title, its cross. Drag it by any part that takes
-- no click of its own. It keeps its place until a /reload: the game does not
-- save it (SetUserPlaced). A hide in the middle of a drag ends the drag.
function W.Shell(name, width)
	local f = CreateFrame("Frame", name, UIParent)
	f:SetWidth(width)
	f:SetFrameStrata("DIALOG")
	f:SetToplevel(true)
	f:EnableMouse(true)
	f:Hide()
	f.solid = f:CreateTexture(nil, "BACKGROUND", nil, -8)
	f.solid:SetPoint("TOPLEFT", 4, -4)
	f.solid:SetPoint("BOTTOMRIGHT", -4, 4)
	f.solid:SetColorTexture(Theme.ground[1], Theme.ground[2], Theme.ground[3], 1)
	ns.SkinPlate(f)
	f.title = W.Text(f, "GameFontNormalLarge")
	f.title:SetPoint("TOPLEFT", 20, -14)
	f.close = W.Cross(f)
	f.close:SetPoint("TOPRIGHT", -10, -10)
	f.close:SetScript("OnClick", function() f:Hide() end)

	local function Drop(self)
		self:StopMovingOrSizing()
		self:SetUserPlaced(false)
	end
	local function Drag(self)
		self.dragged = true
		self:StartMoving()
	end
	f:SetMovable(true)
	f:SetClampedToScreen(true)
	f:RegisterForDrag("LeftButton")
	f:SetScript("OnDragStart", Drag)
	f:SetScript("OnDragStop", Drop)
	f:SetScript("OnHide", Drop)
	return f
end
