--[[--------------------------------------------------------------------------
	HUDini - Aura events
----------------------------------------------------------------------------]]

local ADDON, ns = ...

local Auras = ns.Auras
local AurasHidden, ClearNameIDs, LearnStackingBuffs, OnCast = ns.AurasHidden, Auras.ClearNameIDs, ns.LearnStackingBuffs, Auras.OnCast
local PetBuffs, PetOut, WatchFight = Auras.PetBuffs, Auras.PetOut, Auras.WatchFight

--------------------------------------------------------------------------------
-- Events
--------------------------------------------------------------------------------

-- The one UNIT_AURA handler (TICK-0065). Your auras feed the resource bar
-- (Bars/), the icon auras and the alerts; your target's feed only the
-- alerts.
-- Each runs on its own, so an error in one does not stop the others: it
-- goes to the error handler (BugSack, or the game's popup), as in Modules.lua.
local Call = ns.Call

-- In a fight, the Cooldown Manager reads your auras in its own UNIT_AURA
-- (ViewerSays), maybe after this one: check your buffs again a frame later,
-- once however many came.
local viewerDue = false
local function ViewerLater()
	if viewerDue then return end
	viewerDue = true
	C_Timer.After(0, function()
		viewerDue = false
		if HUDiniDB then Call(ns.UpdateBuffMissing) end
	end)
end

local function OnUnitAura(unit)
	if unit == "player" then
		Call(ns.UpdateResource)
		Call(ns.UpdateIconAuras)
		Call(LearnStackingBuffs)
		if ns.InCombat() or AurasHidden() then ViewerLater() end
	end
	ns.Fire("BUFFS_READ")
end

local petWasOut -- PetOut() at the last pet event (TICK-0192)
local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_ENTERING_WORLD")
events:SetScript("OnEvent", function(self, event, unit, info, spellID)
	if event == "UNIT_AURA" then
		OnUnitAura(unit)
		return
	end
	if event == "UNIT_SPELLCAST_SUCCEEDED" then
		if HUDiniDB then OnCast(spellID) end
		return
	end
	if event == "PLAYER_REGEN_DISABLED" then
		-- A short buff counts as missing only in a fight (D-033): check now.
		-- The lockdown starts just after this event, so check again a frame
		-- later. The end of a fight checks below.
		-- The icons' containers switch on then too (TICK-0159).
		Auras.fightEnded, Auras.fightHid = false, false
		-- The game refuses sound calls from here to the fight's end.
		Auras.soundsHeld = true
		if HUDiniDB then
			Call(ns.UpdateBuffMissing)
			-- After the check: a buff off now gets HUDini's own sound.
			WatchFight(true)
			C_Timer.After(0, function()
				Call(ns.UpdateBuffMissing)
				Call(ns.UpdateIconAuras)
			end)
		end
		return
	end
	if event == "UNIT_PET" or event == "UNIT_FLAGS" then
		-- TICK-0192: a pet comes, goes or dies, so a pet buff starts or
		-- stops counting. Only for a class with pet buffs, and only when
		-- the answer changed: UNIT_FLAGS comes often in a fight.
		local out = PetOut()
		if out ~= petWasOut then
			petWasOut = out
			if HUDiniDB and PetBuffs() then Call(ns.UpdateBuffMissing) end
		end
		return
	end
	if event == "UNIT_INVENTORY_CHANGED" or event == "PLAYER_EQUIPMENT_CHANGED" then
		-- A weapon buff put on, or a weapon changed (TICK-0198). Equipping
		-- fires both events, so the check runs twice: cheap, out of a fight.
		if HUDiniDB then Call(ns.UpdateBuffMissing) end
		return
	end
	if event == "SPELLS_CHANGED" then
		-- A new tracking spell joins the minimap's list: read it again.
		Auras.ForgetTracking()
		Auras.ForgetViewerNames()
		-- A new rank: a watch name's ID is asked again at the next sync out
		-- of a fight (a watch's IDs change only out of a fight).
		ClearNameIDs()
		return
	end
	if event == "PLAYER_ENTERING_WORLD" then
		pcall(self.RegisterUnitEvent, self, "UNIT_AURA", "player", "target")
		pcall(self.RegisterUnitEvent, self, "UNIT_SPELLCAST_SUCCEEDED", "player")
		pcall(self.RegisterEvent, self, "PLAYER_REGEN_ENABLED")
		pcall(self.RegisterEvent, self, "PLAYER_REGEN_DISABLED")
		pcall(self.RegisterEvent, self, "SPELLS_CHANGED")
		pcall(self.RegisterUnitEvent, self, "UNIT_INVENTORY_CHANGED", "player")
		pcall(self.RegisterEvent, self, "PLAYER_EQUIPMENT_CHANGED")
		pcall(self.RegisterUnitEvent, self, "UNIT_PET", "player") -- TICK-0192
		pcall(self.RegisterUnitEvent, self, "UNIT_FLAGS", "pet")
		petWasOut = PetOut()
		-- Fired after a restriction ends, so your auras read again (TICK-0125).
		-- Also fired before one starts; it is not enforced until the event
		-- is done, so those reads are plain too.
		pcall(self.RegisterEvent, self, "ADDON_RESTRICTION_STATE_CHANGED")
		Auras.ForgetTracking()
		Auras.ForgetViewerNames()
		-- The slot probe of TICK-0164 and TICK-0168 is gone.
		if HUDiniDB then HUDiniDB.slotProbe = nil end
	end
	if event == "PLAYER_REGEN_ENABLED" then
		-- The alerts look once while the game still holds its sounds: a buff
		-- in its last half second is the game's to sound, not HUDini's too.
		ns.Fire("BUFFS_MISSING")
		Auras.fightEnded = true
		WatchFight(false)
	end
	-- After a fight, a restriction or on login: a stacking buff still up is
	-- learned now, and your buffs read again.
	Call(LearnStackingBuffs)
	ns.UpdateIconAuras()
	-- A restriction that starts is enforced only after its event: check
	-- again a frame later, so the icons' containers switch on (TICK-0159).
	if event == "ADDON_RESTRICTION_STATE_CHANGED" then
		C_Timer.After(0, function() Call(ns.UpdateIconAuras) end)
	end
end)
