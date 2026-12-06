local Presentation = require(script.Parent.Presentation)
local Color = Presentation.Color

local ModelPreview = {}

function ModelPreview.mount(parent, name, position, size, portrait)
	local frame = Presentation.frame(parent, name, position, size, Color.Background)
	Presentation.stroke(frame)
	local viewport = Instance.new("ViewportFrame")
	viewport.Name = "ModelViewport"
	viewport.Position = UDim2.fromOffset(2, 2)
	viewport.Size = UDim2.new(1, -4, 1, -45)
	viewport.BorderSizePixel = 0
	viewport.BackgroundColor3 = Color3.fromRGB(24, 31, 30)
	viewport.Ambient = Color3.fromRGB(181, 189, 182)
	viewport.LightColor = Color3.fromRGB(241, 230, 207)
	viewport.LightDirection = Vector3.new(-0.48, -0.77, 0.56)
	viewport.Parent = frame

	local world = Instance.new("WorldModel")
	world.Name = "PreviewWorld"
	world.Parent = viewport
	local camera = Instance.new("Camera")
	camera.Name = "PreviewCamera"
	camera.FieldOfView = portrait and 32 or 33
	camera.Parent = viewport
	viewport.CurrentCamera = camera

	local angle = portrait and math.rad(25) or math.rad(67)
	local active
	local currentKey
	local center
	local modelSize
	local view = {}

	local function frameModel()
		if not center then
			return
		end
		local bounds = viewport.AbsoluteSize
		local aspect = bounds.Y > 0 and bounds.X / bounds.Y or (portrait and 1 or 1.8)
		local verticalFov = math.rad(camera.FieldOfView / 2)
		local halfFov = math.min(verticalFov, math.atan(math.tan(verticalFov) * math.max(aspect, 0.4)))
		local direction = Vector3.new(math.sin(angle), portrait and 0.13 or 0.28, -math.cos(angle)).Unit
		local side = direction:Cross(Vector3.yAxis).Unit
		local up = side:Cross(direction).Unit
		local half = modelSize * 0.5
		local function extent(axis)
			return math.abs(axis.X) * half.X + math.abs(axis.Y) * half.Y + math.abs(axis.Z) * half.Z
		end
		local horizontalFov = math.atan(math.tan(verticalFov) * math.max(aspect, 0.4))
		local aimDistance = math.max(
			extent(side) / math.tan(horizontalFov),
			extent(up) / math.tan(verticalFov),
			0.16 / math.sin(halfFov)
		)
		local distance = aimDistance * 1.12 + extent(direction)
		camera.CFrame = CFrame.lookAt(center + direction * distance, center)
		camera.Focus = CFrame.new(center)
	end

	local function cameraButton(direction, caption, x)
		local control = Presentation.button(frame, "Rotate" .. direction, caption, UDim2.new(0.5, x, 1, -38), UDim2.fromOffset(52, 32), function()
			angle += math.rad(tonumber(direction))
			frameModel()
		end)
		control.TextSize = 15
	end
	cameraButton("-25", "←", -63)
	cameraButton("25", "→", 11)
	viewport:GetPropertyChangedSignal("AbsoluteSize"):Connect(frameModel)

	function view.show(key, build)
		if key == currentKey then
			return
		end
		if active then
			active:Destroy()
			active = nil
		end
		currentKey = key
		active = build()
		if not active then
			center, modelSize = nil, nil
			return
		end
		active.Parent = world
		for _, part in ipairs(active:GetDescendants()) do
			if part:IsA("BasePart") then
				part.Anchored = true
				part.CanCollide = false
				part.CanTouch = false
				part.CanQuery = false
			end
		end
		local bounds, modelBounds = active:GetBoundingBox()
		center, modelSize = bounds.Position, modelBounds
		frameModel()
	end

	return view
end

return ModelPreview
