local GuiService = game:GetService("GuiService")
local Presentation = require(script.Parent.Presentation)
local TouchLayout = require(script.Parent.TouchLayout)
local Color = Presentation.Color

local SettingsPanel = {}

local function title(parent, text, x, y, width)
	return Presentation.label(parent, text, UDim2.fromOffset(x, y), UDim2.fromOffset(width, 32), 17, Color.Text, true)
end

local function button(parent, name, text, x, y, width, height, callback)
	return Presentation.button(parent, name, text, UDim2.fromOffset(x, y), UDim2.fromOffset(width, height), callback)
end

local function percent(value)
	return tostring(math.round(value * 100)) .. "%"
end

local function cycle(value, values)
	for index, nextValue in ipairs(values) do
		if value < nextValue - 0.001 then
			return values[index]
		end
	end
	return values[1]
end

local volumeLevels = { 0, 0.20, 0.40, 0.60, 0.80, 1 }
local audioSettings = {
	{ "MasterVolume", "Master volume", "masterVolume", volumeLevels, percent },
	{ "MusicVolume", "Music volume", "musicVolume", volumeLevels, percent },
	{ "EffectsVolume", "Effects volume", "effectsVolume", volumeLevels, percent },
}

local viewSettings = {
	{ "FieldOfView", "Field of view", "fieldOfView", { 60, 65, 70, 75, 80, 85, 90, 95 }, tostring },
	{ "TextSize", "Menu text size", "uiScale", { 0.88, 1, 1.12, 1.24 }, percent },
	{ "ReduceFlash", "Reduce flash effects", "reduceFlashes" },
	{ "ReduceMotion", "Reduce camera motion", "reducedMotion" },
	{ "Subtitles", "Campaign subtitles", "subtitles" },
	{ "Vibration", "Controller vibration", "vibration" },
	{ "ToggleAim", "Controller aim", "toggleAim", nil, function(value)
		return value and "TOGGLE" or "HOLD"
	end },
}

function SettingsPanel.open(panel, controller, onFocus)
	local selectedTab = "Display"
	local selectedAction = "fire"
	local body = Presentation.frame(panel, "SettingsBody", UDim2.fromOffset(24, 164), UDim2.fromOffset(824, 211), nil, 1)
	local notice = Presentation.label(panel, "", UDim2.fromOffset(24, 387), UDim2.fromOffset(566, 28), 15, Color.Muted)
	local fixed = {}
	local previewButtons = {}
	local renderBody

	local displayTab = button(panel, "DisplaySettings", "DISPLAY & INPUT", 24, 112, 202, 43, function()
		selectedTab = "Display"
		renderBody()
	end)
	local touchTab = button(panel, "TouchSettings", "TOUCH CONTROLS", 237, 112, 202, 43, function()
		selectedTab = "Touch"
		renderBody()
	end)
	local audioTab = button(panel, "AudioSettings", "AUDIO", 450, 112, 202, 43, function()
		selectedTab = "Audio"
		renderBody()
	end)
	button(panel, "SaveSettings", "APPLY SETTINGS", 624, 383, 224, 43, controller.save)

	local function toggle(setting)
		controller.edit({ [setting] = not controller.get()[setting] })
	end

	local function settingRow(parent, positionX, positionY, row)
		local name, label, key, values, format = table.unpack(row, 1, 6)
		title(parent, label, positionX, positionY + 5, 218)
		local control = button(parent, name, "", positionX + 225, positionY, 162, 43, function()
			if values then
				controller.edit({ [key] = cycle(controller.get()[key], values) })
			else
				toggle(key)
			end
		end)
		fixed[key] = { control, format }
		return control
	end

	local function drawDisplay()
		local first
		for index, row in ipairs(viewSettings) do
			local x = index > 4 and 423 or 0
			local y = (index - 1) % 4 * 53
			local control = settingRow(body, x, y, row)
			first = first or control
		end
		return first
	end

	local function drawAudio()
		local first
		for index, row in ipairs(audioSettings) do
			local control = settingRow(body, 0, (index - 1) * 58, row)
			first = first or control
		end
		return first
	end

	local selected
	local viewport = Vector2.new(700, 320)
	local function drawTouch()
		local scale = settingRow(body, 0, 0, { "TouchScale", "Button size", "touchScale", { 0.80, 0.90, 1, 1.12, 1.24, 1.35 }, percent })
		settingRow(body, 0, 49, { "TouchOpacity", "Button opacity", "touchOpacity", { 0.40, 0.60, 0.80, 1 }, percent })
		settingRow(body, 0, 98, { "TouchSide", "Action button side", "touchLeftHanded", nil, function(value)
			return value and "LEFT" or "RIGHT"
		end })
		selected = title(body, "", 0, 150, 145)
		local function nudge(deltaX, deltaY)
			local offset = controller.get().touchOffsets[selectedAction] or { x = 0, y = 0 }
			controller.edit({ touchOffsets = { [selectedAction] = {
				x = math.clamp(offset.x + deltaX, -0.45, 0.45),
				y = math.clamp(offset.y + deltaY, -0.45, 0.45),
			} } })
		end
		for index, direction in ipairs({
			{ "Left", "←", -0.035, 0 }, { "Right", "→", 0.035, 0 },
			{ "Up", "↑", 0, -0.05 }, { "Down", "↓", 0, 0.05 },
		}) do
			button(body, "Move" .. direction[1], direction[2], 147 + (index - 1) * 38, 149, 34, 40, function()
				nudge(direction[3], direction[4])
			end)
		end
		button(body, "ResetPosition", "RESET", 299, 149, 88, 40, function()
			controller.edit({ touchOffsets = { [selectedAction] = { x = 0, y = 0 } } })
		end)
		local preview = Presentation.frame(body, "TouchPreview", UDim2.fromOffset(422, 0), UDim2.fromOffset(402, 189), Color.Background)
		Presentation.stroke(preview)
		local guide = Presentation.label(preview, "Select a button to move it.", UDim2.fromOffset(7, 3), UDim2.fromOffset(390, 24), 12, Color.Muted)
		guide.TextXAlignment = Enum.TextXAlignment.Center
		for _, action in ipairs(TouchLayout.actions) do
			local sample = button(preview, "Position" .. action.key, action.label, 0, 0, 30, 30, function()
				selectedAction = action.key
			end)
			sample.TextSize = 9
			previewButtons[action.key] = sample
		end
		return scale
	end

	renderBody = function()
		Presentation.clear(body)
		table.clear(fixed)
		table.clear(previewButtons)
		selected = nil
		local focus = if selectedTab == "Audio" then drawAudio() elseif selectedTab == "Touch" then drawTouch() else drawDisplay()
		onFocus(focus)
	end

	renderBody()
	controller.load()
	return displayTab, function()
		local current = controller.get()
		displayTab.Text = selectedTab == "Display" and "•  DISPLAY & INPUT" or "DISPLAY & INPUT"
		touchTab.Text = selectedTab == "Touch" and "•  TOUCH CONTROLS" or "TOUCH CONTROLS"
		audioTab.Text = selectedTab == "Audio" and "•  AUDIO" or "AUDIO"
		for key, record in pairs(fixed) do
			local value = current[key]
			record[1].Text = record[2] and record[2](value) or (value and "ON" or "OFF")
		end
		if selected then
			selected.Text = string.upper(selectedAction) .. " POSITION"
			for key, sample in pairs(previewButtons) do
				TouchLayout.apply(sample, key, viewport, current, 0.62)
				local outline = sample:FindFirstChild("Outline")
				outline.Color = (key == selectedAction or GuiService.SelectedObject == sample) and Color.Accent or Color.Border
			end
		end
		notice.Text = controller.status()
	end
end

return SettingsPanel
