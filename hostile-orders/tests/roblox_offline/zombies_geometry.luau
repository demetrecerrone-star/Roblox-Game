local fixture = require("./geometry_fixture")
local roblox = require("@lune/roblox")
local Catalog = require("../../src/shared/ZombiesCatalog")
local workspace = fixture.newInstance("Workspace")
local loadModule = fixture.serverModuleLoader(workspace, {
	Instance = { new = fixture.newInstance },
	script = { Parent = { RobloxModelPlacement = "RobloxModelPlacement", RobloxModelAssets = "RobloxModelAssets" } },
}, {RobloxModelAssets = {clone = fixture.cloneStoreModel}})
local Maps = loadModule("ZombiesMap")
local Vector3, CFrame = roblox.Vector3, roblox.CFrame
local requiredLandmarks = {
	quarantine_zero = { "Containment Observation Bay", "Emergency Power Bank", "Courtyard Evacuation Marking" },
	dead_freight = { "Freight Gantry Crane", "Dock Shelter Mooring Board", "Harbor Waterline" },
	silent_ridge = { "Silent Ridge Radome", "Mountain Ridge Silhouette", "Operations Instrument Panel" },
}

for index, entry in Catalog.Maps do
	local map = Maps.build(entry, index)
	local params = { FilterDescendantsInstances = { map.geometry } }
	for _, item in fixture.parts(map.geometry) do
		item.CFrame = item.CFrame or CFrame.new(item.Position)
	end
	local spawnCount = 0
	local positions = {}
	for zone, spawns in map.spawnByZone do
		for _, position in spawns do
			spawnCount += 1
			assert(not positions[tostring(position)])
			positions[tostring(position)] = true
			local intersection = workspace:GetPartBoundsInBox(CFrame.new(position), Vector3.new(3, 5, 3), params)
			assert(#intersection == 0, entry.name .. " has an obstructed infected spawn")
			local floor = workspace:Raycast(position, Vector3.new(0, -6, 0), params)
			assert(floor and floor.Instance.Name == "Facility Floor")
		end

		local center = map.centerByZone[zone] + Vector3.new(0, 3.2, 0)
		local corridor = Vector3.new(center.X, center.Y, map.origin.Z)
		local blocking = workspace:Raycast(center, corridor - center, params)
		if zone == 1 then
			assert(not blocking and map.gates[zone] == nil)
		else
			assert(blocking and blocking.Instance == map.gates[zone])
			map.gates[zone]:Destroy()
			assert(not workspace:Raycast(center, corridor - center, params))
		end
	end
	assert(spawnCount == 24)
	assert(#map.shortcuts == 2)
	for _, route in map.shortcuts do
		local connected = false
		for _, connection in entry.connections do
			connected = connected or (table.find(connection, route.first) and table.find(connection, route.second))
		end
		assert(connected, "A shortcut must connect adjacent progression zones")
		local from = route.gate.Position + Vector3.new(-6, -1.8, 0)
		local direction = Vector3.xAxis * 12
		local hit = workspace:Raycast(from, direction, params)
		assert(hit and hit.Instance == route.gate, entry.name .. " shortcut is obstructed before its gate")
		Maps.openRoutes(map, {[route.first] = true})
		assert(route.gate, "A shortcut opened before both rooms unlocked")
		Maps.openRoutes(map, {[route.first] = true, [route.second] = true})
		assert(not route.gate and not workspace:Raycast(from, direction, params), entry.name .. " shortcut is obstructed")
	end

	local stations = {
		{"Supply Rack", "CampaignArchiveShelf", Vector3.new(-8, 1.4, 9)},
		{"Ammunition", "ZombiesAmmoBox", Vector3.new(8, 1.4, 9)},
		{"Equipment Supply", "ZombiesEquipmentCase", Vector3.new(8, 1.4, -9)},
		{"Mystery Box", "ZombiesMysteryCache", Vector3.new(0, 1.4, -9)},
	}
	for _, spec in stations do
		local name, key, offset = table.unpack(spec)
		local station = Maps.makeStation(map, 1, name, offset)
		assert(station.CanCollide and station.Transparency == 1 and station.Attributes.ZombiesProp == key)
		assert(station.Size ~= Vector3.new(2.5, 2.5, 2.5))
		local visual
		for _, item in station.Children do
			if item.Name == key then visual = item end
		end
		assert(visual and #fixture.parts(visual) > 0)
		for _, mesh in fixture.parts(visual) do
			assert(not mesh.CanQuery and not mesh.CanCollide and not mesh.CanTouch)
		end
		local center = station.Position + Vector3.yAxis * 1.5
		assert(#workspace:GetPartBoundsInBox(CFrame.new(center), Vector3.new(2, 1, 2), params) == 0,
			entry.name .. " has scenery obstructing " .. name)
	end
	local terminal = Maps.makeStation(map, entry.extractionZone, "Evidence Terminal", Vector3.new(0, 1.4, -10))
	assert(terminal.Attributes.ZombiesProp == "ZombiesEvidenceConsole")

	local drop = fixture.newInstance("Part")
	Maps.dressPickup(drop, map.centerByZone[1], "ammo_supply")
	assert(drop.Attributes.ZombiesProp == "ZombiesAmmoBox" and drop.Transparency == 1)

	local names = {}
	local pointLights = 0
	local parts = fixture.parts(map.model)
	for _, item in parts do
		names[item.Name] = true
		if item.Attributes.ZombiesDetail then
			assert(not item.CanCollide and not item.CanQuery and not item.CanTouch and not item.CastShadow,
				entry.name .. " contains scenery that interferes with gameplay")
		end
		for _, child in item.Children do
			if child.ClassName == "PointLight" then
				assert(child.Range <= 28 and not child.Shadows)
				pointLights += 1
			end
		end
	end
	for _, name in requiredLandmarks[entry.id] do
		assert(names[name], entry.name .. " is missing " .. name)
	end
	assert(names["Connector Cover"] and names["Exterior Guard Wall"])
	assert(#parts <= 260 and pointLights == 6,
		string.format("%s has %d parts and %d lamps outside its presentation budget", entry.name, #parts, pointLights))
	print(string.format("%s: 24 clear spawns, six accessible rooms, two gated shortcuts, %d parts and %d lights.",
		entry.name, #parts, pointLights))
end
