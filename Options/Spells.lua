--[[--------------------------------------------------------------------------
	HUDini - Options: the Spells page

	What each spell of yours does on the HUD: a glow, a timer bar, a sound.
	Saved for this class only. One card for each kind of spell, and in it one
	row for each spell, with its controls side by side:

		Cooldowns      ready glow, timer bar, sound
		Execute        usable glow, sound
		Your debuffs   missing glow, timer bar, sound
		Buff timers    timer bar

	Before them stand the two reminders that also come from your spells: the
	tank buff and the items you make.

	A spell you do not know gets no row, unless you saved something for it, so
	you can turn it off. The spellbook may not be read yet at load, so the
	window asks for new rows each time it opens (ns.AddMoreSpellRows), and a
	new row goes to the end of its own card.
----------------------------------------------------------------------------]]

local ADDON, ns = ...

local Text = ns.Text
local Settings = ns.Form
local Panel = ns.Panel
local GreyUnless, On, Proxy, Remember = Panel.GreyUnless, Panel.On, Panel.Proxy, Panel.Remember

--------------------------------------------------------------------------------
-- The kinds of spell row
--
-- Each has its texts' prefix, its settings' name, and a getter and a setter
-- for each column it has. GetSound gives the saved choice, with its volume.
--------------------------------------------------------------------------------

-- locale: skip setting names
local KINDS = {
	cooldowns = { prefix = "opt.cd", setting = "class_cooldown_", look = "TimerLookId", sound = "READY_SOUND_DEFAULT",
		GetGlow = "GetCooldownGlow", SetGlow = "SetCooldownGlow", GetBar = "GetTimerBar", SetBar = "SetTimerBar",
		GetSound = "GetCooldownSoundValue", SetSound = "SetCooldownSound", SoundKey = "GetCooldownSound" },
	execute = { prefix = "opt.exec", setting = "class_execute_", sound = "EXECUTE_SOUND_DEFAULT",
		GetGlow = "GetExecuteGlow", SetGlow = "SetExecuteGlow",
		GetSound = "GetExecuteSoundValue", SetSound = "SetExecuteSound", SoundKey = "GetExecuteSound" },
	debuffs = { prefix = "opt.dot", setting = "class_debuff_", look = "DebuffTimerLookId", sound = "MISSING_SOUND_DEFAULT",
		GetGlow = "GetDebuffGlow", SetGlow = "SetDebuffGlow", GetBar = "GetDebuffBar", SetBar = "SetDebuffBar",
		GetSound = "GetDebuffSoundValue", SetSound = "SetDebuffSound", SoundKey = "GetDebuffSound" },
	buffs = { prefix = "opt.buff", setting = "class_bufftimer_", look = "BuffTimerLookId",
		GetBar = "GetBuffBar", SetBar = "SetBuffBar" },
}
-- locale: end

local function BuildSpells(category)
	-- The cards in their order, each with the rows it has so far. The page's
	-- list is written again from them after new rows came.
	local ORDER = { "tank", "items", "cooldowns", "execute", "debuffs", "buffs" }
	local cards, into = {}, nil
	for _, name in ipairs(ORDER) do cards[name] = {} end
	-- Every row maker of Kit.lua adds to the page it is given: here, to the
	-- card that is being filled.
	local page = setmetatable({ AddInitializer = function(_, row) into[#into + 1] = row end }, { __index = category })

	local function Card(name, head, tooltip)
		into = cards[name]
		if #into == 0 then Panel.Header(page, head, tooltip) end
	end

	-- A setting's name is the spell's letters. Two names with the same
	-- letters, or a name with none (a ruRU, koKR or zhCN client), get a
	-- number from the name's bytes.
	local usedName = {}
	local function SettingName(prefix, spell)
		local base = prefix .. spell:gsub("[^%w]", "")
		if base == prefix or usedName[base] then
			local h = 5381
			for i = 1, #spell do h = (h * 33 + spell:byte(i)) % 4294967296 end
			local name, n = base .. "_" .. h, 1
			while usedName[name] do name, n = base .. "_" .. h .. "_" .. n, n + 1 end
			base = name
		end
		usedName[base] = true
		return base
	end

	-- One spell's row, made once.
	local made = { cooldowns = {}, execute = {}, debuffs = {}, buffs = {} }
	local function SpellRow(name, spell, tooltip)
		local kind = KINDS[name]
		local base = SettingName(kind.setting, spell)
		made[name][spell] = true
		local grid, soundBind, look = {}, nil, nil
		-- No default: Put this page back leaves a spell's choices alone.
		if kind.GetGlow then
			grid.glow = Proxy(category, base .. "_glow", Settings.VarType.Boolean, spell, nil, -- locale: skip a setting name
				function() return ns[kind.GetGlow](spell) and true or false end, function(on) ns[kind.SetGlow](spell, on) end)
		end
		if kind.GetBar then
			grid.bar = Proxy(category, base .. "_bar", Settings.VarType.Boolean, spell, nil, -- locale: skip a setting name
				function() return ns[kind.GetBar](spell) and true or false end, function(on) ns[kind.SetBar](spell, on) end)
			-- The bar's own look. Never gray: it can be picked first.
			look = { id = ns[kind.look](spell), label = spell, allTimers = true, tip = Text(kind.prefix .. ".bar.tip") }
			ns.BarLookSettings(category, look.id, base .. "_look") -- locale: skip a setting name
		end
		if kind.GetSound then
			grid.sound = Proxy(category, base .. "_sound", Settings.VarType.String, spell, nil, -- locale: skip a setting name
				function() return ns[kind.SoundKey](spell) or "off" end, function(key) ns[kind.SetSound](spell, key) end)
			soundBind = {
				get = function() return ns[kind.GetSound](spell) or false end,
				set = function(choice) ns[kind.SetSound](spell, choice or false) end,
				default = ns[kind.sound], withOff = true,
				label = Text(kind.prefix .. ".sound"), tip = Text(kind.prefix .. ".sound.tip"),
			}
		end
		page:AddInitializer(Remember(Settings.CreateElementInitializer({ name = spell, tooltip = tooltip,
			grid = grid, look = look, soundBind = soundBind, prefix = kind.prefix, kind = name }), tooltip))
	end

	local function SpellCard(name, list, head, headTip, tooltip, First)
		if #list == 0 then return end
		local new = #cards[name] == 0
		Card(name, head, headTip)
		if new then
			if First then First() end
			local kind = KINDS[name]
			page:AddInitializer(Settings.CreateElementInitializer({ name = "", gridHead = true, prefix = kind.prefix,
				columns = { glow = kind.GetGlow ~= nil, bar = kind.GetBar ~= nil, sound = kind.GetSound ~= nil } }))
		end
		for _, spell in ipairs(list) do SpellRow(name, spell, tooltip) end
	end

	local function Known(spell) return ns.KnownSpell(spell) and true or false end

	-- The tank buff (TICK-0208): a Paladin's Righteous Fury, once you know it.
	local hasTankRow = false
	local function AddTank()
		if hasTankRow or not ns.TankBuffSpell() then return end
		local tank = ns.ClassDefault("tankBuff")
		if type(tank) ~= "table" or type(tank.buff) ~= "string" then return end
		hasTankRow = true
		local with = type(tank.with) == "table" and tank.with[1] or tank.with
		with = type(with) == "string" and with or tank.buff
		-- The buff's name as the client has it, else the class file's.
		local buff = tank.buff
		local ok, name = pcall(C_Spell.GetSpellName, ns.TankBuffSpell())
		if ok and not ns.IsSecret(name) and type(name) == "string" and name ~= "" then buff = name end
		Card("tank", Text("opt.head.tankBuff"))
		local setting = Proxy(category, "class_tankBuff", Settings.VarType.Boolean, -- locale: skip a setting name
			Text("opt.class.tankBuff", buff), nil,
			function() return ns.GetTankBuff() end, function(on) ns.SetTankBuff(on) end)
		GreyUnless(Remember(Settings.CreateCheckbox(page, setting, Text("opt.class.tankBuff.tip", buff, with)),
			nil, "opt.class.tankBuff.tip", buff, with), On("showHealth"), "showHealth")
	end

	-- The items you make (TICK-0182): one row for each item of the class file
	-- whose spell you know, or whose choice you saved. Its name is the item's,
	-- or its spell's while the game has not loaded the item.
	local hasItemRow = {}
	local function SavedItem(key)
		local mine = ns.ClassDB()
		return type(mine) == "table" and type(mine.missingItem) == "table" and mine.missingItem[key] ~= nil
	end
	local function AddItems()
		for _, item in ipairs(ns.MissingItemRows() or {}) do
			local key = item.key
			if not hasItemRow[key] and (ns.MissingItemKnown(item) ~= nil or SavedItem(key)) then
				hasItemRow[key] = true
				Card("items", Text("opt.head.items"), Text("opt.head.items.tip"))
				local spell = item.make or (type(item.needs) == "table" and item.needs[1]) or item.needs
				local setting = Proxy(category, "class_item_" .. key, Settings.VarType.Boolean, -- locale: skip a setting name
					ns.MissingItemName(item) or tostring(spell), nil,
					function() return ns.GetMissingItem(key) end, function(on) ns.SetMissingItem(key, on) end)
				local tip = Text("opt.class.item.tip")
				GreyUnless(Remember(Settings.CreateCheckbox(page, setting, tip), tip), On("showHealth"), "showHealth")
			end
		end
	end

	-- Cooldowns (TICK-0201): the class file's spells in its order, then every
	-- other spell of yours with a cooldown (TICK-0162), A to Z.
	local function AddCooldowns()
		local all, count = ns.CooldownSpells()
		count = count or #all
		local class, more, seen = {}, {}, {}
		local function Take(list, spell, mustKnow)
			if type(spell) ~= "string" or made.cooldowns[spell] or seen[spell] then return end
			-- The saved choice only, not a class default (TICK-0181): another
			-- race's racial gets no row.
			if mustKnow and not Known(spell) and not ns.CooldownSaved(spell) then return end
			seen[spell], list[#list + 1] = true, spell
		end
		for i = 1, count do Take(class, all[i], true) end
		for i = count + 1, #all do Take(more, all[i], false) end
		for _, spell in ipairs(ns.TimerBarSpells() or {}) do Take(more, spell, true) end
		table.sort(more)
		for _, spell in ipairs(more) do class[#class + 1] = spell end
		SpellCard("cooldowns", class, Text("opt.head.cooldowns"), Text("opt.head.cooldowns.tip"), Text("opt.class.cooldown.tip"))
	end

	local function AddExecute()
		local add = {}
		for _, spell in ipairs(ns.ExecuteSpells() or {}) do
			if not made.execute[spell] and Known(spell) then add[#add + 1] = spell end
		end
		SpellCard("execute", add, Text("opt.head.execute"), Text("opt.head.execute.tip"), Text("opt.class.execute.tip"))
	end

	local function AddDebuffs()
		local add = {}
		for _, spell in ipairs(ns.DebuffSpells() or {}) do
			if not made.debuffs[spell] and (Known(spell) or ns.DebuffSaved(spell)) then add[#add + 1] = spell end
		end
		SpellCard("debuffs", add, Text("opt.head.debuffs"), Text("opt.head.debuffs.tip"), Text("opt.class.debuff.tip"))
	end

	-- Type a buff's name or spell ID and press Enter. The setting reads as an
	-- empty text, so the box empties; the add says in chat what it did.
	local function AddBox()
		local setting = Proxy(category, "class_bufftimer_add", Settings.VarType.String, -- locale: skip a setting name
			Text("opt.buffTimerAdd"), nil, function() return "" end,
			function(text)
				local name, why = ns.AddBuffTimer(text)
				if name then
					ns.Say(Text("class.buffTimerAdded", name))
					ns.AddMoreSpellRows()
					if ns.OptionsShown() then ns.OptionsWindow.Draw() end
				elseif why == "unknown" then
					ns.Say(Text("class.buffTimerUnknown", text))
				end
			end)
		local tip = Text("opt.buffTimerAdd.tip")
		page:AddInitializer(Remember(Settings.CreateElementInitializer(
			{ name = Text("opt.buffTimerAdd"), tooltip = tip, textSetting = setting, enterOnly = true }), tip))
	end

	local function AddBuffs()
		local add = {}
		for _, spell in ipairs(ns.BuffTimerSpells() or {}) do
			if not made.buffs[spell] then add[#add + 1] = spell end
		end
		SpellCard("buffs", add, Text("opt.head.buffTimers"), Text("opt.head.buffTimers.tip"), Text("opt.class.buffTimer.tip"), AddBox)
	end

	function ns.AddMoreSpellRows()
		if InCombatLockdown() then return end
		-- An error in one kind stops no other, and loses no row it made.
		for _, Add in ipairs({ AddTank, AddItems, AddCooldowns, AddExecute, AddDebuffs, AddBuffs }) do ns.Call(Add) end
		wipe(category.rows)
		for _, name in ipairs(ORDER) do
			for _, row in ipairs(cards[name]) do category.rows[#category.rows + 1] = row end
		end
		if #category.rows == 0 then
			category.rows[1] = Settings.CreateNote(Text("opt.note.noSpells"), 1)
		end
	end
	ns.AddMoreSpellRows()
end
Panel.BuildSpells = BuildSpells
