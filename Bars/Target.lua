--[[--------------------------------------------------------------------------
	HUDini - Target text

	The target's name and info line, and the rank and PvP marks.
----------------------------------------------------------------------------]]

local ADDON, ns = ...

local Text = ns.Text
local Plain = ns.Plain
local IsSecret = ns.IsSecret
local Bars = ns.Bars
local Ask, GetBar, PlaceTargetText = Bars.Ask, ns.GetBar, Bars.PlaceTargetText

--------------------------------------------------------------------------------
-- Target text
--
-- Forever gives players a first and a last name. UnitFullName hands the
-- surname back in the slot Retail uses for the realm: "Offroad", "Hunt".
--
-- Any piece can come back secret when the game hides the unit's identity.
-- Plain pieces get joined and tested. A secret one is passed straight to
-- SetText on its own, or dropped, and never read.
--------------------------------------------------------------------------------

-- "Level %s" -> "Level". Line 2 of an NPC tooltip is its title, unless the
-- NPC has none and the level line moves up.
local LEVEL_PREFIX = ((TOOLTIP_UNIT_LEVEL or "Level %s"):match("^(.-)%s*%%") or "Level") -- locale: skip the game's tooltip text

local function NpcTitle()
	if not (C_TooltipInfo and C_TooltipInfo.GetUnit) then return nil end
	local ok, data = pcall(C_TooltipInfo.GetUnit, "target")
	if not ok or not data or not data.lines then return nil end

	local line = data.lines[2]
	local text = line and Plain(line.leftText)
	if not text or text == "" then return nil end
	if LEVEL_PREFIX ~= "" and text:sub(1, #LEVEL_PREFIX) == LEVEL_PREFIX then return nil end
	return text
end

local function PlayerInfo()
	local guild = Plain(GetGuildInfo("target"))
	local className, classFile = UnitClass("target")
	className, classFile = Plain(className), Plain(classFile)

	local parts = {}
	if guild and guild ~= "" then parts[#parts + 1] = "<" .. guild .. ">" end
	if className then
		local c = classFile and RAID_CLASS_COLORS and RAID_CLASS_COLORS[classFile]
		parts[#parts + 1] = (c and c.colorStr) and ("|c" .. c.colorStr .. className .. "|r") or className
	end
	return table.concat(parts, " ")
end

-- The creature type "Not specified" in the client's language: type ID 10
-- (TICK-0024). enUS when the client will not say. A secret name is
-- not kept: the next call asks again.
local notSpecified
local function NotSpecified()
	if notSpecified then return notSpecified end
	local info = C_CreatureInfo and C_CreatureInfo.GetCreatureTypeInfo
	local ok, data = false, nil
	if info then ok, data = pcall(info, 10) end
	local name = ok and type(data) == "table" and Plain(data.name) or nil
	if type(name) == "string" and name ~= "" then notSpecified = name end
	return notSpecified or "Not specified" -- locale: skip the game's name
end

--------------------------------------------------------------------------------
-- Marks: the rank after the target's level, and a PvP mark (TICK-0097)
--
-- Each value is asked in a pcall and passed through Plain(). The 12.x API
-- docs flag UnitIsPVP secret when the unit's identity is restricted; the
-- others have no flag, but a missing flag is no promise. A secret, a throw
-- or a missing API draws no mark. Only plain values are compared.
--------------------------------------------------------------------------------

local SILVER = { 0.75, 0.80, 0.95 }
local GOLD   = ns.Theme.gold
local RED    = { 1.00, 0.30, 0.30 }

-- The target's rank as its text and color, or nil: a normal, trivial or
-- minus mob, a player, or a value the game keeps secret. A boss is one by
-- UnitIsBossMob (dungeon bosses) or by "worldboss".
function ns.TargetRank()
	local c = Ask(UnitClassification, "target")
	if Ask(UnitIsBossMob, "target") == true or c == "worldboss" then return Text("bars.rank.boss"), RED end
	if c == "rareelite" then return Text("bars.rank.rareelite"), SILVER end
	if c == "elite" then return Text("bars.rank.elite"), GOLD end
	if c == "rare" then return Text("bars.rank.rare"), SILVER end
	return nil
end

-- The game's own small PvP marks on Forever (its UnitFramePvPIndicatorStyle).
local PVP_ATLAS = {
	Horde    = "UI-HUD-UnitFrame-SmallCircle-Horde", -- locale: skip the game's atlas name
	Alliance = "UI-HUD-UnitFrame-SmallCircle-Alliance", -- locale: skip the game's atlas name
}
local FFA_ATLAS = "UI-HUD-UnitFrame-Player-PVP-FFAIcon" -- locale: skip the game's atlas name

-- The atlas of the unit's PvP mark, or nil: not flagged, no faction
-- (Neutral), or not known. Free-for-all first, as the game's frame does.
function ns.PvPAtlas(unit)
	if Ask(UnitIsPVPFreeForAll, unit) == true then return FFA_ATLAS end
	if Ask(UnitIsPVP, unit) ~= true then return nil end
	local faction = Ask(UnitFactionGroup, unit)
	return type(faction) == "string" and PVP_ATLAS[faction] or nil
end

-- A mark a little smaller than the bar is tall, 8 to 18 pixels.
local function MarkSize(bar)
	local h = bar:GetHeight()
	if type(h) ~= "number" or h <= 0 then h = 30 end
	return math.max(8, math.min(18, math.floor(h * 0.75 + 0.5)))
end

-- False only when the client says it has no such atlas. SetAtlas fails
-- silently on an unknown name, and the level would move right of an empty
-- gap. With no C_Texture.GetAtlasInfo, trust SetAtlas.
local function HasAtlas(name)
	local api = C_Texture and C_Texture.GetAtlasInfo
	if type(api) ~= "function" then return true end
	local ok, info = pcall(api, name)
	return ok and info ~= nil
end

local function ShowPvP(bar, atlas)
	local tex = bar.pvp
	if atlas and tex.atlas ~= atlas then
		-- An atlas the client lacks shows nothing, not a green box.
		tex.atlas = HasAtlas(atlas) and pcall(tex.SetAtlas, tex, atlas) and atlas or nil
		atlas = tex.atlas
	end
	if atlas then
		local size = MarkSize(bar)
		tex:SetSize(size, size)
		tex:Show()
	else
		tex:Hide()
	end
	bar.pvpShown = atlas ~= nil
end

-- Your header: your level and your name, and your PvP mark on the bar.
function ns.UpdatePlayerMarks()
	local db, bar = HUDiniDB, GetBar("health")
	pcall(bar.level.SetText, bar.level, UnitLevel("player"))
	pcall(bar.name.SetText, bar.name, (UnitName("player")))
	Bars.PlaceHeader(bar)
	ShowPvP(bar, db and db.showPvPMark and ns.PvPAtlas("player") or nil)
end

-- With no target both marks go, so a sample (test mode) shows none.
local function UpdateTargetMarks(bar)
	local db = HUDiniDB
	local there = db and UnitExists("target")
	local text, color
	if there and db.showRankMark then text, color = ns.TargetRank() end
	if text then
		bar.rank:SetText(text)
		bar.rank:SetTextColor(color[1], color[2], color[3])
	else
		bar.rank:SetText("")
	end
	bar.rankShown = text ~= nil

	local atlas
	if there and db.showPvPMark and Ask(UnitIsPlayer, "target") == true then
		atlas = ns.PvPAtlas("target")
	end
	ShowPvP(bar, atlas)
	PlaceTargetText(bar)
end

-- The target's level in the game's difficulty color (TICK-0101): grey (no
-- XP), green, yellow, orange, red. The game's own target frame does the
-- same, and only for a target you can attack (Blizzard_UnitFrame
-- TargetFrame.lua: C_PlayerInfo.GetContentDifficultyCreatureForPlayer, then
-- GetDifficultyColor). Gold for anyone else, for a battle pet (as the game's
-- frame does), for a boss's "??", with the switch off, and for any answer
-- that is secret, missing or throws. The game's yellow (Fair) is this gold.
local function LevelColor(level)
	local db = HUDiniDB
	if not (db and db.colorTargetLevel) then return GOLD end
	local plain = Plain(level)
	if type(plain) ~= "number" or plain <= 0 then return GOLD end
	if not Ask(UnitCanAttack, "player", "target") then return GOLD end
	if Ask(_G.UnitIsWildBattlePet, "target") or Ask(_G.UnitIsBattlePetCompanion, "target") then
		return GOLD
	end
	local info = _G.C_PlayerInfo
	local difficulty = Ask(info and info.GetContentDifficultyCreatureForPlayer, "target")
	if difficulty == nil then return GOLD end
	local ok, color = pcall(_G.GetDifficultyColor, difficulty)
	if not ok or type(color) ~= "table" or IsSecret(color) then return GOLD end
	local r, g, b = Plain(color.r), Plain(color.g), Plain(color.b)
	if type(r) ~= "number" or type(g) ~= "number" or type(b) ~= "number" then return GOLD end
	return { r, g, b }
end

-- The level the game's own target frame shows: the effective level, which a
-- zone that scales levels or party sync can raise or lower (TICK-0111;
-- Blizzard_UnitFrame Mainline TargetFrame.lua CheckLevel, which Forever
-- loads). UnitLevel when the effective level is secret, missing or throws.
local function TargetLevel()
	local level = Ask(_G.UnitEffectiveLevel, "target")
	if type(level) == "number" then return level end
	return UnitLevel("target")
end

function ns.UpdateTargetText()
	local bar = GetBar("targethealth")
	UpdateTargetMarks(bar)
	if not UnitExists("target") then return end

	local isPlayer = Plain(UnitIsPlayer("target"))

	local first, last
	if isPlayer then
		first, last = UnitFullName("target")
	else
		first = UnitName("target")
	end

	if IsSecret(first) or IsSecret(last) then
		pcall(bar.name.SetText, bar.name, first)
	elseif last and last ~= "" then
		bar.name:SetText(first .. " " .. last)
	else
		bar.name:SetText(first or "")
	end

	-- A boss's level is -1, which the game draws as a skull: "??" here.
	local level = TargetLevel()
	local color = LevelColor(level)
	if Plain(level) == -1 then level = "??" end
	pcall(bar.level.SetText, bar.level, level)
	bar.level:SetTextColor(color[1], color[2], color[3])

	if isPlayer then
		local info = PlayerInfo()
		bar.info:SetText(info)
		PlaceTargetText(bar)
		return
	end

	-- Title for anyone who has one. Creature type (Undead, Beast...) only for
	-- things you can attack; on a friendly NPC it is almost always Humanoid.
	local parts = {}
	local title = NpcTitle()
	if title then parts[#parts + 1] = "<" .. title .. ">" end
	if Plain(UnitCanAttack("player", "target")) then
		-- "Not specified" tells you nothing, so it shows nothing: the
		-- client's name for it, and the enUS one too.
		local kind = Plain(UnitCreatureType("target"))
		if kind and kind ~= "" and kind ~= NotSpecified() and kind ~= "Not specified" then parts[#parts + 1] = kind end -- locale: skip the game's name
	end
	bar.info:SetText(table.concat(parts, "  "))
	PlaceTargetText(bar)
end
