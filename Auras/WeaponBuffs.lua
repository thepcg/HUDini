--[[--------------------------------------------------------------------------
	HUDini - Weapon buffs
----------------------------------------------------------------------------]]

local ADDON, ns = ...

local Text = ns.Text
local HUDini = ns.HUDini
local Plain = ns.Plain
local Auras = ns.Auras
local FindAura, InFight = Auras.FindAura, Auras.InFight

--------------------------------------------------------------------------------
-- Weapon buffs
--
-- Rockbiter Weapon and its kin sit on the weapon as an enchant. Retail reads
-- that with GetWeaponEnchantInfo, but on Forever it answers "none" while the
-- buff frame and the weapon's tooltip both show the buff. So the tooltip
-- counts too: a line with the buff's first word ("Rockbiter"). So does a buff
-- on you with the spell's name. The class file lists them (weaponBuff); once
-- you know any one, each weapon in your hands needs one. A shield, an empty
-- off hand or a fishing pole needs nothing. Asked fresh every
-- time, so it needs no event, and an unreadable answer never counts as
-- missing.
--
-- Out of a fight, a weapon with none puts its weapon buff on an own-buff
-- icon by your health bar (ns.missingWeaponID, TICK-0198), after the icons
-- of the learned buffs that are off (TICK-0252): the one HUDini last read
-- on that hand, else the first you know in class file order. In a fight your auras are hidden, so the
-- answer is "cannot say" and the icon goes.
--------------------------------------------------------------------------------

local MAIN_HAND, OFF_HAND = 16, 17

local function KnowsAny(spells)
	for _, spell in ipairs(spells) do
		local id = ns.SpellID(spell)
		if id and IsPlayerSpell and IsPlayerSpell(id) then return true end
	end
	return false
end

-- A fishing pole is a weapon too, but nobody buffs one. Its weapon kind
-- (subclass 20) says so in every language, from the item ID alone
-- (TICK-0024).
local FISHING_POLE = Enum.ItemWeaponSubclass and Enum.ItemWeaponSubclass.Fishingpole or 20

local function ItemInfo(itemID)
	local info = C_Item and C_Item.GetItemInfoInstant or GetItemInfoInstant
	return info(itemID)
end

local function IsFishing(slot)
	local itemID = GetInventoryItemID("player", slot)
	if not itemID then return false end
	return select(7, ItemInfo(itemID)) == FISHING_POLE
end

local function HoldsWeapon(slot)
	local itemID = GetInventoryItemID("player", slot)
	if not itemID then return false end
	local classID = select(6, ItemInfo(itemID))
	return classID == Enum.ItemClass.Weapon and not IsFishing(slot)
end

-- Every line of the item's tooltip, as plain text. Nil when the game will
-- not say.
local function TooltipLines(slot)
	if not (C_TooltipInfo and C_TooltipInfo.GetInventoryItem) then return nil end
	local ok, data = pcall(C_TooltipInfo.GetInventoryItem, "player", slot)
	if not (ok and data) then return nil end
	local okLines, rows = pcall(function() return data.lines end)
	if not (okLines and type(rows) == "table") then return nil end
	local lines = {}
	for _, row in ipairs(rows) do
		local okText, text = pcall(function() return row.leftText end)
		if not okText or ns.IsSecret(text) then return nil end
		if type(text) == "string" and text ~= "" then lines[#lines + 1] = text end
	end
	return lines
end

-- The first tooltip line that test() likes, false for none, nil when the
-- game will not say.
local function TooltipFind(slot, test)
	local lines = TooltipLines(slot)
	if not lines then return nil end
	for _, text in ipairs(lines) do
		if test(text) then return text end
	end
	return false
end

-- "Rockbiter Weapon" shows on the weapon as "Rockbiter 3 (53 min)".
local function BuffWords(spells)
	local words = {}
	for _, spell in ipairs(spells) do
		words[#words + 1] = spell:match("^(%S+)") or spell
	end
	return words
end

-- A timed enchant ends its tooltip line with the time left, in the client's
-- own format (ITEM_ENCHANT_TIME_LEFT_*): "Lure +75 (10 min)", German
-- "(10 Min.)", Chinese "（10分钟）". Only those formats: a weapon's tooltip
-- also has "(0.7 damage per second)", "Requires Fishing (100)" and
-- "(1 Hour Cooldown)", and none of them is bait. With no format from the
-- client, the enUS one: a number and one word.
local TIMED = {}

-- A plural mark "|4hour:hours;" gives one format for each form, and the
-- format with the mark itself (below).
local function Forms(fmt, out)
	local pre, forms, post = fmt:match("^(.-)|4([^;]*);(.*)$")
	if not pre then
		out[#out + 1] = fmt
		return
	end
	for form in (forms .. ":"):gmatch("([^:]*):") do Forms(pre .. form .. post, out) end
end

for _, key in ipairs({ "DAYS", "HOURS", "MIN", "SEC" }) do
	local fmt = _G["ITEM_ENCHANT_TIME_LEFT_" .. key]
	if type(fmt) == "string" and fmt:find("%%d") then
		local forms = {}
		Forms(fmt, forms)
		-- The tooltip line can keep the mark as it is: "(1 |4hour:hrs;)".
		if fmt:find("|4", 1, true) then forms[#forms + 1] = fmt end
		for _, form in ipairs(forms) do
			-- "%s (%d hrs)" -> "^.- %(%d+ hrs%)$"
			local p = form:gsub("%%s", "\1"):gsub("%%d", "\2")
			p = p:gsub("[%^%$%(%)%%%.%[%]%*%+%-%?]", "%%%0")
			p = p:gsub("\1", ".-"):gsub("\2", "%%d+")
			TIMED[#TIMED + 1] = "^" .. p .. "$"
		end
	end
end
if #TIMED == 0 then TIMED[1] = "%(%d+ %a+%)$" end

local function Timed(text)
	for _, p in ipairs(TIMED) do
		if text:find(p) then return true end
	end
	return false
end

-- The buff on you, by the spell's name. Nil when the game will not say.
local function WeaponBuffOnYou(spells)
	local unknown = false
	for _, name in ipairs(spells) do
		local id = FindAura(name)
		if id then return name end
		if id == nil then unknown = true end
	end
	if unknown then return nil end
	return false
end

-- True, false, or nil when the game will not say. With spells, also the
-- spell whose word the tooltip shows (words[i] is spells[i]'s).
local function HandBuffed(slot, has, words, spells)
	if ns.IsSecret(has) then return nil end
	-- In a fight a buffed hand reads no tooltip: ShouldShow asks on each
	-- check, and the icon shows out of a fight only.
	if has and (not spells or ns.InCombat()) then return true end
	local which
	local found = TooltipFind(slot, function(text)
		for i, word in ipairs(words) do
			if text:find(word, 1, true) then
				which = spells and spells[i]
				return true
			end
		end
		return false
	end)
	-- The game says buffed: the tooltip only says which (a poison may
	-- answer true), so the hand's last buff is remembered too.
	if has then return true, which end
	if found == nil then return nil end
	return found ~= false, which
end

local function Knows(spell)
	local id = ns.SpellID(spell)
	return id and IsPlayerSpell and IsPlayerSpell(id) and true or false
end

-- The weapon buff alert (TICK-0250): saved per class as weaponBuffAlert,
-- on at the start (nothing saved), off saved as false. Off, HUDini looks
-- at no weapon: no icon, no sound, and the HUD does not show for it
-- (why.weaponBuff). Only a class whose file has weaponBuff has the alert
-- (ns.HasWeaponBuffAlert); the setting is saved for any class, as the
-- other class settings are.
function ns.HasWeaponBuffAlert()
	return ns.ClassValue("weaponBuff") ~= nil
end

function ns.GetWeaponBuffAlert()
	return not (HUDiniDB and ns.ClassDB().weaponBuffAlert == false)
end

-- True if it changed. On saves nothing.
function ns.SetWeaponBuffAlert(on)
	if not HUDiniDB then return false end
	local want = on and true or false
	if ns.GetWeaponBuffAlert() == want then return false end
	if want then
		ns.ClassDB().weaponBuffAlert = nil
	else
		ns.ClassDB().weaponBuffAlert = false
	end
	return true
end

-- After a change of the alert or its sound: the icon, and the HUD it can
-- show, follow now. A sound picked while the icon shows waits for the
-- next showing.
function ns.RefreshWeaponBuffAlert()
	if not HUDiniDB then return end
	ns.UpdateBuffMissing()
	if HUDini.UpdateVisibility then HUDini:UpdateVisibility() end
end

-- The weapon buff a weapon in your hands needs, by name, or nil: none
-- needs one, or the game will not say. Each hand's buff read on its
-- tooltip is remembered (weaponBuffLast), so the icon shows the one you
-- use there. A nil also returns true when the game would not say, so the
-- sound does not count a showing twice (ns.SyncWeaponBuffSound).
local function WeaponBuffWanted()
	if not ns.GetWeaponBuffAlert() then return nil end
	local spells = ns.ClassValue("weaponBuff")
	if not (spells and GetWeaponEnchantInfo and KnowsAny(spells)) then return nil end
	local onYou = WeaponBuffOnYou(spells)
	if onYou ~= false then return nil, onYou == nil end
	local ok, hasMain, _, _, _, hasOff = pcall(GetWeaponEnchantInfo)
	if not ok then return nil, true end
	local words = BuffWords(spells)
	local mine = HUDiniDB and ns.ClassDB()
	local bare, unsure
	for _, hand in ipairs({ { MAIN_HAND, hasMain }, { OFF_HAND, hasOff } }) do
		local slot, has = hand[1], hand[2]
		if HoldsWeapon(slot) then
			local buffed, which = HandBuffed(slot, has, words, spells)
			if which and mine then
				if type(mine.weaponBuffLast) ~= "table" then mine.weaponBuffLast = {} end
				mine.weaponBuffLast[slot] = which
			end
			if buffed == false and not bare then bare = slot end
			if buffed == nil then unsure = true end
		end
	end
	if not bare then return nil, unsure end
	local last = mine and type(mine.weaponBuffLast) == "table" and mine.weaponBuffLast[bare]
	if last and Knows(last) then return last end
	for _, spell in ipairs(spells) do
		if Knows(spell) then return spell end
	end
	return nil
end

function ns.WeaponBuffMissing()
	return WeaponBuffWanted() ~= nil
end

-- The weapon buff's spell ID for the own-buff icon: the grid entry's own ID
-- when the spell is on the grid (the glow finds its icon by it), else the
-- client's ID for its name. Nil out of a fight with no weapon buff missing,
-- and always in a fight. InFight, not ns.InCombat: UnitAffectingCombat can
-- stay true past PLAYER_REGEN_ENABLED, and the icon is back at the fight's
-- end check. A nil also returns true when the game would not say.
function ns.WeaponBuffIcon()
	if InFight() then return nil end
	local spell, unsure = WeaponBuffWanted()
	if not spell then return nil, unsure end
	for _, e in ipairs(HUDini.spells) do
		if e.spellID and Plain(C_Spell.GetSpellName(e.spellID)) == spell then return e.spellID end
	end
	return ns.SpellID(spell)
end

-- For /hud debug weapon: what the game says, raw, and what HUDini makes of it.
-- locale: skip a debug report (/hud debug weapon), in English
function ns.WeaponBuffDetail()
	local spells = ns.ClassValue("weaponBuff") or {}
	local words = BuffWords(spells)
	local lines = {}

	local raw = { pcall(GetWeaponEnchantInfo) }
	for i = 1, #raw do raw[i] = ns.IsSecret(raw[i]) and "secret" or tostring(raw[i]) end
	lines[#lines + 1] = "GetWeaponEnchantInfo: " .. table.concat(raw, ", ")

	local onYou = WeaponBuffOnYou(spells)
	lines[#lines + 1] = "Weapon buff on you: " .. (onYou or (onYou == nil and "secret") or "none")

	-- Every buff on you, so a name Forever uses shows up here.
	if C_UnitAuras.GetAuraDataByIndex then
		local buffs = {}
		for i = 1, 40 do
			local okData, data = pcall(C_UnitAuras.GetAuraDataByIndex, "player", i, "HELPFUL")
			if not okData then buffs[#buffs + 1] = "Error: " .. tostring(data) break end
			if not data then break end
			local okRead, name, id = pcall(function() return data.name, data.spellId end)
			name = okRead and Plain(name)
			if name then
				buffs[#buffs + 1] = ("%s (%s)"):format(name, tostring(Plain(id)))
			else
				buffs[#buffs + 1] = "secret"
			end
		end
		lines[#lines + 1] = "Buffs on you: " .. (#buffs > 0 and table.concat(buffs, ", ") or "none")
	end

	for _, hand in ipairs({
		{ "Main hand", MAIN_HAND },
		{ "Off hand", OFF_HAND },
	}) do
		local label, slot = hand[1], hand[2]
		local link = GetInventoryItemLink("player", slot)
		local name = link and link:match("%[(.-)%]") or "empty"
		local buffed = HandBuffed(slot, nil, words)
		lines[#lines + 1] = ("%s: %s. Needs a weapon buff: %s. Tooltip shows one: %s."):format(
			label, name, HoldsWeapon(slot) and "yes" or "no",
			buffed == nil and "cannot read" or (buffed and "yes" or "no"))
		-- The timed lines, or every line when none is timed.
		local all = link and TooltipLines(slot)
		if all then
			local timed = {}
			for _, text in ipairs(all) do
				if Timed(text) then timed[#timed + 1] = text end
			end
			lines[#lines + 1] = "  Tooltip: " .. table.concat(#timed > 0 and timed or all, " | ")
		end
	end
	return lines
end
-- locale: end

-- A fishing pole in your main hand: the bait warning can matter (Alerts/).
function ns.HoldsFishingPole()
	return IsFishing(MAIN_HAND)
end

-- Bait (Shiny Bauble, Nightcrawlers) goes on the pole as a timed enchant,
-- so a fishing pole in hand with no timed line has no bait. Every class.
function ns.BaitMissing()
	if not IsFishing(MAIN_HAND) then return false end
	if GetWeaponEnchantInfo then
		local ok, hasMain = pcall(GetWeaponEnchantInfo)
		if ok and hasMain and not ns.IsSecret(hasMain) then return false end
	end
	return TooltipFind(MAIN_HAND, Timed) == false
end

-- /hud buffs              list the tracked buffs
-- /hud buffs forget Name  stop tracking one
-- /hud buffs clear        forget them all
function ns.BuffsCommand(rest, say)
	local mine = ns.ClassDB()
	mine.buffSpells = mine.buffSpells or {}
	local forget = rest:match("^forget%s+(.+)$")
	if rest:lower() == "clear" then
		wipe(mine.buffSpells)
		say(Text("buffs.cleared"))
	elseif forget and mine.buffSpells[forget] == nil then
		say(Text("buffs.notTracked", forget))
	elseif forget then
		mine.buffSpells[forget] = nil
		say(Text("buffs.stopped", forget))
	else
		local names = {}
		for name in pairs(mine.buffSpells) do names[#names + 1] = name end
		table.sort(names)
		say(#names == 0 and Text("buffs.none") or Text("buffs.list", table.concat(names, ", ")))
	end
	ns.UpdateBuffMissing()
end

ns.On("WHY_SHOW", function()
	local db = HUDiniDB
	-- A long buff you keep up is off, or a weapon buff.
	if db.showWhenBuffMissing then
		if ns.buffMissing then return Text("why.buffOff") end
		if ns.WeaponBuffMissing() then return Text("why.weaponBuff") end
	end
	-- A fishing pole with no bait: show, so the alert can call it out.
	if db.warnNoBait and ns.BaitMissing() then return Text("why.noBait") end
end)

-- What the game says about your weapons and their buffs, line by line, for
-- a bug report.
ns.AddDebugTool("weapon", 6, "debug.weapon", function()
	ns.Say(Text("debug.weaponTitle"))
	for _, line in ipairs(ns.WeaponBuffDetail()) do ns.Detail("  " .. line) end
end)

ns.AddCommand({ word = "buffs", section = "lists", order = 1, args = "[forget Name|clear]", help = "help.buffs", -- locale: skip command syntax
	run = function(rest) ns.BuffsCommand(rest, ns.Say) end })
