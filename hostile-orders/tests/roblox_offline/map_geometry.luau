local fixture = require('./geometry_fixture')
local fs = require('@lune/fs')
local roblox = require('@lune/roblox')
local Vector3 = setmetatable({
	xAxis = roblox.Vector3.new(1, 0, 0),
	yAxis = roblox.Vector3.new(0, 1, 0),
	zAxis = roblox.Vector3.new(0, 0, 1),
}, {__index = roblox.Vector3})
local workspace = fixture.newInstance('Workspace')
workspace.Now = 100

local meshReferences = {
	CityAirConditioner = {'rbxassetid://5849668048'},
	CityGarbageBin = {'rbxassetid://5678029902'},
	CityStreetLamp = {'rbxassetid://5263095549', 'rbxassetid://5263095385'},
}
local templates = {}
for key, meshIds in meshReferences do
	local roots = roblox.deserializeModel(fs.readFile('assets/roblox-model-templates/' .. key .. '.rbxmx'))
	local template = assert(roots[1])
	assert(#roots == 1 and template:IsA('Model') and template.Name == key)
	assert(template:GetAttribute('RobloxAssetId') == '6370681139')
	assert(#template:GetChildren() == #meshIds)
	for _, object in template:GetDescendants() do
		assert(object:IsA('MeshPart') or object:IsA('SurfaceAppearance'), 'Unexpected prop template component')
		if object:IsA('MeshPart') then
			assert(table.find(meshIds, object.MeshId), 'Unexpected mesh reference in ' .. key)
			assert(object.Anchored and not object.CanCollide and not object.CanQuery and not object.CanTouch)
		end
	end
	templates[key] = template
end

local function cloneProp(key)
	local template = assert(templates[key], key)
	local model = fixture.newInstance('Model')
	model.Name = key
	function model:GetDescendants()
		return self.Children
	end
	for _, mesh in template:GetChildren() do
		local part = fixture.newInstance('MeshPart')
		part.Name = mesh.Name
		part.CFrame = mesh.CFrame
		part.Size = mesh.Size
		part.Anchored = mesh.Anchored
		part.CanCollide = mesh.CanCollide
		part.CanQuery = mesh.CanQuery
		part.CanTouch = mesh.CanTouch
		function part:IsA(class)
			return class == 'BasePart'
		end
		part.Parent = model
	end
	return model
end

local loadModule = fixture.serverModuleLoader(workspace, {
	Vector3 = Vector3,
	Instance = {new = fixture.newInstance},
	Random = {new = function()
		return {NextNumber = function(_, low, high) return (low + high) / 2 end}
	end},
	RaycastParams = {new = function() return {} end},
	OverlapParams = {new = function() return {} end},
}, {
	RobloxModelAssets = {clone = cloneProp},
})
local service = loadModule('MapService')
local layouts = loadModule('MapLayouts')
local directionOffsets = {{1, 0}, {-1, 0}, {0, 1}, {0, -1}}
local landmarks = {
	black_harbor = {'Cargo Container', 'Cargo Crane Boom', 'Distant Service Barge'},
	lockdown = {'Civic Sculpture Crosspiece', 'Skyline Window Ribbon', 'Planting Bed'},
	dustline = {'Relay Mast', 'Relay Array', 'Sandstone Ridge'},
	ironworks = {'Cold Furnace', 'Furnace Exhaust', 'Overhead Utility Conduit'},
	whiteout = {'Radar Dome', 'Radome Service Ring', 'Bunker Bulkhead Header'},
}
local propsByMap = {
	black_harbor = { CityStreetLamp = 2, CityGarbageBin = 2 },
	lockdown = { CityStreetLamp = 2, CityGarbageBin = 2 },
	dustline = { CityAirConditioner = 4 },
	ironworks = { CityAirConditioner = 2 },
	whiteout = { CityAirConditioner = 2 },
}
local mobilePartBudget = 500
local mobileLightBudget = 12

local function cellKey(x, z)
	return x * 1000 + z
end

local function covered(bounds, x, z)
	for _, extent in bounds do
		if x >= extent[1] and x <= extent[2] and z >= extent[3] and z <= extent[4] then
			return true
		end
	end
	return false
end

local function reachGround(map, width, depth, spawnPoints)
	local groundParts, bodyParts = {}, {}
	for _, part in fixture.parts(map) do
		if not part.CanCollide then
			continue
		end
		local frame, half = part.CFrame, part.Size / 2
		local x, y, z = frame.Position.X, frame.Position.Y, frame.Position.Z
		local dx = fixture.projection(frame, half, 'X')
		local dy = fixture.projection(frame, half, 'Y')
		local dz = fixture.projection(frame, half, 'Z')
		if y + dy >= -0.1 and y + dy <= 0.35 then
			table.insert(groundParts, {x - dx, x + dx, z - dz, z + dz})
		end
		if y + dy > 0.35 and y - dy < 5.65 then
			table.insert(bodyParts, {x - dx - 1.5, x + dx + 1.5, z - dz - 1.5, z + dz + 1.5})
		end
	end
	local walkable = {}
	local step = 4
	for column = math.ceil((-width / 2 + 3) / step), math.floor((width / 2 - 3) / step) do
		for row = math.ceil((-depth / 2 + 3) / step), math.floor((depth / 2 - 3) / step) do
			local x, z = column * step, row * step
			if covered(groundParts, x, z) and not covered(bodyParts, x, z) then
				walkable[cellKey(column, row)] = true
			end
		end
	end
	local start = spawnPoints[1]
	local queue = {{math.round(start.X / step), math.round(start.Z / step)}}
	local startKey = cellKey(queue[1][1], queue[1][2])
	assert(walkable[startKey], 'Starting spawn has no ground-level approach')
	local reached = {[startKey] = true}
	local nextIndex = 1
	while nextIndex <= #queue do
		local point = queue[nextIndex]
		nextIndex += 1
		for _, offset in directionOffsets do
			local x, z = point[1] + offset[1], point[2] + offset[2]
			local key = cellKey(x, z)
			if walkable[key] and not reached[key] then
				reached[key] = true
				table.insert(queue, {x, z})
			end
		end
	end
	for _, point in spawnPoints do
		assert(reached[cellKey(math.round(point.X / step), math.round(point.Z / step))],
			string.format('%s isolated spawn at %s', map.Attributes.DisplayName, tostring(point)))
	end
	return #queue
end

assert(#service.Catalog == 5)
assert(service.GetSpawn({}, {}) == nil)
assert(service.Build('invalid') == nil)
local lobby = service.BuildLobby()
assert(lobby == service.BuildLobby())
local lobbySpawns, lobbyPlayers = {}, {}
for index = 1, 24 do
	local player = {Parent = workspace}
	lobbyPlayers[index] = player
	local position = service.GetLobbySpawn(player).Position
	assert(position.Z >= 650 and position.Z < 690)
	assert(not service.IsInBounds(position))
	assert(not lobbySpawns[tostring(position)], 'Repeated lobby slot with room remaining')
	lobbySpawns[tostring(position)] = true
end
for index, record in service.Catalog do
	local map = assert(service.Build(record.Id), record.Id)
	assert(map.Attributes.SpawnCandidateCount == 24 and map.Attributes.ZoneCount == 6)
	assert(map == service.Build(record.Id))
	local layout = layouts.All[index]
	local count = map.Attributes.ChartCount
	assert(count >= 4 and count <= 8, record.Id .. ' should have a bounded set of real map footprints')
	local hasUnderground = false
	for footprint = 1, count do
		local center = map.Attributes['ChartCenter' .. footprint]
		local size = map.Attributes['ChartSize' .. footprint]
		assert(size.X > 0 and size.Z > 0)
		assert(math.abs(center.X) + size.X / 2 <= layout.Width / 2)
		assert(math.abs(center.Z) + size.Z / 2 <= layout.Depth / 2)
		if map.Attributes['ChartKind' .. footprint] == 'Underground' then
			hasUnderground = true
			assert(center == Vector3.new(0, 0, 90) and size == Vector3.new(76, 0, 80))
		end
	end
	assert(hasUnderground == (record.Id == 'whiteout'))
	for zone, name in ipairs(layout.Zones) do
		assert(map.Attributes['ChartZone' .. zone] == name)
	end
	assert(not service.IsInBounds(Vector3.new(layout.Width, 0, 0)))
	assert(service.IsInBounds(Vector3.new(0, 3, 0)))
	assert(service.IsInBounds(Vector3.new(0, -12, 85)) == (record.Id == 'whiteout'))
	local locations, spawnPoints = {}, {}
	for _ = 1, 24 do
		local point = service.GetSpawn({}, {}).Position
		assert(not locations[tostring(point)], 'Repeated map spawn with unused slots available')
		locations[tostring(point)] = true
		table.insert(spawnPoints, point)
	end
	local parts = fixture.parts(map)
	local visibleProps = {}
	for _, child in map.Children do
		if templates[child.Name] then
			visibleProps[child.Name] = (visibleProps[child.Name] or 0) + 1
			for _, part in child.Children do
				assert(part.Attributes.MapDetail and part.Anchored)
				assert(not part.CanCollide and not part.CanQuery and not part.CanTouch)
			end
		end
	end
	for name, total in propsByMap[record.Id] do
		assert(visibleProps[name] == total, string.format('%s missing sourced props %s', record.Name, name))
	end
	local names = {}
	local wallRuns, pointLights = 0, 0
	for _, part in parts do
		names[part.Name] = true
		if part.Attributes.HostileOrdersWallRun then
			wallRuns += 1
		end
		if part.Attributes.MapDetail then
			assert(not part.CanCollide and not part.CanTouch and not part.CanQuery,
				'Render-only geometry overlaps match physics or combat queries')
		end
		for _, child in part.Children do
			if child.ClassName == 'PointLight' then
				pointLights += 1
			end
		end
	end
	assert(wallRuns > 0, 'Map has no wall-run surfaces')
	for _, name in landmarks[record.Id] do
		assert(names[name], string.format('%s landmark missing: %s', record.Name, name))
	end
	assert(#parts <= mobilePartBudget and pointLights <= mobileLightBudget, record.Name .. ' exceeds the mobile scene budget')
	local reachableCellCount = reachGround(map, layout.Width, layout.Depth, spawnPoints)
	print(string.format('%s: %d parts, %d lights, %d clear connected spawns, %d reachable ground cells',
		record.Name, #parts, pointLights, #spawnPoints, reachableCellCount))
	service.Destroy()
	assert(map.Destroyed and not lobby.Destroyed)
	workspace.Now += 20
end
