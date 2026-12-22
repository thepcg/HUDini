-- Options/ (TICK-0017): every saved
-- setting has a row, or is one of the layout's "saved values with no row"; no
-- page has more than 15 rows above its More part, for any class; and the pages
-- come in the layout's order. How the window draws them and what a click does
-- is in test_options_window.lua.

-- Test class profiles, not the live class files (classes_fixture.lua).
local Classes = assert(loadstring(H.readFile("tools/tests/classes_fixture.lua")))()

local CLASSES = { "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "SHAMAN", "MAGE", "WARLOCK", "DRUID" }

-- options-layout.md "Saved values with no row": changed by a drag or a
-- slash command, not in a list.
local NO_ROW = {
	point = true, relPoint = true, x = true, y = true, classes = true, xpSessions = true,
	feedPoint = true, feedRelPoint = true, feedX = true, feedY = true, feedIgnore = true,
	bars = { bar1 = true }, -- Action Bar 1 is always read
	minimapAngle = true,    -- the minimap button's place: a drag saves it
}

-- Settings whose row a later branch adds. The test fails once the row is
-- there, so the line goes with the row. A color: "colors.<key>".
local ROW_PENDING = {}

-- Saved values a proxy row writes for them.
local PROXY = { growRight = "growToward", growDown = "growToward", auraMap = "auraMap" }

local PAGES = { "Whole HUD", "When it shows", "You", "Pet", "Target", "Party", "Icons",
	"Reminders", "Your spells", "Timer bars", "The feed", "Game frames", "Extras", "About" }

-- A world logged in as class, with every setting and every row on each
-- page kept in order, as Options/Form.lua holds them. db, if given, is the
-- saved HUDiniDB at login.
--
-- w.pages["You"] is a list of rows as their data is, with a few fields the
-- tests read: header (a header's text), row, variable (its setting's), when
-- (its gray rule), choices and range. w.vars["HUDini_scale"] says how a
-- setting was made. w.writes lists every SetValue, w.notified counts the
-- repaints.
local function PanelWorld(class, db, before)
	local w = H.world()
	if db then w.env.HUDiniDB = db end
	if before then before(w) end
	w.class, w.className = class, class:sub(1, 1) .. class:sub(2):lower()
	w.vars, w.notified, w.writes, w.callbacks = {}, {}, {}, {}
	w.formReady = function(Form)
		local function Watch(setting, how)
			w.vars[setting.variable], w.notified[setting.variable] = how, 0
			how.default, how.label, how.setting = setting.default, setting.label, setting
			local Notify, Set = setting.NotifyUpdate, setting.SetValue
			function setting:NotifyUpdate()
				w.notified[self.variable] = w.notified[self.variable] + 1
				Notify(self)
			end
			function setting:SetValue(v)
				w.writes[#w.writes + 1] = { variable = self.variable, value = v }
				Set(self, v)
			end
			return setting
		end
		local AddOn, Proxy, On = Form.RegisterAddOnSetting, Form.RegisterProxySetting, Form.SetOnValueChangedCallback
		function Form.RegisterAddOnSetting(page, variable, key, tbl, ...)
			return Watch(AddOn(page, variable, key, tbl, ...), { key = key, tbl = tbl })
		end
		function Form.RegisterProxySetting(page, variable, kind, label, default, get, set)
			return Watch(Proxy(page, variable, kind, label, default, get, set), { proxy = true, get = get, set = set })
		end
		function Form.SetOnValueChangedCallback(variable, fn)
			w.callbacks[variable] = w.callbacks[variable] or {}
			table.insert(w.callbacks[variable], fn)
			On(variable, fn)
		end
	end
	w:loadAddon()
	local ns = w.ns
	w.pageOrder = {}
	-- Read again at each look, as the Spells page grows.
	w.pages = setmetatable({}, { __index = function(_, name)
		local out
		for _, page in ipairs(ns.Form.Pages()) do
			if ns.Text(page.name) == name then
				out = {}
				for i, row in ipairs(page.rows) do
					local r = row.data
					r.init, r.when, r.tags, r.indent, r.kindOf = row, row.when, row.tags or {}, row.indent, row.kind
					if row.kind == "header" then
						r.header = r.name
					elseif row.kind ~= "gridhead" and row.kind ~= "note" then
						r.row = true
						local grid = r.grid
						local own = r.setting or r.textSetting or grid and (grid.glow or grid.bar)
						r.variable = own and own.variable
						if grid then
							r.columns = { glow = grid.glow and grid.glow.variable, bar = grid.bar and grid.bar.variable,
								sound = grid.sound and grid.sound.variable }
						end
						r.button = r.buttonText
						if r.range then r.range = { r.range.low, r.range.high, r.range.step, low = r.range.low, high = r.range.high,
							step = r.range.step, format = r.range.format } end
					end
					out[i] = r
				end
			end
		end
		return out
	end })
	for _, page in ipairs(ns.Form.Pages()) do w.pageOrder[#w.pageOrder + 1] = ns.Text(page.name) end
	return w, ns
end

-- PanelWorld with the test class profiles: for a test that asserts one
-- class file's data. A test over every class keeps the live files.
local function ClassWorld(class, db, before)
	return PanelWorld(class, db, function(w)
		Classes.Use(w)
		if before then before(w) end
	end)
end

-- Where a page's set-once part starts.
local function AdvancedAt(rows)
	for i, r in ipairs(rows) do
		if r.advanced then return i end
	end
end

-- TICK-0019 cut the commands to 15; a tooltip must not name one that is
-- gone. /hud help <word> answers with "/hud <word>" only for a command.
local NOT_COMMANDS = { ["or"] = true, ["and"] = true, ["to"] = true, ["for"] = true, afterward = true }

H.test("every /hud command a row or header tooltip names is a command", function()
	for _, class in ipairs(CLASSES) do
		local w = PanelWorld(class)
		local seen = {}
		for _, page in ipairs(w.pageOrder) do
			for _, row in ipairs(w.pages[page]) do
				for word in tostring(row.tooltip or ""):gmatch("/hud (%a+)") do
					-- The copy of D-029 (TICK-0134) says "/hud or /hud setup":
					-- a word of the sentence after /hud is not a command.
					if not NOT_COMMANDS[word] and not seen[word] then
						seen[word] = true
						w.printed = {}
						w:slash("/hud help " .. word)
						H.ok(H.printed(w, "/hud " .. word .. " "), class .. ", " .. page .. ": /hud " .. word .. " is a command")
					end
				end
			end
		end
		-- The copy of D-029 (TICK-0134) names only /hud setup in a tooltip.
		H.ok(seen.setup, class .. ": the tooltips that name commands were read")
	end
end)

H.test("every saved setting has a row, or is a saved value with no row", function()
	for _, class in ipairs(CLASSES) do
		local w, ns = PanelWorld(class)
		for key, v in pairs(ns.defaults) do
			if type(v) == "table" and key == "colors" then
				for k in pairs(v) do
					if ROW_PENDING["colors." .. k] then
						H.ok(not w.vars["HUDini_color_" .. k],
							class .. ": color " .. k .. " has its row now: take it out of ROW_PENDING")
					else
						H.ok(w.vars["HUDini_color_" .. k], class .. ": color " .. k .. " has a setting")
					end
				end
			elseif type(v) == "table" and type(NO_ROW[key]) == "table" then
				for k in pairs(v) do
					H.ok(NO_ROW[key][k] or (w.vars["HUDini_" .. k] and w.vars["HUDini_" .. k].tbl == w.env.HUDiniDB[key]),
						class .. ": " .. key .. "." .. k .. " has a row")
				end
			elseif ROW_PENDING[key] then
				H.ok(not w.vars["HUDini_" .. key], class .. ": " .. key .. " has its row now: take it out of ROW_PENDING")
			elseif not NO_ROW[key] then
				local name = "HUDini_" .. (PROXY[key] or key)
				H.ok(w.vars[name], class .. ": " .. key .. " has a row")
			end
		end
	end
end)

H.test("no page has more than 15 rows above More", function()
	for _, class in ipairs(CLASSES) do
		local w = PanelWorld(class)
		for _, name in ipairs(w.pageOrder) do
			local rows = w.pages[name]
			local n = 0
			-- The Alerts page is cards; its own test, below, keeps each short.
			for _, r in ipairs(name == "Reminders" and {} or rows) do
				if r.advanced then break end
				if r.row then n = n + 1 end
			end
			H.ok(n <= 15, class .. ": " .. name .. " has " .. n .. " rows above More")
		end
	end
end)

H.test("the pages come in the layout's order", function()
	local w = ClassWorld("MAGE")
	H.eq(table.concat(w.pageOrder, ", "), table.concat(PAGES, ", "), "page order")
end)

-- options-layout.md "The five groups".
local GROUPS = {
	feedGroupItems = { "feedLoot", "feedMoney", "feedCraft" },
	feedGroupXP    = { "feedXP", "feedLevelSummary", "feedQuests", "feedResting" },
	feedGroupRep   = { "feedRep", "feedSkill" },
	feedGroupNew   = { "feedDiscovery", "feedSpells", "feedCollections" },
	feedGroupWarn  = { "feedBags", "feedGear" },
}

H.test("a feed group is checked only when every kind in it is on, and a click sets them all", function()
	local w = ClassWorld("MAGE")
	local db = w.env.HUDiniDB
	local seen = 0
	for name, kinds in pairs(GROUPS) do
		local g = w.vars["HUDini_" .. name]
		H.ok(g and g.proxy, name .. " is a proxy, not a saved value")
		H.eq(db[name], nil, name .. " saves nothing")
		H.eq(g.get(), true, name .. ": every kind is on by default")

		-- A click writes through each kind's own setting, so the kind's row
		-- repaints and its callback queues the Apply. A kind already right
		-- gets no write.
		local function Written()
			local out = {}
			for _, wr in ipairs(w.writes) do out[#out + 1] = wr.variable .. "=" .. tostring(wr.value) end
			w.writes = {}
			return table.concat(out, ", ")
		end
		db[kinds[1]] = false
		H.eq(g.get(), false, name .. ": one kind off shows it unchecked")
		w.writes = {}
		g.set(true)
		for _, k in ipairs(kinds) do H.eq(db[k], true, name .. " on turns " .. k .. " on") end
		H.eq(Written(), "HUDini_" .. kinds[1] .. "=true", name .. " on writes only the kind that was off")
		g.set(false)
		for _, k in ipairs(kinds) do H.eq(db[k], false, name .. " off turns " .. k .. " off") end
		local want = {}
		for i, k in ipairs(kinds) do want[i] = "HUDini_" .. k .. "=false" end
		H.eq(Written(), table.concat(want, ", "), name .. " off writes each kind through its setting")
		seen = seen + #kinds
	end
	H.eq(seen, 14, "the five groups hold the 14 kinds")
end)

H.test("a kind row repaints its group, and the group's own change repaints nothing", function()
	local w = ClassWorld("MAGE")
	for name, kinds in pairs(GROUPS) do
		for _, k in ipairs(kinds) do
			local before = w.notified["HUDini_" .. name]
			for _, fn in ipairs(w.callbacks["HUDini_" .. k]) do fn() end
			H.eq(w.notified["HUDini_" .. name], before + 1, k .. " repaints " .. name)
		end
		local total = 0
		for _, n in pairs(w.notified) do total = total + n end
		for _, fn in ipairs(w.callbacks["HUDini_" .. name]) do fn() end
		local after = 0
		for _, n in pairs(w.notified) do after = after + n end
		H.eq(after, total, name .. "'s own callback repaints no other row")
	end
end)

--------------------------------------------------------------------------------
-- The Style dropdown (TICK-0016)
--------------------------------------------------------------------------------

local FIVE = { "showXP", "showTargetPower", "showFeed", "feedQuestProgress", "feedUpgrade" }

local function Values(choices)
	local out = {}
	for _, c in ipairs(choices()) do out[#out + 1] = c[1] end
	return table.concat(out, ", ")
end

-- The first row under More on the first page.
local function StyleRow(w)
	local more
	for _, r in ipairs(w.pages["Whole HUD"]) do
		if more then return r end
		more = r.advanced
	end
end

H.test("Style is the first row under More on the first page, a proxy that saves nothing", function()
	local w = ClassWorld("MAGE")
	local first = StyleRow(w)
	H.eq(first.variable, "HUDini_style", "the first row")
	H.ok(first.choices, "it is a dropdown")
	H.ok(w.vars.HUDini_style.proxy, "a proxy")
	H.eq(w.env.HUDiniDB.style, nil, "no style name is saved")
end)

H.test("Style shows the matching style, or Custom, and lists Custom only then", function()
	local w = ClassWorld("MAGE")
	local db, style = w.env.HUDiniDB, w.vars.HUDini_style
	local choices = StyleRow(w).choices
	H.eq(style.get(), "standard", "a new install is Standard")
	H.eq(Values(choices), "minimal, standard, leveling", "no Custom while a style matches")
	for _, c in ipairs(choices()) do H.ok(c[3] and c[3] ~= "", c[1] .. " has a choice tooltip") end
	db.showXP = false
	H.eq(style.get(), "custom", "one of the five changed by hand")
	H.eq(Values(choices), "minimal, standard, leveling, custom", "Custom is listed while it is true")
end)

H.test("Run setup: the first row of About, a button that closes the options, opens setup and saves nothing", function()
	local w, ns = ClassWorld("MAGE")
	local row = w.pages.About[1]
	H.eq(row.name, "Run setup")
	H.eq(row.button, "Start")
	H.eq(row.tooltip, "Open setup from the beginning, keeping your current choices.", "the tooltip")
	local opened, applies = 0, 0
	ns.OpenSetup = function(...)
		opened = opened + 1
		H.eq(select("#", ...), 0, "setup opens on page 1: no argument")
	end
	rawset(ns.HUDini, "QueueApply", function() applies = applies + 1 end)
	ns.OpenOptions()
	local before = #w.writes
	row.click()
	H.eq(opened, 1, "a click opens setup once")
	H.ok(not ns.OptionsShown(), "and the options make room for it")
	H.eq(#w.writes, before, "a click saves nothing")
	H.eq(applies, 0, "a click queues no apply")
end)

H.test("Minimap button: a row of About, on by default, and a change applies", function()
	local w, ns = ClassWorld("MAGE")
	local row, v = w.pages.About[3], w.vars.HUDini_minimapButton
	H.eq(row.variable, "HUDini_minimapButton", "the third row is the minimap button checkbox")
	H.eq(v.label, "Minimap button", "the label")
	H.eq(row.tooltip, "Show HUDini's minimap button. Left-click for Options; right-click for setup. You can also use /hud or /hud setup.", "the tooltip, as in copy-sheet.md")
	H.eq(v.key, "minimapButton", "it saves minimapButton")
	H.eq(v.tbl, w.env.HUDiniDB, "in HUDiniDB")
	H.eq(ns.defaults.minimapButton, true, "Defaults turns it on")
	H.eq(w.pages.About[2].name, "About HUDini", "About HUDini is over it")
	local applies = 0
	rawset(ns.HUDini, "QueueApply", function() applies = applies + 1 end)
	H.eq(#(w.callbacks.HUDini_minimapButton or {}), 1, "one change callback")
	w.callbacks.HUDini_minimapButton[1]()
	H.eq(applies, 1, "a change queues an apply, which shows or hides the button")
end)

H.test("Flair: the last row of About: Light, Modest and Full", function()
	local w = ClassWorld("MAGE")
	local rows = w.pages.About
	local row, f = rows[#rows], w.vars.HUDini_flair
	H.eq(row.variable, "HUDini_flair", "Flair is the last row")
	H.eq(f.label, "Guide's flair", "the label")
	H.eq(row.tooltip, "Choose brief, conversational, or more theatrical explanations. Features behave the same at every level.", "the tooltip")
	H.eq(Values(row.choices), "0, 1, 2", "the values")
	local names, tips = {}, {}
	for _, c in ipairs(row.choices()) do names[#names + 1], tips[#tips + 1] = c[2], c[3] end
	H.eq(table.concat(names, ", "), "Light, Modest, Full", "the names")
	local T = w.ns.TEXT[0]
	H.eq(table.concat(tips, " / "), table.concat({ T["opt.flair.0.tip"], T["opt.flair.1.tip"], T["opt.flair.2.tip"] }, " / "),
		"the tooltips: what each level does")
	for level = 0, 2 do
		H.ok(tips[level + 1] ~= T["flair." .. level .. ".tip"], "not setup's page 1 line at level " .. level)
	end
	H.eq(f.default, 0, "Defaults sets Light")
end)

H.test("Flair: shows the level HUDini reads, and a pick saves it and prints at that level", function()
	local w, ns = ClassWorld("MAGE")
	local db, f = w.env.HUDiniDB, w.vars.HUDini_flair
	H.eq(f.get(), 0, "a new install: Light")
	f.set(2)
	H.eq(db.flair, 2, "Full is saved")
	H.eq(ns.Text("why.unlocked"), ns.TEXT[2]["why.unlocked"], "the next line is at Full")
	f.set(1)
	H.eq(f.get(), 1, "Modest")
	for _, bad in ipairs({ 5, -1, "2", 1.5 }) do
		db.flair = bad
		H.eq(f.get(), 0, "a saved " .. tostring(bad) .. " shows as Light")
	end
	H.eq(#(w.callbacks.HUDini_flair or {}), 1, "one change callback")
	local applies = 0
	rawset(ns.HUDini, "QueueApply", function() applies = applies + 1 end)
	w.callbacks.HUDini_flair[1]()
	H.eq(applies, 0, "a change queues no apply")
end)

-- The game calls a function default or name inside its own secure
-- settings handler, not through securecallfunction (Blizzard_Setting.lua
-- :1-17, :31-47, :337-340). HUDini's code there tainted Edit Mode: a
-- bisect named the Style dropdown's function default, 9f9cfb2 (TICK-0089).
H.test("no proxy setting has a function default or a label that is not text (TICK-0089)", function()
	for _, class in ipairs({ "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST",
		"SHAMAN", "MAGE", "WARLOCK", "DRUID" }) do
		local w = PanelWorld(class)
		local bad, n = {}, 0
		for name, v in pairs(w.vars) do
			if v.proxy then
				n = n + 1
				if type(v.default) == "function" then bad[#bad + 1] = name .. " default" end
				if type(v.label) ~= "string" then bad[#bad + 1] = name .. " label" end
			end
		end
		table.sort(bad)
		H.eq(n > 10, true, class .. ": the proxy settings were registered")
		H.eq(table.concat(bad, ", "), "", class .. ": proxy settings with a function default or a label not text")
	end
end)

H.test("the Style row has no default, so Defaults applies no style", function()
	local w = ClassWorld("MAGE")
	local db, style = w.env.HUDiniDB, w.vars.HUDini_style
	H.eq(style.default, nil, "no default: SetValueToDefault returns false")
	for _, name in ipairs({ "minimal", "leveling", "standard" }) do
		style.set(name)
		H.eq(style.get(), name, name .. ": the row shows the style")
	end
	db.feedUpgrade = true
	H.eq(style.get(), "custom", "Custom")
end)

H.test("picking a style writes its five settings and repaints their rows", function()
	local w = ClassWorld("MAGE")
	local db, ns, style = w.env.HUDiniDB, w.ns, w.vars.HUDini_style
	for _, name in ipairs({ "minimal", "leveling", "standard" }) do
		local before = {}
		for _, k in ipairs(FIVE) do before[k] = w.notified["HUDini_" .. k] end
		style.set(name)
		H.eq(style.get(), name, name .. " shows as picked")
		for _, k in ipairs(FIVE) do
			H.eq(db[k], ns.styles[name][k], name .. " sets " .. k)
			H.eq(w.notified["HUDini_" .. k], before[k] + 1, name .. " repaints the " .. k .. " row")
		end
	end
	local scale, notified = db.scale, w.notified.HUDini_showXP
	db.showXP = false
	style.set("custom")
	H.eq(db.showXP, false, "Custom changes nothing")
	H.eq(w.notified.HUDini_showXP, notified, "Custom repaints nothing")
	H.eq(db.scale, scale, "a style leaves the scale alone")
end)

H.test("a row a style sets repaints Style, and Style's own change repaints nothing", function()
	local w = ClassWorld("MAGE")
	for _, k in ipairs(FIVE) do
		local before = w.notified.HUDini_style
		for _, fn in ipairs(w.callbacks["HUDini_" .. k]) do fn() end
		H.eq(w.notified.HUDini_style, before + 1, k .. " repaints Style")
	end
	local before = w.notified.HUDini_style
	for _, fn in ipairs(w.callbacks.HUDini_scale) do fn() end
	H.eq(w.notified.HUDini_style, before, "Scale is not a style row")
	local total = 0
	for _, n in pairs(w.notified) do total = total + n end
	for _, fn in ipairs(w.callbacks.HUDini_style) do fn() end
	local after = 0
	for _, n in pairs(w.notified) do after = after + n end
	H.eq(after, total, "Style's own callback repaints no row")
end)

--------------------------------------------------------------------------------
-- What is saved for your class (TICK-0018)
--------------------------------------------------------------------------------

local AMMO_CLASS = { HUNTER = true, WARRIOR = true, ROGUE = true }

local CLASS_ROWS = { "HUDini_class_resource", "HUDini_class_resourceStacks" }

-- A Mage with these spells on its action bars. Counterspell is ID 2139.
local function MageWorld(bars)
	local w, ns = ClassWorld("MAGE")
	ns.ActionBarSpells = function() return bars or { "Arcane Missiles", "Counterspell", "Fireball" } end
	ns.KnownSpell = function() return false end
	w.env.C_Spell.GetSpellName = function(id) return id == 2139 and "Counterspell" or nil end
	return w, ns, w.env.HUDiniDB.classes.MAGE
end

-- A Mage with the sound API's list and defaults (TICK-0167), stubbed
-- before the panel is built; w.played lists each sound played.
local function SoundWorld()
	-- The defaults are read when the page is built, so they go in first;
	-- the addon's own list and player, if any, load over the stubs, so
	-- those go in again after.
	local played = {}
	local function Stub(w)
		w.ns.SoundKeys = function() return { "readyCheck", "raidWarning", "mapPing" } end
		w.ns.READY_SOUND_DEFAULT, w.ns.MISSING_SOUND_DEFAULT = "readyCheck", "raidWarning"
		w.ns.PlaySoundChoice = function(k) played[#played + 1] = k; return 1 end
	end
	local p, ns = ClassWorld("MAGE", nil, Stub)
	Stub(p)
	p.played = played
	return p, ns
end

-- The row of one setting saved for your class: an alert's spell is with its
-- alert, on the Alerts page; the resource is on the You page.
local function ClassRow(w, variable)
	for _, page in ipairs({ "Reminders", "You" }) do
		for _, r in ipairs(w.pages[page]) do
			if r.variable == variable then return r end
		end
	end
end

-- The Alerts page's sound picker row with this text, in its own card: more
-- than one card has a row named Sound (TICK-0233).
local CARD = { ["opt.class.keepUpSound"] = "buffs", ["opt.class.sound.weaponBuff"] = "buffs",
	["opt.class.sound.interrupt"] = "interrupt", ["opt.class.sound.purge"] = "purge" }

local function SoundRow(w, key)
	local T, head = w.ns.TEXT[0], nil
	for _, r in ipairs(w.pages.Reminders) do
		if r.header then head = r.header end
		if r.sound and r.name == T[key] and head == T["opt.head." .. (CARD[key] or "dispel")] then return r end
	end
end

local function Labels(choices)
	local out = {}
	for _, c in ipairs(choices()) do out[#out + 1] = c[2] end
	return table.concat(out, ", ")
end

-- Each alert is whole, in one section: its box, its spell, its sound.
H.test("Alerts: one section for each alert, with its box, its spell and its sound, on every class", function()
	for _, class in ipairs(CLASSES) do
		local w = PanelWorld(class)
		local ns, T = w.ns, w.ns.TEXT[0]
		local has = {}
		for _, a in ipairs(ns.ClassAlertSounds()) do has[a.dispel or a.alert] = true end
		local want = {}
		local function Section(head) want[#want + 1] = "[" .. T["opt.head." .. head] .. "]" end
		local function Add(...) for _, v in ipairs({ ... }) do want[#want + 1] = v end end
		local function Sound(name) if has[name] then Add(T["opt.class.sound." .. name]) end end
		-- An alert your class has no ability for goes to the end, under More.
		local card = {
			interrupt = function()
				Section("interrupt"); Add("HUDini_glowOnKickable", "HUDini_class_interrupt"); Sound("interrupt")
			end,
			dispel = function()
				Section("dispel"); Add("HUDini_warnDispel")
				for _, kind in ipairs(ns.DISPEL_TYPES) do Add("HUDini_class_dispel_" .. kind); Sound(kind) end
			end,
			purge = function() Section("purge"); Add("HUDini_showPurgeable", "HUDini_class_purge"); Sound("purge") end,
		}
		local later = {}
		for _, key in ipairs({ "interrupt", "dispel", "purge" }) do
			if ns.ClassDefault(key) then card[key]() else later[#later + 1] = key end
		end
		Section("buffs"); Add("HUDini_warnKeepUp", "HUDini_class_keepUp")
		if ns.ClassDefault("shield") then Add("HUDini_warnShield") end
		Add("HUDini_warnOwnBuff", T["opt.class.keepUpSound"], "HUDini_class_keepUpRepeat")
		if ns.HasWeaponBuffAlert() then Add("HUDini_class_weaponBuffAlert", T["opt.class.sound.weaponBuff"]) end
		-- Only a class that can use a bow, gun or crossbow gets the ammo row
		-- (TICK-0241); only one with a pet gets the pet row (TICK-0192).
		if AMMO_CLASS[class] then Section("ammo"); Add("HUDini_class_ammo") end
		if type(ns.PetAlertData()) == "table" then
			if not AMMO_CLASS[class] then Section("pet") end
			Add("HUDini_class_pet")
		end
		Section("pull"); Add("HUDini_class_pullSpell", T["opt.class.sound.pullIn"], T["opt.class.sound.pullOut"])
		Section("alertsForEveryClass"); Add("HUDini_warnTargetBuff", "HUDini_warnRacial", "HUDini_warnNoBait")
		Section("soundAlerts"); Add(T["opt.sound.combatStart"], T["opt.sound.combatEnd"], T["opt.sound.lowHealth"], "HUDini_soundLowHealthAt")
		if w.env.tContains(ns.ClassPowerKeys(), "mana") then Add(T["opt.sound.lowMana"], "HUDini_soundLowManaAt") end
		Add(T["opt.sound.honorKill"])
		Section("advanced"); Add(T["opt.trackedBuffs.button"])
		for _, key in ipairs(later) do card[key]() end
		local got = {}
		for _, r in ipairs(w.pages.Reminders) do
			got[#got + 1] = r.header and "[" .. r.header .. "]" or r.variable or r.button or r.name
			if r.row then
				H.ok(r.tooltip and r.tooltip ~= "", class .. ": " .. got[#got] .. " has a tooltip")
			end
		end
		H.eq(table.concat(got, ", "), table.concat(want, ", "), class)
	end
end)

H.test("Alerts: no section has more than 10 rows", function()
	for _, class in ipairs(CLASSES) do
		local w = PanelWorld(class)
		local head, n = nil, 0
		for _, r in ipairs(w.pages.Reminders) do
			if r.header then head, n = r.header, 0 else n = n + 1 end
			H.ok(n <= 10, class .. ": " .. tostring(head) .. " has more than 10 rows")
		end
	end
end)

H.test("Alerts: a spell row lists Class default, None, the action-bar spells, then your pick", function()
	local w, ns, mine = MageWorld()
	local D, N = ns.PICK_DEFAULT, ns.PICK_NONE
	local interrupt = ClassRow(w, "HUDini_class_interrupt").choices
	H.eq(Values(interrupt), D .. ", " .. N .. ", Arcane Missiles, Counterspell, Fireball", "the interrupt choices")
	H.eq(Labels(interrupt), "Class default: Counterspell, None, Arcane Missiles, Counterspell, Fireball", "their labels")
	H.eq(Labels(ClassRow(w, "HUDini_class_dispel_Curse").choices):match("^[^,]*"), "Class default: Remove Lesser Curse", "Curse")
	H.eq(Labels(ClassRow(w, "HUDini_class_dispel_Poison").choices):match("^[^,]*"), "Class default: none", "Poison: none in the class file")
	H.eq(Labels(ClassRow(w, "HUDini_class_purge").choices):match("^[^,]*"), "Class default: Spellsteal", "Enemy buffs you can remove")
	H.eq(Labels(ClassRow(w, "HUDini_class_keepUp").choices):match("^[^,]*"), "Class default: not yet learned", "Combat buff, none known")
	ns.KnownSpell = function(spell) return spell == "Mana Shield" end
	H.eq(Labels(ClassRow(w, "HUDini_class_keepUp").choices):match("^[^,]*"), "Class default: Mana Shield", "Combat buff, the first known")
	H.eq(Labels(ClassRow(w, "HUDini_class_resource").choices):match("^[^,]*"), "Class default: none", "Resource: a mage has none")

	-- A pick saves the name; one off the bars stays listed, an ID with its name.
	w.vars.HUDini_class_interrupt.set("Fireball")
	H.eq(mine.interrupt, "Fireball", "a pick saves the name")
	H.eq(w.vars.HUDini_class_interrupt.get(), "Fireball", "and shows as picked")
	mine.interrupt = 2139
	H.eq(Labels(interrupt), "Class default: Counterspell, None, Arcane Missiles, Counterspell, Fireball, 2139 (Counterspell)", "an ID")
	mine.interrupt = "Frostbolt"
	H.eq(Labels(interrupt):match("[^,]*$"), " Frostbolt", "a spell taken off the bars")
	w.vars.HUDini_class_interrupt.set(N)
	H.eq(mine.interrupt, false, "None")
	H.eq(Values(interrupt), D .. ", " .. N .. ", Arcane Missiles, Counterspell, Fireball", "None is not listed twice")
	w.vars.HUDini_class_interrupt.set(D)
	H.eq(mine.interrupt, nil, "Class default clears the pick")
end)

-- TICK-0094 (D-019): an action-bar spell says nothing about its buff's
-- stacks, so Resource lists only the buffs HUDini saw stack on you.
H.test("You: Resource lists no action-bar spell, only the buffs seen to stack, then your pick", function()
	local w, ns, mine = MageWorld()
	local D, N = ns.PICK_DEFAULT, ns.PICK_NONE
	local resource = ClassRow(w, "HUDini_class_resource").choices
	H.eq(Values(resource), D .. ", " .. N, "none seen yet: Class default and None only")
	mine.stackBuffs = { ["Clearcasting"] = 2, ["Arcane Blast"] = 4, ["Zeal"] = 3,
		["Kindling"] = 5, ["Enrage"] = 2, ["Tidal Wave"] = 2, ["Bloodlust Stack"] = 10 }
	H.eq(Values(resource), D .. ", " .. N .. ", Arcane Blast, Bloodlust Stack, Clearcasting, Enrage, Kindling, Tidal Wave, Zeal",
		"the buffs seen to stack, A to Z")
	mine.stackBuffs = { ["Clearcasting"] = 2, ["Arcane Blast"] = 4 }
	H.eq(Values(ClassRow(w, "HUDini_class_interrupt").choices), D .. ", " .. N .. ", Arcane Missiles, Counterspell, Fireball",
		"the other rows still list the action-bar spells")
	-- A pick from before stays listed, so it is not lost without a word.
	mine.resource = { aura = "Fireball", max = 5 }
	H.eq(Values(resource), D .. ", " .. N .. ", Arcane Blast, Clearcasting, Fireball", "an old pick comes last")
end)

H.test("Alerts: a saved spell ID shows as typed when its name is secret or the game throws", function()
	local w, ns, mine = MageWorld()
	local interrupt = ClassRow(w, "HUDini_class_interrupt").choices
	mine.interrupt = 2139
	w.env.C_Spell.GetSpellName = function() return "SecretName" end
	ns.IsSecret = function(v) return v == "SecretName" end
	local ok, labels = pcall(Labels, interrupt)
	H.ok(ok, "a secret name: no error")
	H.eq(ok and labels:match("[^,]*$"), " 2139", "a secret name: the ID only")
	w.env.C_Spell.GetSpellName = function() error("not now") end
	ok, labels = pcall(Labels, interrupt)
	H.ok(ok, "the game throws: no error")
	H.eq(ok and labels:match("[^,]*$"), " 2139", "the game throws: the ID only")
end)

H.test("Alerts: a list shows as typed, and a power as the game names it", function()
	local w, ns = ClassWorld("WARRIOR")
	ns.ActionBarSpells = function() return { "Heroic Strike" } end
	local mine = w.env.HUDiniDB.classes.WARRIOR
	local interrupt = ClassRow(w, "HUDini_class_interrupt").choices
	H.eq(Labels(interrupt), "Class default: Pummel, Shield Bash, None, Heroic Strike", "the class file's list")
	mine.interrupt = { "Pummel", "Shield Bash" }
	H.eq(Labels(interrupt), "Class default: Pummel, Shield Bash, None, Heroic Strike, Pummel, Shield Bash", "a saved list, never a table")
	H.ok(not Labels(interrupt):find("table:"), "no raw table")

	local w2, ns2 = ClassWorld("ROGUE")
	ns2.ActionBarSpells = function() return {} end
	w2.env.COMBO_POINTS = "Combo Points"
	H.eq(Labels(ClassRow(w2, "HUDini_class_resource").choices), "Class default: Combo Points, None", "a Rogue's resource")
	local w3, ns3 = ClassWorld("HUNTER")
	ns3.ActionBarSpells = function() return {} end
	H.eq(Labels(ClassRow(w3, "HUDini_class_interrupt").choices), "Class default: none, None", "no interrupt in the class file")
end)

H.test("each class pick: each row's default is Class default, so Defaults resets this class only", function()
	local w, ns, mine = MageWorld()
	local db = w.env.HUDiniDB
	local PICKS = { "HUDini_class_interrupt", "HUDini_class_dispel_Curse", "HUDini_class_dispel_Poison",
		"HUDini_class_dispel_Disease", "HUDini_class_dispel_Magic", "HUDini_class_purge",
		"HUDini_class_keepUp", "HUDini_class_resource", "HUDini_class_resourceStacks" }
	db.classes.WARRIOR = { interrupt = "Pummel" }
	for _, v in ipairs({ "interrupt", "purge", "keepUp", "resource", "dispel_Curse", "dispel_Magic" }) do
		w.vars["HUDini_class_" .. v].set("Fireball")
	end
	w.vars.HUDini_class_resourceStacks.set(8)
	H.eq(mine.resource.max, 8, "stacks saved")
	-- What a page's Defaults does: the setter, for each row off its default.
	for _, name in ipairs(PICKS) do
		local v = w.vars[name]
		if v then
			-- A nil default: SetValueToDefault returns false, no setter.
			if v.default ~= nil and v.get() ~= v.default then v.set(v.default) end
		end
	end
	for _, v in ipairs({ "interrupt", "purge", "keepUp", "resource", "dispel" }) do
		H.eq(mine[v], nil, v .. " back to Class default")
	end
	H.eq(db.classes.WARRIOR.interrupt, "Pummel", "another class keeps its pick")
	for _, name in ipairs(PICKS) do
		local v = w.vars[name]
		H.ok(v, name .. ": the setting")
		if name ~= "HUDini_class_resourceStacks" then
			H.eq(v.default, ns.PICK_DEFAULT, name .. ": the default")
		end
	end
	H.eq(w.vars.HUDini_class_keepUpSound.default, "off", "Sound when a buff is missing: Off by default")
	local stacks = w.vars.HUDini_class_resourceStacks
	H.eq(stacks.default, nil, "Stacks to fill: no default, so Defaults calls no setter")
	mine.resource = { aura = "Fireball", max = 7 }
	H.eq(stacks.get(), 7, "it keeps its value")
end)

H.test("You: Stacks to fill is gray unless Resource is a spell you picked", function()
	local w, ns, mine = MageWorld()
	local row = ClassRow(w, "HUDini_class_resourceStacks")
	local stacks, resource = w.vars.HUDini_class_resourceStacks, w.vars.HUDini_class_resource
	H.ok(row.when, "it has a gray predicate")
	H.eq(row.when(), false, "Class default: gray")
	H.eq(stacks.get(), 5, "it shows 5")
	local before = w.notified.HUDini_class_resourceStacks
	resource.set("Arcane Missiles")
	H.eq(row.when(), true, "a picked spell: active")
	H.eq(w.notified.HUDini_class_resourceStacks, before + 1, "the pick repaints Stacks to fill")
	stacks.set(12)
	H.eq(mine.resource.max, 12, "the stacks are saved")
	stacks.set(30)
	H.eq(mine.resource.max, 20, "at most 20")
	resource.set(ns.PICK_NONE)
	H.eq(row.when(), false, "None: gray")
	H.eq(w.notified.HUDini_class_resourceStacks, before + 2, "None repaints it too")
end)

H.test("a class pick applies once, and repaints no other row", function()
	local w = MageWorld()
	for _, name in ipairs(CLASS_ROWS) do
		if w.vars[name] then
			-- Resource also writes its look row's tooltip (TICK-0225).
			local want = name == "HUDini_class_resource" and 2 or 1
			H.eq(#w.callbacks[name], want, name .. ": one callback, the Apply")
		end
	end
	local total = 0
	for _, n in pairs(w.notified) do total = total + n end
	w.vars.HUDini_class_interrupt.set("Fireball")
	w.vars.HUDini_class_dispel_Curse.set("Fireball")
	for _, fn in ipairs(w.callbacks.HUDini_class_interrupt) do fn() end
	local after = 0
	for _, n in pairs(w.notified) do after = after + n end
	H.eq(after, total, "no row repainted")
end)

H.test("Alerts: Forget tracked buffs clears this class's tracked buffs only", function()
	local w = MageWorld()
	local db = w.env.HUDiniDB
	db.classes.MAGE.buffSpells = { ["Arcane Intellect"] = true, ["Frost Armor"] = true }
	db.classes.PRIEST = { buffSpells = { ["Inner Fire"] = true } }
	local button
	for _, r in ipairs(w.pages.Reminders) do
		if r.button == "Clear learned buffs" then button = r end
	end
	H.ok(button and button.click, "the button is there")
	local said = 0
	w.ns.Say = function() said = said + 1 end
	w.env.print = function() said = said + 1 end
	button.click()
	H.eq(next(db.classes.MAGE.buffSpells), nil, "the mage's are gone")
	H.ok(db.classes.PRIEST.buffSpells["Inner Fire"], "the priest's stay")
	H.eq(said, 0, "no chat line")
end)

H.test("the class alerts and the class resource bar: on every class, gray while it has none", function()
	local ALERTS = {
		"HUDini_glowOnKickable",
		"HUDini_warnKeepUp",
		"HUDini_warnDispel",
		"HUDini_showPurgeable",
	}
	local function Find(rows, variable)
		for _, r in ipairs(rows) do
			if r.variable == variable then return r end
		end
	end
	for _, class in ipairs(CLASSES) do
		local w = PanelWorld(class)
		for _, a in ipairs(ALERTS) do
			local r = Find(w.pages.Reminders, a)
			H.ok(r and r.when, class .. ": " .. a .. " is built, with a gray predicate")
		end
		local r = Find(w.pages.You, "HUDini_showResource")
		H.ok(r and r.when, class .. ": Class resource bar is built, with a gray predicate")
		for _, h in ipairs(w.pages.Reminders) do
			H.ok(not (h.header or ""):find("knows no alert"), class .. ": no empty-class header")
		end
	end

	-- A pick changes the gray at once, with no /reload.
	local w, ns = ClassWorld("HUNTER")
	local kick = Find(w.pages.Reminders, "HUDini_glowOnKickable")
	H.eq(kick.when(), false, "a hunter has no interrupt: gray")
	w.vars.HUDini_class_interrupt.set("Scatter Shot")
	H.eq(kick.when(), true, "a picked spell: active")
	w.vars.HUDini_class_interrupt.set(ns.PICK_NONE)
	H.eq(kick.when(), false, "None: gray")

	local m, mns = MageWorld()
	local function When(page, variable) return Find(m.pages[page], variable).when() end
	H.eq(When("Reminders", "HUDini_glowOnKickable"), true, "a mage has the interrupt alert")
	m.vars.HUDini_class_interrupt.set(mns.PICK_NONE)
	H.eq(When("Reminders", "HUDini_glowOnKickable"), false, "a saved None: gray")
	m.vars.HUDini_class_keepUp.set(mns.PICK_NONE)
	H.eq(When("Reminders", "HUDini_warnKeepUp"), false, "a combat buff None: gray")
	H.eq(When("Reminders", "HUDini_warnDispel"), true, "a mage removes curses")
	m.vars.HUDini_class_dispel_Curse.set(mns.PICK_NONE)
	H.eq(When("Reminders", "HUDini_warnDispel"), false, "every dispel type None: gray")
	m.vars.HUDini_class_dispel_Magic.set("Fireball")
	H.eq(When("Reminders", "HUDini_warnDispel"), true, "one dispel type picked: active")
	H.eq(When("You", "HUDini_showResource"), false, "a mage has no resource: gray")
	m.vars.HUDini_class_resource.set("Arcane Missiles")
	H.eq(When("You", "HUDini_showResource"), true, "a picked resource: active")
	H.eq(Find(ClassWorld("ROGUE").pages.You, "HUDini_showResource").when(), true, "a rogue has combo points")
end)

H.test("a gray row's tooltip names the switch to turn on, one at a time", function()
	local w, ns = ClassWorld("MAGE")
	local db, T = w.env.HUDiniDB, ns.TEXT[0]
	local function Tip(page, key)
		ns.RetextFlairTips() -- each Apply calls it
		for _, r in ipairs(w.pages[page]) do
			if r.variable == "HUDini_" .. key then return r.tooltip end
		end
	end
	local function Reason(key) return "\n\n" .. T["opt.turnOnFirst"]:format(T["opt." .. key]) end
	local plain = T["opt.warnKeepUp.tip"]
	H.eq(Tip("Reminders", "warnKeepUp"), plain, "a live row: its text alone")
	db.showHealth = false
	H.eq(Tip("Reminders", "warnKeepUp"), plain .. Reason("showHealth"), "gray: the health bar first")
	db.showHealth = true
	H.eq(Tip("Reminders", "warnKeepUp"), plain, "live again: the reason goes")
	w.vars.HUDini_class_keepUp.set(ns.PICK_NONE)
	H.eq(Tip("Reminders", "warnKeepUp"), plain, "gray for a spell: no switch to name")

	-- Two switches off: one, then the other.
	local cast = T["opt.castAlpha.tip"]
	db.showTargetCast, db.showPower, db.showPlayerCast = false, false, false
	H.eq(Tip("Whole HUD", "castAlpha"), cast .. Reason("showPower"), "the first that is off")
	db.showPower = true
	H.eq(Tip("Whole HUD", "castAlpha"), cast .. Reason("showPlayerCast"), "then the next")
	db.showPlayerCast = true
	H.eq(Tip("Whole HUD", "castAlpha"), cast, "live")
end)

H.test("a row that starts gray says why with no change made", function()
	local w, ns = ClassWorld("MAGE")
	local T = ns.TEXT[0]
	for _, r in ipairs(w.pages.Extras) do
		if r.variable == "HUDini_cursorRingSize" then
			H.eq(r.tooltip, T["opt.cursorRingSize.tip"] .. "\n\n" .. T["opt.turnOnFirst"]:format(T["opt.cursorRing"]), "the ring is off at the start")
			return
		end
	end
	error("no ring size row")
end)

H.test("Alerts: Defaults gives Sound when a buff is missing back to the class's start", function()
	-- A Mage whose class file starts the sound on (keepUpSoundOn).
	local w = ClassWorld("MAGE", nil, function(w)
		local load = w.load
		w.load = function(self, ...)
			local ns = load(self, ...)
			local mage = H.copy(Classes.profiles.MAGE)
			mage.keepUpSoundOn = true
			ns.RegisterClass("MAGE", mage)
			return ns
		end
	end)
	local ns, v = w.ns, w.vars.HUDini_class_keepUpSound
	H.eq(v.default, ns.MISSING_SOUND_DEFAULT, "a class whose sound starts on: Raid warning is the default")
	ns.SetKeepUpSound({ key = "mapPing", volume = 50 })
	v.set(v.default)
	H.eq(ns.ClassDB().keepUpSound, true, "Defaults saves the start: the default sound at full volume")
	v.set("off")
	H.eq(ns.ClassDB().keepUpSound, false, "Off saves false")
	-- A class whose sound starts off: Off is the default (MageWorld's file).
	local _, mns = MageWorld()
	H.eq(mns.ClassDefault("keepUpSoundOn"), nil, "the fixture's Mage starts it off")
end)

H.test("Alerts: Sound when a buff is missing, a sound picker, gray unless a buff reminder can show", function()
	local w, ns = MageWorld()
	local T = ns.TEXT[0]
	local row = SoundRow(w, "opt.class.keepUpSound")
	H.ok(row, "a sound picker row (TICK-0233)")
	H.eq(row.tooltip, T["opt.class.keepUpSound.tip"], "the row's tip")
	H.eq(type(row.tooltip), "string", "a plain string, as the settings search reads it")
	local bind = row.sound
	H.eq(bind.default, "raidWarning", "Raid warning is its default")
	H.eq(bind.withOff, true, "Off is in the list")
	H.eq(bind.label, T["opt.class.keepUpSound"], "the picker's tooltip title")
	H.eq(bind.tip, T["opt.class.keepUpSound.tip"], "and body")
	H.ok(row.when, "the label grays")
	H.eq(row.when, bind.enabled, "with the rule that grays the picker")

	-- A Shaman has no combat buff: Lightning Shield is a personal buff.
	for _, class in ipairs({ "SHAMAN", "MAGE" }) do
		local p = ClassWorld(class)
		local db = p.env.HUDiniDB
		local when = SoundRow(p, "opt.class.keepUpSound").sound.enabled
		db.showHealth, db.warnOwnBuff, db.warnKeepUp = true, true, false
		H.eq(when(), true, class .. ": the personal buff reminder on: active")
		db.warnOwnBuff, db.warnKeepUp = false, true
		H.eq(when(), true, class .. ": the combat buff reminder on: active")
		db.warnKeepUp = false
		-- The shield row (TICK-0260) counts only with a shield list: the
		-- test profiles have none, so the Mage gets the live file's here.
		db.warnShield = true
		H.eq(when(), false, class .. ": only the shield reminder on, no shield list: gray")
		local default = p.ns.ClassDefault
		p.ns.ClassDefault = function(key)
			if key == "shield" then return { "Ice Barrier", "Mana Shield" } end
			return default(key)
		end
		H.eq(when(), true, class .. ": only the shield reminder on, with a shield list: active")
		p.ns.ClassDefault = default
		db.warnShield = false
		H.eq(when(), false, class .. ": the three reminders off: gray")
		db.warnOwnBuff, db.showHealth = true, false
		H.eq(when(), false, class .. ": Show your health off: gray")
	end

	-- The picker repaints when a setting of its gray rule changes.
	local repaints = 0
	ns.RepaintSoundPickers = function() repaints = repaints + 1 end
	for _, key in ipairs({ "showHealth", "warnOwnBuff", "warnKeepUp", "warnShield" }) do
		local before = repaints
		for _, fn in ipairs(w.callbacks["HUDini_" .. key]) do fn() end
		H.eq(repaints, before + 1, key .. ": the picker repaints")
	end

	-- The picker reads and writes the saved choice through Alerts/.
	local saved = false
	ns.GetKeepUpSoundValue = function() return saved end
	ns.SetKeepUpSound = function(v) saved = v; return true end
	H.eq(bind.get(), false, "Off")
	local c = { key = "mapPing", volume = 50 }
	bind.set(c)
	H.eq(saved, c, "a pick saves the choice, with its volume")
	H.eq(bind.get(), c, "and reads it back")
	bind.set(nil)
	H.eq(saved, false, "Off saves false")

	-- The proxy setting stays, for Defaults and HUDini setup's repaint by
	-- name; a change repaints the picker.
	local v = w.vars.HUDini_class_keepUpSound
	H.ok(v, "the setting stays")
	ns.GetKeepUpSoundChoice = function() return "off" end
	H.eq(v.get(), "off", "reads Off")
	v.set("off")
	H.eq(saved, "off", "Defaults writes Off through ns.SetKeepUpSound")
	local before = repaints
	for _, fn in ipairs(w.callbacks.HUDini_class_keepUpSound) do fn() end
	H.eq(repaints, before + 1, "a change repaints the picker")

	-- A flair change retexts the row and the picker's tooltip.
	w.env.HUDiniDB.flair = 2
	ns.RetextFlairTips()
	H.eq(row.tooltip, ns.TEXT[2]["opt.class.keepUpSound.tip"], "the row's tip at Full")
	H.eq(bind.tip, ns.TEXT[2]["opt.class.keepUpSound.tip"], "the picker's tip at Full")
end)

H.test("every sound has a name at every flair level, not a raw key", function()
	-- The names are built at run time ("sound." .. key), so the locale
	-- check cannot see them. The eight keys of TICK-0167, and the list the
	-- code offers once it exists.
	local w = ClassWorld("MAGE")
	local keys = { "readyCheck", "raidWarning", "mapPing", "whisper", "bossEmote", "alarmClock", "pvpQueue", "coins" }
	for _, k in ipairs(w.ns.SoundKeys and w.ns.SoundKeys() or {}) do keys[#keys + 1] = k end
	for level = 0, 2 do
		w.env.HUDiniDB.flair = level
		for _, k in ipairs(keys) do
			local name = w.ns.Text("sound." .. k)
			H.ok(name ~= "sound." .. k and name ~= "", "level " .. level .. ": " .. k .. " has a name")
		end
	end
end)

H.test("Your spells: no Bell sound row; each cooldown row picks its own sound (TICK-0203)", function()
	local m, mns = SoundWorld()
	H.eq(m.vars.HUDini_class_readySound, nil, "no Bell sound row")
	local saved = {}
	mns.GetCooldownSound = function(spell) return saved[spell] or "off" end
	mns.SetCooldownSound = function(spell, key)
		if key == mns.GetCooldownSound(spell) then return false end
		saved[spell] = key
		return true
	end
	mns.KnownSpell = function(spell) return spell == "Evocation" or spell == "Cold Snap" end
	mns.AddMoreSpellRows()
	local evo, snap = m.vars.HUDini_class_cooldown_Evocation_sound, m.vars.HUDini_class_cooldown_ColdSnap_sound
	H.ok(evo and snap, "a sound setting for each spell, for HUDini setup's repaint")
	H.eq(evo.get(), "off", "off at the start")
	evo.set("mapPing")
	H.eq(saved.Evocation, "mapPing", "it saves through ns.SetCooldownSound")
	H.eq(evo.get(), "mapPing", "and reads back")
	H.eq(snap.get(), "off", "the other spell keeps its own sound")
end)

H.test("Your spells: each cooldown row has a sound picker (TICK-0233)", function()
	local w, ns = MageWorld()
	ns.KnownSpell = function(spell) return spell == "Evocation" end
	ns.AddMoreSpellRows()
	local row
	for _, r in ipairs(w.pages["Your spells"]) do
		if r.grid and r.name == "Evocation" then row = r end
	end
	H.ok(row, "the Evocation row")
	local saved = false
	ns.GetCooldownSoundValue = function(spell) return spell == "Evocation" and saved or false end
	ns.SetCooldownSound = function(spell, pick) if spell == "Evocation" then saved = pick end return true end
	local T, bind = ns.TEXT[0], row.soundBind
	H.eq(bind.default, "readyCheck", "Ready check is its default")
	H.eq(bind.withOff, true, "Off is in the list")
	H.eq(bind.label, T["opt.cd.sound"], "the column's name is its tooltip title")
	H.eq(bind.tip, T["opt.cd.sound.tip"], "and the column's tip its body")
	H.eq(bind.enabled, nil, "never gray")
	local c = { key = "mapPing", volume = 75 }
	bind.set(c)
	H.eq(saved, c, "a pick saves the choice, with its volume, for this spell")
	H.eq(bind.get(), c, "and reads it back")
	bind.set(nil)
	H.eq(saved, false, "Off saves false")
end)

-- TICK-0025: every word in the panel comes from Locales/enUS.lua. A key
-- with no text comes back as the key, so a raw key on screen is a gap.
local function LooksLikeKey(s)
	return type(s) == "string" and s:match("^%l%w*%.[%w._]+$") ~= nil
end

H.test("no page, row, header, button or choice shows a raw key, at any flair level", function()
	for _, class in ipairs(CLASSES) do
		for level = 0, 2 do
			local w = PanelWorld(class)
			w.env.HUDiniDB.flair = level
			local where = class .. " flair " .. level .. ": "
			local n = 0
			local function Check(s, what)
				n = n + 1
				H.ok(not LooksLikeKey(s), where .. what .. " shows the key " .. tostring(s))
			end
			for _, page in ipairs(w.pageOrder) do
				Check(page, "a page name")
				for _, row in ipairs(w.pages[page]) do
					Check(row.header, page .. " header")
					Check(row.button, page .. " button")
					Check(row.tooltip, page .. " " .. tostring(row.variable or row.header or row.button))
					if row.choices then
						for _, c in ipairs(row.choices()) do
							Check(c[2], page .. " " .. tostring(row.variable) .. " choice")
							Check(c[3], page .. " " .. tostring(row.variable) .. " choice tooltip")
						end
					end
				end
			end
			for variable, v in pairs(w.vars) do Check(v.label, variable .. " label") end
			H.ok(n > 300, where .. n .. " texts read")
		end
	end
end)

-- TICK-0082: most tooltips have a Modest and a Full text. The Flair setter
-- writes the text at the new level into every row whose tooltip is a text
-- key, at once, also the dispel rows, whose tooltip joins in the kind.
H.test("every tooltip follows the Flair setting at once", function()
	local w, ns = ClassWorld("MAGE")
	local function At(level, key, ...)
		for l = level, 0, -1 do
			local s = ns.TEXT[l][key]
			if s then
				if select("#", ...) > 0 then return s:format(...) end
				return s
			end
		end
	end
	local function Tip(page, key)
		for _, r in ipairs(w.pages[page]) do
			if r.variable == "HUDini_" .. key then return r.tooltip end
		end
	end
	H.eq(Tip("When it shows", "showInCombat"), At(0, "opt.showInCombat.tip"), "level 0 words")
	for _, level in ipairs({ 1, 2, 0 }) do
		w.vars.HUDini_flair.set(level)
		H.eq(w.env.HUDiniDB.flair, level, "the setter saves level " .. level)
		local checked, flair = 0, 0
		for _, page in ipairs(w.pageOrder) do
			for _, r in ipairs(w.pages[page]) do
				local key = r.variable and r.variable:match("^HUDini_(.+)$")
				local tipKey = key and "opt." .. key .. ".tip"
				if tipKey and ns.TEXT[0][tipKey] then
					checked = checked + 1
					-- A gray row's tooltip goes on with the reason (below).
					local want = At(level, tipKey)
					local got = r.when and r.when() == false and r.tooltip:sub(1, #want) or r.tooltip
					H.eq(got, want, page .. " " .. key .. " at level " .. level)
					if At(level, tipKey) ~= ns.TEXT[0][tipKey] then flair = flair + 1 end
				end
			end
		end
		H.ok(checked >= 60, checked .. " rows checked at level " .. level)
		if level == 2 then H.ok(flair >= 40, flair .. " rows with a Full text") end
		H.eq(Tip("Reminders", "class_dispel_Curse"), At(level, "opt.class.dispel.tip", "Curse", "Curse", "Curse"),
			"the Curse row at level " .. level)
		if level == 2 then
			H.ok(Tip("When it shows", "showInCombat") ~= At(0, "opt.showInCombat.tip"), "level 2 words")
		end
	end
end)

-- A row that keeps its level 0 tooltip after a flair change is caught
-- here, whatever its kind (header, button, swatch, a joined-in value):
-- the panel switched to a level must read as the panel built at it.
H.test("every row's tooltip after a flair change matches a panel built at that level", function()
	for _, class in ipairs({ "MAGE", "ROGUE", "PRIEST" }) do
		local w, light = PanelWorld(class), PanelWorld(class)
		for _, level in ipairs({ 2, 1, 0 }) do
			w.vars.HUDini_flair.set(level)
			local built = PanelWorld(class, { flair = level })
			-- The kinds of row whose text changed, so the test is known to
			-- reach them: buttons, headers, swatches, setting rows.
			local kinds = {}
			for _, page in ipairs(w.pageOrder) do
				local a, b, z = w.pages[page], built.pages[page], light.pages[page]
				H.eq(#a, #b, class .. " " .. page .. ": rows at level " .. level)
				for i = 1, #a do
					local name = a[i].header or a[i].button or a[i].variable or tostring(i)
					H.eq(a[i].tooltip, b[i].tooltip, class .. " " .. page .. " " .. name .. " at level " .. level)
					if b[i].tooltip ~= z[i].tooltip then
						-- A color row is a button in this world (no CreateColorSwatch).
						local tip = tostring(z[i].tooltip)
						local kind = tip:find("^Choose .-color") and "swatch" or a[i].header and "header"
							or a[i].button and "button" or "setting"
						kinds[kind] = true
					end
				end
			end
			if level == 2 then
				for _, kind in ipairs({ "button", "swatch", "setting" }) do
					H.ok(kinds[kind], class .. ": a " .. kind .. " row has a Full text")
				end
			end
		end
	end
end)

-- One tooltip that has words at every level.
local function OneTip(w)
	for _, r in ipairs(w.pages["When it shows"]) do
		if r.variable == "HUDini_showInCombat" then return r.tooltip end
	end
end

H.test("a flair pick in HUDini setup reaches the options' flair tooltips", function()
	local w, ns = ClassWorld("MAGE")
	w:runTimers()
	local win = w.env.HUDiniSetup
	H.ok(win and win:IsShown(), "setup opens for a new player")
	H.eq(OneTip(w), ns.TEXT[0]["opt.showInCombat.tip"], "level 0 before the pick")
	local full
	for _, r in ipairs(win.parts.rows) do
		if r:IsShown() and r.name:GetText() == ns.TEXT[0]["flair.2"] then full = r end
	end
	H.ok(full, "page 1 has the Full row")
	w:Run(full, "OnClick")
	H.eq(w.env.HUDiniDB.flair, 2, "the pick saves level 2")
	H.eq(OneTip(w), ns.TEXT[2]["opt.showInCombat.tip"], "level 2 with no /reload")
end)

H.test("/hud reset settings brings the flair tooltips back to level 0", function()
	local w, ns = ClassWorld("MAGE")
	w.vars.HUDini_flair.set(2)
	H.eq(OneTip(w), ns.TEXT[2]["opt.showInCombat.tip"], "level 2 after the setter")
	w:slash("/hud reset settings")
	w:slash("/hud reset yes")
	H.eq(ns.FlairLevel(), 0, "the reset sets flair to 0")
	H.eq(OneTip(w), ns.TEXT[0]["opt.showInCombat.tip"], "level 0 after the reset")
end)

H.test("You: mana in forms is a druid's row, gray unless the power bar is on; every class has its setting", function()
	local function Row(w)
		for _, r in ipairs(w.pages.You) do
			if r.variable == "HUDini_showDruidMana" then return r end
		end
	end
	local w = ClassWorld("DRUID")
	local row = Row(w)
	H.eq(row.when(), true, "a druid with the power bar on: active")
	w.env.HUDiniDB.showPower = false
	H.eq(row.when(), false, "the power bar off: gray")
	for _, class in ipairs({ "MAGE", "PALADIN", "PRIEST", "SHAMAN", "WARLOCK", "WARRIOR" }) do
		local other = ClassWorld(class)
		H.eq(Row(other), nil, class .. ": no row")
		H.ok(other.vars.HUDini_showDruidMana, class .. ": the setting, so Put this page back reaches it")
	end
end)

-- D-024, TICK-0089: HUDini does not hide the gryphons; Edit Mode does.
H.test("Game frames: no Hide gryphons row; a note teaches Edit Mode's box", function()
	local w, ns = ClassWorld("MAGE")
	for _, page in ipairs(w.pageOrder) do
		for _, row in ipairs(w.pages[page]) do H.ok(row.variable ~= "HUDini_hideGryphons", page .. ": no Hide gryphons row") end
	end
	local rows = w.pages["Game frames"]
	H.eq(rows[#rows - 1].header, ns.TEXT[0]["opt.head.gryphons"], "its card is the last")
	H.eq(rows[#rows].kindOf, "note", "words to read, no control")
	H.ok(rows[#rows].name:find(ns.GryphonBoxName(), 1, true), "it names the box as the game does")
end)

H.test("Your spells: a cooldown row's ready glow and timer bar each save on their own, for this class only", function()
	local w = ClassWorld("SHAMAN")
	local ns = w.ns
	ns.KnownSpell = function(spell) return spell == "Mana Tide Totem" end
	ns.AddMoreSpellRows()
	local glow, bar = w.vars.HUDini_class_cooldown_ManaTideTotem_glow, w.vars.HUDini_class_cooldown_ManaTideTotem_bar
	H.ok(glow and glow.proxy and bar and bar.proxy, "Mana Tide Totem has a glow and a bar")
	local GetGlow = ns.GetCooldownGlow or ns.GetReadyAlert
	H.eq(glow.get(), false, "no glow at the start")
	H.eq(bar.get(), false, "no bar at the start")
	glow.set(true)
	H.eq(GetGlow("Mana Tide Totem"), true, "Ready glow turns the glow on")
	H.eq(ns.GetTimerBar("Mana Tide Totem"), false, "and no timer bar")
	local mine = w.env.HUDiniDB.classes.SHAMAN
	H.eq((mine.readyGlow or mine.readyAlerts)["Mana Tide Totem"], true, "saved for the Shaman")
	H.eq(glow.get(), true, "the box reads it back")
	bar.set(true)
	H.eq(GetGlow("Mana Tide Totem") and ns.GetTimerBar("Mana Tide Totem"), true, "Timer bar adds the bar, the glow stays")
	H.eq(mine.timerBars["Mana Tide Totem"], true, "and saves the bar for the Shaman")
	glow.set(false)
	H.eq(GetGlow("Mana Tide Totem"), false, "the glow turns off")
	H.eq(ns.GetTimerBar("Mana Tide Totem"), true, "the bar stays")
	H.eq(bar.get(), true, "the bar box reads it back")
	bar.set(false)
	H.eq(GetGlow("Mana Tide Totem") or ns.GetTimerBar("Mana Tide Totem"), false, "both off")
end)

-- Missing items (TICK-0182): a row only for a known spell (make, or one of
-- needs) or a saved pick, as the cooldown rows (TICK-0201). w.known[name]
-- makes a spell known; it can change after the panel is built.
local function ItemWorld(class, db)
	return ClassWorld(class, db, function(w)
		w.known = {}
		local ids, n = {}, 7000
		w.env.C_Spell.GetSpellInfo = function(name)
			if not ids[name] then n = n + 1; ids[name], ids[n] = n, name end
			return { spellID = ids[name] }
		end
		w.env.IsPlayerSpell = function(id) return w.known[ids[id]] == true end
	end)
end

-- The Your spells page as one line: a card's head by its key, "heads" for
-- the names of the columns, and each row's name.
local function Line(w)
	local key, out = {}, {}
	for _, k in ipairs({ "tankBuff", "items", "cooldowns", "execute", "debuffs", "buffTimers" }) do
		key[w.ns.TEXT[0]["opt.head." .. k]] = "[" .. k .. "]"
	end
	for _, r in ipairs(w.pages["Your spells"]) do
		out[#out + 1] = r.header and (key[r.header] or r.header) or r.kindOf == "gridhead" and "heads"
			or r.kindOf == "note" and "note" or r.name
	end
	return table.concat(out, ", ")
end

-- A page whose spells the test says: w.knows is what you know; cooldowns is
-- the class file's list. An item's spell is its name.
local function SpellWorld(class, cooldowns, items)
	local w, ns = ClassWorld(class)
	w.knows = {}
	ns.KnownSpell = function(spell) return w.knows[spell] or false end
	ns.CooldownSpells = function() return cooldowns, #cooldowns end
	ns.TimerBarSpells = function() return {} end
	ns.ExecuteSpells = function() return {} end
	ns.DebuffSpells = function() return {} end
	ns.BuffTimerSpells = function() return {} end
	ns.MissingItemRows = function()
		local out = {}
		for i, name in ipairs(items or {}) do out[i] = { key = name:gsub("%W", ""), make = name } end
		return out
	end
	ns.MissingItemKnown = function(row) return w.knows[row.make] and 1 or nil end
	ns.MissingItemName = function(row) return row.make end
	-- Learn these, then open the options.
	function w.learn(...)
		for _, spell in ipairs({ ... }) do w.knows[spell] = true end
		ns.AddMoreSpellRows()
		return Line(w)
	end
	return w, ns
end

H.test("Your spells: with no spell learned it says what will be here", function()
	local w = SpellWorld("SHAMAN", { "Earth Shock" })
	H.eq(w.learn(), "note")
	H.eq(w.learn("Earth Shock"), "[cooldowns], heads, Earth Shock", "and the words go with the first spell")
end)

-- TICK-0243: DK's Shaman showed Cooldowns, Missing items, then a second
-- Cooldowns: rows made at a later open went to the end of the page.
H.test("Your spells: a spell learned later joins its own card, each card once (TICK-0243)", function()
	local w = SpellWorld("SHAMAN", { "Earth Shock", "Flame Shock", "Stoneclaw Totem" }, { "Earth Totem", "Fire Totem" })
	H.eq(w.learn("Earth Shock"), "[cooldowns], heads, Earth Shock")
	H.eq(w.learn("Earth Totem"), "[items], Earth Totem, [cooldowns], heads, Earth Shock", "items stand before cooldowns")
	H.eq(w.learn("Flame Shock"), "[items], Earth Totem, [cooldowns], heads, Earth Shock, Flame Shock")
	H.eq(w.learn("Fire Totem", "Stoneclaw Totem"),
		"[items], Earth Totem, Fire Totem, [cooldowns], heads, Earth Shock, Flame Shock, Stoneclaw Totem")
	local before = Line(w)
	H.eq(w.learn(), before, "an open with nothing new adds nothing")
	w.combat = true
	w.knows["Lava Lash"] = true
	w.ns.AddMoreSpellRows()
	H.eq(Line(w), before, "no row in a fight")
end)

H.test("Your spells: an error while a row is made is reported, stops no other card, and loses no row (TICK-0243)", function()
	local w, ns = SpellWorld("SHAMAN", { "Earth Shock", "Flame Shock" }, { "Earth Totem" })
	w.learn("Earth Shock")
	local Name, errors = ns.MissingItemName, {}
	w.env.geterrorhandler = function() return function(e) errors[#errors + 1] = tostring(e) end end
	ns.MissingItemName = function() error("no name") end
	H.eq(w.learn("Earth Totem", "Flame Shock"):match("%[cooldowns%].*"), "[cooldowns], heads, Earth Shock, Flame Shock",
		"the cooldowns still come")
	H.eq(#errors, 1, "and the error shows")
	ns.MissingItemName = Name
	local line = w.learn()
	H.eq(select(2, line:gsub("%[items%]", "")), 1, "one card for the items")
	H.eq(select(2, line:gsub("Flame Shock", "")), 1, "each spell once")
end)

H.test("Your spells: the class file's spells in its order, then your others A to Z, only those you know or saved", function()
	local w, ns = ClassWorld("PRIEST")
	local names = { "Power Infusion", "Inner Focus", "Fear Ward", "Starshards", "Psychic Scream", "Zeal", "Bloom" }
	ns.CooldownSpells = function() return names, 5 end
	ns.TimerBarSpells = function() return {} end
	ns.ExecuteSpells, ns.DebuffSpells = function() return {} end, function() return {} end
	ns.BuffTimerSpells = ns.DebuffSpells
	local known = { ["Inner Focus"] = true, ["Fear Ward"] = true, ["Psychic Scream"] = true }
	ns.KnownSpell = function(spell) return known[spell] or false end
	-- A glow saved for a spell you do not know keeps its row, so you can
	-- turn it off.
	w.env.HUDiniDB.classes.PRIEST = { readyGlow = { Starshards = true } }
	ns.AddMoreSpellRows()
	H.eq(Line(w), "[cooldowns], heads, Inner Focus, Fear Ward, Starshards, Psychic Scream, Bloom, Zeal")
end)

H.test("Your spells: each cooldown row has a glow, a bar and a sound of its own, never gray", function()
	local w, ns = SpellWorld("SHAMAN", { "Earth Shock" })
	w.learn("Earth Shock")
	local rows = w.pages["Your spells"]
	local row = rows[#rows]
	H.eq(row.columns.glow, "HUDini_class_cooldown_EarthShock_glow")
	H.eq(row.columns.bar, "HUDini_class_cooldown_EarthShock_bar")
	H.eq(row.columns.sound, "HUDini_class_cooldown_EarthShock_sound")
	H.eq(row.when, nil, "never gray")
	for _, part in ipairs({ "glow", "bar", "sound" }) do
		H.eq(w.vars[row.columns[part]].default, nil, part .. ": Put this page back leaves a spell's choices alone")
	end
	w.vars[row.columns.glow].set(true)
	w.vars[row.columns.bar].set(true)
	H.eq(ns.GetCooldownGlow("Earth Shock") and ns.GetTimerBar("Earth Shock"), true, "both saved")
end)

H.test("Your spells: names with no letters of a-z, or the same letters, each get settings of their own", function()
	local w = SpellWorld("SHAMAN", { "Удар бури", "Ледяной шок", "Lava Lash", "Lava-Lash" })
	H.eq(w.learn("Удар бури", "Ледяной шок", "Lava Lash", "Lava-Lash"),
		"[cooldowns], heads, Удар бури, Ледяной шок, Lava Lash, Lava-Lash")
end)

H.test("Your spells: on every class, a card for each kind the class file has, and each spell of it once", function()
	for _, class in ipairs(CLASSES) do
		local w = PanelWorld(class)
		local ns = w.ns
		ns.KnownSpell = function() return true end
		ns.AddMoreSpellRows()
		local line = ", " .. Line(w) .. ", "
		local function Card(head, list)
			H.eq(line:find(", [" .. head .. "], ", 1, true) ~= nil, #list > 0, class .. ": " .. head)
			local at = line:find("[" .. head .. "]", 1, true) or 1
			for _, spell in ipairs(list) do
				H.ok(line:find(", " .. spell .. ", ", at, true), class .. ": " .. head .. ": " .. spell)
			end
		end
		local all, count = ns.CooldownSpells()
		local mine = {}
		for i = 1, count or #all do mine[i] = all[i] end
		Card("cooldowns", mine)
		Card("execute", ns.ExecuteSpells())
		Card("debuffs", ns.DebuffSpells())
		Card("buffTimers", ns.BuffTimerSpells())
		for _, r in ipairs(w.pages["Your spells"]) do
			if r.row then H.ok(r.tooltip and r.tooltip ~= "", class .. ": " .. tostring(r.name) .. " has a tooltip") end
			if r.kind == "execute" then H.eq(r.columns.bar, nil, class .. ": an execute spell has no timer bar") end
		end
	end
end)

H.test("Your spells: an item shows only for a spell you know, or a choice you saved", function()
	local w = ItemWorld("WARLOCK")
	H.eq(w.vars.HUDini_class_item_soulShard, nil, "Summon Voidwalker not known: no row")
	w.known["Summon Voidwalker"] = true
	w.ns.AddMoreSpellRows()
	H.ok(w.vars.HUDini_class_item_soulShard, "learned: its row")
	H.eq(w.vars.HUDini_class_item_soulstone, nil, "Create Soulstone not known")
	w = ItemWorld("WARLOCK", { classes = { WARLOCK = { missingItem = { soulstone = true } } } })
	H.ok(w.vars.HUDini_class_item_soulstone ~= nil, "saved on: the row")
	H.eq(w.vars.HUDini_class_item_soulShard, nil, "not saved, not known: no row")
end)

-- The tank buff row (TICK-0208). The test class profiles have no tankBuff,
-- so this one gives the Paladin the shape of Spells/'s header.
local function TankWorld()
	local w, ns = SpellWorld("PALADIN", {}, { "Symbol of Divinity" })
	local classDefault = ns.ClassDefault
	ns.ClassDefault = function(key, ...)
		if key == "tankBuff" then return { buff = "Righteous Fury", with = { "Seal of Fury" } } end
		return classDefault(key, ...)
	end
	ns.TankBuffSpell = function() return w.knows["Righteous Fury"] and 25780 or nil end
	return w, ns
end

H.test("Your spells: the tank buff comes first, once you know it, and is saved for this class", function()
	local w, ns = TankWorld()
	H.eq(w.learn("Symbol of Divinity"), "[items], Symbol of Divinity")
	H.eq(w.vars.HUDini_class_tankBuff, nil, "Righteous Fury not known: no row")
	local name = "Remind me of Righteous Fury when I tank"
	H.eq(w.learn("Righteous Fury"), "[tankBuff], " .. name .. ", [items], Symbol of Divinity", "learned later, still first")
	H.eq(w.learn(), "[tankBuff], " .. name .. ", [items], Symbol of Divinity", "once")
	local v, r = w.vars.HUDini_class_tankBuff, w.pages["Your spells"][2]
	H.ok(r.tooltip:find("when Righteous Fury is off while Seal of Fury is on", 1, true), "its tip names the buff and the seal")
	H.eq(v.default, nil, "Put this page back leaves it")
	H.eq(v.get(), true, "nothing saved: on")
	v.set(false)
	H.eq(ns.GetTankBuff(), false, "off")
	H.eq(ns.ClassDB().tankBuffOn, false, "saved for the Paladin")
	H.eq(type(ns.ClassValue("tankBuff")), "table", "the class file's tankBuff stays a table")
	v.set(true)
	H.eq(ns.GetTankBuff(), true, "on again")
	w.env.HUDiniDB.showHealth = false
	H.eq(r.when(), false, "gray without the health bar")
end)

H.test("Your spells: the tank buff row names the buff as the client does", function()
	local w = TankWorld()
	w.env.C_Spell.GetSpellName = function(id) return id == 25780 and "Zorn der Gerechtigkeit" or nil end
	w.learn("Righteous Fury")
	H.eq(w.vars.HUDini_class_tankBuff.label, "Remind me of Zorn der Gerechtigkeit when I tank")
end)

H.test("Your spells: a missing item row reads and saves the row's choice, gray with no health bar", function()
	local w = ItemWorld("SHAMAN")
	w.known.Reincarnation = true
	w.ns.AddMoreSpellRows()
	local ns = w.ns
	local row = w.vars.HUDini_class_item_ankh
	H.ok(row ~= nil, "the Ankh row")
	H.eq(row.get(), true, "on from the class file")
	row.set(false)
	H.eq(ns.GetMissingItem("ankh"), false, "the row turns it off")
	H.eq(w.env.HUDiniDB.classes.SHAMAN.missingItem.ankh, false, "saved for the Shaman")
	H.eq(row.get(), false, "the row reads it back")
	local init
	for _, r in ipairs(w.pages["Your spells"]) do
		if r.variable == "HUDini_class_item_ankh" then init = r end
	end
	H.ok(init and init.when, "gray unless")
	w.env.HUDiniDB.showHealth = false
	H.eq(init.when(), false, "gray with no health bar")
end)

-- TICK-0242: a bar's look button has the bar's colors.
H.test("a color picked in a bar's look menu is the page's setting, and Put this page back resets it", function()
	local w = PanelWorld("WARRIOR", nil, function(w)
		w.env.CreateColor = function(r, g, b)
			return { GenerateHexColor = function()
				return string.format("ff%02x%02x%02x", math.floor(r * 255 + 0.5),
					math.floor(g * 255 + 0.5), math.floor(b * 255 + 0.5))
			end }
		end
		w.env.CreateColorFromHexString = function(hex)
			local function N(i) return tonumber(hex:sub(i, i + 1), 16) / 255 end
			return { r = N(3), g = N(5), b = N(7) }
		end
	end)
	local ns, env, Text = w.ns, w.env, w.ns.Text
	-- The game's Settings.GetSetting: SetValue runs the proxy's setter, then
	-- the setting's callbacks.
	env.Settings.GetSetting = function(variable)
		local v = w.vars[variable]
		if not v then return nil end
		return { SetValue = function(_, value)
			v.set(value)
			for _, fn in ipairs(w.callbacks[variable] or {}) do fn(nil, value) end
		end }
	end
	local info, rgb = nil, { 1, 0, 0 }
	env.ColorPickerFrame = {
		SetupColorPickerAndShow = function(_, i) info = i end,
		GetColorRGB = function() return rgb[1], rgb[2], rgb[3] end,
	}
	local function Menu()
		local m = { entries = {} }
		local function Add(e)
			e.SetTooltip, e.SetEnabled = function() end, function() end
			m.entries[#m.entries + 1] = e
			return e
		end
		function m:CreateButton(text, click)
			local e = Add(Menu())
			e.text, e.click = text, click
			return e
		end
		function m:CreateRadio(text) return Add({ text = text }) end
		function m:CreateDivider() return Add({}) end
		return m
	end
	-- The color row of key in the texture button of bar id.
	local function Row(id, key)
		local root = Menu()
		local b = ns.BindLookButton(ns.CreateLookButton(env.UIParent, 180), { id = id, label = id })
		ns.LookMenu(b, root)
		local want = Text("opt.look.base", Text("opt.color." .. key))
		for _, e in ipairs(root.entries) do
			if e.text and e.text:find(want, 1, true) then return e end
		end
	end
	local health = w.vars.HUDini_color_health

	-- The look menu writes; the page's setting reads the same value.
	Row("health", "health").click()
	info.swatchFunc()
	H.eq(health.get(), "ffff0000", "the setting reads the pick")
	H.eq(table.concat(env.HUDiniDB.colors.health, ","), "1,0,0", "one saved value")

	-- The setting writes; the look menu shows it.
	w.vars.HUDini_color_hostile.set("ff00ff00")
	H.ok(Row("targethealth", "hostile").text:find(":0:255:0|t", 1, true), "the look menu shows it")

	-- Put this page back (each setting to its default) resets a color picked
	-- in a look menu.
	rgb = { 0, 0, 1 }
	Row("targethealth", "hostile").click()
	info.swatchFunc()
	H.eq(w.vars.HUDini_color_hostile.get(), "ff0000ff")
	for _, key in ipairs({ "health", "hostile" }) do
		local v = w.vars["HUDini_color_" .. key]
		v.set(v.default)
		H.eq(v.get(), v.default, key .. ": reset")
		local d, c = ns.defaults.colors[key], ns.BarColor(key)
		for i = 1, 3 do H.ok(math.abs(c[i] - d[i]) <= 0.5 / 255, key .. ": the default color, " .. i) end
	end
end)

H.test("the timer bar look: text and color rows; the texture is in each spell's row", function()
	local w = ClassWorld("MAGE")
	H.eq(w.env.HUDiniDB.timerBarTexture, nil, "no Timer bar texture key (TICK-0225)")
	H.eq(w.env.HUDiniDB.timerBarTime, "seconds", "a new install shows the time left")
	H.ok(not w.vars.HUDini_timerBarTexture, "no Timer bar texture row")
	H.ok(w.vars.HUDini_timerBarTime, "Timer bar text has a row")
	local color = w.vars.HUDini_color_timer
	H.ok(color and color.proxy, "the timer bar color has a row")
	w.env.CreateColorFromHexString = function(hex)
		H.eq(hex, "ffff0000", "the picked color")
		return { r = 1, g = 0, b = 0 }
	end
	local refreshed = 0
	w.ns.RefreshTimerBars = function() refreshed = refreshed + 1 end
	color.set("ffff0000")
	H.eq(table.concat(w.env.HUDiniDB.colors.timer, " "), "1 0 0", "a pick saves the color")
	H.eq(refreshed, 1, "and repaints the timer bars")
	-- A new text reaches a bar that shows now (TICK-0158 review).
	local function Pick(key, value)
		w.env.HUDiniDB[key] = value
		for _, fn in ipairs(w.callbacks["HUDini_" .. key]) do fn() end
	end
	Pick("timerBarTime", "percent")
	H.eq(refreshed, 2, "a text pick repaints the timer bars")
	H.eq(w.pages["Timer bars"][3].variable, "HUDini_color_timer", "the color, on the Timer bars page")
end)

H.test("Timer bars: they can stay when the HUD hides, never gray, and a change moves them (TICK-0219)", function()
	local w = ClassWorld("MAGE")
	H.eq(w.env.HUDiniDB.timerBarsStay, false, "off on a new install")
	local row = w.pages["Timer bars"][2]
	H.eq(row.variable, "HUDini_timerBarsStay")
	H.ok(not row.when, "never gray: the HUD also hides with Hide when idle off")
	local refreshed = 0
	w.ns.RefreshTimerBars = function() refreshed = refreshed + 1 end
	w.vars.HUDini_timerBarsStay.setting:SetValue(true)
	H.eq(refreshed, 1, "a change moves the timer bars now")
end)

H.test("Timer bars: a button puts them back under the HUD", function()
	local w = ClassWorld("MAGE")
	local T, row = w.ns.TEXT[0], w.pages["Timer bars"][4]
	H.eq(row.button, T["opt.timerBarPlace.button"])
	H.ok(row.tooltip:find("Move your HUD", 1, true), "the tip says how to move them yourself")
	local calls = 0
	w.ns.ResetTimerBarsPlace = function() calls = calls + 1; return true end
	row.click()
	H.eq(calls, 1, "a click puts the bars back")
end)

--------------------------------------------------------------------------------
-- TICK-0225: the look buttons (docs/design/bar-textures.md)
--------------------------------------------------------------------------------

H.test("every bar has its look on the page of its part, under the switch that shows it", function()
	local WANT = {
		You = { health = "showHealth", power = "showPower", playercast = "showPlayerCast", druidmana = "showDruidMana", resource = "class_resourceStacks", xp = "showXP" },
		Target = { targethealth = "showTargetHealth", targetpower = "showTargetPower", targetcast = "showTargetCast" },
	}
	for _, class in ipairs(CLASSES) do
		local w = ClassWorld(class)
		local T = w.ns.TEXT[0]
		for page, looks in pairs(WANT) do
			local got, over = {}, nil
			for _, r in ipairs(w.pages[page]) do
				if r.look then
					local id = r.look.id
					got[id] = true
					H.eq(over, "HUDini_" .. looks[id], class .. ": " .. id .. " is under its switch")
					H.eq(r.name, T["opt.look.short"], class .. ": " .. id .. ": a short name in its card")
					H.eq(r.longName, id == "resource" and T["opt.class.resourceLook"] or T["opt.look." .. id], class .. ": its own in the search")
					H.eq(w.vars["HUDini_look_" .. id .. "_texture"].default, "same", class .. ": " .. id .. " goes back to the shared texture")
				end
				over = r.variable or over
			end
			for id in pairs(looks) do
				H.eq(got[id] or false, id ~= "druidmana" or w.ns.HasFormMana() and true or false, class .. ": " .. id)
			end
		end
		H.ok(w.vars.HUDini_barTexture, class .. ": the texture they share is on the first page")
	end
end)

H.test("You: the class resource's look, gray while the bar can show nothing", function()
	local w, ns, mine = MageWorld()
	local T = ns.TEXT[0]
	local rows, at = w.pages.You, nil
	for i, r in ipairs(rows) do
		if r.look and r.look.id == "resource" then at = i end
	end
	H.ok(at, "the row is there")
	H.eq(rows[at - 1].variable, "HUDini_class_resourceStacks", "right after Stacks to fill")
	H.eq(rows[at].longName, T["opt.class.resourceLook"], "its label")
	H.eq(rows[at].tooltip, T["opt.class.resourceLook.tip"], "its tip")
	H.eq(rows[at].look.tip, T["opt.class.resourceLook.tip"], "the button's tip")
	H.eq(w.vars.HUDini_look_resource_gradient.default, "off", "Defaults resets its gradient")
	-- Gray with no resource, or with Show class resource off.
	H.eq(ns.ResourceLookOn(), ns.ClassResource() and true or false, "on with a resource the bar shows")
	mine.resource = { aura = "Arcane Missiles", max = 5 }
	H.eq(ns.ResourceLookOn(), true, "a picked resource: on")
	w.env.HUDiniDB.showResource = false
	H.eq(ns.ResourceLookOn(), false, "Show class resource off: gray")
	w.env.HUDiniDB.showResource = true
	mine.resource = false
	H.eq(ns.ResourceLookOn(), false, "None: gray")
	local row = rows[at]
	H.eq(row.when, ns.ResourceLookOn, "the label grays with ResourceLookOn")
	local function Fire(key) for _, fn in ipairs(w.callbacks["HUDini_" .. key]) do fn() end end
	-- Lightning Shield's tip. The row's tooltip stays a string, as the
	-- settings search reads it; a resource pick writes it again.
	w.env.C_Spell = w.env.C_Spell or {}
	w.env.C_Spell.GetSpellName = function(id) return id == 324 and "Lightning Shield" or nil end
	mine.resource = { aura = "Lightning Shield", max = 3 }
	Fire("class_resource")
	H.eq(rawget(row, "tooltip"), T["opt.class.resourceLook.tipLightning"], "the lightning tip, as a string")
	H.eq(getmetatable(row), nil, "no metatable on the row's data")
	H.eq(row.look.tip, T["opt.class.resourceLook.tipLightning"], "on the button too")
	mine.resource = { aura = "Arcane Missiles", max = 5 }
	Fire("class_resource")
	H.eq(rawget(row, "tooltip"), T["opt.class.resourceLook.tip"], "back to the plain tip")
	-- A flair change writes it at the new level.
	ns.TEXT[0]["opt.class.resourceLook.tip"] = "plain at a new level"
	ns.RetextFlairTips()
	H.eq(rawget(row, "tooltip"), "plain at a new level", "a flair change retexts it")
end)

H.test("You: the resource look is gray for a Shaman who does not know Lightning Shield yet (TICK-0199)", function()
	local w, ns = ClassWorld("SHAMAN")
	-- The class file's resource (Classes/Shaman.lua); the test fixture has none.
	ns.RegisterClass("SHAMAN", { resource = { aura = "Lightning Shield", max = 3 } })
	w.env.HUDiniDB.showResource = true
	H.eq(ns.ResourceLookOn(), false, "Lightning Shield not known: gray, as the bar shows nothing")
	w.env.C_Spell.GetSpellInfo = function(name)
		if name == "Lightning Shield" then return { spellID = 324 } end
	end
	w.env.IsPlayerSpell = function(id) return id == 324 end
	H.eq(ns.ResourceLookOn(), true, "Lightning Shield known: on")
	w.env.HUDiniDB.showResource = false
	H.eq(ns.ResourceLookOn(), false, "Show class resource off: gray")
end)

H.test("Your spells: each row with a timer bar has that bar's look", function()
	local w, ns = MageWorld()
	ns.KnownSpell = function() return true end
	ns.AddMoreSpellRows()
	local T = ns.TEXT[0]
	local ID = { cooldowns = "TimerLookId", debuffs = "DebuffTimerLookId", buffs = "BuffTimerLookId" }
	local n = 0
	for _, r in ipairs(w.pages["Your spells"]) do
		if r.grid and r.columns.bar then
			n = n + 1
			local look = r.look
			H.ok(look, r.name .. ": a texture button")
			H.eq(look.id, ns[ID[r.kind]](r.name), r.name .. ": its timer bar")
			H.eq(look.label, r.name, r.name .. ": the spell's name")
			H.ok(look.allTimers, r.name .. ": Use on every timer bar")
			H.eq(look.tip, T[r.prefix .. ".bar.tip"], r.name .. ": the Timer bar tip")
			local base = r.columns.bar:gsub("_bar$", "")
			H.eq(w.vars[base .. "_look_texture"].default, "same", r.name .. ": Defaults resets the texture")
		end
	end
	H.ok(n > 0, "the mage has cooldown rows")
end)

H.test("the old Timer bar texture moves once into the timer bars that are on", function()
	local w = ClassWorld("MAGE", { timerBarTexture = "flat",
		classes = { MAGE = { timerBars = { Evocation = true, Blink = false } } } })
	local db = w.env.HUDiniDB
	H.eq(db.timerBarTexture, nil, "the key is gone")
	local looks = db.classes.MAGE.looks
	H.eq(looks and looks["timer:Evocation"] and looks["timer:Evocation"].texture, "flat", "a bar that is on keeps it")
	H.ok(not (looks and looks["timer:Blink"]), "a bar that is off gets nothing")
end)

--------------------------------------------------------------------------------
-- TICK-0237: the ammo alert's row
--------------------------------------------------------------------------------

H.test("Alerts: the ammo row, after the buffs, for a Hunter, Warrior and Rogue only, on for a Hunter", function()
	for _, class in ipairs(CLASSES) do
		local w = ClassWorld(class)
		local ns, T = w.ns, w.ns.TEXT[0]
		local rows, at = w.pages.Reminders, nil
		for i, r in ipairs(rows) do
			if r.variable == "HUDini_class_ammo" then at = i end
			-- TICK-0241: a Shaman saw the ammo row.
			if not AMMO_CLASS[class] then
				H.ok(r.header ~= T["opt.head.ammo"], class .. ": no Ammo header")
			end
		end
		if not AMMO_CLASS[class] then
			H.eq(at, nil, class .. ": no bow, gun or crossbow: no ammo row")
			H.eq(w.vars.HUDini_class_ammo, nil, class .. ": and no setting")
		else
			H.ok(at, class .. ": the row is there")
			H.eq(rows[at - 1].header, T["opt.head.ammo"], class .. ": under Ammo")
			H.ok(rows[at + 1].header, class .. ": alone in its section")
			H.eq(rows[at].tooltip, T["opt.class.ammo.tip"], class .. ": its tip")
			local hunter = class == "HUNTER"
			H.eq(w.vars.HUDini_class_ammo.default, hunter, class .. ": Defaults gives back the class default")
			H.eq(ns.GetAmmoWarn(), hunter, class .. ": on for a Hunter only")
			H.eq(rows[at].when(), true, class .. ": on with Show your health")
			w.env.HUDiniDB.showHealth = false
			H.eq(rows[at].when(), false, class .. ": gray without it")
			w.env.HUDiniDB.showHealth = true
		end
	end
end)

H.test("Alerts: the ammo row saves for this class", function()
	local w = ClassWorld("WARRIOR")
	local setting = w.vars.HUDini_class_ammo
	H.eq(setting.get(), false, "off for a Warrior")
	setting.set(true)
	H.eq(w.ns.GetAmmoWarn(), true, "a click turns it on")
	H.eq(w.env.HUDiniDB.classes.WARRIOR.warnAmmo, true, "saved for the Warrior")
	setting.set(false)
	H.eq(w.ns.GetAmmoWarn(), false, "and off again")
end)

-- The Alerts page's rows after its Sound alerts header (TICK-0233 step 3).
local function SoundAlertRows(w)
	local out, seen = {}, false
	for _, r in ipairs(w.pages.Reminders) do
		if r.header == w.ns.TEXT[0]["opt.head.soundAlerts"] then
			seen = true
		elseif seen and r.header then
			break
		elseif seen then
			out[#out + 1] = r
		end
	end
	return out, seen
end

H.test("Alerts: Sound alerts, five pickers that start Off, two line sliders gray until a pick (TICK-0233)", function()
	local w, ns = MageWorld()
	local T = ns.TEXT[0]
	local rows, seen = SoundAlertRows(w)
	H.ok(seen, "a Sound alerts header")
	local names = {}
	for _, r in ipairs(rows) do names[#names + 1] = r.sound and r.name or r.variable end
	H.eq(table.concat(names, ","), table.concat({ T["opt.sound.combatStart"], T["opt.sound.combatEnd"],
		T["opt.sound.lowHealth"], "HUDini_soundLowHealthAt", T["opt.sound.lowMana"], "HUDini_soundLowManaAt",
		T["opt.sound.honorKill"] }, ","), "the rows, in the design's order")
	for _, r in ipairs(rows) do
		H.eq(type(r.tooltip), "string", (r.name or r.variable) .. ": a plain string tip")
		if r.sound then
			H.eq(r.sound.get(), false, r.name .. ": starts Off")
			H.eq(r.sound.withOff, true, r.name .. ": has Off")
			H.eq(r.when, nil, r.name .. ": never gray")
		end
	end
	for _, s in ipairs({ "soundCombatStart", "soundCombatEnd", "soundLowHealth", "soundLowMana", "soundHonorKill" }) do
		H.eq(w.vars["HUDini_" .. s].default, "off", s .. ": Defaults gives Off")
	end
	H.eq(w.vars.HUDini_soundLowHealthAt.default, 30, "the line starts at 30%")

	-- A pick saves the choice, and the slider under it turns active.
	local health = rows[3]
	local line = rows[4]
	H.eq(line.when(), false, "no low health sound: the line is gray")
	local before = w.notified.HUDini_soundLowHealth
	health.sound.set(ns.NewSoundChoice("mapPing", 50))
	H.eq(w.env.HUDiniDB.soundLowHealth.key, "mapPing", "the pick is saved for every character")
	H.eq(w.env.HUDiniDB.soundLowHealth.volume, 50, "with its volume")
	H.eq(w.notified.HUDini_soundLowHealth, before + 1, "the pick re-grays the line at once")
	H.eq(line.when(), true, "a picked sound: the line is active")
	H.eq(w.vars.HUDini_soundLowHealth.get(), "mapPing", "the proxy reads the pick")
	health.sound.set(ns.NewSoundChoice("mapPing", 50))
	H.eq(w.notified.HUDini_soundLowHealth, before + 1, "the same pick again: no repaint")

	-- The line snaps to a step; Defaults turns the sound Off again.
	w.vars.HUDini_soundLowHealthAt.set(42)
	H.eq(w.vars.HUDini_soundLowHealthAt.get(), ns.SoundAlertLine(42), "the line is saved as a whole step")
	w.vars.HUDini_soundLowHealth.set("off")
	H.eq(w.env.HUDiniDB.soundLowHealth, false, "Off saves false")
	H.eq(line.when(), false, "and the line is gray again")
	w.vars.HUDini_soundCombatStart.set("readyCheck")
	H.eq(rows[1].sound.get().key, "readyCheck", "a proxy pick is a picker pick")
	H.eq(rows[1].sound.get().volume, 100, "at full volume")
end)

H.test("Alerts: a class with no mana gets no Low mana rows, and Defaults still reaches them (TICK-0233)", function()
	local w = PanelWorld("WARRIOR")
	local T = w.ns.TEXT[0]
	local rows = SoundAlertRows(w)
	H.eq(#rows, 5, "a Warrior: five rows")
	for _, r in ipairs(rows) do
		H.ok(r.name ~= T["opt.sound.lowMana"] and r.variable ~= "HUDini_soundLowManaAt", "no Low mana row")
	end
	H.ok(w.vars.HUDini_soundLowMana and w.vars.HUDini_soundLowManaAt, "both settings are registered")
end)

H.test("Alerts: the pet row, after Ammo, only for a class with a pet (TICK-0192)", function()
	-- The live Hunter and Warlock class files have a pet field; the
	-- fixture's profiles (ClassWorld) do not.
	local w = PanelWorld("HUNTER")
	local ns, T = w.ns, w.ns.TEXT[0]
	H.eq(type(PanelWorld("WARLOCK").vars.HUDini_class_pet), "table", "a Warlock has the row too")
	local rows, at = w.pages.Reminders, nil
	for i, r in ipairs(rows) do
		if r.variable == "HUDini_class_pet" then at = i end
	end
	H.ok(at, "a Hunter with a pet field: the row is there")
	H.eq(rows[at - 1].variable, "HUDini_class_ammo", "a Hunter: with the ammo, in one card")
	H.eq(rows[at + 1].header, T["opt.head.pull"], "then Pull spell range")
	H.eq(rows[at].tooltip, T["opt.class.pet.tip"], "its tip")
	H.eq(type(rows[at].tooltip), "string", "a plain string tip")
	local v = w.vars.HUDini_class_pet
	H.eq(v.default, true, "Defaults turns it on")
	H.eq(v.get(), true, "on at the start")
	v.set(false)
	H.eq(w.env.HUDiniDB.classes.HUNTER.petOn, false, "off is saved for the Hunter")
	H.eq(ns.GetPetAlert(), false, "and read back")
	v.set(v.default)
	H.eq(ns.GetPetAlert(), true, "Defaults gives it back")
	H.eq(rows[at].when(), true, "on with Show your health")
	w.env.HUDiniDB.showHealth = false
	H.eq(rows[at].when(), false, "gray without it")

	for _, class in ipairs(CLASSES) do
		local c = PanelWorld(class)
		local pet = class == "HUNTER" or class == "WARLOCK"
		H.eq(type(c.ns.PetAlertData()) == "table", pet, class .. ": a pet field only for a Hunter and a Warlock")
		if not pet then
			H.eq(c.vars.HUDini_class_pet, nil, class .. ": no pet field, no setting")
			for _, r in ipairs(c.pages.Reminders) do
				H.ok(r.header ~= T["opt.head.pet"], class .. ": no Pet card")
			end
		end
	end
end)

H.test("Icons: Read visible action bars says a bar hidden in Edit Mode drops its actions, gray unless packed (TICK-0088)", function()
	local w = PanelWorld("MAGE")
	local row
	for _, r in ipairs(w.pages.Icons) do
		if r.variable == "HUDini_autoBars" then row = r end
	end
	H.ok(row, "the row is on the Icons page")
	local TEXT = w.ns.TEXT
	local T = TEXT[0]
	H.eq(row.tooltip, T["opt.autoBars.tip"], "the level 0 tip")
	H.ok(T["opt.autoBars.tip"]:find("a bar you hide in Edit Mode drops its actions from the HUD", 1, true),
		"level 0 has the fact")
	H.ok(T["opt.autoBars.tip"]:find("Only with Icon layout set to Packed: selected bars.", 1, true), "the gray-row ending")
	H.eq(TEXT[1]["opt.autoBars.tip"], nil, "level 1 falls back to level 0")
	H.eq(TEXT[2]["opt.autoBars.tip"]:sub(1, #T["opt.autoBars.tip"]), T["opt.autoBars.tip"],
		"level 2 is level 0 plus an aside")
	-- The setup end page sends a Rows player to the packed layout: it warns
	-- there too, at every level.
	for level = 0, 2 do
		H.ok(TEXT[level]["setup.p7.bars"]:find("a bar you hide in Edit Mode drops its actions from the HUD", 1, true),
			"the end page bars notice at level " .. level)
	end
	local db = w.env.HUDiniDB
	db.layoutMode = "bar"
	H.ok(not row.when(), "gray in Rows")
	db.layoutMode = "wrap"
	H.ok(row.when(), "on in Packed")
end)

-- The sound rows of the class alerts your class has, in the order of
-- ns.CLASS_ALERT_SOUNDS, the weapon buff's last (TICK-0233 step 2).
local function ClassSoundRows(w)
	local out = {}
	for _, a in ipairs(w.ns.CLASS_ALERT_SOUNDS) do
		out[#out + 1] = SoundRow(w, "opt.class.sound." .. (a.dispel or a.alert))
	end
	out[#out + 1] = SoundRow(w, "opt.class.sound.weaponBuff")
	return out
end

H.test("Alerts: a sound picker for each class alert, saved per class, gray while the alert is off (TICK-0233)", function()
	local w = PanelWorld("SHAMAN")
	local ns, T, db = w.ns, w.ns.TEXT[0], w.env.HUDiniDB
	local rows = ClassSoundRows(w)
	local mine, want = ns.ClassAlertSounds(), {}
	for _, a in ipairs(mine) do want[#want + 1] = T["opt.class.sound." .. (a.dispel or a.alert)] end
	want[#want + 1] = T["opt.class.sound.weaponBuff"]
	local names = {}
	for _, r in ipairs(rows) do names[#names + 1] = r.name end
	H.eq(table.concat(names, ","), table.concat(want, ","), "one row for each alert the Shaman has, in list order, then the weapon buff sound")
	H.ok(#rows >= 2, "the Shaman has an interrupt and a dispel at least")
	for i, a in ipairs(mine) do
		local r = rows[i]
		H.eq(type(r.tooltip), "string", r.name .. ": a plain string tip")
		H.eq(r.sound.get(), false, r.name .. ": starts Off")
		H.eq(r.sound.withOff, true, r.name .. ": has Off")
		H.eq(r.sound.default, a.sound, r.name .. ": the alert's own sound is the default")
		H.ok(r.when, r.name .. ": can be gray")
	end
	-- Every class alert sound is registered, so Defaults reaches each one.
	for _, a in ipairs(ns.CLASS_ALERT_SOUNDS) do
		H.eq(w.vars["HUDini_class_" .. a.setting].default, "off", a.setting .. ": Defaults gives Off")
	end

	-- The interrupt row: gray with the alert off or the spell None.
	local kick = rows[1]
	H.eq(kick.name, T["opt.class.sound.interrupt"], "Interrupt sound first")
	db.glowOnKickable = true
	H.eq(kick.when(), true, "the alert on, a spell: active")
	H.eq(kick.sound.enabled(), true, "the picker is active too")
	db.glowOnKickable = false
	H.eq(kick.when(), false, "the alert off: gray")
	db.glowOnKickable = true
	w.vars.HUDini_class_interrupt.set(ns.PICK_NONE)
	H.eq(kick.when(), false, "the spell None: gray")

	-- A dispel row reads its own type.
	local dispel
	for i, a in ipairs(mine) do if a.dispel then dispel = { row = rows[i], a = a } break end end
	H.ok(dispel, "a dispel row")
	db.warnDispel = true
	H.eq(dispel.row.when(), true, dispel.a.dispel .. ": active")
	w.vars["HUDini_class_dispel_" .. dispel.a.dispel].set(ns.PICK_NONE)
	H.eq(dispel.row.when(), false, dispel.a.dispel .. ": None, gray")

	-- A pick saves for the Shaman, with its volume, and announces itself once.
	local n0 = w.notified.HUDini_class_soundInterrupt or 0
	kick.sound.set(ns.NewSoundChoice("readyCheck", 50))
	H.eq(db.classes.SHAMAN.soundInterrupt.key, "readyCheck", "saved for the Shaman")
	H.eq(db.classes.SHAMAN.soundInterrupt.volume, 50, "with its volume")
	H.eq(w.notified.HUDini_class_soundInterrupt, n0 + 1, "the pick announces itself")
	kick.sound.set(ns.NewSoundChoice("readyCheck", 50))
	H.eq(w.notified.HUDini_class_soundInterrupt, n0 + 1, "the same pick again: no repaint")
	H.eq(w.vars.HUDini_class_soundInterrupt.get(), "readyCheck", "the proxy reads the pick")
	w.vars.HUDini_class_soundInterrupt.set("off")
	H.eq(db.classes.SHAMAN.soundInterrupt, nil, "Off saves nothing")
end)

H.test("Alerts: a class with no class alert gets no class sound row; another class gets only its own rows (TICK-0233)", function()
	H.eq(#ClassSoundRows(PanelWorld("DEATHKNIGHT")), 0, "a class with no class file: none")
	local w = PanelWorld("WARRIOR")
	local rows = ClassSoundRows(w)
	local want = {}
	for _, a in ipairs(w.ns.ClassAlertSounds()) do want[#want + 1] = w.ns.TEXT[0]["opt.class.sound." .. (a.dispel or a.alert)] end
	local names = {}
	for _, r in ipairs(rows) do names[#names + 1] = r.name end
	H.eq(table.concat(names, ","), table.concat(want, ","), "a Warrior: its own rows only")
	H.ok(w.vars.HUDini_class_soundMagic, "the other settings are still registered")
end)

-- The weapon buff alert rows (TICK-0251): the box after Repeat, its sound
-- last under Sound alerts, only for a class whose file has weaponBuff.
H.test("Alerts: the weapon buff alert and its sound, for a Rogue or a Shaman only, each change at once (TICK-0251)", function()
	local w = PanelWorld("SHAMAN")
	local ns, T, db = w.ns, w.ns.TEXT[0], w.env.HUDiniDB
	local rows, at = w.pages.Reminders, {}
	for i, r in ipairs(rows) do if r.variable then at[r.variable] = i end end
	local i = at.HUDini_class_weaponBuffAlert
	H.ok(i, "a Shaman has the row")
	H.eq(i, at.HUDini_class_keepUpRepeat + 1, "right after Repeat, with the buffs")
	local box = rows[i]
	H.eq(w.vars.HUDini_class_weaponBuffAlert.label, T["opt.class.weaponBuffAlert"], "its label")
	H.eq(box.tooltip, T["opt.class.weaponBuffAlert.tip"], "its tip, a plain string")
	db.showHealth, db.warnOwnBuff = true, true
	H.eq(box.when(), true, "active with both on")
	db.warnOwnBuff = false
	H.eq(box.when(), false, "gray without the personal buff reminder")
	db.warnOwnBuff = true

	local v = w.vars.HUDini_class_weaponBuffAlert
	H.eq(v.default, true, "Defaults turns it on, a plain value")
	H.eq(v.get(), true, "on at the start")
	local refresh, repaint = 0, 0
	ns.RefreshWeaponBuffAlert = function() refresh = refresh + 1 end
	ns.RepaintSoundPickers = function() repaint = repaint + 1 end
	v.set(false)
	for _, fn in ipairs(w.callbacks.HUDini_class_weaponBuffAlert) do fn() end
	H.eq(db.classes.SHAMAN.weaponBuffAlert, false, "off is saved for the Shaman")
	H.eq(refresh, 1, "the icon and the HUD follow at once")
	H.eq(repaint, 1, "the sound row re-grays")

	-- The sound: last under Sound alerts, Off at the start, gray unless the
	-- alert can show.
	local sounds = ClassSoundRows(w)
	local s = sounds[#sounds]
	H.eq(s.name, T["opt.class.sound.weaponBuff"], "the weapon buff sound is the last sound row")
	H.eq(type(s.tooltip), "string", "a plain string tip")
	H.eq(s.sound.get(), false, "starts Off")
	H.eq(s.sound.default, ns.WEAPON_BUFF_SOUND.sound, "the alert's own sound is the default")
	H.eq(s.when(), false, "gray with the alert off")
	v.set(true)
	H.eq(s.when(), true, "active with it on")
	H.eq(s.sound.enabled(), true, "the picker too")
	H.eq(w.vars.HUDini_class_soundWeaponBuff.default, "off", "Defaults gives Off")
	s.sound.set(ns.NewSoundChoice("readyCheck", 50))
	H.eq(db.classes.SHAMAN.soundWeaponBuff.key, "readyCheck", "a pick is saved for the Shaman")
	H.eq(w.vars.HUDini_class_soundWeaponBuff.get(), "readyCheck", "the proxy reads it")

	H.ok(PanelWorld("ROGUE").vars.HUDini_class_weaponBuffAlert, "a Rogue has the row too")
	local c = PanelWorld("WARRIOR")
	H.eq(c.vars.HUDini_class_weaponBuffAlert, nil, "a Warrior: no row")
	for _, r in ipairs(c.pages.Reminders) do
		H.ok(r.name ~= T["opt.class.sound.weaponBuff"] or not r.sound, "a Warrior: no weapon buff sound row")
	end
	H.ok(c.vars.HUDini_class_soundWeaponBuff, "its setting is still registered, as the other sounds")
end)

H.test("each weapon buff alert tooltip's first sentence is the same at every level", function()
	local ns = H.world():loadAddon()
	for _, key in ipairs({ "opt.class.weaponBuffAlert.tip", "opt.class.sound.weaponBuff.tip" }) do
		local zero = ns.TEXT[0][key]
		local first = zero:match("^.-%.")
		for level = 1, 2 do
			local text = ns.TEXT[level][key] or zero
			H.eq(text:sub(1, #first), first, key .. ": level " .. level)
		end
		H.ok(not zero:find("reminder shows", 1, true), key .. ": the alert is an alert")
	end
end)

H.test("Alerts: the real Hunter file's purge is Tranquilizing Shot for an Enrage only, with its own sound row (TICK-0217)", function()
	local w = PanelWorld("HUNTER")
	local purge = w.ns.ClassDefault("purge")
	H.eq(type(purge), "table", "the purge is the table form")
	H.eq(purge.spell, "Tranquilizing Shot", "its spell")
	H.eq(purge.enrage, true, "an Enrage only, not every magic buff")
	H.eq(purge.stealable, nil, "not a stealable-only purge")
	local names = {}
	for _, r in ipairs(ClassSoundRows(w)) do names[#names + 1] = r.name end
	H.eq(table.concat(names, ","), w.ns.TEXT[0]["opt.class.sound.purge"], "a Hunter: the Purge sound row only")
end)

H.test("Alerts: Repeat sits under the buff missing sound, gray until that sound can play (TICK-0233)", function()
	local w = PanelWorld("SHAMAN")
	local ns, db = w.ns, w.env.HUDiniDB
	local rows, at = w.pages.Reminders, nil
	for i, r in ipairs(rows) do
		if r.variable == "HUDini_class_keepUpRepeat" then at = i end
	end
	H.ok(at, "the Repeat row")
	H.ok(rows[at - 1].sound, "right under the buff missing sound picker")
	H.eq(rows[at].tooltip, ns.TEXT[0]["opt.class.keepUpRepeat.tip"], "its tip")
	H.eq(w.vars.HUDini_class_keepUpRepeat.default, false, "off by default")
	db.showHealth, db.warnOwnBuff = true, true
	local keepUp = rows[at - 1]
	keepUp.sound.set(false)
	H.eq(rows[at].when(), false, "no buff missing sound: gray")
	local n0 = w.notified.HUDini_class_keepUpSound or 0
	keepUp.sound.set(ns.NewSoundChoice("readyCheck", 100))
	H.eq(w.notified.HUDini_class_keepUpSound, n0 + 1, "a pick re-grays Repeat at once")
	H.eq(rows[at].when(), true, "a sound: active")
	db.showHealth = false
	H.eq(rows[at].when(), false, "no health bar: gray")
	w.vars.HUDini_class_keepUpRepeat.set(true)
	H.eq(db.classes.SHAMAN.keepUpRepeat, true, "saved for the Shaman")
	H.eq(w.vars.HUDini_class_keepUpRepeat.get(), true, "read back")
end)

H.test("Alerts: a dispel set to None grays its own sound row only (TICK-0233)", function()
	local w = PanelWorld("SHAMAN")
	local ns, T, db = w.ns, w.ns.TEXT[0], w.env.HUDiniDB
	db.warnDispel = true
	local poison, disease
	for _, r in ipairs(ClassSoundRows(w)) do
		if r.name == T["opt.class.sound.Poison"] then poison = r end
		if r.name == T["opt.class.sound.Disease"] then disease = r end
	end
	H.ok(poison and disease, "a Shaman has Poison and Disease sound rows")
	H.eq(poison.sound.enabled(), true, "the alert on, a Poison spell: active")
	w.vars.HUDini_class_dispel_Poison.set(ns.PICK_NONE)
	H.eq(poison.sound.enabled(), false, "Poison None: its picker is gray")
	H.eq(poison.when(), false, "and its row")
	H.eq(disease.sound.enabled(), true, "Disease keeps its spell: still active")
end)

H.test("Alerts: a spell pick or an alert toggle repaints the sound pickers once (TICK-0233)", function()
	local w = PanelWorld("SHAMAN")
	local ns = w.ns
	local n = 0
	ns.RepaintSoundPickers = function() n = n + 1 end
	for _, name in ipairs({ "HUDini_class_interrupt", "HUDini_class_dispel_Poison", "HUDini_class_purge" }) do
		local before = n
		w.vars[name].set(ns.PICK_NONE)
		H.eq(n, before + 1, name .. ": the pick repaints the pickers once")
	end
	-- The page's own callback on each alert toggle: the last one
	-- registered, as the Alerts page builds first.
	for _, k in ipairs({ "glowOnKickable", "warnDispel", "showPurgeable" }) do
		local list = w.callbacks["HUDini_" .. k]
		H.ok(list and #list > 0, k .. ": has a callback")
		local before = n
		list[#list]()
		H.eq(n, before + 1, k .. ": the toggle repaints the pickers once")
	end
end)

H.test("Alerts: the purge tip names a magic buff and an Enrage, in the same first sentence at every level (TICK-0217)", function()
	local ns = PanelWorld("HUNTER").ns
	local first
	for level = 0, 2 do
		local tip = ns.TEXT[level]["opt.class.purge.tip"]
		H.ok(tip, level .. ": a purge tip")
		local s = tip:match("^(.-%.)%s")
		H.ok(s:find("magic buff", 1, true) and s:find("Enrage", 1, true), level .. ": names both kinds")
		first = first or s
		H.eq(s, first, level .. ": the same first sentence")
	end
end)

-- TICK-0248, TICK-0284: the emote voices box,
-- then one mute box per error voice line (TICK-0247), in Extras/VoiceMutes.lua's
-- order. They are the last rows.
H.test("Extras: the emote box and a mute box per error voice line, and a change mutes at once", function()
	local w, ns = ClassWorld("MAGE")
	local rows, T = w.pages.Extras, ns.TEXT[0]
	local sounds
	for i, r in ipairs(rows) do
		if r.header == T["opt.head.sounds"] then sounds = i end
	end
	local want = { "muteEmoteVoices", "muteVoiceCooldown", "muteVoiceRange", "muteVoiceMana", "muteVoiceRage",
		"muteVoiceEnergy", "muteVoiceAttack", "muteVoiceNotYet" }
	H.eq(#rows, sounds + #want, "the eight boxes end the page")
	for n, key in ipairs(want) do
		local row, v = rows[sounds + n], w.vars["HUDini_" .. key]
		H.eq(row.variable, "HUDini_" .. key, "row " .. n .. " is " .. key)
		H.eq(v.label, T["opt." .. key], key .. ": the label")
		H.eq(row.tooltip, T["opt." .. key .. ".tip"], key .. ": the tooltip")
		H.eq(v.key, key, key .. ": it saves " .. key)
		H.eq(v.tbl, w.env.HUDiniDB, key .. ": in HUDiniDB")
		H.eq(ns.defaults[key], false, key .. ": Defaults turns it off")
	end
	H.eq(rows[sounds + 1].tooltip, "Silence the voices and sounds of player emotes such as /train, /silly, /flirt, /roar and /charge. It covers every race, for you and for the players around you. The chat text and the animation remain.",
		"the emote tooltip")
	H.eq(rows[sounds + 2].tooltip, "Silence your character's spoken line when a spell, ability or item is still on cooldown. The error sound and red error text remain.",
		"the first voice line's tooltip")

	-- A change queues an Apply, and the Apply mutes that one line.
	local muted = {}
	w.env.MuteSoundFile = function(id) muted[id] = true end
	w.env.UnmuteSoundFile = function(id) muted[id] = nil end
	local applies = 0
	rawset(ns.HUDini, "QueueApply", function() applies = applies + 1 end)
	H.eq(#(w.callbacks.HUDini_muteVoiceRange or {}), 1, "one change callback")
	w.env.HUDiniDB.muteVoiceRange = true
	w.callbacks.HUDini_muteVoiceRange[1]()
	H.eq(applies, 1, "a change queues one apply")
	ns.HUDini:Apply()
	local range, cooldown = ns.ERROR_VOICE_LINES[2], ns.ERROR_VOICE_LINES[1]
	for _, id in ipairs(range.files) do H.ok(muted[id], "too far away: file " .. id .. " muted") end
	for _, id in ipairs(cooldown.files) do H.ok(not muted[id], "still recharging: file " .. id .. " not muted") end
	w.env.HUDiniDB.muteVoiceRange = false
	ns.HUDini:Apply()
	H.eq(next(muted), nil, "off again: nothing muted")

	-- The emote box the same way.
	H.eq(#(w.callbacks.HUDini_muteEmoteVoices or {}), 1, "the emote box: one change callback")
	w.env.HUDiniDB.muteEmoteVoices = true
	w.callbacks.HUDini_muteEmoteVoices[1]()
	H.eq(applies, 2, "the emote box queues one apply")
	ns.HUDini:Apply()
	for _, id in ipairs(ns.EMOTE_VOICE_FILES) do H.ok(muted[id], "emotes: file " .. id .. " muted") end
	w.env.HUDiniDB.muteEmoteVoices = false
	ns.HUDini:Apply()
	H.eq(next(muted), nil, "the emote box off: nothing muted")
end)

H.test("Game frames: each mute tooltip's first sentence is the same at every level", function()
	local _, ns = ClassWorld("MAGE")
	local keys = { "muteEmoteVoices" }
	for _, line in ipairs(ns.ERROR_VOICE_LINES) do keys[#keys + 1] = line.key end
	for _, k in ipairs(keys) do
		local key = "opt." .. k .. ".tip"
		local first = ns.TEXT[0][key]:match("^[^.]*%.")
		for level = 1, 2 do
			local tip = ns.TEXT[level][key]
			if tip then H.eq(tip:match("^[^.]*%."), first, key .. " at level " .. level) end
		end
	end
end)

-- TICK-0246: the cursor ring's rows (D-052, TICK-0245) on Game frames. On,
-- shape, size and the three opacity sliders, in one section. Each
-- row grays with the ring off, and a change redraws the ring at once.
H.test("Extras: the cursor ring rows, on, shape, size and opacity, in one section", function()
	local w, ns = ClassWorld("MAGE")
	local rows, T = w.pages.Extras, ns.TEXT[0]
	local at = {}
	for i, r in ipairs(rows) do
		if r.header then at[r.header] = i end
		if r.variable then at[r.variable] = i end
	end
	local head = at[T["opt.head.cursorRing"]]
	H.ok(head, "a Cursor ring card")
	H.eq(at.HUDini_cursorRing, head + 1, "the on box first")
	H.eq(at.HUDini_cursorRingShape, head + 2, "then the shape")
	H.eq(at.HUDini_cursorRingSize, head + 3, "then the size")
	H.eq(at.HUDini_cursorRingAlpha, head + 4, "opacity out of combat")
	H.eq(at.HUDini_cursorRingAlphaCombat, head + 5, "in combat, solo")
	H.eq(at.HUDini_cursorRingAlphaGroup, head + 6, "in combat, in a group")
	H.ok(rows[head + 7].header, "and no more in its card")

	local db = w.env.HUDiniDB
	db.cursorRing = true
	ns.RetextFlairTips()
	for _, key in ipairs({ "cursorRing", "cursorRingShape", "cursorRingSize",
		"cursorRingAlpha", "cursorRingAlphaCombat", "cursorRingAlphaGroup" }) do
		local row, v = rows[at["HUDini_" .. key]], w.vars["HUDini_" .. key]
		H.eq(v.label, T["opt." .. key], key .. ": the label")
		H.eq(row.tooltip, T["opt." .. key .. ".tip"], key .. ": the tooltip")
		H.eq(v.key, key, key .. ": it saves " .. key)
		H.eq(v.tbl, db, key .. ": in HUDiniDB")
		if key ~= "cursorRing" then
			H.ok(row.when, key .. ": grayed while the ring is off")
			db.cursorRing = false
			H.eq(row.when(), false, key .. ": gray with the ring off")
			db.cursorRing = true
			H.eq(row.when(), true, key .. ": live with the ring on")
		end
	end
	H.eq(ns.defaults.cursorRing, false, "Defaults turns the ring off")
	H.eq(Values(rows[at.HUDini_cursorRingShape].choices), "ring, halo, arrows", "the shapes")
	-- The ranges match Extras/CursorRing.lua's clamps: size 50-600, opacity 0-1.
	local function Range(key) return table.concat(rows[at["HUDini_" .. key]].range or {}, " ") end
	H.eq(Range("cursorRingSize"), "50 600 10", "size: 50 to 600 px, in steps of 10")
	for _, key in ipairs({ "cursorRingAlpha", "cursorRingAlphaCombat", "cursorRingAlphaGroup" }) do
		H.eq(Range(key), "0 1 0.01", key .. ": 0 to 100%, in steps of 1%")
	end

	-- Each change queues an Apply and redraws the ring at once.
	local applies, refreshes = 0, 0
	rawset(ns.HUDini, "QueueApply", function() applies = applies + 1 end)
	ns.RefreshCursorRing = function() refreshes = refreshes + 1 end
	for n, key in ipairs({ "cursorRing", "cursorRingShape", "cursorRingSize",
		"cursorRingAlpha", "cursorRingAlphaCombat", "cursorRingAlphaGroup" }) do
		for _, fn in ipairs(w.callbacks["HUDini_" .. key]) do fn() end
		H.eq(applies, n, key .. ": a change queues one apply")
		H.eq(refreshes, n, key .. ": a change redraws the ring once")
	end
end)

H.test("Game frames: each cursor ring tooltip's first sentence is the same at every level", function()
	local _, ns = ClassWorld("MAGE")
	for _, key in ipairs({ "cursorRing", "cursorRingShape", "cursorRingSize",
		"cursorRingAlpha", "cursorRingAlphaCombat", "cursorRingAlphaGroup" }) do
		local tip = "opt." .. key .. ".tip"
		local first = ns.TEXT[0][tip]:match("^[^.]*%.")
		for level = 1, 2 do
			local text = ns.TEXT[level][tip]
			if text then H.eq(text:match("^[^.]*%."), first, tip .. " at level " .. level) end
		end
	end
end)

H.test("Game frames: Hide the game's objective list, right after the experience bar box (TICK-0257)", function()
	local w, ns = ClassWorld("MAGE")
	local rows, T = w.pages["Game frames"], ns.TEXT[0]
	local at = {}
	for i, r in ipairs(rows) do
		if r.variable then at[r.variable] = i end
	end
	local i = at.HUDini_hideBlizzardObjectives
	H.ok(i, "the box is on Game frames")
	H.eq(i, at.HUDini_hideBlizzardXP + 1, "right after Hide the game's experience bar")
	local v = w.vars.HUDini_hideBlizzardObjectives
	H.eq(v.label, "Hide the objective list", "its label")
	H.eq(rows[i].tooltip, T["opt.hideBlizzardObjectives.tip"], "its tooltip, a plain string")
	H.eq(v.key, "hideBlizzardObjectives", "it saves hideBlizzardObjectives")
	H.eq(v.tbl, w.env.HUDiniDB, "in HUDiniDB")
	local first = T["opt.hideBlizzardObjectives.tip"]:match("^[^.]*%.")
	H.eq(select(2, T["opt.hideBlizzardObjectives.tip"]:gsub("%.", "")), 2, "two sentences at level 0")
	for level = 1, 2 do
		local text = ns.TEXT[level]["opt.hideBlizzardObjectives.tip"]
		H.ok(text, "a tip at level " .. level)
		H.eq(text:match("^[^.]*%."), first, "the same first sentence at level " .. level)
	end
end)

-- The sell marks (DK, 2026-12-18): the last section of Game frames, under
-- Advanced, two boxes that start on and save in HUDiniDB.
H.test("Extras: the bag rows, together at the top: the upgrade box, two sell mark boxes and the delete button box, on by default", function()
	local w, ns = ClassWorld("MAGE")
	local rows, T = w.pages.Extras, ns.TEXT[0]
	local head = 2 -- after the Your bags header and the upgrade numbers
	H.eq(rows[1].header, T["opt.head.bags"], "Your bags first")
	H.eq(rows[2].variable, "HUDini_showBagUpgrades", "the upgrade numbers")
	for n, key in ipairs({ "bagSellCommon", "bagSellBound", "bagDeleteGray" }) do
		local row, v = rows[head + n], w.vars["HUDini_" .. key]
		H.eq(row.variable, "HUDini_" .. key, "row " .. n .. " is " .. key)
		H.eq(v.label, T["opt." .. key], key .. ": the label")
		H.eq(row.tooltip, T["opt." .. key .. ".tip"], key .. ": the tooltip")
		H.eq(v.tbl, w.env.HUDiniDB, key .. ": in HUDiniDB")
		H.eq(ns.defaults[key], true, key .. ": on by default")
	end
	H.eq(T["opt.bagSellCommon"], "Mark common gear to sell")
	H.eq(T["opt.bagSellBound"], "Mark soulbound gear you do not need")
	H.eq(T["opt.bagDeleteGray"], "Show the Delete lowest value item button")
end)

H.test("every More part has rows, and a page has one at most (TICK-0274)", function()
	for _, class in ipairs(CLASSES) do
		local w = PanelWorld(class)
		for _, name in ipairs(w.pageOrder) do
			local rows, marks = w.pages[name], 0
			for i, r in ipairs(rows) do
				if r.advanced then
					marks = marks + 1
					H.ok(rows[i + 1], class .. ": " .. name .. ": a More part with no row")
				end
			end
			H.ok(marks <= 1, class .. ": " .. name .. ": one More part")
		end
	end
end)

H.test("Your spells: a Hunter's Your debuffs group, after Cooldowns, with its own column heads (TICK-0218)", function()
	local w = PanelWorld("HUNTER")
	local ns, T = w.ns, w.ns.TEXT[0]
	ns.KnownSpell = function(spell) return spell == "Serpent Sting" or spell == "Hunter's Mark" or spell == "Rapid Fire" end
	ns.AddMoreSpellRows()
	local rows, at = w.pages["Your spells"], {}
	for i, r in ipairs(rows) do
		if r.header then at[r.header] = i end
		if r.variable then at[r.variable] = i end
	end
	local head = at[T["opt.head.debuffs"]]
	H.ok(head and at[T["opt.head.cooldowns"]] < head, "after Cooldowns")
	H.ok(rows[head + 1].gridHead and rows[head + 1].prefix == "opt.dot", "its column heads")
	H.eq(rows[head + 2].variable, "HUDini_class_debuff_SerpentSting_glow", "Serpent Sting first, as the class file lists it")
	H.eq(rows[head + 3].variable, "HUDini_class_debuff_HuntersMark_glow", "then Hunter's Mark")
	H.ok(rows[head + 4] == nil or rows[head + 4].kind ~= "debuffs", "a debuff you do not know gets no row")
	H.eq(rows[head + 2].kind, "debuffs", "a debuff row")
	H.eq(rows[head + 2].tooltip, T["opt.class.debuff.tip"], "its tooltip")
	-- Each control saves through the debuff's own parts, not the cooldown's.
	local glow = w.vars.HUDini_class_debuff_SerpentSting_glow
	glow.set(true)
	H.eq(ns.GetDebuffGlow("Serpent Sting"), true, "Missing glow saves")
	H.eq(ns.GetCooldownGlow("Serpent Sting"), false, "not as a ready glow")
	w.vars.HUDini_class_debuff_SerpentSting_bar.set(true)
	H.eq(ns.GetDebuffBar("Serpent Sting"), true, "Timer bar saves")
	H.eq(ns.GetTimerBar("Serpent Sting"), false, "not as a cooldown timer bar")
	w.vars.HUDini_class_debuff_SerpentSting_sound.set("raidWarning")
	H.eq(ns.GetDebuffSound("Serpent Sting"), "raidWarning", "Sound saves")
	-- Learn Scorpid Sting: its row joins the group at the next open.
	ns.KnownSpell = function() return true end
	ns.AddMoreSpellRows()
	local after = {}
	for i, r in ipairs(w.pages["Your spells"]) do
		if r.variable then after[r.variable] = i end
	end
	H.ok(after.HUDini_class_debuff_ScorpidSting_glow > after.HUDini_class_debuff_HuntersMark_glow, "a learned debuff joins its group")
end)

H.test("Your spells: a Paladin's Buff timers group: the add box, then a Timer bar for each seal, and an added buff gets its row (TICK-0275)", function()
	local w = PanelWorld("PALADIN")
	local ns, T = w.ns, w.ns.TEXT[0]
	local known = { ["Seal of Righteousness"] = true, ["Seal of the Crusader"] = true, ["Righteous Fury"] = true,
		["Lay on Hands"] = true }
	ns.KnownSpell = function(spell) return known[spell] == true end
	w.env.C_Spell.GetSpellName = function(id) return id == 20154 and "Seal of Righteousness" or id == 19705 and "Well Fed" or nil end
	ns.AddMoreSpellRows()
	local rows, head = w.pages["Your spells"], nil
	for i, r in ipairs(rows) do
		if r.header == T["opt.head.buffTimers"] then head = i end
	end
	H.ok(head, "a Buff timers header")
	H.eq(rows[head].tooltip, T["opt.head.buffTimers.tip"], "its tooltip")
	local cd
	for i, r in ipairs(rows) do
		if r.header == T["opt.head.cooldowns"] then cd = i end
	end
	H.ok(cd and cd < head, "after Cooldowns")
	H.eq(rows[head + 1].name, T["opt.buffTimerAdd"], "first the Add a buff timer box")
	H.ok(rows[head + 1].textSetting, "a text box")
	H.ok(rows[head + 2].gridHead and rows[head + 2].prefix == "opt.buff", "then its column heads")
	local want = { "Seal of Righteousness", "Seal of the Crusader", "Righteous Fury" }
	for i, name in ipairs(want) do
		local r = rows[head + 2 + i]
		H.eq(r and r.name, name, "row " .. i .. ": " .. name .. ", the class file's order")
		H.eq(r.kind, "buffs", name .. ": a buff timer row")
		H.eq(r.columns.glow, nil, name .. ": no glow")
		H.eq(r.columns.sound, nil, name .. ": no sound")
		H.eq(r.tooltip, T["opt.class.buffTimer.tip"], name .. ": its tooltip")
		H.eq(r.look.id, ns.BuffTimerLookId(name), name .. ": its own texture button")
	end
	H.eq(rows[head + 6], nil, "a seal you do not know gets no row")
	-- The Timer bar box saves the buff's bar, not the cooldown's.
	local bar = w.vars.HUDini_class_bufftimer_SealofRighteousness_bar
	bar.set(true)
	H.eq(ns.GetBuffBar("Seal of Righteousness"), true, "Timer bar saves the buff timer")
	H.eq(ns.GetTimerBar("Seal of Righteousness"), false, "not the cooldown's")
	H.eq(bar.get(), true, "and reads it back")
	-- The add box: an ID adds the buff, says so, and its row comes next.
	local add = w.vars.HUDini_class_bufftimer_add
	H.eq(add.get(), "", "the box reads empty")
	w.printed = {}
	add.set("19705")
	H.ok(H.printed(w, "Well Fed"), "it says what it added")
	H.eq(ns.GetBuffBar("Well Fed"), true, "its bar is on")
	rows = w.pages["Your spells"]
	H.eq(rows[#rows].name, "Well Fed", "its row, at the group's end")
	H.eq(rows[#rows].kind, "buffs", "a buff timer row")
	w.printed = {}
	add.set("424242")
	H.ok(H.printed(w, "424242"), "an ID with no spell: it says so")
end)

H.test("Your spells: a Shaman's Flame Shock cooldown bar and debuff bar each keep their own look and texture tip (TICK-0218 review)", function()
	local w = PanelWorld("SHAMAN")
	local ns, T = w.ns, w.ns.TEXT[0]
	ns.KnownSpell = function() return true end
	ns.ClassDB().timerBars = { ["Flame Shock"] = true }
	ns.AddMoreSpellRows()
	local cd, dot
	for _, r in ipairs(w.pages["Your spells"]) do
		if r.grid and r.name == "Flame Shock" then
			if r.kind == "debuffs" then dot = r elseif r.kind == "cooldowns" then cd = r end
		end
	end
	H.ok(cd and dot, "a cooldown row and a debuff row")
	H.eq(cd.look.id, ns.TimerLookId("Flame Shock"), "the cooldown bar's look")
	H.eq(dot.look.id, ns.DebuffTimerLookId("Flame Shock"), "the debuff bar's own look")
	H.ok(cd.look.id ~= dot.look.id, "two looks")
	H.eq(dot.look.tip, T["opt.dot.bar.tip"], "the debuff's texture tip")
	H.eq(cd.look.tip, T["opt.cd.bar.tip"], "the cooldown's texture tip")
end)
