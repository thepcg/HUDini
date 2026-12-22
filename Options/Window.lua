--[[--------------------------------------------------------------------------
	HUDini - Options: the window

	The window stands beside your real HUD, under it or over it, wherever
	there is more room, and your HUD is its menu: click a part of it and the
	window shows that part's rows (Stage.lua). Every change shows on the HUD
	at once.

		title bar   move your HUD, search, close
		tabs        My HUD, Alerts, Feed, Game frames, Extras
		pages       the pages of the tab you are on
		rows        in cards, in two columns; what is set once is under More
		foot        put this page back to its start

	It draws what Form.lua holds and knows no setting by name. Row frames are
	made once for each kind and used again.

	It is not a secure window, so it opens only out of a fight and hides
	itself when one starts; after the fight it is back where you were.
----------------------------------------------------------------------------]]

local _, ns = ...

local Text = ns.Text
local Theme, W, Form, Panel = ns.Theme, ns.Widgets, ns.Form, ns.Panel
local max, min = math.max, math.min

local WIDTH = 800
local PAD, GAP = 14, 10
local HEAD = 98        -- the title bar, the tabs and the pages
local FOOT = 36
local LEAST, MOST = 330, 440
local ROW, CARD_PAD, CARD_HEAD = 28, 10, 24
local INDENT = 16
local COLUMN = (WIDTH - 2 * PAD - GAP - 10) / 2

local Window = { WIDTH = WIDTH }
ns.OptionsWindow = Window

local win                 -- the frame, made at the first open
local tab, page           -- where you are
local query = ""          -- what the search box holds
local open = {}           -- the pages whose More part is open
local lastPage = {}       -- by tab
local shown = {}          -- the row frames in use
local pools = {}
local afterFight = false
local sureTimer = 0

function ns.OptionsShown() return win ~= nil and win:IsShown() end

--------------------------------------------------------------------------------
-- Tooltips
--------------------------------------------------------------------------------

local function ShowTip(owner, title, line)
	if not GameTooltip then return end
	GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
	GameTooltip:SetText(title or "", 1, 1, 1)
	if type(line) == "string" and line ~= "" then GameTooltip:AddLine(line, nil, nil, nil, true) end
	GameTooltip:Show()
end

local function HideTip() if GameTooltip then GameTooltip:Hide() end end

local Explain = W.Explain

--------------------------------------------------------------------------------
-- Row frames, one maker for each kind of row
--------------------------------------------------------------------------------

local Kinds = {}

-- A row: its name at the left, room for its control at the right. The whole
-- row answers the pointer, so its tooltip needs no aim.
local function NewRow(parent)
	local f = CreateFrame("Button", nil, parent)
	f:SetHeight(ROW)
	f.over = f:CreateTexture(nil, "BACKGROUND")
	f.over:SetAllPoints()
	f.over:SetColorTexture(unpack(Theme.rowOver))
	f.over:Hide()
	f.name = W.Text(f)
	function f.Point(on)
		f.over:SetShown(on)
		if on and f.row then ShowTip(f, f.row.data.name, f.row.data.tooltip) else HideTip() end
	end
	f:SetScript("OnEnter", function() f.Point(true) end)
	f:SetScript("OnLeave", function() f.Point(false) end)
	return f
end

-- Give a row its control. The pointer on the control is on the row too.
local function Give(f, control, width)
	f.control = control
	control:SetPoint("RIGHT", f, "RIGHT", 0, 0)
	control:HookScript("OnEnter", function() f.Point(true) end)
	control:HookScript("OnLeave", function() f.Point(false) end)
	f.room = width or control:GetWidth()
	return control
end

local function Write(f, value) f.row.data.setting:SetValue(value) end

-- locale: skip the kinds of row
function Kinds.switch(parent)
	local f = NewRow(parent)
	Give(f, W.Switch(f)).OnPick = function(on) Write(f, on) end
	-- The words are a target too.
	f:SetScript("OnClick", function() if f.control.live ~= false then f.control:Click() end end)
	f.aside = W.Text(f, "GameFontHighlightSmall", "RIGHT")
	f.aside:SetPoint("RIGHT", f.control, "LEFT", -8, 0)
	f.aside:SetTextColor(unpack(Theme.softText))
	function f.Read(row)
		f.control:Set(row.data.setting:GetValue())
		f.aside:SetText(row.data.aside and row.data.aside() or "")
	end
	return f
end

function Kinds.slider(parent)
	local f = NewRow(parent)
	local s = Give(f, W.Slider(f), W.WIDTH)
	s:Wide(W.WIDTH)
	s:ClearAllPoints()
	s:SetPoint("LEFT", f, "RIGHT", -W.WIDTH, 0)
	s.OnPick = function(v) Write(f, v) end
	function f.Bind(row) s:Range(row.data.range) end
	function f.Read(row) s:Set(row.data.setting:GetValue()) end
	return f
end

function Kinds.choice(parent)
	local f = NewRow(parent)
	local b = Give(f, W.Choice(f))
	b.Fill = function(root)
		local data = f.row.data
		local list = data.choices()
		if root.SetScrollMode then root:SetScrollMode(400) end
		for _, c in ipairs(list) do
			local entry = root:CreateRadio(c[2], function() return data.setting:GetValue() == c[1] end,
				function() data.setting:SetValue(c[1]) end, c[1])
			if entry and c[3] and entry.SetTooltip then
				entry:SetTooltip(function(tooltip)
					tooltip:SetText(c[2], 1, 1, 1)
					tooltip:AddLine(c[3], nil, nil, nil, true)
				end)
			end
			if entry and data.fontOf and entry.AddInitializer then
				entry:AddInitializer(function(button)
					if button.fontString then button.fontString:SetFontObject(data.fontOf(c[1])) end
				end)
			end
		end
	end
	function f.Read(row)
		local value = row.data.setting:GetValue()
		local label = tostring(value or "")
		for _, c in ipairs(row.data.choices()) do
			if c[1] == value then label = c[4] or c[2] end
		end
		b:Say(label)
	end
	return f
end

function Kinds.color(parent)
	local f = NewRow(parent)
	Give(f, W.Color(f)).OnPick = function() Panel.PickColor(f.row.data.setting) end
	function f.Read(row) f.control:Set(row.data.setting:GetValue()) end
	return f
end

function Kinds.text(parent)
	local f = NewRow(parent)
	Give(f, W.TextBox(f)).OnPick = function(text) f.row.data.textSetting:SetValue(text) end
	function f.Read(row)
		f.control.enterOnly = row.data.enterOnly
		f.control:Set(row.data.textSetting:GetValue())
	end
	return f
end

function Kinds.button(parent)
	local f = NewRow(parent)
	-- One that throws something away (sure) asks once more.
	local asks
	Give(f, W.Button(f)).OnPick = function()
		local row = f.row
		if row.data.sure and asks ~= row then
			asks = row
			f.control:Say(Text("opt.window.resetSure"))
			C_Timer.After(4, function()
				if asks ~= row then return end
				asks = nil
				if f.row == row then f.control:Say(row.data.buttonText) end
			end)
			return
		end
		asks = nil
		f.control:Say(row.data.buttonText)
		row.data.click()
	end
	function f.Read(row) f.control:Say(asks == row and Text("opt.window.resetSure") or row.data.buttonText) end
	return f
end

function Kinds.sound(parent)
	local f = NewRow(parent)
	local p = ns.CreateSoundPicker(f)
	p:SetPoint("RIGHT", f, "RIGHT", 0, 0)
	-- The list at the right, in line with the other rows' lists, and the
	-- volume before it: with the sound Off there is no volume, and no hole.
	p.menu:ClearAllPoints()
	p.menu:SetPoint("RIGHT")
	p.volume:ClearAllPoints()
	p.volume:SetPoint("LEFT")
	f.sound, f.room = p, p:GetWidth()
	function f.Bind(row) ns.BindSoundPicker(p, row.data.sound) end
	function f.Free() ns.UnbindSoundPicker(p) end
	function f.Read() ns.BindSoundPicker(p, f.row.data.sound) end
	return f
end

function Kinds.look(parent)
	local f = NewRow(parent)
	local b = Give(f, ns.CreateLookButton(f, W.WIDTH))
	function f.Bind(row)
		b:Show()
		ns.BindLookButton(b, row.data.look)
	end
	function f.Free() ns.UnbindLookButton(b) end
	return f
end

-- A spell: a glow, a timer bar with its look, a sound, each where its column
-- head stands (Spells.lua says which a kind has).
local COLUMNS = { glow = { 250, 60 }, bar = { 350, 110 }, sound = { 500, 232 } }

function Kinds.grid(parent)
	local f = NewRow(parent)
	f.room = 0
	f.nameRight = COLUMNS.glow[1] - 10
	for _, key in ipairs({ "glow", "bar" }) do
		local s = W.Switch(f)
		s:SetPoint("LEFT", f, "LEFT", COLUMNS[key][1], 0)
		s:HookScript("OnEnter", function()
			f.over:Show()
			local prefix = f.row.data.prefix
			ShowTip(s, Text(prefix .. "." .. key), Text(prefix .. "." .. key .. ".tip"))
		end)
		s:HookScript("OnLeave", function() f.Point(false) end)
		s.OnPick = function(on) f.row.data.grid[key]:SetValue(on) end
		f[key] = s
	end
	f.look = ns.CreateLookButton(f, 66)
	f.look:SetPoint("LEFT", f.bar, "RIGHT", 10, 0)
	f.sound = ns.CreateSoundPicker(f)
	f.sound:SetPoint("LEFT", f, "LEFT", COLUMNS.sound[1], 0)
	function f.Bind(row)
		local grid = row.data.grid
		f.glow:SetShown(grid.glow ~= nil)
		f.bar:SetShown(grid.bar ~= nil)
		f.look:SetShown(row.data.look ~= nil)
		f.sound:SetShown(row.data.soundBind ~= nil)
		if row.data.look then ns.BindLookButton(f.look, row.data.look) end
		if row.data.soundBind then ns.BindSoundPicker(f.sound, row.data.soundBind) end
	end
	function f.Free()
		ns.UnbindLookButton(f.look)
		ns.UnbindSoundPicker(f.sound)
	end
	function f.Read(row)
		local grid = row.data.grid
		if grid.glow then f.glow:Set(grid.glow:GetValue()) end
		if grid.bar then f.bar:Set(grid.bar:GetValue()) end
		if row.data.soundBind then ns.BindSoundPicker(f.sound, row.data.soundBind) end
	end
	return f
end

function Kinds.gridhead(parent)
	local f = NewRow(parent)
	f.room = 0
	for key, at in pairs(COLUMNS) do
		f[key] = W.Text(f, "GameFontDisableSmall")
		f[key]:SetPoint("LEFT", f, "LEFT", at[1], 0)
	end
	function f.Bind(row)
		for key in pairs(COLUMNS) do
			f[key]:SetText(row.data.columns[key] and Text(row.data.prefix .. "." .. key) or "")
		end
	end
	f:SetScript("OnEnter", nil)
	return f
end

function Kinds.note(parent)
	local f = NewRow(parent)
	f.name:SetWordWrap(true)
	f.name:SetFontObject("GameFontDisableSmall")
	f:SetScript("OnEnter", nil)
	return f
end

-- A card: the ground behind a group of rows, and the group's name.
function Kinds.card(parent)
	local f = CreateFrame("Button", nil, parent)
	f.ground = f:CreateTexture(nil, "BACKGROUND")
	f.ground:SetAllPoints()
	f.ground:SetColorTexture(unpack(Theme.card))
	f.edge = ns.SkinEdge(f, Theme.edgeSoft, 1, "BORDER")
	f.edge:SetAlpha(0.6)
	f.title = W.Text(f, "GameFontNormal")
	f.title:SetPoint("TOPLEFT", CARD_PAD, -6)
	f.arrow = W.Art(f, "Arrow", "ARTWORK", 12, 12) -- locale: skip a file name
	f.arrow:SetPoint("LEFT", f.title, "RIGHT", 6, -1)
	f.arrow:SetVertexColor(unpack(Theme.edge))
	f:SetScript("OnEnter", function()
		if f.click then f.edge:SetVertexColor(unpack(Theme.gold)) end
		if f.tip then ShowTip(f, f.title:GetText(), f.tip) end
	end)
	f:SetScript("OnLeave", function()
		f.edge:SetVertexColor(unpack(Theme.edgeSoft))
		HideTip()
	end)
	f:SetScript("OnClick", function()
		if f.click then
			W.Click()
			f.click()
		end
	end)
	return f
end
-- locale: end

local function Take(kind)
	pools[kind] = pools[kind] or {}
	local f = table.remove(pools[kind]) or Kinds[kind](win.canvas)
	f.kind = kind
	shown[#shown + 1] = f
	f:Show()
	return f
end

local function FreeAll()
	HideTip()
	for i = #shown, 1, -1 do
		local f = shown[i]
		if f.over and f.over.Hide then f.over:Hide() end
		-- A text box that still holds the keyboard saves now, while the row
		-- is there: hiding it would save too late.
		if f.control and f.control.ClearFocus then f.control:ClearFocus() end
		if f.Free then f.Free() end
		f.row = nil
		f:Hide()
		f:ClearAllPoints()
		table.insert(pools[f.kind], f)
		shown[i] = nil
	end
end

-- Rows that have no meaning now are left out (row.wanted): the packed
-- layout's, while the icons stand in rows. mix says which, so a change that
-- brings one draws the page again.
local mix = ""
local function Wanted(row) return not row.wanted or row.wanted() end
local function Mix()
	local out = {}
	for i, row in ipairs(page and page.rows or {}) do
		if row.wanted then out[#out + 1] = row.wanted() and i or 0 end
	end
	return table.concat(out, ",")
end

-- The value and the gray of one row, as they are now.
local function Paint(f)
	local row = f.row
	if not row then return end
	if f.Read then f.Read(row) end
	local live = row:IsLive()
	f.name:SetAlpha(live and 1 or W.GRAY + 0.12)
	if f.control and f.control.SetLive then f.control:SetLive(live) end
end

function Window.Repaint()
	if not ns.OptionsShown() then return end
	if Mix() ~= mix then return Window.Draw() end
	for _, f in ipairs(shown) do Paint(f) end
end

--------------------------------------------------------------------------------
-- A page's rows, in cards
--------------------------------------------------------------------------------

-- Cut rows into groups: { title, tooltip, rows }, and the ones folded away.
local function Groups(rows)
	local plain, folded = {}, {}
	local into, group = plain, nil
	for _, row in ipairs(rows) do
		if row.kind == "header" then
			if row.data.advanced then into = folded end
			local title = row.data.advanced and row.data.name == Text("opt.head.advanced") and "" or row.data.name
			group = { title = title, tip = row.data.tooltip, rows = {} }
			into[#into + 1] = group
		elseif Wanted(row) then
			if not group then
				group = { title = "", rows = {} }
				into[#into + 1] = group
			end
			group.rows[#group.rows + 1] = row
		end
	end
	return plain, folded
end

local LINE = 14 -- a line of a note
local function RowHeight(row) return row.lines and row.lines * LINE + 8 or ROW end

local function Height(group)
	local rows = 0
	for _, row in ipairs(group.rows) do rows = rows + RowHeight(row) end
	return rows + (group.title ~= "" and CARD_HEAD or 6) + (#group.rows > 0 and 6 or 2)
end

-- One long group becomes two, cut where no row hangs under the one above.
local function Halve(group)
	local rows, best = group.rows, nil
	for i = 2, #rows do
		if not rows[i].indent and (not best or math.abs(i - 1 - #rows / 2) < math.abs(best - 1 - #rows / 2)) then best = i end
	end
	if not best or #rows < 4 then return { group } end
	local a, b = { title = group.title, tip = group.tip, rows = {} }, { title = "", rows = {} }
	for i, row in ipairs(rows) do table.insert(i < best and a.rows or b.rows, row) end
	-- Side by side, their first rows stand on one line.
	if a.title ~= "" then b.title = " " end
	return { a, b }
end

local function IsWide(group)
	if group.found then return true end
	for _, row in ipairs(group.rows) do
		if row.kind == "grid" or row.kind == "gridhead" then return true end
	end
	return false
end

local function DrawCard(group, x, y, width)
	local card = Take("card") -- locale: skip a kind of row
	local high = Height(group)
	card:SetSize(width, high)
	card:SetPoint("TOPLEFT", win.canvas, "TOPLEFT", x, -y)
	card:SetFrameLevel(win.canvas:GetFrameLevel() + 1)
	card.title:SetText(group.title)
	card.tip, card.click = group.tip, group.click
	card.arrow:SetShown(group.click ~= nil)
	card.arrow:SetRotation(group.up and math.pi or 0)
	local top = group.title ~= "" and CARD_HEAD or 6
	-- A group whose rows all hang under something elsewhere hangs under its
	-- own title.
	local least = 9
	for _, row in ipairs(group.rows) do least = min(least, row.indent or 0) end
	for _, row in ipairs(group.rows) do
		local f = Take(row.kind)
		f.row = row
		f:SetFrameLevel(card:GetFrameLevel() + 2)
		f:SetSize(width - 2 * CARD_PAD, RowHeight(row))
		f:SetPoint("TOPLEFT", card, "TOPLEFT", CARD_PAD, -top)
		top = top + RowHeight(row)
		f.name:SetText(group.found and group.found[row] or row.data.name or "")
		f.name:ClearAllPoints()
		f.name:SetPoint("LEFT", f, "LEFT", (group.found and 0 or (row.indent or 0) - least) * INDENT, 0)
		if f.nameRight then
			f.name:SetPoint("RIGHT", f, "LEFT", f.nameRight, 0)
		else
			f.name:SetPoint("RIGHT", f, "RIGHT", -(f.room or 0) - 8, 0)
		end
		if f.Bind then f.Bind(row) end
		Paint(f)
	end
	return high
end

-- Draw groups from y down: each in the shorter column, a wide one across
-- both. Returns where they end.
local function DrawGroups(groups, y)
	if #groups == 1 and not IsWide(groups[1]) then groups = Halve(groups[1]) end
	local at = { y, y }
	for _, group in ipairs(groups) do
		if IsWide(group) then
			local top = max(at[1], at[2])
			at[1] = top + DrawCard(group, 0, top, 2 * COLUMN + GAP) + GAP
			at[2] = at[1]
		else
			local c = at[2] < at[1] and 2 or 1
			at[c] = at[c] + DrawCard(group, (c - 1) * (COLUMN + GAP), at[c], COLUMN) + GAP
		end
	end
	return max(at[1], at[2])
end

local function Count(groups)
	local n = 0
	for _, g in ipairs(groups) do n = n + #g.rows end
	return n
end

local function DrawPage()
	local plain, folded = Groups(page.rows)
	local y = DrawGroups(plain, 0)
	if Count(folded) > 0 then
		local isOpen = open[page.name]
		y = y + DrawCard({
			title = Text(isOpen and "opt.window.less" or "opt.window.more", Count(folded)), rows = {}, up = isOpen,
			click = function()
				open[page.name] = not open[page.name]
				Window.Draw()
			end,
		}, 0, y, 2 * COLUMN + GAP) + GAP
		if isOpen then y = DrawGroups(folded, y) end
	end
	return y
end

--------------------------------------------------------------------------------
-- Search
--------------------------------------------------------------------------------

-- The rows with these words in their name, their group's name or a tag,
-- each page's under the page's name.
function Window.Find(words)
	local groups = {}
	words = strtrim(words):lower()
	if words == "" then return groups end
	local seen = {} -- a setting with a row on two pages is found once
	for _, p in ipairs(Form.Pages()) do
		local group, head
		for _, row in ipairs(p.rows) do
			if row.kind == "header" then
				head = row.data.advanced and "" or row.data.name
			elseif row.kind ~= "gridhead" and row.kind ~= "note" and Wanted(row) then
				local all = (row.data.name or "") .. "\n" .. (row.data.longName or "") .. "\n" .. (head or "") .. "\n" .. table.concat(row.tags or {}, "\n")
				local setting = row.data.setting
				if all:lower():find(words, 1, true) and not (setting and seen[setting]) then
					if setting then seen[setting] = true end
					if not group then
						group = { title = Text(p.name), rows = {}, found = {}, click = function() Window.Go(p.name) end }
						groups[#groups + 1] = group
					end
					group.rows[#group.rows + 1] = row
					-- Out of its card, a row needs its card's name: "Interrupts:
					-- Sound". A spell's row and a look say it all themselves.
					local own = row.data.longName or row.data.name
					group.found[row] = not (row.data.longName or row.data.grid) and head and head ~= ""
						and Text("opt.window.found", head, own) or own
				end
			end
		end
	end
	return groups
end

--------------------------------------------------------------------------------
-- The frame
--------------------------------------------------------------------------------

local function Chips(list, make, x, y, names, chosen, click)
	for i, name in ipairs(names) do
		local b = list[i]
		if not b then
			b = make(win, 60)
			list[i] = b
		end
		b:Fit(Text(name))
		b:ClearAllPoints()
		b:SetPoint("TOPLEFT", win, "TOPLEFT", x, -y)
		b:Choose(name == chosen)
		b.OnPick = function() click(name) end
		b.key = name
		b:Show()
		x = x + b:GetWidth() + 6
	end
	for i = #names + 1, #list do list[i]:Hide() end
end

local function AskReset(asking)
	sureTimer = sureTimer + 1
	win.reset.sure = asking
	win.reset:Fit(Text(asking and "opt.window.resetSure" or "opt.window.reset"))
	if not asking then return end
	local mine = sureTimer
	C_Timer.After(4, function() if mine == sureTimer then AskReset(false) end end)
end

local function Build()
	win = CreateFrame("Frame", "HUDiniOptions", UIParent)
	win:SetSize(WIDTH, LEAST)
	win:SetFrameStrata("HIGH")
	win:SetToplevel(true)
	win:SetClampedToScreen(true)
	win:EnableMouse(true)
	win:SetMovable(true)
	win:Hide()
	ns.SkinPlate(win)
	tinsert(UISpecialFrames, "HUDiniOptions")
	Window.frame = win

	local bar = CreateFrame("Frame", nil, win)
	bar:SetPoint("TOPLEFT")
	bar:SetPoint("TOPRIGHT")
	bar:SetHeight(36)
	bar:EnableMouse(true)
	bar:RegisterForDrag("LeftButton")
	bar:SetScript("OnDragStart", function() win:StartMoving() end)
	bar:SetScript("OnDragStop", function()
		win:StopMovingOrSizing()
		win:SetUserPlaced(false) -- the next open puts it beside the HUD again
		Window.dragged = true
	end)
	win.title = W.Text(bar, "GameFontNormalLarge")
	win.title:SetPoint("LEFT", PAD, 0)
	win.title:SetText("HUDini") -- locale: skip a name

	local close = W.Cross(bar)
	close:SetPoint("RIGHT", -8, 0)
	close:SetScript("OnClick", function() win:Hide() end)
	Explain(close, "opt.window.close")
	win.close = close

	win.search = W.TextBox(bar, 190)
	win.search:SetPoint("RIGHT", close, "LEFT", -8, 0)
	win.search.hint = W.Text(win.search, "GameFontDisableSmall")
	win.search.hint:SetPoint("LEFT", 8, 0)
	win.search.hint:SetText(Text("opt.window.search"))
	win.search:SetScript("OnTextChanged", function(self)
		local words = self:GetText() or ""
		self.hint:SetShown(words == "")
		if words ~= query then
			query = words
			Window.Draw(true)
		end
	end)
	win.search:SetScript("OnEscapePressed", function(self)
		self:SetText("")
		self:ClearFocus()
	end)
	win.search:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
	win.search:SetScript("OnEditFocusLost", nil)

	win.move = W.Button(bar, 60, function() Window.MoveHUD() end)
	win.move:Fit(Text("opt.window.move"))
	win.move:SetPoint("RIGHT", win.search, "LEFT", -8, 0)
	Explain(win.move, "opt.window.move", "opt.window.move.tip")

	win.tabs, win.chips = {}, {}
	win.line = ns.SkinLine(win)
	win.line:SetPoint("TOPLEFT", PAD, -63)
	win.line:SetPoint("TOPRIGHT", -PAD, -63)

	-- The rows. A wheel or the thin bar at the right scrolls them.
	local scroll = CreateFrame("ScrollFrame", nil, win)
	scroll:SetPoint("TOPLEFT", PAD, -HEAD)
	scroll:SetPoint("BOTTOMRIGHT", -PAD, FOOT)
	win.canvas = CreateFrame("Frame", nil, scroll)
	win.canvas:SetSize(2 * COLUMN + GAP, 10)
	scroll:SetScrollChild(win.canvas)
	win.scroll = scroll
	win.rail = scroll:CreateTexture(nil, "BACKGROUND")
	win.rail:SetColorTexture(unpack(Theme.track))
	win.rail:SetWidth(4)
	win.rail:SetPoint("TOPRIGHT")
	win.rail:SetPoint("BOTTOMRIGHT")
	local grip = CreateFrame("Button", nil, scroll)
	grip:SetWidth(8)
	grip.bar = grip:CreateTexture(nil, "ARTWORK")
	grip.bar:SetPoint("TOPRIGHT")
	grip.bar:SetPoint("BOTTOMRIGHT")
	grip.bar:SetWidth(4)
	grip.bar:SetColorTexture(unpack(Theme.edge))
	win.grip = grip
	grip:SetScript("OnMouseDown", function(self)
		local _, y = GetCursorPosition()
		self.from, self.at = y / win:GetEffectiveScale(), win.offset or 0
		self:SetScript("OnUpdate", function()
			local _, now = GetCursorPosition()
			local room = scroll:GetHeight() - self:GetHeight()
			if room > 0 then
				Window.Scroll(self.at + (self.from - now / win:GetEffectiveScale()) / room * win.range)
			end
		end)
	end)
	grip:SetScript("OnMouseUp", function(self) self:SetScript("OnUpdate", nil) end)
	grip:SetScript("OnHide", function(self) self:SetScript("OnUpdate", nil) end)
	win:EnableMouseWheel(true)
	win:SetScript("OnMouseWheel", function(_, way) Window.Scroll((win.offset or 0) - way * 2 * ROW) end)

	win.empty = W.Text(win, "GameFontDisable", "CENTER")
	win.empty:SetPoint("TOP", scroll, "TOP", 0, -30)

	win.reset = W.Button(win, 60)
	win.reset:SetPoint("BOTTOMLEFT", PAD, 8)
	win.reset.OnPick = function(self)
		if not self.sure then return AskReset(true) end
		AskReset(false)
		Form.ResetPage(page)
	end
	Explain(win.reset, "opt.window.reset", "opt.window.reset.tip")
	win.try = W.Button(win, 60)
	win.try:SetPoint("BOTTOMRIGHT", -PAD, 8)
	win.hint = W.Text(win, "GameFontHighlightSmall", "CENTER")
	win.hint:SetTextColor(unpack(Theme.softText))
	win.hint:SetPoint("LEFT", win.reset, "RIGHT", 10, 0)
	win.hint:SetPoint("RIGHT", win.try, "LEFT", -10, 0)
	win.hint:SetText(Text("opt.window.hint"))

	win:SetScript("OnShow", function() ns.Fire("OPTIONS", true) end)
	win:SetScript("OnHide", function()
		HideTip()
		AskReset(false)
		win.search:ClearFocus()
		Window.dragged = false
		ns.Fire("OPTIONS", false)
	end)
end

function Window.Scroll(to)
	local view = win.scroll:GetHeight()
	win.range = max(0, win.canvas:GetHeight() - view)
	win.offset = min(win.range, max(0, to or 0))
	win.scroll:SetVerticalScroll(win.offset)
	local more = win.range > 0
	win.rail:SetShown(more)
	win.grip:SetShown(more)
	if more then
		local high = max(24, view * view / win.canvas:GetHeight())
		win.grip:SetHeight(high)
		win.grip:ClearAllPoints()
		win.grip:SetPoint("TOPRIGHT", win.scroll, "TOPRIGHT", 0, -(view - high) * win.offset / win.range)
	end
end

-- Draw the page, or what the search found. top: from its first row.
function Window.Draw(top)
	if not win then return end
	FreeAll()
	local found = strtrim(query) ~= ""
	local tabs, names = {}, {}
	for i, t in ipairs(Panel.TABS) do tabs[i] = t.name end
	Chips(win.tabs, W.Tab, PAD - 8, 37, tabs, not found and tab.name or nil, function(name) Window.GoTab(name) end)
	if not found then
		for i, p in ipairs(Form.Pages(tab.name)) do names[i] = p.name end
	end
	-- A tab of one page needs no page button.
	Chips(win.chips, W.Page, PAD, 69, #names > 1 and names or {}, page.name, function(name) Window.Go(name) end)

	local high
	if found then
		local groups = Window.Find(query)
		high = DrawGroups(groups, 0)
		win.empty:SetText(#groups == 0 and Text("opt.window.none", strtrim(query)) or "")
	else
		high = DrawPage()
		win.empty:SetText("")
	end
	mix = Mix()
	win.canvas:SetHeight(max(10, high - GAP + 1))
	win.reset:SetShown(not found)
	win.hint:SetShown(tab.name == Panel.TABS[1].name)
	AskReset(false)
	win.try:SetShown(not found and tab.try ~= nil)
	if tab.try then
		win.try:Fit(Text(tab.try))
		win.try.OnPick = tab.run
	end
	win.scroll:ClearAllPoints()
	win.scroll:SetPoint("TOPLEFT", PAD, -(#names > 1 and HEAD or 72))
	win.scroll:SetPoint("BOTTOMRIGHT", -PAD, FOOT)
	Window.Scroll(top and 0 or win.offset or 0)
	ns.Fire("OPTIONS_PAGE", not found and page or nil)
end

-- Go to a page by its name (page.you), or to a tab: the page you left it on.
function Window.Go(name)
	local p = Form.FindPage(name)
	if not p then return end
	page = p
	for _, t in ipairs(Panel.TABS) do
		if t.name == p.tab then tab = t end
	end
	lastPage[tab.name] = p.name
	if win and query ~= "" then
		query = ""
		win.search:SetText("")
	end
	Window.Draw(true)
end

function Window.GoTab(name)
	local pages = Form.Pages(name)
	Window.Go(lastPage[name] or pages[1].name)
end

function Window.Page() return page and page.name end

--------------------------------------------------------------------------------
-- Where it stands
--------------------------------------------------------------------------------

-- Beside the HUD, on the side with more room, and as high as that room lets
-- it be. Where it is dragged, it stays until it closes.
function Window.Place()
	if not win or Window.dragged then return end
	ns.Stage.Beside(win, LEAST, MOST)
	Window.Scroll(win.offset or 0)
end

--------------------------------------------------------------------------------
-- Open and close
--------------------------------------------------------------------------------

function Window.Open(name)
	if not win then Build() end
	-- Spells learned since the last open get their rows (TICK-0162).
	ns.AddMoreSpellRows()
	win:Show()
	if name or not page then Window.Go(name or Panel.FIRST_PAGE) else Window.Draw() end
	Window.Place()
	return true
end

function Window.Close() if win then win:Hide() end end

-- Off to move the HUD: the window steps aside, and Done brings it back.
function Window.MoveHUD()
	local back = page and page.name
	Window.Close()
	ns.Stage.Move(function() Window.Open(back) end)
end

-- A change anywhere may gray a row, or change what it shows. Many come at
-- once (a preset, Put this page back), so the look is one, on the next frame.
local queued = false
local function RepaintSoon()
	if queued or not ns.OptionsShown() then return end
	queued = true
	C_Timer.After(0, function()
		queued = false
		Window.Repaint()
	end)
end
Form.OnAnyChange(RepaintSoon)
for _, hook in ipairs({ "COLOR", "LOOKS", "APPLY", "SAVED" }) do ns.On(hook, RepaintSoon) end

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_REGEN_DISABLED")
events:RegisterEvent("PLAYER_REGEN_ENABLED")
events:SetScript("OnEvent", function(_, event)
	if event == "PLAYER_REGEN_DISABLED" then
		afterFight = ns.OptionsShown()
		Window.Close()
	elseif afterFight then
		afterFight = false
		Window.Open()
	end
end)
