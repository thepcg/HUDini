--[[--------------------------------------------------------------------------
	HUDini - Resource art

	The tick marks on the class resource bar, and Lightning Shield's look.
----------------------------------------------------------------------------]]

local ADDON, ns = ...

local Bars = ns.Bars

-- Tick marks that split the resource bar into one segment per pip. They
-- sit on a layer above the game's fill of the bar in a fight (TICK-0220).
local resourceTicks = {}
local RES_TICK_LEVEL = 8 -- above the bar: over the fight fill's container (+1) and its button

-- Lightning Shield's look (TICK-0221): one lightning strip per charge, in
-- place of the fill's color. Over a StatusBar's fill, a frame that clips
-- its children runs from the bar's left end to the right end of the fill
-- texture, and holds one strip per segment, each stretched to its segment.
-- The game moves the fill's end with the count, secret or not, so the
-- strips of the charges you have show and the rest are cut off: Lua never
-- reads the count. A charge that is off shows the bar's dark backdrop.
-- The fill itself goes see-through (its texture's alpha, which a new
-- color leaves alone), so only the strips show.
local LIGHTNING_ART = "Interface\\AddOns\\" .. ADDON .. "\\Media\\LightningSegment"
local LIGHTNING_ID = 324 -- the ID Classes\Shaman.lua gives Lightning Shield

-- True for Lightning Shield: the client's own name for its ID, as the
-- class file's name becomes on any client (Spells/). /hud debug ids
-- checks the ID. The name is kept once it reads plain, so a name made
-- secret in a fight does not change the look.
local lightningName
local function IsLightning(r)
	local aura = r and r.aura
	if type(aura) ~= "string" then return false end
	if not lightningName and C_Spell and C_Spell.GetSpellName then
		local ok, name = pcall(C_Spell.GetSpellName, LIGHTNING_ID)
		if ok and not ns.IsSecret(name) and type(name) == "string" then lightningName = name end
	end
	return lightningName == aura
end
Bars.IsLightning = IsLightning

-- Put the strips on a fill (DressArt): made on first need, cut at the fill
-- texture's end, one per segment; none with the look off.
local function BuildArt(fill, art, on, width, count, tex)
	if not art.clip then
		art.clip = CreateFrame("Frame", nil, fill)
		art.clip:SetClipsChildren(true)
	end
	if not (on and tex) then
		art.clip:Hide()
		return
	end
	art.clip:ClearAllPoints()
	art.clip:SetPoint("TOPLEFT", fill, "TOPLEFT")
	art.clip:SetPoint("BOTTOMRIGHT", tex, "BOTTOMRIGHT")
	for i = 1, count do
		local strip = art.strips[i]
		if not strip then
			strip = art.clip:CreateTexture(nil, "ARTWORK")
			strip:SetTexture(LIGHTNING_ART)
			art.strips[i] = strip
		end
		strip:ClearAllPoints()
		strip:SetPoint("TOPLEFT", fill, "TOPLEFT", math.floor(width * (i - 1) / count + 0.5), 0)
		strip:SetPoint("BOTTOMRIGHT", fill, "BOTTOMLEFT", math.floor(width * i / count + 0.5), 0)
		strip:Show()
	end
	for i = count + 1, #art.strips do
		art.strips[i]:Hide()
	end
	art.clip:Show()
end

-- Give a fill its look, in fill.art: the strips over it when on, else
-- none and the fill as before. width is the bar's width; with none known
-- yet, nothing changes. Done again only when the look, the width, the
-- pips or the fill texture changed. Every call on the fill is in a pcall:
-- the game's fill in a fight (TICK-0220) may be closed to addons. On a
-- refusal that fill keeps its color fill, with no strips, until /reload.
local function DressArt(fill, on, width, count)
	if not fill or fill.artRefused then return end
	local art = fill.art
	if not on and not art then return end
	if on and not width then return end
	local got, tex = pcall(fill.GetStatusBarTexture, fill)
	if not got then
		fill.artRefused = true
		return
	end
	if art and art.on == on and art.width == width and art.count == count and art.tex == tex then return end
	if not art then
		art = { strips = {} }
		fill.art = art
	end
	if pcall(BuildArt, fill, art, on, width, count, tex) then
		art.on, art.width, art.count, art.tex = on, width, count, tex
		if tex then pcall(tex.SetAlpha, tex, on and 0 or 1) end
	else
		fill.artRefused = true
		if art.clip then pcall(art.clip.Hide, art.clip) end
		if tex then pcall(tex.SetAlpha, tex, 1) end
	end
end
Bars.DressArt = DressArt

local function LayoutResourceTicks(bar, width, height, count)
	if not bar.tickLayer then
		bar.tickLayer = CreateFrame("Frame", nil, bar)
		bar.tickLayer:SetAllPoints(bar)
	end
	bar.tickLayer:SetFrameLevel(bar:GetFrameLevel() + RES_TICK_LEVEL)
	for i = 1, count - 1 do
		local tick = resourceTicks[i]
		if not tick then
			tick = bar.tickLayer:CreateTexture(nil, "OVERLAY")
			tick:SetColorTexture(unpack(ns.Theme.barBack))
			resourceTicks[i] = tick
		end
		tick:ClearAllPoints()
		tick:SetSize(1, height)
		tick:SetPoint("LEFT", bar, "LEFT", math.floor(width * i / count + 0.5), 0)
		tick:Show()
	end

	for i = count, #resourceTicks do
		resourceTicks[i]:Hide()
	end
end
Bars.LayoutResourceTicks = LayoutResourceTicks
