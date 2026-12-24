--[[--------------------------------------------------------------------------
	HUDini - Skin

	The drawn parts every unit and every icon share, so all of HUDini is one
	family (docs/design.md):

		ns.SkinPlate(frame)         the dark bronze ground with a thin gold line
		ns.SkinEdge(frame, color)   a rounded line around an icon or a bar
		ns.SkinLine(frame)          the thin gold line between two rows
		ns.SkinText(fs, name)       a text in the font, at its step of the scale

	The art is HUDini's own (tools/make_art.py). A client that cannot cut a
	texture in nine still gets a plain dark ground and a plain line.
----------------------------------------------------------------------------]]

local ADDON, ns = ...

local MEDIA = "Interface\\AddOns\\" .. ADDON .. "\\Media\\"
ns.PLATE_ART, ns.EDGE_ART, ns.FILL_ART = MEDIA .. "Plate", MEDIA .. "Edge", MEDIA .. "Fill" -- locale: skip file names

-- Between your plate and the target's, in pixels.
ns.PLATE_MIDDLE = 14

-- How far the plate's shadow stands outside the plate, as in make_art.py.
local SHADOW = 4
local PLATE_SLICE, EDGE_SLICE = 12, 6

-- Cut a texture in nine: the corners keep their size at any size.
local function Slice(tex, margin)
	if type(tex.SetTextureSliceMargins) ~= "function" then return false end
	if not pcall(tex.SetTextureSliceMargins, tex, margin, margin, margin, margin) then return false end
	local mode = Enum and Enum.UITextureSliceMode
	if mode and tex.SetTextureSliceMode then pcall(tex.SetTextureSliceMode, tex, mode.Stretched) end
	return true
end

function ns.SkinPlate(frame)
	local t = frame:CreateTexture(nil, "BACKGROUND", nil, -8)
	if Slice(t, PLATE_SLICE) then
		t:SetTexture(ns.PLATE_ART)
		t:SetPoint("TOPLEFT", -SHADOW, SHADOW)
		t:SetPoint("BOTTOMRIGHT", SHADOW, -SHADOW)
	else
		t:SetColorTexture(unpack(ns.Theme.ground))
		t:SetAllPoints()
	end
	frame.plate = t
	return t
end

-- outside: pixels past the frame on each side, or past around, a part of
-- it. Tint it with SetVertexColor.
function ns.SkinEdge(frame, color, outside, layer, around)
	outside = outside or 2
	local t = frame:CreateTexture(nil, layer or "OVERLAY", nil, 2)
	if Slice(t, EDGE_SLICE) then t:SetTexture(ns.EDGE_ART) else t:SetTexture(nil) end
	around = around or frame
	t:SetPoint("TOPLEFT", around, "TOPLEFT", -outside, outside)
	t:SetPoint("BOTTOMRIGHT", around, "BOTTOMRIGHT", outside, -outside)
	color = color or ns.Theme.edge
	t:SetVertexColor(color[1], color[2], color[3], color[4] or 1)
	return t
end

function ns.SkinLine(frame)
	local t = frame:CreateTexture(nil, "ARTWORK")
	t:SetColorTexture(unpack(ns.Theme.line))
	t:SetHeight(1)
	return t
end

-- The type scale, in steps from the player's text size (fontSize): what you
-- look at first is largest. A step never goes under 8, the smallest that
-- reads at arm's length.
ns.TEXT_STEPS = {
	big   = 3,    -- your health, the target's health
	name  = 0,    -- a unit's name and level
	cast  = -1,   -- a cast's name and time
	small = -2,   -- a second line, a small plate
	tiny  = -3,   -- a number on a thin bar
}

function ns.SkinText(parent, step, justify)
	local fs = ns.TrackText(parent:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"), ns.TEXT_STEPS[step])
	if justify then fs:SetJustifyH(justify) end
	fs:SetWordWrap(false)
	return fs
end
