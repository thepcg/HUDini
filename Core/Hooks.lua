--[[--------------------------------------------------------------------------
	HUDini - Hooks

	How a lower part of HUDini reaches a higher one without knowing its name.
	The folders are layers (docs/architecture.md): the HUD must not call the
	feed, but the feed must hear that a setting changed. So the HUD says what
	happened, and whoever cares listens:

		ns.On("APPLY", function() ... end)    -- a feature, at load
		ns.Fire("APPLY")                      -- the HUD, when it happens

	A question has an answer. The first listener with one wins:

		ns.On("WHY_SHOW", function() if ... then return "reason" end end)
		local why = ns.Ask("WHY_SHOW")

	Listeners run in the .toc's order. An error in one is reported and stops
	no other. HOOKS below is the whole list: a name that is not in it is an
	error at load, so a typing mistake cannot fail in silence.
----------------------------------------------------------------------------]]

local ADDON, ns = ...

-- locale: skip hook names and what each one means
local HOOKS = {
	-- Something happened: ns.Fire.
	LOADED        = "the saved settings are in, migrated and filled",
	APPLY         = "a setting changed; the grid is already built again",
	RESET         = "/hud reset emptied and refilled the saved settings",
	LOCK          = "the HUD was locked or unlocked, or built again",
	PAINT         = "the icons got their pictures",
	ICONS         = "every icon state was read again",
	SHOWN         = "the HUD may have shown or hidden",
	TICK          = "the HUD poll, while something of the HUD is on screen",
	LOOKS         = "a bar's texture or gradient changed",
	COLOR         = "a bar color changed (its key)",
	SPELL_NAMES   = "the client can name a spell it could not name before",
	CHOICE        = "a spell choice of this class changed (what: cooldown, item, timer, debuff, buff, buffSound)",
	TARGET_CAST   = "the target casts (not interruptible, or secret), or its cast ended (nil, true)",
	BUFFS_READ    = "your buffs or the target's changed",
	BUFFS_MISSING = "which of your tracked buffs are off was worked out again",
	WEAPON_BUFF   = "the weapon buff icon's state (missing, true when the game would not say)",
	SAVED         = "a value was saved past the options' own controls",
	OPTIONS       = "the options opened (true) or closed (false)",
	OPTIONS_PAGE  = "the options show a page (it), or what a search found (nil)",
	STACK         = "the icons are laid out: the rest goes around them, and widens the box",
	-- A question: ns.Ask.
	-- Asked up to 6 times a second: a listener looks at what it knows, and
	-- reads nothing slow. The first in .toc order is the reason /hud why names.
	WHY_SHOW      = "a reason to show a HUD that hides when idle, as a text",
	WHY_HOLD      = "a reason to keep the HUD on screen whatever happens, as a text",
	DRAWN         = "true while a part outside the grid is on screen",
	BAR_SPELLS    = "the names of the spells on your action bars, A to Z",
	CLASS_RESOURCE = "the class file's resource your bar would show",
	POWER_TINT    = "a color to lay over the power bar",
}
-- locale: end

local listeners = {}
for name in pairs(HOOKS) do listeners[name] = {} end

local function List(name)
	return listeners[name] or error("HUDini: no hook named " .. tostring(name), 3) -- locale: skip an error for addon authors
end

-- Run fn and report an error without stopping the caller: the error goes to
-- the error handler (BugSack, or the game's popup).
function ns.Call(fn, ...)
	local ok, a = pcall(fn, ...)
	if ok then return a end
	local handler = geterrorhandler and geterrorhandler()
	if handler then handler(a) else error(a, 0) end
	return nil
end
local Call = ns.Call

function ns.On(name, fn)
	local list = List(name)
	list[#list + 1] = fn
end

function ns.Fire(name, ...)
	local list = List(name)
	for i = 1, #list do Call(list[i], ...) end
end

function ns.Ask(name, ...)
	local list = List(name)
	for i = 1, #list do
		local answer = Call(list[i], ...)
		if answer then return answer end
	end
	return nil
end
