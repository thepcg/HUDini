--[[--------------------------------------------------------------------------
	HUDini - Options: the form

	What the options are, with no word on how they look: the pages, the rows
	on each, and the setting behind each row. The pages (Options/*.lua) fill
	it; the window (Window.lua) draws it; a test reads it.

	Its calls carry the names of the game's Settings API, which HUDini's
	options used before they had a window of their own, so a page reads the
	same as in any other addon:

		local category, layout = Form.Page("hud", "page.you")
		local setting = Form.RegisterAddOnSetting(category, "HUDini_scale",
			"scale", HUDiniDB, Form.VarType.Number, "HUD size", 1)
		local row = Form.CreateSlider(category, setting, options, tooltip)

	A setting is the only way to a saved value: a control writes through it,
	and everyone who asked hears of the change. A row says when it is live
	(AddModifyPredicate); the window looks again after every change, so a row
	never has to say what it waits for.

	Nothing here touches the game's settings panel, so nothing here can taint
	it.
----------------------------------------------------------------------------]]

local _, ns = ...

-- locale: skip the names of the kinds of value
local Form = { VarType = { Boolean = "boolean", Number = "number", String = "string" } }
-- locale: end
ns.Form = Form

local pages, byTab = {}, {}
local settings, callbacks = {}, {}
local anyChange = {}

--------------------------------------------------------------------------------
-- Pages
--------------------------------------------------------------------------------

-- A page of a tab. name: its text key. Returns the page twice, as the
-- category its settings belong to and the layout its rows go in.
function Form.Page(tab, name)
	local page = { tab = tab, name = name, rows = {}, settings = {} }
	function page:AddInitializer(row) self.rows[#self.rows + 1] = row end
	function page:GetInitializers() return self.rows end
	pages[#pages + 1] = page
	byTab[tab] = byTab[tab] or {}
	table.insert(byTab[tab], page)
	return page, page
end

function Form.Pages(tab) return tab and byTab[tab] or pages end

function Form.FindPage(name)
	for _, page in ipairs(pages) do
		if page.name == name then return page end
	end
end

-- Every setting of a page back to its start. One with no start stays.
function Form.ResetPage(page)
	for _, setting in ipairs(page.settings) do setting:SetValueToDefault() end
end

--------------------------------------------------------------------------------
-- Settings
--------------------------------------------------------------------------------

local Setting = {}
Setting.__index = Setting

function Setting:GetVariable() return self.variable end
function Setting:GetName() return self.label end
function Setting:GetValue() return self.get() end
function Setting:GetDefaultValue() return self.default end

function Setting:SetValue(value)
	self.set(value)
	self:NotifyUpdate()
end

-- Tell everyone the value may have changed.
function Setting:NotifyUpdate()
	for _, fn in ipairs(callbacks[self.variable] or {}) do ns.Call(fn, self, self:GetValue()) end
	for _, fn in ipairs(anyChange) do ns.Call(fn, self) end
end

function Setting:SetValueToDefault()
	if self.default == nil or self:GetValue() == self.default then return false end
	self:SetValue(self.default)
	return true
end

local function NewSetting(page, variable, label, default, get, set)
	if settings[variable] then error("HUDini: two settings named " .. variable, 3) end -- locale: skip an error for addon authors
	local s = setmetatable({ variable = variable, label = label, default = default, get = get, set = set, page = page }, Setting)
	settings[variable] = s
	page.settings[#page.settings + 1] = s
	return s
end

-- A saved value: tbl[key].
function Form.RegisterAddOnSetting(page, variable, key, tbl, _, label, default)
	return NewSetting(page, variable, label, default,
		function() return tbl[key] end, function(v) tbl[key] = v end)
end

-- A value with a reader and a writer of its own.
function Form.RegisterProxySetting(page, variable, _, label, default, get, set)
	return NewSetting(page, variable, label, default, get, set)
end

function Form.GetSetting(variable) return settings[variable] end

function Form.SetOnValueChangedCallback(variable, fn)
	callbacks[variable] = callbacks[variable] or {}
	table.insert(callbacks[variable], fn)
end

-- The window: after any change of any setting.
function Form.OnAnyChange(fn) anyChange[#anyChange + 1] = fn end

--------------------------------------------------------------------------------
-- Rows
--
-- data holds what a row shows: name, tooltip, setting, and what its kind
-- needs. The tooltip is read each time it shows, so new text is seen at once.
--------------------------------------------------------------------------------

local Row = {}
Row.__index = Row

-- It hangs under the row above; deep: under one that hangs itself.
function Row:Indent(deep) self.indent = deep and 2 or 1 end
function Row:AddModifyPredicate(when) self.when = when end
function Row:IsLive() return not self.when or self.when() and true or false end
function Row:AddSearchTags(...)
	self.tags = self.tags or {}
	for i = 1, select("#", ...) do table.insert(self.tags, (select(i, ...))) end
end

local function NewRow(kind, data)
	return setmetatable({ kind = kind, data = data }, Row)
end

local function Add(page, kind, setting, tooltip, more)
	local data = more or {}
	data.name, data.setting, data.tooltip = setting:GetName(), setting, tooltip
	local row = NewRow(kind, data)
	page:AddInitializer(row)
	return row
end

-- locale: skip the kinds of row
function Form.CreateCheckbox(page, setting, tooltip) return Add(page, "switch", setting, tooltip) end
function Form.CreateColorSwatch(page, setting, tooltip) return Add(page, "color", setting, tooltip) end
function Form.CreateSlider(page, setting, options, tooltip)
	return Add(page, "slider", setting, tooltip, { range = options })
end
-- choices: a function that returns { { value, label, tooltip }, ... }.
function Form.CreateDropdown(page, setting, choices, tooltip)
	return Add(page, "choice", setting, tooltip, { choices = choices })
end
function Form.CreateHeader(text, tooltip) return NewRow("header", { name = text, tooltip = tooltip }) end
function Form.CreateButton(name, words, click, tooltip)
	return NewRow("button", { name = name, buttonText = words, click = click, tooltip = tooltip })
end
-- A few lines to read, with no control. lines: how many it takes.
function Form.CreateNote(text, lines)
	local row = NewRow("note", { name = text })
	row.lines = lines or 1
	return row
end
-- A row with a control of its own. What data holds says which: sound (a
-- sound picker), look (a texture button), textSetting (a text box), grid
-- (a spell's controls) or gridHead (their column heads).
function Form.CreateElementInitializer(data)
	local kind = data.sound and "sound" or data.textSetting and "text" or data.grid and "grid"
		or data.gridHead and "gridhead" or "look"
	return NewRow(kind, data)
end
-- locale: end

function Form.CreateSliderOptions(low, high, step) return { low = low, high = high, step = step } end
