--[[--------------------------------------------------------------------------
	HUDini - Left icons

	The row of icons left of your health bar: what is missing, in one fixed
	order. Each alert makes its own icon and adds it with
	Alerts.AddLeftIcon. A new icon needs a place in LEFT_ORDER.
----------------------------------------------------------------------------]]

local ADDON, ns = ...

local Alerts = ns.Alerts
local Known = ns.KnownSpell

--------------------------------------------------------------------------------
-- 2. Keep-up buff: the one to cast, left of the health bar
--------------------------------------------------------------------------------

-- The first keep-up spell you know, in class-file order, or nil.
local function FirstKnown(names)
	for _, name in ipairs(names) do
		local id = Known(name)
		if id then return id end
	end
	return nil
end
Alerts.FirstKnown = FirstKnown


-- Left of your health bar, what is missing (D-027),
-- growing left from the bar in this order. Each icon sits left of the last
-- shown one before it, so a hidden icon takes no place. A missing item
-- (TICK-0182) shows out of a fight only, after the buffs and your pet
-- (TICK-0192). Ammo (TICK-0193)
-- and No bait have words left of their icon: the next icon sits left of the
-- words. In a fight the game's buff watches (Auras/, TICK-0168) hold the
-- first spots, in the same order: these icons start left of them.
-- Your buffs off (TICK-0252) take one key each, each its own icon. The
-- first keeps the old key, so the glow and the tests still find it.
local OWN_KEYS = { "ownBuff", "ownBuff2", "ownBuff3", "ownBuff4",
	"ownBuff5", "ownBuff6", "ownBuff7", "ownBuff8" }
Alerts.OWN_KEYS = OWN_KEYS
local OWN_MAX = #OWN_KEYS
Alerts.OWN_MAX = OWN_MAX
local LEFT_ORDER = { "keepUp", "shield", "tankBuff" }
for _, key in ipairs(OWN_KEYS) do LEFT_ORDER[#LEFT_ORDER + 1] = key end
for _, key in ipairs({ "pet", "item", "ammo", "bait" }) do LEFT_ORDER[#LEFT_ORDER + 1] = key end
local leftIcons = {}
ns.leftIcons = leftIcons -- read only: the tests tell the icons apart by it

-- An icon with no place in the order would never be anchored, so never seen:
-- that is an error here, not a silent miss.
function Alerts.AddLeftIcon(key, icon)
	if not tContains(LEFT_ORDER, key) then error("no place in LEFT_ORDER: " .. tostring(key), 2) end -- locale: skip a mistake in the code
	leftIcons[key] = icon
end

local function SlotLeft(bar)
	local after = bar
	local held = ns.BuffWatchSpots() or 0
	local skip = held * ((bar:GetHeight() or 0) + 3)
	for _, key in ipairs(LEFT_ORDER) do
		local icon = leftIcons[key]
		if icon then
			icon:ClearAllPoints()
			icon:SetPoint("RIGHT", after, "LEFT", -3 - (after == bar and skip or 0), 0)
			if icon:IsShown() then
				local label = icon.label
				after = (label and label:IsShown() and (label:GetText() or "") ~= "") and label or icon
			end
		end
	end
end
Alerts.SlotLeft = SlotLeft

-- True when a buff watch shows this buff's icon in the fight (Auras/).
local function Watched(key)
	return key ~= nil and ns.BuffWatched ~= nil and ns.BuffWatched(key) == true
end
Alerts.Watched = Watched
