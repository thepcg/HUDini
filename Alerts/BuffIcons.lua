--[[--------------------------------------------------------------------------
	HUDini - Buff icons

	A red icon left of your health bar for each buff that is off: the combat
	buff, a shield, the tank buff, and the long buffs you keep up. Auras/
	says which are missing.
----------------------------------------------------------------------------]]

local ADDON, ns = ...

local Plain = ns.Plain
local InCombat = ns.InCombat
local Alerts = ns.Alerts
local CreateAlertIcon, FirstKnown, MISSING_COLOR, MissingSound = Alerts.CreateAlertIcon, Alerts.FirstKnown, Alerts.MISSING_COLOR, Alerts.MissingSound
local OWN_KEYS, OWN_MAX, SAMPLE_TEXTURES, SampleIcon = Alerts.OWN_KEYS, Alerts.OWN_MAX, Alerts.SAMPLE_TEXTURES, Alerts.SampleIcon
local SlotLeft, Watched = Alerts.SlotLeft, Alerts.Watched

local keepUpIcon, shieldIcon, tankBuffIcon
local ownBuffIcons = {} -- one for each buff off (TICK-0252), made as needed

local function KeepUpIcon(bar)
	if not keepUpIcon then
		-- Dimmed, with a red edge: "this is missing, cast it".
		keepUpIcon = CreateAlertIcon(bar, MISSING_COLOR)
		keepUpIcon.tex:SetVertexColor(unpack(ns.Theme.dimmed))
		Alerts.AddLeftIcon("keepUp", keepUpIcon)
	end
	return keepUpIcon
end

-- The own-buff icons' spells, in order: your buffs off, then the
-- weapon buff (TICK-0252), and how many of them are your buffs. Empty with
-- the alert off. At most OWN_MAX, one for each icon, so the icons, the
-- keep-up step aside (OwnBuffCovers) and the sound read the same list
-- (TICK-0255). The weapon buff keeps the last place: its sound (Auras/
-- ns.SyncWeaponBuffSound) plays as its icon shows, so it always has one.
local function OwnBuffList()
	local db, list = HUDiniDB, {}
	if not (db.warnOwnBuff and db.showHealth) then return list, 0 end
	local weapon = ns.missingWeaponID
	for _, id in ipairs(ns.missingBuffIDs or {}) do
		if #list >= OWN_MAX then break end
		list[#list + 1] = id
		-- Only a kept entry stands for the weapon buff: one past the cap
		-- has no icon (TICK-0255 review).
		if id == weapon then weapon = nil end
	end
	if weapon and #list >= OWN_MAX then list[#list] = nil end
	local learned = #list
	if weapon then list[#list + 1] = weapon end
	return list, learned
end

-- True when an own-buff icon shows a spell of the keep-up list.
-- The same buff can be both: a class pick of Lightning Shield, a buff
-- HUDini learned too (TICK-0166). One icon is enough, and the own-buff
-- icon knows more in a fight (the slot sign, TICK-0164), so it wins.
local function OwnBuffCovers(keepUp)
	local listed = {}
	for _, spell in ipairs(keepUp) do
		local name = spell
		if type(spell) == "number" then name = Plain(C_Spell.GetSpellName(spell)) end
		if type(name) == "string" then listed[name] = true end
	end
	for _, id in ipairs((OwnBuffList())) do
		local name = Plain(C_Spell.GetSpellName(id))
		if type(name) == "string" and listed[name] then return true end
	end
	return false
end

local function UpdateKeepUpIcon()
	local db  = HUDiniDB
	local bar = ns.LeftDock()
	KeepUpIcon(bar)

	-- A class with nothing to keep up, or nothing you have learned yet, never
	-- shows it.
	local keepUp  = ns.ClassValue("keepUp") or {}
	local spellID = FirstKnown(keepUp)
	-- Asked out of a fight too, so HUDini has seen the buff on or off before
	-- the fight hides it (Auras/, TICK-0130). Only "surely off" shows the
	-- icon: a buff the game will not answer for counts as on, so an
	-- unreadable aura never raises a false alarm.
	local off = spellID ~= nil and ns.KeepUpState(keepUp) == false
	local want = db.warnKeepUp
		and db.showHealth
		and off
		and InCombat()
		and not OwnBuffCovers(keepUp)
		-- TICK-0197: no buff is missing in a form that cannot cast one.
		and not ns.FormQuiet()

	if want then
		local h = bar:GetHeight()
		keepUpIcon:SetSize(h, h)
		keepUpIcon.tex:SetTexture(C_Spell.GetSpellTexture(spellID) or 134400)
	end
	-- A watch shows it in a fight: one icon. The sound still counts it.
	keepUpIcon:SetShown((want and bar:IsShown() and not Watched(ns.KEEP_UP_KEY)) and true or false)
	SlotLeft(bar)
	MissingSound("keepUp", want, ns.KEEP_UP_KEY)
end

--------------------------------------------------------------------------------
-- 2b2. The shield (TICK-0260): a Mage's Ice Barrier or Mana Shield off in a
-- fight
--
-- The class file's shield list, the keep-up icon's twin: its own row
-- (warnShield, on at the start), its own icon right after the keep-up icon,
-- and the same buff sound. The first spell you know gives the icon; any one
-- on counts. In a fight only. It steps aside when the keep-up icon shows a
-- spell of its list (a combat buff pick of Mana Shield), or an own-buff icon
-- does: one icon for one buff.
--------------------------------------------------------------------------------

ns.defaults.warnShield = true

local function ShieldIcon(bar)
	if not shieldIcon then
		shieldIcon = CreateAlertIcon(bar, MISSING_COLOR)
		shieldIcon.tex:SetVertexColor(unpack(ns.Theme.dimmed))
		Alerts.AddLeftIcon("shield", shieldIcon)
	end
	return shieldIcon
end

-- True when the combat buff list names a spell of the shield list: the
-- keep-up icon warns for it (Auras/BuffState.lua ns.KeepUpHasShield, the same rule
-- as the watch).
local function KeepUpCovers()
	return ns.KeepUpHasShield ~= nil and ns.KeepUpHasShield()
end

local function UpdateShieldIcon()
	local db  = HUDiniDB
	local bar = ns.LeftDock()
	ShieldIcon(bar)

	local shield  = ns.ClassValue("shield") or {}
	local spellID = FirstKnown(shield)
	-- As the keep-up icon: asked out of a fight too, and only "surely off"
	-- shows it, so an unreadable (secret) aura never raises a false alarm.
	local off = spellID ~= nil and ns.ShieldState(shield) == false
	local want = db.warnShield
		and db.showHealth
		and off
		and InCombat()
		and not OwnBuffCovers(shield)
		and not KeepUpCovers()
		and not ns.FormQuiet()

	if want then
		local h = bar:GetHeight()
		shieldIcon:SetSize(h, h)
		shieldIcon.tex:SetTexture(C_Spell.GetSpellTexture(spellID) or 134400)
	end
	shieldIcon:SetShown((want and bar:IsShown() and not Watched(ns.SHIELD_KEY)) and true or false)
	SlotLeft(bar)
	MissingSound("shield", want, ns.SHIELD_KEY)
end

--------------------------------------------------------------------------------
-- 2c. The tank buff (TICK-0208): Righteous Fury off while you tank
--
-- The class file's tankBuff. In a fight, its icon shows left of your
-- health bar when Auras/ says the buff is off while a with buff (Seal
-- of Fury) is on: ns.TankBuffMissing. Saved per class as tankBuffOn:
-- false is off; nothing saved is on. Not as tankBuff: ns.ClassValue reads a
-- saved key of the class file's name as the player's override of it.
--------------------------------------------------------------------------------

function ns.GetTankBuff()
	if not HUDiniDB then return false end
	return ns.ClassDB().tankBuffOn ~= false
end

-- True if it changed.
function ns.SetTankBuff(on)
	if not HUDiniDB then return false end
	local want = on and true or false
	if ns.GetTankBuff() == want then return false end
	ns.ClassDB().tankBuffOn = want
	ns.UpdateAlerts()
	return true
end

local function TankBuffIcon(bar)
	if not tankBuffIcon then
		-- Dimmed, with a red edge, as the keep-up icon.
		tankBuffIcon = CreateAlertIcon(bar, MISSING_COLOR)
		tankBuffIcon.tex:SetVertexColor(unpack(ns.Theme.dimmed))
		Alerts.AddLeftIcon("tankBuff", tankBuffIcon)
	end
	return tankBuffIcon
end

local function UpdateTankBuffIcon()
	local db  = HUDiniDB
	local bar = ns.LeftDock()
	TankBuffIcon(bar)
	-- Asked out of a fight too, so HUDini sees the buffs before a fight
	-- hides them (Auras/).
	local spellID = ns.TankBuffMissing() or nil
	local want = spellID ~= nil and db.showHealth and ns.GetTankBuff() and InCombat()
	if want then
		local h = bar:GetHeight()
		tankBuffIcon:SetSize(h, h)
		tankBuffIcon.tex:SetTexture(C_Spell.GetSpellTexture(spellID) or 134400)
	end
	tankBuffIcon:SetShown((want and bar:IsShown()) and true or false)
	SlotLeft(bar)
	MissingSound("tankBuff", want)
end

--------------------------------------------------------------------------------
-- 7. Your buff is off: the ones to cast, left of your health bar
--
-- Auras/ decides which (ns.missingBuffIDs, ns.missingWeaponID) and calls
-- this whenever it looks again, in and out of combat. Each buff off has its
-- own icon, side by side (TICK-0252), up to OWN_MAX.
--------------------------------------------------------------------------------

local function OwnBuffIcon(bar, i)
	i = i or 1
	local icon = ownBuffIcons[i]
	if not icon then
		icon = CreateAlertIcon(bar, MISSING_COLOR)
		ownBuffIcons[i] = icon
		Alerts.AddLeftIcon(OWN_KEYS[i], icon)
	end
	return icon
end

local function UpdateOwnBuffIcon()
	if Alerts.samples then return end
	local db = HUDiniDB
	if not db then return end
	local bar = ns.LeftDock()
	OwnBuffIcon(bar, 1)

	local list, learned = OwnBuffList()
	local h = bar:GetHeight()
	local names = {}
	for i = 1, OWN_MAX do
		local spellID = list[i]
		if spellID or ownBuffIcons[i] then
			local icon = OwnBuffIcon(bar, i)
			local buff = spellID and Plain(C_Spell.GetSpellName(spellID))
			if type(buff) ~= "string" then buff = nil end
			if spellID then
				icon:SetSize(h, h)
				icon.tex:SetTexture(C_Spell.GetSpellTexture(spellID) or 134400)
				if i <= learned then names[#names + 1] = buff or false end
			end
			-- A watch shows it in a fight: one icon. The sound and the glow
			-- still count it.
			icon:SetShown(spellID ~= nil and not Watched(buff))
		end
		-- The HUD icon of each spell glows while it is off (D-035,
		-- TICK-0150), with the proc glow setting off too. Auras/ gives
		-- the grid entry's own spell ID when the spell is on the grid
		-- (UpdateBuffMissing), so the glow finds its icon by that ID. A
		-- spell off the grid has no icon: nothing glows.
		if ns.HUDini and ns.HUDini.SetAlertGlow then ns.HUDini:SetAlertGlow(OWN_KEYS[i], spellID) end
	end
	SlotLeft(bar)
	-- The icons show out of a fight too; the sound is for a fight only, and
	-- for a learned buff only: a weapon buff's ID can still be here from out
	-- of the fight (TICK-0198). It plays once for them all.
	MissingSound("ownBuff", learned > 0 and InCombat(), names)
end

-- Auras/ calls this when ns.missingBuffIDs may have changed: the
-- keep-up icon looks again too, as it steps aside for the same spell.
ns.UpdateOwnBuffIcon = function()
	UpdateOwnBuffIcon()
	if HUDiniDB and not Alerts.samples then
		UpdateKeepUpIcon()
		UpdateShieldIcon()
		UpdateTankBuffIcon()
		-- A sacrifice buff can land after UNIT_PET (TICK-0192).
		ns.UpdatePetAlert()
	end
end

-- Test mode's sample.
Alerts.OnSample(function(db, health, target)
	local own = OwnBuffIcon(health)
	own:Hide()
	for i = 2, #ownBuffIcons do ownBuffIcons[i]:Hide() end
	if db.warnOwnBuff and db.showHealth then SampleIcon(own, health, SAMPLE_TEXTURES.ownBuff) end
	local keepUp = KeepUpIcon(health)
	keepUp:Hide()
	if db.warnKeepUp and db.showHealth then SampleIcon(keepUp, health, SAMPLE_TEXTURES.keepUp) end
	-- The shield (TICK-0260): for a class file with a shield list.
	local shield = ShieldIcon(health)
	shield:Hide()
	if db.warnShield and db.showHealth and next(ns.ClassValue("shield") or {}) then
		SampleIcon(shield, health, SAMPLE_TEXTURES.shield)
	end
	-- Only when you know the class file's tank buff: its row shows then
	-- (TICK-0208).
	local tank = TankBuffIcon(health)
	tank:Hide()
	if ns.TankBuffSpell() and ns.GetTankBuff() and db.showHealth then
		SampleIcon(tank, health, SAMPLE_TEXTURES.tankBuff)
	end
end)

Alerts.OnUpdate(UpdateOwnBuffIcon)
Alerts.OnUpdate(UpdateKeepUpIcon)
Alerts.OnUpdate(UpdateShieldIcon)
Alerts.OnUpdate(UpdateTankBuffIcon)

ns.On("BUFFS_MISSING", function() ns.UpdateOwnBuffIcon() end)
