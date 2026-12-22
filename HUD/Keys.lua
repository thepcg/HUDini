--[[--------------------------------------------------------------------------
	HUDini - Keys

	Which action slot sits on which bar, and which key presses it: the bar
	layout, Bar 1's pages (forms, stances, Shift pages), the order of keys,
	and the short form of a key that fits on an icon.
----------------------------------------------------------------------------]]

local ADDON, ns = ...

local floor = math.floor
local Plain = ns.Plain
local Text = ns.Text
local Grid = ns.Grid or {}
ns.Grid = Grid

--------------------------------------------------------------------------------
-- Action slot -> binding name map
--
-- Each of the eight bars owns a block of twelve slots (its frame's action
-- page in Blizzard's MultiActionBars.xml), a frame, and a matching binding
-- name: Bars 1-5 are slots 1-72, Bars 6-8 are slots 145-180 (pages 13-15).
-- Slots 73-120 are the bonus bars (Druid forms, Rogue stealth): only Bar 1
-- reads them, when it turns its page (Bar1Page).
--------------------------------------------------------------------------------

local BAR_LAYOUT = {
	{ order = 1, first =   1, name = Text("core.actionBar", 1), frame = "MainMenuBar",          binding = "ACTIONBUTTON%d"          },
	{ order = 2, first =  61, name = Text("core.actionBar", 2), frame = "MultiBarBottomLeft",  binding = "MULTIACTIONBAR1BUTTON%d" },
	{ order = 3, first =  49, name = Text("core.actionBar", 3), frame = "MultiBarBottomRight", binding = "MULTIACTIONBAR2BUTTON%d" },
	{ order = 4, first =  25, name = Text("core.actionBar", 4), frame = "MultiBarRight",       binding = "MULTIACTIONBAR3BUTTON%d" },
	{ order = 5, first =  37, name = Text("core.actionBar", 5), frame = "MultiBarLeft",        binding = "MULTIACTIONBAR4BUTTON%d" },
	{ order = 6, first = 145, name = Text("core.actionBar", 6), frame = "MultiBar5",           binding = "MULTIACTIONBAR5BUTTON%d" },
	{ order = 7, first = 157, name = Text("core.actionBar", 7), frame = "MultiBar6",           binding = "MULTIACTIONBAR6BUTTON%d" },
	{ order = 8, first = 169, name = Text("core.actionBar", 8), frame = "MultiBar7",           binding = "MULTIACTIONBAR7BUTTON%d" },
}
ns.BAR_LAYOUT = BAR_LAYOUT
-- Setup reads it for the bars notice on page 7 (Pages/Setup.lua).
ns.BAR_LAYOUT = BAR_LAYOUT

-- Bar 1 turns its page (TICK-0071). It shows page 1 unless you turn it
-- with Shift and a number or the arrows (pages 2-6). A Druid form or a
-- Rogue's Stealth gives it a bonus bar: while it is on page 1, bonus bar 1-4
-- turns it to page 7-10 (slots 73-120), as Blizzard's main bar does. Not
-- read: a vehicle, override or temporary shapeshift bar, and bonus bar 5
-- (Skyriding). An API missing, a secret, or any answer that is not a page
-- counts as page 1.
local function ActionAPI(name)
	return (C_ActionBar and C_ActionBar[name]) or _G[name]
end

local function WholeIn(v, lo, hi)
	v = Plain(v)
	if type(v) == "number" and v == floor(v) and v >= lo and v <= hi then return v end
	return nil
end

local function Ask(name)
	local fn = ActionAPI(name)
	if type(fn) ~= "function" then return nil end
	local ok, v = pcall(fn)
	if ok then return v end
	return nil
end

local function Bar1Page()
	local page = WholeIn(Ask("GetActionBarPage"), 1, 6) or 1
	if page == 1 then
		local offset = WholeIn(Ask("GetBonusBarOffset"), 1, 4)
		if offset then page = 6 + offset end
	end
	return page
end

ns.Bar1Page = Bar1Page

-- The first of the twelve slots a bar reads now. Bar 1's turns with its page.
local function BarFirst(bar, page)
	if bar.order == 1 then return (page - 1) * 12 + 1 end
	return bar.first
end
Grid.BarFirst = BarFirst

--------------------------------------------------------------------------------
-- Keybind ranking
--
-- Turns "ALT-SHIFT-4" into a number so the icons can be sorted the way the
-- keys sit under your hand: no modifier first, then Shift, Ctrl, Alt.
--------------------------------------------------------------------------------

local MOD_RANK = {
	[""]                = 0,
	["SHIFT-"]          = 1,
	["CTRL-"]           = 2,
	["CTRL-SHIFT-"]     = 3,
	["ALT-"]            = 4,
	["ALT-SHIFT-"]      = 5,
	["ALT-CTRL-"]       = 6,
	["ALT-CTRL-SHIFT-"] = 7,
}

local BASE_RANK = {
	["1"] = 1, ["2"] = 2, ["3"] = 3, ["4"] = 4, ["5"] = 5,
	["6"] = 6, ["7"] = 7, ["8"] = 8, ["9"] = 9, ["0"] = 10,
	["-"] = 11, ["="] = 12,
}

local function SplitBinding(key)
	local mods, rest = "", key
	while true do
		local m = rest:match("^(ALT%-)") or rest:match("^(CTRL%-)") or rest:match("^(SHIFT%-)")
		if not m then break end
		mods = mods .. m
		rest = rest:sub(#m + 1)
	end
	return mods, rest
end

local function BaseRank(base)
	if BASE_RANK[base] then return BASE_RANK[base] end
	local fn = base:match("^F(%d+)$")
	if fn then return 100 + tonumber(fn) end
	local mb = base:match("^BUTTON(%d+)$")
	if mb then return 200 + tonumber(mb) end
	if base == "MOUSEWHEELUP"   then return 300 end
	if base == "MOUSEWHEELDOWN" then return 301 end
	if #base == 1 then return 400 + base:byte() end
	return 900
end

local function BindingRank(key)
	if not key or key == "" then return 999999 end
	local mods, base = SplitBinding(key)
	return (MOD_RANK[mods] or 9) * 10000 + BaseRank(base)
end
Grid.BindingRank = BindingRank

local SHORT_MOD = { ["ALT%-"] = "a", ["CTRL%-"] = "c", ["SHIFT%-"] = "s" }

local function ShortKey(key)
	if not key or key == "" then return "" end
	local out = key
	for pattern, letter in pairs(SHORT_MOD) do
		out = out:gsub(pattern, letter)
	end
	out = out:gsub("BUTTON", "m")
	out = out:gsub("MOUSEWHEELUP", "mu")
	out = out:gsub("MOUSEWHEELDOWN", "md")
	out = out:gsub("NUMPAD", "n")
	return out
end
Grid.ShortKey = ShortKey
