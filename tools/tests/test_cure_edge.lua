-- The red edge on a debuff on you that you can remove now (TICK-0268).
-- The game draws it: each icon in the row right of your health bar gets an
-- edge texture through the icon's AddDispelTypeTexture, with a map from
-- debuff type to the edge (the CustomAsset style). HUDini says only which
-- types are in the map: your class's dispel types whose spell you (or your
-- pet) know, while Dispel alert is on. The game looks up each aura's type
-- itself, a type a fight hides too. While your auras are secret the game
-- closes each icon to HUDini, so the map changes only while they read. How
-- the edge looks, and that the game draws it in a fight, needs DK's play.

local IDS = {
	["Cure Poison"] = 526, ["Cure Disease"] = 2870, ["Stoneform"] = 20594,
}
local CUSTOM_ASSET = 4

local Icon -- a fake icon, below

-- A Shaman. o.known: the spell names you know (Cure Poison and Cure
-- Disease by default). o.race: UnitRace's second value. o.noStyle: the
-- client has no CustomAsset style. o.auraSecret: your auras are secret at
-- login. w.auraSecret: the game says your auras
-- are secret (C_Secrets.ShouldAurasBeSecret); in a fight (w.combat) or
-- then, each icon refuses HUDini, and w.refused counts the tries. w.pet: the spell names
-- your pet knows. w.raid: the debuffs the HARMFUL|RAID filter lists, for
-- the dispel voice (Alerts.lua). w.played: the sounds played.
local function World(o)
	o = o or {}
	local w = H.world()
	local env = w.env
	w.class, w.className = "SHAMAN", "Shaman"
	w.secret = {}
	w.known = {}
	for _, name in ipairs(o.known or { "Cure Poison", "Cure Disease" }) do w.known[IDS[name]] = true end
	w.containers = {}
	w.auraSecret, w.refused = o.auraSecret or false, 0
	env.C_Secrets = { ShouldAurasBeSecret = function() return w.auraSecret end }
	env.issecretvalue = function(v) return v ~= nil and w.secret[v] == true end
	env.AnchorUtil = { FlowDirection = { Right = "RIGHT", Left = "LEFT", Up = "UP", Down = "DOWN" } }
	if not o.noStyle then
		env.Enum.CustomAuraButtonDispelTypeTextureStyle = { Border = 0, BorderWithIcon = 1, Icon = 2,
			PreserveAsset = 3, CustomAsset = CUSTOM_ASSET }
	end
	-- The harness's CreateColor is a fake with every method; the edge's
	-- color keeps its numbers for the tests.
	local color = env.CreateColor
	env.CreateColor = function(r, g, b, a)
		local c = color(r, g, b, a)
		rawset(c, "r", r) rawset(c, "g", g) rawset(c, "b", b) rawset(c, "a", a)
		return c
	end
	env.UnitRace = function() return o.race or "Orc", o.race or "Orc", 2 end
	env.C_Spell.GetSpellInfo = function(name)
		if IDS[name] then return { spellID = IDS[name] } end
	end
	env.C_Spell.GetSpellName = function(id)
		for name, n in pairs(IDS) do
			if n == id then return name end
		end
	end
	env.IsPlayerSpell = function(id) return w.known[id] == true end
	w.pet, w.raid, w.played = {}, {}, {}
	env.IsSpellKnown = function(id, pet)
		if not pet then return w.known[id] == true end
		for _, name in ipairs(w.pet) do
			if IDS[name] == id then return true end
		end
		return false
	end
	-- The edge reads no aura: every read from TargetDebuffs.lua is counted
	-- (other parts of HUDini read auras for their own work).
	w.auraReads = 0
	local function Count()
		if debug.traceback():find("TargetDebuffs.lua", 1, true) then w.auraReads = w.auraReads + 1 end
	end
	for _, name in ipairs({ "GetAuraDataByIndex", "GetAuraDataBySpellName", "GetPlayerAuraBySpellID",
			"GetAuraDataByAuraInstanceID", "GetAuraDispelTypeColor", "GetUnitAuras" }) do
		env.C_UnitAuras[name] = Count
	end
	-- The dispel voice's look (Alerts.lua) reads the RAID list.
	env.C_UnitAuras.GetAuraDataByIndex = function(unit, i, filter)
		Count()
		if unit == "player" and filter == "HARMFUL|RAID" then return w.raid[i] end
	end
	env.UnitAura, env.UnitDebuff = Count, Count
	local make = env.CreateFrame
	env.CreateFrame = function(kind, name, parent, template)
		if kind ~= "AuraContainer" then return make(kind, name, parent, template) end
		local f = w:Frame(name, parent, { protected = true })
		local seen = { calls = {} }
		f.seen = seen
		rawset(f, "SetEnabled", function(_, v) seen.enabled = v end)
		-- The game makes the first 10 icons at once, inside AddAuraGroup
		-- (CustomAuraContainer.lua:301-303; FrameCreationBatchSize,
		-- AuraContainerShared.lua:104, whatever maxFrameCount says). It
		-- dresses each, then locks it (AuraContainerFrameProviders.lua:75-90).
		f.icons = {}
		rawset(f, "AddAuraGroup", function(_, _, filter, opts)
			seen.filter, seen.opts = filter, opts
			for i = 1, 10 do
				f.icons[i] = Icon(w)
				opts.initializeFrame(f.icons[i])
				f.icons[i].locked = true
			end
		end)
		rawset(f, "SetUnit", function(_, unit) seen.unit = unit end)
		rawset(f, "UpdateAllAuras", function() end)
		w.containers[#w.containers + 1] = f
		return f
	end
	local ns = w:loadAddon()
	ns.RegisterClass("SHAMAN", { dispel = { Poison = "Cure Poison", Disease = "Cure Disease" } })
	local db = env.HUDiniDB
	db.warnDispel, db.warnRacial = true, true
	ns.SetClassAlertSound("soundPoison", "voicePoison")
	ns.SetClassAlertSound("soundDisease", "voiceWarning")
	ns.PlaySoundChoice = function(saved, default)
		local c = ns.SoundChoice(saved, default)
		w.played[#w.played + 1] = c and c.key or "?"
		return c and c.key
	end
	return w, ns
end

-- A fake icon, as the game's row gives it: it keeps the textures added
-- with their options, as CustomAuraButton.lua does (once each; a second
-- add of the same texture is an error there). Once dressed it is locked:
-- in a fight, or while your auras are secret, it refuses HUDini
-- (DenyTaintedAccessWhenAurasAreSecret). While it is dressed it never does.
function Icon(w)
	local b = w:Frame(nil, w.env.UIParent, { mouse = true })
	b.layers, b.dispel, b.adds = {}, {}, 0
	local function Refuse()
		if b.locked and (w.combat or w.auraSecret or w.closedUnseen) then
			w.refused = w.refused + 1
			error("access denied: auras are secret")
		end
	end
	local create = b.CreateTexture
	rawset(b, "CreateTexture", function(self, name, layer)
		Refuse()
		local t = create(self, name, layer)
		self.layers[t] = layer
		return t
	end)
	rawset(b, "AddDispelTypeTexture", function(self, t, opts)
		Refuse()
		if w.addRefused then
			w.refused = w.refused + 1
			error("access denied: auras are secret")
		end
		for _, e in ipairs(self.dispel) do
			if e.t == t then error("Display element has already been added.") end
		end
		H.eq(t:GetParent(), self, "the texture is the icon's own")
		self.dispel[#self.dispel + 1] = { t = t, opts = opts }
		self.adds = self.adds + 1
	end)
	rawset(b, "RemoveDispelTypeTexture", function(self, t)
		Refuse()
		for i, e in ipairs(self.dispel) do
			if e.t == t then table.remove(self.dispel, i) return end
		end
	end)
	return b
end

-- The body's OnShow and OnHide hooks, as the game runs them when the HUD
-- shows and hides (the fake frames run none).
local function BodyHooks(ns, what)
	local body = ns.HUDini.body
	for _, hook in ipairs(body.__h.hooks[what] or {}) do hook(body) end
end

local function Dress(w, ns, row)
	local b = Icon(w)
	;(row or ns.PlayerDebuffRow()).seen.opts.initializeFrame(b)
	b.locked = true
	return b
end

-- What the game draws on the icon for an aura of this type (nil: no type),
-- as CustomAuraButton.lua does with the options: nothing for a debuff with
-- no type unless asked, nothing for a type the map leaves out, else the
-- asset in the map's color. The game knows the type in a fight too.
local function Draws(b, dispelName)
	local e = b.dispel[1]
	if not e then return nil end
	local o = e.opts
	if o.style ~= CUSTOM_ASSET then return "style " .. tostring(o.style) end
	if dispelName == nil and not o.showWithoutDispelType then return nil end
	local key = dispelName or "None"
	local asset = o.customDispelAssetMap and o.customDispelAssetMap[key]
	if not asset then return nil end
	local c = o.customDispelColorMap and o.customDispelColorMap[key]
	return asset.asset .. (c and (" %.2f,%.2f,%.2f,%g"):format(c.r, c.g, c.b, c.a) or " no color")
end

local RED = "Interface\\Buttons\\WHITE8X8 0.85,0.15,0.10,1"

H.test("a Shaman with Cure Poison: a poison gets the red edge, a curse and Dazed none", function()
	local w, ns = World()
	local b = Dress(w, ns)
	H.eq(#b.dispel, 1, "one edge texture, added to the icon")
	H.eq(b.dispel[1].opts.style, CUSTOM_ASSET, "the map style")
	H.eq(b.dispel[1].opts.showWhenHarmful, true, "on debuffs")
	H.ok(not b.dispel[1].opts.showWithoutDispelType, "not on a debuff with no type")
	H.ok(not b.dispel[1].opts.showAlways, "never on every aura")
	H.eq(Draws(b, "Poison"), RED, "a poison: the red edge")
	H.eq(Draws(b, "Disease"), RED, "a disease: the red edge")
	H.eq(Draws(b, "Curse"), nil, "a curse: no edge")
	H.eq(Draws(b, "Magic"), nil, "magic: no edge")
	H.eq(Draws(b, nil), nil, "Dazed (no type): no edge")
	local keys = {}
	for k in pairs(b.dispel[1].opts.customDispelAssetMap) do keys[#keys + 1] = k end
	for k in pairs(b.dispel[1].opts.customDispelColorMap) do keys[#keys + 1] = "color " .. k end
	table.sort(keys)
	H.eq(table.concat(keys, ","), "Disease,Poison,color Disease,color Poison", "only the types you can cure")
	H.eq(w.auraReads, 0, "HUDini read no aura")
end)

H.test("the edge sits under the icon's art, a pixel past it on each side", function()
	local w, ns = World()
	local b = Dress(w, ns)
	local edge = b.dispel[1].t
	H.eq(b.layers[edge], "BACKGROUND", "under the art")
	H.eq(edge:GetNumPoints(), 2, "two points")
	local p, to, rp, x, y = edge:GetPoint(1)
	H.eq(p .. rp .. x .. "," .. y, "TOPLEFTTOPLEFT-1,1", "a pixel up and left")
	H.ok(rawequal(to, b), "of the icon")
	p, to, rp, x, y = edge:GetPoint(2)
	H.eq(p .. rp .. x .. "," .. y, "BOTTOMRIGHTBOTTOMRIGHT1,-1", "a pixel down and right")
end)

H.test("a type whose spell you do not know yet gets no edge, until you learn it", function()
	local w, ns = World({ known = { "Cure Poison" } })
	local b = Dress(w, ns)
	H.eq(Draws(b, "Poison"), RED, "Cure Poison known: a poison gets the edge")
	H.eq(Draws(b, "Disease"), nil, "Cure Disease not known yet: no edge")
	w.known[IDS["Cure Disease"]] = true
	w:fire("SPELLS_CHANGED")
	H.eq(#b.dispel, 1, "still one edge texture")
	H.eq(Draws(b, "Disease"), RED, "learned: a disease gets the edge")
	H.eq(b.adds, 2, "the map given again once")
end)

H.test("no spell known, or Dispel alert off: no edge on any type", function()
	local w, ns = World({ known = {} })
	local b = Dress(w, ns)
	H.eq(Draws(b, "Poison"), nil, "no cure known: no edge")
	w.known[IDS["Cure Poison"]] = true
	w:fire("SPELLS_CHANGED")
	H.eq(Draws(b, "Poison"), RED, "learned")
	w.env.HUDiniDB.warnDispel = false
	ns.HUDini:Apply()
	H.eq(Draws(b, "Poison"), nil, "Dispel alert off: the edge goes at once")
	w.env.HUDiniDB.warnDispel = true
	ns.HUDini:Apply()
	H.eq(Draws(b, "Poison"), RED, "on again: back at once")
	w.env.HUDiniDB.warnDispel = false
	BodyHooks(ns, "OnHide")
	BodyHooks(ns, "OnShow")
	H.eq(Draws(b, "Poison"), nil, "or at the HUD's next show")
end)

H.test("the row's first icons, made before the map, get it when the row starts", function()
	local w, ns = World()
	local row = ns.PlayerDebuffRow()
	H.eq(#row.icons, 10, "the game made 10 icons at once")
	for i, b in ipairs(row.icons) do
		H.eq(Draws(b, "Poison"), RED, "icon " .. i .. ": the edge")
		H.eq(b.adds, 1, "icon " .. i .. ": given once")
	end
end)

H.test("your pet learns its cure: the edge comes with the pet bar", function()
	local w, ns = World({ known = {} })
	local b = Dress(w, ns)
	H.eq(Draws(b, "Poison"), nil, "no cure yet")
	w.pet[#w.pet + 1] = "Cure Poison"
	w:fire("PET_BAR_UPDATE")
	H.eq(Draws(b, "Poison"), RED, "the pet's Cure Poison: the edge")
end)

H.test("the map is given again only when the types change", function()
	local w, ns = World()
	local b = Dress(w, ns)
	local adds = b.adds
	for _ = 1, 5 do w:fire("SPELLS_CHANGED") end
	w:fire("PET_BAR_UPDATE")
	H.eq(b.adds, adds, "nothing changed: the icon is left alone")
	w.known[IDS["Cure Disease"]] = nil
	w:fire("SPELLS_CHANGED")
	H.eq(b.adds, adds + 1, "a change: given again once")
	H.eq(Draws(b, "Disease"), nil, "and it counts")
	H.eq(w.auraReads, 0, "HUDini read no aura")
end)

-- review-board, TICK-0268: the game closes the icons to HUDini while your
-- auras are secret. A change then must wait, and come at the end.
H.test("a change in a fight waits for its end; HUDini never knocks on a closed icon", function()
	local w, ns = World()
	local b = Dress(w, ns)
	local adds = b.adds
	w.combat = true
	w:fire("PLAYER_REGEN_DISABLED")
	w.known[IDS["Cure Disease"]] = nil
	w:fire("SPELLS_CHANGED")
	H.eq(w.refused, 0, "nothing tried on a closed icon")
	H.eq(b.adds, adds, "in the fight: the map waits")
	H.eq(Draws(b, "Disease"), RED, "the old map stays for now")
	w.combat = false
	w:fire("PLAYER_REGEN_ENABLED")
	H.eq(b.adds, adds + 1, "the fight's end: given once")
	H.eq(Draws(b, "Disease"), nil, "the new map")
	H.eq(#w.blocked, 0, "nothing blocked")
	-- Out of a fight, with your auras secret (an encounter, some maps).
	w.auraSecret = true
	w.known[IDS["Cure Disease"]] = true
	w:fire("SPELLS_CHANGED")
	H.eq(w.refused, 0, "auras secret: nothing tried")
	H.eq(Draws(b, "Disease"), nil, "the map waits")
	w.auraSecret = false
	w:fire("ADDON_RESTRICTION_STATE_CHANGED")
	H.eq(Draws(b, "Disease"), nil, "a frame later, not at the event")
	w:runTimers()
	H.eq(Draws(b, "Disease"), RED, "the restriction lifted: given")
end)

-- TICK-0270 (review-board): a /reload or a login while your auras are
-- secret out of a fight (a keystone, a battleground). The game dresses each
-- icon before it locks it, so the rows are made and dressed at once, and
-- show the secret auras; only the edge map waits for the auras to read.
H.test("auras secret out of a fight at login: the rows are made and dressed, the edge waits", function()
	local w, ns = World({ auraSecret = true })
	local row = ns.PlayerDebuffRow()
	H.ok(row, "your debuffs row is made")
	local made = #w.containers
	H.eq(#row.icons, 10, "the game made its first icons")
	H.eq(w.refused, 0, "nothing refused")
	for i, b in ipairs(row.icons) do
		local art = 0
		for _, layer in pairs(b.layers) do
			if layer == "ARTWORK" then art = art + 1 end
		end
		H.eq(art, 1, "icon " .. i .. ": dressed once")
		H.eq(b.adds, 0, "icon " .. i .. ": the edge waits")
	end

	-- A fight comes and goes; your auras are still secret at its end.
	w.combat = true
	w:fire("PLAYER_REGEN_DISABLED")
	w.combat = false
	w:fire("PLAYER_REGEN_ENABLED")
	H.eq(w.refused, 0, "the fight's end, auras still secret: nothing tried")

	-- The restriction is off, then the game says so; HUDini looks a frame
	-- later.
	w.auraSecret = false
	w:fire("ADDON_RESTRICTION_STATE_CHANGED")
	w:runTimers()
	for i, b in ipairs(row.icons) do
		H.eq(Draws(b, "Poison"), RED, "icon " .. i .. ": the edge")
		H.eq(b.adds, 1, "icon " .. i .. ": given once")
	end
	w:fire("ADDON_RESTRICTION_STATE_CHANGED")
	w:runTimers()
	w:fire("PLAYER_REGEN_ENABLED")
	H.eq(#w.containers, made, "no second row")
	H.eq(row.icons[1].adds, 1, "no second edge")
	H.eq(w.refused, 0, "nothing refused")
end)

H.test("auras secret at login, the restriction lifts in a fight: the edge comes at the fight's end", function()
	local w, ns = World({ auraSecret = true })
	local row = ns.PlayerDebuffRow()
	w.combat = true
	w:fire("PLAYER_REGEN_DISABLED")
	w.auraSecret = false
	w:fire("ADDON_RESTRICTION_STATE_CHANGED")
	w:runTimers()
	H.eq(row.icons[1].adds, 0, "in a fight: the edge waits")
	w.combat = false
	w:fire("PLAYER_REGEN_ENABLED")
	H.eq(Draws(row.icons[1], "Poison"), RED, "the fight's end: the edge")
	H.eq(w.refused, 0, "nothing refused")
	H.eq(#w.blocked, 0, "nothing blocked")
end)

H.test("an icon that refuses with no sign: the map is tried again later", function()
	local w, ns = World()
	local b = Dress(w, ns)
	w.closedUnseen = true -- closed, though neither a fight nor the game says so
	w.known[IDS["Cure Disease"]] = nil
	w:fire("SPELLS_CHANGED")
	H.ok(w.refused > 0, "tried and refused")
	w.closedUnseen = false
	w:fire("PLAYER_REGEN_ENABLED")
	H.eq(Draws(b, "Disease"), nil, "the next try gives it")
	H.eq(Draws(b, "Poison"), RED, "with the rest of the map")
end)

-- review-board, TICK-0268: the old edge came off, the new one was refused.
-- When the types go back to the old ones, the icon must not count as done.
H.test("an add refused after the remove: the old types back give the edge again", function()
	local w, ns = World()
	local b = Dress(w, ns)
	H.eq(Draws(b, "Poison"), RED, "the edge at first")
	w.addRefused = true -- refused, though neither a fight nor the game says so
	w.known[IDS["Cure Disease"]] = nil
	w:fire("SPELLS_CHANGED")
	H.eq(Draws(b, "Poison"), nil, "the old edge came off, the new was refused")
	w.addRefused = false
	w:fire("PLAYER_REGEN_ENABLED")
	H.eq(Draws(b, "Poison"), RED, "the next try, same types: the new map")
	H.eq(Draws(b, "Disease"), nil, "without the disease")
	w.addRefused = true
	w.known[IDS["Cure Disease"]] = true
	w:fire("SPELLS_CHANGED")
	H.eq(Draws(b, "Poison"), nil, "refused again")
	w.addRefused = false
	w.known[IDS["Cure Disease"]] = nil
	w:fire("SPELLS_CHANGED")
	H.eq(Draws(b, "Poison"), RED, "the types it held before back: the edge again")
	w.known[IDS["Cure Disease"]] = true
	w:fire("SPELLS_CHANGED")
	H.eq(Draws(b, "Disease"), RED, "and the next change as usual")
end)

H.test("a debuff whose type a fight hides: the game looks it up, HUDini reads nothing", function()
	local w, ns = World()
	local b = Dress(w, ns)
	w.combat = true
	w:fire("PLAYER_REGEN_DISABLED")
	w:fire("UNIT_AURA", "player")
	-- The map does not change in a fight: the game still has the type and
	-- draws the edge for a hidden poison as for a plain one.
	H.eq(Draws(b, "Poison"), RED, "a hidden poison: the edge")
	H.eq(Draws(b, "Curse"), nil, "a hidden curse: none")
	w.combat = false
end)

-- review-board, TICK-0268: the map cannot change in a fight, so it cannot
-- follow Stoneform's cooldown there; an edge after its use would say
-- "remove it now" falsely. Racial alert covers Stoneform.
H.test("a dwarf: Stoneform's types are not in the map, a class cure is", function()
	local w, ns = World({ race = "Dwarf", known = { "Stoneform" } })
	local b = Dress(w, ns)
	H.eq(Draws(b, "Bleed"), nil, "a bleed: no edge")
	H.eq(Draws(b, "Poison"), nil, "a poison with only Stoneform: no edge")
	w.known[IDS["Cure Poison"]] = true
	w:fire("SPELLS_CHANGED")
	H.eq(Draws(b, "Poison"), RED, "Cure Poison known: the edge")
	H.eq(Draws(b, "Bleed"), nil, "a bleed still none")
end)

H.test("only the row of debuffs on you: the target's rows get no edge", function()
	local w, ns = World()
	for _, row in ipairs({ ns.TargetDebuffRow(), ns.TargetBuffRow() }) do
		local b = Dress(w, ns, row)
		H.eq(#b.dispel, 0, "no edge added")
		local made = 0
		for _, layer in pairs(b.layers) do
			if layer == "BACKGROUND" then made = made + 1 end
		end
		H.eq(made, 0, "and no edge texture made")
	end
end)

H.test("a client without the style or the icon setter: no edge, no error", function()
	local w, ns = World({ noStyle = true })
	local b = Dress(w, ns)
	H.eq(#b.dispel, 0, "no style: nothing added")
	w:fire("SPELLS_CHANGED")
	H.eq(#b.dispel, 0, "a change: still nothing")
	w, ns = World()
	local row = ns.PlayerDebuffRow()
	local plain = w:Frame(nil, w.env.UIParent, { mouse = true })
	row.seen.opts.initializeFrame(plain)
	H.eq(#row.icons, 10, "the game's own icons")
	w.known[IDS["Cure Disease"]] = nil
	w:fire("SPELLS_CHANGED")
	H.eq(Draws(row.icons[8], "Disease"), nil, "an icon without the setter stops no other icon")
	H.eq(Draws(row.icons[8], "Poison"), RED, "the rest keep theirs")
end)

H.test("a new icon after a change gets the map as it is now", function()
	local w, ns = World({ known = { "Cure Poison" } })
	Dress(w, ns)
	w.known[IDS["Cure Disease"]] = true
	w:fire("SPELLS_CHANGED")
	local b = Dress(w, ns)
	H.eq(Draws(b, "Disease"), RED, "the new icon has the new map")
	H.eq(b.adds, 1, "given once")
end)

-- DK (TICK-0268): whenever a dispel voice plays, the debuff that set it off
-- has the red edge. The voice (Alerts.lua) and the edge map ask the same
-- spell check, so they cannot part: a pet's cure, a debuff a fight hides
-- from the first look, a class with one cure or two. Each case: one look
-- (a UNIT_AURA); the voice plays or not, and when it plays, the debuff's
-- true type has the edge. The game draws the edge from that true type, a
-- hidden one too.
H.test("whenever a dispel voice plays, the debuff that set it off has the red edge", function()
	local cases = {
		{ "a poison, Cure Poison known", { "Cure Poison" }, {}, "Poison", false, true },
		{ "a disease, only Cure Poison known", { "Cure Poison" }, {}, "Disease", false, false },
		{ "a hidden poison, one cure known", { "Cure Poison" }, {}, "Poison", true, true },
		{ "a hidden disease, two cures known", { "Cure Poison", "Cure Disease" }, {}, "Disease", true, true },
		{ "a poison, your pet's Cure Poison", {}, { "Cure Poison" }, "Poison", false, true },
		{ "a hidden poison, your pet's Cure Poison", {}, { "Cure Poison" }, "Poison", true, true },
	}
	for _, c in ipairs(cases) do
		local label, known, pet, dispelName, hidden, voice = unpack(c)
		local w, ns = World({ known = known })
		w.env.HUDiniDB.showPower = true
		local b = Dress(w, ns)
		for _, name in ipairs(pet) do w.pet[#w.pet + 1] = name end
		w:fire("UNIT_PET", "player")
		local aura = { dispelName = dispelName, auraInstanceID = 1 }
		if hidden then w.secret[aura] = true end
		w.raid[1] = aura
		w:fire("UNIT_AURA", "player")
		H.eq(#w.played > 0, voice, label .. ": the voice")
		if voice then H.eq(Draws(b, dispelName), RED, label .. ": the red edge") end
	end
end)
