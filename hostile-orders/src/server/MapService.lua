local Workspace = game:GetService("Workspace")

local MapBuilder = require(script.Parent.MapBuilder)
local MapLayouts = require(script.Parent.MapLayouts)

local MapService = {}
local catalog = {}
local layoutsById = {}
for _, layout in MapLayouts.All do
	layoutsById[layout.Id] = layout
	table.insert(catalog, table.freeze({Id = layout.Id, Name = layout.Name, Description = layout.Description}))
end
MapService.Catalog = table.freeze(catalog)

local activeMap
local lobby
local lobbySlots = setmetatable({}, {__mode = "k"})
local lobbyCenter = Vector3.new(0, 0, 650)
local lobbySlotCount = 24
local random = Random.new()
local occupancyRadius = 7
local reservationSeconds = 1.25
local eyeHeight = Vector3.yAxis * 1.55
local sightlineRange = 500

local function getCenters(layout)
	local width = layout.Width / 3
	local depth = layout.Depth / 2
	local centers = {}
	for _, row in {-1, 1} do
		for _, column in {-1, 0, 1} do
			table.insert(centers, Vector3.new(math.round(width * column), 0, depth / 2 * row))
		end
	end
	return centers
end

local function buildBoundary(builder, layout)
	local x, z = layout.Width / 2, layout.Depth / 2
	local northWest = Vector3.new(-x + 0.75, 0, -z + 0.75)
	local northEast = Vector3.new(x - 0.75, 0, -z + 0.75)
	local southWest = Vector3.new(-x + 0.75, 0, z - 0.75)
	local southEast = Vector3.new(x - 0.75, 0, z - 0.75)
	local boundaryHeight = 12
	local edges = {
		{"North", northWest, northEast, Vector3.zAxis},
		{"East", northEast, southEast, -Vector3.xAxis},
		{"South", southEast, southWest, -Vector3.zAxis},
		{"West", southWest, northWest, Vector3.xAxis},
	}
	for _, edge in edges do
		local name, from, to, inward = table.unpack(edge)
		builder:Wall("Perimeter " .. name, from, to, boundaryHeight, "Trim")
		local direction = (to - from).Unit
		local center = (from + to) / 2 + inward * 0.83 + Vector3.yAxis * (boundaryHeight - 1.1)
		builder:Detail("Perimeter Cap Strip", Vector3.new(0.21, 1, (to - from).Magnitude),
			CFrame.lookAt(center, center + direction), "Panel")
		for _, fraction in {0.13, 0.37, 0.63, 0.87} do
			local marker = from:Lerp(to, fraction) + inward * 0.94 + Vector3.yAxis * 7.4
			builder:Detail("Perimeter Boundary Marker", Vector3.new(0.16, 2.4, 0.43),
				CFrame.lookAt(marker, marker + direction) * CFrame.Angles(0.37, 0, 0), "Accent")
		end
	end
end

local function collectSpawns(model, layout, centers)
	local floorRay = RaycastParams.new()
	floorRay.FilterType = Enum.RaycastFilterType.Include
	floorRay.FilterDescendantsInstances = {model}
	local clearance = OverlapParams.new()
	clearance.FilterType = Enum.RaycastFilterType.Include
	clearance.FilterDescendantsInstances = {model}
	clearance.RespectCanCollide = true
	local candidates = {}
	for index, center in centers do
		for _, xSign in {-1, 1} do
			for _, zSign in {-1, 1} do
				local marker = center + Vector3.new(layout.Width / 9 * xSign, 0, layout.Depth / 6 * zSign)
				local floor = Workspace:Raycast(marker + Vector3.yAxis * 3, -Vector3.yAxis * 6, floorRay)
				assert(floor and floor.Normal.Y > 0.9 and floor.Position.Y < 0.8,
					"No spawn floor for " .. layout.Name .. " / " .. layout.Zones[index])
				local root = floor.Position + Vector3.yAxis * 3.15
				local direction = Vector3.new(center.X, root.Y, center.Z)
				local frame = CFrame.lookAt(root, direction)
				assert(#Workspace:GetPartBoundsInBox(frame, Vector3.new(4, 5.7, 4), clearance) == 0,
					"Obstructed spawn for " .. layout.Name .. " / " .. layout.Zones[index])
				table.insert(candidates, {Frame = frame, LastUsed = -math.huge})
			end
		end
	end
	return candidates, floorRay
end

function MapService.Destroy()
	if activeMap then
		activeMap.Model:Destroy()
		activeMap = nil
	end
end

function MapService.Build(mapId)
	local layout = layoutsById[mapId]
	if not layout then
		return nil
	end
	if activeMap and activeMap.Layout == layout then
		return activeMap.Model
	end
	local model = Instance.new("Model")
	model.Name = "HostileOrdersMap"
	model:SetAttribute("MapId", layout.Id)
	model:SetAttribute("DisplayName", layout.Name)
	model:SetAttribute("Width", layout.Width)
	model:SetAttribute("Depth", layout.Depth)
	model:SetAttribute("ZoneCount", #layout.Zones)
	for index, name in ipairs(layout.Zones) do
		model:SetAttribute("ChartZone" .. index, name)
	end
	local success, candidates, floorRay = pcall(function()
		local builder = MapBuilder.new(model, layout.Palette)
		local centers = getCenters(layout)
		builder:Deck("Map Ground", 0, 0, layout.Width, layout.Depth, 0, "Ground", layout.GroundGap)
		buildBoundary(builder, layout)
		layout.Build(builder, centers)
		model:SetAttribute("ChartCount", builder.ChartCount)
		model.Parent = Workspace
		return collectSpawns(model, layout, centers)
	end)
	if not success then
		model:Destroy()
		warn("Failed to build " .. layout.Name .. ": " .. tostring(candidates))
		return nil
	end
	MapService.Destroy()
	model:SetAttribute("SpawnCandidateCount", #candidates)
	activeMap = {Model = model, Layout = layout, Candidates = candidates, Ray = floorRay}
	return model
end

function MapService.IsInBounds(position)
	if not activeMap then
		return false
	end
	local layout = activeMap.Layout
	return math.abs(position.X) <= layout.Width / 2
		and math.abs(position.Z) <= layout.Depth / 2
		and position.Y >= (layout.GroundGap and -19 or -7)
		and position.Y < 100
end

local function livingParticipants(player, activePlayers)
	local result = {}
	for key, value in activePlayers do
		local other = typeof(key) == "Instance" and key or value
		if typeof(other) == "Instance" and other:IsA("Player") and other ~= player and other.Character then
			local root = other.Character:FindFirstChild("HumanoidRootPart")
			local humanoid = other.Character:FindFirstChildOfClass("Humanoid")
			if root and humanoid and humanoid.Health > 0 and MapService.IsInBounds(root.Position) then
				local head = other.Character:FindFirstChild("Head")
				table.insert(result, {
					Position = root.Position,
					Eye = if head then head.Position else root.Position + eyeHeight,
					Enemy = other.Team ~= player.Team,
				})
			end
		end
	end
	return result
end

local function scoreCandidate(candidate, opponents, elapsed, minimum, ray)
	local location = candidate.Frame.Position
	local score = random:NextNumber(0, 3) - math.max(0, 10 - elapsed) * 3
	for _, opponent in opponents do
		local distance = (opponent.Position - location).Magnitude
		if distance < occupancyRadius then
			return nil
		end
		if opponent.Enemy then
			score -= math.max(0, 115 - distance) * 0.18
		else
			score += math.max(0, 70 - distance) * 0.035
		end
	end
	if score <= minimum then
		return nil
	end
	local spawnEye = location + eyeHeight
	for _, opponent in opponents do
		local distance = (opponent.Position - location).Magnitude
		if opponent.Enemy and distance < sightlineRange then
			local eyeCover = Workspace:Raycast(opponent.Eye, spawnEye - opponent.Eye, ray)
			local torsoCover = eyeCover and Workspace:Raycast(opponent.Eye, location - opponent.Eye, ray)
			if not torsoCover then
				-- A distant clear shot still matters. Fade the penalty across usable combat range.
				score -= 35 * (1 - distance / sightlineRange) + math.max(0, 125 - distance) * 0.22
				if score <= minimum then
					return nil
				end
			end
		end
	end
	return score
end

function MapService.GetSpawn(player, activePlayers)
	if not activeMap then
		return nil
	end
	local now = Workspace:GetServerTimeNow()
	local opponents = livingParticipants(player, activePlayers or {})
	local best, bestScore, reserved, reservedScore
	bestScore, reservedScore = -math.huge, -math.huge
	for _, candidate in activeMap.Candidates do
		local elapsed = now - candidate.LastUsed
		local isReserved = elapsed < reservationSeconds
		local minimum = if isReserved then reservedScore else bestScore
		local score = scoreCandidate(candidate, opponents, elapsed, minimum, activeMap.Ray)
		if score then
			if isReserved then
				reserved, reservedScore = candidate, score
			else
				best, bestScore = candidate, score
			end
		end
	end
	local selected = best or reserved
	if not selected then
		return nil
	end
	selected.LastUsed = now
	return selected.Frame
end

function MapService.BuildLobby()
	if lobby then
		return lobby
	end
	local model = Instance.new("Model")
	model.Name = "HostileOrdersLobby"
	local builder = MapBuilder.new(model, MapLayouts.LobbyPalette)
	local x, z = lobbyCenter.X, lobbyCenter.Z
	builder:Deck("Staging Floor", x, z, 88, 80, 0, "Floor")
	builder:Accent("Staging Marking", x, z + 1, 3, 0, 65)
	builder:Wall("North Wall", Vector3.new(x - 44, 0, z - 40), Vector3.new(x + 44, 0, z - 40), 13, "Trim")
	builder:Wall("South Wall", Vector3.new(x - 44, 0, z + 40), Vector3.new(x + 44, 0, z + 40), 13, "Trim")
	builder:Wall("East Wall", Vector3.new(x + 44, 0, z - 40), Vector3.new(x + 44, 0, z + 40), 13, "Wall")
	builder:Wall("West Wall", Vector3.new(x - 44, 0, z - 40), Vector3.new(x - 44, 0, z + 40), 13, "Wall")
	builder:Sign("Hostile Orders", Vector3.new(x, 9.4, z - 39.15), 36, 4, Enum.NormalId.Back)
	builder:Crate(x - 34, z - 25, 13, 5, 15, "Cover")
	builder:Crate(x + 34, z - 25, 13, 5, 15, "Cover")
	builder:Part("Ceiling Truss", Vector3.new(88, 1, 20), Vector3.new(x, 12, z - 30), "Trim")
	builder:Light(Vector3.new(x - 23, 11.3, z - 27))
	builder:Light(Vector3.new(x + 23, 11.3, z - 27))
	model.Parent = Workspace
	lobby = model
	return lobby
end

function MapService.GetLobbySpawn(player)
	MapService.BuildLobby()
	local used = {}
	for existing, slot in lobbySlots do
		if existing.Parent then
			used[slot] = true
		else
			lobbySlots[existing] = nil
		end
	end
	local slot = player and lobbySlots[player]
	if not slot then
		for index = 1, lobbySlotCount do
			if not used[index] then
				slot = index
				break
			end
		end
		slot = slot or 1
		if player then
			lobbySlots[player] = slot
		end
	end
	local column = (slot - 1) % 6
	local row = math.floor((slot - 1) / 6)
	local location = lobbyCenter + Vector3.new((column - 2.5) * 8, 3.15, 2 + row * 8)
	return CFrame.lookAt(location, lobbyCenter + Vector3.new(0, location.Y, -38))
end

return MapService
