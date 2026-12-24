--[[--------------------------------------------------------------------------
	HUDini - Purge

	The target's buffs you can take off, as icons on top of its plate.
----------------------------------------------------------------------------]]

local ADDON, ns = ...

local Plain = ns.Plain
local IsSecret = ns.IsSecret
local Alerts = ns.Alerts
local AuraAt, CreateAlertIcon, Known, PlayAlertSound = Alerts.AuraAt, Alerts.CreateAlertIcon, ns.KnownSpell, ns.PlayClassAlertSound
local Readable, SAMPLE_TEXTURES = Alerts.Readable, Alerts.SAMPLE_TEXTURES

--------------------------------------------------------------------------------
-- 4. Purgeable buffs on the target
--------------------------------------------------------------------------------

-- As many as fit beside the target's buffs (PURGE in Bars/Layout.lua).
local MAX_PURGE_ICONS = 3

local purgeIcons = {}
-- An icon showed at the last look, and the target's GUID then (when plain).
local purgeShown, purgeTarget = false, nil

local SIZE, GAP = 22, 3 -- pixels

-- In a row on top of the target's plate, from its inner end: its buffs
-- start at the outer one.
local function PurgeIcon(index)
	local icon = purgeIcons[index]
	if not icon then
		icon = CreateAlertIcon(ns.RightDock(), ns.Theme.purge)
		icon:SetSize(SIZE, SIZE)
		icon:SetPoint("BOTTOMLEFT", ns.Bars.plates.target or ns.RightDock(), "TOPLEFT",
			7 + (index - 1) * (SIZE + GAP), 5)
		purgeIcons[index] = icon
	end
	return icon
end

-- Your purge spell and what it takes: any magic buff, (Spellsteal) only
-- stealable ones, or (Tranquilizing Shot, TICK-0217) only an Enrage. The
-- class file gives "Purge", { spell = ..., stealable = true } or
-- { spell = ..., enrage = true }. kind is "magic", "stealable" or "enrage".
local function PurgeRule()
	local purge = ns.ClassValue("purge")
	local spell, kind = purge, "magic"
	if type(purge) == "table" then
		spell = purge.spell
		kind = (purge.stealable and "stealable") or (purge.enrage and "enrage") or "magic"
	end
	return Known(spell), kind
end

-- Only the auras someone in your group can remove, "helpful enrages on
-- enemies" among them (AuraUtil.AuraFilters.RaidPlayerDispellable,
-- Blizzard_FrameXMLUtil/AuraUtil.lua, wow-ui-source forever). The game
-- picks them in its own code, so it picks them in a fight too, when the
-- aura itself is hidden.
local ENRAGE_FILTER = "HELPFUL|RAID_PLAYER_DISPELLABLE"

-- In a group: party1 is there in a party, raid1 in a raid. An answer the
-- game hides counts as there: the group rule is the quiet one.
local function Exists(unit)
	local there = UnitExists(unit)
	if IsSecret(there) then return true end
	return there == true
end

local function InGroup()
	return Exists("party1") or Exists("raid1")
end

-- An aura from ENRAGE_FILTER that you take with an enrage-only purge.
-- The game gives an Enrage no debuff type name; the empty name is how it
-- reads, "Enrage" in case a later client names it. Alone, the list should
-- hold only what you can remove, and your only removal is the Enrage: a
-- hidden aura counts blind, and a readable one unless it plainly names
-- another type (in case the game's list holds more than its comment says).
-- In a group it also holds what the others remove (a priest's magic buffs),
-- so only an aura that plainly names an Enrage counts.
local function Enrage(aura, alone)
	if not Readable(aura) then return alone end
	local kind = Plain(aura.dispelName)
	if kind == "" or kind == "Enrage" then return true end -- locale: skip the game's type name
	return alone and type(kind) ~= "string"
end

local function Purgeable(aura, kind)
	if not Readable(aura) then return false end
	if kind == "stealable" then return Plain(aura.isStealable) == true end
	return Plain(aura.dispelName) == "Magic"
end

local function UpdatePurgeable()
	local db  = HUDiniDB
	local shown = 0

	local hostile = UnitExists("target") and Plain(UnitCanAttack("player", "target"))
	if db.showPurgeable and db.showTargetHealth and hostile then
		local spellID, kind = PurgeRule()
		if spellID then
			local enrage = kind == "enrage"
			local alone = enrage and not InGroup()
			for i = 1, 40 do
				local ok, aura = AuraAt("target", i, enrage and ENRAGE_FILTER or "HELPFUL")
				if not ok or aura == nil then break end
				if enrage and Enrage(aura, alone) or not enrage and Purgeable(aura, kind) then
					shown = shown + 1
					local icon = PurgeIcon(shown)
					-- A hidden aura is never opened: your purge's icon instead.
					local texture = Readable(aura) and Plain(aura.icon)
						or enrage and Plain(C_Spell.GetSpellTexture(spellID))
					icon.tex:SetTexture(texture or 134400)
					icon:Show()
					if shown >= MAX_PURGE_ICONS then break end
				end
			end
		end
	end

	for i = shown + 1, #purgeIcons do
		purgeIcons[i]:Hide()
	end

	-- The sound (TICK-0234): once as the first icon comes up, and again for
	-- a new target with one. A target whose GUID the game hides counts as
	-- the same one.
	local guid = shown > 0 and Plain(UnitGUID("target")) or nil
	if shown > 0 and (not purgeShown or (guid ~= nil and purgeTarget ~= nil and guid ~= purgeTarget)) then
		PlayAlertSound("soundPurge")
	end
	purgeShown = shown > 0
	-- A hidden GUID keeps the last plain one: A, hidden, then C plays for C.
	if shown == 0 then purgeTarget = nil elseif guid ~= nil then purgeTarget = guid end
end

-- Test mode's sample.
Alerts.OnSample(function(db, health, target)
	for _, icon in ipairs(purgeIcons) do icon:Hide() end
	if db.showPurgeable and db.showTargetHealth then
		for i, texture in ipairs(SAMPLE_TEXTURES.purge) do
			PurgeIcon(i).tex:SetTexture(texture)
			purgeIcons[i]:Show()
		end
	end
end)

Alerts.OnUpdate(UpdatePurgeable)

-- locale: skip a debug report (/hud debug api), in English
Alerts.OnReport(function(out, Mark)
	out("  Purge spell known                     " .. Mark(PurgeRule()))
end)
-- locale: end
