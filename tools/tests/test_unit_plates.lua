-- The small units: your pet in your plate's foot, target of target, and
-- your party (Bars/UnitPlates.lua).

-- units: which exist, each a table of what the game says of it.
local function World(units, setup)
	local w = H.world()
	w.units = units or {}
	w.units.player = w.units.player or { name = "You" }
	local e = w.env
	local function Of(unit, key, other)
		local u = w.units[unit]
		if u and u[key] ~= nil then return u[key] end
		return other
	end
	e.UnitExists = function(u) return w.units[u] ~= nil end
	e.UnitName = function(u) return Of(u, "name") end
	e.UnitHealth = function(u) return Of(u, "hp", 100) end
	e.UnitHealthMax = function() return 100 end
	e.UnitPower = function(u) return Of(u, "power", 50) end
	e.UnitIsPlayer = function(u) return Of(u, "class") ~= nil end
	e.UnitClass = function(u) return "x", Of(u, "class", w.class) end
	e.UnitIsDeadOrGhost = function(u) return Of(u, "dead", false) end
	e.UnitIsConnected = function(u) return Of(u, "online", true) end
	e.UnitInRange = function(u) return Of(u, "near", true), true end
	e.UnitReaction = function(_, u) return Of(u, "reaction", 5) end
	e.UnitPowerType = function(u) return Of(u, "ptype", 0), Of(u, "token", "MANA") end
	e.IsInRaid = function() return w.raid == true end
	e.HasPetUI = function() return w.units.pet ~= nil, w.class == "HUNTER" end
	e.C_PetInfo = { GetPetHappiness = function() return w.mood end }
	e.CreateColor = function(r, g, b, a)
		return { r = r, g = g, b = b, a = a, GenerateHexColor = function() return "ffffffff" end }
	end
	e.C_CurveUtil = { CreateColorCurve = function()
		local pts = {}
		return { points = pts, SetType = function() end, AddPoint = function(_, x, c) pts[#pts + 1] = { x, c } end }
	end }
	e.Enum = e.Enum or {}
	e.Enum.LuaCurveType = { Step = 1 }
	e.UnitHealthPercent = function(u, _, curve)
		if type(curve) == "table" and curve.points then
			local c
			for _, p in ipairs(curve.points) do if Of(u, "hp", 100) / 100 >= p[1] then c = p[2] end end
			return c
		end
		return Of(u, "hp", 100)
	end
	e.CurveConstants = { ScaleTo100 = {} }
	if setup then setup(w) end
	local ns = w:loadAddon()
	return w, ns, ns.Bars.smallUnits
end

--------------------------------------------------------------------------------
-- Your pet
--------------------------------------------------------------------------------

local function Hunter(w) w.class, w.className = "HUNTER", "Hunter" end

H.test("a Hunter's pet has the foot of your plate: name, health, power", function()
	local _, ns, units = World({ pet = { name = "Bramble", hp = 78, power = 55 } }, Hunter)
	local f = units.pet
	H.eq(f:IsShown(), true, "shown")
	H.eq(f:GetParent(), ns.HUDini.body, "it hides with the icons")
	H.eq(f.name:GetText(), "Bramble")
	H.eq(f.health.__h.value, 78); H.eq(f.power.__h.value, 55)
	local plate = ns.Bars.spots.player
	H.ok(f.spot.y > plate.y and f.spot.y + f.spot.height < plate.y + 30, "inside the plate, at its foot")
end)

H.test("the pet's slot stays when the pet goes, and says No pet", function()
	local w, ns, units = World({ pet = { name = "Bramble" } }, Hunter)
	local high = ns.Bars.spots.player.height
	w.units.pet = nil
	w:fire("UNIT_PET", "player")
	H.eq(ns.Bars.spots.player.height, high, "the plate keeps its size")
	H.eq(units.pet:IsShown(), true, "the line stays")
	H.eq(units.pet.name:GetText(), ns.TEXT[0]["bars.noPet"])
	H.eq(units.pet.health:IsShown(), false, "no empty bar")
end)

H.test("a Hunter who never had a pet, and a class with none, get no line", function()
	local _, ns, units = World(nil, Hunter)
	H.eq(ns.Bars.PetSlot(), false, "no pet yet")
	H.eq(units.pet, nil, "nothing made")
	_, ns = World(nil, function(w) w.class, w.className = "MAGE", "Mage" end)
	H.eq(ns.Bars.PetSlot(), false, "a Mage")
end)

H.test("another class gets the line while something counts as its pet", function()
	local w, ns = World({ pet = { name = "Fiend" } }, function(w) w.class, w.className = "PRIEST", "Priest" end)
	H.eq(ns.Bars.PetSlot(), true, "there")
	w.units.pet = nil
	w:fire("UNIT_PET", "player")
	H.eq(ns.Bars.PetSlot(), false, "gone, and the slot with it")
end)

H.test("a pet called in a fight waits for its end: the plate never jumps", function()
	local w, ns, units = World(nil, Hunter)
	w.combat = true
	w.units.pet = { name = "Bramble" }
	w:fire("UNIT_PET", "player")
	H.eq(ns.Bars.PetSlot(), false, "in the fight: no slot")
	w.combat = false
	w:fire("PLAYER_REGEN_ENABLED")
	H.eq(ns.Bars.PetSlot(), true, "after it")
	H.eq(units.pet:IsShown(), true, "shown")
end)

H.test("a Hunter pet's mood is a face; a demon has none", function()
	local w, ns, units = World({ pet = { name = "Bramble" } }, function(w) Hunter(w) w.mood = 1 end)
	local mood = units.pet.mood
	H.eq(mood:IsShown(), true, "a face")
	H.eq(mood.atlas, "UI-PetMad", "unhappy")
	w.mood = 3
	w:fire("UNIT_HAPPINESS", "pet")
	H.eq(mood.atlas, "UI-PetHappiness", "happy")
	w.mood = nil
	ns.UpdatePet()
	H.eq(mood:IsShown(), false, "no answer: no face")
end)

H.test("Show your pet off: no line, and your debuffs have the foot again", function()
	local w, ns, units = World({ pet = { name = "Bramble" } }, Hunter)
	H.ok(ns.Bars.spots.playerdebuffs.y > ns.Bars.spots.player.y + 30, "with the pet: over the plate")
	w.env.HUDiniDB.showPet = false
	ns.HUDini:Apply()
	H.eq(units.pet:IsShown(), false, "off")
	H.ok(ns.Bars.spots.playerdebuffs.y < ns.Bars.spots.player.y + 30, "in the foot")
end)

--------------------------------------------------------------------------------
-- Target of target
--------------------------------------------------------------------------------

H.test("target of target: a small plate right of the target's, as current as the ticker", function()
	local w, ns, units = World({ target = { name = "Boar" }, targettarget = { name = "Aldous", hp = 40 } })
	local f = units.targettarget
	H.eq(f:IsShown(), true, "shown")
	H.eq(f.name:GetText(), "Aldous")
	local t = ns.Bars.spots.target
	H.ok(f.spot.x >= t.x + t.width, "right of the target's plate")
	H.eq(f.spot.y, t.y, "at its foot")
	w.units.targettarget.hp = 20
	w:runTickers()
	H.eq(f.health.__h.value, 20, "read again: the game sends no event for it")
	w.units.targettarget = nil
	w:runTickers()
	H.eq(f:IsShown(), false, "none: no plate")
end)

H.test("what your target lacks stands over that plate, not on it", function()
	local _, ns, units = World({ target = { name = "Boar" }, targettarget = { name = "Aldous" } })
	local dock = ns.RightDock()
	local bottom = select(5, dock:GetPoint(1))
	H.ok(bottom >= units.targettarget.spot.y + units.targettarget.spot.height, "clear of it")
end)

--------------------------------------------------------------------------------
-- Your party
--------------------------------------------------------------------------------

local function Party()
	return {
		party1 = { name = "Aldous", hp = 92, class = "WARRIOR" },
		party2 = { name = "Mirelle", hp = 24, class = "PRIEST" },
		party3 = { name = "Tam", dead = true, class = "ROGUE" },
	}
end

H.test("your party: one plate for each member, stacked, clear of the alert icons", function()
	local _, ns, units = World(Party())
	H.eq(units.party1:IsShown() and units.party2:IsShown() and units.party3:IsShown(), true, "three members")
	H.eq(units.party4:IsShown(), false, "no fourth")
	H.ok(units.party1.spot.y >= units.party2.spot.y + units.party2.spot.height, "one over the other")
	H.ok(units.party1.spot.x + units.party1.spot.width <= ns.Bars.spots.player.x - 90, "room for the alerts between")
	H.eq(units.party3.state:GetText(), "Dead", "the word")
	H.eq(units.party3.numbers:GetText(), "", "and no number")
end)

H.test("a friend who is low gets a red edge, picked by the game", function()
	local w, _, units = World(Party())
	H.eq(units.party2.low.__h.tint[4], 1, "24%: the edge")
	H.eq(units.party1.low.__h.tint[4], 0, "92%: clear")
	H.eq(units.party3.low:IsShown(), false, "dead: no edge")
	w.units.party1.hp = 10
	w:fire("UNIT_HEALTH", "party1")
	H.eq(units.party1.low.__h.tint[4], 1, "hit: the edge")
end)

H.test("a friend too far away is dim, a secret answer goes to the widget unread", function()
	local w, _, units = World(Party())
	w.units.party1.near = false
	local took
	rawset(units.party1, "SetAlphaFromBoolean", function(_, v, a, b) took = { v, a, b } end)
	w:runTickers()
	H.eq(took[1], false); H.eq(took[2], 1); H.ok(took[3] < 1, "dim")
	rawset(units.party1, "SetAlphaFromBoolean", nil)
	w:runTickers()
	H.ok(units.party1:GetAlpha() < 1, "a client without it: dim for a plain answer")
end)

H.test("a raid, or Show your party off: no small plates", function()
	local w, ns, units = World(Party())
	w.raid = true
	w:fire("GROUP_ROSTER_UPDATE")
	H.eq(units.party1:IsShown(), false, "a raid has raid frames")
	w.raid = false
	w:fire("GROUP_ROSTER_UPDATE")
	H.eq(units.party1:IsShown(), true, "a party again")
	w.env.HUDiniDB.showParty = false
	ns.HUDini:Apply()
	H.eq(units.party1:IsShown(), false, "off")
end)

H.test("members 3 and 4 have events too", function()
	local w, _, units = World(Party())
	w.units.party3 = { name = "Tam", hp = 55, class = "ROGUE" }
	w:fire("UNIT_HEALTH", "party3")
	H.eq(units.party3.health.__h.value, 55)
end)

--------------------------------------------------------------------------------
-- You, when you are low
--------------------------------------------------------------------------------

H.test("a red edge around your plate under 35% health, in the game's own answer", function()
	local w, ns = World({ player = { name = "You", hp = 80 } })
	local edge = ns.Bars.lowEdge
	H.eq(edge.__h.tint[4], 0, "well: clear")
	w.units.player.hp = 20
	w:fire("UNIT_HEALTH", "player")
	H.eq(edge.__h.tint[4], 1, "low: there")
	w.units.player.dead = true
	w:fire("PLAYER_DEAD")
	H.eq(edge:IsShown(), false, "dead: the bar says so")
	w.units.player.dead = nil
	w:fire("PLAYER_ALIVE")
	H.eq(edge:IsShown(), true)
	w.env.HUDiniDB.warnLowHealth = false
	ns.HUDini:Apply()
	H.eq(edge:IsShown(), false, "switched off")
end)
