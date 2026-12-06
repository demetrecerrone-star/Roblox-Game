local Workspace = game:GetService("Workspace")

local ZombiesMap = {}

local layouts = {
	quarantine_zero = {
		width = 50, depth = 40, corridor = 22,
		floor = Color3.fromRGB(96, 112, 105), wall = Color3.fromRGB(157, 167, 144),
		accent = Color3.fromRGB(211, 121, 62), props = Color3.fromRGB(62, 79, 78),
		panel = Color3.fromRGB(189, 199, 185), trim = Color3.fromRGB(64, 79, 71),
		glazing = Color3.fromRGB(57, 102, 94), lamp = Color3.fromRGB(232, 242, 223),
		outdoor = { [3] = true },
		slots = { 2, 3, 1, 4, 5, 6 },
		details = { "Reception Desk", "Treatment Bays", "Courtyard Planters", "Filing Room", "Generator Banks", "Containment Windows" },
	},
	dead_freight = {
		width = 58, depth = 46, corridor = 24,
		floor = Color3.fromRGB(69, 81, 92), wall = Color3.fromRGB(82, 101, 116),
		accent = Color3.fromRGB(213, 149, 67), props = Color3.fromRGB(67, 54, 46),
		panel = Color3.fromRGB(103, 119, 128), trim = Color3.fromRGB(43, 57, 68),
		glazing = Color3.fromRGB(39, 63, 79), lamp = Color3.fromRGB(255, 211, 145),
		outdoor = { [2] = true, [5] = true },
		slots = { 4, 5, 1, 6, 2, 3 },
		details = { "Customs Counter", "Cargo Crates", "Storage Racks", "Service Bench", "Mooring Posts", "Control Consoles" },
	},
	silent_ridge = {
		width = 54, depth = 42, corridor = 28,
		floor = Color3.fromRGB(130, 149, 162), wall = Color3.fromRGB(82, 95, 110),
		accent = Color3.fromRGB(130, 202, 199), props = Color3.fromRGB(50, 66, 81),
		panel = Color3.fromRGB(133, 158, 170), trim = Color3.fromRGB(48, 63, 75),
		glazing = Color3.fromRGB(44, 82, 105), lamp = Color3.fromRGB(255, 221, 167),
		outdoor = { [2] = true },
		slots = { 1, 4, 2, 6, 3, 5 },
		details = { "Security Desk", "Vent Housings", "Sleeping Quarters", "Radar Consoles", "Relay Cabinets", "Utility Units" },
	},
}

local function part(parent, name, position, size, color, material)
	local item = Instance.new("Part")
	item.Name = name
	item.Anchored = true
	item.Size = size
	item.Position = position
	item.Color = color
	item.Material = material or Enum.Material.Concrete
	item.TopSurface = Enum.SurfaceType.Smooth
	item.BottomSurface = Enum.SurfaceType.Smooth
	item.Parent = parent
	return item
end

local function detail(parent, name, transform, size, color, material, shape)
	local frame = if typeof(transform) == "CFrame" then transform else CFrame.new(transform)
	local item = part(parent, name, frame.Position, size, color, material)
	item.CFrame = frame
	item.Shape = shape or Enum.PartType.Block
	item.CanCollide = false
	item.CanTouch = false
	item.CanQuery = false
	item.CastShadow = false
	item:SetAttribute("ZombiesDetail", true)
	return item
end

local function line(parent, name, from, to, size, color, material)
	local center = (from + to) / 2
	local direction = (to - from).Unit
	local up = if math.abs(direction.Y) > 0.99 then Vector3.new(1, 0, 0) else Vector3.new(0, 1, 0)
	return detail(parent, name, CFrame.lookAt(center, to, up),
		Vector3.new(size, size, (to - from).Magnitude), color, material)
end

local function panel(parent, name, position, width, height, color, material)
	return detail(parent, name, position, Vector3.new(width, height, 0.2), color, material)
end

local function mark(parent, name, position, width, depth, color)
	return detail(parent, name, position + Vector3.new(0, 0.037, 0),
		Vector3.new(width, 0.065, depth), color, Enum.Material.SmoothPlastic)
end

local function taskLight(parent, label, center, layout, exterior)
	local tint = if exterior then Color3.fromRGB(202, 226, 242) else layout.lamp
	detail(parent, label .. " Light Housing", center, Vector3.new(10.7, 0.42, 1.45),
		layout.trim, Enum.Material.Metal)
	if not exterior then
		for _, side in { -1, 1 } do
			local mount = center + Vector3.new(side * 3.75, 0.17, 0)
			line(parent, "Suspension Rod", mount, Vector3.new(mount.X, 15.55, mount.Z), 0.14, layout.trim, Enum.Material.Metal)
		end
	end
	local tube = detail(parent, label .. " Task Light", center - Vector3.new(0, 0.22, 0), Vector3.new(10, 0.14, 0.7),
		tint, Enum.Material.Neon)
	local light = Instance.new("PointLight")
	light.Name = "Task Light Spill"
	light.Color = tint
	light.Brightness = if exterior then 0.65 else 1.25
	light.Range = if exterior then 22 else 28
	light.Shadows = false
	light.Parent = tube
end

local function roomFinish(parent, layout, label, center, gate, side, isExterior)
	local width, depth = layout.width, layout.depth
	for _, direction in { -1, 1 } do
		local jamb = Vector3.new(direction * 6.3, 5.1, -side * 0.85)
		panel(parent, label .. " Portal Frame", gate + jamb, 0.53, 10.2, layout.trim, Enum.Material.Metal)
		panel(parent, "Portal Reflector", gate + jamb - Vector3.new(0, 1.2, side * 0.14),
			0.31, 1.16, layout.accent, Enum.Material.SmoothPlastic)
	end
	panel(parent, label .. " Portal Header", gate + Vector3.new(0, 10.22, -side * 0.9), 13.2, 0.49,
		layout.accent, Enum.Material.Metal)
	mark(parent, "Threshold Marking", gate + Vector3.new(0, 0, -side * 3.2), 10, 0.27, layout.accent)

	local rear = center + Vector3.new(0, 7.4, side * (depth / 2 - 1.08))
	panel(parent, label .. " Wall Cladding", rear, width - 4, 0.7, layout.panel, Enum.Material.Metal)
	if not isExterior then
		detail(parent, label .. " Ceiling Baffle", center + Vector3.new(0, 15.74, side * depth * 0.17),
			Vector3.new(width - 3, 0.52, depth * 0.59), layout.trim, Enum.Material.Metal)
		detail(parent, "Ceiling Crossmember", center + Vector3.new(0, 15.11, side * depth * 0.3),
			Vector3.new(width - 3, 0.56, 1.15), layout.panel, Enum.Material.Metal)
	end
	local lightPosition = if isExterior then gate + Vector3.new(0, 10.5, side * 0.95)
		else center + Vector3.new(-9, 11.25, side * 1.3)
	taskLight(parent, label, lightPosition, layout, isExterior)
end

local function coverFinish(parent, cover, layout, mapId, zone)
	local base = cover.Position
	local width, height, depth = cover.Size.X, cover.Size.Y, cover.Size.Z
	local capTint = if mapId == "dead_freight" then layout.trim else layout.panel
	local capMaterial = if mapId == "quarantine_zero" and zone <= 2 then Enum.Material.SmoothPlastic else Enum.Material.Metal
	detail(parent, cover.Name .. " Surface", base + Vector3.new(0, height / 2 + 0.04, 0),
		Vector3.new(width - 0.24, 0.11, depth - 0.25), capTint, capMaterial)
	if mapId == "dead_freight" then
		for _, endSign in { -1, 1 } do
			panel(parent, "Freight Crate Strap", base + Vector3.new(endSign * width * 0.34, 0.08, -depth * 0.5 - 0.07),
				0.36, height - 0.25, layout.accent, Enum.Material.Metal)
		end
	else
		local control = if zone >= 4 then layout.glazing else layout.trim
		panel(parent, cover.Name .. " Fascia", base + Vector3.new(0, height * 0.17, -depth * 0.5 - 0.08),
			width * 0.77, 0.35, control, Enum.Material.SmoothPlastic)
	end
end

local function rearFace(zone, layout, center, height, inset)
	local side = if layout.slots[zone] <= 3 then -1 else 1
	return center + Vector3.new(0, height, side * (layout.depth / 2 - inset))
end

local function observationBay(parent, layout, center, zone, name, panes)
	local side = if layout.slots[zone] <= 3 then -1 else 1
	local face = rearFace(zone, layout, center, 7.1, 1.13)
	panel(parent, name, face, 29, 6.6, layout.trim, Enum.Material.Metal)
	local glass = face - Vector3.new(0, 0, side * 0.17)
	for index = 1, panes do
		local panelWidth = 25.5 / panes
		local offset = (index - (panes + 1) / 2) * (panelWidth + 0.32)
		local pane = panel(parent, "Observation Panes", glass + Vector3.new(offset, 0, 0), panelWidth, 4.9,
			layout.glazing, Enum.Material.Glass)
		pane.Reflectance = 0.09
	end
	panel(parent, "Observation Status Rail", glass - Vector3.new(0, 2.94, side * 0.06), 24.7, 0.31,
		layout.accent, Enum.Material.SmoothPlastic)
end

local function arrivalMarks(parent, center, layout, title)
	for _, side in { -1, 1 } do
		mark(parent, title, center + Vector3.new(9 * side, 0, 0), 0.56, 18.5, layout.accent)
		mark(parent, title, center + Vector3.new(0, 0, 9 * side), 18.5, 0.56, layout.accent)
	end
end

local function quarantineLandmarks(parent, layout, centers)
	local annex = centers[6]
	observationBay(parent, layout, annex, 6, "Containment Observation Bay", 3)
	observationBay(parent, layout, centers[2], 2, "Treatment Station Glazing", 2)
	local generator = rearFace(5, layout, centers[5], 6.3, 1.15)
	panel(parent, "Emergency Power Bank", generator, 27, 8, layout.trim, Enum.Material.Metal)
	for _, side in { -1, 1 } do
		local fascia = generator + Vector3.new(side * 6, 0.5, -0.16)
		panel(parent, "Power Bank Display", fascia, 9.1, 2.55, layout.glazing, Enum.Material.SmoothPlastic)
		panel(parent, "Emergency Amber Marker", fascia + Vector3.new(0, -1.72, -0.09), 5.3, 0.29,
			layout.accent, Enum.Material.Neon)
	end
	local intake = rearFace(1, layout, centers[1], 9.3, 1.2)
	panel(parent, "Reception Canopy Panel", intake, 24, 3.5, layout.panel, Enum.Material.SmoothPlastic)
	panel(parent, "Reception Color Band", intake - Vector3.new(0, 1, -0.14), 21, 0.53,
		layout.trim, Enum.Material.SmoothPlastic)
	detail(parent, "Reception Floor Tile", centers[1] + Vector3.new(0, 0.019, 0), Vector3.new(44, 0.034, 33),
		Color3.fromRGB(130, 151, 140), Enum.Material.Marble)
	arrivalMarks(parent, centers[3], layout, "Courtyard Evacuation Marking")
end

local function freightLandmarks(parent, layout, centers, origin, halfDepth)
	local yard = centers[2]
	local pavement = detail(parent, "Damp Cargo Yard Pavement", yard + Vector3.new(0, 0.019, 0),
		Vector3.new(52, 0.034, 39), layout.trim, Enum.Material.Asphalt)
	pavement.Reflectance = 0.065
	local gantry = yard + Vector3.new(0, 18.4, layout.depth * 0.17)
	detail(parent, "Freight Gantry Crane", gantry, Vector3.new(layout.width - 5, 2.9, 3.45),
		layout.accent, Enum.Material.CorrodedMetal)
	for _, side in { -1, 1 } do
		local endPoint = gantry + Vector3.new(side * (layout.width / 2 - 3.3), 0, 0)
		line(parent, "Gantry Overhead Runway", endPoint - Vector3.new(0, 1.8, 15),
			endPoint - Vector3.new(0, 1.8, -15), 1.45, layout.trim, Enum.Material.Metal)
		local cable = gantry + Vector3.new(-5 + side, -1.4, 0)
		line(parent, "Gantry Hoist Line", cable, cable - Vector3.new(0, 5.1, 0), 0.19, layout.trim, Enum.Material.Metal)
	end
	detail(parent, "Gantry Lift Head", gantry + Vector3.new(-5, -6.65, 0), Vector3.new(8.7, 0.8, 2.8),
		layout.accent, Enum.Material.CorrodedMetal)
	local dockSide = if layout.slots[5] <= 3 then -1 else 1
	local shore = origin + Vector3.new(0, -2.2, dockSide * (halfDepth + 16))
	local water = detail(parent, "Harbor Waterline", shore, Vector3.new(layout.width * 3 + 15, 0.22, 31),
		layout.glazing, Enum.Material.SmoothPlastic)
	water.Reflectance = 0.08
	local dock = rearFace(5, layout, centers[5], 10.5, 1.2)
	panel(parent, "Dock Shelter Mooring Board", dock, 27.5, 3.4, layout.trim, Enum.Material.CorrodedMetal)
	panel(parent, "Dock Shelter Beacon", dock + Vector3.new(0, -1.12, -dockSide * 0.17), 16.6, 0.32,
		layout.accent, Enum.Material.Neon)
	detail(parent, "Dock Shelter Canopy", centers[5] + Vector3.new(0, 14.8, dockSide * 12),
		Vector3.new(38, 0.6, 18), layout.trim, Enum.Material.CorrodedMetal)
	observationBay(parent, layout, centers[6], 6, "Freight Control Observation Window", 3)
	arrivalMarks(parent, centers[5], layout, "Dock Evacuation Marking")
end

local function ridgeLandmarks(parent, layout, centers, origin, halfDepth)
	local radar = centers[4] + Vector3.new(0, 18.45, 8)
	local base = CFrame.new(radar) * CFrame.Angles(0, 0, math.pi / 2)
	detail(parent, "Radome Pedestal", base, Vector3.new(4.6, 24, 24), layout.trim, Enum.Material.Metal, Enum.PartType.Cylinder)
	detail(parent, "Radome Base Ring", base + Vector3.new(0, 2.3, 0), Vector3.new(0.9, 27, 27),
		layout.panel, Enum.Material.Metal, Enum.PartType.Cylinder)
	detail(parent, "Silent Ridge Radome", radar + Vector3.new(0, 6.1, 0), Vector3.new(24, 15, 24),
		Color3.fromRGB(223, 234, 240), Enum.Material.SmoothPlastic, Enum.PartType.Ball)
	local operations = rearFace(5, layout, centers[5], 7.5, 1.14)
	panel(parent, "Operations Instrument Panel", operations, 32.5, 7, layout.trim, Enum.Material.Metal)
	for _, side in { -1, 1 } do
		local screen = operations + Vector3.new(side * 7.1, 0.55, 0.17)
		panel(parent, "Relay Telemetry Windows", screen, 12, 3.3, layout.glazing, Enum.Material.Glass)
		panel(parent, "Relay Ready Indicator", screen + Vector3.new(0, -2.09, 0.07), 7.2, 0.24,
			layout.accent, Enum.Material.Neon)
	end
	local snow = Color3.fromRGB(188, 205, 215)
	detail(parent, "Snow Compound Apron", centers[2] + Vector3.new(0, 0.019, 0), Vector3.new(50, 0.034, 39),
		snow, Enum.Material.Snow)
	for index = -2, 2 do
		local ridge = CFrame.new(origin + Vector3.new(index * 44, 12, halfDepth + 29))
			* CFrame.Angles(0, index * 0.23, 0)
		local height = 26 + 4 * (index % 3)
		detail(parent, "Mountain Ridge Silhouette", ridge, Vector3.new(59, height, 36),
			layout.trim, Enum.Material.Rock, Enum.PartType.Wedge)
		detail(parent, "Mountain Snow Shelf", ridge * CFrame.new(2, height * 0.27, 2), Vector3.new(40, height * 0.48, 28),
			snow, Enum.Material.Snow, Enum.PartType.Wedge)
	end
	arrivalMarks(parent, centers[2], layout, "Relay Defense Marking")
end

local landmarksByMap = {
	quarantine_zero = quarantineLandmarks,
	dead_freight = freightLandmarks,
	silent_ridge = ridgeLandmarks,
}

local function nameplate(parent, text, color, width)
	local plate = Instance.new("BillboardGui")
	plate.Size = UDim2.fromOffset(width or 190, 32)
	plate.StudsOffsetWorldSpace = Vector3.new(0, parent.Size.Y * 0.5 + 0.45, 0)
	plate.MaxDistance = 45
	plate.Adornee = parent
	plate.Parent = parent
	local label = Instance.new("TextLabel")
	label.BackgroundColor3 = Color3.fromRGB(17, 21, 24)
	label.BackgroundTransparency = 0.08
	label.TextColor3 = color
	label.Font = Enum.Font.GothamBold
	label.Text = text
	label.TextSize = 13
	label.Size = UDim2.fromScale(1, 1)
	label.Parent = plate
end

function ZombiesMap.addPrompt(parent, text, action, callback)
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = action
	prompt.ObjectText = text
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.GamepadKeyCode = Enum.KeyCode.ButtonX
	prompt.HoldDuration = 0.4
	prompt.MaxActivationDistance = 10
	prompt.RequiresLineOfSight = true
	prompt.Triggered:Connect(callback)
	prompt.Parent = parent
	return prompt
end

local function makeCover(parent, scenery, layout, mapId, zone, center)
	local material = if mapId == "dead_freight" then Enum.Material.WoodPlanks else Enum.Material.Metal
	for index = 1, 3 do
		local x = if index == 1 then -15 elseif index == 2 then 15 else -13
		local z = if index <= 2 then -9 else 10
		local size
		if mapId == "dead_freight" then
			size = Vector3.new(7 + zone % 3, 3 + index, 6)
		elseif mapId == "quarantine_zero" then
			size = Vector3.new(9, 2.8 + (zone + index) % 3, 3.6)
		else
			size = Vector3.new(5, 3.5, 7 + zone % 2)
		end
		local cover = part(parent, layout.details[zone], center + Vector3.new(x, size.Y * 0.5, z), size, layout.props, material)
		cover:SetAttribute("Vaultable", size.Y <= 4)
		coverFinish(scenery, cover, layout, mapId, zone)
	end
end

local storageStations = {
	["Supply Rack"] = true,
	Ammunition = true,
	["Equipment Supply"] = true,
	["Supply Cache"] = true,
}

function ZombiesMap.build(map, slot, owners)
	local layout = layouts[map.id]
	local world = Instance.new("Model")
	world.Name = "HostileOrdersZombies_" .. slot
	world.ModelStreamingMode = if owners then Enum.ModelStreamingMode.PersistentPerPlayer else Enum.ModelStreamingMode.Atomic

	local geometry = Instance.new("Folder")
	geometry.Name = "Environment"
	geometry.Parent = world
	local scenery = Instance.new("Folder")
	scenery.Name = "Scenery"
	scenery.Parent = world
	local stations = Instance.new("Folder")
	stations.Name = "Stations"
	stations.Parent = world
	local entities = Instance.new("Folder")
	entities.Name = "Infected"
	entities.Parent = world
	local effects = Instance.new("Folder")
	effects.Name = "Effects"
	effects.Parent = world

	local origin = Vector3.new(1200 + 280 * (slot - 1), 0, -900)
	local width, depth, aisle = layout.width, layout.depth, layout.corridor
	local totalWidth = width * 3
	local totalDepth = depth * 2 + aisle
	part(geometry, "Facility Floor", origin + Vector3.new(0, -1, 0), Vector3.new(totalWidth, 2, totalDepth), layout.floor)
	part(geometry, "North Boundary", origin + Vector3.new(0, 8, -totalDepth * 0.5),
		Vector3.new(totalWidth + 2, 16, 2), layout.wall)
	part(geometry, "South Boundary", origin + Vector3.new(0, 8, totalDepth * 0.5),
		Vector3.new(totalWidth + 2, 16, 2), layout.wall)
	part(geometry, "West Boundary", origin + Vector3.new(-totalWidth * 0.5, 8, 0),
		Vector3.new(2, 16, totalDepth + 2), layout.wall)
	part(geometry, "East Boundary", origin + Vector3.new(totalWidth * 0.5, 8, 0),
		Vector3.new(2, 16, totalDepth + 2), layout.wall)

	for _, x in { -width * 0.5, width * 0.5 } do
		for _, sign in { -1, 1 } do
			part(geometry, "Room Divider", origin + Vector3.new(x, 8, sign * (aisle + depth) * 0.5),
				Vector3.new(1.5, 16, depth), layout.wall)
		end
	end

	local centerByZone = {}
	local gateByZone = {}
	local spawnByZone = {}
	for index, label in map.zones do
		local localSlot = layout.slots[index]
		local column = (localSlot - 1) % 3 - 1
		local side = if localSlot <= 3 then -1 else 1
		local center = origin + Vector3.new(column * width, 0, side * (aisle + depth) * 0.5)
		local gate = origin + Vector3.new(column * width, 0, side * aisle * 0.5)
		centerByZone[index] = center
		spawnByZone[index] = {
			center + Vector3.new(-width / 2 + 5, 3.2, depth / 2 - 4),
			center + Vector3.new(width / 2 - 5, 3.2, -depth / 2 + 4),
			center + Vector3.new(width / 2 - 6, 3.2, depth / 2 - 5),
			center + Vector3.new(-width / 2 + 6, 3.2, -depth / 2 + 5),
		}
		local doorWidth = 12
		local sideWidth = (width - doorWidth) * 0.5
		for _, direction in { -1, 1 } do
			local wall = part(geometry, label .. " Partition",
				gate + Vector3.new(direction * (doorWidth + sideWidth) * 0.5, 8, 0),
				Vector3.new(sideWidth, 16, 1.5), layout.wall)
			wall:SetAttribute("HostileOrdersWallRun", true)
		end
		part(geometry, label .. " Lintel", gate + Vector3.new(0, 13, 0), Vector3.new(doorWidth, 6, 1.5), layout.wall)
		local sign = detail(stations, label .. " Sign", gate + Vector3.new(0, 9.5, -side * 1.4), Vector3.new(8, 0.5, 0.45),
			layout.accent, Enum.Material.Neon)
		nameplate(sign, string.upper(label), Color3.fromRGB(235, 237, 225))

		if index ~= 1 then
			gateByZone[index] = part(geometry, label .. " Gate", gate + Vector3.new(0, 5, 0),
				Vector3.new(doorWidth, 10, 0.8), layout.props, Enum.Material.DiamondPlate)
		end

		makeCover(geometry, scenery, layout, map.id, index, center)
		roomFinish(scenery, layout, label, center, gate, side, layout.outdoor[index])
	end
	landmarksByMap[map.id](scenery, layout, centerByZone, origin, totalDepth * 0.5)
	world.Parent = Workspace
	for _, owner in owners or {} do
		world:AddPersistentPlayer(owner)
	end
	return {
		model = world,
		geometry = geometry,
		scenery = scenery,
		stations = stations,
		entities = entities,
		effects = effects,
		origin = origin,
		halfWidth = totalWidth * 0.5,
		halfDepth = totalDepth * 0.5,
		centerByZone = centerByZone,
		gates = gateByZone,
		spawnByZone = spawnByZone,
		accent = layout.accent,
		cover = layout.props,
	}
end

function ZombiesMap.makeStation(map, zone, name, offset, color)
	local center = map.centerByZone[zone] + offset
	local tone = color or map.accent
	local station = part(map.stations, name, center, Vector3.new(2.5, 2.5, 2.5), tone, Enum.Material.Metal)
	local trim = Color3.fromRGB(37, 49, 54)
	detail(station, "Station Cap", center + Vector3.new(0, 1.24, 0), Vector3.new(2.5, 0.17, 2.5), trim, Enum.Material.Metal)
	if storageStations[name] then
		for _, side in { -1, 1 } do
			panel(station, "Storage Case Latch", center + Vector3.new(side * 0.69, 0.46, -1.25),
				0.26, 0.51, trim, Enum.Material.Metal)
		end
	else
		panel(station, "Station Control Surface", center + Vector3.new(0, 0.34, -1.25),
			1.8, 0.86, trim, Enum.Material.Glass)
		panel(station, "Station Status Mark", center + Vector3.new(0, 0.34, -1.37),
			0.8, 0.16, tone, Enum.Material.Neon)
	end
	return station
end

return ZombiesMap
