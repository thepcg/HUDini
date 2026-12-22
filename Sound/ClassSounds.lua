--[[--------------------------------------------------------------------------
	HUDini - Class alert sounds

	The interrupt and dispel sounds: which one plays, and their saved picks.
----------------------------------------------------------------------------]]

local ADDON, ns = ...


--------------------------------------------------------------------------------
-- The class alert sounds (TICK-0234, D-051)
--
-- The interrupt outline, the dispel tint (a sound for each debuff type) and
-- the purgeable icons each play their own sound once, as the alert starts
-- showing, not at each update. Saved per class (ns.ClassDB()) as a sound
-- choice (Sound/Sounds.lua): false or nothing saved is off, the start for each.
-- ns.CLASS_ALERT_SOUNDS lists them with the sound a picker turns on, for
-- the Alerts page (designer's TICK-0233); ns.ClassAlertSounds() gives the
-- ones your class has. The buff missing sound is keepUpSound above. Each
-- dispel type and the purge have a voice of their own (TICK-0244). A saved
-- choice keeps its key; only true (the alert's own sound) and a picker
-- turned on from off take the sound here.
--------------------------------------------------------------------------------

ns.CLASS_ALERT_SOUNDS = {
	{ setting = "soundInterrupt", sound = "voiceKick",    alert = "interrupt" },
	{ setting = "soundMagic",     sound = "voiceMagic",   alert = "dispel", dispel = "Magic" },
	{ setting = "soundCurse",     sound = "voiceCurse",   alert = "dispel", dispel = "Curse" },
	{ setting = "soundPoison",    sound = "voicePoison",  alert = "dispel", dispel = "Poison" },
	{ setting = "soundDisease",   sound = "voiceDisease", alert = "dispel", dispel = "Disease" },
	-- sound: below, from your class file.
	{ setting = "soundPurge",                             alert = "purge" },
}

-- The purge's sound follows what your purge takes: voiceEnrage for an
-- enrage-only purge (a Hunter's Tranquilizing Shot, TICK-0217), else
-- voicePurge. Read at each look, so every reader of a.sound (this file and
-- the Options rows) gets your class's.
for _, a in ipairs(ns.CLASS_ALERT_SOUNDS) do
	if a.alert == "purge" then
		setmetatable(a, { __index = function(_, k)
			if k ~= "sound" then return nil end
			local purge = ns.ClassValue("purge")
			if type(purge) == "table" and purge.enrage and not purge.stealable then
				return "voiceEnrage"
			end
			return "voicePurge"
		end })
	end
end

-- The weapon buff sound (TICK-0250), beside the list, not in it: the
-- weapon buff icon (Auras/) has no spell pick and shows out of a fight
-- only, so it gets no row from the Alerts page's loop over the list; its
-- row is the designer's (TICK-0251). It plays once as the icon starts to
-- show (Auras/ ns.SyncWeaponBuffSound). Read and set it as one of the
-- list: ns.GetClassAlertSound and ns.SetClassAlertSound with its setting.
ns.WEAPON_BUFF_SOUND = { setting = "soundWeaponBuff", sound = "voiceBuff", alert = "weaponBuff" }

local alertSound, dispelSetting = {}, {}
ns.DISPEL_SOUND = dispelSetting
for _, a in ipairs(ns.CLASS_ALERT_SOUNDS) do
	alertSound[a.setting] = a
	if a.dispel then dispelSetting[a.dispel] = a.setting end
end
alertSound[ns.WEAPON_BUFF_SOUND.setting] = ns.WEAPON_BUFF_SOUND

-- The pull spell's two sounds (TICK-0264, D-055), beside the list as the
-- weapon buff sound: their rows sit under Pull spell on the Alerts
-- page. Off at the start, as every class alert sound; two sounds told
-- apart when turned on: good news as the target comes in range, a
-- warning as it goes out (Sound/Sounds.lua's two defaults).
ns.PULL_SOUNDS = {
	{ setting = "soundPullIn",  sound = "voiceInRange",    alert = "pullIn" },
	{ setting = "soundPullOut", sound = "voiceOutOfRange", alert = "pullOut" },
}
for _, a in ipairs(ns.PULL_SOUNDS) do alertSound[a.setting] = a end

-- The entries of ns.CLASS_ALERT_SOUNDS your class file has an alert for
-- (its interrupt, each dispel type, its purge), in list order.
function ns.ClassAlertSounds()
	local out = {}
	local dispel = ns.ClassValue("dispel")
	for _, a in ipairs(ns.CLASS_ALERT_SOUNDS) do
		local has
		if a.dispel then
			has = type(dispel) == "table" and dispel[a.dispel] ~= nil
		else
			has = ns.ClassValue(a.alert) ~= nil
		end
		if has then out[#out + 1] = a end
	end
	return out
end

-- The saved value (a choice; a key or true read as ns.SoundChoice does), or
-- false for off.
function ns.GetClassAlertSound(setting)
	if not (HUDiniDB and alertSound[setting]) then return false end
	local saved = ns.ClassDB()[setting]
	if saved == nil then return false end
	return saved
end

-- A choice, a key (at the volume it has now), true (the alert's own
-- sound), or false, nil or "off". True if it changed. Off saves nothing; a
-- key not in the list changes nothing.
function ns.SetClassAlertSound(setting, value)
	if not (HUDiniDB and alertSound[setting]) then return false end
	if value == nil or value == "off" then value = false end
	if type(value) == "table" then
		value = ns.NewSoundChoice(value.key, value.volume)
	elseif type(value) == "string" then
		local now = ns.SoundChoice(ns.GetClassAlertSound(setting), alertSound[setting].sound)
		value = ns.NewSoundChoice(value, now and now.volume)
	elseif type(value) ~= "boolean" then
		return false
	end
	if value == nil then return false end
	if ns.SameSound(ns.GetClassAlertSound(setting), value) then return false end
	ns.ClassDB()[setting] = value or nil
	return true
end

local function AlertSoundOn(setting)
	return setting ~= nil and alertSound[setting] ~= nil
		and ns.SoundChoice(ns.GetClassAlertSound(setting), alertSound[setting].sound) ~= nil
end
ns.ClassAlertSoundOn = AlertSoundOn

-- What played (Sound/Sounds.lua), or nil.
local function PlayAlertSound(setting)
	if not AlertSoundOn(setting) then return nil end
	return ns.PlaySoundChoice(ns.GetClassAlertSound(setting), alertSound[setting].sound)
end
ns.PlayClassAlertSound = PlayAlertSound
