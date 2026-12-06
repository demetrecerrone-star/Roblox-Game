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
	local panel = Presentation.frame(parent, "RangeSettings", UDim2.fromOffset(380, 128), UDim2.fromOffset(468, 263), Color.Surface)
	Presentation.stroke(panel)
	local selectors = {}
	for index, row in ipairs(rows) do
		local key, caption, attribute, values = table.unpack(row)
		local top = 10 + (index - 1) * 62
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
	Presentation.button(panel, "RangeResetStats", "RESET STATS", UDim2.fromOffset(15, 213), UDim2.fromOffset(142, 36), function()
		lobby:FireServer("RangeConfigure", "ResetStats", true)
	end)
	local accuracy = Presentation.label(panel, "", UDim2.fromOffset(169, 213), UDim2.fromOffset(284, 36), 13, Color.Muted)
	accuracy.Name = "RangeStatsSummary"
	return function()
		for _, item in selectors do
			local selected = player:GetAttribute(item.attribute) == item.value
			item.button.TextColor3 = if selected then Color.Accent else Color.Text
		end
		accuracy.Text = RangePanel.scoreText(player)
	end
end

return RangePanel
