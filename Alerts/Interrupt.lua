--[[--------------------------------------------------------------------------
	HUDini - Interrupt

	Your target casts something you can stop, and your interrupt is ready: a
	pulsing outline on its cast bar, and one sound for each cast.
----------------------------------------------------------------------------]]

local ADDON, ns = ...

local Plain = ns.Plain
local Alerts = ns.Alerts
local Known, OffCooldown, PlayAlertSound, ReadySoon = ns.KnownSpell, Alerts.OffCooldown, ns.PlayClassAlertSound, Alerts.ReadySoon
local Usable, UsableAnswer = Alerts.Usable, Alerts.UsableAnswer

-- The interrupt to use now: the class file's spell, or the first of its
-- list, that you know, is off cooldown (the global cooldown alone does not
-- count, so the outline does not go out after each spell you cast) and you
-- can cast now. nil if none.
local function ReadyInterrupt()
	local value = ns.ClassValue("interrupt")
	local list = type(value) == "table" and value or { value }
	for _, spell in ipairs(list) do
		local id = Known(spell)
		if id and ReadySoon(id) == true and Usable(id) then return spell end
	end
	return nil
end

ns.ReadyInterrupt = ReadyInterrupt

-- For chat: one spell, or a list as "Pummel, Shield Bash".
local function InterruptLabel(value)
	if type(value) ~= "table" then return ns.SpellLabel(value) end
	local names = {}
	for i, spell in ipairs(value) do names[i] = ns.SpellLabel(spell) end
	return #names > 0 and table.concat(names, ", ") or "none"
end

--------------------------------------------------------------------------------
-- 1. Interrupt: a pulsing outline around the target cast bar, which rides
--    on the target's power bar (TICK-0126)
--------------------------------------------------------------------------------

local KICK_COLOR   = ns.Theme.kick

local kickOutline

local function KickOutline(holder)
	if kickOutline then return kickOutline end

	-- The cast bar is see-through on the target's power bar (castAlpha,
	-- TICK-0126); the outline keeps its full strength. The holder hangs
	-- off the anchor, whose alpha never changes, so nothing else is lost.
	local f = Alerts.CreateOutline(holder)
	if f.SetIgnoreParentAlpha then f:SetIgnoreParentAlpha(true) end
	for _, edge in ipairs(f.edges) do edge:SetColorTexture(unpack(KICK_COLOR)) end

	local ag = f:CreateAnimationGroup()
	ag:SetLooping("BOUNCE")
	local fade = ag:CreateAnimation("Alpha")
	fade:SetFromAlpha(1.0)
	fade:SetToAlpha(0.3)
	fade:SetDuration(0.5)
	f.pulse = ag

	f:Hide()
	kickOutline = f
	return f
end

-- Stop the outline and hide it: the cast is gone, or test mode ended.
local function HideKickOutline()
	if not kickOutline then return end
	kickOutline.pulse:Stop()
	kickOutline:Hide()
end
Alerts.HideKickOutline = HideKickOutline

-- The target's cast while it runs: { ni = notInterruptible }, or nil. Kept
-- only to hand on again (ns.NoteGlobalCooldowns); never read.
local targetCast

-- True once the interrupt sound played for the target's cast (TICK-0234).
-- Only the cast's end or a new target clears it, so an outline that hides
-- and comes back in one cast (not enough energy or rage for a moment, the
-- wrong stance) plays nothing again.
local kickHeard = false

-- Called by Bars/ every time the target cast bar refreshes.
-- notInterruptible is secret, so it is never read, only handed to the edges.
function ns.OnTargetCast(notInterruptible, ended)
	if Alerts.samples then return end
	local db = HUDiniDB
	local outline = KickOutline(ns.casts.targetcast.holder)
	targetCast = not ended and { ni = notInterruptible } or nil
	if ended then kickHeard = false end

	if ended or not db.glowOnKickable or not ReadyInterrupt() then
		outline.pulse:Stop()
		outline:Hide()
		return
	end

	-- The plain half opens the gate. The secret half sets each edge's alpha.
	-- 255 and 0 are safe under either alpha scale.
	for _, edge in ipairs(outline.edges) do
		if not (edge.SetAlphaFromBoolean
			and pcall(edge.SetAlphaFromBoolean, edge, notInterruptible, 0, 255)) then
			edge:SetAlpha(1)
		end
	end
	outline:Show()
	if not outline.pulse:IsPlaying() then outline.pulse:Play() end
	-- The sound (TICK-0234): once per cast, the first time the outline shows
	-- for it. Not for a cast the game plainly says you cannot interrupt, and
	-- not for a target you plainly cannot attack (a friend who mounts). A
	-- secret answer cannot be read, so then it plays: for any cast your
	-- interrupt is ready for, a shielded one too (the edges stay clear for
	-- that one). It counts as heard only when it played, so a cast that
	-- becomes interruptible, or a sound turned on in the cast, plays then.
	if not kickHeard and Plain(notInterruptible) ~= true
		and Plain(UnitCanAttack("player", "target")) ~= false then
		kickHeard = PlayAlertSound("soundInterrupt") ~= nil
	end
end

-- A new target: its cast plays the sound again. Bars/ refreshes the cast
-- bar on the same event, maybe before this; then the sound comes at the
-- next refresh of the cast bar (a few times a second, HUD/Visibility.lua Tick).
local function NewKickTarget()
	kickHeard = false
end
Alerts.NewKickTarget = NewKickTarget
-- The outline on a target's cast looks again with the notes as they are.
-- A target cast bar hidden with no "ended" (target cleared, the bar off)
-- drops the cast here.
local function OutlineAgain()
	if not targetCast or not HUDiniDB or Alerts.samples then return end
	local cast = ns.casts and ns.casts.targetcast
	if not (HUDiniDB.showTargetCast and cast and cast.holder:IsShown()) then
		targetCast = nil
		HideKickOutline()
		return
	end
	ns.OnTargetCast(targetCast.ni)
end

-- Test mode's sample.
Alerts.OnSample(function(db, health, target)
	if db.glowOnKickable and db.showTargetCast and ns.casts and ns.casts.targetcast then
		local outline = KickOutline(ns.casts.targetcast.holder)
		for _, edge in ipairs(outline.edges) do edge:SetAlpha(1) end
		outline:Show()
		if not outline.pulse:IsPlaying() then outline.pulse:Play() end
	end
end)

-- locale: skip a debug report (/hud debug api), in English
Alerts.OnReport(function(out, Mark)
	local ready = ReadyInterrupt()
	out("  Interrupt spell ready                 " .. Mark(ready)
		.. "  (" .. (ready and ns.SpellLabel(ready)
			or InterruptLabel(ns.ClassValue("interrupt"))) .. ")")
	local value = ns.ClassValue("interrupt")
	local function Tell(v)
		if v == nil then return "|cffff9933cannot tell|r" end
		return Mark(v)
	end
	for _, spell in ipairs(type(value) == "table" and value or { value }) do
		local id = Known(spell)
		local cooldown, usable = "not asked", "not asked"
		if id then cooldown, usable = Tell(OffCooldown(id)), Tell(UsableAnswer(id)) end
		out("    " .. ns.SpellLabel(spell) .. ": known " .. Mark(id)
			.. ", off cooldown " .. cooldown .. ", usable now " .. usable)
	end
end)
-- locale: end

Alerts.OnCooldownNote(OutlineAgain)

ns.On("TARGET_CAST", function(...) ns.OnTargetCast(...) end)
