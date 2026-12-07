local Presentation = require(script.Parent.Presentation)

local MenuBackdrop = {}
local rgb = Color3.fromRGB
local vector = Vector3.new

local function harbor(parent)
	local viewport = Instance.new("ViewportFrame")
	viewport.Name = "BlackHarborScene"
	viewport.Size = UDim2.fromScale(1, 1)
	viewport.BackgroundTransparency = 1
	viewport.BorderSizePixel = 0
	viewport.Ambient = rgb(156, 170, 171)
	viewport.LightColor = rgb(246, 220, 179)
	viewport.LightDirection = vector(-0.55, -0.82, -0.58)
	viewport.Parent = parent

	local camera = Instance.new("Camera")
	camera.FieldOfView = 43
	camera.CFrame = CFrame.lookAt(vector(26, 18, 40), vector(-7, 7, -23))
	camera.Parent = viewport
	viewport.CurrentCamera = camera

	local scene = Instance.new("Model")
	scene.Name = "Harbor"
	scene.Parent = viewport
	local function solid(name, dimensions, position, color, angle)
		local part = Instance.new("Part")
		part.Name = name
		part.Size = dimensions
		part.CFrame = CFrame.new(position) * CFrame.Angles(0, 0, angle or 0)
		part.Color = color
		part.Material = Enum.Material.SmoothPlastic
		part.Anchored = true
		part.CanCollide = false
		part.CanTouch = false
		part.CanQuery = false
		part.CastShadow = false
		part.Parent = scene
	end

	local deck = rgb(72, 86, 83)
	local steel = rgb(57, 77, 80)
	local warm = rgb(169, 120, 75)
	solid("Water", vector(188, 0.18, 148), vector(-12, -0.58, -36), rgb(70, 99, 104))
	solid("Harbor Quay", vector(121, 1.5, 39), vector(17, -0.85, -29), deck)
	solid("Quay Edge", vector(121, 0.45, 0.45), vector(17, -0.03, -9.35), rgb(141, 142, 112))
	solid("Service Shed", vector(24, 9, 13), vector(-26, 4.4, -31), rgb(80, 101, 99))
	solid("Shed Eaves", vector(26, 0.8, 14), vector(-26, 9.15, -31), rgb(53, 74, 77))
	solid("Shed Doors", vector(12, 5.5, 0.36), vector(-26, 2.8, -24.35), rgb(44, 65, 69))
	for _, x in ipairs({ -33, -26, -19 }) do
		solid("Shed Window", vector(3, 0.82, 0.22), vector(x, 6.9, -24.36), rgb(158, 156, 112))
	end

	local cargo = { rgb(157, 105, 73), rgb(96, 125, 114), rgb(121, 129, 119), rgb(173, 138, 82) }
	for i, load in ipairs({ { -5, 0, -18 }, { 7, 0, -18 }, { 7, 2.6, -18 }, { 19, 0, -20 }, { 19, 2.6, -20 },
		{ 31, 0, -19 }, { 31, 2.6, -19 }, { 31, 5.2, -19 }, { -2, 0, -24 }, { 10, 0, -26 } }) do
		local x, y, z = table.unpack(load)
		local color = cargo[(i - 1) % #cargo + 1]
		solid("Freight Container", vector(10.4, 2.48, 3.45), vector(x, y + 1.23, z), color)
		solid("Container Rim", vector(10.55, 0.20, 3.52), vector(x, y + 2.50, z), color:Lerp(steel, 0.45))
		for _, line in ipairs({ -2.9, 0, 2.9 }) do
			solid("Container Seam", vector(0.18, 2.08, 0.08), vector(x + line, y + 1.23, z + 1.73), color:Lerp(steel, 0.60))
		end
	end

	for _, x in ipairs({ 26, 49 }) do
		local z = if x == 26 then -33 else -48
		local lift = if x == 26 then 0 else 3
		solid("Gantry Upright", vector(1.2, 15 + lift, 1.25), vector(x - 4.7, (15 + lift) * 0.5, z), steel)
		solid("Gantry Upright", vector(1.2, 15 + lift, 1.25), vector(x + 4.7, (15 + lift) * 0.5, z), steel)
		solid("Gantry Crossbrace", vector(11.8, 0.7, 0.84), vector(x, 9.6 + lift, z), steel, 0.6)
		solid("Gantry Beam", vector(22, 0.95, 1.05), vector(x - 3.2, 15 + lift, z), warm)
		solid("Gantry Brace", vector(12.8, 0.52, 0.62), vector(x - 2.2, 12.2 + lift, z), warm, 0.4)
		solid("Crane Cab", vector(2.1, 1.75, 1.5), vector(x + 3, 13.9 + lift, z + 0.35), rgb(116, 128, 123))
		solid("Lift Line", vector(0.12, 6.2, 0.1), vector(x - 12.5, 11.6 + lift, z), steel)
	end

	solid("Patrol Hull", vector(25, 1.8, 5.2), vector(-29, 0.2, -4), rgb(52, 74, 79))
	solid("Patrol Bow", vector(6.4, 1.42, 3.8), vector(-43, 0.26, -4), rgb(65, 86, 90))
	solid("Patrol Cabin", vector(7.8, 2.45, 3.5), vector(-27, 2.2, -4), rgb(94, 117, 113))
	solid("Cabin Glass", vector(5.8, 0.65, 0.18), vector(-27, 2.65, -2.17), rgb(47, 71, 76))
	solid("Signal Mast", vector(0.35, 4.1, 0.34), vector(-27, 4.25, -4.1), steel)
end

function MenuBackdrop.mount(parent)
	local gui = Instance.new("ScreenGui")
	gui.Name = "HostileOrdersMenuBackdrop"
	gui.IgnoreGuiInset = true
	gui.ScreenInsets = Enum.ScreenInsets.None
	gui.SafeAreaCompatibility = Enum.SafeAreaCompatibility.None
	gui.ClipToDeviceSafeArea = false
	gui.DisplayOrder = 6
	gui.ResetOnSpawn = false
	gui.Enabled = false
	gui.Parent = parent

	local sky = Presentation.frame(gui, "HarborSky", UDim2.fromScale(0, 0), UDim2.fromScale(1, 1), rgb(255, 255, 255))
	local gradient = Instance.new("UIGradient")
	gradient.Rotation = 76
	gradient.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, rgb(55, 79, 83)),
		ColorSequenceKeypoint.new(0.57, rgb(143, 150, 128)),
		ColorSequenceKeypoint.new(1, rgb(70, 104, 110)),
	})
	gradient.Parent = sky

	harbor(sky)
	local wash = Presentation.frame(sky, "HarborWash", UDim2.fromScale(0, 0), UDim2.fromScale(1, 1), rgb(12, 25, 29))
	wash.ZIndex = 2
	local washGradient = Instance.new("UIGradient")
	washGradient.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.20),
		NumberSequenceKeypoint.new(0.40, 0.49),
		NumberSequenceKeypoint.new(1, 0.78),
	})
	washGradient.Parent = wash
	return gui
end

return MenuBackdrop
