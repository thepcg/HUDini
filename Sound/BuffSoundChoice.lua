--[[--------------------------------------------------------------------------
	HUDini - Buff missing sound choice

	The sound for a buff that is off in a fight, as you saved it. Two parts
	play it: the game itself (Auras/BuffWatch.lua) and HUDini
	(Alerts/BuffSound.lua).
----------------------------------------------------------------------------]]

local ADDON, ns = ...

-- The alert sounds, their saved shape (a sound and its volume) and the
-- one play function are in Sound/Sounds.lua (TICK-0232, D-051): ns.SoundKeys,
-- ns.SoundChoice, ns.PlaySoundChoice, ns.SoundFile, and the two defaults.

-- The class's cooldown sound (the old Bell sound pick): the saved key, or
-- the default when none is saved or the key left the list. Every ready
-- alert played it before each spell had its own sound (D-048). Spells/
-- reads readySound itself (ClassSoundKey): at each login for a sound of
-- true, and for a spell the class file starts on with nothing saved
-- (TICK-0203 review). The Bell sound row was the only caller of these two;
-- the cooldown grid has no such row.
function ns.GetReadySound()
	local key = HUDiniDB and ns.ClassDB().readySound
	if ns.IsSoundKey(key) then return key end
	return ns.READY_SOUND_DEFAULT
end

-- True if it changed. A key not in the list changes nothing.
function ns.SetReadySound(key)
	if not (HUDiniDB and ns.IsSoundKey(key)) then return false end
	local db = ns.ClassDB()
	local want = key ~= ns.READY_SOUND_DEFAULT and key or nil
	if db.readySound == want then return false end
	db.readySound = want
	return true
end

-- Saved per class as keepUpSound: false off, true on with the default at
-- full volume (TICK-0163 saves), a sound choice (Sound/Sounds.lua) on with that
-- sound and volume. A bare key from before TICK-0232 becomes a choice at
-- login (ns.MigrateSounds); it still reads as that key at full volume. Nothing saved: on with the
-- default when the class file says keepUpSoundOn (D-047), else off. Off
-- saves false, so it wins over that start (TICK-0181). No migration: an
-- Off from before TICK-0181 saved nothing, so it reads as the start.
-- Going off keeps the choice in keepUpSoundLast: a key picked while off
-- takes its volume.
local function KeepUpSaved()
	local saved = ns.ClassDB().keepUpSound
	if saved == nil and ns.ClassDefault("keepUpSoundOn") == true then
		return true
	end
	return saved
end

function ns.GetKeepUpSound()
	if not HUDiniDB then return false end
	local saved = KeepUpSaved()
	return saved == true or type(saved) == "string" or type(saved) == "table"
end

-- The sound that plays as a choice (a new table: key and volume), or false
-- when off. A key that left the list plays the default.
function ns.GetKeepUpSoundValue()
	if not ns.GetKeepUpSound() then return false end
	return ns.SoundChoice(KeepUpSaved(), ns.MISSING_SOUND_DEFAULT) or false
end

-- "off", or the key of the sound that plays (the default for true or for a
-- key that left the list).
function ns.GetKeepUpSoundChoice()
	local c = ns.GetKeepUpSoundValue()
	return c and c.key or "off"
end

-- true (on, the sound kept), false or "off", a key (at the volume it has
-- now, or had when turned off), or a choice. True if it changed; a key not in the list changes
-- nothing.
function ns.SetKeepUpSound(choice)
	if not HUDiniDB then return false end
	local db = ns.ClassDB()
	local want
	if choice == true then
		want = ns.GetKeepUpSound() and KeepUpSaved() or true
	elseif choice == false or choice == nil or choice == "off" then
		want = false
		local now = ns.GetKeepUpSoundValue()
		if now then db.keepUpSoundLast = now end
	else
		local now = ns.GetKeepUpSoundValue()
		if not now then now = ns.SoundChoice(db.keepUpSoundLast, ns.MISSING_SOUND_DEFAULT) end
		local c = type(choice) == "table" and ns.NewSoundChoice(choice.key, choice.volume)
			or ns.NewSoundChoice(choice, now and now.volume)
		if not c then return false end
		-- The default at full volume saves as true, as before TICK-0232.
		want = (c.key == ns.MISSING_SOUND_DEFAULT and c.volume == 100) or c
	end
	if ns.SameSound(db.keepUpSound, want) then return false end
	db.keepUpSound = want
	-- The game's sound for a buff that ends in a fight follows now, not at
	-- the next aura change: a fight can start first (TICK-0168).
	ns.Fire("CHOICE", "buffSound")
	return true
end

-- The sound file the game plays when a buff leaves you in a fight, or nil
-- with the sound off.
function ns.MissingSoundFile()
	return ns.SoundFile(ns.GetKeepUpSoundValue(), ns.MISSING_SOUND_DEFAULT)
end
