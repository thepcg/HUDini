--[[--------------------------------------------------------------------------
	HUDini - Cooldown ready
----------------------------------------------------------------------------]]

local ADDON, ns = ...

local Plain = ns.Plain
local IsSecret = ns.IsSecret
local Alerts = ns.Alerts
local Known, OffCooldown = ns.KnownSpell, Alerts.OffCooldown

--------------------------------------------------------------------------------
-- 9. Cooldown ready: a sound and a glow when a cooldown you watch ends
--------------------------------------------------------------------------------

-- Each spell has its own glow and its own sound, each on its own switch
-- (D-048, TICK-0203; ns.GetCooldownGlow and ns.GetCooldownSound,
-- Spells/). A spell is watched when either is on.
-- How long the icon glows: in a fight, until you cast the spell or the
-- fight ends, at most READY_HOLD_MAX; out of a fight, READY_GLOW_TIME. The
-- cast ends it by its own event (UNIT_SPELLCAST_SUCCEEDED, a plain spell
-- ID) or by the cooldown's start (CooldownStarted); the cap covers a cast
-- that both read secret, so a "ready" glow never stays long on a spell
-- that cools down. The glow wakes the HUD
-- (ShouldShow) only for READY_GLOW_TIME, so a ready spell you keep for
-- later never holds an idle HUD awake. A spell already ready when a fight
-- starts does not glow: no event says so, and at the pull the game may
-- hide its cooldown.
local READY_GLOW_TIME = 5
local READY_HOLD_MAX  = 60

local watchIDs   = {} -- spell ID the game uses now -> name, for each spell you turned on and know
local baseIDs    = {} -- that ID -> the ID you know, when an override replaces it
local onCooldown = {} -- spell ID -> GetTime() when an event saw its cooldown start
local lateStart  = {} -- spell ID -> true when only the look one frame later saw that start
local readyLit   = {} -- spell ID -> GetTime() when its glow went on
local litHeld    = {} -- spell ID -> true when it went on in a fight: it holds until a cast or the fight's end
local litBase    = {} -- spell ID -> the base ID lit with it, while it glows

-- No watched cooldown is this short. A start that only the look one frame
-- later saw read isOnGCD outside its event (SpellSharedDocumentation.lua:30);
-- if that "cooldown" ends sooner, it was a global cooldown read as the
-- spell's own, and it ends with no sound. A start seen in the event is
-- real, so a reset soon after it (Cold Snap) still rings.
local MIN_COOLDOWN = 3

-- The ID the game uses now for a spell you know: its override (a talent or
-- form can replace one spell with another, C_Spell.GetOverrideSpell, which
-- returns the ID itself when there is none) or the spell itself.
local function EffectiveID(id)
	local get = C_Spell.GetOverrideSpell
	if not get then return id end
	local ok, over = pcall(get, id)
	over = ok and Plain(over) or nil
	if type(over) == "number" and over > 0 then return over end
	return id
end

-- The plain charge info of a spell with two or more charges, or nil. Its
-- isActive is true while a charge is coming back (NeverSecret,
-- SpellSharedDocumentation.lua:6-15).
local function ChargeInfo(id)
	if not C_Spell.GetSpellCharges then return nil end
	local ok, info = pcall(C_Spell.GetSpellCharges, id)
	if not ok or type(info) ~= "table" then return nil end
	local max = Plain(info.maxCharges)
	if type(max) ~= "number" or max < 2 then return nil end
	return info
end

-- True while a school lockout holds the spell. An interrupted cast locks
-- every spell of its school, and the game shows that as a cooldown on each.
-- Its own info says so plainly (SpellLossOfControlInfo.isActive,
-- NeverSecret, SpellSharedDocumentation.lua). A secret answer is unknown:
-- treated as locked, so it is never a start.
local function LockedOut(id)
	local get = C_Spell.GetSpellLossOfControlCooldownInfo
	if not get then return false end
	local ok, info = pcall(get, id)
	if not ok or type(info) ~= "table" then return false end
	local active = info.isActive
	if IsSecret(active) then return true end
	return active == true
end

-- Only in SPELL_UPDATE_COOLDOWN or SPELL_UPDATE_CHARGES (and its look one
-- frame later): true when the spell's own cooldown runs. The global
-- cooldown alone is false, and so are a school lockout and a secret or
-- missing answer: unknown is never "on cooldown".
local function CooldownStarted(id)
	if LockedOut(id) then return false end
	local charges = ChargeInfo(id)
	if charges then return Plain(charges.isActive) == true end
	local ok, info = pcall(C_Spell.GetSpellCooldown, id)
	if not ok or type(info) ~= "table" then return false end
	if Plain(info.isActive) ~= true then return false end
	local gcd = info.isOnGCD
	if IsSecret(gcd) then return false end
	-- DK's probe log: with isActive true, isOnGCD is always true or false;
	-- nil came only with isActive false.
	return gcd == false
end

-- Safe at any time: true when the game plainly says the spell is ready
-- again (isActive false). A spell with charges is ready when every charge
-- is back. A secret or missing answer is not ready.
local function ReadyAgain(id)
	local charges = ChargeInfo(id)
	if charges then return Plain(charges.isActive) == false end
	return OffCooldown(id) == true
end

-- Only in the event: true when the spell's own cooldown is over and only
-- the global cooldown is left on it (isOnGCD true). DK's probe log
-- (TICK-0156) shows this when a cooldown ends during other casts; the
-- ticker would see it only after the global cooldown.
local function OnlyGCDLeft(id)
	if ChargeInfo(id) then return false end
	local ok, info = pcall(C_Spell.GetSpellCooldown, id)
	if not ok or type(info) ~= "table" then return false end
	return Plain(info.isActive) == true and Plain(info.isOnGCD) == true
end

-- The same reads for the timer bars (Timers/TimerBars.lua, TICK-0158), so both
-- parts agree on when a cooldown starts and ends.
ns.CooldownReads = {
	EffectiveID     = EffectiveID,
	ChargeInfo      = ChargeInfo,
	CooldownStarted = CooldownStarted,
	ReadyAgain      = ReadyAgain,
	OnlyGCDLeft     = OnlyGCDLeft,
}

-- True when a HUD icon shows the spell (its ID now, or the base ID).
local function OnHUD(id)
	local hud = ns.HUDini
	local spells = hud and hud.spells
	if type(spells) ~= "table" then return false end
	local base = litBase[id]
	for _, e in ipairs(spells) do
		if e.spellID == id or (base and e.spellID == base) then return true end
	end
	return false
end

-- True while a ready glow in its first READY_GLOW_TIME is on a HUD icon:
-- ShouldShow (HUD/Visibility.lua) wakes the HUD. A watched spell with no icon only
-- rings: there is no glow to see.
function ns.ReadyGlowLit()
	local now = GetTime()
	for id, since in pairs(readyLit) do
		if now - since < READY_GLOW_TIME and OnHUD(id) then return true end
	end
	return false
end

-- One source per spell, so two spells ready at once both glow. The base ID
-- glows too, for an icon that shows the spell by the ID you know.
local function Glow(id, base, on)
	if not (ns.HUDini and ns.HUDini.SetAlertGlow) then return end
	ns.HUDini:SetAlertGlow("cooldown:" .. id, on and id or nil)
	if base then ns.HUDini:SetAlertGlow("cooldown_base:" .. id, on and base or nil) end
end

local function Unlight(id)
	if not readyLit[id] then return end
	readyLit[id], litHeld[id] = nil, nil
	local base = litBase[id]
	litBase[id] = nil
	Glow(id, base, false)
end

local function Ready(id)
	local since, late = onCooldown[id], lateStart[id]
	onCooldown[id], lateStart[id] = nil, nil
	if late and since and GetTime() - since < MIN_COOLDOWN then return end
	local name = watchIDs[id]
	local sound = ns.GetCooldownSoundValue(name)
	if sound then ns.PlaySoundChoice(sound, ns.READY_SOUND_DEFAULT) end
	if not ns.GetCooldownGlow(name) then return end
	-- readyLit first: SetAlertGlow asks ShouldShow at once.
	readyLit[id] = GetTime()
	litHeld[id] = InCombatLockdown() and true or nil
	litBase[id] = baseIDs[id]
	Glow(id, litBase[id], true)
end

-- The fight ended: every glow it held goes out.
local function UnlightHeld()
	for id in pairs(litHeld) do Unlight(id) end
end

-- You cast a spell (its ID plain): its glow, by either ID, goes out.
local function UnlightCast(spellID)
	spellID = Plain(spellID)
	if type(spellID) ~= "number" then return end
	for id in pairs(readyLit) do
		if id == spellID or litBase[id] == spellID then Unlight(id) end
	end
end

local readyTicker
local function SetReadyTicker()
	readyTicker:Set(next(onCooldown) ~= nil or next(readyLit) ~= nil)
end

-- The ticker never marks a spell "on cooldown": it only finds the end, and
-- puts out a glow when its time is up.
readyTicker = ns.Ticker(0.5, function()
	for id in pairs(onCooldown) do
		if ReadyAgain(id) then Ready(id) end
	end
	local now = GetTime()
	for id, since in pairs(readyLit) do
		if now - since >= (litHeld[id] and READY_HOLD_MAX or READY_GLOW_TIME) then Unlight(id) end
	end
	SetReadyTicker()
end)

-- The event reads every watched spell, not only the event's spell ID: a
-- cast can start the cooldown of another rank, and the ID may be secret.
-- SPELL_UPDATE_CHARGES says nothing about isOnGCD, so it reads only the
-- spells with charges.
-- late: the look one frame later, outside the event, where isOnGCD can be
-- wrong. It only finds starts, and puts out no glow: a misread start there
-- must not end a glow you can see. Its only end is the safe ReadyAgain.
local function OnCooldownEvent(event, late)
	local chargesOnly = event == "SPELL_UPDATE_CHARGES"
	for id in pairs(watchIDs) do
		if not chargesOnly or ChargeInfo(id) then
			if not onCooldown[id] then
				if CooldownStarted(id) then
					onCooldown[id] = GetTime()
					if late then
						lateStart[id] = true
					else
						-- Cast again while it glowed: the glow has done its job.
						Unlight(id)
					end
				end
			elseif ReadyAgain(id) or (not late and OnlyGCDLeft(id)) then
				Ready(id)
			end
		end
	end
	SetReadyTicker()
end

-- Rebuild the watch from your choices: a spell you turned off, or no longer
-- know, drops out with its glow. A spell whose ID changed (a new override)
-- keeps its "on cooldown", so its end still rings.
function ns.RefreshReadyAlerts()
	local was, wasLate = {}, {}
	for id, since in pairs(onCooldown) do
		if watchIDs[id] then
			was[watchIDs[id]] = since
			wasLate[watchIDs[id]] = lateStart[id]
		end
	end
	wipe(watchIDs)
	wipe(baseIDs)
	wipe(onCooldown)
	wipe(lateStart)
	if HUDiniDB and ns.ClassToken() then
		-- Your saved choices, and the class file's spells that start on
		-- (D-047): a spell is watched when its glow or its sound is on
		-- (ns.GetReadyAlert). One you do not know yet makes no sound;
		-- SPELLS_CHANGED looks again when you learn it.
		local names, mine = {}, ns.ClassDB()
		for _, key in ipairs({ "readyGlow", "readySounds" }) do
			if type(mine[key]) == "table" then
				for name in pairs(mine[key]) do names[name] = true end
			end
		end
		local starts = ns.ClassDefault("readyAlertOn")
		if type(starts) == "table" then
			for _, name in ipairs(starts) do
				if type(name) == "string" then names[name] = true end
			end
		end
		for name in pairs(names) do
			local known = ns.GetReadyAlert(name) and Known(name)
			if known then
				local id = EffectiveID(known)
				watchIDs[id] = name
				if id ~= known then baseIDs[id] = known end
				onCooldown[id] = was[name]
				lateStart[id] = wasLate[name]
			end
		end
	end
	for id in pairs(readyLit) do
		if not (watchIDs[id] and ns.GetCooldownGlow(watchIDs[id])) then Unlight(id) end
	end
	SetReadyTicker()
end

-- True when a watched spell's override changed with no SPELLS_CHANGED (a
-- form or a proc can swap it): the watch reads stale IDs until rebuilt.
local function OverrideMoved()
	for id in pairs(watchIDs) do
		if EffectiveID(baseIDs[id] or id) ~= id then return true end
	end
	return false
end

-- A shared cooldown (Earth Shock starts Flame Shock's) fires no event of
-- its own and can land after the event: look at every watched spell again
-- on the next frame, for starts only (OnCooldownEvent, late).
local recheckDue = false
local function Recheck()
	recheckDue = false
	OnCooldownEvent("SPELL_UPDATE_COOLDOWN", true)
end

local readyEvents = CreateFrame("Frame")
pcall(readyEvents.RegisterEvent, readyEvents, "PLAYER_ENTERING_WORLD")
pcall(readyEvents.RegisterEvent, readyEvents, "SPELLS_CHANGED")
pcall(readyEvents.RegisterEvent, readyEvents, "SPELL_UPDATE_COOLDOWN")
pcall(readyEvents.RegisterEvent, readyEvents, "SPELL_UPDATE_CHARGES")
pcall(readyEvents.RegisterEvent, readyEvents, "PLAYER_REGEN_ENABLED")
pcall(readyEvents.RegisterUnitEvent, readyEvents, "UNIT_SPELLCAST_SUCCEEDED", "player")
readyEvents:SetScript("OnEvent", function(_, event, _, _, spellID)
	if event == "PLAYER_ENTERING_WORLD" or event == "SPELLS_CHANGED" then
		ns.RefreshReadyAlerts()
		return
	end
	if event == "PLAYER_REGEN_ENABLED" then
		UnlightHeld()
		SetReadyTicker()
		return
	end
	if event == "UNIT_SPELLCAST_SUCCEEDED" then
		UnlightCast(spellID)
		SetReadyTicker()
		return
	end
	if OverrideMoved() then ns.RefreshReadyAlerts() end
	OnCooldownEvent(event)
	if event == "SPELL_UPDATE_COOLDOWN" and next(watchIDs) and not recheckDue then
		recheckDue = true
		C_Timer.After(0, Recheck)
	end
end)

-- locale: skip a debug report (/hud debug api), in English
Alerts.OnReport(function(out, Mark)
	local watched = {}
	for id, name in pairs(watchIDs) do
		watched[#watched + 1] = name .. (onCooldown[id] and " (on cooldown)" or "")
			.. (readyLit[id] and " (glowing)" or "")
	end
	table.sort(watched)
	out("  Cooldown ready alerts                 " .. (#watched > 0 and table.concat(watched, ", ") or "none"))
end)
-- locale: end

-- A cooldown you watch just ended and a HUD icon shows it: show for the few
-- seconds that icon glows (TICK-0157).
ns.On("WHY_SHOW", function() return ns.ReadyGlowLit() and ns.Text("why.cooldownReady") end)

ns.On("CHOICE", function(what)
	if what == "cooldown" then ns.RefreshReadyAlerts() end -- locale: skip a choice
end)
