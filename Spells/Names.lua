--[[--------------------------------------------------------------------------
	HUDini - Spell names and class profiles

	What differs between classes is data, not logic. Each file under Classes/
	registers one profile: the spells that play a role for that class, by
	their enUS name. A name covers every rank of a spell. On a client in
	another language each name becomes the client's own, from a spell ID
	(TICK-0024): the class file's ids, else SPELL_IDS below. Any rank's ID
	gives the name.

		ns.RegisterClass("MAGE", {
			interrupt = "Counterspell",                -- the kick outline's spell, or
			--          { "Pummel", "Shield Bash" }: the first you can cast now
			dispel    = { Curse = "Remove Lesser Curse" }, -- one spell per debuff type
			purge     = "Purge",                       -- takes any magic buff, or
			--          { spell = "Spellsteal", stealable = true } for stealable only, or
			--          { spell = "Tranquilizing Shot", enrage = true } for an Enrage only
			keepUp    = { "Ice Barrier" },             -- icon by your health when none is up in a fight
			notInFight = { "Aspect of the Cheetah" },  -- in a fight, while one is on, the
			--          icon of your last keep-up buff not in this list (TICK-0196).
			--          Each name is also a keep-up name. Only with the keep-up alert on
			shield    = { "Ice Barrier", "Mana Shield" }, -- an icon by your health when
			--          none is up in a fight, its own row and watch apart from keepUp:
			--          the first you know gives the icon (TICK-0260). Not a pick
			resource  = { aura = "Name", max = 5 },    -- buff stacks, or
			--          { power = "ComboPoints", onlyWith = "ENERGY" }, or
			--          { { aura = "A", max = 5 }, { aura = "B", max = 3 } }:
			--          the first buff on you, or nil. A buff counts only while
			--          it is on you or you know its spell (TICK-0199). An entry
			--          may add prefer = true: in a list it wins while its buff
			--          is on you or yours to get (a talent rank), before the
			--          first on you; and filter = "HARMFUL": it counts a debuff's
			--          stacks on you, not a buff's (TICK-0238)
			auraMap   = { ["Spell"] = { "Buff" } },    -- extra buff names per icon
			weaponBuff = { "Rockbiter Weapon" },       -- know one, and each weapon needs one
			powers    = { "MANA" },                    -- every power the class can show
			readyAlert = { "Evocation" },              -- offered for a cooldown ready alert, off
			--          until you turn it on (TICK-0157)
			readyAlertOn = { "Evocation" },            -- these ready alerts start on (the bell)
			--          until you save a choice; any spell the page offers (D-047)
			keepUpSoundOn = true,                      -- the buff-missing sound starts on, with
			--          the default sound, until you save a choice (D-047)
			trackBuff = { "Arcane Intellect" },        -- tracked buffs from the start, as if
			--          HUDini had seen each on you; each once, when you know it (TICK-0204)
			debuffs   = { "Serpent Sting" },           -- your debuffs on the target: each gets a
			--          missing glow, a timer bar and a sound, all off until you turn
			--          them on (TICK-0218, Timers/DebuffWatch.lua)
			execute   = { "Execute" },                 -- spells usable only on a low-health
			--          target: a usable glow (on) and a sound (off) each (TICK-0280, Alerts/)
			notPull   = { "Tame Beast" },              -- harmful spells with a reach that start no
			--          fight: never offered as the pull spell (TICK-0282, Alerts/)
			formQuiet = { "Travel Form" },             -- forms that cannot cast a buff: while
			--          you are in one, no buff-missing icon, red edge or sound (TICK-0197).
			--          Limit: in a fight started out of these forms, the game's own
			--          sound stays on the buff, so it can still sound in one
			formQuietSound = { "Bear Form" },          -- forms that keep the buff-missing
			--          icon, with no sound in a fight (TICK-0197). Limit: a form you
			--          change to in a fight still gets the game's sound if a fight
			--          started out of these forms
			tankBuff  = { buff = "Righteous Fury", with = { "Seal of Fury" } }, -- in a
			--          fight, an icon by your health when buff is off while one of with
			--          is on: the tell that you tank (TICK-0208). Starts on; a "Your
			--          class" row turns it off
			missingItem = {                            -- an icon by your health bar, out of a
				--     fight, when your bags hold none of the row's items (TICK-0182):
				{ key = "manaGem", make = "Conjure Mana Gem", items = { 5514 }, on = true },
				--     key: the saved choice's name, never renamed. make: the spell that
				--     makes it; it can wake the HUD. Or needs = { "Reincarnation" }: the
				--     spells that use it; it never wakes the HUD. items: item IDs, any
				--     one counts. on: starts on until you save a choice. An optional
				--     buff = "Soulstone Resurrection": that buff on you counts as one.
				--     An optional few = 3: under 3 (all items added) shows the icon,
				--     with the count on it (TICK-0207); only none wakes the HUD.
			},
			pet       = { revive = "Revive Pet", call = { "Call Pet" }, feed = "Feed Pet" }, -- an
			--          icon by your health bar when your pet needs you (TICK-0192): out of a
			--          fight, revive for a dead pet and feed for an unhappy one; call for
			--          none out: the one you cast last, else the first you know. An optional
			--          sacrifice = { "Burning Wish" }: a buff on you that means no pet is
			--          your choice. An optional buffs = { "Soul Link" }: learned buffs that
			--          count as missing only while a live pet is out (Auras/). Starts
			--          on; a "Your class" row turns it off
			barLooks  = { resource = { gradient = "darker" } }, -- default looks of the
			--          class's bars (TICK-0224, BarLooks.lua): the class resource bar, and
			--          timer = { ["Evocation"] = { texture = "flat" } } for a cooldown's
			--          timer bar. Each look has any of texture ("same", a Bar texture key,
			--          or an Interface\ path), gradient ("off", "darker", "lighter",
			--          "color") and color ({ r, g, b }: the To a color end). Left out:
			--          Same as Bar texture, Off (today's look)
			ids       = { ["Counterspell"] = 2139 },   -- enUS name -> a spell ID, any rank
		})

	Your own choices (the "Your class" page, or slash commands) live per
	class in HUDiniDB.classes, and win over the class file. So does the grid position: each class keeps its
	own spot.

	To add a class: copy Classes/Mage.lua to Classes/<Class>.lua, change the
	token and the spell names, and list the file in HUDini.toc. Leave out any
	key the class has no spell for; its option then hides itself.
----------------------------------------------------------------------------]]

local ADDON, ns = ...

local Class = ns.Class or {}
ns.Class = Class

local profiles = {}
Class.profiles = profiles

function ns.RegisterClass(token, profile)
	profiles[token] = profile
end

--------------------------------------------------------------------------------
-- Names in the client's language (TICK-0024)
--
-- Data names a spell in enUS, and logic matches buffs by name: a name covers
-- every rank. On an enUS or enGB client that is all. On any other client a
-- name becomes the game's own name for the spell's ID (C_Spell.GetSpellName):
-- the class file's ids, else SPELL_IDS. A name with no ID, or an ID the
-- client has no name for, stays in enUS, as before.
--
-- The IDs are Classic Era ones, not yet proven on Forever: /hud debug ids
-- checks each one on an English client and finds the ID for a wrong one.
--------------------------------------------------------------------------------

-- enUS name -> spell ID, for the names every class shares (Auras/'s
-- lists, and the pairs and blessings below).
-- locale: skip the game's spell names
local SPELL_IDS = {
	-- Tracking
	["Find Fish"] = 43308, ["Find Herbs"] = 2383, ["Find Minerals"] = 2580,
	["Find Treasure"] = 2481, ["Sense Demons"] = 5500, ["Sense Undead"] = 5502,
	["Track Beasts"] = 1494, ["Track Demons"] = 19878, ["Track Dragonkin"] = 19879,
	["Track Elementals"] = 19880, ["Track Giants"] = 19882, ["Track Hidden"] = 19885,
	["Track Humanoids"] = 19883, ["Track Undead"] = 19884,
	-- States
	["Stealth"] = 1784, ["Prowl"] = 5215, ["Shadowmeld"] = 20580, ["Feign Death"] = 5384,
	["Bear Form"] = 5487, ["Dire Bear Form"] = 9634, ["Cat Form"] = 768,
	["Travel Form"] = 783, ["Aquatic Form"] = 1066, ["Moonkin Form"] = 24858,
	["Tree of Life"] = 33891, ["Flight Form"] = 33943, ["Swift Flight Form"] = 40120,
	["Ghost Wolf"] = 2645, ["Shadowform"] = 15473,
	["Battle Stance"] = 2457, ["Defensive Stance"] = 71, ["Berserker Stance"] = 2458,
	["Summon Warhorse"] = 13819, ["Summon Charger"] = 23214,
	["Summon Felsteed"] = 5784, ["Summon Dreadsteed"] = 23161,
	-- Long buffs for one job
	["Unending Breath"] = 5697, ["Water Walking"] = 546, ["Water Breathing"] = 131,
	["Detect Lesser Invisibility"] = 132, ["Detect Invisibility"] = 2970,
	["Detect Greater Invisibility"] = 11743, ["Righteous Fury"] = 25780,
	["Fear Ward"] = 6346, ["Shadow Protection"] = 976, ["Prayer of Shadow Protection"] = 27683,
	-- Pairs
	["Arcane Intellect"] = 1459, ["Arcane Brilliance"] = 23028,
	["Power Word: Fortitude"] = 1243, ["Prayer of Fortitude"] = 21562,
	["Divine Spirit"] = 14752, ["Prayer of Spirit"] = 27681,
	["Mark of the Wild"] = 1126, ["Gift of the Wild"] = 21849,
	["Blessing of Kings"] = 20217, ["Greater Blessing of Kings"] = 25898,
	["Blessing of Might"] = 19740, ["Greater Blessing of Might"] = 25782,
	["Blessing of Wisdom"] = 19742, ["Greater Blessing of Wisdom"] = 25894,
	["Blessing of Freedom"] = 1044, ["Blessing of Protection"] = 1022,
	["Blessing of Sacrifice"] = 6940,
	-- Food and drink
	["Food"] = 433, ["Drink"] = 430, ["Refreshment"] = 44166, ["Well Fed"] = 19705,
	-- Racial abilities (RACIALS below)
	["Stoneform"] = 20594,
}
-- locale: end
ns.SPELL_IDS = SPELL_IDS

-- An enUS or enGB client: the data's names are its names.
local function EnglishClient()
	local locale = GetLocale and GetLocale()
	return locale == nil or locale == "enUS" or locale == "enGB"
end
ns.EnglishClient = EnglishClient

-- spell ID -> the client's name, or false when the client has no name for
-- it (an ID Forever does not have). A miss is kept, so the aura updates do
-- not ask again each time; ForgetMisses asks again after SPELLS_CHANGED or
-- a loading screen. stale: a miss is kept, or a secret or an error gave
-- the enUS name to a list that was kept (an icon's buff names).
local clientName = {}
local stale = false

-- What is made from the names, kept until a miss is forgotten: the class
-- file values (token .. key), the shared aura map, and each NameSet (gen).
local localized = {}
-- Class.sharedAuraMap: BuffPairs.lua sets it.
local gen = 0

local function ForgetMisses()
	if not stale then return end
	for id, got in pairs(clientName) do
		if got == false then clientName[id] = nil end
	end
	stale = false
	localized, Class.sharedAuraMap, gen = {}, nil, gen + 1
	-- The icons keep their buff names: build them again.
	ns.Fire("SPELL_NAMES")
end

local namesWatch = CreateFrame("Frame")
namesWatch:RegisterEvent("SPELLS_CHANGED")
namesWatch:RegisterEvent("PLAYER_ENTERING_WORLD")
namesWatch:SetScript("OnEvent", ForgetMisses)

-- The client's name for an enUS name, and true when that is final (no ID,
-- a name, or no name). A secret or an error is not final: it is asked
-- again at the next call. ids is a class file's own table, or nil.
local function LocalName(name, ids)
	if type(name) ~= "string" or EnglishClient() then return name, true end
	local id = (ids and ids[name]) or SPELL_IDS[name]
	if not id then return name, true end
	local known = clientName[id]
	if known then return known, true end
	if known == false then return name, true end
	local ok, got = false, nil
	if C_Spell and C_Spell.GetSpellName then ok, got = pcall(C_Spell.GetSpellName, id) end
	if not ok or ns.IsSecret(got) then
		stale = true
		return name, false
	end
	if type(got) ~= "string" or got == "" then
		clientName[id], stale = false, true
		return name, true
	end
	clientName[id] = got
	return got, true
end

-- Every string in a class file value, keys too, as the client names it.
-- A string with no ID (a power token, a debuff type) stays as it is.
local function Localize(v, ids)
	if type(v) == "string" then return LocalName(v, ids) end
	if type(v) ~= "table" then return v, true end
	local out, final = {}, true
	for k, x in pairs(v) do
		local k2, okK = Localize(k, ids)
		local x2, okX = Localize(x, ids)
		out[k2] = x2
		final = final and okK and okX
	end
	return out, final
end
Class.Localize = Localize

-- The client's name for a shared enUS name (SPELL_IDS), or the name.
function ns.LocalSpellName(name)
	return (LocalName(name))
end

-- A set for a list of enUS names: each name, and the client's own name for
-- it. Call the result to get the set; it is kept once every name is final,
-- until a miss is forgotten.
function ns.NameSet(names)
	local set, setGen
	return function()
		if set and setGen == gen then return set end
		local out, final = {}, true
		for _, name in ipairs(names) do
			local here, ok = LocalName(name)
			out[name], out[here] = true, true
			final = final and ok
		end
		if final then set, setGen = out, gen end
		return out
	end
end

-- The class file's value for the class you are playing, or nil. Its spell
-- names are the client's (LocalName). On an English client it is the class
-- file's own table.
function ns.ClassDefault(key)
	local token = ns.ClassToken()
	local profile = profiles[token]
	local v = profile and profile[key]
	if v == nil or key == "ids" or EnglishClient() then return v end
	local slot = tostring(token) .. "." .. key
	if localized[slot] then return localized[slot] end
	local out, final = Localize(v, profile.ids)
	if final then localized[slot] = out end
	return out
end

-- Every class file, for /hud debug ids: token -> profile.
function ns.ClassProfiles()
	return profiles
end

-- The class file's dispels, with yours laid over them one type at a time
-- (TICK-0069): a type you set replaces only that type, and false removes it.
-- So a Curse spell of yours keeps the class file's Poison.
local function MergeDispel(default, saved)
	if type(saved) ~= "table" then return default end
	local out = {}
	if type(default) == "table" then
		for dispelType, spell in pairs(default) do out[dispelType] = spell end
	end
	for dispelType, spell in pairs(saved) do
		if spell == false then out[dispelType] = nil else out[dispelType] = spell end
	end
	return out
end

-- A spell's name in lower case, for a match by name. A saved ID counts by
-- its name. A secret name, or no name, gives nil.
local function NameKey(v)
	if type(v) == "number" and C_Spell and C_Spell.GetSpellName then
		local ok, name = pcall(C_Spell.GetSpellName, v)
		v = ok and name or nil
	end
	if ns.IsSecret(v) or type(v) ~= "string" then return nil end
	return v:lower()
end

-- One value for the class you are playing: your override, else the class
-- file's, else nil. false is your "None": no spell (or no resource).
function ns.ClassValue(key)
	local saved = HUDiniDB and ns.ClassDB()[key]
	local default = ns.ClassDefault(key)
	if key == "dispel" then return MergeDispel(default, saved) end
	if saved == nil then return default end
	-- Picking the class file's own purge keeps "stealable only" (Spellsteal).
	-- Any other purge takes any magic buff.
	if key == "purge" and type(default) == "table" and saved then
		local name = NameKey(saved)
		if name and name == NameKey(default.spell) then return default end
	end
	return saved
end

--------------------------------------------------------------------------------
-- Spells by name
--------------------------------------------------------------------------------

-- A spell name, or an ID typed in by hand, to the ID of the rank you know.
function ns.SpellID(spell)
	if type(spell) == "number" then return spell end
	if type(spell) ~= "string" or spell == "" then return nil end
	local info = C_Spell.GetSpellInfo(spell)
	return info and ns.Plain(info.spellID) or nil
end

-- For chat: "Counterspell" or "2139 (Counterspell)". nil and false (your
-- "None") are "none".
function ns.SpellLabel(spell)
	if spell == nil or spell == false then return "none" end
	if type(spell) == "number" then
		return spell .. " (" .. (C_Spell.GetSpellName(spell) or "unknown") .. ")"
	end
	return tostring(spell)
end
