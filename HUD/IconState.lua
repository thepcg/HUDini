--[[--------------------------------------------------------------------------
	HUDini - Icon state

	What an icon shows from moment to moment: the cooldown sweep, the count,
	dim when you cannot pay for it, red when out of range, the Assisted
	Combat ring and the glow.

	Secrets: 12.x hides combat data behind "secret values" that throw an
	error when compared. Cooldowns travel as DurationObjects straight from
	C_ActionBar into the Cooldown widget, and anything else that might come
	back secret goes through Plain() first.
----------------------------------------------------------------------------]]

local ADDON, ns = ...

local Plain = ns.Plain
local HUDini = ns.HUDini

--------------------------------------------------------------------------------
-- Live state: cooldown, usable, range, assist, proc glow
--------------------------------------------------------------------------------

-- Cooldown times are secret in combat. A DurationObject is the sealed box the
-- game hands out instead, and SetCooldownFromDurationObject is the only door
-- it fits through. Never read a number out of it.
function HUDini:UpdateCooldowns()
	if not HUDiniDB.showCooldown then return end
	if not (C_ActionBar and C_ActionBar.GetActionCooldownDuration) then return end

	for i = 1, #self.spells do
		local f = self.icons[i]
		local e = self.spells[i]
		if f and e and f.cd.SetCooldownFromDurationObject then
			local duration = C_ActionBar.GetActionCooldownDuration(e.slot)
			if duration then
				pcall(f.cd.SetCooldownFromDurationObject, f.cd, duration)
			elseif f.cd.Clear then
				f.cd:Clear()
			end
		end
	end
end

-- How many of an item you carry, straight from the action slot.
function HUDini:UpdateCounts()
	for i = 1, #self.spells do
		local f = self.icons[i]
		local e = self.spells[i]
		if f and e then
			local text
			if e.itemID and C_ActionBar.GetActionDisplayCount then
				text = Plain(C_ActionBar.GetActionDisplayCount(e.slot))
			end
			f.count:SetText(text or "")
		end
	end
end

function HUDini:UpdateUsable()
	local db = HUDiniDB
	if not (db.showUsable or db.showRange) then return end
	if not C_ActionBar then return end

	for i = 1, #self.spells do
		local f = self.icons[i]
		local e = self.spells[i]
		if f and e then
			-- Not "a and b or nil": that turns a false answer into nil, and
			-- false is the one answer that matters here.
			local usable, inRange
			if db.showUsable and C_ActionBar.IsUsableAction then
				usable = Plain(C_ActionBar.IsUsableAction(e.slot))
			end
			if db.showRange and C_ActionBar.IsActionInRange then
				inRange = Plain(C_ActionBar.IsActionInRange(e.slot))
			end

			-- A faded icon fades its black backdrop too, or the backdrop shows
			-- through and the icon just looks darker.
			local alpha = 1
			if inRange == false then
				f.icon:SetVertexColor(0.9, 0.25, 0.25)
				f.icon:SetDesaturated(false)
			elseif usable == false then
				f.icon:SetVertexColor(0.45, 0.45, 0.45)
				f.icon:SetDesaturated(true)
				alpha = 0.5
			else
				f.icon:SetVertexColor(1, 1, 1)
				f.icon:SetDesaturated(false)
			end
			f.icon:SetAlpha(alpha)
			f.backdrop:SetAlpha(alpha)
		end
	end
end

-- The "best button to press" hint. GetNextCastSpell hands back a plain spell
-- ID, so a simple equality test is legal here.
function HUDini:UpdateAssist()
	local db = HUDiniDB

	local nextSpell
	if db.showAssist and C_AssistedCombat and C_AssistedCombat.GetNextCastSpell then
		local ok, result = pcall(C_AssistedCombat.GetNextCastSpell)
		if ok then nextSpell = Plain(result) end
	end

	for i = 1, #self.spells do
		local f = self.icons[i]
		local e = self.spells[i]
		if f and e then
			f.assist:SetShown(nextSpell ~= nil and e.spellID == nextSpell)
		end
	end
end

-- An alert's glow (alertGlow) has its own switch, so it shows with the
-- proc glow off too.
local function AlertLit(alerts, spellID)
	if spellID == nil then return false end
	for _, id in pairs(alerts) do
		if id == spellID then return true end
	end
	return false
end

function HUDini:ApplyGlow()
	local show = HUDiniDB.showProcGlow

	for i = 1, #self.spells do
		local f = self.icons[i]
		local e = self.spells[i]
		if f and e then
			local on = (show and self.glowing[e.spellID]) or AlertLit(self.alertGlow, e.spellID)
			on = on and true or false
			if on and not f.glow:IsShown() then
				f.glow:Show()
				f.glow.anim:Play()
			elseif not on and f.glow:IsShown() then
				f.glow.anim:Stop()
				f.glow:Hide()
			end
		end
	end
end

function HUDini:SetGlow(spellID, on)
	if not spellID then return end
	self.glowing[spellID] = on or nil
	self:ApplyGlow()
end

-- An alert lights one spell's icon, or none (spellID nil). source names the
-- alert ("racial"), so two alerts never clear each other.
function HUDini:SetAlertGlow(source, spellID)
	if self.alertGlow[source] == spellID then return end
	self.alertGlow[source] = spellID
	self:ApplyGlow()
	-- Look again at once. The glow alone wakes no hidden HUD: an alert that
	-- should answers WHY_SHOW.
	self:UpdateVisibility()
end

function HUDini:UpdateAll()
	self:UpdateCooldowns()
	self:UpdateCounts()
	self:UpdateUsable()
	self:UpdateAssist()
	self:ApplyGlow()
	ns.Fire("ICONS")
end
