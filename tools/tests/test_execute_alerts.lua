-- Execute spells (TICK-0280, D-062, Alerts.lua section 10). A spell you can
-- use only while your target's health is low (a Warrior's Execute) glows on
-- the HUD while the game says you can use it on your target, on from the
-- start, and can play a sound, off from the start, once at each change from
-- not usable to usable. HUDini never reads the target's health: it asks
-- C_Spell.IsSpellUsable. A secret or missing answer never errors, never
-- glows and never plays. What the player sees and hears needs DK's play.
--
-- The world: a Warrior who knows Execute. Rank 1 is 5308 (the class file),
-- the rank known now 20662 (GetSpellInfo), and the HUD icon holds rank 3,
-- 20660, so the glow must find the icon by name. w.usable[id] is what
-- IsSpellUsable answers: { usable, insufficientPower }. The target:
-- w.hasTarget, w.enemy, w.dead, each answered with w.yes for yes and w.no
-- for no (true and false; a secret test uses other values, harness.lua).

local EXECUTE, EXECUTE3, EXECUTE_NOW = 5308, 20660, 20662
local HOW = 24275

local function World(setup)
	local w = H.world()
	local env = w.env
	w.class, w.className = "WARRIOR", "Warrior"
	w.secret, w.played, w.asked = {}, {}, 0
	w.yes, w.no = true, false
	w.names = { [EXECUTE] = "Execute", [EXECUTE3] = "Execute", [EXECUTE_NOW] = "Execute",
		[HOW] = "Hammer of Wrath" }
	w.known = { [EXECUTE_NOW] = true }
	w.usable = {}
	env.issecretvalue = function(v) return v ~= nil and w.secret[v] == true end
	env.C_Spell.GetSpellName = function(id) return w.names[id] end
	env.C_Spell.GetSpellInfo = function(name)
		if name == "Execute" then return { spellID = EXECUTE_NOW, name = name } end
		if name == "Hammer of Wrath" then return { spellID = HOW, name = name } end
	end
	env.IsPlayerSpell = function(id) return w.known[id] == true end
	env.C_Spell.IsSpellUsable = function(id)
		w.asked = w.asked + 1
		if w.usableThrows then error("refused") end
		local u = w.usable[id] or { false, false }
		return u[1], u[2]
	end
	env.UnitExists = function(unit)
		if unit == "player" then return true end
		if unit == "target" and w.hasTarget then return w.yes end
		return w.no
	end
	env.UnitCanAttack = function() if w.enemy then return w.attack or w.yes end return w.no end
	env.UnitIsDeadOrGhost = function(unit)
		if unit == "target" and w.dead then return w.deadValue or w.yes end
		return w.no
	end
	if setup then setup(w) end
	local ns = w:loadAddon()
	-- The class file's data for this test, so a class seat's change to
	-- Classes\Warrior.lua changes no test here (but for its list: with none,
	-- the first PLAYER_ENTERING_WORLD stops SPELLS_CHANGED, and the live
	-- class file test at the end names why).
	ns.RegisterClass("WARRIOR", { execute = { "Execute" }, powers = { "RAGE" } })
	ns.HUDini.spells = { { spellID = EXECUTE3, slot = 1, col = 0, row = 0 } }
	ns.PlaySoundChoice = function(choice) w.played[#w.played + 1] = choice and choice.key end
	ns.RefreshExecuteAlerts()
	return w, ns
end

-- The game's answer for Execute: low (usable), low with too little rage
-- (not usable for power alone), or not low (not usable).
local function Low(w) w.usable[EXECUTE_NOW] = { true, false } end
local function LowNoRage(w) w.usable[EXECUTE_NOW] = { false, true } end
local function High(w) w.usable[EXECUTE_NOW] = { false, false } end

-- A new enemy target, alive: the look comes a frame later.
local function Target(w)
	w.hasTarget, w.enemy, w.dead = true, true, false
	w:fire("PLAYER_TARGET_CHANGED")
	w:runTimers()
end

-- The game says something about your spells changed.
local function Usable(w)
	w:fire("SPELL_UPDATE_USABLE")
	w:runTimers()
end

local function Lit(ns, id)
	for _, v in pairs(ns.HUDini.alertGlow) do
		if v == id then return true end
	end
	return false
end

local function SoundOn(ns)
	H.eq(ns.SetExecuteSound("Execute", ns.EXECUTE_SOUND_DEFAULT), true, "the sound turned on")
end

-- The target's answers as 1 and nil (truthy and not), so that flagging
-- true flags only what IsSpellUsable gives.
local function OwnTarget(w) w.yes, w.no = 1, nil end

--------------------------------------------------------------------------------
-- The saved parts
--------------------------------------------------------------------------------

H.test("execute: the class file's spells, the usable glow on and the sound off until you pick them", function()
	local w, ns = World()
	H.eq(table.concat(ns.ExecuteSpells(), ", "), "Execute", "the class file's list")
	H.eq(ns.GetExecuteGlow("Execute"), true, "the usable glow starts on (D-062)")
	H.eq(ns.GetExecuteSound("Execute"), "off", "the sound starts off (D-048)")
	H.eq(ns.GetExecuteSoundValue("Execute"), false, "no choice")
	H.eq(ns.EXECUTE_SOUND_DEFAULT, "voiceExecute", "the picker's default is the Execute voice (D-050)")
	local mine = w.env.HUDiniDB.classes.WARRIOR
	H.eq(mine.executeGlow, nil, "on needs nothing saved")
	H.eq(ns.SetExecuteGlow("Execute", false), true, "turned off")
	H.eq(ns.SetExecuteGlow("Execute", false), false, "the same again: no change")
	H.eq(mine.executeGlow.Execute, false, "off is saved per class as false")
	H.eq(ns.SetExecuteGlow("Execute", true), true, "on again")
	H.eq(mine.executeGlow, nil, "on again saves nothing")
	H.eq(ns.SetExecuteSound("Execute", "voiceExecute"), true, "a sound")
	H.eq(mine.executeSounds.Execute.key, "voiceExecute", "saved per class, as a choice")
	H.eq(mine.executeSounds.Execute.volume, 100, "at full volume")
	H.eq(ns.SetExecuteSound("Execute", "notASound"), false, "a key not in the list changes nothing")
	H.eq(ns.SetExecuteSound("Execute", { key = "voiceExecute", volume = 50 }), true, "a new volume")
	H.eq(ns.GetExecuteSoundValue("Execute").volume, 50, "kept")
	H.eq(ns.SetExecuteSound("Execute", "off"), true, "off")
	H.eq(mine.executeSounds, nil, "off saves nothing")
	H.eq(ns.SetExecuteGlow("", true), false, "no name: nothing")
end)

H.test("execute: a class file with no execute list has none", function()
	local _, ns = World()
	ns.RegisterClass("WARRIOR", { powers = { "RAGE" } })
	H.eq(#ns.ExecuteSpells(), 0, "none")
end)

--------------------------------------------------------------------------------
-- The usable glow
--------------------------------------------------------------------------------

H.test("execute: the usable glow follows the game's answer, on the icon of any rank", function()
	local w, ns = World()
	High(w)
	Target(w)
	H.eq(Lit(ns, EXECUTE3), false, "not low: no glow")
	Low(w)
	Usable(w)
	H.eq(Lit(ns, EXECUTE3), true, "low: the icon on the HUD (rank 3) glows")
	H.eq(Lit(ns, EXECUTE_NOW), false, "only the icon the HUD shows")
	LowNoRage(w)
	Usable(w)
	H.eq(Lit(ns, EXECUTE3), true, "too little rage: still on, so it does not blink after each Execute")
	High(w)
	Usable(w)
	H.eq(Lit(ns, EXECUTE3), false, "not usable: the glow goes out")
	Low(w)
	w:fire("UNIT_HEALTH", "target")
	w:runTimers()
	H.eq(Lit(ns, EXECUTE3), true, "the target's health changed: looked again")
	w.dead = true
	w:fire("UNIT_HEALTH", "target")
	w:runTimers()
	H.eq(Lit(ns, EXECUTE3), false, "a dead target: no glow, whatever the spell says")
	w.dead, w.enemy = false, false
	w:fire("UNIT_FLAGS", "target")
	w:runTimers()
	H.eq(Lit(ns, EXECUTE3), false, "a target you cannot attack: no glow")
	w.enemy, w.hasTarget = true, false
	w:fire("PLAYER_TARGET_CHANGED")
	w:runTimers()
	H.eq(Lit(ns, EXECUTE3), false, "no target: no glow")
end)

-- Too little power alone (review-board, TICK-0280): the game may check
-- power before the target's health, so at 0 rage a high target answers
-- (false, true) too. That answer only keeps a spell on.
H.test("execute: power alone short on a high target: no glow and no sound", function()
	local w, ns = World()
	SoundOn(ns)
	LowNoRage(w)
	Target(w)
	H.eq(Lit(ns, EXECUTE3), false, "a new target answering power only: no glow")
	H.eq(#w.played, 0, "and no sound")
	-- A high mob while the rage goes up and down across Execute's cost.
	High(w)
	Usable(w)
	for _ = 1, 3 do
		LowNoRage(w)
		Usable(w)
		H.eq(Lit(ns, EXECUTE3), false, "power only after a plain no: no glow")
		High(w)
		Usable(w)
	end
	H.eq(#w.played, 0, "no sound each time the rage crosses the cost")
end)

H.test("execute: on, then power alone short on the same target: it stays on, with no new sound", function()
	local w, ns = World()
	SoundOn(ns)
	High(w)
	Target(w)
	Low(w)
	Usable(w)
	H.eq(#w.played, 1, "usable: one sound")
	LowNoRage(w)
	Usable(w)
	H.eq(Lit(ns, EXECUTE3), true, "Execute spent the rage: still on")
	w:fire("UNIT_HEALTH", "target")
	w:runTimers()
	H.eq(Lit(ns, EXECUTE3), true, "and on at the next look")
	Low(w)
	Usable(w)
	H.eq(Lit(ns, EXECUTE3), true, "the rage is back: on")
	H.eq(#w.played, 1, "no new sound")
end)

H.test("execute: a new target answering power alone is off, until the game says usable", function()
	local w, ns = World(OwnTarget)
	SoundOn(ns)
	High(w)
	Target(w)
	Low(w)
	Usable(w)
	H.eq(#w.played, 1, "the first target: one sound")
	LowNoRage(w)
	Target(w)
	H.eq(Lit(ns, EXECUTE3), false, "a new target, power only: off")
	Low(w)
	Usable(w)
	H.eq(Lit(ns, EXECUTE3), true, "usable on it: on")
	H.eq(#w.played, 2, "a plain off, then a plain usable: one sound")
	-- A new target the game will not answer for, then power only: what
	-- was usable on the last target counts for nothing.
	w.secret[true] = true
	Target(w)
	H.eq(Lit(ns, EXECUTE3), false, "cannot tell: no glow")
	w.secret[true] = nil
	LowNoRage(w)
	Usable(w)
	H.eq(Lit(ns, EXECUTE3), false, "then power only: off, not kept from the last target")
	H.eq(#w.played, 2, "and no sound")
end)

H.test("execute: the glow turned off, or a spell you do not know, glows nothing and asks nothing", function()
	local w, ns = World()
	Low(w)
	Target(w)
	H.eq(Lit(ns, EXECUTE3), true, "on from the start")
	ns.SetExecuteGlow("Execute", false)
	H.eq(Lit(ns, EXECUTE3), false, "off at once")
	local asked = w.asked
	Usable(w)
	w:fire("UNIT_HEALTH", "target")
	w:runTimers()
	H.eq(w.asked, asked, "both parts off: the game is not asked")
	ns.SetExecuteGlow("Execute", true)
	H.eq(Lit(ns, EXECUTE3), true, "on again at once")
	w.known = {}
	w:fire("SPELLS_CHANGED")
	H.eq(Lit(ns, EXECUTE3), false, "a spell you do not know: no glow")
	asked = w.asked
	Usable(w)
	H.eq(w.asked, asked, "and the game is not asked")
end)

H.test("execute: the game's proc glow on the same icon gives one glow, not two", function()
	local w, ns = World()
	local hud = ns.HUDini
	local plays, glow = 0, w:Frame(nil, w.env.UIParent)
	glow.anim = { Play = function() plays = plays + 1 end, Stop = function() end }
	glow:Hide()
	-- One icon with its glow frame alone, so the look runs by hand: an event
	-- would also run Core's layout, which needs a whole icon.
	hud.icons = { { glow = glow } }
	w.env.HUDiniDB.showProcGlow = true
	hud:SetGlow(EXECUTE3, true)
	H.eq(glow:IsShown(), true, "the game's glow")
	H.eq(plays, 1, "its pulse starts")
	w.hasTarget, w.enemy = true, true
	Low(w)
	ns.RefreshExecuteAlerts()
	H.eq(Lit(ns, EXECUTE3), true, "the usable glow is on too")
	H.eq(plays, 1, "the same glow: no second pulse")
	hud:SetGlow(EXECUTE3, false)
	H.eq(glow:IsShown(), true, "the game's glow goes; the usable glow keeps it")
	High(w)
	ns.RefreshExecuteAlerts()
	H.eq(glow:IsShown(), false, "both off: no glow")
end)

--------------------------------------------------------------------------------
-- The sound
--------------------------------------------------------------------------------

H.test("execute: the sound is off from the start: nothing plays", function()
	local w, ns = World()
	High(w)
	Target(w)
	Low(w)
	Usable(w)
	H.eq(Lit(ns, EXECUTE3), true, "glows")
	H.eq(#w.played, 0, "no sound")
end)

H.test("execute: the sound plays once at each change to usable, not while it stays usable", function()
	local w, ns = World()
	SoundOn(ns)
	High(w)
	Target(w)
	H.eq(#w.played, 0, "not low: nothing")
	Low(w)
	Usable(w)
	H.eq(#w.played, 1, "usable: one sound")
	H.eq(w.played[1], "voiceExecute", "the Execute voice")
	for _ = 1, 3 do
		w:fire("UNIT_HEALTH", "target")
		w:fire("SPELL_UPDATE_USABLE")
	end
	w:runTimers()
	H.eq(#w.played, 1, "it stays usable: no more")
	LowNoRage(w)
	Usable(w)
	Low(w)
	Usable(w)
	H.eq(#w.played, 1, "the rage spent and back: no more")
	local tickers = #w.tickers
	w.dead = true
	w:fire("UNIT_HEALTH", "target")
	w:runTimers()
	H.eq(#w.played, 1, "the target dies: nothing")
	local asked = w.asked
	w:runTimers()
	w:runTimers()
	H.eq(w.asked, asked, "a look asks for no other look: no repeat")
	H.eq(#w.tickers, tickers, "and starts no loop")
	w.dead = false
	Target(w)
	H.eq(#w.played, 2, "a new low target: a change to usable, one more")
end)

H.test("execute: a new low target after a low one plays nothing new; after a high one it does", function()
	local w, ns = World()
	SoundOn(ns)
	High(w)
	Target(w)
	Low(w)
	Usable(w)
	H.eq(#w.played, 1, "the first low target")
	-- Tab to another enemy that is low too: the answer stays usable.
	Target(w)
	H.eq(#w.played, 1, "another low target: nothing new")
	High(w)
	Target(w)
	H.eq(#w.played, 1, "a high target: nothing")
	Low(w)
	Target(w)
	H.eq(#w.played, 2, "a low target after a high one: a change, one sound")
end)

H.test("execute: many events in one frame make one look", function()
	local w, ns = World()
	SoundOn(ns)
	High(w)
	Target(w)
	local asked = w.asked
	Low(w)
	w:fire("SPELL_UPDATE_USABLE")
	w:fire("ACTIONBAR_UPDATE_USABLE")
	w:fire("UNIT_HEALTH", "target")
	H.eq(w.asked, asked, "the events only ask for a look")
	w:runTimers()
	H.eq(w.asked, asked + 1, "one look a frame later")
	H.eq(#w.played, 1, "one sound")
end)

H.test("execute: turning the sound on while it is usable plays nothing until the next change", function()
	local w, ns = World()
	Low(w)
	Target(w)
	SoundOn(ns)
	Usable(w)
	H.eq(#w.played, 0, "it was usable already")
	High(w)
	Usable(w)
	Low(w)
	Usable(w)
	H.eq(#w.played, 1, "the next change plays")
end)

H.test("execute: the sound alone: no glow, and turned on while usable it waits for a change", function()
	local w, ns = World()
	ns.SetExecuteGlow("Execute", false)
	-- Both parts off: nothing is watched, so nothing was seen.
	Low(w)
	Target(w)
	SoundOn(ns)
	H.eq(#w.played, 0, "usable when the sound turned on: no change was seen, so no sound")
	H.eq(Lit(ns, EXECUTE3), false, "the glow is off: no glow")
	High(w)
	Usable(w)
	Low(w)
	Usable(w)
	H.eq(#w.played, 1, "the next change plays")
	H.eq(Lit(ns, EXECUTE3), false, "and still no glow")
end)

--------------------------------------------------------------------------------
-- Secret and missing answers
--------------------------------------------------------------------------------

H.test("execute: a secret usable answer never errors, never glows and plays nothing", function()
	local w, ns = World(OwnTarget)
	SoundOn(ns)
	High(w)
	Target(w)
	-- Plain first: the value that would light does light.
	Low(w)
	Usable(w)
	H.eq(Lit(ns, EXECUTE3), true, "plain true: glows")
	H.eq(#w.played, 1, "and plays")
	High(w)
	Usable(w)
	H.eq(Lit(ns, EXECUTE3), false, "plain false: out")
	-- The same true, secret.
	w.secret[true] = true
	Low(w)
	Usable(w)
	H.eq(Lit(ns, EXECUTE3), false, "a secret usable: no glow")
	H.eq(#w.played, 1, "and no sound")
	-- Not usable, and the power answer secret.
	LowNoRage(w)
	Usable(w)
	H.eq(Lit(ns, EXECUTE3), false, "a secret power answer: no glow")
	H.eq(#w.played, 1, "and no sound")
	-- Readable again: the last plain answer was off, so this is a change.
	w.secret[true] = nil
	Low(w)
	Usable(w)
	H.eq(Lit(ns, EXECUTE3), true, "plain again: glows")
	H.eq(#w.played, 2, "a plain off, then a plain on: one sound")
end)

H.test("execute: an error, or no answer, from the game glows nothing and plays nothing", function()
	local w, ns = World()
	SoundOn(ns)
	High(w)
	Target(w)
	w.usableThrows = true
	Usable(w)
	H.eq(Lit(ns, EXECUTE3), false, "an error: no glow")
	H.eq(#w.played, 0, "no sound")
	w.usableThrows = false
	w.usable[EXECUTE_NOW] = { nil, nil }
	Usable(w)
	H.eq(Lit(ns, EXECUTE3), false, "no answer: no glow")
	H.eq(#w.played, 0, "no sound")
	-- Usable, then no answer, then usable again: it never was plainly off.
	Low(w)
	Usable(w)
	H.eq(#w.played, 1, "usable: one sound")
	w.usable[EXECUTE_NOW] = { nil, nil }
	Usable(w)
	H.eq(Lit(ns, EXECUTE3), false, "no answer: the glow goes out")
	Low(w)
	Usable(w)
	H.eq(#w.played, 1, "usable again after no answer: no new sound")
	w.usableThrows = true
	Usable(w)
	w.usableThrows = false
	Usable(w)
	H.eq(#w.played, 1, "usable again after an error: no new sound")
	w.env.C_Spell.IsSpellUsable = nil
	Usable(w)
	H.eq(Lit(ns, EXECUTE3), false, "no such API: no glow")
	H.eq(#w.played, 1, "no sound")
end)

H.test("execute: a secret answer about the target glows nothing by a guess", function()
	local w, ns = World(OwnTarget)
	SoundOn(ns)
	High(w)
	Target(w)
	Low(w)
	w.attack = 0.731
	Usable(w)
	H.eq(Lit(ns, EXECUTE3), true, "plain: an enemy you can attack, so it glows")
	H.eq(#w.played, 1, "and plays")
	High(w)
	Usable(w)
	Low(w)
	w.secret[0.731] = true
	Usable(w)
	H.eq(Lit(ns, EXECUTE3), false, "can you attack it: secret, so no glow")
	H.eq(#w.played, 1, "and no sound")
end)

H.test("execute: a secret answer keeps the last plain one, so reading again plays nothing new", function()
	local w, ns = World(OwnTarget)
	SoundOn(ns)
	High(w)
	Target(w)
	Low(w)
	Usable(w)
	H.eq(#w.played, 1, "usable: one sound")
	-- Is the target dead: the game will not say.
	w.dead, w.deadValue = true, 0.732
	w.secret[0.732] = true
	w:fire("UNIT_HEALTH", "target")
	w:runTimers()
	H.eq(Lit(ns, EXECUTE3), false, "cannot tell: no glow")
	-- Plain again, still alive and low: it never plainly went off.
	w.dead = false
	w:fire("UNIT_HEALTH", "target")
	w:runTimers()
	H.eq(Lit(ns, EXECUTE3), true, "glows again")
	H.eq(#w.played, 1, "no new sound: it never was plainly off")
end)

--------------------------------------------------------------------------------
-- A new scan, and a class with no execute spell
--------------------------------------------------------------------------------

H.test("execute: a new scan with another rank on the bar moves the glow to it, in the same frame", function()
	local w, ns = World()
	local hud = ns.HUDini
	local db = w.env.HUDiniDB
	db.autoBars, db.layoutMode, db.maxIcons = false, "wrap", 100
	local onBar = EXECUTE3
	w.env.GetActionInfo = function(slot) if slot == 1 then return "spell", onBar end end
	hud:Scan()
	H.eq(hud.spells[1] and hud.spells[1].spellID, EXECUTE3, "rank 3 on the HUD")
	Low(w)
	Target(w)
	H.eq(Lit(ns, EXECUTE3), true, "rank 3 glows")
	-- The bar now holds another rank; the clock has not moved (one frame).
	local list = hud.spells
	onBar = EXECUTE_NOW
	hud:Scan()
	H.ok(hud.spells == list, "the same list, filled in place")
	H.eq(hud.spells[1] and hud.spells[1].spellID, EXECUTE_NOW, "the new rank on the HUD")
	w:runTimers()
	H.eq(Lit(ns, EXECUTE_NOW), true, "the new rank's icon glows")
	H.eq(Lit(ns, EXECUTE3), false, "the old rank's glow is gone")
end)

H.test("execute: a class with no execute spell stops listening at login; one with a list keeps on", function()
	local w = H.world()
	w.class, w.className = "MAGE", "Mage"
	local ns = w:loadAddon()
	local Spells, asked = ns.ExecuteSpells, 0
	ns.ExecuteSpells = function() asked = asked + 1 return Spells() end
	w:fire("SPELLS_CHANGED")
	w:fire("PLAYER_ENTERING_WORLD", false, true)
	H.eq(asked, 0, "a Mage: a new spell or a loading screen runs no execute look")
	-- A Warrior, whose class file lists Execute, keeps listening.
	local w2 = H.world()
	w2.class, w2.className = "WARRIOR", "Warrior"
	local ns2 = w2:loadAddon()
	local Spells2, asked2 = ns2.ExecuteSpells, 0
	ns2.ExecuteSpells = function() asked2 = asked2 + 1 return Spells2() end
	w2:fire("SPELLS_CHANGED")
	H.ok(asked2 > 0, "a Warrior: a new spell looks again")
end)

--------------------------------------------------------------------------------
-- /hud debug api
--------------------------------------------------------------------------------

H.test("execute: /hud debug api names each execute spell and what the game says", function()
	local w, ns = World(OwnTarget)
	Low(w)
	Target(w)
	local lines = {}
	ns.ReportAlerts(function(line) lines[#lines + 1] = line end)
	local text = table.concat(lines, "\n")
	H.ok(text:find("Execute: known", 1, true), "the spell's line")
	H.ok(text:find("IsSpellUsable true false", 1, true), "the game's two answers")
	H.ok(text:find("now on", 1, true), "on now")
	w.secret[true] = true
	lines = {}
	ns.ReportAlerts(function(line) lines[#lines + 1] = line end)
	text = table.concat(lines, "\n")
	H.ok(text:find("IsSpellUsable secret false", 1, true), "a secret prints as secret")
	H.ok(text:find("now cannot tell", 1, true), "and cannot tell")
end)

--------------------------------------------------------------------------------
-- The class files
--------------------------------------------------------------------------------

H.test("execute: the live class files: a Warrior's Execute and a Paladin's Hammer of Wrath, each with its ID", function()
	local want = { WARRIOR = { "Execute", 5308 }, PALADIN = { "Hammer of Wrath", 24275 } }
	local w = H.world()
	local ns = w:loadAddon()
	for token, profile in pairs(ns.ClassProfiles()) do
		local list = profile.execute
		if want[token] then
			H.eq(type(list) == "table" and table.concat(list, ", ") or tostring(list), want[token][1], token .. ": its execute list")
			H.eq(profile.ids[want[token][1]], want[token][2], token .. ": its rank 1 ID")
		else
			H.eq(list, nil, token .. ": no execute spell on Forever (TICK-0280 Notes)")
		end
	end
end)
