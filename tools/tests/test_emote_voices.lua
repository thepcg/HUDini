-- Mute emote voices (TICK-0284, D-063): one box, off at the start, mutes the
-- sound files of every player emote for every race. Extras/VoiceMutes.lua. The
-- skyborne elves' /oom files are also their "not enough mana" line, so the
-- two boxes share them: neither may unmute what the other still holds.

-- A world that records each mute, and fails on any game setting change.
local function World(saved)
	local w = H.world()
	w.muted, w.mutes, w.unmutes = {}, 0, 0
	w.env.MuteSoundFile = function(id) w.muted[id] = true; w.mutes = w.mutes + 1 end
	w.env.UnmuteSoundFile = function(id) w.muted[id] = nil; w.unmutes = w.unmutes + 1 end
	w.env.SetCVar = function(name) error("a game setting changed: " .. tostring(name)) end
	w.env.HUDiniDB = saved
	w:loadAddon()
	return w, w.ns, w.env.HUDiniDB
end

local function ManaFiles(ns)
	for _, line in ipairs(ns.ERROR_VOICE_LINES) do
		if line.key == "muteVoiceMana" then return line.files end
	end
end

-- Exactly the files of these lists are muted.
local function MutedAre(w, what, ...)
	local want, n, have = {}, 0, 0
	for _, files in ipairs({ ... }) do
		for _, id in ipairs(files) do
			if not want[id] then want[id] = true; n = n + 1 end
		end
	end
	for id in pairs(w.muted) do
		have = have + 1
		H.ok(want[id], what .. ": file " .. id .. " should speak")
	end
	H.eq(have, n, what .. ": how many files are muted")
end

local SHARED = { 7744556, 7744557, 7744558, 7744968, 7744969, 7744970 }

H.test("off at the start: no emote file is muted", function()
	local w, _, db = World()
	H.eq(db.muteEmoteVoices, false, "starts off")
	H.eq(w.mutes, 0, "nothing muted")
end)

H.test("the list: 1258 different file IDs, each race, each emote DK named", function()
	local _, ns = World()
	local seen, n, sum = {}, 0, 0
	for _, id in ipairs(ns.EMOTE_VOICE_FILES) do
		H.eq(type(id), "number", "an ID is a number")
		H.eq(seen[id], nil, "file " .. id .. " is listed once")
		seen[id] = true
		n = n + 1
		sum = sum + id
	end
	H.eq(n, 1258, "1226 files from the client's tables, and 32 roar files")
	-- The IDs added up, from the tables: one wrong ID changes it.
	H.eq(sum, 1972195633, "the sum of the IDs")
	-- One file each, by the names in the community file list.
	local some = {
		["human male /train"] = 540734,
		["orc female /silly"] = 541327,
		["dwarf male /flirt"] = 540025,
		["night elf female /charge"] = 541023,
		["undead male /charge"] = 542738,
		["tauren male /cheer"] = 543025,
		["gnome female /train"] = 540271,
		["troll male /silly"] = 543285,
		["skyborne elf female /roar"] = 8036579,
		["skyborne elf male /flirt"] = 7744482,
		["orc male /roar"] = 542504,
	}
	for name, id in pairs(some) do H.eq(seen[id], true, name .. ": file " .. id) end
end)

H.test("on mutes every file; off unmutes every file; a second Apply does nothing", function()
	local w, ns, db = World()
	db.muteEmoteVoices = true
	ns.HUDini:Apply()
	MutedAre(w, "on", ns.EMOTE_VOICE_FILES)
	local mutes = w.mutes
	ns.HUDini:Apply()
	H.eq(w.mutes, mutes, "no second round")
	db.muteEmoteVoices = false
	ns.HUDini:Apply()
	MutedAre(w, "off")
	H.eq(w.unmutes, #ns.EMOTE_VOICE_FILES, "one unmute for each file")
end)

H.test("saved on: muted at login", function()
	local w, ns = World({ schema = 4, muteEmoteVoices = true })
	MutedAre(w, "at PLAYER_LOGIN", ns.EMOTE_VOICE_FILES)
end)

H.test("the files two boxes share: six, all in the mana line", function()
	local _, ns = World()
	local emote, shared = {}, {}
	for _, id in ipairs(ns.EMOTE_VOICE_FILES) do emote[id] = true end
	for _, line in ipairs(ns.ERROR_VOICE_LINES) do
		for _, id in ipairs(line.files) do
			if emote[id] then
				H.eq(line.key, "muteVoiceMana", "file " .. id .. "'s line")
				shared[#shared + 1] = id
			end
		end
	end
	table.sort(shared)
	H.eq(table.concat(shared, " "), table.concat(SHARED, " "), "the shared files")
end)

H.test("both boxes on: either one off keeps the shared files muted, in both orders", function()
	for _, first in ipairs({ "muteEmoteVoices", "muteVoiceMana" }) do
		local second = first == "muteEmoteVoices" and "muteVoiceMana" or "muteEmoteVoices"
		for _, off in ipairs({ first, second }) do
			local what = first .. " on, " .. second .. " on, " .. off .. " off"
			local w, ns, db = World()
			local files = { muteEmoteVoices = ns.EMOTE_VOICE_FILES, muteVoiceMana = ManaFiles(ns) }
			db[first] = true
			ns.HUDini:Apply()
			db[second] = true
			ns.HUDini:Apply()
			MutedAre(w, what .. ": both on", files[first], files[second])
			local left = off == first and second or first
			db[off] = false
			ns.HUDini:Apply()
			MutedAre(w, what, files[left])
			for _, id in ipairs(SHARED) do H.eq(w.muted[id], true, what .. ": shared file " .. id) end
			db[left] = false
			ns.HUDini:Apply()
			MutedAre(w, what .. ", then the other off")
			-- And on again, after both let go.
			db[off] = true
			ns.HUDini:Apply()
			MutedAre(w, what .. ", then on again", files[off])
		end
	end
end)

H.test("a client without MuteSoundFile: on and off are no error, and the report says so", function()
	local w = H.world()
	-- false, not nil: nil falls through to the harness stubs.
	w.env.MuteSoundFile, w.env.UnmuteSoundFile = false, false
	w:loadAddon()
	w.env.HUDiniDB.muteEmoteVoices = true
	w.ns.HUDini:Apply()
	w:slash("/hud debug modules")
	local text = table.concat(w.printed, "\n")
	H.ok(text:find("Mute emote voices", 1, true), "the box is in the report")
	H.ok(text:find("no MuteSoundFile on this client", 1, true), "it says the call is missing")
	w.env.HUDiniDB.muteEmoteVoices = false
	w.ns.HUDini:Apply()
end)

H.test("/hud debug modules: how many emote files are muted", function()
	local w, ns, db = World()
	db.muteEmoteVoices = true
	ns.HUDini:Apply()
	w:slash("/hud debug modules")
	H.ok(table.concat(w.printed, "\n"):find("1258 of 1258 files muted", 1, true), "the count")
end)
