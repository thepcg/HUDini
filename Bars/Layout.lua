--[[--------------------------------------------------------------------------
	HUDini - Bar layout

	Two plates above the icons: you at the left, your target at the right,
	mirrored, so the two healths meet at the middle of the screen.

		 _____________________   _____________________
		| 60 Name        100% | | 64%        Name  62 |   header
		| [ health          ] | | [          health ] |
		| [ power, your cast] | | [ power, its cast ] |
		| [ mana in a form  ] | |                     |
		| [ class resource  ] | |                     |
		| ------------------- | | ------------------- |
		| your pet, or auras  | |    your debuffs     |   foot
		 ---------------------   ---------------------
		        ________ experience _______               as wide as the icons
		        [ ][ ][ ][ ][ ][ ][ ][ ][ ]               icons (HUD/Icons.lua)
		             [ ][ ][ ][ ][ ][ ]                   pet buttons

	Every bar is set with one point, BOTTOMLEFT on the anchor's TOPLEFT, and
	a size. Other parts read that point to find a bar's spot on screen (the
	click buttons, the auras, the buff watches), so keep it so.

	Parts with no bar of their own to sit on take their spot from here:
		ns.LeftDock()    a frame at your plate's left edge: what is missing
		ns.RightDock()   the same at the right: what your target lacks
		Bars.spots[name] a row of auras: its corner, place and size
----------------------------------------------------------------------------]]

local ADDON, ns = ...

local floor, max = math.floor, math.max
local HUDini = ns.HUDini
local Bars = ns.Bars
local DressArt, FormManaHeight, FormManaSlot, GetBar = Bars.DressArt, Bars.FormManaHeight, Bars.FormManaSlot, ns.GetBar
local IsLightning, LayoutResourceTicks, PlayerCastWanted, Resource = Bars.IsLightning, Bars.LayoutResourceTicks, Bars.PlayerCastWanted, Bars.Resource
local ResourcePips, SetCastShown, ShowResource, TargetPowerSlot = Bars.ResourcePips, Bars.SetCastShown, Bars.ShowResource, Bars.TargetPowerSlot
local casts = ns.casts

-- The spacing of a plate, in pixels: one step (2) between bars of one
-- thing, two steps between two things, three to the edge.
local PAD     = 7    -- the plate's edge to what is in it
local STEP    = 4    -- the header to the bars, the bars to the foot
local MIDDLE  = ns.PLATE_MIDDLE -- between the two plates
local ICONS   = 8    -- the plates to the icons
local LINE    = 7    -- the experience line to the icons, and to the plates
local FOOT    = 18   -- the height of the foot
local DOCK    = 30   -- the height of an alert icon beside a plate
local CAST    = 14   -- a cast bar is never lower: its words must fit
local SLOT    = 36   -- an aura in the foot: its icon and its time beside it
local BIG     = 24   -- an aura over a plate: its time is on it
local GAP     = 3    -- between two of those
local PURGE   = 3 * (22 + 3) + 4 -- the purge icons at the plate's inner end (Alerts/Purge.lua)

local spots = {}
Bars.spots = spots

--------------------------------------------------------------------------------
-- The two plates
--------------------------------------------------------------------------------

local plates = {}
Bars.plates = plates

-- Yours hides with the icons; the target's follows the target.
local function Plate(side)
	local f = plates[side]
	if f then return f end
	local parent = side == "target" and HUDini or HUDini.body
	f = CreateFrame("Frame", "HUDiniPlate_" .. side, parent) -- locale: skip a frame name
	f:SetFrameLevel(parent:GetFrameLevel())
	ns.SkinPlate(f)
	f.line = ns.SkinLine(f)
	f:Hide()
	plates[side] = f
	return f
end

local docks = {}

local function Dock(side)
	local f = docks[side]
	if f then return f end
	f = CreateFrame("Frame", nil, side == "right" and HUDini or HUDini.body)
	f:SetSize(1, DOCK)
	f:Hide()
	docks[side] = f
	return f
end

function ns.LeftDock() return Dock("left") end
function ns.RightDock() return Dock("right") end

-- The width inside a plate: what a bar in it is wide.
function ns.PlateInner()
	return (HUDiniDB.plateWidth or 196) - 2 * PAD
end

-- Room for the header's largest text.
local function HeaderHeight()
	return max(12, (HUDiniDB.fontSize or 12) + ns.TEXT_STEPS.big)
end

-- Put a bar at its spot. at: what it hangs from (HUDini:Stand).
local HOME = { node = HUDini, k = 1 }
local function Put(bar, at, x, y, w, h)
	bar:ClearAllPoints()
	bar:SetScale(at.k)
	bar:SetSize(w, h)
	bar:SetPoint("BOTTOMLEFT", at.node, "TOPLEFT", x, y)
	if bar.predict and Bars.SizePredict then Bars.SizePredict(bar.predict, w) end
end

--------------------------------------------------------------------------------
-- Layout
--------------------------------------------------------------------------------

-- The bars of one plate, top down. Every wanted row keeps its slot even
-- when it has nothing to draw, so a plate never jumps mid fight.
local function Rows(side)
	local db = HUDiniDB
	if side == "player" then
		return {
			{ key = "health",    show = db.showHealth,  height = db.healthHeight, header = true },
			{ key = "power",     show = db.showPower,   height = db.barHeight },
			{ key = "druidmana", show = FormManaSlot(), height = FormManaHeight() },
			{ key = "resource",  show = ShowResource(), height = db.barHeight },
		}
	end
	return {
		{ key = "targethealth", show = db.showTargetHealth, height = db.healthHeight, header = true },
		{ key = "targetpower",  show = TargetPowerSlot(),   height = db.barHeight },
	}
end

local function RowsHeight(rows)
	local h = 0
	for _, row in ipairs(rows) do
		if row.show then
			if row.header then h = h + HeaderHeight() + STEP end
			h = h + row.height + HUDiniDB.barGap
		end
	end
	return h > 0 and h - HUDiniDB.barGap or 0
end

-- What the foot of your plate holds: "pet", "auras" or nothing.
local function YourFoot()
	local db = HUDiniDB
	if not db.showHealth then return nil end
	if Bars.PetSlot() then return "pet" end
	return db.showPlayerDebuffs and "auras" or nil
end

local function TheirFoot()
	local db = HUDiniDB
	return (db.showTargetHealth and db.showTargetDebuffs) and "auras" or nil
end

-- Stand one plate at its place, its rows from the top down.
local function LayPlate(side, rows, at, height, foot)
	local db, plate = HUDiniDB, Plate(side)
	local x, bottom = at.x, at.y
	local wide, inner = db.plateWidth, ns.PlateInner()
	plate:ClearAllPoints()
	plate:SetScale(at.k)
	plate:SetSize(wide, height)
	plate:SetPoint("BOTTOMLEFT", at.node, "TOPLEFT", x, bottom)
	plate.used = RowsHeight(rows) > 0
	if at.node ~= HUDini then at.node.used = plate.used end

	local y = bottom + height - PAD
	for _, row in ipairs(rows) do
		if row.show then
			local bar = GetBar(row.key)
			if row.header then y = y - HeaderHeight() - STEP end
			y = y - row.height
			Put(bar, at, x + PAD, y, inner, row.height)
			y = y - db.barGap
			if row.key == "resource" then
				LayoutResourceTicks(bar, inner, row.height, ResourcePips(Resource()))
				DressArt(bar, IsLightning(Resource()), inner, ResourcePips(Resource()))
			end
		end
	end

	plate.line:SetShown(foot and true or false)
	plate.line:ClearAllPoints()
	plate.line:SetPoint("BOTTOMLEFT", PAD, PAD + FOOT + 2)
	plate.line:SetPoint("BOTTOMRIGHT", -PAD, PAD + FOOT + 2)
end

-- A cast bar rides on a power bar, a little higher than a thin one, so its
-- words fit.
local function PlaceCast(set, power, words, k)
	local db, holder = HUDiniDB, set.holder
	holder:SetScale(k)
	local grow = max(0, (CAST - db.barHeight) / 2)
	holder:SetPoint("TOPLEFT", power, "TOPLEFT", 0, grow)
	holder:SetPoint("BOTTOMRIGHT", power, "BOTTOMRIGHT", 0, -grow)
	holder:SetFrameLevel(power:GetFrameLevel() + 2)
	holder:SetAlpha(db.castAlpha)
	-- The words go above the fills: a child at the same level has no fixed
	-- order.
	local above = max(power:GetFrameLevel() + 4, set.base:GetFrameLevel() + 1)
	if set.hot then above = max(above, set.hot:GetFrameLevel() + 1) end
	for _, layer in ipairs(words) do layer:SetFrameLevel(above) end
end

-- You know a spell that takes a buff off your target, and want to see them.
local function CanPurge()
	local purge = HUDiniDB.showPurgeable and ns.ClassValue("purge")
	if type(purge) == "table" then purge = purge.spell end
	return purge and ns.KnownSpell and ns.KnownSpell(purge) and true or false
end

-- box: the grid's edges from the anchor's top left (left, right, top,
-- bottom). It grows to cover what is laid out here.
function ns.LayoutBars(box)
	local db = HUDiniDB
	local wide = db.plateWidth
	local middle = (box.left + box.right) / 2
	local yours, theirs = Rows("player"), Rows("target")
	local yourFoot, theirFoot = YourFoot(), TheirFoot()

	-- One height for both, so their edges line up.
	local rowsHeight = max(RowsHeight(yours), RowsHeight(theirs))
	local foot = (yourFoot or theirFoot) and FOOT + STEP + 1 or 0
	local height = rowsHeight + foot + 2 * PAD
	-- The experience line lies on the icons, as wide as their widest row; the
	-- plates stand over it.
	local bottom = box.top + ICONS
	if ns.ShowXP() then
		Put(GetBar("xp"), HOME, box.rowLeft, box.top + LINE, box.rowRight - box.rowLeft, db.xpHeight)
		bottom = box.top + LINE + db.xpHeight + LINE
	end
	local leftX = floor(middle - MIDDLE / 2 - wide + 0.5)
	local rightX = leftX + wide + MIDDLE

	local you = HUDini:Stand("player", leftX, bottom, wide, height)
	local them = HUDini:Stand("target", rightX, bottom, wide, height)
	local totX, totY = rightX + wide + ns.PLATE_GAP, bottom
	LayPlate("player", yours, you, height, yourFoot)
	LayPlate("target", theirs, them, height, theirFoot)
	-- The power words of your target hang off the anchor, not off its bar.
	GetBar("targetpower").textLayer:SetScale(them.k)

	-- Under and over the icons alone, once the frames left them.
	if db.unlinkFrames then
		box.left, box.right = box.rowLeft, box.rowRight
		if ns.ShowXP() then box.top = box.top + LINE + db.xpHeight end
	else
		box.top = bottom + height
		box.left, box.right = math.min(box.left, leftX), max(box.right, rightX + wide)
	end

	-- The spots of the auras. grow: which way the row runs from its corner.
	local inner = ns.PlateInner()
	leftX, rightX = you.x, them.x
	local yourY, theirY = you.y, them.y
	local yourTop, theirTop = yourY + height + 5, theirY + height + 5
	wipe(spots)
	spots.targetdebuffs = { point = "BOTTOMRIGHT", x = rightX + wide - PAD, y = theirY + PAD - 1,
		grow = "left", width = inner }
	-- Its buffs stand right on the plate, from the outer end. What you can
	-- purge has the inner end, once you know a spell that does it.
	spots.targetbuffs = { point = "BOTTOMRIGHT", x = rightX + wide - PAD, y = theirTop,
		grow = "left", width = inner - (CanPurge() and PURGE or 0), big = true }
	-- With a pet the foot is the pet's, so two rows share the line over the
	-- plate: what is on you at the outer end, what is on your pet at the inner.
	local withPet = yourFoot == "pet" and db.showPetAuras
	local petWidth = 3 * (BIG + GAP)
	spots.playerdebuffs = { point = "BOTTOMLEFT", x = leftX + PAD, grow = "right",
		width = withPet and inner - petWidth - GAP or inner, big = yourFoot ~= "auras",
		y = yourFoot == "auras" and yourY + PAD - 1 or yourTop }
	spots.petauras = { point = "BOTTOMRIGHT", x = leftX + wide - PAD, y = yourTop,
		grow = "left", width = petWidth, big = true }
	spots.pet = yourFoot == "pet" and { x = leftX + PAD, y = yourY + PAD, width = inner, height = FOOT } or nil
	-- under: the foot, whose auras show the game's tooltip, so no click there.
	spots.player = { x = leftX, y = yourY, width = wide, height = height, under = yourFoot and foot + PAD or 0 }
	spots.target = { x = rightX, y = theirY, width = wide, height = height, under = theirFoot and foot + PAD or 0 }
	for name, spot in pairs(spots) do
		local at = name:find("^target") and them or you -- locale: skip a spot's name
		spot.node, spot.k = at.node, at.k
	end

	local left, right = Dock("left"), Dock("right")
	Put(left, you, leftX - 2, yourY + floor((height - DOCK) / 2), wide, DOCK)
	-- Your target's target has the lower half of that side.
	Put(right, them, rightX, theirY + (db.showTargetTarget and height - DOCK or floor((height - DOCK) / 2)), wide + 2, DOCK)

	-- Under the icons: the pet's buttons.
	Bars.LayPetButtons(box, middle)
	Bars.LayUnitPlates(spots, totX, totY)

	if Bars.PlaceResource then Bars.PlaceResource() end
	ns.UpdateBarVisibility()

	-- Your cast bar rides on your power bar. With the power bar off it has
	-- no place, so it hides.
	local power, mine = GetBar("power"), casts.playercast
	mine.holder:ClearAllPoints()
	if PlayerCastWanted() then
		PlaceCast(mine, power, { power.textLayer, power.castLayer }, you.k)
	else
		SetCastShown(mine, false)
	end

	-- The target's keeps its slot with Target power off (TargetPowerSlot).
	local theirPower = GetBar("targetpower")
	casts.targetcast.holder:ClearAllPoints()
	if db.showTargetCast then
		PlaceCast(casts.targetcast, theirPower, { theirPower.textLayer }, them.k)
	else
		SetCastShown(casts.targetcast, false)
	end
end

Bars.AURA_SLOT, Bars.FOOT, Bars.AURA_BIG, Bars.AURA_GAP = SLOT, FOOT, BIG, GAP

ns.On("STACK", function(box) ns.LayoutBars(box) end)
