--[[--------------------------------------------------------------------------
	HUDini - Class settings at login
----------------------------------------------------------------------------]]

local ADDON, ns = ...


--------------------------------------------------------------------------------
-- Saved settings
--------------------------------------------------------------------------------

-- Called at every login, once HUDiniDB is loaded, migrated (ns.Migrate) and
-- filled with defaults. It is not a migration: each class gets it the first
-- time you log in on it.
function ns.FillClassSettings()
	local db = HUDiniDB
	ns.MigrateCooldowns(db)
	-- After MigrateCooldowns, which turns an old true into a key.
	ns.MigrateSounds(db)
	local mine = ns.ClassDB()

	-- Each class keeps its own grid position. A class seen for the first time
	-- starts at the account-wide position.
	if mine.point == nil then
		mine.point, mine.relPoint = db.point, db.relPoint
		mine.x, mine.y = db.x, db.y
	end
end

ns.On("LOADED", function() ns.FillClassSettings() end)
