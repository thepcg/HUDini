--[[--------------------------------------------------------------------------
	HUDini - Debuff choices
----------------------------------------------------------------------------]]

local ADDON, ns = ...


--------------------------------------------------------------------------------
-- Your debuffs on the target (TICK-0218, D-058)
--
-- A class file's debuffs list names the debuffs you put on an enemy that
-- are worth watching (Serpent Sting, Corruption). Each has three parts,
-- like a cooldown, set on the Your class page and saved per class, all off
-- until you turn them on:
--   debuffGlow[name]   = true   its HUD icon glows while your target can
--                                be attacked, is alive and has none of it
--   debuffBars[name]   = true   a timer bar of its time left on the target
--   debuffSounds[name] = choice a sound when it ends on your target (a
--                                choice: key and volume), false for off
-- Timers/DebuffWatch.lua does the work.
--------------------------------------------------------------------------------

local DEBUFF_PARTS = { "debuffGlow", "debuffBars", "debuffSounds" }

local function DebuffPart(key, spell)
	if type(spell) ~= "string" or spell == "" or not HUDiniDB then return nil end
	local saved = ns.ClassDB()[key]
	if type(saved) == "table" then return saved[spell] end
	return nil
end

-- Save one part (nil clears it). Timers/DebuffWatch.lua takes the change at once.
local function SaveDebuffPart(key, spell, value)
	local mine = ns.ClassDB()
	mine[key] = type(mine[key]) == "table" and mine[key] or {}
	mine[key][spell] = value
	if next(mine[key]) == nil then mine[key] = nil end
	ns.UpdateModules()
	ns.Fire("CHOICE", "debuff")
end

-- The class file's debuffs in its order, then any other with a part saved
-- on, A to Z. Each once.
function ns.DebuffSpells()
	local out, seen = {}, {}
	local list = ns.ClassDefault("debuffs")
	for _, name in ipairs(type(list) == "table" and list or {}) do
		if type(name) == "string" and name ~= "" and not seen[name] then
			seen[name] = true
			out[#out + 1] = name
		end
	end
	local mine = HUDiniDB and ns.ClassDB()
	local extra = {}
	for _, key in ipairs(DEBUFF_PARTS) do
		local saved = mine and mine[key]
		if type(saved) == "table" then
			for name, on in pairs(saved) do
				if on and type(name) == "string" and name ~= "" and not seen[name] then
					seen[name] = true
					extra[#extra + 1] = name
				end
			end
		end
	end
	table.sort(extra)
	for _, name in ipairs(extra) do out[#out + 1] = name end
	return out
end

-- True when a part of this debuff is on: the page keeps its row, known or not.
function ns.DebuffSaved(spell)
	for _, key in ipairs(DEBUFF_PARTS) do
		if DebuffPart(key, spell) then return true end
	end
	return false
end

-- True when any debuff of the class you play has a part on.
function ns.AnyDebuffWatch()
	if not HUDiniDB then return false end
	local mine = ns.ClassDB()
	for _, key in ipairs(DEBUFF_PARTS) do
		if type(mine[key]) == "table" then
			for _, on in pairs(mine[key]) do
				if on then return true end
			end
		end
	end
	return false
end

function ns.GetDebuffGlow(spell) return DebuffPart("debuffGlow", spell) == true end

-- Turn one debuff's missing glow on or off. True if it changed.
function ns.SetDebuffGlow(spell, on)
	if type(spell) ~= "string" or spell == "" or not HUDiniDB then return false end
	on = on and true or false
	if ns.GetDebuffGlow(spell) == on then return false end
	SaveDebuffPart("debuffGlow", spell, on or nil)
	return true
end

function ns.GetDebuffBar(spell) return DebuffPart("debuffBars", spell) == true end

-- Turn one debuff's timer bar on or off. True if it changed.
function ns.SetDebuffBar(spell, on)
	if type(spell) ~= "string" or spell == "" or not HUDiniDB then return false end
	on = on and true or false
	if ns.GetDebuffBar(spell) == on then return false end
	SaveDebuffPart("debuffBars", spell, on or nil)
	return true
end

-- The debuffs with a timer bar on, in the page's order.
function ns.DebuffBarSpells()
	local out = {}
	for _, name in ipairs(ns.DebuffSpells()) do
		if ns.GetDebuffBar(name) then out[#out + 1] = name end
	end
	return out
end

-- The sound as a choice (key and volume), or false when off.
function ns.GetDebuffSoundValue(spell)
	local saved = DebuffPart("debuffSounds", spell)
	if not saved then return false end
	return ns.SoundChoice(saved, ns.MISSING_SOUND_DEFAULT) or false
end

-- The same as a key of ns.SoundKeys(), or "off".
function ns.GetDebuffSound(spell)
	local c = ns.GetDebuffSoundValue(spell)
	return c and c.key or "off"
end

-- Pick one debuff's sound: "off" or false, a key (at the volume it has
-- now, else full), or a choice. Any other key changes nothing. True if it
-- changed.
function ns.SetDebuffSound(spell, pick)
	if type(spell) ~= "string" or spell == "" or not HUDiniDB then return false end
	local now = ns.GetDebuffSoundValue(spell)
	if pick == "off" or pick == false or pick == nil then
		if not now then return false end
		SaveDebuffPart("debuffSounds", spell, nil)
		return true
	end
	local c = type(pick) == "table" and ns.NewSoundChoice(pick.key, pick.volume)
		or ns.NewSoundChoice(pick, now and now.volume)
	if not c or ns.SameSound(now, c) then return false end
	SaveDebuffPart("debuffSounds", spell, c)
	return true
end
