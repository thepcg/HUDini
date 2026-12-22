--[[--------------------------------------------------------------------------
	HUDini - Buff state

	Is a buff on, off, or not to be told? The answer for each kind: a tracked
	buff, the combat buff, a shield, the tank buff.
----------------------------------------------------------------------------]]

local ADDON, ns = ...

local Plain = ns.Plain
local Auras = ns.Auras
local AurasHidden, EndOf, FindAura, FormName = ns.AurasHidden, Auras.EndOf, Auras.FindAura, Auras.FormName
local Learn, LearnID, Recall, Remember = Auras.Learn, Auras.LearnID, Auras.Recall, Auras.Remember
local lasts, seen = Auras.lasts, Auras.seen

--------------------------------------------------------------------------------
-- A buff that ends in a fight (TICK-0164, TICK-0168)
--
-- A fight hides your auras, so BuffState goes by what HUDini last saw
-- (Recall). Lightning Shield on at the fight start, whose charges the
-- enemy's hits use up, would count as on to its 10-minute end, and the
-- buff-missing icon and sound would not come for the rest of the fight.
--
-- The game's Cooldown Manager is the sign. Its two buff viewers are the
-- game's own code, and they read your auras in a fight. Each buff the
-- player tracks there has an item frame. The game sets the frame's
-- auraInstanceID while the buff is on you, and sets it and auraDataCached
-- to nil when the buff ends (ClearAuraInstanceInfo,
-- CooldownViewerItemData.lua, wow-ui-source forever 9dc84f0). The ID may
-- be secret; a nil never is, and type() reads either. So nil means off,
-- anything else means on. Only from a viewer that is visible: a hidden one,
-- or one whose parent is hidden (Alt-Z), stops its UNIT_AURA
-- (CooldownViewerMixin:OnHide) and its frames go stale. Its Visibility
-- "In Combat" works: the game shows it while UnitAffectingCombat, and its
-- OnShow listens again and reads all its items (CooldownViewer.lua
-- GetShouldBeShown, OnShow; TICK-0253).
--
-- The viewer counts only the auras you cast yourself ("HELPFUL|PLAYER",
-- sourceUnit "player", CooldownViewerItemData.lua). HUDini goes by name,
-- from any caster. So its "off" counts only after it said "on" for that
-- buff, with no cast of it since (viewerSaw): the same buff from another
-- caster, or a cast whose aura the viewer has not read yet, keeps what
-- HUDini saw. A plain read asks it too: your auras hide some time into a
-- fight with no event, and the buff's end can be the first change after.
-- The player sets it up: the Cooldown Manager on, the buff in its tracked
-- buffs, the viewer shown (it may be faded out). With none of that, a
-- buff goes by what HUDini last saw, as before.
--
-- Not the icon's aura container (TICK-0159): the game closes its button to
-- HUDini while your auras are secret (DenyTaintedAccessWhenAurasAreSecret,
-- Blizzard_AuraContainerShared.lua), and hooks on it never went on in the
-- game (DK's probe, 2026-11-21: hookFailed 2, calls 0).
--------------------------------------------------------------------------------

local VIEWERS = { "BuffIconCooldownViewer", "BuffBarCooldownViewer" } -- locale: skip frame names
local viewerNames = {} -- cooldownID -> { [buff name] = true }, read once (SPELLS_CHANGED clears it)
function Auras.ForgetViewerNames() viewerNames = {} end

-- The buff names of a viewer item: its spell, its override, its linked
-- spells. nil when none reads. A set with a name that did not read (secret
-- in a fight) is not kept, so a later read gets it whole.
local function ItemNames(frame)
	local cooldownID = Plain(frame.cooldownID)
	if cooldownID == nil then return nil end
	if viewerNames[cooldownID] then return viewerNames[cooldownID] end
	local info = frame.cooldownInfo
	local api = _G.C_CooldownViewer
	if type(info) ~= "table" and type(api) == "table"
			and type(api.GetCooldownViewerCooldownInfo) == "function" then
		info = api.GetCooldownViewerCooldownInfo(cooldownID)
	end
	if type(info) ~= "table" then return nil end
	local names, any, whole = {}, false, true
	local function Add(id)
		id = Plain(id)
		if type(id) ~= "number" then return end
		local name = Plain(C_Spell.GetSpellName(id))
		if type(name) == "string" and name ~= "" then
			names[name], any = true, true
		else
			whole = false
		end
	end
	Add(info.spellID)
	Add(info.overrideSpellID)
	if type(info.linkedSpellIDs) == "table" then
		for _, id in ipairs(info.linkedSpellIDs) do Add(id) end
	end
	if not any then return nil end
	if whole then viewerNames[cooldownID] = names end
	return names
end

-- What the visible buff viewers say of a buff with these names: true when
-- an item of them alone is on; false when each name has an item and all
-- are off; nil else (a name with no item could be on). An item that also
-- links another buff can be on for that one: its "on" says nothing.
local function ViewerSays(names)
	if #names == 0 then return nil end
	local off, wanted = {}, {}
	for _, name in ipairs(names) do wanted[name] = true end
	for _, key in ipairs(VIEWERS) do
		local viewer = _G[key]
		local pool = type(viewer) == "table" and viewer.itemFramePool
		if pool and Plain(viewer:IsVisible()) then
			for frame in pool:EnumerateActive() do
				local mine = ItemNames(frame)
				local on = type(frame.auraInstanceID) ~= "nil" or type(frame.auraDataCached) ~= "nil"
				local alone = true
				for name in pairs(mine or {}) do
					if not wanted[name] then alone = false break end
				end
				for _, name in ipairs(names) do
					if mine and mine[name] then
						if on and alone then return true end
						if not on then off[name] = true end
					end
				end
			end
		end
	end
	for _, name in ipairs(names) do
		if not off[name] then return nil end
	end
	return false
end
-- For your debuffs on the target (Timers/DebuffWatch.lua, TICK-0218): the viewers
-- read those too ("HARMFUL|PLAYER" on the target, CooldownViewerItemData.lua
-- GetUnitRelatedAuraInfo, wow-ui-source forever), by the same item fields.
ns.ViewerSays = ViewerSays

-- In a fight, for the buff-missing check: a short buff counts as missing
-- only then (CountsNow). ns.InCombat() alone runs on past the fight's end:
-- UnitAffectingCombat can stay true after PLAYER_REGEN_ENABLED, and your
-- auras read again (the restriction ends) while it is true. A buff seen
-- off then would show the icon, and play the sound, for a moment as the
-- fight ends (TICK-0168). So a fight ends at PLAYER_REGEN_ENABLED, or when
-- your auras read again after they were hidden in it; it starts again at
-- PLAYER_REGEN_DISABLED.
-- source -> true: the viewer said "on" for it at the last read, with no cast
-- of it since (above).
local viewerSaw = {}
Auras.viewerSaw = viewerSaw

Auras.fightEnded, Auras.fightHid = false, false
local function InFight()
	local hidden = AurasHidden()
	if hidden then Auras.fightHid = true end
	if Auras.fightEnded or not ns.InCombat() then return false end
	return hidden or not Auras.fightHid
end
Auras.InFight = InFight

-- true on, false off, nil when the game will not say and HUDini never saw it.
-- learnID: the grid's spell ID, to learn the buff from; nil to only check.
-- With two of the names on (Ice Barrier and Mana Shield), the one that ends
-- last is remembered: one with no end beats any end time.
local function BuffState(source, names, learnID)
	local unknown = ns.InCombat()
	local last, lastEnds
	for _, name in ipairs(names) do
		local id, data = FindAura(name)
		if id then
			-- Its ID, for the watch: off the grid, or a group's other name
			-- (TICK-0205).
			LearnID(name, data)
			if not last and learnID then Learn(source, data, learnID) end
			local ends = EndOf(data)
			if not last or (lastEnds and (not ends or ends > lastEnds)) then
				last, lastEnds = data, ends
			end
		elseif id == nil then
			unknown = true
		end
	end
	if last then
		local ok, says = pcall(ViewerSays, names)
		viewerSaw[source] = ok and says == true or nil
		Remember(source, last)
		return true
	end
	if unknown then
		-- The Cooldown Manager reads your auras in a fight (above).
		local ok, says = pcall(ViewerSays, names)
		if ok and says then
			if not Recall(source) then
				-- On again (cast in the fight): it ends with its known length.
				local length = lasts[source]
				seen[source] = { on = true, ends = length and GetTime() + length or nil }
			end
			viewerSaw[source] = true
		elseif ok and says == false and viewerSaw[source] then
			Remember(source, nil)
			return false
		end
		return Recall(source)
	end
	viewerSaw[source] = nil
	Remember(source, nil)
	return false
end
Auras.BuffState = BuffState

-- The keep-up list (Alerts/BuffIcons.lua) counts as one buff: on while any of
-- it is on. Its icon shows only in a fight, and a fight hides your auras: a
-- hidden aura is not found by name, with no error
-- (SecretPredicatesDocumentation.lua:28-30 and :80-82, wow-ui-source forever
-- 9dc84f0). So it goes by what HUDini last saw, as your buffs do (TICK-0130).
-- The key cannot be a spell name. Alerts/ asks ns.GameSounds and
-- ns.BuffWatched with it (ns.KEEP_UP_KEY).
local KEEP_UP = "keepUp"
ns.KEEP_UP_KEY = KEEP_UP
-- The shield list (TICK-0260): a second list of the same kind, on its own
-- (a Mage's Ice Barrier and Mana Shield), so your combat buff pick never
-- removes it. Its own key, so HUDini remembers it apart (ns.SHIELD_KEY).
local SHIELD = "shield"
ns.SHIELD_KEY = SHIELD

-- The list by the client's names: a spell ID typed in by hand is looked up.
local function KeepUpNames(list)
	local names = {}
	for _, spell in ipairs(type(list) == "table" and list or {}) do
		local name = spell
		if type(spell) == "number" then name = Plain(C_Spell.GetSpellName(spell)) end
		if type(name) == "string" and name ~= "" then names[#names + 1] = name end
	end
	return names
end
Auras.KeepUpNames = KeepUpNames

-- true when one of the list is on, false when none is, nil when the game
-- will not say and HUDini never saw it.
function ns.KeepUpState(list)
	if not (C_UnitAuras and C_UnitAuras.GetAuraDataBySpellName) then return nil end
	return BuffState(KEEP_UP, KeepUpNames(list))
end

-- True when the combat buff reminder is on and its list names a spell of
-- the shield list (a combat buff pick of Mana Shield): the combat buff
-- then warns for it, and the shield gets no watch and no icon of its own.
-- One rule for both (TICK-0260 review), so the game's watch icon and
-- HUDini's icon never show the same buff twice.
function ns.KeepUpHasShield()
	if not (HUDiniDB and HUDiniDB.warnKeepUp) then return false end
	local listed = {}
	for _, name in ipairs(KeepUpNames(ns.ClassValue("keepUp"))) do listed[name] = true end
	for _, name in ipairs(KeepUpNames(ns.ClassValue("shield"))) do
		if listed[name] then return true end
	end
	return false
end

-- The same for the shield list (TICK-0260).
function ns.ShieldState(list)
	if not (C_UnitAuras and C_UnitAuras.GetAuraDataBySpellName) then return nil end
	return BuffState(SHIELD, KeepUpNames(list))
end

-- The class file's formQuiet and formQuietSound (TICK-0197). In a formQuiet
-- form (a Druid's Travel Form) you cannot cast a buff, so no buff is
-- missing: no buff-missing icon, red edge or sound. In a formQuietSound form
-- (Bear Form, Cat Form) the icon stays, but a fight plays no buff-missing
-- sound: you would leave the form to cast it.
local function InFormOf(key)
	-- The list first: a class with none never reads your form for it.
	local names = KeepUpNames(ns.ClassDefault(key))
	if #names == 0 then return false end
	local form = FormName()
	if not form then return false end
	for _, name in ipairs(names) do
		if name == form then return true end
	end
	return false
end

local function FormQuiet()
	return InFormOf("formQuiet")
end
ns.FormQuiet = FormQuiet

local function FormSoundQuiet()
	return InFormOf("formQuiet") or InFormOf("formQuietSound")
end
ns.FormSoundQuiet = FormSoundQuiet

-- The class file's pet.buffs (TICK-0192): a buff only a live pet lets you
-- keep, as the Warlock's Soul Link. With no live pet out it is never
-- missing: no icon, red edge, watch or sound. A pet the game will not
-- answer for counts as out, so the buff counts as it did before.
local function PetBuffs()
	local p = ns.ClassDefault("pet")
	local list = type(p) == "table" and p.buffs
	return type(list) == "table" and list or nil
end
Auras.PetBuffs = PetBuffs

local function PetOut()
	local ok, out = pcall(UnitExists, "pet")
	if not ok or ns.IsSecret(out) then return true end
	if not out then return false end
	local okDead, dead = pcall(UnitIsDead, "pet")
	if not okDead or ns.IsSecret(dead) then return true end
	return not dead
end
Auras.PetOut = PetOut

-- True when source is a pet buff and no live pet is out.
local function NoPetFor(source)
	local list = PetBuffs()
	if not list then return false end
	for _, name in ipairs(list) do
		if name == source then return not PetOut() end
	end
	return false
end
Auras.NoPetFor = NoPetFor

-- The tank buff (TICK-0208): the class file's tankBuff = { buff = "Righteous
-- Fury", with = { "Seal of Fury" } }. HUDini cannot read your role, so a
-- with buff on is the tell that you tank. In a fight its icon shows when
-- the buff is surely off while one of with is on, or was last seen on, as
-- for the keep-up list (TICK-0130, TICK-0135). The buff and the with list
-- each keep their own memory. The buff stays on ONE_JOB: it is never
-- learned, so a paladin who does not tank gets no icon for it.
-- Limit: a seal you change to in a fight is not read. The with seal you
-- had counts as on to its own end, so its icon can stay that long after you
-- leave Seal of Fury. A with buff cast before HUDini read how long it lasts
-- (the first Seal of Fury after a login or /reload, cast in a fight) ends
-- after TANK_WITH_LASTS: a seal lasts 30 seconds. If it lasts longer, the
-- icon goes early: a missed icon, never a false one.
local TANK_BUFF, TANK_WITH = "tankBuff", "tankWith"
Auras.TANK_WITH = TANK_WITH
Auras.TANK_BUFF = TANK_BUFF
local TANK_WITH_LASTS = 30
Auras.TANK_WITH_LASTS = TANK_WITH_LASTS

-- The class file's buff name and with list, by the client's names, or nil.
local function TankBuff()
	local tank = ns.ClassDefault("tankBuff")
	if type(tank) ~= "table" or type(tank.buff) ~= "string" or tank.buff == "" then return nil end
	return tank.buff, KeepUpNames(tank.with)
end
Auras.TankBuff = TankBuff

-- The tank buff's spell ID when you know it, else nil. The "Your class"
-- row shows only then.
function ns.TankBuffSpell()
	local buff = TankBuff()
	local id = buff and ns.SpellID(buff)
	if id and IsPlayerSpell and IsPlayerSpell(id) then return id end
	return nil
end

-- The tank buff's spell ID when its icon is due (the buff surely off, a
-- with buff on), else nil. Asked out of a fight too, so HUDini has seen
-- both before the fight hides them.
function ns.TankBuffMissing()
	if not (C_UnitAuras and C_UnitAuras.GetAuraDataBySpellName) then return nil end
	local id = ns.TankBuffSpell()
	if not id then return nil end
	local buff, with = TankBuff()
	if #with == 0 then return nil end
	local off = BuffState(TANK_BUFF, { buff }) == false
	local tanking = BuffState(TANK_WITH, with) == true
	if off and tanking then return id end
	return nil
end

-- A buff not to have on in a fight (TICK-0196): the class file's
-- notInFight names, a Hunter's Aspect of the Cheetah and of the Pack (each
-- dazes you when you are hit). In a fight, while one of them is on, a red
-- icon of your last fight aspect (a keep-up name not in the list) shows
-- left of your health bar. HUDini reads no aura in a fight for it: a watch
-- the other way round does the work (below, "The game's own watch").
local NOT_IN_FIGHT = "notInFight"
ns.NOT_IN_FIGHT_KEY = NOT_IN_FIGHT

-- The fight buff last seen on you out of a fight, or cast: its name.
-- Auras.lastFightBuff

local function NotInFightNames()
	return KeepUpNames(ns.ClassDefault("notInFight"))
end
Auras.NotInFightNames = NotInFightNames

-- The class file's keep-up names not in notInFight: the buffs for a fight.
local function FightNames(notIn)
	local skip, out = {}, {}
	for _, name in ipairs(notIn) do skip[name] = true end
	for _, name in ipairs(KeepUpNames(ns.ClassDefault("keepUp"))) do
		if not skip[name] then out[#out + 1] = name end
	end
	return out
end
Auras.FightNames = FightNames

local function KnownID(name)
	local id = ns.SpellID(name)
	if id and IsPlayerSpell and IsPlayerSpell(id) then return id end
	return nil
end

-- The icon: the last fight buff when you know it, else the first you know.
-- Out of a fight only: a fight buff on you now is the last one.
local function FightIconID(fight)
	for _, name in ipairs(fight) do
		if FindAura(name) then Auras.lastFightBuff = name end
	end
	for _, name in ipairs(fight) do
		if name == Auras.lastFightBuff and KnownID(name) then return KnownID(name) end
	end
	for _, name in ipairs(fight) do
		if KnownID(name) then return KnownID(name) end
	end
	return nil
end
Auras.FightIconID = FightIconID
