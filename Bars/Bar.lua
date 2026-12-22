--[[--------------------------------------------------------------------------
	HUDini - Bars

	The bars of the two plates, yours and your target's, and the experience
	line. Bars/Layout.lua says where each one stands; this file makes one bar:
	its frame, texture, texts and where they sit on it.

	Everything in this folder obeys one rule: never look inside a secret
	value. Health, power, cast times, spell names and the interruptible flag
	can all come back secret in combat. Each one has an "opaque pipeline", a
	widget call built to swallow a secret and draw it. We hand the value over
	and never read it.

		numbers  -> StatusBar:SetValue / SetMinMaxValues
		durations-> StatusBar:SetTimerDuration
		strings  -> FontString:SetText
		booleans -> Region:SetAlphaFromBoolean
----------------------------------------------------------------------------]]

local ADDON, ns = ...

local HUDini = ns.HUDini
local bars = ns.HUDini.bars
local Bars = ns.Bars or {}
ns.Bars = Bars
local Color = ns.BarColor

--------------------------------------------------------------------------------
-- Plain bars
--------------------------------------------------------------------------------

local styled = {}   -- every StatusBar we own, so the texture can be swapped

-- colorKey names an entry in HUDiniDB.colors. Target health passes nil:
-- its colour follows the target, see TargetReactionColor. The bar remembers
-- its key and the colour it shows (shownColor), because a texture swap
-- resets the colour and ApplyTexture has to put it back.
-- lookId is the bar id whose look it wears (BarLooks.lua, TICK-0224); flat:
-- its texture only, never a gradient. The fill direction is set first: a
-- gradient starts where the fill starts.
local function StyleBar(b, colorKey, reverse, lookId, flat)
	b.colorKey = colorKey
	if reverse then b:SetReverseFill(true) end
	ns.LookBar(b, lookId, flat)
	ns.PaintBar(b, Color(colorKey or "hostile"))
	b:SetMinMaxValues(0, 1)
	b:SetValue(0)
	styled[#styled + 1] = b
	return b
end

ns.StyleBar = StyleBar

-- Setting the texture resets the colour, so always put the colour back.
-- A picked colour lands here too.
-- Three parts drawn on top of a bar follow it, and each sets its function
-- when its file loads: the shield and heal parts (HealPrediction.lua), the
-- resource bar's fight fill (ResourceBar.lua), and the lightning strips
-- (Resource.lua).

function ns.ApplyTexture()
	for _, b in ipairs(styled) do
		if b.colorKey and not b.stateShown then b.shownColor = Color(b.colorKey) end
		if b.shownColor then ns.RepaintBar(b) else ns.PaintTexture(b) end
	end
	if Bars.AnchorPredict then Bars.AnchorPredict() end
	if Bars.RestyleResource then Bars.RestyleResource() end
	if Bars.DressBarArt then Bars.DressBarArt() end
end

-- Player bars live in the body so they hide with the icons. Target bars hang
-- off the anchor, which never hides, so they stay up whenever you have a target.
-- Both cast bars hang off the anchor too (CreateCastSet).
local TARGET_BARS = { targethealth = true, targetpower = true, targetcast = true }

-- Room between bar text and the bar's ends, in pixels.
local TEXT_PAD = 4

-- A text on the plate, not on the bar: a frame above the fill holds it.
-- Level + 1 and + 2 are the shield and heal parts (TICK-0120).
local function TextLayer(b)
	local layer = CreateFrame("Frame", nil, b)
	layer:SetAllPoints()
	layer:SetFrameLevel(b:GetFrameLevel() + 3)
	return layer
end

-- The header, on the line above a health bar. It is mirrored: the number is
-- at the middle of the screen (inner), where you look, and the level and the
-- name start at the outer end. Dead, Ghost or Offline (TICK-0106) takes the
-- number's place. The name ends at the number, cut short.
local function Header(b, inner)
	local outer = inner == "RIGHT" and "LEFT" or "RIGHT"
	local toInner = inner == "RIGHT" and 1 or -1
	b.inner = inner

	b.numbers = ns.SkinText(b.textLayer, "big", inner)
	b.numbers:SetPoint("BOTTOM" .. inner, b, "TOP" .. inner, 0, 3)
	b.state = ns.SkinText(b.textLayer, "name", inner)
	b.state:SetPoint("BOTTOM" .. inner, b, "TOP" .. inner, 0, 4)

	b.level = ns.SkinText(b.textLayer, "name", outer)
	b.level:SetPoint("BOTTOM" .. outer, b, "TOP" .. outer, 0, 4)
	b.level:SetTextColor(unpack(ns.Theme.gold))
	b.name = ns.SkinText(b.textLayer, "name", outer)
	b.name:SetPoint("BOTTOM" .. outer, b.level, "BOTTOM" .. inner, 5 * toInner, 0)
end

-- What ends the name: the number, or the word in its place.
local function PlaceHeader(b)
	local stop = b.stateShown and b.state or b.numbers
	if b.nameStop == stop then return end
	b.nameStop = stop
	local outer = b.inner == "RIGHT" and "LEFT" or "RIGHT"
	local toInner = b.inner == "RIGHT" and 1 or -1
	b.name:ClearAllPoints()
	b.name:SetPoint("BOTTOM" .. outer, b.level, "BOTTOM" .. b.inner, 5 * toInner, 0)
	b.name:SetPoint(b.inner, stop, outer, -6 * toInner, 0)
end
Bars.PlaceHeader = PlaceHeader

-- The words on the target's health bar. A mark that is off takes no room.
-- The anchors change only when a mark comes or goes.
local function PlaceTargetText(b)
	PlaceHeader(b)
	local state = (b.pvpShown and "p" or "-") .. (b.rankShown and "r" or "-")
	if b.textPlaced == state then return end
	b.textPlaced = state

	b.rank:ClearAllPoints()
	if b.pvpShown then
		b.rank:SetPoint("RIGHT", b.pvp, "LEFT", -3, 0)
	else
		b.rank:SetPoint("RIGHT", b, "RIGHT", -TEXT_PAD, 0)
	end
	b.info:ClearAllPoints()
	b.info:SetPoint("RIGHT", b.rank, "LEFT", b.rankShown and -5 or 0, 0)
	b.info:SetPoint("LEFT", b, "LEFT", TEXT_PAD, 0)
end
Bars.PlaceTargetText = PlaceTargetText

local function CreateBar(key)
	local parent = TARGET_BARS[key] and HUDini or HUDini.body
	local b = CreateFrame("StatusBar", "HUDiniBar_" .. key, parent)
	-- Power and the target bars change colour as you play, see UpdateBars.
	local dynamic = (key == "targethealth" or key == "power" or key == "targetpower")
	-- Mana in forms (TICK-0107) wears the mana color, picker and all.
	local colorKey = (key == "druidmana") and "mana" or key
	-- The target's bars are mirrored: they fill from the right.
	StyleBar(b, (not dynamic) and colorKey or nil, TARGET_BARS[key], key)

	b.backdrop = b:CreateTexture(nil, "BACKGROUND")
	b.backdrop:SetPoint("TOPLEFT", -1, 1)
	b.backdrop:SetPoint("BOTTOMRIGHT", 1, -1)
	b.backdrop:SetColorTexture(unpack(ns.Theme.barBack))

	if key == "health" then
		-- The damage trail: a sibling one frame level down, so the health fill
		-- draws over it. It carries the backdrop, since the health bar's own
		-- would cover it. It shows and hides with the health bar.
		local trail = CreateFrame("StatusBar", "HUDiniBar_trail", parent)
		StyleBar(trail, "trail", nil, "health")
		trail:SetAllPoints(b)
		b:SetFrameLevel(trail:GetFrameLevel() + 1)

		trail.backdrop = trail:CreateTexture(nil, "BACKGROUND")
		trail.backdrop:SetPoint("TOPLEFT", -1, 1)
		trail.backdrop:SetPoint("BOTTOMRIGHT", 1, -1)
		trail.backdrop:SetColorTexture(unpack(ns.Theme.barBack))
		b.backdrop:Hide()

		b:HookScript("OnShow", function() trail:Show() end)
		b:HookScript("OnHide", function() trail:Hide() end)
		trail:Hide()
		b.trail = trail

		b.textLayer = TextLayer(b)
		Header(b, "RIGHT")
		-- Your PvP mark, inside the bar's outer end, over the fill.
		b.pvp = b.textLayer:CreateTexture(nil, "OVERLAY")
		b.pvp:SetPoint("LEFT", b, "LEFT", 3, 0)
		b.pvp:Hide()
	end

	if key == "power" or key == "targetpower" then
		-- The power number at the middle (TICK-0102), above the fill. The
		-- cast bar rides on top (LayoutBars), and hides the number while it
		-- shows (UpdatePowerNumbers). The target's power bar is built the
		-- same way, for the target's power and cast (TICK-0126).
		-- The target's layer hangs off the anchor, not the bar: with Target
		-- power off the bar is hidden, but its slot still shows the
		-- target's cast, and the cast's words must draw. The number stays
		-- empty then (powerShown), and the words show only with the cast.
		b.textLayer = CreateFrame("Frame", nil, key == "targetpower" and parent or b)
		b.textLayer:SetAllPoints(b)
		b.textLayer:SetFrameLevel(b:GetFrameLevel() + 1)
		b.numbers = ns.SkinText(b.textLayer, "tiny")
		b.numbers:SetPoint("LEFT", b, "LEFT", TEXT_PAD, 0)
		b.numbers:SetPoint("RIGHT", b, "RIGHT", -TEXT_PAD, 0)

		-- The cast's words (TICK-0122): the spell name at the left, the
		-- time left at the right, and Failed or Interrupted at the middle
		-- when your cast does not finish. They are here, not on the cast
		-- bar: the cast bar is see-through, and on this layer, which
		-- LayoutBars puts above it, they read at full strength. They show
		-- only while the cast bar shows (ShowCastWords).
		-- Yours get a layer of their own that hangs off the anchor, as your
		-- cast bar does (TICK-0283): out of a fight the body can be hidden
		-- while you cast, and the words must draw with the bar. Your power
		-- number stays on the bar's layer and hides with the body. The
		-- target's layer hangs off the anchor already.
		local words = b.textLayer
		if key == "power" then
			words = CreateFrame("Frame", nil, HUDini)
			words:SetAllPoints(b)
			words:SetFrameLevel(b:GetFrameLevel() + 1)
		end
		b.castLayer = words
		b.castTime = ns.SkinText(words, "cast")
		b.castTime:SetPoint("RIGHT", b, "RIGHT", -TEXT_PAD, 0)
		b.castTime:SetJustifyH("RIGHT")
		-- On a dark end of the bar: white on the yellow of a cast you can
		-- interrupt is hard to read.
		b.castDark = words:CreateTexture(nil, "ARTWORK")
		b.castDark:SetColorTexture(0, 0, 0, 0.5)
		b.castDark:SetPoint("TOPRIGHT", b)
		b.castDark:SetPoint("BOTTOMRIGHT", b)
		b.castDark:SetPoint("LEFT", b.castTime, "LEFT", -4, 0)
		b.castDark:Hide()
		b.castName = ns.SkinText(words, "cast")
		b.castName:SetPoint("LEFT", b, "LEFT", TEXT_PAD, 0)
		b.castName:SetPoint("RIGHT", b.castTime, "LEFT", -5, 0)
		b.castName:SetJustifyH("LEFT")
		b.castWord = ns.SkinText(words, "cast")
		b.castWord:SetPoint("CENTER", b, "CENTER", 0, 0)
		b.castTime:Hide()
		b.castName:Hide()
		b.castWord:Hide()
	end

	if key == "targethealth" then
		b.textLayer = TextLayer(b)
		Header(b, "LEFT")

		-- On the bar, from its outer end: the PvP mark, the rank (Elite,
		-- Rare, Boss: TICK-0097), then <Guild> Class for a player, or
		-- <Title> and creature type for an NPC.
		b.pvp = b.textLayer:CreateTexture(nil, "OVERLAY")
		b.pvp:SetPoint("RIGHT", b, "RIGHT", -3, 0)
		b.pvp:Hide()
		b.rank = ns.SkinText(b.textLayer, "small", "RIGHT")
		b.info = ns.SkinText(b.textLayer, "small", "RIGHT")
		b.info:SetTextColor(unpack(ns.Theme.softText))
	end

	b:Hide()
	return b
end

local function GetBar(key)
	if not bars[key] then bars[key] = CreateBar(key) end
	return bars[key]
end

ns.GetBar = GetBar
