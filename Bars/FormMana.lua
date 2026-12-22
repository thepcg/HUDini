--[[--------------------------------------------------------------------------
	HUDini - Mana in forms
----------------------------------------------------------------------------]]

local ADDON, ns = ...

local Bars = ns.Bars
local DisplayPower, Fill, GetBar = ns.DisplayPower, Bars.Fill, ns.GetBar

--------------------------------------------------------------------------------
-- Mana in forms (TICK-0107)
--
-- In Bear or Cat Form the power bar shows rage or energy, so a druid cannot
-- see if there is mana left to shift back and heal. A thin bar under the
-- power bar shows your mana while your power is another one of your class's
-- powers (the class file's list): today only the druid's rage and energy.
-- It rides on the power bar's switch too. Your mana is often secret in a
-- fight, so it goes straight to the bar, never read.
--------------------------------------------------------------------------------

ns.defaults.showDruidMana = true

local MANA = (Enum.PowerType and Enum.PowerType.Mana) or 0

-- Your class has mana and a form with another power (the class file's
-- powers list holds MANA and one more): today only the druid. A mage's list
-- is MANA alone, so its Options row stays gray.
local function HasFormMana()
	local tokens = ns.ClassValue("powers")
	if type(tokens) ~= "table" or #tokens < 2 then return false end
	for _, token in ipairs(tokens) do
		if token == "MANA" then return true end
	end
	return false
end

ns.HasFormMana = HasFormMana

-- The bar's row keeps its slot under the power bar whenever you want it,
-- the power bar is on and your class has a form with another power, in
-- caster form too. A shift then only shows or hides the bar, and never
-- moves the stack: the click buttons cannot follow a move in a fight
-- (Bars/Clicks.lua).
local function FormManaSlot()
	local db = HUDiniDB
	return (db.showDruidMana and db.showPower and HasFormMana()) and true or false
end
Bars.FormManaSlot = FormManaSlot

-- The bar shows in its slot while your power now is one of your class's
-- powers other than mana. A secret power type reads as mana
-- (DisplayPower), so it draws no bar.
local function ShowFormMana()
	if not FormManaSlot() then return false end
	local _, now = DisplayPower()
	if now == "MANA" then return false end
	for _, token in ipairs(ns.ClassValue("powers")) do
		if token == now then return true end
	end
	return false
end

ns.ShowFormMana = ShowFormMana

-- Thin: half a bar, at least 2 pixels.
local function FormManaHeight()
	return math.max(2, math.floor((HUDiniDB.barHeight or 10) / 2 + 0.5))
end
Bars.FormManaHeight = FormManaHeight

local function UpdateFormMana()
	if not ShowFormMana() then return end
	Fill(GetBar("druidmana"), UnitPower("player", MANA), UnitPowerMax("player", MANA))
end
Bars.UpdateFormMana = UpdateFormMana
