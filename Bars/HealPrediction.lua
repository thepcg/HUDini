--[[--------------------------------------------------------------------------
	HUDini - Heal prediction
----------------------------------------------------------------------------]]

local ADDON, ns = ...

local Plain = ns.Plain
local bars = ns.HUDini.bars
local Bars = ns.Bars
local Fill, GetBar, StyleBar = Bars.Fill, ns.GetBar, ns.StyleBar

--------------------------------------------------------------------------------
-- Shields and incoming heals (TICK-0120, D-026)
--
-- The game's own health bars draw four parts on top of the fill: heals on
-- their way (yours, then other players'), a damage shield, and a heal
-- absorb that eats into the fill. HUDini draws them on your health bar and
-- the target's.
--
-- Every amount is secret on 12.x, and UnitGetTotalAbsorbs and
-- UnitGetIncomingHeals are not read here. The game does the sums:
-- UnitGetDetailedHealPrediction fills a calculator (one per unit), the
-- calculator clamps each amount to the room on the bar, and each amount
-- goes straight to a part's SetValue, out of the unit's maximum health.
-- Lua never adds, compares, formats or tests an amount.
--
-- Each part is a StatusBar as wide as the health bar, its near end on the
-- far end of the fill before it (the target's bar is mirrored), so a value of max would fill the whole
-- bar's width. The chain: health fill, your heals, other heals, shield.
-- The heal absorb fills leftward from the health fill's right end. A frame
-- that clips its children keeps any part that runs long inside the bar.
--
-- A shield bigger than the missing health shows the game's over-shield
-- glow at the bar's right end; a heal absorb bigger than the health, its
-- glow at the left end. "Bigger" is the calculator's clamped flag, a
-- secret boolean, so it goes to SetAlphaFromBoolean.
--
-- The parts are made once, out of a fight. A client without the API makes
-- none, and /hud debug modules says so.
--------------------------------------------------------------------------------

local PREDICT_BARS = { player = "health", target = "targethealth" }
local PREDICT_FAILED = "debug.healPrediction.failed" -- a note: the game gave no answer

-- The game's own colors when it has them; the classic frame's look if not.
local function GameColor(name, r, g, b, a)
	local c = _G[name]
	if type(c) == "table" and type(c.GetRGBA) == "function" then
		local ok, cr, cg, cb, ca = pcall(c.GetRGBA, c)
		if ok and type(cr) == "number" and type(cg) == "number" and type(cb) == "number" then
			return { cr, cg, cb, type(ca) == "number" and ca or 1 }
		end
	end
	return { r, g, b, a or 1 }
end

local predictModule = ns.NewModule("healprediction", {
	label = "Absorbs and incoming heals", -- locale: skip a debug name (/hud debug modules)
	isOn = function()
		return HUDiniDB and (HUDiniDB.showHealth or HUDiniDB.showTargetHealth)
	end,
})

-- The calculator's modes, set once: heals and shields fill only the missing
-- health, a heal absorb only the health there is, and each heal absorb and
-- incoming heal cancel out, as on the game's frames.
local function SetModes(calc)
	local E = Enum
	local function Mode(method, enum, key)
		local set = E[enum] and E[enum][key]
		if set ~= nil and type(calc[method]) == "function" then pcall(calc[method], calc, set) end
	end
	Mode("SetIncomingHealClampMode", "UnitIncomingHealClampMode", "MissingHealth")
	Mode("SetDamageAbsorbClampMode", "UnitDamageAbsorbClampMode", "MissingHealth")
	Mode("SetHealAbsorbClampMode", "UnitHealAbsorbClampMode", "CurrentHealth")
	Mode("SetHealAbsorbMode", "UnitHealAbsorbMode", "ReducedByIncomingHeals")
	Mode("SetMaximumHealthMode", "UnitMaximumHealthMode", "Default") -- locale: skip an enum key
end

-- A part: a StatusBar the health bar's width. texture: the game's own fill
-- texture, tinted; nil: the texture of lookId's look (its health bar's) in
-- that color.
local function Part(holder, texture, color, lookId)
	local part = CreateFrame("StatusBar", nil, holder)
	if texture then
		part:SetStatusBarTexture(texture)
		part:SetStatusBarColor(unpack(color))
		part:SetMinMaxValues(0, 1)
		part:SetValue(0)
	else
		-- A texture swap puts this color back (ApplyTexture). Its health
		-- bar's texture, never its gradient (design: the parts).
		StyleBar(part, nil, nil, lookId or "health", true)
		ns.PaintBar(part, color)
	end
	return part
end

-- The glow at one end of the bar, half over it, as the game's frames have it.
local function Glow(holder, bar, texture, atRight)
	local glow = holder:CreateTexture(nil, "OVERLAY")
	glow:SetTexture(texture)
	glow:SetBlendMode("ADD")
	glow:SetWidth(16)
	if atRight then
		glow:SetPoint("TOPLEFT", bar, "TOPRIGHT", -7, 0)
		glow:SetPoint("BOTTOMLEFT", bar, "BOTTOMRIGHT", -7, 0)
	else
		glow:SetPoint("TOPRIGHT", bar, "TOPLEFT", 7, 0)
		glow:SetPoint("BOTTOMRIGHT", bar, "BOTTOMLEFT", 7, 0)
	end
	glow:SetAlpha(0)
	return glow
end

-- Put each part on the end of the fill before it. The target's bar fills
-- from the right, so its parts run to the left.
local function After(part, before, mirrored)
	local tex = before:GetStatusBarTexture()
	local near, far = "LEFT", "RIGHT"
	if mirrored then near, far = far, near end
	part:ClearAllPoints()
	part:SetPoint("TOP" .. near, tex, "TOP" .. far, 0, 0)
	part:SetPoint("BOTTOM" .. near, tex, "BOTTOM" .. far, 0, 0)
end

local function Anchor(p)
	local bar, mirrored = p.bar, p.mirrored
	After(p.myHeal, bar, mirrored)
	After(p.otherHeal, p.myHeal, mirrored)
	After(p.shield, p.otherHeal, mirrored)
	local tex, far = bar:GetStatusBarTexture(), mirrored and "LEFT" or "RIGHT"
	p.healAbsorb:ClearAllPoints()
	p.healAbsorb:SetPoint("TOP" .. far, tex, "TOP" .. far, 0, 0)
	p.healAbsorb:SetPoint("BOTTOM" .. far, tex, "BOTTOM" .. far, 0, 0)
end

local function SetWidths(p, width)
	for _, part in ipairs(p.parts) do pcall(part.SetWidth, part, width) end
end
Bars.SizePredict = SetWidths

-- Make the parts for one health bar. False when this client has no
-- calculator.
local function BuildPredict(bar)
	if bar.predict ~= nil then return bar.predict ~= false end
	local create = _G.CreateUnitHealPredictionCalculator
	if type(create) ~= "function" or type(_G.UnitGetDetailedHealPrediction) ~= "function" then
		bar.predict = false
		return false
	end
	local ok, calc = pcall(create)
	if not ok or calc == nil then
		bar.predict = false
		return false
	end
	SetModes(calc)

	local p = { bar = bar, calc = calc, mirrored = bar.lookId == "targethealth" }
	-- Over the health fill, under the bar's text (and, on the target, under
	-- its power, which covers the lower half): CreateBar keeps level + 1
	-- and + 2 free for these.
	local level = bar:GetFrameLevel()
	p.clip = CreateFrame("Frame", nil, bar)
	p.clip:SetAllPoints(bar)
	p.clip:SetFrameLevel(level + 1)
	p.clip:SetClipsChildren(true)

	p.myHeal = Part(p.clip, nil, GameColor("HEALTHBAR_MY_HEAL_PREDICTION_COLOR", 0, 0.827, 0.765), bar.lookId)
	p.otherHeal = Part(p.clip, nil, GameColor("HEALTHBAR_OTHER_HEAL_PREDICTION_COLOR", 0, 0.631, 0.557), bar.lookId)
	p.shield = Part(p.clip, "Interface\\RaidFrame\\Shield-Fill", GameColor("HEALTHBAR_TOTAL_ABSORB_COLOR", 1, 1, 1))
	p.healAbsorb = Part(p.clip, "Interface\\RaidFrame\\Absorb-Fill", GameColor("HEALTHBAR_HEAL_ABSORB_COLOR", 1, 1, 1))
	for _, part in ipairs({ p.myHeal, p.otherHeal, p.shield }) do part:SetReverseFill(p.mirrored) end
	p.healAbsorb:SetReverseFill(not p.mirrored)
	p.parts = { p.myHeal, p.otherHeal, p.shield, p.healAbsorb }
	for _, part in ipairs(p.parts) do part:SetFrameLevel(level + 2) end

	-- The glows stand half outside the bar, so they are not clipped.
	p.glows = CreateFrame("Frame", nil, bar)
	p.glows:SetAllPoints(bar)
	p.glows:SetFrameLevel(level + 2)
	p.overShield = Glow(p.glows, bar, "Interface\\RaidFrame\\Shield-Overshield", not p.mirrored)
	p.overHealAbsorb = Glow(p.glows, bar, "Interface\\RaidFrame\\Absorb-Overabsorb", p.mirrored)

	Anchor(p)
	SetWidths(p, bar:GetWidth())
	bar:HookScript("OnSizeChanged", function(_, width) SetWidths(p, width) end)
	bar.predict = p
	return true
end

-- A new bar texture may give the fills new textures: put the chain back.
Bars.AnchorPredict = function()
	for _, key in pairs(PREDICT_BARS) do
		local bar = bars[key]
		if bar and bar.predict then Anchor(bar.predict) end
	end
end

-- Light a glow from the calculator's clamped flag, which can be secret.
-- 255 and 0 are safe under either alpha scale (see the target cast bar).
-- Without SetAlphaFromBoolean only a plain true lights it.
local function GlowFrom(glow, clamped)
	if glow.SetAlphaFromBoolean and pcall(glow.SetAlphaFromBoolean, glow, clamped, 255, 0) then
		return
	end
	glow:SetAlpha(Plain(clamped) == true and 1 or 0)
end

-- Every part empty and no glow.
local function ClearPredict(p)
	for _, part in ipairs(p.parts) do
		pcall(part.SetMinMaxValues, part, 0, 1)
		pcall(part.SetValue, part, 0)
	end
	p.overShield:SetAlpha(0)
	p.overHealAbsorb:SetAlpha(0)
end

-- Draw the parts for a unit from the game's calculator. A dead unit's bar
-- is full and gray (Dead, Ghost and Offline), with no parts on it.
local function Predict(bar, unit)
	local p = bar and bar.predict
	if not p then return end
	if not predictModule.enabled or bar.stateShown then
		ClearPredict(p)
		return
	end
	local calc = p.calc
	local okMax, maxHealth
	if pcall(_G.UnitGetDetailedHealPrediction, unit, "player", calc) then
		okMax, maxHealth = pcall(calc.GetMaximumHealth, calc)
	end
	-- No answer from the game: no parts, and /hud debug modules says why
	-- until it answers again.
	if not okMax then
		predictModule.note = PREDICT_FAILED
		ClearPredict(p)
		return
	end
	if predictModule.note == PREDICT_FAILED then predictModule.note = nil end
	local okHeal, _, mine, others = pcall(calc.GetIncomingHeals, calc)
	local okShield, shield, over = pcall(calc.GetDamageAbsorbs, calc)
	local okAbsorb, absorb, overAbsorb = pcall(calc.GetHealAbsorbs, calc)
	local function Draw(part, ok, amount)
		if not (ok and Fill(part, amount, maxHealth)) then
			pcall(part.SetMinMaxValues, part, 0, 1)
			pcall(part.SetValue, part, 0)
		end
	end
	Draw(p.myHeal, okHeal, mine)
	Draw(p.otherHeal, okHeal, others)
	Draw(p.shield, okShield, shield)
	Draw(p.healAbsorb, okAbsorb, absorb)
	if okShield then GlowFrom(p.overShield, over) else p.overShield:SetAlpha(0) end
	if okAbsorb then GlowFrom(p.overHealAbsorb, overAbsorb) else p.overHealAbsorb:SetAlpha(0) end
end

ns.PredictHealth = Predict

local function PredictUnit(unit)
	local key = PREDICT_BARS[unit]
	if key then Predict(bars[key], unit) end
end

-- Made once, out of a fight: the health bars exist by then (GetBar).
local function StartPredict()
	if InCombatLockdown() then
		predictModule.waiting = true
		return
	end
	predictModule.waiting = nil
	local made = false
	for unit, key in pairs(PREDICT_BARS) do
		if BuildPredict(GetBar(key)) then made = true end
		PredictUnit(unit)
	end
	predictModule.note = (not made) and "debug.healPrediction.missing" or nil
end

predictModule:On({ "UNIT_HEAL_PREDICTION", "UNIT_ABSORB_AMOUNT_CHANGED", "UNIT_HEAL_ABSORB_AMOUNT_CHANGED" },
	function(_, unit) PredictUnit(unit) end)
predictModule:On("PLAYER_REGEN_ENABLED", function()
	if predictModule.waiting then StartPredict() end
end)

function predictModule:OnEnable()
	StartPredict()
end

function predictModule:OnDisable()
	self.waiting = nil
	for _, key in pairs(PREDICT_BARS) do
		local bar = bars[key]
		if bar and bar.predict then ClearPredict(bar.predict) end
	end
end
