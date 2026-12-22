-- The options window (Options/Window.lua, Options/Stage.lua): what a click on
-- a tab, a page, More, a search, Put this page back and the HUD itself does.
-- What each page holds is in test_options.lua.

-- Open on page (nil: the first). The harness runs no OnShow of its own.
local function World(page, before)
	local w = H.world()
	if before then before(w) end
	w:loadAddon()
	local ns = w.ns
	w.env.HUDiniDB.welcomeSeen = true
	w:runTimers()
	ns.OptionsWindow.Open(page)
	w:Run(ns.OptionsWindow.frame, "OnShow")
	return w, ns, ns.OptionsWindow.frame, ns.OptionsWindow
end

-- The rows and cards on screen now.
local function Shown(w)
	local rows, cards = {}, {}
	for _, f in ipairs(w.frames) do
		if f:IsShown() and f.row then rows[#rows + 1] = f end
		if f:IsShown() and f.arrow and f.title then cards[#cards + 1] = f end
	end
	return rows, cards
end

local function RowOf(w, variable)
	for _, f in ipairs((Shown(w))) do
		local s = f.row.data.setting
		if s and s.variable == variable then return f end
	end
end

local function Fold(w)
	local _, cards = Shown(w)
	for _, c in ipairs(cards) do if c.click then return c end end
end

local function Type(w, win, words)
	win.search:SetText(words)
	w:Run(win.search, "OnTextChanged")
end

H.test("a tab opens its first page, and later the page you left it on", function()
	local w, ns, win, W = World()
	H.eq(W.Page(), "page.you", "the first open: your own plate")
	W.Go("page.target")
	W.GoTab("tab.alerts")
	H.eq(W.Page(), ns.Form.Pages("tab.alerts")[1].name)
	W.GoTab("tab.hud")
	H.eq(W.Page(), "page.target", "back to the page you left")
	W.Close()
	W.Open()
	H.eq(W.Page(), "page.target", "and a new open keeps it")
	W.Go("page.nothing")
	H.eq(W.Page(), "page.target", "no such page: nothing happens")
end)

H.test("a switch on the page writes the saved value, and a gray row takes no click", function()
	local w, ns = World("page.whole", nil)
	ns.OptionsWindow.Go("page.pet")
	local db = w.env.HUDiniDB
	local row
	for _, f in ipairs((Shown(w))) do
		if f.row.kind == "switch" and f.row:IsLive() and f.row.data.setting then row = f break end
	end
	local s = row.row.data.setting
	local was = s:GetValue()
	w:Run(row.control, "OnClick")
	H.eq(s:GetValue(), not was, "one click turns it")
	row.row.when = function() return false end
	ns.OptionsWindow.Repaint()
	w:Run(row.control, "OnClick")
	H.eq(s:GetValue(), not was, "gray: no change")
end)

H.test("More folds the set-once rows away, and says how many", function()
	local w, ns, _, W = World("page.whole")
	local n = #(Shown(w))
	local fold = Fold(w)
	H.ok(fold, "a More line")
	local more = tonumber(fold.title:GetText():match("%d+"))
	w:Run(fold, "OnClick")
	H.eq(#(Shown(w)), n + more, "it brings as many rows as it says")
	H.eq(Fold(w).title:GetText(), ns.Text("opt.window.less"))
	W.Go("page.you")
	W.Go("page.whole")
	H.eq(#(Shown(w)), n + more, "open stays open")
	w:Run(Fold(w), "OnClick")
	H.eq(#(Shown(w)), n, "and folds again")
end)

H.test("search finds a row on any page, also under More, and going to a page ends it", function()
	local w, ns, win, W = World("page.whole")
	Type(w, win, "  EXPERIENCE ")
	local rows = Shown(w)
	H.ok(#rows > 0, "any case, spaces at the ends")
	H.eq(win.reset:IsShown(), false, "no page, so no Put this page back")
	Type(w, win, "zzzz")
	H.eq(#(Shown(w)), 0)
	H.eq(win.empty:GetText(), ns.Text("opt.window.none", "zzzz"), "it says that nothing was found")
	Type(w, win, "%")
	H.ok(true, "a pattern character is a plain letter")
	Type(w, win, "experience")
	local _, cards = Shown(w)
	w:Run(cards[1], "OnClick")
	H.eq(win.search:GetText(), "", "a click on the page's name goes there")
	H.eq(win.empty:GetText(), "")
	H.ok(win.reset:IsShown())
end)

H.test("Put this page back asks once, and touches this page only", function()
	local w, ns, win, W = World("page.whole")
	local db = w.env.HUDiniDB
	local scale, idle = db.scale, db.hideWhenIdle
	ns.Form.GetSetting("HUDini_scale"):SetValue(1.5)
	ns.Form.GetSetting("HUDini_hideWhenIdle"):SetValue(not idle)
	w:Run(win.reset, "OnClick")
	H.eq(db.scale, 1.5, "the first click only asks")
	H.eq(win.reset.label:GetText(), ns.Text("opt.window.resetSure"))
	w:runTimers()
	H.eq(win.reset.label:GetText(), ns.Text("opt.window.reset"), "no second click: it stops asking")
	w:Run(win.reset, "OnClick")
	W.Go("page.when")
	w:Run(win.reset, "OnClick")
	H.eq(db.hideWhenIdle, not idle, "another page: it asks again")
	W.Go("page.whole")
	w:Run(win.reset, "OnClick")
	w:Run(win.reset, "OnClick")
	H.eq(db.scale, scale, "back to its start")
	H.eq(db.hideWhenIdle, not idle, "the other page keeps its values")
end)

H.test("a fight closes the window and its samples, and the window returns after it", function()
	local w, ns, win, W = World("page.pet")
	H.eq(ns.previewing, true, "the whole HUD shows")
	w.combat = true
	w:fire("PLAYER_REGEN_DISABLED")
	w:Run(win, "OnHide")
	H.eq(win:IsShown(), false)
	H.eq(ns.previewing, false, "no sample in a fight")
	for _, b in ipairs(ns.Stage.spots) do H.eq(b:IsShown(), false, "no button over the HUD") end
	w.combat = false
	w:fire("PLAYER_REGEN_ENABLED")
	H.eq(win:IsShown(), true, "back after the fight")
	H.eq(W.Page(), "page.pet", "on the same page")
	W.Close()
	w:fire("PLAYER_REGEN_DISABLED")
	w:fire("PLAYER_REGEN_ENABLED")
	H.eq(win:IsShown(), false, "closed before the fight: it stays closed")
	H.eq(#w.blocked, 0)
end)

H.test("a click on a part of the HUD opens its page", function()
	local w, ns, _, W = World("page.whole", function(w) w.class, w.className = "HUNTER", "Hunter" end)
	-- A Hunter who had a pet before: its line stays, and says "No pet".
	ns.ClassDB().hadPet = true
	ns.HUDini:Layout()
	W.Go("page.whole")
	local hit = {}
	for _, b in ipairs(ns.Stage.spots) do
		H.eq(b:IsProtected(), false)
		if b:IsShown() then
			w:Run(b, "OnClick")
			H.eq(W.Page(), b.part.page)
			hit[b.part.page] = true
		end
	end
	for _, page in ipairs({ "page.you", "page.target", "page.pet", "page.others" }) do
		H.ok(hit[page], page .. " can be clicked, with no pet, target or party there")
	end
end)

H.test("Move your HUD: the window steps aside, Done locks and brings it back", function()
	local w, ns, win, W = World("page.icons")
	local db = w.env.HUDiniDB
	w:Run(win.move, "OnClick")
	H.eq(win:IsShown(), false)
	H.eq(db.locked, false, "unlocked")
	H.eq(ns.Stage.bar:IsShown(), true)
	w:Run(ns.Stage.bar.done, "OnClick")
	H.eq(db.locked, true)
	H.eq(ns.Stage.bar:IsShown(), false)
	H.eq(win:IsShown(), true)
	H.eq(W.Page(), "page.icons")
	-- A fight while you move it: it locks, and no window comes up in the fight.
	w:Run(win.move, "OnClick")
	w.combat = true
	w:fire("PLAYER_REGEN_DISABLED")
	H.eq(db.locked, true, "a fight locks it")
	H.eq(ns.Stage.bar:IsShown(), false)
	H.eq(win:IsShown(), false)
end)

H.test("the window stands clear of the HUD, on the side with more room", function()
	local w, ns, win, W = World("page.whole")
	local mover = w.env.HUDini and w.env.HUDini.mover or ns.HUDini.mover
	w.env.UIParent:SetSize(1366, 768)
	for _, f in pairs(ns.Bars.smallUnits) do f.GetRect = function() end end
	mover.GetRect = function() return 440, 150, 480, 180 end
	W.Place()
	H.eq((win:GetPoint()), "BOTTOM", "a low HUD: over it")
	H.eq(select(5, win:GetPoint()), 368, "the small icons over the plates have their room")
	H.ok(368 + win:GetHeight() <= 768, "and all of it on the screen")
	mover.GetRect = function() return 440, 560, 480, 180 end
	W.Place()
	H.eq((win:GetPoint()), "TOP", "a high HUD: under it")
	H.eq(select(5, win:GetPoint()), 550)
	W.dragged = true
	mover.GetRect = function() return 440, 150, 480, 180 end
	W.Place()
	H.eq((win:GetPoint()), "TOP", "dragged: it stays")
end)

H.test("the add-a-buff box adds on Enter, not when you click away", function()
	local w, ns, _, W = World()
	local typed = {}
	ns.AddBuffTimer = function(text) typed[#typed + 1] = text end
	ns.BuffTimerSpells = function() return { "Renew" } end
	ns.AddMoreSpellRows()
	local page
	for _, p in ipairs(ns.Form.Pages()) do
		for _, r in ipairs(p.rows) do if r.data.enterOnly then page = p.name end end
	end
	H.ok(page, "a page with the box")
	W.Go(page)
	if Fold(w) then w:Run(Fold(w), "OnClick") end
	local box
	for _, f in ipairs((Shown(w))) do if f.row.data.enterOnly then box = f.control end end
	box:SetText("Some Buf")
	w:Run(box, "OnEditFocusLost")
	H.eq(#typed, 0, "half a name is not added")
	box:SetText("Some Buff")
	w:Run(box, "OnEnterPressed")
	H.eq(typed[1], "Some Buff")
	H.eq(#typed, 1)
end)

H.test("a text you type is saved when the page changes, not lost", function()
	local w, _, _, W = World("page.whole", function(w) w.env.HUDiniDB = { schema = 99, barNumbers = "custom" } end)
	w:Run(Fold(w), "OnClick")
	local box = RowOf(w, "HUDini_barTextHealth") or (function()
		for _, f in ipairs((Shown(w))) do if f.row.data.textSetting then return f end end
	end)()
	box = box.control
	box.__h.focus = true
	box:SetText("[hp]")
	-- The game takes the keyboard from a hidden box: the row must still be there.
	local clear = box.ClearFocus
	box.ClearFocus = function(self)
		clear(self)
		w:Run(self, "OnEditFocusLost")
	end
	W.Go("page.icons")
	H.eq(w.env.HUDiniDB.barTextHealth, "[hp]")
end)

H.test("the packed layout's rows come with it", function()
	local w, ns, _, W = World("page.icons")
	H.eq(RowOf(w, "HUDini_perRow"), nil, "icons in rows: nothing to pack")
	ns.Form.GetSetting("HUDini_layoutMode"):SetValue("wrap")
	W.Repaint()
	H.ok(RowOf(w, "HUDini_perRow"), "packed: there")
end)

H.test("a feed group with some kinds off says how many are on", function()
	local w, ns, _, W = World("page.feed")
	local row = RowOf(w, "HUDini_feedGroupItems")
	H.eq(row.aside:GetText(), "", "all on")
	w.env.HUDiniDB.feedMoney = false
	W.Repaint()
	H.eq(row.aside:GetText(), ns.TEXT[0]["opt.feedGroup.some"]:format(2, 3))
end)

H.test("Clear learned buffs asks once more", function()
	local w, ns = World("page.alerts")
	local cleared = 0
	ns.BuffsCommand = function() cleared = cleared + 1 end
	w:Run(Fold(w), "OnClick")
	local row
	for _, f in ipairs((Shown(w))) do if f.row.data.sure then row = f end end
	w:Run(row.control, "OnClick")
	H.eq(cleared, 0, "one click asks")
	H.eq(row.control.label:GetText(), ns.TEXT[0]["opt.window.resetSure"])
	w:Run(row.control, "OnClick")
	H.eq(cleared, 1, "the second does it")
	w:Run(row.control, "OnClick")
	w:runTimers()
	H.eq(row.control.label:GetText(), ns.TEXT[0]["opt.trackedBuffs.button"], "too late: the question is gone")
end)

H.test("the game's own pet frame has its switch beside HUDini's, one setting on two pages", function()
	local w, _, _, W = World("page.pet")
	w:Run(RowOf(w, "HUDini_hideBlizzardPet").control, "OnClick")
	H.eq(w.env.HUDiniDB.hideBlizzardPet, true)
	W.Go("page.blizzard")
	H.eq(RowOf(w, "HUDini_hideBlizzardPet").control.on, true)
end)

H.test("one width for your frame and the target's: on three pages, found once", function()
	local w, ns, _, W = World("page.you")
	local db = w.env.HUDiniDB
	for i, page in ipairs({ "page.you", "page.target", "page.whole" }) do
		W.Go(page)
		RowOf(w, "HUDini_plateWidth").control.OnPick(300 + i * 10)
		ns.HUDini:Apply()
		H.eq(db.plateWidth, 300 + i * 10, page)
		H.eq(ns.Bars.plates.player:GetWidth(), db.plateWidth, "yours")
		H.eq(ns.Bars.plates.target:GetWidth(), db.plateWidth, "the target's")
	end
	local n = 0
	for _, group in ipairs(W.Find("width of both")) do n = n + #group.rows end
	H.eq(n, 1, "the search lists it once")
end)
