--[[--------------------------------------------------------------------------
	HUDini - Scan

	Reads your action bars into HUDini.spells: one entry per icon, with its
	slot, spell or item, key, row and column.
----------------------------------------------------------------------------]]

local ADDON, ns = ...

local floor = math.floor
local max = math.max
local min = math.min
local tinsert = table.insert
local tsort = table.sort
local wipe = wipe
local IsSecret = ns.IsSecret
local Grid = ns.Grid
local BAR_LAYOUT, Bar1Page, BarFirst, BindingRank = ns.BAR_LAYOUT, ns.Bar1Page, Grid.BarFirst, Grid.BindingRank
local HUDini = ns.HUDini

--------------------------------------------------------------------------------
-- Reading the action bars
--------------------------------------------------------------------------------

-- Decides whether a bar counts.
--   autoBars on  : read the bar only when it is actually on screen.
--   autoBars off : read the bar only when its checkbox is ticked.
-- Bar 1 always counts. It cannot be turned off in the game.
local function BarEnabled(bar)
	local db = HUDiniDB
	if bar.order == 1 then return true end

	if db.autoBars then
		local f = _G[bar.frame]
		return (f and f:IsShown()) and true or false
	end

	return db.bars["bar" .. bar.order] and true or false -- locale: skip a setting key
end

ns.BarEnabled = BarEnabled

-- A macro slot's macro number, from the name on the button. nil when the
-- name is secret or no macro has it. Two macros with one name give the first.
local function MacroIndex(slot)
	local name = GetActionText and GetActionText(slot)
	if IsSecret(name) or type(name) ~= "string" or name == "" then return nil end
	local index = GetMacroIndexByName and GetMacroIndexByName(name)
	if IsSecret(index) or type(index) ~= "number" or index < 1 then return nil end
	return index
end

-- Returns "spell", spellID or "item", itemID. nil when the slot holds nothing
-- we can draw. A macro counts as whatever it casts or uses.
--
-- The 12.x client reads a macro slot as "macro", id, subType. With the
-- subType "spell", id is the spell the macro casts, not the macro's number
-- (the game's own button compares it with a spell ID). With any other
-- subType the id is not the macro's number either, so the number comes from
-- the button's name. With no subType (an older client) id is the number.
local function SlotAction(slot)
	local actionType, id, subType = GetActionInfo(slot)
	if not actionType or not id then return nil end

	if actionType == "spell" then
		if id > 0 then return "spell", id end
	elseif actionType == "item" then
		return "item", id
	elseif actionType == "macro" then
		if subType == "spell" then
			if id > 0 then return "spell", id end
			return nil
		end
		local index = id
		if subType ~= nil then index = MacroIndex(slot) end
		if not index then return nil end
		local spellID = GetMacroSpell(index)
		if spellID then return "spell", spellID end
		local _, link = GetMacroItem(index)
		local itemID = link and tonumber(link:match("item:(%d+)"))
		if itemID then return "item", itemID end
	end
	return nil
end

ns.SlotAction = SlotAction

-- Every spell on the eight action bars, by name, A to Z, each name once:
-- the "Your class" page's choices (TICK-0069). Every bar counts, on screen
-- or not. A macro counts as the spell it casts. In a fight a slot or a name
-- may be secret; that one is left out, and the list still comes back.
function ns.ActionBarSpells()
	local names, seen = {}, {}
	for _, bar in ipairs(BAR_LAYOUT) do
		for i = 1, 12 do
			local ok, kind, id = pcall(SlotAction, bar.first + i - 1)
			if ok and kind == "spell" and not ns.IsSecret(id) then
				local name = C_Spell.GetSpellName and C_Spell.GetSpellName(id)
				if not ns.IsSecret(name) and type(name) == "string" and name ~= "" and not seen[name] then
					seen[name] = true
					names[#names + 1] = name
				end
			end
		end
	end
	table.sort(names)
	return names
end

-- "bar" row mode mirrors these bars, one row each: Bar 1 is row 1, Bar 2 is
-- row 2, Bar 3 is row 3. Nothing else is read.
local ROW_BARS = 3

-- Walks every enabled slot and returns a de-duplicated, sorted spell list.
function HUDini:Scan()
	local db = HUDiniDB
	local byBar = (db.layoutMode == "bar")
	local found = {}
	local seen  = {}
	local page  = Bar1Page()
	self.bar1Page = page

	-- Walk the bars in bar order so a spell placed on two bars always keeps
	-- the copy on the lower bar. In "bar" row mode each row mirrors its bar,
	-- so a spell on two bars shows on both rows.
	for _, bar in ipairs(BAR_LAYOUT) do
		local wanted
		if byBar then
			wanted = bar.order <= ROW_BARS
			seen = {}
		else
			wanted = BarEnabled(bar)
		end
		if wanted then
			local first = BarFirst(bar, page)
			for i = 1, 12 do
				local slot = first + i - 1
				local kind, id = SlotAction(slot)
				local seenKey = kind and (kind .. id)
				if kind and not seen[seenKey] then
					-- The key is the button's, on any page: Cat Form's slot 73
					-- is still Bar 1's button 1.
					local key = GetBindingKey(bar.binding:format(i))
					seen[seenKey] = true
					tinsert(found, {
						spellID   = (kind == "spell") and id or nil,
						itemID    = (kind == "item")  and id or nil,
						slot      = slot,
						barOrder  = bar.order,
						barName   = bar.name,
						key       = key,
						keyRank   = BindingRank(key),
						slotRank  = bar.order * 100 + i,
						button    = i,
					})
				end
			end
		end
	end

	-- In "bar" row mode the bar wins first, so Bar 2 always follows Bar 1.
	-- Inside a bar the chosen sort mode decides the order.
	local byKey = (db.sortMode ~= "actionbar")

	tsort(found, function(a, b)
		if byBar and a.barOrder ~= b.barOrder then return a.barOrder < b.barOrder end
		if byKey and a.keyRank ~= b.keyRank then return a.keyRank < b.keyRank end
		if a.slotRank ~= b.slotRank then return a.slotRank < b.slotRank end
		return a.slot < b.slot
	end)

	-- The icon cap only applies to "wrap". A mirrored bar is never cut short.
	wipe(self.spells)
	for i = 1, byBar and #found or min(#found, db.maxIcons) do
		self.spells[i] = found[i]
	end

	self:Place()
	return self.spells
end

-- Gives every entry a row and a column.
--   "wrap" packs the icons into one stream and breaks every perRow icons.
--   "bar"  puts Bar N on row N, always. A bar never wraps, and an empty bar
--          keeps its row, so Bar 3 never slides up into Bar 2's place.
function HUDini:Place()
	local db     = HUDiniDB
	local perRow = max(1, db.perRow)

	if db.layoutMode ~= "bar" then
		for i, e in ipairs(self.spells) do
			e.col = (i - 1) % perRow
			e.row = floor((i - 1) / perRow)
		end
		return
	end

	local col = {}
	for _, e in ipairs(self.spells) do
		e.row = e.barOrder - 1
		e.col = col[e.barOrder] or 0
		col[e.barOrder] = e.col + 1
	end
end

ns.On("BAR_SPELLS", function() return ns.ActionBarSpells() end)
