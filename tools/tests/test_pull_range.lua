-- The pull spell's range sounds (TICK-0264, D-055). On the Your class page
-- you pick a pull spell (a known spell you cast on an enemy from range);
-- out of a fight, with a living attackable target, one sound plays as the
-- target comes into its range and another as it goes out. What the player
-- hears needs DK's play.
-- TICK-0282: a spell with a dead zone close in (a Hunter's shots) is in
-- the list; a melee strike (its tooltip says Melee Range, or a reach of 0
-- and no tooltip) and the class file's notPull names are not.

-- A book flag the game hides: a stand-in a guard must catch (a table is
-- neither true nor false, so with the guard taken out the entry is listed).
local HIDDEN_FLAG = {}

-- The game's own tooltip text for a melee strike's range (_G.MELEE_RANGE).
local MELEE = "Melee Range"

-- The book, in lines. Each spell: what the game says of it. reach and near
-- are maxRange and minRange (never nil in the game). hasRange: what
-- SpellHasRange says, for a reach of 0 or a hidden one. tip: its tooltip's
-- lines, each { left, right }; left out, one line with its name.
local LINES = {
	{ items = {
		{ id = 133,  name = "Fireball",         harmful = true,  reach = 35 },
		{ id = 116,  name = "Frostbolt",        harmful = true,  reach = 30 },
		{ id = 1449, name = "Arcane Explosion", harmful = true,  reach = 0, hasRange = false },
		{ id = 1459, name = "Arcane Intellect", harmful = false, reach = 30 },
		{ id = 2136, name = "Fire Blast",       harmful = true,  reach = 0, hasRange = true,
			tip = { { "Fire Blast", "Rank 1" }, { "40 Mana", "20 yd range" }, { "Instant cast", "8 sec cooldown" } } },
		{ id = 5143, name = "Arcane Missiles",  harmful = true,  reach = 4 },
		{ id = 7300, name = "Frost Armor",      harmful = false, reach = 0 },
		{ id = 9999, name = "Ice Shards",       harmful = true,  reach = 31, passive = true },
		{ id = 120,  name = "Cone of Cold",     harmful = true,  reach = 32, offSpec = true },
		{ id = 122,  name = "Frost Nova",       harmful = true,  reach = 33, passive = HIDDEN_FLAG },
		{ id = 3044, name = "Dead Zone Shot",   harmful = true,  reach = 36, near = 8 },
		{ id = 8400, name = "Fireball",         harmful = true,  reach = 35 }, -- a second rank
	} },
	{ shouldHide = true, items = { { id = 5019, name = "Hidden Bolt", harmful = true, reach = 30 } } },
	{ isGuild = true, items = { { id = 5020, name = "Guild Bolt", harmful = true, reach = 30 } } },
}

-- A level 20 Hunter's book (TICK-0282, DK's list on Gunnar). The shots
-- have an 8 yard dead zone; on the retail engine a melee strike gives a
-- reach of 0 and "has a range", and its tooltip says Melee Range: on the
-- right of its cost line (Raptor Strike), or on the left with no cost (as
-- Wing Clip is drawn here). Tame Beast is harmful with a 30 yard reach.
local HUNTER_LINES = {
	{ items = {
		{ id = 75,    name = "Auto Shot",          harmful = true,  reach = 35, near = 8 },
		{ id = 3044,  name = "Arcane Shot",        harmful = true,  reach = 35, near = 8 },
		{ id = 5116,  name = "Concussive Shot",    harmful = true,  reach = 35, near = 8 },
		{ id = 1130,  name = "Hunter's Mark",      harmful = true,  reach = 100 },
		{ id = 2973,  name = "Raptor Strike",      harmful = true,  reach = 0, hasRange = true,
			tip = { { "Raptor Strike", "Rank 1" }, { "15 Mana", MELEE }, { "Next melee", "6 sec cooldown" } } },
		{ id = 2974,  name = "Wing Clip",          harmful = true,  reach = 0, hasRange = true,
			tip = { { "Wing Clip", "Rank 1" }, { MELEE } } },
		{ id = 1515,  name = "Tame Beast",         harmful = true,  reach = 30 },
		{ id = 13165, name = "Aspect of the Hawk", harmful = false, reach = 0 },
	} },
}

-- Each book entry once, by its book slot; and each by ID and by name.
local function Book(lines)
	local book, by = {}, {}
	for _, line in ipairs(lines) do
		line.offset = #book
		for _, e in ipairs(line.items) do
			book[#book + 1] = e
			by[e.id] = by[e.id] or e
			by[e.name] = by[e.name] or e
		end
	end
	return book, by
end

-- A Mage who knows the book, out of a fight, no target; or the class
-- before() sets, with the book lines given. w.range: what IsSpellInRange
-- says for the target; w.asked: the spell ID it was asked for.
-- w.attackable, w.dead: the target. w.playerDead, w.taxi: you. w.played:
-- each sound played, by its key. w.secret: the values the game hides (the
-- harness recipe). w.tip[id]: a spell's tooltip lines in place of the
-- book's.
local function World(before, lines)
	lines = lines or LINES
	local BOOK, BY = Book(lines)
	local w = H.world()
	local env = w.env
	w.class, w.className = "MAGE", "Mage"
	w.range, w.attackable, w.dead = false, true, false
	w.playerDead, w.taxi = false, false
	w.secret = { [HIDDEN_FLAG] = true }
	env.issecretvalue = function(v) return v ~= nil and w.secret[v] == true end
	w.known = {}
	for _, e in ipairs(BOOK) do w.known[e.id] = true end
	env.IsPlayerSpell = function(id) return w.known[id] == true end
	env.C_SpellBook = {
		GetNumSpellBookSkillLines = function() return #lines end,
		GetSpellBookSkillLineInfo = function(l)
			local line = lines[l]
			return { name = "Line " .. l, itemIndexOffset = line.offset, numSpellBookItems = #line.items,
				isGuild = line.isGuild or false, shouldHide = line.shouldHide or false }
		end,
		GetSpellBookItemInfo = function(i, bank)
			if bank ~= 0 then return nil end
			local e = BOOK[i]
			if not e then return nil end
			return { name = e.name, spellID = e.id, actionID = e.id, isPassive = e.passive or false,
				isOffSpec = e.offSpec or false, itemType = 1 }
		end,
	}
	-- By ID or name, as the game: a name gives the first rank in the book.
	env.C_Spell.GetSpellInfo = function(spell)
		local e = BY[spell]
		if e then return { spellID = e.id, name = e.name, maxRange = e.reach, minRange = e.near or 0 } end
	end
	env.C_Spell.GetSpellName = function(id)
		local e = BY[id]
		return e and e.name
	end
	env.C_Spell.IsSpellHarmful = function(id)
		local e = BY[id]
		return e and e.harmful or false
	end
	env.C_Spell.SpellHasRange = function(id)
		local e = BY[id]
		return e and e.hasRange or false
	end
	-- The spell's tooltip, as the 12.x engine gives it: { lines = { {
	-- leftText, rightText }, ... } }.
	env.MELEE_RANGE = MELEE
	w.tip = {}
	env.C_TooltipInfo = { GetSpellByID = function(id)
		local e = BY[id]
		if not e then return nil end
		local rows = {}
		for _, l in ipairs(w.tip[id] or e.tip or { { e.name } }) do
			rows[#rows + 1] = type(l) == "table" and { leftText = l[1], rightText = l[2] } or l
		end
		return { lines = rows }
	end }
	env.C_Spell.IsSpellInRange = function(id, unit)
		w.asked = id
		if unit ~= "target" then return nil end
		return w.range
	end
	env.UnitCanAttack = function(_, unit) return unit == "target" and w.attackable end
	env.UnitIsDeadOrGhost = function(unit)
		if unit == "player" then return w.playerDead end
		return unit == "target" and w.dead or false
	end
	env.UnitOnTaxi = function(unit) return unit == "player" and w.taxi end
	if before then before(w) end
	local ns = w:loadAddon()
	ns.HUDini.spells = {}
	w.played = {}
	ns.PlaySoundChoice = function(saved, default)
		local c = ns.SoundChoice(saved, default)
		w.played[#w.played + 1] = c and c.key or "?"
		return c and c.key
	end
	return w, ns
end

-- The sounds played since the last call, joined.
local function Heard(w)
	local out = table.concat(w.played, ",")
	w.played = {}
	return out
end

-- The tickers still running.
local function Running(w)
	local n = 0
	for _, t in ipairs(w.tickers) do
		if not t.cancelled then n = n + 1 end
	end
	return n
end

-- Two ticks: a new answer counts only when two ticks in a row give it.
local function Settle(w)
	w:runTickers()
	w:runTickers()
end

-- Frostbolt picked, both sounds on: the in range sound voiceInRange, the
-- out of range sound voiceOutOfRange (DK's voices, the defaults).
local function Ready(_, ns)
	ns.SetPullSpell("Frostbolt")
	ns.SetClassAlertSound("soundPullIn", true)
	ns.SetClassAlertSound("soundPullOut", true)
end

-- A new target, its first answer taken.
local function Target(w, range)
	w.hasTarget, w.range = true, range
	w:fire("PLAYER_TARGET_CHANGED")
end

--------------------------------------------------------------------------------
-- The saved values
--------------------------------------------------------------------------------

H.test("the pull spell starts as None and both sounds Off; a pick is saved by name for the class", function()
	local w, ns = World()
	H.eq(ns.GetPullSpell(), nil, "None at the start")
	H.eq(ns.GetClassAlertSound("soundPullIn"), false, "the in range sound: Off")
	H.eq(ns.GetClassAlertSound("soundPullOut"), false, "the out of range sound: Off")
	H.eq(ns.SoundChoice(true, ns.PULL_SOUNDS[1].sound).key, "voiceInRange", "in range turns on as voiceInRange")
	H.eq(ns.SoundChoice(true, ns.PULL_SOUNDS[2].sound).key, "voiceOutOfRange", "out of range: another sound")
	H.eq(ns.SetPullSpell("Frostbolt"), true, "Frostbolt")
	H.eq(w.env.HUDiniDB.classes.MAGE.pullSpell, "Frostbolt", "saved for the Mage, by name")
	local id, name = ns.GetPullSpell()
	H.eq(id, 116, "the ID of the rank you know")
	H.eq(name, "Frostbolt")
	H.eq(ns.SetPullSpell("Frostbolt"), false, "the same pick changes nothing")
	H.eq(ns.SetPullSpell(116), false, "an ID is not a name")
	H.eq(ns.SetPullSpell(""), true, "\"\" is None")
	H.eq(w.env.HUDiniDB.classes.MAGE.pullSpell, nil, "None saves nothing")
	for _, a in ipairs(ns.CLASS_ALERT_SOUNDS) do
		H.ok(a.setting ~= "soundPullIn" and a.setting ~= "soundPullOut",
			"beside the class alert list, not in it: the Sound alerts loop makes no row")
	end
end)

H.test("DK's two pull voices: in the sound list, 4 files each, all public, and the defaults", function()
	local _, ns = World()
	H.eq(ns.TEXT[0]["sound.voiceInRange"], "Voice: In range")
	H.eq(ns.TEXT[0]["sound.voiceOutOfRange"], "Voice: Out of range")
	local at = {}
	for i, key in ipairs(ns.SoundKeys()) do at[key] = i end
	H.eq(at.voiceInRange, at.voiceHealth + 1, "In range after Health")
	H.eq(at.voiceKick, at.voiceInRange + 1, "and before Kick")
	H.eq(at.voiceOutOfRange, at.voiceMana + 1, "Out of range after Mana")
	H.eq(at.voiceParried, at.voiceOutOfRange + 1, "and before Parried")
	H.eq(ns.PULL_SOUNDS[1].sound, "voiceInRange", "the in range sound turns on as Voice: In range")
	H.eq(ns.PULL_SOUNDS[2].sound, "voiceOutOfRange", "the out of range sound as Voice: Out of range")
	local dir = "Interface\\AddOns\\HUDini\\Media\\Sounds\\"
	H.eq(ns.SoundFile({ key = "voiceInRange", volume = 100 }), dir .. "InRange.ogg")
	H.eq(ns.SoundFile({ key = "voiceOutOfRange", volume = 25 }), dir .. "OutOfRange_25.ogg")
	-- The list is private, so the public copy has none: check it only here.
	local f = io.open("tools/public-files.txt", "r")
	local listed
	if f then
		listed = {}
		for line in f:lines() do listed[line:gsub("\r$", "")] = true end
		f:close()
	end
	for _, name in ipairs({ "InRange", "OutOfRange" }) do
		for _, tail in ipairs({ "", "_25", "_50", "_75" }) do
			local path = ("Media/Sounds/%s%s.ogg"):format(name, tail)
			local ogg = io.open(path, "rb")
			H.ok(ogg ~= nil, path .. " is there")
			if ogg then
				H.eq(ogg:read(4), "OggS", path .. " is an Ogg file")
				ogg:close()
			end
			if listed then H.ok(listed[path], path .. " is public") end
		end
	end
end)

H.test("a spell ID saved by the first build reads as its name", function()
	local w, ns = World()
	w.env.HUDiniDB.classes.MAGE = { pullSpell = 116 }
	local id, name = ns.GetPullSpell()
	H.eq(id, 116)
	H.eq(name, "Frostbolt")
end)

H.test("a spell you no longer know counts as None", function()
	local w, ns = World()
	Ready(w, ns)
	w.known[116] = nil
	H.eq(ns.GetPullSpell(), nil, "None")
	H.eq(w.env.HUDiniDB.classes.MAGE.pullSpell, "Frostbolt", "the pick stays saved for a respec back")
	Target(w, false)
	w.range = true
	Settle(w)
	H.eq(Heard(w), "", "no sound")
end)

--------------------------------------------------------------------------------
-- The spell list
--------------------------------------------------------------------------------

-- The pull spell list, joined: "Name,Name", or "Name=ID,..." with ids.
local function Choices(ns, ids)
	local names = {}
	for _, s in ipairs(ns.PullSpellChoices()) do names[#names + 1] = ids and (s.name .. "=" .. s.id) or s.name end
	return table.concat(names, ",")
end

-- True when the pull spell list holds this name.
local function Listed(ns, name)
	for _, s in ipairs(ns.PullSpellChoices()) do
		if s.name == name then return true end
	end
	return false
end

-- A Hunter who knows HUNTER_LINES.
local function HunterWorld(before)
	return World(function(w)
		w.class, w.className = "HUNTER", "Hunter"
		if before then before(w) end
	end, HUNTER_LINES)
end

H.test("the list holds only known spells you cast on an enemy from range, A to Z, each name once", function()
	local _, ns = World()
	-- Out: Arcane Explosion (reach 0, no range), Arcane Intellect and Frost
	-- Armor (not harmful), Arcane Missiles (a melee reach), Ice Shards
	-- (passive), Cone of Cold (off spec), Frost Nova (passive hidden), the
	-- second Fireball (once by name), Hidden Bolt (a hidden line), Guild
	-- Bolt (the guild line). In since TICK-0282: Dead Zone Shot (a dead
	-- zone close in).
	H.eq(Choices(ns, true), "Dead Zone Shot=3044,Fire Blast=2136,Fireball=133,Frostbolt=116",
		"Fire Blast's reach is 0: it has a range, and its tooltip is no melee strike's")
end)

H.test("the list leaves out an entry the game hides, and an empty book gives an empty list", function()
	local w, ns = World()
	H.eq(#ns.PullSpellChoices(), 4, "plain: four")
	w.secret[116] = true
	H.eq(Choices(ns), "Dead Zone Shot,Fire Blast,Fireball", "a secret ID: left out")
	w.secret[116] = nil
	w.secret[30] = true
	H.eq(Choices(ns), "Dead Zone Shot,Fire Blast,Fireball", "Frostbolt's reach hidden, and no range: left out")
	w.secret[30] = nil
	w.env.C_SpellBook = nil
	H.eq(#ns.PullSpellChoices(), 0, "no book API: nothing")
end)

H.test("a Hunter's list: the shots and Hunter's Mark, no melee strike, no Tame Beast (TICK-0282)", function()
	local _, ns = HunterWorld()
	H.eq(Choices(ns, true), "Arcane Shot=3044,Auto Shot=75,Concussive Shot=5116,Hunter's Mark=1130")
end)

H.test("a spell with a dead zone close in (minRange 8, maxRange 35) is in the list", function()
	local _, ns = HunterWorld()
	for _, name in ipairs({ "Arcane Shot", "Auto Shot", "Concussive Shot" }) do
		H.ok(Listed(ns, name), name .. " is in the list")
	end
end)

H.test("a melee strike is not in the list: its tooltip says Melee Range, on either side", function()
	local w, ns = HunterWorld()
	H.eq(Listed(ns, "Raptor Strike"), false, "Melee Range on the right of the cost line")
	H.eq(Listed(ns, "Wing Clip"), false, "Melee Range on the left")
	-- The tooltip is the tell: with lines that are no melee strike's, a
	-- reach of 0 falls back to "has a range", as before.
	w.tip[2973] = { { "Raptor Strike", "Rank 1" }, { "15 Mana", "5 yd range" } }
	w.tip[2974] = { { "Wing Clip" } }
	H.eq(Listed(ns, "Raptor Strike"), true, "Raptor Strike, no Melee Range line: in")
	H.eq(Listed(ns, "Wing Clip"), true, "Wing Clip, no Melee Range line: in")
	-- A melee line leaves out a spell with any reach.
	w.tip[1130] = { { "Hunter's Mark" }, { "15 Mana", MELEE } }
	H.eq(Listed(ns, "Hunter's Mark"), false, "a reach of 100 with Melee Range: out")
end)

H.test("a reach of 0 counts as melee when the game shows no tooltip: no API, no lines, an error, no Melee Range text", function()
	local w, ns = World()
	H.eq(Listed(ns, "Fire Blast"), true, "with its tooltip, Fire Blast is in")
	local api = w.env.C_TooltipInfo
	local function Check(what)
		H.eq(Listed(ns, "Fire Blast"), false, what .. ": Fire Blast (reach 0) out")
		H.eq(Listed(ns, "Frostbolt"), true, what .. ": Frostbolt (reach 30) in")
	end
	w.env.C_TooltipInfo = nil
	Check("no tooltip API")
	w.env.C_TooltipInfo = {}
	Check("no GetSpellByID")
	w.env.C_TooltipInfo = { GetSpellByID = function() return { lines = {} } end }
	Check("no lines")
	w.env.C_TooltipInfo = { GetSpellByID = function() return nil end }
	Check("no tooltip")
	w.env.C_TooltipInfo = { GetSpellByID = function() error("not ready") end }
	Check("an error")
	w.env.C_TooltipInfo = api
	w.env.MELEE_RANGE = nil
	Check("no Melee Range text to match")
	w.env.MELEE_RANGE = MELEE
	H.eq(Listed(ns, "Fire Blast"), true, "the tooltip back: in again")
end)

H.test("a reach of 0 with a tooltip that is no melee strike's keeps the has-a-range fallback (Fire Blast)", function()
	local w, ns = World()
	H.eq(Listed(ns, "Fire Blast"), true, "Fire Blast: \"20 yd range\" and it has a range: in")
	H.eq(Listed(ns, "Frostbolt"), true, "a Mage keeps Frostbolt")
	H.eq(Listed(ns, "Arcane Explosion"), false, "Arcane Explosion: no range: out")
	w.tip[1449] = { { "Arcane Explosion" }, { "75 Mana", "Instant cast" } }
	H.eq(Listed(ns, "Arcane Explosion"), false, "a tooltip does not give it a range")
end)

H.test("a class file's notPull name is never in the list: a Hunter's Tame Beast", function()
	local _, ns = HunterWorld()
	H.eq(Listed(ns, "Tame Beast"), false, "Tame Beast: out")
	-- The class file is the reason: without its notPull, Tame Beast's 30
	-- yard reach lets it in.
	ns.ClassProfiles().HUNTER.notPull = nil
	H.eq(Listed(ns, "Tame Beast"), true, "no notPull: in")
end)

H.test("a secret tooltip line is never a match, and an odd one gives no error", function()
	local w, ns = HunterWorld()
	-- Plain: a Melee Range line leaves out Hunter's Mark, whatever its reach.
	w.tip[1130] = { { "Hunter's Mark" }, { "15 Mana", MELEE } }
	H.eq(Listed(ns, "Hunter's Mark"), false, "plain Melee Range: out")
	-- The same line, secret: no match; its reach of 100 decides.
	w.secret[MELEE] = true
	H.eq(Listed(ns, "Hunter's Mark"), true, "secret Melee Range: in")
	-- A reach of 0 with a line the game hides: it cannot say, so melee.
	H.eq(Listed(ns, "Raptor Strike"), false, "Raptor Strike, its line secret: out")
	w.secret[MELEE] = nil
	-- A row that throws when read: no error, the tooltip cannot say.
	w.tip[1130] = { { "Hunter's Mark" }, 5 }
	H.eq(Listed(ns, "Hunter's Mark"), true, "an odd row: no error, its reach decides")
end)

--------------------------------------------------------------------------------
-- The sounds
--------------------------------------------------------------------------------

H.test("the first answer after a target change plays nothing, even in range", function()
	local w, ns = World()
	Ready(w, ns)
	Target(w, true)
	Settle(w)
	H.eq(Heard(w), "", "already in range: no sound")
	H.eq(w.asked, 116, "the range of the rank you know")
	w.range = false
	Settle(w)
	H.eq(Heard(w), "voiceOutOfRange", "then out of range: the out of range sound")
	Target(w, true)
	H.eq(Heard(w), "", "a new target: no sound")
end)

H.test("out of range to in range plays the in range sound once", function()
	local w, ns = World()
	Ready(w, ns)
	Target(w, false)
	w:runTickers()
	H.eq(Heard(w), "", "still out")
	w.range = true
	w:runTickers()
	H.eq(Heard(w), "", "one tick: not yet")
	w:runTickers()
	w:runTickers()
	w:runTickers()
	H.eq(Heard(w), "voiceInRange", "once")
end)

H.test("in range to out of range plays the out of range sound once; back in plays the in range sound", function()
	local w, ns = World()
	Ready(w, ns)
	Target(w, true)
	w.range = false
	Settle(w)
	w:runTickers()
	H.eq(Heard(w), "voiceOutOfRange", "once")
	w.range = true
	Settle(w)
	H.eq(Heard(w), "voiceInRange")
end)

H.test("inside a shot's dead zone: the out of range sound once, after two ticks; back out, the in range sound", function()
	local w, ns = HunterWorld()
	-- Picked from the list, as a player does.
	local pick
	for _, s in ipairs(ns.PullSpellChoices()) do
		if s.name == "Arcane Shot" then pick = s.name end
	end
	H.eq(pick, "Arcane Shot", "Arcane Shot is in the list")
	ns.SetPullSpell(pick)
	ns.SetClassAlertSound("soundPullIn", true)
	ns.SetClassAlertSound("soundPullOut", true)
	Target(w, true)
	Settle(w)
	H.eq(Heard(w), "", "20 yards off, in range: only the start")
	H.eq(w.asked, 3044, "the range of Arcane Shot")
	-- Inside 8 yards the game says "not in range" (minRange).
	w.range = false
	w:runTickers()
	H.eq(Heard(w), "", "one tick: not yet")
	w:runTickers()
	H.eq(Heard(w), "voiceOutOfRange", "two ticks: the out of range sound")
	w:runTickers()
	w:runTickers()
	H.eq(Heard(w), "", "once")
	w.range = true
	Settle(w)
	H.eq(Heard(w), "voiceInRange", "a step back out of the dead zone: the in range sound")
end)

H.test("a target at the edge of the range, in and out on each tick, plays nothing", function()
	local w, ns = World()
	Ready(w, ns)
	Target(w, false)
	for _ = 1, 8 do
		w.range = not w.range
		w:runTickers()
	end
	H.eq(Heard(w), "", "no sound")
	w.range = true
	Settle(w)
	H.eq(Heard(w), "voiceInRange", "then in range for two ticks: the sound")
end)

H.test("an old API's 1 and 0 read as in range and out of range", function()
	local w, ns = World()
	Ready(w, ns)
	Target(w, 0)
	w.range = 1
	Settle(w)
	H.eq(Heard(w), "voiceInRange")
	w.range = 0
	Settle(w)
	H.eq(Heard(w), "voiceOutOfRange")
end)

H.test("a sound left Off plays nothing; the other still plays", function()
	local w, ns = World()
	Ready(w, ns)
	ns.SetClassAlertSound("soundPullIn", false)
	Target(w, false)
	w.range = true
	Settle(w)
	H.eq(Heard(w), "", "in range: Off")
	w.range = false
	Settle(w)
	H.eq(Heard(w), "voiceOutOfRange", "out of range: on")
end)

H.test("no answer plays nothing and keeps where the target was", function()
	local w, ns = World()
	Ready(w, ns)
	Target(w, false)
	w.range = nil
	Settle(w)
	H.eq(Heard(w), "", "nil: nothing")
	w.range = true
	Settle(w)
	H.eq(Heard(w), "voiceInRange", "still out before: in range sounds")
	w.range = nil
	Settle(w)
	w.range = true
	Settle(w)
	H.eq(Heard(w), "", "still in before: nothing")
	w.env.C_Spell.IsSpellInRange = function() error("no range") end
	Settle(w)
	H.eq(Heard(w), "", "an error: nothing")
end)

H.test("a secret answer plays nothing and keeps where the target was", function()
	local w, ns = World()
	Ready(w, ns)
	-- Plain: 1 (in range) after out of range sounds.
	Target(w, 0)
	w.range = 1
	Settle(w)
	H.eq(Heard(w), "voiceInRange", "plain 1: in range")
	Target(w, 0)
	w.secret[1] = true
	w.range = 1
	Settle(w)
	H.eq(Heard(w), "", "secret 1: nothing")
	w.secret[1] = nil
	w.range = 0
	Settle(w)
	H.eq(Heard(w), "", "still out of range from before: nothing")
end)

H.test("a new pick: the first answer for it sets the start", function()
	local w, ns = World()
	Ready(w, ns)
	Target(w, true)
	Settle(w)
	w.range = false
	ns.SetPullSpell("Fireball")
	Settle(w)
	H.eq(Heard(w), "", "no sound for the switch")
	H.eq(w.asked, 133, "the new pick's range")
	w.range = true
	Settle(w)
	H.eq(Heard(w), "voiceInRange")
end)

H.test("in a fight: no sound, the ticker stops; after it, the first answer sets the start", function()
	local w, ns = World()
	Ready(w, ns)
	local idle = Running(w)
	Target(w, false)
	H.eq(Running(w), idle + 1, "the ticker runs with a target")
	w.combat = true
	w:fire("PLAYER_REGEN_DISABLED")
	H.eq(Running(w), idle, "stopped in the fight")
	w.range = true
	Settle(w)
	H.eq(Heard(w), "", "no sound in a fight")
	w.combat = false
	w:fire("PLAYER_REGEN_ENABLED")
	H.eq(Running(w), idle + 1, "again after it")
	Settle(w)
	H.eq(Heard(w), "", "in range after the fight: only the start")
	w.range = false
	Settle(w)
	H.eq(Heard(w), "voiceOutOfRange")
end)

H.test("the ticker stops when the target is gone, dead or not attackable", function()
	local w, ns = World()
	local idle = Running(w)
	Target(w, false)
	H.eq(Running(w), idle, "None: no ticker")
	Ready(w, ns)
	H.eq(Running(w), idle + 1, "a pick starts it")
	w.hasTarget = false
	w:runTickers()
	H.eq(Running(w), idle, "no target: it stops itself")
	Target(w, false)
	w.dead = true
	w.range = true
	Settle(w)
	H.eq(Running(w), idle, "a dead target: stopped")
	H.eq(Heard(w), "", "and no sound")
	w.dead = false
	Target(w, false)
	w.attackable = false
	w:runTickers()
	H.eq(Running(w), idle, "a friend: stopped")
	w.attackable = true
	ns.UpdateAlerts()
	H.eq(Running(w), idle + 1, "attackable again: an alert update starts it")
	ns.SetPullSpell(nil)
	H.eq(Running(w), idle, "None: stopped")
end)

H.test("a stop forgets where the target was: a duel's end, then the next duel", function()
	local w, ns = World()
	Ready(w, ns)
	Target(w, true)
	Settle(w)
	w.attackable = false
	ns.UpdateAlerts()
	w.attackable = true
	w.range = false
	ns.UpdateAlerts()
	Settle(w)
	H.eq(Heard(w), "", "the next duel out of range: only the start")
	w.range = true
	Settle(w)
	H.eq(Heard(w), "voiceInRange")
end)

H.test("dead, or on a taxi: no sound, the ticker stops; back on your feet, the first answer sets the start", function()
	local w, ns = World()
	Ready(w, ns)
	local idle = Running(w)
	Target(w, false)
	w.playerDead = true
	w:fire("PLAYER_DEAD")
	H.eq(Running(w), idle, "dead: stopped")
	w.playerDead = false
	w.range = true
	w:fire("PLAYER_ALIVE")
	H.eq(Running(w), idle + 1, "alive: again")
	Settle(w)
	H.eq(Heard(w), "", "only the start")
	w.taxi = true
	w:fire("PLAYER_CONTROL_LOST")
	H.eq(Running(w), idle, "a taxi: stopped")
	w.range = false
	Settle(w)
	H.eq(Heard(w), "", "no sound under the flight path")
	w.taxi = false
	w:fire("PLAYER_CONTROL_GAINED")
	H.eq(Running(w), idle + 1, "off the taxi: again")
	Settle(w)
	H.eq(Heard(w), "", "only the start")
end)

H.test("test mode: no sound while the samples are up", function()
	local w, ns = World()
	Ready(w, ns)
	Target(w, false)
	ns.ShowAlertSamples(true)
	w.range = true
	Settle(w)
	H.eq(Heard(w), "", "the samples are up: no sound")
	ns.ShowAlertSamples(false)
	Settle(w)
	H.eq(Heard(w), "", "test mode ended: only the start")
	w.range = false
	Settle(w)
	H.eq(Heard(w), "voiceOutOfRange")
end)

--------------------------------------------------------------------------------
-- The Your class rows
--------------------------------------------------------------------------------

-- The panel built as the game would, with the rows of each page kept: a
-- row's variable, a dropdown's choices, a grayed row's predicate and the
-- settings that re-gray it; a sound row's picker bind. As test_options.lua.
local function PanelWorld()
	local pages, vars = {}, {}
	local w, ns = World(function(w)
		local S = w.env.Settings
		local function Page(name)
			pages[name] = {}
			return { page = name }, { AddInitializer = function(_, init) table.insert(pages[name], rawget(init, "data")) end,
				GetInitializers = function() return pages[name] end }
		end
		local function Grays(init, r)
			r.regray = {}
			rawset(init, "AddModifyPredicate", function(_, fn) r.when = fn end)
			rawset(init, "AddEvaluateStateCVar", function(_, v) r.regray[#r.regray + 1] = v end)
		end
		local function Row(category, setting, getOptions, tooltip)
			if type(getOptions) == "string" then tooltip = getOptions end
			local r = { row = true, variable = rawget(setting, "variable"), tooltip = tooltip,
				choices = type(getOptions) == "function" and getOptions or nil }
			table.insert(pages[category.page], r)
			local init = H.Fake()
			rawset(init, "data", r)
			Grays(init, r)
			return init
		end
		S.CreateControlTextContainer = function()
			local list = {}
			return { Add = function(_, value, label) list[#list + 1] = { value, label } end,
				GetData = function() return list end }
		end
		S.RegisterVerticalLayoutCategory = function(name) return Page(name) end
		S.RegisterVerticalLayoutSubcategory = function(_, name) return Page(name) end
		local function Setting(variable)
			local setting = H.Fake()
			rawset(setting, "variable", variable)
			rawset(setting, "NotifyUpdate", function() end)
			return setting
		end
		S.RegisterAddOnSetting = function(_, variable) vars[variable] = {}; return Setting(variable) end
		S.RegisterProxySetting = function(_, variable, _, label, default, get, set)
			vars[variable] = { default = default, get = get, set = set, label = label }
			return Setting(variable)
		end
		S.SetOnValueChangedCallback = function() end
		S.CreateCheckbox, S.CreateSlider, S.CreateDropdown = Row, Row, Row
		S.CreateSliderOptions = function() return H.Fake() end
		S.CreateElementInitializer = function(_, data)
			local init = H.Fake()
			if data.sound then data.row = true end
			rawset(init, "data", data)
			Grays(init, data)
			rawset(init, "AddSearchTags", function() end)
			return init
		end
		w.env.CreateSettingsListSectionHeaderInitializer = function(text, tooltip)
			return { data = { header = text, tooltip = tooltip } }
		end
		w.env.CreateSettingsButtonInitializer = function(_, buttonText, click, tooltip)
			local init = H.Fake()
			rawset(init, "data", { row = true, button = buttonText, click = click, tooltip = tooltip })
			return init
		end
	end)
	return w, ns, pages["Your class"], vars
end

H.test("Your class: Pull spell, a list of the pull spells after None, and two sound rows gray while None", function()
	local w, ns, rows, vars = PanelWorld()
	local T = ns.TEXT[0]
	local at
	for i, r in ipairs(rows) do
		if r.header == T["opt.head.pull"] then at = i end
	end
	H.ok(at, "a Pull spell range header")
	local pick, pullIn, pullOut = rows[at + 1], rows[at + 2], rows[at + 3]
	H.eq(pick.variable, "HUDini_class_pullSpell", "the pick first")
	H.eq(vars.HUDini_class_pullSpell.label, T["opt.class.pullSpell"])
	H.eq(pick.tooltip, T["opt.class.pullSpell.tip"])
	local function List()
		local list = {}
		for _, c in ipairs(pick.choices()) do list[#list + 1] = tostring(c[1]) .. "=" .. c[2] end
		return table.concat(list, ",")
	end
	H.eq(List(), "=None,Dead Zone Shot=Dead Zone Shot,Fire Blast=Fire Blast,Fireball=Fireball,Frostbolt=Frostbolt", "None, then the pull spells by name")
	H.eq(vars.HUDini_class_pullSpell.default, "", "Defaults gives None")
	H.eq(vars.HUDini_class_pullSpell.get(), "", "None at the start")

	H.eq(pullIn.name, T["opt.class.sound.pullIn"], "the in range sound row")
	H.eq(pullOut.name, T["opt.class.sound.pullOut"], "the out of range sound row")
	for _, r in ipairs({ pullIn, pullOut }) do
		H.eq(table.concat(r.regray, ","), "HUDini_class_pullSpell", r.name .. ": the pick re-grays it")
		H.eq(r.when(), false, r.name .. ": gray while None")
		H.eq(r.sound.enabled(), false, r.name .. ": the picker too")
		H.eq(r.sound.get(), false, r.name .. ": Off at the start")
	end
	H.eq(vars.HUDini_class_soundPullIn.default, "off", "Defaults gives Off")
	H.eq(pullIn.sound.default, "voiceInRange", "the in range sound turns on as voiceInRange")
	H.eq(pullOut.sound.default, "voiceOutOfRange", "the out of range sound as voiceOutOfRange")

	vars.HUDini_class_pullSpell.set("Frostbolt")
	H.eq(w.env.HUDiniDB.classes.MAGE.pullSpell, "Frostbolt", "the pick is saved")
	H.eq(vars.HUDini_class_pullSpell.get(), "Frostbolt")
	for _, r in ipairs({ pullIn, pullOut }) do
		H.eq(r.when(), true, r.name .. ": active with a pick")
		H.eq(r.sound.enabled(), true, r.name .. ": the picker too")
	end
	pullIn.sound.set(ns.NewSoundChoice("mapPing", 50))
	H.eq(w.env.HUDiniDB.classes.MAGE.soundPullIn.key, "mapPing", "a sound is saved for the Mage")
	H.eq(vars.HUDini_class_soundPullIn.get(), "mapPing", "the proxy reads it")

	-- A pick you know that the list leaves out (it is passive now) still
	-- shows by name, so the menu has an entry for it.
	vars.HUDini_class_pullSpell.set("Ice Shards")
	H.eq(vars.HUDini_class_pullSpell.get(), "Ice Shards")
	H.eq(List(), "=None,Dead Zone Shot=Dead Zone Shot,Fire Blast=Fire Blast,Fireball=Fireball,Frostbolt=Frostbolt,Ice Shards=Ice Shards",
		"the pick at the end")
	vars.HUDini_class_pullSpell.set("Frostbolt")
	w.known[116] = nil
	H.eq(pullIn.when(), false, "a spell you no longer know: gray")
	H.eq(vars.HUDini_class_pullSpell.get(), "", "and the pick shows None")
end)

H.test("each pull tooltip's first sentence is the same at every level", function()
	local ns = H.world():loadAddon()
	for _, key in ipairs({ "opt.head.pull.tip", "opt.class.pullSpell.tip",
		"opt.class.sound.pullIn.tip", "opt.class.sound.pullOut.tip" }) do
		local zero = ns.TEXT[0][key]
		H.ok(zero, key .. ": a level 0 text")
		local first = zero:match("^.-%.")
		for level = 1, 2 do
			local text = ns.TEXT[level][key] or zero
			H.eq(text:sub(1, #first), first, key .. ": level " .. level)
		end
	end
end)

H.test("the Pull spell tooltip says both sounds start as Off, at every level", function()
	local ns = H.world():loadAddon()
	for level = 0, 2 do
		local text = ns.TEXT[level]["opt.class.pullSpell.tip"]
		H.ok(text:find("Both sounds start as Off", 1, true), "level " .. level)
	end
end)
