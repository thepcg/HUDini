--[[--------------------------------------------------------------------------
	HUDini - Buff missing sound

	The sound for a buff that is off in a fight, its repeat, and which red
	icons share it.
----------------------------------------------------------------------------]]

local ADDON, ns = ...

local Alerts = ns.Alerts

-- Which red icon is on in a fight now. The sound plays once when the first
-- turns on, and again only after both went off. An icon turns on only for
-- "surely off" (an unreadable aura counts as on), so a secret read is
-- silent. A buff missing before the fight sounds when the fight starts (the
-- alerts look again then); one that ends in the fight sounds when its icon
-- turns on, which needs a sign the game gives (TICK-0164 slot hooks).
-- A buff that leaves you in a fight while the game plays its own sound for
-- it (ns.GameSounds, Auras/, TICK-0168) gets none from HUDini: one
-- sound, not two.
local missingOn = { keepUp = false, shield = false, ownBuff = false, tankBuff = false }
local missingSounded = false
-- The shield (TICK-0260) sounds on its own: a shield you never cast stays
-- off all fight, and must not mute a buff that ends later. The two never
-- sound in the same moment (GetTime() is one value for a whole frame).
local shieldSounded = false
local lastPlay = { buffs = nil, shield = nil }

-- The buff missing repeat (TICK-0234): saved per class as keepUpRepeat,
-- off at the start. While a red icon shows in a fight and the buff missing
-- sound is on, the sound plays again, REPEAT_QUIET seconds after the last
-- play ended (DK, TICK-0249), the first time after the first sound. It
-- stops when the last red icon goes: the buff is back (read, or cast:
-- Auras/Casts.lua OnCast), the fight ended, or the alert is off.
-- In a form whose buffs make no sound (TICK-0197) MissingSound counts the
-- alert as off, so the repeat stops there too.
-- In a fight the game can play the first sound itself (ns.GameSounds): the
-- repeat is HUDini's own, so it still runs, from that same moment. A buff
-- that ends in a fight where HUDini cannot see it (only the game's watch
-- shows its icon, Auras/) turns no icon of this file on: no repeat. A
-- cast HUDini cannot read (a secret spell ID) does not end it either: it
-- runs to the fight's end.
-- So a buff that loses its last charge in a fight (Lightning Shield, Inner
-- Fire) gets the game's one sound and no repeat: in a fight your auras are
-- closed to addons, and nothing tells HUDini it went (TICK-0249). The
-- Cooldown Manager's buff list does (Auras/BuffState.lua ViewerSays): with the buff
-- tracked there, and the list shown, its end turns the icon on here.
-- The pace: no sound API gives a length. Every HUDini voice file, the
-- quieter copies too, is at most VOICE_LONG seconds (ffprobe, Media/Sounds:
-- the longest is 1.15 s; TICK-0244's FadingSoon and Enrage copies 1.49 s);
-- a game sound counts as GAME_SOUND_LONG, most of the list is shorter.
local REPEAT_QUIET, VOICE_LONG, GAME_SOUND_LONG = 2, 1.5, 2
local missingRepeat

-- Seconds from one play's start to the next.
local function RepeatEvery()
	local c = ns.SoundChoice(ns.GetKeepUpSoundValue(), ns.MISSING_SOUND_DEFAULT)
	local voice = c and type(c.key) == "string" and c.key:sub(1, 5) == "voice" -- locale: skip a key prefix
	return (voice and VOICE_LONG or GAME_SOUND_LONG) + REPEAT_QUIET
end

function ns.GetKeepUpRepeat()
	return (HUDiniDB and ns.ClassDB().keepUpRepeat == true) and true or false
end

local function RepeatWanted()
	return (missingSounded or shieldSounded) and not Alerts.samples and ns.GetKeepUpSound() and ns.GetKeepUpRepeat()
end

-- A ticker's pace is fixed: a new sound with another length gets a new one.
local function SyncRepeat()
	local want = RepeatWanted() and true or false
	local every = want and RepeatEvery()
	if missingRepeat and want and missingRepeat.every ~= every then
		missingRepeat:Set(false)
		missingRepeat = nil
	end
	if not missingRepeat and want then
		missingRepeat = ns.Ticker(every, function()
			if not RepeatWanted() then
				missingRepeat:Set(false)
				return
			end
			ns.PlaySoundChoice(ns.GetKeepUpSoundValue(), ns.MISSING_SOUND_DEFAULT)
		end)
		missingRepeat.every = every
	end
	if missingRepeat then missingRepeat:Set(want) end
end

-- True if it changed. Off saves nothing.
function ns.SetKeepUpRepeat(on)
	if not HUDiniDB then return false end
	local want = on and true or false
	if ns.GetKeepUpRepeat() == want then return false end
	ns.ClassDB().keepUpRepeat = want or nil
	SyncRepeat()
	return true
end

-- buff: the buff the icon shows (a buff name, or ns.KEEP_UP_KEY for the
-- list), for ns.GameSounds.
-- TICK-0197: in a form whose buffs make no sound (Auras/), none plays;
-- leave the form with the buff off in a fight and it plays then.
-- buff can be a list of them (your buffs off, TICK-0252): the game plays
-- the sound only when it plays one for each. false in the list is a buff
-- whose name did not read: the game's sound for it is not known.
local function ByGame(buff)
	if buff == nil or ns.GameSounds == nil then return false end
	if type(buff) ~= "table" then return ns.GameSounds(buff) and true or false end
	if buff[1] == nil then return false end
	for _, name in ipairs(buff) do
		if type(name) ~= "string" or not ns.GameSounds(name) then return false end
	end
	return true
end

-- One play for group ("buffs" or "shield"), unless the other group played
-- in this same moment.
local function PlayMissing(group, other)
	local now = GetTime()
	lastPlay[group] = now
	if lastPlay[other] == now then return end
	ns.PlaySoundChoice(ns.GetKeepUpSoundValue(), ns.MISSING_SOUND_DEFAULT)
end

local function MissingSound(key, on, buff)
	if on and ns.FormSoundQuiet() then on = false end
	missingOn[key] = on and true or false
	local byGame = on and ByGame(buff)
	if key == "shield" then
		if missingOn.shield and not shieldSounded and ns.GetKeepUpSound() and not byGame then
			PlayMissing("shield", "buffs")
		end
		shieldSounded = missingOn.shield
	else
		local any = missingOn.keepUp or missingOn.ownBuff or missingOn.tankBuff
		if any and not missingSounded and ns.GetKeepUpSound() and not byGame then
			PlayMissing("buffs", "shield")
		end
		missingSounded = any
	end
	SyncRepeat()
end
Alerts.MissingSound = MissingSound
