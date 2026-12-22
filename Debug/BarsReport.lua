--[[--------------------------------------------------------------------------
	HUDini - Bar report

	What /hud debug aura and /hud debug api print about the bars, and the copy
	of it kept in the saved settings.
----------------------------------------------------------------------------]]

local ADDON, ns = ...

local Text = ns.Text
local Plain = ns.Plain
local Bars = ns.Bars
local DisplayPower, Resource, ResourceFilter, ResourcePips = ns.DisplayPower, Bars.Resource, Bars.ResourceFilter, Bars.ResourcePips
local TRAIL_EASE, casts = Bars.TRAIL_EASE, ns.casts

-- locale: skip a debug report (/hud debug aura), in English
-- Ask the game straight out whether the aura exists on you and how many
-- stacks it has. Legal out of combat, where auras are not secret yet.
function ns.ProbeAura(out)
	local resource = Resource()
	if not resource then
		local own = ns.ClassValue("resource")
		if type(own) == "table" and ns.ClassDB().resource == nil then
			local names = {}
			for _, e in ipairs((own.aura or own.power) and { own } or own) do
				if type(e) == "table" and e.aura then names[#names + 1] = tostring(e.aura) end
			end
			out("  Your class's resource buffs: " .. table.concat(names, ", ") .. ".")
			out("  None is on you and you know none of their spells yet, so there is no bar.")
			return
		end
		out("  HUDini knows no resource buff for your class (" .. tostring(ns.ClassToken()) .. ").")
		out("  Pick one on the Your class page of the options.")
		return
	end
	if resource.power then
		out("  Resource: " .. resource.power .. ". It comes from your power, so there is no buff to check.")
		return
	end
	out("  Resource buff: " .. resource.aura .. ", " .. (resource.max or 5) .. " pips, read as "
		.. ResourceFilter(resource) .. (resource.prefer and ", preferred" or ""))

	if not (C_UnitAuras and C_UnitAuras.GetAuraDataBySpellName) then
		out("  C_UnitAuras.GetAuraDataBySpellName is missing on this client")
		return
	end

	local ok, data = pcall(C_UnitAuras.GetAuraDataBySpellName, "player", resource.aura, ResourceFilter(resource))
	if not ok then
		out("  The check failed, so the buff is secret right now.")
		return
	end
	if not data then
		out("  |cffff3333That buff is not on you right now.|r")
		out("  Build a few stacks out of combat, then run this again.")
		return
	end

	local apps = Plain(data.applications)
	out("  |cff33ff33The buff is on you.|r Stacks: " .. (apps and tostring(apps) or "secret"))
end

function ns.ReportBars(out)
	local function Mark(v) return v and "|cff33ff33yes|r" or "|cffff3333no|r" end
	out("  UnitCastingDuration                   " .. Mark(UnitCastingDuration ~= nil))
	out("  StatusBar:SetTimerDuration            " .. Mark(casts.playercast.base.SetTimerDuration ~= nil))
	out("  Region:SetAlphaFromBoolean            " .. Mark(casts.targetcast.hot.SetAlphaFromBoolean ~= nil))
	out("  StatusBar ease-out (damage trail)     " .. Mark(TRAIL_EASE ~= nil))
	out("  Heal prediction calculator            " .. Mark(_G.CreateUnitHealPredictionCalculator ~= nil))
	local resource = Resource()
	local label = "none for this class"
	if resource then
		label = (resource.aura or resource.power) .. " max " .. ResourcePips(resource)
	end
	local _, token = DisplayPower()
	out("  Power shown                           " .. tostring(token))
	out("  Resource                              " .. label)
end
-- locale: end

-- Write the whole diagnosis into SavedVariables. A /reload flushes it to
-- HUDini.lua on disk, where it can be read without a screenshot.
function ns.SaveReport()
	local lines = {}

	local function out(text)
		text = tostring(text):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
		lines[#lines + 1] = text
	end

	ns.ReportAura(out, out)
	ns.BuffWatchReport(out)
	ns.ReportBars(out)

	HUDiniDB.lastReport   = lines
	HUDiniDB.lastReportAt = date("%Y-%m-%d %H:%M:%S")
	return #lines
end

-- Everything known about the resource bar, in one place. /hud debug aura.
-- title prints the title line (ns.Say in chat), out the lines under it.
function ns.ReportAura(out, title)
	title(Text("debug.resourceTitle"))
	out("  Live aura check:") -- locale: skip a debug line
	ns.ProbeAura(out)
end

-- The resource bar diagnosis, printed and saved into HUDiniDB.lastReport so
-- it can be read from the SavedVariables file after a /reload.
ns.AddDebugTool("aura", 3, "debug.aura", function()
	ns.ReportAura(ns.Detail, ns.Say)
	ns.BuffWatchReport(ns.Detail)
	ns.SaveReport()
	ns.Say(Text("debug.saved"))
end)
