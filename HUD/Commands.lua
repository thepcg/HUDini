--[[--------------------------------------------------------------------------
	HUDini - HUD commands

	/hud why, lock, unlock and reset.
----------------------------------------------------------------------------]]

local ADDON, ns = ...

local wipe = wipe
local Text = ns.Text
local Say = ns.Say
local FillDefaults, HUDini = ns.FillDefaults, ns.HUDini

-- Why the HUD is up or down right now: one line. What the game says about
-- weapon buffs is /hud debug weapon.
local function WhyCommand()
	local _, why = HUDini:ShouldShow()
	Say(why)
end

local function LockCommand(locked)
	return function()
		HUDiniDB.locked = locked
		Say(locked and Text("lock.on") or Text("lock.off"))
		HUDini:ApplyLock()
	end
end

-- /hud reset asks first. "settings" or "class" names what goes and starts a
-- 30 second window; "yes" inside it does the reset, "no" drops it. One page
-- of the options resets with that page's Defaults button instead.
--
-- Both resets work in place: they empty the saved tables and fill them again,
-- never swap them for new ones. The options panel holds on to these tables
-- (the Read Bar rows are bound to HUDiniDB.bars), and a swapped table would
-- leave those rows writing into one that is no longer saved.
local RESET_WINDOW = 30
local pendingReset  -- { what = "settings" | "class", at = GetTime() }

local function ClassName()
	return UnitClass("player") or Text("reset.class")
end

-- Every key in ns.defaults back to its default. Data that is not a setting
-- stays: each class's position, spell choices and tracked buffs (classes),
-- the XP and feed history, and the last /hud debug aura report. So do two
-- lists the player built by hand, which live in ns.defaults only so they
-- start empty.
local KEEP_ON_RESET = {
	auraMap    = true,  -- your buff pairs, /hud auramap
	feedIgnore = true,  -- items the feed never shows, /hud feedignore
}

local function ResetSettings()
	local db = HUDiniDB
	for k, v in pairs(ns.defaults) do
		if KEEP_ON_RESET[k] then
			-- leave it
		elseif type(v) == "table" then
			-- Never empty ns.defaults itself.
			if type(db[k]) ~= "table" or db[k] == v then db[k] = {} end
			wipe(db[k])
		else
			db[k] = nil
		end
	end
	FillDefaults(db)
end

-- Your class's position, spell choices, tracked buffs (buffSpells, Auras/)
-- and the buffs seen to stack (stackBuffs, Auras/), for this class only.
local function ResetClass()
	wipe(ns.ClassDB())
end

local RESETS = {
	settings = {
		run  = ResetSettings,
		ask  = function() return Text("reset.askSettings") end,
		done = function() return Text("reset.doneSettings") end,
	},
	class = {
		run  = ResetClass,
		ask  = function() return Text("reset.askClass", ClassName()) end,
		done = function() return Text("reset.doneClass", ClassName()) end,
	},
}

local function ResetCommand(rest)
	local word = rest:lower():match("^%s*(.-)%s*$")
	local reset = RESETS[word]
	if reset then
		pendingReset = { what = word, at = GetTime() }
		Say(reset.ask())
		Say(Text("reset.confirm", RESET_WINDOW))
	elseif word == "yes" then
		local pending = pendingReset
		pendingReset = nil
		if not pending or GetTime() - pending.at > RESET_WINDOW then
			Say(Text("reset.nothing"))
			return
		end
		reset = RESETS[pending.what]
		reset.run()
		Say(reset.done())
		HUDini:Apply()
		ns.Fire("RESET")
	elseif word == "no" then
		pendingReset = nil
		Say(Text("reset.canceled"))
	else
		if pendingReset then Say(Text("reset.canceled")) end
		pendingReset = nil
		Say(Text("reset.helpSettings"))
		Say(Text("reset.helpClass", ClassName()))
		Say(Text("reset.helpPage"))
	end
end

-- locale: skip command syntax
ns.AddCommand({ word = "why", section = "hud", order = 3, help = "help.why", run = WhyCommand })
ns.AddCommand({ word = "lock", section = "hud", order = 4, help = "help.lock", run = LockCommand(true) })
ns.AddCommand({ word = "unlock", section = "hud", order = 5, help = "help.unlock", run = LockCommand(false) })
ns.AddCommand({ word = "reset", section = "help", order = 4, args = "settings|class|yes|no", help = "help.reset",
	run = ResetCommand })
-- locale: end
