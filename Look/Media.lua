--[[--------------------------------------------------------------------------
	HUDini - Media

	The bar textures and fonts a player can pick, and the font every bar text
	wears.

	A short built-in list each, plus every one LibSharedMedia knows about
	when another addon has loaded it.
----------------------------------------------------------------------------]]

local ADDON, ns = ...

local Text = ns.Text

--------------------------------------------------------------------------------
-- Texture picker
--
-- A short built-in list, plus every statusbar texture LibSharedMedia knows
-- about when another addon has loaded it.
--------------------------------------------------------------------------------

local BUILTIN_TEXTURES = {
	{ key = "hudini",   label = Text("bars.texture.hudini"),   path = "Interface\\AddOns\\" .. ADDON .. "\\Media\\Fill" },
	{ key = "blizzard", label = Text("bars.texture.blizzard"), path = "Interface\\TargetingFrame\\UI-StatusBar" },
	{ key = "flat",     label = Text("bars.texture.flat"),               path = "Interface\\Buttons\\WHITE8X8" },
	{ key = "solid",    label = Text("bars.texture.solid"),              path = "Interface\\ChatFrame\\ChatFrameBackground" },
	{ key = "smooth",   label = Text("bars.texture.smooth"),             path = "Interface\\RaidFrame\\Raid-Bar-Hp-Fill" },
	{ key = "banded",   label = Text("bars.texture.banded"),             path = "Interface\\PVPFrame\\UI-PVP-Progress-Bar" },
}

local BUILTIN_BY_KEY = {}
for _, t in ipairs(BUILTIN_TEXTURES) do BUILTIN_BY_KEY[t.key] = t end

local DEFAULT_TEXTURE = BUILTIN_BY_KEY.hudini.path

local function SharedMedia()
	if not LibStub then return nil end
	local ok, lib = pcall(LibStub, "LibSharedMedia-3.0", true)
	if ok then return lib end
	return nil
end

-- A texture key (built-in or LibSharedMedia) to its path.
function ns.TexturePathFor(key)

	local builtin = BUILTIN_BY_KEY[key]
	if builtin then return builtin.path end

	local lsm = SharedMedia()
	if lsm then
		local ok, path = pcall(lsm.Fetch, lsm, "statusbar", key, true)
		if ok and path then return path end
	end

	return DEFAULT_TEXTURE
end

-- The saved setting's texture path.
function ns.BarTexturePath()
	return ns.TexturePathFor(HUDiniDB and HUDiniDB.barTexture or "hudini")
end

-- {key, label} pairs for the options dropdown.
function ns.BarTextureList()
	local list = {}
	for _, t in ipairs(BUILTIN_TEXTURES) do
		list[#list + 1] = { key = t.key, label = t.label }
	end

	local lsm = SharedMedia()
	if lsm then
		local ok, names = pcall(lsm.List, lsm, "statusbar")
		if ok and names then
			for _, name in ipairs(names) do
				if not BUILTIN_BY_KEY[name] then
					list[#list + 1] = { key = name, label = name }
				end
			end
		end
	end

	return list
end

--------------------------------------------------------------------------------
-- Font picker
--
-- Same shape as the texture picker: a few fonts every client ships, the Fira
-- family shipped in Fonts/ (SIL Open Font License, see Fonts/OFL-*.txt), and
-- every font LibSharedMedia knows about.
--------------------------------------------------------------------------------

local DEFAULT_FONT = STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"

local FONT_DIR = "Interface\\AddOns\\" .. ADDON .. "\\Fonts\\"

local BUILTIN_FONTS = {
	{ key = "default",    label = Text("bars.font.default"),   path = DEFAULT_FONT },
	-- locale: skip font names
	{ key = "arialn",     label = "Arial Narrow",           path = "Fonts\\ARIALN.TTF" },
	{ key = "morpheus",   label = "Morpheus",               path = "Fonts\\MORPHEUS.TTF" },
	{ key = "skurri",     label = "Skurri",                 path = "Fonts\\SKURRI.TTF" },
	{ key = "firasans",   label = "Fira Sans",              path = FONT_DIR .. "FiraSans-Regular.ttf" },
	{ key = "firasanssb", label = "Fira Sans SemiBold",     path = FONT_DIR .. "FiraSans-SemiBold.ttf" },
	{ key = "firacond",   label = "Fira Sans Condensed",    path = FONT_DIR .. "FiraSansCondensed-Regular.ttf" },
	{ key = "firacondsb", label = "Fira Sans Condensed SemiBold", path = FONT_DIR .. "FiraSansCondensed-SemiBold.ttf" },
	{ key = "firacode",   label = "Fira Code",              path = FONT_DIR .. "FiraCode-Regular.ttf" },
	-- locale: end
}

local FONT_BY_KEY = {}
for _, f in ipairs(BUILTIN_FONTS) do FONT_BY_KEY[f.key] = f end

-- A font key (built-in or LibSharedMedia) to its path.
function ns.FontPathFor(key)

	local builtin = FONT_BY_KEY[key]
	if builtin then return builtin.path end

	local lsm = SharedMedia()
	if lsm then
		local ok, path = pcall(lsm.Fetch, lsm, "font", key, true)
		if ok and path then return path end
	end

	return DEFAULT_FONT
end

-- The saved setting's font path.
function ns.BarFontPath()
	return ns.FontPathFor(HUDiniDB and HUDiniDB.barFont or "default")
end

-- {key, label} pairs for the options dropdown.
function ns.BarFontList()
	local list = {}
	for _, f in ipairs(BUILTIN_FONTS) do
		list[#list + 1] = { key = f.key, label = f.label }
	end

	local lsm = SharedMedia()
	if lsm then
		local ok, names = pcall(lsm.List, lsm, "font")
		if ok and names then
			for _, name in ipairs(names) do
				if not FONT_BY_KEY[name] then
					list[#list + 1] = { key = name, label = name }
				end
			end
		end
	end

	return list
end

local texts = {}   -- every bar FontString we own, so the font can be swapped

-- step: how much larger or smaller than the saved size (ns.TEXT_STEPS).
local function TrackText(fs, step)
	texts[#texts + 1] = { fs, step or 0 }
	return fs
end

ns.TrackText = TrackText

function ns.ApplyFont()
	local path = ns.BarFontPath()
	local base = HUDiniDB and HUDiniDB.fontSize or 12
	for _, text in ipairs(texts) do
		local fs, size = text[1], math.max(8, base + text[2])
		-- SetFont answers false for a path the client cannot load.
		-- The outline keeps white and gold readable on a yellow or a white
		-- bar, as on the timer bars and in the feed.
		if fs:SetFont(path, size, "OUTLINE") == false then
			fs:SetFont(DEFAULT_FONT, size, "OUTLINE")
		end
		fs:SetShadowOffset(1, -1)
		fs:SetShadowColor(0, 0, 0, 1)
	end
end

-- The same numbers beside a picture, in the bars' font: a small icon stays
-- clear, and the time is a word of its own.
local function PlaceCountdown(cd, point, art, to, x, y)
	ns.SmallCountdown(cd)
	local text = cd.GetCountdownFontString and cd:GetCountdownFontString()
	if not text then return end
	pcall(function()
		text:SetFont(ns.BarFontPath(), 10, "OUTLINE")
		text:ClearAllPoints()
		text:SetPoint(point, art, to, x, y)
		text:SetTextColor(1, 1, 1)
	end)
end

function ns.SideCountdown(cd, art) PlaceCountdown(cd, "LEFT", art, "RIGHT", 2, 0) end

-- The same on the lower edge of a larger picture, so icons can stand close.
function ns.FootCountdown(cd, art) PlaceCountdown(cd, "BOTTOM", art, "BOTTOM", 0, -2) end

-- The game draws a cooldown's numbers at one large size, made for a big
-- button. On a small icon "53m" runs over its neighbors: use the small font.
function ns.SmallCountdown(cd)
	if cd.SetCountdownFont then pcall(cd.SetCountdownFont, cd, "NumberFontNormalSmall") end
end
