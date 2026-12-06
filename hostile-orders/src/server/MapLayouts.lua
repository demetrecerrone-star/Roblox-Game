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
}
local city = {
	Ground = finish(83, 83, 86, M.Asphalt), Floor = finish(128, 125, 117, M.Concrete),
	Wall = finish(149, 146, 139, M.Concrete), Trim = finish(54, 58, 64, M.Metal),
	Cover = finish(127, 105, 82, M.Concrete), Accent = finish(229, 215, 174, M.SmoothPlastic),
	Lamp = finish(255, 242, 219, M.Neon), Scenery = finish(101, 109, 121, M.Concrete),
}
local desert = {
	Ground = finish(164, 130, 90, M.Sand), Floor = finish(138, 121, 95, M.Concrete),
	Wall = finish(169, 152, 120, M.Concrete), Trim = finish(77, 76, 61, M.Metal),
	Cover = finish(103, 109, 82, M.Metal), Accent = finish(221, 167, 87, M.SmoothPlastic),
	Lamp = finish(255, 238, 207, M.Neon), Scenery = finish(114, 87, 68, M.Rock),
}
local factory = {
	Ground = finish(72, 70, 73, M.Concrete), Floor = finish(97, 102, 107, M.DiamondPlate),
	Wall = finish(104, 84, 77, M.Metal), Trim = finish(56, 58, 66, M.Metal),
	Cover = finish(113, 84, 65, M.Metal), Accent = finish(230, 143, 64, M.SmoothPlastic),
	Lamp = finish(255, 204, 131, M.Neon), Scenery = finish(62, 61, 67, M.Metal),
}
local snow = {
	Ground = finish(192, 206, 212, M.Snow), Floor = finish(104, 123, 134, M.Concrete),
	Wall = finish(91, 113, 126, M.Concrete), Trim = finish(46, 61, 75, M.Metal),
	Cover = finish(85, 104, 113, M.Metal), Accent = finish(216, 167, 93, M.SmoothPlastic),
	Lamp = finish(215, 238, 255, M.Neon), Scenery = finish(114, 127, 139, M.Rock),
}

local function beam(builder, name, from, to, thickness, role)
	local center = (from + to) / 2
	local direction = (to - from).Unit
	local up = math.abs(direction:Dot(Vector3.yAxis)) > 0.99 and Vector3.xAxis or Vector3.yAxis
	builder:Part(name, Vector3.new(thickness, thickness, (to - from).Magnitude),
		CFrame.lookAt(center, to, up), role, {Collide = false})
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

local function underground(builder, x, z)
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
	builder:Light(Vector3.new(x, -2, z))
	builder:Sign("Underground Operations", Vector3.new(x + 13, 3.2, z - 41), 18, 1.8)
end

local layouts = {
	{
		Id = "black_harbor", Name = "Black Harbor", Description = "Loading docks, container yards and linked warehouses.",
		Width = 420, Depth = 340, Palette = harbor,
		Zones = {"Container Yard", "Warehouse A", "Warehouse B", "Dock Apron", "Customs Office", "Maintenance Yard"},
		Build = function(b, c)
			for _, stack in {{-28, -22, 8, 32}, {16, -22, 12, 34}, {-17, 19, 12, 26}, {26, 18, 8, 29}} do
				b:Crate(c[1].X + stack[1], c[1].Z + stack[2], 10, stack[3], stack[4], "Cover")
			end
			b:Building("Warehouse A", c[2].X, c[2].Z, 86, 88, {Levels = 2, Mezzanine = true, Wide = true})
			b:Crate(c[2].X - 24, c[2].Z + 21, 13, 5, 12, "Cover")
			b:Building("Warehouse B", c[3].X, c[3].Z, 75, 82, {Levels = 2, Rooms = true})
			b:Building("Customs Office", c[5].X, c[5].Z, 57, 65, {Levels = 2, Rooms = true})
			b:Building("Maintenance Shed", c[6].X - 19, c[6].Z, 37, 57, {Wide = true})
			b:Crate(c[6].X + 25, c[6].Z + 12, 17, 5, 21, "Cover")
			b:Crate(c[4].X - 14, c[4].Z + 12, 20, 4, 11, "Cover")
			b:Crate(c[4].X + 25, c[4].Z - 15, 12, 5, 14, "Cover")
			stripes(b, c[4].X, c[4].Z + 38, 12, 5)
			b:Part("Harbor Water", Vector3.new(620, 0.3, 180), Vector3.new(0, -6, 260),
				"Scenery", {Collide = false})
			local craneX, craneZ = c[4].X, 185
			for _, side in {-1, 1} do
				local x = craneX + 19 * side
				beam(b, "Cargo Crane Leg", Vector3.new(x, -5, craneZ), Vector3.new(craneX + 9 * side, 48, craneZ), 6, "Cover")
				beam(b, "Cargo Crane Leg", Vector3.new(x, -5, craneZ + 20), Vector3.new(craneX + 9 * side, 48, craneZ), 6, "Cover")
			end
			beam(b, "Cargo Crane Boom", Vector3.new(craneX - 58, 50, craneZ), Vector3.new(craneX + 65, 50, craneZ), 5, "Cover")
			beam(b, "Cargo Crane Brace", Vector3.new(craneX + 42, 48, craneZ), Vector3.new(craneX, 70, craneZ), 2.5, "Cover")
			beam(b, "Cargo Crane Brace", Vector3.new(craneX - 42, 48, craneZ), Vector3.new(craneX, 70, craneZ), 2.5, "Cover")
		end,
	},
	{
		Id = "lockdown", Name = "Lockdown", Description = "An empty downtown with connected storefronts and accessible rooftops.",
		Width = 380, Depth = 360, Palette = city,
		Zones = {"Civic Plaza", "Office Building", "Retail Block", "Parking Structure", "Courtyard", "Service Streets"},
		Build = function(b, c)
			local plaza = c[1]
			b:Deck("Civic Plaza Paving", plaza.X, plaza.Z, 59, 57, 0.3, "Floor")
			b:Crate(plaza.X, plaza.Z, 18, 3, 18, "Trim")
			for _, side in {-1, 1} do
				beam(b, "Civic Sculpture", plaza + Vector3.new(7 * side, 2, 0), plaza + Vector3.new(4 * side, 19, 0), 4, "Accent")
				b:Crate(plaza.X - 22, plaza.Z + 15 * side, 14, 3, 7, "Cover")
			end
			b:Building("Civic Offices", c[2].X, c[2].Z, 77, 81, {Levels = 2, Roof = true, Rooms = true})
			b:Building("Market Row", c[3].X, c[3].Z, 73, 65, {Rooms = true})
			b:Building("City Parking", c[4].X, c[4].Z, 77, 86, {Roof = true, Open = true})
			stripes(b, c[4].X, c[4].Z - 35, 7, 8)
			for _, side in {-1, 1} do
				b:Crate(c[5].X + 24 * side, c[5].Z, 12, 4, 34, "Cover")
				b:Crate(c[6].X + 17 * side, c[6].Z + side * 18, 12, 4, 21, "Scenery")
			end
			stripes(b, c[6].X, 0, 10, 4)
			for index = -3, 3 do
				local height = 24 + (index % 3) * 14
				b:Part("Distant Skyline", Vector3.new(44, height, 28), Vector3.new(index * 65, height / 2 - 8, -213),
					"Scenery", {Collide = false})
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
			end
			beam(b, "Relay Crossbar", tower + Vector3.new(-10, 48, 0), tower + Vector3.new(10, 48, 0), 2, "Trim")
			b:Crate(tower.X, tower.Z, 24, 5, 23, "Cover")
			b:Crate(c[1].X + 26, c[1].Z + 19, 18, 4, 10, "Cover")
			b:Building("Barracks", c[2].X, c[2].Z, 79, 61, {Rooms = true})
			b:Building("Administration", c[3].X, c[3].Z, 76, 72, {Levels = 2, Rooms = true})
			b:Building("Maintenance Hangar", c[4].X, c[4].Z, 105, 85, {Height = 24, Open = true, Wide = true})
			b:Crate(c[4].X + 28, c[4].Z, 19, 5, 28, "Cover")
			for _, side in {-1, 1} do
				b:Crate(c[5].X + 21 * side, c[5].Z + 17 * side, 15, 7, 26, "Cover")
				b:Crate(c[5].X - 19 * side, c[5].Z + 16 * side, 10, 4, 9, "Trim")
			end
			platform(b, "Perimeter Overlook", c[6].X, c[6].Z, 10, 16, 22, 24)
			for index = 1, 4 do
				local height = 7 + index * 5
				b:Part("Sandstone Ridge", Vector3.new(29, height, 36),
					CFrame.new(254 + index * 10, height / 2 - 3, 42 + index * 24) * CFrame.Angles(0, index * 0.23, 0),
					"Scenery", {Collide = false})
			end
		end,
	},
	{
		Id = "ironworks", Name = "Ironworks", Description = "An idle steelworks with broad interiors and a raised factory catwalk.",
		Width = 360, Depth = 320, Palette = factory,
		Zones = {"Production Hall", "Fabrication Workshop", "Control Office", "Loading Courtyard", "Storage Annex", "Maintenance Corridor"},
		Build = function(b, c)
			b:Building("Production Hall", c[1].X, c[1].Z, 84, 98, {Height = 28, Wide = true})
			platform(b, "Inspection Catwalk", c[1].X + 22, c[1].Z, 14, 11, 28, 28)
			local furnace = c[1] + Vector3.new(-17, 0, -2)
			b:Crate(furnace.X, furnace.Z, 24, 5, 27, "Trim")
			b:Part("Cold Furnace", Vector3.new(17, 13, 13), CFrame.new(furnace + Vector3.new(0, 13, 0))
				* CFrame.Angles(0, 0, math.pi / 2), "Cover", {Shape = Enum.PartType.Cylinder})
			beam(b, "Furnace Exhaust", furnace + Vector3.new(0, 20, 0), furnace + Vector3.new(0, 44, 0), 5, "Trim")
			b:Building("Fabrication Workshop", c[2].X, c[2].Z, 69, 71, {Wide = true})
			b:Crate(c[2].X - 19, c[2].Z + 10, 12, 5, 15, "Cover")
			b:Building("Control Office", c[3].X, c[3].Z, 65, 66, {Levels = 2, Rooms = true})
			b:Building("Storage Annex", c[5].X, c[5].Z, 67, 75, {Wide = true})
			b:Building("Maintenance Corridor", c[6].X, c[6].Z, 46, 73, {Wide = true})
			b:Crate(c[4].X - 22, c[4].Z + 15, 21, 4, 9, "Cover")
			b:Crate(c[4].X + 20, c[4].Z - 17, 19, 7, 11, "Trim")
			stripes(b, c[4].X, c[4].Z + 28, 10, 5)
		end,
	},
	{
		Id = "whiteout", Name = "Whiteout", Description = "A snowbound radar station over an underground operations wing.",
		Width = 440, Depth = 360, Palette = snow,
		Zones = {"Exterior Compound", "Radar Operations", "Barracks", "Vehicle Shelter", "Underground Operations", "Mountain Courtyard"},
		GroundGap = {-15, 15, 50, 130},
		Build = function(b, c)
			b:Building("Radar Operations", c[2].X, c[2].Z, 72, 76, {Levels = 2, Rooms = true})
			b:Part("Radar Dome", Vector3.new(32, 24, 32), c[2] + Vector3.new(0, 33, 0),
				"Scenery", {Shape = Enum.PartType.Ball, Collide = false, Color = Color3.fromRGB(207, 219, 227)})
			b:Building("Barracks", c[3].X, c[3].Z, 79, 66, {Rooms = true})
			b:Building("Vehicle Shelter", c[4].X, c[4].Z, 77, 76, {Open = true, Wide = true})
			underground(b, c[5].X, c[5].Z)
			platform(b, "Observation Platform", c[6].X, c[6].Z, 10, 18, 30, 24)
			for _, side in {-1, 1} do
				b:Crate(c[1].X + 17 * side, c[1].Z + 17 * side, 17, 5, 11, "Cover")
				b:Crate(c[6].X + 24 * side, c[6].Z + 10 * side, 14, 5, 22, "Scenery")
			end
			for index = -3, 3 do
				local height = 17 + (index % 3) * 11
				b:Part("Mountain Backdrop", Vector3.new(53, height, 30),
					CFrame.new(index * 68, height / 2 - 3, 207) * CFrame.Angles(0, index * 0.36, 0),
					"Scenery", {Collide = false})
			end
		end,
	},
}

MapLayouts.All = layouts
MapLayouts.LobbyPalette = factory
return MapLayouts
