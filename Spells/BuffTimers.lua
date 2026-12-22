--[[--------------------------------------------------------------------------
	HUDini - Buff timer choices
----------------------------------------------------------------------------]]

local ADDON, ns = ...


--------------------------------------------------------------------------------
-- Buff timers (TICK-0275)
--
-- A buff on you is not a cooldown either, but a timer bar of its time left
-- helps the same way: a seal's 30 seconds, Righteous Fury, a blessing. The
-- Buff timers group on the Your class page has one row per buff, with a
-- Timer bar box and its texture button, all off until you turn them on.
-- Rows: the class file's own buffs (keepUp, shield, tankBuff; a Paladin's
-- seals and Righteous Fury), every tracked buff HUDini saw you cast
-- (buffSpells), and any buff you added by name or spell ID. Saved per class:
--   buffBars[name]   = true               its timer bar is on
--   buffBarIDs[name] = { [spellID] = true } spell IDs to match: one you
--                                          typed, or one read from the buff
-- Timers/DebuffWatch.lua draws the bars, through the game's aura container, so
-- they run in a fight too.
--------------------------------------------------------------------------------

local function BuffBarPart(key, spell)
	if type(spell) ~= "string" or spell == "" or not HUDiniDB then return nil end
	local saved = ns.ClassDB()[key]
	if type(saved) == "table" then return saved[spell] end
	return nil
end

-- The class file's buffs, in its order: keepUp, shield, trackBuff, then
-- the tank buff.
local function FileBuffs()
	local out, seen = {}, {}
	local function Add(name)
		if type(name) == "string" and name ~= "" and not seen[name] then
			seen[name] = true
			out[#out + 1] = name
		end
	end
	for _, key in ipairs({ "keepUp", "shield", "trackBuff" }) do
		local list = ns.ClassDefault(key)
		for _, name in ipairs(type(list) == "table" and list or {}) do Add(name) end
	end
	local tank = ns.ClassDefault("tankBuff")
	if type(tank) == "table" then Add(tank.buff) end
	return out
end

-- The rows to offer: the class file's buffs you know, in its order, then
-- every tracked buff and every buff with its bar on, A to Z. Each once.
-- A buff HUDini read with no end (buffSpells 0: an aura, an aspect) has
-- no time to show, so it gets no row unless its bar is on. The second
-- value is how many of the first are the class file's.
function ns.BuffTimerSpells()
	local out, seen = {}, {}
	local learned = HUDiniDB and ns.ClassDB().buffSpells
	learned = type(learned) == "table" and learned or {}
	local function NoEnd(name) return learned[name] == 0 and not ns.GetBuffBar(name) end
	for _, name in ipairs(FileBuffs()) do
		if (not ns.KnownSpell or ns.KnownSpell(name)) and not NoEnd(name) then
			seen[name] = true
			out[#out + 1] = name
		end
	end
	local fileCount = #out
	local extra = {}
	local mine = HUDiniDB and ns.ClassDB()
	for _, key in ipairs({ "buffSpells", "buffBars" }) do
		local saved = mine and mine[key]
		if type(saved) == "table" then
			for name, on in pairs(saved) do
				if on and type(name) == "string" and name ~= "" and not seen[name]
					and not (key == "buffSpells" and NoEnd(name)) then
					seen[name] = true
					extra[#extra + 1] = name
				end
			end
		end
	end
	table.sort(extra)
	for _, name in ipairs(extra) do out[#out + 1] = name end
	return out, fileCount
end

function ns.GetBuffBar(spell) return BuffBarPart("buffBars", spell) == true end

-- Turn one buff's timer bar on or off. True if it changed. Timers/DebuffWatch.lua
-- and Timers/TimerBars.lua take the change at once.
function ns.SetBuffBar(spell, on)
	if type(spell) ~= "string" or spell == "" or not HUDiniDB then return false end
	on = on and true or false
	if ns.GetBuffBar(spell) == on then return false end
	local mine = ns.ClassDB()
	mine.buffBars = type(mine.buffBars) == "table" and mine.buffBars or {}
	mine.buffBars[spell] = on or nil
	if next(mine.buffBars) == nil then mine.buffBars = nil end
	ns.UpdateModules()
	ns.Fire("CHOICE", "buff")
	return true
end

-- The buffs with a timer bar on, in the page's order.
function ns.BuffBarSpells()
	local out = {}
	if not HUDiniDB then return out end
	for _, name in ipairs(ns.BuffTimerSpells()) do
		if ns.GetBuffBar(name) then out[#out + 1] = name end
	end
	return out
end

-- The spell IDs kept for a buff's bar (a table of id = true, maybe empty).
function ns.BuffBarIDs(spell)
	local saved = BuffBarPart("buffBarIDs", spell)
	return type(saved) == "table" and saved or {}
end

-- Keep a spell ID for a buff's bar. True if it was new.
function ns.LearnBuffBarID(spell, id)
	if type(spell) ~= "string" or spell == "" or not HUDiniDB then return false end
	if type(id) ~= "number" or id <= 0 or id ~= math.floor(id) then return false end
	local mine = ns.ClassDB()
	mine.buffBarIDs = type(mine.buffBarIDs) == "table" and mine.buffBarIDs or {}
	local ids = mine.buffBarIDs[spell]
	if type(ids) ~= "table" then ids = {} mine.buffBarIDs[spell] = ids end
	if ids[id] then return false end
	ids[id] = true
	return true
end

-- Add a buff timer from what you typed: a spell ID (digits) or a name.
-- An ID gives the game's name for it, and is kept to match. A name the
-- game knows as a spell of yours gives its own spelling and ID; any other
-- name is kept as you typed it, and its ID is read from the buff the next
-- time it is on you out of a fight. Its timer bar goes on. Returns the
-- name, or nil and "empty" or "unknown" (an ID the game has no name for).
function ns.AddBuffTimer(text)
	if type(text) ~= "string" or not HUDiniDB then return nil, "empty" end
	text = text:gsub("^%s+", ""):gsub("%s+$", "")
	if text == "" then return nil, "empty" end
	local name, id
	if text:match("^%d+$") then
		id = tonumber(text)
		local ok, got = pcall(C_Spell.GetSpellName, id)
		got = ok and ns.Plain(got) or nil
		if type(got) ~= "string" or got == "" then return nil, "unknown" end
		name = got
	else
		name = text
		local get = C_Spell and C_Spell.GetSpellInfo
		if type(get) == "function" then
			local ok, info = pcall(get, text)
			if ok and type(info) == "table" then
				local own = ns.Plain(info.name)
				if type(own) == "string" and own ~= "" then name = own end
				id = ns.Plain(info.spellID)
			end
		end
	end
	if id then ns.LearnBuffBarID(name, id) end
	-- A bar already on still takes a new ID now.
	if not ns.SetBuffBar(name, true) then ns.Fire("CHOICE", "buff") end
	return name
end
