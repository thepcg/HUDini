--[[--------------------------------------------------------------------------
	HUDini - Your pet's buttons

	The game's pet bar in HUDini's look: a short row of small icons, centered
	under everything else, so your pet's Growl and Claw are where your eyes
	are. Its keys are the game's own pet keys.

		left-click    use it (Attack, Follow, Growl...)
		right-click   let your pet use it by itself, or stop that

	A gold edge: this one is on now (Follow, Defensive). A small gold corner:
	your pet uses it by itself.

	The picture and the click are two frames, as on the health bars
	(Bars/Clicks.lua): the picture is in the HUD's body and fades with it;
	the click is an invisible secure button on UIParent, placed out of a
	fight and shown by the game's own state driver. The row is under
	everything else, so a dismissed pet leaves no hole.
----------------------------------------------------------------------------]]

local ADDON, ns = ...

local HUDini = ns.HUDini
local Plain = ns.Plain
local Bars = ns.Bars
local Ask = Bars.Ask

local COUNT = NUM_PET_ACTION_SLOTS or 10
local SIZE, GAP, ABOVE = 26, 4, 7

local M = ns.NewModule("petbuttons", {
	label = "Pet buttons", -- locale: skip a debug name (/hud debug modules)
	setting = "showPetButtons",
	defaults = { showPetButtons = true },
})

local icons = {}
Bars.petButtons = icons

-- What the game says about one pet action. nil: an empty slot.
local function Info(i)
	local ok, name, texture, isToken, isActive, canAuto, isAuto = pcall(GetPetActionInfo, i)
	if not ok then return nil end
	texture = Plain(texture)
	if not texture then return nil end
	-- A token names a global of the game: PET_ATTACK_TEXTURE.
	if Plain(isToken) then texture = _G[texture] or texture end
	return texture, Plain(isActive) == true, Plain(canAuto) == true, Plain(isAuto) == true, name
end

local function Create(i)
	local f = CreateFrame("Frame", "HUDiniPet" .. i, HUDini.body) -- locale: skip a frame name
	f:SetSize(SIZE, SIZE)
	local back = f:CreateTexture(nil, "BACKGROUND")
	back:SetAllPoints()
	back:SetColorTexture(unpack(ns.Theme.iconBack))
	f.icon = f:CreateTexture(nil, "ARTWORK")
	f.icon:SetAllPoints()
	f.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
	f.edge = ns.SkinEdge(f, ns.Theme.edgeSoft)
	f.cd = CreateFrame("Cooldown", nil, f, "CooldownFrameTemplate")
	f.cd:SetAllPoints()
	f.cd:SetDrawEdge(false)
	f.auto = f:CreateTexture(nil, "OVERLAY", nil, 3)
	f.auto:SetSize(10, 10)
	f.auto:SetPoint("BOTTOMLEFT", 1, 1)
	f.auto:SetTexture("Interface\\AddOns\\" .. ADDON .. "\\Media\\Corner")
	f.auto:SetVertexColor(unpack(ns.Theme.gold))
	f.auto:Hide()
	f.key = ns.SkinText(f, "tiny", "RIGHT")
	f.key:SetPoint("TOPRIGHT", 0, -1)
	f:Hide()
	icons[i] = f
	return f
end

local function UpdateCooldown(f, i)
	local ok, start, length, on = pcall(GetPetActionCooldown, i)
	if ok and not pcall(f.cd.SetCooldown, f.cd, start, length) then f.cd:Clear() end
	if not ok or Plain(on) == 0 then f.cd:Clear() end
end

local function Update()
	if not M.enabled then return end
	local there = Ask(UnitExists, "pet") == true
	for i = 1, COUNT do
		local f = icons[i]
		if f then
			local texture, active, canAuto, isAuto = nil, false, false, false
			if there and f.placed then texture, active, canAuto, isAuto = Info(i) end
			f:SetShown(texture ~= nil)
			if texture then
				f.icon:SetTexture(texture)
				local c = active and ns.Theme.gold or ns.Theme.edgeSoft
				f.edge:SetVertexColor(c[1], c[2], c[3], 1)
				f.auto:SetShown(canAuto and isAuto)
				local key = HUDiniDB.showKeybind and GetBindingKey("BONUSACTIONBUTTON" .. i)
				key = key and ns.Grid.ShortKey(key) or ""
				-- "cF10" would hide the picture of an icon this small.
				f.key:SetText(#key <= 2 and key or "")
				UpdateCooldown(f, i)
			end
		end
	end
end
ns.UpdatePetButtons = Update

--------------------------------------------------------------------------------
-- Places
--------------------------------------------------------------------------------

-- The slots with something in them, as they were when last seen out of a
-- fight. All of them before that: a pet called in a fight still gets a row.
local filled

local function Filled()
	if InCombatLockdown() and filled then return filled end
	local list = {}
	if Ask(UnitExists, "pet") == true then
		for i = 1, COUNT do if Info(i) then list[#list + 1] = i end end
	end
	if #list == 0 then for i = 1, COUNT do list[i] = i end end
	filled = list
	return list
end

-- Under the lowest thing in the box, centered on the HUD. Only a pet that is
-- there makes the box (what you drag) larger.
function Bars.LayPetButtons(box, middle)
	if not M:IsOn() then return end
	local list = Filled()
	for _, f in pairs(icons) do f.placed = nil end
	local x = middle - (#list * (SIZE + GAP) - GAP) / 2
	local y = box.bottom - ABOVE - SIZE
	for _, i in ipairs(list) do
		local f = icons[i] or Create(i)
		f.placed = { x = x, y = y, width = SIZE, height = SIZE }
		f:ClearAllPoints()
		f:SetPoint("BOTTOMLEFT", HUDini, "TOPLEFT", x, y)
		x = x + SIZE + GAP
	end
	if Ask(UnitExists, "pet") == true then box.bottom = y end
	Update()
end

function M:OnEnable() Update() end
function M:OnDisable()
	for _, f in pairs(icons) do f:Hide() end
end

-- A new pet, or a spell put on or taken off its bar: the row is laid out
-- again when the slots changed, and what you drag grows or shrinks with it.
local had = false
local function Changed()
	local before = filled
	if not InCombatLockdown() and before then
		local there = Ask(UnitExists, "pet") == true
		local now = Filled()
		local same = #now == #before
		for i, slot in ipairs(now) do same = same and before[i] == slot end
		if not same or there ~= had then
			had = there
			HUDini:Layout()
		end
	end
	Update()
end

M:On({ "PET_BAR_UPDATE", "PET_UI_UPDATE", "PLAYER_REGEN_ENABLED" }, Changed)
M:On("UNIT_PET", Changed, "player")
M:On("PET_BAR_UPDATE_COOLDOWN", function()
	for i, f in pairs(icons) do
		if f:IsShown() then UpdateCooldown(f, i) end
	end
end)
M:On("UPDATE_BINDINGS", Update)

--------------------------------------------------------------------------------
-- Clicks: one secure button for each slot (Bars/Clicks.lua places them)
--------------------------------------------------------------------------------

function Bars.PetClick(i)
	local b = CreateFrame("Button", "HUDiniClick_pet" .. i, UIParent, "SecureActionButtonTemplate") -- locale: skip a frame name
	b:SetAttribute("type", "pet")
	b:SetAttribute("action", i)
	b:RegisterForClicks("AnyUp", "AnyDown")
	-- Right-click: the game's own command, by the spell's name.
	b:SetAttribute("type2", "macro")
	b:SetScript("OnEnter", function(self)
		local f = icons[i]
		if f then f.edge:SetVertexColor(1, 1, 1, 1) end
		if not HUDiniDB.showTooltips then return end
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		if not pcall(GameTooltip.SetPetAction, GameTooltip, i) then GameTooltip:Hide() end
	end)
	b:SetScript("OnLeave", function(self)
		Update()
		if GameTooltip:IsOwned(self) then GameTooltip:Hide() end
	end)
	return b
end

-- The right-click's command follows what is in the slot. Out of a fight only.
function Bars.DressPetClick(b, i)
	local _, _, canAuto, _, name = Info(i)
	name = Plain(name)
	local text = canAuto and type(name) == "string" and "/petautocasttoggle " .. name or "" -- locale: skip a macro command
	if b.macro ~= text then
		b.macro = text
		b:SetAttribute("macrotext2", text)
	end
end
