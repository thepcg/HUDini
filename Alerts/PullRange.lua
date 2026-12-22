--[[--------------------------------------------------------------------------
	HUDini - Pull range
----------------------------------------------------------------------------]]

local ADDON, ns = ...

local Plain = ns.Plain
local InCombat = ns.InCombat
local Alerts = ns.Alerts
local ItemType, Known, PlayAlertSound, SaysNo = ns.SpellItemType, ns.KnownSpell, ns.PlayClassAlertSound, Alerts.SaysNo

--------------------------------------------------------------------------------
-- The pull spell's range sounds (TICK-0264, D-055)
--
-- You pick one pull spell for your class on the Alerts page: a spell
-- you know that you cast on an enemy from range (ns.PullSpellChoices).
-- Out of a fight, alive and off a taxi, with a living attackable target,
-- one sound plays as the target comes into that spell's range, and another
-- as it goes out. Walking into range fires no event, so a slow ticker asks
-- the game while it can matter, and stops itself. The first answer after a
-- new target, a fight's start or end, a new pick, or a stop only sets where
-- the target is: no sound. A new answer counts only when two ticks in a row
-- give it, so a target at the edge of the range plays nothing. An answer
-- the game does not give (nil, or a secret) changes nothing.
-- A spell with a dead zone close in (a minimum range: a Hunter's shots, a
-- Warrior's Charge) is in the list (TICK-0282). Inside that dead zone the
-- game answers "not in range", as its own action button shows it red, so
-- walking too close plays the out of range sound, after the same two-tick
-- hold: the shot cannot be cast there.
-- Saved per class by name (ns.ClassDB().pullSpell), as the rest of HUDini
-- keeps spells: one name covers every rank. A spell you no longer know
-- counts as None.
--------------------------------------------------------------------------------

-- Within this many yards a spell is a melee strike, not a pull. (Not the
-- game's MELEE_RANGE, which is the tooltip text "Melee Range".)
local MELEE_YARDS = 5

-- true or false, or nil when the game does not say. An old API gives 1 or
-- nil, 0 for false.
local function RangeAnswer(fn, ...)
	if type(fn) ~= "function" then return nil end
	local ok, v = pcall(fn, ...)
	if not ok then return nil end
	v = Plain(v)
	if v == true or v == 1 then return true end
	if v == false or v == 0 then return false end
	return nil
end

-- What the spell's tooltip says of its reach (TICK-0282). true: a line
-- reads the game's own "Melee Range" (_G.MELEE_RANGE, in the client's
-- language), on its left or its right side. false: every line reads, and
-- none says so. nil when the game will not say: no tooltip API or no
-- MELEE_RANGE text, no lines, or a line it hides (a secret, never a match).
local function MeleeTooltip(id)
	local melee = _G.MELEE_RANGE -- the game's own text, never a secret
	local tip = _G.C_TooltipInfo
	if type(melee) ~= "string" or melee == "" or not (tip and tip.GetSpellByID) then return nil end
	local ok, data = pcall(tip.GetSpellByID, id)
	if not (ok and type(data) == "table") then return nil end
	local okLines, rows = pcall(function() return data.lines end)
	if not (okLines and type(rows) == "table") or #rows == 0 then return nil end
	local hidden = false
	for _, row in ipairs(rows) do
		local okRow, left, right = pcall(function() return row.leftText, row.rightText end)
		if not okRow or ns.IsSecret(left) or ns.IsSecret(right) then
			hidden = true
		elseif left == melee or right == melee then
			return true
		end
	end
	if hidden then return nil end
	return false
end

-- A spell you cast on an enemy from range: harmful, no melee strike, and
-- its reach past a melee strike's. A dead zone close in (a minimum range)
-- is fine: see the block comment. A melee strike: its tooltip says Melee
-- Range, or its reach is 1 to 5 yards, or its reach is 0 and the game
-- shows no tooltip to say otherwise. A reach of 0 with a tooltip that is
-- not melee (a Fire Blast), or a reach the game hides, falls back to "has
-- a range".
local function PullSpell(id)
	if RangeAnswer(C_Spell.IsSpellHarmful or _G.IsHarmfulSpell, id) ~= true then return false end
	local okTip, melee = pcall(MeleeTooltip, id)
	if not okTip then melee = nil end
	if melee then return false end
	local ok, info = pcall(C_Spell.GetSpellInfo, id)
	info = ok and type(info) == "table" and info or nil
	local reach = info and Plain(info.maxRange) or nil
	if type(reach) == "number" and reach ~= 0 then return reach > MELEE_YARDS end
	if reach == 0 and melee == nil then return false end
	return RangeAnswer(C_Spell.SpellHasRange or _G.SpellHasRange, id) == true
end

-- The class file's names never offered as a pull spell (notPull): a
-- harmful spell with a reach that starts no fight, such as Tame Beast.
local function NotPull()
	local set = {}
	local list = ns.ClassDefault("notPull")
	for _, name in ipairs(type(list) == "table" and list or {}) do
		if type(name) == "string" and name ~= "" then set[name] = true end
	end
	return set
end

-- A book flag: a secret one counts as set, so the entry is left out.
local function BookFlag(v)
	if ns.IsSecret(v) then return true end
	return v == true
end

-- One book entry: its ID and name when it is a pull spell, else nil.
local function BookPull(info, spellType)
	if Plain(info.itemType) ~= spellType then return nil end
	if BookFlag(info.isPassive) or BookFlag(info.isOffSpec) then return nil end
	local id, name = Plain(info.spellID), Plain(info.name)
	if type(id) ~= "number" or id <= 0 or type(name) ~= "string" or name == "" then return nil end
	if not PullSpell(id) then return nil end
	return id, name
end

-- The spells for the Pull spell drop-down: { id = , name = } for each
-- spell in your book that you cast on an enemy from range, A to Z, each
-- name once, none of the class file's notPull. Read at each call; an entry
-- the game hides is left out.
function ns.PullSpellChoices()
	local out, seen, notPull = {}, {}, NotPull()
	local book = _G.C_SpellBook
	if not (book and book.GetNumSpellBookSkillLines and book.GetSpellBookSkillLineInfo
		and book.GetSpellBookItemInfo) then
		return out
	end
	local bank = Enum and Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Player or 0
	local spellType = ItemType("Spell", 1) -- locale: skip an enum key
	local ok, lines = pcall(book.GetNumSpellBookSkillLines)
	lines = ok and Plain(lines) or nil
	if type(lines) ~= "number" then return out end
	for l = 1, lines do
		local okLine, line = pcall(book.GetSpellBookSkillLineInfo, l)
		local offset = okLine and type(line) == "table" and Plain(line.itemIndexOffset) or nil
		local count = okLine and type(line) == "table" and Plain(line.numSpellBookItems) or nil
		if type(offset) == "number" and type(count) == "number"
			and not (BookFlag(line.isGuild) or BookFlag(line.shouldHide)) then
			for i = offset + 1, offset + count do
				local okItem, info = pcall(book.GetSpellBookItemInfo, i, bank)
				if okItem and type(info) == "table" then
					local okRead, id, name = pcall(BookPull, info, spellType)
					if okRead and id and not seen[name] and not notPull[name] then
						seen[name] = true
						out[#out + 1] = { id = id, name = name }
					end
				end
			end
		end
	end
	table.sort(out, function(a, b) return a.name < b.name end)
	return out
end

-- The saved name, or nil for None. The first build of this saved a spell
-- ID: it reads as that spell's name.
local function SavedPull()
	local v = ns.ClassDB().pullSpell
	if type(v) == "number" then
		local ok, name = pcall(C_Spell.GetSpellName, v)
		v = ok and Plain(name) or nil
	end
	if type(v) ~= "string" or v == "" then return nil end
	return v
end

-- The pull spell's ID (the rank you know) and name, or nil for None and
-- for a spell you do not know.
function ns.GetPullSpell()
	if not HUDiniDB then return nil end
	local name = SavedPull()
	local id = name and Known(name)
	if not id then return nil end
	return id, name
end

local pullState   -- true in range, false out of range, nil: not asked yet
local pullPending -- a new answer seen on one tick, waiting for a second

local function PullWanted()
	return (not Alerts.samples and ns.GetPullSpell() ~= nil and not InCombat()
		and SaysNo(UnitIsDeadOrGhost, "player") and SaysNo(_G.UnitOnTaxi, "player")
		and UnitExists("target") and Plain(UnitCanAttack("player", "target")) == true
		and Plain(UnitIsDeadOrGhost("target")) == false) and true or false
end

local function PullForget()
	pullState, pullPending = nil, nil
end

local pullTicker
local function PullCheck()
	if not PullWanted() then
		PullForget()
		pullTicker:Set(false)
		return
	end
	local inRange = RangeAnswer(C_Spell.IsSpellInRange, ns.GetPullSpell(), "target")
	if inRange == nil then return end
	if pullState == nil then
		pullState, pullPending = inRange, nil
	elseif inRange == pullState then
		pullPending = nil
	elseif pullPending ~= inRange then
		pullPending = inRange
	else
		pullState, pullPending = inRange, nil
		PlayAlertSound(inRange and "soundPullIn" or "soundPullOut")
	end
end
pullTicker = ns.Ticker(0.25, PullCheck)

-- A new target, a fight's start or end, death, a taxi, a new pick: the
-- next answer only sets where the target is.
local function PullRestart()
	PullForget()
	PullCheck()
	pullTicker:Set(PullWanted())
end

-- A spell name, or nil, "" or false for None. True if it changed.
function ns.SetPullSpell(name)
	if not HUDiniDB then return false end
	if name == "" or name == false then name = nil end
	if name ~= nil and type(name) ~= "string" then return false end
	if ns.ClassDB().pullSpell == name then return false end
	ns.ClassDB().pullSpell = name
	PullRestart()
	return true
end

local pullEvents = CreateFrame("Frame")
for _, event in ipairs({ "PLAYER_TARGET_CHANGED", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED",
	"PLAYER_DEAD", "PLAYER_ALIVE", "PLAYER_UNGHOST", "PLAYER_CONTROL_LOST", "PLAYER_CONTROL_GAINED" }) do
	pcall(pullEvents.RegisterEvent, pullEvents, event)
end
pullEvents:SetScript("OnEvent", PullRestart)

-- A stop forgets where the target was, so the next start plays nothing
-- for it (a duel's end and the next duel).
function ns.UpdatePullTicker()
	local on = PullWanted()
	if not on then PullForget() end
	pullTicker:Set(on)
end


Alerts.OnUpdate(ns.UpdatePullTicker)
