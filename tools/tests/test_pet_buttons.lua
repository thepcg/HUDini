-- Your pet's buttons, and the secure buttons over each unit
-- (Bars/PetButtons.lua, Bars/Clicks.lua).

-- What these tests need of a Cooldown and of the anchor's place on screen.
function H.FrameMethods:Clear() self.__h.cooldown = nil end
function H.FrameMethods:GetLeft() return 100 end
function H.FrameMethods:GetTop() return 200 end

local SLOTS = { "Attack", "Follow", "Growl", "Claw", nil, nil, nil, "Aggressive", "Defensive", "Passive" }

local function World(pet, setup)
	local w = H.world()
	w.class, w.className = "HUNTER", "Hunter"
	w.pet, w.drivers = pet ~= false, {}
	local e = w.env
	e.UnitExists = function(u) return u == "player" or u == "pet" and w.pet or u == "target" and w.hasTarget == true end
	w.slots = {}
	for i = 1, 10 do w.slots[i] = SLOTS[i] end
	e.GetPetActionInfo = function(i)
		if not (w.pet and w.slots[i]) then return nil end
		if i == 1 then return "PET_ACTION_ATTACK", "PET_ATTACK_TEXTURE", true, false, false, false end
		return w.slots[i], "art" .. i, false, i == 2, i == 3 or i == 4, i == 3
	end
	e.PET_ATTACK_TEXTURE = "attackart"
	e.GetPetActionCooldown = function() return 0, 0, 1 end
	e.GetBindingKey = function(b) if b == "BONUSACTIONBUTTON3" then return "CTRL-3" end end
	e.RegisterStateDriver = function(b, _, s) w.drivers[b:GetName()] = s end
	if setup then setup(w) end
	local ns = w:loadAddon()
	w:runTimers()
	return w, ns, ns.Bars.petButtons
end

H.test("each filled slot is one small icon in a centered row, the empty ones leave no gap", function()
	local _, ns, icons = World()
	local xs = {}
	for _, i in ipairs({ 1, 2, 3, 4, 8, 9, 10 }) do
		H.eq(icons[i]:IsShown(), true, "slot " .. i)
		xs[#xs + 1] = icons[i].placed.x
	end
	H.eq(icons[5], nil, "an empty slot")
	for i = 2, #xs do H.eq(xs[i] - xs[i - 1], 30, "one step") end
	H.eq((xs[1] + xs[#xs] + 26) / 2, ns.HUDini:GetWidth() / 2, "centered")
end)

H.test("the picture, the key, what is on and what it does by itself", function()
	local _, ns, icons = World()
	H.eq(icons[1].icon:GetTexture(), "attackart", "a token is the game's own art")
	H.eq(icons[2].icon:GetTexture(), "art2")
	H.eq(icons[3].key:GetText(), "c3")
	H.eq(icons[2].edge.__h.tint[1], ns.Theme.gold[1], "Follow is on: gold")
	H.ok(icons[4].edge.__h.tint[1] ~= ns.Theme.gold[1], "Claw is not")
	H.eq(icons[3].auto:IsShown(), true, "Growl by itself")
	H.eq(icons[4].auto:IsShown(), false, "Claw by hand")
end)

H.test("no pet: no icon, and what you drag does not reach down for them", function()
	local w, ns, icons = World()
	local _, _, _, _, with = ns.HUDini.mover:GetPoint(2)
	w.pet = false
	w:fire("UNIT_PET", "player")
	for i, f in pairs(icons) do H.eq(f:IsShown(), false, "slot " .. i) end
	local _, _, _, _, without = ns.HUDini.mover:GetPoint(2)
	H.ok(without > with, "the box is shorter")
end)

H.test("a slot filled in a fight moves nothing until it ends", function()
	local w, _, icons = World()
	local x = icons[1].placed.x
	w.combat = true
	w.slots[5] = "Dash"
	w:fire("PET_BAR_UPDATE")
	H.eq(icons[1].placed.x, x, "in the fight")
	w.combat = false
	w:fire("PLAYER_REGEN_ENABLED")
	H.ok(icons[1].placed.x < x, "after it: a longer row")
	H.eq(icons[5]:IsShown(), true, "with the new one")
end)

H.test("the click is the game's own pet action, on UIParent, over the picture", function()
	local w, _, icons = World()
	local b = w.env.HUDiniClick_pet3
	H.eq(b:GetParent(), w.env.UIParent, "never in HUDini's tree")
	H.eq(b:GetAttribute("type"), "pet"); H.eq(b:GetAttribute("action"), 3)
	H.eq(b:GetAttribute("macrotext2"), "/petautocasttoggle Growl", "right-click: by itself or not")
	H.eq(w.env.HUDiniClick_pet2:GetAttribute("macrotext2"), "", "Follow has no such choice")
	H.eq(b:GetWidth(), icons[3].placed.width, "its size")
	H.ok(w.drivers.HUDiniClick_pet3:find("^%[@pet,noexists%] hide"), "gone with the pet")
	H.eq(w.drivers.HUDiniClick_pet5, "hide", "an empty slot takes no click")
end)

H.test("clicks on the plates off: the pet's buttons still work; an unlocked HUD drops all", function()
	local w, ns = World()
	w.env.HUDiniDB.clickBars = false
	ns.SyncClicks(); w:runTimers()
	H.eq(w.drivers.HUDiniClick_health, "hide", "the plate")
	H.ok(w.drivers.HUDiniClick_pet3 ~= "hide", "the button")
	w:slash("/hud unlock")
	w:runTimers()
	H.eq(w.drivers.HUDiniClick_pet3, "hide", "unlocked: the box takes the mouse")
end)

H.test("the whole plate takes the click, but not its foot: the auras' tooltips are there", function()
	local w, ns = World(false)
	local b, spot = w.env.HUDiniClick_health, ns.Bars.spots.player
	H.ok(spot.under > 0, "a foot")
	H.eq(b:GetHeight(), spot.height - spot.under)
	H.eq(b:GetWidth(), spot.width)
	H.eq(w.drivers.HUDiniClick_targettarget, "[@targettarget,exists] show; hide")
	H.ok(w.drivers.HUDiniClick_party2:find("^%[group:raid%]%[@party2,noexists%] hide"), "party, not raid")
	-- Its plate goes with your target's: no click on the empty spot.
	w.env.HUDiniDB.showTargetHealth = false
	ns.HUDini:Apply()
	w:runTimers()
	H.eq(w.drivers.HUDiniClick_targettarget, "hide")
end)

H.test("Pet buttons off: none", function()
	local w, ns, icons = World()
	w.env.HUDiniDB.showPetButtons = false
	ns.HUDini:Apply(); w:runTimers()
	for i, f in pairs(icons) do H.eq(f:IsShown(), false, "slot " .. i) end
	H.eq(w.drivers.HUDiniClick_pet3, "hide")
end)
