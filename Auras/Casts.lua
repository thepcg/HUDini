--[[--------------------------------------------------------------------------
	HUDini - Casts

	A buff you cast counts as on while the game hides your auras.
----------------------------------------------------------------------------]]

local ADDON, ns = ...

local HUDini = ns.HUDini
local Plain = ns.Plain
local Auras = ns.Auras
local AuraNames, AuraNamesFor, AurasHidden, Drawn = ns.AuraNames, ns.AuraNamesFor, ns.AurasHidden, Auras.Drawn
local FightNames, KEEP_UP, KeepUpNames, NotInFightNames = Auras.FightNames, ns.KEEP_UP_KEY, Auras.KeepUpNames, Auras.NotInFightNames
local Recall, SHIELD, TANK_BUFF, TANK_WITH = Auras.Recall, ns.SHIELD_KEY, Auras.TANK_BUFF, Auras.TANK_WITH
local TANK_WITH_LASTS, TankBuff, lasts, seen = Auras.TANK_WITH_LASTS, Auras.TankBuff, Auras.lasts, Auras.seen
local viewerSaw = Auras.viewerSaw

-- A buff you cast is on, to the end its length gives (nil: no end known).
-- One still on that ends later, or never, stays: with two of the keep-up
-- list on, the later end counts (BuffState).
local function CastOn(source, ends)
	-- The viewer reads the new aura later: until it says "on" again, its
	-- "off" is the old aura's (viewerSaw).
	viewerSaw[source] = nil
	-- On again: the game sounds when it ends (SyncSounds).
	Auras.SoundOnAgain(source)
	local s = seen[source]
	if ends and Recall(source) and (s.ends == nil or s.ends > ends) then return end
	seen[source] = { on = true, ends = ends }
end
-- The icons that give the cast buff count its time from the cast, while
-- your auras are hidden (TICK-0135). The UNIT_AURA for it leaves a hidden
-- icon alone, before or after this. Readable auras need none of this: the
-- aura's own time goes on the icon (UpdateIconAuras).
local function TimeCast(cast, length, now, spellID)
	if not (length and HUDiniDB.showBuffTime and AurasHidden()) then return end
	for i = 1, #HUDini.spells do
		local f, e = HUDini.icons[i], HUDini.spells[i]
		-- The game draws the real time on this icon (TICK-0159).
		if f and e and f.buff and not Drawn(f, cast, spellID) then
			for _, name in ipairs(AuraNames(e)) do
				if name == cast then
					if pcall(f.buff.SetCooldown, f.buff, now, length) then
						f.castTime = true
						f.buff:Show()
					end
					break
				end
			end
		end
	end
end

-- A buff you cast counts as on, for the times the game hides your auras.
-- Cast on someone else in a fight, it fools HUDini until your auras read
-- again; out of combat the aura itself always wins. Its end comes from how
-- long the buff lasted when HUDini last read it; with none known it stays
-- on until your auras read again.
local function OnCast(spellID)
	spellID = Plain(spellID)
	local cast = spellID and Plain(C_Spell.GetSpellName(spellID))
	if not cast then return end
	local now, length = GetTime(), lasts[cast]
	local ends = length and now + length or nil
	TimeCast(cast, length, now, spellID)
	for source in pairs(ns.ClassDB().buffSpells or {}) do
		for _, name in ipairs(AuraNamesFor(source)) do
			if name == cast then CastOn(source, ends) break end
		end
	end
	-- A keep-up spell you cast counts as on. It is marked before the
	-- own-buff look below: that look also redraws the keep-up icon
	-- (TICK-0166), which must not flash on (and sound) for a buff just cast.
	local keptUp = false
	-- The icon of a buff not for a fight (TICK-0196): the fight buff cast last.
	local notIn = NotInFightNames()
	if #notIn > 0 then
		for _, name in ipairs(FightNames(notIn)) do
			if name == cast then Auras.lastFightBuff = cast end
		end
	end
	for _, name in ipairs(KeepUpNames(ns.ClassValue("keepUp"))) do
		if name == cast then
			CastOn(KEEP_UP, ends)
			keptUp = true
			break
		end
	end
	-- A shield you cast (TICK-0260), the same way.
	for _, name in ipairs(KeepUpNames(ns.ClassValue("shield"))) do
		if name == cast then
			CastOn(SHIELD, ends)
			keptUp = true
			break
		end
	end
	-- The tank buff and its with list (TICK-0208), the same way.
	local tankBuff, tankWith = TankBuff()
	if tankBuff then
		if cast == tankBuff then
			CastOn(TANK_BUFF, ends)
			keptUp = true
		end
		for _, name in ipairs(tankWith) do
			if name == cast then
				CastOn(TANK_WITH, ends or now + TANK_WITH_LASTS)
				keptUp = true
				break
			end
		end
	end
	ns.UpdateBuffMissing()
	-- Its UNIT_AURA may come before this event, so look at the keep-up icon
	-- again.
	if keptUp then ns.Fire("BUFFS_READ") end
end
Auras.OnCast = OnCast
