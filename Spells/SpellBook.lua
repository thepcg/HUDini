--[[--------------------------------------------------------------------------
	HUDini - Spellbook

	Every spell you learned that has a cooldown.
----------------------------------------------------------------------------]]

local ADDON, ns = ...


-- Every spell you learned with a cooldown of its own, A to Z, from your
-- spellbook. A spell counts when its book entry is a learned spell (not a
-- future one, not passive, not of your other spec, not a guild perk) and
-- the game gives it a base cooldown above zero or two or more charges.
-- The book is read only out of a fight: when the list is first asked for,
-- a moment after each SPELLS_CHANGED, and when a fight ends after one. In
-- a fight the last list stands. A secret, missing or failed answer leaves
-- that spell out and marks the list unsure, so the book is read again; a
-- book with no spell in it yet (early at login) is unsure too. When a
-- read changes the list, each function given to ns.WatchLearnedCooldowns
-- runs (the options page rebuilds its rows).
local learnedCooldowns -- the names, A to Z; nil until the book was read
local learnedStale = true
local learnedPending = false -- a read is due a moment after SPELLS_CHANGED
local learnedWatchers = {}

local function BookEnum(enum, key, fallback)
	local t = Enum and Enum[enum]
	local v = t and t[key]
	if type(v) == "number" then return v end
	return fallback
end

-- Whether the game plainly gives the spell a cooldown: a base cooldown
-- above zero (milliseconds), or two or more charges. The second value is
-- true when an answer was secret or failed, so the first may be wrong.
local function HasCooldown(id)
	local unsure = false
	local base = (C_Spell and C_Spell.GetSpellBaseCooldown) or _G.GetSpellBaseCooldown
	if type(base) == "function" then
		local ok, ms = pcall(base, id)
		ms = ok and ns.Plain(ms) or nil
		if type(ms) ~= "number" then
			unsure = true
		elseif ms > 0 then
			return true, false
		end
	end
	local charges = C_Spell and C_Spell.GetSpellCharges
	if type(charges) == "function" then
		local ok, info = pcall(charges, id)
		if not ok or (info ~= nil and type(info) ~= "table") then
			unsure = true
		elseif info then
			-- type() is safe on a secret value; a compare is not.
			local raw = info.maxCharges
			local max = ns.Plain(raw)
			if type(max) == "number" and max >= 2 then return true, false end
			if type(max) ~= "number" and type(raw) ~= "nil" then unsure = true end
		end
	end
	return false, unsure
end

-- A flag of a book entry or line: true, false, or nil when it is missing.
-- A secret flag counts as true, so the entry is left out.
local function Flag(v)
	if ns.IsSecret(v) then return true end
	return v == true
end

-- One spellbook entry. Returns its ID and name (nil, nil when it is not a
-- learned spell you can cast), true when it is a spell entry at all, and
-- true when an answer was secret or missing, so the entry may be wrong.
local function BookSpell(info)
	local itemType = ns.Plain(info.itemType)
	if itemType == nil then return nil, nil, false, true end
	if itemType ~= BookEnum("SpellBookItemType", "Spell", 1) then return nil, nil, false, false end -- locale: skip an enum key
	local secretFlag = ns.IsSecret(info.isPassive) or ns.IsSecret(info.isOffSpec)
	if Flag(info.isPassive) or Flag(info.isOffSpec) then return nil, nil, true, secretFlag end
	local id, name = ns.Plain(info.spellID), ns.Plain(info.name)
	if type(id) ~= "number" or id <= 0 or type(name) ~= "string" or name == "" then
		return nil, nil, true, true
	end
	return id, name, true, false
end

-- The names, A to Z, and true when some part could not be read. nil when
-- this client has no spellbook API.
local function ReadBook()
	local book = _G.C_SpellBook
	if not (book and book.GetNumSpellBookSkillLines and book.GetSpellBookSkillLineInfo
		and book.GetSpellBookItemInfo) then
		return nil
	end
	local bank = BookEnum("SpellBookSpellBank", "Player", 0) -- locale: skip an enum key
	local ok, lines = pcall(book.GetNumSpellBookSkillLines)
	lines = ok and ns.Plain(lines) or nil
	if type(lines) ~= "number" then return nil end
	local names, seen, unsure, spells = {}, {}, false, 0
	for l = 1, lines do
		local okLine, line = pcall(book.GetSpellBookSkillLineInfo, l)
		local offset = okLine and type(line) == "table" and ns.Plain(line.itemIndexOffset) or nil
		local count = okLine and type(line) == "table" and ns.Plain(line.numSpellBookItems) or nil
		if type(offset) ~= "number" or type(count) ~= "number" then
			unsure = true
		elseif not (Flag(line.isGuild) or Flag(line.shouldHide)) then
			for i = offset + 1, offset + count do
				local okItem, info = pcall(book.GetSpellBookItemInfo, i, bank)
				local okRead, id, name, isSpell, odd = false, nil, nil, false, false
				if okItem and type(info) == "table" then
					okRead, id, name, isSpell, odd = pcall(BookSpell, info)
				end
				if not okRead or odd then unsure = true end
				if okRead and isSpell then spells = spells + 1 end
				if okRead and id and not seen[name] then
					local okCd, has, cdUnsure = pcall(HasCooldown, id)
					if not okCd or cdUnsure then unsure = true end
					if not okCd then has = false end
					if has then
						seen[name] = true
						names[#names + 1] = name
					end
				end
			end
		end
	end
	if spells == 0 then unsure = true end
	table.sort(names)
	return names, unsure
end

-- Reads the book when it is due and not in a fight. Returns true when the
-- list changed.
local function Refresh()
	if not learnedStale or InCombatLockdown() then return false end
	local names, unsure = ReadBook()
	if not names then return false end
	local old = learnedCooldowns or {}
	learnedCooldowns = names
	learnedStale = unsure and true or false
	if #old ~= #names then return true end
	for i, name in ipairs(names) do
		if old[i] ~= name then return true end
	end
	return false
end

-- fn() runs after a read out of a fight changes the list. It does not run
-- for the read that ns.LearnedCooldownSpells itself makes.
function ns.WatchLearnedCooldowns(fn)
	if type(fn) == "function" then learnedWatchers[#learnedWatchers + 1] = fn end
end

local function ReadAndTell()
	learnedPending = false
	if not Refresh() then return end
	for _, fn in ipairs(learnedWatchers) do
		local ok, err = pcall(fn)
		if not ok then
			local handler = geterrorhandler and geterrorhandler()
			if handler then handler(err) end
		end
	end
end

-- SPELLS_CHANGED can come many times in a row (login, a new level, a
-- form): one read a moment after the first.
local function ReadSoon()
	if learnedPending then return end
	learnedPending = true
	if C_Timer and C_Timer.After then
		C_Timer.After(0.5, ReadAndTell)
	else
		ReadAndTell()
	end
end

local learnedWatch = CreateFrame("Frame")
learnedWatch:RegisterEvent("SPELLS_CHANGED")
learnedWatch:RegisterEvent("PLAYER_REGEN_ENABLED")
learnedWatch:SetScript("OnEvent", function(_, event)
	if event == "SPELLS_CHANGED" then learnedStale = true end
	if learnedStale then ReadSoon() end
end)

-- A copy of the list, A to Z. Empty before the first read out of a fight.
function ns.LearnedCooldownSpells()
	Refresh()
	local out = {}
	for i, name in ipairs(learnedCooldowns or {}) do out[i] = name end
	return out
end
