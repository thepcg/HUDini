--[[--------------------------------------------------------------------------
	HUDini - Spell ID check

	/hud debug ids: a tool for a bug report. Players do not need it.
----------------------------------------------------------------------------]]

local ADDON, ns = ...

local Class = ns.Class
local EnglishClient, SPELL_IDS, profiles = ns.EnglishClient, ns.SPELL_IDS, Class.profiles

--------------------------------------------------------------------------------
-- /hud debug ids (TICK-0024)
--
-- On an English client, checks each ID against its enUS name, then looks
-- for the ID of each name that is wrong or has none: first the rank you
-- know, then every spell ID up to SPELL_SCAN.to, a few thousand per frame.
-- The result goes to HUDiniDB.spellIDReport, readable after a /reload.
--------------------------------------------------------------------------------

ns.SPELL_SCAN = { to = 1500000, step = 10000 }

-- Every spell name in a class file. Not the tokens (powers, debuff types).
local function ProfileSpells(p)
	local out, seen = {}, {}
	local function Add(v)
		if type(v) == "string" and v ~= "" and not seen[v] then
			seen[v] = true
			out[#out + 1] = v
		end
	end
	local function AddAll(v)
		if type(v) == "table" then
			for _, x in ipairs(v) do Add(x) end
		else
			Add(v)
		end
	end
	AddAll(p.interrupt)
	if type(p.dispel) == "table" then
		for _, x in pairs(p.dispel) do Add(x) end
	end
	if type(p.purge) == "table" then Add(p.purge.spell) else Add(p.purge) end
	AddAll(p.keepUp)
	AddAll(p.shield) -- TICK-0260
	if type(p.resource) == "table" then
		if p.resource.aura or p.resource.power then
			Add(p.resource.aura)
		else
			for _, e in ipairs(p.resource) do
				if type(e) == "table" then Add(e.aura) end
			end
		end
	end
	if type(p.auraMap) == "table" then
		for k, list in pairs(p.auraMap) do
			Add(k)
			AddAll(list)
		end
	end
	AddAll(p.weaponBuff)
	AddAll(p.readyAlert)
	AddAll(p.execute) -- TICK-0280
	AddAll(p.notPull) -- TICK-0282
	AddAll(p.trackBuff) -- TICK-0204
	AddAll(p.notInFight) -- TICK-0196
	AddAll(p.formQuiet) -- TICK-0197
	AddAll(p.formQuietSound)
	if type(p.tankBuff) == "table" then -- TICK-0208
		Add(p.tankBuff.buff)
		AddAll(p.tankBuff.with)
	end
	if type(p.pet) == "table" then -- TICK-0192
		Add(p.pet.revive)
		AddAll(p.pet.call)
		Add(p.pet.feed)
		AddAll(p.pet.sacrifice)
		AddAll(p.pet.buffs)
	end
	if type(p.missingItem) == "table" then
		for _, row in ipairs(p.missingItem) do
			if type(row) == "table" then
				Add(row.make)
				AddAll(row.needs)
				Add(row.buff)
			end
		end
	end
	table.sort(out)
	return out
end

-- The client's name for a spell ID, or nil.
local function SpellNameOf(id)
	if not (C_Spell and C_Spell.GetSpellName) then return nil end
	local ok, name = pcall(C_Spell.GetSpellName, id)
	name = ok and ns.Plain(name) or nil
	return type(name) == "string" and name or nil
end

local scanning = false

-- say prints with the HUDini tag, out prints a plain line.
function ns.CheckSpellIDs(say, out)
	if scanning then return say(ns.Text("debug.idsRunning")) end
	if not EnglishClient() then
		return say(ns.Text("debug.idsEnglish"))
	end

	-- { where, name, id }: the shared names, then each class file's own.
	local rows = {}
	for name, id in pairs(SPELL_IDS) do rows[#rows + 1] = { "shared", name, id } end
	for token, p in pairs(profiles) do
		local ids = type(p.ids) == "table" and p.ids or {}
		for _, name in ipairs(ProfileSpells(p)) do
			if ids[name] or not SPELL_IDS[name] then rows[#rows + 1] = { token, name, ids[name] } end
		end
	end
	table.sort(rows, function(a, b)
		if a[1] ~= b[1] then return a[1] < b[1] end
		return a[2] < b[2]
	end)

	local report = {
		at = date("%Y-%m-%d %H:%M:%S"), locale = GetLocale and GetLocale(),
		checked = 0, match = 0, wrong = {}, noID = {}, found = {}, notFound = {},
	}
	local want, left = {}, 0
	local function Want(name)
		if not want[name] then want[name], left = true, left + 1 end
	end
	for _, r in ipairs(rows) do
		local where, name, id = r[1], r[2], r[3]
		local key = where .. ": " .. name
		if id then
			report.checked = report.checked + 1
			local got = SpellNameOf(id)
			if got == name then
				report.match = report.match + 1
			else
				report.wrong[#report.wrong + 1] = ("%s: %d is %s"):format(key, id, got or "no spell") -- locale: skip a debug line
				Want(name)
			end
		else
			report.noID[#report.noID + 1] = key
			Want(name)
		end
	end

	say(("Spell IDs: %d of %d match their enUS name."):format(report.match, report.checked)) -- locale: skip a debug line
	for _, line in ipairs(report.wrong) do out("  " .. line) end
	if #report.noID > 0 then say(("%d class file names have no ID."):format(#report.noID)) end -- locale: skip a debug line

	-- The rank you know, by name: cheap, and the right spell.
	for name in pairs(want) do
		local id = ns.SpellID(name)
		if id and SpellNameOf(id) == name then
			report.found[name] = id
			left = left - 1
		end
	end

	local function Finish()
		scanning = false
		local names = {}
		for name in pairs(want) do names[#names + 1] = name end
		table.sort(names)
		for _, name in ipairs(names) do
			local id = report.found[name]
			if id then
				out(("  %s = %d"):format(name, id))
			else
				report.notFound[#report.notFound + 1] = name
			end
		end
		if #report.notFound > 0 then
			say(("No spell ID has these names: %s."):format(table.concat(report.notFound, ", "))) -- locale: skip a debug line
		end
		if HUDiniDB then
			HUDiniDB.spellIDReport = report
			say(ns.Text("debug.saved"))
		end
	end

	if left == 0 then return Finish() end
	say(ns.Text("debug.idsLooking", left))
	scanning = true
	local from = 1
	local function Step()
		local scan = ns.SPELL_SCAN
		local to = math.min(from + scan.step - 1, scan.to)
		for id = from, to do
			local name = SpellNameOf(id)
			if name and want[name] and not report.found[name] then
				report.found[name] = id
				left = left - 1
			end
		end
		from = to + 1
		if left <= 0 or from > scan.to then return Finish() end
		C_Timer.After(0, Step)
	end
	C_Timer.After(0, Step)
end

ns.AddDebugTool("ids", 5, "debug.ids", function() ns.CheckSpellIDs(ns.Say, ns.Detail) end)
