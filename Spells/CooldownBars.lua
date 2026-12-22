--[[--------------------------------------------------------------------------
	HUDini - Cooldown timer bar choices
----------------------------------------------------------------------------]]

local ADDON, ns = ...


--------------------------------------------------------------------------------
-- Cooldown timer bars (TICK-0158, GitHub #2)
--
-- A spell you turn on gets a bar under the HUD while its cooldown runs
-- (Timers/TimerBars.lua). The page offers the same spells as the ready alerts:
-- the class file's readyAlert list, then any other spell turned on here.
-- Saved per class:
--   HUDiniDB.classes[token].timerBars = { ["Name"] = true }
--------------------------------------------------------------------------------

-- The spells to offer: the class file's list in its order, then any other
-- spell with a bar on, A to Z. Each once.
function ns.TimerBarSpells()
	local out, seen = {}, {}
	local list = ns.ClassDefault("readyAlert")
	if type(list) == "table" then
		for _, name in ipairs(list) do
			if type(name) == "string" and name ~= "" and not seen[name] then
				seen[name] = true
				out[#out + 1] = name
			end
		end
	end
	local saved = HUDiniDB and ns.ClassDB().timerBars
	local extra = {}
	if type(saved) == "table" then
		for name, on in pairs(saved) do
			if on == true and type(name) == "string" and name ~= "" and not seen[name] then
				extra[#extra + 1] = name
			end
		end
	end
	table.sort(extra)
	for _, name in ipairs(extra) do out[#out + 1] = name end
	return out
end

-- True when this spell name has a timer bar.
function ns.GetTimerBar(spell)
	if type(spell) ~= "string" or not HUDiniDB then return false end
	local saved = ns.ClassDB().timerBars
	return type(saved) == "table" and saved[spell] == true
end

-- Turn one spell's timer bar on or off. True if it changed. The bars
-- (Timers/TimerBars.lua) take the change at once; the first bar turns the part on.
function ns.SetTimerBar(spell, on)
	if type(spell) ~= "string" or spell == "" or not HUDiniDB then return false end
	on = on and true or false
	if ns.GetTimerBar(spell) == on then return false end
	local mine = ns.ClassDB()
	mine.timerBars = type(mine.timerBars) == "table" and mine.timerBars or {}
	mine.timerBars[spell] = on or nil
	if next(mine.timerBars) == nil then mine.timerBars = nil end
	ns.UpdateModules()
	ns.Fire("CHOICE", "timer")
	return true
end
