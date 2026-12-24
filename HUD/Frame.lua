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
	-- In a fight the game keeps the HUD where it is.
	if not HUDiniDB.locked and not InCombatLockdown() then HUDini:StartMoving() end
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
-- Frames that stand alone
--
-- Your frame, your target's and its target's hang from the anchor while they
-- are linked. Unlinked, each hangs from a node of its own: a frame as large
-- as it is, in its own scale, with its own blue box. Its middle is saved per
-- class, from the middle of the screen, so a new scale grows it in place.
--------------------------------------------------------------------------------

local nodes = {}
HUDini.nodes = nodes

local SCALE_KEY = { target = "targetScale", targettarget = "totScale" }
local NODE_NAME = { player = "page.you", target = "page.target", targettarget = "opt.showTargetTarget" }

-- A part's scale on the screen: its own, or your frame's.
local function PartScale(part)
	local db = HUDiniDB
	local key = db.unlinkFrames and SCALE_KEY[part]
	return key and db[key] or db.scale
end

local function PlaceNode(node)
	local spots = ns.ClassDB().frames
	local spot = spots and spots[node.part]
	if not spot or node.moving then return end
	local s = PartScale(node.part)
	node:ClearAllPoints()
	node:SetPoint("CENTER", UIParent, "CENTER", spot.x / s, spot.y / s)
end

local function SaveNode(node, x, y)
	local mine = ns.ClassDB()
	mine.frames = mine.frames or {}
	mine.frames[node.part] = { x = x, y = y }
end

-- The mouse let go, or the HUD locked with the box still in hand.
local function DropNode(node)
	if not node.moving then return end
	node:StopMovingOrSizing()
	node.moving = false
	local x, y = node:GetCenter()
	if x then
		local s = PartScale(node.part)
		SaveNode(node, x * s - UIParent:GetWidth() / 2, y * s - UIParent:GetHeight() / 2)
	end
	PlaceNode(node)
	-- Your party may have to change sides (Bars/UnitPlates.lua).
	HUDini:QueueApply()
end

local function Node(part)
	local node = nodes[part]
	if node then return node end
	node = CreateFrame("Frame", nil, HUDini)
	node.part = part
	node:SetMovable(true)
	node:SetClampedToScreen(true)
	local box = CreateFrame("Frame", nil, node)
	box:SetAllPoints()
	box:SetFrameLevel(HUDini.mover:GetFrameLevel())
	box:EnableMouse(true)
	box:RegisterForDrag("LeftButton")
	local color = box:CreateTexture(nil, "BACKGROUND")
	color:SetAllPoints()
	color:SetColorTexture(unpack(ns.Theme.moveBox))
	-- With no target its frame is not there, so the box says whose it is.
	box.name = box:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	box.name:SetPoint("TOP", box, "BOTTOM", 0, -3)
	box:SetScript("OnDragStart", function()
		if HUDiniDB.locked or InCombatLockdown() then return end
		node.moving = true
		node:StartMoving()
	end)
	box:SetScript("OnDragStop", function() DropNode(node) end)
	box:Hide()
	node.box = box
	nodes[part] = node
	return node
end

-- Where a part of w by h stands: node, the frame it hangs from (its top left
-- is the origin), x and y of its bottom left, and k, its scale beside the
-- anchor's. x, y: its place in the linked HUD, from the anchor's top left. A
-- frame unlinked for the first time stays where it was.
function HUDini:Stand(part, x, y, w, h)
	local home = { node = self, x = x, y = y, k = 1 }
	if not HUDiniDB.unlinkFrames then return home end
	local node = Node(part)
	local spots = ns.ClassDB().frames
	if not (spots and spots[part]) then
		self:ApplyPosition()
		local left, top = self:GetLeft(), self:GetTop()
		if not (left and top) then return home end
		local s = HUDiniDB.scale
		SaveNode(node, (left + x + w / 2) * s - UIParent:GetWidth() / 2,
			(top + y + h / 2) * s - UIParent:GetHeight() / 2)
	end
	local k = PartScale(part) / HUDiniDB.scale
	node.used = true
	node:SetSize(w, h)
	node:SetScale(k)
	PlaceNode(node)
	return { node = node, x = 0, y = -h, k = k }
end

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
	for part, node in pairs(nodes) do
		if locked then DropNode(node) end
		node.box.name:SetText(ns.Text(NODE_NAME[part]))
		node.box:SetShown(not locked and HUDiniDB.unlinkFrames and node.used or false)
	end
	-- The click buttons step aside while you drag; the feed and the timer
	-- bars have a blue box of their own.
	ns.Fire("LOCK")
end
