--[[--------------------------------------------------------------------------
	HUDini - Bar updates

	Which bars show, and what the health and power bars show now.
----------------------------------------------------------------------------]]

local ADDON, ns = ...

local Text = ns.Text
local Plain = ns.Plain
local IsSecret = ns.IsSecret
local bars = ns.HUDini.bars
local Bars = ns.Bars
local Color, DisplayPower, Fill, GetBar = ns.BarColor, ns.DisplayPower, Bars.Fill, ns.GetBar
local PlaceHeader, PlayerCastWanted, PowerColorFor, Predict = Bars.PlaceHeader, Bars.PlayerCastWanted, ns.PowerColorFor, ns.PredictHealth
local RefreshCast, SetCastShown, SetNumbers, ShowFormMana = Bars.RefreshCast, Bars.SetCastShown, Bars.SetNumbers, ns.ShowFormMana
local ShowResource, TargetPowerWanted, TargetReactionColor, UpdateFormMana = Bars.ShowResource, Bars.TargetPowerWanted, Bars.TargetReactionColor, Bars.UpdateFormMana
local UpdatePowerNumbers, UpdateTargetPowerNumbers, casts = Bars.UpdatePowerNumbers, Bars.UpdateTargetPowerNumbers, ns.casts

--------------------------------------------------------------------------------
-- Visibility
--
-- The player bars sit in HUDini.body, so they come and go with the icons.
-- The target bars hang off the anchor and follow one rule only: do you have a
-- target. Hostile or friendly, in combat or not. Your cast bar hangs off the
-- anchor too and shows while you cast (RefreshCast, TICK-0283).
--------------------------------------------------------------------------------

function ns.UpdateBarVisibility()
	local db = HUDiniDB
	if not db then return end

	GetBar("health"):SetShown(db.showHealth)
	ns.LeftDock():SetShown(db.showHealth)
	local plates = Bars.plates
	if plates.player then plates.player:SetShown(plates.player.used) end
	GetBar("power"):SetShown(db.showPower)
	GetBar("druidmana"):SetShown(ShowFormMana())
	GetBar("resource"):SetShown(ShowResource())
	GetBar("xp"):SetShown(ns.ShowXP() or false)

	local hasTarget = UnitExists("target")
	GetBar("targethealth"):SetShown(db.showTargetHealth and hasTarget)
	GetBar("targetpower"):SetShown(TargetPowerWanted() and hasTarget)
	ns.RightDock():SetShown(db.showTargetHealth and hasTarget)
	if plates.target then plates.target:SetShown(plates.target.used and hasTarget) end

	if not (db.showTargetCast and hasTarget) then
		casts.targetcast.holder:Hide()
	end

	-- The click buttons follow the bars (Bars/Clicks.lua).
	ns.SyncClicks()
end

--------------------------------------------------------------------------------
-- Dead, Ghost and Offline (TICK-0106)
--
-- A dead unit's bar is empty, and an empty bar shows no color at all. So a
-- unit in one of these states gets a full gray bar with the word on it.
-- Each answer can be secret: only a plain true counts, so a secret, a throw
-- or a missing API draws the normal bar. Offline is asked only of a player;
-- an NPC is never offline. Ghost comes before Dead, since a ghost is also
-- "dead or ghost".
--------------------------------------------------------------------------------

local GRAY = { 0.5, 0.5, 0.5 }

-- A plain answer from the game, or nil: a secret, a throw or a missing API.
-- The target marks below use it too.
local function Ask(fn, ...)
	if type(fn) ~= "function" then return nil end
	local ok, v = pcall(fn, ...)
	if not ok then return nil end
	return Plain(v)
end
Bars.Ask = Ask

-- "offline", "ghost", "dead", or nil for a living unit, a unit with the
-- switch off, or any answer the game keeps secret.
function ns.UnitState(unit)
	local db = HUDiniDB
	if not (db and db.showDeadState) then return nil end
	if Ask(UnitIsPlayer, unit) == true and Ask(UnitIsConnected, unit) == false then
		return "offline"
	end
	if Ask(_G.UnitIsGhost, unit) == true then return "ghost" end
	if Ask(UnitIsDeadOrGhost, unit) == true then return "dead" end
	return nil
end

-- Fill the bar for a unit: full and gray with the word for a state, else
-- the passthrough fill in the bar's own color.
local function FillUnit(bar, unit, color)
	local state = ns.UnitState(unit)
	if state then
		bar:SetMinMaxValues(0, 1)
		bar:SetValue(1)
		color = GRAY
	else
		Fill(bar, UnitHealth(unit), UnitHealthMax(unit))
	end
	bar.state:SetText(state and Text("bars.state." .. state) or "")
	-- The word takes the number's place (TICK-0102).
	SetNumbers(bar.numbers, unit, nil, state == nil)
	local was = bar.stateShown
	bar.stateShown = state ~= nil
	if bar.shownColor ~= color then ns.PaintBar(bar, color) end
	if was ~= bar.stateShown then PlaceHeader(bar) end
	-- Shields and incoming heals follow the fill (TICK-0120).
	Predict(bar, unit)
end

--------------------------------------------------------------------------------
-- Updates
--------------------------------------------------------------------------------

-- No alert scan here: this runs on every health and power tick. The alerts
-- follow their own events (Alerts/), and the power bar picks up their
-- dispel tint (ns.powerTint) at the next fill.
function ns.UpdateBars()
	local db = HUDiniDB

	if db.showHealth then
		FillUnit(GetBar("health"), "player", Color("health"))
	end

	if db.showPower then
		local bar   = GetBar("power")
		local ptype = DisplayPower()
		Fill(bar, UnitPower("player", ptype), UnitPowerMax("player", ptype))
		UpdatePowerNumbers()

		-- The power's own colour, unless an alert tints it (a curse, Alerts/).
		local color = ns.Ask("POWER_TINT") or ns.PowerColor()
		if bar.shownColor ~= color then ns.PaintBar(bar, color) end

		UpdateFormMana()
	end

	if db.showTargetHealth and UnitExists("target") then
		-- The colour is stored on the bar as well, so a texture swap keeps it.
		FillUnit(GetBar("targethealth"), "target", TargetReactionColor())

		ns.UpdateTargetPower()
	elseif bars.targethealth then
		-- No target: drop the word and the numbers, so a sample (test mode)
		-- never shows them.
		local bar = bars.targethealth
		bar.numbers:SetText("")
		if bars.targetpower then
			bars.targetpower.powerShown = false
			bars.targetpower.numbers:SetText("")
		end
		if bar.stateShown then
			bar.state:SetText("")
			bar.stateShown = false
			PlaceHeader(bar)
		end
	end

	ns.UpdateResource()
end

--------------------------------------------------------------------------------
-- Target power
--
-- Its own bar under the target's health bar since TICK-0126, as tall as
-- your power bar. Whether the target has a power at all is often hidden,
-- so it is never asked: the fill takes the numbers by passthrough, and a
-- maximum of 0 draws no fill. A plain 0 empties the bar outright. The bar
-- stays, as yours does at 0 rage, so the target's cast keeps its place.
--------------------------------------------------------------------------------

function ns.UpdateTargetPower()
	local bar = GetBar("targetpower")

	local ptype, token = UnitPowerType("target")
	ptype, token = Plain(ptype) or 0, Plain(token) or "MANA"
	bar.ptype = ptype

	if not (TargetPowerWanted() and UnitExists("target")) then
		bar.powerShown = false
		bar:Hide()
		UpdateTargetPowerNumbers()
		return
	end

	local most = UnitPowerMax("target", ptype)
	if not IsSecret(most) and (most or 0) <= 0 then
		bar:SetMinMaxValues(0, 1)
		bar:SetValue(0)
		bar.powerShown = false
	else
		Fill(bar, UnitPower("target", ptype), most)
		bar.powerShown = true
	end
	-- No number while the target casts, or while its health bar shows a
	-- word (Dead, Ghost, Offline: TICK-0102).
	UpdateTargetPowerNumbers()

	local color = PowerColorFor(token)
	if bar.shownColor ~= color then ns.PaintBar(bar, color) end
	bar:Show()
end

function ns.UpdateCastBars()
	local db = HUDiniDB

	if PlayerCastWanted() then
		RefreshCast(casts.playercast)
	else
		SetCastShown(casts.playercast, false)
	end

	if db.showTargetCast and UnitExists("target") then
		RefreshCast(casts.targetcast)
	else
		SetCastShown(casts.targetcast, false)
	end
end

function ns.RefreshBars()
	ns.ApplyTexture()
	ns.ApplyFont()
	ns.UpdateBarVisibility()
	ns.UpdateBars()
	ns.OnPlayerHealth()
	ns.UpdatePlayerMarks()
	ns.UpdateTargetText()
	ns.UpdateCastBars()
end

ns.On("PAINT", function() ns.RefreshBars() end)
ns.On("RESET", function() ns.RefreshBars() end)
ns.On("COLOR", function() ns.RefreshBars() end)
ns.On("LOOKS", function() ns.ApplyTexture() end)
ns.On("SHOWN", function() ns.UpdateBarVisibility() end)
ns.On("TICK", function()
	ns.UpdateBars()
	ns.UpdateCastBars()
end)

-- A target bar or your cast bar stays up while the grid is hidden
-- (TICK-0283: your cast bar shows for every cast).
ns.On("DRAWN", function()
	local mine = ns.casts.playercast
	if mine and mine.holder:IsShown() then return true end
	local db = HUDiniDB
	return db and (db.showTargetHealth or db.showTargetCast) and UnitExists("target") and true or false
end)
