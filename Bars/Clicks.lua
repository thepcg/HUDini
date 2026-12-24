--[[--------------------------------------------------------------------------
	HUDini - Clicks

	Each unit on the HUD takes clicks, like Blizzard's unit frames: you, your
	target, its target, your pet and your party.

		left-click    target that unit
		right-click   its menu (inspect, trade, invite, set focus, raid marks...)

	Your pet's buttons take clicks too (Bars/PetButtons.lua).

	Only a secure button may target a unit or open its menu, so each plate
	gets an invisible SecureUnitButtonTemplate laid over it. Blizzard runs the
	click itself: "type1 = target", "type2 = togglemenu".

	A secure button is protected in combat: it cannot be moved, shown or
	hidden. Worse, the lock spreads. A protected frame makes its parent, and
	any frame it is anchored to, protected as well, and HUDini moves its bars
	in combat (a new target re-runs the layout). So the buttons stay out of
	HUDini's tree. Each one hangs off UIParent at the spot its plate has on
	screen, worked out out of combat. Nothing in HUDini ever gets locked.

	Showing and hiding in combat goes through a state driver, a macro
	condition the game evaluates for us, with no addon code involved:

		target   "[@target,exists] show; hide"
		yours    "[combat] <show in combat?>; <body shown now?>"
		pet      as yours, but only while you have a pet
		party    as yours, but only for a member who is there, and no raid

	Out of combat the driver strings are rebuilt whenever the HUD changes
	(ns.SyncClicks). A change during a fight waits for the fight to end. The
	layout keeps every row in its slot mid fight, so a button stays on its plate.

	An unlocked HUD drops them all, so they never cover the blue box you
	drag. Options > Bars turns the whole thing off.

	Clique and other click-cast addons find the buttons in ClickCastFrames.
----------------------------------------------------------------------------]]

local ADDON, ns = ...

local HUDini = ns.HUDini
local Bars = ns.Bars

-- The buttons, by name. spot: where on the HUD it is now, or nil. driver:
-- when it is there.
local buttons, order = {}, {}

local function Add(name, make, spot, driver)
	local b = make()
	b:Hide()
	buttons[name] = { button = b, spot = spot, driver = driver }
	order[#order + 1] = name
	return b
end

local function UnitButton(name, unit)
	local b = CreateFrame("Button", "HUDiniClick_" .. name, UIParent, "SecureUnitButtonTemplate")
	b:SetAttribute("unit", unit)
	b:SetAttribute("*type1", "target")
	b:SetAttribute("*type2", "togglemenu")
	b:RegisterForClicks("AnyUp")
	b.unit = unit

	ClickCastFrames = ClickCastFrames or {}
	ClickCastFrames[b] = true
	return b
end

--------------------------------------------------------------------------------
-- Placing a button
--------------------------------------------------------------------------------

-- A spot is x, y (its bottom left), width and height from the top left of
-- its node, in the node's scale: the anchor, or what an unlinked frame hangs
-- from (HUDini:Stand). A node never hides, so its corner is always known,
-- even while the plate itself is hidden (no target yet).
local function Place(b, spot)
	if not spot then return false end
	local node = spot.node or HUDini
	local left, top = node:GetLeft(), node:GetTop()
	if not (left and top) then return false end

	-- From the node's scale to UIParent's.
	local ratio = node:GetEffectiveScale() / UIParent:GetEffectiveScale()
	local under = spot.under or 0

	b:SetFrameStrata(HUDini:GetFrameStrata())
	b:SetFrameLevel(HUDini:GetFrameLevel() + 20)
	b:ClearAllPoints()
	b:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", (left + spot.x) * ratio, (top + spot.y + under) * ratio)
	b:SetSize(spot.width * ratio, (spot.height - under) * ratio)
	return true
end

--------------------------------------------------------------------------------
-- When each button is there
--------------------------------------------------------------------------------

-- A driver string per button. Registered again only when it changes.
local driven = {}

local function Drive(b, state)
	if driven[b] == state then return end
	driven[b] = state
	RegisterStateDriver(b, "visibility", state)
end

-- What hangs in the body comes and goes with it. In a fight the body shows
-- when "Show in combat" is on, or always when hiding is off. Out of one, it
-- is up right now or it is not. first: a rule that comes before.
local function WithBody(first)
	local db = HUDiniDB
	local inFight = ((not db.hideWhenIdle) or db.showInCombat) and "show" or "hide"
	local now     = HUDini.body:IsShown() and "show" or "hide"
	return ("%s[combat] %s; %s"):format(first or "", inFight, now)
end

-- The spot of a small unit's plate, while its part is on.
local function Small(unit, setting)
	return function()
		local f = HUDiniDB[setting] and Bars.smallUnits[unit]
		return f and f.spot
	end
end

local TargetTarget = Small("targettarget", "showTargetTarget")

Add("health", function() return UnitButton("health", "player") end,
	function() return HUDiniDB.showHealth and Bars.spots.player end,
	function() return WithBody() end)
Add("targethealth", function() return UnitButton("targethealth", "target") end,
	function() return HUDiniDB.showTargetHealth and Bars.spots.target end,
	function() return "[@target,exists] show; hide" end) -- locale: skip a secure state driver
Add("targettarget", function() return UnitButton("targettarget", "targettarget") end,
	-- Its plate goes with your target's (UnitPlates.lua), so its click does too.
	function() return HUDiniDB.showTargetHealth and TargetTarget() end,
	function() return "[@targettarget,exists] show; hide" end) -- locale: skip a secure state driver
Add("pet", function() return UnitButton("pet", "pet") end,
	function() return Bars.PetSlot() and Bars.spots.pet end,
	function() return WithBody("[@pet,noexists] hide; ") end) -- locale: skip a secure state driver
for i = 1, 4 do
	local unit = "party" .. i -- locale: skip a unit
	Add(unit, function() return UnitButton(unit, unit) end, Small(unit, "showParty"),
		function() return WithBody(("[group:raid][@%s,noexists] hide; "):format(unit)) end) -- locale: skip a secure state driver
end
for i = 1, NUM_PET_ACTION_SLOTS or 10 do
	Add("petbutton" .. i, function() return Bars.PetClick(i) end, -- locale: skip a button's key
		function()
			local f = HUDiniDB.showPetButtons and Bars.petButtons[i]
			return f and f.placed
		end,
		function() return WithBody("[@pet,noexists] hide; ") end) -- locale: skip a secure state driver
end

local function Apply()
	local db = HUDiniDB
	if not db then return end

	local on = db.clickBars and db.locked
	for _, name in ipairs(order) do
		local entry = buttons[name]
		local b = entry.button
		-- Your pet's buttons are for clicking: the switch for clicks on the
		-- plates leaves them on.
		local pet = name:find("^petbutton") ~= nil
		local placed = (on or pet and db.locked) and Place(b, entry.spot())
		Drive(b, placed and entry.driver() or "hide")
		if placed and pet then Bars.DressPetClick(b, tonumber(name:match("%d+$"))) end
	end
end

--------------------------------------------------------------------------------
-- Keeping up with the HUD
--
-- Many things call SyncClicks in one burst (a layout, then its visibility
-- pass). They fold into one Apply on the next frame, after the layout has
-- settled. In combat it waits for the fight to end.
--------------------------------------------------------------------------------

local queued, waiting = false, false

function ns.SyncClicks()
	if queued then return end
	queued = true
	C_Timer.After(0, function()
		queued = false
		if InCombatLockdown() then
			waiting = true
			return
		end
		waiting = false
		Apply()
	end)
end

-- The body fading out, or coming back, changes your button's driver.
HUDini.body:HookScript("OnShow", ns.SyncClicks)
HUDini.body:HookScript("OnHide", ns.SyncClicks)

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_REGEN_ENABLED")
events:RegisterEvent("PLAYER_ENTERING_WORLD")
events:RegisterEvent("UI_SCALE_CHANGED")
events:RegisterEvent("DISPLAY_SIZE_CHANGED")

events:SetScript("OnEvent", function(self, event)
	if event == "PLAYER_REGEN_ENABLED" and not waiting then return end
	ns.SyncClicks()
end)

ns.On("LOCK", function() ns.SyncClicks() end)
