--[[--------------------------------------------------------------------------
	HUDini - Alerts kit

	What every alert needs: which spells you know and can cast, a safe read of
	an aura, the icon frame, and the three lists an alert adds its parts to.

	An alert reads spells from the class file (Classes/) and never an aura or
	a cooldown the game keeps secret: an unreadable answer counts as "no
	alert".
----------------------------------------------------------------------------]]

local ADDON, ns = ...

local Plain = ns.Plain
local IsSecret = ns.IsSecret
local Alerts = ns.Alerts or {}
ns.Alerts = Alerts

--------------------------------------------------------------------------------
-- Helpers
--------------------------------------------------------------------------------

-- Plain. 12.0.1: "cooldown APIs now return isEnabled and maxCharges as
-- non-secrets, and a new non-secret isActive boolean which is set to true if
-- the UI should render a cooldown display."
-- true off cooldown, false on it, nil when the game does not say.
local function OffCooldown(id)
	if not id then return nil end
	local ok, info = pcall(C_Spell.GetSpellCooldown, id)
	if not ok or type(info) ~= "table" then return nil end
	local active = Plain(info.isActive)
	if active == nil then return nil end
	return active == false
end
Alerts.OffCooldown = OffCooldown

-- False only when the game plainly says you cannot cast it now: wrong
-- stance or form, no shield, no rage. An answer the game will not give
-- counts as usable, so the outline does what it did before it asked.
-- The game's plain answer: true, false, or nil when it gives none.
local function UsableAnswer(id)
	if not (C_Spell and C_Spell.IsSpellUsable) then return nil end
	local ok, usable = pcall(C_Spell.IsSpellUsable, id)
	if not ok then return nil end
	return Plain(usable)
end
Alerts.UsableAnswer = UsableAnswer

local function Usable(id)
	return UsableAnswer(id) ~= false
end
Alerts.Usable = Usable


-- An aura table whose fields we may read. A secret table, or a secret in
-- place of the table, is not.
local issecrettable = _G.issecrettable

local function Readable(aura)
	if aura == nil or IsSecret(aura) then return false end
	if issecrettable and issecrettable(aura) then return false end
	return true
end
Alerts.Readable = Readable

-- The aura in one slot. ok is false when the game refuses to answer.
local function AuraAt(unit, index, filter)
	if not (C_UnitAuras and C_UnitAuras.GetAuraDataByIndex) then return false, nil end
	local ok, aura = pcall(C_UnitAuras.GetAuraDataByIndex, unit, index, filter)
	if not ok then return false, nil end
	return true, aura
end
Alerts.AuraAt = AuraAt

-- How many of one item your bags hold, or nil when the game will not say.
-- C_Item.GetItemCount(id, includeBank, includeUses, includeReagentBank), as
-- Feed/Loot.lua asks it.
local function ItemCount(id)
	local get = C_Item and C_Item.GetItemCount
	if not get then return nil end
	local ok, n = pcall(get, id, false, false, true)
	n = ok and Plain(n) or nil
	return type(n) == "number" and n or nil
end
Alerts.ItemCount = ItemCount

-- Red edge: "this is missing, cast it". Keep-up, your buff, the target's.
local MISSING_COLOR = ns.Theme.missing
Alerts.MISSING_COLOR = MISSING_COLOR

-- An outline around a bar, hidden, with no color yet: f.edges are its four
-- sides. It sits just outside, so it shows on a bar of any color.
local OUTLINE = 2 -- pixels
function Alerts.CreateOutline(bar)
	local f = CreateFrame("Frame", nil, bar)
	f:SetPoint("TOPLEFT", -OUTLINE, OUTLINE)
	f:SetPoint("BOTTOMRIGHT", OUTLINE, -OUTLINE)
	f:SetFrameLevel(bar:GetFrameLevel() + 5)

	local function Edge(a, b, horizontal)
		local t = f:CreateTexture(nil, "OVERLAY")
		t:SetPoint(a)
		t:SetPoint(b)
		if horizontal then t:SetHeight(OUTLINE) else t:SetWidth(OUTLINE) end
		return t
	end
	f.edges = {
		Edge("TOPLEFT",    "TOPRIGHT",    true),
		Edge("BOTTOMLEFT", "BOTTOMRIGHT", true),
		Edge("TOPLEFT",    "BOTTOMLEFT",  false),
		Edge("TOPRIGHT",   "BOTTOMRIGHT", false),
	}
	f:Hide()
	return f
end

-- Test mode (TICK-0067): while true, the alert samples are up and the real
-- updates leave them alone: ns.UpdateAlerts, and each one called from
-- elsewhere (a ticker, Auras/, Bars/). ns.ShowAlertSamples sets it.
Alerts.samples = false

-- A square icon with a coloured edge, for the alerts that show a spell.
local function CreateAlertIcon(parent, edgeColor)
	local f = CreateFrame("Frame", nil, parent)
	f:SetFrameLevel(parent:GetFrameLevel() + 3)

	f.tex = f:CreateTexture(nil, "ARTWORK")
	f.tex:SetPoint("TOPLEFT", 1, -1)
	f.tex:SetPoint("BOTTOMRIGHT", -1, 1)
	f.tex:SetTexCoord(0.07, 0.93, 0.07, 0.93)
	f.edge = ns.SkinEdge(f, edgeColor, 1)

	f:Hide()
	return f
end
Alerts.CreateAlertIcon = CreateAlertIcon
local SAMPLE_TEXTURES = {
	keepUp     = "Interface\\Icons\\Ability_Warrior_BattleShout",
	shield     = "Interface\\Icons\\Spell_Shadow_DetectLesserInvisibility", -- Mana Shield
	tankBuff   = "Interface\\Icons\\Spell_Holy_SealOfFury",            -- Righteous Fury
	pet        = "Interface\\Icons\\Ability_Hunter_BeastSoothe",       -- Revive Pet
	ownBuff    = "Interface\\Icons\\Spell_Holy_MagicalSentry",      -- Arcane Intellect
	targetBuff = "Interface\\Icons\\Spell_Nature_Regeneration",     -- Mark of the Wild
	purge      = { "Interface\\Icons\\Spell_Holy_PowerWordShield", "Interface\\Icons\\Spell_Holy_Renew" },
}
Alerts.SAMPLE_TEXTURES = SAMPLE_TEXTURES

local function SampleIcon(icon, bar, texture)
	local h = bar:GetHeight()
	icon:SetSize(h, h)
	icon.tex:SetTexture(texture)
	icon:Show()
end
Alerts.SampleIcon = SampleIcon

--------------------------------------------------------------------------------
-- What each alert adds
--
-- Every alert file hands in the parts it has, in load order (HUDini.toc):
--
--     Alerts.OnUpdate(fn)  look again now: fn()
--     Alerts.OnSample(fn)  test mode, draw a fixed sample or hide:
--                          fn(db, health, target), the last two the docks at
--                          your plate and at the target's
--     Alerts.OnReport(fn)  lines for /hud debug api: fn(out, Mark)
--
-- Alerts/ runs them. A new alert is one new file and one .toc line.
--------------------------------------------------------------------------------

local function Hook(name)
	local list = {}
	Alerts[name] = list
	return function(fn) list[#list + 1] = fn end
end

Alerts.OnUpdate = Hook("updates") -- locale: skip a table key
Alerts.OnSample = Hook("samplers") -- locale: skip a table key
Alerts.OnReport = Hook("reports") -- locale: skip a table key
