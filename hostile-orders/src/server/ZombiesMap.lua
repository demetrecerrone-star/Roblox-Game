local Workspace = game:GetService("Workspace")

local ZombiesMap = {}

local layouts = {
	quarantine_zero = {
		width = 50, depth = 40, corridor = 22,
		floor = Color3.fromRGB(96, 112, 105), wall = Color3.fromRGB(157, 167, 144),
		accent = Color3.fromRGB(211, 121, 62), props = Color3.fromRGB(62, 79, 78),
		slots = { 2, 3, 1, 4, 5, 6 },
		details = { "Reception Desk", "Treatment Bays", "Courtyard Planters", "Filing Room", "Generator Banks", "Containment Windows" },
	},
	dead_freight = {
		width = 58, depth = 46, corridor = 24,
		floor = Color3.fromRGB(69, 81, 92), wall = Color3.fromRGB(82, 101, 116),
		accent = Color3.fromRGB(213, 149, 67), props = Color3.fromRGB(67, 54, 46),
		slots = { 4, 5, 1, 6, 2, 3 },
		details = { "Customs Counter", "Cargo Crates", "Storage Racks", "Service Bench", "Mooring Posts", "Control Consoles" },
	},
	silent_ridge = {
		width = 54, depth = 42, corridor = 28,
		floor = Color3.fromRGB(130, 149, 162), wall = Color3.fromRGB(82, 95, 110),
		accent = Color3.fromRGB(130, 202, 199), props = Color3.fromRGB(50, 66, 81),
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

local function makeCover(parent, layout, mapId, zone, center)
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
		local sign = part(stations, label .. " Sign", gate + Vector3.new(0, 9.5, -side * 1.4), Vector3.new(8, 0.5, 0.45),
			layout.accent, Enum.Material.Neon)
		sign.CanCollide = false
		sign.CanQuery = false
		nameplate(sign, string.upper(label), Color3.fromRGB(235, 237, 225))

		if index ~= 1 then
			gateByZone[index] = part(geometry, label .. " Gate", gate + Vector3.new(0, 5, 0),
				Vector3.new(doorWidth, 10, 0.8), layout.props, Enum.Material.DiamondPlate)
		end

		makeCover(geometry, layout, map.id, index, center)
		local lightFixture = part(stations, label .. " Task Light", center + Vector3.new(-9, 11, 0),
			Vector3.new(10, 0.2, 1), layout.accent, Enum.Material.Neon)
		lightFixture.CanCollide = false
		lightFixture.CanQuery = false

		local strip = part(stations, "Threshold Marking", gate + Vector3.new(0, 0.025, -side * 3.2), Vector3.new(10, 0.05, 0.25), layout.accent)
		strip.CanCollide, strip.CanQuery = false, false
	end
	world.Parent = Workspace
	for _, owner in owners or {} do
		world:AddPersistentPlayer(owner)
	end
	return {
		model = world,
		geometry = geometry,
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
	return part(map.stations, name, center, Vector3.new(2.5, 2.5, 2.5), color or map.accent, Enum.Material.Metal)
end

return ZombiesMap
