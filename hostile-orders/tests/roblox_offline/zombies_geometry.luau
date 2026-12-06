local fixture = require("./geometry_fixture")
local roblox = require("@lune/roblox")
local Catalog = require("../../src/shared/ZombiesCatalog")
local workspace = fixture.newInstance("Workspace")
local loadModule = fixture.serverModuleLoader(workspace, {
	Instance = { new = fixture.newInstance },
})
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
		item.CFrame = CFrame.new(item.Position)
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
	local rack = Maps.makeStation(map, 1, "Supply Rack", Vector3.new(-8, 1.4, 9))
	local terminal = Maps.makeStation(map, entry.extractionZone, "Evidence Terminal", Vector3.new(0, 1.4, -10))
	assert(rack.Size == Vector3.new(2.5, 2.5, 2.5) and terminal.Size == rack.Size)
	assert(rack.CanCollide and terminal.CanCollide)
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
	assert(names["Storage Case Latch"] and names["Station Control Surface"])
	assert(#parts <= 205 and pointLights == 6, entry.name .. " exceeds the map presentation budget")
	print(string.format("%s: 24 clear spawns, six accessible rooms, %d parts and %d lights.", entry.name, #parts, pointLights))
end
