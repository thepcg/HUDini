local _, ns = ...

--[[
	Three rows of auras, one maker. Two are the target's, above the HUD:
	- Your debuffs on the target (TICK-0103): each debuff you put on your
	  target. Other players' debuffs do not show.
	- The target's buffs (TICK-0118, D-026): every buff on your target.
	One is yours, beside your health bar (TICK-0128, D-027):
	- Debuffs on you: every debuff on you, right of your health bar.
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
	health bar's own place, not on the bar: the anchor already holds the
	target rows, so no new frame is tied to a protected one.

	The target rows stack up from the top left of the HUD, in the order made
	here: your debuffs first, nearest the bars. Each row sits on the top of
	the row under it, and the game sizes each row to its icons (TICK-0124),
	so a row with no icon gives its line to the next one, in a fight too. A
	row that is off does the same. HUDini reads no size and counts no icon.
	The row of debuffs on you is beside the bars, out of that stack.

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
	known (Alerts.lua's check, the one the dispel voice asks), while Dispel
	alert is on. Not the game's RAID filter as the row's filter: that would
	hide every other debuff on you.

	While your auras are secret (a fight, and more) the game closes each
	icon to HUDini (DenyTaintedAccessWhenAurasAreSecret). So the map is
	given only while they are not; a change in a fight waits for its end.
	That is why your race's ability (Stoneform) is not in the map: in a
	fight the map could not follow its cooldown. Racial alert covers it.
]]

local HUDini = ns.HUDini

local MAX = 8 -- icons in a row
local GAP = 3 -- pixels between icons, between rows, and between the HUD and the first row
-- The height the game gives a row with no icon: its layout is never less
-- than 1 high (AnchorUtil.ApplyFlowLayout, AnchorUtil.lua:746; HUDini sets
-- no padding).
local EMPTY = 1

local rows = {} -- each row's state, in the order made: its line, bottom up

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

-- An icon is the height of a health bar.
local function Size()
	return math.max(1, math.floor((HUDiniDB.healthHeight or 30) + 0.5))
end

-- The container makes each icon when it first needs it, and gives it here.
-- HUDini only adds the parts and hands each one to the icon's own setter.
local function DressNow(icon)
	local size = Size()
	icon:SetSize(size, size)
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
	art:SetAllPoints(icon)
	art:SetTexCoord(0.07, 0.93, 0.07, 0.93)
	Try(icon, "SetIcon", art)

	-- The time left: the swipe and the game's own countdown numbers.
	local cd = CreateFrame("Cooldown", nil, icon, "CooldownFrameTemplate")
	cd:SetAllPoints(icon)
	cd:SetDrawEdge(false)
	if cd.SetDrawBling then cd:SetDrawBling(false) end
	cd:SetHideCountdownNumbers(false)
	Try(icon, "SetDurationCooldown", cd)

	-- The stacks, in the lower right corner. No formatter: it would get
	-- the count, and the count can be secret.
	local count = icon:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
	count:SetPoint("BOTTOMRIGHT", icon, "BOTTOMRIGHT", 1, 0)
	Try(icon, "SetApplicationCount", count, {})
end

--------------------------------------------------------------------------------
-- The red edge on a debuff you can remove now (TICK-0268, see the top)
--------------------------------------------------------------------------------

-- The "cast it" icons' red (Alerts.lua MISSING_COLOR), as a full square
-- under the icon and a pixel past it on each side.
local EDGE_COLOR = { 0.85, 0.15, 0.10, 1 }
local EDGE_ASSET = "Interface\\Buttons\\WHITE8X8" -- locale: skip a texture path

-- True while the game closes the row's icons to HUDini: in a fight, or
-- while your auras are secret (DenyTaintedAccessWhenAurasAreSecret,
-- CustomAuraContainer.lua).
local function Closed()
	return InCombatLockdown() or (ns.AurasHidden ~= nil and ns.AurasHidden())
end

-- A spell of yours, by name or ID: its ID when you know it, else nil.
local function KnownID(spell)
	local id = ns.SpellID(spell)
	if id and _G.IsPlayerSpell and _G.IsPlayerSpell(id) then return id end
	return nil
end

-- The debuff types you can remove now, sorted, and their key ("" for none).
-- The class part asks Alerts.lua's own check (ns.KnownSpell: your spell or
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

-- The edge texture of one icon, made once: under the icon's art, a pixel
-- past it on each side. The game shows, hides and colors it.
local function MakeEdge(icon)
	local edge = icon:CreateTexture(nil, "BACKGROUND")
	edge:SetPoint("TOPLEFT", icon, "TOPLEFT", -1, 1)
	edge:SetPoint("BOTTOMRIGHT", icon, "BOTTOMRIGHT", 1, -1)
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

-- How the game lays out a row's icons. Each icon takes the height of an
-- icon, a gap and the 1 an empty row keeps, with the icon at the bottom:
-- the gap to the next row is part of this row, so an empty row (1 high)
-- takes none of it.
local function GroupLayout()
	return { elementSpacing = GAP, lineSpacing = GAP, elementHeight = Size() + GAP + EMPTY }
end

-- A row is on screen: built, and its module on.
local function Showing(r)
	return r.row and r.M.enabled
end

-- The row on screen just under r, or nil: r sits on the HUD.
local function Below(r)
	local below
	for _, other in ipairs(rows) do
		if other == r then return below end
		if Showing(other) then below = other end
	end
end

-- The row's line when it cannot sit on the row under it: one for each
-- earlier row on screen, full or not (the old way, TICK-0118).
local function Line(r)
	local n = 0
	for _, other in ipairs(rows) do
		if other == r then break end
		if Showing(other) then n = n + 1 end
	end
	return n
end

-- Above the top of the HUD stack, at its left end, growing right: the
-- first row on the HUD, each other row on the top of the row under it,
-- less the 1 an empty row keeps. The blue box covers the whole HUD, so its
-- top left is the stack's. The game sizes each row (OnLayoutComplete,
-- CustomAuraContainer.lua:799-801), in a fight too, and the rows above
-- move with it: no Lua runs. A row may sit on another: each has the
-- layout aspect the game asks for (AddAuraGroup, :317-324). If the game
-- still says no, the row takes a fixed line, as before.
local function PlaceStacked(r, size)
	local row = r.row
	row:ClearAllPoints()
	local below = Below(r)
	if not below or not pcall(row.SetPoint, row, "BOTTOMLEFT", below.row, "TOPLEFT", 0, -EMPTY) then
		row:SetPoint("BOTTOMLEFT", HUDini.mover, "TOPLEFT", 1, GAP + Line(r) * (size + GAP))
	end
end

-- Right of your health bar, a gap from its right end, growing right, the
-- icons' bottoms on the bar's bottom (an icon is the bar's height). The
-- bar's place is HUDini's own: LayoutBars puts its BOTTOMLEFT on the
-- anchor's TOPLEFT and sizes it, out of a fight. Its point and width are
-- those numbers. The row goes on the anchor at the same place: anchored
-- to the bar, it would tie the bar to a frame that may be protected, and
-- the bar shows and hides in a fight. No bar place yet: the row waits for
-- the next layout.
local function PlaceSide(r)
	local bar = ns.GetBar and ns.GetBar("health")
	if not bar then return end
	local point, rel, relPoint, x, y = bar:GetPoint(1)
	if point ~= "BOTTOMLEFT" or rel ~= HUDini or relPoint ~= "TOPLEFT" then return end
	r.row:ClearAllPoints()
	r.row:SetPoint("BOTTOMLEFT", HUDini, "TOPLEFT", x + bar:GetWidth() + GAP, y)
end

local function Place(r)
	if not Showing(r) then return end
	if InCombatLockdown() then
		r.waiting = true
		return
	end
	local row, size = r.row, Size()
	if r.side then PlaceSide(r) else PlaceStacked(r, size) end
	Try(row, "SetAuraGroupLayout", r.group, GroupLayout())
	TryEither(row, "SetFlowLayoutAnchorPoint", "SetAuraLayoutAnchorPoint", "BOTTOMLEFT")
	local flow = AnchorUtil and AnchorUtil.FlowDirection
	if flow then
		TryEither(row, "SetFlowLayoutGrowthDirection", "SetAuraLayoutGrowthDirection", flow.Right, flow.Up)
	end
	TryEither(row, "SetFlowLayoutMaximumLineSize", "SetAuraLayoutRowWidth", MAX * (size + GAP))
	for _, icon in ipairs(r.icons) do pcall(icon.SetSize, icon, size, size) end
end

local function PlaceAll()
	for _, r in ipairs(rows) do Place(r) end
end

-- A new icon size, health bar height or layout moves the rows with the HUD.
hooksecurefunc(HUDini, "Layout", PlaceAll) -- locale: skip a method name

-- A row turned off in a fight stays shown until the fight ends. Its module
-- is off then, so it hears no event: this frame waits for the end of the
-- fight instead, hides each such row and gives its line to the next. It
-- listens only while a hide waits.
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

-- The row draws: its module is on and, beside your bars, the body shows.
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
	-- side: beside your bars, out of the stack, following the body.
	-- edges: each icon's red edge texture (spec.edge, TICK-0268).
	-- edgeKey, edgeOptions: the types in the edge map, and its options.
	-- given: the edgeKey each icon took last.
	local r = { M = M, icons = {}, group = spec.group, side = spec.side, edges = {}, given = {} }
	rows[#rows + 1] = r

	-- One icon takes the map as it is now, if it has not yet. Never while
	-- your auras are secret: the game closes the icon to HUDini then, and
	-- the icon stays as it was until the next try.
	local function EdgeOn(icon)
		if r.given[icon] == r.edgeKey or Closed() then return end
		local edge = r.edges[icon]
		if not edge then
			local ok, made = pcall(MakeEdge, icon)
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
		pcall(DressNow, icon)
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
		if not Try(f, "AddAuraGroup", spec.group, spec.filter, {
			maxFrameCount = MAX,
			initializeFrame = Dress,
			layout = GroupLayout(),
		}) then
			return Missing(f)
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
		-- This row takes a line, so the rows above it move up.
		PlaceAll()
		Follow()
	end

	-- "player" never changes its unit: only the target needs this.
	if spec.unit == "target" then M:On("PLAYER_TARGET_CHANGED", Follow) end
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
	-- reads the old way (TICK-0159, Auras.lua). Look a frame later.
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
		-- Its line goes to the rows above it.
		PlaceAll()
	end

	-- For the tests: the container, or false when missing, or nil before.
	return function() return r.row end
end

-- Nearest the bars: your own debuffs, the ones you watch.
ns.TargetDebuffRow = AuraRow({
	name = "targetdebuffs", -- locale: skip a module name
	label = "Your debuffs on the target", -- locale: skip a debug name (/hud debug modules)
	setting = "showTargetDebuffs", -- your debuffs on the target, in a row above the HUD
	unit = "target", -- locale: skip a unit
	group = "mine", -- locale: skip a group name
	filter = "HARMFUL|PLAYER", -- harmful auras that you cast; locale: skip an aura filter
	note = "debug.targetDebuffs.missing",
})

-- Above it: every buff on the target (D-026).
ns.TargetBuffRow = AuraRow({
	name = "targetbuffs", -- locale: skip a module name
	label = "Target buffs", -- locale: skip a debug name (/hud debug modules)
	setting = "showTargetBuffs", -- the target's buffs, in a row above the HUD
	unit = "target", -- locale: skip a unit
	group = "buffs", -- locale: skip a group name
	filter = "HELPFUL", -- every helpful aura on the target; locale: skip an aura filter
	note = "debug.targetBuffs.missing",
})

-- Right of your health bar: every debuff on you (TICK-0128, D-027). Made
-- last: a target row looks only at the rows made before it (Below, Line),
-- so it never stacks on this one.
ns.PlayerDebuffRow = AuraRow({
	name = "playerdebuffs", -- locale: skip a module name
	label = "Debuffs on you", -- locale: skip a debug name (/hud debug modules)
	setting = "showPlayerDebuffs", -- every debuff on you, in a row right of your health bar
	needs = "showHealth", -- locale: skip a setting key
	unit = "player", -- locale: skip a unit
	side = true,
	edge = true, -- a red edge on a debuff you can remove now (TICK-0268)
	group = "onyou", -- locale: skip a group name
	filter = "HARMFUL", -- every harmful aura on you; locale: skip an aura filter
	note = "debug.playerDebuffs.missing",
})
