-- The dispel tint (TICK-0269): while a debuff you can remove is on you,
-- the power bar takes its type's colour. DK's play, 2026-12-06: a Shaman
-- heard HUDini's poison voice, so a look had named the poison, yet the bar
-- was blue with the poison still on. Every UNIT_AURA looks again, and in a
-- fight a look may see the aura but not its type, or the game may refuse
-- the read. Such a look must keep the type the tint showed; only a look
-- that reads the list to its end with nothing you can remove clears it.
-- What the bar looks like needs DK's play.

local IDS = { ["Cure Poison"] = 526, ["Cure Disease"] = 2870 }

-- A Shaman who knows both cures. w.raid: the debuffs the HARMFUL|RAID
-- filter lists, in slot order. w.refuse: the game refuses every aura read.
-- w.secret[v]: the game hides the value v. w.played: the sounds played.
local function World(profile)
	local w = H.world()
	local env = w.env
	w.class, w.className = "SHAMAN", "Shaman"
	w.raid, w.secret, w.played = {}, {}, {}
	env.issecretvalue = function(v) return v ~= nil and w.secret[v] == true end
	env.C_Spell.GetSpellInfo = function(name)
		if IDS[name] then return { spellID = IDS[name] } end
	end
	env.C_Spell.GetSpellName = function(id)
		for name, n in pairs(IDS) do
			if n == id then return name end
		end
	end
	env.C_Spell.GetSpellCooldown = function() return { isActive = false } end
	env.IsPlayerSpell = function(id)
		for _, n in pairs(IDS) do
			if n == id then return true end
		end
		return false
	end
	env.DebuffTypeColor = {
		Poison = { r = 0, g = 0.6, b = 0 }, Disease = { r = 0.6, g = 0.4, b = 0 },
		Curse = { r = 0.6, g = 0, b = 1 }, Magic = { r = 0.2, g = 0.6, b = 1 },
	}
	local ns = w:loadAddon()
	env.C_UnitAuras.GetAuraDataByIndex = function(unit, i, filter)
		if w.refuse then error("the game refuses") end
		if unit == "player" and filter == "HARMFUL|RAID" then return w.raid[i] end
	end
	ns.RegisterClass("SHAMAN", profile or { dispel = { Poison = "Cure Poison", Disease = "Cure Disease" } })
	local db = env.HUDiniDB
	db.warnDispel, db.showPower = true, true
	ns.SetClassAlertSound("soundPoison", "voicePoison")
	ns.SetClassAlertSound("soundDisease", "voiceWarning")
	ns.PlaySoundChoice = function(saved, default)
		local c = ns.SoundChoice(saved, default)
		w.played[#w.played + 1] = c and c.key or "?"
		return c and c.key
	end
	return w, ns
end

local function Debuff(dispelName) return { dispelName = dispelName, auraInstanceID = 1 } end

-- One UNIT_AURA, then one fill of the bars: the colour the power bar
-- shows, as "r,g,b", and the sounds played, joined.
local function Look(w, ns)
	w:fire("UNIT_AURA", "player")
	ns.UpdateBars()
	local c = ns.GetBar("power").shownColor
	local heard = table.concat(w.played, ",")
	w.played = {}
	return c and ("%g,%g,%g"):format(c[1], c[2], c[3]), heard
end

local GREEN, BROWN, PINK = "0,0.6,0", "0.6,0.4,0", "0.85,0.35,0.85"

H.test("DK's play: the poison voice plays, then the bar stays green until the poison goes", function()
	local w, ns = World()
	local blue = Look(w, ns)
	H.ok(blue ~= GREEN, "no debuff: the bar's own colour")

	local poison = Debuff("Poison")
	w.raid[1] = poison
	local color, heard = Look(w, ns)
	H.eq(heard, "voicePoison", "the poison voice")
	H.eq(color, GREEN, "with it, the poison colour")

	-- In the fight the aura reads, but its type is hidden.
	w.secret[poison.dispelName] = true
	color, heard = Look(w, ns)
	H.eq(color, GREEN, "its type hidden: still the poison colour")
	H.eq(heard, "", "the same debuff: no new voice")

	-- The game refuses the read.
	w.refuse = true
	color = Look(w, ns)
	H.eq(color, GREEN, "the read refused: still the poison colour")

	-- The whole aura hidden.
	w.refuse = nil
	w.secret[poison] = true
	color, heard = Look(w, ns)
	H.eq(color, GREEN, "the aura hidden: still the poison colour, not the unknown one")
	H.eq(heard, "", "no new voice")

	w.raid[1] = nil
	color = Look(w, ns)
	H.eq(color, blue, "cured: the bar's own colour again")
end)

H.test("a type hidden from the start: the unknown colour, as before", function()
	local w, ns = World()
	local aura = Debuff("Poison")
	w.secret[aura.dispelName] = true
	w.raid[1] = aura
	local color, heard = Look(w, ns)
	H.eq(color, PINK, "a readable aura, its type hidden: the unknown colour")
	H.eq(heard, "voicePoison", "the first type's sound that is on")
	ns.RegisterClass("SHAMAN", { dispel = { Poison = "Cure Poison" } })
	color = Look(w, ns)
	H.eq(color, GREEN, "a class that removes one type: that type's colour")
end)

H.test("a refused read with no tint before shows none", function()
	local w, ns = World()
	local blue = Look(w, ns)
	w.raid[1] = Debuff("Poison")
	w.refuse = true
	H.eq(Look(w, ns), blue, "nothing seen: no guess")
end)

H.test("a refused read keeps the unknown colour too", function()
	local w, ns = World()
	local aura = Debuff("Poison")
	w.secret[aura] = true
	w.raid[1] = aura
	H.eq(Look(w, ns), PINK, "hidden: the unknown colour")
	w.refuse = true
	local color, heard = Look(w, ns)
	H.eq(color, PINK, "the read refused: kept")
	H.eq(heard, "", "no new sound")
	w.refuse, w.raid[1] = nil, nil
	H.ok(Look(w, ns) ~= PINK, "gone: the bar's own colour")
end)

H.test("a new named type replaces the kept one", function()
	local w, ns = World()
	local poison = Debuff("Poison")
	w.raid[1] = poison
	Look(w, ns)
	w.secret[poison.dispelName] = true
	H.eq(Look(w, ns), GREEN, "kept")
	w.raid[2] = Debuff("Disease")
	local color, heard = Look(w, ns)
	H.eq(color, BROWN, "a disease that reads: its colour")
	H.eq(heard, "voiceWarning", "its voice")
end)

H.test("a kept type your class no longer removes is dropped", function()
	local w, ns = World()
	local poison = Debuff("Poison")
	w.raid[1] = poison
	Look(w, ns)
	w.secret[poison.dispelName] = true
	ns.RegisterClass("SHAMAN", { dispel = { Disease = "Cure Disease" } })
	H.eq(Look(w, ns), BROWN, "one type left: that type's colour, not poison")
end)

-- review-board, TICK-0269: a refused look keeps only a type you can still
-- remove.
H.test("a refused read drops a shown type your class no longer removes", function()
	local w, ns = World()
	local blue = Look(w, ns)
	w.raid[1] = Debuff("Poison")
	H.eq(Look(w, ns), GREEN, "named: the poison colour")
	ns.RegisterClass("SHAMAN", { dispel = { Disease = "Cure Disease", Magic = "Cure Disease" } })
	w.refuse = true
	H.eq(Look(w, ns), blue, "refused, poison no longer yours: the bar's own colour, not the unknown one")
end)

-- review-board, TICK-0269: the debuff goes in the fight, and the look at
-- the fight's end is still refused. The restriction's end looks again.
H.test("a kept tint goes when the restriction lifts and the debuff is gone", function()
	local w, ns = World()
	local blue = Look(w, ns)
	w.raid[1] = Debuff("Poison")
	H.eq(Look(w, ns), GREEN, "named")
	w.combat = true
	w:fire("PLAYER_REGEN_DISABLED")
	w.refuse = true
	H.eq(Look(w, ns), GREEN, "refused in the fight: kept")
	w.raid[1] = nil
	w.combat = false
	w:fire("PLAYER_REGEN_ENABLED")
	ns.UpdateBars()
	H.eq(ns.powerTint ~= nil, true, "the fight's end, still refused: kept")
	w.refuse = nil
	w:fire("ADDON_RESTRICTION_STATE_CHANGED")
	ns.UpdateBars()
	local c = ns.GetBar("power").shownColor
	H.eq(("%g,%g,%g"):format(c[1], c[2], c[3]), blue, "the restriction lifted, no debuff: the bar's own colour")
end)

H.test("the switches clear a kept tint", function()
	local w, ns = World()
	local poison = Debuff("Poison")
	w.raid[1] = poison
	Look(w, ns)
	w.secret[poison.dispelName] = true
	w.env.HUDiniDB.warnDispel = false
	w:fire("UNIT_AURA", "player")
	H.eq(ns.powerTint, nil, "Dispel alert off: no tint")
	w.env.HUDiniDB.warnDispel = true
	H.eq(Look(w, ns), PINK, "on again, type still hidden: the unknown colour, nothing kept")
end)

H.test("/hud debug aura says when the tint is kept", function()
	local w, ns = World()
	local poison = Debuff("Poison")
	w.raid[1] = poison
	Look(w, ns)
	local function Report()
		local lines = {}
		ns.ReportAlerts(function(s) lines[#lines + 1] = s end)
		return table.concat(lines, "\n")
	end
	H.ok(Report():find("Power bar dispel tint%s+Poison\n"), "named: Poison")
	w.secret[poison.dispelName] = true
	Look(w, ns)
	local text = Report()
	H.ok(text:find("Dispellable debuff on you now%s+%?\n"), "the hidden type: ?")
	H.ok(text:find("Power bar dispel tint%s+Poison, kept from the look before"), "kept: says so")
end)

H.test("the tint has an outline in its color, and both go together", function()
	local w, ns = World()
	local bar = ns.GetBar("power")
	-- The outline: the bar's child with four edges.
	local function Outline()
		for _, f in ipairs(w.frames) do
			if f:GetParent() == bar and rawget(f, "edges") then return f end
		end
	end
	Look(w, ns)
	H.ok(not Outline(), "no debuff yet: none is made")
	w.raid[1] = Debuff("Poison")
	Look(w, ns)
	H.ok(Outline() and Outline():IsShown(), "a poison: the outline shows")
	w.raid[1] = nil
	Look(w, ns)
	H.eq(Outline():IsShown(), false, "cured: gone")
end)
