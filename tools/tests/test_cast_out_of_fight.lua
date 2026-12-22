-- Your cast bar out of a fight (TICK-0283). Hide when idle hides the body
-- (the grid and your bars) when nothing needs you. Your cast bar shows for
-- every cast anyway: a craft, a hearthstone, a mount. It sits at its place
-- on your power bar, and the grid and your other bars stay hidden. In a
-- fight nothing changes.
--
-- The fake's IsVisible does not look at parents, and the fake runs an
-- OnUpdate whenever a test asks. In the game a shown frame under a hidden
-- one does not draw, and its OnUpdate does not run: Drawn and Frame below
-- walk the parents for that. Whether the bar looks right needs the game.

-- A logged-in world out of a fight, with full health and mana, no target
-- and one spell on the grid: nothing needs you, so the body is hidden.
-- w.cast and w.channel: the cast the game has now (nil: none). o.fade:
-- the fade-out time (0: the body hides at once); o.setup(db) changes the
-- settings before the layout.
local function World(o)
	o = o or {}
	local w = H.world()
	local env = w.env
	env.FAILED = "Failed (game)"
	env.INTERRUPTED = "Interrupted (game)"
	env.UnitPower = function() return 100 end
	-- Your power number, so a test can see the cast hide it and give it back.
	env.CurveConstants = { ScaleTo100 = {} }
	env.UnitHealthPercent = function() return 100 end
	env.UnitPowerPercent = function() return 100 end

	-- One duration object per cast, as in test_cast_text.lua.
	local function Duration(c)
		c.duration = c.duration or { GetRemainingDuration = function() return c.left end }
		return c.duration
	end
	env.UnitCastingDuration = function(unit)
		if unit == "player" and w.cast then return Duration(w.cast) end
	end
	env.UnitChannelDuration = function(unit)
		if unit == "player" and w.channel then return Duration(w.channel) end
	end
	env.UnitCastingInfo = function(unit)
		local c = unit == "player" and w.cast
		if c then return c.name, c.name, 136116, 0, 0, false, c.id, c.ni, 8690 end
	end
	env.UnitChannelInfo = function(unit)
		local c = unit == "player" and w.channel
		if c then return c.name, c.name, 136116, 0, 0, false, c.ni, 7620 end
	end

	local ns = w:loadAddon()
	local hud = ns.HUDini
	local db = env.HUDiniDB

	-- The fake StatusBar has no timer: this one takes a duration and
	-- refuses nil, as the game's does.
	local set = ns.casts.playercast
	set.base.SetTimerDuration = function(_, d) assert(d ~= nil) end

	-- The settings, then the layout with them, before the fake spell goes
	-- in: it has no place on the grid to lay out.
	if o.setup then o.setup(db) end
	hud:Layout()
	hud.spells = { {} } -- something for hide when idle to hide
	db.fadeOutTime = o.fade or 0
	hud.body.fadeLeft = nil -- a fade the login began
	hud.body:SetAlpha(1)
	hud:UpdateVisibility()
	return w, ns, hud, set, ns.GetBar("power"), db
end

-- Shown all the way up to the screen: it draws in the game.
local function Drawn(f)
	while f do
		if not f:IsShown() then return false end
		f = f:GetParent()
	end
	return true
end

-- The alpha it draws at: its own times each parent's.
local function Alpha(f)
	local a = 1
	while f do
		a = a * f:GetAlpha()
		f = f:GetParent()
	end
	return a
end

-- Its scale on screen: its own times each parent's.
local function Scale(f)
	local s = 1
	while f do
		s = s * f:GetScale()
		f = f:GetParent()
	end
	return s
end

-- One frame of the game: the cast bar's OnUpdate runs only while it draws.
local function Frame(w, set)
	if Drawn(set.holder) then w:Run(set.holder, "OnUpdate", 0.016) end
end

-- Count each call to ns[name], then pass it on.
local function Count(ns, name)
	local real, box = ns[name], { n = 0 }
	ns[name] = function(...)
		box.n = box.n + 1
		return real(...)
	end
	return box
end

-- Start a cast of yours: the game has it, then says so.
local function Cast(w, name, id)
	w.cast = { name = name or "Hearthstone", id = id or "Cast-1", left = 9.5 }
	w:fire("UNIT_SPELLCAST_START", "player", w.cast.id, 8690)
	return w.cast
end

local function Stop(w, c)
	w.cast = nil
	w:fire("UNIT_SPELLCAST_STOP", "player", c.id, 8690)
end

--------------------------------------------------------------------------------
-- Out of a fight, with the grid hidden
--------------------------------------------------------------------------------

H.test("grid hidden: a cast shows your cast bar and its words at once, and the stop ends it", function()
	local w, _, hud, set, p = World()
	H.eq(hud.body:IsShown(), false, "nothing needs you: the grid is hidden")

	local c = Cast(w, "Hearthstone")
	H.eq(Drawn(set.holder), true, "your cast bar draws")
	H.eq(p.castName:GetText(), "Hearthstone", "the spell's name")
	H.eq(Drawn(p.castName), true, "the name draws")
	H.eq(Drawn(p.castTime), true, "the time left draws")
	H.eq(Drawn(p.castWord), false, "no Failed or Interrupted")
	H.eq(p.castLayer:GetParent(), hud, "the words hang off the anchor, as the bar does")
	H.eq(set.holder:GetParent(), hud, "the bar hangs off the anchor")

	Stop(w, c)
	H.eq(set.holder:IsShown(), false, "the stop ends it")
	H.eq(Drawn(p.castName) or Drawn(p.castTime) or Drawn(p.castWord), false, "no words left")
end)

H.test("grid hidden: a channel shows, and its stop ends it", function()
	local w, _, _, set, p = World()
	w.channel = { name = "Fishing", left = 21 }
	w:fire("UNIT_SPELLCAST_CHANNEL_START", "player", nil, 7620)
	H.eq(Drawn(set.holder), true, "your cast bar draws")
	H.eq(Drawn(p.castName), true, "the name draws")
	H.eq(p.castName:GetText(), "Fishing", "the channel's name")
	w.channel = nil
	w:fire("UNIT_SPELLCAST_CHANNEL_STOP", "player", nil, 7620)
	H.eq(set.holder:IsShown(), false, "the stop ends it")
end)

H.test("grid hidden: Interrupted and Failed show their word, hold, fade and go", function()
	for _, event in ipairs({ "UNIT_SPELLCAST_INTERRUPTED", "UNIT_SPELLCAST_FAILED" }) do
		local w, _, _, set, p = World()
		local c = Cast(w, "Hearthstone")
		w.cast = nil
		w:fire(event, "player", c.id, 8690)
		w:fire("UNIT_SPELLCAST_STOP", "player", c.id, 8690)
		H.eq(Drawn(set.holder), true, event .. ": the bar draws after the stop")
		H.eq(Drawn(p.castWord), true, event .. ": the word draws")
		H.eq(Drawn(p.castName), false, event .. ": the word alone")
		H.eq(p.castWord:GetText(), event == "UNIT_SPELLCAST_FAILED" and "Failed (game)" or "Interrupted (game)",
			event .. ": the game's word")

		w.time = w.time + 1.25
		Frame(w, set)
		H.ok(math.abs(p.castWord:GetAlpha() - 0.5) < 1e-9, event .. ": half faded at 1.25 s")
		w.time = w.time + 0.25
		Frame(w, set)
		H.eq(set.holder:IsShown(), false, event .. ": gone at 1.5 s")
		H.eq(Drawn(p.castWord), false, event .. ": no word left")
	end
end)

H.test("guard (unchanged): a cast brings back neither the grid nor your other bars", function()
	local w, ns, hud = World()
	Cast(w, "Hearthstone")
	hud:UpdateVisibility()
	w:runTickers()
	local show, why = hud:ShouldShow()
	H.eq(show, false, "a cast is no reason to show the grid")
	H.eq(why, ns.Text("why.idle"), "/hud why still says idle")
	H.eq(hud.body:IsShown(), false, "the body stays hidden")
	H.eq(Drawn(ns.GetBar("power")), false, "your power bar stays hidden")
	H.eq(Drawn(ns.GetBar("health")), false, "your health bar stays hidden")
	H.eq(Drawn(ns.GetBar("power").numbers), false, "your power number stays hidden")
end)

H.test("grid hidden: the poll keeps your cast bar up to date while it shows", function()
	local w, ns, _, set = World()
	local casts = Count(ns, "UpdateCastBars")
	local fills = Count(ns, "UpdateBars")
	w:runTickers()
	H.eq(casts.n + fills.n, 0, "no cast: the poll draws nothing while the grid is hidden")

	Cast(w, "Hearthstone")
	w:runTickers()
	H.ok(casts.n > 0, "the poll looks at your cast")
	H.eq(set.holder:IsShown(), true, "the cast runs on")

	-- A cast that ends with no event: the poll takes the bar off.
	w.cast = nil
	w:runTickers()
	H.eq(set.holder:IsShown(), false, "the poll ends a cast the game no longer has")
	local seen = casts.n
	w:runTickers()
	H.eq(casts.n, seen, "and then draws nothing again")
end)

H.test("guard (unchanged): with Cast bar or Power off, no cast bar shows", function()
	for _, key in ipairs({ "showPlayerCast", "showPower" }) do
		local w, _, hud, set = World({ setup = function(db) db[key] = false end })
		Cast(w, "Hearthstone")
		H.eq(set.holder:IsShown(), false, key .. " off: no cast bar out of a fight")
		w:runTickers()
		H.eq(set.holder:IsShown(), false, key .. " off: not from the poll either")
		w.combat = true
		hud:UpdateVisibility()
		Cast(w, "Fireball", "Cast-2")
		H.eq(set.holder:IsShown(), false, key .. " off: none in a fight")
		w.combat = false
	end
end)

H.test("the body fading out does not fade a running cast", function()
	local w, _, hud, set, p, db = World({ fade = 2 })
	w.combat = true
	hud:UpdateVisibility()
	H.eq(hud.body:IsShown(), true, "in a fight the grid shows")
	Cast(w, "Hearthstone")
	w.combat = false
	hud:UpdateVisibility()
	H.ok(hud.body.fadeLeft ~= nil, "the fight is over: the grid fades")
	w:Run(hud.body, "OnUpdate", 1)
	H.ok(math.abs(hud.body:GetAlpha() - 0.5) < 1e-9, "the grid at half")
	H.eq(Alpha(set.holder), db.castAlpha, "your cast bar keeps its own see-through")
	H.eq(Alpha(p.castName), 1, "its name at full")
	w:Run(hud.body, "OnUpdate", 1.5)
	H.eq(hud.body:IsShown(), false, "the grid is gone")
	H.eq(Drawn(set.holder), true, "the cast still draws")
	H.eq(Alpha(set.holder), db.castAlpha, "at its own see-through")
end)

H.test("guard (unchanged): your cast bar keeps its place and size with the grid hidden", function()
	local w, _, hud, set, p = World({ setup = function(db) db.scale = 1.25 end })
	H.eq(hud:GetScale(), 1.25, "the HUD at 125%")
	Cast(w, "Hearthstone")
	local point, to = set.holder:GetPoint(1)
	H.eq(set.holder:GetNumPoints(), 2, "two corners")
	H.eq(point, "TOPLEFT", "from its top left")
	H.eq(to, p, "on your power bar")
	local lpoint, lto = p.castName:GetParent():GetPoint(1)
	H.eq(lpoint, "ALL", "the words' layer: all its points")
	H.eq(lto, p, "on your power bar")
	local _, nameTo = p.castName:GetPoint(1)
	H.eq(nameTo, p, "the name hangs off your power bar")
	H.eq(Scale(set.holder), Scale(p), "the cast bar's scale is your power bar's")
	H.eq(Scale(p.castName), Scale(p), "and so is its words'")
	H.eq(set.holder:GetAlpha(), w.env.HUDiniDB.castAlpha, "see-through, as set")
end)

--------------------------------------------------------------------------------
-- In a fight
--------------------------------------------------------------------------------

H.test("guard (unchanged): in a fight your cast bar works as before", function()
	local w, _, hud, set, p, db = World()
	w.combat = true
	hud:UpdateVisibility()
	H.eq(hud.body:IsShown(), true, "the grid shows")
	local c = Cast(w, "Fireball")
	H.eq(Drawn(set.holder), true, "your cast bar draws")
	H.eq(Drawn(p.castName), true, "its name draws")
	H.eq(p.castName:GetText(), "Fireball", "the name")
	H.eq(p.numbers:GetText(), "", "no power number under the cast")
	local _, to = set.holder:GetPoint(1)
	H.eq(to, p, "on your power bar")
	H.ok(set.holder:GetFrameLevel() > p:GetFrameLevel(), "over the power fill")
	H.ok(p.castName:GetParent():GetFrameLevel() > set.holder:GetFrameLevel() + 1, "the words above the cast's fill")
	H.eq(Alpha(set.holder), db.castAlpha, "see-through, as set")
	Stop(w, c)
	H.eq(set.holder:IsShown(), false, "the stop ends it")
	H.eq(Drawn(p.castName), false, "no words left")
	H.ok(p.numbers:GetText() ~= "", "the power number is back")
	w.combat = false
end)
