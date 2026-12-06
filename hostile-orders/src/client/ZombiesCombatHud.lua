local Presentation = require(script.Parent.Presentation)
local ResponsiveLayout = require(script.Parent.ResponsiveLayout)
local Color = Presentation.Color

local ZombiesCombatHud = {}
local badgeText = {
	trauma_kit = { "TRAUMA", "HP+" },
	rapid_recovery = { "RECOVER", "REG" },
	quick_handling = { "HANDLE", "FAST" },
	endurance = { "ENDURE", "RUN" },
	team_medic = { "MEDIC", "REV" },
	supply_harness = { "SUPPLY", "KIT" },
}

function ZombiesCombatHud.mount(parent, ammo, health, catalog)
	local equipment = Presentation.frame(ammo, "ZombiesEquipmentCompact", UDim2.fromOffset(10, 33),
		UDim2.new(1, -20, 0, 13), nil, 1)
	local lethal = Presentation.label(equipment, "", UDim2.fromScale(0, 0), UDim2.fromScale(0.5, 1), 11, Color.Text, true)
	local tactical = Presentation.label(equipment, "", UDim2.fromScale(0.5, 0), UDim2.fromScale(0.5, 1), 11, Color.Text, true)
	lethal.Name = "ZombiesFragCount"
	tactical.Name = "ZombiesFlashCount"
	tactical.TextXAlignment = Enum.TextXAlignment.Right
	equipment.Visible = false

	local badges = Presentation.frame(parent, "ZombiesSurvivalUpgrades", UDim2.fromOffset(0, 0),
		UDim2.fromOffset(0, 0), nil, 1)
	badges.Visible = false
	local icons = {}
	for index, upgrade in ipairs(catalog.Upgrades) do
		local badge = Presentation.frame(badges, upgrade.id, UDim2.fromOffset(0, 0), UDim2.fromOffset(0, 0), Color.Surface)
		Presentation.stroke(badge)
		local label = Presentation.label(badge, "", UDim2.fromOffset(3, 0), UDim2.new(1, -6, 1, 0), 11, Color.Accent, true)
		label.TextXAlignment = Enum.TextXAlignment.Center
		icons[index] = { badge = badge, label = label, name = string.upper(upgrade.name), short = badgeText[upgrade.id] }
	end
	local obstacles = { ammo, health, parent:FindFirstChild("SurvivalTeam") }
	local active = {}
	local knownBounds = {}
	local lastViewport, lastSettings, lastCount, lastLayout

	local function badgeLayout(viewport, settings, count)
		local changed = viewport ~= lastViewport or settings ~= lastSettings or count ~= lastCount
		for index, frame in ipairs(obstacles) do
			local known = knownBounds[index]
			if frame.Visible and (not known or known.position ~= frame.Position or known.size ~= frame.Size) then
				knownBounds[index] = { position = frame.Position, size = frame.Size }
				changed = true
			elseif not frame.Visible and known then
				knownBounds[index] = nil
				changed = true
			end
		end
		if changed then
			lastLayout = ResponsiveLayout.zombiesUpgrades(viewport, settings, count, obstacles)
			lastViewport, lastSettings, lastCount = viewport, settings, count
		end
		return lastLayout
	end

	return function(character, compact, viewport, touchSettings)
		equipment.Visible = character ~= nil and compact == true
		if equipment.Visible then
			local frags = character:GetAttribute("ZombiesLethalCharges")
			local flashes = character:GetAttribute("ZombiesTacticalCharges")
			lethal.Text = string.format("FRAG %d", frags)
			tactical.Text = string.format("FLASH %d", flashes)
			lethal.TextColor3 = if frags > 0 then Color.Accent else Color.Muted
			tactical.TextColor3 = if flashes > 0 then Color.Accent else Color.Muted
		end

		local mask = character and character:GetAttribute("ZombiesUpgradeMask") or 0
		table.clear(active)
		for index, icon in ipairs(icons) do
			local owned = type(mask) == "number" and bit32.btest(mask, bit32.lshift(1, index - 1))
			icon.badge.Visible = owned
			if owned then
				table.insert(active, icon)
			end
		end
		local layout = if #active > 0 then badgeLayout(viewport, touchSettings, #active) else nil
		badges.Visible = layout ~= nil
		if not layout then
			return
		end
		badges.Position = UDim2.fromOffset(layout.x, layout.y)
		badges.Size = UDim2.fromOffset(layout.width, layout.height)
		for index, icon in ipairs(active) do
			icon.badge.Position = UDim2.fromOffset((index - 1) * (layout.badgeWidth + layout.gap), 0)
			icon.badge.Size = UDim2.fromOffset(layout.badgeWidth, layout.height)
			icon.label.Text = if layout.badgeWidth >= 109 then icon.name
				elseif layout.badgeWidth >= 54 then icon.short[1] else icon.short[2]
		end
	end
end

return ZombiesCombatHud
