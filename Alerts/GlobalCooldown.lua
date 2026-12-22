--[[--------------------------------------------------------------------------
	HUDini - Global cooldown

	Tells "on the global cooldown only" from "on its own cooldown".
----------------------------------------------------------------------------]]

local ADDON, ns = ...

local Plain = ns.Plain
local Alerts = ns.Alerts
local Known, OffCooldown = ns.KnownSpell, Alerts.OffCooldown

-- On the global cooldown only (TICK-0161). The game says isOnGCD is to
-- trust only inside SPELL_UPDATE_COOLDOWN (SpellSharedDocumentation.lua:30),
-- so that event notes it for each spell asked about here (HUD/Events.lua calls
-- ns.NoteGlobalCooldowns), and the note stands until the next one. A spell
-- not noted yet counts as on its own cooldown while isActive is true.
local gcdAsked = {} -- spell ID -> true, once ReadySoon asked about it
local gcdOnly = {}  -- spell ID -> true while the last event said "global only"

-- true when you can cast it now or right after the global cooldown: off
-- cooldown, or on the global cooldown only. false on its own cooldown, nil
-- when the game does not say.
local function ReadySoon(id)
	if not id then return nil end
	gcdAsked[id] = true
	local off = OffCooldown(id)
	if off ~= false then return off end
	return gcdOnly[id] == true
end
Alerts.ReadySoon = ReadySoon

-- fn() after the notes change: an alert that asks ReadySoon looks again.
local watchers = {}
function Alerts.OnCooldownNote(fn) watchers[#watchers + 1] = fn end

local function Noted()
	for _, fn in ipairs(watchers) do fn() end
end
-- The spells asked about from the first event on, so the first ask in a
-- global cooldown finds a note: each interrupt you know, and your racial.
local function SeedAsked()
	local value = ns.ClassValue("interrupt")
	for _, spell in ipairs(type(value) == "table" and value or { value }) do
		local id = Known(spell)
		if id then gcdAsked[id] = true end
	end
	local racial = ns.RacialAlert()
	local id = racial and Known(racial)
	if id then gcdAsked[id] = true end
end

local function CooldownInfo(id)
	local ok, info = pcall(C_Spell.GetSpellCooldown, id)
	if not ok or type(info) ~= "table" then return nil, nil end
	return Plain(info.isActive), Plain(info.isOnGCD)
end


-- A shared cooldown (Flame Shock starts Earth Shock's) can land a frame
-- after the event, with no event of its own. One frame later, a spell noted
-- "global only" that now reads as anything else loses its note. The look
-- only takes notes away: isOnGCD out of the event is never trusted to say
-- "ready".
local lateDue = false
local function LateLook()
	lateDue = false
	local changed = false
	for id in pairs(gcdOnly) do
		local active, gcd = CooldownInfo(id)
		if not (active == true and gcd == true) then
			gcdOnly[id] = nil
			changed = true
		end
	end
	if changed then
		Noted()
	end
end

-- HUD/Events.lua calls this inside SPELL_UPDATE_COOLDOWN, the one place isOnGCD
-- is to trust: note it for each spell ReadySoon asked about. Both fields
-- are plain (SpellCooldownInfo isActive and isOnGCD, NeverSecret in
-- SpellSharedDocumentation.lua:26, :30). Then the outline on a target's
-- cast looks again: Bars/ asks only when the cast starts, and your
-- interrupt can come off cooldown, or go on it, while the cast runs.
function ns.NoteGlobalCooldowns()
	SeedAsked()
	for id in pairs(gcdAsked) do
		local active, gcd = CooldownInfo(id)
		gcdOnly[id] = (active == true and gcd == true) or nil
	end
	Noted()
	if next(gcdOnly) and not lateDue then
		lateDue = true
		C_Timer.After(0, LateLook)
	end
end

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_ENTERING_WORLD")
events:SetScript("OnEvent", function(self, event)
	if event == "PLAYER_ENTERING_WORLD" then
		pcall(self.RegisterEvent, self, "SPELL_UPDATE_COOLDOWN")
		return
	end
	ns.NoteGlobalCooldowns()
end)
