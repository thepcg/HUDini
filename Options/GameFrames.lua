--[[--------------------------------------------------------------------------
	HUDini - Options: the Game frames page
----------------------------------------------------------------------------]]

local ADDON, ns = ...

local Text = ns.Text
local Settings = ns.Form
local Panel = ns.Panel
local Checkbox, Header = Panel.Checkbox, Panel.Header

--------------------------------------------------------------------------------
-- The game's own frames: which hide, and which show on mouseover
--------------------------------------------------------------------------------

local function BuildBlizzard(category, layout)
	-- The frames HUDini draws its own version of.
	-- Each label says "Hide": a search lists a row without its header, and
	-- the Bars page has an "XP bar" row that shows one.
	Header(layout, Text("opt.head.framesHudiniReplaces"))
	Checkbox(category, "hideBlizzardPlayer", Text("opt.hideBlizzardPlayer"),
		Text("opt.hideBlizzardPlayer.tip"))
	Checkbox(category, "hideBlizzardTarget", Text("opt.hideBlizzardTarget"),
		Text("opt.hideBlizzardTarget.tip"))
	-- Made on the pages of HUDini's own pet and party (Parts.lua).
	for _, key in ipairs({ "hideBlizzardPet", "hideBlizzardPetBar", "hideBlizzardParty" }) do
		Panel.TwinRow(category, key)
	end
	Checkbox(category, "hideBlizzardCastBar", Text("opt.hideBlizzardCastBar"),
		Text("opt.hideBlizzardCastBar.tip"))
	Checkbox(category, "hideBlizzardXP", Text("opt.hideBlizzardXP"),
		Text("opt.hideBlizzardXP.tip"))
	-- The objective list (D-053, TICK-0256): HUDini draws no copy of it, but
	-- it is a Hide box like these, so it sits with them. Its Apply hides it.
	Checkbox(category, "hideBlizzardObjectives", Text("opt.hideBlizzardObjectives"),
		Text("opt.hideBlizzardObjectives.tip"))

	Header(layout, Text("opt.head.showOnlyOnMouseover"))
	Checkbox(category, "bagBarMouseover", Text("opt.bagBarMouseover"),
		Text("opt.bagBarMouseover.tip"))
	Checkbox(category, "menuBarMouseover", Text("opt.menuBarMouseover"),
		Text("opt.menuBarMouseover.tip"))
	Checkbox(category, "minimapMouseover", Text("opt.minimapMouseover"),
		Text("opt.minimapMouseover.tip"))

	-- The gryphons hide only in Edit Mode (D-024, TICK-0089): HUDini never
	-- touches them. The card says how, with the box in the game's own words.
	Header(layout, Text("opt.head.gryphons"))
	layout:AddInitializer(Settings.CreateNote(Text("opt.note.gryphons", ns.GryphonBoxName()), 2))
end
Panel.BuildBlizzard = BuildBlizzard
