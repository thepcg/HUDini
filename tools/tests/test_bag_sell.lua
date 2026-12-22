-- Sell marks (DK, 2026-12-18), in Extras/Bags.lua. Two boxes, both on by default:
-- a copper edge on common (white) armor and weapons in your bags, and a
-- rose edge on soulbound gear you do not need (your class cannot use it,
-- not your armor type, or no upgrade). Neither marks a shirt, a tabard, a
-- cosmetic item, an item with no sell price, an item in an equipment set,
-- or a profession tool while you have its profession. What it looks like
-- needs DK's play.

-- Item ID -> name, slot kind, class, subclass, link level, quality, sell
-- price, bind type (1 bind on pickup, 2 bind on equip, 7 account).
local ITEMS = {
	[201] = { "Tattered Cloth Vest", "INVTYPE_CHEST", 4, 1, 5, 1, 12, 0 },
	[202] = { "Worn Shortsword", "INVTYPE_WEAPON", 2, 7, 5, 1, 30, 0 },
	[203] = { "Green Mail Vest", "INVTYPE_CHEST", 4, 3, 20, 2, 300, 2 },
	[204] = { "Broken Fang", "INVTYPE_WEAPON", 2, 15, 3, 0, 5, 0 },     -- gray
	[205] = { "Plain Shirt", "INVTYPE_BODY", 4, 0, 1, 1, 10, 0 },
	[206] = { "Guild Tabard", "INVTYPE_TABARD", 4, 0, 1, 1, 10, 0 },
	[207] = { "Fancy Hat", "INVTYPE_HEAD", 4, 5, 1, 1, 10, 0 },          -- cosmetic
	[208] = { "Quest Boots", "INVTYPE_FEET", 4, 4, 10, 1, 0, 1 },        -- no sell price
	[209] = { "Linen Cloth", "", 7, 5, 5, 1, 2, 0 },                     -- not gear
	[210] = { "Mining Pick", "INVTYPE_WEAPONMAINHAND", 2, 0, 4, 1, 16, 0 },
	[211] = { "Blacksmith Hammer", "INVTYPE_WEAPONMAINHAND", 2, 4, 4, 1, 18, 0 },
	[212] = { "Skinning Knife", "INVTYPE_WEAPONMAINHAND", 2, 15, 4, 1, 16, 0 },
	[213] = { "Fishing Pole", "INVTYPE_2HWEAPON", 2, 20, 5, 1, 5, 0 },
	[214] = { "Sturdy Mining Pick", "INVTYPE_WEAPONMAINHAND", 2, 0, 20, 1, 40, 0 }, -- a tool by its name
	[220] = { "Silk Robe", "INVTYPE_CHEST", 4, 1, 40, 3, 900, 1 },        -- soulbound cloth
	[221] = { "Plate Chest", "INVTYPE_CHEST", 4, 4, 40, 3, 900, 1 },
	[222] = { "Better Plate Chest", "INVTYPE_CHEST", 4, 4, 45, 3, 900, 1 },
	[223] = { "Old Plate Chest", "INVTYPE_CHEST", 4, 4, 35, 3, 900, 1 },
	[224] = { "Chain Hauberk", "INVTYPE_CHEST", 4, 3, 30, 2, 400, 1 },
	[225] = { "Oak Wand", "INVTYPE_RANGEDRIGHT", 2, 19, 30, 2, 400, 1 },
	[226] = { "Heirloom Chest", "INVTYPE_CHEST", 4, 4, 30, 7, 1, 7 },     -- bound to the account
	[227] = { "Quest Ring", "INVTYPE_FINGER", 4, 0, 30, 2, 400, 1 },
	[228] = { "Worn Plate Boots", "INVTYPE_FEET", 4, 4, 30, 1, 40, 1 },   -- white and soulbound
	[230] = { "Plate Ring", "INVTYPE_FINGER", 4, 0, 35, 2, 300, 1 },
	[231] = { "Iron Band", "INVTYPE_FINGER", 4, 0, 25, 2, 300, 1 },
	[232] = { "Plate Boots", "INVTYPE_FEET", 4, 4, 30, 2, 300, 1 },
	[233] = { "Hunting Bow", "INVTYPE_RANGED", 2, 2, 30, 2, 300, 1 },
	[234] = { "Old Bow", "INVTYPE_RANGED", 2, 2, 20, 2, 300, 1 },
	[235] = { "Great Axe", "INVTYPE_2HWEAPON", 2, 1, 40, 2, 300, 1 },
	[236] = { "Fine Chain Hauberk", "INVTYPE_CHEST", 4, 3, 35, 2, 400, 1 },
	[237] = { "Lucky Charm", "INVTYPE_TRINKET", 4, 0, 30, 2, 300, 1 },
	[238] = { "Old Charm", "INVTYPE_TRINKET", 4, 0, 20, 2, 300, 1 },
	[239] = { "Heavy Maul", "INVTYPE_2HWEAPON", 2, 5, 35, 2, 300, 1 },
}
local function Link(id) return ("|cffffffff|Hitem:%d::::::::|h[%s]|h|r"):format(id, ITEMS[id][1]) end
local function IdOf(link) return tonumber(tostring(link):match("item:(%d+)")) end

-- A level 60 warrior (plate) with the game's bag windows.
-- w.bag["bag:slot"] = item ID; w.worn[slot] = item ID you wear.
-- w.bound[id]: soulbound now. w.inSet[id]: in an equipment set.
-- w.profs: { { name, skillLine } } the professions you have.
local function World(opts)
	opts = opts or {}
	local w = H.world()
	local env = w.env
	w.level = opts.level or 60
	w.class, w.className = opts.class or "WARRIOR", "Warrior"
	w.bag, w.worn, w.bound, w.inSet, w.secret, w.stats, w.quality = {}, {}, {}, {}, {}, {}, {}
	w.profs = {}
	w.noValue = {}
	env.issecretvalue = function(v) return v ~= nil and w.secret[v] == true end
	env.HUDiniDB = opts.db or {}
	env.CanDualWield = function() return false end
	env.ItemLocation = {
		CreateFromBagAndSlot = function(_, bag, slot) return { key = bag .. ":" .. slot } end,
		CreateFromEquipmentSlot = function(_, slot) return { key = "worn:" .. slot } end,
	}
	local C_Item = env.C_Item
	C_Item.GetItemInfoInstant = function(item)
		local id = type(item) == "number" and item or IdOf(item)
		local it = id and ITEMS[id]
		if not it then return end
		return id, "", "", it[2], 134, it[3], it[4]
	end
	C_Item.GetItemInfo = function(item)
		local id = IdOf(item)
		local it = id and ITEMS[id]
		if not it then return end
		return it[1], Link(id), it[6], it[5], 1, "", "", 1, it[2], 134, it[7], it[3], it[4], it[8]
	end
	C_Item.GetDetailedItemLevelInfo = function(link)
		local id = IdOf(link)
		return id and ITEMS[id] and ITEMS[id][5]
	end
	C_Item.GetCurrentItemLevel = function() return nil end
	C_Item.GetItemStats = function(link) return w.stats[IdOf(link)] end
	C_Item.GetItemStatDelta = function(new, old)
		if w.noDelta then return nil end
		local a, b = w.stats[IdOf(new)] or {}, w.stats[IdOf(old)] or {}
		local out = {}
		for k, v in pairs(a) do out[k] = (out[k] or 0) + v end
		for k, v in pairs(b) do out[k] = (out[k] or 0) - v end
		return out
	end
	env.C_Container.GetContainerItemLink = function(bag, slot)
		local v = w.bag[bag .. ":" .. slot]
		if type(v) == "number" then return Link(v) end
		return v
	end
	env.C_Container.GetContainerItemInfo = function(bag, slot)
		local id = w.bag[bag .. ":" .. slot]
		if type(id) ~= "number" then return end
		local quality = w.quality[id]
		if quality == nil then quality = ITEMS[id][6] end
		local bound = w.bound[id]
		if bound == nil then bound = ITEMS[id][8] == 1 or ITEMS[id][8] == 7 end
		local noValue = w.noValue[id]
		if noValue == nil then noValue = ITEMS[id][7] == 0 end
		return { itemID = id, quality = quality, isBound = bound, hasNoValue = noValue }
	end
	env.C_Container.GetContainerItemEquipmentSetInfo = function(bag, slot)
		local id = w.bag[bag .. ":" .. slot]
		return w.inSet[id] == true, w.inSet[id] and "Tank" or ""
	end
	env.GetInventoryItemLink = function(_, slot)
		local v = w.worn[slot]
		if type(v) == "number" then return Link(v) end
		return v
	end
	-- The retail profession list: index -> name, ..., skillLine (7th).
	env.GetProfessions = function()
		local out = {}
		for i = 1, #w.profs do out[i] = i end
		return unpack(out)
	end
	env.GetProfessionInfo = function(index)
		local p = w.profs[index]
		if not p then return end
		return p[1], 134, 1, 75, 0, 0, p[2]
	end

	w.updates = 0
	w.buttons = {}
	w.colors = {} -- texture -> { r, g, b, a } it was last given
	w.combined = w:Frame("ContainerFrameCombinedBags", nil)
	w.combined.Items = {}
	w.combined.UpdateItems = function() w.updates = w.updates + 1 end
	env.NUM_CONTAINER_FRAMES = 13
	for _, at in ipairs({ "0:1", "0:2", "1:1", "-1:1" }) do
		local bag, slot = at:match("^(-?%d+):(%d+)$")
		local b = w:Frame(nil, w.combined)
		b.GetBagID = function() return tonumber(bag) end
		b.GetID = function() return tonumber(slot) end
		local make = b.CreateTexture
		b.CreateTexture = function(...)
			local t = make(...)
			t.SetColorTexture = function(self, r, g, bl, a) w.colors[self] = { r, g, bl, a } end
			return t
		end
		w.combined.Items[#w.combined.Items + 1] = b
		w.buttons[at] = b
	end
	w:loadAddon()
	return w
end

local function Update(w) w.combined:UpdateItems() end

-- The sell mark on a bag button: "common", "bound", or nil when none shows.
local function Mark(w, at)
	local button = w.buttons[at]
	local B = w.ns.Bags
	local shown, color = 0, nil
	for _, f in ipairs(w.frames) do
		if f.__h.parent == button and w.colors[f] then
			if f:IsShown() then
				shown = shown + 1
				color = w.colors[f]
			end
		end
	end
	if shown == 0 then return nil end
	H.eq(shown, 4, "four sides of the edge")
	for kind, c in pairs(B.SELL_COLOR) do
		if c[1] == color[1] and c[2] == color[2] and c[3] == color[3] then return kind end
	end
	return "other"
end

local function Put(w, id, at)
	w.bag[at or "0:1"] = id
	Update(w)
	return Mark(w, at or "0:1")
end

--------------------------------------------------------------------------------
-- Common gear
--------------------------------------------------------------------------------

H.test("both sell marks are on by default; the upgrade numbers stay off", function()
	local w = World()
	H.eq(w.ns.defaults.bagSellCommon, true)
	H.eq(w.ns.defaults.bagSellBound, true)
	H.eq(w.env.HUDiniDB.bagSellCommon, true, "a saved table with no key gets it on")
	H.eq(w.env.HUDiniDB.showBagUpgrades, false)
	H.ok(w.ns.GetModule("bags").enabled, "the bag part is on")
end)

H.test("white armor and white weapons get the copper edge", function()
	local w = World()
	H.eq(Put(w, 201), "common", "a white vest")
	H.eq(Put(w, 202), "common", "a white sword")
	H.eq(Put(w, 203), nil, "a green vest, bind on equip: no mark")
	H.eq(Put(w, 204), nil, "a gray item: no mark")
	H.eq(Put(w, 209), nil, "not gear: no mark")
end)

H.test("shirts, tabards, cosmetic items, no sell price and equipment sets get no mark", function()
	local w = World()
	H.eq(Put(w, 205), nil, "a shirt")
	H.eq(Put(w, 206), nil, "a tabard")
	H.eq(Put(w, 207), nil, "a cosmetic item")
	H.eq(Put(w, 208), nil, "no sell price")
	w.inSet[201] = true
	H.eq(Put(w, 201), nil, "in an equipment set")
	w.inSet[201] = nil
	H.eq(Put(w, 201), "common", "out of the set again")
end)

H.test("an item the game says has no value gets no mark", function()
	local w = World()
	w.noValue[201] = true
	H.eq(Put(w, 201), nil, "no value, though it has a price")
	w.noValue[201] = false
	H.eq(Put(w, 201), "common")
end)

H.test("a secret equipment set flag: no mark", function()
	local w = World()
	w.inSet[201] = true
	H.eq(Put(w, 201), nil, "in a set, plain")
	w.secret[true] = true
	H.eq(Put(w, 201), nil, "in a set, secret: the game will not say")
	w.secret[true] = nil
	w.inSet[201] = nil
	H.eq(Put(w, 201), "common", "in no set")
end)

H.test("an equipment set the game will not say about: no mark; no such call: a mark", function()
	local w = World()
	w.env.C_Container.GetContainerItemEquipmentSetInfo = function() error("no item") end
	H.eq(Put(w, 201), nil, "an error: no mark")
	w.env.C_Container.GetContainerItemEquipmentSetInfo = nil
	H.eq(Put(w, 201), "common", "a client with no equipment sets")
end)

H.test("a profession tool: no mark with its profession, a mark without", function()
	local cases = {
		{ 210, "Mining", 186 }, { 211, "Blacksmithing", 164 }, { 212, "Skinning", 393 },
		{ 213, "Fishing", 356 }, { 214, "Mining", 186 },
	}
	for _, c in ipairs(cases) do
		local id, name, line = c[1], c[2], c[3]
		local w = World()
		w.profs = { { "Herbalism", 182 } }
		H.eq(Put(w, id), "common", ITEMS[id][1] .. " without " .. name)
		w.profs = { { "Herbalism", 182 }, { name, line } }
		w:fire("SKILL_LINES_CHANGED")
		w:runTimers()
		H.eq(Mark(w, "0:1"), nil, ITEMS[id][1] .. " with " .. name .. " (a skill change paints again)")
		w.profs = { { name, nil } }
		H.eq(Put(w, id), nil, ITEMS[id][1] .. ": the English name alone also counts")
	end
end)

H.test("the professions from the skills list, when the profession list is empty", function()
	local w = World()
	w.env.GetProfessions = function() end
	w.env.C_SkillInfo = {
		GetNumSkillLines = function() return 3 end,
		GetSkillLineInfo = function(i)
			return ({ { name = "Professions", isHeader = true }, { name = "Mining" }, { name = "Swords" } })[i]
		end,
	}
	H.eq(Put(w, 210), nil, "the mining pick, with Mining in the skills list")
	H.eq(Put(w, 211), "common", "the hammer, with no Blacksmithing")
end)

H.test("an empty profession list, or a skills list with a folded header: a tool gets no mark", function()
	local w = World()
	H.eq(Put(w, 210), nil, "no profession at all in the list: HUDini cannot trust it")
	local folded = false
	w.env.C_SkillInfo = {
		GetNumSkillLines = function() return 2 end,
		GetSkillLineInfo = function(i)
			return ({ { name = "Professions", isHeader = true, isExpanded = not folded }, { name = "Swords" } })[i]
		end,
	}
	H.eq(Put(w, 210), "common", "an open skills list with no Mining: the pick is marked")
	folded = true
	H.eq(Put(w, 210), nil, "the Professions header folded: no mark")
	folded = false
	w.env.GetLocale = function() return "deDE" end
	H.eq(Put(w, 210), nil, "names only, on a German client: no mark")
end)

H.test("a profession list with a secret in it: a tool gets no mark", function()
	local w = World()
	w.profs = { { "Herbalism", 182 } }
	H.eq(Put(w, 210), "common", "plain: no Mining")
	w.secret[182] = true
	w.secret.Herbalism = true
	H.eq(Put(w, 210), nil, "secret: HUDini cannot trust the list")
end)

H.test("a client that answers no way of asking: a tool gets no mark", function()
	local w = World()
	w.env.GetProfessions = nil
	w.env.GetProfessionInfo = nil
	H.eq(Put(w, 210), nil, "the game will not say: no mark")
	H.eq(Put(w, 201), "common", "other white gear still shows")
end)

H.test("the common box off: no copper edge, and the open window paints again at once", function()
	local w = World()
	H.eq(Put(w, 201), "common")
	w.env.HUDiniDB.bagSellCommon = false
	w.ns.HUDini:Apply()
	H.eq(Mark(w, "0:1"), nil, "gone after the change")
	w.env.HUDiniDB.bagSellCommon = true
	w.ns.HUDini:Apply()
	H.eq(Mark(w, "0:1"), "common", "back")
end)

H.test("all four boxes off: the part is off, the edges hide, no events", function()
	local w = World()
	H.eq(Put(w, 201), "common")
	w.env.HUDiniDB.bagSellCommon = false
	w.env.HUDiniDB.bagSellBound = false
	w.env.HUDiniDB.bagDeleteGray = false
	w.ns.UpdateModules()
	local M = w.ns.GetModule("bags")
	H.ok(not M.enabled, "off")
	H.eq(Mark(w, "0:1"), nil, "hidden")
	H.ok(not M.frame:IsEventRegistered("BAG_UPDATE_DELAYED"), "no events")
	Update(w)
	H.eq(Mark(w, "0:1"), nil, "the hook returns at once")
end)

H.test("off from the start: no hooks and no edges", function()
	local w = World({ db = { bagSellCommon = false, bagSellBound = false, bagDeleteGray = false } })
	w.bag["0:1"] = 201
	local hooks = 0
	for _, h in ipairs(w.secureHooks) do
		if h.tbl == w.combined then hooks = hooks + 1 end
	end
	H.eq(hooks, 0, "no hook on the game's bag windows")
	Update(w)
	H.eq(Mark(w, "0:1"), nil)
	for _, f in ipairs(w.frames) do
		H.ok(f.__h.parent ~= w.buttons["0:1"], "no texture made on the button")
	end
end)

H.test("the bank's bags get no mark", function()
	local w = World()
	H.eq(Put(w, 201, "-1:1"), nil)
end)

-- TICK-0110 method: the secret is the value that WOULD show a mark.
H.test("a secret quality, bound flag or sell price shows no mark, and no error", function()
	local w = World()
	w.quality[202] = 2
	H.eq(Put(w, 202), nil, "not common")
	w.quality[202] = 1
	H.eq(Put(w, 202), "common", "common, plain")
	w.secret[1] = true
	H.eq(Put(w, 202), nil, "common, secret")
	w.secret[1] = nil
	w.worn[5] = 221
	w.bound[220] = true
	H.eq(Put(w, 220), "bound", "soulbound, plain")
	w.secret[true] = true
	H.eq(Put(w, 220), nil, "soulbound, secret")
	w.secret[true] = nil
	w.secret[12] = true
	H.eq(Put(w, 201), nil, "a secret sell price")
end)

--------------------------------------------------------------------------------
-- Soulbound gear you do not need
--------------------------------------------------------------------------------

H.test("soulbound cloth on a plate wearer gets the rose edge", function()
	local w = World()
	w.worn[5] = 221
	H.eq(Put(w, 220), "bound", "cloth on a level 60 warrior")
	w.bound[220] = false
	H.eq(Put(w, 220), nil, "the same robe, not bound: it can go to the auction house")
end)

H.test("soulbound gear with a higher item level gets no edge; lower or equal does", function()
	local w = World()
	w.worn[5] = 221                        -- 40
	H.eq(Put(w, 222), nil, "45 over 40: an upgrade")
	H.eq(Put(w, 223), "bound", "35 under 40, no stats: no upgrade")
	H.eq(Put(w, 221), "bound", "the same item level and stats")
end)

H.test("a lower item level with a stat gain is an upgrade: no edge", function()
	local w = World()
	w.worn[5] = 221
	w.stats[223] = { ITEM_MOD_STRENGTH_SHORT = 12 }
	w.stats[221] = { ITEM_MOD_STRENGTH_SHORT = 5 }
	H.eq(Put(w, 223), nil, "+7 strength")
	w.stats[223] = { ITEM_MOD_STRENGTH_SHORT = 3 }
	H.eq(Put(w, 223), "bound", "-2 strength")
end)

H.test("a compare the game gives no answer for: the item level decides", function()
	local w = World()
	w.worn[5] = 221
	w.noDelta = true
	H.eq(Put(w, 223), "bound", "lower, no compare")
	H.eq(Put(w, 222), nil, "higher, no compare")
end)

H.test("a secret in the compare: no edge", function()
	local w = World()
	w.worn[5] = 221
	w.stats[223] = { ITEM_MOD_STRENGTH_SHORT = 3 }
	w.stats[221] = { ITEM_MOD_STRENGTH_SHORT = 5 }
	H.eq(Put(w, 223), "bound", "plain: a loss")
	w.secret[-2] = true
	H.eq(Put(w, 223), nil, "a secret change")
end)

H.test("an empty slot: any gear for it is an upgrade", function()
	local w = World()
	H.eq(Put(w, 223), nil, "nothing worn on the chest")
end)

H.test("a weapon your class cannot use gets the rose edge", function()
	local w = World()
	H.eq(Put(w, 225), "bound", "a wand on a warrior")
end)

H.test("armor type by level: mail is a warrior's type before 40, not after", function()
	local w = World({ level = 30 })
	w.worn[5] = 221                        -- 40, but level 30 here: the compare decides
	w.stats[224] = { RESISTANCE0_NAME = 200 }
	H.eq(Put(w, 224), nil, "mail with more armor at level 30: an upgrade")
	w.level = 40
	H.eq(Put(w, 224), "bound", "mail at level 40, plate worn: not your armor type")
	w.level = 39
	w.class = "PRIEST"
	H.eq(Put(w, 224), "bound", "mail on a priest: your class cannot wear it")
end)

H.test("a level 40 warrior who still wears mail: the compare decides, not the type", function()
	local w = World({ level = 40 })
	w.worn[5] = 224                        -- mail, 30
	H.eq(Put(w, 236), nil, "better mail, 35 over 30: an upgrade")
	w.worn[5] = 236
	H.eq(Put(w, 224), "bound", "worse mail, 30 under 35: no upgrade")
	w.worn[5] = nil
	H.eq(Put(w, 224), nil, "nothing worn there: mail fills the slot")
	H.eq(Put(w, 220), nil, "nor is cloth called wrong over an empty slot")
	w.worn[5] = 224
	H.eq(Put(w, 220), "bound", "cloth under the mail you wear: not your armor type")
end)

H.test("trinkets compare with the lower of two; a two-hand weapon with the main hand", function()
	local w = World()
	w.worn[13], w.worn[14] = 237, 238      -- 30 and 20
	H.eq(Put(w, 237), nil, "30 over the lower 20")
	w.worn[14] = 237
	H.eq(Put(w, 238), "bound", "20 under both")
	w.worn[16] = 235                       -- a level 40 axe
	H.eq(Put(w, 239), "bound", "a 35 maul under the 40 axe")
	w.worn[16] = 202                       -- a level 5 sword
	H.eq(Put(w, 239), nil, "a 35 maul over the 5 sword")
end)

H.test("rings compare with the lower of your two", function()
	local w = World()
	w.worn[11], w.worn[12] = 230, 231      -- 35 and 25
	H.eq(Put(w, 227), nil, "30 over the lower 25")
	w.worn[12] = 230
	H.eq(Put(w, 227), "bound", "30 under both")
end)

H.test("a bow compares with the ranged slot, never with a melee weapon", function()
	local w = World({ class = "HUNTER" })
	w.worn[16] = 235                       -- a level 40 axe in the main hand
	w.worn[18] = 234                       -- a level 20 bow
	H.eq(Put(w, 233), nil, "30 over the bow's 20: an upgrade, though the axe is 40")
	w.worn[18] = 233
	H.eq(Put(w, 234), "bound", "20 under the bow's 30")
	w.worn[18] = nil
	H.eq(Put(w, 234), nil, "nothing in the ranged slot: the game cannot say")
end)

H.test("gear bound to your account gets no edge", function()
	local w = World()
	w.worn[5] = 222
	H.eq(Put(w, 226), nil, "bound to the account")
end)

H.test("a required level above yours: no rose edge", function()
	local w = World({ level = 20 })
	w.env.C_Item.GetItemInfo = (function(fn)
		return function(item)
			local r = { fn(item) }
			r[5] = 30
			return unpack(r, 1, 14)
		end
	end)(w.env.C_Item.GetItemInfo)
	w.worn[5] = 221
	H.eq(Put(w, 223), nil, "it needs level 30")
end)

H.test("white soulbound gear you do not need shows the rose edge, not the copper", function()
	local w = World()
	w.worn[8] = 232                        -- 30
	H.eq(Put(w, 228), "bound", "both: the rose edge")
	w.env.HUDiniDB.bagSellBound = false
	w.ns.HUDini:Apply()
	H.eq(Mark(w, "0:1"), "common", "the bound box off: copper")
end)

H.test("a soulbound tool with its profession gets no edge either", function()
	local w = World()
	w.bound[210] = true
	w.worn[16] = 202
	w.profs = { { "Mining", 186 } }
	H.eq(Put(w, 210), nil)
end)

H.test("a gear change paints the open window again", function()
	local w = World()
	w.worn[5] = 221
	H.eq(Put(w, 223), "bound")
	w.worn[5] = nil
	w:fire("PLAYER_EQUIPMENT_CHANGED", 5, true)
	w:runTimers()
	H.eq(Mark(w, "0:1"), nil, "the chest is empty now: an upgrade")
end)

H.test("the two edges have different colors, and neither is the upgrade marks' green or gold", function()
	local w = World()
	local C = w.ns.Bags.SELL_COLOR
	H.ok(C.common[1] ~= C.bound[1] or C.common[2] ~= C.bound[2], "two colors")
	for _, c in pairs(C) do
		H.ok(not (c[1] < 0.5 and c[2] > 0.9), "not green")
		H.ok(not (c[1] > 0.9 and c[2] > 0.7 and c[3] < 0.2), "not gold")
	end
end)
