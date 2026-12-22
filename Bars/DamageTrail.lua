--[[--------------------------------------------------------------------------
	HUDini - Damage trail
----------------------------------------------------------------------------]]

local ADDON, ns = ...

local bars = ns.HUDini.bars
local Bars = ns.Bars

--------------------------------------------------------------------------------
-- Damage trail
--
-- A second bar sits under your health fill and follows your health half a
-- second late. Take a hit and the fill drops at once while the trail stays,
-- so the chunk you lost shows between them, then the trail drains to catch up.
-- A heal needs nothing: the trail lags behind, hidden under the fill.
--
-- Health is secret in combat, so nothing here reads it. Both bars get the
-- number by passthrough, and "a hit happened" is never asked at all: every
-- health change just restarts the delay.
--------------------------------------------------------------------------------

local TRAIL_DELAY = 0.5
local TRAIL_EASE  = Enum.StatusBarInterpolation and Enum.StatusBarInterpolation.ExponentialEaseOut
Bars.TRAIL_EASE = TRAIL_EASE

local trailTimer

-- Bring the trail level with your health, draining smoothly when it can.
local function CatchUpTrail(smooth)
	local trail = bars.health and bars.health.trail
	if not trail then return end
	pcall(trail.SetMinMaxValues, trail, 0, UnitHealthMax("player"))
	if smooth and TRAIL_EASE
		and pcall(trail.SetValue, trail, UnitHealth("player"), TRAIL_EASE) then
		return
	end
	pcall(trail.SetValue, trail, UnitHealth("player"))
end

-- Every change to your health restarts the delay. With the trail off it
-- follows at once, so it stays hidden under the fill.
function ns.OnPlayerHealth()
	if trailTimer then trailTimer:Cancel() trailTimer = nil end
	if not HUDiniDB.damageTrail then
		CatchUpTrail(false)
		return
	end
	trailTimer = C_Timer.NewTimer(TRAIL_DELAY, function()
		trailTimer = nil
		CatchUpTrail(true)
	end)
end
