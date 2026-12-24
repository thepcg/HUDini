-- Unlinked frames: your frame, the target's and its target's each stand
-- alone, in a scale of their own (HUD/Frame.lua, HUDini:Stand).

local SCREEN_W, SCREEN_H = 1920, 1080

-- A world whose anchor has a place on the screen.
local function World(saved)
	local w = H.world({ class = "HUNTER" })
	w:loadAddon()
	w.env.UIParent.GetWidth = function() return SCREEN_W end
	w.env.UIParent.GetHeight = function() return SCREEN_H end
	local hud = w.ns.HUDini
	hud.GetLeft = function() return 700 end
	hud.GetTop = function() return 300 end
	for k, v in pairs(saved or {}) do w.env.HUDiniDB[k] = v end
	hud:Apply()
	return w, w.ns, hud, w.env.HUDiniDB
end

local function Rel(f) return f.__h.points[1][2] end

-- The middle of a frame on the screen, from the middle of the screen. In a
-- node the place is the node's; in the linked HUD it is from the anchor.
local function Middle(hud, db, f)
	local p = f.__h.points[1]
	if p[2] == hud then
		return (700 + p[4] + f.__h.width / 2) * db.scale - SCREEN_W / 2,
			(300 + p[5] + f.__h.height / 2) * db.scale - SCREEN_H / 2
	end
	local at = p[2].__h.points[1]
	local s = db.scale * p[2]:GetScale()
	return at[4] * s, at[5] * s
end

local function Parts(ns)
	return { player = ns.Bars.plates.player, target = ns.Bars.plates.target, targettarget = ns.Bars.smallUnits.targettarget }
end

local function Near(a, b, what) H.ok(math.abs(a - b) < 0.01, ("%s: %s, not %s"):format(what, tostring(a), tostring(b))) end

H.test("linked, as at first: everything hangs from the anchor, in your scale", function()
	local _, ns, hud, db = World({ scale = 1.5, targetScale = 0.5, totScale = 0.5 })
	H.eq(db.unlinkFrames, false)
	for part, f in pairs(Parts(ns)) do
		H.eq(Rel(f), hud, part .. " hangs from the anchor")
		H.eq(f:GetScale(), 1, part .. " follows your scale")
	end
	H.eq(next(hud.nodes), nil, "no node is made")
end)

H.test("unlinking moves nothing, and keeps the scale", function()
	local w, ns, hud, db = World({ scale = 1.25 })
	local before = {}
	for part, f in pairs(Parts(ns)) do before[part] = { Middle(hud, db, f) } end
	local icon = { unpack(hud.icons[1] and hud.icons[1].__h.points[1] or {}) }
	ns.Form.GetSetting("HUDini_unlinkFrames"):SetValue(true)
	w:runTimers()
	H.eq(db.targetScale, 1.25)
	H.eq(db.totScale, 1.25)
	for part, f in pairs(Parts(ns)) do
		H.eq(Rel(f), hud.nodes[part], part .. " has its own node")
		H.eq(f:GetScale(), 1)
		local x, y = Middle(hud, db, f)
		Near(x, before[part][1], part .. " x")
		Near(y, before[part][2], part .. " y")
	end
	if icon[4] then H.eq(hud.icons[1].__h.points[1][4], icon[4], "the icons stay") end
end)

H.test("each frame has its own scale, and grows in place", function()
	local w, ns, hud, db = World({ unlinkFrames = true })
	local x, y = Middle(hud, db, ns.Bars.plates.target)
	db.scale, db.targetScale, db.totScale = 1.25, 2, 0.75
	hud:Apply()
	local parts = Parts(ns)
	H.eq(parts.player:GetScale(), 1)
	H.eq(parts.target:GetScale(), 2 / 1.25)
	H.eq(parts.targettarget:GetScale(), 0.75 / 1.25)
	local x2, y2 = Middle(hud, db, parts.target)
	Near(x2, x, "x") Near(y2, y, "y")
	-- All that is the target's goes along.
	local k = 2 / 1.25
	for _, f in ipairs({ ns.GetBar("targethealth"), ns.GetBar("targetpower"), ns.GetBar("targetpower").textLayer,
		ns.RightDock(), w.env.HUDiniCast_targetcast }) do
		H.eq(f:GetScale(), k)
	end
	H.eq(ns.Bars.spots.targetbuffs.node, hud.nodes.target)
	H.eq(ns.Bars.spots.targetbuffs.k, k)
	H.eq(ns.Bars.spots.playerdebuffs.node, hud.nodes.player)
	H.eq(ns.GetBar("health"):GetScale(), 1)
end)

H.test("one frame is dragged alone, and its spot is kept for the class", function()
	local w, ns, hud, db = World({ unlinkFrames = true, targetScale = 2 })
	w:slash("/hud unlock")
	local node = hud.nodes.target
	for part, n in pairs(hud.nodes) do H.ok(n.box:IsShown(), part .. " has a blue box") end
	local mine = { Middle(hud, db, ns.Bars.plates.player) }
	w:Run(node.box, "OnDragStart")
	H.ok(node.__h.moving, "the target's node moves")
	H.ok(not hud.__h.moving, "the HUD does not")
	node.__h.center = { 600, 400 }
	w:Run(node.box, "OnDragStop")
	local spot = ns.ClassDB().frames.target
	Near(spot.x, 600 * 2 - SCREEN_W / 2, "x") Near(spot.y, 400 * 2 - SCREEN_H / 2, "y")
	w:slash("/hud lock")
	hud:Apply()
	local x, y = Middle(hud, db, ns.Bars.plates.target)
	Near(x, spot.x, "x after") Near(y, spot.y, "y after")
	H.eq(Middle(hud, db, ns.Bars.plates.player), mine[1], "yours stays")
	for _, n in pairs(hud.nodes) do H.eq(n.box:IsShown(), false, "locked: no box") end
end)

H.test("a layout during a drag does not take the frame out of your hand", function()
	local w, _, hud = World({ unlinkFrames = true })
	w:slash("/hud unlock")
	local node = hud.nodes.player
	w:Run(node.box, "OnDragStart")
	node.__h.points = { { "CURSOR" } }
	hud:Apply()
	H.eq(node.__h.points[1][1], "CURSOR")
	node.__h.center = { 100, 100 }
	w:slash("/hud lock")
	H.eq(node.moving, false, "locking puts it down")
end)

H.test("no drag starts in a fight", function()
	local w, _, hud = World({ unlinkFrames = true })
	w:slash("/hud unlock")
	w.combat = true
	w:Run(hud.nodes.target.box, "OnDragStart")
	w:Run(hud.mover, "OnDragStart")
	H.ok(not hud.nodes.target.__h.moving)
	H.ok(not hud.__h.moving)
end)

H.test("linked again, they come together; unlinked again, each is where you left it", function()
	local _, ns, hud, db = World({ unlinkFrames = true })
	ns.ClassDB().frames.target = { x = 300, y = 200 }
	db.unlinkFrames = false
	hud:Apply()
	for _, f in pairs(Parts(ns)) do H.eq(Rel(f), hud) end
	H.eq(ns.GetBar("targethealth"):GetScale(), 1)
	db.unlinkFrames = true
	hud:Apply()
	local x, y = Middle(hud, db, ns.Bars.plates.target)
	Near(x, 300, "x") Near(y, 200, "y")
end)

H.test("the click button lies on the unlinked frame", function()
	local w, _, hud = World({ unlinkFrames = true, targetScale = 1.5 })
	local node = hud.nodes.target
	node.GetLeft = function() return 100 end
	node.GetTop = function() return 500 end
	node.GetEffectiveScale = function() return 1.5 end
	w.ns.SyncClicks()
	w:runTimers()
	local p = w.env.HUDiniClick_targethealth.__h.points[1]
	Near(p[4], 150, "left")
	H.ok(p[5] < 750 and p[5] > 750 - node.__h.height * 1.5 - 1, "inside the plate")
end)

H.test("the blue box is only the icons' while the frames stand alone", function()
	local _, ns, hud = World({ unlinkFrames = true })
	local spot = ns.Bars.spots.player
	H.ok(hud.mover.__h.points[1][5] < 0 + spot.height, "not as high as the plates")
	H.ok(hud.mover.__h.points[2][4] - hud.mover.__h.points[1][4] <= hud:GetWidth())
end)

H.test("your party changes sides when your frame stands at the left edge", function()
	local _, ns, hud = World({ unlinkFrames = true, showParty = true })
	local node = hud.nodes.player
	node.GetLeft = function() return 600 end
	hud:Apply()
	H.ok(ns.Bars.smallUnits.party1.spot.x < 0, "room at the left")
	node.GetLeft = function() return 20 end
	hud:Apply()
	H.ok(ns.Bars.smallUnits.party1.spot.x >= ns.Bars.spots.player.width, "none: at the right")
end)
