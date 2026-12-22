--[[--------------------------------------------------------------------------
	HUDini - Racials
----------------------------------------------------------------------------]]

local ADDON, ns = ...


--------------------------------------------------------------------------------
-- Racial abilities (TICK-0099, D-022)
--
-- Per race (the second answer of UnitRace, the same in every language): the
-- ability, by enUS name, and the debuff types it removes. While one of those
-- types is on you and the ability is ready, its HUD icon glows (Alerts/).
-- The types are the aura's dispelName: Stoneform's tooltip says poisons,
-- diseases and bleeds, and the client gives a bleed its own dispelName,
-- "Bleed" (AuraUtil.lua:9 and :322-329, wow-ui-source forever 9dc84f0).
--
-- Only races whose ability answers a plain aura field are here. Escape
-- Artist, Will of the Forsaken and Every Man for Himself answer a loss of
-- control, and the client source names no locType but "SCHOOL_INTERRUPT"
-- (LossOfControlFrame.lua:161), so there is nothing proven to match yet.
--------------------------------------------------------------------------------

-- locale: skip the game's spell names
ns.RACIALS = {
	Dwarf = { spell = "Stoneform", types = { Poison = true, Disease = true, Bleed = true } },
}
-- locale: end

-- Your race's ability, by the client's name, and the set of debuff types it
-- removes. nil for a race with none. It runs on every aura change, so it
-- makes no table.
function ns.RacialAlert()
	local unitRace = _G.UnitRace
	if not unitRace then return nil end
	local race = ns.Plain(select(2, unitRace("player")))
	local entry = race and ns.RACIALS[race]
	if not entry then return nil end
	return ns.LocalSpellName(entry.spell), entry.types
end
