local Presentation = require(script.Parent.Presentation)
local Color = Presentation.Color

local RangePanel = {}

local rows = {
	{ "Distance", "Target distance", "RangeDistance", { { "Close" }, { "Mid" }, { "Far" } } },
	{ "Movement", "Target movement", "RangeMovement", { { "Stationary" }, { "Moving" } } },
	{ "Health", "Target health", "RangeTargetHealth", { { "Standard", "100 HP", 100 }, { "Hardcore", "30 HP", 30 } } },
}

function RangePanel.scoreText(player)
	local shots = player:GetAttribute("RangeShots") or 0
	local hits = player:GetAttribute("RangeHits") or 0
	local knockdowns = player:GetAttribute("RangeKnockdowns") or 0
	local accuracy = if shots > 0 then string.format("%d%%", math.round(hits / shots * 100)) else "–"
	return string.format("ACCURACY %s  •  DOWN %d", accuracy, knockdowns)
end

function RangePanel.hitText(player)
	local damage = player:GetAttribute("RangeLastDamage") or 0
	local knockdowns = player:GetAttribute("RangeKnockdowns") or 0
	local time = player:GetAttribute("RangeLastTimeToKill") or 0
	local damageText = if damage > 0 then string.format("DAMAGE %.1f", damage) else "DAMAGE –"
	local timeText = if knockdowns > 0 then string.format("TIME TO DOWN %.2fs", time) else "TIME TO DOWN –"
	return damageText .. "  •  " .. timeText
end

function RangePanel.mount(parent, player, lobby)
	local panel = Presentation.frame(parent, "RangeSettings", UDim2.fromOffset(380, 128), UDim2.fromOffset(468, 298), Color.Surface)
	Presentation.stroke(panel)
	local selectors = {}
	for index, row in ipairs(rows) do
		local key, caption, attribute, values = table.unpack(row)
		local top = 8 + (index - 1) * 56
		Presentation.label(panel, caption, UDim2.fromOffset(15, top), UDim2.fromOffset(430, 20), 14, Color.Muted, true)
		local width = math.floor((438 - (#values - 1) * 8) / #values)
		for optionIndex, value in ipairs(values) do
			local choice = value[1]
			local button = Presentation.button(panel, "Range" .. key .. choice, value[2] or string.upper(choice),
				UDim2.fromOffset(15 + (optionIndex - 1) * (width + 8), top + 21), UDim2.fromOffset(width, 34), function()
					lobby:FireServer("RangeConfigure", key, choice)
				end)
			table.insert(selectors, { button = button, attribute = attribute, value = value[3] or choice })
		end
	end
	Presentation.label(panel, "Shot audio", UDim2.fromOffset(15, 176), UDim2.fromOffset(130, 20), 14, Color.Muted, true)
	local audioStatus = Presentation.label(panel, "", UDim2.fromOffset(155, 176), UDim2.fromOffset(298, 20), 14, Color.Muted)
	audioStatus.Name = "RangeShotAudioStatus"
	audioStatus.TextXAlignment = Enum.TextXAlignment.Right
	local original = Presentation.button(panel, "RangeOriginalShotAudio", "ORIGINAL", UDim2.fromOffset(15, 197), UDim2.fromOffset(215, 40), function()
		player:SetAttribute("HORangeOriginalShots", true)
	end)
	local creatorStore = Presentation.button(panel, "RangeCreatorStoreShotAudio", "CREATOR STORE", UDim2.fromOffset(238, 197), UDim2.fromOffset(215, 40), function()
		player:SetAttribute("HORangeOriginalShots", false)
	end)
	original.NextSelectionRight = creatorStore
	creatorStore.NextSelectionLeft = original
	Presentation.button(panel, "RangeResetStats", "RESET STATS", UDim2.fromOffset(15, 252), UDim2.fromOffset(142, 36), function()
		lobby:FireServer("RangeConfigure", "ResetStats", true)
	end)
	local accuracy = Presentation.label(panel, "", UDim2.fromOffset(169, 252), UDim2.fromOffset(284, 36), 13, Color.Muted)
	accuracy.Name = "RangeStatsSummary"
	return function()
		for _, item in selectors do
			local selected = player:GetAttribute(item.attribute) == item.value
			item.button.TextColor3 = if selected then Color.Accent else Color.Text
		end
		local useOriginal = player:GetAttribute("HORangeOriginalShots") == true
		original.TextColor3 = if useOriginal then Color.Accent else Color.Text
		creatorStore.TextColor3 = if useOriginal then Color.Text else Color.Accent
		local character = player.Character
		local category = character and character:GetAttribute("WeaponCategory")
		local ready = category and player:GetAttribute("HORangePreviewReady_" .. category)
		audioStatus.Text = if useOriginal then "" elseif ready then "Preview ready"
			elseif ready == false then "Preview unavailable • using original" else "Original audio for this weapon"
		accuracy.Text = RangePanel.scoreText(player)
	end
end

return RangePanel
