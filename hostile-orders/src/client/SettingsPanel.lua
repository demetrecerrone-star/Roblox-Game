local GuiService = game:GetService("GuiService")
local UserInputService = game:GetService("UserInputService")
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
	{ "CampaignNarration", "Read campaign dialogue", "campaignNarration" },
	{ "CampaignVoiceVolume", "Dialogue volume", "voiceVolume", volumeLevels, percent },
}

local sensitivityLevels = { 0.25, 0.50, 0.75, 1, 1.25, 1.50, 1.75, 2 }
local lookModes = {
	{ "Camera Look", "LookSensitivity", "lookSensitivity" },
	{ "Aim Down Sights", "AimSensitivity", "aimSensitivity" },
	{ "Magnified Scope", "ScopeSensitivity", "scopeSensitivity" },
}
local lookOptions = {
	{ "InvertX", "Invert horizontal", "invertX" },
	{ "InvertY", "Invert vertical", "invertY" },
	{ "RightStickDeadzone", "Stick dead zone", "controllerDeadzone", { 0.05, 0.10, 0.15, 0.20, 0.25, 0.30, 0.35 }, function(value)
		return value == 0.15 and "DEFAULT" or percent(value)
	end },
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

local touchSettings = {
	{ "TouchScale", "Button size", "touchScale", { 0.80, 0.90, 1, 1.12, 1.24, 1.35 }, percent },
	{ "TouchOpacity", "Button opacity", "touchOpacity", { 0.40, 0.60, 0.80, 1 }, percent },
	{ "TouchSide", "Action button side", "touchLeftHanded", nil, function(value)
		return value and "LEFT" or "RIGHT"
	end },
}

local tabs = {
	{ "Display", "DISPLAY & INPUT", "DISPLAY" },
	{ "Look", "LOOK", "LOOK" },
	{ "Touch", "TOUCH CONTROLS", "TOUCH" },
	{ "Audio", "AUDIO", "AUDIO" },
}

local directions = {
	{ "Left", "←", -0.035, 0 }, { "Right", "→", 0.035, 0 },
	{ "Up", "↑", 0, -0.05 }, { "Down", "↓", 0, 0.05 },
}

local nativeInset, nativeBodyY = 16, 116
local nativeRowHeight, nativeRowStep = 48, 54

local function columnButton(parent, name, text, index, count, y, callback)
	local gap = 7
	return Presentation.button(parent, name, text,
		UDim2.new((index - 1) / count, gap * (index - 1) / count, 0, y),
		UDim2.new(1 / count, -gap * (count - 1) / count, 0, nativeRowHeight), callback)
end

function SettingsPanel.open(panel, controller, onFocus, openTouchEditor, nativeTouch, initialTab)
	local selectedTab = initialTab or "Display"
	local selectedAction = "fire"
	local body = Presentation.frame(panel, "SettingsBody", UDim2.fromOffset(24, 164), UDim2.fromOffset(824, 211), nil, 1)
	local notice = Presentation.label(panel, "", UDim2.fromOffset(24, 387), UDim2.fromOffset(566, 28), 15, Color.Muted)
	notice.Name = "SettingsStatus"
	local fixed = {}
	local previewButtons = {}
	local tabButtons = {}
	local renderBody
	local nativeBodyHeight
	local tabParent = panel
	if nativeTouch then
		tabParent = Presentation.frame(panel, "SettingsTabs", UDim2.fromOffset(nativeInset, 60),
			UDim2.new(1, -nativeInset * 2, 0, nativeRowHeight), nil, 1)
	end

	for index, tab in ipairs(tabs) do
		local id, label, short = table.unpack(tab)
		local function selectTab()
			selectedTab = id
			renderBody()
		end
		tabButtons[id] = if nativeTouch then columnButton(tabParent, id .. "Settings", short, index, #tabs, 0, selectTab)
			else button(panel, id .. "Settings", label, 24 + (index - 1) * 209, 112, 196, 43, selectTab)
	end
	local apply = button(panel, "SaveSettings", "APPLY SETTINGS", 624, 383, 224, 43, controller.save)
	local function layoutNative()
		local footerY = nativeBodyY + nativeBodyHeight + 10
		body.Position = UDim2.fromOffset(nativeInset, nativeBodyY)
		body.Size = UDim2.new(1, -nativeInset * 2, 0, nativeBodyHeight)
		notice.Position = UDim2.fromOffset(nativeInset, footerY)
		notice.Size = UDim2.new(1, -nativeInset * 2 - 164, 0, nativeRowHeight)
		apply.Position = UDim2.new(1, -nativeInset - 156, 0, footerY)
		apply.Size = UDim2.fromOffset(156, nativeRowHeight)
		return footerY + nativeRowHeight + 14
	end

	local function toggle(setting)
		controller.edit({ [setting] = not controller.get()[setting] })
	end

	local function settingRow(parent, positionX, positionY, row, width)
		local name, label, key, values, format = table.unpack(row, 1, 6)
		local function edit()
			if values then
				controller.edit({ [key] = cycle(controller.get()[key], values) })
			else
				toggle(key)
			end
		end
		local control
		if nativeTouch then
			local controlWidth = 84
			Presentation.label(parent, label, UDim2.fromOffset(0, positionY),
				UDim2.new(1, -controlWidth - 7, 0, nativeRowHeight), 15, Color.Text, true)
			control = Presentation.button(parent, name, "", UDim2.new(1, -controlWidth, 0, positionY),
				UDim2.fromOffset(controlWidth, nativeRowHeight), edit)
		else
			local controlWidth = if width then 84 else 162
			local labelWidth = (width or 387) - controlWidth - 7
			title(parent, label, positionX, positionY + 5, labelWidth)
			control = button(parent, name, "", positionX + labelWidth + 7, positionY, controlWidth, 43, edit)
		end
		fixed[key] = { control, format }
		return control
	end

	local function nativeRows(rows)
		local first
		for index, row in ipairs(rows) do
			local control = settingRow(body, 0, (index - 1) * nativeRowStep, row)
			first = first or control
		end
		nativeBodyHeight = #rows * nativeRowStep - (nativeRowStep - nativeRowHeight)
		return first
	end

	local function drawDisplay()
		if nativeTouch then
			return nativeRows(viewSettings)
		end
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
		if nativeTouch then
			return nativeRows(audioSettings)
		end
		local first
		for index, row in ipairs(audioSettings) do
			local x = if index <= 3 then 0 else 423
			local control = settingRow(body, x, (index - 1) % 3 * 58, row)
			first = first or control
		end
		return first
	end

	local function drawLook()
		local first
		if nativeTouch then
			local sectionHeight = 90
			for index, mode in ipairs(lookModes) do
				local caption, name, key = table.unpack(mode)
				local y = (index - 1) * sectionHeight
				title(body, caption, 0, y, 250)
				local horizontal = Presentation.frame(body, "Horizontal", UDim2.fromOffset(0, y + 32),
					UDim2.new(0.5, -10, 0, nativeRowHeight), nil, 1)
				local vertical = Presentation.frame(body, "Vertical", UDim2.new(0.5, 10, 0, y + 32),
					UDim2.new(0.5, -10, 0, nativeRowHeight), nil, 1)
				local control = settingRow(horizontal, 0, 0, { name, "Horizontal", key, sensitivityLevels, percent })
				settingRow(vertical, 0, 0, { name .. "Y", "Vertical", key .. "Y", sensitivityLevels, percent })
				first = first or control
			end
			local optionsY = #lookModes * sectionHeight + 8
			Presentation.frame(body, "LookOptionsRule", UDim2.fromOffset(0, optionsY - 8), UDim2.new(1, 0, 0, 1), Color.Border)
			for index, row in ipairs(lookOptions) do
				settingRow(body, 0, optionsY + (index - 1) * nativeRowStep, row)
			end
			nativeBodyHeight = optionsY + (#lookOptions - 1) * nativeRowStep + nativeRowHeight
			return first
		end
		Presentation.frame(body, "LookOptionsRule", UDim2.fromOffset(0, 141), UDim2.fromOffset(812, 1), Color.Border)
		for index, mode in ipairs(lookModes) do
			local caption, name, key = table.unpack(mode)
			local x = (index - 1) * 278
			title(body, caption, x, 0, 256)
			local control = settingRow(body, x, 38, { name, "Horizontal", key, sensitivityLevels, percent }, 256)
			settingRow(body, x, 88, { name .. "Y", "Vertical", key .. "Y", sensitivityLevels, percent }, 256)
			settingRow(body, x, 153, lookOptions[index], 256)
			first = first or control
		end
		return first
	end

	local selected
	local editLayout
	local preview
	local viewport = Vector2.new(700, 320)
	local function nudge(deltaX, deltaY)
		local offset = controller.get().touchOffsets[selectedAction] or { x = 0, y = 0 }
		controller.edit({ touchOffsets = { [selectedAction] = {
			x = math.clamp(offset.x + deltaX, -0.45, 0.45),
			y = math.clamp(offset.y + deltaY, -0.45, 0.45),
		} } })
	end
	local function resetPosition()
		controller.edit({ touchOffsets = { [selectedAction] = { x = 0, y = 0 } } })
	end
	local function drawNativeTouch()
		editLayout = Presentation.button(body, "OpenTouchHudEditor", "DRAG TO EDIT HUD", UDim2.fromOffset(0, 0),
			UDim2.new(1, 0, 0, nativeRowHeight), openTouchEditor)
		editLayout.TextColor3 = Color.Accent
		for index, row in ipairs(touchSettings) do
			settingRow(body, 0, 58 + (index - 1) * nativeRowStep, row)
		end
		local actionY, columnCount = 226, 5
		for index, action in ipairs(TouchLayout.actions) do
			local column = (index - 1) % columnCount + 1
			local y = actionY + math.floor((index - 1) / columnCount) * nativeRowStep
			local sample = columnButton(body, "Position" .. action.key, action.label, column, columnCount, y, function()
				selectedAction = action.key
			end)
			sample.TextSize = 13
			previewButtons[action.key] = sample
		end
		local labelY = actionY + math.ceil(#TouchLayout.actions / columnCount) * nativeRowStep
		selected = title(body, "", 0, labelY, 220)
		local nudgeY = labelY + 32
		for index, direction in ipairs(directions) do
			local control = columnButton(body, "Move" .. direction[1], direction[2], index, #directions + 1, nudgeY, function()
				nudge(direction[3], direction[4])
			end)
			control.TextSize = 20
		end
		columnButton(body, "ResetPosition", "RESET", #directions + 1, #directions + 1, nudgeY, resetPosition)
		nativeBodyHeight = nudgeY + nativeRowHeight
		return editLayout
	end
	local function drawTouch()
		if nativeTouch then
			return drawNativeTouch()
		end
		local scale
		for index, row in ipairs(touchSettings) do
			local control = settingRow(body, 0, (index - 1) * 49, row)
			scale = scale or control
		end
		selected = title(body, "", 0, 150, 145)
		for index, direction in ipairs(directions) do
			button(body, "Move" .. direction[1], direction[2], 147 + (index - 1) * 38, 149, 34, 40, function()
				nudge(direction[3], direction[4])
			end)
		end
		button(body, "ResetPosition", "RESET", 299, 149, 88, 40, resetPosition)
		editLayout = button(body, "OpenTouchHudEditor", "DRAG TO EDIT HUD", 422, 0, 402, 42, openTouchEditor)
		preview = Presentation.frame(body, "TouchPreview", UDim2.fromOffset(422, 50), UDim2.fromOffset(402, 147), Color.Background)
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
		editLayout = nil
		preview = nil
		local focus = if selectedTab == "Audio" then drawAudio() elseif selectedTab == "Touch" then drawTouch()
			elseif selectedTab == "Look" then drawLook() else drawDisplay()
		if nativeTouch then
			layoutNative()
		end
		onFocus(focus)
	end

	renderBody()
	controller.load()
	return tabButtons[selectedTab] or tabButtons.Display, function()
		local current = controller.get()
		for _, tab in ipairs(tabs) do
			local id, label, short = table.unpack(tab)
			local control = tabButtons[id]
			local active = id == selectedTab
			if nativeTouch then
				local outline = control:FindFirstChild("Outline")
				outline.Color = if active then Color.Accent else Color.Border
				outline.Thickness = if active then 2 else 1
				control.TextColor3 = if active then Color.Accent else Color.Text
			else
				control.Text = if active then "•  " .. label else label
			end
		end
		for key, record in pairs(fixed) do
			local value = current[key]
			record[1].Text = record[2] and record[2](value) or (value and "ON" or "OFF")
		end
		if selected then
			local gamepad = UserInputService.PreferredInput == Enum.PreferredInput.Gamepad
			editLayout.Visible = not gamepad
			if preview then
				preview.Position = UDim2.fromOffset(422, gamepad and 0 or 50)
				preview.Size = UDim2.fromOffset(402, gamepad and 189 or 147)
			end
			selected.Text = string.upper(selectedAction) .. " POSITION"
			for key, sample in pairs(previewButtons) do
				if preview then
					TouchLayout.apply(sample, key, viewport, current, gamepad and 0.57 or 0.44)
				end
				local outline = sample:FindFirstChild("Outline")
				outline.Color = (key == selectedAction or GuiService.SelectedObject == sample) and Color.Accent or Color.Border
			end
		end
		notice.Text = controller.status()
	end, if nativeTouch then layoutNative else nil, function()
		return selectedTab
	end
end

return SettingsPanel
