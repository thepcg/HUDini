-- A whole evening on every class, before a release: log in new or with the
-- settings of an older version, alone, in a party or a raid, fight, open
-- every options page, turn every switch over, go through setup. Nothing may
-- throw or be blocked, and no setting the player picked may be lost.

local CLASSES = { "DRUID", "HUNTER", "MAGE", "PALADIN", "PRIEST", "ROGUE", "SHAMAN", "WARLOCK", "WARRIOR" }

-- What 0.33.0 saved for somebody who changed things.
local function Old(class)
	return {
		schema = 5, welcomeSeen = true, iconSize = 40, spacing = 4, healthHeight = 30, xpHeight = 16,
		castAlpha = 0.55, barTexture = "blizzard", showXP = true, barNumbers = "both", flair = 2,
		showTargetPower = false, hideBlizzardPlayer = true, hideBlizzardTarget = true, feedLines = 8,
		classes = { [class] = { point = "BOTTOM", x = 4, y = 77 } },
	}
end
if OLD_SAVE then Old = OLD_SAVE end

local KEPT = { "iconSize", "showXP", "barNumbers", "flair", "showTargetPower",
	"hideBlizzardPlayer", "hideBlizzardTarget", "feedLines", "welcomeSeen" }

local function Login(class, saved, group)
	local w = H.world()
	local e = w.env
	w.class, w.className = class, class:sub(1, 1) .. class:sub(2):lower()
	w.hasTarget, w.pet = false, class == "HUNTER" or class == "WARLOCK"
	e.UnitExists = function(u)
		if u == "player" then return true end
		if u == "target" or u == "targettarget" then return w.hasTarget end
		if u == "pet" then return w.pet end
		return group ~= nil and u:match("^party[1-4]$") ~= nil
	end
	e.IsInRaid = function() return group == "raid" end
	e.IsInGroup = function() return group ~= nil end
	-- The addon hands an error to the game and goes on; here it fails the test.
	w.errors = {}
	e.geterrorhandler = function() return function(err) w.errors[#w.errors + 1] = tostring(err) end end
	e.HUDiniDB = saved
	w:loadAddon()
	w:runTimers()
	return w
end

local function Events(w)
	for _, ev in ipairs({
		{ "UNIT_HEALTH", "player" }, { "UNIT_POWER_UPDATE", "player", "MANA" }, { "UNIT_HEALTH", "target" },
		{ "UNIT_AURA", "player" }, { "UNIT_AURA", "target" }, { "UNIT_HEALTH", "party1" }, { "UNIT_HEALTH", "pet" },
		{ "GROUP_ROSTER_UPDATE" }, { "UNIT_PET", "player" }, { "UNIT_TARGET", "target" },
		{ "SPELL_UPDATE_COOLDOWN" }, { "ACTIONBAR_UPDATE_COOLDOWN" }, { "PET_BAR_UPDATE" },
		{ "UNIT_DISPLAYPOWER", "player" }, { "UPDATE_SHAPESHIFT_FORM" }, { "PLAYER_XP_UPDATE", "player" },
	}) do w:fire(unpack(ev)) end
	w:runTimers()
	w:runTickers()
end

local function Play(w)
	Events(w)
	w.hasTarget = true
	w:fire("PLAYER_TARGET_CHANGED")
	Events(w)
	w.combat = true
	w:fire("PLAYER_REGEN_DISABLED")
	Events(w)
	w.hasTarget = false
	w:fire("PLAYER_TARGET_CHANGED")
	w:fire("PLAYER_LEVEL_UP", 20)
	w.pet = not w.pet
	Events(w)
	w.combat = false
	w:fire("PLAYER_REGEN_ENABLED")
	Events(w)
	H.eq(w.errors[1], nil, "no error")
end

local function EveryPage(w)
	local ns = w.ns
	ns.OptionsWindow.Open()
	w:Run(ns.OptionsWindow.frame, "OnShow")
	for _, page in ipairs(ns.Form.Pages()) do
		ns.OptionsWindow.Go(page.name)
		w:runTimers()
		for _, s in ipairs(page.settings) do
			local v = s:GetValue()
			if type(v) == "boolean" then
				s:SetValue(not v)
				s:SetValue(v)
			end
		end
	end
	ns.OptionsWindow.frame:Hide()
	H.eq(w.errors[1], nil, "no error on the pages")
end

for _, class in ipairs(CLASSES) do
	for _, group in ipairs({ "alone", "party", "raid" }) do
		H.test(class .. ", " .. group .. ": a new player and an update from an older version", function()
			local with = group ~= "alone" and group or nil
			local new = Login(class, nil, with)
			H.eq(new.env.HUDiniDB.welcomeSeen, nil, "setup waits for a new player")
			H.eq(new.env.HUDiniSetup and new.env.HUDiniSetup:IsShown(), true, "and opens")
			Play(new)
			EveryPage(new)

			local before = Old(class)
			local old = Login(class, H.copy(before), with)
			local db = old.env.HUDiniDB
			for _, key in ipairs(KEPT) do
				if before[key] ~= nil then H.eq(db[key], before[key], key) end
			end
			H.ok(not (old.env.HUDiniSetup and old.env.HUDiniSetup:IsShown()), "no setup for somebody who has done it")
			Play(old)
			EveryPage(old)
			for _, key in ipairs(KEPT) do
				if before[key] ~= nil then H.eq(db[key], before[key], key .. ", after play") end
			end
		end)
	end
end
