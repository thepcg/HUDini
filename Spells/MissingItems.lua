--[[--------------------------------------------------------------------------
	HUDini - Missing item choices
----------------------------------------------------------------------------]]

local ADDON, ns = ...


--------------------------------------------------------------------------------
-- Missing items (TICK-0182, D-047)
--
-- The class file's missingItem rows: an item you make (make) or need for a
-- spell (needs). Alerts/ shows an icon by your health bar, out of a
-- fight, when your bags hold none. Each row has a choice per class, by its
-- key:
--   HUDiniDB.classes[token].missingItem = { manaGem = false }
-- nil is the class file's on. Off saves false, so it wins over the start.
--------------------------------------------------------------------------------

-- A row HUDini can use: a key, items, and make or needs.
function ns.MissingItemValid(row)
	return type(row) == "table" and type(row.key) == "string" and row.key ~= ""
		and type(row.items) == "table" and (row.make ~= nil or row.needs ~= nil)
end

-- The usable rows of your class file, in its order.
function ns.MissingItemRows()
	local out, list = {}, ns.ClassDefault("missingItem")
	if type(list) ~= "table" then return out end
	for _, row in ipairs(list) do
		if ns.MissingItemValid(row) then out[#out + 1] = row end
	end
	return out
end

-- True when the row's alert is on: your saved choice, else the row's on.
-- Makes no table, so the HUD's poll can ask it (Alerts/).
function ns.MissingItemOn(row)
	if not (HUDiniDB and ns.MissingItemValid(row)) then return false end
	local saved = ns.ClassDB().missingItem
	if type(saved) == "table" and saved[row.key] ~= nil then return saved[row.key] == true end
	return row.on == true
end

function ns.GetMissingItem(key)
	for _, row in ipairs(ns.MissingItemRows()) do
		if row.key == key then return ns.MissingItemOn(row) end
	end
	-- A key your class file no longer has: only a saved on counts.
	local saved = HUDiniDB and ns.ClassDB().missingItem
	return type(saved) == "table" and saved[key] == true
end

-- Turn one row's alert on or off. True if it changed. The icon looks again
-- at once.
function ns.SetMissingItem(key, on)
	if type(key) ~= "string" or key == "" or not HUDiniDB then return false end
	on = on and true or false
	if ns.GetMissingItem(key) == on then return false end
	local mine = ns.ClassDB()
	mine.missingItem = type(mine.missingItem) == "table" and mine.missingItem or {}
	mine.missingItem[key] = on
	ns.Fire("CHOICE", "item")
	return true
end
