--[[--------------------------------------------------------------------------
	HUDini - Options: the bar colors

	Each color is a setting that holds a hex text. The setter goes through
	ns.SetColorHex, which repaints the bars, so a change needs no extra work.

	A color lives on the page of the part it paints, so Put this page back
	resets it with the rest of that part. Most have no row of their own: the
	bar's look button (BarLookButton.lua) lists the colors its bar wears.
	Panel.ColorSettings registers them; Panel.ColorRow is a row for the few
	that no look button shows.
----------------------------------------------------------------------------]]

local ADDON, ns = ...

local Text = ns.Text
local Settings = ns.Form
local Panel = ns.Panel

local function Hex(c) return CreateColor(c[1], c[2], c[3]):GenerateHexColor() end

-- The settings of these colors, on this page.
local function ColorSettings(category, ...)
	local last
	for i = 1, select("#", ...) do
		local key = select(i, ...)
		last = Panel.Proxy(category, "color_" .. key, Settings.VarType.String, -- locale: skip a setting name
			Text("opt.color." .. key), Hex(ns.defaults.colors[key]), -- locale: skip a key prefix
			function() return ns.ColorHex(key) end,
			function(hex) ns.SetColorHex(key, hex) end,
			-- The bars repaint in the setter: nothing to apply.
			function() end)
	end
	return last
end
Panel.ColorSettings = ColorSettings

function Panel.ColorRow(category, key, tooltip)
	return Panel.Remember(Settings.CreateColorSwatch(category, ColorSettings(category, key), tooltip), tooltip)
end

-- The game's color picker, writing into one color setting. A drag recolors
-- live; Cancel puts the old color back.
function Panel.PickColor(setting)
	if not (ColorPickerFrame and ColorPickerFrame.SetupColorPickerAndShow) then return end
	local old = setting:GetValue()
	local c = CreateColorFromHexString(old)
	ColorPickerFrame:SetupColorPickerAndShow({
		r = c.r, g = c.g, b = c.b,
		hasOpacity = false,
		swatchFunc = function()
			setting:SetValue(CreateColor(ColorPickerFrame:GetColorRGB()):GenerateHexColor())
		end,
		cancelFunc = function() setting:SetValue(old) end,
	})
end
