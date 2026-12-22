--[[--------------------------------------------------------------------------
	HUDini - Cast bars

	Yours and your target's. We never test whether a cast is running. We try
	to start the timer inside a pcall. If the call takes, there is a cast. If
	it throws, there is not. That is a plain true or false, safe to branch on.
----------------------------------------------------------------------------]]

local ADDON, ns = ...

local Text = ns.Text
local HUDini = ns.HUDini
local Plain = ns.Plain
local IsSecret = ns.IsSecret
local bars = ns.HUDini.bars
local Bars = ns.Bars
local Color, DisplayPower, SetNumbers, StyleBar = ns.BarColor, ns.DisplayPower, Bars.SetNumbers, ns.StyleBar

--------------------------------------------------------------------------------
-- Cast bars
--
-- A cast bar set is a holder frame plus one or two StatusBars. The target set
-- uses two: a grey one underneath and a yellow one on top. The interruptible
-- flag is a secret boolean, so we cannot pick a colour with an "if". Instead
-- SetAlphaFromBoolean fades one in and the other out, inside the game.
--------------------------------------------------------------------------------

local casts = {}
ns.casts = casts

-- Both hang off the anchor, which never hides, not off the body. Yours
-- shows for every cast, also out of a fight while hide when idle has the
-- grid and your other bars hidden, and a fade of the body does not fade
-- it (TICK-0283). LayoutBars puts it on your power bar, which keeps its
-- place while the body is hidden. Whether a cast brings the grid back is
-- HUDini:ShouldShow's call, and a cast is not one of its reasons.
local function CreateCastSet(key, unit, twoTone, reverse)
	local holder = CreateFrame("Frame", "HUDiniCast_" .. key, HUDini)

	local base = StyleBar(CreateFrame("StatusBar", nil, holder),
		twoTone and "shielded" or "playercast", reverse, key)
	base:SetAllPoints(holder)

	local backdrop = holder:CreateTexture(nil, "BACKGROUND")
	backdrop:SetPoint("TOPLEFT", -1, 1)
	backdrop:SetPoint("BOTTOMRIGHT", 1, -1)
	backdrop:SetColorTexture(unpack(ns.Theme.barBack))

	local set = {
		key      = key,
		unit     = unit,
		holder   = holder,
		base     = base,
		backdrop = backdrop,
	}

	if twoTone then
		set.hot = StyleBar(CreateFrame("StatusBar", nil, holder), "interrupt", reverse, key)
		set.hot:SetAllPoints(holder)
		set.hot:SetFrameLevel(base:GetFrameLevel() + 1)
	end

	holder:Hide()
	casts[key] = set
	return set
end

local function CastShown(key)
	local set = casts[key]
	return set ~= nil and set.holder:IsShown()
end

-- Your power number, unless your cast bar covers it: the two texts would
-- clash at the bar's middle (TICK-0102).
local function UpdatePowerNumbers()
	local bar = bars.power
	if not (bar and bar.numbers) then return end
	SetNumbers(bar.numbers, "player", DisplayPower(), HUDiniDB.showPower and not CastShown("playercast"))
end
Bars.UpdatePowerNumbers = UpdatePowerNumbers

-- The target's power number, the same way on its power bar (TICK-0126):
-- only while the bar has a fill (powerShown, ns.UpdateTargetPower), not
-- under the target's cast, and not with Dead, Ghost or Offline on its
-- health bar (TICK-0106). Never with no target: the number's layer hangs
-- off the HUD, not the bar, so a hidden bar does not hide it (TICK-0132).
local function UpdateTargetPowerNumbers()
	local bar = bars.targetpower
	if not (bar and bar.numbers) then return end
	local health = bars.targethealth
	local show = bar.powerShown and UnitExists("target") and not CastShown("targetcast")
		and not (health and health.stateShown)
	SetNumbers(bar.numbers, "target", bar.ptype, show and true or false)
end
Bars.UpdateTargetPowerNumbers = UpdateTargetPowerNumbers

-- The words of a cast bar (TICK-0122), on the text layer of the power bar
-- it rides on: yours, or the target's (TICK-0126).
local WORDS_BAR = { playercast = "power", targetcast = "targetpower" }

local function CastWords(set)
	local p = bars[WORDS_BAR[set.key]]
	if p and p.castName then return p end
end

-- mode "cast": the name and the time left. "flash": Failed or
-- Interrupted, alone. nil: no words.
local function ShowCastWords(set, mode)
	local p = CastWords(set)
	if not p then return end
	p.castName:SetShown(mode == "cast")
	p.castTime:SetShown(mode == "cast")
	p.castDark:SetShown(mode == "cast")
	p.castWord:SetShown(mode == "flash")
end

local function CastAlpha()
	return HUDiniDB and HUDiniDB.castAlpha or 1
end

-- Put the bar's own look back after Failed or Interrupted: its colour, its
-- see-through, and a word at full strength for the next time.
local function EndFlash(set)
	if not set.flash then return end
	set.flash = nil
	local base = set.base
	base.stateShown = nil
	ns.PaintBar(base, Color(base.colorKey))
	set.holder:SetAlpha(CastAlpha())
	local p = CastWords(set)
	if p then p.castWord:SetAlpha(1) end
end

local function SetCastShown(set, shown)
	if not shown then
		EndFlash(set)
		ShowCastWords(set, nil)
		set.duration = nil
	end
	set.holder:SetShown(shown)
	if set.key == "playercast" then
		UpdatePowerNumbers()
	else
		UpdateTargetPowerNumbers()
	end
end
Bars.SetCastShown = SetCastShown

-- How a timer bar moves: jump straight to each new value, and fill up for a
-- cast but drain for a channel, the way Blizzard's cast bar does.
local INTERP    = (Enum.StatusBarInterpolation and Enum.StatusBarInterpolation.Immediate) or 0
local DIR_CAST  = (Enum.StatusBarTimerDirection and Enum.StatusBarTimerDirection.ElapsedTime) or 0
local DIR_CHAN  = (Enum.StatusBarTimerDirection and Enum.StatusBarTimerDirection.RemainingTime) or 1

-- Try to drive the bar from a DurationObject. A pcall result is a plain
-- boolean, which is the only safe thing to branch on here.
local function TryTimer(set, duration, direction)
	if not set.base.SetTimerDuration then return false end
	if not pcall(set.base.SetTimerDuration, set.base, duration, INTERP, direction) then
		return false
	end
	if set.hot then
		pcall(set.hot.SetTimerDuration, set.hot, duration, INTERP, direction)
	end
	return true
end

--------------------------------------------------------------------------------
-- The time left on your cast bar (TICK-0122)
--
-- The game's duration object gives the seconds left. In a fight they can
-- be secret: a secret number is never compared or joined, only handed to
-- SetFormattedText, which formats it inside the game (the way Shadowed
-- Unit Frames shows it on 12.x; read for facts only, D-021). HUDini picks
-- the short form ("12" from 10 s up) only when the game says the cast is
-- not secret and the number itself is plain.
--------------------------------------------------------------------------------

local function SecondsLeft(duration) return duration:GetRemainingDuration() end

local TENTHS = "%.1f" -- one decimal: "1.4"
local WHOLE  = "%d"   -- whole seconds: "12"

-- True only when the game says this unit's casting is not secret now. No
-- answer, an error or a secret answer count as secret. A client without
-- the question leaves it to the number itself (ns.IsSecret).
local function PlainCasting(unit)
	local secrets = _G.C_Secrets
	local ask = secrets and secrets.ShouldUnitSpellCastingBeSecret
	if type(ask) ~= "function" then return true end
	local ok, secret = pcall(ask, unit)
	return ok and not IsSecret(secret) and secret == false
end

local function ShowTimeLeft(set)
	local p = CastWords(set)
	local duration = set.duration
	if not (p and duration) then return end
	local fs = p.castTime
	local ok, left = pcall(SecondsLeft, duration)
	if not ok then
		fs:SetText("")
	elseif not IsSecret(left) and type(left) ~= "number" then
		fs:SetText("")
	elseif set.plainTime and not IsSecret(left) then
		-- One decimal under 10 s, whole seconds from 10 s up. 9.95 and up
		-- would round to "10.0", so it shows "10" for that moment.
		if left < 9.95 then
			fs:SetFormattedText(TENTHS, math.max(left, 0))
		else
			fs:SetFormattedText(WHOLE, math.max(math.floor(left), 10))
		end
	elseif not pcall(fs.SetFormattedText, fs, TENTHS, left) then
		fs:SetText("")
	end
end

--------------------------------------------------------------------------------
-- Failed and Interrupted (TICK-0122)
--
-- When your cast does not finish, the bar fills, goes red and says Failed
-- or Interrupted at its middle for 1 second, then fades out over half a
-- second. A new cast ends it at once (RefreshCast).
--------------------------------------------------------------------------------

local FLASH_HOLD, FLASH_FADE = 1, 0.5
local FLASH_RED = { 1, 0, 0 }

-- The game's own word, or ours when the client has none.
local function GameWord(global, key)
	local word = Plain(_G[global])
	if type(word) == "string" and word ~= "" then return word end
	return Text(key)
end

local FLASH_WORD = {
	UNIT_SPELLCAST_FAILED      = function() return GameWord("FAILED", "bars.cast.failed") end, -- locale: skip a game global
	UNIT_SPELLCAST_INTERRUPTED = function() return GameWord("INTERRUPTED", "bars.cast.interrupted") end, -- locale: skip a game global
}
Bars.FLASH_WORD = FLASH_WORD

local function StartFlash(set, word)
	local p = CastWords(set)
	if not p then return false end
	set.flash = GetTime()
	set.duration = nil
	local base = set.base
	-- The game's timer drives the fill until it is told otherwise.
	if base.ClearTimerDuration then pcall(base.ClearTimerDuration, base) end
	base:SetMinMaxValues(0, 1)
	base:SetValue(1)
	-- stateShown keeps the red through a texture swap (ns.ApplyTexture).
	base.stateShown = true
	ns.PaintBar(base, FLASH_RED)
	p.castWord:SetText(word)
	p.castWord:SetAlpha(1)
	ShowCastWords(set, "flash")
	return true
end

-- The game has a cast for this unit right now.
local function StillCasting(unit)
	return UnitCastingDuration ~= nil and UnitCastingDuration(unit) ~= nil
end

-- The event's cast is the one on the bar. Plain IDs are compared. A
-- secret ID cannot be: then the bar's cast is the one that ended only if
-- the game has no cast left.
local function SameCast(set, castID)
	local mine = set.castID
	if not IsSecret(mine) and not IsSecret(castID) and mine ~= nil and castID ~= nil then
		return mine == castID
	end
	return not StillCasting(set.unit)
end

-- UNIT_SPELLCAST_FAILED or _INTERRUPTED for your cast bar. True when it
-- starts the flash. Not every one is the bar's cast: a spell you try while
-- another casts fails too, and so does one with no cast at all (on
-- cooldown, out of range). A channel has no cast ID, and only Interrupted
-- ends one.
local function CastNotFinished(set, event, castID)
	if not (set.duration and set.holder:IsShown()) then return false end
	if set.channel then
		if event ~= "UNIT_SPELLCAST_INTERRUPTED" then return false end
	elseif not SameCast(set, castID) then
		return false
	end
	return StartFlash(set, FLASH_WORD[event]())
end
Bars.CastNotFinished = CastNotFinished

-- UNIT_SPELLCAST_CHANNEL_STOP for your cast bar. Its interruptedBy is set
-- when the channel was cut short: the game's own bar reads Interrupted
-- from it, not from UNIT_SPELLCAST_INTERRUPTED. A secret one counts as
-- set; it is never compared.
local function ChannelCut(set, interruptedBy)
	if not (set.channel and set.duration and set.holder:IsShown()) then return false end
	if not IsSecret(interruptedBy) and interruptedBy == nil then return false end
	return StartFlash(set, FLASH_WORD.UNIT_SPELLCAST_INTERRUPTED())
end
Bars.ChannelCut = ChannelCut

-- Every frame while your cast bar shows: the time left, or the flash's
-- hold and fade. GetTime is plain.
local function CastTick(set)
	if set.flash then
		local t = GetTime() - set.flash
		if t >= FLASH_HOLD + FLASH_FADE then
			SetCastShown(set, false)
			return
		end
		local a = t <= FLASH_HOLD and 1 or 1 - (t - FLASH_HOLD) / FLASH_FADE
		set.holder:SetAlpha(CastAlpha() * a)
		local p = CastWords(set)
		if p then p.castWord:SetAlpha(a) end
	elseif set.duration then
		ShowTimeLeft(set)
	end
end

local function RefreshCast(set)
	local unit = set.unit
	local casting, channelling = false, false
	local duration

	if UnitCastingDuration then
		duration = UnitCastingDuration(unit)
		casting = TryTimer(set, duration, DIR_CAST)
	end

	if not casting and UnitChannelDuration then
		duration = UnitChannelDuration(unit)
		channelling = TryTimer(set, duration, DIR_CHAN)
	end

	if not (casting or channelling) then
		-- Failed or Interrupted stays for its time: the stop event that
		-- comes after it ends nothing. A stop before it ends the cast, and
		-- the word comes too late, as on the game's own bar.
		if set.flash then return end
		SetCastShown(set, false)
		if set.key == "targetcast" then ns.Fire("TARGET_CAST", nil, true) end
		return
	end

	-- A new cast ends Failed or Interrupted at once.
	EndFlash(set)

	-- One call each. Calling twice could straddle the end of the cast.
	local name, notInterruptible, castID
	if casting then
		local n, _, _, _, _, _, id, ni = UnitCastingInfo(unit)
		name, castID, notInterruptible = n, id, ni
	else
		local n, _, _, _, _, _, ni = UnitChannelInfo(unit)
		name, notInterruptible = n, ni
	end

	-- The cast bar's words: the name goes to the game as it is, secret
	-- or not, never joined or compared.
	local words = CastWords(set)
	if words then
		if not pcall(words.castName.SetText, words.castName, name) then
			words.castName:SetText("")
		end
		set.duration, set.channel, set.castID = duration, channelling, castID
		set.plainTime = PlainCasting(unit)
		ShowTimeLeft(set)
		ShowCastWords(set, "cast")
	end

	-- Yellow when you can interrupt, grey when you cannot. 255 and 0 are safe
	-- under either alpha scale: 255 clamps to fully on, 0 is fully off.
	if set.hot and set.hot.SetAlphaFromBoolean then
		pcall(set.hot.SetAlphaFromBoolean, set.hot, notInterruptible, 0, 255)
		pcall(set.base.SetAlphaFromBoolean, set.base, notInterruptible, 255, 0)
	end

	if set.key == "targetcast" then ns.Fire("TARGET_CAST", notInterruptible) end

	SetCastShown(set, true)
end
Bars.RefreshCast = RefreshCast

-- Your own cast bar rides on the power bar (LayoutBars), so it shows only
-- while both are on. With the power bar off it would have no place of its
-- own, and Blizzard's cast bar comes back instead (Blizzard/Frames.lua BLIZZ_FRAMES).
local function PlayerCastWanted()
	local db = HUDiniDB
	return db.showPlayerCast and db.showPower
end
Bars.PlayerCastWanted = PlayerCastWanted

-- The target's power bar draws its fill only with the target's health bar
-- on, as before it had a bar of its own (TICK-0126).
local function TargetPowerWanted()
	local db = HUDiniDB
	return (db.showTargetHealth and db.showTargetPower) and true or false
end
Bars.TargetPowerWanted = TargetPowerWanted

-- Its slot stays for the target's cast too: with Target power off, the
-- slot keeps its place and shows only while the target casts, so the
-- interrupt alert has its bar, and the stack never jumps.
local function TargetPowerSlot()
	return (TargetPowerWanted() or HUDiniDB.showTargetCast) and true or false
end
Bars.TargetPowerSlot = TargetPowerSlot


--------------------------------------------------------------------------------
-- Build the cast bar sets once
--------------------------------------------------------------------------------

CreateCastSet("playercast", "player", false, false) -- plain, fills left to right
casts.playercast.holder:SetScript("OnUpdate", function() CastTick(casts.playercast) end)
CreateCastSet("targetcast", "target", true,  true)  -- two tone, fills right to left
-- The target's time left too (TICK-0126). It never flashes: only your own
-- cast events start Failed or Interrupted.
casts.targetcast.holder:SetScript("OnUpdate", function() CastTick(casts.targetcast) end)
