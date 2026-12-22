--[[--------------------------------------------------------------------------
	HUDini - Setup

	HUDini setup (D-007): a welcome, five short steps, and a last page.

		size    how large the HUD is, and where it stands
		idle    when it shows
		game    what of the game's own screen steps aside
		feed    whether the feed runs, how large, and where
		class   the alerts for your class (D-047); skipped when there are none

	Every pick writes its keys at once, and the real HUD behind the window
	shows the result. Each step has a default, so a player who only clicks
	Next ends with the defaults.

	A plain window in the HUD's own skin (Options/Widgets.lua): no secure
	template, no protected frame. It writes settings only, through the same
	keys as the options. It shows at login until it has closed once
	(welcomeSeen, saved per account), and on /hud setup.

	Every exit (Finish, Finish for now, the close button, Escape, Open
	Options) runs one Finish: the HUD and the feed lock, the samples go, and
	setup counts as seen. Nothing else is an exit. A fight hides it without a
	Finish, and it comes back on the same page when the fight ends. A loading
	screen, a loss of control or Alt-Z does not close it: setup is not in
	UISpecialFrames.

	Only Escape is a key: Enter and every other key go on to the game, so
	the player can open chat and type the /hud commands the pages name.
----------------------------------------------------------------------------]]

local _, ns = ...

local Text = ns.Text

local WIDTH, PAD, GAP = 560, 20, 8
local INNER = WIDTH - 2 * PAD
local HEAD = 56                   -- the title and the line of steps
local FIRST, SIZE_PAGE, IDLE_PAGE, GAME_PAGE, FEED_PAGE, CLASS_PAGE, LAST = 1, 2, 3, 4, 5, 6, 7
local LOGIN_DELAY = 2             -- seconds after the loading screen
local SCALE_EPSILON = 0.005

-- What the game step's switches write (D-018). Each key keeps its own
-- Options row, on Game frames.
local GAME = {
	{ text = "setup.game.frames", keys = { "hideBlizzardPlayer", "hideBlizzardTarget", "hideBlizzardPet",
		"hideBlizzardPetBar", "hideBlizzardParty", "hideBlizzardCastBar" } },
	{ text = "setup.game.xp", keys = { "hideBlizzardXP" } },
	{ text = "setup.game.quiet", keys = { "bagBarMouseover", "menuBarMouseover" } },
}
local FEED_KEYS = { "showFeed", "feedQuestProgress", "feedUpgrade" }
local FEED_SIZES = {
	{ text = "setup.feed.small",  font = 12, width = 360 },
	{ text = "setup.feed.medium", font = 14, width = 420, isDefault = true },
	{ text = "setup.feed.large",  font = 17, width = 500 },
}
-- The class step's small switches (TICK-0180): two columns.
local MINI_W, MINI_H, MINI_GAP = (INNER - 10) / 2, 30, 6

ns.setupOpen = false

local frame, parts
local page = FIRST
local isOpen = false        -- open, or hidden for a fight and coming back
local hiddenForFight = false
local wantOpen = false      -- asked for in a fight: open when it ends
local secondRun = false     -- setup had closed before this run opened
local offered = false       -- the game step has turned its first switch on
local own = {}              -- the values at open, for "Keep your own"
local feedMoving = false    -- Move the feed: the feed alone is unlocked
local lastSound             -- the class step: the buff sound its switch puts back

local function DB() return HUDiniDB end

local function Apply()
	ns.HUDini:Apply()
end

-- Lock the feed (Move the feed) and the HUD (Move the HUD).
local function Lock()
	if feedMoving then
		feedMoving = false
		ns.FeedUnlock(false)
	end
	local db = DB()
	if db.locked then return end
	db.locked = true
	ns.HUDini:ApplyLock()
	ns.Fire("SAVED")
end

-- The feed's sample lines (Feed/Watch.lua): on while the feed step shows.
local function Samples(on)
	ns.FeedSamples(on)
end

-- Test mode's sample target alone (Pages/TestMode.lua): on while the size
-- step shows, so you size and place the whole HUD. A real target wins.
local function SampleTarget(on)
	ns.SampleTargetOnly(on)
end

--------------------------------------------------------------------------------
-- The pages
--
-- A choice: label, line (the explanation under it, or nil), isDefault,
-- picked() (it matches the saved values now) and pick() (write and apply).
-- own[page] holds the values at open when no choice matched them: the
-- page then lists "Keep your own", which puts those values back.
--------------------------------------------------------------------------------

local function Choice(label, line, isDefault, picked, pick)
	return { label = label, line = line, isDefault = isDefault, picked = picked, pick = pick }
end

local function FlairChoice(level)
	return Choice(Text("flair." .. level), Text("flair." .. level .. ".tip"), level == 0,
		function() return ns.FlairLevel() == level end,
		function() DB().flair = level; Apply() end)
end

local function IdleChoice(key, value)
	return Choice(Text("setup.s2." .. key), Text("setup.s2." .. key .. ".line"), value,
		function() return DB().hideWhenIdle == value end,
		function() DB().hideWhenIdle = value; Apply() end)
end

local function SameScale(a, b)
	return type(a) == "number" and math.abs(a - b) < SCALE_EPSILON
end

local function ScaleChoice(key, value)
	return Choice(Text("setup.s3." .. key), Text("setup.s3." .. key .. ".line"), value == 1.0,
		function() return SameScale(DB().scale, value) end,
		function() DB().scale = value; Apply() end)
end

-- One choice sets each of keys to its value in values, in the same order,
-- and is picked when all of them have it.
local function AllChoice(texts, keys, key, values, isDefault)
	return Choice(Text(texts .. "." .. key), Text(texts .. "." .. key .. ".line"), isDefault,
		function()
			for i, k in ipairs(keys) do
				if (DB()[k] and true or false) ~= values[i] then return false end
			end
			return true
		end,
		function()
			for i, k in ipairs(keys) do DB()[k] = values[i] end
			Apply()
		end)
end

-- A switch that turns some keys together. It is on when all of them are, so
-- one click makes a mix whole.
local function Group(group)
	local function On()
		for _, k in ipairs(group.keys) do
			if not DB()[k] then return false end
		end
		return true
	end
	return {
		label = Text(group.text), line = Text(group.text .. ".line"), checked = On,
		enabled = function() return true end,
		click = function()
			local on = not On()
			for _, k in ipairs(group.keys) do DB()[k] = on end
			Apply()
		end,
	}
end

-- The values a page writes, copied out of the saved table.
local function Copy(keys)
	local out, db = {}, DB()
	for _, k in ipairs(keys) do out[k] = db[k] end
	return out
end

local function PutBack(values)
	local db = DB()
	for k, v in pairs(values) do db[k] = v end
	Apply()
end

-- The steps, by page number. Each gives its choices or its switches (boxes,
-- or minis in two columns), the keys a "Keep your own" puts back, and its
-- texts' keys: texts names the question, intro, and under, when there, the
-- line below. more(), when there, gives further lines. after(), when there,
-- runs after a pick on the step.
local STEPS = {
	[FIRST] = {
		texts = "setup.p1",
		under = "setup.p1.under",
		choices = function() return { FlairChoice(0), FlairChoice(1), FlairChoice(2) } end,
	},
	[SIZE_PAGE] = {
		texts = "setup.s3",
		intro = "setup.size.intro",
		under = "setup.size.under",
		keys = function() return { "scale" } end,
		ownValue = function(values)
			local scale = values.scale
			if type(scale) ~= "number" then return nil end
			return ("%d%%"):format(math.floor(scale * 100 + 0.5))
		end,
		choices = function()
			return { ScaleChoice("small", 0.85), ScaleChoice("medium", 1.0), ScaleChoice("large", 1.2) }
		end,
	},
	[IDLE_PAGE] = {
		texts = "setup.s2",
		intro = "setup.s2.intro",
		under = "setup.s2.under",
		choices = function() return { IdleChoice("smart", true), IdleChoice("always", false) } end,
	},
	[GAME_PAGE] = {
		texts = "setup.game",
		intro = "setup.game.intro",
		boxes = function()
			local list = {}
			for i, group in ipairs(GAME) do list[i] = Group(group) end
			return list
		end,
		-- A hidden Action Bar 2 or 3 stays on the HUD: true only in the row
		-- layout, which reads Action Bars 1-3 shown or not (HUD/Scan.lua).
		-- The packed layout reads the bars on screen, so there it is not
		-- said (TICK-0085). Edit Mode hides the gryphons (D-024).
		more = function()
			local gryphons = Text("setup.s6.gryphons", ns.GryphonBoxName())
			return DB().layoutMode == "bar" and Text("setup.s6.lesson") .. "\n\n" .. gryphons or gryphons
		end,
	},
	[FEED_PAGE] = {
		texts = "setup.feed",
		intro = "setup.feed.intro",
		under = "setup.feed.under",
		keys = function() return FEED_KEYS end,
		-- The feed on: its samples show (they follow the kinds that are
		-- on). Off: the feed locks, as no box is left to drag.
		after = function()
			if DB().showFeed then
				Samples(true)
			elseif feedMoving then
				feedMoving = false
				ns.FeedUnlock(false)
			end
		end,
		choices = function()
			return {
				AllChoice("setup.feed", FEED_KEYS, "off", { false, false, false }, false),
				AllChoice("setup.feed", FEED_KEYS, "on", { true, false, false }, true),
				AllChoice("setup.feed", FEED_KEYS, "hints", { true, true, true }, false),
			}
		end,
	},
	-- The alerts for your class (TICK-0180): switches from the class file,
	-- then the alerts already on. Its texts name the class (classArg). Go
	-- skips it when it has nothing.
	[CLASS_PAGE] = {
		texts = "setup.class",
		intro = "setup.class.intro",
		under = "setup.class.under",
		classArg = true,
		minis = function() return ns.SetupClassBoxes() end,
		onLines = true,
	},
}

local function StepChoices(step) return step.choices and step.choices() or {} end

local function AnyPicked(choices)
	for _, c in ipairs(choices) do
		if c.picked() then return true end
	end
	return false
end

-- At open: for each page whose saved values match no choice, keep a copy,
-- so the page can offer "Keep your own".
local function TakeOwn()
	own = {}
	for n, step in pairs(STEPS) do
		if step.keys and not AnyPicked(StepChoices(step)) then own[n] = Copy(step.keys()) end
	end
end

-- The page's choices now, with "Keep your own" last when it applies.
local function Choices(n)
	local step = STEPS[n]
	local list = StepChoices(step)
	local values = own[n]
	if values then
		local value = step.ownValue and step.ownValue(values)
		local label = value and Text("setup.keepOwnValue", value) or Text("setup.keepOwn")
		local others = { unpack(list) }
		list[#list + 1] = Choice(label, nil, false,
			function() return not AnyPicked(others) end,
			function() PutBack(values) end)
	end
	return list
end

--------------------------------------------------------------------------------
-- The class step: the alerts for your class (TICK-0180). The last page: the
-- bars HUDini does not read
--------------------------------------------------------------------------------

-- The alert keys in the order the class step's "Already on" lists them, with the
-- row that turns each one on.
local ALERTS = {
	{ key = "interrupt", row = "glowOnKickable", text = "setup.class.interrupt" },
	{ key = "dispel",    row = "warnDispel",     text = "setup.class.dispel" },
	{ key = "purge",     row = "showPurgeable",  text = "setup.class.purge" },
	{ key = "keepUp",    row = "warnKeepUp",     text = "setup.class.keepUp" },
	-- The shield (TICK-0260): a Mage's Ice Barrier or Mana Shield, its own
	-- row. A shield the keepUp line names already is said there, once.
	{ key = "shield",    row = "warnShield",     text = "setup.class.shield" },
	-- The buffs tracked from the start (TICK-0204, TICK-0209): Arcane
	-- Intellect and the armor for a Mage. They show by the health bar with
	-- the tracked buff alert, so its row turns the line on.
	{ key = "trackBuff", row = "warnOwnBuff",    text = "setup.class.trackBuff" },
}

-- A name that counts for one already named (a group in auraMap, such as a
-- Mage's three armors) is said once: one on counts for all.
local function SameGroup(named, name)
	if not ns.AuraNamesFor then return false end
	for _, other in ipairs(named) do
		for _, aura in ipairs(ns.AuraNamesFor(other)) do
			if aura == name then return true end
		end
	end
	return false
end

-- The spells a class value names, in a fixed order: a name, a list, a
-- dispel table by type (sorted by type), or a purge table with .spell.
local function Spells(key, value)
	if type(value) ~= "table" then return { value } end
	if key == "purge" and value.spell ~= nil then return { value.spell } end
	if key == "dispel" then
		local types = {}
		for t in pairs(value) do types[#types + 1] = t end
		table.sort(types)
		local list = {}
		for i, t in ipairs(types) do list[i] = value[t] end
		return list
	end
	return value
end

-- A spell as the player reads it: its name. A spell ID (a pick saved by
-- ID) reads its name from the game. Anything else (false is "None") is nil.
local function SpellName(spell)
	if type(spell) == "string" then return spell ~= "" and spell or nil end
	if type(spell) == "number" then
		return (C_Spell.GetSpellName and C_Spell.GetSpellName(spell)) or tostring(spell)
	end
	return nil
end

-- The alert lines for the class now, out of combat. Returns the lines (a
-- list of texts, maybe empty) and whether the class file names an alert
-- spell the player does not know yet. A row that is off counts as no alert.
function ns.SetupAlertLines()
	local db, lines, unknown, named = DB(), {}, false, false
	-- The combat buffs the keepUp line covers: a tracked buff of the same
	-- group (a Warlock's armor is in both lists) is said there, once.
	local covered
	for _, alert in ipairs(ALERTS) do
		local value = db[alert.row] and ns.ClassValue(alert.key)
		local spells = value and Spells(alert.key, value) or {}
		local known = {}
		for _, spell in ipairs(spells) do
			local name = SpellName(spell)
			if (alert.key == "trackBuff" or alert.key == "shield") and covered and SameGroup(covered, name) then
				name = nil
			end
			if name then
				named = true
				if ns.KnownSpell(spell) then
					if alert.key ~= "trackBuff" or not SameGroup(known, name) then
						known[#known + 1] = name
					end
				else
					unknown = true
				end
			end
		end
		if #known > 0 then
			-- The interrupt and tracked buff lines name every known spell; the
			-- others the first.
			local all = alert.key == "interrupt" or alert.key == "trackBuff"
			local name = all and table.concat(known, ", ") or known[1]
			lines[#lines + 1] = Text(alert.text, name)
			if alert.key == "keepUp" then covered = known end
		end
	end
	return lines, unknown, named
end

-- The "Already on" block: "Already on:" and the lines, then "More
-- start as you learn their spells." when the class file names an alert
-- spell you do not know yet. nil when there is nothing to say.
local function OnBlock()
	local lines, unknown = ns.SetupAlertLines()
	local out = {}
	if #lines > 0 then
		out[1] = Text("setup.class.on")
		for _, line in ipairs(lines) do out[#out + 1] = line end
	end
	if unknown then out[#out + 1] = Text("setup.class.more") end
	return #out > 0 and table.concat(out, "\n") or nil
end

-- A switch of the class step: label, checked(), enabled() and click() (write
-- and apply one pick). A gray one keeps its state and takes no click.
-- A bell box is only for a spell you know (TICK-0201), so it is never gray.
local function BellBox(name)
	return {
		spell = name,
		label = Text("setup.class.bell", name),
		checked = function() return ns.GetReadyAlert(name) end,
		enabled = function() return true end,
		-- Glow and sound (D-048, ns.SetReadyAlert): the timer bar stays as it is.
		click = function() ns.SetReadyAlert(name, not ns.GetReadyAlert(name)) end,
	}
end

-- Sound when a buff is missing: gray as its Options row is, with no note.
-- A check puts back the sound picked before (at open, or before an
-- uncheck), else the default; an uncheck sets Off.
local function SoundBox()
	return {
		isSound = true,
		label = Text("setup.class.sound"),
		checked = function() return ns.GetKeepUpSoundChoice() ~= "off" end,
		enabled = function()
			local db = DB()
			-- The shield row counts only with a shield list (TICK-0260).
			local shield = db.warnShield and ns.ClassDefault("shield") ~= nil
			return db.showHealth and (db.warnOwnBuff or db.warnKeepUp or shield) and true or false
		end,
		click = function()
			-- The choice, not its key: a check puts back its volume too.
			local choice = ns.GetKeepUpSoundValue()
			if choice then
				lastSound = choice
				ns.SetKeepUpSound("off")
			else
				ns.SetKeepUpSound(lastSound or ns.MISSING_SOUND_DEFAULT)
			end
		end,
	}
end

-- A missing item (TICK-0182): only for a row whose spell you know. The label
-- names the item as the game does; an item the game has not loaded yet
-- takes its spell's name until it has (Alerts/ asks at login). Gray
-- without the health bar, as the icon sits by it.
local function ItemBox(row)
	local spell = row.make or (type(row.needs) == "table" and row.needs[1]) or row.needs
	local name = ns.MissingItemName(row) or tostring(spell)
	return {
		isItem = true,
		item = name,
		label = Text("setup.class.item", name),
		checked = function() return ns.GetMissingItem(row.key) end,
		enabled = function() return DB().showHealth and true or false end,
		click = function() ns.SetMissingItem(row.key, not ns.GetMissingItem(row.key)) end,
	}
end

-- At most this many bell boxes; the other spells are in Options.
local MAX_BELLS = 4

-- The class file's spell names in a list field, once each, in order.
local function Names(key)
	local out, seen, list = {}, {}, ns.ClassDefault(key)
	if type(list) ~= "table" then return out, seen end
	for _, name in ipairs(list) do
		if type(name) == "string" and name ~= "" and not seen[name] then
			seen[name] = true
			out[#out + 1] = name
		end
	end
	return out, seen
end

-- The class step's switches, in order: up to four bells, then the buff sound when the
-- class file has keepUp or shield (TICK-0260) or starts the sound on (keepUpSoundOn: a Priest has
-- no keepUp, and its sound is for a tracked buff), then a missing item for
-- each row whose spell you know (TICK-0182). A bell is only for a known
-- spell of the class file's readyAlert (TICK-0201): those in readyAlertOn
-- first, then the others, each part in readyAlert order. A field the class
-- file does not have gives no box.
function ns.SetupClassBoxes()
	local list = {}
	local spells = Names("readyAlert")
	local _, startsOn = Names("readyAlertOn")
	local known = {}
	for _, name in ipairs(spells) do
		if ns.KnownSpell(name) then known[#known + 1] = name end
	end
	for _, first in ipairs({ true, false }) do
		for _, name in ipairs(known) do
			if (startsOn[name] == true) == first and #list < MAX_BELLS then list[#list + 1] = BellBox(name) end
		end
	end
	if ns.ClassDefault("keepUp") ~= nil or ns.ClassDefault("shield") ~= nil
		or ns.ClassDefault("keepUpSoundOn") == true then
		list[#list + 1] = SoundBox()
	end
	for _, row in ipairs(ns.MissingItemRows()) do
		if ns.MissingItemKnown(row) then list[#list + 1] = ItemBox(row) end
	end
	return list
end

-- The class step shows when an alert is on, or there is more than one switch
-- to choose from: a new character has nothing to read there yet.
local function HasClassPage()
	return #ns.SetupClassBoxes() > 1 or #ns.SetupAlertLines() > 0
end

-- The step count: 5 with the class step, else 4.
local function StepCount()
	return HasClassPage() and LAST - 2 or LAST - 3
end

-- Action Bars 4-8 that are on screen and hold an action, while Row mode
-- is "a row each for Bars 1-3". Returns the bar numbers.
function ns.SetupUnreadBars()
	local db, out = DB(), {}
	if db.layoutMode ~= "bar" then return out end
	for _, bar in ipairs(ns.BAR_LAYOUT) do
		local f = bar.order >= 4 and _G[bar.frame]
		if f and f:IsShown() then
			for slot = bar.first, bar.first + 11 do
				if ns.SlotAction(slot) then
					out[#out + 1] = bar.order
					break
				end
			end
		end
	end
	return out
end

-- "Action Bar 5", "Action Bars 5 and 6", "Action Bars 4, 5 and 6".
local function BarNames(list)
	if #list == 1 then return Text("setup.p7.bar", list[1]) end
	local head = {}
	for i = 1, #list - 1 do head[i] = tostring(list[i]) end
	return Text("setup.p7.barsList", table.concat(head, ", "), tostring(list[#list]))
end

--------------------------------------------------------------------------------
-- The window
--------------------------------------------------------------------------------

local Paint, Go, Finish
local sampling = false      -- the last page: its sample fight runs

-- The last page's sample fight: test mode, for as long as the page shows.
local function Sample(on)
	if on ~= sampling and on ~= (ns.testing and true or false) then ns.TestMode() end
	sampling = on and ns.testing and true or false
end

-- The text parts, top to bottom. Each page shows some of them.
local PARTS = { "top", "intro", "question", "alerts", "body", "bars", "under", "more", "changes", "last" }

local function Label(parent, font)
	local fs = ns.Widgets.Text(parent, font)
	fs:SetWordWrap(true)
	return fs
end

-- A card you click: a choice has a dot at its left, a switch has its
-- control at its right. The chosen one stands in gold.
local function Card(parent, width, isSwitch)
	local r = CreateFrame("Button", nil, parent)
	r:SetWidth(width)
	ns.Widgets.Face(r)
	local left = 12
	if isSwitch then
		r.check = ns.Widgets.Switch(r)
		r.check:SetPoint("RIGHT", -10, 0)
		r.check:HookScript("OnEnter", function() r.over = true r.Paint() end)
		r.check:HookScript("OnLeave", function() r.over = false r.Paint() end)
	else
		r.dot = ns.Widgets.Art(r, "Knob", "ARTWORK", 10, 10) -- locale: skip a file name
		r.dot:SetPoint("LEFT", 12, 0)
		left = 32
	end
	r.name = Label(r, "GameFontHighlight")
	r.name:SetWordWrap(false)
	r.tag = Label(r, "GameFontDisableSmall")
	r.tag:SetWordWrap(false)
	r.tag:SetPoint("LEFT", r.name, "RIGHT", 6, 0)
	r.line = Label(r, "GameFontHighlightSmall")
	r.line:SetAlpha(0.7)
	r.line:SetWidth(width - left - (isSwitch and 60 or 12))
	r.left = left
	return r
end

-- Its words, and as high as they need. Returns the height.
local function Write(r, name, tag, line)
	r.name:SetText(name)
	r.tag:SetText(tag or "")
	r.line:SetText(line or "")
	r.line:SetShown(line ~= nil)
	r.name:ClearAllPoints()
	local h = MINI_H
	if line then
		r.name:SetPoint("TOPLEFT", r.left, -8)
		r.line:SetPoint("TOPLEFT", r.name, "BOTTOMLEFT", 0, -4)
		h = 8 + 13 + 4 + r.line:GetStringHeight() + 8
	else
		r.name:SetPoint("LEFT", r.left, 0)
	end
	r:SetHeight(h)
	r:Show()
	return h
end

local function Row(parent)
	local r = Card(parent, INNER)
	r:SetScript("OnClick", function()
		if not r.choice then return end
		ns.Widgets.Click()
		local step = STEPS[page]
		r.choice.pick()
		if step.after then step.after() end
		ns.Fire("SAVED")
		Paint()
	end)
	return r
end

local function FillRow(r, choice)
	r.choice = choice
	r.chosen = choice.picked()
	r.dot:SetVertexColor(unpack(r.chosen and ns.Theme.gold or ns.Theme.edgeSoft))
	r.name:SetFontObject(r.chosen and "GameFontNormal" or "GameFontHighlight")
	r.Paint()
	return Write(r, choice.label, choice.isDefault and Text("setup.default") or nil, choice.line)
end

-- The whole card is the switch's target. A click makes the one pick, tells
-- the options and repaints the page.
local function SwitchRow(parent, width)
	local r = Card(parent, width, true)
	local function Click()
		local box = r.box
		if not (box and box.enabled()) then return end
		box.click()
		ns.Fire("SAVED")
		Paint()
	end
	r:SetScript("OnClick", function()
		ns.Widgets.Click(not r.check.on)
		Click()
	end)
	r.check.OnPick = Click
	return r
end

local function FillSwitch(r, box)
	r.box = box
	-- A gray one keeps its state, so the player sees what starts on.
	r.check:Set(box.checked())
	r.live = box.enabled()
	r:EnableMouse(r.live)
	r.check:SetLive(r.live)
	r.name:SetFontObject(r.live and "GameFontHighlight" or "GameFontDisable")
	r.Paint()
	return Write(r, box.label, nil, box.line)
end

local function Build()
	local W = ns.Widgets
	local f = W.Shell("HUDiniSetup", WIDTH)

	local p = { rows = {}, boxes = {}, minis = {}, marks = {}, title = f.title, x = f.close }
	p.version = Label(f, "GameFontDisableSmall")
	p.version:SetPoint("BOTTOMLEFT", p.title, "BOTTOMRIGHT", 8, 1)
	p.counter = Label(f, "GameFontDisableSmall")
	p.counter:SetPoint("RIGHT", p.x, "LEFT", -8, 0)
	p.x:SetScript("OnClick", function() Finish() end)
	W.Explain(p.x, "setup.skip")

	-- One mark for each step; the ones behind you and the one you are on
	-- are gold.
	for i = 1, LAST - 2 do
		p.marks[i] = f:CreateTexture(nil, "ARTWORK")
		p.marks[i]:SetHeight(3)
	end

	p.top      = Label(f, "GameFontHighlight")      -- page 1's pitch, or the second-run line
	p.intro    = Label(f, "GameFontHighlight")      -- the steps
	p.question = Label(f, "GameFontNormalLarge")
	p.alerts   = Label(f, "GameFontHighlightSmall") -- the class step's Already on
	p.body     = Label(f, "GameFontHighlight")      -- the last page
	p.bars     = Label(f, "GameFontHighlight")      -- the last page
	p.under    = Label(f, "GameFontDisableSmall")
	p.more     = Label(f, "GameFontDisableSmall")
	p.changes  = Label(f, "GameFontDisableSmall")   -- page 1
	p.last     = Label(f, "GameFontHighlight")      -- the last page
	for _, key in ipairs(PARTS) do
		p[key]:SetWidth(INNER)
	end

	-- The size step: Move the HUD, a toggle that says Lock while the HUD is
	-- unlocked (TICK-0096).
	p.moveHud = W.Button(f, 130, function()
		if DB().locked then
			DB().locked = false
			ns.HUDini:ApplyLock()
			ns.Fire("SAVED")
		else
			Lock()
		end
		ns.HUDini:UpdateVisibility()
		Paint()
	end)

	-- The feed step, while the feed is on: "Size:", three size buttons, and
	-- Move the feed, a toggle that unlocks the feed alone.
	p.sizeLabel = Label(f, "GameFontHighlightSmall")
	p.sizeLabel:SetWordWrap(false)
	p.sizes = {}
	for i, size in ipairs(FEED_SIZES) do
		local b = W.Button(f, 80, function()
			local db = DB()
			db.feedFontSize, db.feedWidth = size.font, size.width
			ns.ApplyFeed()
			ns.Fire("SAVED")
			Paint()
		end)
		b.size = size
		p.sizes[i] = b
	end
	p.moveFeed = W.Button(f, 130, function()
		feedMoving = not feedMoving
		ns.FeedUnlock(feedMoving)
		Paint()
	end)

	-- The last page: a look at the HUD with everything on it.
	p.sample = W.Button(f, 170, function()
		Sample(not (sampling and ns.testing))
		Paint()
	end)

	-- The buttons: two on the left, the main one on the right, in gold.
	p.left1 = W.Button(f)
	p.left2 = W.Button(f)
	p.main  = W.Button(f)
	p.main:SetHeight(26)
	p.main:Choose(true)

	-- Escape is Finish for now; every other key, Enter too, goes on to the
	-- game. Setup takes Escape itself and is not in UISpecialFrames: the
	-- game hides those at every loading screen, on a loss of control and on
	-- Alt-Z, and none of those is an exit. No OnHide closes setup for the
	-- same reason. SetPropagateKeyboardInput is blocked in combat; setup is
	-- hidden in a fight, and the guard keeps it that way.
	f:EnableKeyboard(true)
	f:SetPropagateKeyboardInput(true)
	f:SetScript("OnKeyDown", function(self, key)
		if InCombatLockdown() then return end
		local escape = key == "ESCAPE"
		self:SetPropagateKeyboardInput(not escape)
		if escape then Finish() end
	end)
	f.parts = p -- for the tests
	frame, parts = f, p
end

local function SetButton(b, key, fn)
	b:SetShown(key ~= nil)
	if not key then return end
	b:Fit(Text(key), 100)
	b.fn = fn
	b.OnPick = fn
end

-- Fill in page n at the flair level now and stack its parts. Returns where
-- they end.
local function Fill(n)
	local p, step = parts, STEPS[n]
	local db = DB()
	p.title:SetText(Text("setup.title"))
	-- The same words as the About window's version line.
	p.version:SetText(ns.VERSION ~= "unknown" and Text("about.version", ns.VERSION) or Text("about.versionUnknown"))
	local isStep, count = n > FIRST and n < LAST, StepCount()
	p.counter:SetText(isStep and Text("setup.step", n - 1, count) or "")
	local each = (INNER - (count - 1) * 4) / count
	for i, mark in ipairs(p.marks) do
		mark:SetShown(i <= count)
		mark:SetWidth(each)
		mark:ClearAllPoints()
		mark:SetPoint("TOPLEFT", PAD + (i - 1) * (each + 4), -40)
		mark:SetColorTexture(unpack(i < n and ns.Theme.gold or ns.Theme.edgeSoft))
	end
	-- The class step's texts name the class.
	local class = step and step.classArg and (UnitClass("player")) or nil
	local function T(key)
		if class then return Text(key, class) end
		return Text(key)
	end

	for _, key in ipairs(PARTS) do p[key]:Hide() end
	for _, list in ipairs({ p.rows, p.boxes, p.minis, p.sizes }) do
		for _, r in ipairs(list) do r:Hide() end
	end
	p.moveHud:Hide()
	p.sample:Hide()
	p.sizeLabel:Hide()
	p.moveFeed:Hide()

	-- Everything stands under what came before it.
	local y = HEAD
	local function At(part, x)
		part:ClearAllPoints()
		part:SetPoint("TOPLEFT", frame, "TOPLEFT", x or PAD, -y)
		part:Show()
	end
	local function Add(part, text)
		part:SetText(text)
		At(part)
		y = y + part:GetStringHeight() + GAP
	end
	local function Stack(list, made, make, fill)
		for i, item in ipairs(list) do
			made[i] = made[i] or make(frame, INNER)
			At(made[i])
			y = y + fill(made[i], item) + MINI_GAP
		end
		if #list > 0 then y = y + GAP - MINI_GAP end
	end

	if step then
		-- A second run says what Next does now, not what HUDini is (TICK-0083).
		if n == FIRST then Add(p.top, secondRun and Text("setup.p1.again") or Text("setup.p1.pitch")) end
		if step.intro then Add(p.intro, T(step.intro)) end
		Add(p.question, T(step.texts .. ".question"))
		Stack(Choices(n), p.rows, Row, FillRow)
		Stack(step.boxes and step.boxes() or {}, p.boxes, SwitchRow, FillSwitch)
		-- The class step's switches: left to right, then down.
		local minis = step.minis and step.minis() or {}
		for i, box in ipairs(minis) do
			local r = p.minis[i] or SwitchRow(frame, MINI_W)
			p.minis[i] = r
			local right = i % 2 == 0
			At(r, right and PAD + MINI_W + 10 or PAD)
			FillSwitch(r, box)
			if right or i == #minis then y = y + MINI_H + MINI_GAP end
		end
		if #minis > 0 then y = y + GAP - MINI_GAP end

		if n == SIZE_PAGE then
			p.moveHud:Fit(Text(db.locked and "setup.size.move" or "setup.lock"), 130)
			p.moveHud:Choose(not db.locked)
			At(p.moveHud)
			y = y + 22 + GAP
		elseif n == FEED_PAGE and db.showFeed then
			-- No row at all while the feed is off.
			local x = PAD
			p.sizeLabel:SetText(Text("setup.feed.size"))
			p.sizeLabel:ClearAllPoints()
			p.sizeLabel:SetPoint("TOPLEFT", frame, "TOPLEFT", x, -(y + 5))
			p.sizeLabel:Show()
			x = x + p.sizeLabel:GetStringWidth() + 8
			for _, b in ipairs(p.sizes) do
				local size = b.size
				local label = Text(size.text)
				if size.isDefault then label = label .. " " .. Text("setup.default") end
				b:Fit(label, 70)
				-- Picked when both values match.
				b:Choose(db.feedFontSize == size.font and db.feedWidth == size.width)
				At(b, x)
				x = x + b:GetWidth() + 6
			end
			p.moveFeed:Fit(Text(feedMoving and "setup.lock" or "setup.feed.move"), 110)
			p.moveFeed:Choose(feedMoving)
			At(p.moveFeed, WIDTH - PAD - p.moveFeed:GetWidth())
			y = y + 22 + GAP
		end

		local on = step.onLines and OnBlock()
		if on then Add(p.alerts, on) end
		if step.under then Add(p.under, T(step.under)) end
		if step.more then Add(p.more, step.more()) end
		if n == FIRST then Add(p.changes, Text("setup.p1.changes")) end
	else
		Add(p.question, Text("setup.p7.question"))
		Add(p.body, db.hideWhenIdle and Text("setup.p7.body") or Text("setup.p7.bodyAlways"))
		local bars = ns.SetupUnreadBars()
		if #bars > 0 then Add(p.bars, Text("setup.p7.bars", BarNames(bars))) end
		p.sample:Fit(Text(sampling and ns.testing and "setup.sample.stop" or "setup.sample"), 170)
		p.sample:Choose(sampling and ns.testing or false)
		At(p.sample)
		y = y + 22 + GAP
		Add(p.last, Text("setup.p7.last"))
	end

	return y
end

-- The page you are on, in a window that is one height on every page: its
-- buttons stay under the mouse, and its top does not jump.
function Paint()
	if not frame then return end
	local p, n, y = parts, page, 0
	local db = DB()
	for i = FIRST, LAST do
		if i ~= CLASS_PAGE or HasClassPage() then y = math.max(y, Fill(i)) end
	end
	Fill(n)

	if n == FIRST then
		SetButton(p.left1, "setup.skip", function() Finish() end)
		SetButton(p.left2, nil)
		SetButton(p.main, "setup.start", function() Go(n + 1) end)
	elseif n == LAST then
		SetButton(p.left1, "setup.back", function() Go(n - 1) end)
		SetButton(p.left2, "setup.options", function()
			Finish()
			ns.OpenOptions()
		end)
		SetButton(p.main, "setup.done", function() Finish() end)
	else
		SetButton(p.left1, "setup.back", function() Go(n - 1) end)
		SetButton(p.left2, "setup.skip", function() Finish() end)
		SetButton(p.main, "setup.next", function() Go(n + 1) end)
	end
	p.left1:ClearAllPoints()
	p.left1:SetPoint("BOTTOMLEFT", PAD, 14)
	p.left2:ClearAllPoints()
	p.left2:SetPoint("LEFT", p.left1, "RIGHT", 8, 0)
	p.main:ClearAllPoints()
	p.main:SetPoint("BOTTOMRIGHT", -PAD, 12)
	frame:SetHeight(y + 4 + 26 + 12)
	-- Beside the HUD it changes, until you drag it. While the HUD moves, the
	-- window holds still.
	if not frame.dragged and (db.locked or frame:GetNumPoints() == 0) then ns.Stage.Beside(frame) end
end

-- Leaving a page by any route locks the HUD and the feed (Move the HUD,
-- Move the feed), and takes the samples away: the feed step shows the
-- feed's, the size step the sample target.
function Go(n)
	Lock()
	Samples(false)
	SampleTarget(false)
	Sample(false)
	local back = n < page
	page = math.max(FIRST, math.min(LAST, n))
	-- A class with nothing for the class step goes past it, either way.
	if page == CLASS_PAGE and not HasClassPage() then page = back and page - 1 or page + 1 end
	if page == FEED_PAGE then Samples(true) end
	if page == SIZE_PAGE then SampleTarget(true) end
	-- A new player sees two of each frame here: the first switch is on, and
	-- a click turns it off. Only once, and never over a choice made before.
	if page == GAME_PAGE and not secondRun and not offered then
		offered = true
		local any, db = false, DB()
		for _, k in ipairs(GAME[1].keys) do any = any or db[k] end
		if not any then
			for _, k in ipairs(GAME[1].keys) do db[k] = true end
			Apply()
			ns.Fire("SAVED")
		end
	end
	ns.HUDini:UpdateVisibility()
	Paint()
end

-- The one way setup closes. Safe to call twice.
function Finish()
	if not isOpen then return end
	isOpen, hiddenForFight, wantOpen = false, false, false
	ns.setupOpen = false
	local db = DB()
	db.welcomeSeen = true
	Lock()
	Samples(false)
	SampleTarget(false)
	Sample(false)
	if frame and frame:IsShown() then frame:Hide() end
	ns.HUDini:UpdateVisibility()
end

local function Show()
	if not frame then Build() end
	ns.setupOpen = true
	if page == FEED_PAGE then Samples(true) end
	if page == SIZE_PAGE then SampleTarget(true) end
	Paint()
	-- Escape left the keys with setup; give them back to the game.
	if not InCombatLockdown() then frame:SetPropagateKeyboardInput(true) end
	frame:Show()
	ns.HUDini:UpdateVisibility()
end

-- Open setup on page 1. In a fight it waits for the fight's end; quiet is
-- for the login, which says nothing (TICK-0005).
local function Open(quiet)
	if isOpen and not hiddenForFight then return end
	if ns.InCombat() then
		wantOpen = true
		if not quiet then ns.Say(Text("setup.inCombat")) end
		return
	end
	ns.OptionsWindow.Close()
	secondRun = DB().welcomeSeen == true
	isOpen, hiddenForFight, wantOpen = true, false, false
	page = FIRST
	TakeOwn()
	-- The class step's sound switch puts back the sound on at open.
	local sound = ns.GetKeepUpSoundValue()
	if sound then lastSound = sound end
	Show()
end

-- /hud setup, and Options > HUDini > Run setup.
function ns.OpenSetup()
	Open(false)
end

--------------------------------------------------------------------------------
-- Login and fights
--------------------------------------------------------------------------------

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_ENTERING_WORLD")
events:RegisterEvent("PLAYER_REGEN_DISABLED")
events:RegisterEvent("PLAYER_REGEN_ENABLED")

events:SetScript("OnEvent", function(self, event)
	if event == "PLAYER_ENTERING_WORLD" then
		-- Only the first loading screen of the session.
		self:UnregisterEvent("PLAYER_ENTERING_WORLD")
		if DB().welcomeSeen == true then return end
		C_Timer.After(LOGIN_DELAY, function()
			if DB().welcomeSeen ~= true then Open(true) end
		end)

	elseif event == "PLAYER_REGEN_DISABLED" then
		-- Before combat lockdown starts: hide, lock, and come back after.
		if isOpen and not hiddenForFight then
			hiddenForFight = true
			ns.setupOpen = false
			if frame then frame:Hide() end
			Lock()
			Samples(false)
			SampleTarget(false)
			Sample(false)
			ns.HUDini:UpdateVisibility()
		end

	elseif event == "PLAYER_REGEN_ENABLED" then
		if isOpen and hiddenForFight then
			hiddenForFight = false
			Show()
		elseif wantOpen then
			Open(true)
		end
	end
end)

-- Both show your real HUD, so they do not stand together: opening one closes
-- the other.
ns.On("OPTIONS", function(open) if open then Finish() end end)

-- Each pick shows on the HUD under the setup window.
ns.On("WHY_HOLD", function() return ns.setupOpen and Text("why.setup") end)

-- /hud welcome was the welcome card's command: a quiet alias for old notes.
ns.AddCommand({ word = "setup", section = "hud", order = 2, alias = "welcome", help = "help.setup",
	run = function() ns.OpenSetup() end })
