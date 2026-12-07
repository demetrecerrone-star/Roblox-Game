local Presentation = {}

Presentation.Color = {
	Background = Color3.fromRGB(13, 17, 18),
	Panel = Color3.fromRGB(23, 28, 27),
	Surface = Color3.fromRGB(34, 41, 39),
	Hover = Color3.fromRGB(49, 59, 52),
	Border = Color3.fromRGB(69, 81, 72),
	Text = Color3.fromRGB(239, 239, 225),
	Muted = Color3.fromRGB(175, 183, 172),
	Accent = Color3.fromRGB(203, 214, 148),
	Rookwell = Color3.fromRGB(168, 197, 220),
	Harrow = Color3.fromRGB(219, 183, 128),
	Warning = Color3.fromRGB(245, 158, 144),
}
local Color = Presentation.Color

function Presentation.frame(parent, name, position, size, color, transparency)
	local frame = Instance.new("Frame")
	frame.Name = name
	frame.BorderSizePixel = 0
	frame.Position = position
	frame.Size = size
	frame.BackgroundColor3 = color or Color.Panel
	frame.BackgroundTransparency = transparency or 0
	frame.Parent = parent
	return frame
end

function Presentation.label(parent, text, position, size, fontSize, color, bold)
	local label = Instance.new("TextLabel")
	label.Name = "Label"
	label.Position = position
	label.Size = size
	label.BackgroundTransparency = 1
	label.Font = bold and Enum.Font.GothamBold or Enum.Font.GothamMedium
	label.Text = text
	label.TextSize = fontSize
	label.TextColor3 = color or Color.Text
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.TextTruncate = Enum.TextTruncate.AtEnd
	label.Parent = parent
	return label
end

function Presentation.stroke(parent, color, transparency)
	local stroke = Instance.new("UIStroke")
	stroke.Name = "Outline"
	stroke.Color = color or Color.Border
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Transparency = transparency or 0
	stroke.Parent = parent
	return stroke
end

function Presentation.button(parent, name, text, position, size, callback, primary, palette)
	local button = Instance.new("TextButton")
	local background = if palette then palette.Background elseif primary then Color.Accent else Color.Surface
	local highlight = if palette then palette.Highlight elseif primary then Color.Text else Color.Hover
	local outline = if palette then palette.Outline else Color.Border
	button.Name = name
	button.Position = position
	button.Size = size
	button.BorderSizePixel = 0
	button.BackgroundColor3 = background
	button.TextColor3 = if primary then Color.Background else Color.Text
	button.Font = Enum.Font.GothamBold
	button.Text = text
	button.TextSize = 15
	button.TextTruncate = Enum.TextTruncate.AtEnd
	button.AutoButtonColor = false
	button.Active = true
	button.Selectable = true
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 3)
	corner.Parent = button
	local stroke = Presentation.stroke(button, outline)
	local function repaint()
		local selected = game:GetService("GuiService").SelectedObject == button
		button.BackgroundColor3 = selected and highlight or background
		stroke.Color = selected and Color.Accent or outline
		stroke.Thickness = selected and 2 or 1
	end
	button.SelectionGained:Connect(repaint)
	button.SelectionLost:Connect(repaint)
	button.MouseEnter:Connect(function()
		button.BackgroundColor3 = highlight
	end)
	button.MouseLeave:Connect(repaint)
	if callback then
		button.Activated:Connect(callback)
	end
	button.Parent = parent
	return button
end

function Presentation.touchButton(parent, text, position, size)
	local button = Presentation.button(parent, "Touch" .. text, text, position, size)
	button.TextSize = 11
	button.BackgroundTransparency = 0.2
	return button
end

function Presentation.clear(parent)
	for _, child in ipairs(parent:GetChildren()) do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
end

function Presentation.revealSelection(container, selected)
	local target = selected
	local parent = target and target.Parent
	while parent and parent ~= container do
		if parent:IsA("ScrollingFrame") and parent.ScrollingEnabled ~= false then
			local windowHeight = parent.AbsoluteWindowSize.Y
			local scroll = parent.CanvasPosition.Y
			local padding = 4
			if windowHeight > 0 then
				local top = target.AbsolutePosition.Y - parent.AbsolutePosition.Y
				local bottom = top + target.AbsoluteSize.Y
				local difference = 0
				if top < padding then
					difference = top - padding
				elseif bottom > windowHeight - padding then
					difference = bottom - (windowHeight - padding)
				end
				if difference ~= 0 then
					local limit = math.max(0, parent.AbsoluteCanvasSize.Y - windowHeight)
					parent.CanvasPosition = Vector2.new(parent.CanvasPosition.X, math.clamp(scroll + difference, 0, limit))
				end
			end
			target = parent
		end
		parent = parent.Parent
	end
end

function Presentation.scroller(parent, name, position, size)
	local frame = Instance.new("ScrollingFrame")
	frame.Name = name
	frame.Position = position
	frame.Size = size
	frame.BackgroundTransparency = 1
	frame.BorderSizePixel = 0
	frame.Active = true
	frame.AutomaticCanvasSize = Enum.AutomaticSize.Y
	frame.ScrollingDirection = Enum.ScrollingDirection.Y
	frame.CanvasSize = UDim2.fromOffset(0, 0)
	frame.ScrollBarThickness = 5
	frame.ScrollBarImageColor3 = Color.Muted
	frame.ClipsDescendants = true
	frame.Parent = parent
	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 5)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = frame
	return frame
end

function Presentation.listButton(parent, name, title, callback, order)
	local button = Presentation.button(parent, name, title, UDim2.fromOffset(0, 0), UDim2.new(1, -10, 0, 42), callback)
	button.LayoutOrder = order
	local padding = Instance.new("UIPadding")
	padding.PaddingLeft = UDim.new(0, 12)
	padding.Parent = button
	button.TextXAlignment = Enum.TextXAlignment.Left
	return button
end

return Presentation
