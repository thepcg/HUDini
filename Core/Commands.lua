--[[--------------------------------------------------------------------------
	HUDini - Commands

	/hud (or /hudini) alone opens the options. The few commands left (TICK-0019)
	are for what has no row in the options: setup, why, the lock, test mode,
	the lists you build, and the tools for a bug report.

	Each feature adds its own command, in its own file:

		ns.AddCommand({ word = "why", section = "hud", order = 3, args = "",
			help = "help.why", run = function(rest) ... end, alias = "reason" })
		ns.AddDebugTool("list", 1, "debug.list", function(rest) ... end)

	order is its place in its section of /hud help. /hud help is built from
	what was added, so it can never fall out of date.
----------------------------------------------------------------------------]]

local ADDON, ns = ...

local Text = ns.Text
local Say = ns.Say
local Detail = ns.Detail

--------------------------------------------------------------------------------
-- The commands
--------------------------------------------------------------------------------

local SECTIONS = { "hud", "lists", "help" } -- locale: skip parts of a text key

local commands = {} -- every command, in /hud help's order
local byWord = {}   -- word -> command, aliases included

local function Place(name)
	for i, section in ipairs(SECTIONS) do
		if section == name then return i end
	end
	error("HUDini: no /hud help section " .. tostring(name)) -- locale: skip an error for addon authors
end

function ns.AddCommand(c)
	c.args = c.args or ""
	c.rank = Place(c.section) * 100 + c.order
	commands[#commands + 1] = c
	table.sort(commands, function(a, b) return a.rank < b.rank end)
	byWord[c.word] = c
	if c.alias then byWord[c.alias] = c end
end

-- "reset settings|class", or just "why" for a command that takes nothing.
local function Usage(c)
	local args = type(c.args) == "function" and c.args() or c.args
	return args ~= "" and (c.word .. " " .. args) or c.word
end

-- /hud help prints one line per section; /hud help <word> explains one.
local function HelpCommand(rest)
	local word = rest:lower()
	local c = byWord[word]
	if c then
		Say(("/hud %s - %s"):format(Usage(c), Text(c.help)))
		return
	end
	if word ~= "" then Say(Text("command.unknown", word)) end
	Say(Text("help.intro"))
	for _, section in ipairs(SECTIONS) do
		local words = {}
		for _, row in ipairs(commands) do
			if row.section == section then words[#words + 1] = Usage(row) end
		end
		Detail(("  |cffffd200%s:|r %s"):format(Text("help.section." .. section), table.concat(words, ", ")))
	end
	if ns.ownsReload then
		Detail(("  |cffffd200%s:|r %s"):format(Text("help.section.shortcut"), Text("help.rl")))
	end
end

--------------------------------------------------------------------------------
-- /hud debug <word>: tools for a bug report, not settings. They sit under one
-- word so the command list stays about what players set.
--------------------------------------------------------------------------------

local tools = {}

function ns.AddDebugTool(word, order, help, run)
	tools[#tools + 1] = { word = word, order = order, help = help, run = run }
	table.sort(tools, function(a, b) return a.order < b.order end)
end

local function DebugCommand(rest)
	local word = (rest:match("^(%S*)") or ""):lower()
	for _, tool in ipairs(tools) do
		if tool.word == word then return tool.run(rest) end
	end
	if word ~= "" then Say(Text("debug.noTool", word)) end
	Say(Text("debug.tools"))
	for _, tool in ipairs(tools) do
		Detail(Text("debug.helpLine", tool.word, Text(tool.help)))
	end
end

ns.AddCommand({ word = "help", section = "help", order = 1, args = "[command]", help = "help.help", run = HelpCommand }) -- locale: skip command syntax
ns.AddCommand({ word = "debug", section = "help", order = 3, args = "[tool]", help = "help.debug", run = DebugCommand }) -- locale: skip command syntax

ns.AddDebugTool("modules", 4, "debug.modules", function()
		-- "1 event", "2 events".
		local function Count(n, word) return ("%d %s%s"):format(n, word, n == 1 and "" or "s") end
		Say(Text("debug.modulesTitle"))
		for _, m in ipairs(ns.ModuleReport()) do
			Detail(("  %s: %s, %s, %s, %s, %s"):format(m.label, m.on and "on" or "off",
				Count(m.events, "event"), Count(m.tickers, "ticker"), Count(m.timers, "timer"),
				Count(m.frames, "frame")))
			if m.note then Detail("    " .. Text(m.note)) end
			if m.report then Detail("    " .. m.report()) end
		end
end)

--------------------------------------------------------------------------------
-- The slash commands
--------------------------------------------------------------------------------

SLASH_HUDINI1 = "/hudini"
SLASH_HUDINI2 = "/hud"

-- /rl, short for /reload (TICK-0048). Many addons register /rl too, and two
-- owners of one slash command means the game picks one at random. So HUDini
-- takes /rl only if no other addon has it: at PLAYER_LOGIN every addon that
-- loads with the game has run its main chunk, so its SLASH_ globals exist.
local function SomeoneHasReload()
	for k, v in pairs(_G) do
		if type(k) == "string" and type(v) == "string" and k:find("^SLASH_")
				and v:lower() == "/rl" then
			return true
		end
	end
	return false
end

local reloadClaim = CreateFrame("Frame")
reloadClaim:RegisterEvent("PLAYER_LOGIN")
reloadClaim:SetScript("OnEvent", function(self)
	self:UnregisterEvent("PLAYER_LOGIN")
	if SomeoneHasReload() then return end
	SLASH_HUDINIRELOAD1 = "/rl"
	SlashCmdList.HUDINIRELOAD = function() ReloadUI() end
	ns.ownsReload = true
end)

SlashCmdList.HUDINI = function(input)
	local word, rest = input:match("^(%S*)%s*(.-)$")
	word = (word or ""):lower()

	if word == "" then
		-- The options open, or say why not; then the way to the commands.
		if not byWord.options.run("") then Say(Text("help.helpHint")) end
		return
	end

	local c = byWord[word]
	if not c then
		Say(Text("command.unknownHint", word))
		return
	end
	c.run(rest)
end
