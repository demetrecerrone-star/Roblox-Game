local Workspace = game:GetService("Workspace")
local Placement = require(script.Parent.RobloxModelPlacement)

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
		shortcuts = { [1] = 1, [5] = -2 },
		coverSpots = { {-16, -6, 0}, {15, 5, 0}, {-13, 11, 90} },
		supportCover = {"ZombiesBarrier", "CampaignSupplyCart"},
		roomModels = {"CampaignReceptionConsole", "CampaignStationSeating", "CampaignCityPlanter",
			"CampaignFilingCabinet", "ZombiesGenerator", "ZombiesBarrier"},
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
		shortcuts = { [2] = 4, [5] = -4 },
		coverSpots = { {-16, -10, 90}, {16, -3, 90}, {-11, 12, 0} },
		supportCover = {"CampaignCargoPallet", "ZombiesEquipmentCase"},
		roomModels = {"CampaignReceptionConsole", "CampaignCargoCrate", "CampaignArchiveShelf",
			"ZombiesWorkbench", "ZombiesBarrier", "ZombiesEvidenceConsole"},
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
		shortcuts = { [1] = -4, [5] = 4 },
		coverSpots = { {-18, -3, 90}, {13, -7, 0}, {16, 9, 90} },
		supportCover = {"CampaignVentUnit", "ZombiesBarrier"},
		roomModels = {"CampaignWorkstation", "ZombiesBarrier", "CampaignSupplyCart",
			"ZombiesGenerator", "CampaignFreightConsole", "CampaignVentUnit"},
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
		detail(parent, label .. " Ceiling", center + Vector3.new(0, 15.74, 0),
			Vector3.new(width - 0.6, 0.52, depth - 0.6), layout.panel, Enum.Material.Metal)
		detail(parent, "Ceiling Crossmember", center + Vector3.new(0, 15.11, side * depth * 0.3),
			Vector3.new(width - 3, 0.56, 1.15), layout.panel, Enum.Material.Metal)
	end
	local lightPosition = if isExterior then gate + Vector3.new(0, 10.5, side * 0.95)
		else center + Vector3.new(-9, 11.25, side * 1.3)
	taskLight(parent, label, lightPosition, layout, isExterior)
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

local function nameplate(parent, text, color, width, distance)
	local plate = Instance.new("BillboardGui")
	plate.Size = UDim2.fromOffset(width or 190, 32)
	plate.StudsOffsetWorldSpace = Vector3.new(0, parent.Size.Y * 0.5 + 0.45, 0)
	plate.MaxDistance = distance or 45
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

local function placeCover(parent, scenery, label, frame, key, scale, fallbackSize, layout)
	local model = Placement.place(scenery, key, frame, scale)
	local size = if model then model:GetAttribute("StoreSize") * scale else fallbackSize
	local body = frame * CFrame.new(0, size.Y / 2, 0)
	local cover = part(parent, label, body.Position, size, layout.props, Enum.Material.Metal)
	cover.CFrame = body
	cover.Transparency = if model then 1 else 0
	cover.CastShadow = not model
	cover:SetAttribute("Vaultable", size.Y <= 4)
	return cover
end

local function makeCover(parent, scenery, layout, zone, center)
	for index, spot in layout.coverSpots do
		local frame = CFrame.new(center + Vector3.new(spot[1], 0, spot[2])) * CFrame.Angles(0, math.rad(spot[3]), 0)
		local main = layout.roomModels[zone]
		local key = if index == 1 then main else layout.supportCover[index - 1]
		if index > 1 and key == main then
			key = "CampaignCargoCrate"
		end
		local scale = if key == "CampaignArchiveShelf" then 0.72 elseif key == "CampaignCityPlanter" then 0.82 else 1.06
		placeCover(parent, scenery, layout.details[zone], frame, key, scale, Vector3.new(5.2, 3, 3), layout)
	end
end

local function makeDividers(parent, layout, origin, zones)
	local width, depth, aisle = layout.width, layout.depth, layout.corridor
	local slots = {}
	for zone, slot in layout.slots do
		slots[slot] = zone
	end
	local shortcuts = {}
	for column = 1, 2 do
		for _, row in {0, 3} do
			local center = origin + Vector3.new((column - 1.5) * width, 0, (if row == 0 then -1 else 1) * (aisle + depth) * 0.5)
			local slot = row + column
			local offset = layout.shortcuts[slot]
			if offset then
				local opening = center + Vector3.zAxis * offset
				local halfDoor = 5.5
				for _, direction in {-1, 1} do
					local length = depth / 2 - halfDoor - direction * offset
					part(parent, "Room Divider", opening + Vector3.new(0, 8, direction * (halfDoor + length * 0.5)),
						Vector3.new(1.5, 16, length), layout.wall)
				end
				part(parent, "Shortcut Header", opening + Vector3.yAxis * 13, Vector3.new(1.5, 6, halfDoor * 2), layout.wall)
				local gate = part(parent, "Shortcut Gate", opening + Vector3.yAxis * 5,
					Vector3.new(0.82, 10, halfDoor * 2), layout.accent, Enum.Material.DiamondPlate)
				local first, second = slots[slot], slots[slot + 1]
				nameplate(gate, zones[first] .. " / " .. zones[second], layout.lamp, 218, 28)
				table.insert(shortcuts, {first = first, second = second, gate = gate})
			else
				part(parent, "Room Divider", center + Vector3.yAxis * 8, Vector3.new(1.5, 16, depth), layout.wall)
			end
		end
	end
	return shortcuts
end

function ZombiesMap.openRoutes(map, zones)
	for _, route in map.shortcuts do
		if route.gate and zones[route.first] and zones[route.second] then
			route.gate:Destroy()
			route.gate = nil
		end
	end
end

local function facilityDetails(parent, scenery, mapId, layout, origin, centers)
	if mapId == "quarantine_zero" then
		local courtyard = centers[3]
		local side = if layout.slots[3] <= 3 then -1 else 1
		local ambulance = CFrame.new(courtyard + Vector3.new(-8, 0, side * 13)) * CFrame.Angles(0, math.pi / 2, 0)
		placeCover(parent, scenery, "Abandoned Ambulance", ambulance, "CampaignAmbulance", 0.74,
			Vector3.new(12, 6.5, 6.4), layout)
		Placement.place(scenery, "CampaignParkTree", CFrame.new(courtyard + Vector3.new(13, 0, side * 16)), 0.76)
	elseif mapId == "dead_freight" then
		local dock = centers[5]
		local side = if layout.slots[5] <= 3 then -1 else 1
		for _, x in {-14, 0, 14} do
			Placement.place(scenery, "CampaignQuayWall", CFrame.new(dock + Vector3.new(x, -14.5, side * (layout.depth / 2 + 4))), 0.92)
		end
		Placement.place(scenery, "CampaignWaterTower", CFrame.new(dock + Vector3.new(25, -3, side * 35)), 1.35)
	else
		local station = centers[4]
		for _, x in {-16, 16} do
			Placement.place(scenery, "CampaignRelayDish", CFrame.new(station + Vector3.new(x, 16.1, 9))
				* CFrame.Angles(0, math.rad(x * 3), 0), 1.62)
		end
	end

	local aisleModel = if mapId == "quarantine_zero" then "CampaignStationSeating"
		elseif mapId == "dead_freight" then "ZombiesBarrier" else "CampaignVentUnit"
	for _, side in {-1, 1} do
		local z = side * (if mapId == "quarantine_zero" then 1 else layout.corridor * 0.22)
		local frame = CFrame.new(origin + Vector3.new(side * layout.width * 0.5, 0, z))
		placeCover(parent, scenery, "Connector Cover", frame, aisleModel, 1, Vector3.new(4, 2.8, 2.2), layout)
		mark(scenery, "Connector Lane Marking", origin + Vector3.new(0, 0, side * (layout.corridor * 0.5 - 3)),
			layout.width * 2.72, 0.26, layout.accent)
	end
end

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
	for zone, localSlot in layout.slots do
		local side = if localSlot <= 3 then -1 else 1
		local column = (localSlot - 1) % 3 - 1
		local edge = origin + Vector3.new(column * width, 0, side * totalDepth * 0.5)
		local wall = part(geometry, "Perimeter Wall", edge + Vector3.yAxis * 8, Vector3.new(width, 16, 2), layout.wall)
		if layout.outdoor[zone] then
			wall.Transparency = 1
			wall.CastShadow = false
			detail(scenery, "Exterior Guard Wall", edge + Vector3.yAxis * 1.45, Vector3.new(width, 2.9, 2),
				layout.trim, Enum.Material.Metal)
		end
	end
	part(geometry, "West Boundary", origin + Vector3.new(-totalWidth * 0.5, 8, 0),
		Vector3.new(2, 16, totalDepth + 2), layout.wall)
	part(geometry, "East Boundary", origin + Vector3.new(totalWidth * 0.5, 8, 0),
		Vector3.new(2, 16, totalDepth + 2), layout.wall)

	local shortcuts = makeDividers(geometry, layout, origin, map.zones)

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

		makeCover(geometry, scenery, layout, index, center)
		roomFinish(scenery, layout, label, center, gate, side, layout.outdoor[index])
	end
	landmarksByMap[map.id](scenery, layout, centerByZone, origin, totalDepth * 0.5)
	facilityDetails(geometry, scenery, map.id, layout, origin, centerByZone)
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
		shortcuts = shortcuts,
		spawnByZone = spawnByZone,
		accent = layout.accent,
		cover = layout.props,
	}
end

local stationArt = {
	["Supply Rack"] = { "CampaignArchiveShelf", 0.64 },
	Ammunition = { "ZombiesAmmoBox", 1.2, 90, "ZombiesPallet", Color3.fromRGB(165, 216, 244) },
	["Equipment Supply"] = { "ZombiesEquipmentCase", 1.12, 90, "ZombiesPallet", Color3.fromRGB(141, 229, 191) },
	["Mystery Box"] = { "ZombiesMysteryCache", 0.85, 0, "ZombiesPallet", Color3.fromRGB(241, 194, 126) },
	["Evidence Terminal"] = { "ZombiesEvidenceConsole", 0.8 },
	["Field Refit"] = { "ZombiesWorkbench", 0.74 },
	relay = { "CampaignFreightConsole", 1.1 },
	generator = { "ZombiesGenerator", 1.43 },
	breaker = { "ZombiesPowerValve", 1.25, 0, "ZombiesPallet" },
	record = { "CampaignDispatchRecord", 0.88, 0, "CampaignEvidenceTable" },
	trauma_kit = { "CampaignBriefcase", 0.78, 0, "CampaignSupplyCart" },
	rapid_recovery = { "CampaignCityBench", 0.69 },
	quick_handling = { "CampaignFilingCabinet", 1.1 },
	endurance = { "CampaignTransitKiosk", 0.72 },
	team_medic = { "CampaignReceptionConsole", 0.63 },
	supply_harness = { "CampaignCargoCrate", 0.74 },
}

function ZombiesMap.makeStation(map, zone, name, offset, kind)
	local center = map.centerByZone[zone] + offset
	local art = assert(stationArt[kind or name], name)
	local key, scale, yaw, pedestal, labelColor = table.unpack(art)
	local station = part(map.stations, name, center, Vector3.new(2.5, 2.5, 2.5), map.accent, Enum.Material.Metal)
	local ground = Vector3.new(center.X, map.centerByZone[zone].Y, center.Z)
	local frame = CFrame.new(ground) * CFrame.Angles(0, math.rad(yaw or 0), 0)
	local stand = pedestal and Placement.place(station, pedestal, CFrame.new(ground), 0.9)
	local rise = if stand then stand:GetAttribute("StoreSize").Y * 0.9 else 0
	local visual = Placement.place(station, key, frame + Vector3.yAxis * rise, scale)
	if visual then
		local size = visual:GetAttribute("StoreSize") * scale
		local width, length = size.X, size.Z
		if yaw == 90 then
			width, length = length, width
		end
		local base = if stand then stand:GetAttribute("StoreSize") * 0.9 else Vector3.zero
		station.Size = Vector3.new(math.max(width, base.X), size.Y + rise, math.max(length, base.Z))
		station.Position = ground + Vector3.yAxis * (station.Size.Y / 2)
		station.Transparency = 1
		station.CastShadow = false
		station:SetAttribute("ZombiesProp", key)
		if name == "Mystery Box" then
			local rim = Instance.new("Highlight")
			rim.Name = "Mystery Box Outline"
			rim.Adornee = visual
			rim.DepthMode = Enum.HighlightDepthMode.Occluded
			rim.FillTransparency = 1
			rim.OutlineTransparency = 0.37
			rim.OutlineColor = labelColor
			rim.Parent = visual
		end
	end
	if labelColor then
		nameplate(station, string.upper(name), labelColor, 142, 27)
	end
	return station
end

local pickupArt = {
	ammo_supply = "ZombiesAmmoBox",
	credit_bonus = "CampaignBriefcase",
	repair_kit = "ZombiesPowerValve",
	emergency_aid = "ZombiesEquipmentCase",
	supply_charge = "CampaignVentUnit",
}

function ZombiesMap.dressPickup(item, position, pickup)
	local key = pickupArt[pickup]
	if key and Placement.place(item, key, CFrame.new(position.X, 0.48, position.Z) * CFrame.Angles(0, math.pi / 4, 0), 0.44) then
		item.Transparency = 1
		item:SetAttribute("ZombiesProp", key)
	end
end

return ZombiesMap
