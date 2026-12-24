--[[--------------------------------------------------------------------------
	HUDini - Small units

	The other units that matter in a fight, each a small version of the two
	plates (Bars/Layout.lua), so one glance reads them all the same way:

		your pet           one line in the foot of your plate
		target of target   a small plate right of the target's
		your party         up to four small plates left of yours

	A small unit is a name, a health bar with its percent, and a thin power
	bar. Dead, Ghost and Offline turn its bar gray with the word on it. A
	party member who is low gets a red edge, and one who is too far away to
	help is dim.

	The rule of this folder holds: health, power, names and range can be
	secret, so each goes from the game straight into a widget and is never
	read. The red edge is a color the game picks from HUDini's curve.

	Your pet's slot. A Hunter or Warlock who has had a pet keeps the slot, so
	the plate never jumps when the pet dies. Any other class gets it only
	while something counts as its pet. It changes only out of a fight.

	Your party shows in a party, not in a raid: a raid needs raid frames, and
	the game's are good (docs/design/addon-review.md).
----------------------------------------------------------------------------]]

local _, ns = ...

local HUDini = ns.HUDini
local Plain, Text = ns.Plain, ns.Text
local Bars = ns.Bars
local Ask, Color, Fill = Bars.Ask, ns.BarColor, Bars.Fill

local PAD = 5
local HEALTH, POWER = 9, 4
local TOT_WIDTH, PARTY_WIDTH = 112, 120
local GAP = 4          -- between two small plates, and to the large one
ns.PLATE_GAP = GAP
local ALERTS = 104     -- the room left of your plate for three alert icons
local LOW = 0.35       -- under this part of its health a unit is low
local FAR = 0.45       -- how much of a plate shows when its unit is too far

local GRAY = { 0.5, 0.5, 0.5 }

local units = {}       -- every small unit, by its unit
Bars.smallUnits = units

--------------------------------------------------------------------------------
-- One small unit
--------------------------------------------------------------------------------

-- The color of a low unit's edge, by its health: red under LOW, else clear.
-- The game picks from it, so HUDini never knows how low the unit is. nil on a
-- client without curves: no edge then.
local lowCurve
local function LowCurve()
	if lowCurve ~= nil then return lowCurve or nil end
	lowCurve = false
	local make = C_CurveUtil and C_CurveUtil.CreateColorCurve
	local step = Enum and Enum.LuaCurveType and Enum.LuaCurveType.Step
	if not (make and step and CreateColor) then return nil end
	local red = ns.Theme.missing
	local ok, curve = pcall(make)
	if ok and curve and pcall(function()
		curve:SetType(step)
		curve:AddPoint(0, CreateColor(red[1], red[2], red[3], 1))
		curve:AddPoint(LOW, CreateColor(red[1], red[2], red[3], 0))
	end) then
		lowCurve = curve
	end
	return lowCurve or nil
end

-- plain: no ground of its own (the pet's line is on your plate).
local function Create(unit, parent, look, plain)
	local f = CreateFrame("Frame", "HUDiniUnit_" .. unit, parent) -- locale: skip a frame name
	f.unit, f.look = unit, look
	if not plain then
		ns.SkinPlate(f)
		f.low = ns.SkinEdge(f, ns.Theme.missing, 0)
		f.low:SetAlpha(1)
		f.low:Hide()
	end

	f.health = ns.StyleBar(CreateFrame("StatusBar", nil, f), nil, look == "tot", look)
	f.power = ns.StyleBar(CreateFrame("StatusBar", nil, f), nil, look == "tot", look)
	for _, bar in ipairs({ f.health, f.power }) do
		bar.backdrop = bar:CreateTexture(nil, "BACKGROUND")
		bar.backdrop:SetPoint("TOPLEFT", -1, 1)
		bar.backdrop:SetPoint("BOTTOMRIGHT", 1, -1)
		bar.backdrop:SetColorTexture(unpack(ns.Theme.barBack))
	end

	local words = CreateFrame("Frame", nil, f)
	words:SetAllPoints()
	words:SetFrameLevel(f.health:GetFrameLevel() + 2)
	f.words = words
	f.name = ns.SkinText(words, "small", "LEFT")
	f.numbers = ns.SkinText(words, "small", "RIGHT")
	f.state = ns.SkinText(words, "tiny", "RIGHT")
	f.state:SetTextColor(unpack(ns.Theme.softText))
	f:Hide()
	units[unit] = f
	return f
end

-- Who a small plate is about, by the color of its name.
local function NameColor(unit)
	if Ask(UnitIsPlayer, unit) == true then
		local ok, _, class = pcall(UnitClass, unit)
		class = ok and Plain(class)
		local c = class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
		if c then return c.r, c.g, c.b end
	end
	return 1, 1, 1
end

local function HealthColor(f)
	if f.look ~= "tot" then return Color("health") end
	local reaction = Ask(UnitReaction, "player", f.unit)
	if type(reaction) == "number" then
		return Color(reaction <= 3 and "hostile" or reaction == 4 and "neutral" or "friendly")
	end
	return Color(Ask(UnitCanAttack, "player", f.unit) == true and "hostile" or "friendly")
end

local function Paint(bar, color)
	if bar.shownColor ~= color then ns.PaintBar(bar, color) end
end

-- Color a red edge by a unit's health: the game picks, and may keep the
-- answer secret, so it goes from the game to the edge unread.
local function PaintLow(edge, unit, alive)
	local curve = alive and LowCurve()
	local ok, color
	if curve then ok, color = pcall(UnitHealthPercent, unit, true, curve) end
	local shown = ok and type(color) == "table"
		and pcall(function() edge:SetVertexColor(color.r, color.g, color.b, color.a) end)
	edge:SetShown(shown and true or false)
end

local function UpdateHealth(f)
	local unit = f.unit
	local state = ns.UnitState(unit)
	if state then
		f.health:SetMinMaxValues(0, 1)
		f.health:SetValue(1)
		Paint(f.health, GRAY)
	else
		Fill(f.health, UnitHealth(unit), UnitHealthMax(unit))
		Paint(f.health, HealthColor(f))
	end
	f.state:SetText(state and Text("bars.state." .. state) or "")
	Bars.SetPercent(f.numbers, unit, state == nil)

	if not f.low or f.look ~= "party" then return end
	PaintLow(f.low, unit, state == nil)
end

local function UpdatePower(f)
	local unit = f.unit
	local ok, ptype, token = pcall(UnitPowerType, unit)
	ptype, token = ok and Plain(ptype) or nil, ok and Plain(token) or nil
	local okMost, most = pcall(UnitPowerMax, unit, ptype)
	if okMost and not ns.IsSecret(most) and (most or 0) <= 0 then
		f.power:SetMinMaxValues(0, 1)
		f.power:SetValue(0)
	elseif okMost then
		Fill(f.power, UnitPower(unit, ptype), most)
	end
	if token or not f.power.shownColor then Paint(f.power, ns.PowerColorFor(token or "MANA")) end
end

local function UpdateName(f)
	local ok, name = pcall(UnitName, f.unit)
	pcall(f.name.SetText, f.name, ok and name or "")
	f.name:SetTextColor(NameColor(f.unit))
end

-- Dim while the unit is too far away to help. The answer may be secret: the
-- widget takes it as it is.
local function UpdateRange(f)
	local ok, near, checked = pcall(UnitInRange, f.unit)
	if not ok or Plain(checked) == false then
		f:SetAlpha(1)
	elseif f.SetAlphaFromBoolean then
		pcall(f.SetAlphaFromBoolean, f, near, 1, FAR)
	else
		f:SetAlpha(Plain(near) == false and FAR or 1)
	end
end

-- Sample units, for test mode and while the options are open: with them on,
-- a unit that is not there shows one, so you see where it would stand.
local SAMPLES = {
	targettarget = { health = 0.8, power = 0.5 },
	party1 = { health = 0.9, power = 0.6 }, party2 = { health = 0.25, power = 0.8 },
	party3 = { health = 0.7, power = 0.3 }, party4 = { health = 1, power = 1 },
}

local function Sample(f)
	local s = SAMPLES[f.unit]
	f.name:SetText(Text("test." .. f.look)) -- locale: skip a key prefix
	f.name:SetTextColor(1, 1, 1)
	f.health:SetMinMaxValues(0, 1)
	f.health:SetValue(s.health)
	Paint(f.health, Color(f.look == "tot" and "friendly" or "health"))
	f.power:SetMinMaxValues(0, 1)
	f.power:SetValue(s.power)
	Paint(f.power, ns.PowerColorFor("MANA"))
	f.numbers:SetText(HUDiniDB.barNumbers ~= "off" and Text("bars.numbers.percent"):format(s.health * 100) or "")
	f.state:SetText("")
	f:SetAlpha(1)
	if f.look == "party" then f.low:SetShown(s.health < LOW) end
end

local function Update(f)
	if Bars.samples and Ask(UnitExists, f.unit) ~= true then return Sample(f) end
	UpdateName(f)
	UpdateHealth(f)
	UpdatePower(f)
	if f.mood then f.mood.Update() end
	if f.look == "party" then UpdateRange(f) end
end

local function Exists(unit) return Ask(UnitExists, unit) == true end

-- Stand a small plate at its place, its parts inside it.
-- at: what it hangs from (HUDini:Stand).
local function PlacePlate(f, at, x, y, w, h)
	f:SetScale(at.k)
	f:SetSize(w, h)
	f:ClearAllPoints()
	f:SetPoint("BOTTOMLEFT", at.node, "TOPLEFT", x, y)
	f.spot = { x = x, y = y, width = w, height = h, node = at.node, k = at.k }
	f.power:SetSize(w - 2 * PAD, POWER)
	f.power:ClearAllPoints()
	f.power:SetPoint("BOTTOMLEFT", PAD, PAD)
	f.health:SetSize(w - 2 * PAD, HEALTH)
	f.health:ClearAllPoints()
	f.health:SetPoint("BOTTOMLEFT", PAD, PAD + POWER + 2)

	-- The number sits at the end nearest the middle of the screen.
	local mirrored = f.look == "tot"
	local inner, outer = mirrored and "LEFT" or "RIGHT", mirrored and "RIGHT" or "LEFT"
	local out = mirrored and 1 or -1
	f.numbers:SetJustifyH(inner)
	f.numbers:ClearAllPoints()
	f.numbers:SetPoint("BOTTOM" .. inner, f.health, "TOP" .. inner, 0, 2)
	f.name:SetJustifyH(outer)
	f.name:ClearAllPoints()
	f.name:SetPoint("BOTTOM" .. outer, f.health, "TOP" .. outer, 0, 2)
	f.name:SetPoint(inner, f.numbers, outer, 4 * out, 0)
	f.state:ClearAllPoints()
	f.state:SetPoint("CENTER", f.health, "CENTER", 0, 0)
end

-- What a small plate is high: its line of text and its two bars.
local function PlateHeight()
	local text = math.max(8, (HUDiniDB.fontSize or 12) + ns.TEXT_STEPS.small)
	return 2 * PAD + POWER + 2 + HEALTH + 2 + text
end

-- The events a small unit follows, all of them for its unit.
local function Follow(M, unit)
	M:On({ "UNIT_HEALTH", "UNIT_MAXHEALTH", "UNIT_FLAGS", "UNIT_CONNECTION" }, function(_, who)
		local f = units[who]
		if f and f:IsShown() then UpdateHealth(f) end
	end, unpack(unit))
	M:On({ "UNIT_POWER_UPDATE", "UNIT_MAXPOWER", "UNIT_DISPLAYPOWER" }, function(_, who)
		local f = units[who]
		if f and f:IsShown() then UpdatePower(f) end
	end, unpack(unit))
	M:On("UNIT_NAME_UPDATE", function(_, who)
		local f = units[who]
		if f and f:IsShown() then UpdateName(f) end
	end, unpack(unit))
end

--------------------------------------------------------------------------------
-- Your pet
--------------------------------------------------------------------------------

local MOOD_ATLAS = {
	[1] = "UI-PetMad", -- locale: skip the game's atlas name
	[2] = "UI-PetNeutral", -- locale: skip the game's atlas name
	[3] = "UI-PetHappiness", -- locale: skip the game's atlas name
}

-- Your Hunter pet's mood: 1 unhappy, 2 content, 3 happy. nil for a demon,
-- no pet, or an answer the game will not give.
function ns.PetHappiness()
	if not _G.HasPetUI then return nil end
	local ok, hasUI, isHunterPet = pcall(_G.HasPetUI)
	if not (ok and Plain(hasUI) and Plain(isHunterPet)) then return nil end
	local info = _G.C_PetInfo
	local n = Ask((info and info.GetPetHappiness) or _G.GetPetHappiness)
	return type(n) == "number" and n or nil
end

local pet = ns.NewModule("pet", {
	label = "Your pet", -- locale: skip a debug name (/hud debug modules)
	isOn = function() return HUDiniDB.showPet and HUDiniDB.showHealth end,
	defaults = { showPet = true },
})

local KEEPS_PET = { HUNTER = true, WARLOCK = true }
local petSlot = false

-- True while the foot of your plate is your pet's. Kept as it is in a fight.
function Bars.PetSlot()
	if InCombatLockdown() then return petSlot end
	petSlot = false
	if pet:IsOn() then
		local there = Exists("pet")
		if KEEPS_PET[ns.ClassToken() or ""] then
			local mine = ns.ClassDB()
			if there then mine.hadPet = true end
			petSlot = mine.hadPet == true
		else
			petSlot = there
		end
	end
	return petSlot
end

local function PetLine()
	local f = units.pet
	if f then return f end
	f = Create("pet", HUDini.body, "pet", true)
	local mood = f.words:CreateTexture(nil, "OVERLAY")
	mood:Hide()
	mood.Update = function()
		local atlas = MOOD_ATLAS[ns.PetHappiness() or 0]
		if atlas and mood.atlas ~= atlas then
			mood.atlas = pcall(mood.SetAtlas, mood, atlas) and atlas or nil
		end
		local shown = atlas ~= nil and mood.atlas == atlas
		if f.moodShown ~= shown then
			f.moodShown = shown
			mood:SetShown(shown)
			f.name:SetPoint("LEFT", f, "LEFT", shown and 20 or 0, 0)
		end
	end
	f.mood = mood
	f.numbers = ns.SkinText(f.words, "tiny", "RIGHT")
	return f
end

local function PlacePet(spot)
	local f = PetLine()
	f.spot = spot
	f:SetSize(spot.width, spot.height)
	f:ClearAllPoints()
	f:SetPoint("BOTTOMLEFT", spot.node, "TOPLEFT", spot.x, spot.y)
	local bars = math.floor(spot.width * 0.6)
	f.power:SetSize(bars, 3)
	f.power:ClearAllPoints()
	f.power:SetPoint("BOTTOMRIGHT", 0, 1)
	f.health:SetSize(bars, HEALTH)
	f.health:ClearAllPoints()
	f.health:SetPoint("BOTTOMRIGHT", 0, 6)
	f.mood:SetSize(16, 16)
	f.mood:ClearAllPoints()
	f.mood:SetPoint("LEFT", 0, 0)
	f.name:ClearAllPoints()
	f.name:SetPoint("LEFT", f, "LEFT", f.moodShown and 20 or 0, 0)
	f.name:SetPoint("RIGHT", f.health, "LEFT", -6, 0)
	f.state:ClearAllPoints()
	f.state:SetPoint("CENTER", f.health, "CENTER", 0, 0)
	-- The percent stands on the bar's dark end, small.
	f.numbers:ClearAllPoints()
	f.numbers:SetPoint("RIGHT", f.health, "RIGHT", -3, 0)
end

-- The line stays while its slot does. With no pet it says so, softly.
function ns.UpdatePet()
	local f = units.pet
	if not f then return end
	f:SetShown(petSlot and pet.enabled)
	if not f:IsShown() then return end
	local there = Exists("pet")
	f.health:SetShown(there)
	f.power:SetShown(there)
	f.numbers:SetShown(there)
	if there then
		Update(f)
	else
		f.mood.Update()
		f.state:SetText("")
		f.name:SetText(Text("bars.noPet"))
		f.name:SetTextColor(unpack(ns.Theme.quietText))
	end
end

Follow(pet, { "pet" })
pet:On("UNIT_PET", function()
	-- A new pet may bring the slot, out of a fight.
	local was = petSlot
	if Bars.PetSlot() ~= was then HUDini:Layout() end
	ns.UpdatePet()
end, "player")
pet:On({ "UNIT_HAPPINESS", "PET_UI_UPDATE" }, function() ns.UpdatePet() end)
pet:On("PLAYER_REGEN_ENABLED", function()
	local was = petSlot
	if Bars.PetSlot() ~= was then HUDini:Layout() end
	ns.UpdatePet()
end)
function pet:OnEnable() if units.pet then ns.UpdatePet() end end
function pet:OnDisable() if units.pet then units.pet:Hide() end end

--------------------------------------------------------------------------------
-- Target of target
--------------------------------------------------------------------------------

local tot = ns.NewModule("targettarget", {
	label = "Target of target", -- locale: skip a debug name (/hud debug modules)
	isOn = function() return HUDiniDB.showTargetTarget and HUDiniDB.showTargetHealth end,
	defaults = { showTargetTarget = true },
})

-- The game sends no health event for this unit, so HUDini looks at it a few
-- times a second while you have a target.
local LOOK_EVERY = 0.25

function ns.UpdateTargetTarget()
	local f = units.targettarget
	if not f then return end
	f:SetShown(tot.enabled and (Exists("target") and Exists("targettarget")
		or Bars.samples and not Exists("target")) or false)
	if f:IsShown() then Update(f) end
end

function tot:OnEnable()
	tot:Every(LOOK_EVERY, ns.UpdateTargetTarget)
	ns.UpdateTargetTarget()
end
function tot:OnDisable() if units.targettarget then units.targettarget:Hide() end end
tot:On("PLAYER_TARGET_CHANGED", ns.UpdateTargetTarget)
tot:On("UNIT_TARGET", ns.UpdateTargetTarget, "target")

--------------------------------------------------------------------------------
-- Your party
--------------------------------------------------------------------------------

local PARTY = { "party1", "party2", "party3", "party4" }

local party = ns.NewModule("party", {
	label = "Your party", -- locale: skip a debug name (/hud debug modules)
	setting = "showParty",
	defaults = { showParty = true },
})

function ns.UpdateParty()
	local here = party.enabled and Ask(IsInRaid) ~= true
	local sample = Bars.samples and not Exists("party1")
	for _, unit in ipairs(PARTY) do
		local f = units[unit]
		if f then
			f:SetShown(here and (Exists(unit) or sample) or false)
			if f:IsShown() then Update(f) end
		end
	end
end

Follow(party, { "party1", "party2" })
-- A module takes two units for one event, so the other two have a part of
-- their own.
local partyMore = ns.NewModule("partymore", {
	label = "Your party, 3 and 4", -- locale: skip a debug name (/hud debug modules)
	isOn = function() return HUDiniDB.showParty end,
})
Follow(partyMore, { "party3", "party4" })

function party:OnEnable()
	party:Every(0.5, function()
		for _, unit in ipairs(PARTY) do
			local f = units[unit]
			if f and f:IsShown() then UpdateRange(f) end
		end
	end)
	ns.UpdateParty()
end
function party:OnDisable() ns.UpdateParty() end
party:On({ "GROUP_ROSTER_UPDATE", "PLAYER_ENTERING_WORLD" }, ns.UpdateParty)

--------------------------------------------------------------------------------
-- You, when you are low: the same red edge around your plate
--------------------------------------------------------------------------------

local low = ns.NewModule("lowhealth", {
	label = "Low health edge", -- locale: skip a debug name (/hud debug modules)
	isOn = function() return HUDiniDB.warnLowHealth and HUDiniDB.showHealth end,
	defaults = { warnLowHealth = true },
})
local lowEdge

function ns.UpdateLowHealth()
	local plate = Bars.plates.player
	if not plate then return end
	if not lowEdge then
		if not low.enabled then return end
		lowEdge = ns.SkinEdge(plate, ns.Theme.missing, 0)
		Bars.lowEdge = lowEdge
	end
	if low.enabled then PaintLow(lowEdge, "player", ns.UnitState("player") == nil) else lowEdge:Hide() end
end
low:On({ "UNIT_HEALTH", "UNIT_MAXHEALTH" }, ns.UpdateLowHealth, "player")
low:On({ "PLAYER_DEAD", "PLAYER_ALIVE", "PLAYER_UNGHOST", "PLAYER_ENTERING_WORLD" }, ns.UpdateLowHealth)
function low:OnEnable() ns.UpdateLowHealth() end
function low:OnDisable() ns.UpdateLowHealth() end

--------------------------------------------------------------------------------
-- Places (Bars/Layout.lua)
--------------------------------------------------------------------------------

-- totX, totY: where your target's target stands while it is linked.
function Bars.LayUnitPlates(spots, totX, totY)
	if spots.pet then PlacePet(spots.pet) end

	local high = PlateHeight()
	if tot:IsOn() then
		local f = units.targettarget or Create("targettarget", HUDini, "tot")
		local at = HUDini:Stand("targettarget", totX, totY, TOT_WIDTH, high)
		PlacePlate(f, at, at.x, at.y, TOT_WIDTH, high)
	end
	if party:IsOn() then
		-- From the foot of your plate up, the first member on top.
		local p = spots.player
		local x = p.x - ALERTS - PARTY_WIDTH
		-- Your frame alone, too near the left of the screen: on its right.
		if p.node ~= HUDini and (p.node:GetLeft() or 0) + x < 0 then x = p.x + p.width + GAP end
		for i, unit in ipairs(PARTY) do
			local f = units[unit] or Create(unit, HUDini.body, "party")
			PlacePlate(f, p, x, p.y + (#PARTY - i) * (high + GAP), PARTY_WIDTH, high)
		end
	end
	ns.UpdatePet()
	ns.UpdateTargetTarget()
	ns.UpdateParty()
	ns.UpdateLowHealth()
end

local function UpdateAll()
	ns.UpdatePet()
	ns.UpdateTargetTarget()
	ns.UpdateParty()
end

-- Sample units on or off.
function Bars.ShowSamples(on)
	Bars.samples = on and true or false
	UpdateAll()
end

ns.On("PAINT", UpdateAll)
ns.On("COLOR", UpdateAll)
ns.On("RESET", UpdateAll)
