--[[--------------------------------------------------------------------------
	HUDini - Settings

	Every saved setting: its default, the numbered migrations that carry an
	old save forward, and the fill that gives a new setting its default.

	HUDiniDB is the one saved table. The look (fonts, colors, layout) is
	account-wide; the grid position and the spell choices are per class, in
	HUDiniDB.classes (Spells/). A part that can be switched off adds its
	own defaults when it loads (ns.NewModule, Core/Modules.lua).
----------------------------------------------------------------------------]]

local ADDON, ns = ...


-- Defaults
--------------------------------------------------------------------------------

-- Every setting and its default. HUDiniDB starts as a copy, filled in key by
-- key at login (FillDefaults), so a new setting gets its default without
-- touching the ones you changed. The look (fonts, colours, layout) is
-- account-wide; the grid position and spell choices are kept per class in
-- HUDiniDB.classes (Spells/). A part that can be switched off adds its
-- own settings when it loads (ns.NewModule, Modules.lua): the feed in
-- Feed/Feed.lua, the XP bar in Bars/XP.lua, the window mover in Extras/Windows.lua.
ns.defaults = {
	-- Position. Each class keeps its own spot; this is where a new one starts.
	locked   = true,   -- a new install starts locked, so it hides when idle (/hud unlock to move it)
	point    = "CENTER",
	relPoint = "CENTER",
	x        = 0,
	y        = -180,
	scale    = 1.0,

	-- When to show (HUDini:ShouldShow). With hideWhenIdle off it never hides.
	hideWhenIdle        = true,  -- hide the grid until something needs you
	showInCombat        = true,  -- ... show it while you are in combat
	showOnHostile       = true,  -- ... while you target something you can attack
	showWhenHurt        = true,  -- ... while your health is below full
	showWhenPower       = true,  -- ... while your power is not at rest (full, or empty rage)
	showWhenBuffMissing = true,  -- ... while a buff you keep up is off
	fadeOutTime         = 3,     -- seconds to fade out once idle; showing is instant

	-- The icon grid.
	layoutMode = "bar",      -- "bar": a row each for Bars 1-3; "wrap": pack and wrap
	sortMode   = "keybind",  -- "keybind" or "actionbar"
	maxIcons   = 12,         -- wrap mode: the most icons to show
	perRow     = 6,          -- wrap mode: icons before a new row
	iconSize   = 40,
	spacing    = 5,
	growRight  = true,
	growDown   = true,
	autoBars   = true,       -- wrap mode: only read bars that are shown on screen
	bars       = {           -- wrap mode with autoBars off: the bars to read
		bar1 = true, bar2 = true, bar3 = true, bar4 = true,
		bar5 = false, bar6 = false, bar7 = false, bar8 = false,
	},

	-- What each icon shows.
	showKeybind  = true,
	showTooltips = true,     -- an icon's tooltip on hover
	showCooldown = true,
	showProcGlow = true,
	showAssist   = true,     -- the Assisted Combat "press this next" ring
	showUsable   = true,     -- dim what you cannot pay for
	showRange    = true,     -- red when out of range
	showBuffTime = true,     -- buff time left on the icon that gives the buff
	auraMap      = {},       -- your own extra buff names, see Auras/

	-- Your bars (Bars/).
	showHealth     = true,
	damageTrail    = true,   -- a hit leaves the lost chunk showing, then drains
	showPower      = true,   -- mana, rage or energy, whichever you use now
	showPlayerCast = true,   -- your cast bar, on top of the power bar
	castAlpha      = 0.95,
	showResource   = true,   -- the class resource, when the class file has one

	-- Your target's bars.
	showTargetHealth = true,
	showTargetPower  = true, -- its mana, rage or energy, on its own bar under its health (TICK-0126)
	showTargetCast   = true, -- the target's cast, on the target's power bar (TICK-0126)
	showRankMark     = true, -- "Elite", "Rare", "Rare Elite" or "Boss" after the target's level
	colorTargetLevel = true, -- the target's level in the game's difficulty color (Bars/)
	showDeadState    = true, -- Dead, Ghost or Offline on a gray health bar (Bars/)
	barNumbers       = "percent", -- "off", "percent", "number", "both" or "custom" on the health and power bars (Bars/)
	barTextHealth    = "[percent]%", -- the Custom text on the health bars, yours and your target's (TICK-0265)
	barTextPower     = "[percent]%", -- the Custom text on the power bars (TICK-0265)
	showPvPMark      = true, -- a faction mark on your bar and a player target's, while flagged

	-- Left-click a health bar to target, right-click for the unit's menu (Bars/Clicks.lua).
	clickBars        = true,

	-- How the bars look.
	plateWidth   = 196,      -- your plate and the target's, in pixels
	-- Your frame, the target's and its target's: together, all in your frame's
	-- scale (scale), or each alone in its own (HUD/Frame.lua). Their places are
	-- saved per class (frames).
	unlinkFrames = false,
	targetScale  = 1,
	totScale     = 1,
	barTexture   = "hudini",
	barFont      = "default",
	fontSize     = 12,
	healthHeight = 18,       -- the two health bars, in pixels
	barHeight    = 10,       -- every other bar, the two power bars too
	barGap       = 2,
	colors       = {          -- every bar colour, { r, g, b }, set with a picker
		health     = { 0.16, 0.72, 0.22 },
		trail      = { 1.00, 0.45, 0.35 },  -- the damage trail under your health
		mana       = { 0.20, 0.45, 0.95 },
		rage       = { 0.85, 0.20, 0.20 },
		energy     = { 1.00, 0.85, 0.25 },
		resource   = { 0.45, 0.86, 1.00 },
		playercast = { 0.80, 0.58, 0.26 },
		xp         = { 0.58, 0.20, 0.78 },
		rested     = { 0.20, 0.45, 0.90 },
		hostile    = { 0.78, 0.22, 0.20 },  -- target health follows disposition
		neutral    = { 0.85, 0.72, 0.18 },
		friendly   = { 0.16, 0.72, 0.22 },
		tapped     = { 0.92, 0.92, 0.92 },  -- a mob someone else has tagged
		interrupt  = { 1.00, 0.82, 0.00 },  -- target cast you can kick
		shielded   = { 0.52, 0.52, 0.52 },  -- target cast you cannot
		timer      = { 0.30, 0.60, 1.00 },  -- a cooldown timer bar (Timers/TimerBars.lua)
	},

	-- How much flair HUDini's words have (D-011, TICK-0055): 0 Light,
	-- 1 Modest, 2 Full. ns.Text reads it for each line.
	flair = 0,

	-- Alerts (Alerts/). The spells behind them come from the class file.
	glowOnKickable = true,   -- pulsing outline on a target cast you can kick
	warnKeepUp     = true,   -- icon by the health bar in a fight with no keep-up buff
	warnDispel     = true,   -- power bar takes the colour of a debuff you can dispel
	showPurgeable  = true,   -- the target's buffs you can purge, on its health bar
	warnNoBait     = true,   -- "No bait" by the health bar: a fishing pole with nothing on it
	warnTargetBuff = true,   -- a long buff of yours a friendly target lacks, by its health bar
	warnOwnBuff    = true,   -- a long buff you keep up that is off, by your health bar
	warnRacial     = true,   -- your race's ability glows while it can help (Stoneform)

	-- Blizzard's own UI. Each hide is opt-in. The frame hides work only while
	-- HUDini's matching bars are on; the XP bar hide works on its own
	-- (BLIZZ_FRAMES).
	hideBlizzardPlayer   = false, -- your own frame, not the pet frame; needs showHealth and showPower
	hideBlizzardTarget   = false, -- the target frame and its cast bar; needs showTargetHealth
	hideBlizzardPet      = false, -- your pet's frame; needs showHealth and showPet
	hideBlizzardPetBar   = false, -- your pet's buttons; needs showPetButtons
	hideBlizzardParty    = false, -- the party frames, not in a raid; needs showParty
	hideBlizzardCastBar  = false, -- your cast bar; needs showPlayerCast and showPower
	hideBlizzardXP       = false, -- the XP bar, only while you earn XP; showXP not needed (TICK-0080)
	hideBlizzardObjectives = false, -- the objective list on the right; needs no HUDini bar (D-053)
	bagBarMouseover      = false, -- the bag bar shows only under the mouse
	menuBarMouseover     = false, -- ... and the menu buttons
	minimapMouseover     = false, -- ... and the minimap

	-- The minimap button (Pages/MinimapButton.lua): shown, and its place on the
	-- minimap edge in degrees (0 = right, 90 = top).
	minimapButton = true,
	minimapAngle  = 225,
}

-- Fill in every missing setting from ns.defaults. A table setting is filled
-- key by key, so a colour you picked survives a new default colour.
local function FillDefaults(db)
	for k, v in pairs(ns.defaults) do
		if type(v) == "table" then
			db[k] = db[k] or {}
			for k2, v2 in pairs(v) do
				if db[k][k2] == nil then db[k][k2] = v2 end
			end
		elseif db[k] == nil then
			db[k] = v
		end
	end
end
ns.FillDefaults = FillDefaults
--------------------------------------------------------------------------------
-- Saved settings: numbered migrations (TICK-0011)
--------------------------------------------------------------------------------

-- Each step changes a saved table from one schema number to the next, and
-- runs once: HUDiniDB.schema keeps the number of the last step it got. They
-- run before FillDefaults, so a step sees only what was saved: a renamed key
-- keeps its value and is not shadowed by the new key's default. Add a step
-- at the end; never change or remove a step that has shipped. A step that
-- throws runs again at the next login, so it must be safe to run on a table
-- it changed part way.
--
-- Saved tables start at schema FIRST_SCHEMA, so the first step here is step
-- FIRST_SCHEMA + 1. A table with no number, or a lower one, counts as
-- FIRST_SCHEMA.
local FIRST_SCHEMA = 3
local MIGRATIONS = {}
ns.migrations = MIGRATIONS  -- the tests add steps of their own
ns.FIRST_SCHEMA = FIRST_SCHEMA

-- Step 1, schema 3 to 4 (TICK-0247): the one Quiet error voice box became
-- one box per voice line (Extras/VoiceMutes.lua). The old box muted "still
-- recharging" (with "I can't do that yet", the potion line) and "too far
-- away", so an old "on" turns on those three and nobody hears a line they
-- had muted. Off or never saved: the seven keep their default, off.
MIGRATIONS[1] = function(db)
	if db.muteErrorVoice == true then
		db.muteVoiceCooldown, db.muteVoiceNotYet, db.muteVoiceRange = true, true, true
	end
	db.muteErrorVoice = nil
end

-- Step 2, schema 4 to 5 (TICK-0260): a Mage's shields left the combat buff
-- for a row of their own, "Remind me of my shield" (warnShield, on at the
-- start). Whoever turned the combat buff reminder off had turned the shield
-- icon off with it: the new row starts off for them too, so no icon and no
-- sound comes back. The combat buff reminder on, or never saved: the
-- default, on.
MIGRATIONS[2] = function(db)
	if db.warnKeepUp == false and db.warnShield == nil then db.warnShield = false end
end

-- Step 3, schema 5 to 6: the two plates. The HUD has a new shape, and the
-- old sizes were made for the old one: a size still at its old default takes
-- the new default (deleted here, filled in by FillDefaults); a size you
-- picked stays. Each class with a spot of its own keeps the middle of its HUD
-- where it was: recenter holds what HUD/Icons.lua needs, once, to know how
-- wide the old HUD was. minIcons is gone: the plates set the width.
MIGRATIONS[3] = function(db)
	local old = { spacing = 4, castAlpha = 0.55, barTexture = "blizzard", healthHeight = 30, xpHeight = 16 }
	local gap, least = db.spacing or 4, db.minIcons or 6
	for _, mine in pairs(type(db.classes) == "table" and db.classes or {}) do
		if type(mine) == "table" and mine.point and not db.plateWidth then
			mine.recenter = { least = least, gap = gap }
		end
	end
	for key, value in pairs(old) do
		if db[key] == value then db[key] = nil end
	end
	local cast = type(db.colors) == "table" and db.colors.playercast
	if type(cast) == "table" and cast[1] == 1 and cast[2] == 1 and cast[3] == 1 then
		db.colors.playercast = nil -- white hid the white words on it
	end
	db.minIcons = nil
	-- Whoever hid the game's player frame for HUDini's hides the game's pet
	-- frame, pet buttons and party frames too, now that HUDini draws those.
	if db.hideBlizzardPlayer then
		if db.hideBlizzardPet == nil then db.hideBlizzardPet = true end
		if db.hideBlizzardPetBar == nil then db.hideBlizzardPetBar = true end
		if db.hideBlizzardParty == nil then db.hideBlizzardParty = true end
	end
end

-- Bring a saved table up to the last step. A new install skips every step.
-- A number above it (a newer HUDini wrote it) is left alone. A step that
-- throws is reported and stops the steps after it; the number stays at the
-- step before, so the login goes on with the defaults filled in, and the
-- next login tries that step again without running the earlier ones twice.
function ns.Migrate(db, isNew)
	local last = FIRST_SCHEMA + #MIGRATIONS
	if isNew then
		db.schema = last
		return
	end
	local from = type(db.schema) == "number" and db.schema or FIRST_SCHEMA
	if from < FIRST_SCHEMA then from = FIRST_SCHEMA end
	db.schema = from
	for i = from + 1, last do
		local ok, err = pcall(MIGRATIONS[i - FIRST_SCHEMA], db)
		if not ok then
			local handler = geterrorhandler and geterrorhandler()
			if handler then handler(err) end
			return
		end
		db.schema = i
	end
end

--------------------------------------------------------------------------------
-- The class you are playing
--------------------------------------------------------------------------------

function ns.ClassToken()
	return select(2, UnitClass("player"))
end

-- Your saved choices for the class you are playing.
function ns.ClassDB()
	HUDiniDB.classes = HUDiniDB.classes or {}
	local token = ns.ClassToken() or "UNKNOWN"
	HUDiniDB.classes[token] = HUDiniDB.classes[token] or {}
	return HUDiniDB.classes[token]
end

