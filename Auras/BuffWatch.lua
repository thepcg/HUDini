--[[--------------------------------------------------------------------------
	HUDini - Buff watch
----------------------------------------------------------------------------]]

local ADDON, ns = ...

local HUDini = ns.HUDini
local Plain = ns.Plain
local Auras = ns.Auras
local AurasHidden, CROP_HI, CROP_LO, FindAura = ns.AurasHidden, Auras.CROP_HI, Auras.CROP_LO, Auras.FindAura
local FormSoundQuiet, KEEP_UP, NOT_IN_FIGHT, Recall = ns.FormSoundQuiet, ns.KEEP_UP_KEY, ns.NOT_IN_FIGHT_KEY, Auras.Recall
local SHIELD, Try, UNDER_COLOR, WatchOrder = ns.SHIELD_KEY, Auras.Try, Auras.UNDER_COLOR, Auras.WatchOrder
local seen = Auras.seen

--------------------------------------------------------------------------------
-- The game's own watch on each buff to keep up (TICK-0168, second pass)
--
-- The red icon by your health bar and the buff-missing sound, in a fight,
-- with no setup by the player. HUDini reads no aura in a fight for this:
-- the game does the work.
--
-- Icon: each buff gets an aura container of its own, filtered to the buff's
-- read spell IDs, with room for one aura. The game sizes a container in its
-- own code, in a fight too: one aura element wide while the buff is on you,
-- 1 (or 0) when it is off (OnLayoutComplete and ApplyFlowLayout,
-- Blizzard_CustomAuraContainer.lua and AnchorUtil.lua, wow-ui-source forever
-- 9dc84f0). The container is invisible. A clip frame hangs off the
-- container's right edge, and the red icon (a copy of Alerts/'s) sits in
-- the clip at the icon's spot left of the bar. Buff off: the clip covers the
-- spot and the icon shows. Buff on: the clip moves a whole element to the
-- right, off the spot, and the icon is cut away. No Lua runs for it.
--
-- Sound: the game plays a sound file when an aura with a given spell ID
-- leaves you (C_UnitAuras.AddAuraSound, UnitAuraSoundTrigger.Removed;
-- UnitAuraDocumentation.lua). The call has restrictions: the game refuses it
-- in a fight, from the fight's first event on (TICK-0168, third pass: asked
-- at the fight's start, the sound never played). So HUDini asks out of a
-- fight, while your auras read, for each watched buff, and keeps it through
-- the fight. A buff under 30 minutes is missed only in a fight (D-033), so
-- HUDini takes the sound back SOUND_LEAD seconds before the buff's end (a
-- timer), and asks for none for a buff that ends sooner: a buff that runs
-- out out of a fight makes no sound. Not for a watch of two or more buff
-- names: one of them ending does not mean all are off (seals and forms
-- change by design). Each spell ID is asked for once, so a shared ID sounds
-- once. At a fight's start and end HUDini makes no sound calls at all.
-- The game's sound cannot carry the buff missing repeat either (TICK-0253):
-- it plays once when the aura goes (the triggers are Added,
-- ApplicationsIncreased and Removed), it stops after five seconds, and
-- the game refuses a new one in a fight, so none can be armed again then.
--
-- No Lua learns of the watch's change (TICK-0253): the game sets the
-- container's size as a secret (OnLayoutComplete, secretwrap), forbids
-- addon layout scripts on it (AddAuraGroup: UntrustedLayoutScriptExecution,
-- so no OnSizeChanged on the container or on a frame anchored to it), and
-- closes its aura frames while your auras are secret (AccessRestrictionFlags,
-- Blizzard_AuraContainerShared.lua). So the icon and the game's one sound
-- come with no HUDini code, and the buff missing repeat (Alerts/) cannot
-- start from a watch.
--
-- The Cooldown Manager path above stays: where the player tracks the buff
-- there, HUDini's own state knows too, so the HUD icon glows (D-035), the
-- keep-up icon is not doubled and /hud why can tell. It is also all there
-- is on a client with no containers or no aura sounds.
--
-- A watch needs a read ID for at least one of its buff names (one sight of
-- the buff out of a fight, as Covers): that proves the buff's ID. Its other
-- names add the client's ID for the name, the rank you know now (TICK-0205).
-- Watches are made, placed and given their IDs out of a fight only. Each has
-- a spot of its own left of the bar, in Alerts/'s order: the keep-up
-- list first, then your own buffs (the grid, then by name). In a fight
-- Alerts/ hides its own icon for a watched buff (one icon for a buff, on
-- one spot) and puts its other icons left of the watches' spots
-- (ns.BuffWatched, ns.BuffWatchSpots). A watch whose buff is on leaves its
-- spot empty: the spots cannot move in a fight.
--------------------------------------------------------------------------------

local WATCH_MAX    = 8       -- buffs watched at once
local WATCH_GROUP  = "watch" -- locale: skip a group key
local WATCH_GAP    = 3       -- pixels from the bar (Alerts/ SlotLeft)
local WATCH_MARGIN = 8       -- pixels: room for the game's size to be off by a little
local WATCH_DIM    = 0.65    -- the keep-up icon's dim (Alerts/BuffIcons.lua KeepUpIcon)

local watches = {} -- in order; false once this client proved to have no container
local watchFight = false -- a fight is on: the icons may show
local watchMax = WATCH_MAX -- lower once a container could not be made: no new try
-- A learned buff with no watch of its own because another's watch covers
-- it: its key -> the owner's key (TICK-0222). Set with the watches.
local coveredBy = {}
local soundsBroken = false -- the game took a sound and gave no ID back: never again
-- Each time the game gave no ID back. The return may be nil (the game's
-- documentation says so), maybe as a "no": the first waits for the next
-- fight's end, as a refusal does; the second stops the game sounds.
local soundNoIDs = 0
Auras.soundsHeld = false -- a fight is on, from its first event: no sound calls
local SOUND_LEAD = 5 -- seconds before a buff's end its sound is taken back

-- The game's sound registrations: soundReg[soundID] = { id = spellID, file
-- = the file it plays }. For each watched buff (a source name, or KEEP_UP):
-- soundFor, the game will sound when it ends; soundOn, it was on (or not
-- known off) at the fight's start, or cast since. soundNo[spellID]: the file
-- the game refused for it, not asked again until the next fight's end.
local soundReg, soundFor, soundOn, soundNo = {}, {}, {}, {}
local soundLast = "none yet" -- locale: skip a debug report
local soundTimer, soundTimerAt = nil, nil
local SyncSounds

-- The red icon, as Alerts/'s: a red square, the spell's picture 1 pixel
-- inside it.
local function WatchArt(clip)
	local art = CreateFrame("Frame", nil, clip, "DisableUntrustedLayoutScriptsTemplate")
	local edge = art:CreateTexture(nil, "BACKGROUND")
	edge:SetAllPoints()
	local r, g, b = unpack(UNDER_COLOR)
	edge:SetColorTexture(r, g, b, 1)
	local tex = art:CreateTexture(nil, "ARTWORK")
	tex:SetPoint("TOPLEFT", 1, -1)
	tex:SetPoint("BOTTOMRIGHT", -1, 1)
	tex:SetTexCoord(CROP_LO, CROP_HI, CROP_LO, CROP_HI)
	return art, tex
end

-- The container's one aura frame: never seen (the container's alpha is 0)
-- and no mouse, so it takes no tooltip and no click.
local function QuietFrame(b)
	Try(b, "SetMouseMotionEnabled", false)
	Try(b, "SetMouseClickEnabled", false)
end

local function DropBox(box)
	Try(box, "SetEnabled", false)
	pcall(box.Hide, box)
	return false
end

-- Make a watch once, out of a fight. False when this client cannot.
local function MakeWatch(bar)
	if C_AddOns and type(C_AddOns.LoadAddOn) == "function" then
		pcall(C_AddOns.LoadAddOn, "Blizzard_AuraContainer") -- locale: skip an addon name
	end
	local ok, box = pcall(CreateFrame, "AuraContainer", nil, HUDini, "CustomAuraContainerTemplate")
	if not ok or not box then return false end
	if type(box.AddAuraGroup) ~= "function" then return DropBox(box) end
	-- Off before the group goes in: on, it would listen for every unit.
	Try(box, "SetEnabled", false)
	Try(box, "SetEditModePreviewEnabled", false)
	Try(box, "SetUnit", "player")
	Try(box, "SetAlpha", 0)
	if not Try(box, "AddAuraGroup", WATCH_GROUP, "HELPFUL", { -- locale: skip a filter
		maxFrameCount = 1,
		candidateFilters = { includeSpellIDs = {} },
		layout = { elementWidth = 1, elementHeight = 1 },
		initializeFrame = function(b) pcall(QuietFrame, b) end,
	}) then
		return DropBox(box)
	end
	-- Anchored to the container, so made with the aspect the container
	-- asks for (AddAuraGroup, Blizzard_CustomAuraContainer.lua). A child of
	-- the bar: it shows, hides and fades with it.
	local okClip, clip = pcall(CreateFrame, "Frame", nil, bar, "DisableUntrustedLayoutScriptsTemplate") -- locale: skip a frame type
	if not okClip or not clip or not pcall(clip.SetClipsChildren, clip, true) then
		return DropBox(box)
	end
	clip:Hide()
	local okArt, art, tex = pcall(WatchArt, clip)
	if not okArt then return DropBox(box) end
	return { box = box, clip = clip, art = art, tex = tex, armed = false }
end

-- The icon's first spot left of the health bar, on the anchor (as
-- Alerts/ SlotLeft puts it): its top left and size. nil with no place
-- yet. On the anchor, not the bar: the bar shows and hides in a fight.
-- Spot i is i - 1 icons and gaps further left.
local function WatchSpot()
	local bar = ns.LeftDock()
	local point, rel, relPoint, x, y = bar:GetPoint(1)
	if point ~= "BOTTOMLEFT" or not rel or relPoint ~= "TOPLEFT" then return nil end
	local h = bar:GetHeight()
	if not (h and h > 0) then return nil end
	return x - WATCH_GAP - h, y + h, h, bar, rel
end

-- Put a watch on the spot, h high: the container's element one icon and
-- two margins wide, the clip off its right edge (above). Inverse (TICK-0196):
-- the clip's right edge on the container's, so it covers the spot while the
-- buff is on (the container wide) and lies left of it while it is off.
local function PlaceWatch(w, node, x, y, h, level, inverse)
	local m = WATCH_MARGIN
	if not Try(w.box, "SetAuraGroupLayout", WATCH_GROUP, { elementWidth = h + 1 + 2 * m, elementHeight = h }) then
		return false
	end
	return pcall(function()
		w.box:ClearAllPoints()
		w.box:SetPoint("TOPLEFT", node, "TOPLEFT", x, y)
		w.clip:ClearAllPoints()
		if inverse then
			w.clip:SetPoint("TOPRIGHT", w.box, "TOPRIGHT", -1 - m, m)
		else
			w.clip:SetPoint("TOPLEFT", w.box, "TOPRIGHT", -1 - m, m)
		end
		w.clip:SetSize(h + 2 * m, h + 2 * m)
		w.clip:SetFrameLevel(level)
		w.art:ClearAllPoints()
		w.art:SetPoint("TOPLEFT", node, "TOPLEFT", x, y)
		w.art:SetSize(h, h)
	end)
end

local function Disarm(w)
	w.armed, w.key, w.idKey = false, nil, nil
	Try(w.box, "SetEnabled", false)
	pcall(w.clip.Hide, w.clip)
end

-- Show each armed watch's clip in a fight, hide every one out of it.
local function ShowWatches()
	if watches == false then return end
	for _, w in ipairs(watches) do
		pcall(w.clip.SetShown, w.clip, watchFight and w.armed or false)
	end
end

-- True while the game refuses a sound: a fight, the lockdown, or your
-- auras hidden (ForeverAuras waits for the same before it asks).
local function SoundsLocked()
	return Auras.soundsHeld or InCombatLockdown() or AurasHidden()
end

-- True when the buff is on and ends within SOUND_LEAD seconds.
local function EndsSoon(key)
	local s = seen[key]
	return s ~= nil and s.on == true and s.ends ~= nil and GetTime() >= s.ends - SOUND_LEAD
end

-- A set of spell IDs as one sorted line.
local function IDLine(set)
	local list = {}
	for id in pairs(set or {}) do list[#list + 1] = id end
	table.sort(list)
	return table.concat(list, ",")
end

-- A timer to the earliest end of a buff the game sounds for, less
-- SOUND_LEAD: out of a fight the sound then goes (SyncSounds).
local function TimeSounds()
	local first
	for _, w in ipairs(watches) do
		local s = soundFor[w.key] and seen[w.key]
		if s and s.on and s.ends and (not first or s.ends < first) then first = s.ends end
	end
	local at = first and first - SOUND_LEAD
	-- No timer while the game refuses sounds (the fight's end and your
	-- auras reading again sync anyway), nor for a time gone by (the sync
	-- just ran; a sound that will not go waits for the next): that timer
	-- would only start itself again, ten times a second.
	if at and (SoundsLocked() or at <= GetTime()) then at = nil end
	if at == soundTimerAt then return end
	if soundTimer then soundTimer:Cancel() end
	soundTimer, soundTimerAt = nil, at
	if at and C_Timer and C_Timer.NewTimer then
		soundTimer = C_Timer.NewTimer(math.max(at - GetTime(), 0.1), function()
			soundTimer, soundTimerAt = nil, nil
			pcall(SyncSounds)
		end)
	end
end

-- A watch of more than one name (the keep-up list, a buff group) gets the
-- game's sound only while at most one of its buffs is on (TICK-0194). The
-- game sounds as any one of them leaves you, and with two on (Ice Barrier
-- and Mana Shield), one leaving does not mean the list is off. Out of a
-- fight only, while your auras read: a buff the game will not say counts as
-- on. Limit: a buff that replaces another of the list (Water Shield over
-- Lightning Shield, one armor for another) sounds once, as the old one
-- leaves; and a second buff cast in a fight is not read, so the first
-- one's end sounds.
local function AtMostOneOn(w)
	if #w.names < 2 then return true end
	local on = 0
	for _, name in ipairs(w.names) do
		if FindAura(name) ~= false then on = on + 1 end
	end
	return on <= 1
end

-- Out of a fight: the game sounds for each armed watch whose buff does not
-- end soon and that has at most one of its buffs on, and for nothing else
-- (above). A sound that will
-- not go stays counted and is tried again at the next sync; its ID is not
-- asked for again meanwhile (one sound, not two). In a fight: no calls,
-- only what HUDini counts on.
SyncSounds = function()
	if watches == false then return end
	local api = C_UnitAuras
	local trigger = Enum and Enum.UnitAuraSoundTrigger and Enum.UnitAuraSoundTrigger.Removed
	if not SoundsLocked() and api and api.AddAuraSound and api.RemoveAuraSound and trigger then
		local file = ns.MissingSoundFile()
		local want = {}
		-- TICK-0197: in a form whose buffs make no sound, the game holds
		-- none, so a fight started in it plays none. A form changed in a
		-- fight is not seen here (no sound calls then).
		if file and not soundsBroken and not FormSoundQuiet() then
			for _, w in ipairs(watches) do
				if w.armed and not w.inverse and not EndsSoon(w.key) and AtMostOneOn(w) then
					for id in pairs(w.set) do want[id] = true end
				end
			end
		end
		local have = {}
		for soundID, r in pairs(soundReg) do
			if r.file ~= file or not want[r.id] or have[r.id] then
				if pcall(api.RemoveAuraSound, soundID) then
					soundReg[soundID] = nil
				else
					have[r.id] = true
					soundLast = "will not go: " .. soundID -- locale: skip a debug report
				end
			else
				have[r.id] = true
			end
		end
		for id in pairs(want) do
			if not have[id] and soundNo[id] ~= file and not soundsBroken then
				-- A game sound is a file ID; a HUDini voice sound is a path,
				-- which the game takes as soundFileName (TICK-0230).
				local named = type(file) == "string"
				local ok, res = pcall(api.AddAuraSound, trigger, {
					unitToken = "player", -- locale: skip a unit
					spellID = id,
					soundFileID = not named and file or nil,
					soundFileName = named and file or nil,
					outputChannel = "Master", -- locale: skip a channel
				})
				local soundID = ok and Plain(res) or nil
				if type(soundID) == "number" then
					soundReg[soundID] = { id = id, file = file }
					have[id] = true
					soundLast = ("asked %d: sound %d"):format(id, soundID) -- locale: skip a debug report
				elseif ok and named then
					-- A path the game will not take (a client without the
					-- file, before a restart): a refusal of this file only,
					-- so the game's own sounds still work. HUDini plays it.
					soundNo[id] = file
					soundLast = ("asked %d: no ID back for a file name"):format(id) -- locale: skip a debug report
				elseif ok then
					-- No ID back: maybe a "no", maybe a sound HUDini could
					-- never take back. Once: as a refusal. Twice: no more.
					soundNoIDs = soundNoIDs + 1
					soundNo[id] = file
					soundsBroken = soundNoIDs >= 2
					soundLast = ("asked %d: no ID back (%d)"):format(id, soundNoIDs) -- locale: skip a debug report
				else
					soundNo[id] = file
					soundLast = ("asked %d: refused, %s"):format(id, tostring(res)) -- locale: skip a debug report
				end
			end
		end
	end
	local have = {}
	for _, r in pairs(soundReg) do have[r.id] = true end
	-- The game's to sound only with every ID of the watch held: another
	-- watch's sound for one of them (Mana Shield's own, with the pair
	-- Lightning Shield or Mana Shield) does not sound as the other ends.
	soundFor = {}
	for _, w in ipairs(watches) do
		-- Not an inverse watch: its buff ending is good news.
		if w.armed and not w.inverse and next(w.set) then
			local all = true
			for id in pairs(w.set) do
				if not have[id] then all = false end
			end
			soundFor[w.key] = all or nil
		end
	end
	TimeSounds()
end

-- /hud debug aura: the watches and the game's sounds, in English.
-- locale: skip a debug report
function ns.BuffWatchReport(out)
	out("  Buff watches (TICK-0168)")
	if watches == false then
		out("    No aura container on this client.")
		return
	end
	local file = ns.MissingSoundFile()
	out(("    Fight %s, sounds held %s, game refuses sounds now %s, no-ID stop %s"):format(
		tostring(watchFight), tostring(Auras.soundsHeld), tostring(SoundsLocked()), tostring(soundsBroken)))
	out("    Sound file " .. tostring(file))
	for i, w in ipairs(watches) do
		local key = w.key == KEEP_UP and "combat buff list"
			or w.key == SHIELD and "shield list"
			or w.key == NOT_IN_FIGHT and "not in a fight (shows while on)"
			or tostring(w.key)
		out(("    Watch %d: %s, IDs %s, armed %s, game sound %s, on at the fight start %s"):format(
			i, key, IDLine(w.set), tostring(w.armed), tostring(soundFor[w.key] == true), tostring(soundOn[w.key])))
	end
	local regs = {}
	for soundID, r in pairs(soundReg) do regs[#regs + 1] = ("%d for %d (file %s)"):format(soundID, r.id, tostring(r.file)) end
	table.sort(regs)
	out("    Sounds the game holds: " .. (#regs > 0 and table.concat(regs, "; ") or "none"))
	out("    Last try: " .. soundLast)
	out("    Take-back timer at " .. tostring(soundTimerAt) .. ", now " .. tostring(GetTime()))
end
-- locale: end

-- True when the game sounds for this buff (a source name, or ns.KEEP_UP_KEY) as
-- it ends in this fight: Alerts/ then plays none (one sound, not two).
-- A buff already off at the fight's start gets HUDini's.
function ns.GameSounds(key)
	return soundFor[key] == true and soundOn[key] == true
end

-- In a fight: true when an armed watch shows this buff's red icon (a source
-- name, or ns.KEEP_UP_KEY), so Alerts/ shows none of its own. A buff
-- another's watch covers counts when that watch is armed (TICK-0222).
function ns.BuffWatched(key)
	if not watchFight or watches == false then return false end
	local owner = coveredBy[key]
	for _, w in ipairs(watches) do
		if w.armed and (w.key == key or (owner ~= nil and w.key == owner)) then return true end
	end
	return false
end

-- In a fight: the spots left of the bar the watches hold (Alerts/ puts
-- its own icons left of them). 0 out of a fight.
function ns.BuffWatchSpots()
	if not watchFight or watches == false then return 0 end
	local n = 0
	for _, w in ipairs(watches) do
		if w.armed and w.spot and w.spot > n then n = w.spot end
	end
	return n
end

-- Make, fill and place the watches, out of a fight only.
Auras.SyncWatches = function()
	if watches == false or InCombatLockdown() then return end
	local want, covered = WatchOrder(watchMax)
	coveredBy = covered
	local x, y, h, bar, node = WatchSpot()
	if not x then want = {} end
	for i, wnt in ipairs(want) do
		local w = watches[i]
		if not w then
			w = MakeWatch(bar)
			if not w then
				if i == 1 then
					watches = false
					return
				end
				watchMax = i - 1
				for j = #want, i, -1 do want[j] = nil end
				break
			end
			watches[i] = w
		end
		w.key, w.names, w.set = wnt.key, wnt.names, wnt.set
		w.spot, w.inverse = wnt.spot, wnt.inverse == true
		if w.idKey ~= wnt.idKey then
			w.idKey = Try(w.box, "SetAuraGroupCandidateFilters", WATCH_GROUP,
				{ includeSpellIDs = wnt.show or wnt.set }) and wnt.idKey or nil
			-- New IDs on a container that is on: off and on again, so the
			-- game reads your auras with them, not only the next change.
			if w.armed then
				Try(w.box, "SetEnabled", false)
				w.armed = false
			end
		end
		local place = table.concat({ x, y, h, wnt.spot, tostring(w.inverse), tostring(node) }, " ")
		if w.place ~= place then
			local sx = x - (wnt.spot - 1) * (h + WATCH_GAP)
			-- Above the alerts' own icons.
			w.place = PlaceWatch(w, node, sx, y, h, bar:GetFrameLevel() + 4, w.inverse) and place or nil
		end
		pcall(function()
			w.tex:SetTexture(C_Spell.GetSpellTexture(wnt.iconID) or 134400)
			local shade = wnt.dim and WATCH_DIM or 1
			w.tex:SetVertexColor(shade, shade, shade)
		end)
		local armed = w.idKey ~= nil and w.place ~= nil
		-- On out of a fight too: the game has your auras read when one
		-- starts, so the icon does not flash up for a buff that is on.
		if armed ~= w.armed then
			w.armed = Try(w.box, "SetEnabled", armed) and armed or false
		end
	end
	for i = #want + 1, #watches do
		if watches[i].armed or watches[i].key then Disarm(watches[i]) end
	end
	pcall(SyncSounds)
	ShowWatches()
end
ns.SyncBuffWatches = Auras.SyncWatches

-- A fight starts (just after ns.UpdateBuffMissing synced the watches)
-- or ends.
local function WatchFight(on)
	watchFight = on
	if on then
		-- No sound calls (the game refuses them now): which buffs the game
		-- sounds for was settled out of the fight. A buff off now gets
		-- HUDini's own sound.
		soundOn = {}
		for _, w in ipairs(watches ~= false and watches or {}) do
			if soundFor[w.key] then soundOn[w.key] = Recall(w.key) ~= false end
		end
	else
		-- The sounds stay with the game. The game may refuse a call still in
		-- this event: a frame later the sync takes back those of buffs that
		-- end soon and asks again for one refused (unless a fight is on).
		soundOn, soundNo = {}, {}
		local function Release()
			if watchFight then return end
			Auras.soundsHeld = false
			pcall(SyncSounds)
		end
		if C_Timer and C_Timer.After then C_Timer.After(0, Release) else Release() end
	end
	pcall(ShowWatches)
	-- Alerts/ hides its icon for a watched buff in a fight, and moves its
	-- other icons left of the watches.
	ns.Fire("BUFFS_MISSING")
end
Auras.WatchFight = WatchFight

-- A buff you cast is on again: the game sounds when it ends (SyncSounds).
function Auras.SoundOnAgain(key)
	if soundFor[key] then soundOn[key] = true end
end

ns.On("CHOICE", function(what)
	if what == "buffSound" then ns.SyncBuffWatches() end -- locale: skip a choice
end)
