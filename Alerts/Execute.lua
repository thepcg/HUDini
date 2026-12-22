--[[--------------------------------------------------------------------------
	HUDini - Execute
----------------------------------------------------------------------------]]

local ADDON, ns = ...

local Plain = ns.Plain
local IsSecret = ns.IsSecret
local Alerts = ns.Alerts
local Known = ns.KnownSpell

--------------------------------------------------------------------------------
-- 10. Execute spells: a glow and a sound while one is usable on your target
--------------------------------------------------------------------------------

-- The class file's execute list names the spells you can use only while
-- your target's health is low: on WoW Forever a Warrior's Execute and a
-- Paladin's Hammer of Wrath, both at 20% or less (TICK-0280 Notes).
--
-- The signal. HUDini never reads the target's health: it is secret in a
-- fight (TICK-0098), and a secret cannot be compared. The game already
-- knows the rule, so HUDini asks it: C_Spell.IsSpellUsable(id) gives
-- usable and insufficientPower, and carries no secret flag in the client's
-- API docs (TICK-0156). Not usable with insufficientPower true (the game's
-- action button paints that blue) only keeps a spell on that was plainly
-- usable on the same target, so a Warrior's glow does not blink after each
-- Execute spends the rage. It never turns one on: the game may check your
-- power before your target's health, and then a high target at 0 rage
-- answers the same.
-- The game's spell activation glow (HUD/IconState.lua, the proc glow) is not the
-- signal: Forever's data says nothing of one for these spells. Where the
-- game shows it on the same icon, both light that icon's one glow frame,
-- so they never double.
--
-- A spell is on while: you know it; your target is there, an enemy you can
-- attack, and alive; and the game says usable (or power alone is short,
-- after a usable on this target). A plain no to any of these is off. Any answer the game will
-- not give (a secret, an error, no answer) is "cannot tell": no glow, and
-- the last plain answer stays, so no sound comes from a guess.
--
-- Saved per class:
--   executeGlow[name]   = false   the usable glow is off (nothing saved: on)
--   executeSounds[name] = choice  a sound (key and volume; nothing: off)
-- The glow lights every HUD icon of the spell, any rank, by name. The
-- sound plays once at a change from a plain off to a plain on: a new
-- target that is low counts, a new low target after a low one does not;
-- never again while it stays on, never on a repeat. It wakes no hidden
-- HUD: the HUD shows in a fight anyway.
--
-- When: every event that can change the answer (SPELL_UPDATE_USABLE, a new
-- target, your target's health, flags or faction, a new spell or icon)
-- asks for one look a frame later, however many came in that frame. The
-- game has then caught up with the new target, and that look alone decides
-- the glow and the sound. The events are heard only while a spell you know
-- has its glow or its sound on.

ns.EXECUTE_SOUND_DEFAULT = "voiceExecute" -- locale: skip a sound key


local function ExecuteName(name)
	return type(name) == "string" and name ~= "" and HUDiniDB ~= nil
end

local function ExecutePart(key, name)
	if not ExecuteName(name) then return nil end
	local saved = ns.ClassDB()[key]
	if type(saved) == "table" then return saved[name] end
	return nil
end

-- Save one part (nil clears it); the watch takes the change at once.
local function SaveExecutePart(key, name, value)
	local mine = ns.ClassDB()
	mine[key] = type(mine[key]) == "table" and mine[key] or {}
	mine[key][name] = value
	if next(mine[key]) == nil then mine[key] = nil end
	ns.RefreshExecuteAlerts()
end

-- The class file's execute spells, in its order, each once.
function ns.ExecuteSpells()
	local out, seen = {}, {}
	local list = ns.ClassDefault("execute")
	for _, name in ipairs(type(list) == "table" and list or {}) do
		if type(name) == "string" and name ~= "" and not seen[name] then
			seen[name] = true
			out[#out + 1] = name
		end
	end
	return out
end

-- The usable glow: on until you turn it off (D-062).
function ns.GetExecuteGlow(name)
	if not ExecuteName(name) then return false end
	return ExecutePart("executeGlow", name) ~= false
end

-- Turn one spell's usable glow on or off. True if it changed.
function ns.SetExecuteGlow(name, on)
	if not ExecuteName(name) then return false end
	on = on and true or false
	if ns.GetExecuteGlow(name) == on then return false end
	local value = false
	if on then value = nil end
	SaveExecutePart("executeGlow", name, value)
	return true
end

-- The sound as a choice (key and volume), or false when off.
function ns.GetExecuteSoundValue(name)
	local saved = ExecutePart("executeSounds", name)
	if not saved then return false end
	return ns.SoundChoice(saved, ns.EXECUTE_SOUND_DEFAULT) or false
end

-- The same as a key of ns.SoundKeys(), or "off".
function ns.GetExecuteSound(name)
	local c = ns.GetExecuteSoundValue(name)
	return c and c.key or "off"
end

-- Pick one spell's sound: "off" or false, a key (at the volume it has now,
-- else full), or a choice. Any other key changes nothing. True if it
-- changed.
function ns.SetExecuteSound(name, pick)
	if not ExecuteName(name) then return false end
	local now = ns.GetExecuteSoundValue(name)
	if pick == "off" or pick == false or pick == nil then
		if not now then return false end
		SaveExecutePart("executeSounds", name, nil)
		return true
	end
	local c = type(pick) == "table" and ns.NewSoundChoice(pick.key, pick.volume)
		or ns.NewSoundChoice(pick, now and now.volume)
	if not c or ns.SameSound(now, c) then return false end
	SaveExecutePart("executeSounds", name, c)
	return true
end

-- A unit API's plain answer: true and the value, or false when the game
-- will not give one (no API, an error, a secret).
local function PlainAnswer(fn, ...)
	if type(fn) ~= "function" then return false end
	local ok, v = pcall(fn, ...)
	if not ok or IsSecret(v) then return false end
	return true, v
end

-- true: your target is an enemy you can attack, alive. false: plainly not
-- (none, one you cannot attack, a dead one). nil: the game will not say.
local function ExecuteTarget()
	local okThere, there = PlainAnswer(UnitExists, "target")
	if not okThere then return nil end
	if not there then return false end
	local okAttack, attack = PlainAnswer(UnitCanAttack, "player", "target")
	if not okAttack then return nil end
	if not attack then return false end
	local okDead, dead = PlainAnswer(UnitIsDeadOrGhost, "target")
	if not okDead then return nil end
	if dead then return false end
	return true
end

-- true: the game says you can use the spell now. "power": it says no,
-- and that your power is short. false: it says no. nil: it will not say.
local function ExecuteUsable(id)
	local api = C_Spell and C_Spell.IsSpellUsable
	if type(api) ~= "function" then return nil end
	local ok, usable, noPower = pcall(api, id)
	if not ok or IsSecret(usable) or IsSecret(noPower) then return nil end
	if usable == nil then return nil end
	if usable then return true end
	if noPower then return "power" end
	return false
end

-- One spell's answer now: true, "power", false, or nil (ExecuteUsable).
-- With no target to use it on, it is plainly off whatever the spell says.
local function ExecuteNow(id)
	local target = ExecuteTarget()
	if target ~= true then return target end
	return ExecuteUsable(id)
end

-- The HUD icons that show the spell, by spell ID: any rank on your bars.
-- Kept for the frame (GetTime does not change in one) while the HUD's
-- list is the same table.
local execIconAt, execIconList, execIconCache = nil, nil, {}
local function ExecuteIconIDs(name)
	local hud = ns.HUDini
	local now, list = GetTime(), hud and hud.spells
	if execIconAt ~= now or execIconList ~= list then
		execIconAt, execIconList, execIconCache = now, list, {}
	end
	if execIconCache[name] then return execIconCache[name] end
	local out = {}
	execIconCache[name] = out
	for _, e in ipairs(type(list) == "table" and list or {}) do
		local id = e and e.spellID
		if type(id) == "number" and not out[id] then
			local ok, own = pcall(C_Spell.GetSpellName, id)
			if ok and Plain(own) == name then out[id] = true end
		end
	end
	return out
end

local execLast    = {} -- name -> the last plain answer: true on, false off
local execOnHere  = {} -- name -> true: plainly usable on this target (wiped at a new target)
local execLit     = {} -- glow source -> true while it is lit
local execWatched = false

-- Light every HUD icon of each spell in want; put out the rest.
local function ExecuteGlow(want)
	local hud = ns.HUDini
	if not (hud and hud.SetAlertGlow) then return end
	local now = {}
	for name in pairs(want) do
		for id in pairs(ExecuteIconIDs(name)) do
			now["execute:" .. name .. ":" .. id] = id -- locale: skip a glow source
		end
	end
	for source in pairs(execLit) do
		if not now[source] then
			execLit[source] = nil
			hud:SetAlertGlow(source, nil)
		end
	end
	for source, id in pairs(now) do
		if not execLit[source] then
			execLit[source] = true
			hud:SetAlertGlow(source, id)
		end
	end
end

-- One look at every execute spell. A spell you do not know, or with both
-- parts off, forgets its last answer: turned on later, it starts fresh.
--
-- Too little power alone ("power") only keeps a spell on: one that was
-- plainly usable on this same target stays on after an Execute spends
-- the rage. It never turns a spell on, as the game may check your power
-- before your target's health: at 0 rage a high target answers the
-- same. So the sound needs a plain usable after a plain off.
local function ExecuteLook()
	local want = {}
	if HUDiniDB and ns.ClassToken() then
		for _, name in ipairs(ns.ExecuteSpells()) do
			local glow, sound = ns.GetExecuteGlow(name), ns.GetExecuteSoundValue(name)
			local id = (glow or sound) and Known(name)
			if id then
				local on = ExecuteNow(id)
				if on == "power" then
					if execLast[name] == true and execOnHere[name] then
						on = "kept"
					else
						on = false
					end
				end
				if on == true or on == "kept" then
					if glow then want[name] = true end
					if on == true and sound and execLast[name] == false then
						ns.PlaySoundChoice(sound, ns.EXECUTE_SOUND_DEFAULT)
					end
					if on == true then execOnHere[name] = true end
					execLast[name] = true
				elseif on == false then
					execLast[name], execOnHere[name] = false, nil
				end
			else
				execLast[name], execOnHere[name] = nil, nil
			end
		end
	end
	ExecuteGlow(want)
end

-- One look a frame later, however many events came in this one.
local execDue = false
local function ExecuteLate()
	execDue = false
	ExecuteLook()
end
local function ExecuteSoon()
	if execDue or not execWatched then return end
	execDue = true
	C_Timer.After(0, ExecuteLate)
end

local execEvents = CreateFrame("Frame")
-- Heard only while a spell is watched (SetExecuteEvents).
local EXECUTE_EVENTS = { "SPELL_UPDATE_USABLE", "ACTIONBAR_UPDATE_USABLE", "PLAYER_TARGET_CHANGED",
	"ACTIONBAR_SLOT_CHANGED", "UPDATE_SHAPESHIFT_FORM" } -- locale: skip event names
local EXECUTE_TARGET_EVENTS = { "UNIT_HEALTH", "UNIT_FLAGS", "UNIT_FACTION" } -- locale: skip event names

local function SetExecuteEvents(on)
	for _, event in ipairs(EXECUTE_EVENTS) do
		if on then
			pcall(execEvents.RegisterEvent, execEvents, event)
		else
			pcall(execEvents.UnregisterEvent, execEvents, event)
		end
	end
	for _, event in ipairs(EXECUTE_TARGET_EVENTS) do
		if on then
			pcall(execEvents.RegisterUnitEvent, execEvents, event, "target")
		else
			pcall(execEvents.UnregisterEvent, execEvents, event)
		end
	end
end

-- Watch again from your choices and the spells you know, then look at
-- once (a part turned on or off, a spell learned, the login).
function ns.RefreshExecuteAlerts()
	local watched = false
	if HUDiniDB and ns.ClassToken() then
		for _, name in ipairs(ns.ExecuteSpells()) do
			if (ns.GetExecuteGlow(name) or ns.GetExecuteSoundValue(name)) and Known(name) then
				watched = true
			end
		end
	end
	if watched ~= execWatched then
		execWatched = watched
		SetExecuteEvents(watched)
	end
	ExecuteLook()
end

pcall(execEvents.RegisterEvent, execEvents, "PLAYER_ENTERING_WORLD")
pcall(execEvents.RegisterEvent, execEvents, "SPELLS_CHANGED")
execEvents:SetScript("OnEvent", function(_, event)
	if event == "PLAYER_ENTERING_WORLD" or event == "SPELLS_CHANGED" then
		ns.RefreshExecuteAlerts()
		-- A class file with no execute list never gets one: the class
		-- files register at load, before the first PLAYER_ENTERING_WORLD,
		-- and a spell you learn or a respec does not change the list.
		-- So that class stops listening.
		if ns.ClassToken() and #ns.ExecuteSpells() == 0 then
			pcall(execEvents.UnregisterEvent, execEvents, "PLAYER_ENTERING_WORLD")
			pcall(execEvents.UnregisterEvent, execEvents, "SPELLS_CHANGED")
		end
		return
	end
	-- A new target: what was usable on the last one counts for nothing.
	if event == "PLAYER_TARGET_CHANGED" then wipe(execOnHere) end
	ExecuteSoon()
end)

-- A new scan fills the HUD's list in place: the icons may hold another
-- rank, so their IDs are read again (as in Timers/DebuffWatch.lua).
if ns.HUDini and type(ns.HUDini.Scan) == "function" then
	hooksecurefunc(ns.HUDini, "Scan", function() -- locale: skip a method name
		execIconAt = nil
		ExecuteSoon()
	end)
end

-- For /hud debug api: each execute spell and what the game says now.
-- locale: skip a debug report (/hud debug api), in English
local function Report(out, Mark)
	local names = ns.ExecuteSpells()
	if #names == 0 then
		out("  Execute spells                        none")
		return
	end
	local target = ExecuteTarget()
	out("  Execute spells, target fits           " .. (target == nil and "cannot tell" or Mark(target)))
	for _, name in ipairs(names) do
		local id = Known(name)
		local line = "    " .. name .. ": known " .. Mark(id) .. ", usable glow " .. Mark(ns.GetExecuteGlow(name))
			.. ", sound " .. ns.GetExecuteSound(name)
		if id and C_Spell and C_Spell.IsSpellUsable then
			local ok, usable, noPower = pcall(C_Spell.IsSpellUsable, id)
			local function Show(v)
				if not ok then return "error" end
				if IsSecret(v) then return "secret" end
				return tostring(v)
			end
			line = line .. ", IsSpellUsable " .. Show(usable) .. " " .. Show(noPower)
		end
		local now = "not asked"
		if id then
			local v = ExecuteNow(id)
			if v == nil then
				now = "cannot tell"
			elseif v == "power" then
				now = "power only (kept on only after a usable on this target)"
			else
				now = v and "on" or "off"
			end
		end
		out(line .. ", now " .. now .. ", last " .. tostring(execLast[name]))
	end
end
-- locale: end
Alerts.OnReport(Report)
