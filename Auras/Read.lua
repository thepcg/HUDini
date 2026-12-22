--[[--------------------------------------------------------------------------
	HUDini - Reading auras

	Matching goes by name, not spell ID. Every rank of a spell shares one name
	with the buff it puts on you, so one rule covers them all, and it does not
	care that Forever's spell IDs differ from Retail's.

		spell icon -> the spell's own name
		item icon  -> the spell the item casts when used ("Food", "Drink")
		then       -> extra names: shared and class pairings (ns.AuraMapFor,
		              Spells/), then your own HUDiniDB.auraMap

	Secrets: auras can be secret in combat, and reading one then throws. Every
	read in this folder sits in a pcall.
----------------------------------------------------------------------------]]

local ADDON, ns = ...

local Plain = ns.Plain
local Auras = ns.Auras or {}
ns.Auras = Auras

--------------------------------------------------------------------------------
-- Which buff names belong to an icon
--------------------------------------------------------------------------------

local function SourceName(entry)
	if entry.spellID then
		return C_Spell.GetSpellName(entry.spellID)
	end
	if entry.itemID and C_Item.GetItemSpell then
		return (C_Item.GetItemSpell(entry.itemID))
	end
	return nil
end

local function AddNames(list, seen, names)
	if not names then return end
	for _, name in ipairs(names) do
		if not seen[name] then
			seen[name] = true
			list[#list + 1] = name
		end
	end
end

-- Every buff name that counts for one spell or item name: its own, the
-- shared and class pairings, then yours.
local function AuraNamesFor(source)
	local list, seen = {}, {}
	AddNames(list, seen, { source })
	AddNames(list, seen, ns.AuraMapFor(source))
	AddNames(list, seen, HUDiniDB.auraMap and HUDiniDB.auraMap[source])
	return list
end

ns.AuraNamesFor = AuraNamesFor

-- Built once per scan and kept on the entry.
local function AuraNames(entry)
	if entry.auraNames then return entry.auraNames end

	local source = Plain(SourceName(entry))
	-- Item data can arrive late. Only keep a list that found its source.
	if not source then return {} end
	entry.auraNames = AuraNamesFor(source)
	return entry.auraNames
end

ns.AuraNames = AuraNames

--------------------------------------------------------------------------------
-- Reading your buffs
--------------------------------------------------------------------------------

local AurasHidden = ns.AurasHidden

-- How long each buff lasts, by its name, as last read while your auras
-- read (TICK-0135). A fight hides your auras, so a buff cast in it has no
-- time HUDini can read: OnCast gives it this one, from the cast.
local lasts = {}
Auras.lasts = lasts

local function NoteLength(name, data)
	local ok, length = pcall(function() return data.duration end)
	length = ok and Plain(length) or nil
	if type(length) == "number" and length > 0 then lasts[name] = length end
end

-- The aura's instance ID and data, false when you surely do not have it, or
-- nil when the game will not say. Not found while your auras are hidden is
-- "will not say".
local function FindAura(name)
	local ok, data = pcall(C_UnitAuras.GetAuraDataBySpellName, "player", name, "HELPFUL")
	if not ok then return nil end
	if data == nil then
		if AurasHidden() then return nil end
		return false
	end

	local okID, id = pcall(function() return data.auraInstanceID end)
	if not okID then return nil end
	NoteLength(name, data)
	return Plain(id), data
end
Auras.FindAura = FindAura

local function ShowTime(f, instanceID)
	local ok, duration = pcall(C_UnitAuras.GetAuraDuration, "player", instanceID)
	if not (ok and duration) then return false end
	if not pcall(f.buff.SetCooldownFromDurationObject, f.buff, duration) then return false end
	f.castTime = nil
	f.buff:Show()
	return true
end
Auras.ShowTime = ShowTime

local function ClearTime(f)
	f.castTime = nil
	if f.buff.Clear then f.buff:Clear() end
	f.buff:Hide()
end
Auras.ClearTime = ClearTime

-- A buff's charges (its stack count, the game's "applications") on its
-- icon, bottom right, where the game puts a stack count (TICK-0148). The
-- game makes the text: GetAuraApplicationDisplayCount gives "" under the
-- minimum. Minimum 1: the last charge shows, and a buff with no charges (0)
-- shows nothing. A restricted aura gives a secret string; SetText takes it
-- as it is, and nothing here compares or joins it. An item's icon keeps
-- that spot for the item count (HUD/IconState.lua UpdateCounts), so it gets none.
local function ChargesText(f)
	if not f.charges then
		f.charges = f:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
		f.charges:SetPoint("BOTTOMRIGHT", -1, 2)
		f.charges:SetJustifyH("RIGHT")
	end
	return f.charges
end

local function ClearCharges(f)
	if f.charges then f.charges:SetText("") end
end
Auras.ClearCharges = ClearCharges

-- A client without the call: the count, only when it reads plain. A read
-- that fails leaves the last text, as ShowTime leaves the last time.
local function ShowCharges(f, instanceID, data)
	local text
	local get = C_UnitAuras.GetAuraApplicationDisplayCount
	if type(get) == "function" then
		local ok, count = pcall(get, "player", instanceID, 1)
		if not ok then return end
		text = count
	else
		local ok, count = pcall(function() return data.applications end)
		count = ok and Plain(count) or nil
		text = (type(count) == "number" and count >= 1) and tostring(count) or ""
	end
	pcall(ChargesText(f).SetText, ChargesText(f), text)
end
Auras.ShowCharges = ShowCharges
