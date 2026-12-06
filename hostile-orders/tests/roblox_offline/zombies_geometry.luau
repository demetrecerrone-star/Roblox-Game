local fixture = require("./geometry_fixture")
local roblox = require("@lune/roblox")
local Catalog = require("../../src/shared/ZombiesCatalog")
local workspace = fixture.newInstance("Workspace")
local loadModule = fixture.serverModuleLoader(workspace, {
	Instance = { new = fixture.newInstance },
})
local Maps = loadModule("ZombiesMap")
local Vector3, CFrame = roblox.Vector3, roblox.CFrame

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
	print(entry.name .. " has 24 clear enemy spawn points and six rooms with ordinary access.")
end
