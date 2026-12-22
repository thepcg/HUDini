--[[--------------------------------------------------------------------------
	HUDini - Class resource

	Picks what the class resource bar counts. ResourceBar.lua draws it.
----------------------------------------------------------------------------]]

local ADDON, ns = ...

local Plain = ns.Plain
local bars = ns.HUDini.bars
local Bars = ns.Bars
local DisplayPower, DressArt, IsLightning = ns.DisplayPower, Bars.DressArt, Bars.IsLightning

--------------------------------------------------------------------------------
-- The class resource bar
--
-- The class profile names the resource (Spells/), one of three kinds:
--
--     { aura = "Name", max = 5 }                  stacks of a buff on you
--     { power = "ComboPoints", onlyWith = "ENERGY" }  a power type; onlyWith
--                                                  limits it to one form
--     { { aura = "A", max = 5 }, { aura = "B", max = 3 } }  a list: the
--                                                  first buff on you
--     { aura = "A", max = 5, prefer = true }      in a list: wins while it
--                                                  is yours to get (below)
--     { aura = "A", max = 4, filter = "HARMFUL" } stacks of a debuff on you
--
-- A class without one gets no resource bar at all. A buff from the class
-- file counts only while it is on you or you know its spell (TICK-0199):
-- a low-level character, or a Mage with no Arcane Blast, gets no empty
-- bar. A buff you picked on the Your class page always counts: HUDini saw
-- it stack on you.
--
-- The first attempt went through 12.1's AuraContainer and SetApplicationBar,
-- and moved an addon bar into the AuraButton. The game refuses that move
-- ("Reparenting disallowed as child object would inherit forbidden
-- aspects"). A bar made as the button's own child works: "The resource bar
-- in a fight" below takes that road, in a fight only.
--
-- SenseiClassResourceBar showed the short way. Just read the aura:
--
--     local data = C_UnitAuras.GetAuraDataBySpellName("player", name, "HELPFUL")
--     local stacks = data and data.applications
--
-- data is a plain table, so testing it is safe. applications may be secret,
-- so it never gets read, compared, or defaulted with "or". It goes straight
-- into StatusBar:SetValue, which is built to swallow a secret.
--------------------------------------------------------------------------------

-- The name of the class file's buff picked last while your auras read: a
-- fight hides them, so the pick then stays as it was (TICK-0199). A name,
-- not the entry: on another client the class file's value may be a new
-- table at each ask. Known limit: a shield swapped in a fight shows at the
-- fight's end.
local resPick

-- The preferred buffs (prefer = true) seen on you since login, by name.
local resSeen = {}

-- Talent ranks by name, asked once until your spells or talents change:
-- a number, or false when this client does not tell.
local talentRanks = {}

-- The talents changed: ask each rank again. After a respec, forget too
-- which preferred buffs were seen.
function Bars.ForgetTalents(respec)
	talentRanks = {}
	if respec then resSeen = {} end
end

-- Bars.IDsKnown(name): true when the slot of this resource buff has a spell
-- ID to match (ResourceBar.lua).

-- True when you know the spell of this name (its ID by name, then
-- IsPlayerSpell).
local function KnowsSpell(name)
	local ok, id = pcall(ns.SpellID, name)
	if not ok or type(id) ~= "number" then return false end
	return IsPlayerSpell and IsPlayerSpell(id) and true or false
end

-- The filter an entry's aura is read with (TICK-0238): "HARMFUL" for a
-- debuff (Arcane Blast on TBC and Wrath), else "HELPFUL".
local function ResourceFilter(e)
	return e.filter == "HARMFUL" and "HARMFUL" or "HELPFUL" -- locale: skip a filter
end
Bars.ResourceFilter = ResourceFilter

-- The rank of the talent of this name, or nil when this client does not
-- tell. Classic's talent API: GetTalentInfo(tab, index) answers the name
-- first and the rank fifth. A talent with no spell ID by name (Maelstrom
-- Weapon) is found this way. Another shape of answer (a number first) is
-- not this API, so no rank.
-- Talent data not loaded yet (no tab, no talent) is asked again next time;
-- an answer with talents and none of this name is kept.
local function TalentRank(name)
	local kept = talentRanks[name]
	if kept ~= nil then return kept or nil end
	local tabs, count, info = _G.GetNumTalentTabs, _G.GetNumTalents, _G.GetTalentInfo
	if not (tabs and count and info) then return nil end
	local okTabs, nTabs = pcall(tabs)
	nTabs = okTabs and Plain(nTabs) or nil
	if type(nTabs) ~= "number" then return nil end
	local asked = 0
	for t = 1, nTabs do
		local okN, n = pcall(count, t)
		n = okN and Plain(n) or nil
		for i = 1, type(n) == "number" and n or 0 do
			asked = asked + 1
			local ok, tName, _, _, _, rank = pcall(info, t, i)
			if ok and type(tName) == "string" and Plain(tName) == name then
				rank = Plain(rank)
				talentRanks[name] = type(rank) == "number" and rank or false
				return talentRanks[name] or nil
			end
		end
	end
	if asked > 0 then talentRanks[name] = false end
	return nil
end

-- True when a preferred entry's buff is yours to get, with it not on you:
-- you know its spell, or its talent has a rank. With no talent answer: it
-- was on you since login (a proc buff with no spell ID by name). Never
-- before its slot has a spell ID: in a fight the slot gives the count, and
-- with no ID it counts 0 for the whole fight. Maelstrom Weapon has no ID
-- by name on Forever: its ID comes from a read on you (LearnResourceID),
-- and until then the earlier pick stays.
local function Preferred(e)
	if not Bars.IDsKnown(e.aura) then return false end
	if KnowsSpell(e.aura) then return true end
	local rank = TalentRank(e.aura)
	if rank ~= nil then return rank > 0 end
	return resSeen[e.aura] == true
end

-- The class file's entry at the last ask out of combat lockdown, false for
-- none; nil before the first ask. In lockdown the answer stays this one: a
-- spell learned at a level-up mid fight (SPELLS_CHANGED) would add the
-- resource row and move the rows, while the secure click buttons stay in
-- their slots until the fight ends (Bars/Clicks.lua). The fight's end asks
-- again (PLAYER_REGEN_ENABLED -> ns.UpdateBars -> ns.UpdateResource), and
-- the layout then follows. In lockdown no aura or spell is read at all.
local resLaid

-- One entry of the class file's resource (a list or a single entry): a
-- preferred entry on you or yours to get (TICK-0238), else the first buff
-- on you, read while your auras read; in a fight the last pick; else the
-- first you know. A power entry always counts. nil: none. The read's
-- answer is a plain table or nil, never a count, so testing it is safe.
local function PickEntry(r)
	local list = (r.aura or r.power) and { r } or r
	local hidden = ns.AurasHidden()
	if hidden then
		for _, e in ipairs(list) do
			if type(e) == "table" and e.aura ~= nil and e.aura == resPick then return e end
		end
	end
	local function OnYou(e)
		if hidden or not (C_UnitAuras and C_UnitAuras.GetAuraDataBySpellName) then return false end
		local ok, data = pcall(C_UnitAuras.GetAuraDataBySpellName, "player", e.aura, ResourceFilter(e))
		return ok and data ~= nil
	end
	-- An Enhancement Shaman in Lightning Shield counts Maelstrom Weapon.
	for _, e in ipairs(list) do
		if type(e) == "table" and e.prefer == true and type(e.aura) == "string" then
			local on = OnYou(e)
			if on then resSeen[e.aura] = true end
			if on or Preferred(e) then
				if not hidden then resPick = e.aura end
				return e
			end
		end
	end
	local known
	for _, e in ipairs(list) do
		if type(e) == "table" then
			if e.power then
				known = known or e
				if not hidden then break end
			elseif type(e.aura) == "string" then
				if OnYou(e) then
					resPick = e.aura
					return e
				end
				if not known and KnowsSpell(e.aura) then known = e end
			end
		end
	end
	if not hidden then resPick = known and known.aura end
	return known
end

-- PickEntry, held as it was in combat lockdown (resLaid).
local function ClassEntry(r)
	if resLaid ~= nil and InCombatLockdown and InCombatLockdown() then
		return resLaid or nil
	end
	local e = PickEntry(r)
	resLaid = e or false
	return e
end

-- The class's resource right now, or nil. A power resource tied to one form
-- (a druid's combo points, onlyWith = "ENERGY") only counts in that form.
local function Resource()
	local r = ns.ClassValue("resource")
	if type(r) ~= "table" then return nil end
	if HUDiniDB and ns.ClassDB().resource == nil then
		r = ClassEntry(r)
		if not r then return nil end
	end
	if r.aura then return r end
	if r.power and Enum.PowerType and Enum.PowerType[r.power] then
		if r.onlyWith then
			local _, token = DisplayPower()
			if token ~= r.onlyWith then return nil end
		end
		return r
	end
	return nil
end
Bars.Resource = Resource

-- True while your class resource is Lightning Shield: the same answer the
-- bar's art takes (IsLightning), so the Options tooltip and the bar never
-- disagree (TICK-0231).
function ns.ResourceIsLightning()
	return IsLightning(Resource())
end

-- The resource the bar shows now: { aura, max } or { power, onlyWith }, or
-- nil (TICK-0199). For Options and the looks list, which should not read
-- the class file's list themselves.
function ns.ClassResource()
	return Resource()
end

-- The class file's entry the bar would show with Class default picked:
-- on you, else known; a power entry always. nil: you know none yet.
function ns.ClassFileResource()
	local r = ns.ClassDefault("resource")
	if type(r) ~= "table" then return nil end
	return ClassEntry(r)
end

-- How many pips: the class file's max, else the game's own maximum.
local function ResourcePips(r)
	if r.max then return r.max end
	if r.power then
		local most = Plain(UnitPowerMax("player", Enum.PowerType[r.power]))
		if most and most > 0 then return most end
	end
	return 5
end
Bars.ResourcePips = ResourcePips

Bars.DressBarArt = function()
	local bar, r = bars.resource, Resource()
	if bar and r then DressArt(bar, IsLightning(r), bar:GetWidth(), ResourcePips(r)) end
end

-- The bar shows only when you want it and your class has a resource.
local function ShowResource()
	return HUDiniDB.showResource and Resource() ~= nil
end
Bars.ShowResource = ShowResource

ns.On("CLASS_RESOURCE", function() return ns.ClassFileResource() end)
