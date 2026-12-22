--[[--------------------------------------------------------------------------
	HUDini - Blizzard frames

	Hides the game's own frames that HUDini replaces, and puts them back.
	Edit Mode owns these frames: a write to one of their fields, or a call
	that runs their Lua, taints the client. So this file only sets alpha,
	switches the mouse, and unregisters events. Read the notes on each part
	before you change it.
----------------------------------------------------------------------------]]

local ADDON, ns = ...

local Plain = ns.Plain
local IsSecret = ns.IsSecret
local HUDini = ns.HUDini

--------------------------------------------------------------------------------
-- The default Blizzard frames
--
-- HUDini draws the target's health, name, level and cast, your own cast bar
-- rides on the power bar, and it has its own XP bar. Blizzard's versions are
-- then redundant, so you may hide them. Never by default: each hide is
-- opt-in, and holds only while HUDini's matching bars are on. Turn one off
-- and Blizzard's frame comes back at once, in a fight too.
--
-- All four frames are Edit Mode system frames (EditModeSystemTemplates.lua),
-- and the cast bar is a managed frame too (ManagedFrameSystem.lua). So is
-- the pet frame under the player frame (PetFrame.xml:11), which gets only
-- the mouse calls. HUDini never runs their Lua in its own call, and never
-- writes a field on them: a field written in a tainted run is read tainted
-- by Edit Mode later, and that taint blocks ClearTarget and breaks the
-- party frames (TICK-0087, TICK-0089). So HUDini calls on them only C
-- methods that no Lua replaces and that start no script: SetAlpha, the
-- mouse calls, and the event calls. One exception, the target's aura
-- container (TICK-0121, below): its SetEnabled is a secure delegate.
-- Never a driver, Show(), Hide() or SetShown():
-- - RegisterAttributeDriver resolves at once, inside HUDini's call, and then
--   every 0.2 s, by frame:Hide() and frame:Show() (SecureStateDriver.lua
--   :96-118, :146-164). Hide() is Edit Mode's HideOverride (Edit Mode
--   SystemTemplates.lua:158-164), and OnHide runs OnSystemHide and
--   ManagedFrameMixin.OnHide (:38-46; ManagedFrameSystem.lua:17-23).
-- - The cast bar's Show() runs its OnShow, which adds it to the managed
--   frames and lays out the bottom bars (CastingBarFrame.lua:1385-1390).
--
-- Hiding TargetFrame takes the target cast bar with it. That bar is a child of
-- the target frame, not a frame of its own. The combo points go too: on
-- this client they hang on the target frame (ComboFrame.lua:16, SetParent
-- (TargetFrame)). Hiding PlayerFrame takes its
-- children too: the pet frame, any class resource Blizzard hangs on it, and
-- your cast bar when Edit Mode locks it to the player frame.
--
-- The objective list (ObjectiveTrackerFrame, D-053) is an Edit Mode system
-- frame and a managed frame too (Blizzard_ObjectiveTracker.xml:3,
-- wow-ui-source forever d9c22e3), with no HUDini bar to match. It is not
-- protected: nothing under it is a secure template, so all of its hide
-- works in a fight. Blizzard shows and hides it at each layout
-- (ObjectiveTrackerContainer.lua:117-127). Its layouts never set its
-- alpha: the Opacity setting of Edit Mode goes to its background, NineSlice
-- (:187-189; ObjectiveTrackerManager.lua:86-91). The managed frame system
-- does: when UIParent shows again (Alt-Z, the end of a cinematic) it fades
-- each shown managed frame back to alpha 1 (ManagedFrameSystem.lua:79-87,
-- :124-134, :156-157). Its mouse does not hold either: each layout takes
-- blocks from pools and makes new ones with the mouse on
-- (ObjectiveTrackerManager.lua:61-80), and turns the mouse of bonus blocks
-- back on (BonusObjectiveTracker.lua:318, :351). No script or callback
-- marks the end of a layout, and the layout runs from many events, from
-- Edit Mode and from its own dirty mark. Hooking its Update would write a
-- field on an Edit Mode frame. So while it is hidden HUDini looks again
-- every FOLLOW_EVERY seconds (follow, below): alpha 0 again, and the mouse
-- off where a layout turned it on. It is a trade-off: for up to
-- FOLLOW_EVERY seconds after a layout or after UIParent shows, the list can
-- show, a new block's quest item button can take a click
-- (ObjectiveTrackerShared.lua:94-103), a header or map pin click can open
-- the map, and a hover can show a tooltip. Turning the mouse back on when
-- the hide goes off can also turn on a block Blizzard turned off since
-- (BonusObjectiveTracker.lua:46, :351); its next layout sets it again.
--------------------------------------------------------------------------------

-- setting is the opt-in; bars are HUDini's matching bars, which must all be
-- on too. Your cast bar rides on the power bar and has no place of its own,
-- so it needs both. The player frame shows your health and your mana, so it
-- needs both too. The XP bar needs no HUDini bar: a player who hides it
-- keeps it hidden with HUDini's XP bar off too (TICK-0080).
-- when, if given, must also be true. holds, if given, is asked of the frame
-- and must be true too: the XP bar has two possible containers, and only the
-- one that shows it is hidden (TICK-0090, below). With no XP to earn the
-- game shows no XP bar, so both containers show their own bars then.
--
-- how is the way HUDini hides the frame:
-- - "alpha": alpha 0 on the frame, and its mouse and its children's off, so
--   it takes no click and shows no tooltip. Not the target's auras: their
--   container and buttons live in the secure environment, forbidden to an
--   addon (TargetFrameAuraContainer.xml:3, :33-35; TargetFrameAuraButton
--   .xml:4, :73; Blizzard_UnitFrame.toc:48-51), so the mouse walk skips
--   them and all under them.
--   auras: the keys from the frame to that container (TargetFrameMixin:
--   GetAuraContainer, TargetFrame.lua:507-508). Its public face has the
--   container's own methods (targetPartition public, secureDelegates,
--   TargetFrameAuraContainer.xml:30), so HUDini switches it off while the
--   hide holds: SetEnabled(false) clears its buttons (UpdateAllAuras marks
--   a full rebuild, ManagedAuraContainer.lua:63-65; the reset releases
--   every button, :591-596; the parse finds none while off, :518-525).
--   No button, no tooltip and no click where the frame was. A secure
--   delegate runs in the secure environment and writes only the forbidden
--   partition, so HUDini's call taints nothing Blizzard reads. No Blizzard
--   Lua calls SetEnabled on it (ConfigureAuraContainer, TargetFrame.lua
--   :511-539, sets only sizes and filters), so HUDini switches back on
--   only a container it switched off. A container that says it is
--   forbidden is left alone, and then its hidden buttons still show a
--   tooltip.
--   HUDini looks again at each target change, for a part Blizzard made or
--   turned on since. Blizzard still shows and hides
--   the frame as it needs (the target frame at each target), and the alpha
--   holds through that. No Blizzard Lua sets the alpha of these two frames
--   but Edit Mode's Opacity setting (UpdateSystemSettingOpacity, Edit Mode
--   SystemTemplates.lua:1586-1591), at each layout load: HUDini sets it
--   again after EDIT_MODE_LAYOUTS_UPDATED and after Edit Mode closes. Alpha
--   is not protected; the mouse of a protected frame is, so in a fight that
--   part waits for the fight to end.
--   keep: frames under it that stay on screen (TICK-0104, TICK-0105): the
--   pet frame under the player frame, target of target under the target
--   frame. Each gets SetIgnoreParentAlpha(true), so the parent's alpha 0
--   does not reach it, and keeps its mouse. SetIgnoreParentAlpha is not
--   protected (SimpleRegionAPIDocumentation.lua:158; SetIgnoreParentScale
--   is) and no Blizzard Lua calls it, so its old value is given back at the
--   end. Blizzard still shows and hides a kept frame as it needs: no pet,
--   no pet frame; target of target off in the game's options, none. A kept
--   frame ignores the parent's Edit Mode Opacity while the hide is on.
-- - "events": the cast bar's start events off (START, CHANNEL_START,
--   EMPOWER_START, and PLAYER_ENTERING_WORLD, which starts a bar for a cast
--   already running), so it never starts a bar. The others stay: they act
--   only on a bar that shows (CastingBarFrame.lua:107-157, :443-600),
--   so a bar running at the hide still ends, is interrupted or fails as
--   Blizzard shows it. Its alpha is no use: ApplyAlpha sets it at each
--   cast (:660-667), and its parts have alpha animations of their own
--   (CastingBarFrame.xml, setToFinalAlpha).
-- - "fade": alpha 0 on the frame's children and its art. The frame's own
--   alpha stays Blizzard's: its FadeInAnimation ends at alpha 1
--   (StatusTrackingBar.xml, setToFinalAlpha), and SetShownBar picks fade in
--   or out from GetAlpha() (StatusTrackingManager.lua:174-195). Blizzard
--   still shows and hides the frame itself, and keeps its place. It still
--   takes the mouse: alpha 0 leaves a bar's tooltip on.
--
-- follow: while the frame is hidden, HUDini applies it again every
-- FOLLOW_EVERY seconds, for the parts its own layouts make or turn on.
--
-- In Edit Mode every frame is visible, so it can be seen and moved.

-- The XP bar's index in a status tracking container (BarsEnum.Experience,
-- Shared/StatusTrackingBarConstants.lua), or nil on a client without it.
local function XPIndex()
	local info = _G.StatusTrackingBarInfo
	local enum = type(info) == "table" and info.BarsEnum
	return type(enum) == "table" and enum.Experience or nil
end

-- True while this status tracking container shows the XP bar (TICK-0090).
-- Forever loads the Camelot bar priorities (Blizzard_StatusTrackingBar.toc:
-- [Game]\StatusTrackingBarConstants.lua [AllowLoadGameType camelot]), with
-- XP the lowest. The manager gives the first bar by priority to the main
-- container and the next to the secondary one (StatusTrackingManager.lua
-- :54-86), so with a watched reputation the XP bar is in the secondary
-- container. Each container keeps the index of the bar it shows in
-- shownBarIndex (:167, :197-220); HUDini only reads it. A client without
-- the index or the field: the main container, as before.
local function HoldsXP(frame)
	local xp, shown = XPIndex(), frame.shownBarIndex
	if xp == nil or shown == nil then
		return frame == _G.MainStatusTrackingBarContainer
	end
	return shown == xp
end

local function InParty()
	local ok, raid = pcall(IsInRaid)
	return not (ok and Plain(raid) == true)
end

local BLIZZ_FRAMES = {
	{ global = "PlayerFrame",            setting = "hideBlizzardPlayer",
	  bars = { "showHealth", "showPower" }, how = "alpha", keep = { "PetFrame" } },
	-- After its parent, so its own hide has the last word on it: with both
	-- on, the pet frame is kept from its parent's alpha and then set to 0.
	{ global = "PetFrame",               setting = "hideBlizzardPet",
	  bars = { "showHealth", "showPet" }, how = "alpha" },
	-- Your pet's buttons. The action bars stay (D-018): your keys need them.
	-- The pet bar's keys work with the bar unseen (its bindings press the
	-- game's own buttons), and HUDini draws the same buttons. follow: the
	-- game shows and fills it at each new pet.
	{ global = "PetActionBar",           setting = "hideBlizzardPetBar",
	  bars = { "showPetButtons" }, how = "alpha", follow = true },
	-- TargetFrameToT: TargetFrameMixin:CreateTargetofTarget (TargetFrame
	-- .lua:688-693), parent TargetFrame.
	{ global = "TargetFrame",            setting = "hideBlizzardTarget",
	  bars = { "showTargetHealth" }, how = "alpha", keep = { "TargetFrameToT" },
	  auras = { "TargetFrameContent", "TargetFrameContentContextual", "Auras" } }, -- locale: skip frame keys
	{ global = "PlayerCastingBarFrame",  setting = "hideBlizzardCastBar",
	  bars = { "showPlayerCast", "showPower" }, how = "events" },
	{ global = "MainStatusTrackingBarContainer", setting = "hideBlizzardXP",
	  bars = {}, when = function() return ns.EarningXP() end,
	  holds = HoldsXP, how = "fade" },
	{ global = "SecondaryStatusTrackingBarContainer", setting = "hideBlizzardXP",
	  bars = {}, when = function() return ns.EarningXP() end,
	  holds = HoldsXP, how = "fade" },
	-- Your party, in a party only: in a raid the game's raid frames take over
	-- and HUDini draws no small plates.
	{ global = "PartyFrame",             setting = "hideBlizzardParty",
	  bars = { "showParty" }, when = InParty, how = "alpha", follow = true },
	{ global = "CompactPartyFrame",      setting = "hideBlizzardParty",
	  bars = { "showParty" }, when = InParty, how = "alpha", follow = true },
	{ global = "ObjectiveTrackerFrame",  setting = "hideBlizzardObjectives",
	  bars = {}, how = "alpha", follow = true },
}

-- The frames above this client does not have, by name, for /hud debug api: a
-- hide option for one does nothing.
function ns.MissingBlizzardFrames()
	local gone = {}
	for _, entry in ipairs(BLIZZ_FRAMES) do
		if not _G[entry.global] then gone[#gone + 1] = entry.global end
	end
	return gone
end

-- True between EditMode.Enter and EditMode.Exit.
local inEditMode = false

-- True while this Blizzard frame should be hidden. frame: for holds.
local function WantHidden(entry, frame)
	local db = HUDiniDB
	if not db[entry.setting] then return false end
	for _, key in ipairs(entry.bars) do
		if not db[key] then return false end
	end
	if entry.when and not entry.when() then return false end
	if entry.holds and not entry.holds(frame) then return false end
	if inEditMode then return false end
	return true
end

-- HUDini's state for each frame, in its own tables keyed by the frame,
-- never in a field on a Blizzard frame. Weak keys: a frame is never freed,
-- but a part made and dropped by a pool may be.
local function Weak() return setmetatable({}, { __mode = "k" }) end

local blizzHidden = {}

-- The alpha each frame or part had before HUDini set it to 0, to give it back.
local partAlpha = Weak()

-- mouseOff[frame][f]: HUDini turned off the mouse of f, a frame under it.
local mouseOff = Weak()

-- keptIgnore[f]: the IsIgnoringParentAlpha a kept frame had before HUDini
-- set it, to give it back.
local keptIgnore = Weak()

-- castEvents[frame][event] = { units }: the events HUDini took off the
-- cast bar, and the units each one was for.
local castEvents = Weak()

-- The events that start a cast bar (CastingBarMixin:OnEvent, CastingBar
-- Frame.lua:107-128; SetUnit registers them, :224-253), and the event
-- PLAYER_ENTERING_WORLD, at which it starts a bar for a cast already
-- running (:111-122). Also the update events: each checks only that the
-- bar shows (HandleCastDelayed :494-498, HandleChannelUpdateDelayed
-- :524-525), so on a bar still in its fade-out a pushback would show a new
-- cast. A bar running at the hide ends without its pushback update.
local CAST_EVENTS = {
	"UNIT_SPELLCAST_START", "UNIT_SPELLCAST_CHANNEL_START", "UNIT_SPELLCAST_EMPOWER_START",
	"UNIT_SPELLCAST_DELAYED", "UNIT_SPELLCAST_CHANNEL_UPDATE", "UNIT_SPELLCAST_EMPOWER_UPDATE",
	"PLAYER_ENTERING_WORLD",
}

-- The parts of a fade frame: its child frames (the bars, the dividers, Edit
-- Mode's Selection, and any frame another addon parents to it) and its art
-- (BarFrameTexture, the only texture of the template).
local function FadeParts(frame)
	local parts = { frame:GetChildren() }
	if frame.BarFrameTexture then parts[#parts + 1] = frame.BarFrameTexture end
	return parts
end

-- One apply on the next frame (below).
local QueueBlizzardFrames

-- A container changes its bar after its fade-out (ApplyPendingBarToShow,
-- StatusTrackingManager.lua:197-220), at no event, so HUDini hooks the
-- show and hide of each container's own XP bar (InitializeBars makes one
-- in each, StatusTrackingManagerOverrides.lua:42-70). That bar is a child
-- frame, not the Edit Mode system frame, and HookScript writes no Lua
-- field. The apply runs on the next frame: the container that took the bar
-- fades in from alpha 0 (FadeIn, StatusTrackingManager.lua:233-254), and
-- the one that gave it up has faded out to 0.
local xpHooked = Weak()
local function HookXPBar(frame)
	local xp = XPIndex()
	local bars = xp and frame.bars
	local bar = type(bars) == "table" and bars[xp]
	if not bar or xpHooked[bar] or not bar.HookScript then return end
	xpHooked[bar] = true
	local function Moved()
		if HUDiniDB and HUDiniDB.hideBlizzardXP then QueueBlizzardFrames() end
	end
	bar:HookScript("OnShow", Moved)
	bar:HookScript("OnHide", Moved)
end

local function ApplyFade(entry, frame)
	if entry.holds then HookXPBar(frame) end
	local want = WantHidden(entry, frame)
	if not want and not blizzHidden[entry.global] then return end
	-- Every time, not only at a change: a part made later (a divider from
	-- its pool) starts at alpha 1.
	for _, part in ipairs(FadeParts(frame)) do
		if want then
			if partAlpha[part] == nil then
				local ok, a = pcall(part.GetAlpha, part)
				partAlpha[part] = ok and a or 1
			end
			pcall(part.SetAlpha, part, 0)
		elseif partAlpha[part] ~= nil then
			pcall(part.SetAlpha, part, partAlpha[part])
			partAlpha[part] = nil
		end
	end
	blizzHidden[entry.global] = want or nil
end

-- f:method(...), for pcall: the index of f is inside the pcall too.
local function Call(f, method, ...) return f[method](f, ...) end
local function Children(f) return { f:GetChildren() } end

-- True when HUDini must leave f and all under it alone: a forbidden object
-- (the target's auras, above), a secret one, or one it cannot ask.
local function Untouchable(f)
	if IsSecret(f) then return true end
	local ok, forbidden = pcall(Call, f, "IsForbidden")
	return not ok or Plain(forbidden) ~= false
end

-- True when HUDini may change the mouse of f now: the mouse of a protected
-- frame is locked in a fight.
local function MouseFree(f)
	if not InCombatLockdown() then return true end
	local ok, protected = pcall(Call, f, "IsProtected")
	return ok and Plain(protected) == false
end

-- The two halves of the mouse, each kept and given back on its own: a
-- frame may take motion (a tooltip) and no click. The player frame's health
-- and mana bars do (PlayerFrame.xml:166/196, :248/307), and its clicks
-- target you and open your menu. EnableMouse(true) would turn on both.
local MOUSE = {
	{ is = "IsMouseClickEnabled", set = "SetMouseClickEnabled" },
	{ is = "IsMouseMotionEnabled", set = "SetMouseMotionEnabled" },
}

-- Turn off the mouse of the frame and every frame under it.
-- off[f][set] = true: HUDini turned that half off. False when a protected
-- one must wait for the fight to end. top: the hidden frame itself. Only a
-- plain "forbidden" leaves it alone; a secret answer or one that throws
-- means "not done", so a later apply asks again.
local function MouseOff(f, off, top, skip)
	if skip and skip[f] then return true end
	if top then
		if IsSecret(f) then return false end
		local ok, forbidden = pcall(Call, f, "IsForbidden")
		if not ok then return false end
		forbidden = Plain(forbidden)
		if forbidden == true then return true end
		if forbidden ~= false then return false end
	elseif Untouchable(f) then
		return true
	end
	local done = true
	for _, half in ipairs(MOUSE) do
		local ok, on = pcall(Call, f, half.is)
		-- Again for a frame Blizzard turned back on.
		if ok and Plain(on) == true then
			if not MouseFree(f) then
				done = false
			elseif pcall(Call, f, half.set, false) then
				off[f] = off[f] or {}
				off[f][half.set] = true
			end
		end
	end
	local ok, children = pcall(Children, f)
	if ok then
		for _, child in ipairs(children) do
			if not MouseOff(child, off, nil, skip) then done = false end
		end
	end
	return done
end

-- Give back the mouse HUDini took. False when a protected frame must wait.
local function MouseOn(off)
	local done = true
	for f, halves in pairs(off) do
		if MouseFree(f) then
			for set in pairs(halves) do pcall(Call, f, set, true) end
			off[f] = nil
		else
			done = false
		end
	end
	return done
end

-- The kept frames of an entry that exist now, as a set. A secret or
-- forbidden one is left out: HUDini leaves it alone, and it hides with
-- the parent.
local function KeptFrames(entry)
	local set = {}
	for _, name in ipairs(entry.keep or {}) do
		local f = _G[name]
		if f and not Untouchable(f) then set[f] = true end
	end
	return set
end

-- Keep each frame on screen under its hidden parent, and return the set
-- that is: one whose SetIgnoreParentAlpha throws hides with the parent, so
-- its mouse goes off too, and the next apply tries again. Off: give back
-- the value each had.
local function KeepOnScreen(kept, on)
	local shown = {}
	if on then
		for f in pairs(kept) do
			if keptIgnore[f] == nil then
				local ok, was = pcall(Call, f, "IsIgnoringParentAlpha")
				keptIgnore[f] = ok and Plain(was) == true
			end
			if pcall(Call, f, "SetIgnoreParentAlpha", true) then shown[f] = true end
		end
		return shown
	end
	for f, was in pairs(keptIgnore) do
		if kept[f] and pcall(Call, f, "SetIgnoreParentAlpha", was) then keptIgnore[f] = nil end
	end
	return shown
end

-- auraOff[frame]: the aura container HUDini switched off under the hidden
-- frame, to switch it on again.
local auraOff = Weak()

local function Field(f, key) return f[key] end

-- The aura container under the frame (entry.auras), or nil. Reads only. A
-- key that is not a frame throws at the next read, or at the IsForbidden
-- ask after.
local function AuraContainer(entry, frame)
	if not entry.auras then return nil end
	local f = frame
	for _, key in ipairs(entry.auras) do
		local ok, v = pcall(Field, f, key)
		if not ok then return nil end
		f = v
	end
	return f
end

-- True when the container says, plainly, that it is on. A secret answer
-- is not; a throw gives its message, never true.
local function On(c)
	local _, on = pcall(Call, c, "IsEnabled")
	return Plain(on) == true
end

-- Switch the aura container off while the frame is hidden: only one that
-- is on, and again at each apply, for one turned on since. A container
-- HUDini cannot reach, or whose answer it cannot read, stays as it is: the
-- next target change asks again. The answer after the call tells what
-- happened, not the call: a blocked action returns with no error, and a
-- call may switch and then throw. Recorded unless it still says on, so a
-- container HUDini may have switched off is always switched back on. False
-- when it is still on: the next apply tries again.
local function AurasOff(entry, frame)
	local c = AuraContainer(entry, frame)
	if not c or Untouchable(c) then return true end
	if not On(c) then return true end
	pcall(Call, c, "SetEnabled", false)
	if On(c) then return false end
	auraOff[frame] = c
	return true
end

-- Switch back on the container HUDini switched off. The record goes only
-- when it says on again; until then this is false and the next apply
-- tries again.
local function AurasOn(frame)
	local c = auraOff[frame]
	if not c then return true end
	pcall(Call, c, "SetEnabled", true)
	if not On(c) then return false end
	auraOff[frame] = nil
	return true
end

-- False when a part must wait for the fight to end.
local function ApplyAlpha(entry, frame)
	local want = WantHidden(entry)
	local off = mouseOff[frame]
	local kept = KeepOnScreen(KeptFrames(entry), want)
	if want then
		local aurasOff = AurasOff(entry, frame)
		-- Every time, not only at a change: Edit Mode's Opacity sets the
		-- alpha again at a layout load. Keep the alpha Blizzard set last.
		local ok, a = pcall(frame.GetAlpha, frame)
		a = ok and Plain(a)
		if type(a) == "number" and a ~= 0 then partAlpha[frame] = a end
		if partAlpha[frame] == nil then partAlpha[frame] = 1 end
		pcall(frame.SetAlpha, frame, 0)
		if not off then
			off = Weak()
			mouseOff[frame] = off
		end
		blizzHidden[entry.global] = true
		-- A part made later starts with its mouse on.
		local mouseDone = MouseOff(frame, off, true, kept)
		return mouseDone and aurasOff
	end
	if partAlpha[frame] ~= nil then
		pcall(frame.SetAlpha, frame, partAlpha[frame])
		partAlpha[frame] = nil
	end
	blizzHidden[entry.global] = nil
	local aurasBack = AurasOn(frame)
	return (not off or MouseOn(off)) and aurasBack
end

-- False when an event could not be given back: the next apply tries again.
local function ApplyEvents(entry, frame)
	local want = WantHidden(entry)
	local taken = castEvents[frame]
	if want then
		taken = taken or {}
		castEvents[frame] = taken
		-- Every time: Blizzard's SetUnit may register them again.
		for _, event in ipairs(CAST_EVENTS) do
			local ok, on, unit1, unit2 = pcall(frame.IsEventRegistered, frame, event)
			if ok and on and pcall(frame.UnregisterEvent, frame, event) then
				taken[event] = { unit1, unit2 }
			end
		end
		blizzHidden[entry.global] = true
	elseif taken then
		for event, units in pairs(taken) do
			local ok
			if units[2] then
				ok = pcall(frame.RegisterUnitEvent, frame, event, units[1], units[2])
			elseif units[1] then
				ok = pcall(frame.RegisterUnitEvent, frame, event, units[1])
			elseif event:find("^UNIT_") then
				-- No unit given back: the cast bar's own unit.
				ok = pcall(frame.RegisterUnitEvent, frame, event, "player")
			else
				ok = pcall(frame.RegisterEvent, frame, event)
			end
			-- Kept until it is back.
			if ok then taken[event] = nil end
		end
		blizzHidden[entry.global] = nil
		if next(taken) then return false end
		castEvents[frame] = nil
	end
	return true
end

local APPLY = { alpha = ApplyAlpha, events = ApplyEvents, fade = ApplyFade }

-- An entry whose apply failed: its error is shown once, not at each apply,
-- until an apply of it works.
local applyFailed = {}

-- Apply one entry. False when a part must wait, or on an error.
local function ApplyEntry(entry)
	local frame = _G[entry.global]
	if not frame then return true end
	local ok, result = pcall(APPLY[entry.how], entry, frame)
	if not ok then
		-- Tried again at the next apply, as a part that must wait.
		if not applyFailed[entry] then
			applyFailed[entry] = true
			local handler = geterrorhandler and geterrorhandler()
			if handler then handler(result) end
		end
		return false
	end
	-- A later error on this entry shows again.
	applyFailed[entry] = nil
	return result ~= false
end

-- How often HUDini looks again at a hidden follow frame (the objective
-- list, above): the most time a block its layout made can take the mouse.
local FOLLOW_EVERY = 0.25

local followTicker

-- Start the look while a follow frame is hidden, and stop it when none is.
local function UpdateFollow()
	local any = false
	for _, entry in ipairs(BLIZZ_FRAMES) do
		if entry.follow and blizzHidden[entry.global] then any = true end
	end
	if any and not followTicker then
		local function Follow()
			for _, entry in ipairs(BLIZZ_FRAMES) do
				if entry.follow and blizzHidden[entry.global] then
					-- A frame Blizzard hides has nothing that takes the
					-- mouse; it is applied again once it shows.
					local ok, shown = pcall(Call, _G[entry.global], "IsShown")
					if (not ok or Plain(shown) ~= false) and not ApplyEntry(entry) then
						HUDini.needBlizzFrames = true
					end
				end
			end
			UpdateFollow()
		end
		followTicker = C_Timer.NewTicker(FOLLOW_EVERY, Follow)
	elseif not any and followTicker then
		followTicker:Cancel()
		followTicker = nil
	end
end

-- None of it is protected but the mouse of a protected frame, so it runs in
-- a fight too; that part waits for the fight to end (needBlizzFrames). One
-- frame's error stops neither the other frames nor the show check after.
function HUDini:ApplyBlizzardFrames()
	local done = true
	for _, entry in ipairs(BLIZZ_FRAMES) do
		if not ApplyEntry(entry) then done = false end
	end
	self.needBlizzFrames = not done
	UpdateFollow()
end

-- One apply on the next frame, after Blizzard's own handler for the event,
-- however many events ask for it.
local blizzQueued = false
function QueueBlizzardFrames()
	if blizzQueued then return end
	blizzQueued = true
	C_Timer.After(0, function()
		blizzQueued = false
		HUDini:ApplyBlizzardFrames()
	end)
end
ns.QueueBlizzardFrames = QueueBlizzardFrames

-- Blizzard makes frames under PlayerFrame after login, each with its mouse
-- on: the pet frame's parts (PetFrame.xml:11 parent="PlayerFrame") and the
-- totem buttons (TotemFrame.xml:56 parent="PlayerFrame", at
-- PLAYER_TOTEM_UPDATE). While Hide player frame is on, one apply after a
-- new pet or a totem change. The pet frame is kept on screen with its
-- mouse (keep, above); the apply after a new pet is for the times it
-- cannot be, when its parts must lose the mouse. Not after the pet's UNIT_AURA: Auras/ has
-- the one UNIT_AURA handler (TICK-0065), so a pet aura button made later
-- (PetFrame.lua:13) waits for the next apply.
local playerParts = CreateFrame("Frame")
pcall(playerParts.RegisterUnitEvent, playerParts, "UNIT_PET", "player")
pcall(playerParts.RegisterEvent, playerParts, "PLAYER_TOTEM_UPDATE")
playerParts:SetScript("OnEvent", function()
	if blizzHidden.PlayerFrame then QueueBlizzardFrames() end
end)

-- Edit Mode shows every frame, so it can be moved. EventRegistry runs each
-- callback through securecallfunction (CallbackRegistry.lua:210), so
-- HUDini's taint stays in it. ExitEditMode reverts the layout, and so sets
-- the Opacity, before EditMode.Exit (EditModeManager.lua:116-126).
local function EditModeChanged(on)
	inEditMode = on
	HUDini:ApplyBlizzardFrames()
end

if EventRegistry and EventRegistry.RegisterCallback then
	EventRegistry:RegisterCallback("EditMode.Enter", function() EditModeChanged(true) end, BLIZZ_FRAMES)
	EventRegistry:RegisterCallback("EditMode.Exit", function() EditModeChanged(false) end, BLIZZ_FRAMES)
end
