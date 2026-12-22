--[[--------------------------------------------------------------------------
	HUDini - Pet
----------------------------------------------------------------------------]]

local ADDON, ns = ...

local Plain = ns.Plain
local IsSecret = ns.IsSecret
local InCombat = ns.InCombat
local Alerts = ns.Alerts
local CreateAlertIcon, FirstKnown, Known, MISSING_COLOR = Alerts.CreateAlertIcon, Alerts.FirstKnown, ns.KnownSpell, Alerts.MISSING_COLOR
local SAMPLE_TEXTURES, SampleIcon, SlotLeft = Alerts.SAMPLE_TEXTURES, Alerts.SampleIcon, Alerts.SlotLeft

--------------------------------------------------------------------------------
-- 2e. Your pet needs you (TICK-0192, D-047), left of the health bar
--
-- The class file's pet field (Spells/): the Hunter and the Warlock.
-- One icon with a red edge, the spell to cast, for the first of these:
--   revive: out of a fight, your pet is dead. A dead pet reads as dead
--     while its corpse is there (UnitIsDead("pet")). After the corpse goes,
--     no API tells a dead pet from a dismissed one, so a pet HUDini saw die
--     counts as dead until a live pet is out (this session only). In a
--     fight a dead pet shows nothing: Call Pet cannot call it.
--   feed: out of a fight, your Hunter pet is unhappy:
--     C_PetInfo.GetPetHappiness() is 1 (2 content, 3 happy).
--   call: no pet is out, in or out of a fight. The spell of the list you
--     cast last (saved per class as petLast), else the first you know.
-- Each one needs its spell known. No icon while you are dead, mounted or
-- on a taxi, or while a sacrifice buff is on you: Demonic Sacrifice kills
-- the demon for a buff, so no demon is then your choice. Your auras hide in
-- a fight, so a fight keeps the sacrifice answer from before it. A value
-- the game will not give shows no icon. Saved per class as petOn: false is
-- off, nothing saved is on. Not as pet: ns.ClassValue reads a saved key of
-- the class file's name as the player's override of it. It never wakes the
-- HUD.
--------------------------------------------------------------------------------

local petIcon
local petSawDead    = false -- the pet out died, and no live pet came out since
local petSacrificed = false -- a sacrifice buff on you, as read out of a fight

function ns.GetPetAlert()
	if not HUDiniDB then return false end
	return ns.ClassDB().petOn ~= false
end

-- True if it changed.
function ns.SetPetAlert(on)
	if not HUDiniDB then return false end
	local want = on and true or false
	if ns.GetPetAlert() == want then return false end
	ns.ClassDB().petOn = want
	ns.UpdateAlerts()
	return true
end

-- The class file's pet field, or nil.
local function PetData()
	local p = ns.ClassDefault("pet")
	return type(p) == "table" and p or nil
end
ns.PetAlertData = PetData

local function PetIcon(bar)
	if not petIcon then
		petIcon = CreateAlertIcon(bar, MISSING_COLOR)
		Alerts.AddLeftIcon("pet", petIcon)
	end
	return petIcon
end

-- True when the game plainly says no, or has no such API (no IsMounted: not
-- mounted). An error or a secret is not a no.
local function SaysNo(fn, ...)
	if not fn then return true end
	local ok, v = pcall(fn, ...)
	if not ok or IsSecret(v) then return false end
	return not v
end
Alerts.SaysNo = SaysNo

-- The plain answer of a unit API, or nil on an error or a secret.
local function Ask(fn, ...)
	if not fn then return nil end
	local ok, v = pcall(fn, ...)
	if not ok then return nil end
	return Plain(v)
end

-- Out of a fight: true when a buff of the list is on you, nil when the game
-- will not say. Your auras can be hidden out of a fight too (PvP, some
-- maps): then a buff is not found by name, and not found is "will not say",
-- as in Auras/Read.lua FindAura.
local function SacrificeOn(list)
	if type(list) ~= "table" then return false end
	local auras = C_UnitAuras
	if not (auras and auras.GetAuraDataBySpellName) then return nil end
	for _, name in ipairs(list) do
		local ok, aura = pcall(auras.GetAuraDataBySpellName, "player", name, "HELPFUL")
		if not ok or IsSecret(aura) then return nil end
		if aura ~= nil then return true end
	end
	if ns.AurasHidden() then return nil end
	return false
end

-- The call spell's ID: the one of the list you cast last, while you know
-- it, else the first you know. A single name: that spell.
local function CallSpell(call)
	if type(call) ~= "table" then return call ~= nil and Known(call) or nil end
	local last = HUDiniDB and ns.ClassDB().petLast
	if type(last) == "string" then
		for _, spell in ipairs(call) do
			if spell == last then
				local id = Known(spell)
				if id then return id end
			end
		end
	end
	return FirstKnown(call)
end

-- A spell you cast: when it is one of the call list, save it as the one
-- to show. Its name as the class file gives it. True if it was one.
local function RememberSummon(spellID)
	local data = PetData()
	local id = Plain(spellID)
	if not (HUDiniDB and data and type(data.call) == "table" and type(id) == "number") then
		return false
	end
	for _, spell in ipairs(data.call) do
		if ns.SpellID(spell) == id then
			ns.ClassDB().petLast = spell
			return true
		end
	end
	return false
end

-- What your pet needs now, and the spell's ID: "revive", "feed" or "call";
-- or nil. It keeps what it learns: the pet seen dead, and the sacrifice
-- buff out of a fight.
local function PetNeed()
	local db = HUDiniDB
	if not (db and db.showHealth) or not ns.GetPetAlert() then return nil end
	local data = PetData()
	if not data then return nil end
	local fight = InCombat()
	if not fight then
		local on = SacrificeOn(data.sacrifice)
		if on ~= nil then petSacrificed = on end
	end
	local out = Ask(UnitExists, "pet")
	if out == nil then return nil end
	local dead = false
	if out then
		dead = Ask(UnitIsDead, "pet")
		if dead == nil then return nil end
		petSawDead = dead and true or false
	end
	if not (SaysNo(UnitIsDeadOrGhost, "player") and SaysNo(_G.IsMounted)
		and SaysNo(_G.UnitOnTaxi, "player")) then
		return nil
	end
	if out and not dead then
		if fight or data.feed == nil or ns.PetHappiness() ~= 1 then return nil end
		local id = Known(data.feed)
		if id then return "feed", id end
		return nil
	end
	if (dead or petSawDead) and data.revive ~= nil then
		if fight then return nil end
		local id = Known(data.revive)
		if id then return "revive", id end
		return nil
	end
	-- The demon you gave up: no summon, whether or not it still reads as a
	-- dead pet.
	if petSacrificed then return nil end
	local id = CallSpell(data.call)
	if id then return "call", id end
	return nil
end

local function UpdatePetIcon()
	if Alerts.samples or not HUDiniDB then return end
	local bar = ns.LeftDock()
	PetIcon(bar)
	local need, id = PetNeed()
	if need then
		local h = bar:GetHeight()
		petIcon:SetSize(h, h)
		petIcon.tex:SetTexture(C_Spell.GetSpellTexture(id) or 134400)
	end
	petIcon.need = need -- read by the tests and /hud debug aura
	petIcon:SetShown((need and bar:IsShown()) and true or false)
	SlotLeft(bar)
end
ns.UpdatePetAlert = UpdatePetIcon

-- From the first PLAYER_ENTERING_WORLD on, as the ammo. UNIT_PET is a pet
-- coming or going; UNIT_HEALTH and UNIT_FLAGS on the pet its death;
-- UNIT_HAPPINESS and PET_UI_UPDATE its mood. A mount, a taxi and your own
-- death hide the icon. Only this icon looks again: UNIT_HEALTH comes often
-- in a fight. A cast looks again only when it is a call spell.
local petEvents = CreateFrame("Frame")
pcall(petEvents.RegisterEvent, petEvents, "PLAYER_ENTERING_WORLD")
petEvents:SetScript("OnEvent", function(self, event, _, _, spellID)
	if event == "PLAYER_ENTERING_WORLD" then
		pcall(self.RegisterUnitEvent, self, "UNIT_PET", "player")
		pcall(self.RegisterUnitEvent, self, "UNIT_HEALTH", "pet")
		pcall(self.RegisterUnitEvent, self, "UNIT_FLAGS", "pet")
		pcall(self.RegisterEvent, self, "UNIT_HAPPINESS")
		pcall(self.RegisterEvent, self, "PET_UI_UPDATE")
		pcall(self.RegisterEvent, self, "PLAYER_MOUNT_DISPLAY_CHANGED")
		pcall(self.RegisterEvent, self, "PLAYER_CONTROL_LOST")
		pcall(self.RegisterEvent, self, "PLAYER_CONTROL_GAINED")
		pcall(self.RegisterEvent, self, "PLAYER_DEAD")
		pcall(self.RegisterEvent, self, "PLAYER_ALIVE")
		pcall(self.RegisterEvent, self, "PLAYER_UNGHOST")
		pcall(self.RegisterUnitEvent, self, "UNIT_SPELLCAST_SUCCEEDED", "player")
	elseif not PetData() then
		return -- No pet line in your class file: no icon to update.
	elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
		if not RememberSummon(spellID) then return end
	end
	UpdatePetIcon()
end)

-- Test mode's sample.
Alerts.OnSample(function(db, health, target)
	-- Your pet (TICK-0192): for a class file with a pet field, the alert on.
	local pet = PetIcon(health)
	pet:Hide()
	if PetData() and ns.GetPetAlert() and db.showHealth then
		SampleIcon(pet, health, SAMPLE_TEXTURES.pet)
	end
end)

Alerts.OnUpdate(UpdatePetIcon)

-- locale: skip a debug report (/hud debug api), in English
Alerts.OnReport(function(out, Mark)
	local pet = PetData()
	if pet then
		local function Answer(fn, ...)
			if not fn then return "no such API" end
			local okPet, v = pcall(fn, ...)
			if not okPet or IsSecret(v) then return "cannot tell" end
			return tostring(v)
		end
		local petInfo = _G.C_PetInfo
		local get = (petInfo and petInfo.GetPetHappiness) or _G.GetPetHappiness
		out("  Pet alert on                          " .. Mark(ns.GetPetAlert())
			.. ", now " .. tostring(petIcon and petIcon:IsShown() and petIcon.need or "none"))
		out("    pet out " .. Answer(UnitExists, "pet") .. ", dead " .. Answer(UnitIsDead, "pet")
			.. ", seen dead " .. tostring(petSawDead) .. ", happiness " .. Answer(get)
			.. " (1 unhappy), sacrifice buff " .. tostring(petSacrificed))
		out("    revive " .. Mark(pet.revive and Known(pet.revive)) .. ", feed " .. Mark(pet.feed and Known(pet.feed))
			.. ", call " .. Mark(CallSpell(pet.call)) .. ", last call " .. tostring(ns.ClassDB().petLast or "none"))
	end
end)
-- locale: end
