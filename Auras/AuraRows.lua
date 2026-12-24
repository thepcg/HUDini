local _, ns = ...

--[[
	Four rows of auras, one maker. Two are the target's, at its plate:
	- Your debuffs on the target (TICK-0103): each debuff you put on your
	  target. Other players' debuffs do not show.
	- The target's buffs (TICK-0118, D-026): every buff on your target.
	Two are yours, at your plate:
	- Debuffs on you (TICK-0128, D-027): every debuff on you.
	- Your pet's debuffs and buffs, over its line in the plate.
	Each icon has its time left and its stacks, and shows the game's tooltip
	for its aura on mouse-over (TICK-0121). Hide target frame hides the
	game's own target auras; these rows show them instead. The game's own
	debuffs on you, at the top right, stay. The file keeps its old name: a
	renamed file in the .toc needs a full game restart.

	The game draws each row. It is an AuraContainer frame (the game's
	Blizzard_AuraContainer) with one aura group and its filter. The
	container reads the target's auras, picks, sorts, lays out and times
	the icons itself, and HUDini never reads an aura: no C_UnitAuras, no
	UnitAura, no field of an aura or of an icon. Auras are secret in a
	fight (environment.md), so this is the only way to show them then.
	HUDini gives each icon only its parts: a texture, a Cooldown and a
	stack text, handed to the icon's own setters.

	Facts about the container, from the 12.x API and from how Shadowed
	Unit Frames uses it (read for facts only, no code copied, D-021):
	- It may be missing. A pcall'd CreateFrame tells, once. Missing, the
	  row draws nothing and throws nothing, and /hud debug modules says so.
	- It starts on and listening for every unit. It is switched off before
	  its group goes in, then given its unit ("target", or "player") and
	  switched on only while that unit exists.
	- SetUnit does nothing for the same unit. So a new target switches it
	  off, then on and asks it to read again (UpdateAllAuras). With no
	  target it stays off: left on, it kept the last target's icons
	  (TICK-0160). Off clears its icons.
	- It is made, placed, shown and hidden only out of a fight: under a
	  protected parent those calls are blocked in one, and a frame type
	  this new may count as protected itself. Switching it on or off
	  (SetEnabled) works in a fight.

	Each row is a child of the HUD's anchor, like the target bars, so it is
	on screen whenever you have a target, even while the rest of the HUD
	hides. With no target the row is off, so it draws nothing.

	The row of debuffs on you is a child of the anchor too, not of the HUD's
	body: the body hides and shows in a fight (hide when idle), and a
	protected child would block that. So the row follows the body itself:
	it is switched on while the body shows and off while it is hidden
	(SetEnabled, which works in a fight; off clears its icons), and it takes
	the body's alpha as the body fades. It is placed on the anchor at your
	plate's own place, not on the plate: the anchor already holds the
	target rows, so no new frame is tied to a protected one.

	Bars/Layout.lua gives each row its spot (Bars.spots): your debuffs in
	the foot of the target's plate, its buffs over the plate, and the
	debuffs on you in the foot of your plate, or over it for a class with a
	pet, whose line the foot is then.

	Two looks, one for each kind of spot (spot.big). In the foot, where a
	row is one low line of debuffs, each icon has its time beside it. Over a
	plate the icons are larger, stand close together, and wear their time on
	their lower edge: many buffs have no time, and a gap kept for it reads
	as a hole (DK's screenshot, 2026-12-22). A layout that turns one into
	the other sizes the icons again.

	Each row is a module (Modules.lua): on while its setting and its health
	bar (the target's, or yours) are on.

	A debuff on you that you can remove now gets a red edge (TICK-0268),
	the red of the "cast it" icons left of the bar. The game draws it too:
	each icon of the row beside your bars gets one more texture, handed to
	the icon's AddDispelTypeTexture with a map from debuff type to the edge
	(CustomAuraButton.lua: the CustomAsset style; a type not in the map, or
	a debuff with no type, draws nothing). The game looks up the aura's
	type itself, a type a fight hides too, so HUDini still reads no aura
	and guesses nothing. HUDini only says which types are in the map: those
	your class's dispel list names (Classes\<Class>.lua) with the spell
	known (Alerts/'s check, the one the dispel voice asks), while Dispel
	alert is on. Not the game's RAID filter as the row's filter: that would
	hide every other debuff on you.

	While your auras are secret (a fight, and more) the game closes each
	icon to HUDini (DenyTaintedAccessWhenAurasAreSecret). So the map is
	given only while they are not; a change in a fight waits for its end.
	That is why your race's ability (Stoneform) is not in the map: in a
	fight the map could not follow its cooldown. Racial alert covers it.
]]

local HUDini = ns.HUDini

local LINE = 3  -- pixels between two lines of a row
local ICON = 16 -- an icon's side in the foot: its height, less a pixel of edge

local rows = {} -- each row's state, in the order made

-- Call a container method that may not exist on this client.
local function Try(f, method, ...)
	local fn = f[method]
	if type(fn) ~= "function" then return false end
	return pcall(fn, f, ...)
end

-- The first of two names this client has (the flow layout setters were
-- renamed during 12.x).
local function TryEither(f, a, b, ...)
	if type(f[a]) == "function" then return Try(f, a, ...) end
	return Try(f, b, ...)
end

-- One icon's box: its width and height, and the space to the next.
local function Box(big)
	if big then return ns.Bars.AURA_BIG, ns.Bars.AURA_BIG, ns.Bars.AURA_GAP end
	return ns.Bars.AURA_SLOT, ns.Bars.FOOT, 0
end

-- Size an icon's parts for its spot, and put its numbers where they go.
local function Fit(parts, big)
	local art = parts.art
	local side = big and ns.Bars.AURA_BIG - 2 or ICON
	art:SetSize(side, side)
	if not parts.cd then return end
	if big then ns.FootCountdown(parts.cd, art) else ns.SideCountdown(parts.cd, art) end
	if not parts.count then return end
	parts.count:ClearAllPoints()
	-- The time has the lower edge of a large icon: the stacks go on top.
	if big then
		parts.count:SetPoint("TOPRIGHT", art, "TOPRIGHT", 2, 2)
	else
		parts.count:SetPoint("BOTTOMRIGHT", art, "BOTTOMRIGHT", 2, -2)
	end
end

-- The container makes each icon when it first needs it, and gives it here.
-- HUDini only adds the parts and hands each one to the icon's own setter.
local function DressNow(icon, parts, big)
	local w, h = Box(big)
	icon:SetSize(w, h)
	-- Mouse over an icon shows the game's own tooltip for its aura
	-- (TICK-0121). The icon's own OnEnter shows it, from the secure side
	-- (AuraButton.lua:80-84, ShowTooltip :185-199), in a fight too
	-- (tooltipHideInCombat false, AuraButton.xml:14). Its OnLeave takes it
	-- away (:86-88), and the tooltip is a GameTooltip owned by the icon
	-- (SetOwner, :191), so it goes when the icon hides. HUDini reads no aura
	-- and sets no script. The icon takes no click: a click passes to the
	-- world behind, as with the rest of the HUD, and never cancels a buff.
	Try(icon, "SetMouseMotionEnabled", true)
	Try(icon, "SetMouseClickEnabled", false)

	local art = icon:CreateTexture(nil, "ARTWORK")
	parts.art = art
	Fit(parts, big)
	art:SetPoint("LEFT", icon, "LEFT", 1, 0)
	art:SetTexCoord(0.07, 0.93, 0.07, 0.93)
	Try(icon, "SetIcon", art)

	-- The time left: the swipe on the picture, and the game's own countdown
	-- numbers (Fit places them).
	local cd = CreateFrame("Cooldown", nil, icon, "CooldownFrameTemplate")
	cd:SetAllPoints(art)
	cd:SetDrawEdge(false)
	if cd.SetDrawBling then cd:SetDrawBling(false) end
	cd:SetHideCountdownNumbers(false)
	parts.cd = cd
	Fit(parts, big)
	Try(icon, "SetDurationCooldown", cd)

	-- The stacks, in the lower right corner. No formatter: it would get
	-- the count, and the count can be secret.
	local count = icon:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
	parts.count = count
	Fit(parts, big)
	Try(icon, "SetApplicationCount", count, {})

	-- The thin edge every icon of HUDini wears.
	ns.SkinEdge(icon, nil, 1, "OVERLAY", art)
end

--------------------------------------------------------------------------------
-- The red edge on a debuff you can remove now (TICK-0268, see the top)
--------------------------------------------------------------------------------

-- The "cast it" icons' red (Alerts/Kit.lua MISSING_COLOR), as a full square
-- under the icon and a pixel past its own edge on each side.
local EDGE_COLOR = ns.Theme.missing
local EDGE_ASSET = "Interface\\Buttons\\WHITE8X8" -- locale: skip a texture path

-- True while the game closes the row's icons to HUDini: in a fight, or
-- while your auras are secret (DenyTaintedAccessWhenAurasAreSecret,
-- CustomAuraContainer.lua).
local function Closed()
	return InCombatLockdown() or ns.AurasHidden()
end

-- A spell of yours, by name or ID: its ID when you know it, else nil.
local function KnownID(spell)
	local id = ns.SpellID(spell)
	if id and _G.IsPlayerSpell and _G.IsPlayerSpell(id) then return id end
	return nil
end

-- The debuff types you can remove now, sorted, and their key ("" for none).
-- The class part asks Alerts/'s own check (ns.KnownSpell: your spell or
-- your pet's), the one the dispel voice asks: whenever the voice plays for
-- a type, that type is in the map (DK, TICK-0268).
local function CureTypes()
	local db = HUDiniDB
	local set = {}
	if db and db.warnDispel then
		local dispel = ns.ClassValue("dispel")
		local Known = ns.KnownSpell or KnownID
		if type(dispel) == "table" then
			for dispelType, spell in pairs(dispel) do
				if Known(spell) then set[dispelType] = true end
			end
		end
	end
	local list = {}
	for dispelType in pairs(set) do list[#list + 1] = dispelType end
	table.sort(list)
	return list, table.concat(list, ",")
end

-- The options for the icon's dispel type texture: the edge for each type
-- in the list, nothing for any other type or a debuff with no type. nil
-- when the client has no such style.
local function EdgeOptions(list)
	local styles = Enum and Enum.CustomAuraButtonDispelTypeTextureStyle
	if not (styles and styles.CustomAsset and CreateColor) then return nil end
	local assets, colors = {}, {}
	for _, dispelType in ipairs(list) do
		assets[dispelType] = { asset = EDGE_ASSET }
		colors[dispelType] = CreateColor(unpack(EDGE_COLOR))
	end
	return {
		style = styles.CustomAsset,
		showWhenHarmful = true,
		customDispelAssetMap = assets,
		customDispelColorMap = colors,
	}
end

-- The edge texture of one icon, made once: under the icon's art, two pixels
-- past it on each side. The game shows, hides and colors it.
local function MakeEdge(icon, art)
	local edge = icon:CreateTexture(nil, "BACKGROUND")
	edge:SetPoint("TOPLEFT", art, "TOPLEFT", -2, 2)
	edge:SetPoint("BOTTOMRIGHT", art, "BOTTOMRIGHT", 2, -2)
	return edge
end

-- Give the icon its edge with these options: out first, as the game adds
-- a texture only once, then in again. Adding it redraws the icon.
-- True when the icon took it; false when the game refused, or the icon
-- has no such setter now (tried again at the next change).
local function GiveEdge(icon, edge, options)
	local ok = Try(icon, "RemoveDispelTypeTexture", edge)
	if options then ok = Try(icon, "AddDispelTypeTexture", edge, options) end
	return ok
end

-- How the game lays out a row's icons.
local function GroupLayout(big)
	local w, h, gap = Box(big)
	return { elementSpacing = gap, lineSpacing = LINE, elementWidth = w, elementHeight = h }
end

-- A row is on screen: built, and its module on.
local function Showing(r)
	return r.row and r.M.enabled
end

-- Put a row at its spot, growing away from its corner and up. The spot is
-- on the anchor or a node, never on a bar or a plate: a row may be protected, which
-- would lock what it is anchored to, and those show and hide in a fight.
-- No spot yet: the row waits for the next layout.
local function Place(r)
	if not Showing(r) then return end
	if InCombatLockdown() then
		r.waiting = true
		return
	end
	local spot = ns.Bars.spots[r.M.name]
	if not spot then return end
	local row = r.row
	local big = spot.big or false
	if r.big ~= big then
		r.big = big
		for _, icon in ipairs(r.icons) do
			local parts = r.parts[icon]
			local w, h = Box(big)
			pcall(icon.SetSize, icon, w, h)
			if parts.art then pcall(Fit, parts, big) end
		end
	end
	row:ClearAllPoints()
	Try(row, "SetScale", spot.k)
	row:SetPoint(spot.point, spot.node, "TOPLEFT", spot.x, spot.y)
	for _, g in ipairs(r.groups) do Try(row, "SetAuraGroupLayout", g.name, GroupLayout(big)) end
	TryEither(row, "SetFlowLayoutAnchorPoint", "SetAuraLayoutAnchorPoint", spot.point)
	local flow = AnchorUtil and AnchorUtil.FlowDirection
	if flow then
		TryEither(row, "SetFlowLayoutGrowthDirection", "SetAuraLayoutGrowthDirection",
			spot.grow == "left" and flow.Left or flow.Right, flow.Up)
	end
	TryEither(row, "SetFlowLayoutMaximumLineSize", "SetAuraLayoutRowWidth", spot.width)
end

local function PlaceAll()
	for _, r in ipairs(rows) do Place(r) end
end

-- A new layout moves the rows with the HUD.
hooksecurefunc(HUDini, "Layout", PlaceAll) -- locale: skip a method name

-- A row turned off in a fight stays shown until the fight ends. Its module
-- is off then, so it hears no event: this frame waits for the end of the
-- fight instead and hides each such row. It listens only while a hide waits.
local afterFight = CreateFrame("Frame")
afterFight:SetScript("OnEvent", function(self)
	self:UnregisterEvent("PLAYER_REGEN_ENABLED")
	for _, r in ipairs(rows) do
		if r.hideWaiting then
			r.hideWaiting = nil
			if r.row and not r.M.enabled then r.row:Hide() end
		end
	end
	PlaceAll()
end)

-- The row of debuffs on you follows the HUD's body (see the top). Only the
-- body's own show, hide and alpha move it; each call here works in a
-- fight. A row that is off, or not built, is left alone.
local body = HUDini.body

-- The row draws: its module is on and, yours, the body shows.
local function Live(r)
	return r.M.enabled and (not r.side or body:IsShown())
end

-- A setting changed: Dispel alert on or off changes the map now.
hooksecurefunc(HUDini, "Apply", function() -- locale: skip a method name
	for _, r in ipairs(rows) do
		if r.updateEdges and r.row and r.M.enabled then pcall(r.updateEdges) end
	end
end)

local function FollowBody(on)
	for _, r in ipairs(rows) do
		if r.side and r.row and r.M.enabled then
			-- A switch turned on or off since: the edge map is up to date.
			if on and r.updateEdges then pcall(r.updateEdges) end
			Try(r.row, "SetEnabled", on)
			if on then Try(r.row, "UpdateAllAuras") end
		end
	end
end

body:HookScript("OnShow", function() FollowBody(true) end)
body:HookScript("OnHide", function() FollowBody(false) end)
hooksecurefunc(body, "SetAlpha", function(_, alpha) -- locale: skip a method name
	for _, r in ipairs(rows) do
		if r.side and r.row then Try(r.row, "SetAlpha", alpha) end
	end
end)

-- Make one row: its module, its filter, its unit, its note when the client
-- has no container, and its test hook.
local function AuraRow(spec)
	local needs = spec.needs or "showTargetHealth" -- locale: skip a setting key
	local M = ns.NewModule(spec.name, {
		label = spec.label,
		isOn = function()
			return HUDiniDB and HUDiniDB[spec.setting] and HUDiniDB[needs]
		end,
		defaults = { [spec.setting] = true },
	})
	-- row: the AuraContainer, made once; false once it proved missing.
	-- icons: the icons the container made, to size them again.
	-- waiting: a start or a move waits out the fight.
	-- hideWaiting: an off in a fight; the hide waits for its end.
	-- side: yours, following the body.
	-- edges: each icon's red edge texture (spec.edge, TICK-0268).
	-- edgeKey, edgeOptions: the types in the edge map, and its options.
	-- given: the edgeKey each icon took last.
	-- parts: each icon's picture, time and stack text. big: the look they
	-- have now (see the top).
	local r = { M = M, icons = {}, parts = {}, groups = spec.groups, side = spec.side, edges = {}, given = {} }
	rows[#rows + 1] = r

	-- One icon takes the map as it is now, if it has not yet. Never while
	-- your auras are secret: the game closes the icon to HUDini then, and
	-- the icon stays as it was until the next try.
	local function EdgeOn(icon)
		if r.given[icon] == r.edgeKey or Closed() then return end
		local edge = r.edges[icon]
		if not edge then
			local ok, made = pcall(MakeEdge, icon, r.parts[icon].art)
			if not (ok and made) then return end
			edge = made
			r.edges[icon] = edge
		end
		-- A refused give may have taken the old edge off already: the icon
		-- then holds no map, and the next change gives it again whatever
		-- the key (false never equals a key).
		local ok, took = pcall(GiveEdge, icon, edge, r.edgeOptions)
		r.given[icon] = (ok and took) and r.edgeKey or false
	end

	-- The types now, and each icon that has not taken them takes the map.
	-- Called on each change that can change them, and when your auras read
	-- again, for a change that waited.
	local function UpdateEdges()
		if not spec.edge then return end
		local list, key = CureTypes()
		if key ~= r.edgeKey then
			r.edgeKey, r.edgeOptions = key, EdgeOptions(list)
		end
		for _, icon in ipairs(r.icons) do EdgeOn(icon) end
	end

	-- The game's own code calls this, maybe in a fight: an error here
	-- would be a Lua error from the game's row. A part that fails is left
	-- off.
	local function Dress(icon)
		r.icons[#r.icons + 1] = icon
		r.parts[icon] = {}
		pcall(DressNow, icon, r.parts[icon], r.big)
		-- The row makes its first icons inside AddAuraGroup (Build), before
		-- Start works out the map (edgeKey nil: EdgeOn does nothing yet);
		-- Start gives it to them. An icon made later takes the map as it is.
		if spec.edge then EdgeOn(icon) end
	end

	local function Missing(f)
		if f then
			Try(f, "SetEnabled", false)
			f:Hide()
		end
		r.row = false
		M.note = spec.note
		return false
	end

	-- Make the container once. False when this client has none.
	local function Build()
		if r.row ~= nil then return r.row ~= false end
		if C_AddOns and type(C_AddOns.LoadAddOn) == "function" then
			pcall(C_AddOns.LoadAddOn, "Blizzard_AuraContainer") -- locale: skip an addon name
		end
		local ok, f = pcall(CreateFrame, "AuraContainer", nil, HUDini, "CustomAuraContainerTemplate")
		if not ok or not f or type(f.AddAuraGroup) ~= "function" then
			return Missing(ok and f)
		end
		-- Off before the group goes in: on, it would listen for every unit.
		Try(f, "SetEnabled", false)
		-- The template can show sample auras in Edit Mode; HUDini has its
		-- own test mode.
		Try(f, "SetEditModePreviewEnabled", false)
		-- No more icons than the row's lines hold: one more would start a
		-- line over the bars.
		local spot = ns.Bars.spots[spec.name]
		r.big = spot and spot.big or false
		local w, _, gap = Box(r.big)
		local room = math.max(1, math.floor((ns.PlateInner() + gap) / (w + gap))) * (spec.lines or 1)
		for _, g in ipairs(spec.groups) do
			if not Try(f, "AddAuraGroup", g.name, g.filter, {
				maxFrameCount = g.most or room,
				initializeFrame = Dress,
				layout = GroupLayout(r.big),
			}) then
				return Missing(f)
			end
		end
		r.row = f
		return true
	end

	-- The unit is there to read. A pcall and Plain: an error or a secret
	-- answer counts as no unit, so the row stays off.
	local function HasUnit()
		local ok, there = pcall(UnitExists, spec.unit)
		return ok and ns.Plain(there) == true
	end

	-- Off first, then on and read again only while the unit is there
	-- (TICK-0160). SetUnit alone does nothing when only the unit behind
	-- "target" changed, and a row left on with no target kept the last
	-- target's icons on screen. Off clears the icons, in a fight too.
	local function Follow()
		if not r.row then return end
		Try(r.row, "SetEnabled", false)
		if Live(r) and HasUnit() then
			Try(r.row, "SetEnabled", true)
			Try(r.row, "UpdateAllAuras")
		end
	end

	-- The row is made out of a fight only. Secret auras out of a fight do
	-- not stop it (review-board, TICK-0270): the game dresses each icon
	-- before it locks it (Blizzard_AuraContainerFrameProviders.lua,
	-- CreateFrame: initializeFrame, then ApplyAccessRestrictions), so
	-- DressNow is never refused, and the row exists to show those auras.
	local function Start()
		if r.row == nil and InCombatLockdown() then
			r.waiting = true
			return
		end
		if not Build() then return end
		r.hideWaiting = nil
		UpdateEdges()
		Try(r.row, "SetUnit", spec.unit)
		if r.side then Try(r.row, "SetAlpha", body:GetAlpha()) end
		if InCombatLockdown() then
			r.waiting = true
		else
			r.row:Show()
		end
		PlaceAll()
		Follow()
	end

	-- "player" never changes its unit: only the target needs this.
	if spec.unit == "target" then M:On("PLAYER_TARGET_CHANGED", Follow) end
	if spec.unit == "pet" then M:On("UNIT_PET", Follow, "player") end
	-- The edge's types change as you learn a spell, and as a pet comes or
	-- goes or learns a spell. A map that waited for your auras to read is
	-- given when they do: at the fight's end, or when the game lifts its
	-- restriction.
	if spec.edge then
		M:On({ "SPELLS_CHANGED", "PET_BAR_UPDATE" }, UpdateEdges)
		M:On("UNIT_PET", UpdateEdges, "player")
		r.updateEdges = UpdateEdges
	end
	-- A start that waited for a fight's end, else a map that waited for
	-- your auras to read: at the fight's end, or when the game lifts its
	-- restriction (EdgeOn waits again while the icons are still closed).
	local function Reopen()
		if r.waiting then
			r.waiting = nil
			Start()
		elseif r.row then
			UpdateEdges()
		end
	end
	M:On("PLAYER_REGEN_ENABLED", Reopen)
	-- The event comes before a restriction is on, or after it is off
	-- (RestrictedActionsDocumentation.lua): at a start the state still
	-- reads the old way (TICK-0159, Auras/). Look a frame later.
	M:On("ADDON_RESTRICTION_STATE_CHANGED", function()
		M:After(0, Reopen)
	end)

	function M:OnEnable()
		Start()
	end

	function M:OnDisable()
		r.waiting = nil
		if not r.row then return end
		-- Off drops its events and clears its icons, in a fight too. In a
		-- fight the frame stays shown until the fight ends.
		Try(r.row, "SetEnabled", false)
		if InCombatLockdown() then
			r.hideWaiting = true
			afterFight:RegisterEvent("PLAYER_REGEN_ENABLED")
		else
			r.row:Hide()
		end
	end

	-- For the tests: the container, or false when missing, or nil before.
	return function() return r.row end
end

-- In the plate: your own debuffs, the ones you watch.
ns.TargetDebuffRow = AuraRow({
	name = "targetdebuffs", -- locale: skip a module name
	label = "Your debuffs on the target", -- locale: skip a debug name (/hud debug modules)
	setting = "showTargetDebuffs", -- your debuffs on the target, in the foot of its plate
	unit = "target", -- locale: skip a unit
	-- Harmful auras that you cast.
	groups = { { name = "mine", filter = "HARMFUL|PLAYER" } }, -- locale: skip a group name and an aura filter
	note = "debug.targetDebuffs.missing",
})

-- Over the plate: every buff on the target (D-026).
ns.TargetBuffRow = AuraRow({
	name = "targetbuffs", -- locale: skip a module name
	label = "Target buffs", -- locale: skip a debug name (/hud debug modules)
	setting = "showTargetBuffs", -- the target's buffs, over its plate
	unit = "target", -- locale: skip a unit
	-- Every helpful aura on the target.
	groups = { { name = "buffs", filter = "HELPFUL" } }, -- locale: skip a group name and an aura filter
	lines = 2,
	note = "debug.targetBuffs.missing",
})

-- At your plate: every debuff on you (TICK-0128, D-027).
ns.PlayerDebuffRow = AuraRow({
	name = "playerdebuffs", -- locale: skip a module name
	label = "Debuffs on you", -- locale: skip a debug name (/hud debug modules)
	setting = "showPlayerDebuffs", -- every debuff on you, at your plate
	needs = "showHealth", -- locale: skip a setting key
	unit = "player", -- locale: skip a unit
	side = true,
	edge = true, -- a red edge on a debuff you can remove now (TICK-0268)
	-- Every harmful aura on you.
	groups = { { name = "onyou", filter = "HARMFUL" } }, -- locale: skip a group name and an aura filter
	note = "debug.playerDebuffs.missing",
})

-- Over your pet's line: what is on your pet, debuffs first.
ns.PetAuraRow = AuraRow({
	name = "petauras", -- locale: skip a module name
	label = "Your pet's buffs and debuffs", -- locale: skip a debug name (/hud debug modules)
	setting = "showPetAuras",
	needs = "showPet", -- locale: skip a setting key
	unit = "pet", -- locale: skip a unit
	side = true,
	groups = {
		{ name = "petharm", filter = "HARMFUL", most = 2 }, -- locale: skip a group name and an aura filter
		{ name = "pethelp", filter = "HELPFUL", most = 2 }, -- locale: skip a group name and an aura filter
	},
	note = "debug.petAuras.missing",
})
