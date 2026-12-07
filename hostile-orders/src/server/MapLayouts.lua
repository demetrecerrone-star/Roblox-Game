local MapLayouts = {}

local function finish(red, green, blue, material)
	return {Color3.fromRGB(red, green, blue), material}
end

local M = Enum.Material
local harbor = {
	Ground = finish(74, 89, 99, M.Concrete), Floor = finish(101, 112, 118, M.DiamondPlate),
	Wall = finish(101, 123, 132, M.Metal), Trim = finish(46, 61, 70, M.Metal),
	Cover = finish(154, 81, 51, M.Metal), Accent = finish(243, 170, 75, M.SmoothPlastic),
	Lamp = finish(229, 244, 255, M.Neon), Scenery = finish(49, 79, 98, M.SmoothPlastic),
	Panel = finish(67, 96, 104, M.Metal), Glazing = finish(37, 58, 66, M.Glass),
	Paving = finish(57, 75, 83, M.Asphalt),
}
local city = {
	Ground = finish(83, 83, 86, M.Asphalt), Floor = finish(128, 125, 117, M.Concrete),
	Wall = finish(149, 146, 139, M.Concrete), Trim = finish(54, 58, 64, M.Metal),
	Cover = finish(127, 105, 82, M.Concrete), Accent = finish(229, 215, 174, M.SmoothPlastic),
	Lamp = finish(255, 242, 219, M.Neon), Scenery = finish(101, 109, 121, M.Concrete),
	Panel = finish(69, 88, 92, M.Metal), Glazing = finish(56, 83, 91, M.Glass),
	Paving = finish(116, 113, 108, M.Pavement),
}
local desert = {
	Ground = finish(164, 130, 90, M.Sand), Floor = finish(138, 121, 95, M.Concrete),
	Wall = finish(169, 152, 120, M.Concrete), Trim = finish(77, 76, 61, M.Metal),
	Cover = finish(103, 109, 82, M.Metal), Accent = finish(221, 167, 87, M.SmoothPlastic),
	Lamp = finish(255, 238, 207, M.Neon), Scenery = finish(114, 87, 68, M.Rock),
	Panel = finish(122, 107, 82, M.Concrete), Glazing = finish(65, 64, 56, M.Metal),
	Paving = finish(144, 120, 87, M.Sandstone),
}
local factory = {
	Ground = finish(72, 70, 73, M.Concrete), Floor = finish(97, 102, 107, M.DiamondPlate),
	Wall = finish(104, 84, 77, M.Metal), Trim = finish(56, 58, 66, M.Metal),
	Cover = finish(113, 84, 65, M.Metal), Accent = finish(230, 143, 64, M.SmoothPlastic),
	Lamp = finish(255, 204, 131, M.Neon), Scenery = finish(62, 61, 67, M.Metal),
	Panel = finish(81, 65, 61, M.CorrodedMetal), Glazing = finish(61, 67, 69, M.Metal),
	Paving = finish(55, 56, 61, M.Concrete),
}
local snow = {
	Ground = finish(192, 206, 212, M.Snow), Floor = finish(104, 123, 134, M.Concrete),
	Wall = finish(91, 113, 126, M.Concrete), Trim = finish(46, 61, 75, M.Metal),
	Cover = finish(85, 104, 113, M.Metal), Accent = finish(216, 167, 93, M.SmoothPlastic),
	Lamp = finish(215, 238, 255, M.Neon), Scenery = finish(114, 127, 139, M.Rock),
	Panel = finish(60, 79, 94, M.Metal), Glazing = finish(47, 73, 95, M.Glass),
	Paving = finish(116, 131, 140, M.Pavement),
}

local function beam(builder, name, from, to, thickness, role)
	local center = (from + to) / 2
	local direction = (to - from).Unit
	local up = math.abs(direction:Dot(Vector3.yAxis)) > 0.99 and Vector3.xAxis or Vector3.yAxis
	builder:Detail(name, Vector3.new(thickness, thickness, (to - from).Magnitude), CFrame.lookAt(center, to, up), role)
end

local function platform(builder, name, x, z, y, width, depth, run)
	builder:Deck(name, x, z, width, depth, y, "Floor")
	builder:Stairs(name .. " North Stair", x, z - depth / 2 - run, 0, y, run, 1, 8)
	builder:Stairs(name .. " South Stair", x, z + depth / 2 + run, 0, y, run, -1, 8)
	for _, side in {-1, 1} do
		local edge = x + width / 2 * side
		builder:Rail(name .. " Guard", Vector3.new(edge, y, z - depth / 2), Vector3.new(edge, y, z + depth / 2))
	end
end

local function stripes(builder, x, z, count, spacing)
	for index = 1, count do
		builder:Accent("Pavement Marking", x + (index - (count + 1) / 2) * spacing, z, 0.7, 0, 7)
	end
end

local function loadingMarks(builder, x, z, width, depth)
	builder:Mark("Loading Lane", x, z, width, depth, {Role = "Paving"})
	for _, side in {-1, 1} do
		builder:Mark("Lane Edge", x + side * (width / 2 - 0.6), z, 0.55, depth - 2, {Y = 0.05})
	end
end

local function container(builder, x, z, height, depth, color)
	builder:ChartFootprint(x, z, 10, depth)
	builder:Part("Cargo Container", Vector3.new(10, height, depth), Vector3.new(x, height / 2, z), "Cover", {
		Color = color,
		WallRun = true,
	})
	for _, side in {-1, 1} do
		local sideX = x + side * 5.08
		builder:Detail("Container Edge Rail", Vector3.new(0.21, 0.48, depth), Vector3.new(sideX, height - 0.38, z), "Trim")
		for _, fraction in {-0.3, -0.1, 0.1, 0.3} do
			builder:Detail("Container Ribs", Vector3.new(0.18, height * 0.72, 0.42),
				Vector3.new(sideX, height / 2, z + depth * fraction), "Panel", {Color = color:Lerp(Color3.new(0, 0, 0), 0.23)})
		end
		builder:Detail("Container Door Latch", Vector3.new(0.24, height * 0.53, 0.22),
			Vector3.new(x + side * 2.2, height * 0.55, z - depth / 2 - 0.08), "Trim")
	end
end

local function planter(builder, x, z, width, depth)
	builder:Crate(x, z, width, 4, depth, "Cover")
	local green = Color3.fromRGB(66, 79, 62)
	builder:Detail("Planting Bed", Vector3.new(width - 1.6, 0.16, depth - 1.6),
		Vector3.new(x, 4.01, z), "Paving", {Color = green})
	for _, side in {-1, 1} do
		builder:Detail("Low Hedge", Vector3.new(width * 0.73, 1.45, depth * 0.28),
			Vector3.new(x, 4.27, z + side * depth * 0.22), "Scenery", {Shape = Enum.PartType.Ball, Color = green})
	end
end

local function highVent(builder, x, y, z, length)
	local offset = length * 0.23
	local roofHeight = y - 0.75
	if builder:Prop("CityAirConditioner", CFrame.new(x - offset, roofHeight, z), 0.64) then
		builder:Prop("CityAirConditioner", CFrame.new(x + offset, roofHeight, z), 0.64)
		return
	end
	builder:Detail("Ventilation Housing", Vector3.new(length, 1.6, 6.8), Vector3.new(x, y, z), "Panel")
	for _, offset in {-0.26, 0, 0.26} do
		builder:Detail("Intake Grate", Vector3.new(0.48, 0.22, 5.3),
			Vector3.new(x + length * offset, y + 0.9, z), "Glazing")
	end
end

local function underground(builder, x, z)
	builder:ChartFootprint(x, z, 76, 80, "Underground")
	builder:Deck("Underground Operations Floor", x, z, 76, 80, -14, "Floor")
	builder:Deck("Underground Entrance Link", x, z, 30, 20, 0, "Floor")
	builder:Stairs("North Bunker Entrance", x, z - 10, -14, 14, 30, -1, 8)
	builder:Stairs("South Bunker Entrance", x, z + 10, -14, 14, 30, 1, 8)
	for _, side in {-1, 1} do
		local inner = x + 15 * side
		local outer = x + 38 * side
		builder:Wall("Underground Interior", Vector3.new(inner, -14, z - 40),
			Vector3.new(inner, -14, z + 40), 13, "Wall", {{0, 12, 10}}, false)
		builder:Wall("Underground Outer Wall", Vector3.new(outer, -14, z - 40),
			Vector3.new(outer, -14, z + 40), 13, "Wall", {}, false)
		for _, endSign in {-1, 1} do
			local far = z + 40 * endSign
			local near = z + 10 * endSign
			builder:Rail("Bunker Approach Guard", Vector3.new(inner, 0, far),
				Vector3.new(x + 4 * side, 0, far))
			builder:Rail("Bunker Entrance Guard", Vector3.new(inner, 0, near), Vector3.new(inner, 0, far))
			builder:Wall("Bunker Room End Wall", Vector3.new(math.min(inner, outer), -14, far),
				Vector3.new(math.max(inner, outer), -14, far), 13, "Wall", {}, false)
			builder:Crate(x + 26 * side, z + 27 * endSign, 7, 5, 8, "Cover", -14)
		end
		builder:Light(Vector3.new(x + 24 * side, -2, z))
	end
	for _, side in {-1, 1} do
		builder:Mark("Bunker Approach Guide", x + 4.4 * side, z - 45, 0.44, 10)
		builder:Mark("Concourse Guide", x + 5 * side, z, 0.45, 17, {Y = -14})
		builder:Detail("Bunker Bulkhead Header", Vector3.new(12.6, 0.72, 0.4),
			CFrame.new(x + 14.2 * side, -3.85, z) * CFrame.Angles(0, math.pi / 2, 0), "Accent")
	end
	builder:Light(Vector3.new(x, -2, z), 1.7, 27)
	builder:Sign("Underground Operations", Vector3.new(x + 13, 3.2, z - 41), 18, 1.8)
end

local layouts = {
	{
		Id = "black_harbor", Name = "Black Harbor", Description = "Loading docks, container yards and linked warehouses.",
		Width = 420, Depth = 340, Palette = harbor,
		Zones = {"Container Yard", "Warehouse A", "Warehouse B", "Dock Apron", "Customs Office", "Maintenance Yard"},
		Build = function(b, c)
			local containerColors = {
				Color3.fromRGB(171, 88, 55), Color3.fromRGB(61, 109, 116),
				Color3.fromRGB(119, 126, 82), Color3.fromRGB(114, 75, 61),
			}
			for index, stack in {{-28, -22, 8, 32}, {16, -22, 12, 34}, {-17, 19, 12, 26}, {26, 18, 8, 29}} do
				container(b, c[1].X + stack[1], c[1].Z + stack[2], stack[3], stack[4], containerColors[index])
			end
			loadingMarks(b, c[1].X - 3, c[1].Z + 5, 13, 112)
			b:Building("Warehouse A", c[2].X, c[2].Z, 86, 88,
				{Levels = 2, Mezzanine = true, Wide = true, Style = "Warehouse"})
			b:Crate(c[2].X - 24, c[2].Z + 21, 13, 5, 12, "Cover")
			b:Building("Warehouse B", c[3].X, c[3].Z, 75, 82, {Levels = 2, Rooms = true, Style = "Warehouse"})
			b:Building("Customs Office", c[5].X, c[5].Z, 57, 65, {Levels = 2, Rooms = true, Style = "Glazed"})
			b:Building("Maintenance Shed", c[6].X - 19, c[6].Z, 37, 57, {Wide = true, Style = "Warehouse"})
			b:Crate(c[6].X + 25, c[6].Z + 12, 17, 5, 21, "Cover")
			b:Crate(c[4].X - 14, c[4].Z + 12, 20, 4, 11, "Cover")
			b:Crate(c[4].X + 25, c[4].Z - 15, 12, 5, 14, "Cover")
			loadingMarks(b, c[4].X - 2, c[4].Z + 2, 32, 105)
			stripes(b, c[4].X, c[4].Z + 38, 12, 5)
			for _, side in {-1, 1} do
				b:Prop("CityStreetLamp", CFrame.new(c[4].X + side * 40, 0, 161), 2.15)
				b:Prop("CityGarbageBin", CFrame.new(c[5].X + side * 22, 0, c[5].Z - 34), 0.29)
			end
			b:Detail("Harbor Water", Vector3.new(620, 0.3, 180), Vector3.new(0, -6, 260), "Scenery", {Reflectance = 0.11})
			b:Detail("Dock Retaining Sill", Vector3.new(421, 7.3, 2.4), Vector3.new(0, -3.15, 170.4), "Panel")
			local craneX, craneZ = c[4].X, 185
			for _, side in {-1, 1} do
				local x = craneX + 19 * side
				beam(b, "Cargo Crane Leg", Vector3.new(x, -5, craneZ), Vector3.new(craneX + 9 * side, 48, craneZ), 6, "Cover")
				beam(b, "Cargo Crane Leg", Vector3.new(x, -5, craneZ + 20), Vector3.new(craneX + 9 * side, 48, craneZ), 6, "Cover")
				beam(b, "Crane Leg Crossmember", Vector3.new(x, 11, craneZ), Vector3.new(craneX + 5 * side, 35, craneZ + 20), 2.2, "Panel")
			end
			beam(b, "Cargo Crane Boom", Vector3.new(craneX - 58, 50, craneZ), Vector3.new(craneX + 65, 50, craneZ), 5, "Cover")
			beam(b, "Cargo Crane Brace", Vector3.new(craneX + 42, 48, craneZ), Vector3.new(craneX, 70, craneZ), 2.5, "Cover")
			beam(b, "Cargo Crane Brace", Vector3.new(craneX - 42, 48, craneZ), Vector3.new(craneX, 70, craneZ), 2.5, "Cover")
			b:Detail("Crane Operator Cabin", Vector3.new(10, 8, 12), Vector3.new(craneX + 12, 39, craneZ), "Panel")
			b:Detail("Crane Cabin Glazing", Vector3.new(8, 4.5, 0.24), Vector3.new(craneX + 12, 40, craneZ - 6.08), "Glazing")
			for _, side in {-1, 1} do
				local x = craneX + 44 + side * 2.5
				b:Pipe("Crane Cable", Vector3.new(x, 48, craneZ), Vector3.new(x, 26, craneZ), 0.45, "Trim")
			end
			b:Detail("Cargo Spreader", Vector3.new(20, 2, 8), Vector3.new(craneX + 44, 25, craneZ), "Accent")
			b:Detail("Distant Service Barge", Vector3.new(132, 11, 38), Vector3.new(50, -2, 238), "Trim")
			b:Detail("Barge Equipment Deck", Vector3.new(91, 2.5, 28), Vector3.new(54, 4.4, 238), "Panel")
			b:Detail("Barge Wheelhouse", Vector3.new(28, 11, 29), Vector3.new(92, 10, 238), "Wall")
			b:Detail("Barge Wheelhouse Glazing", Vector3.new(22, 3.6, 0.2), Vector3.new(92, 12.5, 223.4), "Glazing")
		end,
	},
	{
		Id = "lockdown", Name = "Lockdown", Description = "An empty downtown with connected storefronts and accessible rooftops.",
		Width = 380, Depth = 360, Palette = city,
		Zones = {"Civic Plaza", "Office Building", "Retail Block", "Parking Structure", "Courtyard", "Service Streets"},
		Build = function(b, c)
			local plaza = c[1]
			b:ChartFootprint(plaza.X, plaza.Z, 59, 57, "Landmark")
			b:Deck("Civic Plaza Paving", plaza.X, plaza.Z, 59, 57, 0.3, "Floor")
			b:Crate(plaza.X, plaza.Z, 18, 3, 18, "Trim")
			for _, side in {-1, 1} do
				beam(b, "Civic Sculpture", plaza + Vector3.new(7 * side, 2, 0), plaza + Vector3.new(4 * side, 19, 0), 4, "Accent")
				b:Crate(plaza.X - 22, plaza.Z + 15 * side, 14, 3, 7, "Cover")
				b:Mark("Plaza Stone Inlay", plaza.X, plaza.Z + 24 * side, 53, 1.25, {Y = 0.3, Role = "Panel"})
			end
			beam(b, "Civic Sculpture Crosspiece", plaza + Vector3.new(-4, 19, 0), plaza + Vector3.new(4, 19, 0), 3.1, "Accent")
			b:Building("Civic Offices", c[2].X, c[2].Z, 77, 81, {Levels = 2, Roof = true, Rooms = true, Style = "Glazed"})
			b:Building("Market Row", c[3].X, c[3].Z, 73, 65, {Rooms = true, Style = "Glazed"})
			b:Building("City Parking", c[4].X, c[4].Z, 77, 86, {Roof = true, Open = true, Style = "Shelter"})
			b:Mark("Cross Street Surface", 3, 4, 350, 29, {Role = "Paving"})
			stripes(b, c[4].X, c[4].Z - 35, 7, 8)
			for _, side in {-1, 1} do
				planter(b, c[5].X + 24 * side, c[5].Z, 12, 34)
				b:Crate(c[6].X + 17 * side, c[6].Z + side * 18, 12, 4, 21, "Scenery")
				b:Prop("CityGarbageBin", CFrame.new(c[6].X + 17 * side + 2, 0, c[6].Z + side * 18 - 11.9), 0.31)
				b:Prop("CityStreetLamp", CFrame.new(plaza.X + side * 27, 0.3, plaza.Z + side * 24), 2.15)
				b:Mark("Sidewalk Band", c[3].X + 37 * side, 0, 4.2, 34, {Angle = math.pi / 2, Role = "Panel", Y = 0.04})
			end
			stripes(b, c[6].X, 0, 10, 4)
			stripes(b, c[1].X, 0, 9, 4)
			for index = -3, 3 do
				local height = 24 + (index % 3) * 14
				b:Detail("Distant Skyline", Vector3.new(44, height, 28), Vector3.new(index * 65, height / 2 - 8, -213), "Scenery")
				b:Detail("Skyline Setback", Vector3.new(30, 9, 19), Vector3.new(index * 65 - 3, height - 3.5, -214), "Panel")
				for _, elevation in {0.52, 0.76} do
					b:Detail("Skyline Window Ribbon", Vector3.new(34, 1.7, 0.16),
						Vector3.new(index * 65, height * elevation - 8, -198.9), "Glazing")
				end
			end
		end,
	},
	{
		Id = "dustline", Name = "Dustline", Description = "Sun-bleached yards, a wide maintenance hangar and a rocky perimeter.",
		Width = 480, Depth = 380, Palette = desert,
		Zones = {"Central Compound", "Barracks", "Administration", "Maintenance Hangar", "Storage Yard", "Rocky Perimeter"},
		Build = function(b, c)
			local tower = c[1] + Vector3.new(0, 0, -9)
			for _, side in {-1, 1} do
				beam(b, "Relay Tower Leg", tower + Vector3.new(side * 8, 5, -5), tower + Vector3.new(0, 54, 0), 1.4, "Trim")
				beam(b, "Relay Tower Leg", tower + Vector3.new(side * 8, 5, 5), tower + Vector3.new(0, 54, 0), 1.4, "Trim")
				beam(b, "Relay Tower Bracing", tower + Vector3.new(-side * 6, 16, -4),
					tower + Vector3.new(side * 3, 37, -2), 0.86, "Panel")
				b:Detail("Relay Array", Vector3.new(3, 10, 1.5), tower + Vector3.new(side * 7, 51, 0), "Wall")
			end
			beam(b, "Relay Crossbar", tower + Vector3.new(-10, 48, 0), tower + Vector3.new(10, 48, 0), 2, "Trim")
			b:Pipe("Relay Mast", tower + Vector3.new(0, 50, 0), tower + Vector3.new(0, 64, 0), 1.3, "Trim")
			b:Detail("Relay Beacon", Vector3.new(1, 1, 1), tower + Vector3.new(0, 64, 0), "Lamp",
				{Color = Color3.fromRGB(238, 109, 67), Shape = Enum.PartType.Ball})
			b:ChartFootprint(tower.X, tower.Z, 24, 23, "Landmark")
			b:Crate(tower.X, tower.Z, 24, 5, 23, "Cover")
			b:Crate(c[1].X + 26, c[1].Z + 19, 18, 4, 10, "Cover")
			b:Building("Barracks", c[2].X, c[2].Z, 79, 61, {Rooms = true, Style = "Barracks"})
			b:Building("Administration", c[3].X, c[3].Z, 76, 72, {Levels = 2, Rooms = true, Style = "Glazed"})
			b:Building("Maintenance Hangar", c[4].X, c[4].Z, 105, 85,
				{Height = 24, Open = true, Wide = true, Style = "Shelter"})
			b:Crate(c[4].X + 28, c[4].Z, 19, 5, 28, "Cover")
			loadingMarks(b, c[4].X - 2, c[4].Z, 28, 114)
			highVent(b, c[2].X - 16, 14.75, c[2].Z + 11, 21)
			highVent(b, c[4].X, 24.75, c[4].Z - 15, 31)
			for _, side in {-1, 1} do
				b:Crate(c[5].X + 21 * side, c[5].Z + 17 * side, 15, 7, 26, "Cover")
				b:Crate(c[5].X - 19 * side, c[5].Z + 16 * side, 10, 4, 9, "Trim")
				b:Mark("Storage Yard Pad", c[5].X + 21 * side, c[5].Z + 17 * side, 25, 33, {Role = "Paving"})
			end
			platform(b, "Perimeter Overlook", c[6].X, c[6].Z, 10, 16, 22, 24)
			b:Mark("Perimeter Walkway", c[6].X + 25, c[6].Z, 13, 90, {Role = "Paving", Angle = 0.11})
			for index = 1, 4 do
				local height = 7 + index * 5
				local position = CFrame.new(254 + index * 10, height / 2 - 3, 42 + index * 24)
				b:Detail("Sandstone Ridge", Vector3.new(44, height, 48), position * CFrame.Angles(0, index * 0.23, 0),
					"Scenery", {Shape = Enum.PartType.Wedge})
				b:Detail("Sandstone Talus", Vector3.new(26, height * 0.62, 28),
					position * CFrame.new(2, -height * 0.28, 16) * CFrame.Angles(0, index * 0.32, 0),
					"Scenery", {Shape = Enum.PartType.Ball, Color = Color3.fromRGB(133, 102, 74)})
			end
		end,
	},
	{
		Id = "ironworks", Name = "Ironworks", Description = "An idle steelworks with broad interiors and a raised factory catwalk.",
		Width = 360, Depth = 320, Palette = factory,
		Zones = {"Production Hall", "Fabrication Workshop", "Control Office", "Loading Courtyard", "Storage Annex", "Maintenance Corridor"},
		Build = function(b, c)
			b:Building("Production Hall", c[1].X, c[1].Z, 84, 98, {Height = 28, Wide = true, Style = "Industrial"})
			platform(b, "Inspection Catwalk", c[1].X + 22, c[1].Z, 14, 11, 28, 28)
			local furnace = c[1] + Vector3.new(-17, 0, -2)
			b:ChartFootprint(furnace.X, furnace.Z, 24, 27, "Landmark")
			b:Crate(furnace.X, furnace.Z, 24, 5, 27, "Trim")
			b:Part("Cold Furnace", Vector3.new(17, 13, 13), CFrame.new(furnace + Vector3.new(0, 13, 0))
				* CFrame.Angles(0, 0, math.pi / 2), "Cover", {Shape = Enum.PartType.Cylinder})
			b:Pipe("Furnace Exhaust", furnace + Vector3.new(0, 20, 0), furnace + Vector3.new(0, 44, 0), 5, "Trim")
			b:Pipe("Furnace Rim", furnace + Vector3.new(0, 18, 0), furnace + Vector3.new(0, 19.4, 0), 13.35, "Panel")
			b:Pipe("Furnace Rim", furnace + Vector3.new(0, 9, 0), furnace + Vector3.new(0, 10.4, 0), 13.35, "Panel")
			b:Pipe("Exhaust Collar", furnace + Vector3.new(0, 40, 0), furnace + Vector3.new(0, 44, 0), 6.1, "Cover")
			b:Pipe("Cooling Line", furnace + Vector3.new(0, 23, 0), furnace + Vector3.new(38, 23, 0), 2.8, "Cover")
			b:Pipe("Cooling Line", furnace + Vector3.new(38, 23, 0), furnace + Vector3.new(38, 25.8, 0), 2.8, "Cover")
			b:Light(furnace + Vector3.new(15, 22.4, 0), 1.8, 30)
			for _, side in {-1, 1} do
				b:Mark("Furnace Clearance", furnace.X + side * 13.1, furnace.Z, 0.75, 30)
			end
			b:Building("Fabrication Workshop", c[2].X, c[2].Z, 69, 71, {Wide = true, Style = "Industrial"})
			b:Crate(c[2].X - 19, c[2].Z + 10, 12, 5, 15, "Cover")
			b:Building("Control Office", c[3].X, c[3].Z, 65, 66, {Levels = 2, Rooms = true, Style = "Glazed"})
			b:Building("Storage Annex", c[5].X, c[5].Z, 67, 75, {Wide = true, Style = "Industrial"})
			b:Building("Maintenance Corridor", c[6].X, c[6].Z, 46, 73, {Wide = true, Style = "Industrial"})
			for _, side in {-1, 1} do
				local pipeZ = c[6].Z + 16 * side
				b:Pipe("Overhead Utility Conduit", Vector3.new(c[5].X - 24, 18, pipeZ),
					Vector3.new(c[6].X + 17, 18, pipeZ), 2.1, "Panel")
			end
			highVent(b, c[2].X + 14, 14.8, c[2].Z - 18, 24)
			b:Crate(c[4].X - 22, c[4].Z + 15, 21, 4, 9, "Cover")
			b:Crate(c[4].X + 20, c[4].Z - 17, 19, 7, 11, "Trim")
			loadingMarks(b, c[4].X, c[4].Z - 4, 24, 85)
			stripes(b, c[4].X, c[4].Z + 28, 10, 5)
		end,
	},
	{
		Id = "whiteout", Name = "Whiteout", Description = "A snowbound radar station over an underground operations wing.",
		Width = 440, Depth = 360, Palette = snow,
		Zones = {"Exterior Compound", "Radar Operations", "Barracks", "Vehicle Shelter", "Underground Operations", "Mountain Courtyard"},
		GroundGap = {-15, 15, 50, 130},
		Build = function(b, c)
			b:Building("Radar Operations", c[2].X, c[2].Z, 72, 76, {Levels = 2, Rooms = true, Style = "Bunker"})
			b:Pipe("Radome Pedestal", c[2] + Vector3.new(0, 28, 0), c[2] + Vector3.new(0, 33, 0), 34, "Panel")
			b:Pipe("Radome Service Ring", c[2] + Vector3.new(0, 32.5, 0), c[2] + Vector3.new(0, 33.5, 0), 36, "Glazing")
			b:Detail("Radar Dome", Vector3.new(32, 23, 32), c[2] + Vector3.new(0, 37.5, 0),
				"Scenery", {Shape = Enum.PartType.Ball, Color = Color3.fromRGB(221, 230, 235), Material = M.SmoothPlastic})
			b:Building("Barracks", c[3].X, c[3].Z, 79, 66, {Rooms = true, Style = "Barracks"})
			b:Building("Vehicle Shelter", c[4].X, c[4].Z, 77, 76, {Open = true, Wide = true, Style = "Shelter"})
			underground(b, c[5].X, c[5].Z)
			b:ChartFootprint(c[6].X, c[6].Z, 18, 30, "Landmark")
			platform(b, "Observation Platform", c[6].X, c[6].Z, 10, 18, 30, 24)
			loadingMarks(b, c[4].X, c[4].Z, 23, 97)
			b:Mark("Radar Access Road", c[2].X, c[2].Z + 48, 22, 19, {Role = "Paving"})
			highVent(b, c[3].X - 18, 14.8, c[3].Z + 13, 21)
			for _, side in {-1, 1} do
				b:Crate(c[1].X + 17 * side, c[1].Z + 17 * side, 17, 5, 11, "Cover")
				b:Crate(c[6].X + 24 * side, c[6].Z + 10 * side, 14, 5, 22, "Scenery")
				b:Detail("Snow Drift Crown", Vector3.new(14, 1.1, 22),
					c[6] + Vector3.new(24 * side, 5, 10 * side), "Ground", {Shape = Enum.PartType.Ball})
			end
			for index = -3, 3 do
				local height = 17 + (index % 3) * 11
				local mass = CFrame.new(index * 67, height / 2 - 3, 215) * CFrame.Angles(0, index * 0.25, 0)
				b:Detail("Mountain Backdrop", Vector3.new(66, height + 4, 41), mass, "Scenery", {Shape = Enum.PartType.Wedge})
				b:Detail("Mountain Snow Shelf", Vector3.new(38, height * 0.48, 27),
					mass * CFrame.new(-5, height * 0.31, 5), "Ground", {Shape = Enum.PartType.Wedge})
			end
		end,
	},
}

MapLayouts.All = layouts
MapLayouts.LobbyPalette = factory
return MapLayouts
