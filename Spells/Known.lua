--[[--------------------------------------------------------------------------
	HUDini - Known spells

	Whether you, or the pet you have out, know a spell.
----------------------------------------------------------------------------]]

local ADDON, ns = ...

local Plain = ns.Plain

-- True when your pet out now knows the spell (a Felhunter's Spell Lock).
-- IsSpellKnown(id, true) asks the pet's spellbook.
local function PetKnows(id)
	local IsSpellKnown = _G.IsSpellKnown
	if not IsSpellKnown then return false end
	local ok, known = pcall(IsSpellKnown, id, true)
	return ok and Plain(known) == true
end

-- Enum.SpellBookItemType. A FutureSpell is one the pet has not learned
-- yet. A PetAction has no spellID: its actionID is a petActionID with the
-- spell ID in the low 24 bits (warcraft.wiki.gg, GetSpellBookItemInfo).
local function ItemType(key, fallback)
	local t = Enum and Enum.SpellBookItemType
	return t and t[key] or fallback
end
ns.SpellItemType = ItemType

-- The spell ID of one pet spellbook entry. nil when it is not learned;
-- nil, true when the game hides what it is.
local function ReadPetItem(info)
	local itemType = Plain(info.itemType)
	if itemType == nil then return nil, true end
	if itemType == ItemType("FutureSpell", 2) then return nil end
	local id = Plain(info.spellID)
	if id == nil and ns.IsSecret(info.spellID) then return nil, true end
	if id == nil and itemType == ItemType("PetAction", 3) then
		local action = Plain(info.actionID)
		if type(action) ~= "number" then return nil, true end
		id = action % 0x1000000
	end
	if type(id) == "number" and id > 0 then return id end
	return nil
end

local function ReadName(info) return info.name end

-- A pet spell by name, from the pet's spellbook: the game may not find a
-- pet spell's ID by name. nil with no pet out. The answer is kept for each
-- name until the pet or its spells change (the events at the
-- end of this file), but only when the walk could read the whole book: a book not
-- loaded yet, or hidden in combat, is asked again next time.
local petCache = {}

-- The spell ID, or nil. A second value true: the book could not be read.
local function WalkPetBook(name)
	local book = _G.C_SpellBook
	local bank = Enum and Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Pet
	if not (book and book.HasPetSpells and book.GetSpellBookItemInfo and bank) then return nil, true end
	local ok, count = pcall(book.HasPetSpells)
	count = ok and Plain(count) or nil
	if type(count) ~= "number" then return nil, true end
	local unsure = false
	for i = 1, count do
		local okInfo, info = pcall(book.GetSpellBookItemInfo, i, bank)
		if not (okInfo and type(info) == "table") then
			unsure = true
		else
			local okName, itemName = pcall(ReadName, info)
			itemName = okName and Plain(itemName) or nil
			if itemName == nil then
				unsure = true
			elseif itemName == name then
				local okID, id, hidden = pcall(ReadPetItem, info)
				if okID and id then return id end
				if not okID or hidden then unsure = true end
			end
		end
	end
	return nil, unsure
end

local function PetSpellID(name)
	local cached = petCache[name]
	if cached ~= nil then return cached or nil end
	local id, unsure = WalkPetBook(name)
	if id or not unsure then petCache[name] = id or false end
	return id
end

-- The ID of a spell you or your pet know, by name or ID, or nil. Any pet
-- counts, a mind-controlled mob too: you can cast its spells from the pet
-- bar while you control it.
function ns.KnownSpell(spell)
	local id = ns.SpellID(spell)
	if id and IsPlayerSpell and IsPlayerSpell(id) then return id end
	if id and PetKnows(id) then return id end
	if type(spell) == "string" and spell ~= "" then return PetSpellID(spell) end
	return nil
end

-- A new pet, or new pet spells: walk the pet spellbook again.
local events = CreateFrame("Frame")
pcall(events.RegisterEvent, events, "SPELLS_CHANGED")
pcall(events.RegisterEvent, events, "PET_BAR_UPDATE")
pcall(events.RegisterUnitEvent, events, "UNIT_PET", "player")
events:SetScript("OnEvent", function() wipe(petCache) end)
