-- Buff timers (TICK-0275; Classes.lua,
-- DebuffWatch.lua, Options.lua). A Paladin: Seal of Righteousness is
-- 20154 in the class file, 20287 the rank known now (GetSpellInfo), and
-- 21084 the ID Auras.lua read from the buff. w.buffs[name]: a buff on you
-- (what the plain read finds out of a fight). w.hide: auras hidden. The
-- fake AuraContainer is the one test_debuff_watch.lua uses: protected,
-- and its button refuses HUDini in a fight.

local SOR, SOR_NOW, SOR_AURA, WELL_FED = 20154, 20287, 21084, 19705

local function Has(list, v)
	for _, x in ipairs(list) do
		if x == v then return true end
	end
	return false
end

local function World(setup)
	local w = H.world()
	local env = w.env
	w.class, w.className = "PALADIN", "Paladin"
	w.buffs, w.containers = {}, {}
	w.names = { [SOR] = "Seal of Righteousness", [SOR_NOW] = "Seal of Righteousness",
		[SOR_AURA] = "Seal of Righteousness", [WELL_FED] = "Well Fed", [21082] = "Seal of the Crusader" }
	env.C_Spell.GetSpellName = function(id) return w.names[id] end
	env.C_Spell.GetSpellInfo = function(name)
		if name == "Seal of Righteousness" then return { spellID = SOR_NOW, name = name } end
		if name == "seal of righteousness" then return { spellID = SOR_NOW, name = "Seal of Righteousness" } end
	end
	env.C_Secrets = { ShouldAurasBeSecret = function() return w.hide == true end }
	env.C_UnitAuras.GetAuraDataBySpellName = function(unit, name, filter)
		if w.hide or unit ~= "player" or filter ~= "HELPFUL" then return nil end
		return w.buffs[name]
	end
	env.UnitExists = function(unit) return unit == "player" or (unit == "target" and w.hasTarget == true) end
	local make = env.CreateFrame
	local function Guard(what)
		if w.combat then w:Block("buff button:" .. what) end
	end
	env.CreateFrame = function(kind, name, parent, template)
		if kind ~= "AuraContainer" then return make(kind, name, parent, template) end
		local f = w:Frame(name, parent, { protected = true })
		local seen = { template = template, parent = parent, enabled = true, updates = 0, buttons = {} }
		f.seen = seen
		rawset(f, "SetEnabled", function(_, v) seen.enabled = v end)
		rawset(f, "SetEditModePreviewEnabled", function(_, v) seen.preview = v end)
		rawset(f, "SetUnit", function(_, unit) seen.unit = unit end)
		rawset(f, "UpdateAllAuras", function() seen.updates = seen.updates + 1 end)
		rawset(f, "SetAuraGroupLayout", function(_, _, layout) seen.layout = layout end)
		rawset(f, "SetFlowLayoutAnchorPoint", function(_, point) seen.flowPoint = point end)
		rawset(f, "SetAuraGroupCandidateFilters", function(_, _, filters)
			seen.ids = {}
			for id in pairs(filters.includeSpellIDs or {}) do seen.ids[id] = true end
		end)
		rawset(f, "AddAuraGroup", function(_, key, filter, opts)
			seen.group, seen.filter, seen.max, seen.whileOn = key, filter, opts.maxFrameCount, seen.enabled
			if key == "debuff" then w.containers[#w.containers + 1] = f end
			seen.ids = {}
			for id in pairs(opts.candidateFilters and opts.candidateFilters.includeSpellIDs or {}) do seen.ids[id] = true end
			local b = w:Frame(nil, f)
			for _, m in ipairs({ "SetIcon", "SetDurationBar", "SetDurationText" }) do
				rawset(b, m, function(_, part, options)
					Guard(m .. "()")
					seen[m] = { part = part, options = options }
				end)
			end
			seen.buttons[#seen.buttons + 1] = b
			opts.initializeFrame(b)
		end)
		return f
	end
	if setup then setup(w) end
	local ns = w:loadAddon()
	w.known = { ["Seal of Righteousness"] = true, ["Seal of the Crusader"] = true, ["Righteous Fury"] = true }
	ns.KnownSpell = function(name) return w.known[name] == true end
	return w, ns
end

-- The timer bar holder's place, as the debuff tests set it.
local function Place(w, ns)
	local holder = ns.TimerBarHolder()
	rawset(holder, "GetLeft", function() return 101 end)
	rawset(holder, "GetTop", function() return 400 end)
	rawset(holder, "GetEffectiveScale", function() return 1 end)
	rawset(ns.HUDini, "GetLeft", function() return 100 end)
	rawset(ns.HUDini, "GetTop", function() return 500 end)
	rawset(ns.HUDini, "GetEffectiveScale", function() return 1 end)
	return w
end

--------------------------------------------------------------------------------
-- The saved parts
--------------------------------------------------------------------------------

H.test("Buff timers: a Paladin's seals and Righteous Fury you know, then tracked buffs, all off until you turn one on", function()
	local w, ns = World()
	ns.ClassDB().buffSpells = { ["Blessing of Might"] = 3600, ["Blessing of Kings"] = true,
		["Devotion Aura"] = 0, ["Righteous Fury"] = 1800 }
	local list, fileCount = ns.BuffTimerSpells()
	H.eq(table.concat(list, ", "),
		"Seal of Righteousness, Seal of the Crusader, Righteous Fury, Blessing of Kings, Blessing of Might",
		"the class file's seals and tank buff you know, in its order, then tracked buffs A to Z")
	H.eq(fileCount, 3, "three from the class file")
	H.ok(not Has(list, "Devotion Aura"), "an aura with no end: no row")
	ns.SetBuffBar("Devotion Aura", true)
	H.ok(Has(ns.BuffTimerSpells(), "Devotion Aura"), "unless its bar is on (saved before), so it can be turned off")
	ns.SetBuffBar("Devotion Aura", false)
	for _, name in ipairs(list) do H.eq(ns.GetBuffBar(name), false, name .. ": off") end
	H.eq(#ns.BuffBarSpells(), 0, "no bar on")
	H.eq(ns.GetModule("debuffWatch").enabled, false, "nothing on: the module is off")
	H.eq(ns.SetBuffBar("Seal of Righteousness", true), true, "a change")
	H.eq(ns.SetBuffBar("Seal of Righteousness", true), false, "no change")
	H.eq(ns.ClassDB().buffBars["Seal of Righteousness"], true, "saved per class")
	H.eq(ns.GetModule("debuffWatch").enabled, true, "a bar on: the module is on")
	H.eq(ns.GetModule("timerBars").enabled, true, "and the timer bar holder")
	-- /reload: the saved variables as the game wrote them.
	local w2, ns2 = World(function(x) x.env.HUDiniDB = H.copy(w.env.HUDiniDB) end)
	H.eq(ns2.GetBuffBar("Seal of Righteousness"), true, "still on after a reload")
	H.eq(w2.env.HUDiniDB.classes.PALADIN.buffBars["Seal of Righteousness"], true, "in the saved variables")
	ns.SetBuffBar("Seal of Righteousness", false)
	H.eq(ns.ClassDB().buffBars, nil, "off: nothing saved")
	H.eq(ns.GetModule("debuffWatch").enabled, false, "and the module is off")
end)

H.test("Add a buff timer: by spell ID or by name, its bar on; an ID with no spell or an empty box adds nothing", function()
	local _, ns = World()
	H.eq(ns.AddBuffTimer("  20154 "), "Seal of Righteousness", "an ID gives the game's name")
	H.eq(ns.GetBuffBar("Seal of Righteousness"), true, "its bar is on")
	H.eq(ns.BuffBarIDs("Seal of Righteousness")[SOR], true, "the ID is kept to match")
	H.eq(ns.AddBuffTimer("seal of righteousness"), "Seal of Righteousness", "a name in any case: the game's spelling")
	H.eq(ns.BuffBarIDs("Seal of Righteousness")[SOR_NOW], true, "and the rank you know is kept too")
	H.eq(ns.AddBuffTimer("Well Fed"), "Well Fed", "a name the game does not know as your spell: as typed")
	H.eq(next(ns.BuffBarIDs("Well Fed")), nil, "no ID yet")
	H.ok(Has(ns.BuffTimerSpells(), "Well Fed"), "it gets a row")
	local a, why = ns.AddBuffTimer("999999")
	H.eq(a, nil, "an ID with no spell: nothing")
	H.eq(why, "unknown", "and why")
	H.eq(ns.GetBuffBar("999999"), false, "nothing saved")
	a, why = ns.AddBuffTimer("   ")
	H.eq(a, nil, "an empty box: nothing")
	H.eq(why, "empty", "and why")
	-- Turned off, a buff you added leaves the rows; a class file one stays.
	ns.SetBuffBar("Well Fed", false)
	ns.SetBuffBar("Seal of Righteousness", false)
	local list = ns.BuffTimerSpells()
	H.ok(not Has(list, "Well Fed"), "Well Fed off: no row")
	H.ok(Has(list, "Seal of Righteousness"), "the seal keeps its row")
end)

--------------------------------------------------------------------------------
-- The bar
--------------------------------------------------------------------------------

H.test("Buff timer bar: one container on you, your buff's IDs, on with no target, a new target changes nothing", function()
	local w, ns = World()
	Place(w, ns)
	ns.ClassDB().auraSpellIDs = { ["Seal of Righteousness"] = { [SOR_AURA] = true } }
	ns.SetBuffBar("Seal of Righteousness", true)
	H.eq(#w.containers, 1, "one container")
	local box = w.containers[1]
	local seen = box.seen
	H.eq(seen.template, "CustomAuraContainerTemplate", "the game's custom container")
	H.eq(seen.parent, ns.HUDini, "a child of the anchor")
	H.eq(seen.unit, "player", "on you")
	H.eq(seen.filter, "HELPFUL", "your buffs")
	H.eq(seen.max, 1, "one button")
	H.eq(seen.whileOn, false, "switched off before the group goes in")
	H.ok(seen.ids[SOR] and seen.ids[SOR_NOW] and seen.ids[SOR_AURA],
		"the class file's ID, the rank known now, and the ID read from the buff")
	H.ok(seen.SetIcon and seen.SetDurationBar and seen.SetDurationText, "the button gets its icon, bar and time")
	H.eq(seen.enabled, true, "no target needed: on")
	local updates = seen.updates
	w.hasTarget = true
	w:fire("PLAYER_TARGET_CHANGED")
	w.hasTarget = false
	w:fire("PLAYER_TARGET_CHANGED")
	H.eq(seen.enabled, true, "target changes: still on")
	H.eq(seen.updates, updates, "and not read again for them")
	H.eq(ns.DebuffBarRows(), 1, "one row kept above the cooldown bars")
	ns.SetBuffBar("Seal of Righteousness", false)
	H.eq(seen.enabled, false, "the bar turned off: off")
	H.eq(ns.DebuffBarRows(), 0, "no row")
end)

H.test("Buff timer bar: turned on in a fight, nothing is made until it ends; nothing is refused", function()
	local w, ns = World()
	Place(w, ns)
	w.combat, w.hide = true, true
	ns.SetBuffBar("Seal of the Crusader", true)
	H.eq(#w.containers, 0, "a fight: nothing made")
	w.combat, w.hide = false, false
	w:fire("PLAYER_REGEN_ENABLED")
	H.eq(#w.containers, 1, "the fight ended: made")
	H.eq(w.containers[1].seen.ids[21082], true, "matched to the class file's ID")
	H.eq(#w.blocked, 0, "nothing refused")
end)

H.test("Buff timer bar: a buff added by a name gets its ID from the buff on you, out of a fight only", function()
	local w, ns = World()
	Place(w, ns)
	ns.AddBuffTimer("Well Fed")
	H.eq(#w.containers, 0, "no ID yet: no container")
	-- In a fight the read is hidden: nothing learned.
	w.combat, w.hide = true, true
	w.buffs["Well Fed"] = { spellId = WELL_FED }
	w:fire("UNIT_AURA", "player")
	H.eq(next(ns.BuffBarIDs("Well Fed")), nil, "a fight: nothing learned")
	H.eq(#w.containers, 0, "and nothing made")
	w.combat, w.hide = false, false
	w:fire("UNIT_AURA", "player")
	H.eq(ns.BuffBarIDs("Well Fed")[WELL_FED], true, "out of a fight: its ID is kept")
	H.eq(#w.containers, 1, "and it gets its container")
	H.eq(w.containers[1].seen.ids[WELL_FED], true, "matched to that ID")
	H.eq(#w.blocked, 0, "nothing refused")
end)

H.test("Buff timer bar: a secret spell ID read from the buff is not kept", function()
	local w, ns = World(function(x)
		x.secret = {}
		x.env.issecretvalue = function(v) return v ~= nil and x.secret[v] == true end
	end)
	Place(w, ns)
	ns.AddBuffTimer("Well Fed")
	-- Plain: kept.
	w.buffs["Well Fed"] = { spellId = WELL_FED }
	w:fire("UNIT_AURA", "player")
	H.eq(ns.BuffBarIDs("Well Fed")[WELL_FED], true, "a plain ID is kept")
	-- The same read, the ID secret: not kept.
	ns.ClassDB().buffBarIDs = nil
	w.secret[WELL_FED] = true
	w:fire("UNIT_AURA", "player")
	H.eq(next(ns.BuffBarIDs("Well Fed")), nil, "a secret ID is not kept")
end)

H.test("Buff timer bar: a spell with both a cooldown bar and a buff timer keeps two looks", function()
	local _, ns = World()
	H.ok(ns.BuffTimerLookId("Divine Protection") ~= ns.TimerLookId("Divine Protection"), "two ids")
	H.ok(ns.IsBarLookId(ns.BuffTimerLookId("Divine Protection")), "a timer bar look")
end)
