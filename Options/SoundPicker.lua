--[[--------------------------------------------------------------------------
	HUDini - Options: the sound picker (TICK-0232, D-051)

	Every place where the player picks a sound uses this file, as every bar
	look uses BarLookButton.lua. A sound choice is Sound/Sounds.lua's.

	The picker: a drop-down list of every sound, one column, one sound per
	row, that plays the sound when picked, and a volume slider next to it
	that plays it again at the new volume. A host (a settings row, a grid
	row) does this:

		local p = ns.CreateSoundPicker(rowFrame, 280)       -- once per frame
		ns.BindSoundPicker(p, {                              -- on each draw
			get = function() return saved end,  -- a choice, key, true or false
			set = function(choice) ... end,     -- a choice, or false for Off
			default = "readyCheck",             -- the key for true and for a
			                                    -- key that left the list
			withOff = true,                     -- Off first in the list
			label = ...,                        -- the tooltip title
			tip = nil,                          -- the tooltip's last line
			enabled = nil,                      -- optional: a function; when
			                                    -- it returns false or nil the
			                                    -- picker is gray and picks
			                                    -- nothing (the row's gray rule)
		})
		ns.UnbindSoundPicker(p)                              -- the frame goes
		                                                     -- to another row

	Or, for a row of its own on a settings page:

		ns.AddSoundRow(category, layout, { get = ..., set = ..., label = ... })

	Put this page back does not reach a bound picker: the host resets its
	saved value and calls ns.RepaintSoundPickers().
----------------------------------------------------------------------------]]

local ADDON, ns = ...
local Text = ns.Text
local FULL = 100

--------------------------------------------------------------------------------
-- The picker
--------------------------------------------------------------------------------

local PICKER_W, MENU_W, ROW_H = 232, 118, 22
-- The list scrolls past this height, so it stays one column.
local MENU_MAX_H = 400

local pickers = setmetatable({}, { __mode = "k" })

-- The bound value as a choice (nil when off), and the volume the slider
-- shows (the choice's, else the last one picked on this picker).
local function Current(p)
	local bind = p.bind
	if not bind then return nil, FULL end
	local c = ns.SoundChoice(bind.get(), bind.default)
	return c, c and c.volume or p.lastVolume or FULL
end

-- False when the host grays the row: bind.enabled returns false or nil.
local function Enabled(bind)
	if not bind then return false end
	if bind.enabled == nil then return true end
	return bind.enabled() and true or false
end

-- What the closed picker says: the sound, or Off.
local function FaceText(p)
	local c = Current(p)
	return c and Text("sound." .. c.key) or Text("opt.sound.off")
end

-- Gray (bind.enabled says off): the list and the volume are off. Else the
-- list is on, and the volume is on with a sound.
local function Paint(p)
	local c, volume = Current(p)
	local on = Enabled(p.bind)
	p.lastVolume = volume
	p.menu:Say(p.bind and FaceText(p) or "")
	p.menu:SetLive(on)
	p.volume:Set(volume)
	p.volume:SetLive(on and c ~= nil)
	p.volume:SetShown(c ~= nil) -- nothing plays, so nothing is loud
end

-- Every bound picker shows its saved value again.
function ns.RepaintSoundPickers()
	for p in pairs(pickers) do Paint(p) end
end

local function Preview(p)
	local bind = p.bind
	if bind then ns.PlaySoundChoice(bind.get(), bind.default) end
end

-- Pick "off" or a key on a bound picker: the choice keeps the slider's
-- volume. Plays it (a preview). True if a choice was saved. A gray picker
-- picks nothing.
function ns.PickSound(p, key)
	local bind = p.bind
	if not Enabled(bind) then return false end
	if key == "off" then
		if not bind.withOff then return false end
		bind.set(false)
		Paint(p)
		return true
	end
	local c = ns.NewSoundChoice(key, p.lastVolume or FULL)
	if not c then return false end
	bind.set(c)
	Paint(p)
	Preview(p)
	return true
end

-- Move a bound picker's volume (snapped to a stop). With a sound on, saves
-- it and plays the sound at the new volume; with Off, the slider keeps it
-- for the next pick. True if a choice was saved. A gray picker changes
-- nothing.
function ns.PickVolume(p, v)
	if not Enabled(p.bind) then return false end
	local volume = ns.SnapVolume(v)
	p.lastVolume = volume
	local c = Current(p)
	if not c then return false end
	if c.volume == volume then return false end
	c.volume = volume
	p.bind.set(c)
	Paint(p)
	Preview(p)
	return true
end

-- Fill a bound picker's list (root: the game's menu): Off
-- when withOff, then every sound, one per row in one column. A function
-- of its own, so a test can fill a fake root.
function ns.SoundMenu(p, root)
	local bind = p.bind
	if not bind then return end
	if root.SetScrollMode then root:SetScrollMode(MENU_MAX_H) end
	local function Selected(key)
		local c = ns.SoundChoice(bind.get(), bind.default)
		if key == "off" then return c == nil end
		return c ~= nil and c.key == key
	end
	local function Radio(key, label)
		root:CreateRadio(label, function() return Selected(key) end,
			function() ns.PickSound(p, key) end, key)
	end
	if bind.withOff then Radio("off", Text("opt.sound.off")) end -- locale: skip a key
	for _, key in ipairs(ns.SoundKeys()) do
		local label = Text("sound." .. key)
		if key == bind.default then label = label .. " " .. Text("setup.default") end
		Radio(key, label)
	end
end

local function ShowTip(p)
	local bind = p.bind
	if not (bind and GameTooltip) then return end
	GameTooltip:SetOwner(p, "ANCHOR_RIGHT")
	GameTooltip:SetText(bind.label or "", 1, 1, 1)
	GameTooltip:AddLine(bind.tip or Text("opt.sound.picker.tip"), nil, nil, nil, true)
	GameTooltip:Show()
end

local function HideTip()
	if GameTooltip then GameTooltip:Hide() end
end

-- A sound picker, width wide: the list at the left, the volume at the right.
-- Made once per frame; BindSoundPicker gives it a saved value.
function ns.CreateSoundPicker(parent, width)
	local p = CreateFrame("Frame", nil, parent)
	width = width or PICKER_W
	p:SetSize(width, ROW_H)

	p.menu = ns.Widgets.Choice(p, MENU_W)
	p.menu:SetPoint("LEFT", p, "LEFT", 0, 0)
	p.menu.Fill = function(root) ns.SoundMenu(p, root) end

	local volumes = ns.SOUND_VOLUMES
	p.volume = ns.Widgets.Slider(p)
	p.volume:SetPoint("LEFT", p.menu, "RIGHT", 10, 0)
	p.volume:Wide(width - MENU_W - 10)
	p.volume:Range({ low = volumes[1], high = FULL, step = (FULL - volumes[1]) / (#volumes - 1),
		format = function(v) return Text("opt.sound.volume.value", ns.SnapVolume(v)) end })
	p.volume.OnPick = function(v) ns.PickVolume(p, v) end

	for _, part in ipairs({ p.menu, p.volume }) do
		part:HookScript("OnEnter", function() ShowTip(p) end)
		part:HookScript("OnLeave", HideTip)
	end
	return p
end

-- Bind a picker to a saved value (see the header for bind's fields) and
-- show it.
function ns.BindSoundPicker(p, bind)
	p.bind = bind
	pickers[p] = true
	Paint(p)
	return p
end

-- Free a picker for another row: it no longer reads or writes anything.
function ns.UnbindSoundPicker(p)
	p.bind = nil
	pickers[p] = nil
end

--------------------------------------------------------------------------------
-- A row of its own
--------------------------------------------------------------------------------

-- A row with the label at the left and a sound picker, its label as a search
-- tag. bind: as BindSoundPicker. Returns the row.
function ns.AddSoundRow(_, layout, bind)
	local row = ns.Form.CreateElementInitializer(
		{ name = bind.label, tooltip = bind.tip or Text("opt.sound.picker.tip"), sound = bind })
	layout:AddInitializer(row)
	return row
end
