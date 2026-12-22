--[[--------------------------------------------------------------------------
	HUDini - Buff watch plan

	Which buffs the game watches for you in a fight, with which spell IDs, and
	in what order. BuffWatch.lua makes the watches.
----------------------------------------------------------------------------]]

local ADDON, ns = ...

local HUDini = ns.HUDini
local Plain = ns.Plain
local Auras = ns.Auras
local AuraNamesFor, DropNotToKeep, FightIconID, FightNames = ns.AuraNamesFor, Auras.DropNotToKeep, Auras.FightIconID, Auras.FightNames
local IsState, KEEP_UP, KeepUpNames, KnownIDs = ns.IsStateBuff, ns.KEEP_UP_KEY, Auras.KeepUpNames, Auras.KnownIDs
local NOT_IN_FIGHT, NoPetFor, NotInFightNames, SHIELD = ns.NOT_IN_FIGHT_KEY, Auras.NoPetFor, Auras.NotInFightNames, ns.SHIELD_KEY

-- The client's ID for a name, kept once found, so a watch's IDs never
-- change because the game did not answer once. A new rank changes the
-- answer: SPELLS_CHANGED clears it.
local nameIDs = {}
local function NameID(name)
	if nameIDs[name] == nil then
		local ok, id = pcall(ns.SpellID, name)
		if ok and type(id) == "number" then nameIDs[name] = id end
	end
	return nameIDs[name]
end
local function ClearNameIDs() nameIDs = {} end
Auras.ClearNameIDs = ClearNameIDs

-- The formQuiet forms' spell IDs, as a set and a key, or nil: the IDs read
-- from your buffs, and the client's ID for each name. A watch takes them
-- with its own IDs (WantedWatches), so in a fight one of these forms on you
-- cuts its red icon away as its buff would: no Lua runs then. Not its
-- sound: that stays on the buff's own IDs.
local function QuietIDs()
	local known = KnownIDs()
	local set, list = {}, {}
	local function Add(id)
		if type(id) == "number" and not set[id] then
			set[id] = true
			list[#list + 1] = id
		end
	end
	for _, name in ipairs(KeepUpNames(ns.ClassDefault("formQuiet"))) do
		for id in pairs(known[name] or {}) do Add(id) end
		-- NameID: one nil answer (a loading screen) must not drop the form
		-- and re-arm the watch with no include before a pull.
		Add(NameID(name))
	end
	if #list == 0 then return nil end
	table.sort(list)
	return set, table.concat(list, " ")
end

-- The IDs of a group's names, as a set and a key. At least one name must
-- have an ID read from your buffs: that proves the buff's ID. A name with
-- none adds the client's ID for its name (Ice Armor you never cast), or is
-- left out when the client gives no ID for the name
-- (TICK-0205). nil when no name has a read ID.
local function WatchIDs(names)
	local known = KnownIDs()
	local set, list, read = {}, {}, false
	local function Add(id)
		if not set[id] then
			set[id] = true
			list[#list + 1] = id
		end
	end
	for _, name in ipairs(names) do
		local any = false
		for id in pairs(known[name] or {}) do
			any, read = true, true
			Add(id)
		end
		if not any then
			local id = NameID(name)
			if id then Add(id) end
		end
	end
	if not read then return nil end
	table.sort(list)
	return set, table.concat(list, " ")
end

-- The buffs to watch now, in order: the alerts' own lists and settings.
-- A buff group where one buff counts for all (the Mage armors, a Paladin's
-- auras) gets one watch, not one for each learned member: each would be on
-- the same IDs and show its own red icon in a fight (TICK-0222). The
-- member on your bars owns it, else the first by name, as for the alert's
-- own icon out of a fight (ns.UpdateBuffMissing).
-- A buff B is covered by a watch formed before it only when every name of
-- that watch also counts for B: then B off means each of them is off, so
-- the watch shows. A buff that only shares a name (A counts B, B does not
-- count A) keeps a watch of its own. A buff with no read ID forms no watch,
-- so it covers nothing. The combat buff list comes last, and stops before
-- this when one of its names is a learned buff, so it neither covers nor is
-- covered here.
local function WatchCovers(ownerNames, names)
	local mine = {}
	for _, name in ipairs(names) do mine[name] = true end
	for _, name in ipairs(ownerNames) do
		if not mine[name] then return false end
	end
	return true
end
Auras.WatchCovers = WatchCovers

local function WantedWatches()
	local db = HUDiniDB
	local want, taken, covered = {}, {}, {}
	if not (db and db.showHealth) then return want, covered end
	local function Add(key, names, iconID, dim)
		if taken[key] then return end
		taken[key] = true
		for _, wnt in ipairs(want) do
			if WatchCovers(wnt.names, names) then
				covered[key] = wnt.key
				return
			end
		end
		local set, idKey = WatchIDs(names)
		if set then
			want[#want + 1] = { key = key, names = names, set = set, idKey = idKey,
				iconID = iconID, dim = dim }
		end
	end
	if db.warnOwnBuff then
		local learned = ns.ClassDB().buffSpells or {}
		DropNotToKeep(learned)
		for _, e in ipairs(HUDini.spells) do
			local source = e.spellID and not e.itemID and Plain(C_Spell.GetSpellName(e.spellID))
			-- TICK-0192: no watch for a pet buff with no live pet out. A
			-- watch changes only out of a fight: one armed before it stays.
			if type(source) == "string" and learned[source] and not IsState(source, e.spellID)
					and not NoPetFor(source) then
				Add(source, AuraNamesFor(source), e.spellID)
			end
		end
		local rest = {}
		for source in pairs(learned) do
			if not taken[source] then rest[#rest + 1] = source end
		end
		table.sort(rest)
		for _, source in ipairs(rest) do
			local id = ns.SpellID(source)
			if id and IsPlayerSpell and IsPlayerSpell(id) and not NoPetFor(source) then
				Add(source, AuraNamesFor(source), id)
			end
		end
	end
	if db.warnKeepUp then
		local names = KeepUpNames(ns.ClassValue("keepUp"))
		local iconID
		for _, name in ipairs(names) do
			-- A keep-up buff that is a learned buff has its own watch, or
			-- the watch that covers it (Alerts/BuffIcons.lua OwnBuffCovers): one icon
			-- is enough.
			if taken[name] then
				iconID = nil
				break
			end
			local id = ns.SpellID(name)
			if not iconID and id and IsPlayerSpell and IsPlayerSpell(id) then iconID = id end
		end
		if iconID then Add(KEEP_UP, names, iconID, true) end
		-- TICK-0196: the other way round, so not through Add: no cover.
		-- Your combat buff set to None: no keep-up role, so none of this.
		local notIn = #names > 0 and NotInFightNames() or {}
		local fightID = #notIn > 0 and FightIconID(FightNames(notIn))
		local set, idKey = nil, nil
		if fightID then set, idKey = WatchIDs(notIn) end
		if set then
			-- The keep-up watch's spot when each name is one of its names:
			-- then the two icons never show at once.
			local keep
			for _, wnt in ipairs(want) do
				if wnt.key == KEEP_UP then keep = wnt end
			end
			local share = keep ~= nil and WatchCovers(notIn, keep.names)
			-- A keep-up icon whose list leaves them out shows anyway while one
			-- is on (a Hunter has one aspect on at a time): a second icon
			-- would tell nothing more.
			if keep == nil or share then
				want[#want + 1] = { key = NOT_IN_FIGHT, names = notIn, set = set, idKey = idKey,
					iconID = fightID, dim = true, inverse = true, share = share }
			end
		end
	end
	-- The shield list (TICK-0260): its own watch, the same way as the
	-- combat buff list. A shield that is a learned buff has its own watch.
	if db.warnShield and not ns.KeepUpHasShield() then
		local names = KeepUpNames(ns.ClassValue("shield"))
		local iconID
		for _, name in ipairs(names) do
			if taken[name] then
				iconID = nil
				break
			end
			local id = ns.SpellID(name)
			if not iconID and id and IsPlayerSpell and IsPlayerSpell(id) then iconID = id end
		end
		if iconID then Add(SHIELD, names, iconID, true) end
	end
	-- TICK-0197: a formQuiet form on you counts as the buff for the icon
	-- (show), never for the sound (set). Not an inverse watch: it shows
	-- while its buff is on.
	local quiet, quietKey = QuietIDs()
	if quiet then
		for _, wnt in ipairs(want) do
			if not wnt.inverse then
				local show = {}
				for id in pairs(wnt.set) do show[id] = true end
				for id in pairs(quiet) do show[id] = true end
				wnt.show, wnt.idKey = show, wnt.idKey .. " / " .. quietKey
			end
		end
	end
	return want, covered
end

-- Alerts/'s order (LEFT_ORDER): the keep-up list first, then the shield
-- list (TICK-0260), then your own buffs; no more than this client can make.
local function WatchOrder(most)
	local found, covered = WantedWatches()
	local want = {}
	for _, wnt in ipairs(found) do
		if wnt.key == KEEP_UP then want[#want + 1] = wnt end
	end
	for _, wnt in ipairs(found) do
		if wnt.key == NOT_IN_FIGHT then want[#want + 1] = wnt end
	end
	for _, wnt in ipairs(found) do
		if wnt.key == SHIELD then want[#want + 1] = wnt end
	end
	for _, wnt in ipairs(found) do
		if wnt.key ~= KEEP_UP and wnt.key ~= NOT_IN_FIGHT and wnt.key ~= SHIELD and #want < most then
			want[#want + 1] = wnt
		end
	end
	while #want > most do table.remove(want) end
	-- Each watch's spot left of the bar (1 is by the bar). The not-in-fight
	-- watch takes the keep-up watch's spot when it shares it.
	local spot, keepSpot = 0, nil
	for _, wnt in ipairs(want) do
		if wnt.share and keepSpot then
			wnt.spot = keepSpot
		else
			spot = spot + 1
			wnt.spot = spot
		end
		if wnt.key == KEEP_UP then keepSpot = wnt.spot end
	end
	return want, covered
end
Auras.WatchOrder = WatchOrder
