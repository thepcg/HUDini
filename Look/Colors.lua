--[[--------------------------------------------------------------------------
	HUDini - Colors

	The bar colors in HUDiniDB.colors, and which one your power has now.
----------------------------------------------------------------------------]]

local ADDON, ns = ...

local Text = ns.Text
local Plain = ns.Plain

--------------------------------------------------------------------------------
-- Bar colours
--
-- All of them live in HUDiniDB.colors. A pick always stores a fresh table,
-- so the shared default tables are never written to.
--------------------------------------------------------------------------------

local COLOR_KEYS = {
	{ key = "health",     label = Text("bars.color.health") },
	{ key = "trail",      label = Text("bars.color.trail") },
	{ key = "mana",       label = Text("bars.color.mana") },
	{ key = "rage",       label = Text("bars.color.rage") },
	{ key = "energy",     label = Text("bars.color.energy") },
	{ key = "resource",   label = Text("bars.color.resource") },
	{ key = "playercast", label = Text("bars.color.playercast") },
	{ key = "xp",         label = Text("bars.color.xp") },
	{ key = "rested",     label = Text("bars.color.rested") },
	{ key = "hostile",    label = Text("bars.color.hostile") },
	{ key = "neutral",    label = Text("bars.color.neutral") },
	{ key = "friendly",   label = Text("bars.color.friendly") },
	{ key = "tapped",     label = Text("bars.color.tapped") },
	{ key = "interrupt",  label = Text("bars.color.interrupt") },
	{ key = "shielded",   label = Text("bars.color.shielded") },
}

ns.COLOR_KEYS = COLOR_KEYS

local function Color(key)
	local saved = HUDiniDB and HUDiniDB.colors and HUDiniDB.colors[key]
	return saved or ns.defaults.colors[key]
end

ns.BarColor = Color

-- The power you have right now: mana, or rage in bear form, energy in cat
-- form. Returns the Enum.PowerType number and its token ("MANA").
local function DisplayPower()
	local ptype, token = UnitPowerType("player")
	return Plain(ptype) or 0, Plain(token) or "MANA"
end

ns.DisplayPower = DisplayPower

-- Mana, rage and energy have pickers. Anything else a class might use falls
-- back to Blizzard's own power colour, cached so it is one table per token.
local POWER_COLOR_KEY = { MANA = "mana", RAGE = "rage", ENERGY = "energy" }
local blizzPowerColor = {}

-- The colour keys of every power your class uses (the class file's
-- "powers"), else just the one you have now.
function ns.ClassPowerKeys()
	local tokens = ns.ClassValue("powers")
	if type(tokens) ~= "table" then
		local _, token = DisplayPower()
		tokens = { token }
	end
	local out = {}
	for _, token in ipairs(tokens) do
		if POWER_COLOR_KEY[token] then out[#out + 1] = POWER_COLOR_KEY[token] end
	end
	return out
end

-- The colour for a power token ("MANA"): your picker's, else Blizzard's.
local function PowerColorFor(token)
	local key = POWER_COLOR_KEY[token]
	if key then return Color(key) end

	if blizzPowerColor[token] == nil then
		local c = PowerBarColor and PowerBarColor[token]
		blizzPowerColor[token] = c and { c.r, c.g, c.b } or false
	end
	return blizzPowerColor[token] or Color("mana")
end
ns.PowerColorFor = PowerColorFor

function ns.PowerColor()
	local _, token = DisplayPower()
	return PowerColorFor(token)
end

local function SetColor(key, r, g, b)
	HUDiniDB.colors[key] = { r, g, b }
	ns.Fire("COLOR", key)
end

-- The options panel speaks hex ("ffrrggbb"); HUDiniDB keeps { r, g, b }.
function ns.ColorHex(key)
	local c = Color(key)
	return CreateColor(c[1], c[2], c[3]):GenerateHexColor()
end

function ns.SetColorHex(key, hex)
	local c = CreateColorFromHexString(hex)
	if c then SetColor(key, c.r, c.g, c.b) end
end
