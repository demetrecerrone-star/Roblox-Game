local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage:WaitForChild("HostileOrders"):WaitForChild("Config"))

local Range = {}
local booths = {}
local usedSlots = {}
local motionConnection
local nextMotionUpdate = 0

local distancePositions = { Close = 8, Mid = -11, Far = -28 }
local healthByMode = { Standard = Config.StandardHealth, Hardcore = Config.HardcoreHealth }
local targetOffsets = { -9, 0, 9 }
local motionAmplitude = 3.1
local motionFrequency = 1.9
local motionInterval = 1 / 20
local resetDelay = 1
local floorColor = Color3.fromRGB(35, 43, 49)
local wallColor = Color3.fromRGB(70, 83, 87)
local rubberColor = Color3.fromRGB(26, 33, 38)
local targetColor = Color3.fromRGB(233, 160, 69)
local hitColor = Color3.fromRGB(243, 194, 107)
local stripColor = Color3.fromRGB(137, 190, 181)

local attributeNames = {
	"RangeDistance", "RangeMovement", "RangeTargetHealth", "RangeShots", "RangeHits", "RangeKnockdowns",
	"RangeLastDamage", "RangeLastTimeToKill",
}

local function part(parent, name, size, position, color, collides, query)
	local object = Instance.new("Part")
	object.Name = name
	object.Anchored = true
	object.CanCollide = collides
	object.CanTouch = false
	object.CanQuery = collides or query == true
	object.CastShadow = collides
	object.Size = size
	object.CFrame = CFrame.new(position)
	object.Color = color
	object.Material = Enum.Material.SmoothPlastic
	object.TopSurface = Enum.SurfaceType.Smooth
	object.BottomSurface = Enum.SurfaceType.Smooth
	object.Parent = parent
	return object
end

local function overheadLight(model, position)
	local lamp = part(model, "Overhead Bay Light", Vector3.new(10, 0.28, 1.25), position, Color3.fromRGB(226, 242, 232), false)
	lamp.Material = Enum.Material.Neon
	local spill = Instance.new("PointLight")
	spill.Color = lamp.Color
	spill.Range = 22
	spill.Brightness = 1
	spill.Shadows = false
	spill.Parent = lamp
end

local function sign(model, text, position, width, face)
	local board = part(model, text, Vector3.new(width, 1.65, 0.18), position, rubberColor, false)
	local surface = Instance.new("SurfaceGui")
	surface.Face = face or Enum.NormalId.Front
	surface.LightInfluence = 0.2
	surface.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	surface.PixelsPerStud = 24
	surface.Parent = board
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Text = text
	label.TextColor3 = Color3.fromRGB(226, 242, 232)
	label.Font = Enum.Font.GothamBold
	label.TextScaled = true
	label.Parent = surface
end

local function updateSettings(player, booth)
	player:SetAttribute("RangeDistance", booth.distance)
	player:SetAttribute("RangeMovement", booth.movement)
	player:SetAttribute("RangeTargetHealth", healthByMode[booth.healthMode])
end

local function resetStats(player, booth)
	booth.shots = 0
	booth.hits = 0
	booth.knockdowns = 0
	player:SetAttribute("RangeShots", 0)
	player:SetAttribute("RangeHits", 0)
	player:SetAttribute("RangeKnockdowns", 0)
	player:SetAttribute("RangeLastDamage", 0)
	player:SetAttribute("RangeLastTimeToKill", 0)
end

local function positionTarget(booth, track, now)
	local offset = 0
	if booth.movement == "Moving" then
		local elapsed = math.max(0, now - booth.motionStartedAt)
		offset = motionAmplitude * math.sin(elapsed * motionFrequency + (track.index - 1) * 1.2)
	end
	track.model:PivotTo(CFrame.new(track.anchor + Vector3.new(offset, 0, 0)))
end

local function synchronizeMotion()
	local anyMoving = false
	for _, booth in booths do
		if booth.movement == "Moving" then
			anyMoving = true
			break
		end
	end
	if anyMoving and not motionConnection then
		nextMotionUpdate = 0
		motionConnection = RunService.Heartbeat:Connect(function()
			local now = Workspace:GetServerTimeNow()
			if now < nextMotionUpdate then
				return
			end
			nextMotionUpdate = now + motionInterval
			for _, booth in booths do
				if booth.movement == "Moving" then
					for _, track in booth.targets do
						positionTarget(booth, track, now)
					end
				end
			end
		end)
	elseif not anyMoving and motionConnection then
		motionConnection:Disconnect()
		motionConnection = nil
	end
end

local function buildTarget(booth, index)
	local point = booth.origin + Vector3.new(targetOffsets[index], 4, distancePositions[booth.distance])
	local target = Instance.new("Model")
	target.Name = "Practice Target " .. index
	local root = part(target, "HumanoidRootPart", Vector3.new(1, 1, 1), point, targetColor, false)
	root.Transparency = 1
	target.PrimaryPart = root
	local torso = part(target, "Torso", Vector3.new(3, 3, 0.7), point, targetColor, false, true)
	local head = part(target, "Head", Vector3.new(1.4, 1.4, 0.8), point + Vector3.new(0, 2.15, 0), targetColor, false, true)
	head.Shape = Enum.PartType.Ball
	part(target, "Target Rim", Vector3.new(3.18, 3.18, 0.18), point - Vector3.new(0, 0, 0.27), rubberColor, false)
	part(target, "Scoring Plate", Vector3.new(1.35, 1.15, 0.05), point + Vector3.new(0, 0.28, 0.37), rubberColor, false)
	part(target, "Scoring Point", Vector3.new(0.38, 0.38, 0.05), point + Vector3.new(0, 0.28, 0.404), targetColor, false)
	part(target, "Rail Carriage", Vector3.new(0.36, 2.4, 0.35), point - Vector3.new(0, 2.37, 0.07), wallColor, false)
	local humanoid = Instance.new("Humanoid")
	humanoid.RequiresNeck = false
	humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	humanoid.BreakJointsOnDeath = false
	humanoid.MaxHealth = healthByMode[booth.healthMode]
	humanoid.Health = humanoid.MaxHealth
	humanoid.Parent = target
	local track = { model = target, anchor = point, index = index, humanoid = humanoid, torso = torso }
	booth.targets[target] = track
	positionTarget(booth, track, Workspace:GetServerTimeNow())
	target.Parent = booth.model
end

local function rebuildTargets(booth)
	booth.generation += 1
	booth.motionStartedAt = Workspace:GetServerTimeNow()
	for target in booth.targets do
		target:Destroy()
	end
	table.clear(booth.targets)
	local depth = distancePositions[booth.distance]
	booth.rail.CFrame = CFrame.new(booth.origin + Vector3.new(0, 0.09, depth))
	for index in targetOffsets do
		buildTarget(booth, index)
	end
end

local function buildMovementCourse(model, origin)
	part(model, "Course Floor", Vector3.new(36, 2, 66), origin + Vector3.new(0, -1, 73), floorColor, true)
	part(model, "Course Roof", Vector3.new(36, 1, 66), origin + Vector3.new(0, 15, 73), floorColor, true)
	part(model, "Course Back Wall", Vector3.new(36, 15, 1), origin + Vector3.new(0, 7, 106), wallColor, true)
	for _, side in { -1, 1 } do
		part(model, "Course Side Wall", Vector3.new(1, 15, 66), origin + Vector3.new(side * 18, 7, 73), wallColor, true)
		part(model, "Course Door Jamb", Vector3.new(12, 15, 1), origin + Vector3.new(side * 12, 7, 40), wallColor, true)
		part(model, "Course Door Trim", Vector3.new(0.24, 7.4, 0.2), origin + Vector3.new(side * 6.13, 3.7, 39.42), stripColor, false)
	end
	part(model, "Course Door Header", Vector3.new(12, 7, 1), origin + Vector3.new(0, 11, 40), wallColor, true)
	sign(model, "MOVEMENT COURSE", origin + Vector3.new(0, 8.7, 39.35), 11)
	sign(model, "FIRING LINE", origin + Vector3.new(0, 8.7, 40.65), 11, Enum.NormalId.Back)

	local hurdle = part(model, "Vault Barrier", Vector3.new(9, 2.7, 4.5), origin + Vector3.new(-8, 1.35, 55), wallColor, true)
	local ledge = part(model, "Mantle Platform", Vector3.new(9, 4.6, 7), origin + Vector3.new(-8, 2.3, 73), wallColor, true)
	for _, obstacle in { hurdle, ledge } do
		obstacle:SetAttribute("Vaultable", true)
		local front = obstacle.CFrame.Position - Vector3.new(0, 0, obstacle.Size.Z * 0.5 + 0.12)
		part(model, "Traversal Stripe", Vector3.new(8.5, 0.25, 0.07), front + Vector3.new(0, 0.8, 0), stripColor, false)
	end
	sign(model, "VAULT", origin + Vector3.new(-8, 1.38, 52.56), 7)
	sign(model, "MANTLE", origin + Vector3.new(-8, 2.32, 69.3), 7)

	local runWall = part(model, "Wall Run Panel", Vector3.new(1.6, 9, 34), origin + Vector3.new(7, 4.5, 73), wallColor, true)
	-- Both the input ray and the server movement validator have to recognize this surface.
	runWall:SetAttribute("WallRunnable", true)
	runWall:SetAttribute("HostileOrdersWallRun", true)
	sign(model, "WALL RUN", origin + Vector3.new(7, 6.6, 55.85), 5)
	sign(model, "SPRINT AND JUMP TWICE", origin + Vector3.new(7, 4.8, 55.85), 10)
	for _, lane in { { 3.2, 70, 32 }, { 13.5, 73, 43 } } do
		part(model, "Practice Line", Vector3.new(0.23, 0.05, lane[3]), origin + Vector3.new(lane[1], 0.04, lane[2]), stripColor, false)
	end
	part(model, "Slide Start", Vector3.new(4.8, 0.05, 0.42), origin + Vector3.new(13.5, 0.043, 54), stripColor, false)
	part(model, "Slide Finish", Vector3.new(4.8, 0.05, 0.42), origin + Vector3.new(13.5, 0.043, 94), stripColor, false)
	sign(model, "SPRINT AND SLIDE", origin + Vector3.new(12.9, 5.2, 105.38), 8)
	overheadLight(model, origin + Vector3.new(0, 14.26, 58))
	overheadLight(model, origin + Vector3.new(0, 14.26, 89))
end

local function buildLane(model, origin)
	part(model, "Floor", Vector3.new(36, 2, 80), origin - Vector3.new(0, 1, 0), floorColor, true)
	part(model, "LeftWall", Vector3.new(1, 15, 80), origin + Vector3.new(-18, 7, 0), wallColor, true)
	part(model, "RightWall", Vector3.new(1, 15, 80), origin + Vector3.new(18, 7, 0), wallColor, true)
	part(model, "TargetWall", Vector3.new(36, 15, 1), origin + Vector3.new(0, 7, -40), wallColor, true)
	part(model, "Roof", Vector3.new(36, 1, 80), origin + Vector3.new(0, 15, 0), floorColor, true)

	part(model, "Backstop Facing", Vector3.new(35, 12.5, 0.15), origin + Vector3.new(0, 6.5, -39.39), rubberColor, false)
	part(model, "Firing Line", Vector3.new(32, 0.05, 0.48), origin + Vector3.new(0, 0.04, 24), stripColor, false)
	for _, side in { -1, 1 } do
		part(model, "Lane Stripe", Vector3.new(0.25, 0.05, 62), origin + Vector3.new(side * 14, 0.041, -7), wallColor, false)
		part(model, "Acoustic Wall Strip", Vector3.new(0.14, 2.8, 71), origin + Vector3.new(side * 17.4, 3, 0), rubberColor, false)
	end
	for _, depth in { 13, -13, -32 } do
		overheadLight(model, origin + Vector3.new(0, 14.26, depth))
	end
	buildMovementCourse(model, origin)
	return part(model, "Target Rail", Vector3.new(29, 0.17, 0.7), origin, rubberColor, false)
end

function Range.assign(player)
	if booths[player] then
		return
	end
	local index = 1
	while usedSlots[index] do
		index += 1
	end
	usedSlots[index] = true
	local origin = Vector3.new(index * 150, 0, 1100)
	local model = Instance.new("Model")
	model.Name = "PracticeBooth"
	model.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	local booth = {
		index = index,
		origin = origin,
		model = model,
		spawn = CFrame.lookAt(origin + Vector3.new(0, 4, 27), origin + Vector3.new(0, 4, 0)),
		distance = "Mid",
		movement = "Stationary",
		healthMode = "Standard",
		generation = 0,
		targets = {},
		rail = buildLane(model, origin),
	}
	booths[player] = booth
	resetStats(player, booth)
	updateSettings(player, booth)
	rebuildTargets(booth)
	model.Parent = Workspace
end

function Range.remove(player)
	local booth = booths[player]
	if booth then
		booths[player] = nil
		usedSlots[booth.index] = nil
		for _, name in attributeNames do
			player:SetAttribute(name, nil)
		end
		booth.model:Destroy()
		synchronizeMotion()
	end
end

function Range.getSpawn(player)
	local booth = booths[player]
	return booth and booth.spawn
end

function Range.isAssigned(player)
	return booths[player] ~= nil
end

function Range.setLoadout(player, loadout)
	local booth = booths[player]
	if not booth then
		return false
	end
	booth.loadout = loadout
	return true
end

function Range.getLoadout(player)
	local booth = booths[player]
	return booth and booth.loadout
end

function Range.canDamage(player, model)
	local booth = booths[player]
	local track = booth and booth.targets[model]
	return track ~= nil and track.humanoid.Health > 0
end

function Range.configure(player, option, value)
	local booth = booths[player]
	if not booth then
		return false
	end
	if option == "ResetStats" then
		resetStats(player, booth)
	elseif type(value) ~= "string" then
		return false
	elseif option == "Distance" and distancePositions[value] then
		if booth.distance == value then return true end
		booth.distance = value
	elseif option == "Movement" and (value == "Stationary" or value == "Moving") then
		if booth.movement == value then return true end
		booth.movement = value
	elseif option == "Health" and healthByMode[value] then
		if booth.healthMode == value then return true end
		booth.healthMode = value
	else
		return false
	end
	updateSettings(player, booth)
	rebuildTargets(booth)
	synchronizeMotion()
	return true
end

function Range.recordShot(player, landed)
	local booth = booths[player]
	if not booth or type(landed) ~= "boolean" then
		return false
	end
	booth.shots += 1
	player:SetAttribute("RangeShots", booth.shots)
	if landed then
		booth.hits += 1
		player:SetAttribute("RangeHits", booth.hits)
	end
	return true
end

function Range.damageTarget(player, model, amount)
	local booth = booths[player]
	local track = booth and booth.targets[model]
	if not track or type(amount) ~= "number" or amount ~= amount or amount <= 0 or amount >= math.huge then
		return false, false
	end
	local before = track.humanoid.Health
	if before <= 0 then
		return false, false
	end
	track.humanoid.Health = math.max(0, before - amount)
	local after = track.humanoid.Health
	if after >= before then
		return false, false
	end
	local now = Workspace:GetServerTimeNow()
	track.firstHitAt = track.firstHitAt or now
	track.torso.Color = hitColor
	player:SetAttribute("RangeLastDamage", before - after)
	if after > 0 then
		return true, false
	end
	booth.knockdowns += 1
	player:SetAttribute("RangeKnockdowns", booth.knockdowns)
	player:SetAttribute("RangeLastTimeToKill", math.max(0, now - track.firstHitAt))
	booth.targets[model] = nil
	model:Destroy()
	local generation = booth.generation
	task.delay(resetDelay, function()
		if booths[player] == booth and booth.generation == generation then
			buildTarget(booth, track.index)
		end
	end)
	return true, true
end

return table.freeze(Range)
