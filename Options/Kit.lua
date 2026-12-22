--[[--------------------------------------------------------------------------
	HUDini - Options: the building blocks of a page

	One call for each kind of row: a switch, a slider, a choice, a color, a
	sound, a text. Each writes straight into HUDiniDB (or through a reader and
	a writer of its own) and repaints the HUD. The pages are listed in
	Register.lua, and drawn by Window.lua.

	Every word is a Text() key in Locales/enUS.lua (TICK-0025): opt.<setting>
	for a row, opt.<setting>.tip for its tooltip. Every tooltip follows the
	Flair setting at once (RetextFlairTips).

	A row your class cannot use is never built. Its setting is still
	registered, so Put this page back resets it. The class alerts and the
	class resource are always built: a pick can give any class the spell. A
	row that applies only some of the time is gray the rest of the time, and
	its tooltip says what to turn on.

	A setting's name (HUDini_<key>) never depends on its page, so a row can
	move to another page with no migration.
----------------------------------------------------------------------------]]

local ADDON, ns = ...

local Text = ns.Text
local Settings = ns.Form
local Panel = ns.Panel or {}
ns.Panel = Panel

--------------------------------------------------------------------------------
-- Building blocks
--------------------------------------------------------------------------------

local function Changed()
	ns.HUDini:QueueApply()
end

-- The Style dropdown (page 1), and the settings of the five rows a style
-- sets (Pages/Styles.lua), wherever those rows are.
-- Panel.styleSetting: the Style dropdown (HUDini.lua sets it).
local styleRows = {}
Panel.styleRows = styleRows

-- The label of each on/off setting in HUDiniDB, for GreyReason below.
local labels = {}

-- One saved value. tbl is where it lives: HUDiniDB unless given.
local function Register(category, key, varType, label, tbl, default)
	local variable = "HUDini_" .. key
	local setting = Settings.RegisterAddOnSetting(category, variable, key,
		tbl or HUDiniDB, varType, label, default == nil and ns.defaults[key] or default)
	Settings.SetOnValueChangedCallback(variable, Changed)
	if not tbl then labels[key] = label end
	-- A row a style sets repaints the Style dropdown, and the chain ends
	-- there: the dropdown's own callback only queues an Apply.
	if not tbl and tContains(ns.STYLE_KEYS or {}, key) then
		styleRows[key] = setting
		Settings.SetOnValueChangedCallback(variable, function()
			if Panel.styleSetting and Panel.styleSetting.NotifyUpdate then Panel.styleSetting:NotifyUpdate() end
		end)
	end
	return setting
end
Panel.Register = Register

-- Every row whose tooltip is a text in Locales/enUS.lua, with that text's
-- key (TICK-0082: most tooltips have a Modest and a Full text). The Flair
-- setter writes the key's text at the new level into each row.
local flairRows = {}
-- A row whose tooltip is not one fixed key gives a function that writes
-- its string again; the Flair setter calls each (TICK-0225 review).
local flairFns = {}
Panel.flairFns = flairFns

-- The key whose text is tooltip, at the level the panel is built at. Two
-- keys with the same text give no key: a row could not know which it is.
local tipKeys
local function TipKey(tooltip)
	if not tipKeys then
		tipKeys = {}
		for key in pairs(ns.TEXT[0]) do
			local s = Text(key)
			tipKeys[s] = tipKeys[s] == nil and key or false
		end
	end
	return tipKeys[tooltip] or nil
end

-- Keep a row to retext. tipKey and its values are for a tooltip that
-- joins in values; any other tooltip's key is found from its text.
local function Remember(initializer, tooltip, tipKey, ...)
	tipKey = tipKey or (type(tooltip) == "string" and TipKey(tooltip)) or nil
	if initializer and tipKey then
		flairRows[#flairRows + 1] = { initializer, tipKey, select("#", ...), ... }
	end
	return initializer
end
Panel.Remember = Remember

-- Why a gray row is gray: "Turn on Show your health first." Names the
-- first of the row's switches that is off, so a row that needs two leads you
-- to one after the other. nil for a live row, and for one that waits on
-- something that is no switch (a spell you lack): its own tooltip says that.
local greyRows = {} -- initializer -> { when, key, ... }
local function GreyReason(initializer)
	local row = greyRows[initializer]
	if not row or row[1]() then return nil end
	for i = 2, #row do
		if HUDiniDB[row[i]] == false and labels[row[i]] then
			return Text("opt.turnOnFirst", labels[row[i]])
		end
	end
	return nil
end

-- The game keeps a row's tooltip in initializer.data and reads it on each
-- mouseover, so a new text shows on the next one. HUDini:Apply calls it too,
-- so a flair change from HUDini setup or /hud reset reaches the tooltips, and
-- a row that went gray says why.
function ns.RetextFlairTips()
	for _, row in ipairs(flairRows) do
		local data = row[1].data
		if data and type(data.tooltip) == "string" then
			local reason = GreyReason(row[1])
			data.tooltip = Text(row[2], unpack(row, 4, 3 + row[3])) .. (reason and "\n\n" .. reason or "")
		end
	end
	for _, fn in ipairs(flairFns) do fn() end
end

-- The tooltip shows on mouseover of the header's text. advanced: what comes
-- after it is folded away until the player asks for it (Advanced, below).
local function Header(layout, text, tooltip, advanced)
	local initializer = Remember(Settings.CreateHeader(text, tooltip), tooltip)
	if advanced and type(initializer.data) == "table" then initializer.data.advanced = true end
	layout:AddInitializer(initializer)
	return initializer
end
Panel.Header = Header

-- What a page folds away: the rows people change once, or never. The window
-- draws the header as "More (4)", and a click opens it.
local function Advanced(layout) return Header(layout, Text("opt.head.advanced"), nil, true) end
Panel.Advanced = Advanced

-- A button on a row of its own.
local function Button(layout, label, buttonText, click, tooltip)
	local initializer = Remember(Settings.CreateButton(label, buttonText, click, tooltip), tooltip)
	layout:AddInitializer(initializer)
	return initializer
end
Panel.Button = Button

local function Checkbox(category, key, label, tooltip)
	return Remember(Settings.CreateCheckbox(category,
		Register(category, key, Settings.VarType.Boolean, label), tooltip), tooltip)
end
Panel.Checkbox = Checkbox

-- fmt turns the value into the label beside the slider: "40 px".
local function SliderFor(category, setting, tooltip, low, high, step, fmt)
	local options = Settings.CreateSliderOptions(low, high, step)
	options.format = fmt
	return Remember(Settings.CreateSlider(category, setting, options, tooltip), tooltip)
end
Panel.SliderFor = SliderFor

local function Slider(category, key, label, tooltip, low, high, step, fmt)
	return SliderFor(category, Register(category, key, Settings.VarType.Number, label),
		tooltip, low, high, step, fmt)
end
Panel.Slider = Slider

-- choices is a function returning { {value, label, tooltip}, ... }; the
-- tooltip is optional. It runs each time the menu opens.
local function DropdownFor(category, setting, tooltip, choices)
	return Remember(Settings.CreateDropdown(category, setting, choices, tooltip), tooltip)
end
Panel.DropdownFor = DropdownFor

local function Dropdown(category, key, label, tooltip, choices)
	return DropdownFor(category, Register(category, key, Settings.VarType.String, label),
		tooltip, choices)
end
Panel.Dropdown = Dropdown

-- A value the panel sees one way and HUDiniDB keeps another.
--
-- A default of nil means no default: Put this page back leaves it alone.
local function Proxy(category, name, varType, label, default, get, set, onChange)
	local variable = "HUDini_" .. name
	local setting = Settings.RegisterProxySetting(category, variable, varType, label,
		default, get, set)
	Settings.SetOnValueChangedCallback(variable, onChange or Changed)
	return setting
end
Panel.Proxy = Proxy

-- A row for a setting that has a row on two pages: the first call makes the
-- setting, the next one gives it a second row.
local function TwinRow(category, key)
	local setting = Settings.GetSetting("HUDini_" .. key)
	if not setting then return Checkbox(category, key, Text("opt." .. key), Text("opt." .. key .. ".tip")) end
	local tip = Text("opt." .. key .. ".tip")
	return Remember(Settings.CreateCheckbox(category, setting, tip), tip)
end
Panel.TwinRow = TwinRow

-- Gray a row out while when() is false. The keys are the settings when()
-- reads: while the row is gray, its tooltip ends by naming the first of them
-- that is off (GreyReason).
local function GreyUnless(initializer, when, ...)
	if initializer then
		greyRows[initializer] = { when, ... }
		initializer:AddModifyPredicate(when)
	end
	return initializer
end
Panel.GreyUnless = GreyUnless

local function On(key) return function() return HUDiniDB[key] and true or false end end
Panel.On = On

-- Indent a row under the setting it hangs off, grayed while that is off.
-- when is that setting's key, or a function followed by the keys it reads.
local function Under(child, when, ...)
	if child then child:Indent() end
	if type(when) == "string" then return GreyUnless(child, On(when), when) end
	return GreyUnless(child, when, ...)
end
Panel.Under = Under

-- A row with a one-line text box for a saved text (TICK-0265). The text is
-- saved on Enter and when the box loses focus, only when the player changed
-- it; Escape puts the saved text back.
local function TextRow(category, layout, key, label, tooltip, when, ...)
	local setting = Register(category, key, Settings.VarType.String, label)
	local init = Settings.CreateElementInitializer({ name = label, tooltip = tooltip, textSetting = setting })
	layout:AddInitializer(init)
	return Under(Remember(init, tooltip), when, ...)
end
Panel.TextRow = TextRow

-- Label formatters.
local function Px(v)      return Text("opt.unit.px", v) end
Panel.Px = Px
local function Icons(v)   return Text("opt.unit.icons", v) end
Panel.Icons = Icons
local function Count(v)   return ("%d"):format(v) end
Panel.Count = Count
local function Percent(v) return ("%d%%"):format(v * 100 + 0.5) end
Panel.Percent = Percent
local function Seconds(v) return Text("opt.unit.seconds", v) end
Panel.Seconds = Seconds

-- Settings that only mean something in one mode.
local function Wrapping() return HUDiniDB.layoutMode ~= "bar" end
Panel.Wrapping = Wrapping

-- Does your class have this: from the class file, or a spell picked on the
-- Your class page? A saved None (false, or an empty list) does not count.
-- Read live, so a row grayed by it changes with a pick.
local function ClassHas(key)
	local value = ns.ClassValue(key)
	if type(value) == "table" then return next(value) ~= nil end
	return value ~= nil and value ~= false
end
Panel.ClassHas = ClassHas

-- A flair change from HUDini setup or /hud reset.
ns.On("APPLY", function() ns.RetextFlairTips() end)
