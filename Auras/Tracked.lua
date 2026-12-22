--[[--------------------------------------------------------------------------
	HUDini - Tracked buffs

	Which buffs you keep up. HUDini learns each long buff it sees you cast,
	and leaves out what is not one to keep: tracking, forms, mounts, states.
----------------------------------------------------------------------------]]

local ADDON, ns = ...

local Plain = ns.Plain
local Auras = ns.Auras

--------------------------------------------------------------------------------
-- Buffs to reapply
--
-- A spell counts as "keep this on me" once HUDini has seen its buff on you
-- lasting 5 minutes or more, or with no end at all (a paladin aura). A
-- tracking buff and a state (Stealth, a form, a mount) never count; see
-- below. Learned per class, in HUDiniDB.classes[CLASS].buffSpells. Short self-buffs
-- (Ice Block, Evocation) and combat shields never count, or the HUD would
-- never hide.
--
-- Two ways in: a spell on the grid whose buff is on you, and any timed buff
-- on you that you cast with a spell you know. The second catches buffs kept
-- on a bar the grid does not read (Bar 4 and up in "one row per action bar").
--
-- ns.buffMissing is true while a learned buff spell you know has none of its
-- buffs on you, on the grid or not. HUD/Visibility.lua shows the HUD for it.
-- ns.missingBuffIDs lists each one off (grid order, then by name), and
-- Alerts/ puts one red icon by your health bar for each, side by side
-- (TICK-0252). A buff group where one buff counts for all (the Mage armors)
-- gets one icon, as it gets one watch (WatchCovers, TICK-0222). Out of a
-- fight a weapon buff a bare weapon needs (TICK-0198) is
-- ns.missingWeaponID, an icon of its own after them; it does not set
-- ns.buffMissing. ns.missingBuffID is the first of the list, else the
-- weapon buff.
--
-- The saved value is the buff's full length in seconds, as the aura's
-- duration last read it (0: no end). A buff under 30 minutes (Lightning
-- Shield) is one you keep up for a fight, so it counts as missing only in
-- a fight (D-033, TICK-0144): out of one it gives no icon and does not show
-- the HUD. An entry saved before TICK-0144 is true, with no length: it
-- counts in and out of a fight, as it did, until HUDini next reads the buff
-- on you and saves its length. A length is saved only when it reads plain;
-- a secret one leaves the saved value as it was.
--
-- A fight can hide your auras. Then HUDini goes by what it last saw: a buff
-- that was on stays on until its end time, and a buff you cast counts as on,
-- until the end its length last read gives (TICK-0135).
-- A buff it never saw and cannot read never counts as missing. In a fight a
-- "not found" is not trusted either: a lookup by name can miss an aura whose
-- name is secret, so only a buff seen off before the fight counts as off.
-- Nor is it trusted while the game says your auras are hidden, with or
-- without a fight (AurasHidden, TICK-0125): the moments around a fight
-- once taught HUDini a buff was off while it was on.
--
-- A tracking buff (Sense Undead, Find Herbs, Track Beasts) only says what
-- the minimap shows. It has no end, but it is never a buff to keep up, so it
-- is never learned, and one learned before is dropped (TICK-0056).
--
-- A state (Stealth, a druid form, Ghost Wolf, Shadowform, a stance, a mount,
-- Feign Death) has no end, or one so long that it counts as none, but you leave it on purpose: out of it is not "missing"
-- (TICK-0062). Never learned, and one learned before is dropped. A paladin
-- aura is not a state: it is a buff to keep up.
--
-- A long buff for one job (Unending Breath, Water Walking, Detect
-- Invisibility, Righteous Fury) is cast when the job comes, not kept up, so
-- its end is not "missing" either (TICK-0064). Never learned, and one learned
-- before is dropped.
--------------------------------------------------------------------------------

local LONG_BUFF = 300   -- seconds
local SHORT_BUFF = 1800 -- seconds: under this, missing only in a fight

-- True when a learned buff that is off counts as missing now. length is the
-- saved value: a plain number from Learn, or true from before TICK-0144.
local function CountsNow(length, fight)
	if type(length) == "number" and length > 0 and length < SHORT_BUFF then return fight end
	return true
end
Auras.CountsNow = CountsNow

-- Tracking spells by name, for a client whose minimap list cannot be read.
-- Each is a set of the enUS names and the client's own (Spells/,
-- TICK-0024): call it to get the set.
-- locale: skip the game's spell names
local TRACKING = ns.NameSet({
	"Find Fish", "Find Herbs", "Find Minerals",
	"Find Treasure", "Sense Demons", "Sense Undead",
	"Track Beasts", "Track Demons", "Track Dragonkin",
	"Track Elementals", "Track Giants", "Track Hidden",
	"Track Humanoids", "Track Undead",
})

-- States by name: enUS and the client's own, from SPELL_IDS (TICK-0024).
-- FormName also catches a form while you are in it, and IsMount a mount the
-- mount journal knows. Prowl runs inside Cat Form (the form is Cat Form),
-- Shadowmeld and Feign Death have no form, and Stealth may have no form ID:
-- the name catches those.
local STATES = ns.NameSet({
	"Stealth", "Prowl", "Shadowmeld", "Feign Death",
	"Bear Form", "Dire Bear Form", "Cat Form",
	"Travel Form", "Aquatic Form", "Moonkin Form",
	"Tree of Life", "Flight Form", "Swift Flight Form",
	"Ghost Wolf", "Shadowform",
	"Battle Stance", "Defensive Stance", "Berserker Stance",
	-- Class mounts: the journal may not know their spell IDs on this client.
	"Summon Warhorse", "Summon Charger",
	"Summon Felsteed", "Summon Dreadsteed",
})

-- Long buffs for one job, by name: enUS and the client's own (TICK-0024).
-- Righteous Fury
-- is on the list for the paladin who does not tank: it is never learned. A
-- tank gets its icon from the class file's tankBuff instead, with Seal of
-- Fury on as the tell (TICK-0208, ns.TankBuffMissing). A priest casts Fear
-- Ward or Shadow Protection for one pull; both of the Shadow Protection pair
-- (Spells/) are here, so neither is learned. A mage casts Amplify Magic
-- or Dampen Magic on a party member for one job (TICK-0206); a mage who
-- keeps one up on purpose loses the reminder for it.
local ONE_JOB = ns.NameSet({
	"Unending Breath", "Water Walking", "Water Breathing",
	"Detect Lesser Invisibility", "Detect Invisibility",
	"Detect Greater Invisibility", "Righteous Fury",
	"Fear Ward", "Shadow Protection", "Prayer of Shadow Protection",
	"Amplify Magic", "Dampen Magic",
})
Auras.ONE_JOB = ONE_JOB
-- locale: end

-- The spells in the minimap's tracking list, by name, in the client's own
-- language. Kept only once every entry could be read, and read again after
-- your spells change (SPELLS_CHANGED) or a loading screen. A name or kind
-- the game hides leaves a gap, and a list with a gap is not kept: nothing
-- secret is ever looked up.
local minimapTracking
-- A list with a gap, kept for one ns.UpdateBuffMissing only, so one update
-- reads the list once, not once for each buff it checks.
local passTracking, inPass = nil, false

-- One entry of the list: read, name, kind. read is false when the entry
-- could not be read: the read threw, the name or the kind is secret (in a
-- fight), or there is no name yet. A plain entry with no kind is read; it
-- only does not count.
local function TrackingInfo(i)
	local ok, info, _, _, kind = pcall(C_Minimap.GetTrackingInfo, i)
	if not ok or ns.IsSecret(info) then return false end
	-- 12.x hands back a table; older clients hand back name, texture,
	-- active, kind.
	if type(info) == "table" then
		local okRead, name, kindRead = pcall(function() return info.name, info.type end)
		if not okRead then return false end
		info, kind = name, kindRead
	end
	-- A secret kind is not read either: a list kept without that entry could
	-- let its tracking buff be learned in a fight.
	if ns.IsSecret(info) or ns.IsSecret(kind) or type(info) ~= "string" then return false end
	return true, info, kind
end

local function MinimapTracking()
	if minimapTracking then return minimapTracking end
	if inPass and passTracking then return passTracking end
	if not (C_Minimap and C_Minimap.GetNumTrackingTypes and C_Minimap.GetTrackingInfo) then return {} end
	local ok, count = pcall(C_Minimap.GetNumTrackingTypes)
	count = ok and Plain(count)
	if type(count) ~= "number" or count < 1 then return {} end
	local names, complete = {}, true
	for i = 1, count do
		-- Only kind "spell" counts. Town services (Banker, Flight Master)
		-- are kind "other", and a missing or odd kind counts as not
		-- tracking: dropping a saved buff cannot be undone.
		local read, name, kind = TrackingInfo(i)
		if not read then
			complete = false
		elseif kind == "spell" then
			names[name] = true
		end
	end
	-- A list with a gap is used for this update only and read again next
	-- time, so a fight cannot leave it short until the next loading screen.
	if complete then
		minimapTracking = names
	elseif inPass then
		passTracking = names
	end
	return names
end

-- A new tracking spell joins the minimap's list: read it again.
function Auras.ForgetTracking() minimapTracking = nil end

-- True for a tracking buff. source is always a plain name here.
local function IsTracking(source)
	return TRACKING()[source] or MinimapTracking()[source] or false
end
ns.IsTrackingBuff = IsTracking

-- The name of the form you are in now (a druid form, Stealth, Ghost Wolf,
-- Shadowform, a stance), or nil. A form has a form ID; a paladin aura on
-- the stance bar has none. Every read is in a pcall and must be plain.
local function ReadFormName()
	if not (GetShapeshiftFormID and GetShapeshiftForm and GetShapeshiftFormInfo) then return nil end
	local okID, formID = pcall(GetShapeshiftFormID)
	if not (okID and Plain(formID)) then return nil end
	local okIndex, index = pcall(GetShapeshiftForm)
	index = okIndex and Plain(index)
	if type(index) ~= "number" or index < 1 then return nil end
	local okInfo, _, _, _, spellID = pcall(GetShapeshiftFormInfo, index)
	spellID = okInfo and Plain(spellID)
	if not spellID then return nil end
	-- In a pcall: a pass reads the form (inPass); a throw here must not
	-- stop the pass before it ends (TICK-0197).
	local okName, name = pcall(C_Spell.GetSpellName, spellID)
	return okName and Plain(name) or nil
end

-- Read once for each ns.UpdateBuffMissing: it checks every learned buff.
local passForm, passFormRead = nil, false
local function FormName()
	if not inPass then return ReadFormName() end
	if not passFormRead then passForm, passFormRead = ReadFormName(), true end
	return passForm
end
Auras.FormName = FormName

-- One pass over your buffs (ns.UpdateBuffMissing) reads the form and the
-- minimap's tracking once.
function Auras.StartPass()
	passTracking, inPass = nil, true
	passForm, passFormRead = nil, false
end
function Auras.EndPass() passTracking, inPass = nil, false end

local function SummonsMount(id)
	if type(id) ~= "number" then return false end
	local ok, mountID = pcall(C_MountJournal.GetMountFromSpell, id)
	return ok and Plain(mountID) ~= nil
end

-- True when the spell summons a mount. spellID is the ID you have (the
-- grid's or the aura's): a mount from the journal is not in your spellbook,
-- so a lookup by name can fail. The name is the fallback.
local function IsMount(source, spellID)
	if not (C_MountJournal and C_MountJournal.GetMountFromSpell) then return false end
	if spellID and SummonsMount(spellID) then return true end
	local id = ns.SpellID(source)
	return id ~= nil and SummonsMount(id)
end

-- True for a state you leave on purpose. source is always a plain name.
local function IsState(source, spellID)
	return STATES()[source] or source == FormName() or IsMount(source, spellID) or false
end
ns.IsStateBuff = IsState

-- A learned buff that is tracking, a state or one job (TICK-0056, TICK-0062,
-- TICK-0064) is never one to keep up: drop it. Learn never adds one, so
-- this changes your saved settings only if one of those lists grew.
local function DropNotToKeep(learned)
	for source in pairs(learned) do
		if ONE_JOB()[source] or IsTracking(source) or IsState(source) then
			learned[source] = nil
		end
	end
end
Auras.DropNotToKeep = DropNotToKeep

-- spellID: the spell ID you have for it, the grid's or the aura's (see IsMount).
local function Learn(source, data, spellID)
	if ONE_JOB()[source] or IsTracking(source) or IsState(source, spellID) then return end
	local ok, duration = pcall(function() return data.duration end)
	duration = ok and Plain(duration) or nil
	if type(duration) == "number" and (duration == 0 or duration >= LONG_BUFF) then
		local mine = ns.ClassDB()
		mine.buffSpells = mine.buffSpells or {}
		mine.buffSpells[source] = duration
	end
end
Auras.Learn = Learn

-- Every timed buff on you that you cast, with a spell you know. Food,
-- potions and other people's buffs are not yours to cast, so they never
-- count. Buffs with no end (forms, stealth, mounts) come only from the grid,
-- or Cat Form would ask to be kept up.
local function LearnFromYourBuffs()
	if not C_UnitAuras.GetAuraDataByIndex then return end
	for i = 1, 40 do
		local ok, data = pcall(C_UnitAuras.GetAuraDataByIndex, "player", i, "HELPFUL|PLAYER")
		if not ok or data == nil then return end
		local okRead, name, spellID = pcall(function() return data.name, data.spellId end)
		name, spellID = okRead and Plain(name), okRead and Plain(spellID)
		local okDur, duration = pcall(function() return data.duration end)
		duration = okDur and Plain(duration) or nil
		if name and spellID and duration and duration >= LONG_BUFF
				and IsPlayerSpell and IsPlayerSpell(spellID) then
			Learn(name, data, spellID)
		end
	end
end
Auras.LearnFromYourBuffs = LearnFromYourBuffs

-- What HUDini last saw of each buff: seen[source] = { on = bool, ends = t }.
local seen = {}
Auras.seen = seen

-- An aura's end time, or nil for one with no end (or one the game hides).
local function EndOf(data)
	local ok, t = pcall(function() return data.expirationTime end)
	t = ok and Plain(t) or nil
	if t and t > 0 then return t end
	return nil
end
Auras.EndOf = EndOf

local function Remember(source, data)
	seen[source] = { on = data ~= nil, ends = data and EndOf(data) or nil }
end
Auras.Remember = Remember

-- The last answer, aged: a buff past its end time is off. nil if never seen.
local function Recall(source)
	local s = seen[source]
	if not s then return nil end
	if s.on and s.ends and GetTime() >= s.ends - 0.5 then return false end
	return s.on
end
Auras.Recall = Recall
