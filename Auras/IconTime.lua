--[[--------------------------------------------------------------------------
	HUDini - Buff time on icons

	A self-buff on you shows its time left on the icon that casts it. Eat, and
	the food icon counts down.

	The time goes into a Cooldown widget as a DurationObject, which keeps
	ticking on its own. A fight hides your buffs from every read, so then the
	game's own aura container draws a spell's buff time and charges on its
	icon (TICK-0159). An icon with no container, and an item's icon, is left
	as it was when no read answers.
----------------------------------------------------------------------------]]

local ADDON, ns = ...

local HUDini = ns.HUDini
local Plain = ns.Plain
local Auras = ns.Auras
local AuraNames, AurasHidden, ClearCharges, ClearTime = ns.AuraNames, ns.AurasHidden, Auras.ClearCharges, Auras.ClearTime
local FindAura, ShowCharges, ShowTime = Auras.FindAura, Auras.ShowCharges, Auras.ShowTime

--------------------------------------------------------------------------------
-- The game draws the buff in a fight (TICK-0159)
--
-- Under the restriction (AurasHidden) addon code reads nothing about your
-- own auras: no lookup by name, spell ID or instance ID answers, and the
-- UNIT_AURA payload is secret (DK's probe, 2026-11-21). The game's own aura
-- container still sees them. So each spell icon gets one, with one aura
-- slot for that spell's buff, matched by spell ID. While your auras are
-- hidden the container is on and draws the buff's time and charges over
-- the icon, and HUDini's own time and charges on that icon clear. While
-- they read, it is off (off clears it) and HUDini draws them as before.
--
-- Facts, from the game's source (Blizzard_CustomAuraContainer.lua,
-- Blizzard_CustomAuraButton.lua, Blizzard_AuraContainerSlots.lua) and
-- Auras/AuraRows.lua:
-- - AddAuraSlot makes the slot's button at once and gives it to
--   initializeFrame. After that HUDini may not touch the button while
--   auras are secret, so every part is set there.
-- - The slot matches spell IDs only (includeSpellIDs; allowed for helpful
--   auras on you): the icon's spell, and each spell ID HUDini read from a
--   buff of the icon's names while your auras read, kept per class. A
--   buff whose ID was never read shows no time or charges in a fight.
-- - With no formatter the game writes a count only over 1 (a formatter
--   gets the count, which can be secret): the last charge shows no number
--   in a fight.
-- - The button shows and hides itself with the buff. It has no picture of
--   its own (no SetIcon): the icon's own picture stays. HUDini gives it a
--   thin cover at the edge, from the icon's picture (MakeCover), for the
--   red edge under it (TICK-0168).
-- - The container is made, placed and sized only out of a fight. It is a
--   child of the HUD's anchor, on the icon's own point, not a child of the
--   icon or anchored to it: the icons and the body hide in a fight, and a
--   protected child would block that (Auras/AuraRows.lua, top). Switching
--   it on and off (SetEnabled) works in a fight. It takes the body's alpha
--   as the body fades.
-- - An on container listens to every change of your auras, so only an icon
--   that may show a buff gets one: one with a spell ID HUDini read for its
--   names, or with more names than its spell's own (an aura map). Fireball
--   gets none. Its spell IDs are worked out again only when they can change.
-- - A buff of the icon's names that the slot cannot match (its ID was never
--   read) still gets its time from the cast (TICK-0135), drawn by HUDini.
--------------------------------------------------------------------------------

local body = HUDini.body

-- Call a method that may not exist on this client.
local function Try(f, method, ...)
	local fn = f[method]
	if type(fn) ~= "function" then return false end
	return pcall(fn, f, ...)
end
Auras.Try = Try

-- Spell IDs read from your buffs, by buff name, for this class:
-- { [name] = { [spellID] = true } }. Saved, so a fight right after login
-- knows them too.
local function KnownIDs()
	local cdb = ns.ClassDB()
	cdb.auraSpellIDs = cdb.auraSpellIDs or {}
	return cdb.auraSpellIDs
end
Auras.KnownIDs = KnownIDs

-- Goes up each time a new ID is kept, so each slot works its IDs out again.
local knownVersion = 0

local function LearnID(name, data)
	local ok, id = pcall(function() return data.spellId end)
	id = ok and Plain(id) or nil
	if type(id) ~= "number" then return end
	local known = KnownIDs()
	known[name] = known[name] or {}
	if known[name][id] then return end
	known[name][id] = true
	knownVersion = knownVersion + 1
end
Auras.LearnID = LearnID

-- The spell IDs an icon's slot matches, as a set, and as one string that
-- changes when the set does.
local function SlotIDs(e)
	local set, list = {}, {}
	local function Add(id)
		if type(id) == "number" and not set[id] then
			set[id] = true
			list[#list + 1] = id
		end
	end
	Add(Plain(e.spellID))
	local known = KnownIDs()
	for _, name in ipairs(AuraNames(e)) do
		for id in pairs(known[name] or {}) do Add(id) end
	end
	table.sort(list)
	return set, table.concat(list, " ")
end

-- True when the icon may show a buff, so it is worth a container (above).
local function MayShowBuff(e)
	local names = AuraNames(e)
	if #names > 1 then return true end
	local known = KnownIDs()
	for _, name in ipairs(names) do
		if known[name] and next(known[name]) then return true end
	end
	return false
end

-- The slot's IDs for this icon now, worked out again only when the icon's
-- entry, its spell or the kept IDs changed.
local function WantedIDs(s, e)
	if s.forEntry ~= e or s.forSpell ~= e.spellID or s.forVersion ~= knownVersion then
		s.wantSet, s.wantKey = SlotIDs(e)
		s.forEntry, s.forSpell, s.forVersion = e, e.spellID, knownVersion
	end
	return s.wantSet, s.wantKey
end
Auras.WantedIDs = WantedIDs

-- Set below, with what HUDini last saw of each buff (TICK-0164).
Auras.UpdateUnder = function() end -- the red layer under the slot's button (TICK-0168), set below

-- The slot's button, from the game's own code (maybe in a fight). Its
-- parts copy the icon's own: the time bottom left in green (StyleBuffTime),
-- the charges bottom right. It takes no mouse, so the icon's own tooltip
-- still shows under it. The game shows and hides it with the buff. In a
-- fight the button is closed to HUDini (DenyTaintedAccessWhenAurasAreSecret,
-- Blizzard_AuraContainerShared.lua) and its shown state is secret: HUDini
-- touches nothing on it then.
local function DressSlot(button, box, size)
	button:ClearAllPoints()
	button:SetPoint("CENTER", box, "CENTER")
	button:SetSize(size, size)
	Try(button, "SetMouseMotionEnabled", false)
	Try(button, "SetMouseClickEnabled", false)

	local cd = CreateFrame("Cooldown", nil, button, "CooldownFrameTemplate")
	cd:SetAllPoints(button)
	ns.StyleBuffTime(cd)
	Try(button, "SetDurationCooldown", cd)

	local count = button:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
	count:SetPoint("BOTTOMRIGHT", -1, 2)
	count:SetJustifyH("RIGHT")
	Try(button, "SetApplicationCount", count, {})
end

-- The red edge under the slot's button (TICK-0168, option B). The button
-- draws no picture of its own, so it gets a cover (MakeCover): the same
-- edge strips cut from the icon's own picture. The game shows the button,
-- and with it the cover, while the buff is on: the edge looks as it always
-- does. The game hides it when the buff ends, in a fight too: the red edge
-- shows. HUDini reads nothing to show it: it is up while the container is
-- on and the buff would count as missing if it were off (UpdateUnder). The
-- game's button does the rest. No sound: HUDini never learns the buff ended.
-- Only an edge: a cover over the whole icon would hide its key, count,
-- cooldown and proc glow.
local UNDER_COLOR = ns.Theme.missing
Auras.UNDER_COLOR = UNDER_COLOR
local UNDER_EDGE  = 2                     -- pixels, inside the icon
local CROP_LO, CROP_HI = 0.07, 0.93       -- the icon picture's crop (HUD/Icons.lua CreateIcon)
Auras.CROP_HI = CROP_HI
Auras.CROP_LO = CROP_LO

-- One strip for each side: its two points on the frame, and whether it
-- runs across (its height is the edge) or down (its width is).
local SIDES = {
	{ "TOPLEFT", "TOPRIGHT", true },
	{ "BOTTOMLEFT", "BOTTOMRIGHT", true },
	{ "TOPLEFT", "BOTTOMLEFT", false },
	{ "TOPRIGHT", "BOTTOMRIGHT", false },
}

local function Strips(parent, layer)
	local list = {}
	for i, side in ipairs(SIDES) do
		local t = parent:CreateTexture(nil, layer)
		t:SetPoint(side[1])
		t:SetPoint(side[2])
		if side[3] then t:SetHeight(UNDER_EDGE) else t:SetWidth(UNDER_EDGE) end
		list[i] = t
	end
	return list
end

local function MakeUnder()
	local u = CreateFrame("Frame", nil, HUDini)
	u:Hide()
	local r, g, b = unpack(UNDER_COLOR)
	for _, t in ipairs(Strips(u, "BORDER")) do t:SetColorTexture(r, g, b, 1) end
	return u
end

-- The cover, on the game's button (from initializeFrame). Under the
-- button's own time and count. Off until CoverOn puts it on; its picture
-- comes later (CoverPicture).
local function MakeCover(button)
	local list = Strips(button, "BACKGROUND")
	for _, t in ipairs(list) do t:SetAlpha(0) end
	return list
end

-- Give the cover the icon's picture, cut to the same edges. Out of a fight
-- only: in one the button is closed to HUDini. s.coverTex is the picture
-- the cover has; while it is not the icon's (a Bar 1 page change in a
-- fight) the red edge stays down, as the cover would not match. A cover
-- that did not take its picture (s.covered false) keeps it down too. Not
-- while your auras are hidden either (between keystone pulls, with no
-- lockdown): the button may be closed then too. A cover that has this
-- picture at this size is not written again.
local function CoverPicture(f)
	local s = f.auraBox
	if not (s and s.cover) or InCombatLockdown() or AurasHidden() then return end
	local okTex, tex = Try(f.icon, "GetTexture")
	tex = okTex and Plain(tex) or nil
	if tex == nil then s.covered = false return end
	local size = s.size and s.size > 0 and s.size or f:GetWidth()
	if s.covered and tex == s.coverTex and size == s.coverSize then return end
	local c = (CROP_HI - CROP_LO) * UNDER_EDGE / size
	local L, R = CROP_LO, CROP_HI
	local coords = {
		{ L, R, L, L + c },
		{ L, R, R - c, R },
		{ L, L + c, L, R },
		{ R - c, R, L, R },
	}
	local ok = pcall(function()
		for i, t in ipairs(s.cover) do
			t:SetTexture(tex)
			t:SetTexCoord(unpack(coords[i]))
		end
	end)
	s.covered, s.coverTex, s.coverSize = ok, tex, size
end
Auras.CoverPicture = CoverPicture

-- The container goes on the icon's point on the anchor, the same size, two
-- levels above the icon's own buff time. The red edge goes just above the
-- icon's cooldown: under the icon's buff time, its proc glow and the
-- game's button. The icon must sit on the anchor's top left by its center,
-- as Layout puts it: the flow layout may size the container, and its
-- center stays. Out of a fight only. Layout can move the icons in a fight
-- too (a target change): then the red edge goes down until the next
-- layout out of a fight, as it cannot follow.
local function Place(f)
	local s = f.auraBox
	if not s then return end
	local point, rel, relPoint, x, y = f:GetPoint(1)
	if InCombatLockdown() then
		if s.under and not (s.at and x == s.at[1] and y == s.at[2]
			and point == "CENTER" and rel == HUDini and relPoint == "TOPLEFT") then
			s.underPlaced = false
			s.under:Hide()
		end
		return
	end
	s.placed = false
	s.at = nil
	if point ~= "CENTER" or rel ~= HUDini or relPoint ~= "TOPLEFT" then return end
	local w, h = f:GetWidth(), f:GetHeight()
	s.placed = pcall(function()
		s.box:ClearAllPoints()
		s.box:SetPoint("CENTER", HUDini, "TOPLEFT", x, y)
		s.box:SetSize(w, h)
		s.box:SetFrameLevel(f.buff:GetFrameLevel() + 2)
	end)
	if s.under then
		s.underPlaced = s.placed and pcall(function()
			s.under:ClearAllPoints()
			s.under:SetPoint("CENTER", HUDini, "TOPLEFT", x, y)
			s.under:SetSize(w, h)
			s.under:SetFrameLevel(f.cd:GetFrameLevel() + 1)
		end)
		if s.underPlaced then s.at = { x, y } else s.under:Hide() end
	end
	-- The button refuses while your auras are hidden (a keystone between
	-- pulls). At its old size it would not fit the icon: not placed, so it
	-- stays off until a layout can size it.
	if s.placed and s.button and s.size ~= w then
		if pcall(s.button.SetSize, s.button, w, h) then
			s.size = w
		else
			s.placed = false
		end
	end
	CoverPicture(f)
end

local noContainer -- true once this client proved to have none

-- Make the icon's container once, out of a fight. Its slot matches the
-- spell IDs it is given. False when it cannot be made.
local function Build(f, set, key)
	if f.auraBox ~= nil then return f.auraBox end
	if noContainer or InCombatLockdown() then return nil end
	f.auraBox = false
	if C_AddOns and type(C_AddOns.LoadAddOn) == "function" then
		pcall(C_AddOns.LoadAddOn, "Blizzard_AuraContainer") -- locale: skip an addon name
	end
	local ok, box = pcall(CreateFrame, "AuraContainer", nil, HUDini, "CustomAuraContainerTemplate")
	if not ok or not box or type(box.AddAuraSlot) ~= "function" then
		noContainer = true
		if ok and box then
			Try(box, "SetEnabled", false)
			box:Hide()
		end
		return false
	end
	-- Off before the slot goes in: on, it would listen for every unit.
	Try(box, "SetEnabled", false)
	Try(box, "SetEditModePreviewEnabled", false)
	Try(box, "SetUnit", "player")
	local size = f:GetWidth() or 1
	local cover
	local okSlot, button = Try(box, "AddAuraSlot", "buff", "HELPFUL", { -- locale: skip a slot key and a filter
		candidateFilters = { includeSpellIDs = set },
		initializeFrame = function(b)
			pcall(DressSlot, b, box, size)
			local okCover, strips = pcall(MakeCover, b)
			cover = okCover and strips or nil
		end,
	})
	if not okSlot then
		Try(box, "SetEnabled", false)
		box:Hide()
		return false
	end
	local okUnder, under = pcall(MakeUnder)
	f.auraBox = { box = box, button = button, key = key, set = set, size = size, on = false,
		under = okUnder and under or nil, cover = cover }
	Try(box, "SetAlpha", body:GetAlpha())
	if f.auraBox.under then f.auraBox.under:SetAlpha(body:GetAlpha()) end
	Place(f)
	return f.auraBox
end

-- Switch the icon's container on while your auras are hidden and it can
-- draw this icon's buff: buff time on, a spell (not an item), the icon and
-- the body shown, the container placed. True when it is on: the icon's own
-- time and charges then stay clear. With no container, false: the icon
-- keeps its own, as before.
local function Sync(f, e, hidden)
	local spell = e.spellID ~= nil and not e.itemID
	local s = f.auraBox
	if s == nil and spell and HUDiniDB.showBuffTime and not InCombatLockdown()
		and not noContainer and MayShowBuff(e) then
		local set, key = SlotIDs(e)
		s = Build(f, set, key)
	end
	if not s then return false end
	local want = hidden and spell and HUDiniDB.showBuffTime and s.placed
		and f:IsShown() and body:IsShown() or false
	if want then
		-- A new spell on the icon (a Bar 1 page change) or a newly read ID.
		local set, key = WantedIDs(s, e)
		if key ~= s.key then
			if Try(s.box, "SetAuraSlotCandidateFilters", "buff", { includeSpellIDs = set }) then -- locale: skip a slot key
				s.key, s.set = key, set
			else
				want = false
			end
		end
	end
	-- On, the game reads all your auras at once (SetEnabled does it). A
	-- switch that fails leaves it as it was. s.want keeps what HUDini
	-- wanted: a switch off that failed must not keep the red edge up.
	s.want = want
	if want ~= s.on and Try(s.box, "SetEnabled", want) then
		s.on = want
	end
	Auras.UpdateUnder(f, e)
	return s.on
end

-- Switch off the containers of icons the HUD does not use now: they stay
-- on the anchor, which does not hide (a form change makes fewer icons).
local function SpareOff()
	for i = #HUDini.spells + 1, #HUDini.icons do
		local s = HUDini.icons[i].auraBox
		if s then s.want = false end
		if s and s.on and Try(s.box, "SetEnabled", false) then s.on = false end
		if s and s.under then s.under:Hide() end
	end
end

-- The icon's own time and charges, while the game draws its buff. A time
-- from a cast stays: the slot could not match that buff (TimeCast).
local function ClearOwn(f)
	ClearCharges(f)
	if not f.castTime then ClearTime(f) end
end

-- True when the game draws this cast's buff on the icon now: its container
-- is on and its slot matches the cast's spell ID or an ID read for its name.
local function Drawn(f, cast, spellID)
	local s = f.auraBox
	if not (s and s.on) then return false end
	if spellID and s.set[spellID] then return true end
	for id in pairs(KnownIDs()[cast] or {}) do
		if s.set[id] then return true end
	end
	return false
end
Auras.Drawn = Drawn

-- Auras.SyncWatches: the game's watches on your buffs (BuffWatch.lua).

hooksecurefunc(HUDini, "Layout", function() -- locale: skip a method name
	for _, f in pairs(HUDini.icons) do Place(f) end
	SpareOff()
	if Auras.SyncWatches then pcall(Auras.SyncWatches) end
end)

-- Paint gives the icons their pictures after Layout and checks the red
-- edges before this runs: copy the pictures, then check them again.
hooksecurefunc(HUDini, "Paint", function() -- locale: skip a method name
	for i, f in ipairs(HUDini.icons) do
		if f.auraBox then Auras.UpdateUnder(f, HUDini.spells[i]) end
	end
end)

hooksecurefunc(body, "SetAlpha", function(_, alpha) -- locale: skip a method name
	for _, f in pairs(HUDini.icons) do
		if f.auraBox then
			Try(f.auraBox.box, "SetAlpha", alpha)
			if f.auraBox.under then f.auraBox.under:SetAlpha(alpha) end
		end
	end
end)

-- The body shows or hides (hide when idle, in a fight too): each
-- container follows. An icon the game draws now has none of its own.
local function FollowBody()
	if not HUDiniDB then return end
	local hidden = AurasHidden()
	for i = 1, #HUDini.spells do
		local f, e = HUDini.icons[i], HUDini.spells[i]
		if f and e and f.buff and Sync(f, e, hidden) then ClearOwn(f) end
	end
	SpareOff()
end
body:HookScript("OnShow", FollowBody)
body:HookScript("OnHide", FollowBody)

function ns.UpdateIconAuras()
	local db = HUDiniDB
	if not db then return end
	if not (C_UnitAuras and C_UnitAuras.GetAuraDataBySpellName and C_UnitAuras.GetAuraDuration) then
		return
	end

	local hidden = AurasHidden()
	for i = 1, #HUDini.spells do
		local f = HUDini.icons[i]
		local e = HUDini.spells[i]
		if f and e and f.buff then
			if e.itemID then ClearCharges(f) end
			if Sync(f, e, hidden) then
				ClearOwn(f)
			elseif not db.showBuffTime then
				ClearTime(f)
				ClearCharges(f)
			else
				-- First name that answers wins. One that cannot tell leaves the
				-- icon alone, rather than wiping a timer that is still right.
				local found, foundData, foundName, unknown = nil, nil, nil, false
				for _, name in ipairs(AuraNames(e)) do
					local id, data = FindAura(name)
					if id then found, foundData, foundName = id, data, name break end
					if id == nil then unknown = true end
				end

				-- Always re-hand the duration: a recast buff can keep its
				-- instance ID and only move its end time.
				if found then
					-- The game's container matches by spell ID (above).
					if not e.itemID then
						LearnID(foundName, foundData)
						-- A first read ID can make it worth a container.
						if f.auraBox == nil then Sync(f, e, hidden) end
					end
					ShowTime(f, found)
					if not e.itemID then ShowCharges(f, found, foundData) end
				elseif not unknown then
					ClearTime(f)
					ClearCharges(f)
				end
			end
		end
	end

	SpareOff()
	ns.UpdateBuffMissing()
end

ns.On("ICONS", function() ns.UpdateIconAuras() end)
