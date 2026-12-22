--[[--------------------------------------------------------------------------
	HUDini - Resource bar

	Draws the class resource: from a read of your auras, and in a fight, when
	the game hides them, from the game's own aura container.
----------------------------------------------------------------------------]]

local ADDON, ns = ...

local HUDini = ns.HUDini
local Plain = ns.Plain
local bars = ns.HUDini.bars
local Bars = ns.Bars
local Color, DressArt, Fill, GetBar = ns.BarColor, Bars.DressArt, Bars.Fill, ns.GetBar
local IsLightning, Resource, ResourceFilter, ResourcePips = Bars.IsLightning, Bars.Resource, Bars.ResourceFilter, Bars.ResourcePips

--------------------------------------------------------------------------------
-- The resource bar in a fight (TICK-0220)
--
-- A fight hides your auras: no read finds the buff, so the read in
-- ns.UpdateResource drew 0 with Lightning Shield on. The game's own aura
-- container still draws the buff: its slot's button fills a StatusBar from
-- the buff's stack count (SetApplicationBar), in a fight too. That bar must
-- be the button's own child, so HUDini makes it in the slot's
-- initializeFrame, as Auras/ makes the icon's buff time (TICK-0159).
-- The dead end above moved an addon bar into the button, which the game
-- refuses; a bar made there is not moved.
--
-- The game shows the button only while the buff is on, so the fill goes
-- with the buff, and HUDini reads nothing. The container is on only while
-- your auras are hidden, the bar shows and the body shows; the bar's own
-- fill stays empty then. Out of that, it is off and the read draws, as
-- before. The container hangs on the anchor, not in the body (the body
-- hides in a fight, and the container may be protected), so it follows
-- the body's alpha and is placed over the bar out of a fight only.
--------------------------------------------------------------------------------

local resBox      -- nil: not made yet; false: this client cannot; else its parts
local resIDs = {}  -- spell IDs read from the resource buff: { [name] = { [id] = true } }
local resIDsVersion = 0 -- one more each time resIDs learns an ID
local idCache      -- the last ResourceIDs answer, with what it was worked out from
local RES_TRIES = 5 -- refused calls to the container tried again, out of a fight (Again)

local function Try(f, method, ...)
	local fn = f and f[method]
	if type(fn) ~= "function" then return false end
	return pcall(fn, f, ...)
end

-- Try, for a call Retarget makes again on later updates when it is
-- refused: the fill, its max, the slot's IDs. One count for all of them,
-- RES_TRIES refusals in all, then none until the next fight's start or
-- restriction change (ns.ResourceEdge). UNIT_POWER_FREQUENT runs Retarget
-- many times a second; a button that never takes a call is left alone.
local function Again(s, f, method, ...)
	if (s.tries or 0) >= RES_TRIES then return false end
	if Try(f, method, ...) then return true end
	s.tries = (s.tries or 0) + 1
	return false
end

local function Hidden()
	return ns.AurasHidden() or false
end

-- The spell IDs the slot matches, as a set and as a string that changes
-- with it: the spell's ID by its name, the IDs read from the buff here,
-- and the ones Auras/ keeps for that buff name. Worked out again only
-- when the buff name, the IDs read here or the count Auras/ keeps
-- changed, and at the start of each fight (the events below): it runs on
-- every aura change of yours.
local function ResourceIDs(r)
	local cdb = ns.ClassDB()
	local kept = type(cdb) == "table" and type(cdb.auraSpellIDs) == "table" and cdb.auraSpellIDs[r.aura]
	if type(kept) ~= "table" then kept = nil end
	local n = 0
	for _ in pairs(kept or {}) do n = n + 1 end
	local tag = r.aura .. "|" .. resIDsVersion .. "|" .. n
	if idCache and idCache.tag == tag then return idCache.set, idCache.key end
	local set, list = {}, {}
	local function Add(id)
		id = Plain(id)
		if type(id) == "number" and not set[id] then
			set[id] = true
			list[#list + 1] = id
		end
	end
	if C_Spell and type(C_Spell.GetSpellInfo) == "function" then
		local ok, info = pcall(C_Spell.GetSpellInfo, r.aura)
		if ok and type(info) == "table" then Add(info.spellID) end
	end
	for id in pairs(resIDs[r.aura] or {}) do Add(id) end
	for id in pairs(kept or {}) do Add(id) end
	table.sort(list)
	idCache = { tag = tag, set = set, key = table.concat(list, " ") }
	return idCache.set, idCache.key
end

-- Keep the buff's spell ID from a read that worked (it is plain then).
local function LearnResourceID(r, data)
	local ok, id = pcall(function() return data.spellId end)
	id = ok and Plain(id) or nil
	if type(id) ~= "number" then return end
	resIDs[r.aura] = resIDs[r.aura] or {}
	if resIDs[r.aura][id] then return end
	resIDs[r.aura][id] = true
	resIDsVersion = resIDsVersion + 1
end

-- The same IDs ResourceIDs finds: the spell's ID by name, an ID read here,
-- or one Auras/ keeps.
Bars.IDsKnown = function(name)
	if next(resIDs[name] or {}) then return true end
	local cdb = ns.ClassDB()
	local kept = type(cdb) == "table" and type(cdb.auraSpellIDs) == "table" and cdb.auraSpellIDs[name]
	if type(kept) == "table" then
		for id in pairs(kept) do
			if type(Plain(id)) == "number" then return true end
		end
	end
	if C_Spell and type(C_Spell.GetSpellInfo) == "function" then
		local ok, info = pcall(C_Spell.GetSpellInfo, name)
		if ok and type(info) == "table" and type(Plain(info.spellID)) == "number" then return true end
	end
	return false
end

-- The slot's button, from the game's own code. It sits at the container's
-- center (the flow layout may size the container; its center stays, as
-- in Auras/), takes no mouse, and gets the fill: the resource color on
-- the bar texture, filled to the class's pips. Its size comes with the
-- place (SizeButton). The bar is made here, as the button's own child,
-- and kept: a refused SetApplicationBar is tried again later (Retarget).
local function DressResource(s, button, max)
	s.button = button
	button:ClearAllPoints()
	button:SetPoint("CENTER", s.box, "CENTER")
	Try(button, "SetMouseMotionEnabled", false)
	Try(button, "SetMouseClickEnabled", false)
	local fill = CreateFrame("StatusBar", nil, button)
	fill:SetAllPoints(button)
	ns.LookBar(fill, "resource")
	ns.PaintBar(fill, Color("resource"))
	s.spare = fill
	if Try(button, "SetApplicationBar", fill, { maxApplications = max }) then
		s.fill, s.max = fill, max
	end
end

-- Make the container once, for an aura resource whose spell ID is known:
-- out of a fight and while your auras read, as the game's button refuses
-- HUDini while they are hidden, with no lockdown too (Auras/). Nil:
-- try again later; false: this client has no container.
local function BuildResource(r)
	if resBox ~= nil then return resBox end
	if InCombatLockdown() or Hidden() then return nil end
	local set, key = ResourceIDs(r)
	if not next(set) then return nil end
	resBox = false
	if C_AddOns and type(C_AddOns.LoadAddOn) == "function" then
		pcall(C_AddOns.LoadAddOn, "Blizzard_AuraContainer") -- locale: skip an addon name
	end
	local ok, box = pcall(CreateFrame, "AuraContainer", nil, HUDini, "CustomAuraContainerTemplate")
	if not ok or not box or type(box.AddAuraSlot) ~= "function" then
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
	-- The slot's filter is set here once: a resource read with another
	-- filter later (a list of a buff and a debuff) keeps its last count in a
	-- fight (SyncResource).
	local filter = ResourceFilter(r)
	local s = { box = box, key = key, aura = r.aura, filter = filter, on = false, placed = false }
	local max = ResourcePips(r)
	local okSlot = Try(box, "AddAuraSlot", "resource", filter, { -- locale: skip a slot key
		candidateFilters = { includeSpellIDs = set },
		initializeFrame = function(button) pcall(DressResource, s, button, max) end,
	})
	-- No slot or no button: this client cannot. A refused fill only waits.
	if not okSlot or not (s.button and s.spare) then
		Try(box, "SetEnabled", false)
		box:Hide()
		return false
	end
	Try(box, "SetAlpha", HUDini.body:GetAlpha())
	resBox = s
	Bars.PlaceResource()
	return s
end

-- The button at the bar's size. Out of a fight and while your auras read
-- only (the button refuses then). True when it has that size.
local function SizeButton(s)
	local at = s.at
	if not (at and s.button) then return false end
	local size = at[3] .. "x" .. at[4]
	if s.size == size then return true end
	if InCombatLockdown() or Hidden() then return false end
	if not pcall(function()
		s.button:ClearAllPoints()
		s.button:SetPoint("CENTER", s.box, "CENTER")
		s.button:SetSize(at[3], at[4])
	end) then
		return false
	end
	s.size = size
	return true
end

-- Put the container over the bar, at its center and size, and the button
-- at its size, out of a fight only. In a fight a bar that moved leaves it
-- unplaced (off) until the next place out of a fight.
function Bars.PlaceResource()
	local s, bar = resBox, bars.resource
	if not (s and bar) then return end
	local point, rel, relPoint, x, y = bar:GetPoint(1)
	local w, h = bar:GetWidth(), bar:GetHeight()
	local at = s.at
	if InCombatLockdown() then
		if not (at and point == "BOTTOMLEFT" and rel == HUDini and relPoint == "TOPLEFT"
			and x == at[1] and y == at[2] and w == at[3] and h == at[4]) then
			s.placed = false
		end
		return
	end
	s.placed, s.at = false, nil
	if point ~= "BOTTOMLEFT" or rel ~= HUDini or relPoint ~= "TOPLEFT" then return end
	if not pcall(function()
		s.box:ClearAllPoints()
		s.box:SetPoint("CENTER", HUDini, "TOPLEFT", x + w / 2, y + h / 2)
		s.box:SetSize(w, h)
		s.box:SetFrameLevel(bar:GetFrameLevel() + 1)
	end) then
		return
	end
	s.at = { x, y, w, h }
	s.placed = SizeButton(s)
end

-- A new texture or resource color: the fill follows, out of a fight and
-- while your auras read (the game may close the fill to addons while they
-- are hidden). Else it waits for the next Retarget.
function Bars.RestyleResource()
	local s = resBox
	if not (s and s.spare) then return end
	if InCombatLockdown() or Hidden() then
		s.restyle = true
		return
	end
	s.restyle = nil
	s.spare.lookAsked = nil
	pcall(ns.PaintBar, s.spare, Color("resource"))
end

-- Out of a fight and while your auras read, the container follows the
-- resource picked now (the Your class page: another buff, other stacks):
-- the fill again when it was refused, its max, the slot's IDs, the place.
local function Retarget(s, r)
	if InCombatLockdown() or Hidden() then return end
	if s.restyle then Bars.RestyleResource() end
	local max = ResourcePips(r)
	if not s.fill then
		if Again(s, s.button, "SetApplicationBar", s.spare, { maxApplications = max }) then
			s.fill, s.max = s.spare, max
		else
			return
		end
	end
	if s.max ~= max then
		if Again(s, s.button, "SetApplicationBar", s.fill, { maxApplications = max }) then
			s.max = max
		else
			s.max = nil
		end
	end
	local set, key = ResourceIDs(r)
	if key == "" then
		-- No spell ID known for this buff yet: an empty list may match any
		-- buff. Off (want) until one is read.
		s.aura = nil
	elseif s.aura ~= r.aura or s.key ~= key then
		if Again(s, s.box, "SetAuraSlotCandidateFilters", "resource", { includeSpellIDs = set }) then -- locale: skip a slot key
			s.aura, s.key = r.aura, key
		else
			s.aura = nil
		end
	end
	if not s.placed then Bars.PlaceResource() end
	DressArt(s.spare, IsLightning(r), s.at and s.at[3], s.max or max)
end

-- Switch the container on while it should draw the bar (above): your
-- auras hidden, a fill set up for this resource and its pips, placed, the
-- bar and the body shown. True when it is on: the bar's own fill then
-- stays empty.
local function SyncResource(r)
	local s = resBox
	local aura = r and r.aura and HUDiniDB.showResource
	if s == nil and aura and bars.resource then s = BuildResource(r) end
	if not s then return false end
	if aura then Retarget(s, r) end
	local want = (aura and Hidden() and s.fill and s.placed and s.aura == r.aura
		and s.filter == ResourceFilter(r)
		and s.max == ResourcePips(r) and bars.resource:IsShown() and HUDini.body:IsShown())
		and true or false
	if want then
		-- An ID read since the slot was made (the game takes it in a fight).
		local set, key = ResourceIDs(r)
		if key == "" then
			want = false
		elseif key ~= s.key then
			if Try(s.box, "SetAuraSlotCandidateFilters", "resource", { includeSpellIDs = set }) then -- locale: skip a slot key
				s.key = key
			else
				want = false
			end
		end
	end
	if want ~= s.on and Try(s.box, "SetEnabled", want) then s.on = want end
	return s.on
end

hooksecurefunc(HUDini.body, "SetAlpha", function(_, alpha) -- locale: skip a method name
	if resBox then Try(resBox.box, "SetAlpha", alpha) end
end)

-- The body (and the bar in it) shows or hides, in a fight too: the
-- container follows.
local function FollowBody()
	if HUDiniDB and resBox then ns.UpdateResource() end
end
HUDini.body:HookScript("OnShow", FollowBody)
HUDini.body:HookScript("OnHide", FollowBody)

-- The count last drawn from a read and its buff, kept while your auras
-- are hidden and no container draws the bar: better a count from before
-- than 0. In a box, as the count may be secret: it is never compared, not
-- even with nil. Known limit: a charge used up in the fight is not seen
-- then; the bar keeps the count from before until the fight ends.
local lastCount

-- A fight starts or a restriction changes: the slot's IDs are worked out
-- again once (ResourceIDs), and a refused fill gets its few tries again.
function ns.ResourceEdge()
	idCache = nil
	if resBox then resBox.tries = 0 end
end

-- What the bar showed at the last update, as a string ("" for none): a
-- buff on you or a spell learned can change the resource (TICK-0199), and
-- the bar's row, pips and art then need the layout again. nil: no update yet.
local resShown

local function ResourceKey(r)
	if not r then return "" end
	return tostring(r.aura or r.power) .. "|" .. tostring(r.max) .. "|" .. tostring(r.onlyWith)
end

function ns.UpdateResource()
	local resource = Resource()
	local key = ResourceKey(resource)
	if resShown ~= key then
		local first = resShown == nil
		resShown = key
		if not first then HUDini:Layout() end
	end
	if not (HUDiniDB.showResource and resource) then
		SyncResource(nil)
		return
	end

	local bar = GetBar("resource")
	Bars.DressBarArt()

	if resource.power then
		-- A power type is a plain passthrough, like health. A buff picked
		-- before may have left the container on: off.
		SyncResource(nil)
		local ptype = Enum.PowerType[resource.power]
		Fill(bar, UnitPower("player", ptype), UnitPowerMax("player", ptype))
		return
	end

	bar:SetMinMaxValues(0, ResourcePips(resource))

	-- In a fight the game's fill draws the stacks (TICK-0220).
	if SyncResource(resource) then
		bar:SetValue(0)
		return
	end

	if not (C_UnitAuras and C_UnitAuras.GetAuraDataBySpellName) then
		bar:SetValue(0)
		return
	end

	local ok, data = pcall(C_UnitAuras.GetAuraDataBySpellName, "player", resource.aura, ResourceFilter(resource))
	local hidden = Hidden()

	-- No aura, or the call refused. Either way, empty; but while your auras
	-- are hidden no read finds the buff, so the last count of this buff stays.
	if not ok or not data then
		if hidden and lastCount and lastCount[2] == resource.aura
			and pcall(bar.SetValue, bar, lastCount[1]) then
			return
		end
		lastCount = nil
		bar:SetValue(0)
		return
	end

	if not hidden then
		LearnResourceID(resource, data)
		-- The first ID known: the container can be made now.
		if resBox == nil then SyncResource(resource) end
	end

	-- applications can be secret. Hand it over without looking at it, and fall
	-- back to empty only if the widget refuses it.
	if pcall(bar.SetValue, bar, data.applications) then
		lastCount = { data.applications, resource.aura }
	else
		lastCount = nil
		bar:SetValue(0)
	end
end
