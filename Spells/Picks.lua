--[[--------------------------------------------------------------------------
	HUDini - Class picks

	Your own spell for each alert, and for the class resource bar.
----------------------------------------------------------------------------]]

local ADDON, ns = ...


--------------------------------------------------------------------------------
-- Your picks, for the "Your class" page (TICK-0069)
--
-- One pick is a string: ns.PICK_DEFAULT (the class file's choice), ns.PICK_NONE,
-- or a spell name. A page row's getter is ns.GetClassPick, its setter
-- ns.SetClassPick. The setter only writes HUDiniDB.classes[token]; the row's
-- value-changed callback applies once (HUDini:QueueApply), and that refreshes
-- every alert and bar that reads a pick.
--
-- What each pick saves, so ns.ClassValue and the alerts read it as before:
--   interrupt, purge   "Name"            None: false
--   dispel             dispel[Type] = "Name"; None: dispel[Type] = false
--   keepUp             { "Name" }        None: {}
--   resource           { aura = "Name", max = stacks }; None: false
-- Class default clears the choice (nil). A saved dispel type replaces only
-- the class file's spell for that type.
--------------------------------------------------------------------------------

-- Neither can be a spell name.
ns.PICK_DEFAULT = "#default"
ns.PICK_NONE    = "#none"

-- The page's order.
ns.DISPEL_TYPES = { "Curse", "Poison", "Disease", "Magic" }

local PICK_KEYS = { interrupt = true, dispel = true, purge = true, keepUp = true, resource = true }
local IS_DISPEL_TYPE = {}
for _, dispelType in ipairs(ns.DISPEL_TYPES) do IS_DISPEL_TYPE[dispelType] = true end

local MAX_STACKS, DEFAULT_STACKS = 20, 5

-- The spells a row offers, A to Z, each once. Resource offers the buffs
-- HUDini saw stack on you (Auras/, TICK-0094): a spell on the action bars
-- says nothing about its buff's stacks, so those picks made bars that never
-- filled. Every other row offers the spells on your action bars.
function ns.ClassPickSpells(key)
	if key ~= "resource" then return ns.Ask("BAR_SPELLS") or {} end
	local names = {}
	local learned = ns.ClassDB().stackBuffs
	if type(learned) == "table" then
		for name, on in pairs(learned) do
			if type(on) == "number" and on >= 2 and type(name) == "string" then names[#names + 1] = name end
		end
	end
	table.sort(names)
	return names
end

-- Your saved choice for one row, as it is in HUDiniDB. ok is false for a row
-- that does not exist.
local function Saved(key, dispelType)
	if not PICK_KEYS[key] then return false end
	local mine = ns.ClassDB()
	if key ~= "dispel" then return true, mine[key] end
	if not IS_DISPEL_TYPE[dispelType] then return false end
	-- Not "and ... or nil": that would read a saved false (None) as nil.
	if type(mine.dispel) ~= "table" then return true, nil end
	return true, mine.dispel[dispelType]
end

-- A saved value as the string the page shows. A list (an interrupt typed as
-- "Pummel, Shield Bash") shows as it is typed.
local function AsPick(key, value)
	if value == nil then return ns.PICK_DEFAULT end
	if value == false then return ns.PICK_NONE end
	if key == "resource" then
		return type(value) == "table" and value.aura and tostring(value.aura) or ns.PICK_DEFAULT
	end
	if type(value) == "table" then
		if #value == 0 then return ns.PICK_NONE end
		local names = {}
		for i, spell in ipairs(value) do names[i] = tostring(spell) end
		return table.concat(names, ", ")
	end
	return tostring(value)
end

-- The pick for one row of the class you are playing. dispelType is one of
-- ns.DISPEL_TYPES, for key "dispel" only. nil for a row that does not exist.
function ns.GetClassPick(key, dispelType)
	local ok, value = Saved(key, dispelType)
	if not ok then return nil end
	return AsPick(key, value)
end

-- Save a pick. True if it changed what is saved. A pick equal to the row's
-- current value changes nothing, so a list or a typed ID is kept as it is.
function ns.SetClassPick(key, pick, dispelType)
	local ok, old = Saved(key, dispelType)
	if not ok or type(pick) ~= "string" or pick == "" then return false end
	if pick == AsPick(key, old) then return false end

	local value
	if pick == ns.PICK_DEFAULT then
		value = nil
	elseif pick == ns.PICK_NONE then
		value = (key == "keepUp") and {} or false
	else
		local spell = tonumber(pick) or pick
		if key == "keepUp" then
			value = { spell }
		elseif key == "resource" then
			-- A buff HUDini saw stack fills at the most stacks seen (TICK-0094).
			local seen = ns.ClassDB().stackBuffs
			seen = type(seen) == "table" and seen[pick]
			local stacks = type(seen) == "number" and math.max(1, math.min(MAX_STACKS, math.floor(seen)))
				or type(old) == "table" and old.max or DEFAULT_STACKS
			value = { aura = pick, max = stacks }
		else
			value = spell
		end
	end

	local mine = ns.ClassDB()
	if key == "dispel" then
		mine.dispel = type(mine.dispel) == "table" and mine.dispel or {}
		mine.dispel[dispelType] = value
		if next(mine.dispel) == nil then mine.dispel = nil end
	else
		mine[key] = value
	end
	return true
end
-- Stacks to fill: the number for a resource spell you picked, else nil (the
-- slider is gray: the class file or the game sets the number).
function ns.ResourceStacks()
	local r = ns.ClassDB().resource
	if type(r) == "table" and r.aura then return r.max or DEFAULT_STACKS end
	return nil
end

-- True if it changed. Only for a resource spell you picked; 1 to 20.
function ns.SetResourceStacks(n)
	local r = ns.ClassDB().resource
	n = tonumber(n)
	if not (type(r) == "table" and r.aura and n) then return false end
	n = math.max(1, math.min(MAX_STACKS, math.floor(n)))
	if r.max == n then return false end
	r.max = n
	return true
end

-- The game's name for a power, by its Enum.PowerType key ("ComboPoints"):
-- its global string (COMBO_POINTS, "Combo Points"), else the key with
-- spaces ("Combo Points").
function ns.PowerName(key)
	if type(key) ~= "string" then return nil end
	local token = key:gsub("(%l)(%u)", "%1_%2"):upper()
	for _, name in ipairs({ token, token .. "_POWER" }) do
		local text = _G[name]
		if type(text) == "string" and text ~= "" then return text end
	end
	return (key:gsub("(%l)(%u)", "%1 %2"))
end

-- The name after "Class default: " for one row, or nil for none. For the
-- combat buff it is the first spell in the class file's list that you know;
-- when you know none of them yet, the second value is true.
function ns.ClassDefaultName(key, dispelType)
	if not PICK_KEYS[key] then return nil end
	local default = ns.ClassDefault(key)
	if key == "dispel" then
		if not IS_DISPEL_TYPE[dispelType] then return nil end
		default = type(default) == "table" and default[dispelType] or nil
	elseif key == "purge" and type(default) == "table" then
		default = default.spell
	elseif key == "keepUp" then
		if type(default) ~= "table" or #default == 0 then return nil end
		for _, spell in ipairs(default) do
			if ns.KnownSpell(spell) then return ns.SpellLabel(spell) end
		end
		return nil, true
	elseif key == "resource" then
		-- The class file's resource the bar would show (Bars/: on you,
		-- else known);
		-- when you know none of the class file's buffs yet, true.
		if type(default) ~= "table" then return nil end
		local list = (default.aura or default.power) and { default } or default
		if #list == 0 then return nil end
		local now = ns.Ask("CLASS_RESOURCE")
		if now and now.power then return ns.PowerName(now.power) end
		if now and now.aura then return tostring(now.aura) end
		return nil, true
	end
	if default == nil then return nil end
	return AsPick(key, default)
end
