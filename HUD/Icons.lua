--[[--------------------------------------------------------------------------
	HUDini - Icons

	Makes the icon frames, lays them out in rows, and paints each one with
	its picture and key.
----------------------------------------------------------------------------]]

local ADDON, ns = ...

local max = math.max
local Plain = ns.Plain
local Grid = ns.Grid
local HUDini, ShortKey = ns.HUDini, Grid.ShortKey

--------------------------------------------------------------------------------
-- Icon frames
--
-- Each icon is a CheckButton so it can be handed to
-- C_ActionBar.RegisterActionUIButton. That registration is what lets the game
-- drive the checked state and count the icon as a visible action for the
-- Assisted Combat highlight.
--------------------------------------------------------------------------------

local GLOW_TEXTURE = "Interface\\SpellActivationOverlay\\IconAlert"
local GLOW_COORDS  = { 0.00781250, 0.50781250, 0.27734375, 0.52734375 }

-- Buff time on an icon: a Cooldown with no swipe, only its numbers, bottom
-- left, in green. The icon's own (f.buff) and the one the game draws in a
-- fight (Auras/, TICK-0159) look the same.
function ns.StyleBuffTime(cd)
	cd:SetDrawSwipe(false)
	cd:SetDrawEdge(false)
	if cd.SetDrawBling then cd:SetDrawBling(false) end
	cd:SetHideCountdownNumbers(false)
	if cd.SetCountdownFont then pcall(cd.SetCountdownFont, cd, "NumberFontNormal") end
	local text = cd.GetCountdownFontString and cd:GetCountdownFontString()
	if text then
		text:ClearAllPoints()
		text:SetPoint("BOTTOMLEFT", 1, 2)
		text:SetTextColor(0.45, 1, 0.45)
	end
end

local function CreateIcon(parent, index)
	local f = CreateFrame("CheckButton", "HUDiniIcon" .. index, parent)
	-- Hover only: the tooltip shows, but clicks pass straight through, so an
	-- icon never casts and never blocks a camera drag.
	if f.SetMouseMotionEnabled and f.SetMouseClickEnabled then
		f:SetMouseMotionEnabled(true)
		f:SetMouseClickEnabled(false)
	else
		f:EnableMouse(true)
		f:RegisterForClicks()
	end
	f:SetScript("OnEnter", function(self)
		if not (HUDiniDB.showTooltips and self.slot) then return end
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:SetAction(self.slot)
		GameTooltip:Show()
	end)
	f:SetScript("OnLeave", function(self)
		if GameTooltip:IsOwned(self) then GameTooltip:Hide() end
	end)

	f.backdrop = f:CreateTexture(nil, "BACKGROUND")
	f.backdrop:SetPoint("TOPLEFT", -1, 1)
	f.backdrop:SetPoint("BOTTOMRIGHT", 1, -1)
	f.backdrop:SetColorTexture(unpack(ns.Theme.iconBack))
	f.edge = ns.SkinEdge(f)

	f.icon = f:CreateTexture(nil, "ARTWORK")
	f.icon:SetAllPoints()
	f.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)

	f.cd = CreateFrame("Cooldown", nil, f, "CooldownFrameTemplate")
	f.cd:SetAllPoints()
	f.cd:SetDrawEdge(false)
	f.cd:SetHideCountdownNumbers(false)

	local checked = f:CreateTexture(nil, "OVERLAY")
	checked:SetTexture("Interface\\Buttons\\CheckButtonHilight")
	checked:SetBlendMode("ADD")
	checked:SetAllPoints()
	f:SetCheckedTexture(checked)

	-- Assisted Combat highlight: "this is the button to press".
	f.assist = f:CreateTexture(nil, "OVERLAY", nil, 1)
	f.assist:SetPoint("TOPLEFT", -4, 4)
	f.assist:SetPoint("BOTTOMRIGHT", 4, -4)
	f.assist:SetTexture("Interface\\Buttons\\CheckButtonHilight")
	f.assist:SetBlendMode("ADD")
	f.assist:SetVertexColor(0.15, 0.85, 1.0)
	f.assist:Hide()

	-- Proc glow: the yellow ants Blizzard draws on a procced ability.
	f.glow = CreateFrame("Frame", nil, f)
	f.glow:SetPoint("TOPLEFT", -6, 6)
	f.glow:SetPoint("BOTTOMRIGHT", 6, -6)
	f.glow:SetFrameLevel(f:GetFrameLevel() + 4)

	f.glow.tex = f.glow:CreateTexture(nil, "OVERLAY")
	f.glow.tex:SetAllPoints()
	f.glow.tex:SetTexture(GLOW_TEXTURE)
	f.glow.tex:SetTexCoord(unpack(GLOW_COORDS))
	f.glow.tex:SetBlendMode("ADD")

	local ag = f.glow:CreateAnimationGroup()
	ag:SetLooping("BOUNCE")
	local pulse = ag:CreateAnimation("Alpha")
	pulse:SetFromAlpha(1.0)
	pulse:SetToAlpha(0.35)
	pulse:SetDuration(0.45)
	f.glow.anim = ag
	f.glow:Hide()

	f.key = f:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
	f.key:SetPoint("TOPRIGHT", -1, -2)
	f.key:SetJustifyH("RIGHT")

	-- Buff time left, for a spell or item that buffs you. Its own Cooldown so it
	-- never fights the spell's cooldown: no swipe, just the numbers, bottom left.
	f.buff = CreateFrame("Cooldown", nil, f, "CooldownFrameTemplate")
	f.buff:SetAllPoints()
	ns.StyleBuffTime(f.buff)
	f.buff:SetFrameLevel(f.cd:GetFrameLevel() + 2)
	f.buff:Hide()

	-- Stack count, for items like food and water.
	f.count = f:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
	f.count:SetPoint("BOTTOMRIGHT", -1, 2)
	f.count:SetJustifyH("RIGHT")

	f:Hide()
	return f
end

function HUDini:GetIcon(index)
	local f = self.icons[index]
	if not f then
		f = CreateIcon(self.body, index)
		self.icons[index] = f
	end
	return f
end

--------------------------------------------------------------------------------
-- Layout and paint
--------------------------------------------------------------------------------

-- The saved spot is a corner or a side for a HUD you dragged. When a new
-- layout makes the HUD wider, its middle must stay where you put it.
local function KeepMiddle(before, after)
	local mine = ns.ClassDB()
	mine.recenter = nil
	local point = mine.point
	if type(point) ~= "string" or type(mine.x) ~= "number" then return end
	if point:find("LEFT") then
		mine.x = mine.x - (after - before) / 2
	elseif point:find("RIGHT") then
		mine.x = mine.x + (after - before) / 2
	end
end

-- The icons in centered rows, one under the other. HUDini, the anchor, is
-- as wide as the two plates or the widest row, and as high as the rows. The
-- plates above and the lines below lay themselves out from the box (STACK).
function HUDini:Layout()
	local db    = HUDiniDB
	local size  = db.iconSize
	local gap   = db.spacing
	local count = #self.spells

	local inRow, maxRow = {}, 0
	for i = 1, count do
		local e = self.spells[i]
		inRow[e.row] = max(inRow[e.row] or 0, e.col + 1)
		maxRow = max(maxRow, e.row)
	end
	local widest = size
	for _, n in pairs(inRow) do widest = max(widest, n * (size + gap) - gap) end
	local width = max(widest, 2 * db.plateWidth + ns.PLATE_MIDDLE)

	local down = db.growDown and -1 or 1
	for i = 1, count do
		local e = self.spells[i]
		local f = self:GetIcon(i)
		local rowWidth = inRow[e.row] * (size + gap) - gap
		local x = (width - rowWidth) / 2 + e.col * (size + gap) + size / 2
		if not db.growRight then x = width - x end

		f:SetSize(size, size)
		f:ClearAllPoints()
		f:SetPoint("CENTER", self, "TOPLEFT", x, -size / 2 + down * e.row * (size + gap))
		f:Show()
	end

	for i = count + 1, #self.icons do
		self.icons[i]:Hide()
	end

	local old = ns.ClassDB().recenter
	if type(old) == "table" and count > 0 then
		local columns = 0
		for _, n in pairs(inRow) do columns = max(columns, n) end
		KeepMiddle(max(columns, old.least) * (size + old.gap) - old.gap, width)
		self:ApplyPosition()
	end
	self:SetSize(width, (maxRow + 1) * (size + gap) - gap)
	self:SetScale(db.scale)

	-- What the blue box must cover, from the anchor's top left. A HUD that
	-- grows up keeps its first row at the anchor.
	local tall = maxRow * (size + gap)
	local box = {
		left = 0, right = width,
		top = db.growDown and 0 or tall,
		bottom = db.growDown and -size - tall or -size,
		rowLeft = (width - widest) / 2, rowRight = (width + widest) / 2,
	}
	for _, node in pairs(self.nodes) do node.used = false end
	ns.Fire("STACK", box)

	self.mover:ClearAllPoints()
	self.mover:SetPoint("TOPLEFT", self, "TOPLEFT", box.left, box.top)
	self.mover:SetPoint("BOTTOMRIGHT", self, "TOPLEFT", box.right, box.bottom)
	-- The anchor keeps its width with the frames unlinked, so the icons do not
	-- jump. Its empty ends may leave the screen.
	if db.unlinkFrames then
		self:SetClampRectInsets(box.left, box.right - width, 0, 0)
	else
		self:SetClampRectInsets(0, 0, 0, 0)
	end
end

-- One icon's picture, key and cooldown frame. Returns the icon, and the
-- slot's own picture (nil when the slot has none, or it is secret).
function HUDini:PaintIcon(i, entry)
	local db = HUDiniDB
	local f = self:GetIcon(i)
	f.spellID = entry.spellID
	f.slot    = entry.slot

	local texture = Plain(C_ActionBar.GetActionTexture and C_ActionBar.GetActionTexture(entry.slot))
	local fallback = entry.spellID and C_Spell.GetSpellTexture(entry.spellID)
		or entry.itemID and C_Item.GetItemIconByID(entry.itemID)
	f.icon:SetTexture(texture or fallback or 134400)

	if db.showKeybind then
		f.key:SetText(ShortKey(entry.key))
		f.key:Show()
	else
		f.key:Hide()
	end

	f.cd:SetShown(db.showCooldown)
	return f, texture
end

function HUDini:Paint()
	for i, entry in ipairs(self.spells) do
		self:PaintIcon(i, entry)
	end

	self:RegisterButtons()
	ns.Fire("PAINT")
	self:UpdateAll()
end

--------------------------------------------------------------------------------
-- Handing our buttons to the game
--------------------------------------------------------------------------------

function HUDini:RegisterButtons()
	if not (C_ActionBar and C_ActionBar.RegisterActionUIButton) then return end

	if InCombatLockdown() then
		self.needRegister = true
		return
	end

	for i, f in ipairs(self.icons) do
		local e = self.spells[i]
		if e then
			if f.boundSlot ~= e.slot then
				pcall(C_ActionBar.RegisterActionUIButton, f, e.slot, f.cd)
				f.boundSlot = e.slot
			end
		elseif f.boundSlot then
			pcall(C_ActionBar.UnregisterActionUIButton, f)
			f.boundSlot = nil
		end
	end

	self.needRegister = false
end
