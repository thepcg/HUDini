-- Delete lowest value item (DK, 2026-12-18), in Extras/Bags.lua: a button above
-- the bag window that holds your backpack. One click deletes the bag slot
-- of gray (poor) items worth least: sell price times the stack. A tie
-- goes to the smaller stack, then the lowest bag and slot. Bags 0-5 only,
-- never a locked slot, never with an item on the cursor, never in a fight.
-- A box hides it; it starts shown. Whether the game lets an addon delete
-- this way needs DK's play.

-- Item ID -> name, quality (0 gray, 1 white), sell price in copper, item
-- class (12 quest; default 15, other).
local ITEMS = {
	[307] = { "Smelly Quest Rag", 0, 0, 12 },  -- a gray quest item with no price
	[308] = { "Tattered Note", 0, 0 },          -- tied to a quest by the game
	[301] = { "Frayed Bracers", 0, 20 },
	[302] = { "Murloc Eye", 0, 4 },
	[303] = { "Broken Tooth", 0, 20 },
	[304] = { "Cheap Shirt", 1, 1 },     -- white, cheaper than any gray
	[305] = { "Torn Pelt", 0, 5 },
	[306] = { "Cracked Stone", 0, 2 },
}
local function Link(id) return ("|cff9d9d9d|Hitem:%d::::::::|h[%s]|h|r"):format(id, ITEMS[id][1]) end

-- w.slots["bag:slot"] = { id, count, locked }. w.held: the item ID on the
-- cursor, or nil. w.deleted: what DeleteCursorItem took.
local function World(opts)
	opts = opts or {}
	local w = H.world()
	local env = w.env
	w.slots, w.deleted, w.noPrice = {}, {}, {}
	env.HUDiniDB = opts.db or { bagSellCommon = false, bagSellBound = false }
	env.C_Item.GetItemInfo = function(item)
		local id = tonumber(item) or tonumber(tostring(item):match("item:(%d+)"))
		local it = id and ITEMS[id]
		if not it or w.noPrice[id] then return end
		return it[1], Link(id), it[2], 5, 1, "", "", 20, "", 134, it[3], 15, 0, 0
	end
	env.C_Item.GetItemInfoInstant = function(item)
		local id = tonumber(item)
		local it = id and ITEMS[id]
		if not it then return end
		return id, "", "", "", 134, it[4] or 15, 0
	end
	w.quest = {}
	env.C_Container.GetContainerItemQuestInfo = function(bag, slot)
		local s = w.slots[bag .. ":" .. slot]
		local q = s and w.quest[s[1]]
		return { isQuestItem = q ~= nil, questID = q, isActive = q ~= nil }
	end
	env.C_Container.GetContainerNumSlots = function(bag) return (bag >= -1 and bag <= 11) and 4 or 0 end
	env.C_Container.GetContainerItemInfo = function(bag, slot)
		local s = w.slots[bag .. ":" .. slot]
		if not s then return end
		local id = s[1]
		return { itemID = id, stackCount = s[2], quality = ITEMS[id][2], isLocked = s[3] == true,
			hyperlink = Link(id), hasNoValue = ITEMS[id][3] == 0 }
	end
	env.C_Container.GetContainerItemLink = function(bag, slot)
		local s = w.slots[bag .. ":" .. slot]
		return s and Link(s[1])
	end
	env.C_Container.PickupContainerItem = function(bag, slot)
		if w.pickFails then error("no") end
		w.picked = bag .. ":" .. slot
		local s = w.slots[w.picked]
		w.held = s and (w.wrongPick or s[1])
	end
	env.GetCursorInfo = function()
		if w.heldSpell then return "spell", 1, "spell" end
		if w.held then return "item", w.held, Link(w.held) end
	end
	env.DeleteCursorItem = function()
		if w.refuse or not w.held then return end
		w.deleted[#w.deleted + 1] = w.picked
		w.slots[w.picked] = nil
		w.held = nil
	end
	env.ClearCursor = function() w.held, w.cleared = nil, true end

	w.combined = w:Frame("ContainerFrameCombinedBags", nil)
	w.combined.Items = {}
	w.combined.UpdateItems = function() end
	w.backpack = w:Frame("ContainerFrame1", nil)
	w.backpack.Items = {}
	w.backpack.UpdateItems = function() end
	w.backpack.GetID = function() return 0 end
	w.bag2 = w:Frame("ContainerFrame2", nil)
	w.bag2.Items = {}
	w.bag2.GetID = function() return 1 end
	env.NUM_CONTAINER_FRAMES = 13
	w:loadAddon()
	return w
end

local function Next(w) return (w.ns.Bags.GraySlots()) end
local function Button(w) return w.ns.Bags.DeleteButton() end
local function Click(w) w:Run(Button(w), "OnClick") end

H.test("the button is shown by default, left of the combined bags' top", function()
	local w = World()
	H.eq(w.ns.defaults.bagDeleteGray, true)
	w.slots["0:1"] = { 301, 1 }
	w.combined:UpdateItems()
	local b = Button(w)
	H.ok(b and b:IsShown(), "shown")
	H.ok(b:GetParent() == w.combined, "on the combined bags")
	local point, to, rel = b:GetPoint(1)
	H.eq(point, "TOPRIGHT")
	H.ok(to == w.combined, "anchored to the window")
	H.eq(rel, "TOPLEFT")
	H.eq(b:GetText(), nil, "no words on it: its name is in the tooltip (TICK-0279)")
end)

-- TICK-0279: one square icon with no words on it, a trash can behind a red
-- no-sign (TICK-0281); its name is the tooltip's first line.
local ICON = "Interface\\AddOns\\HUDini\\Media\\DeleteGray"

-- The texture the game draws for the button's state: the disabled one
-- while it is disabled and has one, else the normal one.
local function Drawn(b)
	if not b:IsEnabled() and b:GetDisabledTexture() then return b:GetDisabledTexture() end
	return b:GetNormalTexture()
end

H.test("the button is one square icon, Media\\DeleteGray, with no words on it", function()
	local w = World()
	w.slots["0:1"] = { 301, 1 }
	w.combined:UpdateItems()
	local b = Button(w)
	H.eq(b:GetText() or "", "", "no text on the button")
	local width, height = b:GetSize()
	H.ok(width and width > 0, "it has a size")
	H.eq(width, height, "square")
	H.ok(b:GetNormalTexture(), "a normal texture")
	H.eq(b:GetNormalTexture():GetTexture(), ICON)
	H.eq(b:GetPushedTexture():GetTexture(), ICON, "pressed: the same icon")
	H.eq(b:GetDisabledTexture():GetTexture(), ICON, "disabled: the same icon")
	H.ok(b:GetHighlightTexture(), "a glow on hover")
end)

H.test("the icon is gray and dimmer while disabled, in full color while enabled", function()
	local w = World()
	w.slots["0:1"] = { 301, 1 }
	w.combined:UpdateItems()
	local b = Button(w)
	H.ok(b:IsEnabled(), "a gray item: enabled")
	H.eq(Drawn(b):IsDesaturated(), false, "full color")
	H.eq((Drawn(b):GetVertexColor()), 1, "full brightness")
	w.combat = true
	w:fire("PLAYER_REGEN_DISABLED")
	H.ok(not b:IsEnabled(), "in a fight: disabled")
	H.eq(Drawn(b):IsDesaturated(), true, "gray")
	H.ok((Drawn(b):GetVertexColor()) < 1, "dimmer")
	w.combat = false
	w:fire("PLAYER_REGEN_ENABLED")
	H.eq(Drawn(b):IsDesaturated(), false, "full color after the fight")
	Click(w)
	H.ok(not b:IsEnabled(), "no gray item left: disabled")
	H.eq(Drawn(b):IsDesaturated(), true, "gray with no gray item")
end)

H.test("the tooltip's first line is the button's name, the lines under it as before", function()
	local w = World()
	w.slots["0:1"] = { 301, 1 }
	w.combined:UpdateItems()
	local b = Button(w)
	w:Run(b, "OnEnter")
	local tip = w.env.GameTooltip
	H.eq(tip:GetText(), "Delete lowest value item", "the first line")
	H.eq(tip:GetText(), w.ns.Text("bags.deleteGray"), "the bags.deleteGray text")
	H.ok(tip.__h.lines[1]:find("Next: ", 1, true), "the next item under it")
	Click(w)
	w:Run(b, "OnEnter")
	H.eq(tip:GetText(), "Delete lowest value item", "disabled: the same first line")
	H.eq(tip.__h.lines[1], "No gray items in your bags.")
end)

H.test("DK's example: a 20c gray bracer goes before 20 eyes at 4c", function()
	local w = World()
	w.slots["0:1"] = { 302, 20 }           -- 80c
	w.slots["1:3"] = { 301, 1 }            -- 20c
	local pick, total, slots = w.ns.Bags.GraySlots()
	H.eq(pick.bag .. ":" .. pick.slot, "1:3", "the bracer first")
	H.eq(pick.value, 20)
	H.eq(total, 100, "the value of all gray items")
	H.eq(slots, 2)
	w.combined:UpdateItems()
	Click(w)
	H.eq(w.deleted[1], "1:3", "one press deletes the bracer")
	H.eq(#w.deleted, 1, "one slot per press")
	H.ok(H.printed(w, "Deleted |cff9d9d9d|Hitem:301"), "a chat line names it")
	H.eq(Next(w).bag .. ":" .. Next(w).slot, "0:1", "the eyes are next")
	Click(w)
	H.eq(w.deleted[2], "0:1", "the whole stack of eyes")
	H.eq(Next(w), nil, "none left")
	H.ok(not Button(w):IsEnabled(), "gray with no gray item left")
end)

H.test("a tie: the smaller stack first, then the lower bag, then the lower slot", function()
	local w = World()
	w.slots["0:1"] = { 305, 4 }            -- 20c in 4
	w.slots["2:1"] = { 303, 1 }            -- 20c in 1
	H.eq(Next(w).bag, 2, "the single item before the stack of 4")
	w.slots["0:2"] = { 301, 1 }            -- 20c in 1, a lower bag
	H.eq(Next(w).bag .. ":" .. Next(w).slot, "0:2", "the lower bag")
	w.slots["0:1"] = { 303, 1 }
	H.eq(Next(w).bag .. ":" .. Next(w).slot, "0:1", "the lower slot")
end)

H.test("only gray items: white gear is never deleted, however cheap", function()
	local w = World()
	w.slots["0:1"] = { 304, 1 }            -- white, 1c
	w.slots["0:2"] = { 301, 1 }            -- gray, 20c
	H.eq(Next(w).slot, 2)
	w.slots["0:2"] = nil
	H.eq(Next(w), nil, "no gray: nothing to delete")
	local _, total = w.ns.Bags.GraySlots()
	H.eq(total, 0)
end)

H.test("a locked slot is never next, but its value counts", function()
	local w = World()
	w.slots["0:1"] = { 306, 1, true }      -- 2c, locked
	w.slots["0:2"] = { 301, 1 }
	local pick, total = w.ns.Bags.GraySlots()
	H.eq(pick.slot, 2, "the locked one is skipped")
	H.eq(total, 22)
end)

H.test("only bags 0-5: never the bank or its bags", function()
	local w = World()
	w.slots["-1:1"] = { 306, 1 }           -- the bank
	w.slots["6:1"] = { 306, 1 }            -- a bank bag
	w.slots["5:1"] = { 301, 1 }            -- the reagent bag
	local pick, total = w.ns.Bags.GraySlots()
	H.eq(pick.bag, 5)
	H.eq(total, 20, "the bank's items do not count")
end)

H.test("an item whose price the game has not given yet is never next", function()
	local w = World()
	w.slots["0:1"] = { 306, 1 }
	w.slots["0:2"] = { 301, 1 }
	w.noPrice[306] = true
	local pick, total = w.ns.Bags.GraySlots()
	H.eq(pick.slot, 2)
	H.eq(total, 20)
end)

H.test("nothing is deleted with an item on the cursor, or in a fight", function()
	local w = World()
	w.slots["0:1"] = { 301, 1 }
	w.combined:UpdateItems()
	w.held = 304
	Click(w)
	H.eq(#w.deleted, 0, "the cursor holds the shirt")
	H.eq(w.held, 304, "and still does")
	w.held = nil
	w.combatFlag = true                    -- the event runs before lockdown is on
	w.env.UnitAffectingCombat = function() return w.combatFlag end
	w:fire("PLAYER_REGEN_DISABLED")
	H.ok(not Button(w):IsEnabled(), "gray from the first moment of a fight")
	w:Run(Button(w), "OnEnter")
	local lines = w.env.GameTooltip.__h.lines
	H.eq(lines[#lines], "Not in a fight.", "and the tooltip says so")
	Click(w)
	H.eq(#w.deleted, 0, "a click then does nothing")
	w.combatFlag = false
	w:fire("PLAYER_REGEN_ENABLED")
	w.heldSpell = true
	Click(w)
	H.eq(#w.deleted, 0, "a spell on the cursor: nothing")
	w.heldSpell = nil
	w.combat = true
	w:fire("PLAYER_REGEN_DISABLED")
	H.ok(not Button(w):IsEnabled(), "gray in a fight")
	Click(w)
	H.eq(#w.deleted, 0, "a click in a fight does nothing")
	w.combat = false
	w:fire("PLAYER_REGEN_ENABLED")
	H.ok(Button(w):IsEnabled(), "back after the fight")
	Click(w)
	H.eq(#w.deleted, 1)
end)

H.test("the cursor picks up another item than meant: it goes back, nothing is deleted", function()
	local w = World()
	w.slots["0:1"] = { 301, 1 }
	w.combined:UpdateItems()
	w.wrongPick = 302
	Click(w)
	H.eq(#w.deleted, 0)
	H.ok(w.cleared, "the cursor was cleared")
end)

H.test("no gray items: the button is gray and its tooltip says so", function()
	local w = World()
	w.slots["0:1"] = { 304, 1 }
	w.combined:UpdateItems()
	local b = Button(w)
	H.ok(not b:IsEnabled(), "gray")
	w:Run(b, "OnEnter")
	local lines = w.env.GameTooltip.__h.lines
	H.eq(lines[1], "No gray items in your bags.")
end)

H.test("the tooltip names the next item, its value, and the value of all", function()
	local w = World()
	w.slots["0:1"] = { 302, 20 }
	w.slots["0:2"] = { 301, 1 }
	w.combined:UpdateItems()
	local b = Button(w)
	w:Run(b, "OnEnter")
	local lines = w.env.GameTooltip.__h.lines
	H.ok(lines[1]:find("Next: |cff9d9d9d|Hitem:301", 1, true), "the bracer: " .. tostring(lines[1]))
	H.ok(lines[1]:find(" x1, worth 20", 1, true), "x1, worth 20c")
	H.ok(lines[2]:find("All gray items in your bags: 1", 1, true), "1s: " .. tostring(lines[2]))
end)

H.test("the box off hides the button; on brings it back", function()
	local w = World()
	w.slots["0:1"] = { 301, 1 }
	w.combined:UpdateItems()
	H.ok(Button(w):IsShown())
	w.env.HUDiniDB.bagDeleteGray = false
	w.ns.HUDini:Apply()
	H.ok(not Button(w):IsShown(), "hidden")
	w.env.HUDiniDB.bagDeleteGray = true
	w.ns.HUDini:Apply()
	H.ok(Button(w):IsShown(), "back")
end)

H.test("off from the start: no button is made", function()
	local w = World({ db = { bagSellCommon = false, bagSellBound = false, bagDeleteGray = false } })
	w.slots["0:1"] = { 301, 1 }
	w.combined:UpdateItems()
	H.eq(Button(w), nil)
end)

H.test("one window per bag: the button sits on the backpack's window", function()
	local w = World()
	w.slots["0:1"] = { 301, 1 }
	w.combined:Hide()
	w.backpack:UpdateItems()
	w.ns.Bags.PlaceDeleteButton()
	local b = Button(w)
	H.ok(b:GetParent() == w.backpack, "on the backpack")
	w.backpack:Hide()
	w:Run(w.backpack, "OnHide")
	H.ok(not b:IsShown(), "hidden when the backpack closes")
end)

H.test("the game refuses the delete: no chat line, the item goes back", function()
	local w = World()
	w.slots["0:1"] = { 301, 1 }
	w.combined:UpdateItems()
	w.refuse = true
	H.eq(w.ns.Bags.DeleteLowestGray(), nil, "nothing deleted")
	H.ok(not H.printed(w, "Deleted"), "no Deleted line")
	H.ok(w.cleared, "the cursor was cleared")
	H.ok(w.slots["0:1"], "the bracer is still there")
end)

H.test("the button follows the open window: combined, then the backpack, then none", function()
	local w = World()
	w.slots["0:1"] = { 301, 1 }
	w.combined:UpdateItems()
	local b = Button(w)
	H.ok(b:GetParent() == w.combined)
	w.combined:Hide()
	w:Run(w.combined, "OnHide")
	H.ok(b:GetParent() == w.backpack, "the backpack's window is open: it moves there")
	H.ok(b:IsShown())
	w.backpack:Hide()
	w:Run(w.backpack, "OnHide")
	H.ok(not b:IsShown(), "no bag window open: hidden")
	w.combined:Show()
	w:Run(w.combined, "OnShow")
	H.ok(b:IsShown() and b:GetParent() == w.combined, "back on the combined bags")
end)

H.test("a quest item is never deleted, though it is gray and worth nothing", function()
	local w = World()
	w.slots["0:1"] = { 307, 1 }            -- quest class, no price
	w.slots["0:2"] = { 301, 1 }            -- 20c
	H.eq(Next(w).slot, 2, "the bracer goes, not the quest item")
	w.slots["0:1"] = { 308, 1 }            -- no price, tied to a quest
	w.quest[308] = 1234
	H.eq(Next(w).slot, 2, "an item the game ties to a quest")
	w.quest[308] = nil
	H.eq(Next(w).slot, 1, "the same item, no quest: worth 0, it goes first (D-060)")
end)

H.test("a spell waiting for its target, or the repair cursor: nothing is picked up", function()
	for _, name in ipairs({ "SpellIsTargeting", "InRepairMode" }) do
		local w = World()
		w.slots["0:1"] = { 301, 1 }
		w.combined:UpdateItems()
		local on = true
		w.env[name] = function() return on end
		Click(w)
		H.eq(w.picked, nil, name .. ": no pick-up")
		H.eq(#w.deleted, 0, name)
		on = false
		Click(w)
		H.eq(#w.deleted, 1, name .. " off: deleted")
	end
end)

H.test("a pick-up that fails clears the cursor", function()
	local w = World()
	w.slots["0:1"] = { 301, 1 }
	w.pickFails = true
	H.eq(w.ns.Bags.DeleteLowestGray(), nil)
	H.ok(w.cleared, "cleared")
	H.eq(#w.deleted, 0)
end)
