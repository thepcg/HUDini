--[[--------------------------------------------------------------------------
	HUDini - Dispel

	A debuff you can remove tints your power bar in the debuff's color, with
	an outline in the same color, and plays that type's sound.
----------------------------------------------------------------------------]]

local ADDON, ns = ...

local Plain = ns.Plain
local IsSecret = ns.IsSecret
local Alerts = ns.Alerts
local AlertSoundOn, AuraAt, Known, PlayAlertSound = ns.ClassAlertSoundOn, Alerts.AuraAt, ns.KnownSpell, ns.PlayClassAlertSound
local Readable, dispelSetting = Alerts.Readable, ns.DISPEL_SOUND

--------------------------------------------------------------------------------
-- 3. Dispel: tint the power bar with the debuff type's colour
--------------------------------------------------------------------------------

-- A dispellable debuff whose type the game hides, on a class that dispels
-- more than one type.
local DISPEL_UNKNOWN = { 0.85, 0.35, 0.85 }

local typeColors = {}

-- Blizzard's own debuff type colours: purple curse, green poison, brown
-- disease, blue magic. Cached, so each type is always the same table.
local function TypeColor(dispelType)
	if typeColors[dispelType] == nil then
		local c = DebuffTypeColor and DebuffTypeColor[dispelType]
		typeColors[dispelType] = c and { c.r, c.g, c.b } or false
	end
	return typeColors[dispelType] or DISPEL_UNKNOWN
end

-- The debuff types you can remove right now: { Curse = true }, their count,
-- and one of them.
local function KnownDispels()
	local dispel = ns.ClassValue("dispel")
	local known, count, one = {}, 0, nil
	if type(dispel) == "table" then
		for dispelType, spell in pairs(dispel) do
			if Known(spell) then
				known[dispelType] = true
				count = count + 1
				one = dispelType
			end
		end
	end
	return known, count, one
end


-- The type of a dispellable debuff the game will not name, on a class
-- that removes more than one type.
local UNKNOWN_TYPE = "?" -- locale: skip a key, never shown
-- The order an unknown type picks its sound in.
local DISPEL_ORDER = { "Magic", "Curse", "Poison", "Disease" } -- locale: skip the game's type names

-- The type the tint showed at the last look, or nil. dispelHeld: that
-- look could not see the debuff and kept the type before it.
local dispelShown, dispelHeld

-- The tint, the type it shows (UNKNOWN_TYPE when hidden), the types you
-- can remove, and true when the type is held; nil when none shows.
--
-- TICK-0269 (DK's play, 2026-12-06): the poison voice played, then the
-- bar went blue with the poison still on. Each UNIT_AURA looks again,
-- and in a fight a look can see the aura but not its type, or the game
-- refuses the read. Such a look cannot say the debuff is gone, so it
-- keeps the type the tint showed. Only a look that reads the list to its
-- end with nothing you can remove clears the tint.
local function DispelTint()
	local db = HUDiniDB
	if not (db.warnDispel and db.showPower) then return nil end

	local known, count, one = KnownDispels()
	if count == 0 then return nil end

	local hidden, refused = false, false
	for i = 1, 40 do
		local ok, aura = AuraAt("player", i, "HARMFUL|RAID")
		if not ok then
			refused = true
			break
		end
		if aura == nil then break end

		if Readable(aura) and not IsSecret(aura.dispelName) then
			local dispelType = Plain(aura.dispelName)
			if dispelType and known[dispelType] then
				return TypeColor(dispelType), dispelType, known
			end
		else
			-- There is one, but the game will not say what type.
			hidden = true
		end
	end

	-- A named type at the last look that you can still remove: kept.
	local held = known[dispelShown] and dispelShown or nil
	if hidden then
		if held then return TypeColor(held), held, known, true end
		if count == 1 then return TypeColor(one), one, known end
		return DISPEL_UNKNOWN, UNKNOWN_TYPE, known
	end
	-- A refused look keeps only a type you can still remove, or the
	-- unknown one (the RAID filter listed it as one you can remove).
	if refused then
		if held then return TypeColor(held), held, known, true end
		if dispelShown == UNKNOWN_TYPE then return DISPEL_UNKNOWN, UNKNOWN_TYPE, known, true end
	end
	return nil
end

-- The sound (TICK-0234): once as the tint comes up, and again when it
-- changes to another named type. A change between a named type and the
-- unknown one is the same debuff read another way (a fight hides its
-- type, or shows it again): no sound. An unknown type plays the first
-- type's sound that is on, in DISPEL_ORDER, of the types you can remove
-- (the RAID filter lists only those).
local function DispelSound(shown, known)
	local was = dispelShown
	dispelShown = shown
	if not shown or was == shown then return end
	if was and (was == UNKNOWN_TYPE or shown == UNKNOWN_TYPE) then return end
	if shown ~= UNKNOWN_TYPE then
		PlayAlertSound(dispelSetting[shown])
		return
	end
	for _, dispelType in ipairs(DISPEL_ORDER) do
		local setting = dispelSetting[dispelType]
		if known[dispelType] and AlertSoundOn(setting) then
			PlayAlertSound(setting)
			return
		end
	end
end

-- The outline is what you see when the tint is close to the bar's own
-- color: the game's blue for magic on a blue mana bar.
local tintOutline
local function DrawOutline(tint)
	if not tint then
		if tintOutline then tintOutline:Hide() end
		return
	end
	tintOutline = tintOutline or Alerts.CreateOutline(ns.GetBar("power"))
	for _, edge in ipairs(tintOutline.edges) do edge:SetColorTexture(tint[1], tint[2], tint[3]) end
	tintOutline:Show()
end

-- Sets ns.powerTint. Bars/ lays it over the power colour.
local function UpdateDispelTint()
	local tint, shown, known, held = DispelTint()
	ns.powerTint = tint
	DrawOutline(tint)
	dispelHeld = held == true
	DispelSound(shown, known)
end

-- What the tint shows now, for /hud debug aura.
local function DispelTintNow()
	if not dispelShown then return "none" end -- locale: skip debug report
	local name = dispelShown == UNKNOWN_TYPE and "type hidden" or dispelShown -- locale: skip debug report
	if dispelHeld then return name .. ", kept from the look before" end -- locale: skip debug report
	return name
end
Alerts.OnUpdate(UpdateDispelTint)

-- Test mode's sample.
Alerts.OnSample(function(db, health, target)
	ns.powerTint = (db.warnDispel and db.showPower) and TypeColor("Curse") or nil
	DrawOutline(ns.powerTint)
end)

-- locale: skip a debug report (/hud debug api), in English
Alerts.OnReport(function(out, Mark)
	local _, count = KnownDispels()
	local ok, first = AuraAt("player", 1, "HARMFUL|RAID")
	local dispelNow = not ok and "|cffff9933cannot tell|r"
		or (first == nil and "none")
		or (Readable(first) and tostring(Plain(first.dispelName) or "?"))
		or "|cffff9933yes, type hidden|r"
	out("  Dispel spells known                   " .. count)
	out("  Dispellable debuff on you now         " .. dispelNow)
	out("  Power bar dispel tint                 " .. DispelTintNow())
end)
-- locale: end

ns.On("POWER_TINT", function() return ns.powerTint end)
