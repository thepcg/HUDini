--[[--------------------------------------------------------------------------
	HUDini - Events

	The grid's game events, and the load order: ADDON_LOADED brings the saved
	settings up to date, PLAYER_ENTERING_WORLD builds the grid.
----------------------------------------------------------------------------]]

local ADDON, ns = ...

local Plain = ns.Plain
local Text = ns.Text
local FillDefaults, HUDini, UpdateMouseover = ns.FillDefaults, ns.HUDini, ns.UpdateMouseover
local QueueBlizzardFrames = ns.QueueBlizzardFrames

--------------------------------------------------------------------------------
-- Events
--------------------------------------------------------------------------------

local REBUILD = {
	ACTIONBAR_SLOT_CHANGED        = true,
	ACTIONBAR_PAGE_CHANGED        = true,
	UPDATE_BINDINGS               = true,
	UPDATE_MACROS                 = true,
	PLAYER_SPECIALIZATION_CHANGED = true,
	EDIT_MODE_LAYOUTS_UPDATED     = true,
	UPDATE_SHAPESHIFT_FORM        = true,
	UPDATE_BONUS_ACTIONBAR        = true,
}

local events = CreateFrame("Frame")

local function Listen(event)
	local ok = pcall(events.RegisterEvent, events, event)
	if not ok then
		ns.Say(Text("core.noEvent", event))
	end
end

events:RegisterEvent("ADDON_LOADED")
events:RegisterEvent("PLAYER_ENTERING_WORLD")

events:SetScript("OnEvent", function(self, event, arg1)
	if event == "ADDON_LOADED" and arg1 == ADDON then
		-- No saved table at all: a new install, with nothing old to change.
		local isNew = HUDiniDB == nil
		HUDiniDB = HUDiniDB or {}
		ns.Migrate(HUDiniDB, isNew)
		FillDefaults(HUDiniDB)
		ns.Fire("LOADED")

	elseif event == "PLAYER_ENTERING_WORLD" then
		self:UnregisterEvent("ADDON_LOADED")

		for e in pairs(REBUILD) do Listen(e) end

		Listen("ACTIONBAR_UPDATE_COOLDOWN")
		Listen("ACTIONBAR_UPDATE_USABLE")
		Listen("ACTIONBAR_UPDATE_STATE")
		Listen("SPELL_UPDATE_COOLDOWN")
		Listen("SPELL_UPDATE_CHARGES")
		Listen("SPELL_UPDATE_USABLE")
		Listen("SPELL_ACTIVATION_OVERLAY_GLOW_SHOW")
		Listen("SPELL_ACTIVATION_OVERLAY_GLOW_HIDE")
		Listen("PLAYER_TARGET_CHANGED")
		Listen("PLAYER_REGEN_ENABLED")
		Listen("PLAYER_REGEN_DISABLED")
		Listen("PLAYER_SOFT_ENEMY_CHANGED")
		Listen("BAG_UPDATE_DELAYED")
		-- The XP bar hide needs no HUDini XP bar (TICK-0080), so Core hears
		-- these itself: with showXP off, the XP module hears nothing.
		Listen("PLAYER_LEVEL_UP")
		Listen("ENABLE_XP_GAIN")
		Listen("DISABLE_XP_GAIN")
		-- At a first login the max level can be not final yet at this
		-- PLAYER_ENTERING_WORLD, so "you earn XP" can say no and the hide
		-- does not take. Blizzard's bar manager checks the XP bar again at
		-- these two (StatusTrackingManagerOverrides.lua:8, :18;
		-- CanShowExperienceBar, GameRulesUtil.lua:138-140) and shows it;
		-- the hide must check again at the same time (TICK-0117).
		Listen("PLAYER_MAX_LEVEL_UPDATE")
		Listen("UPDATE_EXPANSION_LEVEL")

		HUDini:Refresh()
		-- Refresh skips the show check in a fight (a /reload mid-fight), and
		-- the show check is what starts the poll.
		HUDini:UpdateVisibility()
		UpdateMouseover()

	elseif event == "PLAYER_REGEN_ENABLED" then
		if HUDini.needRefresh then
			HUDini:Refresh()
		elseif HUDini.needRegister then
			HUDini:RegisterButtons()
		end
		if HUDini.needBlizzFrames then
			HUDini:ApplyBlizzardFrames()
		end
		HUDini:UpdateVisibility()

	elseif event == "PLAYER_REGEN_DISABLED" or event == "PLAYER_SOFT_ENEMY_CHANGED" then
		HUDini:UpdateVisibility()

	elseif event == "PLAYER_LEVEL_UP" or event == "ENABLE_XP_GAIN" or event == "DISABLE_XP_GAIN"
		or event == "PLAYER_MAX_LEVEL_UPDATE" or event == "UPDATE_EXPANSION_LEVEL" then
		-- Max level, or XP gain off, gives the game's XP bar back to show
		-- the reputation you watch. A max level that comes after the login
		-- hides it (TICK-0117). In a fight this waits for its end.
		-- UnitLevel("player") can still give the old level at
		-- PLAYER_LEVEL_UP, and IsXPUserDisabled may lag the same way, so
		-- check once more a moment later.
		HUDini:ApplyBlizzardFrames()
		C_Timer.After(1, function() HUDini:ApplyBlizzardFrames() end)

	elseif event == "BAG_UPDATE_DELAYED" then
		HUDini:UpdateCounts()
		HUDini:UpdateUsable()

	elseif event == "SPELL_ACTIVATION_OVERLAY_GLOW_SHOW" then
		HUDini:SetGlow(Plain(arg1), true)

	elseif event == "SPELL_ACTIVATION_OVERLAY_GLOW_HIDE" then
		HUDini:SetGlow(Plain(arg1), false)

	elseif event == "ACTIONBAR_UPDATE_COOLDOWN" or event == "SPELL_UPDATE_COOLDOWN"
		or event == "SPELL_UPDATE_CHARGES" then
		HUDini:UpdateCooldowns()

	elseif event == "ACTIONBAR_UPDATE_USABLE" or event == "SPELL_UPDATE_USABLE"
		or event == "ACTIONBAR_UPDATE_STATE" or event == "PLAYER_TARGET_CHANGED" then
		-- A new target: the target frame may have a part made or turned on
		-- since the last apply, with its mouse on.
		if event == "PLAYER_TARGET_CHANGED" then QueueBlizzardFrames() end
		HUDini:UpdateVisibility()
		HUDini:UpdateUsable()

	elseif REBUILD[event] then
		-- A layout load sets Edit Mode's Opacity on the unit frames again
		-- (EditModeManager.lua:193-202). The refresh waits out a fight; the
		-- hide must not, and it must come after Blizzard's handler.
		if event == "EDIT_MODE_LAYOUTS_UPDATED" or event == "PLAYER_SPECIALIZATION_CHANGED" then
			QueueBlizzardFrames()
		end
		HUDini:QueueRefresh()
	end
end)
