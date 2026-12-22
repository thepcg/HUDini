--[[--------------------------------------------------------------------------
	HUDini - Bar events
----------------------------------------------------------------------------]]

local ADDON, ns = ...

local HUDini = ns.HUDini
local Bars = ns.Bars
local CastNotFinished, ChannelCut, FLASH_WORD, PlayerCastWanted = Bars.CastNotFinished, Bars.ChannelCut, Bars.FLASH_WORD, Bars.PlayerCastWanted
local RefreshCast, SetCastShown, casts = Bars.RefreshCast, Bars.SetCastShown, ns.casts

--------------------------------------------------------------------------------
-- Events
--------------------------------------------------------------------------------

local events = CreateFrame("Frame")

local function Listen(event, ...)
	local n = select("#", ...)
	if n > 0 then
		pcall(events.RegisterUnitEvent, events, event, ...)
	else
		pcall(events.RegisterEvent, events, event)
	end
end

local CAST_EVENTS = {
	"UNIT_SPELLCAST_START", "UNIT_SPELLCAST_STOP", "UNIT_SPELLCAST_FAILED",
	"UNIT_SPELLCAST_FAILED_QUIET", "UNIT_SPELLCAST_INTERRUPTED",
	"UNIT_SPELLCAST_SUCCEEDED", "UNIT_SPELLCAST_DELAYED",
	"UNIT_SPELLCAST_CHANNEL_START", "UNIT_SPELLCAST_CHANNEL_STOP",
	"UNIT_SPELLCAST_CHANNEL_UPDATE", "UNIT_SPELLCAST_INTERRUPTIBLE",
	"UNIT_SPELLCAST_NOT_INTERRUPTIBLE",
}

events:RegisterEvent("PLAYER_ENTERING_WORLD")
events:SetScript("OnEvent", function(self, event, unit, ...)
	if event == "PLAYER_ENTERING_WORLD" then
		Listen("UNIT_HEALTH", "player", "target")
		Listen("UNIT_MAXHEALTH", "player", "target")
		Listen("UNIT_POWER_UPDATE", "player", "target")
		Listen("UNIT_POWER_FREQUENT", "player")
		Listen("UNIT_MAXPOWER", "player", "target")
		Listen("UNIT_DISPLAYPOWER", "player", "target")
		for _, e in ipairs(CAST_EVENTS) do Listen(e, "player", "target") end
		Listen("PLAYER_TARGET_CHANGED")
		Listen("PLAYER_REGEN_ENABLED")
		-- Your auras hide or read again (TICK-0220): the resource bar's
		-- container switches. A restriction that starts is enforced only
		-- after its event, so once more a frame later.
		Listen("PLAYER_REGEN_DISABLED")
		Listen("ADDON_RESTRICTION_STATE_CHANGED")
		Listen("UNIT_NAME_UPDATE", "player", "target")
		-- Your level too: it changes the target level's color (TICK-0101).
		Listen("UNIT_LEVEL", "player", "target")
		Listen("UNIT_CLASSIFICATION_CHANGED", "target")
		-- A spell learned can bring the class resource bar in (TICK-0199).
		Listen("SPELLS_CHANGED")
		-- A talent point spent or taken back (TICK-0238).
		Listen("CHARACTER_POINTS_CHANGED")
		-- A PvP flag going on or off (TICK-0097).
		Listen("UNIT_FACTION", "player", "target")
		Listen("PLAYER_FLAGS_CHANGED", "player", "target")
		-- Dead, Ghost and Offline (TICK-0106): releasing and coming back
		-- change no health, and a player going offline changes nothing else.
		-- A hunter who stands up from Feign Death changes only the flags.
		Listen("PLAYER_DEAD")
		Listen("PLAYER_ALIVE")
		Listen("PLAYER_UNGHOST")
		Listen("UNIT_CONNECTION", "target")
		Listen("UNIT_FLAGS", "target")
		ns.RefreshBars()
		return
	end

	if (event == "UNIT_HEALTH" or event == "UNIT_MAXHEALTH") and unit == "player" then
		ns.OnPlayerHealth()
	end

	if event == "SPELLS_CHANGED" or event == "CHARACTER_POINTS_CHANGED" then
		-- A respec: a buff seen before may no longer be yours to get.

		Bars.ForgetTalents(event == "CHARACTER_POINTS_CHANGED")
		ns.UpdateResource()
		return
	end

	if event == "PLAYER_REGEN_DISABLED" or event == "ADDON_RESTRICTION_STATE_CHANGED" then
		ns.ResourceEdge()
		ns.UpdateResource()
		C_Timer.After(0, function() if HUDiniDB then ns.UpdateResource() end end)
		return
	end

	-- A form change swaps the power, and can bring the resource bar in or out.
	if (event == "UNIT_DISPLAYPOWER" or event == "UNIT_MAXPOWER") and unit == "player" then
		HUDini:Layout()
		ns.UpdateBars()
		return
	end

	if event == "PLAYER_TARGET_CHANGED" then
		-- A cast already in flight fires no event for us, so probe it.
		HUDini:Layout()
		ns.UpdateBars()
		ns.UpdateTargetText()
		ns.UpdateCastBars()
		return
	end

	if event == "UNIT_NAME_UPDATE" or event == "UNIT_LEVEL" or event == "UNIT_CLASSIFICATION_CHANGED" then
		if unit == "player" then ns.UpdatePlayerMarks() end
		ns.UpdateTargetText()
		return
	end

	if event == "UNIT_FACTION" or event == "PLAYER_FLAGS_CHANGED" then
		-- Attackable or not also changes the level's color (TICK-0101): your
		-- own faction too (a duel, a mind control).
		if unit == "player" then
			ns.UpdatePlayerMarks()
		end
		if (unit == "player" or unit == "target") and UnitExists("target") then
			ns.UpdateTargetText()
		end
		return
	end

	if event:find("^UNIT_SPELLCAST") then
		if unit == "player" then
			if PlayerCastWanted() then
				-- The event's first value after the unit is its cast ID.
				if FLASH_WORD[event] and CastNotFinished(casts.playercast, event, (...)) then return end
				-- After the unit: castGUID, spellID, interruptedBy.
				if event == "UNIT_SPELLCAST_CHANNEL_STOP"
					and ChannelCut(casts.playercast, (select(3, ...))) then return end
				RefreshCast(casts.playercast)
			else
				SetCastShown(casts.playercast, false)
			end
		elseif unit == "target" then
			-- Off means off: no bar, and no interrupt alert from it
			-- (ns.OnTargetCast), as ns.UpdateCastBars does.
			if HUDiniDB.showTargetCast then
				RefreshCast(casts.targetcast)
			else
				SetCastShown(casts.targetcast, false)
			end
		end
		return
	end

	ns.UpdateBars()
end)
