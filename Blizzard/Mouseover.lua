--[[--------------------------------------------------------------------------
	HUDini - Mouseover

	The bag bar, the menu buttons and the minimap show only under the mouse.
----------------------------------------------------------------------------]]

local ADDON, ns = ...


--------------------------------------------------------------------------------
-- Bag bar, menu and minimap on mouseover
--
-- The backpack and bag slots, the menu buttons and the minimap stay
-- invisible until the mouse is over them. A group's hides() frames are
-- hidden outright instead of faded. 12.x forbids script handlers on
-- protected frames, so a ticker asks IsMouseOver instead of hooking
-- OnEnter. Alpha is not protected, so it works in combat too, and an
-- invisible button still takes a click.
--------------------------------------------------------------------------------

-- The named list of buttons, for layouts before 10.0 had a container.
local function Buttons(names)
	local list = {}
	for _, name in ipairs(names or {}) do
		if _G[name] then list[#list + 1] = _G[name] end
	end
	return list
end

local MOUSEOVER = {
	{ setting = "bagBarMouseover", frames = function()
		if BagsBar then return { BagsBar } end
		return Buttons({ "MainMenuBarBackpackButton", "CharacterBag0Slot", "CharacterBag1Slot",
			"CharacterBag2Slot", "CharacterBag3Slot", "CharacterReagentBag0Slot", "BagBarExpandToggle" })
	end },
	{ setting = "menuBarMouseover", frames = function()
		local box = MicroMenuContainer or MicroMenu
		if box then return { box } end
		return Buttons(MICRO_BUTTONS)
	end },
	-- The cluster holds the map, zone text, clock and the addon buttons on it.
	-- The map engine draws your arrow and the quest blips past any alpha, so
	-- the map itself is hidden outright; the cluster stays to catch the mouse.
	{ setting = "minimapMouseover", frames = function()
		return Buttons({ "MinimapCluster" })
	end, hides = function()
		return Buttons({ "Minimap" }) -- locale: skip a frame name
	end },
}

-- The ticker runs only while a group is set to fade, or still has to come
-- back after one was turned off.
local mouseoverTicker

local function UpdateMouseover()
	local busy = false
	for _, group in ipairs(MOUSEOVER) do
		local fade = HUDiniDB and HUDiniDB[group.setting] or false
		-- Off and already restored: nothing to do.
		if fade or group.faded then
			local frames, over = group.frames(), false
			if fade then
				for _, f in ipairs(frames) do
					if f:IsVisible() and f:IsMouseOver() then over = true break end
				end
			end
			local alpha = (fade and not over) and 0 or 1
			for _, f in ipairs(frames) do pcall(f.SetAlpha, f, alpha) end
			for _, f in ipairs(group.hides and group.hides() or {}) do
				if alpha == 0 and f:IsShown() then
					pcall(f.Hide, f)
				elseif alpha == 1 and not f:IsShown() then
					pcall(f.Show, f)
				end
			end
			group.faded = fade
		end
		busy = busy or (fade and true or false)
	end
	mouseoverTicker:Set(busy)
end

mouseoverTicker = ns.Ticker(0.1, UpdateMouseover)
-- HUDini:Apply and login call it, to start or stop the ticker.
ns.UpdateMouseover = UpdateMouseover

--------------------------------------------------------------------------------
-- The gryphons at both ends of Action Bar 1 (D-024, TICK-0089)
--
-- HUDini never touches them. On WoW Forever each gryphon is an Edit Mode
-- system frame (Blizzard_ActionBar/Camelot/MainMenuBarEndCaps.xml), and
-- HUDini's old Hide gryphons (an alpha on MainActionBar.EndCaps) made Edit
-- Mode throw a taint error. Edit Mode hides each one with its own check
-- box. HUDini only names that box, in the game's own words, in the Game
-- frames page and in setup step 6. An old save's hideGryphons is not read.
--------------------------------------------------------------------------------

-- The name of Edit Mode's Hide box on a gryphon, as the game shows it.
function ns.GryphonBoxName()
	local name = _G.HUD_EDIT_MODE_SETTING_END_CAP_HIDDEN
	if type(name) == "string" and name ~= "" then return name end
	return ns.Text("gryphons.box")
end

ns.On("APPLY", function() ns.UpdateMouseover() end)
