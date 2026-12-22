--[[--------------------------------------------------------------------------
	HUDini - Theme

	The fixed colors, by what they tell you (docs/design.md). A color a
	player can pick is not here: those are in HUDiniDB.colors, read through
	ns.BarColor (Look/Colors.lua).

	One meaning, one color. Take a color from here by its name; do not type
	its numbers again, so a change of one meaning is a change of one line.
----------------------------------------------------------------------------]]

local ADDON, ns = ...

ns.Theme = {
	-- What an edge or a mark means.
	missing  = { 0.85, 0.15, 0.10, 1 },  -- red edge: this is off, put it on
	low      = { 1.00, 0.70, 0.10, 1 },  -- amber edge: this runs out soon
	purge    = { 0.20, 0.55, 1.00, 1 },  -- blue edge: you can take this buff off
	kick     = { 1.00, 0.85, 0.20 },     -- yellow outline: you can stop this cast

	-- Words beside an icon.
	badText  = { 1.00, 0.25, 0.20 },     -- "No ammo", an error under a box
	lowText  = { 1.00, 0.70, 0.10 },     -- "Low ammo"
	softText = { 0.85, 0.85, 0.85 },     -- the second thing to read: a cast's time
	quietText = { 0.60, 0.55, 0.48 },    -- nothing to see here: "No pet"
	gold     = { 1.00, 0.82, 0.00 },     -- the game's own gold: a level, an elite

	-- An icon that shows a state by its picture.
	dimmed   = { 0.65, 0.65, 0.65 },     -- the buff you do not have

	-- The skin (Look/Skin.lua).
	edge     = { 0.69, 0.54, 0.29, 1 },  -- the gold line around an icon
	edgeSoft = { 0.42, 0.34, 0.22, 1 },  -- the same line, for the second row
	line     = { 0.69, 0.54, 0.29, 0.45 }, -- between two rows of a plate
	ground   = { 0.12, 0.09, 0.07, 0.90 }, -- a plate with no art

	-- The options (Options/Widgets.lua).
	control  = { 0.07, 0.05, 0.04, 0.95 }, -- a control at rest
	held     = { 0.03, 0.02, 0.02, 1 },  -- while the mouse is down on it
	chosen   = { 0.30, 0.22, 0.10, 1 },  -- the tab and the page you are on
	on       = { 0.29, 0.55, 0.22, 1 },  -- a switch that is on
	knob     = { 0.96, 0.92, 0.84, 1 },
	knobOff  = { 0.55, 0.50, 0.44, 1 },
	track    = { 0.02, 0.02, 0.02, 0.95 }, -- under a slider
	card     = { 0, 0, 0, 0.28 },        -- behind a group of rows
	rowOver  = { 1, 0.82, 0.40, 0.07 },  -- the row under the mouse

	-- Behind things.
	barBack  = { 0.02, 0.02, 0.02, 0.90 }, -- behind every bar, timer bars too
	iconBack = { 0, 0, 0, 0.90 },        -- behind every icon
	moveBox  = { 0, 0.60, 1.00, 0.15 },  -- the blue box you can drag
}
