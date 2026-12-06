local GuiService = game:GetService("GuiService")
local UserInputService = game:GetService("UserInputService")

local Presentation = require(script.Parent.Presentation)
local TouchLayout = require(script.Parent.TouchLayout)

local TouchHudEditor = {}
local Color = Presentation.Color
local zeroOffset = { x = 0, y = 0 }
local maxOffset = 0.45

local function movedOffset(startCenter, startOffset, delta, defaultCenter, margin)
	local target = math.clamp(startCenter + delta, margin, 1 - margin)
	if math.abs(target - startCenter) < 0.000001 then
		return startOffset
	end
	return math.clamp(target - defaultCenter, -maxOffset, maxOffset)
end

function TouchHudEditor.open(parent, settings, onApply, onCancel)
	local original = {}
	for key, offset in pairs(settings.touchOffsets or {}) do
		original[key] = { x = offset.x, y = offset.y }
	end
	local draft = table.clone(settings)
	draft.touchOffsets = table.clone(original)
	local defaults = table.clone(settings)
	defaults.touchOffsets = {}

	local root = Presentation.frame(parent, "TouchHudEditor", UDim2.fromScale(0, 0), UDim2.fromScale(1, 1), Color3.new(1, 1, 1))
	root.Active = true
	root.ClipsDescendants = true
	root.ZIndex = 20
	local gradient = Instance.new("UIGradient")
	gradient.Color = ColorSequence.new(Color.Surface, Color.Background)
	gradient.Rotation = 120
	gradient.Parent = root

	local reticle = Presentation.frame(root, "Reticle", UDim2.fromScale(0.5, 0.5), UDim2.fromOffset(24, 24), nil, 1)
	reticle.AnchorPoint = Vector2.new(0.5, 0.5)
	for _, line in ipairs({ { 0, 11, 6, 2 }, { 18, 11, 6, 2 }, { 11, 0, 2, 6 }, { 11, 18, 2, 6 } }) do
		Presentation.frame(reticle, "ReticleLine", UDim2.fromOffset(line[1], line[2]), UDim2.fromOffset(line[3], line[4]), Color.Muted, 0.25)
	end

	local toolbar = Presentation.frame(root, "Toolbar", UDim2.fromScale(0, 0), UDim2.new(1, 0, 0, 58), Color.Panel)
	toolbar.ZIndex = 2
	Presentation.frame(toolbar, "Rule", UDim2.new(0, 0, 1, -1), UDim2.new(1, 0, 0, 1), Color.Border)
	local heading = Presentation.label(toolbar, "TOUCH HUD", UDim2.fromOffset(12, 6), UDim2.fromOffset(160, 23), 16, Color.Text, true)
	local hint = Presentation.label(toolbar, "Drag buttons into position.", UDim2.fromOffset(12, 29), UDim2.fromOffset(160, 20), 13, Color.Muted)

	local drag
	local closed = false
	local connections = {}
	local buttons = {}

	local function stopDrag()
		if drag then
			local previous = drag
			drag = nil
			previous.stateConnection:Disconnect()
			if not closed then
				local button = buttons[previous.key]
				button.ZIndex = 3
				button.Outline.Color = Color.Border
				button.Outline.Thickness = 1
			end
		end
	end

	local function dispose()
		if closed then
			return false
		end
		closed = true
		stopDrag()
		for _, connection in ipairs(connections) do
			connection:Disconnect()
		end
		return true
	end

	local function close()
		if dispose() then
			root:Destroy()
		end
	end

	local function changedOffsets()
		local changes = {}
		for key, offset in pairs(draft.touchOffsets) do
			local prior = original[key] or zeroOffset
			if prior.x ~= offset.x or prior.y ~= offset.y then
				changes[key] = offset
			end
		end
		for key, prior in pairs(original) do
			if draft.touchOffsets[key] == nil and (prior.x ~= 0 or prior.y ~= 0) then
				changes[key] = { x = 0, y = 0 }
			end
		end
		return changes
	end

	local function layoutButtons()
		local viewport = root.AbsoluteSize
		for key, button in pairs(buttons) do
			TouchLayout.apply(button, key, viewport, draft)
			button.TextSize = math.clamp(math.floor(button.Size.X.Offset * 0.23), 8, 14)
		end
	end

	local function toolbarButton(name, label, action)
		local button = Presentation.button(root, name, label, UDim2.fromOffset(0, 0), UDim2.fromOffset(80, 44), function()
			if not closed then
				action()
			end
		end)
		button.ZIndex = 5
		return button
	end

	local reset = toolbarButton("TouchHudReset", "RESET", function()
		stopDrag()
		for key in pairs(buttons) do
			draft.touchOffsets[key] = nil
		end
		layoutButtons()
	end)
	local cancel = toolbarButton("TouchHudCancel", "CANCEL", function()
		close()
		onCancel()
	end)
	local apply = toolbarButton("TouchHudApply", "APPLY", function()
		local changes = changedOffsets()
		close()
		onApply(changes)
	end)
	apply.TextColor3 = Color.Accent
	apply.Outline.Color = Color.Accent

	local function layout()
		stopDrag()
		local width = root.AbsoluteSize.X
		local controlWidth = math.clamp(math.floor((width - 88) / 3), 52, 96)
		local titleWidth = math.max(0, width - (controlWidth + 6) * 3 - 18)
		heading.Size = UDim2.fromOffset(titleWidth, 23)
		hint.Size = UDim2.fromOffset(titleWidth, 20)
		hint.Visible = titleWidth >= 160
		heading.Position = UDim2.fromOffset(12, if hint.Visible then 6 else 17)
		for index, button in ipairs({ apply, cancel, reset }) do
			button.Position = UDim2.new(1, -8 - (controlWidth + 6) * (index - 1) - controlWidth, 0, 7)
			button.Size = UDim2.fromOffset(controlWidth, 44)
			button.TextSize = if controlWidth < 65 then 12 else 14
		end
		layoutButtons()
	end

	local function beginDrag(key, input)
		local inputType = input.UserInputType
		local mouse = inputType == Enum.UserInputType.MouseButton1
		local viewport = root.AbsoluteSize
		if closed or drag or (not mouse and inputType ~= Enum.UserInputType.Touch) or viewport.X <= 1 or viewport.Y <= 1 then
			return
		end
		local x, y, size = TouchLayout.bounds(key, viewport, draft)
		local baseX, baseY = TouchLayout.bounds(key, viewport, defaults)
		local margin = size * 0.5 + 4
		drag = {
			key = key, input = input, mouse = mouse, start = input.Position, viewport = viewport,
			x = x, y = y, baseX = baseX, baseY = baseY,
			marginX = math.min(0.5, margin / viewport.X), marginY = math.min(0.5, margin / viewport.Y),
			offset = draft.touchOffsets[key] or zeroOffset,
		}
		drag.stateConnection = input:GetPropertyChangedSignal("UserInputState"):Connect(function()
			if drag and drag.input == input and (input.UserInputState == Enum.UserInputState.End
				or input.UserInputState == Enum.UserInputState.Cancel) then
				stopDrag()
			end
		end)
		local button = buttons[key]
		button.ZIndex = 4
		button.Outline.Color = Color.Accent
		button.Outline.Thickness = 2
	end

	for _, action in ipairs(TouchLayout.actions) do
		local button = Presentation.touchButton(root, action.label, UDim2.fromOffset(0, 0), UDim2.fromOffset(0, 0))
		button.Name = "EditTouch" .. action.label
		button.Selectable = false
		button.ZIndex = 3
		buttons[action.key] = button
		button.InputBegan:Connect(function(input)
			beginDrag(action.key, input)
		end)
	end

	local function connect(signal, callback)
		table.insert(connections, signal:Connect(callback))
	end

	connect(UserInputService.InputChanged, function(input)
		if not drag or (drag.mouse and input.UserInputType ~= Enum.UserInputType.MouseMovement)
			or (not drag.mouse and input ~= drag.input) then
			return
		end
		local viewport = root.AbsoluteSize
		if viewport ~= drag.viewport then
			stopDrag()
			return
		end
		-- Use total displacement from capture, so a clamped button never accumulates hidden drift.
		local delta = input.Position - drag.start
		draft.touchOffsets[drag.key] = {
			x = movedOffset(drag.x, drag.offset.x, delta.X / viewport.X, drag.baseX, drag.marginX),
			y = movedOffset(drag.y, drag.offset.y, delta.Y / viewport.Y, drag.baseY, drag.marginY),
		}
		TouchLayout.apply(buttons[drag.key], drag.key, viewport, draft)
	end)
	connect(UserInputService.InputEnded, function(input)
		if drag and (input == drag.input or (drag.mouse and input.UserInputType == Enum.UserInputType.MouseButton1)) then
			stopDrag()
		end
	end)
	connect(UserInputService.WindowFocusReleased, stopDrag)
	connect(GuiService.MenuOpened, stopDrag)
	connect(root:GetPropertyChangedSignal("AbsoluteSize"), layout)
	connect(root.Destroying, dispose)
	layout()
	return close
end

return TouchHudEditor
