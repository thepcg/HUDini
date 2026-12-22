--[[--------------------------------------------------------------------------
	HUDini - Your debuffs on the target (TICK-0218, D-058)

	A debuff you put on an enemy (Serpent Sting, Corruption, Rend) is not a
	cooldown, but it asks the same question: is it time to cast it again?
	Its class file lists it (debuffs), and the Your class page gives it the
	three parts a cooldown has, under Your debuffs, all off until you turn
	them on (Classes.lua keeps them, per class):

	  Missing glow  its icon on the HUD glows while your target can be
	                attacked, is alive and has none of your debuff
	  Timer bar     a bar with the time your debuff has left on the target,
	                above the cooldown timer bars
	  Sound         once, when your debuff ends on the target you have,
	                while that target can still be attacked and is alive
	                (decided a frame later: see "The sound" below)

	What HUDini can know, and when (environment.md: in a fight the game
	keeps auras secret, and an addon reads nothing about them, TICK-0159):

	- The timer bar reads nothing. Each debuff with a bar gets one of the
	  game's aura containers (Blizzard_AuraContainer, as TargetDebuffs.lua)
	  for the target, filter "HARMFUL|PLAYER" (yours only), one aura group
	  of at most one button, matched to the debuff's spell IDs. The game
	  shows the button only while your debuff is on, and fills the bar on
	  it from the aura's own duration (CustomAuraButton SetDurationBar, the
	  time text with SetDurationText). So it works in a fight. HUDini only
	  makes the parts, as the button's own children (the rule of the
	  resource bar, HOW-IT-WORKS "The aura container"), and switches the
	  container on and off; it never asks what the button shows.
	- On or off, for the glow and the sound: out of a fight a plain read
	  of the target (C_UnitAuras.GetAuraDataBySpellName, "HARMFUL|PLAYER")
	  says it. In a fight that read is hidden, so the game's Cooldown
	  Manager is asked, as for your buffs (Auras.lua ns.ViewerSays): its
	  buff viewers read your debuffs on the target in a fight too, for a
	  spell the player tracks there. With no such item, or the viewer
	  hidden, the answer is "the game will not say": no glow and no sound.
	  HUDini never guesses one from a cast.

	A spell's ID differs per rank. The container matches the IDs HUDini
	knows for the name: the rank you know now (C_Spell.GetSpellInfo), the
	class file's rank 1, the rank of each HUD icon of the name (the one
	you cast from your bars), and every ID a plain read found (kept per
	class in debuffSpellIDs, so a rank seen once is matched in later
	fights). A new ID reaches the container at the next look out of a
	fight, and the container reads the target again (review-board 3).

	The containers are children of the anchor (HUDini), not of the timer
	bar holder: the holder is in the HUD's body, which hides in a fight,
	and the container may count as protected (TargetDebuffs.lua). Each is
	placed out of a fight at its row of the holder (TimerBars.lua keeps
	the top rows free for them, ns.DebuffBarRows), and follows the body's
	show, hide and alpha, unless the timer bars stay in view. Made, placed
	and sized only out of a fight; switched on and off (SetEnabled) at any
	time. Hidden auras out of a fight (an encounter, PvP) do not stop the
	make: the game dresses each button before it locks it, as
	TargetDebuffs.lua found (TICK-0270), and the bar is for just those
	places. A frame after the game lifts a restriction, all is done again.

	Buff timers (TICK-0275): a buff on you (a
	seal, Righteous Fury, a blessing) with its Timer bar on under Buff
	timers gets a bar the same way: one container on you ("player",
	"HELPFUL"), matched to the buff's spell IDs (the rank you know, the
	class file's, the IDs Auras.lua read from your buffs, the one you
	typed, and one read here from the buff out of a fight). It needs no
	target. Its bars sit under your debuffs' bars, above the cooldown
	bars. No glow and no sound: the Combat buff alert does that part.

	It is a module (Modules.lua): on while the class you play has a part
	of a debuff, or a buff timer, turned on.
----------------------------------------------------------------------------]]

local ADDON, ns = ...

local HUDini = ns.HUDini
local Plain  = ns.Plain

local M = ns.NewModule("debuffWatch", {
	label = "Your debuffs", -- locale: skip a debug name (/hud debug modules)
	isOn = function()
		if ns.AnyDebuffWatch ~= nil and ns.AnyDebuffWatch() then return true end
		return ns.BuffBarSpells ~= nil and #ns.BuffBarSpells() > 0
	end,
})

local FILTER = "HARMFUL|PLAYER" -- your harmful auras; locale: skip an aura filter
local BUFF_FILTER = "HELPFUL"   -- a buff on you, matched by spell ID; locale: skip an aura filter
local BUFF_KEY = "buff:"        -- a buff timer's key in boxes and order; locale: skip a key prefix
local GROUP  = "debuff"         -- locale: skip a group name
local DRAIN  = (Enum and Enum.StatusBarTimerDirection and Enum.StatusBarTimerDirection.RemainingTime) or 1

-- Call a method that may not exist on this client, or may refuse.
local function Try(f, method, ...)
	local fn = f and f[method]
	if type(fn) ~= "function" then return false end
	return (pcall(fn, f, ...))
end

local function Hidden() return ns.AurasHidden ~= nil and ns.AurasHidden() end
local function Locked() return InCombatLockdown() and true or false end

--------------------------------------------------------------------------------
-- The target, and your debuff on it
--------------------------------------------------------------------------------

-- A target the glow and the sound are for: there, an enemy you can attack,
-- alive. An error or a secret answer counts as no.
local function Ask(fn, ...)
	if type(fn) ~= "function" then return nil end
	local ok, v = pcall(fn, ...)
	if not ok then return nil end
	return Plain(v)
end

local function TargetFits()
	if Ask(UnitExists, "target") ~= true then return false end
	if Ask(UnitCanAttack, "player", "target") ~= true then return false end
	return Ask(UnitIsDeadOrGhost, "target") == false
end
ns.DebuffTargetFits = TargetFits

-- Learn a spell ID of the name from a read that worked (it is plain then).
local function LearnID(name, id)
	if type(id) ~= "number" then return end
	local mine = ns.ClassDB()
	mine.debuffSpellIDs = type(mine.debuffSpellIDs) == "table" and mine.debuffSpellIDs or {}
	local ids = mine.debuffSpellIDs[name]
	if type(ids) ~= "table" then ids = {} mine.debuffSpellIDs[name] = ids end
	ids[id] = true
end

-- The plain read: true on, false surely off, nil when the game will not say
-- (auras hidden, an error, a secret answer).
local function PlainRead(name)
	local api = C_UnitAuras and C_UnitAuras.GetAuraDataBySpellName
	if type(api) ~= "function" then return nil end
	local ok, data = pcall(api, "target", name, FILTER)
	if not ok or ns.IsSecret(data) then return nil end
	if type(data) == "table" then
		local okID, id = pcall(function() return data.spellId end)
		LearnID(name, okID and Plain(id) or nil)
		return true
	end
	if Hidden() then return nil end
	return false
end

-- true on the target, false not on it, nil when the game will not say.
function ns.DebuffOnTarget(name)
	if type(name) ~= "string" or name == "" then return nil end
	local plain = PlainRead(name)
	if plain ~= nil then return plain end
	if ns.ViewerSays then
		local ok, says = pcall(ns.ViewerSays, { name })
		if ok and (says == true or says == false) then return says end
	end
	return nil
end

--------------------------------------------------------------------------------
-- The missing glow and the sound
--------------------------------------------------------------------------------

local lit   = {} -- glow source -> true, as set now
local last  = {} -- name -> the last answer for the target you have (true, false, nil)

-- The HUD icons that show the name, by spell ID: any rank on your bars.
-- Kept for the rest of the frame (GetTime does not change in one), while
-- the HUD's list is the same and was not scanned again: one burst of aura
-- events asks for each name once.
local iconAt, iconList, iconCache = nil, nil, {}
local function IconIDs(name)
	local now, list = GetTime(), HUDini and HUDini.spells
	if iconAt ~= now or iconList ~= list then iconAt, iconList, iconCache = now, list, {} end
	if iconCache[name] then return iconCache[name] end
	local out, spells = {}, HUDini and HUDini.spells
	iconCache[name] = out
	for _, e in ipairs(type(spells) == "table" and spells or {}) do
		local id = e and e.spellID
		if type(id) == "number" and not out[id] then
			local ok, own = pcall(C_Spell.GetSpellName, id)
			if ok and Plain(own) == name then out[id] = true end
		end
	end
	return out
end

local function Known(name) return not ns.KnownSpell or ns.KnownSpell(name) and true or false end

-- Light every icon of each debuff that should glow now; put out the rest.
local function Glow(want)
	if not (HUDini and HUDini.SetAlertGlow) then return end
	local now = {}
	for name in pairs(want) do
		for id in pairs(IconIDs(name)) do now["debuff:" .. name .. ":" .. id] = id end
	end
	for source in pairs(lit) do
		if not now[source] then
			lit[source] = nil
			HUDini:SetAlertGlow(source, nil)
		end
	end
	for source, id in pairs(now) do
		if not lit[source] then
			lit[source] = true
			HUDini:SetAlertGlow(source, id)
		end
	end
end

-- The sound. Only the look a frame after the events (Late) decides it,
-- and only that look writes `last`: at an event the game's Cooldown
-- Manager may still answer for the target you had (it hears
-- PLAYER_TARGET_CHANGED after HUDini, and keeps the old item until it
-- reads again), and a killing blow can take the debuff off before the
-- target reads as dead. A frame later both have caught up, and the
-- target is checked again (review-board 1, 2). A target change wipes
-- `last`, so the first late look on the new target only sets where it
-- starts; nothing compares with the old target.
local Rematch -- the timer bars' IDs, below
local LearnBuffIDs -- a buff timer's IDs, read from the buff, below

-- One look at every debuff with a glow or a sound on: the glow at once.
-- late: the frame-later look, which also decides the sound. A debuff with
-- neither on forgets its last answer, so turning the sound on later does
-- not compare with an answer from before (review-board 5). A debuff with
-- only its bar on is read too, out of a fight, so its rank is learned.
local function Look(late)
	local fits = TargetFits()
	local want = {}
	for _, name in ipairs(ns.DebuffSpells and ns.DebuffSpells() or {}) do
		local glow, sound = ns.GetDebuffGlow(name), ns.GetDebuffSoundValue(name)
		local known = Known(name)
		if (glow or sound) and known then
			local on = nil
			if fits then on = ns.DebuffOnTarget(name) end
			if glow and on == false then want[name] = true end
			if late then
				-- It ended on the target you still have, and that target
				-- still fits: the one moment the sound is for.
				if sound and on == false and last[name] == true then
					ns.PlaySoundChoice(sound, ns.MISSING_SOUND_DEFAULT)
				end
				if sound then last[name] = on else last[name] = nil end
			end
		else
			last[name] = nil
			if known and fits and ns.GetDebuffBar(name) and not Locked() then PlainRead(name) end
		end
	end
	Glow(want)
	if late and Rematch then Rematch() end
end

-- One more look a frame later, once however many events came.
local lateDue, placeDue = false, false
local function Late()
	lateDue = false
	Look(true)
end
local function Soon()
	if lateDue then return end
	lateDue = true
	M:After(0, Late)
end

--------------------------------------------------------------------------------
-- The timer bars
--------------------------------------------------------------------------------

local boxes = {}  -- name -> { box, buttons = {}, key, at, on }
local order = {}  -- the names with a bar on, top to bottom
local missing     -- true when this client has no aura container

-- The spell IDs to match, as a set and a key that changes with it. buff:
-- a buff on you (a buff timer), not your debuff on the target.
local function IDs(name, buff)
	local set, list = {}, {}
	local function Add(id)
		id = Plain(id)
		if type(id) == "number" and not set[id] then
			set[id] = true
			list[#list + 1] = id
		end
	end
	if C_Spell and type(C_Spell.GetSpellInfo) == "function" then
		local ok, info = pcall(C_Spell.GetSpellInfo, name)
		if ok and type(info) == "table" then Add(info.spellID) end
	end
	local file = ns.ClassDefault("ids")
	if type(file) == "table" then Add(file[name]) end
	local mine = ns.ClassDB()
	local kept = mine.debuffSpellIDs
	if buff then
		-- The IDs Auras.lua read from your buffs, and the buff timer's own.
		kept = mine.auraSpellIDs
		for id in pairs(ns.BuffBarIDs and ns.BuffBarIDs(name) or {}) do Add(id) end
	end
	kept = type(kept) == "table" and kept[name]
	for id in pairs(type(kept) == "table" and kept or {}) do Add(id) end
	-- The rank on your bars, the one you cast (review-board 3).
	for id in pairs(IconIDs(name)) do Add(id) end
	table.sort(list)
	return set, table.concat(list, " ")
end

-- A bar's look: a buff timer's or your debuff's own, apart from the
-- spell's cooldown bar (BarLooks.lua).
local function LookId(s)
	if s.buff then return ns.BuffTimerLookId(s.name) end
	return ns.DebuffTimerLookId(s.name)
end

-- The bar's size: the cooldown timer bars' (TimerBars.lua).
local function Size()
	local db = HUDiniDB or {}
	local iconSize = db.iconSize or 40
	local h = math.max(12, math.floor(iconSize * 0.5 + 0.5))
	local width = HUDini.mover and HUDini.mover:GetWidth()
	if type(width) ~= "number" or width < h * 4 then width = iconSize * 6 end
	return width - 2, h
end

-- Fit one button to the bar's size: its icon square on the left.
local function SizeButton(s, button)
	local w, h = Size()
	pcall(function()
		button:SetSize(w, h)
		if button.hudiniIcon then button.hudiniIcon:SetWidth(h) end
		local font = ns.BarFontPath and ns.BarFontPath()
		local size = math.max(8, math.floor(h * 0.6 + 0.5))
		for _, fs in ipairs({ button.hudiniLabel, button.hudiniTime }) do
			if fs and (not font or fs:SetFont(font, size, "OUTLINE") == false) then
				fs:SetFontObject("GameFontHighlightSmall")
			end
		end
	end)
	s.size = w .. "x" .. h
end

-- The container makes each button when it first needs it and gives it
-- here: the parts are made as its own children and handed to its setters.
local function Dress(s, button)
	s.buttons[#s.buttons + 1] = button
	Try(button, "SetMouseMotionEnabled", false)
	Try(button, "SetMouseClickEnabled", false)
	local back = button:CreateTexture(nil, "BACKGROUND")
	back:SetPoint("TOPLEFT", -1, 1)
	back:SetPoint("BOTTOMRIGHT", 1, -1)
	back:SetColorTexture(0, 0, 0, 0.75)
	local icon = button:CreateTexture(nil, "ARTWORK")
	icon:SetPoint("TOPLEFT")
	icon:SetPoint("BOTTOMLEFT")
	icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
	button.hudiniIcon = icon
	local fill = CreateFrame("StatusBar", nil, button)
	fill:SetPoint("TOPLEFT", icon, "TOPRIGHT", 1, 0)
	fill:SetPoint("BOTTOMRIGHT")
	fill:SetMinMaxValues(0, 1)
	local look = LookId(s)
	ns.LookBar(fill, look)
	ns.PaintBar(fill, ns.TimerBarColor(look))
	button.hudiniFill = fill
	-- The name is HUDini's own text: the group holds this debuff alone.
	local label = fill:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	label:SetPoint("LEFT", 3, 0)
	label:SetJustifyH("LEFT")
	label:SetWordWrap(false)
	label:SetText(s.name)
	local time = fill:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	time:SetPoint("RIGHT", -3, 0)
	time:SetJustifyH("RIGHT")
	label:SetPoint("RIGHT", time, "LEFT", -3, 0)
	button.hudiniLabel, button.hudiniTime = label, time
	Try(button, "SetIcon", icon)
	if not Try(button, "SetDurationBar", fill, { direction = DRAIN }) then
		Try(button, "SetDurationBar", fill)
	end
	Try(button, "SetDurationText", time)
	SizeButton(s, button)
end

-- Call the first of two methods this client has (the names changed in
-- 12.1, TargetDebuffs.lua).
local function TryEither(f, a, b, ...)
	if Try(f, a, ...) then return true end
	return Try(f, b, ...)
end

-- The group's layout: one bar as high as a cooldown timer bar.
local function GroupLayout()
	local _, h = Size()
	return { elementSpacing = 0, lineSpacing = 0, elementHeight = h }
end

-- The group grows from its top left, rightward then down, as the
-- cooldown bars sit (review-board 10; TargetDebuffs.lua sets the same).
local function Flow(box)
	TryEither(box, "SetFlowLayoutAnchorPoint", "SetAuraLayoutAnchorPoint", "TOPLEFT")
	local flow = AnchorUtil and AnchorUtil.FlowDirection
	if flow then
		TryEither(box, "SetFlowLayoutGrowthDirection", "SetAuraLayoutGrowthDirection", flow.Right, flow.Down)
	end
end

-- Make one debuff's container, out of a fight only (hidden auras out of a
-- fight do not stop it: see the header), or a buff timer's (buff: on you).
-- key: its key in boxes. Nil: try again later; false: this client cannot.
local function Build(key, name, buff)
	local s = boxes[key]
	if s ~= nil then return s end
	if missing then return false end
	if Locked() then return nil end
	local set, idKey = IDs(name, buff)
	if idKey == "" then return nil end
	if C_AddOns and type(C_AddOns.LoadAddOn) == "function" then
		pcall(C_AddOns.LoadAddOn, "Blizzard_AuraContainer") -- locale: skip an addon name
	end
	local ok, box = pcall(CreateFrame, "AuraContainer", nil, HUDini, "CustomAuraContainerTemplate")
	if not ok or not box or type(box.AddAuraGroup) ~= "function" then
		if ok and box then
			Try(box, "SetEnabled", false)
			pcall(box.Hide, box)
		end
		missing = true
		return false
	end
	-- Off before the group goes in: on, it would listen for every unit.
	Try(box, "SetEnabled", false)
	Try(box, "SetEditModePreviewEnabled", false)
	s = { name = name, buff = buff or nil, box = box, buttons = {}, key = idKey, on = false }
	if not Try(box, "AddAuraGroup", GROUP, buff and BUFF_FILTER or FILTER, {
		maxFrameCount = 1,
		candidateFilters = { includeSpellIDs = set },
		initializeFrame = function(button) pcall(Dress, s, button) end,
		layout = GroupLayout(),
	}) then
		Try(box, "SetEnabled", false)
		pcall(box.Hide, box)
		missing = true
		return false
	end
	Flow(box)
	Try(box, "SetUnit", buff and "player" or "target")
	boxes[key] = s
	return s
end

-- Where the bars go: TimerBars.lua's holder, read out of a fight. Its top
-- left as an offset from the anchor's top left, in the anchor's scale.
local function HolderAt()
	local holder = ns.TimerBarHolder and ns.TimerBarHolder()
	if not holder then return nil end
	local ok, x, y, hx, hy, hs, as = pcall(function()
		return holder:GetLeft(), holder:GetTop(), HUDini:GetLeft(), HUDini:GetTop(),
			holder:GetEffectiveScale(), HUDini:GetEffectiveScale()
	end)
	if not ok then return nil end
	x, y, hx, hy, hs, as = Plain(x), Plain(y), Plain(hx), Plain(hy), Plain(hs), Plain(as)
	local values = { x, y, hx, hy, hs, as }
	for i = 1, 6 do
		if type(values[i]) ~= "number" then return nil end
	end
	if hs <= 0 or as <= 0 then return nil end
	return (x * hs - hx * as) / as, (y * hs - hy * as) / as
end

-- The rows TimerBars.lua keeps free at the top of its holder: one per
-- debuff in `order` whose container was made, so no empty row stays when
-- one cannot be (review-board 6). `order` changes only out of a fight
-- (Bars), so in a fight the cooldown bars never move under bars that
-- cannot follow them.
function ns.DebuffBarRows()
	if not M.enabled then return 0 end
	local n = 0
	for _, name in ipairs(order) do
		if boxes[name] then n = n + 1 end
	end
	return n
end

-- Paint a button's fill in its look again: a texture, gradient or color
-- picked since it was dressed (review-board 8).
local function Repaint(s, button)
	local fill = button.hudiniFill
	if not fill then return end
	pcall(function()
		local look = LookId(s)
		-- Only when the look changed, as TimerBars.lua's f.look: a place
		-- runs often, and a texture set again costs.
		local c = ns.TimerBarColor(look)
		local key = table.concat({ ns.BarLookKey(look), tostring(c[1]), tostring(c[2]),
			tostring(c[3]), tostring(c[4]) }, "|")
		if button.hudiniLook == key then return end
		ns.LookBar(fill, look)
		ns.PaintBar(fill, c)
		button.hudiniLook = key
	end)
end

-- The holder's last place that read, for a place asked while it has no
-- rect (review-board 9).
local lastX, lastY

-- Place each container at its row, out of a fight only. A container
-- that was never placed stays off; one placed before keeps its place
-- when the holder does not read now.
local function PlaceAll()
	if Locked() then return end
	local x, y = HolderAt()
	if x then
		lastX, lastY = x, y
	else
		x, y = lastX, lastY
	end
	local w, h = Size()
	local gap = 3
	local row = 0
	for _, name in ipairs(order) do
		local s = boxes[name]
		if s then
			row = row + 1
			if x and pcall(function()
				s.box:ClearAllPoints()
				s.box:SetPoint("TOPLEFT", HUDini, "TOPLEFT", x, y - (row - 1) * (h + gap))
				s.box:SetSize(w, h)
			end) then
				s.at = true
			end
			if not Hidden() then
				if s.size ~= w .. "x" .. h then
					for _, button in ipairs(s.buttons) do SizeButton(s, button) end
					Try(s.box, "SetAuraGroupLayout", GROUP, GroupLayout())
				end
				for _, button in ipairs(s.buttons) do Repaint(s, button) end
			end
		end
	end
end

-- The bars draw while the module is on, you have a target, and the HUD's
-- body shows (or the timer bars stay in view, TICK-0219).
local function BodyShows()
	if HUDiniDB and HUDiniDB.timerBarsStay then return true end
	return HUDini.body ~= nil and HUDini.body:IsShown() and true or false
end

-- Switch each container on or off. again: read the target anew (a new
-- target: SetUnit does nothing for the same unit token, TICK-0160).
local function Sync(again)
	local have = Ask(UnitExists, "target") == true
	-- In `order` (placed) and still turned on: a bar turned off in a fight
	-- goes at once; one turned on waits for the fight's end.
	local wanted = {}
	for _, key in ipairs(order) do
		local s = boxes[key]
		if s and s.buff then
			if ns.GetBuffBar and ns.GetBuffBar(s.name) then wanted[key] = true end
		elseif ns.GetDebuffBar(key) then
			wanted[key] = true
		end
	end
	for key, s in pairs(boxes) do
		-- A buff timer is on you: it needs no target, and a new target
		-- changes nothing for it.
		local want = (M.enabled and wanted[key] and s.at and (have or s.buff) and BodyShows()) and true or false
		if want and again and s.on and not s.buff then
			Try(s.box, "SetEnabled", false)
			s.on = false
		end
		if want ~= s.on and Try(s.box, "SetEnabled", want) then
			s.on = want
			if want then Try(s.box, "UpdateAllAuras") end
		end
		local alpha = (HUDiniDB and HUDiniDB.timerBarsStay) and 1 or (HUDini.body and HUDini.body:GetAlpha() or 1)
		Try(s.box, "SetAlpha", alpha)
	end
end

-- The debuffs with a bar on that you know: made, matched to their IDs,
-- placed. Out of a fight and while auras read only, for the parts that
-- need it; the switch works any time.
-- Give each made container the IDs HUDini knows now, out of a fight and
-- while auras read; a container that took new IDs reads the target again,
-- so a debuff already on it gets its bar (review-board 3).
function Rematch()
	if Locked() or Hidden() then return end
	for _, name in ipairs(order) do
		local s = boxes[name]
		if s then
			local set, key = IDs(s.name, s.buff)
			if key ~= "" and key ~= s.key and Try(s.box, "SetAuraGroupCandidateFilters", GROUP, { includeSpellIDs = set }) then
				s.key = key
				if s.on then Try(s.box, "UpdateAllAuras") end
			end
		end
	end
end

-- Read each buff timer's buff on you, out of a fight and while your auras
-- read, and keep its spell ID: a buff added by a name the game does not
-- know as your spell (an item's buff) gets its ID the first time it is on
-- you. True when an ID was new.
function LearnBuffIDs()
	if Locked() or Hidden() or not ns.LearnBuffBarID then return false end
	local api = C_UnitAuras and C_UnitAuras.GetAuraDataBySpellName
	if type(api) ~= "function" then return false end
	local new = false
	for _, name in ipairs(ns.BuffBarSpells and ns.BuffBarSpells() or {}) do
		local ok, data = pcall(api, "player", name, BUFF_FILTER)
		if ok and type(data) == "table" and not ns.IsSecret(data) then
			local okID, id = pcall(function() return data.spellId end)
			if okID and ns.LearnBuffBarID(name, Plain(id)) then new = true end
		end
	end
	return new
end

local function Bars()
	-- `order` only changes out of a fight (review-board 6).
	if not Locked() then
		wipe(order)
		if M.enabled then
			for _, name in ipairs(ns.DebuffBarSpells and ns.DebuffBarSpells() or {}) do
				if Known(name) then order[#order + 1] = name end
			end
			-- The buff timers, under your debuffs' bars.
			for _, name in ipairs(ns.BuffBarSpells and ns.BuffBarSpells() or {}) do
				order[#order + 1] = BUFF_KEY .. name
			end
		end
		LearnBuffIDs()
		for _, key in ipairs(order) do
			local name = key:sub(1, #BUFF_KEY) == BUFF_KEY and key:sub(#BUFF_KEY + 1)
			if name then Build(key, name, true) else Build(key, key) end
		end
	end
	Rematch()
	PlaceAll()
	Sync(false)
end

--------------------------------------------------------------------------------
-- Events
--------------------------------------------------------------------------------

local function All()
	Bars()
	if ns.RefreshTimerBars then ns.RefreshTimerBars() end
	Look(false)
	Soon()
end

-- A new target: no answer for the old one counts for the sound.
M:On("PLAYER_TARGET_CHANGED", function()
	wipe(last)
	Sync(true)
	Look(false)
	Soon()
end)
-- Your target's auras: the glow and the sound. Yours: a buff timer whose
-- buff showed a new ID reads again (one handler per event, Modules.lua).
M:On("UNIT_AURA", function(_, unit)
	if unit == "player" then
		-- A new ID: a buff timer with no ID until now gets its container.
		if LearnBuffIDs() then
			Bars()
			if ns.RefreshTimerBars then ns.RefreshTimerBars() end
		end
		return
	end
	Look(false)
	Soon()
end, "target", "player")
M:On({ "UNIT_HEALTH", "UNIT_FLAGS", "UNIT_FACTION" }, function()
	Look(false)
	Soon()
end, "target")
M:On({ "PLAYER_ENTERING_WORLD", "SPELLS_CHANGED" }, function() All() end)
-- A spell put on or taken off a bar: the HUD's icons change a moment later.
M:On("ACTIONBAR_SLOT_CHANGED", function() Soon() end)
-- The fight ended: the parts that wait for it, and IDs learned in it.
M:On("PLAYER_REGEN_ENABLED", function()
	Bars()
	if ns.RefreshTimerBars then ns.RefreshTimerBars() end
	Look(false)
end)
-- The game lifts or puts on a restriction: the event comes before the
-- state reads the new way (TargetDebuffs.lua, TICK-0270), so all again a
-- frame later (review-board 4).
M:On("ADDON_RESTRICTION_STATE_CHANGED", function()
	M:After(0, function() if M.enabled then All() end end)
end)

-- The bars follow the body's show, hide and alpha (in a fight too), and
-- the holder's place when the HUD moves or the lock changes.
if HUDini.body then
	HUDini.body:HookScript("OnShow", function() if M.enabled then Sync(false) end end)
	HUDini.body:HookScript("OnHide", function() if M.enabled then Sync(false) end end)
	hooksecurefunc(HUDini.body, "SetAlpha", function() if M.enabled then Sync(false) end end) -- locale: skip a method name
end
hooksecurefunc(HUDini, "Layout", function() if M.enabled then PlaceAll() Sync(false) end end) -- locale: skip a method name
-- A new scan fills the HUD's list in place: the icon IDs are read again.
hooksecurefunc(HUDini, "Scan", function() iconAt = nil end) -- locale: skip a method name
-- The HUD dropped after a drag: the containers ride on the anchor, and the
-- holder may sit at a saved place of its own (review-board 7).
if HUDini.mover then
	HUDini.mover:HookScript("OnDragStop", function() if ns.PlaceDebuffBars then ns.PlaceDebuffBars() end end)
end

function M:OnEnable()
	All()
end

function M:OnDisable()
	if not Locked() then wipe(order) end
	wipe(last)
	lateDue, placeDue = false, false
	Glow({})
	for _, s in pairs(boxes) do
		if s.on and Try(s.box, "SetEnabled", false) then s.on = false end
	end
	if ns.RefreshTimerBars then ns.RefreshTimerBars() end
end

-- A part turned on or off, a look changed, the timer bar holder moved: at once.
function ns.RefreshDebuffWatch()
	if not M.enabled then return end
	All()
end

-- TimerBars.lua placed its holder: follow it, and once more a frame later,
-- when the game has worked out the holder's new place.
function ns.PlaceDebuffBars()
	if not M.enabled then return end
	PlaceAll()
	Sync(false)
	if placeDue or Locked() then return end
	placeDue = true
	M:After(0, function()
		placeDue = false
		PlaceAll()
		Sync(false)
	end)
end

-- For the tests: one debuff's container state, and the names with a bar.
function ns.DebuffBarBox(name) return boxes[name] end
function ns.DebuffBarOrder() return order end
