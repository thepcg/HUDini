--[[--------------------------------------------------------------------------
	HUDini - Options: the Alerts page

	One card for each alert, with all of it in one place: on or off, its
	spell, its sound. The order is how often a player needs it: your class's
	alerts, the buffs, then the rest.
----------------------------------------------------------------------------]]

local ADDON, ns = ...

local Text = ns.Text
local Settings = ns.Form
local Panel = ns.Panel
local Button, Checkbox, ClassHas, ClassSound = Panel.Button, Panel.Checkbox, Panel.ClassHas, Panel.ClassSound
local DropdownFor, GreyUnless, Header, On = Panel.DropdownFor, Panel.GreyUnless, Panel.Header, Panel.On
local Pick, Proxy, Remember, SliderFor, Under = Panel.Pick, Panel.Proxy, Panel.Remember, Panel.SliderFor, Panel.Under
local flairFns = Panel.flairFns

local function RepaintPickers() ns.RepaintSoundPickers() end

local function BuildAlerts(category, layout)
	-- The entries of ns.CLASS_ALERT_SOUNDS, and which your class has.
	local sound, mine = {}, {}
	for _, a in ipairs(ns.CLASS_ALERT_SOUNDS) do sound[a.dispel or a.alert] = a end
	for _, a in ipairs(ns.ClassAlertSounds()) do mine[a.setting] = true end

	-- The box that turns an alert on: built on every class, as you can give
	-- any class the spell. Gray while it has none, or while the bar it draws
	-- on is off; a pick may gray it.
	local function AlertBox(key, setting, bar, ...)
		GreyUnless(Checkbox(category, setting, Text("opt." .. setting), Text("opt." .. setting .. ".tip")),
			function() return HUDiniDB[bar] and ClassHas(key) or false end, bar, ...)
	end

	-- An alert's sound: gray while the alert is off, or it has no spell. A
	-- sound the class file has no alert for gets no row.
	local function AlertSound(name, box, bar, pickName, Has)
		local a = sound[name]
		ClassSound(category, layout, a, "opt.class.sound." .. name, mine[a.setting], -- locale: skip a key prefix
			function() return HUDiniDB[box] and HUDiniDB[bar] and Has() or false end, bar, box, pickName)
	end

	-- The three that need an ability of your class. One your class has no
	-- ability for goes under More, at the end: you can still give it one.
	local ability = {}
	function ability.interrupt()
		Header(layout, Text("opt.head.interrupt"), Text("opt.head.alert.tip"))
		AlertBox("interrupt", "glowOnKickable", "showTargetCast", "class_interrupt")
		Pick(category, "interrupt", Text("opt.class.interrupt"), Text("opt.class.interrupt.tip"), nil, RepaintPickers)
		AlertSound("interrupt", "glowOnKickable", "showTargetCast", "class_interrupt", function() return ClassHas("interrupt") end)
	end
	function ability.dispel()
		Header(layout, Text("opt.head.dispel"), Text("opt.head.alert.tip"))
		AlertBox("dispel", "warnDispel", "showPower", "class_dispel_Curse", "class_dispel_Poison", "class_dispel_Disease", "class_dispel_Magic")
		for _, dispelType in ipairs(ns.DISPEL_TYPES) do
			local _, row = Pick(category, "dispel", dispelType,
				Text("opt.class.dispel.tip", dispelType, dispelType, dispelType), dispelType, RepaintPickers)
			-- Its tooltip joins in the kind, so its key is not found from its text.
			Remember(row, nil, "opt.class.dispel.tip", dispelType, dispelType, dispelType)
			AlertSound(dispelType, "warnDispel", "showPower", "class_dispel_" .. dispelType, function() -- locale: skip a setting name
				local dispel = ns.ClassValue("dispel")
				return type(dispel) == "table" and dispel[dispelType] ~= nil
			end)
		end
	end
	function ability.purge()
		Header(layout, Text("opt.head.purge"), Text("opt.head.alert.tip"))
		AlertBox("purge", "showPurgeable", "showTargetHealth", "class_purge")
		Pick(category, "purge", Text("opt.class.purge"), Text("opt.class.purge.tip"), nil, RepaintPickers)
		AlertSound("purge", "showPurgeable", "showTargetHealth", "class_purge", function() return ClassHas("purge") end)
	end
	local later = {}
	for _, key in ipairs({ "interrupt", "dispel", "purge" }) do -- locale: skip field names
		if ClassHas(key) then ability[key]() else later[#later + 1] = key end
	end

	-- The game grays the label; the picker reads enabled on a repaint. A
	-- spell pick repaints through its own onSet (Pick, above).
	for _, key in ipairs({ "glowOnKickable", "warnDispel", "showPurgeable", "showTargetCast", "showPower", "showTargetHealth" }) do
		Settings.SetOnValueChangedCallback("HUDini_" .. key, RepaintPickers)
	end

	Header(layout, Text("opt.head.buffs"), Text("opt.head.alert.tip"))
	AlertBox("keepUp", "warnKeepUp", "showHealth", "class_keepUp")
	select(2, Pick(category, "keepUp", Text("opt.class.keepUp"), Text("opt.class.keepUp.tip"))):Indent()
	-- The shield (TICK-0260): the class file's list only, no pick.
	if ns.ClassDefault("shield") ~= nil then
		AlertBox("shield", "warnShield", "showHealth")
	else
		Panel.Register(category, "warnShield", Settings.VarType.Boolean, Text("opt.warnShield"))
	end
	GreyUnless(Checkbox(category, "warnOwnBuff", Text("opt.warnOwnBuff"), Text("opt.warnOwnBuff.tip")),
		On("showHealth"), "showHealth")
	-- A sound when either red icon left of the health bar turns on in a
	-- fight: the personal buff (Lightning Shield) or the combat buff. Saved
	-- per class (TICK-0163), with its volume (TICK-0232). Off, or the sound
	-- to play: one row, the sound picker (D-051, TICK-0233), whose Off
	-- turns it off. Gray unless one of the two icons can
	-- show.
	--
	-- The proxy setting stays, with no control of its own: Defaults resets
	-- it, and HUDini setup's sound box repaints the row by its name. The
	-- picker reads and writes the saved choice itself. Its default is the
	-- class's start, a plain value known at build: Raid warning for a class
	-- whose sound starts on (keepUpSoundOn), else Off. Defaults writes that
	-- start at full volume, which saves as the start does (true).
	-- The shield row (TICK-0260) counts only for a class file with a
	-- shield list: a Shaman's is on by default but can show nothing.
	local function KeepUpSoundOn()
		local shield = HUDiniDB.warnShield and ns.ClassDefault("shield") ~= nil
		return HUDiniDB.showHealth and (HUDiniDB.warnOwnBuff or HUDiniDB.warnKeepUp or shield)
			and true or false
	end
	local keepUpSetting = Proxy(category, "class_keepUpSound", Settings.VarType.String,
		Text("opt.class.keepUpSound"),
		ns.ClassDefault("keepUpSoundOn") == true and ns.MISSING_SOUND_DEFAULT or "off",
		function() return ns.GetKeepUpSoundChoice() or "off" end,
		function(pick)
			if pick == "off" then ns.SetKeepUpSound("off") else ns.SetKeepUpSound({ key = pick, volume = 100 }) end
		end,
		function() ns.RepaintSoundPickers() end)
	local keepUpTip = Text("opt.class.keepUpSound.tip")
	local keepUpBind = {
		get = function() return ns.GetKeepUpSoundValue() or false end,
		-- A pick announces itself through the proxy, so Repeat looks again.
		set = function(choice)
			if ns.SetKeepUpSound(choice or false) and keepUpSetting.NotifyUpdate then
				keepUpSetting:NotifyUpdate()
			end
		end,
		default = ns.MISSING_SOUND_DEFAULT,
		withOff = true,
		label = Text("opt.class.keepUpSound"),
		tip = keepUpTip,
		enabled = KeepUpSoundOn,
	}
	local keepUpRow = ns.AddSoundRow(category, layout, keepUpBind)
	GreyUnless(Remember(keepUpRow, keepUpTip), KeepUpSoundOn, "showHealth", "warnOwnBuff", "warnKeepUp", "warnShield")
	-- The picker's own tooltip follows a flair change, as the row's does.
	flairFns[#flairFns + 1] = function()
		keepUpBind.tip = Text("opt.class.keepUpSound.tip")
		keepUpBind.label = Text("opt.class.keepUpSound")
	end
	-- Repeat (TICK-0234): the sound again every few seconds while a red
	-- icon shows in a fight. Saved per class, off until you turn it on.
	-- Gray unless the row above can play: not gray, with a sound picked.
	do
		local again = Proxy(category, "class_keepUpRepeat", Settings.VarType.Boolean, Text("opt.class.keepUpRepeat"), -- locale: skip a setting name
			false, function() return ns.GetKeepUpRepeat() end, function(on) ns.SetKeepUpRepeat(on) end)
		local againTip = Text("opt.class.keepUpRepeat.tip")
		Under(Remember(Settings.CreateCheckbox(category, again, againTip), againTip),
			function()
				return KeepUpSoundOn()
					and ns.SoundChoice(ns.GetKeepUpSoundValue(), ns.MISSING_SOUND_DEFAULT) ~= nil
			end, "showHealth", "warnOwnBuff", "warnKeepUp", "warnShield", "class_keepUpSound")
	end
	-- The weapon buff alert (TICK-0250, TICK-0251): out of a fight, a weapon
	-- you hold with no weapon buff shows in the own-buff icon by the health
	-- bar. Only a class whose file has weaponBuff gets the row (the Rogue and
	-- the Shaman), as the pet row. Saved per class, on until you turn it off,
	-- so its default is a plain true. Gray unless that icon can show: the
	-- health bar and the personal buff reminder (General). A change shows
	-- at once (ns.RefreshWeaponBuffAlert), and its sound row looks again.
	local function WeaponBuffOn()
		return HUDiniDB.showHealth and HUDiniDB.warnOwnBuff and true or false
	end
	if ns.HasWeaponBuffAlert() then
		local weapon = Proxy(category, "class_weaponBuffAlert", Settings.VarType.Boolean, -- locale: skip a setting name
			Text("opt.class.weaponBuffAlert"), true,
			function() return ns.GetWeaponBuffAlert() end,
			function(on) ns.SetWeaponBuffAlert(on) end,
			function()
				ns.RefreshWeaponBuffAlert()
				ns.RepaintSoundPickers()
			end)
		local weaponTip = Text("opt.class.weaponBuffAlert.tip")
		GreyUnless(Remember(Settings.CreateCheckbox(category, weapon, weaponTip), weaponTip),
			WeaponBuffOn, "showHealth", "warnOwnBuff")
	end
	-- Its sound (TICK-0251): beside the list (ns.WEAPON_BUFF_SOUND). Gray
	-- unless its alert can show.
	ClassSound(category, layout, ns.WEAPON_BUFF_SOUND, "opt.class.sound.weaponBuff", ns.HasWeaponBuffAlert(),
		function() return WeaponBuffOn() and ns.GetWeaponBuffAlert() and true or false end,
		"showHealth", "warnOwnBuff", "class_weaponBuffAlert")
	-- The game grays the label; the picker reads enabled on a repaint.
	for _, key in ipairs({ "showHealth", "warnOwnBuff", "warnKeepUp", "warnShield" }) do
		Settings.SetOnValueChangedCallback("HUDini_" .. key, function()
			ns.RepaintSoundPickers()
		end)
	end

	-- The ammo alert (TICK-0193, TICK-0237): "Low ammo" or "No ammo" left
	-- of the health bar, with a bow, gun or crossbow. Saved per class, on
	-- for a Hunter only until you pick. Its default is that class default,
	-- a plain value known at build, so Defaults gives it back. Gray without
	-- the health bar: the icon sits by it. Only a class that can use a bow,
	-- gun or crossbow gets the row (TICK-0241: a Shaman saw it).
	local token, hasSupplies = ns.ClassToken(), false
	if token == "HUNTER" or token == "WARRIOR" or token == "ROGUE" then
		Header(layout, Text("opt.head.ammo"))
		hasSupplies = true
		local ammo = Proxy(category, "class_ammo", Settings.VarType.Boolean, Text("opt.class.ammo"), -- locale: skip a setting name
			token == "HUNTER",
			function() return ns.GetAmmoWarn() end,
			function(on) ns.SetAmmoWarn(on) end)
		local ammoTip = Text("opt.class.ammo.tip")
		GreyUnless(Remember(Settings.CreateCheckbox(category, ammo, ammoTip), ammoTip),
			On("showHealth"), "showHealth")
	end

	-- The pet alert (TICK-0192): the spell your pet needs, left of the
	-- health bar. Only a class whose file has a pet field gets the row (and
	-- its setting); saved per class, on until you turn it off, so its
	-- default is a plain true. Gray without the health bar, as the ammo.
	if type(ns.PetAlertData()) == "table" then
		if not hasSupplies then Header(layout, Text("opt.head.pet")) end
		local pet = Proxy(category, "class_pet", Settings.VarType.Boolean, Text("opt.class.pet"), -- locale: skip a setting name
			true,
			function() return ns.GetPetAlert() end,
			function(on) ns.SetPetAlert(on) end)
		local petTip = Text("opt.class.pet.tip")
		GreyUnless(Remember(Settings.CreateCheckbox(category, pet, petTip), petTip),
			On("showHealth"), "showHealth")
	end

	-- The pull spell (TICK-0264, D-055): a spell you know that you cast on
	-- an enemy from range (ns.PullSpellChoices, read each time the menu
	-- opens), and a sound for its range coming in and going out. Saved per
	-- class; None at the start, and its two sound rows Off. The sound rows
	-- are gray while the pick is None, or a spell you no longer know.
	do
		Header(layout, Text("opt.head.pull"), Text("opt.head.pull.tip"))
		local function Picked() return ns.GetPullSpell() ~= nil end
		-- The pick is a spell name ("" for None), as HUDini keeps spells.
		local function PickName() return select(2, ns.GetPullSpell()) or "" end
		local pull = Proxy(category, "class_pullSpell", Settings.VarType.String, Text("opt.class.pullSpell"), "", -- locale: skip a setting name
			PickName,
			function(name) ns.SetPullSpell(name) end,
			function() ns.RepaintSoundPickers() end)
		DropdownFor(category, pull, Text("opt.class.pullSpell.tip"), function()
			local out, listed = { { "", Text("opt.class.none") } }, {}
			for _, s in ipairs(ns.PullSpellChoices()) do
				out[#out + 1] = { s.name, s.name }
				listed[s.name] = true
			end
			-- A pick you know that the list leaves out still shows by name.
			local pick = PickName()
			if pick ~= "" and not listed[pick] then out[#out + 1] = { pick, pick } end
			return out
		end)
		for _, a in ipairs(ns.PULL_SOUNDS) do
			ClassSound(category, layout, a, "opt.class.sound." .. a.alert, true, Picked, "class_pullSpell") -- locale: skip a key prefix
		end
	end

	Header(layout, Text("opt.head.alertsForEveryClass"))
	GreyUnless(Checkbox(category, "warnTargetBuff", Text("opt.warnTargetBuff"),
		Text("opt.warnTargetBuff.tip")), On("showTargetHealth"), "showTargetHealth")
	Checkbox(category, "warnRacial", Text("opt.warnRacial"), Text("opt.warnRacial.tip"))
	-- Never gray: with the health bar off it still keeps the HUD in view.
	Checkbox(category, "warnNoBait", Text("opt.warnNoBait"),
		Text("opt.warnNoBait.tip"))

	-- Sound alerts (TICK-0233 step 3, docs/design/sound-picker.md section 3):
	-- TICK-0235's five sounds, saved for every character, each a picker
	-- that starts Off. Low health and Low mana each have a line slider
	-- under them, gray until their sound has a pick. A class with no mana
	-- gets no Low mana rows; their settings are still registered, so
	-- Defaults resets them.
	Header(layout, Text("opt.head.soundAlerts"), Text("opt.head.soundAlerts.tip"))
	local hasMana = tContains(ns.ClassPowerKeys(), "mana")
	local LABEL = {
		soundCombatStart = "opt.sound.combatStart", soundCombatEnd = "opt.sound.combatEnd",
		soundLowHealth = "opt.sound.lowHealth", soundLowMana = "opt.sound.lowMana",
		soundHonorKill = "opt.sound.honorKill",
		soundLowHealthAt = "opt.sound.lowHealthAt", soundLowManaAt = "opt.sound.lowManaAt",
	}
	local function Pct(v) return ("%d%%"):format(v) end
	for _, a in ipairs(ns.SOUND_ALERTS) do
		local key = LABEL[a.setting]
		local function Choice() return HUDiniDB and ns.SoundChoice(HUDiniDB[a.setting], a.sound) or nil end
		-- The proxy has no control of its own: Defaults writes Off through
		-- it, and the line under it looks again on its change. A pick in the
		-- picker announces itself through it (NotifyUpdate).
		local setting = Proxy(category, a.setting, Settings.VarType.String, Text(key), "off",
			function() local c = Choice(); return c and c.key or "off" end,
			function(pick)
				ns.SetSoundAlert(a.setting, pick ~= "off" and ns.NewSoundChoice(pick, 100) or false)
			end,
			function() ns.RepaintSoundPickers() end)
		local line
		if a.line then
			local L = ns.SOUND_ALERT_LINE
			line = Proxy(category, a.line, Settings.VarType.Number, Text(LABEL[a.line]), L.default,
				function() return ns.SoundAlertLine(HUDiniDB[a.line]) end,
				function(v) ns.SetSoundAlertLine(a.line, v) end)
		end
		if a.setting ~= "soundLowMana" or hasMana then
			local tip = Text(key .. ".tip")
			local bind = {
				get = function() return Choice() or false end,
				set = function(choice)
					if ns.SetSoundAlert(a.setting, choice or false) and setting.NotifyUpdate then
						setting:NotifyUpdate()
					end
				end,
				default = a.sound, withOff = true, label = Text(key), tip = tip,
			}
			Remember(ns.AddSoundRow(category, layout, bind), tip)
			flairFns[#flairFns + 1] = function() bind.tip = Text(key .. ".tip"); bind.label = Text(key) end
			if line then
				local L = ns.SOUND_ALERT_LINE
				Under(SliderFor(category, line, Text(LABEL[a.line] .. ".tip"), L.min, L.max, L.step, Pct),
					function() return Choice() ~= nil end, a.setting)
			end
		end
	end

	Panel.Advanced(layout)
	-- /hud buffs lists them and forgets one.
	Button(layout, Text("opt.trackedBuffs"), Text("opt.trackedBuffs.button"),
		function() ns.BuffsCommand("clear", function() end) end, Text("opt.trackedBuffs.tip")).data.sure = true
	for _, key in ipairs(later) do ability[key]() end
end
Panel.BuildAlerts = BuildAlerts
