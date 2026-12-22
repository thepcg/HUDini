--[[--------------------------------------------------------------------------
	HUDini - Grid report

	/hud debug list and /hud debug api, for a bug report.
----------------------------------------------------------------------------]]

local ADDON, ns = ...

local tinsert = table.insert
local Text = ns.Text
local Say = ns.Say
local Detail = ns.Detail
local BAR_LAYOUT, BarEnabled, HUDini = ns.BAR_LAYOUT, ns.BarEnabled, ns.HUDini

-- Every icon on the grid, with its row, column, slot and key.
-- locale: skip a debug report (/hud debug list), in English
ns.AddDebugTool("list", 1, "debug.list", function()
	local active = {}
	for _, bar in ipairs(BAR_LAYOUT) do
		if BarEnabled(bar) then tinsert(active, tostring(bar.order)) end
	end
	Say(("show=%s combat=%s hostile=%s visible=%s"):format(
		HUDiniDB.hideWhenIdle and "idle" or "always",
		HUDiniDB.showInCombat and "on" or "off",
		HUDiniDB.showOnHostile and "on" or "off",
		HUDini.body:IsShown() and "yes" or "no"))
	Say(("%d actions, rows=%s, sort=%s, wrap=%d, bars=%s (%s)"):format(
		#HUDini.spells, HUDiniDB.layoutMode, HUDiniDB.sortMode, HUDiniDB.perRow,
		table.concat(active, ","), HUDiniDB.autoBars and "auto" or "manual"))
	for i, e in ipairs(HUDini.spells) do
		local name
		if e.spellID then
			name = C_Spell.GetSpellName(e.spellID) or ("spell " .. e.spellID)
		else
			name = C_Item.GetItemNameByID(e.itemID) or ("item " .. e.itemID)
		end
		Detail(("  %2d. r%d c%-2d %s slot %3d  %-26s %s"):format(
			i, e.row + 1, e.col + 1, e.barName, e.slot, name,
			e.key ~= "" and e.key or "(no bind)"))
	end
end)
-- locale: end

-- Which of the 12.x calls HUDini leans on this client has.
ns.AddDebugTool("api", 2, "debug.api", function()
	local function Mark(v) return v and "|cff33ff33yes|r" or "|cffff3333no|r" end
	local function Has(t, k) return Mark(t and t[k]) end
	Say(Text("debug.apiTitle"))
	Detail("  C_ActionBar.RegisterActionUIButton   " .. Has(C_ActionBar, "RegisterActionUIButton"))
	Detail("  C_ActionBar.GetActionCooldownDuration " .. Has(C_ActionBar, "GetActionCooldownDuration"))
	Detail("  C_ActionBar.IsUsableAction            " .. Has(C_ActionBar, "IsUsableAction"))
	Detail("  C_ActionBar.IsActionInRange           " .. Has(C_ActionBar, "IsActionInRange"))
	Detail("  C_AssistedCombat.GetNextCastSpell     " .. Has(C_AssistedCombat, "GetNextCastSpell"))
	Detail("  C_Spell.GetSpellCooldown              " .. Has(C_Spell, "GetSpellCooldown"))
	Detail("  C_Spell.GetSpellCooldownDuration      " .. Has(C_Spell, "GetSpellCooldownDuration"))
	-- A frame a patch renamed: its hide option then does nothing.
	local gone = ns.MissingBlizzardFrames()
	Detail("  game frames HUDini can hide           " .. (#gone == 0 and Mark(true) or Mark(false) .. " " .. table.concat(gone, ", "))) -- locale: skip a debug report
	ns.ReportBars(Detail)
	ns.ReportAlerts(Detail)
	Detail("  Cooldown:SetCooldownFromDurationObject " ..
		Mark(HUDini.icons[1] and HUDini.icons[1].cd.SetCooldownFromDurationObject))
end)
