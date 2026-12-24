--[[--------------------------------------------------------------------------
	HUDini - Options: your HUD as the menu

	While the options are open, the whole HUD shows, with a sample of each
	unit that is not there, and each part of it is a button: point at one and
	a gold line and its name come up, click it and the window shows its page.

	The buttons lie over the HUD and belong to the options. They change no
	frame of the HUD, and they are gone before a fight.

	Move your HUD is here too: the HUD unlocks, a small bar at the top of the
	screen says what to do, and Done locks it again.
----------------------------------------------------------------------------]]

local _, ns = ...

local Text = ns.Text
local W, Theme = ns.Widgets, ns.Theme

local Stage = {}
ns.Stage = Stage

local spots                -- the buttons, made at the first open
local HUDini = ns.HUDini
local Bars = ns.Bars
local AURAS = 28           -- the room of the small icons over the plates

--------------------------------------------------------------------------------
-- The parts
--------------------------------------------------------------------------------

-- Lay a button over the frames from first to last (its top left, its bottom
-- right). false: this part is not on the HUD now.
local function Over(b, first, last)
	last = last or first
	if not (first and last and first:IsVisible()) then return false end
	b:SetPoint("TOPLEFT", first, "TOPLEFT", -3, 3)
	b:SetPoint("BOTTOMRIGHT", last, "BOTTOMRIGHT", 3, -3)
	return true
end

local function Icons(b)
	local db, n = HUDiniDB, #HUDini.spells
	if n == 0 then return false end
	if db.growDown then return Over(b, HUDini) end
	-- A grid that grows up stands on its first row.
	b:SetPoint("BOTTOMLEFT", HUDini, "TOPLEFT", -3, -db.iconSize - 3)
	b:SetPoint("TOPRIGHT", HUDini, "TOPRIGHT", 3, HUDini:GetHeight() - db.iconSize + 3)
	return true
end

-- In the order they lie: a later one is over an earlier one.
local PARTS = {
	{ page = "page.icons", lay = Icons },
	{ page = "page.you", lay = function(b) return Over(b, Bars.plates.player) end },
	{ page = "page.target", lay = function(b) return Over(b, Bars.plates.target) end },
	{ page = "page.pet", lay = function(b) return Over(b, Bars.smallUnits.pet) end },
	{ page = "page.pet", lay = function(b)
		local first, last
		for i = 1, 10 do
			local f = Bars.petButtons[i]
			if f and f:IsVisible() then first, last = first or f, f end
		end
		return Over(b, first, last)
	end },
	{ page = "page.target", lay = function(b) return Over(b, Bars.smallUnits.targettarget) end },
	{ page = "page.others", lay = function(b) return Over(b, Bars.smallUnits.party1, Bars.smallUnits.party4) end },
	{ page = "page.you", lay = function(b) return Over(b, ns.GetBar("xp")) end },
}

local function Paint(b)
	local chosen = b.part.page == ns.OptionsWindow.Page()
	b.edge:SetShown(chosen or b.over)
	b.edge:SetVertexColor(unpack(b.over and Theme.gold or Theme.edge))
	b.glow:SetShown(b.over)
end

local function Build()
	spots = {}
	for i, part in ipairs(PARTS) do
		local b = CreateFrame("Button", nil, UIParent)
		b:SetFrameStrata("HIGH")
		b:SetFrameLevel(i * 2)
		b.part = part
		b.glow = b:CreateTexture(nil, "BACKGROUND")
		b.glow:SetAllPoints()
		b.glow:SetColorTexture(unpack(Theme.rowOver))
		b.edge = ns.SkinEdge(b, Theme.gold, 1)
		b:SetScript("OnEnter", function()
			b.over = true
			Paint(b)
			if not GameTooltip then return end
			GameTooltip:SetOwner(b, "ANCHOR_TOP")
			GameTooltip:SetText(Text(part.page), 1, 1, 1)
			GameTooltip:AddLine(Text("opt.stage.click"), nil, nil, nil, true)
			GameTooltip:Show()
		end)
		b:SetScript("OnLeave", function()
			b.over = false
			Paint(b)
			if GameTooltip then GameTooltip:Hide() end
		end)
		b:SetScript("OnClick", function()
			W.Click()
			ns.OptionsWindow.Go(part.page)
		end)
		b:Hide()
		spots[i] = b
	end
	Stage.spots = spots
end

-- Lay every button again: a change moved the HUD, or showed a part.
local function Lay()
	if not spots then Build() end
	local on = ns.OptionsShown()
	for _, b in ipairs(spots) do
		b:ClearAllPoints()
		b:SetShown(on and b.part.lay(b) or false)
		Paint(b)
	end
end

--------------------------------------------------------------------------------
-- What the HUD covers, for the window's place
--------------------------------------------------------------------------------

-- A frame's edges in the screen's own size.
local function Edges(f)
	local left, bottom, width, height = f:GetRect()
	if not left then return nil end
	local k = f:GetEffectiveScale() / UIParent:GetEffectiveScale()
	return left * k, bottom * k, (left + width) * k, (bottom + height) * k
end

-- The lowest and the highest line of the HUD and its small units.
function Stage.Span()
	local low, high
	for _, f in pairs(Bars.smallUnits) do
		if f:IsVisible() then
			local _, b, _, t = Edges(f)
			if b then low, high = math.min(low or b, b), math.max(high or t, t) end
		end
	end
	local function Add(f)
		local _, b, _, t = Edges(f)
		if b then low, high = math.min(low or b, b), math.max(high or t, t) end
	end
	Add(HUDini.mover)
	-- The frames that stand alone (HUD/Frame.lua).
	for _, node in pairs(HUDini.nodes) do
		if HUDiniDB.unlinkFrames and node.used then Add(node) end
	end
	-- The small icons over the plates (Bars/Layout.lua) come and go.
	if high then high = high + AURAS * HUDini:GetEffectiveScale() / UIParent:GetEffectiveScale() end
	local half = UIParent:GetHeight() / 2
	return low or half, high or half
end

-- The HUD's middle, from the screen's middle.
function Stage.Middle()
	local left, _, right = Edges(HUDini.mover)
	return left and (left + right) / 2 - UIParent:GetWidth() / 2 or 0
end

-- Stand a window beside the HUD, over or under it, where there is more room,
-- so it never covers what it changes. least, most: how high it may be; with
-- none, it keeps its own height.
function Stage.Beside(f, least, most)
	local gap = 10
	local low, high = Stage.Span()
	local screen = UIParent:GetHeight()
	local over, under = screen - high - 2 * gap, low - 2 * gap
	local above = over >= under
	if least then f:SetHeight(math.floor(math.min(most, math.max(least, above and over or under)))) end
	local h = f:GetHeight()
	f:ClearAllPoints()
	if above then
		f:SetPoint("BOTTOM", UIParent, "BOTTOM", Stage.Middle(), math.max(0, math.min(high + gap, screen - h)))
	else
		f:SetPoint("TOP", UIParent, "BOTTOM", Stage.Middle(), math.max(low - gap, h))
	end
end

--------------------------------------------------------------------------------
-- Move your HUD
--------------------------------------------------------------------------------

local bar, whenDone

local function Done()
	if not (bar and bar:IsShown()) then return end
	bar:Hide()
	HUDiniDB.locked = true
	HUDini:ApplyLock()
	ns.Fire("SAVED")
	local back = whenDone
	whenDone = nil
	if back and not InCombatLockdown() then back() end
end

function Stage.Move(back)
	if not bar then
		bar = CreateFrame("Frame", "HUDiniMoveBar", UIParent)
		bar:SetFrameStrata("HIGH")
		bar:SetPoint("TOP", 0, -60)
		bar:SetHeight(40)
		bar:EnableMouse(true)
		ns.SkinPlate(bar)
		bar.words = W.Text(bar, "GameFontHighlight")
		bar.words:SetPoint("LEFT", 14, 0)
		bar.done = W.Button(bar, 80, Done)
		bar.done:SetPoint("RIGHT", -10, 0)
		Stage.bar = bar
	end
	bar.words:SetText(Text("opt.stage.move"))
	bar.done:Say(Text("opt.stage.done"))
	bar:SetWidth(bar.words:GetStringWidth() + 80 + 40)
	bar:Show()
	whenDone = back
	HUDiniDB.locked = false
	HUDini:ApplyLock()
end

--------------------------------------------------------------------------------
-- Try your alerts: a sample of each on the HUD, for a few seconds
--------------------------------------------------------------------------------

local TRY = 8
local tries = 0

local function EndTry()
	if tries == 0 then return end
	tries = 0
	if not ns.testing then ns.ShowAlertSamples(false) end
end

function ns.TryAlerts()
	tries = tries + 1
	local mine = tries
	ns.ShowAlertSamples(true)
	C_Timer.After(TRY, function() if tries == mine then EndTry() end end)
end

--------------------------------------------------------------------------------

ns.On("OPTIONS", function(on)
	ns.previewing = on
	if not on then EndTry() end
	ns.SampleParts(on)
	HUDini:UpdateVisibility()
	Lay()
end)
ns.On("OPTIONS_PAGE", Lay)
ns.On("WHY_HOLD", function() return ns.previewing and Text("why.options") end)

-- A change of size moves the HUD's edges. The window follows once the mouse
-- is up, so a slider never slides away from the hand that holds it.
local waiting = false
local function Follow()
	if IsMouseButtonDown and IsMouseButtonDown("LeftButton") then return C_Timer.After(0.2, Follow) end
	waiting = false
	if ns.OptionsShown() then
		Lay()
		ns.OptionsWindow.Place()
	end
end
ns.On("PAINT", function()
	if waiting or not ns.OptionsShown() then return end
	waiting = true
	C_Timer.After(0.2, Follow)
end)

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_REGEN_DISABLED")
events:SetScript("OnEvent", function()
	-- A fight starts while you move it: it locks, and stays where it is.
	whenDone = nil
	Done()
end)
