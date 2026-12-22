--[[--------------------------------------------------------------------------
	HUDini - Your buff lists

	What HUDini learned, and what you told it: /hud buffs, /hud auramap, and
	the buffs seen to stack.
----------------------------------------------------------------------------]]

local ADDON, ns = ...

local Text = ns.Text
local HUDini = ns.HUDini
local Plain = ns.Plain

--------------------------------------------------------------------------------
-- Your own map entries
--
--     /hud auramap Conjure Mana Gem = Mana Gem
--     /hud auramap Conjure Mana Gem =        (removes it)
--     /hud auramap                           (lists them)
--------------------------------------------------------------------------------

function ns.AuraMapCommand(rest, say)
	HUDiniDB.auraMap = HUDiniDB.auraMap or {}
	local map = HUDiniDB.auraMap

	local spell, aura = rest:match("^(.-)%s*=%s*(.-)$")
	if not spell or spell == "" then
		local any = false
		for s, list in pairs(map) do
			say(s .. ": " .. table.concat(list, ", ") .. ".")
			any = true
		end
		if not any then say(Text("auramap.none")) end
		return
	end

	if aura == "" then
		map[spell] = nil
		say(Text("auramap.removed", spell))
	else
		map[spell] = map[spell] or {}
		tinsert(map[spell], aura)
		say(Text("auramap.added", spell, aura))
	end

	ns.ForgetAuraNames()
end

-- Rebuild every icon's buff names, after the pairs changed.
function ns.ForgetAuraNames()
	for _, e in ipairs(HUDini.spells) do e.auraNames = nil end
	ns.UpdateIconAuras()
end

--------------------------------------------------------------------------------
-- Buffs that stack: the Resource row's choices (TICK-0094)
--------------------------------------------------------------------------------

-- No spell says if its buff can stack, and most stacking buffs come from
-- talents, not from a spell on the action bars. So HUDini learns them: a buff
-- you cast, seen on you with 2 stacks or more, joins your class's list
-- with the most stacks seen (classes[token].stackBuffs[name] = count), and
-- the Resource row offers it (ns.ClassPickSpells). A first pick of it fills
-- at that count (ns.SetClassPick). The list only grows: a buff that stacked
-- once can stack again.
--
-- Not read in a fight: a proc that stacks only in a fight is learned if it
-- is still up when the fight ends (PLAYER_REGEN_ENABLED). Aura data can also
-- be secret on some maps, in PvP or in a keystone run; Plain then drops it
-- and nothing is learned there.
--
-- Secrets: in a fight the name and the stack count may be secret, and
-- comparing one throws. So this reads nothing in a fight, and Plain drops a
-- secret value before any compare. PLAYER_REGEN_ENABLED reads once more, for
-- a buff that is still up after the fight.
local function LearnStackingBuffs()
	if not (HUDiniDB and C_UnitAuras and C_UnitAuras.GetAuraDataByIndex) then return end
	if ns.InCombat() then return end
	local mine
	for i = 1, 40 do
		local ok, data = pcall(C_UnitAuras.GetAuraDataByIndex, "player", i, "HELPFUL|PLAYER")
		if not ok or data == nil then return end
		local okRead, name, stacks = pcall(function() return data.name, data.applications end)
		if okRead then
			name, stacks = Plain(name), Plain(stacks)
			if type(name) == "string" and name ~= "" and type(stacks) == "number" and stacks >= 2 then
				mine = mine or ns.ClassDB()
				mine.stackBuffs = type(mine.stackBuffs) == "table" and mine.stackBuffs or {}
				local most = mine.stackBuffs[name]
				if type(most) ~= "number" or stacks > most then mine.stackBuffs[name] = stacks end
			end
		end
	end
end

ns.LearnStackingBuffs = LearnStackingBuffs

ns.On("SPELL_NAMES", function() ns.ForgetAuraNames() end)

ns.AddCommand({ word = "auramap", section = "lists", order = 2, args = "[Spell = Buff]", help = "help.auramap", -- locale: skip command syntax
	run = function(rest) ns.AuraMapCommand(rest, ns.Say) end })
