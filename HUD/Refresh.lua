--[[--------------------------------------------------------------------------
	HUDini - Refresh

	Rebuilds the grid. Refresh reads the bars and lays the icons out, never
	in a fight; SwapBar1 is the part a fight allows. Apply is what every
	setting calls after it changes.
----------------------------------------------------------------------------]]

local ADDON, ns = ...

local tsort = table.sort
local IsSecret = ns.IsSecret
local Bar1Page, HUDini, SlotAction = ns.Bar1Page, ns.HUDini, ns.SlotAction

--------------------------------------------------------------------------------
-- Rebuild, and when to show
--------------------------------------------------------------------------------

-- Bar 1 turned its page in a fight: a Druid form, Stealth, a Shift page
-- (TICK-0071). A fight allows no new layout, so each Bar 1 icon keeps its
-- spot and shows what the same button holds on the new page: the same key,
-- a new spell. An icon hides when its button is empty on the new page, or
-- when its spell is on the grid already (the copy on the lower bar stays,
-- as in Scan). A spell with no icon to take, a Bar 1 button that was empty
-- or a copy Scan left out, waits until the fight ends and the grid is built
-- again (needRefresh). So does registration, as in RegisterButtons; until
-- then the cooldown, usable, glow and buff updates read the new slot.
function HUDini:SwapBar1()
	local page = Bar1Page()
	if page == self.bar1Page then return end
	self.bar1Page = page

	local first = (page - 1) * 12 + 1
	local swapped = false
	for i, e in ipairs(self.spells) do
		if e.barOrder == 1 and e.button then
			local slot = first + e.button - 1
			local ok, kind, id = pcall(SlotAction, slot)
			local hidden = not ok or IsSecret(id) -- the game hides what it holds
			if hidden then kind, id = nil, nil end
			e.slot    = slot
			e.spellID = (kind == "spell") and id or nil
			e.itemID  = (kind == "item")  and id or nil
			e.auraNames = nil -- the buff names were the old spell's
			local f, texture = self:PaintIcon(i, e)
			-- A secret action still has its slot's picture. A slot with a
			-- picture but no spell or item (a plain macro, a flyout, a mount)
			-- hides, as Scan leaves it out.
			e.empty = (kind == nil) and not (hidden and texture ~= nil)
			if f.buff then
				if f.buff.Clear then f.buff:Clear() end
				f.buff:Hide()
			end
			swapped = true
		end
	end
	if not swapped then return end

	-- Which icons show: in bar order, each spell once (once per row in
	-- "bar" row mode), as Scan keeps them.
	local order = {}
	for i = 1, #self.spells do order[i] = i end
	tsort(order, function(a, b) return self.spells[a].slotRank < self.spells[b].slotRank end)
	local byBar = (HUDiniDB.layoutMode == "bar")
	local seen, row = {}, nil
	for _, i in ipairs(order) do
		local e = self.spells[i]
		if byBar and e.barOrder ~= row then seen, row = {}, e.barOrder end
		local id = e.spellID and ("spell" .. e.spellID) or e.itemID and ("item" .. e.itemID) -- locale: skip a table key
		local show = not e.empty
		if show and id then
			if seen[id] then show = false end
			seen[id] = true
		end
		self:GetIcon(i):SetShown(show)
	end

	self:UpdateAll()
end

function HUDini:Refresh()
	-- No layout or registration during a fight: wait for it to end so they
	-- never fight the combat lockdown. Only a Bar 1 page turn shows at once.
	if InCombatLockdown() then
		self.needRefresh = true
		self:SwapBar1()
		return
	end

	self.needRefresh = false
	self:Scan()
	self:Layout()
	self:Paint()
	self:ApplyPosition()
	self:ApplyLock()
	self:ApplyBlizzardFrames()
	self:UpdateVisibility()
end
-- Rebuild, then re-check visibility. Refresh alone defers during combat.
function HUDini:Apply()
	-- Switch the modules (the feed, the XP bar, the window mover) on or off
	-- first, so an error further down cannot leave one on but not started.
	ns.UpdateModules()
	self:Refresh()
	self:UpdateVisibility()
	-- Refresh waits out a fight; what listens here need not.
	ns.Fire("APPLY")
end

-- A slider calls back at every step of a drag, often more than once a frame.
-- Gather the steps into one Apply on the next frame, so the drag stays smooth.
local applyQueued = false

function HUDini:QueueApply()
	if applyQueued then return end
	applyQueued = true
	C_Timer.After(0, function()
		applyQueued = false
		HUDini:Apply()
	end)
end

-- Many events can arrive in one burst (a talent swap changes every slot).
-- Gather them into one rebuild a tenth of a second later.
local pending = false

function HUDini:QueueRefresh()
	if pending then return end
	pending = true
	C_Timer.After(0.1, function()
		pending = false
		HUDini:Refresh()
	end)
end
