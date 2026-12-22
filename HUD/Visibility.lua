--[[--------------------------------------------------------------------------
	HUDini - Visibility

	Decides when the HUD is on screen (HUDini:ShouldShow, and /hud why says
	the reason), fades it out when nothing needs you, and runs the poll that
	keeps checking for reasons that come with no event.
----------------------------------------------------------------------------]]

local ADDON, ns = ...

local Plain = ns.Plain
local Text = ns.Text
local HUDini = ns.HUDini

-- Powers that sit at zero while nothing happens. Every other power rests full.
local EMPTY_AT_REST = { RAGE = true, RUNIC_POWER = true }

-- Forever hands back your own health and power as secrets even out of
-- combat, and a secret cannot be compared. Their events still fire, though,
-- and a bar at rest is a quiet bar: regen stops at full, rage stops at zero,
-- and no more changes come. So "no change for SETTLE seconds" stands in for
-- "at rest". Mana regen pauses for five seconds after a cast (the five
-- second rule), so SETTLE must be longer than that.
local SETTLE = 6
local lastChange = { health = 0, power = 0 }

local SETTLE_EVENTS = {
	UNIT_HEALTH = "health", UNIT_MAXHEALTH = "health",
	UNIT_POWER_FREQUENT = "power", UNIT_POWER_UPDATE = "power",
	UNIT_MAXPOWER = "power", UNIT_DISPLAYPOWER = "power",
}

local settleEvents = CreateFrame("Frame")
for event in pairs(SETTLE_EVENTS) do
	pcall(settleEvents.RegisterUnitEvent, settleEvents, event, "player")
end
settleEvents:SetScript("OnEvent", function(self, event)
	lastChange[SETTLE_EVENTS[event]] = GetTime()
end)

local function Settling(key)
	return GetTime() - lastChange[key] < SETTLE
end

-- Decides whether the grid belongs on screen right now. The second value
-- says why, for /hud why.
-- An unlocked grid always shows, otherwise you could never drag it.
function HUDini:ShouldShow()
	local db = HUDiniDB

	if not db.locked then return true, Text("why.unlocked") end
	-- Setup, the options or test mode is open: show everything, so each
	-- change is visible.
	local hold = ns.Ask("WHY_HOLD")
	if hold then return true, hold end
	if #self.spells == 0 then return false, Text("why.noSpells") end
	if not db.hideWhenIdle then return true, Text("why.alwaysShow") end

	if db.showInCombat then
		if InCombatLockdown() then return true, Text("why.combat") end
		if Plain(UnitAffectingCombat("player")) then return true, Text("why.combat") end
	end

	if db.showOnHostile and UnitExists("target") then
		local canAttack = Plain(UnitCanAttack("player", "target"))
		local dead      = Plain(UnitIsDead("target"))
		if canAttack and not dead then return true, Text("why.hostile") end
	end

	-- Health below full. A plain number is compared; a secret one falls
	-- back to "still changing" (see Settling above).
	if db.showWhenHurt then
		local hp, most = Plain(UnitHealth("player")), Plain(UnitHealthMax("player"))
		if hp and most then
			if hp < most then return true, Text("why.health", hp, most) end
		elseif Settling("health") then
			return true, Text("why.healthSettling")
		end
	end

	-- Power at rest is full, except for powers that drain to zero out of a
	-- fight, like rage. Same fallback as health when the number is secret.
	if db.showWhenPower then
		local ptype, token = ns.DisplayPower()
		local cur, most = Plain(UnitPower("player", ptype)), Plain(UnitPowerMax("player", ptype))
		if cur and most then
			local why = Text("why.power", token:lower(), cur, most)
			if EMPTY_AT_REST[token] then
				if cur > 0 then return true, why end
			elseif cur < most then
				return true, why
			end
		elseif Settling("power") then
			return true, Text("why.powerSettling", token:lower())
		end
	end

	-- A buff to put on, an item to make, a cooldown just back: each feature
	-- knows its own reasons.
	local why = ns.Ask("WHY_SHOW")
	if why then return true, why end

	return false, Text("why.idle")
end

-- Showing is instant: when something needs you, it needs you now. Hiding
-- fades out over fadeOutTime. Anything that wants the HUD back mid-fade
-- cancels the fade at once.
local body = HUDini.body

-- Hide when idle can act on its own. Some reasons to show come with no
-- event (a weapon buff or bait wears off, a secret health value settles),
-- so while it can, a poll keeps checking.
local function CanHide()
	local db = HUDiniDB
	return (db and db.locked and db.hideWhenIdle and #HUDini.spells > 0
		and not ns.Ask("WHY_HOLD")) and true or false
end

-- Something the poll draws is on screen: the grid, or a bar that stays up
-- while the grid is hidden (TICK-0283: your cast bar shows for every cast).
local function Drawn()
	return body:IsShown() or ns.Ask("DRAWN") or false
end

-- The Assisted Combat pick and the range check have no event of their own,
-- so they are polled a few times a second while the grid is on screen. The
-- show check runs on the same beat. While the HUD is hidden, a tick does only
-- the show check; with nothing to show and nothing that can bring the HUD
-- back by itself, the ticker stops until UpdateVisibility runs again.
-- The alerts follow their own events (Alerts/, TICK-0065): the poll
-- does not run them.
local function Tick()
	HUDini:UpdateVisibility()
	if not Drawn() then return end
	ns.Fire("TICK")
	if not body:IsShown() then return end
	HUDini:UpdateAssist()
	HUDini:UpdateUsable()
end

local hudTicker = ns.Ticker(0.15, Tick)

body:SetScript("OnUpdate", function(self, elapsed)
	if not self.fadeLeft then return end
	self.fadeLeft = self.fadeLeft - elapsed
	if self.fadeLeft <= 0 then
		self.fadeLeft = nil
		self:Hide()
		self:SetAlpha(1)
	else
		self:SetAlpha(self.fadeLeft / self.fadeTotal)
	end
end)

function HUDini:UpdateVisibility()
	if self:ShouldShow() then
		body.fadeLeft = nil
		body:SetAlpha(1)
		body:Show()
	elseif body:IsShown() and not body.fadeLeft then
		local total = HUDiniDB.fadeOutTime or 0
		if total > 0 then
			body.fadeLeft, body.fadeTotal = total, total
		else
			body:Hide()
		end
	end
	ns.Fire("SHOWN")
	hudTicker:Set(CanHide() or Drawn())
end
