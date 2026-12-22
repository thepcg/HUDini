--[[--------------------------------------------------------------------------
	HUDini - Alerts

	Runs what the alert files hand in (Kit.lua), and hears the events they
	share.
----------------------------------------------------------------------------]]

local ADDON, ns = ...

local Alerts = ns.Alerts
local NewKickTarget, SlotLeft = Alerts.NewKickTarget, Alerts.SlotLeft

function ns.UpdateAlerts()
	if not HUDiniDB or Alerts.samples then return end
	for _, fn in ipairs(Alerts.updates) do fn() end
end

ns.RefreshAlerts = ns.UpdateAlerts

function ns.ReportAlerts(out)
	-- locale: skip a debug report (/hud debug api), in English
	local function Mark(v) return v and "|cff33ff33yes|r" or "|cffff3333no|r" end
	out("  Class file                            " .. tostring(ns.ClassToken()))
	for _, fn in ipairs(Alerts.reports) do fn(out, Mark) end
	-- locale: end
end

--------------------------------------------------------------------------------
-- Samples for test mode (TICK-0067)
--
-- Pages/TestMode.lua calls ns.ShowAlertSamples(true) at /hud test and (false) at
-- its end. On: every alert that is turned on, on a bar that is turned on,
-- shows a fixed sample. Fixed textures and colours only: no unit, spell,
-- aura or cast is read, so no secret value is. While on, the real updates
-- return at once, so an aura change, a target cast or a ticker cannot take
-- a sample down. Off: the real updates run and put back what the game says.
--------------------------------------------------------------------------------

function ns.ShowAlertSamples(on)
	local db = HUDiniDB
	if not db then return end
	Alerts.samples = on and true or false
	if Alerts.samples then
		local health = ns.LeftDock()
		for _, fn in ipairs(Alerts.samplers) do fn(db, health, ns.RightDock()) end
		SlotLeft(health)
	else
		Alerts.HideKickOutline()
		ns.UpdateAlerts()
	end
	-- The power bar takes the tint, or drops it, at its next fill (Bars/):
	-- the HUD poll, or Pages/TestMode.lua's ns.RefreshBars at its end.
end

-- True while the alert samples are up: for an alert sound kept in another
-- file (the weapon buff sound, Auras/, TICK-0250), so it stays quiet then.
function ns.AlertSamplesUp() return Alerts.samples end

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_ENTERING_WORLD")
pcall(events.RegisterEvent, events, "SPELLS_CHANGED")
pcall(events.RegisterEvent, events, "PET_BAR_UPDATE")
pcall(events.RegisterUnitEvent, events, "UNIT_PET", "player")
-- The game lifts a restriction: a look it refused can read now, so a kept
-- dispel tint (TICK-0269) goes when its debuff went in the fight.
pcall(events.RegisterEvent, events, "ADDON_RESTRICTION_STATE_CHANGED")
-- UNIT_AURA comes from the one handler in Auras/Events.lua (TICK-0065).
events:SetScript("OnEvent", function(self, event)
	if event == "PLAYER_ENTERING_WORLD" then
		pcall(self.RegisterEvent, self, "PLAYER_REGEN_ENABLED")
		pcall(self.RegisterEvent, self, "PLAYER_REGEN_DISABLED")
		pcall(self.RegisterEvent, self, "PLAYER_TARGET_CHANGED")
		pcall(self.RegisterEvent, self, "PLAYER_EQUIPMENT_CHANGED")
		-- A duel starts or ends on your target: purgeable or not. UNIT_FACTION
		-- is not proven on Forever, so DUEL_FINISHED covers the end too.
		pcall(self.RegisterUnitEvent, self, "UNIT_FACTION", "target")
		pcall(self.RegisterEvent, self, "DUEL_FINISHED")
		-- You join or leave a group: the enrage purge's alone rule changes.
		pcall(self.RegisterEvent, self, "GROUP_ROSTER_UPDATE")
	end
	if event == "PLAYER_TARGET_CHANGED" then NewKickTarget() end
	if event == "PLAYER_REGEN_DISABLED" then
		-- The lockdown starts just after this event: look again next frame,
		-- so the keep-up icon sees the fight.
		C_Timer.After(0, ns.UpdateAlerts)
	end
	ns.UpdateAlerts()
end)

-- The grid drew itself, a setting changed (Refresh waits out a fight, an
-- alert need not), or an aura changed.
ns.On("PAINT", function() ns.RefreshAlerts() end)
ns.On("APPLY", function() ns.UpdateAlerts() end)
ns.On("BUFFS_READ", function() ns.UpdateAlerts() end)
