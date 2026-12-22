--[[--------------------------------------------------------------------------
	HUDini - Options: the feed

	On or off, how long and how large, and which groups of news it shows. A
	switch for each kind of news, and its details, are under More, for a
	player who wants more, or less, than a group gives.
----------------------------------------------------------------------------]]

local ADDON, ns = ...

local Text = ns.Text
local Settings = ns.Form
local Panel = ns.Panel
local Checkbox, Count, Dropdown, Header = Panel.Checkbox, Panel.Count, Panel.Dropdown, Panel.Header
local Proxy, Px, Register, Remember = Panel.Proxy, Panel.Px, Panel.Register, Panel.Remember
local Seconds, Slider, Under = Panel.Seconds, Panel.Slider, Panel.Under


-- The 14 kinds in 5 groups. A group is a proxy, not a saved value: checked
-- when every kind in it is on, and a click turns every kind on or off.
-- Each group's label and tooltip are opt.<group> and opt.<group>.tip.
local FEED_GROUPS = {
	{ "feedGroupItems", { "feedLoot", "feedMoney", "feedCraft" } },
	{ "feedGroupXP", { "feedXP", "feedLevelSummary", "feedQuests", "feedResting" } },
	{ "feedGroupRep", { "feedRep", "feedSkill" } },
	{ "feedGroupNew", { "feedDiscovery", "feedSpells", "feedCollections" } },
	{ "feedGroupWarn", { "feedBags", "feedGear" } },
}

-- The settings of the kinds, and the group setting of each kind. The groups
-- are made first: a group's setter runs only on a click, when both are there.
local kindSettings, groupOf = {}, {}

-- A row for each key of list: its words are opt.<key> and opt.<key>.tip. A
-- kind of a group repaints its group, and the chain ends there.
local function Rows(category, list)
	for _, key in ipairs(list) do
		local setting = Register(category, key, Settings.VarType.Boolean, Text("opt." .. key))
		kindSettings[key] = setting
		Under(Remember(Settings.CreateCheckbox(category, setting, Text("opt." .. key .. ".tip")), nil, "opt." .. key .. ".tip"), "showFeed")
		local group = groupOf[key]
		if group then
			Settings.SetOnValueChangedCallback("HUDini_" .. key, function() group:NotifyUpdate() end)
		end
	end
end

local function BuildFeed(category, layout)
	local function Both(a, b) return function() return HUDiniDB[a] and HUDiniDB[b] and true or false end end

	-- A group writes through each kind's own setting, so the kind rows
	-- repaint at once. QueueApply joins the kinds' changes into one Apply.
	local function Group(g)
		local kinds = g[2]
		local setting = Proxy(category, g[1], Settings.VarType.Boolean, Text("opt." .. g[1]), true,
			function()
				for _, kind in ipairs(kinds) do
					if not HUDiniDB[kind] then return false end
				end
				return true
			end,
			function(on)
				for _, kind in ipairs(kinds) do
					local s = kindSettings[kind]
					if s and (HUDiniDB[kind] and true or false) ~= on then s:SetValue(on) end
				end
			end)
		for _, kind in ipairs(kinds) do groupOf[kind] = setting end
		local row = Under(Remember(Settings.CreateCheckbox(category, setting, Text("opt." .. g[1] .. ".tip")), nil, "opt." .. g[1] .. ".tip"), "showFeed")
		-- A mix is not "off": it says so.
		row.data.aside = function()
			local n = 0
			for _, kind in ipairs(kinds) do if HUDiniDB[kind] then n = n + 1 end end
			return n > 0 and n < #kinds and Text("opt.feedGroup.some", n, #kinds) or ""
		end
	end

	Checkbox(category, "showFeed", Text("opt.showFeed"),
		Text("opt.showFeed.tip"))
	Under(Slider(category, "feedTime", Text("opt.feedTime"),
		Text("opt.feedTime.tip"), 3, 60, 1, Seconds), "showFeed")
	Under(Slider(category, "feedFontSize", Text("opt.feedFontSize"), Text("opt.feedFontSize.tip"), 8, 32, 1, Count),
		"showFeed")
	Under(Slider(category, "feedLines", Text("opt.feedLines"), Text("opt.feedLines.tip"),
		3, 20, 1, Count), "showFeed")

	Header(layout, Text("opt.head.whatShows"))
	for _, g in ipairs(FEED_GROUPS) do Group(g) end

	Header(layout, Text("opt.head.highlights"))
	Rows(category, { "feedHighlight" })
	Under(Checkbox(category, "feedHighlightSound", Text("opt.feedHighlightSound"), Text("opt.feedHighlightSound.tip")),
		Both("showFeed", "feedHighlight"), "showFeed", "feedHighlight")

	Header(layout, Text("opt.head.hints"))
	Rows(category, { "feedQuestProgress", "feedUpgrade" })

	Panel.Advanced(layout)
	Under(Slider(category, "feedWidth", Text("opt.feedWidth"), Text("opt.feedWidth.tip"), 200, 800, 10, Px),
		"showFeed")
	Under(Dropdown(category, "feedAlign", Text("opt.feedAlign"),
		Text("opt.feedAlign.tip"),
		function() return { { "auto", Text("opt.feedAlign.auto") }, { "LEFT", Text("opt.feedAlign.LEFT") }, { "RIGHT", Text("opt.feedAlign.RIGHT") } } end), "showFeed")
	Rows(category, {
		"feedThickOutline", "feedBackdrop", "feedAnimate", "feedHoldInCombat",
	})

	Header(layout, Text("opt.head.eachKind"))
	Rows(category, {
		"feedLoot", "feedMoney", "feedCraft", "feedXP", "feedLevelSummary", "feedQuests", "feedResting",
		"feedRep", "feedSkill", "feedDiscovery", "feedSpells", "feedCollections",
		"feedBags", "feedGear",
	})

	Header(layout, Text("opt.head.details"))
	Rows(category, {
		"feedStack", "feedBagCount", "feedValue", "feedNewLook", "feedXPDetail",
		"feedRepDetail", "feedHideGray", "feedHideBuys", "feedHideBank",
	})
end
Panel.BuildFeed = BuildFeed
