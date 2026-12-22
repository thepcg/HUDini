--[[--------------------------------------------------------------------------
	HUDini - Missing item
----------------------------------------------------------------------------]]

local ADDON, ns = ...

local Plain = ns.Plain
local InCombat = ns.InCombat
local Alerts = ns.Alerts
local CreateAlertIcon, FirstKnown, Known, MISSING_COLOR = Alerts.CreateAlertIcon, Alerts.FirstKnown, ns.KnownSpell, Alerts.MISSING_COLOR
local SampleIcon, SlotLeft, UsableAnswer, ItemCount = Alerts.SampleIcon, Alerts.SlotLeft, Alerts.UsableAnswer, Alerts.ItemCount

--------------------------------------------------------------------------------
-- 2c. Missing item: an item you make or need is not in your bags
--     (TICK-0182, D-047), left of the health bar, out of a fight only
--
-- The class file's missingItem rows (Spells/). A row counts when its
-- choice is on and you know its spell: make (the spell that makes it), or
-- one of needs (spells that use it). The icon shows the first such row, in
-- class file order, whose items your bags hold none of and whose buff (if
-- it has one) is not on you. A row with few = N (TICK-0207) shows under N,
-- all its items added and its buff counted as one, with the bag count on
-- the icon. A count or a buff the game will not give counts as "you have
-- it", so an unreadable bag never raises a false alarm.
-- Bags: BAG_UPDATE_DELAYED. Spells, the fight's start and end, and auras
-- call ns.UpdateAlerts.
--------------------------------------------------------------------------------

local itemIcon

local function ItemIcon(bar)
	if not itemIcon then
		itemIcon = CreateAlertIcon(bar, MISSING_COLOR)
		Alerts.AddLeftIcon("item", itemIcon)
		-- The bag count of a row with few (TICK-0207), as the grid's stacks.
		itemIcon.count = itemIcon:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
		itemIcon.count:SetPoint("BOTTOMRIGHT", -1, 2)
		itemIcon.count:SetJustifyH("RIGHT")
	end
	return itemIcon
end

-- The ID of the row's spell you know, or nil: make, else the first of needs.
local function RowKnown(row)
	if row.make ~= nil then return Known(row.make) end
	if type(row.needs) == "table" then return FirstKnown(row.needs) end
	return Known(row.needs)
end
ns.MissingItemKnown = RowKnown


-- How many of the row's items your bags hold, all its IDs added, or nil
-- when the game will not say for one of them.
local function RowCount(row)
	local total = 0
	for _, id in ipairs(row.items) do
		local n = ItemCount(id)
		if n == nil then return nil end
		total = total + n
	end
	return total
end

-- The least the row wants: its few (TICK-0207), else 1. strict: 1 always.
local function RowLeast(row, strict)
	local few = row.few
	if not strict and type(few) == "number" and few > 1 then return few end
	return 1
end

-- true when the buff is on you, or the game will not say. Asked out of a
-- fight only, where your auras read.
local function BuffOn(name)
	if name == nil then return false end
	local auras = C_UnitAuras
	if not (auras and auras.GetAuraDataBySpellName) then return true end
	local ok, aura = pcall(auras.GetAuraDataBySpellName, "player", name, "HELPFUL")
	if not ok or ns.IsSecret(aura) then return true end
	return aura ~= nil
end

-- The row to show now, its known spell's ID and the bag count, or nil.
-- Out of a fight, with the health bar on. Two passes: first the first row
-- with none in your bags, then the first row under its few, so a row with
-- a few left never hides a later row at none (TICK-0223: 2 Soul Shards and
-- no Healthstone show the Healthstone). makeOnly: only a row you make, and
-- only with none in your bags (for the wake: a few left does not wake the
-- HUD), so one pass. Makes no table: the HUD's poll asks it through
-- ns.MissingItemWake.
local function MissingRow(makeOnly)
	local db = HUDiniDB
	if not (db and db.showHealth) or InCombat() then return nil end
	local list = ns.ClassDefault("missingItem")
	if type(list) ~= "table" then return nil end
	for pass = 1, makeOnly and 1 or 2 do
		for _, row in ipairs(list) do
			if (not makeOnly or (type(row) == "table" and row.make ~= nil))
				and ns.MissingItemOn(row) then
				local id = RowKnown(row)
				local n = id and RowCount(row)
				if n then
					local least = RowLeast(row, pass == 1)
					if n < least and not (n + 1 >= least and BuffOn(row.buff)) then
						return row, id, n
					end
				end
			end
		end
	end
	return nil
end

-- The game's name for the row's item: the first of its IDs the game names.
-- nil while the game has not loaded any (it is asked to).
function ns.MissingItemName(row)
	local get = C_Item and C_Item.GetItemNameByID
	if not (get and type(row) == "table" and type(row.items) == "table") then return nil end
	for _, id in ipairs(row.items) do
		local ok, name = pcall(get, id)
		name = ok and Plain(name) or nil
		if type(name) == "string" and name ~= "" then return name end
	end
	local load = C_Item.RequestLoadItemDataByID
	if load then
		for _, id in ipairs(row.items) do pcall(load, id) end
	end
	return nil
end

-- The item's own icon, else the spell's, else the question mark.
local function RowTexture(row, spellID)
	local get = C_Item and C_Item.GetItemIconByID
	if get and row.items[1] then
		local ok, tex = pcall(get, row.items[1])
		tex = ok and Plain(tex) or nil
		if tex then return tex end
	end
	return (spellID and Plain(C_Spell.GetSpellTexture(spellID))) or 134400
end

local function UpdateItemIcon()
	if Alerts.samples or not HUDiniDB then return end
	local bar = ns.LeftDock()
	ItemIcon(bar)
	local row, id, n = MissingRow(false)
	if row then
		local h = bar:GetHeight()
		itemIcon:SetSize(h, h)
		itemIcon.tex:SetTexture(RowTexture(row, id))
	end
	itemIcon.count:SetText((row and n > 0 and RowLeast(row) > 1) and tostring(n) or "")
	itemIcon:SetShown((row and bar:IsShown()) and true or false)
	SlotLeft(bar)
end
ns.UpdateMissingItem = UpdateItemIcon

-- HUD/Visibility.lua shows the HUD for it, so its icon is seen while idle: a row you
-- make is missing, and you can cast its spell now. A row you need for a
-- spell never wakes the HUD, so hide when idle still works with no shards.
function ns.MissingItemWake()
	local row, id = MissingRow(true)
	return row ~= nil and UsableAnswer(id) == true
end

-- Your bags changed. At login, ask the game to load the items' names, for
-- the setup page and Options. Bags are heard from the first
-- PLAYER_ENTERING_WORLD on, as Core and the alerts frame do: a bag event
-- on the login screen must not build the health bar before the HUD.
local itemEvents = CreateFrame("Frame")
pcall(itemEvents.RegisterEvent, itemEvents, "PLAYER_ENTERING_WORLD")
itemEvents:SetScript("OnEvent", function(self, event)
	if event == "PLAYER_ENTERING_WORLD" then
		pcall(self.RegisterEvent, self, "BAG_UPDATE_DELAYED")
		for _, row in ipairs(ns.MissingItemRows() or {}) do
			ns.MissingItemName(row)
		end
	end
	UpdateItemIcon()
end)

-- Test mode's sample.
Alerts.OnSample(function(db, health, target)
	-- A missing item: your class file's first row that is on (TICK-0182).
	local item = ItemIcon(health)
	item:Hide()
	if db.showHealth then
		for _, row in ipairs(ns.MissingItemRows() or {}) do
			if ns.MissingItemOn(row) then
				SampleIcon(item, health, RowTexture(row))
				break
			end
		end
	end
end)

Alerts.OnUpdate(UpdateItemIcon)

-- locale: skip a debug report (/hud debug api), in English
Alerts.OnReport(function(out, Mark)
	-- Missing items (TICK-0182): each row, and each item ID with the game's
	-- name for it and the count in your bags. A name proves the ID.
	local rows = ns.MissingItemRows() or {}
	out("  Missing item rows                     " .. #rows)
	for _, row in ipairs(rows) do
		local spell = row.make or (type(row.needs) == "table" and table.concat(row.needs, ", ")) or row.needs
		out("    " .. row.key .. ": " .. (row.make and "make " or "needs ") .. tostring(spell)
			.. ", known " .. Mark(RowKnown(row)) .. ", on " .. Mark(ns.MissingItemOn(row))
			.. (row.buff and (", buff " .. tostring(row.buff) .. " on " .. Mark(BuffOn(row.buff))) or "")
			.. (RowLeast(row) > 1 and (", few " .. RowLeast(row)) or ""))
		for _, id in ipairs(row.items) do
			local name
			local get = C_Item and C_Item.GetItemNameByID
			if get then
				local okName, got = pcall(get, id)
				name = okName and Plain(got) or nil
			end
			if type(name) ~= "string" or name == "" then
				name = "|cffff9933no name: a wrong ID, or not loaded yet (ask again)|r"
				if C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, id) end
			end
			out("      item " .. tostring(id) .. ": " .. name .. ", in bags " .. tostring(ItemCount(id) or "cannot tell"))
		end
	end
	out("  Missing item icon now                 " .. Mark(itemIcon and itemIcon:IsShown()))
end)
-- locale: end

-- An item you make is not in your bags, and you can make it now (TICK-0182):
-- show, so its icon is seen. A reagent you need for a spell never shows the HUD.
ns.On("WHY_SHOW", function() return ns.MissingItemWake() and ns.Text("why.missingItem") end)

ns.On("CHOICE", function(what)
	if what == "item" then ns.UpdateMissingItem() end -- locale: skip a choice
end)
