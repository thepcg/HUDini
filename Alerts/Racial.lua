--[[--------------------------------------------------------------------------
	HUDini - Racial
----------------------------------------------------------------------------]]

local ADDON, ns = ...

local Plain = ns.Plain
local Alerts = ns.Alerts
local AuraAt, Known, Readable, ReadySoon = Alerts.AuraAt, ns.KnownSpell, Alerts.Readable, Alerts.ReadySoon
local Usable = Alerts.Usable

--------------------------------------------------------------------------------
-- 8. Racial ability: its icon glows while it can help
--------------------------------------------------------------------------------

-- Ready to cast: off cooldown, or on the global cooldown only (ReadySoon),
-- so the glow does not blink off after each spell you cast. false when the
-- game does not say.
local function RacialReady(id)
	return ReadySoon(id) == true and Usable(id)
end

-- True when a debuff of one of these types is on you and the game shows
-- its type. A hidden aura, or a hidden type, is skipped: it lights nothing.
local function DebuffOfType(types)
	for i = 1, 40 do
		local ok, aura = AuraAt("player", i, "HARMFUL")
		if not ok or aura == nil then return false end
		if Readable(aura) then
			local dispelType = Plain(aura.dispelName)
			if dispelType and types[dispelType] then return true end
		end
	end
	return false
end

-- The spell ID to glow, or nil.
local function RacialToGlow()
	local db = HUDiniDB
	if not (db and db.warnRacial) then return nil end
	local spell, types = ns.RacialAlert()
	local id = spell and Known(spell)
	if not id then return nil end
	if not (RacialReady(id) and DebuffOfType(types)) then return nil end
	return id
end

-- HUD/IconState.lua draws it with the proc glow on the icon with that spell.
local function UpdateRacialGlow()
	if ns.HUDini and ns.HUDini.SetAlertGlow then
		ns.HUDini:SetAlertGlow("racial", RacialToGlow())
	end
end
ns.UpdateRacialGlow = function()
	if not HUDiniDB or Alerts.samples then return end
	UpdateRacialGlow()
end


Alerts.OnUpdate(UpdateRacialGlow)

Alerts.OnCooldownNote(ns.UpdateRacialGlow)

-- Your racial comes off cooldown, or goes on it, with the debuff still on
-- you. SPELL_UPDATE_COOLDOWN comes through the note above.
local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_ENTERING_WORLD")
events:SetScript("OnEvent", function(self, event)
	if event == "PLAYER_ENTERING_WORLD" then
		pcall(self.RegisterEvent, self, "ACTIONBAR_UPDATE_COOLDOWN")
		pcall(self.RegisterEvent, self, "SPELL_UPDATE_CHARGES")
		return
	end
	ns.UpdateRacialGlow()
end)

-- Your race's ability can help now: show, so its lit icon is seen (TICK-0099).
ns.On("WHY_SHOW", function() return ns.HUDini.alertGlow.racial and ns.Text("why.racial") end)
