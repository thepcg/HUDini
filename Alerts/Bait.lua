--[[--------------------------------------------------------------------------
	HUDini - Bait
----------------------------------------------------------------------------]]

local ADDON, ns = ...

local Alerts = ns.Alerts
local CreateAlertIcon, SampleIcon, SlotLeft = Alerts.CreateAlertIcon, Alerts.SampleIcon, Alerts.SlotLeft

--------------------------------------------------------------------------------
-- 2b. No bait: a fishing pole with nothing on it, left of the health bar
--
-- Every class. HUD/Visibility.lua shows the HUD for it too, so it is seen while idle.
-- Bait wears off with no event to say so, so a slow ticker keeps it honest
-- while it can matter: the warning on and a fishing pole in your main hand.
--------------------------------------------------------------------------------

local BAIT_ICON = "Interface\\Icons\\INV_Misc_Orb_03"   -- Shiny Bauble

local baitIcon

local function BaitIcon(bar)
	if not baitIcon then
		baitIcon = CreateAlertIcon(bar, ns.Theme.missing)
		Alerts.AddLeftIcon("bait", baitIcon)
		baitIcon.tex:SetTexture(BAIT_ICON)
		baitIcon.label = baitIcon:CreateFontString(nil, "OVERLAY", "GameFontNormal")
		baitIcon.label:SetPoint("RIGHT", baitIcon, "LEFT", -4, 0)
		baitIcon.label:SetTextColor(unpack(ns.Theme.badText))
		baitIcon.label:SetText(ns.Text("alerts.noBait"))
	end
	return baitIcon
end

local function UpdateBaitIcon()
	if Alerts.samples then return end
	local db  = HUDiniDB
	if not db then return end
	local bar = ns.LeftDock()
	BaitIcon(bar)

	local want = db.warnNoBait and db.showHealth and ns.BaitMissing()
	if want then
		local h = bar:GetHeight()
		baitIcon:SetSize(h, h)
	end
	baitIcon:SetShown((want and bar:IsShown()) and true or false)
	SlotLeft(bar)
end

local baitTicker = ns.Ticker(0.5, UpdateBaitIcon)

local function BaitWanted()
	local db = HUDiniDB
	return (db and db.warnNoBait and db.showHealth
		and ns.HoldsFishingPole()) and true or false
end

-- Test mode's sample.
Alerts.OnSample(function(db, health, target)
	local bait = BaitIcon(health)
	bait:Hide()
	if db.warnNoBait and db.showHealth then SampleIcon(bait, health, BAIT_ICON) end
end)

Alerts.OnUpdate(function()
	UpdateBaitIcon()
	baitTicker:Set(BaitWanted())
end)
