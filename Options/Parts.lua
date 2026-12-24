--[[--------------------------------------------------------------------------
	HUDini - Options: My HUD

	One page for each part of the HUD, and on it everything about that part:
	whether it shows, what is in it, how it looks. A player clicks the part on
	the real HUD and reads its few rows, and never has to know which page
	holds "textures" or "colors".

		Whole HUD     size, preset, text, what both plates share
		When it shows hide when idle, and what brings it back
		You           your plate: health, power, cast, class resource; experience
		Your pet      its line and its buttons
		Target        the target's plate, and its target
		Party         your party
		Icons         the grid under the plates

	Timer bars is built here too, and stands on the Alerts tab beside the
	spells that start them.

	The first rows are the ones a new player changes. What is set once is
	under More.
----------------------------------------------------------------------------]]

local ADDON, ns = ...

local Text = ns.Text
local Settings = ns.Form
local Panel = ns.Panel
local Advanced, Button, Checkbox, ClassHas = Panel.Advanced, Panel.Button, Panel.Checkbox, Panel.ClassHas
local ColorRow, ColorSettings, Count, Dropdown = Panel.ColorRow, Panel.ColorSettings, Panel.Count, Panel.Dropdown
local DropdownFor, GreyUnless, Header, Icons = Panel.DropdownFor, Panel.GreyUnless, Panel.Header, Panel.Icons
local On, Percent, Pick, Proxy, Px = Panel.On, Panel.Percent, Panel.Pick, Panel.Proxy, Panel.Px
local Register, Remember, Seconds, Slider = Panel.Register, Panel.Remember, Panel.Seconds, Panel.Slider
local SliderFor, TextRow, Under, Wrapping = Panel.SliderFor, Panel.TextRow, Panel.Under, Panel.Wrapping
local flairFns, styleRows = Panel.flairFns, Panel.styleRows

-- A switch whose words are opt.<key>.
local function Switch(category, key)
	return Checkbox(category, key, Text("opt." .. key), Text("opt." .. key .. ".tip"))
end

-- The look of one bar: a strip of it as it is now, and a menu with its
-- texture, its colors and its gradient (BarLookButton.lua).
local function Look(category, layout, id)
	local row = ns.AddLookRow(category, layout, { id = id, label = Text("opt.look." .. id) }) -- locale: skip a key prefix
	row.data.name, row.data.longName = Text("opt.look.short"), row.data.name
	return Remember(row, Text("opt.look.row.tip"))
end

--------------------------------------------------------------------------------
-- The whole HUD
--------------------------------------------------------------------------------

local STYLE_CHOICES = {
	minimal = { "opt.style.minimal", "opt.style.minimal.tip" },
	standard = { "opt.style.standard", "opt.style.standard.tip" },
	leveling = { "opt.style.leveling", "opt.style.leveling.tip" },
}

-- No style name is saved: the row reads the five settings each time.
local function StyleRow(category)
	-- No default, so Put this page back applies no style.
	Panel.styleSetting = Proxy(category, "style", Settings.VarType.String, Text("opt.style"), nil,
		function() return ns.MatchStyle() or "custom" end,
		-- ApplyStyle writes the five and applies once, then each of the five
		-- rows repaints. "custom" changes nothing.
		function(name)
			if not ns.ApplyStyle(name) then return end
			for _, key in ipairs(ns.STYLE_KEYS) do
				local s = styleRows[key]
				if s then s:NotifyUpdate() end
			end
		end)
	DropdownFor(category, Panel.styleSetting, Text("opt.style.tip"),
		function()
			local out = {}
			for _, name in ipairs(ns.STYLE_ORDER) do
				local c = STYLE_CHOICES[name]
				if c then out[#out + 1] = { name, Text(c[1]), Text(c[2]) } end
			end
			-- Custom is listed only while no style matches.
			if not ns.MatchStyle() then
				out[#out + 1] = { "custom", Text("opt.style.custom"), Text("opt.style.custom.tip") }
			end
			return out
		end)
end

-- Each font's name is drawn in that font. Menu text takes a font object, not
-- SetFont, so each font gets one of its own.
local fontObjects = {}
local function FontObject(key)
	if not fontObjects[key] then
		local object = CreateFont("HUDiniFontPreview_" .. key:gsub("%W", ""))
		object:CopyFontObject(GameFontHighlight)
		object:SetFont(ns.FontPathFor(key), 14, "")
		fontObjects[key] = object
	end
	return fontObjects[key]
end

-- How wide your frame and the target's are, together. On the page of the
-- whole HUD, and on the pages of the two: whoever clicks one looks there.
local function WidthRow(category)
	local setting = Settings.GetSetting("HUDini_plateWidth")
		or Register(category, "plateWidth", Settings.VarType.Number, Text("opt.plateWidth"))
	return SliderFor(category, setting, Text("opt.plateWidth.tip"), 140, 400, 2, Px)
end

-- A scale, on more than one page.
local function ScaleRow(category, key)
	local setting = Settings.GetSetting("HUDini_" .. key)
		or Register(category, key, Settings.VarType.Number, Text("opt." .. key))
	return SliderFor(category, setting, Text("opt." .. key .. ".tip"), 0.5, 2.0, 0.05, Percent)
end

-- Unlink the frames, and the scale each then has: on the page of the whole
-- HUD and on the target's.
local function UnlinkRows(category)
	Panel.TwinRow(category, "unlinkFrames")
	Under(ScaleRow(category, "targetScale"), "unlinkFrames")
	Under(ScaleRow(category, "totScale"), "unlinkFrames")
end

local function BuildWhole(category, layout)
	ScaleRow(category, "scale")
	UnlinkRows(category)
	-- Unlinked for the first time, they keep the scale they had, so nothing
	-- jumps.
	Settings.SetOnValueChangedCallback("HUDini_unlinkFrames", function()
		local db = HUDiniDB
		if db.unlinkFrames and db.targetScale == 1 and db.totScale == 1 then
			db.targetScale, db.totScale = db.scale, db.scale
		end
	end)
	WidthRow(category)
	-- No gray: each number shows only on a bar that is on.
	Dropdown(category, "barNumbers", Text("opt.barNumbers"), Text("opt.barNumbers.tip"),
		function() return {
			{ "off", Text("opt.barNumbers.off"), Text("opt.barNumbers.off.tip") },
			{ "percent", Text("opt.barNumbers.percent"), Text("opt.barNumbers.percent.tip") },
			{ "number", Text("opt.barNumbers.number"), Text("opt.barNumbers.number.tip") },
			{ "both", Text("opt.barNumbers.both"), Text("opt.barNumbers.both.tip") },
			{ "custom", Text("opt.barNumbers.custom"), Text("opt.barNumbers.custom.tip") },
		} end)
	Dropdown(category, "barFont", Text("opt.barFont"), Text("opt.barFont.tip"),
		function()
			local out = {}
			for _, e in ipairs(ns.BarFontList()) do out[#out + 1] = { e.key, e.label } end
			return out
		end).data.fontOf = FontObject
	Slider(category, "fontSize", Text("opt.fontSize"), Text("opt.fontSize.tip"), 8, 20, 1, Px)
	Advanced(layout)
	StyleRow(category)
	-- Each texture shows a strip of itself, tinted like a health bar, before
	-- its name.
	Dropdown(category, "barTexture", Text("opt.barTexture"), Text("opt.barTexture.tip"),
		function()
			local out = {}
			for _, e in ipairs(ns.BarTextureList()) do
				local strip = ("|T%s:14:90:0:0:8:8:0:8:0:8:41:184:56|t"):format(ns.TexturePathFor(e.key))
				out[#out + 1] = { e.key, strip .. "  " .. e.label, nil, e.label }
			end
			return out
		end)
	-- A look button set to Same as Bar texture shows the new texture at once.
	Settings.SetOnValueChangedCallback("HUDini_barTexture", function() ns.RepaintLookButtons() end)
	Slider(category, "healthHeight", Text("opt.healthHeight"), Text("opt.healthHeight.tip"), 8, 60, 1, Px)
	Slider(category, "barHeight", Text("opt.barHeight"), Text("opt.barHeight.tip"), 2, 40, 1, Px)
	local function Custom() return HUDiniDB.barNumbers == "custom" end
	TextRow(category, layout, "barTextHealth", Text("opt.barTextHealth"), Text("opt.barTextHealth.tip"), Custom, "barNumbers")
	TextRow(category, layout, "barTextPower", Text("opt.barTextPower"), Text("opt.barTextPower.tip"), Custom, "barNumbers")
	Slider(category, "barGap", Text("opt.barGap"), Text("opt.barGap.tip"), 0, 12, 1, Px)
	GreyUnless(Slider(category, "castAlpha", Text("opt.castAlpha"), Text("opt.castAlpha.tip"), 0.05, 1.0, 0.05, Percent),
		function()
			local db = HUDiniDB
			return (db.showPower and db.showPlayerCast) or db.showTargetCast
		end, "showPower", "showPlayerCast", "showTargetCast")
	Switch(category, "clickBars")
	local function AnyHealth() return HUDiniDB.showHealth or HUDiniDB.showTargetHealth end
	GreyUnless(Switch(category, "showDeadState"), AnyHealth, "showHealth", "showTargetHealth")
	GreyUnless(Switch(category, "showPvPMark"), AnyHealth, "showHealth", "showTargetHealth")
	Switch(category, "locked")
end

--------------------------------------------------------------------------------
-- When it shows
--------------------------------------------------------------------------------

local function BuildWhen(category, layout)
	Switch(category, "hideWhenIdle")
	Under(Slider(category, "fadeOutTime", Text("opt.fadeOutTime"), Text("opt.fadeOutTime.tip"), 0, 10, 0.5, Seconds),
		"hideWhenIdle")
	Header(layout, Text("opt.head.bringsBack"))
	for _, key in ipairs({ "showInCombat", "showOnHostile", "showWhenHurt", "showWhenPower", "showWhenBuffMissing" }) do
		GreyUnless(Switch(category, key), On("hideWhenIdle"), "hideWhenIdle")
	end
end

--------------------------------------------------------------------------------
-- You
--------------------------------------------------------------------------------

local function BuildXP(category, layout)
	Switch(category, "showXP")
	Under(Look(category, layout, "xp"), "showXP")
	ColorSettings(category, "xp", "rested")
	Under(Slider(category, "xpHeight", Text("opt.xpHeight"), Text("opt.xpHeight.tip"), 2, 30, 1, Px), "showXP")
	Under(Switch(category, "showXPRate"), "showXP")
end

local function BuildYou(category, layout)
	WidthRow(category)
	Switch(category, "showHealth")
	Under(Look(category, layout, "health"), "showHealth")
	Under(Switch(category, "showPlayerDebuffs"), "showHealth")
	Under(Switch(category, "warnLowHealth"), "showHealth")
	ColorSettings(category, "health", "trail")

	Switch(category, "showPower")
	Under(Look(category, layout, "power"), "showPower")
	-- One saved color for each power: your bar and the target's wear it.
	ColorSettings(category, "mana", "rage", "energy")
	Under(Switch(category, "showPlayerCast"), "showPower")
	Under(Look(category, layout, "playercast"), function() return HUDiniDB.showPower and HUDiniDB.showPlayerCast end,
		"showPower", "showPlayerCast"):Indent(true)
	ColorSettings(category, "playercast")
	-- A druid's mana under the power bar in Bear and Cat Form; a shaman's
	-- totems. Another class gets no row; the setting stays registered.
	local formMana = Register(category, "showDruidMana", Settings.VarType.Boolean, Text("opt.showDruidMana"))
	if ns.HasFormMana() then
		local tip = Text("opt.showDruidMana.tip")
		Under(Remember(Settings.CreateCheckbox(category, formMana, tip), tip), "showPower")
		Under(Look(category, layout, "druidmana"), function() return HUDiniDB.showPower and HUDiniDB.showDruidMana end,
			"showPower", "showDruidMana"):Indent(true)
	end
	local totems = Register(category, "showTotems", Settings.VarType.Boolean, Text("opt.showTotems"))
	if ns.ClassToken() == "SHAMAN" then
		local tip = Text("opt.showTotems.tip")
		Remember(Settings.CreateCheckbox(category, totems, tip), tip)
	end

	Header(layout, Text("opt.head.xp"))
	BuildXP(category, layout)

	-- What your class counts: combo points, a buff that stacks. On every
	-- class, as a pick can give any class one. Saved per class.
	Advanced(layout)
	ScaleRow(category, "scale")
	GreyUnless(Switch(category, "damageTrail"), On("showHealth"), "showHealth")
	GreyUnless(Switch(category, "showResource"), function() return ClassHas("resource") end, "class_resource")
	local stacks
	Pick(category, "resource", Text("opt.class.resource"), Text("opt.class.resource.tip"), nil,
		function() if stacks then stacks:NotifyUpdate() end end)
	-- No default: the pick's own reset clears the stacks.
	stacks = Proxy(category, "class_resourceStacks", Settings.VarType.Number, Text("opt.class.resourceStacks"),
		nil, function() return ns.ResourceStacks() or 5 end, function(n) ns.SetResourceStacks(n) end)
	Under(SliderFor(category, stacks, Text("opt.class.resourceStacks.tip"), 1, 20, 1, Count),
		function() return ns.ResourceStacks() ~= nil end, "class_resource")
	ns.AddResourceLookRow(category, layout)
	ColorSettings(category, "resource")
end

--------------------------------------------------------------------------------
-- The class resource's look (TICK-0225)
--------------------------------------------------------------------------------

-- Its tooltip names the lightning art (TICK-0221), which no texture changes,
-- while that is the resource.
function ns.ResourceLookTip()
	return Text(ns.ResourceIsLightning() and "opt.class.resourceLook.tipLightning" or "opt.class.resourceLook.tip")
end

-- Gray with no class resource the bar can show: ns.ClassResource is the
-- bar's own answer (TICK-0199), so a Shaman who does not know Lightning
-- Shield yet sees it gray.
function ns.ResourceLookOn()
	return HUDiniDB ~= nil and HUDiniDB.showResource and ns.ClassResource() and true or false
end

function ns.AddResourceLookRow(category, layout)
	local look = setmetatable({ id = "resource", label = Text("opt.class.resourceLook") },
		{ __index = function(_, k) if k == "tip" then return ns.ResourceLookTip() end end })
	local row = ns.AddLookRow(category, layout, look)
	row.data.name, row.data.longName = Text("opt.look.short"), row.data.name
	local function Retext() row.data.tooltip = ns.ResourceLookTip() end
	Retext()
	flairFns[#flairFns + 1] = Retext
	Settings.SetOnValueChangedCallback("HUDini_class_resource", Retext)
	return Under(row, ns.ResourceLookOn, "class_resource", "showResource")
end

--------------------------------------------------------------------------------
-- Your pet, and the others
--------------------------------------------------------------------------------

-- Hide the game's own: on the page of HUDini's, where you see both. The same
-- setting has a row on Game frames (GameFrames.lua).
local function HideTheirs(category, ...)
	for _, key in ipairs({ ... }) do Panel.TwinRow(category, key) end
end

local function BuildPet(category, layout)
	GreyUnless(Switch(category, "showPet"), On("showHealth"), "showHealth")
	Under(Switch(category, "showPetAuras"), function() return HUDiniDB.showHealth and HUDiniDB.showPet end, "showHealth", "showPet")
	Switch(category, "showPetButtons")
	Header(layout, Text("opt.head.theirs"))
	HideTheirs(category, "hideBlizzardPet", "hideBlizzardPetBar")
end

local function BuildOthers(category)
	Switch(category, "showParty")
	HideTheirs(category, "hideBlizzardParty")
end

--------------------------------------------------------------------------------
-- Your target
--------------------------------------------------------------------------------

local function BuildTarget(category, layout)
	UnlinkRows(category)
	WidthRow(category)
	Switch(category, "showTargetHealth")
	Under(Look(category, layout, "targethealth"), "showTargetHealth")
	ColorSettings(category, "hostile", "neutral", "friendly", "tapped")
	for _, key in ipairs({ "showTargetDebuffs", "showTargetBuffs", "showRankMark", "colorTargetLevel" }) do
		Under(Switch(category, key), "showTargetHealth")
	end
	GreyUnless(Switch(category, "showTargetPower"), On("showTargetHealth"), "showTargetHealth")
	Under(Look(category, layout, "targetpower"), function() return HUDiniDB.showTargetHealth and HUDiniDB.showTargetPower end,
		"showTargetHealth", "showTargetPower")
	Switch(category, "showTargetCast")
	Under(Look(category, layout, "targetcast"), "showTargetCast")
	ColorSettings(category, "interrupt", "shielded")
	GreyUnless(Switch(category, "showTargetTarget"), On("showTargetHealth"), "showTargetHealth")
end

--------------------------------------------------------------------------------
-- The icons
--------------------------------------------------------------------------------

local function BuildIcons(category, layout)
	Slider(category, "iconSize", Text("opt.iconSize"), Text("opt.iconSize.tip"), 16, 96, 1, Px)
	Slider(category, "spacing", Text("opt.spacing"), Text("opt.spacing.tip"), 0, 24, 1, Px)
	Dropdown(category, "layoutMode", Text("opt.layoutMode"), Text("opt.layoutMode.tip"),
		function() return { { "bar", Text("opt.layoutMode.bar") }, { "wrap", Text("opt.layoutMode.wrap") } } end)
	Under(Slider(category, "perRow", Text("opt.perRow"), Text("opt.perRow.tip"), 1, 24, 1, Count), Wrapping, "layoutMode").wanted = Wrapping
	Under(Slider(category, "maxIcons", Text("opt.maxIcons"), Text("opt.maxIcons.tip"), 1, 48, 1, Icons), Wrapping, "layoutMode").wanted = Wrapping
	Dropdown(category, "sortMode", Text("opt.sortMode"), Text("opt.sortMode.tip"),
		function() return { { "keybind", Text("opt.sortMode.keybind") }, { "actionbar", Text("opt.sortMode.actionbar") } } end)
	for _, key in ipairs({ "showKeybind", "showCooldown", "showBuffTime", "showUsable", "showRange", "showProcGlow",
		"showAssist", "showTooltips" }) do
		Switch(category, key)
	end

	Advanced(layout)
	-- One choice with four answers, kept as the two flags HUD/Icons.lua reads.
	DropdownFor(category,
		Proxy(category, "growToward", Settings.VarType.String, Text("opt.growToward"), "DR",
			function() return (HUDiniDB.growDown and "D" or "U") .. (HUDiniDB.growRight and "R" or "L") end,
			function(v)
				HUDiniDB.growDown  = v:sub(1, 1) == "D"
				HUDiniDB.growRight = v:sub(2, 2) == "R"
			end),
		Text("opt.growToward.tip"),
		function()
			return {
				{ "DR", Text("opt.growToward.DR") }, { "DL", Text("opt.growToward.DL") },
				{ "UR", Text("opt.growToward.UR") }, { "UL", Text("opt.growToward.UL") },
			}
		end)
	-- "One row per action bar" always reads Bars 1-3, so the picker only
	-- matters while packing.
	GreyUnless(Switch(category, "autoBars"), Wrapping, "layoutMode").wanted = Wrapping
	for i = 2, 8 do
		local key = "bar" .. i -- locale: skip a setting name
		local setting = Register(category, key, Settings.VarType.Boolean, Text("opt.barN", i), HUDiniDB.bars, ns.defaults.bars[key])
		GreyUnless(Remember(Settings.CreateCheckbox(category, setting, Text("opt.barN.tip", i)), nil, "opt.barN.tip", i),
			function() return Wrapping() and not HUDiniDB.autoBars end, "layoutMode", "autoBars").wanted = Wrapping
	end
	-- No row: this only lets Put this page back clear your own pairs.
	Proxy(category, "auraMap", Settings.VarType.Boolean, Text("opt.auraMap"), false,
		function() return next(HUDiniDB.auraMap or {}) ~= nil end,
		function(any)
			if not any and HUDiniDB.auraMap then
				wipe(HUDiniDB.auraMap)
				ns.ForgetAuraNames()
			end
		end)
end

--------------------------------------------------------------------------------
-- The timer bars
--------------------------------------------------------------------------------

-- Which spells get a timer bar is on the Alerts tab, with the spell.
local function BuildTimers(category, layout)
	Dropdown(category, "timerBarTime", Text("opt.timerBarTime"), Text("opt.timerBarTime.tip"),
		function() return {
			{ "seconds", Text("opt.timerBarTime.seconds"), Text("opt.timerBarTime.seconds.tip") },
			{ "percent", Text("opt.timerBarTime.percent"), Text("opt.timerBarTime.percent.tip") },
		} end)
	-- A running timer bar stays in view while the HUD hides or fades.
	Switch(category, "timerBarsStay")
	-- Both reach a timer bar that shows now, in a fight too: the Apply that
	-- a change queues waits for the fight to end (TICK-0158 review).
	for _, key in ipairs({ "timerBarTime", "timerBarsStay" }) do
		Settings.SetOnValueChangedCallback("HUDini_" .. key, function() ns.RefreshTimerBars() end)
	end
	ColorRow(category, "timer", Text("opt.color.timer.tip"))
	-- The timer bars have a place of their own, saved per class (TICK-0169).
	Button(layout, Text("opt.timerBarPlace"), Text("opt.timerBarPlace.button"),
		function() ns.ResetTimerBarsPlace() end, Text("opt.timerBarPlace.tip"))
end

-- The parts, as the window's page buttons show them.
Panel.PARTS = {
	{ "page.whole", BuildWhole }, { "page.when", BuildWhen },
	{ "page.you", BuildYou }, { "page.pet", BuildPet }, { "page.target", BuildTarget }, { "page.others", BuildOthers },
	{ "page.icons", BuildIcons },
}
Panel.BuildTimers = BuildTimers
Panel.Switch = Switch
