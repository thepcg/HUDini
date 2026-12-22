--[[--------------------------------------------------------------------------
	HUDini - Frame

	The frame everything hangs from. HUDini is the anchor: it always shows
	and only holds the position. HUDini.body holds what the player sees, and
	is what hides. HUDini.mover is the blue box you drag while unlocked.
----------------------------------------------------------------------------]]

local ADDON, ns = ...


--------------------------------------------------------------------------------
-- Frame
--------------------------------------------------------------------------------

local HUDini = CreateFrame("Frame", "HUDiniAnchor", UIParent)
ns.HUDini = HUDini

HUDini.icons   = {}
HUDini.bars    = {}
HUDini.spells  = {}
HUDini.glowing = {}  -- [spellID] = true while Blizzard says it is procced
HUDini.alertGlow = {} -- [source] = the spellID an alert lights (Alerts/)
HUDini:SetMovable(true)
HUDini:SetClampedToScreen(true)
HUDini:Show()

-- The anchor frame never hides. The body does. That keeps the target bars on
-- screen whenever you have a target, even out of combat.
HUDini.body = CreateFrame("Frame", "HUDiniBody", HUDini)
HUDini.body:SetAllPoints(HUDini)

-- The blue box /hud unlock shows. It is a frame of its own, above the icons
-- and the bars and over all of them (HUDini:Layout sizes it), so there is
-- always something to see and grab. A texture under the icons was hidden
-- when every slot was full (TICK-0053). Locked, it hides and takes no mouse.
HUDini.mover = CreateFrame("Frame", "HUDiniMoveBox", HUDini)
HUDini.mover:SetFrameLevel(HUDini:GetFrameLevel() + 50)
HUDini.mover:EnableMouse(true)
HUDini.mover:RegisterForDrag("LeftButton")
HUDini.mover:Hide()

HUDini.bg = HUDini.mover:CreateTexture(nil, "BACKGROUND")
HUDini.bg:SetAllPoints()
HUDini.bg:SetColorTexture(unpack(ns.Theme.moveBox))

HUDini.mover:SetScript("OnDragStart", function()
	if not HUDiniDB.locked then HUDini:StartMoving() end
end)

HUDini.mover:SetScript("OnDragStop", function()
	HUDini:StopMovingOrSizing()
	-- Each class keeps its own spot.
	local point, _, relPoint, x, y = HUDini:GetPoint()
	local mine = ns.ClassDB()
	mine.point, mine.relPoint = point, relPoint
	mine.x, mine.y = x, y
end)

--------------------------------------------------------------------------------
-- Position and lock
--------------------------------------------------------------------------------

function HUDini:ApplyPosition()
	-- The class's own spot, else the account-wide default.
	local db, mine = HUDiniDB, ns.ClassDB()
	self:ClearAllPoints()
	self:SetPoint(mine.point or db.point, UIParent, mine.relPoint or db.relPoint,
		mine.x or db.x, mine.y or db.y)
end

function HUDini:ApplyLock()
	local locked = HUDiniDB.locked
	self:SetMovable(not locked)
	self.mover:SetShown(not locked)
	-- The click buttons step aside while you drag; the feed and the timer
	-- bars have a blue box of their own.
	ns.Fire("LOCK")
end
