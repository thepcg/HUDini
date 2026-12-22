--[[--------------------------------------------------------------------------
	HUDini - Bar numbers

	Fills a bar and writes its number, for values Lua may not read.
----------------------------------------------------------------------------]]

local ADDON, ns = ...

local Text = ns.Text
local Plain = ns.Plain
local Bars = ns.Bars
local Color = ns.BarColor

-- UnitReaction is 1-3 hostile, 4 neutral, 5-8 friendly. It can come back
-- secret when the unit's identity is hidden, so it goes through Plain first.
-- When it does, UnitCanAttack still answers the only question that matters.
local function TargetReactionColor()
	-- Tagged by someone else: no XP or loot for you from this one.
	if UnitIsTapDenied and Plain(UnitIsTapDenied("target")) then return Color("tapped") end

	local reaction = Plain(UnitReaction("player", "target"))
	if reaction then
		if reaction <= 3 then return Color("hostile") end
		if reaction == 4 then return Color("neutral") end
		return Color("friendly")
	end

	local canAttack = Plain(UnitCanAttack("player", "target"))
	if canAttack == true  then return Color("hostile") end
	if canAttack == false then return Color("friendly") end

	return Color("hostile")
end
Bars.TargetReactionColor = TargetReactionColor

-- Passthrough fill. Never read cur or maxValue.
local function Fill(bar, cur, maxValue)
	if not pcall(bar.SetMinMaxValues, bar, 0, maxValue) then return false end
	return pcall(bar.SetValue, bar, cur)
end
Bars.Fill = Fill

--------------------------------------------------------------------------------
-- Health and power numbers (TICK-0102)
--
-- Health and power are secret in a fight, so HUDini does no maths on them
-- and never reads them. The game does it all: UnitHealthPercent and
-- UnitPowerPercent give the percent, scaled to 0-100 by the game's own
-- curve; AbbreviateNumbers makes the short number (12.3k). Each answer goes
-- straight to SetText or SetFormattedText, which draw a secret. Every call
-- is in a pcall and only its plain ok is read: a throw or a missing API
-- draws no text. The percent is cut down by the format's %d, so 100% means
-- full. Both shows what the game did give when one half fails: an old
-- AbbreviateNumbers compares the number, which throws on a secret, and
-- the percent alone beats no text. NumbersOn (above PlaceTargetText) reads
-- the setting.
--------------------------------------------------------------------------------

-- ok, the percent of unit's health, or of its power ptype when given.
-- Without the game's curve there is no percent: scaling it here is maths.
local function Percent(unit, ptype)
	local curve = _G.CurveConstants and _G.CurveConstants.ScaleTo100
	if not curve then return false end
	if ptype then
		if type(_G.UnitPowerPercent) ~= "function" then return false end
		return pcall(_G.UnitPowerPercent, unit, ptype, false, curve)
	end
	if type(_G.UnitHealthPercent) ~= "function" then return false end
	return pcall(_G.UnitHealthPercent, unit, true, curve)
end

-- ok, the short number (12.3k) of unit's health, or of its power ptype.
local function Short(unit, ptype)
	if type(_G.AbbreviateNumbers) ~= "function" then return false end
	local value
	if ptype then value = UnitPower(unit, ptype) else value = UnitHealth(unit) end
	return pcall(_G.AbbreviateNumbers, value)
end

--------------------------------------------------------------------------------
-- Your own text (TICK-0265, D-056)
--
-- barTextHealth and barTextPower hold the player's text, with tags in
-- brackets: [percent], [current], [max] and [missing]. Each tag is one value
-- from the game; any other text stays as typed, an unknown [word] too. The
-- text is plain (the player typed it), so it is cut up here, once, when it
-- changes: each tag becomes %d or %s, a typed % becomes %%, and the tags
-- keep their order. The values are never cut up, joined or compared: they go
-- to SetFormattedText as the game gave them, as in the modes above.
--------------------------------------------------------------------------------

-- The tags, and the format item each takes. %d cuts the percent down, as in
-- the Percentage mode; the others are the game's short text.
local TAG_FORMAT = { percent = "%d", current = "%s", max = "%s", missing = "%s" }

-- More tags than this stay as typed: one text, one short line.
local MAX_TAGS = 16

-- ok, the short text (12.3k) of what get gives for unit: get(unit) for
-- health, get(unit, ptype) for power. The value goes straight on.
local function Abbrev(get, unit, ptype)
	if type(get) ~= "function" or type(_G.AbbreviateNumbers) ~= "function" then return false end
	local ok, value
	if ptype then ok, value = pcall(get, unit, ptype) else ok, value = pcall(get, unit) end
	if not ok then return false end
	return pcall(_G.AbbreviateNumbers, value)
end

-- ok, the value of tag for unit: its health, or its power ptype.
local function TagValue(tag, unit, ptype)
	if tag == "percent" then return Percent(unit, ptype) end
	if tag == "current" then return Short(unit, ptype) end
	-- By ptype, not "ptype and A or B": with no power call that would
	-- fall through to health.
	if ptype then
		return Abbrev(tag == "max" and _G.UnitPowerMax or _G.UnitPowerMissing, unit, ptype)
	end
	return Abbrev(tag == "max" and _G.UnitHealthMax or _G.UnitHealthMissing, unit)
end

-- Typed text as a format piece: a % doubled for the format, and every |
-- made || so the game shows it as typed, not as a color, line or texture
-- code. The edit box already gives a typed | as ||, so that stays ||; a
-- lone | (a save edited by hand) becomes || too.
local function Literal(piece)
	return (piece:gsub("%%", "%%%%"):gsub("||?", "||"))
end

-- The parse of text: its parts in order (a string is typed text made
-- Literal, a number n is the nth tag), its tags, its format with every tag,
-- and a place for the formats with some tags left out.
local function Parse(text)
	local parts, tags, at = {}, {}, 1
	for from, word, to in text:gmatch("()%[(%a+)%]()") do
		local tag = word:lower()
		if TAG_FORMAT[tag] and #tags < MAX_TAGS then
			if from > at then parts[#parts + 1] = Literal(text:sub(at, from - 1)) end
			tags[#tags + 1] = tag
			parts[#parts + 1] = #tags
			at = to
		end
	end
	if at <= #text then parts[#parts + 1] = Literal(text:sub(at)) end
	return { text = text, parts = parts, tags = tags, masks = {} }
end

-- The format of a parse with only the tags whose have[n] is true (all of
-- them when have is nil).
local function Format(p, have)
	local out = {}
	for _, part in ipairs(p.parts) do
		if type(part) == "string" then
			out[#out + 1] = part
		elseif not have or have[part] then
			out[#out + 1] = TAG_FORMAT[p.tags[part]]
		end
	end
	return table.concat(out)
end

-- The parse of the text for health (no ptype) or power. Only the last text
-- of each is kept: a new text is parsed once, on the first draw after it
-- changed.
local parsed = {}
local function BarText(ptype)
	local key = ptype and "barTextPower" or "barTextHealth"
	local text = HUDiniDB[key]
	if type(text) ~= "string" then text = "" end
	local p = parsed[key]
	if not (p and p.text == text) then
		p = Parse(text)
		p.fmt = Format(p)
		parsed[key] = p
	end
	return p
end

-- For the tests: the format and the tags of text.
function ns.BarTextFormat(text)
	local p = Parse(text)
	return Format(p), p.tags
end

-- Reused for each draw: a tag's value and whether the game gave it.
local values, have = {}, {}

-- Draw the player's text for unit on fs. A tag the game does not give is
-- left out, with the typed text around it; when the game gives none of the
-- tags, nothing is drawn. True when it drew.
local function SetCustom(fs, unit, ptype)
	local p = BarText(ptype)
	local n, all, any = #p.tags, true, false
	for i = 1, n do
		local ok, v = TagValue(p.tags[i], unit, ptype)
		-- A nil value is not given: nil to %s would blank the whole line.
		-- (v ~= nil is safe on a secret, as in ns.Plain.)
		ok = ok and v ~= nil
		have[i] = ok
		if ok then values[i], any = v, true else values[i], all = nil, false end
	end
	if all then return pcall(fs.SetFormattedText, fs, p.fmt, unpack(values, 1, n)) end
	if not any then return false end
	local key, count = 0, 0
	for i = 1, n do
		if have[i] then
			key = key + 2 ^ (i - 1)
			count = count + 1
			values[count] = values[i]
		end
	end
	local fmt = p.masks[key]
	if not fmt then
		fmt = Format(p, have)
		p.masks[key] = fmt
	end
	return pcall(fs.SetFormattedText, fs, fmt, unpack(values, 1, count))
end

-- Write unit's numbers on fs: its health, or its power ptype when given.
-- show false (a state word, a bar with no place) empties it.
local function SetNumbers(fs, unit, ptype, show)
	local mode = show and HUDiniDB.barNumbers
	local drawn = false
	if mode == "percent" then
		local ok, pct = Percent(unit, ptype)
		drawn = ok and pcall(fs.SetFormattedText, fs, Text("bars.numbers.percent"), pct)
	elseif mode == "number" then
		local ok, short = Short(unit, ptype)
		drawn = ok and pcall(fs.SetText, fs, short)
	elseif mode == "both" then
		local okShort, short = Short(unit, ptype)
		local okPct, pct = Percent(unit, ptype)
		drawn = okShort and okPct
			and pcall(fs.SetFormattedText, fs, Text("bars.numbers.both"), short, pct)
		if not drawn and okPct then
			drawn = pcall(fs.SetFormattedText, fs, Text("bars.numbers.percent"), pct)
		end
		if not drawn and okShort then drawn = pcall(fs.SetText, fs, short) end
	elseif mode == "custom" then
		drawn = SetCustom(fs, unit, ptype)
	end
	if not drawn then fs:SetText("") end
end
Bars.SetNumbers = SetNumbers

-- A small plate has room for a percent only, whatever the numbers choice is.
function Bars.SetPercent(fs, unit, show)
	local drawn = false
	if show and HUDiniDB.barNumbers ~= "off" then
		local ok, pct = Percent(unit)
		drawn = ok and pcall(fs.SetFormattedText, fs, Text("bars.numbers.percent"), pct)
	end
	if not drawn then fs:SetText("") end
end
