--[[--------------------------------------------------------------------------
	HUDini - Quiet error voice (TICK-0133, D-028; one box per line TICK-0247)
	The emote voices (TICK-0284, D-063) are a part of their own, below.

	Opt-in, each line off at the start. Seven voice lines, each with its own
	setting: your character no longer says it. The red error text stays, and
	so does every other sound.

	  muteVoiceCooldown  "still recharging": spell 12, ability 50, item 5
	  muteVoiceNotYet    "I can't do that yet": potion 47
	  muteVoiceRange     "too far away": 10, 46, 57, 67
	  muteVoiceMana      "not enough mana": 15
	  muteVoiceRage      "not enough rage": 63
	  muteVoiceEnergy    "not enough energy": 64
	  muteVoiceAttack    "can't attack that": 11 (an invalid attack target)

	The numbers are the game's vocal error numbers (VocalUISounds.
	VocalUIEnum). Until TICK-0247 one box (muteErrorVoice) muted the first
	three rows; Core/Settings.lua's migration step 1 turns its saved "on" into those
	three. "I can't do that yet" is the potion line: its error text is "You
	can't do that yet." and it is the one cooldown number with one take per
	voice. Not proven by ear: DK's play tells (TICK-0247 Notes).

	How the game plays them (wow-ui-source, forever 9dc84f0): the error frame
	takes UI_ERROR_MESSAGE, shows the red text, and asks GetGameMessageInfo
	for the error's voice; with one it calls C_Sound.PlayVocalErrorSound
	(Blizzard_UIErrorsFrame/Mainline/UIErrorsFrame.lua:146-156). The game
	then plays one sound file for your race and sex. The game's own switch,
	the Sound_EnableErrorSpeech setting (Error Speech, under Dialog; Blizzard_
	SettingsDefinitions_Shared/Audio.lua:596), silences every error line at
	once. So HUDini changes no game setting: it mutes only the files below,
	with MuteSoundFile, and unmutes them when you turn a line off. A mute is
	never saved, so nothing is left behind once the game closes.

	The files come from the Forever client's own tables, build 1.60.1.71037
	(wowf; wago.tools/db2, VocalUISounds and SoundKitEntry). The game plays a
	vocal error by its number, your race and your sex: a row of VocalUISounds
	gives a sound kit for each sex, and SoundKitEntry gives the kit's files.
	All their files, for every race the table has: the 8 first races and the
	skyborne elves (race 95 and 96 share one voice); goblins (race 9) have no
	voice rows. 392 files, each in one list only. Night elves also play 3
	undead male "too far away" files (the game's own data); those sit once,
	under undead male. The file names (community list) match each list: no
	file of one line is in another. A new race or a new client build can
	bring new files: read the two tables again for that build.
----------------------------------------------------------------------------]]

local ADDON, ns = ...

-- One list of file IDs per line, by race and sex.
local FILES = {
	cooldown = {
		540543, 540550, 540552, 540557, 540568, 540583, 540584, 540595, 540596, -- human female (race 1)
		540742, 540746, 540780, 540785, 540786, 540787, 540793, 540799, 540802, -- human male (race 1)
		541164, 541173, 541189, 541195, 541202, 541205, 541206, 541207, 541223, -- orc female (race 2)
		541242, 541255, 541262, 541270, 541297, 541299, 541300, -- orc male (race 2)
		539811, 539820, 539822, 539824, 539828, 539838, 539845, 539855, 539865, -- dwarf female (race 3)
		539914, 539917, 539923, 539927, 539936, 539942, 539945, 539946, 539948, -- dwarf male (race 3)
		540882, 540886, 540895, 540902, 540904, 540905, 540937, 540940, 540943, -- night elf female (race 4)
		540962, 540965, 540974, 540988, 540992, 540994, 541004, 541005, 541007, -- night elf male (race 4)
		542531, 542541, 542544, 542548, 542563, 542564, 542565, 542574, 542578, -- undead female (race 5)
		542621, 542622, 542626, 542630, 542634, 542638, 542642, 542661, 542670, -- undead male (race 5)
		542833, 542841, 542856, 542869, 542874, 542877, 542879, 542880, 542881, -- tauren female (race 6)
		542918, 542923, 542924, 542930, 542940, 542943, 542954, 542956, 542957, -- tauren male (race 6)
		540297, 540300, 540315, 540318, 540319, 540321, 540332, 540334, 540340, -- gnome female (race 7)
		540345, 540350, 540355, 540373, 540375, 540378, 540382, 540386, 540402, -- gnome male (race 7)
		543107, 543115, 543123, 543127, 543129, 543134, 543137, 543147, 543157, -- troll female (race 8)
		543164, 543166, 543171, 543180, 543181, 543182, 543187, 543199, 543218, -- troll male (race 8)
		7744946, 7744947, 7744962, 7744963, 7744964, 7744977, 7744978, 7744979, -- skyborne elf female (race 95 and 96)
		7744534, 7744535, 7744550, 7744551, 7744552, 7744565, 7744566, 7744567, -- skyborne elf male (race 95 and 96)
	},
	notYet = {
		540599, -- human female (race 1)
		540795, -- human male (race 1)
		541191, -- orc female (race 2)
		541295, -- orc male (race 2)
		539859, -- dwarf female (race 3)
		539922, -- dwarf male (race 3)
		540881, -- night elf female (race 4)
		541013, -- night elf male (race 4)
		542556, -- undead female (race 5)
		542658, -- undead male (race 5)
		542838, -- tauren female (race 6)
		542944, -- tauren male (race 6)
		540335, -- gnome female (race 7)
		540394, -- gnome male (race 7)
		543124, -- troll female (race 8)
		543197, -- troll male (race 8)
		7744973, -- skyborne elf female (race 95 and 96)
		7744561, -- skyborne elf male (race 95 and 96)
	},
	range = {
		540551, 540585, 540604, -- human female (race 1)
		540759, 540767, 540781, -- human male (race 1)
		541161, 541183, 541194, -- orc female (race 2)
		541256, 541279, 541289, -- orc male (race 2)
		539818, 539827, 539829, -- dwarf female (race 3)
		539893, 539904, 539915, -- dwarf male (race 3)
		540916, 540919, 540928, -- night elf female (race 4)
		540983, 540997, 541017, -- night elf male (race 4)
		542537, 542553, 542577, -- undead female (race 5)
		542644, 542653, 542655, -- undead male (race 5)
		542831, 542840, 542858, -- tauren female (race 6)
		542926, 542935, 542965, -- tauren male (race 6)
		540289, 540328, 540341, -- gnome female (race 7)
		540383, 540385, 540391, -- gnome male (race 7)
		543139, 543142, 543151, -- troll female (race 8)
		543188, 543222, 543223, -- troll male (race 8)
		7744971, 7744980, 7744981, -- skyborne elf female (race 95 and 96)
		7744559, 7744568, 7744569, -- skyborne elf male (race 95 and 96)
	},
	mana = {
		540561, 540576, 540588, -- human female (race 1)
		540776, 540801, 540803, -- human male (race 1)
		541193, 541197, 541212, -- orc female (race 2)
		541247, 541260, 541294, -- orc male (race 2)
		539819, 539833, 539842, -- dwarf female (race 3)
		539897, 539909, 539951, -- dwarf male (race 3)
		540915, 540917, 540935, -- night elf female (race 4)
		540968, 540970, 541019, -- night elf male (race 4)
		542539, 542558, 542579, -- undead female (race 5)
		542637, 542646, 542665, -- undead male (race 5)
		542830, 542848, 542886, -- tauren female (race 6)
		542905, 542916, 542948, -- tauren male (race 6)
		540283, 540310, 540311, -- gnome female (race 7)
		540366, 540369, 540371, -- gnome male (race 7)
		543111, 543113, 543140, -- troll female (race 8)
		543208, 543216, 543217, -- troll male (race 8)
		7744968, 7744969, 7744970, -- skyborne elf female (race 95 and 96)
		7744556, 7744557, 7744558, -- skyborne elf male (race 95 and 96)
	},
	rage = {
		540566, 540573, -- human female (race 1)
		540760, 540797, -- human male (race 1)
		541180, 541184, -- orc female (race 2)
		541244, 541291, -- orc male (race 2)
		539837, 539862, -- dwarf female (race 3)
		539889, 539892, -- dwarf male (race 3)
		540885, 540912, -- night elf female (race 4)
		540998, 541000, -- night elf male (race 4)
		542547, 542589, -- undead female (race 5)
		542611, 542654, -- undead male (race 5)
		542859, 542860, -- tauren female (race 6)
		542913, 542945, -- tauren male (race 6)
		540281, 540337, -- gnome female (race 7)
		540359, 540363, -- gnome male (race 7)
		543104, 543116, -- troll female (race 8)
		543195, 543220, -- troll male (race 8)
		7744958, 7744959, -- skyborne elf female (race 95 and 96)
		7744546, 7744547, -- skyborne elf male (race 95 and 96)
	},
	energy = {
		540555, 540602, -- human female (race 1)
		540789, 540794, -- human male (race 1)
		541166, 541186, -- orc female (race 2)
		541287, 541292, -- orc male (race 2)
		539813, 539825, -- dwarf female (race 3)
		539931, 539944, -- dwarf male (race 3)
		540921, 540923, -- night elf female (race 4)
		540959, 540976, -- night elf male (race 4)
		542566, 542583, -- undead female (race 5)
		542645, 542672, -- undead male (race 5)
		542845, 542846, -- tauren female (race 6)
		542908, 542920, -- tauren male (race 6)
		540301, 540336, -- gnome female (race 7)
		540388, 540390, -- gnome male (race 7)
		543128, 543148, -- troll female (race 8)
		543175, 543203, -- troll male (race 8)
		7744966, 7744967, -- skyborne elf female (race 95 and 96)
		7744554, 7744555, -- skyborne elf male (race 95 and 96)
	},
	attack = {
		540546, 540547, -- human female (race 1)
		540748, 540763, -- human male (race 1)
		541165, 541178, -- orc female (race 2)
		541301, 541304, -- orc male (race 2)
		539835, 539861, -- dwarf female (race 3)
		539895, 539941, -- dwarf male (race 3)
		540888, 540903, -- night elf female (race 4)
		540973, 540980, -- night elf male (race 4)
		542572, 542575, -- undead female (race 5)
		542614, 542662, -- undead male (race 5)
		542865, 542884, -- tauren female (race 6)
		542904, 542947, -- tauren male (race 6)
		540280, 540303, -- gnome female (race 7)
		540384, 540387, -- gnome male (race 7)
		543149, 543152, -- troll female (race 8)
		543173, 543184, -- troll male (race 8)
		7744944, 7744945, -- skyborne elf female (race 95 and 96)
		7744532, 7744533, -- skyborne elf male (race 95 and 96)
	},
}

-- The seven lines, in the order the options show them: the saved key, the
-- list, and the name in /hud debug modules. The rows TICK-0248 adds are
-- plain checkboxes on these keys: a change goes through HUDini:Apply, which
-- mutes or unmutes that one line at once.
-- locale: skip the label is a debug name (/hud debug modules)
local LINES = {
	{ key = "muteVoiceCooldown", files = FILES.cooldown, label = "still recharging" },
	{ key = "muteVoiceRange",    files = FILES.range,    label = "too far away" },
	{ key = "muteVoiceMana",     files = FILES.mana,     label = "not enough mana" },
	{ key = "muteVoiceRage",     files = FILES.rage,     label = "not enough rage" },
	{ key = "muteVoiceEnergy",   files = FILES.energy,   label = "not enough energy" },
	{ key = "muteVoiceAttack",   files = FILES.attack,   label = "can't attack that" },
	{ key = "muteVoiceNotYet",   files = FILES.notYet,   label = "I can't do that yet" },
}
-- locale: end
ns.ERROR_VOICE_FILES, ns.ERROR_VOICE_LINES = FILES, LINES -- for the test harness and Options/

-- Your race and sex as the game gives them, for the first line's report,
-- so a report shows whose voice files are in play.
-- locale: skip a debug report (/hud debug modules), in English
local function WhoYouAre()
	local unitRace, unitSex = _G.UnitRace, _G.UnitSex
	local race, raceID, sex
	if unitRace then
		local _, file, id = unitRace("player")
		race, raceID = ns.Plain(file), ns.Plain(id)
	end
	if unitSex then sex = ns.Plain(unitSex("player")) end
	return ("you: %s, race %s, sex %s (2 male, 3 female)"):format(
		tostring(race), tostring(raceID), tostring(sex))
end
-- locale: end

-- Two boxes can own one file: the skyborne elves' "not enough mana" line is
-- also their /oom emote. So each file counts the boxes that hold it, and it
-- speaks again only when the last of them lets go.
local holders = {}

-- Mute or unmute a box's files. Returns how many the box holds now, or nil
-- when the client has no MuteSoundFile.
local function SetMuted(files, on)
	local mute, unmute = MuteSoundFile, UnmuteSoundFile
	if not mute or not unmute then return nil end
	for _, id in ipairs(files) do
		local held = holders[id] or 0
		if on then
			holders[id] = held + 1
			if held == 0 then mute(id) end
		elseif held > 1 then
			holders[id] = held - 1
		else
			holders[id] = nil
			unmute(id)
		end
	end
	return on and #files or 0
end

-- One module per box (D-002): on while its key is on, so one box goes on or
-- off alone. more: a function whose text ends the box's debug line.
local function NewMute(name, label, key, files, more)
	local M = ns.NewModule(name, {
		label    = label,
		setting  = key,
		defaults = { [key] = false },
	})

	-- How many files the box holds: 0 when off, nil when the client has no
	-- MuteSoundFile. /hud debug modules prints it.
	local mutedCount = 0

	-- locale: skip a debug report (/hud debug modules), in English
	function M.Report()
		local muted
		if mutedCount then
			muted = ("%d of %d files muted"):format(mutedCount, #files)
		else
			muted = "no MuteSoundFile on this client"
		end
		if more then return muted .. "; " .. more() end
		return muted
	end
	-- locale: end

	function M:OnEnable() mutedCount = SetMuted(files, true) end
	function M:OnDisable() mutedCount = SetMuted(files, false) end
end

for i, line in ipairs(LINES) do
	NewMute("errorVoice." .. line.key,
		"Quiet error voice: " .. line.label, -- locale: skip a debug name (/hud debug modules)
		line.key, line.files, i == 1 and WhoYouAre or nil)
end

--[[--------------------------------------------------------------------------
	Mute emote voices (TICK-0284, D-063)

	Opt-in, off at the start. With it on (muteEmoteVoices), no player's emote
	makes a sound: every race, both sexes, yours and other players'. The
	emote's chat text and animation stay. NPC speech, combat grunts and the
	clap sound itself are not in the list, with one exception: the skyborne
	elves' 6 /roar files are also a battle yell of theirs (CreatureSoundData:
	aggro, charge and Battle Shout), so that yell goes silent too.

	The files come from the Forever client's own tables, build 1.60.1.71542
	(wowf; wago.tools/db2): EmotesTextSound gives a sound kit for each emote,
	race and sex, and SoundKitEntry gives the kit's files. 1226 files: the
	spoken emotes (/train, /silly, /flirt, /charge, /hello, /incoming and
	more) and the sounds (/laugh, /cry, /chicken, /whistle and more). /roar
	has a row for the skyborne elves only. The client also has 32 roar files
	for the 8 first races that no row plays; they are in the list too, in
	case the game plays them another way. A new race or a new client build
	can bring new files: read the two tables again for that build.

	HUDini changes no game setting here either: the game's own switch is
	Emote Sounds, Sound_EnableEmoteSounds (Blizzard_SettingsDefinitions_
	Shared/Audio.lua:580). It sits in this file so a /reload deploys it (no
	new .toc file) and because the two parts share files (holders above).
----------------------------------------------------------------------------]]

local EMOTES = {
	-- human female (race 1)
	540524, 540531, 540533, 540535, 540536, 540538, 540540, 540605, 540606, 540607, 540608, 540609,
	540610, 540611, 540612, 540613, 540614, 540616, 540617, 540618, 540619, 540620, 540621, 540622,
	540623, 540624, 540625, 540626, 540627, 540628, 540629, 540630, 540631, 540632, 540633, 540634,
	540635, 540636, 540637, 540639, 540640, 540641, 540642, 540643, 540644, 540645, 540646, 540647,
	540648, 540649, 540650, 540651, 540652, 540653, 540654, 540655, 540656, 540657, 540658, 540659,
	540660, 540661,
	-- human male (race 1)
	540662, 540663, 540664, 540665, 540666, 540667, 540668, 540669, 540670, 540671, 540672, 540673,
	540674, 540675, 540676, 540677, 540678, 540679, 540680, 540681, 540682, 540683, 540684, 540685,
	540686, 540687, 540688, 540689, 540690, 540691, 540692, 540693, 540694, 540695, 540696, 540698,
	540699, 540700, 540701, 540702, 540703, 540704, 540705, 540706, 540707, 540708, 540709, 540710,
	540711, 540712, 540713, 540714, 540715, 540716, 540717, 540718, 540719, 540720, 540721, 540729,
	540734, 540736, 540738, 540739, 540740, 540741,
	-- orc female (race 2)
	541145, 541146, 541149, 541151, 541153, 541157, 541159, 541315, 541316, 541317, 541318, 541319,
	541320, 541321, 541322, 541323, 541324, 541325, 541326, 541327, 541328, 541329, 541330, 541331,
	541332, 541333, 541334, 541335, 541336, 541337, 541338, 541339, 541340, 541341, 541342, 541343,
	541344, 541345, 541346, 541348, 541349, 541350, 541351, 541352, 541353, 541354, 541355, 541356,
	541357, 541358, 541359, 541360, 541361, 541362, 541363, 541364, 541365, 541366, 541367, 541368,
	541369, 541370, 541371, 541372, 541373, 541374, 541375,
	-- orc male (race 2)
	541228, 541229, 541230, 541232, 541236, 541239, 541240, 541376, 541377, 541378, 541379, 541380,
	541381, 541382, 541383, 541384, 541385, 541386, 541387, 541388, 541389, 541390, 541391, 541392,
	541393, 541394, 541395, 541396, 541397, 541399, 541400, 541401, 541402, 541403, 541404, 541405,
	541406, 541407, 541408, 541409, 541410, 541411, 541412, 541413, 541414, 541415, 541416, 541417,
	541418, 541419, 541420, 541421, 541422, 541423, 541424, 541425, 541426, 541427, 541428, 541429,
	541430, 541431, 541432, 541433, 541434, 541435, 541436,
	-- dwarf female (race 3)
	539792, 539794, 539795, 539798, 539801, 539802, 539805, 539963, 539964, 539965, 539966, 539967,
	539968, 539969, 539970, 539971, 539972, 539973, 539974, 539975, 539976, 539977, 539978, 539979,
	539980, 539981, 539982, 539983, 539984, 539985, 539986, 539987, 539988, 539989, 539990, 539991,
	539993, 539994, 539995, 539996, 539997, 539998, 539999, 540000, 540001, 540002, 540003, 540004,
	540005, 540006, 540007, 540008, 540009, 540010, 540011, 540012, 540013, 540014, 540015, 540016,
	540017, 540018, 540019, 540020, 540021,
	-- dwarf male (race 3)
	539873, 539875, 539879, 539881, 539883, 539884, 539886, 540022, 540023, 540024, 540025, 540026,
	540027, 540028, 540029, 540030, 540031, 540032, 540033, 540034, 540035, 540036, 540037, 540038,
	540039, 540040, 540041, 540042, 540043, 540044, 540045, 540046, 540047, 540048, 540049, 540050,
	540051, 540052, 540053, 540054, 540055, 540056, 540057, 540058, 540059, 540060, 540061, 540062,
	540063, 540064, 540065, 540066, 540067, 540068, 540069, 540070, 540071, 540072, 540073, 540074,
	540075, 540076, 540077, 540078, 540079, 540080, 540081, 540082, 540084, 540085, 540086, 540088,
	540089, 540090, 540091,
	-- night elf female (race 4)
	540865, 540867, 540870, 540871, 540872, 540873, 540877, 541023, 541024, 541025, 541026, 541027,
	541028, 541029, 541030, 541031, 541032, 541033, 541034, 541035, 541036, 541037, 541038, 541039,
	541040, 541041, 541042, 541043, 541044, 541045, 541046, 541047, 541048, 541049, 541050, 541051,
	541052, 541053, 541054, 541055, 541056, 541057, 541058, 541059, 541060, 541061, 541062, 541063,
	541064, 541065, 541066, 541067, 541068, 541069, 541070, 541071, 541073, 541074, 541075, 541076,
	541077, 541078, 541079,
	-- night elf male (race 4)
	540944, 540945, 540947, 540948, 540952, 540956, 540957, 541080, 541081, 541082, 541083, 541084,
	541085, 541086, 541087, 541088, 541089, 541090, 541091, 541092, 541093, 541094, 541095, 541096,
	541097, 541098, 541099, 541100, 541101, 541102, 541103, 541104, 541105, 541106, 541107, 541108,
	541109, 541110, 541111, 541112, 541113, 541114, 541115, 541116, 541117, 541118, 541119, 541120,
	541121, 541122, 541123, 541124, 541125, 541126, 541127, 541128, 541129, 541130, 541131, 541133,
	541134, 541135, 541136, 541137, 541138,
	-- undead female (race 5)
	542517, 542518, 542519, 542524, 542526, 542527, 542529, 542675, 542676, 542677, 542678, 542679,
	542681, 542682, 542683, 542684, 542685, 542686, 542687, 542688, 542689, 542690, 542691, 542692,
	542693, 542694, 542695, 542696, 542697, 542698, 542699, 542700, 542701, 542702, 542703, 542704,
	542705, 542706, 542707, 542708, 542709, 542710, 542711, 542712, 542713, 542714, 542715, 542716,
	542717, 542718, 542719, 542720, 542721, 542722, 542723, 542724, 542725, 542726, 542727, 542728,
	542729, 542730, 542731, 542732, 542733, 542734,
	-- undead male (race 5)
	542595, 542600, 542601, 542604, 542606, 542609, 542610, 542735, 542736, 542737, 542738, 542739,
	542741, 542742, 542743, 542744, 542745, 542746, 542747, 542748, 542749, 542750, 542751, 542752,
	542753, 542754, 542755, 542756, 542757, 542758, 542759, 542760, 542761, 542762, 542763, 542764,
	542765, 542766, 542767, 542768, 542769, 542770, 542771, 542772, 542773, 542774, 542775, 542776,
	542777, 542778, 542779, 542780, 542781, 542782, 542783, 542784, 542785, 542786, 542787, 542788,
	542789,
	-- tauren female (race 6)
	542803, 542805, 542806, 542811, 542813, 542815, 542818, 542820, 542968, 542969, 542970, 542971,
	542972, 542973, 542974, 542975, 542976, 542977, 542978, 542979, 542980, 542981, 542982, 542983,
	542984, 542985, 542986, 542987, 542988, 542989, 542990, 542991, 542992, 542993, 542994, 542995,
	542996, 542997, 542998, 542999, 543000, 543001, 543002, 543003, 543004, 543005, 543006, 543007,
	543008, 543009, 543010, 543011, 543012, 543013, 543014, 543015, 543017, 543018, 543019, 543020,
	543021, 543022,
	-- tauren male (race 6)
	542887, 542890, 542893, 542894, 542896, 542898, 542900, 542903, 543023, 543024, 543025, 543026,
	543027, 543028, 543029, 543030, 543031, 543032, 543033, 543034, 543035, 543036, 543037, 543038,
	543039, 543040, 543041, 543042, 543043, 543044, 543045, 543046, 543047, 543048, 543049, 543050,
	543051, 543052, 543053, 543054, 543055, 543056, 543057, 543058, 543059, 543060, 543061, 543063,
	543064, 543065, 543066, 543067, 543068, 543069, 543070, 543071, 543072, 543073, 543074, 543075,
	543076, 543077, 543078, 543079, 543080, 543081, 543082,
	-- gnome female (race 7)
	540265, 540266, 540268, 540269, 540271, 540272, 540273, 540406, 540407, 540408, 540409, 540410,
	540411, 540412, 540413, 540414, 540415, 540416, 540417, 540418, 540419, 540420, 540421, 540422,
	540423, 540424, 540425, 540426, 540427, 540428, 540429, 540430, 540431, 540432, 540433, 540434,
	540435, 540436, 540437, 540438, 540439, 540440, 540441, 540442, 540443, 540444, 540445, 540446,
	540447, 540448, 540449, 540450, 540451, 540452, 540453, 540454, 540455, 540458, 540459, 540460,
	540461,
	-- gnome male (race 7)
	540264, 540267, 540270, 540274, 540275, 540276, 540277, 540462, 540463, 540464, 540465, 540466,
	540467, 540468, 540469, 540470, 540471, 540472, 540473, 540474, 540475, 540476, 540477, 540478,
	540479, 540480, 540481, 540482, 540483, 540484, 540485, 540486, 540487, 540488, 540489, 540490,
	540491, 540492, 540493, 540494, 540495, 540496, 540498, 540499, 540500, 540501, 540502, 540503,
	540504, 540505, 540506, 540507, 540508, 540509, 540510, 540511, 540512, 540513, 540514, 540515,
	540516, 540517, 540518, 540519,
	-- troll female (race 8)
	543084, 543085, 543086, 543089, 543091, 543092, 543095, 543225, 543227, 543228, 543229, 543230,
	543231, 543232, 543233, 543234, 543235, 543236, 543237, 543238, 543239, 543240, 543241, 543242,
	543243, 543244, 543245, 543246, 543247, 543248, 543249, 543250, 543251, 543252, 543253, 543254,
	543255, 543256, 543257, 543258, 543259, 543260, 543261, 543262, 543263, 543264, 543265, 543266,
	543267, 543268, 543269, 543270, 543271, 543272, 543273, 543274, 543275, 543276, 543277, 543278,
	543279, 543280, 543281,
	-- troll male (race 8)
	543083, 543087, 543088, 543090, 543093, 543094, 543096, 543282, 543283, 543284, 543285, 543286,
	543287, 543288, 543289, 543290, 543291, 543292, 543293, 543294, 543295, 543296, 543297, 543298,
	543299, 543300, 543301, 543302, 543303, 543304, 543305, 543306, 543307, 543308, 543309, 543310,
	543312, 543313, 543314, 543315, 543316, 543317, 543318, 543319, 543320, 543321, 543322, 543323,
	543324, 543325, 543326, 543327, 543328, 543329, 543330, 543331, 543332, 543333, 543334, 543335,
	543336, 543337, 543338, 543339, 543340, 543341,
	-- skyborne elf female (race 95 and 96)
	7744881, 7744882, 7744883, 7744884, 7744885, 7744886, 7744887, 7744888, 7744889, 7744890, 7744891, 7744892,
	7744893, 7744894, 7744895, 7744896, 7744897, 7744898, 7744899, 7744900, 7744901, 7744902, 7744903, 7744904,
	7744905, 7744906, 7744907, 7744908, 7744909, 7744910, 7744911, 7744912, 7744913, 7744914, 7744915, 7744916,
	7744917, 7744918, 7744919, 7744920, 7744921, 7744922, 7744923, 7744924, 7744926, 7744968, 7744969, 7744970,
	7961127, 7997809, 7997812, 7997827, 7997830, 7997839, 7997842, 7997851, 7997854, 7997857, 7997860, 7997869,
	7997872, 7997881, 7997884, 7997893, 7997896, 8036391, 8036393, 8036395, 8036411, 8036413, 8036415, 8036417,
	8036419, 8036471, 8036473, 8036475, 8036477, 8036479, 8036481, 8036503, 8036505, 8036507, 8036509, 8036525,
	8036527, 8036579, 8036581, 8036583,
	-- skyborne elf male (race 95 and 96)
	7744473, 7744475, 7744476, 7744477, 7744478, 7744479, 7744480, 7744481, 7744482, 7744483, 7744484, 7744485,
	7744486, 7744487, 7744488, 7744489, 7744490, 7744491, 7744492, 7744493, 7744494, 7744495, 7744496, 7744497,
	7744498, 7744499, 7744500, 7744501, 7744502, 7744503, 7744504, 7744505, 7744506, 7744507, 7744508, 7744509,
	7744510, 7744511, 7744512, 7744513, 7744514, 7744515, 7744556, 7744557, 7744558, 7930417, 7930420, 7930423,
	7930426, 7997815, 7997818, 7997821, 7997824, 7997833, 7997836, 7997845, 7997848, 7997863, 7997866, 7997875,
	7997878, 7997887, 7997890, 7997899, 7997902, 8062196, 8062198, 8062200, 8062202, 8062205, 8062207, 8062211,
	8062213, 8062215, 8062218, 8062220, 8062222, 8062271, 8062273, 8062275, 8062277, 8062279, 8062282, 8062305,
	8062308, 8062342, 8062344,
	-- dwarf male, and gnome female
	540083,
	-- shared by many races (whistles, kisses, a violin and the like)
	539141, 539150, 539155, 539157, 539158, 539159, 2445845, 2445847, 2445848, 2445849,
	-- the /roar files of the 8 first races (no table row plays them)
	539992, 540087, 540457, 540497, 540615, 540697, 541072, 541132, 541347, 541398, 542499, 542500,
	542501, 542502, 542503, 542504, 542505, 542506, 542507, 542508, 542509, 542510, 542511, 542512,
	542513, 542514, 542680, 542740, 543016, 543062, 543226, 543311,
}
ns.EMOTE_VOICE_FILES = EMOTES -- for the test harness

NewMute("emoteVoices", "Mute emote voices", "muteEmoteVoices", EMOTES) -- locale: skip a debug name (/hud debug modules)

--[[--------------------------------------------------------------------------
	Chat date and time stamps (TICK-0154, D-038; shapes TICK-0155, D-039)

	Opt-in, off at the start. With it on, each new line in the game's chat
	windows starts with the realm date and time, in one of three shapes
	(setting chatStampShape), all 24-hour, two digits each:
	  long (the default)  "26-11-14@09:25:04 | "
	  short               "[09:25] "
	  dated               "11/14/26 [09:25] "   (month/day/year)
	It sits in this file so a /reload deploys it (no new .toc file); it is a
	module of its own.

	How (wow-ui-source, forever 1.60.1.70938): a chat window's AddMessage
	puts the line in its history (ChatFrameMixin:AddMessage, Shared/
	ChatFrame.lua:35). HUDini hooks AddMessage after the fact
	(hooksecurefunc: the game's code runs on untainted) and then rewrites
	that newest line through TransformMessages, which the game gives addons
	for this: it is a secure elevation barrier (ScrollingMessageFrame.lua:
	797-824). HUDini never sets a game global or a game setting.
	- A secret line is left as it is: HUDini never joins or compares it.
	- The game's own Chat Timestamps (Settings "showTimestamps") put their
	  stamp first on player chat; HUDini takes that stamp off the line it
	  stamps, so a line shows one stamp. A secret line keeps the game's.
	- Realm time: GetServerTime() is UTC, with seconds; the calendar
	  (C_DateAndTime.GetCurrentCalendarTime) gives the realm's date, hour and
	  minute. Their difference, to the nearest 15 minutes, is the realm's
	  time zone. No calendar from the game: no stamp, never the PC clock.
	- Not the combat log window (COMBATLOG): it has its own timestamp
	  option, and its lines come fast.
	- The feed is no chat window, so it gets no stamp.
	- A line the game copies into a whisper window or a popped-out tab keeps
	  its own stamp, or its lack of one; a line that has HUDini's stamp at
	  the start, in any of the three shapes, never gets a second.
	- Lines from before the setting went on keep no stamp; lines stamped
	  stay stamped when it goes off. A hook cannot be taken out, so off
	  makes it do nothing.
----------------------------------------------------------------------------]]

local CS = ns.NewModule("chatStamps", {
	label    = "Chat date and time stamps", -- locale: skip a debug name (/hud debug modules)
	setting  = "chatStamps",
	defaults = { chatStamps = false, chatStampShape = "long" },
})

local floor = math.floor

-- Days since 1970-01-01 for a date, and back (H. Hinnant's civil
-- algorithms): plain sums, so no PC time zone gets in.
local function DaysFromCivil(y, m, d)
	if m <= 2 then y = y - 1 end
	local era = floor(y / 400)
	local yoe = y - era * 400
	local doy = floor((153 * ((m + 9) % 12) + 2) / 5) + d - 1
	local doe = yoe * 365 + floor(yoe / 4) - floor(yoe / 100) + doy
	return era * 146097 + doe - 719468
end

local function CivilFromDays(z)
	z = z + 719468
	local era = floor(z / 146097)
	local doe = z - era * 146097
	local yoe = floor((doe - floor(doe / 1460) + floor(doe / 36524) - floor(doe / 146096)) / 365)
	local doy = doe - (365 * yoe + floor(yoe / 4) - floor(yoe / 100))
	local mp = floor((5 * doy + 2) / 153)
	local d = doy - floor((153 * mp + 2) / 5) + 1
	local m = mp < 10 and mp + 3 or mp - 9
	local y = yoe + era * 400
	if m <= 2 then y = y + 1 end
	return y, m, d
end

-- The realm's time zone: realm time minus UTC, in seconds. Read again each
-- minute, so a change of summer time follows.
local zone, zoneAt

local function ReadZone(now)
	local C = _G.C_DateAndTime
	local ok, t = pcall(function() return C.GetCurrentCalendarTime() end)
	if not ok or type(t) ~= "table" or ns.IsSecret(t) then return nil end
	local y, m, d = ns.Plain(t.year), ns.Plain(t.month), ns.Plain(t.monthDay)
	local h, mi = ns.Plain(t.hour), ns.Plain(t.minute)
	local parts = { y, m, d, h, mi }
	for i = 1, 5 do
		if type(parts[i]) ~= "number" then return nil end
	end
	-- A calendar that is not ready yet (at login: month 0, day 0) gives no
	-- zone, not a wrong date for a minute.
	if m < 1 or m > 12 or d < 1 or d > 31 or h < 0 or h > 23 or mi < 0 or mi > 59 then return nil end
	local realm = DaysFromCivil(y, m, d) * 86400 + h * 3600 + mi * 60
	local z = floor((realm - now + 450) / 900) * 900
	if z < -14 * 3600 or z > 14 * 3600 then return nil end -- no time zone is that far
	return z
end

-- Realm time now, in seconds since 1970 as if the realm were UTC; nil when
-- the game does not say.
local function RealmNow()
	local get = _G.GetServerTime
	local now = get and ns.Plain(get())
	if type(now) ~= "number" then return nil end
	if not zone or now - zoneAt >= 60 or now < zoneAt then
		local z = ReadZone(now)
		if z then zone, zoneAt = z, now end
	end
	return zone and now + zone
end

-- The three shapes (D-039): how to write one for a date and time, and a
-- Lua pattern for a line that starts with one. In game text "|" starts a
-- code; "||" shows one "|", so the long shape is stored with "||".
local SHAPES = {
	long = {
		make = function(y, m, d, h, mi, s) return ("%02d-%02d-%02d@%02d:%02d:%02d || "):format(y, m, d, h, mi, s) end,
		find = "^%d%d%-%d%d%-%d%d@%d%d:%d%d:%d%d || ",
	},
	short = {
		make = function(_, _, _, h, mi) return ("[%02d:%02d] "):format(h, mi) end,
		find = "^%[%d%d:%d%d%] ",
	},
	dated = {
		make = function(y, m, d, h, mi) return ("%02d/%02d/%02d [%02d:%02d] "):format(m, d, y, h, mi) end,
		find = "^%d%d/%d%d/%d%d %[%d%d:%d%d%] ",
	},
}

-- The stamp for t (seconds as RealmNow gives them) in a shape; an unknown
-- shape is the long one.
local function Stamp(t, shape)
	local y, m, d = CivilFromDays(floor(t / 86400))
	local s = t % 86400
	return (SHAPES[shape] or SHAPES.long).make(y % 100, m, d, floor(s / 3600), floor(s % 3600 / 60), s % 60)
end

-- True when the line starts with a HUDini stamp, in any shape: whatever
-- the shape was when it was stamped, it gets no second.
local function HasOurStamp(text)
	for _, shape in pairs(SHAPES) do
		if text:find(shape.find) then return true end
	end
	return false
end
CS.Stamp, CS.RealmNow = Stamp, RealmNow -- for the test harness

-- A Lua pattern for the start of a line that the game's own timestamp
-- format makes, or nil (that option off, or a code HUDini does not know).
local CODES = {
	H = "%d%d?", I = "%d%d?", M = "%d%d", S = "%d%d", p = "[%a%.]+",
	y = "%d%d", Y = "%d%d%d%d", m = "%d%d?", d = "%d%d?",
}
local patternFor, pattern

local function Pattern(fmt)
	local out, i = { "^" }, 1
	while i <= #fmt do
		local c = fmt:sub(i, i)
		if c == "%" then
			local p = CODES[fmt:sub(i + 1, i + 1)]
			if not p then return nil end
			out[#out + 1] = p
			i = i + 2
		else
			out[#out + 1] = c:find("%W") and "%" .. c or c
			i = i + 1
		end
	end
	return table.concat(out)
end

local function GameStampPattern()
	local U = _G.ChatFrameUtil
	local ok, fmt = pcall(function() return U.GetTimestampFormat() end)
	fmt = ok and ns.Plain(fmt)
	if type(fmt) ~= "string" or fmt == "" then return nil end
	if fmt ~= patternFor then patternFor, pattern = fmt, Pattern(fmt) end
	return pattern
end
CS.GameStampPattern = GameStampPattern -- for the test harness

-- Windows the game is filling with copies of old lines. When it opens a
-- whisper window or pops a chat tab out, it clears the window and then
-- calls AddMessage for each old line it copies (FloatingChatFrame.lua:
-- 919-936, ChatFrameUtil.lua:740-795). A copy is not a new line: it keeps
-- its stamp, or its lack of one. The flag ends when that game function
-- returns, or at the next screen frame at the latest.
local copying = {}

local function OnClear(frame)
	copying[frame] = true
	local T = _G.C_Timer
	if T and T.After then T.After(0, function() copying[frame] = nil end) end
end

local function CopiesDone()
	for frame in pairs(copying) do copying[frame] = nil end
end

-- After a chat window's AddMessage: stamp the line it just added.
local function OnAddMessage(frame, message)
	if not CS.enabled or ns.IsSecret(message) or type(message) ~= "string" then return end
	if frame == _G.COMBATLOG or copying[frame] then return end
	-- A line with HUDini's stamp is not stamped again. The game's own stamp
	-- comes first: the game's options have no brackets, but a stamp format
	-- set by hand (/console showTimestamps, another addon) can look like the
	-- short shape. A line that starts with the game's stamp is a new line,
	-- whose game stamp the transform takes off, so it still shows one stamp.
	local game = GameStampPattern()
	if not (game and message:find(game)) and HasOurStamp(message) then return end
	-- The newest line's place in the history, so an older line with the same
	-- text is left alone. A client that hides it: no stamp.
	local ok, newest = pcall(function() return frame.historyBuffer:CalculateElementIndex(1) end)
	if not ok or type(newest) ~= "number" then return end
	local now = RealmNow()
	if not now then return end
	local stamp = Stamp(now, HUDiniDB.chatStampShape)
	local seen, done = 0, false
	frame:TransformMessages(function(text)
		seen = seen + 1
		if done or seen ~= newest then return false end
		if ns.IsSecret(text) or text ~= message then return false end
		done = true
		return true
	end, function(text, ...)
		if game then text = text:gsub(game, "", 1) end
		return stamp .. text, ...
	end)
end

local hooked = {}

local function Hook(frame)
	if type(frame) ~= "table" or hooked[frame] then return end
	if type(frame.AddMessage) ~= "function" or type(frame.TransformMessages) ~= "function" then return end
	hooked[frame] = true
	hooksecurefunc(frame, "AddMessage", OnAddMessage)
	if type(frame.Clear) == "function" then hooksecurefunc(frame, "Clear", OnClear) end -- locale: skip a method name
end

-- Every chat window the game has made: the docked and floating ones, and
-- the whisper windows it opens later (CHAT_FRAMES lists them all by name).
local function HookAll()
	local names = _G.CHAT_FRAMES
	if type(names) == "table" then
		for _, name in pairs(names) do Hook(_G[name]) end
	end
	for i = 1, tonumber(_G.NUM_CHAT_WINDOWS) or 10 do Hook(_G["ChatFrame" .. i]) end
end

local watching = false

function CS:OnEnable()
	HookAll()
	if not watching and type(_G.FCF_OpenTemporaryWindow) == "function" then
		watching = true
		hooksecurefunc("FCF_OpenTemporaryWindow", function()
			CopiesDone()
			if CS.enabled then HookAll() end
		end)
		local U = _G.ChatFrameUtil
		if type(U) == "table" and type(U.PopOutChat) == "function" then
			hooksecurefunc(U, "PopOutChat", CopiesDone)
		end
	end
end
