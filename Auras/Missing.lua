--[[--------------------------------------------------------------------------
	HUDini - Missing buffs

	One pass over your tracked buffs: which are off now. The alerts draw the
	answer (ns.missingBuffIDs).
----------------------------------------------------------------------------]]

local ADDON, ns = ...

local HUDini = ns.HUDini
local Plain = ns.Plain
local Auras = ns.Auras
local AuraNames, AuraNamesFor, BuffState, CountsNow = ns.AuraNames, ns.AuraNamesFor, Auras.BuffState, Auras.CountsNow
local DropNotToKeep, FormQuiet, InFight, IsState = Auras.DropNotToKeep, ns.FormQuiet, Auras.InFight, ns.IsStateBuff
local IsTracking, LearnFromYourBuffs, NoPetFor, ONE_JOB = ns.IsTrackingBuff, Auras.LearnFromYourBuffs, Auras.NoPetFor, Auras.ONE_JOB
local WatchCovers = Auras.WatchCovers

-- The class file's trackBuff names (TICK-0204, D-047): each counts as a
-- tracked buff from the start, as if HUDini had seen it on you, so a buff
-- you never cast still gets its icon. Each name is put in once, when you
-- know its spell: buffSeeded remembers it, so a buff you clear (/hud buffs
-- forget, Clear learned buffs) stays cleared until HUDini sees it on you
-- again, as any learned buff. A spell you learn later goes in then.
-- The saved value is true (no length known): it counts in and out of a
-- fight until HUDini reads the buff on you and saves its length; then
-- D-033 applies (under 30 minutes: only in a fight).
local function SeedClassBuffs()
	local list = ns.ClassDefault("trackBuff")
	if type(list) ~= "table" then return end
	local mine = ns.ClassDB()
	for _, name in ipairs(list) do
		local id = type(name) == "string" and ns.SpellID(name)
		if id and not (mine.buffSeeded and mine.buffSeeded[name])
				and IsPlayerSpell and IsPlayerSpell(id)
				and not (ONE_JOB()[name] or IsTracking(name) or IsState(name, id)) then
			mine.buffSeeded = mine.buffSeeded or {}
			mine.buffSeeded[name] = true
			mine.buffSpells = mine.buffSpells or {}
			if mine.buffSpells[name] == nil then mine.buffSpells[name] = true end
		end
	end
end

function ns.UpdateBuffMissing()
	Auras.StartPass()
	LearnFromYourBuffs()
	if HUDiniDB then pcall(SeedClassBuffs) end
	-- Each buff off, with the names that count for it: a buff whose names
	-- cover a later one's (WatchCovers) stands for it too.
	local missing, missingNames = {}, {}
	-- An entry with no names covers nothing (TICK-0255): WatchCovers of an
	-- empty list is true, and would drop every buff after it.
	local function AddMissing(id, names)
		for _, had in ipairs(missingNames) do
			if had[1] ~= nil and WatchCovers(had, names) then return end
		end
		missing[#missing + 1] = id
		missingNames[#missingNames + 1] = names
	end
	if HUDiniDB and C_UnitAuras and C_UnitAuras.GetAuraDataBySpellName then
		local learned = ns.ClassDB().buffSpells or {}
		local fight = InFight()
		DropNotToKeep(learned)
		local checked = {}
		for _, e in ipairs(HUDini.spells) do
			local source = e.spellID and Plain(C_Spell.GetSpellName(e.spellID))
			if source and not checked[source] then
				checked[source] = true
				-- A learned mount, by its spell ID (DropNotToKeep has only
				-- the name).
				if learned[source] and IsState(source, e.spellID) then learned[source] = nil end
				local on = BuffState(source, AuraNames(e), e.spellID)
				if learned[source] and on == false
						and CountsNow(learned[source], fight) and not NoPetFor(source) then
					AddMissing(e.spellID, AuraNames(e))
				end
			end
		end

		-- Learned buffs off the grid, by name, while you still know the spell.
		local rest = {}
		for source in pairs(learned) do
			if not checked[source] then rest[#rest + 1] = source end
		end
		table.sort(rest)
		for _, source in ipairs(rest) do
			local id = ns.SpellID(source)
			if id and IsPlayerSpell and IsPlayerSpell(id)
					and BuffState(source, AuraNamesFor(source)) == false
					and CountsNow(learned[source], fight) and not NoPetFor(source) then
				AddMissing(id, AuraNamesFor(source))
			end
		end
	end
	-- A learned buff, a read ID or a setting: the game's watches too. In
	-- the pass, so the form and the tracking are read once.
	pcall(Auras.SyncWatches)
	-- TICK-0197: in a form that cannot cast a buff, none is missing.
	local quiet = HUDiniDB ~= nil and FormQuiet()
	if quiet then missing = {} end
	ns.buffMissing    = missing[1] ~= nil
	ns.missingBuffIDs = missing
	-- A weapon with no weapon buff gets its own icon too (TICK-0198,
	-- TICK-0252). Auras/WeaponBuffs.lua gives it its own reason (why.weaponBuff). Its
	-- sound (TICK-0250) looks at each pass: on when the weapon buff has an
	-- icon, unsure when the game would not say.
	local weaponID, unsure = nil, false
	if not quiet and HUDiniDB and ns.WeaponBuffIcon then
		local ok, id, notSure = pcall(ns.WeaponBuffIcon)
		if ok then weaponID = id end
		unsure = not ok or notSure == true
	end
	ns.missingWeaponID = weaponID
	ns.missingBuffID   = missing[1] or weaponID
	ns.Fire("WEAPON_BUFF", weaponID ~= nil, unsure)
	-- The red layers: a fight's start or end, a learned buff, the setting.
	-- Still in the pass, so the form is read once (each Under asks it).
	-- UpdateUnder and ns.WeaponBuffIcon are in a pcall: the pass ends.
	for i = 1, #HUDini.spells do
		local f = HUDini.icons[i]
		if f then Auras.UpdateUnder(f, HUDini.spells[i]) end
	end
	Auras.EndPass()
	ns.Fire("BUFFS_MISSING")
end
