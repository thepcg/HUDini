--[[--------------------------------------------------------------------------
	HUDini - Options: the tabs

	What is on each tab, in the order a player meets it. A new page is one
	line here and one function that fills it.

	The game's own options list (Options > AddOns) keeps one entry, with a
	button that opens HUDini's window.
----------------------------------------------------------------------------]]

local ADDON, ns = ...

local Text = ns.Text
local Form = ns.Form
local Panel = ns.Panel

-- try: a button at the foot of the tab, and what it runs.
Panel.TABS = {
	{ name = "tab.hud", pages = Panel.PARTS },
	{ name = "tab.alerts", pages = { { "page.alerts", Panel.BuildAlerts }, { "page.spells", Panel.BuildSpells },
		{ "page.timers", Panel.BuildTimers } },
		try = "opt.window.tryAlerts", run = function() ns.TryAlerts() end },
	{ name = "tab.feed", pages = { { "page.feed", Panel.BuildFeed } },
		try = "opt.window.tryFeed", run = function() ns.FeedTest() end },
	{ name = "tab.blizzard", pages = { { "page.blizzard", Panel.BuildBlizzard } } },
	{ name = "tab.extras", pages = { { "page.extras", Panel.BuildExtras }, { "page.about", Panel.BuildAbout } } },
}
Panel.FIRST_PAGE = "page.you" -- locale: skip a text key

local built = false

-- The entry in the game's list.
local function AddGameEntry()
	local S = Settings
	if not (S and S.RegisterCanvasLayoutCategory and S.RegisterAddOnCategory) then return end
	local canvas = CreateFrame("Frame")
	canvas:Hide()
	local words = ns.Widgets.Text(canvas, "GameFontHighlight")
	words:SetPoint("TOPLEFT", 16, -20)
	words:SetText(Text("opt.entry.words"))
	local button = ns.Widgets.Button(canvas, 160, function()
		if SettingsPanel and HideUIPanel and not InCombatLockdown() then HideUIPanel(SettingsPanel) end
		ns.OpenOptions()
	end)
	button:SetPoint("TOPLEFT", words, "BOTTOMLEFT", 0, -12)
	button:Fit(Text("opt.entry.button"), 160)
	local category = S.RegisterCanvasLayoutCategory(canvas, "HUDini")
	S.RegisterAddOnCategory(category)
	Panel.entry = button
end

function ns.BuildOptions()
	if built then return end
	built = true
	-- The old Timer bar texture pick moves once into the spells whose timer
	-- bar is on (Look/BarLooks.lua, TICK-0225). With none left it does nothing.
	ns.MoveTimerBarTexture(HUDiniDB)

	for _, tab in ipairs(Panel.TABS) do
		for _, page in ipairs(tab.pages) do page[2](Form.Page(tab.name, page[1])) end
	end
	ns.RetextFlairTips() -- a row that starts gray says why
	AddGameEntry()
end

ns.On("LOADED", function() ns.BuildOptions() end)

-- /hud options, setup's Options button, the minimap button and the game's
-- list. HUDini's own rule: not in a fight (D-009). True when they opened.
function ns.OpenOptions()
	if InCombatLockdown() then
		ns.Say(Text("options.inCombat"))
		return false
	end
	if not built then return false end
	return ns.OptionsWindow.Open()
end

ns.AddCommand({ word = "options", section = "hud", order = 1, alias = "config", help = "help.options",
	run = function()
		if ns.OptionsShown() then
			ns.OptionsWindow.Close()
			return true
		end
		return ns.OpenOptions()
	end })
