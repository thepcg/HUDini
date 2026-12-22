--[[--------------------------------------------------------------------------
	HUDini - Ammo
----------------------------------------------------------------------------]]

local ADDON, ns = ...

local Plain = ns.Plain
local IsSecret = ns.IsSecret
local InCombat = ns.InCombat
local Alerts = ns.Alerts
local CreateAlertIcon, ItemCount, MISSING_COLOR, SlotLeft = Alerts.CreateAlertIcon, Alerts.ItemCount, Alerts.MISSING_COLOR, Alerts.SlotLeft

--------------------------------------------------------------------------------
-- 2d. Ammo: low or none, left of the health bar (TICK-0193, D-047)
--
-- With a bow, gun or crossbow: "Low ammo" with the ammo's icon and count
-- while you carry under LOW_AMMO, out of a fight only; "No ammo" with a red
-- edge at 0 or with no ammo in the ammo slot, in and out of a fight. On
-- for Hunters; any class may turn it on (a Warrior or Rogue pulls with
-- Shoot). "Low ammo" is for a Hunter only: another class carries less than
-- LOW_AMMO, so it would always be on; it gets "No ammo" only (TICK-0236).
-- Either one wakes the hidden HUD for AMMO_WAKE_TIME (HUD/Visibility.lua,
-- ns.AmmoWake), not until you buy ammo: a low-level Hunter is always low.
-- The choice is per class: HUDiniDB.classes[token].warnAmmo, nil for the
-- class's start.
-- On this client the ammo slot (0) holds the equipped ammo, and its count
-- is all of that ammo you carry. A count the game will not give (an error,
-- a secret value in a fight) shows nothing: no false alarm.
-- Bags: BAG_UPDATE_DELAYED; the ammo slot: UNIT_INVENTORY_CHANGED; the
-- ranged slot, the fight's start and end: ns.UpdateAlerts.
--------------------------------------------------------------------------------

local LOW_AMMO   = 200                       -- veto open: the number
local AMMO_SLOT  = _G.INVSLOT_AMMO or 0
local AMMO_ICON  = 132382                    -- an arrow, for "No ammo"
local LOW_COLOR = ns.Theme.low
-- Bow 2, gun 3, crossbow 18 (Enum.ItemWeaponSubclass). Thrown and wands
-- use no ammo.
local AMMO_WEAPONS = { [2] = true, [3] = true, [18] = true }
local RANGED_SLOTS = { _G.INVSLOT_RANGED or 18, _G.INVSLOT_MAINHAND or 16 }

-- On for your class: your saved choice, else on for a Hunter only.
function ns.GetAmmoWarn()
	if not HUDiniDB then return false end
	local saved = ns.ClassDB().warnAmmo
	if saved ~= nil then return saved == true end
	return ns.ClassToken() == "HUNTER"
end


-- Turn the ammo alert on or off for your class. True if it changed. The
-- icon looks again at once.
function ns.SetAmmoWarn(on)
	if not HUDiniDB then return false end
	on = on and true or false
	if ns.GetAmmoWarn() == on then return false end
	ns.ClassDB().warnAmmo = on
	ns.UpdateAmmo()
	return true
end

-- True with a bow, gun or crossbow in the ranged slot (or the main hand).
local function UsesAmmo()
	local info = C_Item and C_Item.GetItemInfoInstant or GetItemInfoInstant
	if not info then return false end
	for _, slot in ipairs(RANGED_SLOTS) do
		local ok, id = pcall(GetInventoryItemID, "player", slot)
		id = ok and Plain(id) or nil
		if type(id) == "number" then
			local okInfo, _, _, _, _, _, classID, subID = pcall(info, id)
			if okInfo and Plain(classID) == Enum.ItemClass.Weapon and AMMO_WEAPONS[Plain(subID)] then
				return true
			end
		end
	end
	return false
end

-- How much ammo you carry and its item ID: 0 with an empty ammo slot; nil
-- when the game will not say. The slot's count, or the bags' count of
-- that item if it is more. A 0 from one source while the other will not
-- say is no answer: no false "No ammo".
local function AmmoCount()
	local okID, id = pcall(GetInventoryItemID, "player", AMMO_SLOT)
	if not okID or IsSecret(id) then return nil end
	if id == nil then return 0 end
	local okN, n = pcall(_G.GetInventoryItemCount, "player", AMMO_SLOT)
	n = okN and Plain(n) or nil
	if type(n) ~= "number" then n = nil end
	local bags = ItemCount(id)
	if n == nil and bags == nil then return nil end
	if (n == nil or bags == nil) and (n or bags) == 0 then return nil end
	return math.max(n or 0, bags or 0), id
end

-- "no", "low" (out of a fight only) or nil; then the count and the ammo's ID.
local function AmmoState()
	local db = HUDiniDB
	if not (db and db.showHealth and ns.GetAmmoWarn() and UsesAmmo()) then return nil end
	local n, id = AmmoCount()
	if n == nil then return nil end
	if n <= 0 then return "no", 0 end
	if n < LOW_AMMO and not InCombat() and ns.ClassToken() == "HUNTER" then return "low", n, id end
	return nil
end
ns.AmmoState = AmmoState

-- The wake (TICK-0236): AMMO_WAKE_TIME seconds from the moment the state
-- starts or changes, and from each fight's start and end (UpdateAlerts
-- looks again then). So an idle HUD still hides while you are low, and a
-- slot read that is wrong costs a short wake, not the hide. Never while
-- you are dead or a ghost.
local AMMO_WAKE_TIME = 10                    -- veto open: the seconds
local ammoKey, ammoSince

function ns.AmmoWake()
	if not ammoSince or GetTime() - ammoSince >= AMMO_WAKE_TIME then return false end
	if Plain(UnitIsDeadOrGhost("player")) ~= false then return false end
	return AmmoState() ~= nil
end

local ammoIcon

local function AmmoIcon(bar)
	if not ammoIcon then
		ammoIcon = CreateAlertIcon(bar, MISSING_COLOR)
		Alerts.AddLeftIcon("ammo", ammoIcon)
		ammoIcon.count = ammoIcon:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
		ammoIcon.count:SetPoint("BOTTOMRIGHT", -1, 2)
		ammoIcon.count:SetJustifyH("RIGHT")
		ammoIcon.label = ammoIcon:CreateFontString(nil, "OVERLAY", "GameFontNormal")
		ammoIcon.label:SetPoint("RIGHT", ammoIcon, "LEFT", -4, 0)
	end
	return ammoIcon
end

-- One look: low (amber edge, the ammo's icon, its count) or none (red).
local function PaintAmmo(icon, bar, low, n, id)
	local h = bar:GetHeight()
	icon:SetSize(h, h)
	icon.edge:SetVertexColor(unpack(low and LOW_COLOR or MISSING_COLOR))
	local tex
	if low and id then
		local ok, got = pcall(_G.GetInventoryItemTexture, "player", AMMO_SLOT)
		tex = ok and Plain(got) or nil
	end
	icon.tex:SetTexture(tex or AMMO_ICON)
	icon.count:SetText(low and tostring(n) or "")
	icon.label:SetText(ns.Text(low and "alerts.lowAmmo" or "alerts.noAmmo"))
	icon.label:SetTextColor(unpack(low and ns.Theme.lowText or ns.Theme.badText))
end

local function UpdateAmmoIcon()
	if Alerts.samples or not HUDiniDB then return end
	local bar = ns.LeftDock()
	AmmoIcon(bar)
	local state, n, id = AmmoState()
	if state then PaintAmmo(ammoIcon, bar, state == "low", n, id) end
	local key = state and (state .. (InCombat() and "+" or "")) or nil
	if key ~= ammoKey then
		ammoKey = key
		if key then ammoSince = GetTime() end
	end
	ammoIcon:SetShown((state and bar:IsShown()) and true or false)
	SlotLeft(bar)
end
ns.UpdateAmmo = UpdateAmmoIcon

-- Bags and the ammo slot are heard from the first PLAYER_ENTERING_WORLD on,
-- as for the missing item: not on the login screen.
local ammoEvents = CreateFrame("Frame")
pcall(ammoEvents.RegisterEvent, ammoEvents, "PLAYER_ENTERING_WORLD")
ammoEvents:SetScript("OnEvent", function(self, event)
	if event == "PLAYER_ENTERING_WORLD" then
		pcall(self.RegisterEvent, self, "BAG_UPDATE_DELAYED")
		pcall(self.RegisterUnitEvent, self, "UNIT_INVENTORY_CHANGED", "player")
	end
	UpdateAmmoIcon()
end)

-- Test mode's sample.
Alerts.OnSample(function(db, health, target)
	-- Low ammo, as it looks with 150 arrows (TICK-0193); for a class other
	-- than Hunter, No ammo, the only one it gets (TICK-0236).
	local ammo = AmmoIcon(health)
	ammo:Hide()
	if ns.GetAmmoWarn() and db.showHealth then
		-- true: the ammo you hold gives the icon, as in play; none, the arrow.
		local low = ns.ClassToken() == "HUNTER"
		PaintAmmo(ammo, health, low, low and 150 or 0, low)
		ammo:Show()
	end
end)

Alerts.OnUpdate(UpdateAmmoIcon)

-- locale: skip a debug report (/hud debug api), in English
Alerts.OnReport(function(out, Mark)
	-- Ammo (TICK-0193): what the ammo slot says, so a test proves slot 0.
	-- "empty" is the game's plain nil; "cannot tell" an error or a secret.
	local function SlotAnswer(answered, v)
		if not answered or IsSecret(v) then return "cannot tell" end
		if v == nil then return "empty" end
		return tostring(v)
	end
	local okAmmo, ammoID = pcall(GetInventoryItemID, "player", AMMO_SLOT)
	local okCount, ammoN = pcall(_G.GetInventoryItemCount, "player", AMMO_SLOT)
	out("  Ammo alert on                         " .. Mark(ns.GetAmmoWarn()) .. ", bow, gun or crossbow " .. Mark(UsesAmmo()))
	out("  Ammo slot                             item " .. SlotAnswer(okAmmo, ammoID)
		.. ", count " .. SlotAnswer(okCount, ammoN)
		.. ", alert now " .. tostring(AmmoState() or "none"))
end)
-- locale: end

-- Low ammo or no ammo (TICK-0236): show for a few seconds when it starts and
-- at a fight's start and end, so its alert is seen. The HUD poll finds the
-- end of those seconds.
ns.On("WHY_SHOW", function() return ns.AmmoWake() and ns.Text("why.ammo") end)
