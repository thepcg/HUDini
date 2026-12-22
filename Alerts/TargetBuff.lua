--[[--------------------------------------------------------------------------
	HUDini - Target buff

	A long buff of yours that a friendly target lacks, by its health bar.
----------------------------------------------------------------------------]]

local ADDON, ns = ...

local Plain = ns.Plain
local InCombat = ns.InCombat
local Alerts = ns.Alerts
local AuraAt, CreateAlertIcon, Known, MISSING_COLOR = Alerts.AuraAt, Alerts.CreateAlertIcon, ns.KnownSpell, Alerts.MISSING_COLOR
local Readable, SAMPLE_TEXTURES, SampleIcon = Alerts.Readable, Alerts.SAMPLE_TEXTURES, Alerts.SampleIcon

--------------------------------------------------------------------------------
-- 6. Target needs your buff, right of the target's plate
--
-- The candidates are the long buffs HUDini learned (Auras/), in name
-- order, and only spells you know with a range: a self-only buff (Frost
-- Armor) has none, so it never asks to be cast on someone else. A buff
-- counts as on when the target has it or its group version
-- (ns.AuraNamesFor), from anyone. A buff the
-- game will not answer for counts as on, so it never raises a false alarm.
--
-- Blessings are one per paladin per target. Once the target has any
-- blessing from you, no other blessing of yours is asked for.
--------------------------------------------------------------------------------


local function CanCastOnOthers(spellID)
	local hasRange = (C_Spell and C_Spell.SpellHasRange) or SpellHasRange
	if not hasRange then return true end
	local ok, ranged = pcall(hasRange, spellID)
	return not ok or Plain(ranged) ~= false
end

-- True when the target has any of the buffs, false when none, nil when the
-- game will not say. Not found while auras are hidden (some maps, PvP) is
-- "will not say": a hidden aura is not found by name (TICK-0161).
local function TargetHasAny(names)
	for _, name in ipairs(names) do
		local ok, data = pcall(C_UnitAuras.GetAuraDataBySpellName, "target", name, "HELPFUL")
		if not ok then return nil end
		if data ~= nil then return true end
	end
	if ns.AurasHidden() then return nil end
	return false
end

-- A paladin's blessing, by the client's name (Spells/, TICK-0024).
local function IsBlessing(name)
	return ns.IsBlessing(name)
end

-- True when the target has a blessing you cast, false when not, nil when
-- the game will not say. "PLAYER" keeps only auras you cast.
local function YourBlessingOnTarget()
	for i = 1, 40 do
		local ok, aura = AuraAt("target", i, "HELPFUL|PLAYER")
		if not ok then return nil end
		if aura == nil then return false end
		if not Readable(aura) then return nil end
		local name = Plain(aura.name)
		if name == nil then return nil end
		if IsBlessing(name) then return true end
	end
	return false
end

-- A living, online, friendly player.
local function BuffableTarget()
	if not UnitExists("target") then return false end
	if not Plain(UnitIsPlayer("target")) then return false end
	if not Plain(UnitCanAssist("player", "target")) then return false end
	if Plain(UnitIsDeadOrGhost("target")) ~= false then return false end
	return Plain(UnitIsConnected("target")) ~= false
end

-- The spell ID of the first buff your target lacks, or nil.
local function MissingTargetBuff()
	if not (C_UnitAuras and C_UnitAuras.GetAuraDataBySpellName) then return nil end
	local learned = ns.ClassDB().buffSpells
	if not learned then return nil end

	local names = {}
	for name in pairs(learned) do names[#names + 1] = name end
	table.sort(names)

	local blessed   -- asked once, only when a blessing comes up
	for _, source in ipairs(names) do
		local spellID = Known(source)
		if spellID and CanCastOnOthers(spellID) then
			local skip = false
			if IsBlessing(source) then
				if blessed == nil then blessed = (YourBlessingOnTarget() ~= false) end
				skip = blessed
			end
			if not skip and TargetHasAny(ns.AuraNamesFor(source)) == false then return spellID end
		end
	end
	return nil
end

local targetBuffIcon

local function TargetBuffIcon(bar)
	if not targetBuffIcon then
		targetBuffIcon = CreateAlertIcon(bar, MISSING_COLOR)
		targetBuffIcon:SetPoint("LEFT", bar, "RIGHT", 3, 0)
	end
	return targetBuffIcon
end

local function UpdateTargetBuffIcon()
	if Alerts.samples then return end
	local db  = HUDiniDB
	if not db then return end
	local bar = ns.RightDock()
	TargetBuffIcon(bar)

	local spellID
	if db.warnTargetBuff and db.showTargetHealth and not InCombat() and BuffableTarget() then
		spellID = MissingTargetBuff()
	end

	if spellID then
		local h = bar:GetHeight()
		targetBuffIcon:SetSize(h, h)
		targetBuffIcon.tex:SetTexture(C_Spell.GetSpellTexture(spellID) or 134400)
		local inRange = C_Spell.IsSpellInRange and Plain(C_Spell.IsSpellInRange(spellID, "target"))
		targetBuffIcon:SetAlpha(inRange == false and 0.4 or 1)
	end
	targetBuffIcon:SetShown(spellID ~= nil)
end

-- Walking into range fires no event, and nor does a dead or offline friend
-- coming back. So a slow ticker checks again while the icon can matter: the
-- warning on, a friendly player targeted, out of a fight. It stops itself
-- at the first tick that is no longer so.
local function TargetTickerWanted()
	local db = HUDiniDB
	return (db and db.warnTargetBuff and db.showTargetHealth and not InCombat()
		and UnitExists("target") and Plain(UnitIsPlayer("target"))
		and Plain(UnitCanAssist("player", "target"))) and true or false
end

local targetTicker
targetTicker = ns.Ticker(0.5, function()
	UpdateTargetBuffIcon()
	if not TargetTickerWanted() then targetTicker:Set(false) end
end)

-- Test mode's sample.
Alerts.OnSample(function(db, health, target)
	local buff = TargetBuffIcon(target)
	buff:Hide()
	if db.warnTargetBuff and db.showTargetHealth then
		SampleIcon(buff, target, SAMPLE_TEXTURES.targetBuff)
		buff:SetAlpha(1)
	end
end)

Alerts.OnUpdate(function()
	UpdateTargetBuffIcon()
	targetTicker:Set(TargetTickerWanted())
end)
