--[[--------------------------------------------------------------------------
	HUDini - Weapon buff sound

	One sound as the icon of a missing weapon buff starts to show.
----------------------------------------------------------------------------]]

local ADDON, ns = ...

-- The weapon buff sound (TICK-0250, Sound/ClassSounds.lua ns.WEAPON_BUFF_SOUND): off
-- at the start. It plays once as the weapon buff icon starts to show: a
-- weapon goes bare, a bare weapon goes in your hand, a fight ends with a
-- bare weapon. It has its own icon beside a learned buff's (TICK-0252), so
-- a learned buff off or cast does not change it. It plays again only after
-- the icon went. The icon shows out of a fight only, so no sound
-- plays in one. A pass where the game would not say (a tooltip not yet
-- read) changes nothing, so a showing is not counted twice.
-- picked: the weapon buff has an own-buff icon (ns.UpdateBuffMissing).
local weaponSounded = false

function ns.SyncWeaponBuffSound(picked, unsure)
	local db = HUDiniDB
	if not db then return end
	-- Test mode: the own-buff icon holds still, so the sound waits too. A
	-- bare weapon still there at its end is a new showing.
	if ns.AlertSamplesUp() then return end
	if not (picked and db.warnOwnBuff and db.showHealth) then
		if not unsure then weaponSounded = false end
		return
	end
	if weaponSounded then return end
	weaponSounded = true
	local s = ns.WEAPON_BUFF_SOUND
	local saved = ns.GetClassAlertSound(s.setting)
	if ns.SoundChoice(saved, s.sound) then ns.PlaySoundChoice(saved, s.sound) end
end

ns.On("WEAPON_BUFF", function(...) ns.SyncWeaponBuffSound(...) end)
