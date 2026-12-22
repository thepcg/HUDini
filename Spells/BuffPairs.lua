--[[--------------------------------------------------------------------------
	HUDini - Buff pairs

	Icons whose buff has another name.
----------------------------------------------------------------------------]]

local ADDON, ns = ...

local Class = ns.Class
local Localize = Class.Localize

--------------------------------------------------------------------------------
-- Buff pairings every class shares
--
-- A single-target buff and its group version cover each other, so a group
-- buff from someone else still lights your single-target icon. enUS names.
--------------------------------------------------------------------------------

-- locale: skip the game's spell names
local SHARED_AURA_MAP_EN = {
	-- Eating ends in Well Fed from buff food.
	["Food"]        = { "Well Fed" },
	["Refreshment"] = { "Food", "Drink", "Well Fed" },
}

local PAIRS = {
	{ "Arcane Intellect",      "Arcane Brilliance" },
	{ "Power Word: Fortitude", "Prayer of Fortitude" },
	{ "Divine Spirit",         "Prayer of Spirit" },
	{ "Shadow Protection",     "Prayer of Shadow Protection" },
	{ "Mark of the Wild",      "Gift of the Wild" },
	{ "Blessing of Kings",     "Greater Blessing of Kings", blessing = true },
	{ "Blessing of Might",     "Greater Blessing of Might", blessing = true },
	{ "Blessing of Wisdom",    "Greater Blessing of Wisdom", blessing = true },
	-- WoW Forever took out Salvation, Light and Sanctuary (TICK-0174, TICK-0200).
}
-- locale: end

for _, pair in ipairs(PAIRS) do
	local a, b = pair[1], pair[2]
	SHARED_AURA_MAP_EN[a] = SHARED_AURA_MAP_EN[a] or {}
	SHARED_AURA_MAP_EN[b] = SHARED_AURA_MAP_EN[b] or {}
	tinsert(SHARED_AURA_MAP_EN[a], b)
	tinsert(SHARED_AURA_MAP_EN[b], a)
end

-- The shared map in the client's language: kept once every name is final.
local function SharedAuraMap()
	if Class.sharedAuraMap then return Class.sharedAuraMap end
	local out, final = Localize(SHARED_AURA_MAP_EN)
	if final then Class.sharedAuraMap = out end
	return out
end

-- A paladin's blessings (one per paladin on a target, Alerts/): both of
-- each blessing pair, and the short ones (the old match by words caught them).
local BLESSINGS = { "Blessing of Freedom", "Blessing of Protection", "Blessing of Sacrifice" } -- locale: skip the game's spell names
for _, pair in ipairs(PAIRS) do
	if pair.blessing then
		BLESSINGS[#BLESSINGS + 1] = pair[1]
		BLESSINGS[#BLESSINGS + 1] = pair[2]
	end
end
local blessingSet = ns.NameSet(BLESSINGS)

-- Is a buff by this name (the client's) one of a paladin's blessings?
function ns.IsBlessing(name)
	return blessingSet()[name] == true
end

-- Every extra buff name for one source name: shared, then the class file's.
-- Your own /hud auramap entries are added by Auras/.
function ns.AuraMapFor(source)
	local out = {}
	for _, name in ipairs(SharedAuraMap()[source] or {}) do out[#out + 1] = name end
	local classMap = ns.ClassValue("auraMap")
	for _, name in ipairs(classMap and classMap[source] or {}) do out[#out + 1] = name end
	return out
end
