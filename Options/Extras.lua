--[[--------------------------------------------------------------------------
	HUDini - Options: the Extras tab

	Small helpers beside the HUD, one page: your bags, the cursor, the game's
	windows and chat, and its voices. And About: HUDini setup, the minimap
	button, how HUDini talks.
----------------------------------------------------------------------------]]

local ADDON, ns = ...

local Text = ns.Text
local Settings = ns.Form
local Panel = ns.Panel
local Button, Dropdown, DropdownFor, Header = Panel.Button, Panel.Dropdown, Panel.DropdownFor, Panel.Header
local Percent, Proxy, Px, Slider, Switch, Under = Panel.Percent, Panel.Proxy, Panel.Px, Panel.Slider, Panel.Switch, Panel.Under

local function BuildExtras(category, layout)
	Header(layout, Text("opt.head.bags"))
	for _, key in ipairs({ "showBagUpgrades", "bagSellCommon", "bagSellBound", "bagDeleteGray" }) do Switch(category, key) end

	-- The cursor ring (D-052). An Apply only turns the module on or off, so
	-- each row also redraws the ring at once.
	Header(layout, Text("opt.head.cursorRing"))
	Switch(category, "cursorRing")
	Under(Dropdown(category, "cursorRingShape", Text("opt.cursorRingShape"), Text("opt.cursorRingShape.tip"),
		function() return {
			{ "ring", Text("opt.cursorRingShape.ring") },
			{ "halo", Text("opt.cursorRingShape.halo") },
			{ "arrows", Text("opt.cursorRingShape.arrows") },
		} end), "cursorRing")
	Under(Slider(category, "cursorRingSize", Text("opt.cursorRingSize"), Text("opt.cursorRingSize.tip"), 50, 600, 10, Px),
		"cursorRing")
	for _, key in ipairs({ "cursorRingAlpha", "cursorRingAlphaCombat", "cursorRingAlphaGroup" }) do
		Under(Slider(category, key, Text("opt." .. key), Text("opt." .. key .. ".tip"), 0, 1, 0.01, Percent), "cursorRing")
	end
	for _, key in ipairs({ "cursorRing", "cursorRingShape", "cursorRingSize", "cursorRingAlpha", "cursorRingAlphaCombat",
		"cursorRingAlphaGroup" }) do
		Settings.SetOnValueChangedCallback("HUDini_" .. key, function() ns.RefreshCursorRing() end)
	end

	Header(layout, Text("opt.head.windows"))
	Switch(category, "moveWindows")
	-- Date and time on chat lines (D-038), in one of three shapes (D-039).
	Switch(category, "chatStamps")
	Under(Dropdown(category, "chatStampShape", Text("opt.chatStampShape"), Text("opt.chatStampShape.tip"),
		function() return {
			{ "long", Text("opt.chatStampShape.long") },
			{ "short", Text("opt.chatStampShape.short") },
			{ "dated", Text("opt.chatStampShape.dated") },
		} end), "chatStamps")

	-- The game's voices: the emotes (D-063), then one switch for each error
	-- voice line (D-028), in Extras/VoiceMutes.lua's order.
	Header(layout, Text("opt.head.sounds"), nil, true)
	Switch(category, "muteEmoteVoices")
	for _, line in ipairs(ns.ERROR_VOICE_LINES) do Switch(category, line.key) end
end
Panel.BuildExtras = BuildExtras

function Panel.BuildAbout(category, layout)
	Button(layout, Text("opt.runSetup"), Text("opt.runSetup.button"),
		function()
			ns.OptionsWindow.Close()
			ns.OpenSetup()
		end, Text("opt.runSetup.tip"))
	Button(layout, Text("opt.about"), Text("opt.about.button"), function() ns.OpenAbout() end, Text("opt.about.tip"))
	Switch(category, "minimapButton")
	-- Flair (D-011): a change shows in the next line HUDini prints.
	DropdownFor(category,
		Proxy(category, "flair", Settings.VarType.Number, Text("opt.flair"), 0, ns.FlairLevel,
			function(level) HUDiniDB.flair = level; ns.RetextFlairTips() end, function() end),
		Text("opt.flair.tip"),
		function()
			local out = {}
			for level = 0, 2 do
				out[#out + 1] = { level, Text("flair." .. level), Text("opt.flair." .. level .. ".tip") }
			end
			return out
		end)
end
