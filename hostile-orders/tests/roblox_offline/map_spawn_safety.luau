-- Runs MapService with the authored layout builders and offline anchored-box ray queries.
local fixture = require("./geometry_fixture")
local roblox = require("@lune/roblox")

local up = roblox.Vector3.new(0, 1, 0)
local Vector3 = setmetatable({
	xAxis = roblox.Vector3.new(1, 0, 0), yAxis = up, zAxis = roblox.Vector3.new(0, 0, 1),
}, { __index = roblox.Vector3 })
local workspace = fixture.newInstance("Workspace")
workspace.Now = 100
local function participant(team, position, health)
	local children = {
		HumanoidRootPart = { Position = position },
		Head = { Position = position + up * 1.55 },
		Humanoid = { Health = health or 100 },
	}
	return {
		MockPlayer = true,
		Team = team,
		IsA = function(_, class) return class == "Player" end,
		Character = {
			FindFirstChild = function(_, name) return children[name] end,
			FindFirstChildOfClass = function(_, class) return children[class] end,
		},
	}
end

local loadModule = fixture.serverModuleLoader(workspace, {
	Vector3 = Vector3,
	Instance = { new = fixture.newInstance },
	Random = { new = function()
		return { NextNumber = function(_, low, high) return (low + high) / 2 end }
	end },
	RaycastParams = { new = function() return {} end },
	OverlapParams = { new = function() return {} end },
	typeof = function(value)
		return if type(value) == "table" and value.MockPlayer then "Instance" else typeof(value)
	end,
}, {
	RobloxModelAssets = { clone = function() return nil end },
})
local maps = loadModule("MapService")
local localPlayer = participant("Rookwell", Vector3.new(0, 3.15, 650))

local function spawnPoints()
	local points = {}
	for _ = 1, 24 do
		points[#points + 1] = assert(maps.GetSpawn(localPlayer, {})).Position
	end
	workspace.Now += 20
	return points
end

local function blocked(from, to, ray)
	return workspace:Raycast(from, to - from, ray) ~= nil
end

local function findLongSightline(points, ray)
	for _, enemy in points do
		local covered, exposed
		for _, point in points do
			local distance = (point - enemy).Magnitude
			if not covered and distance >= 80 and distance < 113 and blocked(enemy, point, ray)
				and blocked(enemy + up * 1.55, point, ray)
				and blocked(enemy + up * 1.55, point + up * 1.55, ray) then
				covered = point
			elseif not exposed and distance > 135 and distance < 240 and not blocked(enemy, point, ray)
				and not blocked(enemy + up * 1.55, point + up * 1.55, ray) then
				exposed = point
			end
			if covered and exposed then
				return enemy, covered, exposed
			end
		end
	end
end

local function constrainTo(points, enemy, covered, exposed)
	local participants = { participant("Harrow", enemy) }
	-- Fill the other markers to compare two real candidates without score weights duplicating MapService.
	for _, point in points do
		if point ~= enemy and point ~= covered and point ~= exposed then
			participants[#participants + 1] = participant("Rookwell", point)
		end
	end
	return participants
end

local function safeVantage(point, query)
	local floor = workspace:Raycast(point, -up * 4.5, query)
	return maps.IsInBounds(point) and floor and floor.Normal.Y > 0.9 and floor.Position.Y >= 0
		and #workspace:GetPartBoundsInBox(roblox.CFrame.new(point), Vector3.new(3, 5.7, 3), query) == 0
end

local function clearVantages(map, points, query)
	local places = table.clone(points)
	for x = -map.Attributes.Width / 2 + 24, map.Attributes.Width / 2 - 24, 33 do
		for z = -map.Attributes.Depth / 2 + 24, map.Attributes.Depth / 2 - 24, 33 do
			local point = Vector3.new(x, 3.15, z)
			if safeVantage(point, query) then
				table.insert(places, point)
			end
		end
	end
	return places
end

local function findCoveredComparison(points, enemies, ray, headOnly)
	for _, enemy in enemies do
		local covered, exposed = {}, {}
		for _, point in points do
			local distance = (point - enemy).Magnitude
			if distance >= 32 and distance < 124 then
				local rootBlocked = blocked(enemy, point, ray)
				local headBlocked = blocked(enemy + up * 1.55, point + up * 1.55, ray)
				if rootBlocked and headBlocked and blocked(enemy + up * 1.55, point, ray) then
					table.insert(covered, { point = point, distance = distance })
				elseif not headBlocked and (not headOnly or rootBlocked) then
					table.insert(exposed, { point = point, distance = distance })
				end
			end
		end
		for _, protected in covered do
			for _, visible in exposed do
				local difference = visible.distance - protected.distance
				if (not headOnly and math.abs(difference) < 35) or (headOnly and difference >= 12 and difference < 50) then
					return enemy, protected.point, visible.point
				end
			end
		end
	end
end

local function verifyOccupancy(map, points, ray)
	local preferred = points[1]
	local allyPoint
	for _, direction in { Vector3.xAxis, -Vector3.xAxis, Vector3.zAxis, -Vector3.zAxis } do
		local point = preferred + direction * 8
		if safeVantage(point, ray) then
			allyPoint = point
			break
		end
	end
	assert(allyPoint, "No reachable support point beside authored spawn")
	local ally = participant("Rookwell", allyPoint)
	local deadOpponent = participant("Harrow", preferred, 0)
	local selected = assert(maps.GetSpawn(localPlayer, { [ally] = true, [deadOpponent] = true })).Position
	assert(selected == preferred, map.Attributes.DisplayName .. " ignored nearby ally or treated defeated opponent as an occupant")

	workspace.Now += 20
	local occupant = participant("Rookwell", preferred)
	local clearPosition = assert(maps.GetSpawn(localPlayer, { ally, occupant })).Position
	assert((clearPosition - preferred).Magnitude >= 7, "Spawn overlapped a living teammate")

	workspace.Now += 20
	local simultaneous = {}
	for index = 1, 10 do
		local team = if index % 2 == 0 then "Harrow" else "Rookwell"
		local player = participant(team, Vector3.new(0, 3.15, 650))
		local spawn = assert(maps.GetSpawn(player, simultaneous), "5v5 roster ran out of clear spawns").Position
		assert(safeVantage(spawn, ray))
		for _, placed in simultaneous do
			assert((spawn - placed.Character:FindFirstChild("HumanoidRootPart").Position).Magnitude >= 7,
				"Same-tick 5v5 assignment selected an occupied marker")
		end
		table.insert(simultaneous, participant(team, spawn))
	end

	local everyMarker = table.create(24)
	for index, point in points do
		everyMarker[index] = participant("Harrow", point)
	end
	assert(maps.GetSpawn(localPlayer, everyMarker) == nil, "All-occupied map returned an unsafe fallback")
	local lobby = maps.BuildLobby()
	local lobbySpawn = maps.GetLobbySpawn(localPlayer).Position
	assert(not maps.IsInBounds(lobbySpawn) and workspace:Raycast(lobbySpawn, -up * 6, { FilterDescendantsInstances = { lobby } }),
		"Staging fallback is not on an isolated lobby floor")
	workspace.Now += 20
end

local longSightlineChecked, headSightlinesChecked = 0, 0
for _, record in maps.Catalog do
	local map = assert(maps.Build(record.Id))
	local points = spawnPoints()
	local ray = { FilterDescendantsInstances = { map } }
	verifyOccupancy(map, points, ray)
	local vantages = clearVantages(map, points, ray)
	local enemy, covered, exposed = findLongSightline(points, ray)
	if enemy then
		local roster = constrainTo(points, enemy, covered, exposed)
		local selected = assert(maps.GetSpawn(localPlayer, roster)).Position
		assert(selected == covered, record.Name .. " picked a distant exposed marker over a covered alternative")
		longSightlineChecked += 1
		print(string.format("%s chose cover over a %.1f-stud sightline", record.Name, (exposed - enemy).Magnitude))
	end
	local closeEnemy, closeCover, visible = findCoveredComparison(points, vantages, ray, false)
	assert(closeEnemy, record.Name .. " provided no close-range visibility comparison")
	workspace.Now += 20
	local chosen = assert(maps.GetSpawn(localPlayer, constrainTo(points, closeEnemy, closeCover, visible))).Position
	assert(chosen == closeCover, record.Name .. " picked a close exposed marker over a covered alternative")

	local eyeEnemy, eyeCover, eyeExposed = findCoveredComparison(points, vantages, ray, true)
	if eyeEnemy then
		workspace.Now += 20
		local eyeChoice = assert(maps.GetSpawn(localPlayer, constrainTo(points, eyeEnemy, eyeCover, eyeExposed))).Position
		assert(eyeChoice == eyeCover, record.Name .. " ignored an exposed head-height sightline")
		headSightlinesChecked += 1
	end
	print(record.Name .. " passed nearby ally, living occupancy, five-person teams and covered spawn choice")
	maps.Destroy()
end
assert(longSightlineChecked >= 1 and headSightlinesChecked >= 3, "Expected visibility regression geometry was not exercised")
print(string.format("Verified %d long and %d head-height sightline comparisons", longSightlineChecked, headSightlinesChecked))
