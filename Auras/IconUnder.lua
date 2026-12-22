--[[--------------------------------------------------------------------------
	HUDini - Icon under-layer
----------------------------------------------------------------------------]]

local ADDON, ns = ...

local Plain = ns.Plain
local Auras = ns.Auras
local AuraNames, AurasHidden, CountsNow, CoverPicture = ns.AuraNames, ns.AurasHidden, Auras.CountsNow, Auras.CoverPicture
local FormQuiet, InFight, KnownIDs, NoPetFor = ns.FormQuiet, Auras.InFight, Auras.KnownIDs, Auras.NoPetFor
local Try, WantedIDs = Auras.Try, Auras.WantedIDs

--------------------------------------------------------------------------------
-- The red layer under the slot's button (TICK-0168)
--------------------------------------------------------------------------------

-- True when the slot matches a read ID for each of the icon's buff names.
local function Covers(s, e)
	local known = KnownIDs()
	for _, name in ipairs(AuraNames(e)) do
		local any = false
		for id in pairs(known[name] or {}) do
			if s.set[id] then any = true break end
		end
		if not any then return false end
	end
	return true
end

-- Show the red layer while the container is on (your auras hidden, the
-- icon and the body shown), the red icon is on in the options, the icon's
-- spell is a learned buff that counts as missing now (a short one only in
-- a fight: CountsNow), and the slot matches a read ID for each of its buff
-- names (Covers): else the button could stay hidden with the buff on. The
-- button's cover must have the icon's picture now (CoverPicture): else the
-- red edge would show through the button with the buff on. And the cover
-- must be on (CoverOn).
local function Under(f, e)
	local s = f.auraBox
	local u = s and s.under
	if not u then return end
	local db = HUDiniDB
	local want = s.on and s.want and s.underPlaced and s.covered and s.coverOn
		and db and db.warnOwnBuff and db.showHealth
		and e and e.spellID and not e.itemID and true or false
	if want then
		local okTex, tex = Try(f.icon, "GetTexture")
		tex = okTex and Plain(tex) or nil
		want = tex ~= nil and tex == s.coverTex
	end
	if want then
		local source = Plain(C_Spell.GetSpellName(e.spellID))
		local length = type(source) == "string" and (ns.ClassDB().buffSpells or {})[source]
		want = length and CountsNow(length, InFight()) and Covers(s, e)
			and not NoPetFor(source) and true or false
	end
	-- TICK-0197: no buff is missing in a formQuiet form.
	if want and FormQuiet() then want = false end
	u:SetShown(want)
end

-- True when a fight could put this icon's red edge up: the red icon is on
-- in the options, the spell is a learned buff, and the slot it gets in a
-- fight matches a read ID for each buff name.
local function CouldWarn(s, e)
	local db = HUDiniDB
	if not (db and db.warnOwnBuff and db.showHealth and e and e.spellID and not e.itemID) then
		return false
	end
	local source = Plain(C_Spell.GetSpellName(e.spellID))
	if type(source) ~= "string" or not (ns.ClassDB().buffSpells or {})[source] then return false end
	return Covers({ set = WantedIDs(s, e) or {} }, e)
end

-- The cover shows only on an icon whose red edge a fight could put up:
-- on every other icon the game's button stays as it was, with no edge over
-- the icon's cooldown, glow and tint. Set out of a fight, with your auras
-- shown, as the picture is (CoverPicture); s.coverOn keeps what is set.
local function CoverOn(f, e)
	local s = f.auraBox
	if not (s and s.cover) or InCombatLockdown() or AurasHidden() then return end
	CoverPicture(f)
	local on = s.covered and CouldWarn(s, e) or false
	if on == s.coverOn then return end
	local ok = pcall(function()
		for _, t in ipairs(s.cover) do t:SetAlpha(on and 1 or 0) end
	end)
	-- A failed switch leaves the strips unknown: the red edge stays down,
	-- and the next check writes the picture and the alpha again (nil is
	-- neither on nor off).
	if ok then s.coverOn = on else s.coverOn, s.covered = nil, false end
end

Auras.UpdateUnder = function(f, e)
	pcall(CoverOn, f, e)
	if not pcall(Under, f, e) and f.auraBox and f.auraBox.under then
		pcall(f.auraBox.under.Hide, f.auraBox.under)
	end
end
