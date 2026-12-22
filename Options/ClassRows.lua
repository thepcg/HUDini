--[[--------------------------------------------------------------------------
	HUDini - Options: the rows saved for your class

	A spell pick, and a class alert's sound. The Alerts page and the Your
	class page both use them.
----------------------------------------------------------------------------]]

local ADDON, ns = ...

local Text = ns.Text
local Panel = ns.Panel
local DropdownFor, GreyUnless, Proxy, Remember = Panel.DropdownFor, Panel.GreyUnless, Panel.Proxy, Panel.Remember
local flairFns = Panel.flairFns

--------------------------------------------------------------------------------
-- A spell pick
--
-- Each is a proxy over ns.GetClassPick / ns.SetClassPick (Spells/Picks.lua);
-- the setter only saves, and the row's callback applies. Its default is
-- Class default, so a page's Defaults resets the class you are playing, and
-- no other. Every pick is built on every class, so a player can add the
-- spell a class file lacks.
--------------------------------------------------------------------------------

-- A pick the action bars do not list: an ID typed with the old command shows
-- as "2139 (Counterspell)", a list as typed. A secret name shows the ID.
local function PickLabel(pick)
	local id = tonumber(pick)
	if not id then return pick end
	local ok, name = pcall(C_Spell.GetSpellName, id)
	if ok and not ns.IsSecret(name) and type(name) == "string" then
		return id .. " (" .. name .. ")"
	end
	return pick
end

-- Class default, None, the spells on your action bars, or for Resource the
-- buffs HUDini saw stack (A to Z, each once: ns.ClassPickSpells), then your
-- pick if none of those.
local function PickChoices(key, dispelType)
	return function()
		local name, noneKnown = ns.ClassDefaultName(key, dispelType)
		local first = name and Text("opt.class.default", name)
			or noneKnown and Text("opt.class.defaultUnknown")
			or Text("opt.class.defaultNone")
		-- The closed list says the spell alone.
		local out = { { ns.PICK_DEFAULT, first, nil, name or noneKnown and Text("opt.class.notYet") or Text("opt.class.none") }, { ns.PICK_NONE, Text("opt.class.none") } }
		local listed = { [ns.PICK_DEFAULT] = true, [ns.PICK_NONE] = true }
		for _, spell in ipairs(ns.ClassPickSpells(key)) do
			if not listed[spell] then
				out[#out + 1] = { spell, spell }
				listed[spell] = true
			end
		end
		local pick = ns.GetClassPick(key, dispelType)
		if pick and not listed[pick] then out[#out + 1] = { pick, PickLabel(pick) } end
		return out
	end
end

-- One spell row. onSet runs after the pick is saved, inside the setter
-- (rule 1, TICK-0068 Notes).
function Panel.Pick(category, key, label, tooltip, dispelType, onSet)
	local name = "class_" .. key .. (dispelType and ("_" .. dispelType) or "") -- locale: skip a setting name
	local setting = Proxy(category, name, Settings.VarType.String, label, ns.PICK_DEFAULT,
		function() return ns.GetClassPick(key, dispelType) or ns.PICK_DEFAULT end,
		function(pick)
			ns.SetClassPick(key, pick, dispelType)
			if onSet then onSet() end
		end)
	return setting, DropdownFor(category, setting, tooltip, PickChoices(key, dispelType))
end

--------------------------------------------------------------------------------
-- A class alert's sound (TICK-0233, TICK-0234, docs/design/sound-picker.md)
--
-- a: { setting, sound }, an entry of ns.CLASS_ALERT_SOUNDS and its like.
-- key: its text. row: false registers the setting only, so Defaults resets
-- it on a class that has no such alert. Usable: gray while it is false. The
-- names after it are the settings that change the answer.
--------------------------------------------------------------------------------

function Panel.ClassSound(category, layout, a, key, row, Usable, ...)
	local function Choice() return ns.SoundChoice(ns.GetClassAlertSound(a.setting), a.sound) end
	-- No control of its own: Defaults writes Off through it, and a pick in
	-- the picker announces itself through it.
	local setting = Proxy(category, "class_" .. a.setting, Settings.VarType.String, Text(key), "off", -- locale: skip a setting name
		function() local c = Choice(); return c and c.key or "off" end,
		function(pick)
			ns.SetClassAlertSound(a.setting, pick ~= "off" and ns.NewSoundChoice(pick, 100) or false)
		end,
		function() ns.RepaintSoundPickers() end)
	if not row then return end
	local tip = Text(key .. ".tip")
	local bind = {
		get = function() return ns.GetClassAlertSound(a.setting) end,
		set = function(choice)
			if ns.SetClassAlertSound(a.setting, choice or false) and setting.NotifyUpdate then
				setting:NotifyUpdate()
			end
		end,
		default = a.sound, withOff = true, label = Text(key), tip = tip, enabled = Usable,
	}
	GreyUnless(Remember(ns.AddSoundRow(category, layout, bind), tip), Usable, ...)
	flairFns[#flairFns + 1] = function() bind.tip = Text(key .. ".tip"); bind.label = Text(key) end
end
