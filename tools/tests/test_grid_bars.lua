-- The icons stand in centered rows under the plates, whichever way the grid
-- grows (HUD/Icons.lua, Bars/Layout.lua).

local function World(growDown, growRight)
	local w = H.world()
	w:loadAddon()
	local db = w.env.HUDiniDB
	db.growDown, db.growRight = growDown, growRight
	return w, w.ns.HUDini, db
end

-- Rows of icons, one number for each row.
local function Grid(hud, ...)
	hud.spells = {}
	for r = 1, select("#", ...) do
		for c = 0, select(r, ...) - 1 do
			hud.spells[#hud.spells + 1] = { row = r - 1, col = c }
		end
	end
	hud:Layout()
end

-- The left and right edge of one row, from the anchor's top left.
local function Edges(hud, row)
	local left, right
	for i, e in ipairs(hud.spells) do
		if e.row == row then
			local point, to, rel, x = hud.icons[i]:GetPoint(1)
			H.eq(point, "CENTER"); H.eq(to, hud); H.eq(rel, "TOPLEFT")
			local half = hud.icons[i]:GetWidth() / 2
			left, right = math.min(left or x, x - half), math.max(right or x, x + half)
		end
	end
	return left, right
end

local DIRECTIONS = {
	{ "down and right", true, true },
	{ "up and right", false, true },
	{ "down and left", true, false },
	{ "up and left", false, false },
}

for _, d in ipairs(DIRECTIONS) do
	H.test("growing " .. d[1] .. ": each row is centered, and the plates over it", function()
		local _, hud = World(d[2], d[3])
		Grid(hud, 9, 4)
		local middle = hud:GetWidth() / 2
		for row = 0, 1 do
			local left, right = Edges(hud, row)
			H.eq((left + right) / 2, middle, "row " .. row)
		end
	end)
end

H.test("the experience line is as wide as the widest row, between the icons and the plates", function()
	local w, hud = World(true, true)
	Grid(hud, 9, 4)
	local left, right = Edges(hud, 0)
	local xp = w.ns.GetBar("xp")
	local _, _, _, x, y = xp:GetPoint(1)
	H.eq(x, left, "its left end")
	H.eq(x + xp:GetWidth(), right, "its right end")
	H.ok(y > 0, "over the icons")
	local _, _, _, _, plate = w.ns.Bars.plates.player:GetPoint(1)
	H.ok(y + xp:GetHeight() < plate, "under the plates")
	w.env.HUDiniDB.showXP = false
	w.ns.HUDini:Apply()
	local _, _, _, _, down = w.ns.Bars.plates.player:GetPoint(1)
	H.ok(down < plate, "no line: the plates come down")
end)

H.test("few icons: the HUD is as wide as its two plates, and they stay on its middle", function()
	local w, hud, db = World(true, true)
	Grid(hud, 2)
	H.eq(hud:GetWidth(), 2 * db.plateWidth + w.ns.PLATE_MIDDLE, "the two plates")
	local left, right = Edges(hud, 0)
	H.eq((left + right) / 2, hud:GetWidth() / 2, "the icons on the middle")
end)

H.test("many icons: the HUD is as wide as they are, the plates on its middle", function()
	local w, hud, db = World(true, true)
	Grid(hud, 12)
	H.eq(hud:GetWidth(), 12 * (db.iconSize + db.spacing) - db.spacing, "the row")
	local spots = w.ns.Bars.spots
	H.ok(math.abs((spots.player.x + spots.target.x + spots.target.width) / 2 - hud:GetWidth() / 2) <= 1, "the plates")
end)

H.test("a HUD dragged by its corner keeps its middle once when it takes the new width", function()
	local w, hud, db = World(true, true)
	local mine = w.ns.ClassDB()
	mine.point, mine.relPoint, mine.x, mine.y = "BOTTOMLEFT", "BOTTOMLEFT", 500, 200
	mine.recenter = { least = 6, gap = 4 }
	Grid(hud, 6)
	local before = 6 * (db.iconSize + 4) - 4
	H.eq(mine.x, 500 - (hud:GetWidth() - before) / 2, "half the new width to the left")
	H.eq(mine.recenter, nil, "once")
	hud:Layout()
	H.eq(mine.x, 500 - (hud:GetWidth() - before) / 2, "not again")
end)
