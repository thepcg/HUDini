-- Health and power numbers on the bars (Bars.lua, TICK-0102). barNumbers
-- is "off", "percent", "number", "both" or "custom" (TICK-0265), on your
-- health and power bars and your target's. The game does all the maths:
-- UnitHealthPercent and
-- UnitPowerPercent with CurveConstants.ScaleTo100 give the percent,
-- AbbreviateNumbers the short number. HUDini only hands each answer to
-- SetText or SetFormattedText. What it looks like needs a test sitting.

-- The fakes for the game calls the harness has no stub for. w.health,
-- w.power: what UnitHealth and UnitPower give, by unit. w.pct, w.powerPct:
-- the percents, by unit. w.asked: each call, with its arguments.
local CURVE = { name = "ScaleTo100" }

local function Short(v)
	if v >= 1000 then return ("%.1fk"):format(v / 1000) end
	return tostring(v)
end

local function World(setup)
	local w = H.world()
	local env = w.env
	w.secret = {}
	w.health = { player = 12345, target = 800 }
	w.power = { player = 4200, target = 300 }
	w.pct = { player = 87.6, target = 40.2 }
	w.powerPct = { player = 99.7, target = 15 }
	w.asked = {}
	env.issecretvalue = function(v) return v ~= nil and w.secret[v] == true end
	env.CurveConstants = { ScaleTo100 = CURVE }
	env.UnitHealth = function(unit) return w.health[unit] or 0 end
	env.UnitPower = function(unit) return w.power[unit] or 0 end
	env.UnitHealthPercent = function(unit, predicted, curve)
		w.asked[#w.asked + 1] = { "health", unit, predicted, curve }
		return w.pct[unit] or 0
	end
	env.UnitPowerPercent = function(unit, ptype, unmodified, curve)
		w.asked[#w.asked + 1] = { "power", unit, ptype, unmodified, curve }
		return w.powerPct[unit] or 0
	end
	env.AbbreviateNumbers = function(v) return Short(v) end
	-- The Custom text's [max] and [missing] (TICK-0265).
	w.healthMax = { player = 14345, target = 1000 }
	w.powerMax = { player = 5000, target = 2000 }
	w.healthMissing = { player = 2000, target = 200 }
	w.powerMissing = { player = 800, target = 1700 }
	env.UnitHealthMax = function(unit) return w.healthMax[unit] or 0 end
	env.UnitPowerMax = function(unit) return w.powerMax[unit] or 0 end
	env.UnitHealthMissing = function(unit) return w.healthMissing[unit] or 0 end
	env.UnitPowerMissing = function(unit) return w.powerMissing[unit] or 0 end
	if setup then setup(w) end
	local ns = w:loadAddon()
	w.hasTarget = true
	w:fire("PLAYER_TARGET_CHANGED")
	return w, ns
end

-- The four texts: your health, your power, the target's health and power.
-- The target's power number is at the middle of its own bar (TICK-0126).
local function Texts(ns)
	return {
		ns.GetBar("health").numbers:GetText(),
		ns.GetBar("power").numbers:GetText(),
		ns.GetBar("targethealth").numbers:GetText(),
		ns.GetBar("targetpower").numbers:GetText(),
	}
end

local function Shows(w, ns, mode, want, msg)
	w.env.HUDiniDB.barNumbers = mode
	w:fire("PLAYER_TARGET_CHANGED")
	local got = Texts(ns)
	local names = { "your health", "your power", "target health", "target power" }
	for i = 1, 4 do H.eq(got[i], want[i], msg .. ": " .. names[i]) end
end

H.test("on by default, as a percent", function()
	local w, ns = World()
	H.eq(w.env.HUDiniDB.barNumbers, "percent", "the default")
	H.eq(Texts(ns)[1], "87%", "your health")
end)

H.test("each format with plain numbers", function()
	local w, ns = World()
	Shows(w, ns, "percent", { "87%", "99%", "40%", "15%" }, "percent")
	Shows(w, ns, "number", { "12.3k", "4.2k", "800", "300" }, "number")
	Shows(w, ns, "both", { "12.3k (87%)", "4.2k (99%)", "800 (40%)", "300 (15%)" }, "both")
	Shows(w, ns, "off", { "", "", "", "" }, "off")
end)

H.test("an unknown setting shows no number", function()
	local w, ns = World()
	Shows(w, ns, "bogus", { "", "", "", "" }, "bogus")
	Shows(w, ns, nil, { "", "", "", "" }, "nil")
end)

H.test("the percent rounds down, so 100% means full", function()
	local w, ns = World()
	w.pct.player = 99.9
	w:fire("UNIT_HEALTH", "player")
	H.eq(Texts(ns)[1], "99%", "99.9 is not full")
	w.pct.player = 100
	w:fire("UNIT_HEALTH", "player")
	H.eq(Texts(ns)[1], "100%", "full")
end)

H.test("the game's curve scales the percent, and the power type goes with it", function()
	local w = World()
	local health, power = 0, 0
	for _, a in ipairs(w.asked) do
		if a[1] == "health" then
			health = health + 1
			H.eq(a[3], true, "predicted health")
			H.ok(rawequal(a[4], CURVE), "health: CurveConstants.ScaleTo100")
		else
			power = power + 1
			H.eq(a[3], 0, "power type: mana")
			H.eq(a[4], false, "power: not unmodified")
			H.ok(rawequal(a[5], CURVE), "power: CurveConstants.ScaleTo100")
		end
	end
	H.ok(health > 0 and power > 0, "both asked")
end)

-- A secret stands for itself here: a table that throws on any maths,
-- compare, join, length, call or field read. Each one must reach the
-- widget call as it came, the very same value.
local function Poison(name)
	local function no() error("maths on the secret " .. name, 2) end
	return setmetatable({}, {
		__add = no, __sub = no, __mul = no, __div = no, __mod = no, __pow = no,
		__unm = no, __concat = no, __len = no, __eq = no, __lt = no, __le = no,
		__index = no, __newindex = no, __call = no,
	})
end

-- Record what each number text is handed, in place of the fake widget's
-- own SetText and SetFormattedText.
local function Record(ns)
	local got = {}
	local texts = {
		health = ns.GetBar("health").numbers, power = ns.GetBar("power").numbers,
		target = ns.GetBar("targethealth").numbers, targetpower = ns.GetBar("targetpower").numbers,
	}
	for key, fs in pairs(texts) do
		rawset(fs, "SetText", function(_, v) got[key] = { v } end)
		rawset(fs, "SetFormattedText", function(_, f, ...) got[key] = { f, ... } end)
	end
	return got
end

H.test("a secret goes to the widget unchanged, with no maths on it", function()
	local HP, MP, THP, TMP = Poison("health"), Poison("power"), Poison("target health"), Poison("target power")
	local SHORT, PCT = Poison("short"), Poison("percent")
	local w, ns = World(function(w)
		for _, v in ipairs({ HP, MP, THP, TMP, SHORT, PCT }) do w.secret[v] = true end
		w.health = { player = HP, target = THP }
		w.power = { player = MP, target = TMP }
		w.pct = { player = PCT, target = PCT }
		w.powerPct = { player = PCT, target = PCT }
	end)
	local gave = {}
	w.env.AbbreviateNumbers = function(v)
		gave[#gave + 1] = v
		return SHORT
	end
	local got = Record(ns)

	w.env.HUDiniDB.barNumbers = "number"
	w:fire("PLAYER_TARGET_CHANGED")
	local seen = {}
	for _, v in ipairs(gave) do seen[v] = true end
	for _, v in ipairs({ HP, MP, THP, TMP }) do
		H.ok(seen[v], "number: the secret itself goes to AbbreviateNumbers")
	end
	for _, key in ipairs({ "health", "power", "target", "targetpower" }) do
		H.ok(rawequal(got[key][1], SHORT), "number: " .. key .. " gets the game's text")
	end

	w.env.HUDiniDB.barNumbers = "percent"
	w:fire("PLAYER_TARGET_CHANGED")
	for _, key in ipairs({ "health", "power", "target", "targetpower" }) do
		H.eq(got[key][1], "%d%%", "percent: " .. key .. " format")
		H.ok(rawequal(got[key][2], PCT), "percent: " .. key .. " gets the secret")
	end

	w.env.HUDiniDB.barNumbers = "both"
	w:fire("PLAYER_TARGET_CHANGED")
	for _, key in ipairs({ "health", "power", "target", "targetpower" }) do
		H.eq(got[key][1], "%s (%d%%)", "both: " .. key .. " format")
		H.ok(rawequal(got[key][2], SHORT) and rawequal(got[key][3], PCT),
			"both: " .. key .. " gets both secrets")
	end
end)

H.test("a missing or throwing game call shows no number, and throws nothing", function()
	local w, ns = World()
	w.env.CurveConstants = nil
	Shows(w, ns, "percent", { "", "", "", "" }, "no curve")
	w.env.CurveConstants = { ScaleTo100 = CURVE }
	w.env.UnitHealthPercent = nil
	w.env.UnitPowerPercent = function() error("refused") end
	Shows(w, ns, "percent", { "", "", "", "" }, "no or a refused percent")
	w.env.AbbreviateNumbers = nil
	Shows(w, ns, "number", { "", "", "", "" }, "no AbbreviateNumbers")
	w.env.AbbreviateNumbers = function() error("refused") end
	Shows(w, ns, "both", { "", "", "", "" }, "a refused AbbreviateNumbers")
end)

H.test("Both shows the half the game did give", function()
	-- An old AbbreviateNumbers compares the number: on a secret it throws.
	local w, ns = World()
	w.env.AbbreviateNumbers = function() error("compare on a secret") end
	Shows(w, ns, "both", { "87%", "99%", "40%", "15%" }, "no number: the percent")
	w.env.AbbreviateNumbers = function(v) return Short(v) end
	w.env.UnitHealthPercent, w.env.UnitPowerPercent = nil, nil
	Shows(w, ns, "both", { "12.3k", "4.2k", "800", "300" }, "no percent: the number")
end)

H.test("a widget that refuses the value shows no number", function()
	local w, ns = World()
	local fs = ns.GetBar("health").numbers
	H.eq(fs:GetText(), "87%", "before")
	rawset(fs, "SetFormattedText", function() error("refused") end)
	w:fire("UNIT_HEALTH", "player")
	H.eq(fs:GetText(), "", "percent: empty, not the old text")
	-- Number: SetText refuses the game's text, but not the empty one.
	rawset(fs, "SetFormattedText", nil)
	w.env.HUDiniDB.barNumbers = "both"
	w:fire("UNIT_HEALTH", "player")
	H.eq(fs:GetText(), "12.3k (87%)", "before")
	local set = fs.SetText
	rawset(fs, "SetText", function(self, v)
		if v ~= "" then error("refused") end
		return set(self, v)
	end)
	w.env.HUDiniDB.barNumbers = "number"
	w:fire("UNIT_HEALTH", "player")
	H.eq(fs:GetText(), "", "number: empty, not the old text")
end)

H.test("Dead takes the place of the number", function()
	local dead = {}
	local w, ns = World(function(w)
		w.env.UnitIsDeadOrGhost = function(unit) return dead[unit] == true end
	end)
	dead.player, dead.target = true, true
	w:fire("PLAYER_TARGET_CHANGED")
	local t = Texts(ns)
	H.eq(t[1], "", "your health")
	H.eq(t[3], "", "target health")
	H.eq(t[4], "", "target power")
	H.eq(ns.GetBar("health").state:GetText(), ns.Text("bars.state.dead"), "the word")
	H.eq(t[2], "99%", "your power still shows")
	dead.player, dead.target = nil, nil
	w:fire("PLAYER_TARGET_CHANGED")
	H.eq(Texts(ns)[1], "87%", "alive again")
end)

-- The target's power is its own bar (TICK-0126), so its number must hear
-- of the word on the health bar even when only the health event comes
-- (ns.UpdateBars does the power after the health).
H.test("the target dies on a health event alone: its power number goes too", function()
	local dead = false
	local w, ns = World(function(w)
		w.env.UnitIsDeadOrGhost = function(unit) return unit == "target" and dead end
	end)
	local before = Texts(ns)[4]
	H.ok(before ~= "", "alive: the number shows")
	dead = true
	w:fire("UNIT_HEALTH", "target")
	H.eq(Texts(ns)[4], "", "dead: no target power number")
	dead = false
	w:fire("UNIT_HEALTH", "target")
	H.eq(Texts(ns)[4], before, "alive again: back")
end)

H.test("your cast bar hides your power number while it shows", function()
	local casting = false
	local w, ns = World(function(w)
		w.env.UnitCastingDuration = function(unit)
			if unit == "player" and casting then return {} end
		end
		w.env.UnitCastingInfo = function(unit)
			if unit == "player" and casting then return "Fireball" end
		end
	end)
	local base = ns.casts.playercast.base
	base.SetTimerDuration = function(_, d) assert(d ~= nil) end
	H.eq(Texts(ns)[2], "99%", "no cast")
	casting = true
	w:fire("UNIT_SPELLCAST_START", "player")
	H.eq(ns.casts.playercast.holder:IsShown(), true, "the cast bar shows")
	H.eq(Texts(ns)[2], "", "casting: no power number")
	casting = false
	w:fire("UNIT_SPELLCAST_STOP", "player")
	H.eq(Texts(ns)[2], "99%", "the cast ends: back")
end)

H.test("the target's cast bar hides the target's power number while it shows", function()
	local casting = false
	local w, ns = World(function(w)
		w.env.UnitCastingDuration = function(unit)
			if unit == "target" and casting then return {} end
		end
		w.env.UnitCastingInfo = function(unit)
			if unit == "target" and casting then return "Shadow Bolt" end
		end
	end)
	local tc = ns.casts.targetcast
	tc.base.SetTimerDuration = function(_, d) assert(d ~= nil) end
	tc.hot.SetTimerDuration = tc.base.SetTimerDuration
	local before = Texts(ns)[4]
	H.ok(before ~= "", "no cast: the number shows")
	casting = true
	w:fire("UNIT_SPELLCAST_START", "target")
	H.eq(tc.holder:IsShown(), true, "the cast bar shows")
	H.eq(Texts(ns)[4], "", "casting: no target power number")
	H.eq(Texts(ns)[2], "99%", "your power number is not touched")
	w:fire("UNIT_POWER_UPDATE", "target")
	H.eq(Texts(ns)[4], "", "a power tick under the cast: still none")
	casting = false
	w:fire("UNIT_SPELLCAST_STOP", "target")
	H.eq(Texts(ns)[4], before, "the cast ends: back")
end)

H.test("no target, or a target with no power: no target number", function()
	local w, ns = World()
	w.env.UnitPowerMax = function(unit) if unit == "target" then return 0 end return 100 end
	w:fire("PLAYER_TARGET_CHANGED")
	H.eq(Texts(ns)[4], "", "no power")
	H.eq(Texts(ns)[3], "40%", "the health still shows")
	w.hasTarget = false
	w:fire("PLAYER_TARGET_CHANGED")
	local t = Texts(ns)
	H.eq(t[3], "", "no target: no health number")
	H.eq(t[4], "", "no target: no power number")
end)

H.test("the name stops short of the health number; line 2 runs to the bar's end", function()
	local w, ns = World()
	local bar = ns.GetBar("targethealth")
	local _, to = bar.name:GetPoint(2)
	H.eq(to, bar.numbers, "the name stops at the health number")
	-- The power number is on the target's power bar (TICK-0126).
	_, to = bar.info:GetPoint(2)
	H.eq(to, bar, "line 2 runs to the bar's end")
	w.env.HUDiniDB.barNumbers = "off"
	w:fire("PLAYER_TARGET_CHANGED")
	_, to = bar.name:GetPoint(2)
	H.eq(to, bar, "off: the name runs to the bar's end")
	_, to = bar.info:GetPoint(2)
	H.eq(to, bar, "off: line 2 runs to the bar's end")
	w.env.HUDiniDB.barNumbers = "custom"
	w:fire("PLAYER_TARGET_CHANGED")
	_, to = bar.name:GetPoint(2)
	H.eq(to, bar.numbers, "your own text: the name stops at it")
end)

--------------------------------------------------------------------------------
-- Your own text (TICK-0265, D-056): barNumbers "custom", with the text in
-- barTextHealth and barTextPower. The text is cut up once; the values go
-- to SetFormattedText as the game gave them.
--------------------------------------------------------------------------------

local function Custom(w, ns, health, power)
	local db = w.env.HUDiniDB
	db.barNumbers, db.barTextHealth, db.barTextPower = "custom", health, power
	w:fire("PLAYER_TARGET_CHANGED")
	return Texts(ns)
end

local function Same(got, want, msg)
	local names = { "your health", "your power", "target health", "target power" }
	for i = 1, 4 do H.eq(got[i], want[i], msg .. ": " .. names[i]) end
end

H.test("custom: the tags keep their order, a typed % stays, other text stays as typed", function()
	local _, ns = World()
	local function Is(text, fmt, tags)
		local f, t = ns.BarTextFormat(text)
		H.eq(f, fmt, "the format of " .. text)
		H.eq(table.concat(t, ","), tags, "the tags of " .. text)
	end
	Is("[percent]% [current]/[max]", "%d%% %s/%s", "percent,current,max")
	Is("[missing] [max] [current] [percent]", "%s %s %s %d", "missing,max,current,percent")
	Is("[current] [current]", "%s %s", "current,current")
	Is("[PERCENT] [Max]", "%d %s", "percent,max")
	Is("[hp] [ percent ] [percent2] [percent", "[hp] [ percent ] [percent2] [percent", "")
	Is("[hp][percent]%%", "[hp]%d%%%%", "percent")
	-- The edit box gives a typed | as ||: it stays ||, one | on the bar.
	-- A lone | (a save edited by hand) becomes || too; never ||||.
	Is("HP || [percent]", "HP || %d", "percent")
	Is("||cffff0000[current]||r", "||cffff0000%s||r", "current")
	Is("%s %d 100% |", "%%s %%d 100%% ||", "")
	Is("|cffff0000[current]|r", "||cffff0000%s||r", "current")
	Is("a|||b", "a||||b", "")
	Is("", "", "")
end)

H.test("custom: the defaults show the percent, as Percentage does", function()
	local w, ns = World()
	local db = w.env.HUDiniDB
	H.eq(db.barTextHealth, "[percent]%", "health default")
	H.eq(db.barTextPower, "[percent]%", "power default")
	db.barNumbers = "custom"
	w:fire("PLAYER_TARGET_CHANGED")
	Same(Texts(ns), { "87%", "99%", "40%", "15%" }, "custom with the defaults")
end)

H.test("custom: DK's example on all four bars, and each tag", function()
	local w, ns = World()
	Same(Custom(w, ns, "[percent]% [current]/[max]", "[percent]% [current]/[max]"),
		{ "87% 12.3k/14.3k", "99% 4.2k/5.0k", "40% 800/1.0k", "15% 300/2.0k" }, "DK's example")
	Same(Custom(w, ns, "-[missing]", "[missing] to go"),
		{ "-2.0k", "800 to go", "-200", "1.7k to go" }, "missing")
	-- The health box is for both health bars, the power box for both power bars.
	Same(Custom(w, ns, "HP [percent]", "[current]"),
		{ "HP 87", "4.2k", "HP 40", "300" }, "one box per bar kind")
end)

H.test("custom: an empty box shows nothing, text with no tags shows as typed", function()
	local w, ns = World()
	Same(Custom(w, ns, "", ""), { "", "", "", "" }, "empty")
	Same(Custom(w, ns, "100% sure", "[mana]"), { "100% sure", "[mana]", "100% sure", "[mana]" }, "no tags")
	w.env.HUDiniDB.barTextHealth = nil
	w:fire("PLAYER_TARGET_CHANGED")
	H.eq(Texts(ns)[1], "", "no text saved: nothing")
	w.env.HUDiniDB.barTextHealth = { "[percent]" }
	w:fire("PLAYER_TARGET_CHANGED")
	H.eq(Texts(ns)[1], "", "a broken saved text: nothing, and no error")
end)

H.test("custom: a new text shows on the next draw", function()
	local w, ns = World()
	Same(Custom(w, ns, "[percent]", "[percent]"), { "87", "99", "40", "15" }, "first")
	Same(Custom(w, ns, "[current]", "[max]"), { "12.3k", "5.0k", "800", "2.0k" }, "changed")
	w.pct.player = 50
	w:fire("UNIT_HEALTH", "player")
	H.eq(Texts(ns)[1], "12.3k", "a health tick keeps the new text")
end)

H.test("custom: a secret goes to SetFormattedText unchanged, in the tags' order", function()
	local P = {}
	for _, k in ipairs({ "hp", "mp", "thp", "tmp", "hpMax", "mpMax", "thpMax", "tmpMax",
		"hpMiss", "mpMiss", "thpMiss", "tmpMiss", "pct" }) do P[k] = Poison(k) end
	local short = {}
	local w, ns = World(function(w)
		for _, v in pairs(P) do w.secret[v] = true end
		w.health = { player = P.hp, target = P.thp }
		w.power = { player = P.mp, target = P.tmp }
		w.healthMax = { player = P.hpMax, target = P.thpMax }
		w.powerMax = { player = P.mpMax, target = P.tmpMax }
		w.healthMissing = { player = P.hpMiss, target = P.thpMiss }
		w.powerMissing = { player = P.mpMiss, target = P.tmpMiss }
		w.pct = { player = P.pct, target = P.pct }
		w.powerPct = { player = P.pct, target = P.pct }
	end)
	-- The game's short text of each secret: a secret of its own.
	w.env.AbbreviateNumbers = function(v)
		if not short[v] then
			short[v] = Poison("short")
			w.secret[short[v]] = true
		end
		return short[v]
	end
	local got = Record(ns)
	Custom(w, ns, "[percent]% [current]/[max] -[missing]", "[missing] [percent]")
	local want = {
		health = { P.hp, P.hpMax, P.hpMiss }, target = { P.thp, P.thpMax, P.thpMiss },
	}
	for key, v in pairs(want) do
		H.eq(got[key][1], "%d%% %s/%s -%s", key .. ": the format")
		H.ok(rawequal(got[key][2], P.pct), key .. ": the percent itself")
		for i = 1, 3 do
			H.ok(short[v[i]] ~= nil and rawequal(got[key][2 + i], short[v[i]]),
				key .. ": tag " .. (i + 1) .. " is the game's text of the secret itself")
		end
	end
	for key, miss in pairs({ power = P.mpMiss, targetpower = P.tmpMiss }) do
		H.eq(got[key][1], "%s %d", key .. ": the format")
		H.ok(rawequal(got[key][2], short[miss]), key .. ": missing first")
		H.ok(rawequal(got[key][3], P.pct), key .. ": then the percent")
	end
end)

H.test("custom: a tag the game does not give is left out; none given shows nothing", function()
	local w, ns = World()
	w.env.AbbreviateNumbers = function() error("compare on a secret") end
	Same(Custom(w, ns, "[percent]% [current]/[max]", "[current] ([percent]%)"),
		{ "87% /", " (99%)", "40% /", " (15%)" }, "no short text: the percent and the typed text")
	Same(Custom(w, ns, "[current]", "[max]/[missing]"), { "", "", "", "" }, "no tag given: nothing")
	w.env.AbbreviateNumbers = function(v) return Short(v) end
	w.env.UnitHealthMissing, w.env.UnitPowerMissing = nil, function() error("refused") end
	Same(Custom(w, ns, "[current] -[missing]", "[missing]+[current]"),
		{ "12.3k -", "+4.2k", "800 -", "+300" }, "no missing: the rest")
	w.env.UnitHealthPercent, w.env.UnitPowerPercent = nil, nil
	Same(Custom(w, ns, "[percent]% [current]", "[percent]"),
		{ "% 12.3k", "", "% 800", "" }, "no percent")
end)

H.test("custom: a widget that refuses the values shows nothing, not the old text", function()
	local w, ns = World()
	local fs = ns.GetBar("health").numbers
	Custom(w, ns, "[current]", "[current]")
	H.eq(fs:GetText(), "12.3k", "before")
	rawset(fs, "SetFormattedText", function() error("refused") end)
	w:fire("UNIT_HEALTH", "player")
	H.eq(fs:GetText(), "", "refused: empty")
end)

-- The options rows (Options.lua): the choice, and a text box for each bar
-- kind. The Settings panel here is a fake that keeps what the rows need.
local function Panel()
	local rows, choices, settings, callbacks = {}, nil, {}, {}
	local w, ns = World(function(w)
		local S = w.env.Settings
		S.RegisterAddOnSetting = function(_, variable, key, tbl)
			local setting = H.Fake()
			rawset(setting, "GetVariable", function() return variable end)
			rawset(setting, "GetValue", function() return tbl[key] end)
			rawset(setting, "SetValue", function(_, v)
				tbl[key] = v
				for _, fn in ipairs(callbacks[variable] or {}) do fn() end
			end)
			settings[variable] = setting
			return setting
		end
		S.SetOnValueChangedCallback = function() end
		S.CreateDropdown = function(_, setting, getOptions)
			local name = rawget(setting, "GetVariable")
			if name and name() == "HUDini_barNumbers" then choices = getOptions end
			return H.Fake()
		end
		S.CreateControlTextContainer = function()
			local list = {}
			return { Add = function(_, v, label) list[#list + 1] = { v, label } end,
				GetData = function() return list end }
		end
		S.CreateElementInitializer = function(template, data)
			local init = H.Fake()
			rawset(init, "data", data)
			local variable = data.textSetting and rawget(data.textSetting, "GetVariable")
			if variable then rows[variable()] = init end
			return init
		end
	end)
	-- A row frame, as far as the row reads it: its value callbacks run
	-- when the setting is set.
	local function Frame()
		local frame = w:Frame(nil, w.env.UIParent)
		frame.Init = function() end
		frame.Release = function(self) self.released = true end
		frame.cbrHandles = { SetOnValueChangedCallback = function(_, variable, fn)
			callbacks[variable] = callbacks[variable] or {}
			table.insert(callbacks[variable], fn)
		end }
		return frame
	end
	local oldCreate = w.env.CreateFrame
	w.env.CreateFrame = function(...)
		local f = oldCreate(...)
		if select(4, ...) == "InputBoxTemplate" then
			f.SetMaxLetters, f.SetCursorPosition = function() end, function() end
			-- As the game: losing the focus fires only for a box that has it.
			f.SetFocus = function(self) self.focused = true end
			f.HasFocus = function(self) return self.focused == true end
			f.ClearFocus = function(self)
				if not self.focused then return end
				self.focused = false
				local lost = self:GetScript("OnEditFocusLost")
				if lost then lost(self) end
			end
			-- The template's own scripts (it clears the highlight).
			f.templateLost = function(self) self.highlightCleared = true end
			f.templateEscape = function(self) self:ClearFocus() end
			-- Typing, as the game's edit box: GetText gives a typed | as ||.
			f.Type = function(self, typed) self:SetText((typed:gsub("|", "||"))) end
			f:SetScript("OnEditFocusLost", f.templateLost)
			f:SetScript("OnEscapePressed", f.templateEscape)
		end
		return f
	end
	return w, ns, { rows = rows, choices = choices, settings = settings, Frame = Frame }
end

H.test("custom: Your own text is a choice, with a box for health and one for power", function()
	local w, ns, p = Panel()
	local T = ns.TEXT[0]
	H.ok(p.choices, "the numbers dropdown was built")
	local last = p.choices()[#p.choices()]
	H.eq(last[1], "custom", "the last choice saves custom")
	H.eq(last[2], T["opt.barNumbers.custom"], "its label")
	for _, key in ipairs({ "barTextHealth", "barTextPower" }) do
		local init = p.rows["HUDini_" .. key]
		H.ok(init, key .. ": a row")
		H.eq(init.data.name, T["opt." .. key], key .. ": its label")
		H.eq(init.data.tooltip, T["opt." .. key .. ".tip"], key .. ": its tooltip")
		H.ok(T["opt." .. key .. ".tip"]:find("[percent], [current], [max] and [missing]", 1, true),
			key .. ": the tooltip names the tags")
	end
	H.eq(w.env.HUDiniDB.barTextPower, "[percent]%", "the saved default")
end)

H.test("custom: the box shows the saved text, saves on Enter, and Escape puts it back", function()
	local w, ns, p = Panel()
	local db = w.env.HUDiniDB
	local init = p.rows.HUDini_barTextHealth
	local frame = p.Frame()
	init.InitFrame(init, frame)
	local box = frame.hudiniTextBox
	H.ok(box, "a text box")
	H.eq(box:GetText(), "[percent]%", "the saved text")
	H.eq(box:IsEnabled(), false, "grayed: the numbers are Percentage")
	p.settings.HUDini_barNumbers:SetValue("custom")
	H.eq(box:IsEnabled(), true, "Your own text: the box takes text")

	box:SetFocus()
	box:SetText("[current]/[max]")
	box:GetScript("OnEnterPressed")(box)
	H.eq(db.barTextHealth, "[current]/[max]", "Enter saves")
	H.eq(box:HasFocus(), false, "and lets go of the box")
	w:fire("PLAYER_TARGET_CHANGED")
	H.eq(ns.GetBar("health").numbers:GetText(), "12.3k/14.3k", "and the bar shows it")

	-- A typed | is saved as the box gives it (||) and shows as one |.
	box:SetFocus()
	box:Type("HP | [percent]")
	box:GetScript("OnEnterPressed")(box)
	H.eq(db.barTextHealth, "HP || [percent]", "a typed | is saved as the box gives it")
	w:fire("PLAYER_TARGET_CHANGED")
	H.eq(ns.GetBar("health").numbers:GetText(), "HP || 87", "and shows as one | on the bar")
	box:SetFocus()
	box:Type("[current]/[max]")
	box:GetScript("OnEnterPressed")(box)

	box:SetFocus()
	box:SetText("typed, not wanted")
	box:GetScript("OnEscapePressed")(box)
	H.eq(box:GetText(), "[current]/[max]", "Escape puts the saved text back")
	H.eq(db.barTextHealth, "[current]/[max]", "and saves nothing")

	box:SetFocus()
	box:SetText("[max]")
	box.highlightCleared = nil
	box:ClearFocus()
	H.eq(db.barTextHealth, "[max]", "losing the focus saves")
	H.eq(box.highlightCleared, true, "and the template still clears the highlight")

	p.settings.HUDini_barTextHealth:SetValue("[percent]%")
	H.eq(box:GetText(), "[percent]%", "Defaults fills the box again")

	-- A frame given to another row saves the text still typed, and lets go.
	p.settings.HUDini_barNumbers:SetValue("percent")
	H.eq(box:IsEnabled(), false, "grayed again")
	box:SetFocus()
	box:SetText("[missing]")
	init.Resetter(init, frame)
	H.eq(db.barTextHealth, "[missing]", "the typed text is saved")
	H.eq(box:IsShown(), false, "the box hides")
	H.ok(rawequal(box:GetScript("OnEditFocusLost"), box.templateLost), "the template's focus script is back")
	H.ok(rawequal(box:GetScript("OnEscapePressed"), box.templateEscape), "the template's Escape is back")
	H.eq(box:GetScript("OnEnterPressed"), nil, "and no Enter script of the row")
	H.eq(box:IsEnabled(), true, "and is enabled for its next row")
	H.eq(frame.released, true, "the row frame is released")
	H.eq(db.barTextPower, "[percent]%", "the other box's text is not touched")
end)

H.test("custom: /hud reset is not undone by a box the player did not change", function()
	local w, ns, p = Panel()
	local db = w.env.HUDiniDB
	db.barTextHealth = "[current]"
	local init = p.rows.HUDini_barTextHealth
	local frame = p.Frame()
	init.InitFrame(init, frame)
	local box = frame.hudiniTextBox
	H.eq(box:GetText(), "[current]", "the saved text")
	-- /hud reset writes the saves directly: no value-changed callback.
	w:slash("/hud reset settings")
	w:slash("/hud reset yes")
	H.eq(db.barTextHealth, "[percent]%", "reset to the default")
	box:SetFocus()
	box:ClearFocus()
	H.eq(db.barTextHealth, "[percent]%", "a click in and out keeps the reset")
	box:SetFocus()
	box:SetText("[max]")
	box:ClearFocus()
	H.eq(db.barTextHealth, "[max]", "a changed box still saves")
	-- Leaving a box with no focus saves nothing (the game fires no event).
	box:SetText("[missing]")
	init.Resetter(init, frame)
	H.eq(db.barTextHealth, "[max]", "a box without the focus saves nothing on release")
end)

H.test("custom: [missing] on a power bar never shows health", function()
	local w, ns = World()
	-- false, not nil: the harness has a default for every Unit call. Only
	-- this feature reads UnitPowerMissing, so the bars still fill.
	w.env.UnitPowerMissing = false
	Same(Custom(w, ns, "-[missing]", "[max]-[missing]"), { "-2.0k", "5.0k-", "-200", "2.0k-" },
		"no power call: the power bars leave the tag out")
end)

H.test("custom: two draws with a different tag missing use two formats", function()
	local w, ns = World()
	-- The game refuses the short text of the missing amounts first, then
	-- of the max amounts.
	local refuse = { [2000] = true, [200] = true }
	w.env.AbbreviateNumbers = function(v) if refuse[v] then error("refused") end return Short(v) end
	Same(Custom(w, ns, "<[max]|[missing]>", "[percent]"), { "<14.3k||>", "99", "<1.0k||>", "15" }, "only max")
	refuse = { [14345] = true, [1000] = true }
	w:fire("PLAYER_TARGET_CHANGED")
	local t = Texts(ns)
	H.eq(t[1], "<||2.0k>", "only missing: your health")
	H.eq(t[3], "<||200>", "only missing: target health")
end)

H.test("custom: a value the game gives as nil is left out, not a blank line", function()
	local w, ns = World()
	w.env.UnitHealthMax = function() return nil end
	w.env.AbbreviateNumbers = function(v) if v == nil then return nil end return Short(v) end
	Same(Custom(w, ns, "[current]/[max]", "[current]"), { "12.3k/", "4.2k", "800/", "300" }, "no max")
end)

H.test("custom: the text stays inside the bar; on the target it keeps the name's half", function()
	local w, ns = World()
	for _, key in ipairs({ "health", "power" }) do
		local fs = ns.GetBar(key).numbers
		H.eq(fs:GetNumPoints(), 2, key .. ": two anchors give the text a width")
		local a, to = fs:GetPoint(1)
		H.eq(a .. tostring(rawequal(to, ns.GetBar(key))), "LEFTtrue", key .. ": from the bar's left")
		a, to = fs:GetPoint(2)
		H.eq(a .. tostring(rawequal(to, ns.GetBar(key))), "RIGHTtrue", key .. ": to its right")
	end
	local bar = ns.GetBar("targethealth")
	H.eq(bar.numbers:GetNumPoints(), 1, "Percentage: the target's number takes the room it needs")
	Custom(w, ns, "[current]", "[current]")
	H.eq(bar.numbers:GetNumPoints(), 2, "your own text: two anchors")
	local a, to, rel = bar.numbers:GetPoint(2)
	H.eq(a .. rel, "BOTTOMLEFTCENTER", "it starts at the bar's middle")
	H.ok(rawequal(to, bar), "of the target's bar")
	local _, nameTo = bar.name:GetPoint(2)
	H.ok(rawequal(nameTo, bar.numbers), "the name stops at it")
	w.env.HUDiniDB.barNumbers = "percent"
	w:fire("PLAYER_TARGET_CHANGED")
	H.eq(bar.numbers:GetNumPoints(), 1, "back to Percentage: one anchor again")
end)
