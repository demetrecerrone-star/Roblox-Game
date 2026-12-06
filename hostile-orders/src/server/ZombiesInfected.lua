local PathfindingService = game:GetService("PathfindingService")
local Workspace = game:GetService("Workspace")

local Infected = {}

local colors = {
	drifter = Color3.fromRGB(111, 130, 111),
	runner = Color3.fromRGB(159, 133, 103),
	crawler = Color3.fromRGB(103, 116, 123),
	bulwark = Color3.fromRGB(103, 122, 141),
	shrieker = Color3.fromRGB(148, 157, 107),
	hazard = Color3.fromRGB(184, 131, 66),
	stalker = Color3.fromRGB(139, 112, 135),
	containment_brute = Color3.fromRGB(121, 106, 93),
}

local function pose(enemy, name, now, duration, speed)
	speed = speed or 0
	if enemy.pose == name and enemy.poseSpeed == speed then
		return
	end
	enemy.pose = name
	enemy.poseSpeed = speed
	enemy.poseEnds = if duration then now + duration else 0
	local model = enemy.model
	model:SetAttribute("InfectedPoseStartAt", now)
	model:SetAttribute("InfectedPoseEndAt", enemy.poseEnds)
	model:SetAttribute("InfectedPoseSpeed", speed)
	model:SetAttribute("InfectedPose", name)
end

local function approachPose(enemy, name, now, speed)
	if enemy.pose == "Strike" and now < enemy.poseEnds then
		return
	end
	pose(enemy, name, now, nil, speed)
end

local function bodyPart(model, anchor, name, size, offset, color, shape)
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	local rest = CFrame.new(offset)
	part.CFrame = anchor * rest
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.Color = color
	part.Material = Enum.Material.SmoothPlastic
	part.Shape = shape or Enum.PartType.Block
	part:SetAttribute("InfectedRest", rest)
	part.Parent = model
	return part
end

function Infected.spawn(parent, position, enemy, stats)
	local model = Instance.new("Model")
	model.Name = enemy.name
	local size = if enemy.id == "containment_brute" then 1.56 elseif enemy.id == "crawler" then 0.65 else 1
	local height = 3.2 * size
	position = Vector3.new(position.X, height, position.Z)
	local anchor = CFrame.new(position)
	local color = colors[enemy.id]
	local jacket = color:Lerp(Color3.fromRGB(28, 33, 34), 0.49)
	local pivot = bodyPart(model, anchor, "PoseAnchor", Vector3.one * 0.24, Vector3.zero, jacket)
	pivot.Transparency = 1
	pivot.CanQuery = false
	pivot.CastShadow = false
	model.PrimaryPart = pivot
	bodyPart(model, anchor, "Torso", Vector3.new(2.05, 2.15, 1.1) * size, Vector3.zero, jacket)
	bodyPart(model, anchor, "Head", Vector3.new(1.25, 1.4, 1.25) * size, Vector3.new(0, 1.64, -0.06) * size,
		color, Enum.PartType.Ball)
	bodyPart(model, anchor, "Left Arm", Vector3.new(0.56, 2.0, 0.69) * size, Vector3.new(-1.25, 0, -0.12) * size, color)
	bodyPart(model, anchor, "Right Arm", Vector3.new(0.56, 2.0, 0.69) * size, Vector3.new(1.25, 0, -0.12) * size, color)
	bodyPart(model, anchor, "Left Leg", Vector3.new(0.78, 1.95, 0.9) * size,
		Vector3.new(-0.53, -1.96, 0) * size, jacket)
	bodyPart(model, anchor, "Right Leg", Vector3.new(0.78, 1.95, 0.9) * size,
		Vector3.new(0.53, -1.96, 0) * size, jacket)
	if enemy.id == "bulwark" or enemy.id == "containment_brute" then
		bodyPart(model, anchor, "Shell", Vector3.new(2.3, 1.5, 0.4) * size, Vector3.new(0, 0.05, -0.61) * size, color)
	end
	local highlight = Instance.new("Highlight")
	highlight.FillColor = Color3.fromRGB(217, 143, 66)
	highlight.OutlineColor = highlight.FillColor
	highlight.FillTransparency = 0.85
	highlight.DepthMode = Enum.HighlightDepthMode.Occluded
	highlight.Enabled = false
	highlight.Parent = model
	model:SetAttribute("InfectedType", enemy.id)
	model:SetAttribute("Health", stats.health)
	model:SetAttribute("InfectedStrideOffset", (position.X * 0.21 + position.Z * 0.13) % (2 * math.pi))
	local now = Workspace:GetServerTimeNow()
	local actor = {
		model = model, type = enemy.id, health = stats.health, stats = stats, height = height,
		highlight = highlight, lastMoveAt = now, nextAttack = 0, nextPath = 0,
	}
	pose(actor, "Idle", now)
	model.Parent = parent
	return actor
end

local function lineClear(from, to, params)
	local difference = to - from
	return difference.Magnitude < 0.05 or Workspace:Raycast(from, difference, params) == nil
end

local function findPath(enemy, from, target, now)
	if enemy.findingPath or now < enemy.nextPath then
		return
	end
	enemy.findingPath = true
	enemy.nextPath = now + 2.7 + math.random() * 0.8
	task.spawn(function()
		local ok, waypoints = pcall(function()
			local path = PathfindingService:CreatePath({
				AgentRadius = 2,
				AgentHeight = 5,
				AgentCanJump = false,
				WaypointSpacing = 4,
			})
			path:ComputeAsync(Vector3.new(from.X, 2.8, from.Z), Vector3.new(target.X, 2.8, target.Z))
			if path.Status == Enum.PathStatus.Success then
				return path:GetWaypoints()
			end
			return nil
		end)
		if enemy.model.Parent ~= nil then
			enemy.path = if ok then waypoints else nil
			enemy.nextWaypoint = 2
			enemy.findingPath = false
		end
	end)
end

function Infected.tick(enemy, target, params, now, delta)
	if now < (enemy.pausedUntil or 0) then
		enemy.lastMoveAt = now
		pose(enemy, "Stagger", now, enemy.pausedUntil - now)
		return nil
	end
	local from = enemy.model:GetPivot().Position
	local to = Vector3.new(target.X, from.Y, target.Z)
	local distance = (to - from).Magnitude
	local visible = lineClear(from, to, params)
	local reach = if enemy.type == "containment_brute" then 7 else 4.6

	if enemy.telegraphUntil then
		if now >= enemy.telegraphUntil then
			enemy.telegraphUntil = nil
			enemy.highlight.Enabled = false
			pose(enemy, "Strike", now, 0.42)
			if distance <= reach and visible then
				return enemy.stats.damage
			end
		else
			pose(enemy, "Windup", now, enemy.telegraphUntil - now)
		end
		return nil
	end

	if distance <= reach and visible then
		enemy.lastMoveAt = now
		if now >= enemy.nextAttack then
			enemy.nextAttack = now + (if enemy.type == "containment_brute" then 3.2 else 1.55)
			if enemy.type == "containment_brute" then
				enemy.highlight.Enabled = true
				enemy.telegraphUntil = now + 0.8
				pose(enemy, "Windup", now, 0.8)
			else
				pose(enemy, "Strike", now, 0.29)
				return enemy.stats.damage
			end
		elseif enemy.nextAttack - now <= 0.37 then
			pose(enemy, "Windup", now, enemy.nextAttack - now)
		else
			approachPose(enemy, "Idle", now)
		end
		return nil
	end

	if visible then
		enemy.path = nil
	else
		findPath(enemy, from, to, now)
		if not enemy.path then
			approachPose(enemy, "Idle", now)
			return nil
		end
		local waypoint = enemy.path[enemy.nextWaypoint]
		for _ = 1, 2 do
			if waypoint and (Vector3.new(waypoint.Position.X, from.Y, waypoint.Position.Z) - from).Magnitude < 2 then
				enemy.nextWaypoint += 1
				waypoint = enemy.path[enemy.nextWaypoint]
			end
		end
		if not waypoint then
			enemy.path = nil
			approachPose(enemy, "Idle", now)
			return nil
		end
		to = Vector3.new(waypoint.Position.X, from.Y, waypoint.Position.Z)
		if not lineClear(from, to, params) then
			approachPose(enemy, "Idle", now)
			return nil
		end
	end

	local displacement = to - from
	if displacement.Magnitude >= 0.05 then
		local direction = displacement.Unit
		local speed = enemy.stats.speed + (if (enemy.rousedUntil or 0) > now then 2 else 0)
		local nextPosition = from + direction * math.min(displacement.Magnitude, speed * delta)
		enemy.model:PivotTo(CFrame.lookAt(nextPosition, nextPosition + direction))
		enemy.lastMoveAt = now
		local closing = visible and distance <= reach + 2.2 and now >= enemy.nextAttack - 0.35
		approachPose(enemy, if closing then "Approach" else "Chase", now, speed)
	else
		approachPose(enemy, "Idle", now)
	end
	return nil
end

return Infected
