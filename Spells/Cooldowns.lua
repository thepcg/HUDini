--[[--------------------------------------------------------------------------
	HUDini - Cooldown choices

	The glow and the sound of each cooldown: what is offered, and what you
	saved.
----------------------------------------------------------------------------]]

local ADDON, ns = ...


--------------------------------------------------------------------------------
-- Cooldowns (TICK-0157, GitHub #1; D-048, TICK-0203)
--
-- Each spell has three parts, each on its own switch: a glow on its HUD
-- icon and a sound when its cooldown ends (Alerts/CooldownReady.lua), and a
-- timer bar while it runs (Timers/TimerBars.lua, below). Glow and sound are off
-- until you turn them on, unless the class file's readyAlertOn names the
-- spell: then it starts with the glow on and your old sound (ClassSoundKey)
-- until you save a choice (D-047, TICK-0181). The class
-- file's readyAlert list is what the page offers first, then every other
-- spell you learned that has a cooldown, every readyAlertOn spell you know,
-- and any spell with a part saved on (TICK-0162, D-042).
-- Saved per class; off as false, so it wins over a start of on:
--   HUDiniDB.classes[token].readyGlow   = { ["Name"] = true | false }
--   HUDiniDB.classes[token].readySounds = { ["Name"] = choice | false }
--   HUDiniDB.classes[token].readySoundLast = { ["Name"] = choice }
-- Each spell saves its own sound choice, { key = "soundKey", volume = 50 }
-- (Sound/Sounds.lua, TICK-0232); a bare key from before becomes one at login
-- (ns.MigrateSounds). The class's sound (readySound, the
-- old Bell sound pick) has no control on the page (TICK-0203 review,
-- designer's call): it stays as your old sound, which nothing changes any
-- more. A true saved by an older build (it played the class's sound)
-- becomes that key at login (ns.MigrateCooldowns), and a spell the class
-- file starts on with nothing saved plays it, so each rings as before.
-- With none saved, or a key that left the list, it is the default.
-- readySoundLast keeps the
-- sound a spell had when it was turned off, for the setup box's On
-- (ns.SetReadyAlert).
-- The name is the one the page offered (the client's language). Before
-- TICK-0203 one switch (readyAlerts) gave the glow and one shared sound
-- together: ns.MigrateCooldowns turns it into the two tables.
--------------------------------------------------------------------------------

-- The spells to offer: the class file's list in its order, then every
-- other spell you learned with a cooldown and any other spell with a part
-- saved on, together A to Z. Each once. The second value is how many of
-- the first are the class file's, for the page to group them.
function ns.CooldownSpells()
	local out, seen = {}, {}
	local list = ns.ClassDefault("readyAlert")
	if type(list) == "table" then
		for _, name in ipairs(list) do
			if type(name) == "string" and name ~= "" and not seen[name] then
				seen[name] = true
				out[#out + 1] = name
			end
		end
	end
	local classCount = #out
	local extra = {}
	local function Add(name)
		if type(name) == "string" and name ~= "" and not seen[name] then
			seen[name] = true
			extra[#extra + 1] = name
		end
	end
	for _, name in ipairs(ns.LearnedCooldownSpells()) do Add(name) end
	-- A spell that starts on, when you know it: a class file may name every
	-- race's cooldown (D-047), and another race's is no row of yours.
	local starts = ns.ClassDefault("readyAlertOn")
	if type(starts) == "table" then
		for _, name in ipairs(starts) do
			if not ns.KnownSpell or ns.KnownSpell(name) then Add(name) end
		end
	end
	local mine = HUDiniDB and ns.ClassDB()
	for _, key in ipairs({ "readyGlow", "readySounds", "timerBars" }) do
		local saved = mine and mine[key]
		if type(saved) == "table" then
			for name, on in pairs(saved) do
				if on then Add(name) end
			end
		end
	end
	table.sort(extra)
	for _, name in ipairs(extra) do out[#out + 1] = name end
	return out, classCount
end
-- The name before TICK-0203; the page may still ask for it.
ns.ReadyAlertSpells = function() return ns.CooldownSpells() end

-- True when the class file's readyAlertOn names this spell: with nothing
-- saved, its glow is on and it plays the default sound (D-047).
local function StartsOn(spell)
	local starts = ns.ClassDefault("readyAlertOn")
	if type(starts) ~= "table" then return false end
	for _, name in ipairs(starts) do
		if name == spell then return true end
	end
	return false
end

local function SavedPart(key, spell)
	local saved = ns.ClassDB()[key]
	if type(saved) == "table" then return saved[spell] end
	return nil
end

-- Save one part's choice (false is off). The watch (Alerts/) takes the
-- change at once.
local function Save(key, spell, value)
	local mine = ns.ClassDB()
	mine[key] = type(mine[key]) == "table" and mine[key] or {}
	mine[key][spell] = value
	ns.Fire("CHOICE", "cooldown")
end

local function Valid(spell)
	return type(spell) == "string" and spell ~= "" and HUDiniDB ~= nil
end

-- True when this spell's icon glows when its cooldown ends.
function ns.GetCooldownGlow(spell)
	if not Valid(spell) then return false end
	local mine = SavedPart("readyGlow", spell)
	if mine ~= nil then return mine == true end
	return StartsOn(spell)
end

-- Turn one spell's glow on or off. True if it changed.
function ns.SetCooldownGlow(spell, on)
	if not Valid(spell) then return false end
	on = on and true or false
	if ns.GetCooldownGlow(spell) == on then return false end
	-- Off saves false, so it wins over the class file's start (D-047).
	Save("readyGlow", spell, on)
	return true
end

-- The key a class's spells played before each kept its own: the class's
-- sound (readySound, the old Bell sound pick) while it is in the list, else
-- the default.
local function ClassSoundKey(mine)
	local key = mine.readySound
	if ns.IsSoundKey(key) then return key end
	return ns.READY_SOUND_DEFAULT
end

-- The sound saved for a spell as it stands: a choice (a new table: key and
-- volume), or false (off). Nothing saved is your old sound (ClassSoundKey)
-- at full volume for a spell the class file starts on, else off. A true
-- left over (MigrateCooldowns runs first) is the default. A key that left
-- the list plays the default.
local function SoundChoice(spell)
	local mine = SavedPart("readySounds", spell)
	if mine == nil then
		if not StartsOn(spell) then return false end
		mine = ClassSoundKey(ns.ClassDB())
	end
	return ns.SoundChoice(mine, ns.READY_SOUND_DEFAULT) or false
end

-- The sound this spell plays when its cooldown ends: a choice (key and
-- volume), or false when off.
function ns.GetCooldownSoundValue(spell)
	if not Valid(spell) then return false end
	return SoundChoice(spell)
end

-- The same as a key of ns.SoundKeys(), or "off".
function ns.GetCooldownSound(spell)
	local c = ns.GetCooldownSoundValue(spell)
	return c and c.key or "off"
end

-- Save a sound choice (a choice or false). Going off keeps the choice it
-- had in readySoundLast. True if it changed.
local function SaveSound(spell, choice)
	local was = SoundChoice(spell)
	if ns.SameSound(was, choice) then return false end
	if choice == false then
		local mine = ns.ClassDB()
		mine.readySoundLast = type(mine.readySoundLast) == "table" and mine.readySoundLast or {}
		mine.readySoundLast[spell] = was
	end
	Save("readySounds", spell, choice)
	return true
end

-- Pick one spell's sound: "off" or false, a key of ns.SoundKeys() (at the
-- volume the spell has now, or had when turned off, else full), or a choice; it is the spell's own.
-- Any other key changes nothing. True if it changed.
function ns.SetCooldownSound(spell, pick)
	if not Valid(spell) then return false end
	if pick == "off" or pick == false then return SaveSound(spell, false) end
	local now = SoundChoice(spell)
	if not now then now = ns.SoundChoice(SavedPart("readySoundLast", spell), ns.READY_SOUND_DEFAULT) end
	local c = type(pick) == "table" and ns.NewSoundChoice(pick.key, pick.volume)
		or ns.NewSoundChoice(pick, now and now.volume)
	if not c then return false end
	return SaveSound(spell, c)
end

-- True when a part of this spell (glow, sound, timer bar) is saved on: the
-- page keeps its row, known or not.
function ns.CooldownSaved(spell)
	if not Valid(spell) then return false end
	return SavedPart("readyGlow", spell) == true
		or type(SavedPart("readySounds", spell)) == "string"
		or type(SavedPart("readySounds", spell)) == "table"
		or SavedPart("readySounds", spell) == true
		or SavedPart("timerBars", spell) == true
end

-- The setup box's one switch (Pages/Setup.lua): on when the glow is on or a
-- sound plays. On turns the glow on and, when no sound plays, the sound it
-- had when turned off, else the default sound; off turns both off. The
-- timer bar is not touched. True if it changed.
function ns.GetReadyAlert(spell)
	return ns.GetCooldownGlow(spell) or ns.GetCooldownSound(spell) ~= "off"
end

function ns.SetReadyAlert(spell, on)
	if not Valid(spell) then return false end
	on = on and true or false
	local glow, sound = ns.GetCooldownGlow(spell), ns.GetCooldownSound(spell)
	if on then
		if glow and sound ~= "off" then return false end
		ns.SetCooldownGlow(spell, true)
		if sound == "off" then
			local last = SavedPart("readySoundLast", spell)
			SaveSound(spell, ns.SoundChoice(last or true, ns.READY_SOUND_DEFAULT))
		end
	else
		if not glow and sound == "off" then return false end
		ns.SetCooldownGlow(spell, false)
		ns.SetCooldownSound(spell, "off")
	end
	return true
end

-- Saved picks from before TICK-0203 (D-048): readyAlerts[name] = true gave
-- the glow and the class's one shared sound; false turned both off. Each
-- becomes a glow and a sound of its own, the sound being the key the class
-- played (ClassSoundKey), so it rings as before. A part already saved in
-- the new tables wins. The timer bar was already its own table (timerBars),
-- so "bar" needs nothing and "both" gets all three. A build between
-- TICK-0203 and its review fix saved a sound of true (the class's sound) in
-- readySounds and readySoundLast: it becomes that key too. Runs at each
-- login for every class's table, and is safe to run again.
function ns.MigrateCooldowns(db)
	if type(db) ~= "table" or type(db.classes) ~= "table" then return end
	for _, mine in pairs(db.classes) do
		if type(mine) == "table" then
			local key = ClassSoundKey(mine)
			if mine.readyAlerts ~= nil then
				local old = mine.readyAlerts
				if type(old) == "table" then
					for name, on in pairs(old) do
						if type(name) == "string" and name ~= "" and type(on) == "boolean" then
							mine.readyGlow = type(mine.readyGlow) == "table" and mine.readyGlow or {}
							mine.readySounds = type(mine.readySounds) == "table" and mine.readySounds or {}
							if mine.readyGlow[name] == nil then mine.readyGlow[name] = on end
							if mine.readySounds[name] == nil then mine.readySounds[name] = on and key end
						end
					end
				end
				mine.readyAlerts = nil
			end
			for _, part in ipairs({ "readySounds", "readySoundLast" }) do
				if type(mine[part]) == "table" then
					for name, sound in pairs(mine[part]) do
						if sound == true then mine[part][name] = key end
					end
				end
			end
		end
	end
end
