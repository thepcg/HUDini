--[[--------------------------------------------------------------------------
	HUDini - Bag marks: upgrade numbers (TICK-0145, D-034), the stat
	marker (TICK-0152, D-037), and the sell marks (DK, 2026-12-18)

	A green "+N" on an item in your bags whose item level is N above what
	you wear in that slot. A gold "+" in the bottom left corner when the
	game's own stat compare with what you wear there (the "If you replace
	this item" lines, GetItemStatDelta) adds up to more than zero. Only in
	the game's own bag windows, combined or one window per bag; not the
	bank, not other bag addons.

	The number's rules are the loot feed's "+N ilvl" hint (Feed/Loot.lua,
	TICK-0109):
	- Only gear with a slot. Shirts, tabards, bags and the rest show nothing.
	- Only gear your class can wear (DK, D-037: no mail chest for a mage):
	  a table of armour, shield and weapon types per class. Both markers.
	  The loot feed calls the same B.ClassCanWear (TICK-0153), so the table
	  loads even when the bag module is off.
	- Only gear you can wear now: the game's tooltip for that bag slot paints
	  red what stops you (the armour or weapon type, the level, the class).
	  A tooltip the game will not give, or gives as a secret, shows nothing.
	  Both markers.
	- Armour lighter than the type you wear in that slot shows no number:
	  leather is no upgrade to a shaman in mail. The stat marker has no
	  such rule: the game's compare counts the armour you lose.
	- Rings and trinkets compare with the lower of your two.
	- An empty slot counts as item level 0, so any gear for it shows.
	- Weapons: a one-hand weapon compares with the lower of your main hand
	  and off hand, but only the main hand when you cannot dual wield or
	  wear a two-hand weapon. A two-hand weapon compares with the main hand.
	- Item levels are the item's real level where it is
	  (C_Item.GetCurrentItemLevel), then the link's level. When the game
	  gives neither for the bag item or for what you wear, no number shows.

	The stat marker: the plain sum of every change the compare lists
	(+36 Armor and -1 Stamina is a gain). It uses the same slots as the
	number; with two (rings, trinkets, two one-hand weapons) a gain in
	either shows it. An empty slot compares with the item's own stats. A
	two-hand weapon, bow, gun or crossbow also loses what you hold in the
	off hand. Any compare the game will not give, or gives with a secret
	in it, shows no marker.

	When the numbers change: the game's bag windows call UpdateItems on a
	loot, a move or a sale, and HUDini paints after it. A change of gear, a
	new level and item data that comes late paint the open windows again.

	The number sits in the icon's top right corner, the stat marker in the
	bottom left, both inside the quality border. The stack count is at the
	bottom right; the game's upgrade arrow and junk coin are at the top left.

	The sell marks (DK, 2026-12-18): a thin edge just inside the icon of
	gear you may want to sell to a vendor, for a look over your bags.
	- Common gear (bagSellCommon, on by default): white (common quality)
	  armor and weapons. Copper edge.
	- Soulbound gear you do not need (bagSellBound, on by default): armor
	  or a weapon of any quality, bound to you alone (not bind on equip
	  before it is worn, not bound to your account, not warbound), when
	  your class cannot use it, when it is armor of a type your class does
	  not wear (lighter than B.MyArmorType, Classic Era rules with plate
	  or mail from level 40, and lighter than what you wear there), or when it is no upgrade: no higher item level than what you
	  wear in that slot (the lower of two) and no gain in the game's stat
	  compare there (the stat marker's sum). A bow, gun, crossbow, wand or
	  thrown weapon compares only with the ranged slot (18), and gets no
	  such mark when that slot is empty or missing. A compare the game gives no
	  answer for counts as no gain, so the item level decides; a secret, a
	  required level above yours, or a slot the game will not show gives no
	  mark. Muted rose edge. An item that is both shows this one.
	- Neither marks a shirt, a tabard, a cosmetic item, an item with no
	  vendor price, an item in one of your equipment sets, or a profession
	  tool (B.ToolSkill: a mining pick, a blacksmith hammer, a skinning
	  knife, a fishing pole...) while you have its profession. Without the
	  profession the tool is marked like any other gear, but only when the
	  game's profession list can be trusted (B.MyProfessions).
	The delete button (DK, 2026-12-18; bagDeleteGray, shown by default):
	"Delete lowest value item", by the bag window that holds your
	backpack. One click deletes the bag slot of gray
	(poor) items worth least: sell price times the stack, so a 20c gray
	bracer goes before 20 eyes at 4c (80c). A gray item with no sell price
	is worth least and goes first (pm, D-060). On a tie the smaller stack
	goes first, then the lowest bag and slot. Bags 0-5 only; never a quest
	item, never a locked slot, never while the cursor holds something or
	waits for a spell's target or a repair, never in a fight (the button is
	gray then, and with no gray items). No question first: DK asked for one
	press. Its tooltip names the next item and its value, and the value of
	all gray items in your bags. B.GraySlots, B.DeleteLowestGray. It sits
	outside the window, left of its top left corner: the game stacks other
	bag windows above it, and the bag bar is below it. It is one 26 px
	square icon with no words on it (DK, 2026-12-18, TICK-0279): a trash
	can behind a red no-sign (TICK-0281; Media/DeleteGray.tga, drawn by
	tools/make_delete_icon.py), gray and dimmer while disabled. Its name,
	"Delete lowest value item", is the first line of its tooltip.

	The sell mark edge is four textures of HUDini's own on the button, kept in its own
	table, at OVERLAY sublevel 6: above the quality border, under the
	numbers.

	Taint: HUDini only hooks (hooksecurefunc, HookScript) and reads. Its
	numbers and edges are its own FontStrings and textures, kept in its own
	tables, never as fields on the game's buttons.

	It is a module (Modules.lua): on while any of its four settings is on
	(showBagUpgrades off by default; the two sell marks and the delete
	button on). A module never
	on hooks nothing, has no events and made nothing. A hook cannot be taken
	out, so once it was on, its hooks return at once while it is off, and
	its marks are hidden. A box turned off while another stays on paints the
	open windows again (ns.ApplyBags, from HUDini:Apply).
----------------------------------------------------------------------------]]

local ADDON, ns = ...

local Plain = ns.Plain
local Text = ns.Text

local M = ns.NewModule("bags", {
	label = "Bag marks", -- locale: skip a debug name (/hud debug modules)
	isOn = function()
		local db = HUDiniDB
		return db.showBagUpgrades or db.bagSellCommon or db.bagSellBound or db.bagDeleteGray
	end,
	defaults = {
		showBagUpgrades = false, -- a green "+N" on bag items above what you wear (D-034)
		bagSellCommon = true,    -- a copper edge on common (white) armor and weapons
		bagSellBound = true,     -- a rose edge on soulbound gear you do not need
		bagDeleteGray = true,    -- the button that deletes the gray item worth least
	},
})

local B = {}
ns.Bags = B

local LAST_BAG = 5 -- Enum.BagIndex.ReagentBag; bags 0-5 are yours, the bank's are not

-- Where each kind of gear goes (the feed's table).
local SLOTS = {
	INVTYPE_HEAD = { 1 }, INVTYPE_NECK = { 2 }, INVTYPE_SHOULDER = { 3 },
	INVTYPE_CHEST = { 5 }, INVTYPE_ROBE = { 5 }, INVTYPE_WAIST = { 6 },
	INVTYPE_LEGS = { 7 }, INVTYPE_FEET = { 8 }, INVTYPE_WRIST = { 9 },
	INVTYPE_HAND = { 10 }, INVTYPE_FINGER = { 11, 12 }, INVTYPE_TRINKET = { 13, 14 },
	INVTYPE_CLOAK = { 15 }, INVTYPE_WEAPON = { 16, 17 }, INVTYPE_2HWEAPON = { 16 },
	INVTYPE_WEAPONMAINHAND = { 16 }, INVTYPE_WEAPONOFFHAND = { 17 },
	INVTYPE_HOLDABLE = { 17 }, INVTYPE_SHIELD = { 17 },
	INVTYPE_RANGED = { 16 }, INVTYPE_RANGEDRIGHT = { 16 },
}

-- Armour slots that take one armour type: cloth, leather, mail or plate.
local ARMOR_SLOTS = {
	INVTYPE_HEAD = true, INVTYPE_SHOULDER = true, INVTYPE_CHEST = true, INVTYPE_ROBE = true,
	INVTYPE_WAIST = true, INVTYPE_LEGS = true, INVTYPE_FEET = true, INVTYPE_WRIST = true,
	INVTYPE_HAND = true,
}
local ARMOR_CLASS = 4 -- Enum.ItemClass.Armor; subclass 1 cloth, 2 leather, 3 mail, 4 plate

--------------------------------------------------------------------------------
-- What the game says about an item
--------------------------------------------------------------------------------

-- equipLoc, classID, subClassID of item, all plain, or nil.
local function Instant(item)
	local fn = C_Item and C_Item.GetItemInfoInstant or GetItemInfoInstant
	if not (fn and item) then return end
	local ok, _, _, _, equipLoc, _, classID, subClassID = pcall(fn, item)
	if not ok then return end
	return Plain(equipLoc), Plain(classID), Plain(subClassID)
end

-- The armour type (1-4) of item, or 0 for none.
local function ArmorType(item)
	local _, classID, subClassID = Instant(item)
	if classID == ARMOR_CLASS and type(subClassID) == "number" and subClassID >= 1 and subClassID <= 4 then
		return subClassID
	end
	return 0
end

-- A plain item level above 0, or nil.
local function Level(v)
	v = Plain(v)
	if type(v) == "number" and v > 0 then return v end
end

-- The item's real level where it is (location), else its link's level.
local function ItemLevel(location, link)
	local I = C_Item
	if location and I and I.GetCurrentItemLevel then
		local ok, level = pcall(I.GetCurrentItemLevel, location)
		level = ok and Level(level)
		if level then return level end
	end
	local fn = I and I.GetDetailedItemLevelInfo or GetDetailedItemLevelInfo
	if link and fn then
		local ok, level = pcall(fn, link)
		return ok and Level(level) or nil
	end
end

local function Location(maker, ...)
	local L = _G.ItemLocation
	local fn = L and L[maker]
	if not fn then return end
	local ok, location = pcall(fn, L, ...)
	if ok then return location end
end

-- The plain link in a bag slot, or nil.
local function BagLink(bag, slot)
	local C = C_Container
	if not (C and C.GetContainerItemLink) then return end
	local ok, link = pcall(C.GetContainerItemLink, bag, slot)
	link = ok and Plain(link)
	if type(link) == "string" and link ~= "" then return link end
end

-- The plain link of what you wear in slot, false for an empty slot, or nil
-- when the game will not say: a secret link is not an empty slot.
local function WornLink(slot)
	local ok, link = pcall(GetInventoryItemLink, "player", slot)
	if not ok or ns.IsSecret(link) then return nil end
	if type(link) == "string" and link ~= "" then return link end
	return false
end

-- The game's red text (RED_FONT_COLOR, 1 / 0.125 / 0.125). Nil when the
-- game hides the color.
local function IsRed(color)
	if color == nil then return false end
	if ns.IsSecret(color) then return nil end
	local ok, r, g, b = pcall(function() return color.r, color.g, color.b end)
	if not ok or ns.IsSecret(r) or ns.IsSecret(g) or ns.IsSecret(b) then return nil end
	if type(r) ~= "number" or type(g) ~= "number" or type(b) ~= "number" then return false end
	return r > 0.9 and g < 0.3 and b < 0.3
end

-- True when you can wear the item in bag, slot now, by the game's own
-- tooltip for that slot: it paints red what stops you. Nil when the game
-- will not say.
local function Wearable(bag, slot, link)
	local T = C_TooltipInfo
	if not T then return nil end
	local ok, data
	if T.GetBagItem then
		ok, data = pcall(T.GetBagItem, bag, slot)
	elseif T.GetHyperlink then
		ok, data = pcall(T.GetHyperlink, link)
	end
	if not (ok and type(data) == "table") then return nil end
	local okLines, rows = pcall(function() return data.lines end)
	if not (okLines and type(rows) == "table") then return nil end
	-- Gear always has its name and its slot line; fewer is a tooltip the
	-- game has not loaded yet, which may still lack the red line.
	if #rows < 2 then return nil end
	for _, row in ipairs(rows) do
		local okRow, left, right = pcall(function() return row.leftColor, row.rightColor end)
		if not okRow then return nil end
		local redLeft, redRight = IsRed(left), IsRed(right)
		if redLeft == nil or redRight == nil then return nil end
		if redLeft or redRight then return false end
	end
	return true
end

local function CanDual()
	if not CanDualWield then return false end
	local ok, can = pcall(CanDualWield)
	return ok and Plain(can) == true
end

-- A main hand that leaves no off hand: a two-hand weapon, or a bow, gun
-- or crossbow (weapon subclass 2, 3, 18). A wand (19) leaves it free.
local RANGED_2H = { [2] = true, [3] = true, [18] = true }
local WEAPON_CLASS = 2 -- Enum.ItemClass.Weapon

local function BothHands(link)
	local equipLoc, classID, subClassID = Instant(link)
	if equipLoc == "INVTYPE_2HWEAPON" then return true end
	return classID == WEAPON_CLASS and RANGED_2H[subClassID] == true
end

-- What a one-hand weapon can be compared with in the off hand: a weapon,
-- or nothing. A shield or a held item is no weapon to compare with.
local OFF_WEAPON = { INVTYPE_WEAPON = true, INVTYPE_WEAPONOFFHAND = true }

-- What each class can wear (TICK-0152, D-037). The tooltip's red line is
-- the game's word for now (level, a skill not learned yet); this table is
-- the class's own limit, so a mage never sees a marker on mail even when
-- the tooltip has no red line. Classic and 12.x lists together: the
-- tooltip catches what one of them does not allow yet.
local SHIELD = 6 -- Enum.ItemArmorSubclass.Shield
local CLASS_ARMOR = { -- the heaviest armour type, 1 cloth .. 4 plate
	WARRIOR = 4, PALADIN = 4, HUNTER = 3, SHAMAN = 3, ROGUE = 2, DRUID = 2,
	PRIEST = 1, MAGE = 1, WARLOCK = 1,
}
local CLASS_SHIELD = { WARRIOR = true, PALADIN = true, SHAMAN = true }
-- Weapon subclasses (Enum.ItemWeaponSubclass): 0 one-hand axe, 1 two-hand
-- axe, 2 bow, 3 gun, 4 one-hand mace, 5 two-hand mace, 6 polearm,
-- 7 one-hand sword, 8 two-hand sword, 10 staff, 13 fist weapon,
-- 15 dagger, 16 thrown, 18 crossbow, 19 wand.
local CLASS_WEAPONS = {
	WARRIOR = { 0, 1, 2, 3, 4, 5, 6, 7, 8, 10, 13, 15, 16, 18 },
	PALADIN = { 0, 1, 4, 5, 6, 7, 8 },
	HUNTER = { 0, 1, 2, 3, 6, 7, 8, 10, 13, 15, 16, 18 },
	ROGUE = { 0, 2, 3, 4, 7, 13, 15, 16, 18 },
	PRIEST = { 4, 10, 15, 19 },
	SHAMAN = { 0, 1, 4, 5, 10, 13, 15 },
	MAGE = { 7, 10, 15, 19 },
	WARLOCK = { 7, 10, 15, 19 },
	DRUID = { 4, 5, 6, 10, 13, 15 },
}
for class, list in pairs(CLASS_WEAPONS) do
	local set = { [14] = true, [20] = true } -- other weapons and fishing poles: every class
	for _, sub in ipairs(list) do set[sub] = true end
	CLASS_WEAPONS[class] = set
end

local function MyClass()
	local ok, _, class = pcall(UnitClass, "player")
	class = ok and Plain(class)
	if type(class) == "string" and CLASS_ARMOR[class] then return class end
end

-- True when your class can ever wear the item. A class HUDini does not
-- know (or the game will not name) gets no marker.
function B.ClassCanWear(equipLoc, classID, subClassID)
	local class = MyClass()
	if not class then return false end
	if classID == ARMOR_CLASS then
		if subClassID == SHIELD then return CLASS_SHIELD[class] == true end
		if ARMOR_SLOTS[equipLoc] and type(subClassID) == "number" and subClassID >= 1 and subClassID <= 4 then
			return subClassID <= CLASS_ARMOR[class]
		end
		return true
	end
	if classID == WEAPON_CLASS then
		return CLASS_WEAPONS[class][subClassID] == true
	end
	return true
end

-- The plain sum of the numbers in a stat table from the game, or nil when
-- there is none or any part of it is secret.
function B.StatSum(stats)
	if type(stats) ~= "table" or ns.IsSecret(stats) then return nil end
	local sum = 0
	local ok = pcall(function()
		for key, value in pairs(stats) do
			if ns.IsSecret(key) or ns.IsSecret(value) then error("secret") end
			if type(value) == "number" then sum = sum + value end
		end
	end)
	if ok then return sum end
end

-- Each of these two gives the plain sum, or nil, and true as a second value
-- when the game has no answer at all (no such call, or it gave nothing):
-- not a secret and not an error.
local function Stats(link)
	local fn = C_Item and C_Item.GetItemStats or _G.GetItemStats
	if not fn then return nil, true end
	local ok, stats = pcall(fn, link)
	if ok then return B.StatSum(stats), stats == nil end
end

-- The game's stat compare: what you gain if new replaces old, summed.
local function Delta(new, old)
	local fn = C_Item and C_Item.GetItemStatDelta or _G.GetItemStatDelta
	if not fn then return nil, true end
	local ok, stats = pcall(fn, new, old)
	if ok then return B.StatSum(stats), stats == nil end
end

-- True when the game's stat compare of link against what you wear in one
-- of the slots in fit sums above zero. Nil when any compare is unknown.
-- With byLevel (the sell mark), a compare the game has no answer for
-- counts as no gain, so the item level alone decides; a secret or an error
-- is still unknown.
local function Known(byLevel, sum, none)
	if sum == nil and byLevel and none then return 0 end
	return sum
end

local function Gain(link, fit, byLevel)
	local both = BothHands(link)
	local gain = false
	for _, f in ipairs(fit) do
		local sum
		if f.link then sum = Known(byLevel, Delta(link, f.link)) else sum = Known(byLevel, Stats(link)) end
		if sum == nil then return nil end
		if both and f.slot == 16 then
			-- Both hands: what you hold in the off hand goes too.
			local off = WornLink(17)
			if off == nil then return nil end
			if off then
				local lost = Known(byLevel, Stats(off))
				if lost == nil then return nil end
				sum = sum - lost
			end
		end
		if sum > 0 then gain = true end
	end
	return gain
end

local function ItemInfo(link)
	local Info = C_Item and C_Item.GetItemInfo or GetItemInfo
	if not Info then return end
	return pcall(Info, link)
end

local function MyLevel()
	local ok, level = pcall(UnitLevel, "player")
	level = ok and Plain(level)
	if type(level) == "number" then return level end
end

-- True when the item needs a level above yours.
local function TooLow(link)
	local ok, _, _, _, _, minLevel = ItemInfo(link)
	local myLevel = MyLevel()
	minLevel = ok and Plain(minLevel)
	return type(minLevel) == "number" and type(myLevel) == "number" and minLevel > myLevel
end

-- The slots the item can go in, each with what you wear there (false:
-- empty): { { slot = 16, link = ... }, ... }. Nil when the game will not
-- show a link that decides it.
local function Fit(equipLoc, slots)
	local fitsOff = true
	if slots[#slots] == 17 then
		-- The off hand fits only beside a one-hand main hand, and for a
		-- one-hand weapon only when it is empty or holds a weapon. A link the
		-- game will not show leaves that open: no number.
		local mainHand = WornLink(16)
		if mainHand == nil then return end
		if mainHand and BothHands(mainHand) then fitsOff = false end
		if equipLoc == "INVTYPE_WEAPON" then
			if not CanDual() then
				fitsOff = false
			else
				local offHand = WornLink(17)
				if offHand == nil then return end
				if offHand and not OFF_WEAPON[Instant(offHand)] then fitsOff = false end
			end
		end
	end
	-- The slots it can go in, with what you wear there (false: empty). A
	-- link the game will not show: no marker at all.
	local fit = {}
	for _, at in ipairs(slots) do
		if at ~= 17 or fitsOff then
			local worn = WornLink(at)
			if worn == nil then return end
			fit[#fit + 1] = { slot = at, link = worn }
		end
	end
	return fit
end

-- The item's level minus the lower of what you wear in the slots of fit
-- (0 or less: no higher). Nil when the game will not give a level.
local function LevelsAbove(bag, slot, link, fit)
	local level = ItemLevel(Location("CreateFromBagAndSlot", bag, slot), link)
	if not level then return end
	local worst
	for _, f in ipairs(fit) do
		local have = 0
		if f.link then have = ItemLevel(Location("CreateFromEquipmentSlot", f.slot), f.link) end
		if not have then return end -- the game will not say
		if not worst or have < worst then worst = have end
	end
	if worst then return level - worst end
end

-- The two markers for the item in bag, slot (its link): how many item
-- levels it is above what you wear for it (or nil), and true when the
-- game's stat compare with what you wear there sums above zero (or nil).
-- The cheap checks come first; the tooltip is built only for an item that
-- would show a marker.
function B.Markers(bag, slot, link)
	local equipLoc, classID, subClassID = Instant(link)
	local slots = equipLoc and SLOTS[equipLoc]
	if not slots then return end
	if not B.ClassCanWear(equipLoc, classID, subClassID) then return end
	if TooLow(link) then return end
	local fit = Fit(equipLoc, slots)
	if not fit or #fit == 0 then return end

	-- The number: item level above the lower of what you wear there.
	local up
	local above = LevelsAbove(bag, slot, link, fit)
	if above and above > 0 then up = above end
	-- Armour lighter than what you wear there gets no number.
	if up and ARMOR_SLOTS[equipLoc] then
		local kind = ArmorType(link)
		if kind > 0 and kind < ArmorType(fit[1].link) then up = nil end
	end

	-- The second marker: the game's stat compare sums above zero.
	local gain = Gain(link, fit) or nil

	if not (up or gain) then return end
	if not Wearable(bag, slot, link) then return end
	return up, gain
end

--------------------------------------------------------------------------------
-- Sell marks (see the top)
--------------------------------------------------------------------------------

local COMMON = 1   -- Enum.ItemQuality.Common: white
local COSMETIC = 5 -- Enum.ItemArmorSubclass.Cosmetic
local FISHING_POLE = 20 -- Enum.ItemWeaponSubclass.Fishingpole
-- Account-wide bindings (Enum.ItemBind): to your account, to your
-- Battle.net account (warbound), warbound until equipped. An alt can use
-- them, so they are not soulbound here.
local ACCOUNT_BIND = { [7] = true, [8] = true, [9] = true }

-- Profession skill lines (the game's skillLine IDs) and their English
-- names, for a client that gives only the name.
local SKILL_NAME = {
	[164] = "Blacksmithing", [186] = "Mining", [393] = "Skinning", [202] = "Engineering", -- locale: skip profession names the game gives
	[356] = "Fishing", [171] = "Alchemy", -- locale: skip profession names the game gives
}

-- Profession tools: item ID -> the skill line it serves. The Classic Era
-- tools, and the Forever hammers that the Blacksmithing data of a Forever
-- addon names (285279-285281). Every fishing pole counts too (by its
-- weapon subclass), and so does an item whose English name says it is one
-- of these tools.
B.TOOLS = {
	[2901] = 186,   -- Mining Pick
	[5956] = 164,   -- Blacksmith Hammer
	[285279] = 164, -- Cracked Blacksmith Hammer
	[285280] = 164, -- Mithril Blacksmith Hammer
	[285281] = 164, -- Arcanite Blacksmith Hammer
	[7005] = 393,   -- Skinning Knife
	[12709] = 393,  -- Pip's Skinner
	[6219] = 202,   -- Arclight Spanner
	[10498] = 202,  -- Gyromatic Micro-Adjustor
	[9149] = 171,   -- Philosopher's Stone
}
B.TOOL_NAMES = {
	{ "Mining Pick", 186 }, { "Blacksmith Hammer", 164 }, { "Blacksmithing Hammer", 164 }, -- locale: skip item names the game gives
	{ "Skinning Knife", 393 }, { "Arclight Spanner", 202 }, -- locale: skip item names the game gives
	{ "Fishing Pole", 356 }, { "Fishing Rod", 356 }, -- locale: skip item names the game gives
}

-- The skill line a profession tool serves, or nil for any other item.
function B.ToolSkill(link, classID, subClassID, name)
	local id = tonumber(link:match("item:(%d+)"))
	if id and B.TOOLS[id] then return B.TOOLS[id] end
	if classID == WEAPON_CLASS and subClassID == FISHING_POLE then return 356 end
	if type(name) == "string" then
		for _, t in ipairs(B.TOOL_NAMES) do
			if name:find(t[1], 1, true) then return t[2] end
		end
	end
end

-- The professions you have, as a set of skill line IDs and names. Nil when
-- the game gives no list HUDini can trust: then no tool gets a mark, as a
-- false "sell" on a tool you use is worse than none. GetProfessions is the
-- retail list; the skills list (C_SkillInfo, the Forever client's, or the
-- Classic Era globals) is the other. Both are read, as one of them may
-- answer empty on Forever. A list counts only when it has at least one
-- line, every line read plainly, and no folded header (a folded header
-- hides its lines). The skills list gives names only, so it counts on an
-- English client only (SKILL_NAME).
function B.MyProfessions()
	local have, trusted = {}, false
	local function Add(name, skillLine)
		name, skillLine = Plain(name), Plain(skillLine)
		if type(name) == "string" then have[name] = true end
		if type(skillLine) == "number" then have[skillLine] = true end
		return type(name) == "string" or type(skillLine) == "number"
	end
	if GetProfessions and GetProfessionInfo then
		local ok, a, b, c, d, e = pcall(GetProfessions)
		if ok then
			local lines, clean = 0, true
			for _, index in pairs({ a, b, c, d, e }) do
				if type(Plain(index)) == "number" then
					lines = lines + 1
					local okInfo, name, _, _, _, _, _, skillLine = pcall(GetProfessionInfo, index)
					if not (okInfo and Add(name, skillLine)) then clean = false end
				elseif index ~= nil then
					clean = false -- a secret index
				end
			end
			if lines > 0 and clean then trusted = true end
		end
	end
	local english = true
	if GetLocale then
		local okL, locale = pcall(GetLocale)
		locale = okL and Plain(locale)
		english = type(locale) == "string" and locale:sub(1, 2) == "en"
	end
	-- One line of the skills list: its name, whether it is a header, and
	-- whether that header is open. ok false when it cannot be read.
	local S = C_SkillInfo
	local count, line
	if S and S.GetNumSkillLines and S.GetSkillLineInfo then
		count = S.GetNumSkillLines
		line = function(i)
			local info = S.GetSkillLineInfo(i)
			if type(info) ~= "table" then
				error("no line") -- locale: skip an internal error, caught by pcall
			end
			return info.name, info.isHeader, info.isExpanded, info.skillLineID
		end
	elseif GetNumSkillLines and GetSkillLineInfo then
		count = GetNumSkillLines
		line = function(i)
			local name, isHeader, isExpanded = GetSkillLineInfo(i)
			return name, isHeader, isExpanded
		end
	end
	if count then
		local ok, n = pcall(count)
		n = ok and Plain(n)
		if type(n) == "number" and n > 0 then
			local clean = true
			for i = 1, n do
				local okLine, name, isHeader, isExpanded, id = pcall(line, i)
				isHeader, isExpanded = okLine and Plain(isHeader), okLine and Plain(isExpanded)
				if not (okLine and Add(name, id)) then
					clean = false
				elseif isHeader == true and isExpanded == false then
					clean = false -- a folded header hides its professions
				end
			end
			if clean and english then trusted = true end
		end
	end
	if trusted then return have end
end

-- True when you have the profession of that skill line. Nil when the game
-- will not say.
local function HasProfession(profs, skillLine)
	if not profs then return nil end
	return profs[skillLine] == true or profs[SKILL_NAME[skillLine]] == true
end

-- The table the game gives for a bag slot (C_Container.GetContainerItemInfo).
local function SlotInfo(bag, slot)
	local C = C_Container
	if not (C and C.GetContainerItemInfo) then return end
	local ok, info = pcall(C.GetContainerItemInfo, bag, slot)
	if ok and type(info) == "table" then return info end
end

local function Field(info, key)
	local ok, v = pcall(function() return info[key] end)
	if ok then return Plain(v) end
end

-- False when the item in bag, slot is in none of your equipment sets; true
-- when it is in one, or when the game will not say. A client with no
-- equipment sets has none.
local function InSet(bag, slot)
	local C = C_Container
	if not (C and C.GetContainerItemEquipmentSetInfo) then return false end
	local ok, isInSet = pcall(C.GetContainerItemEquipmentSetInfo, bag, slot)
	if not ok or ns.IsSecret(isInSet) then return true end
	return Plain(isInSet) == true
end

-- True when the item in bag, slot is bound to you alone: soulbound, not
-- bound to your account or warbound. Nil when the game will not say.
local function Soulbound(info, bag, slot, bindType)
	local bound = Field(info, "isBound")
	if bound == nil and C_Item and C_Item.IsBound then
		local location = Location("CreateFromBagAndSlot", bag, slot)
		if location then
			local ok, v = pcall(C_Item.IsBound, location)
			bound = ok and Plain(v)
		end
	end
	if type(bound) ~= "boolean" then return nil end
	if not bound then return false end
	bindType = Plain(bindType)
	if ACCOUNT_BIND[bindType] then return false end
	return true
end

-- The heaviest armour your class wears at your level: Classic Era rules,
-- as on Forever (a warrior or paladin wears plate from level 40, a hunter
-- or shaman mail; before that, one lighter). A level the game will not
-- give counts as below 40, so a lighter type is not called wrong too soon.
local LATE_ARMOR = { WARRIOR = true, PALADIN = true, HUNTER = true, SHAMAN = true }
function B.MyArmorType()
	local class = MyClass()
	if not class then return end
	local kind = CLASS_ARMOR[class]
	local level = MyLevel()
	if LATE_ARMOR[class] and not (level and level >= 40) then kind = kind - 1 end
	return kind
end

local RANGED_KIND = { INVTYPE_RANGED = true, INVTYPE_RANGEDRIGHT = true, INVTYPE_THROWN = true }
local RANGED_SLOT = 18 -- INVSLOT_RANGED, on a client that has it

-- True when you do not need the soulbound gear in bag, slot: your class
-- cannot use it, it is armour of a type your class does not wear (cloth on
-- a warrior), or it is no upgrade: no higher item level than what you wear
-- in its slot (the lower of two), and the game's stat compare with what you
-- wear there sums to no gain. Nil when the game will not say, or the item
-- needs a level above yours.
function B.Unneeded(bag, slot, link, equipLoc, classID, subClassID)
	if not B.ClassCanWear(equipLoc, classID, subClassID) then
		return MyClass() ~= nil or nil
	end
	if classID == ARMOR_CLASS and ARMOR_SLOTS[equipLoc] then
		-- Lighter than your class's type AND lighter than what you wear in
		-- that slot. A player of 40 who still wears mail there, or nothing,
		-- gets the compare below instead: the mail may be his best yet.
		local kind, mine = ArmorType(link), B.MyArmorType()
		if kind > 0 and mine and kind < mine then
			local worn = WornLink(SLOTS[equipLoc][1])
			if worn == nil then return nil end
			if worn and kind < ArmorType(worn) then return true end
		end
	end
	if TooLow(link) then return nil end
	local fit
	if RANGED_KIND[equipLoc] then
		-- A bow, gun, crossbow, wand or thrown weapon compares only with
		-- what you wear in the ranged slot: never with a melee weapon. A
		-- client with no ranged slot, or nothing in it: no mark.
		local worn = WornLink(RANGED_SLOT)
		if not worn then return nil end
		fit = { { slot = RANGED_SLOT, link = worn } }
	else
		local slots = SLOTS[equipLoc]
		if not slots then return nil end
		fit = Fit(equipLoc, slots)
	end
	if not fit or #fit == 0 then return nil end
	local above = LevelsAbove(bag, slot, link, fit)
	if above == nil then return nil end
	if above > 0 then return false end
	local gain = Gain(link, fit, true)
	if gain == nil then return nil end
	return not gain
end

-- The sell mark for the item in bag, slot (its link): "bound", "common" or
-- nil. ctx is one table per paint: the professions are read once in it,
-- and only when a tool is in the bags. The cheap checks come first; the
-- item compare runs only for soulbound gear.
function B.SellMark(bag, slot, link, ctx)
	local db = HUDiniDB
	if not db then return end
	local wantCommon, wantBound = db.bagSellCommon == true, db.bagSellBound == true
	if not (wantCommon or wantBound) then return end
	local equipLoc, classID, subClassID = Instant(link)
	if classID ~= ARMOR_CLASS and classID ~= WEAPON_CLASS then return end
	if equipLoc == "INVTYPE_BODY" or equipLoc == "INVTYPE_TABARD" then return end
	if classID == ARMOR_CLASS and subClassID == COSMETIC then return end
	local info = SlotInfo(bag, slot)
	if not info then return end
	if Field(info, "hasNoValue") == true then return end
	local ok, name, _, _, _, _, _, _, _, _, _, price, _, _, bindType = ItemInfo(link)
	if not ok then return end
	price = Plain(price)
	if type(price) ~= "number" or price <= 0 then return end
	if InSet(bag, slot) then return end
	local tool = B.ToolSkill(link, classID, subClassID, Plain(name))
	if tool then
		ctx = ctx or {}
		if ctx.profs == nil then ctx.profs = B.MyProfessions() or false end
		local has = HasProfession(ctx.profs or nil, tool)
		if has ~= false then return end -- yours to use, or the game will not say
	end
	if wantBound and Soulbound(info, bag, slot, bindType) and B.Unneeded(bag, slot, link, equipLoc, classID, subClassID) then
		return "bound"
	end
	if wantCommon and Field(info, "quality") == COMMON then return "common" end
end

--------------------------------------------------------------------------------
-- Delete the gray item worth least (see the top)
--------------------------------------------------------------------------------

local POOR = 0 -- Enum.ItemQuality.Poor: gray

local function NumSlots(bag)
	local C = C_Container
	if not (C and C.GetContainerNumSlots) then return 0 end
	local ok, n = pcall(C.GetContainerNumSlots, bag)
	n = ok and Plain(n)
	return type(n) == "number" and n or 0
end

-- True when a sorts before b: the lower value, then the smaller stack,
-- then the lower bag, then the lower slot.
local function Before(a, b)
	if a.value ~= b.value then return a.value < b.value end
	if a.count ~= b.count then return a.count < b.count end
	if a.bag ~= b.bag then return a.bag < b.bag end
	return a.slot < b.slot
end

local QUEST_CLASS = 12 -- Enum.ItemClass.Questitem

-- True when the item in bag, slot (its ID) is a quest item: of the quest
-- item class, or one the game ties to a quest. True too when the game will
-- not say: a quest item is never deleted by a guess.
local function QuestItem(bag, slot, id)
	if type(id) ~= "number" then return true end
	local _, classID = Instant(id)
	if classID == nil or classID == QUEST_CLASS then return true end
	local C = C_Container
	if not (C and C.GetContainerItemQuestInfo) then return false end
	local ok, q = pcall(C.GetContainerItemQuestInfo, bag, slot)
	if not ok then return true end
	if type(q) ~= "table" then return false end
	local okRead, isQuest, questID = pcall(function() return q.isQuestItem, q.questID end)
	if not okRead or ns.IsSecret(isQuest) or ns.IsSecret(questID) then return true end
	return isQuest == true or type(questID) == "number"
end

-- Every gray item in your bags (0-5), with its value: the sell price times
-- the stack. Gives the slot to delete next (nil when none), the value of
-- every gray item HUDini can read, and how many slots hold one. The next
-- one is the lowest value (Before breaks a tie). A slot that is locked
-- (being moved, traded or sold), or whose quality, stack, lock or price
-- the game will not give (not loaded yet, or secret), is never the next
-- one; an unknown price is not counted. An item the game says has no
-- value counts as worth 0, so it goes first (D-060). A quest item is not
-- counted at all.
function B.GraySlots()
	local best, total, slots = nil, 0, 0
	for bag = 0, LAST_BAG do
		for slot = 1, NumSlots(bag) do
			local info = SlotInfo(bag, slot)
			local id = info and Field(info, "itemID")
			if info and Field(info, "quality") == POOR and not QuestItem(bag, slot, id) then
				slots = slots + 1
				local count = Field(info, "stackCount")
				local price
				if Field(info, "hasNoValue") == true then
					price = 0
				elseif type(id) == "number" then
					local ok, _, _, _, _, _, _, _, _, _, _, p = ItemInfo(id)
					price = ok and Plain(p) or nil
				end
				if type(price) == "number" and type(count) == "number" and count > 0 then
					local this = { bag = bag, slot = slot, itemID = id, count = count, value = price * count,
						link = Field(info, "hyperlink") }
					total = total + this.value
					if Field(info, "isLocked") == false and (not best or Before(this, best)) then best = this end
				end
			end
		end
	end
	return best, total, slots
end

local function Coins(n)
	local F = ns.Feed
	if F and F.Coins then return F.Coins(n, 0) end
	return tostring(n)
end
B.Coins = Coins

-- Delete the gray slot B.GraySlots gives, the way the game lets a click
-- do it: pick it up, check the cursor holds that item, delete what the
-- cursor holds, and check the cursor is empty after. Never in a fight,
-- never while the cursor already holds something, and never while a spell
-- waits for its target or the repair cursor is on: a pick-up then would
-- cast the spell (an enchant) on the gray item, or repair it. Gives what
-- it deleted, or nil.
local function Waiting(fn)
	if not fn then return false end
	local ok, v = pcall(fn)
	return not ok or ns.IsSecret(v) or v and true or false
end

function B.DeleteLowestGray()
	if ns.InCombat() then return end
	if Waiting(SpellIsTargeting) or Waiting(InRepairMode) then return end
	local C = C_Container
	if not (C and C.PickupContainerItem and GetCursorInfo and DeleteCursorItem) then return end
	-- Anything on the cursor (an item, a spell, a macro): leave it be.
	local okHeld, held = pcall(GetCursorInfo)
	if not okHeld or held ~= nil then return end
	local pick = B.GraySlots()
	if not pick then return end
	if not pcall(C.PickupContainerItem, pick.bag, pick.slot) then
		if ClearCursor then pcall(ClearCursor) end
		return
	end
	local ok, kind, id = pcall(GetCursorInfo)
	if ok and Plain(kind) == "item" and Plain(id) == pick.itemID then
		pcall(DeleteCursorItem)
		-- Deleted only when the cursor is empty after it: the game may
		-- refuse, or do nothing, with no error to catch.
		local okAfter, after = pcall(GetCursorInfo)
		if okAfter and after == nil then
			ns.Say(Text("bags.deleteGray.done", pick.link or "?", pick.count, Coins(pick.value)))
			return pick
		end
	end
	-- Not the item HUDini meant: put it back.
	if ClearCursor then pcall(ClearCursor) end
end

--------------------------------------------------------------------------------
-- The numbers on the game's bag buttons
--------------------------------------------------------------------------------

local labels = setmetatable({}, { __mode = "k" }) -- the game's button -> HUDini's number
local gains = setmetatable({}, { __mode = "k" })  -- the game's button -> HUDini's stat marker
local known = {}     -- the bag windows HUDini hooked, in order
local hooked = {}    -- window -> true

-- The two markers, each in its own corner inside the quality border: the
-- stack count is at the bottom right, the upgrade arrow and the junk coin
-- at the top left.
local NUMBER = { store = labels, point = "TOPRIGHT", x = -3, y = -3, r = 0.25, g = 1, b = 0.25 } -- green
local GAIN = { store = gains, point = "BOTTOMLEFT", x = 3, y = 3, r = 1, g = 0.82, b = 0 }         -- gold

local function Label(button, make, kind)
	local fs = kind.store[button]
	if fs or not make then return fs end
	-- Sublevel 7: above the quality border, which is an OVERLAY texture too.
	fs = button:CreateFontString(nil, "OVERLAY", nil, 7)
	fs:SetFontObject("NumberFontNormal")
	fs:SetTextColor(kind.r, kind.g, kind.b)
	fs:SetPoint(kind.point, button, kind.point, kind.x, kind.y)
	kind.store[button] = fs
	return fs
end

local function Put(button, kind, text)
	local fs = Label(button, text ~= nil, kind)
	if not fs then return end
	if text then
		fs:SetText(text)
		fs:Show()
	else
		fs:SetText("")
		fs:Hide()
	end
end

local function Call(obj, method)
	local fn = obj[method]
	if type(fn) ~= "function" then return end
	local ok, v = pcall(fn, obj)
	if ok then return Plain(v) end
end

-- The sell mark: a thin edge just inside the button, one color per kind.
-- Calm colors that are no item quality's: copper for common gear (it sells
-- for coppers), a muted rose for soulbound gear you do not need.
local edges = setmetatable({}, { __mode = "k" }) -- the game's button -> HUDini's four edge textures
B.SELL_COLOR = {
	common = { 0.80, 0.52, 0.25, 0.9 },
	bound = { 0.88, 0.32, 0.38, 0.9 },
}
local EDGE = 2 -- pixels

local function Edge(button, make)
	local e = edges[button]
	if e or not make then return e end
	e = {}
	-- Sublevel 6: above the quality border, under the numbers (7).
	local function Side(a, ax, ay, b, bx, by)
		local t = button:CreateTexture(nil, "OVERLAY", nil, 6)
		t:SetPoint(a, button, a, ax, ay)
		t:SetPoint(b, button, b, bx, by)
		e[#e + 1] = t
		return t
	end
	Side("TOPLEFT", 1, -1, "TOPRIGHT", -1, -1):SetHeight(EDGE)
	Side("BOTTOMLEFT", 1, 1, "BOTTOMRIGHT", -1, 1):SetHeight(EDGE)
	Side("TOPLEFT", 1, -1, "BOTTOMLEFT", 1, 1):SetWidth(EDGE)
	Side("TOPRIGHT", -1, -1, "BOTTOMRIGHT", -1, 1):SetWidth(EDGE)
	edges[button] = e
	return e
end

local function PutEdge(button, kind)
	local e = Edge(button, kind ~= nil)
	if not e then return end
	local color = kind and B.SELL_COLOR[kind]
	for _, t in ipairs(e) do
		if color then
			t:SetColorTexture(color[1], color[2], color[3], color[4])
			t:Show()
		else
			t:Hide()
		end
	end
end

local function PaintButton(button, ctx)
	local up, gain, sell
	local db = HUDiniDB or {}
	local bag, slot = Call(button, "GetBagID"), Call(button, "GetID")
	if type(bag) == "number" and type(slot) == "number" and bag >= 0 and bag <= LAST_BAG then
		local link = BagLink(bag, slot)
		if link then
			if db.showBagUpgrades then up, gain = B.Markers(bag, slot, link) end
			sell = B.SellMark(bag, slot, link, ctx)
		end
	end
	Put(button, NUMBER, up and ("+%d"):format(up) or nil)
	Put(button, GAIN, gain and "+" or nil)
	PutEdge(button, sell)
end

-- The item buttons a bag window shows now.
local function Buttons(window)
	local list = {}
	if type(window.EnumerateValidItems) == "function" then
		local ok = pcall(function()
			for _, button in window:EnumerateValidItems() do list[#list + 1] = button end
		end)
		if ok then return list end
		wipe(list)
	end
	if type(window.Items) == "table" then
		for _, button in ipairs(window.Items) do list[#list + 1] = button end
	end
	return list
end

local function PaintWindow(window)
	if not M.enabled then return end
	local ctx = {}
	for _, button in ipairs(Buttons(window)) do PaintButton(button, ctx) end
	if B.PlaceDeleteButton then B.PlaceDeleteButton() end
end
B.PaintWindow = PaintWindow

-- The game's bag windows: the combined one and one per bag.
local function Windows()
	local out = {}
	if _G.ContainerFrameCombinedBags then out[#out + 1] = _G.ContainerFrameCombinedBags end
	for i = 1, tonumber(_G.NUM_CONTAINER_FRAMES) or 13 do
		local window = _G["ContainerFrame" .. i]
		if window then out[#out + 1] = window end
	end
	return out
end

local function Hook()
	for _, window in ipairs(Windows()) do
		if not hooked[window] then
			hooked[window] = true
			known[#known + 1] = window
			if type(window.UpdateItems) == "function" then
				hooksecurefunc(window, "UpdateItems", PaintWindow)
			end
			window:HookScript("OnShow", PaintWindow)
			-- A window that closes may leave the button to another one.
			window:HookScript("OnHide", function()
				if M.enabled and B.PlaceDeleteButton then B.PlaceDeleteButton() end
			end)
		end
	end
end

local function PaintAll()
	for _, window in ipairs(known) do
		if window:IsShown() then PaintWindow(window) end
	end
end

-- The delete button, outside the top left corner of the bag window that
-- holds your backpack (the combined one, or the backpack's own window):
-- the game stacks other bag windows above it, and the bag bar is below.
-- One button, HUDini's own frame, moved to whichever of them is open.
-- It is one square icon with no words on it (DK, 2026-12-18, TICK-0279):
-- a trash can behind a red no-sign (TICK-0281), HUDini's own drawing
-- (Media/DeleteGray.tga, made by tools/make_delete_icon.py). Its name is
-- the tooltip's first line.
local deleteButton
local DELETE_ICON = "Interface\\AddOns\\" .. ADDON .. "\\Media\\DeleteGray"
-- 26 px square: about the size of the small buttons on the game's bag
-- windows, big enough to read the trash can and the slash.
local DELETE_SIZE = 26

local function ShowTip(self)
	local pick, total = B.GraySlots()
	GameTooltip:SetOwner(self, "ANCHOR_LEFT")
	GameTooltip:SetText(Text("bags.deleteGray"))
	if pick then
		GameTooltip:AddLine(Text("bags.deleteGray.next", pick.link or "?", pick.count, Coins(pick.value)), 1, 1, 1, true)
	else
		GameTooltip:AddLine(Text("bags.deleteGray.none"), 1, 1, 1, true)
	end
	GameTooltip:AddLine(Text("bags.deleteGray.total", Coins(total)), 1, 1, 1, true)
	if ns.InCombat() then GameTooltip:AddLine(Text("bags.deleteGray.fight"), 1, 0.3, 0.3, true) end
	GameTooltip:Show()
end

-- Gray with no gray item to delete, or in a fight.
function B.UpdateDeleteButton()
	local b = deleteButton
	if not b then return end
	b:SetEnabled(B.GraySlots() ~= nil and not ns.InCombat())
	if GameTooltip:IsOwned(b) then ShowTip(b) end
end

local function DeleteButton()
	if deleteButton then return deleteButton end
	local b = M:CreateFrame("Button", nil, UIParent)
	b:SetSize(DELETE_SIZE, DELETE_SIZE)
	-- Each state has its own copy of the icon, and the game draws the one
	-- for the button's state. Pressed: darker and 1 px smaller. Disabled (no
	-- gray item, or in a fight): gray (desaturated) and dimmer.
	b:SetNormalTexture(DELETE_ICON)
	b:SetPushedTexture(DELETE_ICON)
	local pushed = b:GetPushedTexture()
	pushed:SetVertexColor(0.75, 0.75, 0.75)
	pushed:ClearAllPoints()
	pushed:SetPoint("TOPLEFT", b, "TOPLEFT", 1, -1)
	pushed:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -1, 1)
	b:SetDisabledTexture(DELETE_ICON)
	local disabled = b:GetDisabledTexture()
	disabled:SetDesaturated(true)
	disabled:SetVertexColor(0.65, 0.65, 0.65)
	-- The round glow of HUDini's minimap button: the icon is round too.
	b:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight", "ADD")
	b:SetMotionScriptsWhileDisabled(true) -- its tooltip says why it is gray
	b:SetScript("OnClick", function()
		B.DeleteLowestGray()
		B.UpdateDeleteButton()
	end)
	b:SetScript("OnEnter", ShowTip)
	b:SetScript("OnLeave", function(self)
		if GameTooltip:IsOwned(self) then GameTooltip:Hide() end
	end)
	b:Hide()
	deleteButton = b
	return b
end
B.DeleteButton = function() return deleteButton end

-- The open window that holds your backpack, or nil.
local function BackpackWindow()
	local combined = _G.ContainerFrameCombinedBags
	if combined and hooked[combined] and combined:IsShown() then return combined end
	for _, window in ipairs(known) do
		if window ~= combined and window:IsShown() and Call(window, "GetID") == 0 then return window end
	end
end

function B.PlaceDeleteButton()
	local host = M.enabled and HUDiniDB and HUDiniDB.bagDeleteGray and BackpackWindow()
	if not host then
		if deleteButton then deleteButton:Hide() end
		return
	end
	local b = DeleteButton()
	if b:GetParent() ~= host then b:SetParent(host) end
	b:ClearAllPoints()
	b:SetPoint("TOPRIGHT", host, "TOPLEFT", -2, -4)
	b:Show()
	B.UpdateDeleteButton()
end

local pending = false
local function Soon()
	if pending then return end
	pending = true
	M:After(0.1, function()
		pending = false
		PaintAll()
	end)
end

M:On({ "PLAYER_EQUIPMENT_CHANGED", "PLAYER_LEVEL_UP", "BAG_UPDATE_DELAYED", "GET_ITEM_INFO_RECEIVED",
	"SKILL_LINES_CHANGED", "EQUIPMENT_SETS_CHANGED" }, Soon)

-- The button grays in a fight and comes back after it.
M:On({ "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED" }, function() B.UpdateDeleteButton() end)

-- HUDini:Apply calls this after a setting changes: while the part stays on
-- (another of its boxes is on), the open windows paint again.
function ns.ApplyBags()
	if M.enabled then
		PaintAll()
		B.PlaceDeleteButton()
	end
end

function M:OnEnable()
	pending = false
	Hook()
	PaintAll()
end

function M:OnDisable()
	pending = false
	for _, store in ipairs({ labels, gains }) do
		for _, fs in pairs(store) do
			fs:SetText("")
			fs:Hide()
		end
	end
	for _, e in pairs(edges) do
		for _, t in ipairs(e) do t:Hide() end
	end
	local b = B.DeleteButton()
	if b then b:Hide() end
end

ns.On("APPLY", function() ns.ApplyBags() end)
