local PathfindingService = game:GetService("PathfindingService")
local Workspace = game:GetService("Workspace")
local RobloxModelAssets = require(script.Parent.RobloxModelAssets)

local Infected = {}

local rgb = Color3.fromRGB
local fabric = Enum.Material.Fabric
local skinMaterial = Enum.Material.Plastic
local palettes = {
	drifter = { skin = rgb(153, 154, 128), coat = rgb(72, 87, 78), trousers = rgb(61, 65, 62) },
	runner = { skin = rgb(165, 145, 120), coat = rgb(234, 106, 41), trousers = rgb(38, 57, 73) },
	crawler = { skin = rgb(131, 147, 141), coat = rgb(72, 87, 93), trousers = rgb(65, 74, 78) },
	bulwark = { skin = rgb(149, 147, 126), coat = rgb(64, 71, 79), trousers = rgb(66, 71, 77), plate = rgb(86, 96, 104) },
	shrieker = { skin = rgb(175, 174, 140), coat = rgb(119, 132, 113), trousers = rgb(74, 89, 78) },
	hazard = { skin = rgb(153, 152, 131), coat = rgb(156, 116, 57), trousers = rgb(127, 94, 58) },
	stalker = { skin = rgb(145, 137, 135), coat = rgb(68, 61, 72), trousers = rgb(55, 53, 63) },
	containment_brute = { skin = rgb(154, 143, 124), coat = rgb(74, 75, 67), trousers = rgb(65, 63, 56), plate = rgb(93, 91, 78) },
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

local function bodyPart(model, anchor, name, size, offset, color, material, shape)
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	local rest = CFrame.new(offset)
	part.CFrame = anchor * rest
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.Color = color
	part.Material = material
	part.Shape = shape or Enum.PartType.Block
	part:SetAttribute("InfectedRest", rest)
	part.Parent = model
	return part
end

local function soften(part, scale)
	-- Shape only the rendered surface. The original BasePart remains the hit region.
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Sphere
	mesh.Scale = scale
	mesh.Parent = part
end

local presentationJoints = {
	Head = "Head", UpperTorso = "Torso", LowerTorso = "Torso",
	LeftUpperArm = "Left Arm", LeftLowerArm = "Left Arm", LeftHand = "Left Arm",
	RightUpperArm = "Right Arm", RightLowerArm = "Right Arm", RightHand = "Right Arm",
	LeftUpperLeg = "Left Leg", LeftLowerLeg = "Left Leg", LeftFoot = "Left Leg",
	RightUpperLeg = "Right Leg", RightLowerLeg = "Right Leg", RightFoot = "Right Leg",
}

local function attachAvatar(model, enemyType, floorY)
	local zombie = RobloxModelAssets.clone("Zombie")
	if not zombie then
		return
	end
	local runner = enemyType == "runner"
	local outfit = if runner then "CivilianWoman" elseif enemyType == "bulwark" then "Soldier"
		elseif enemyType == "containment_brute" then "SoldierAlt" else nil
	local variant = outfit and RobloxModelAssets.clone(outfit)
	local body = variant or zombie
	local head = body:FindFirstChild("Head")
	local foot = body:FindFirstChild("LeftFoot")
	local headAnchor = model:FindFirstChild("Head")
	local zombieHead = zombie:FindFirstChild("Head")
	if not (head and foot and zombieHead) then
		if variant then
			variant:Destroy()
		end
		zombie:Destroy()
		return
	end
	if variant then
		zombieHead = zombieHead:Clone()
		local anchor = head.CFrame
		zombieHead.Size = if runner then head.Size * 0.94 else head.Size
		zombieHead.CFrame = anchor
		zombieHead.Parent = variant
		head:Destroy()
		head = zombieHead
		local civilianAccessories = variant:FindFirstChild("RobloxAvatarAccessories")
		if civilianAccessories then
			civilianAccessories:Destroy()
		end
		zombie:Destroy()
	end
	local headOrigin = head.CFrame.Position
	local ground = foot.CFrame.Position.Y - foot.Size.Y * 0.5
	local height = headOrigin.Y - ground
	if height <= 0 then
		body:Destroy()
		return
	end
	local fit = (headAnchor.CFrame.Position.Y - floorY) / height
	local proportions = Vector3.new(fit * (if runner then 1.02 else 1.28), fit, fit)
	local visualCount = 0
	for _, part in ipairs(body:GetDescendants()) do
		if part:IsA("BasePart") then
			local transparency = part.Transparency
			part.Transparency = 1
			local jointName = presentationJoints[part:GetAttribute("RobloxBodyPart") or part.Name]
			local joint = jointName and model:FindFirstChild(jointName)
			if joint then
				local offset = (part.CFrame.Position - headOrigin) * proportions
				part.Size *= proportions
				part.CFrame = CFrame.new(headAnchor.CFrame.Position + offset) * part.CFrame.Rotation
				if runner and part ~= head then
					local palette = palettes.runner
					if part.Name:match("UpperArm") or part.Name == "UpperTorso" then
						part.Color = palette.coat
					elseif part.Name:match("LowerArm") then
						part.Color = palette.coat:Lerp(palette.trousers, 0.28)
					elseif part.Name:match("Hand") then
						part.Color = palette.skin
					else
						part.Color = palette.trousers
					end
				else
					part.Color = part.Color:Lerp(joint.Color, 0.34)
				end
				part.CastShadow = false
				part:SetAttribute("InfectedVisualJoint", jointName)
				part:SetAttribute("InfectedVisualRest", joint.CFrame:ToObjectSpace(part.CFrame))
				part:SetAttribute("InfectedVisualTransparency", transparency)
				visualCount += 1
			end
		end
	end
	for _, proxy in ipairs(model:GetChildren()) do
		if proxy:IsA("BasePart") then
			proxy.CastShadow = false
		end
	end
	body:SetAttribute("InfectedVisualCount", visualCount)
	body.Name = "RobloxAvatar"
	body.Parent = model
end

function Infected.spawn(parent, position, enemy, stats)
	local model = Instance.new("Model")
	model.Name = enemy.name
	model.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	local size = if enemy.id == "containment_brute" then 1.56 elseif enemy.id == "crawler" then 0.65 else 1
	local height = 3.2 * size
	position = Vector3.new(position.X, height, position.Z)
	local anchor = CFrame.new(position)
	local look = palettes[enemy.id]
	local sleeve = look.coat:Lerp(look.trousers, 0.22)
	local runner = enemy.id == "runner"
	local pivot = bodyPart(model, anchor, "PoseAnchor", Vector3.one * 0.24, Vector3.zero, look.coat, fabric)
	pivot.Transparency = 1
	pivot.CanQuery = false
	pivot.CastShadow = false
	model.PrimaryPart = pivot
	local torso = bodyPart(model, anchor, "Torso", Vector3.new(2.05, 2.15, 1.1) * size, Vector3.zero, look.coat, fabric)
	soften(torso, if runner then Vector3.new(0.90, 1.16, 0.94) else Vector3.new(1.13, 1.16, 1.16))
	bodyPart(model, anchor, "Head", Vector3.new(1.25, 1.4, 1.25) * size, Vector3.new(0, 1.64, -0.06) * size,
		look.skin, skinMaterial, Enum.PartType.Ball)
	for _, side in ipairs({ "Left", "Right" }) do
		local direction = if side == "Left" then -1 else 1
		local arm = bodyPart(model, anchor, side .. " Arm", Vector3.new(0.56, 2, 0.69) * size,
			Vector3.new(direction * 1.25, 0, -0.12) * size, sleeve, fabric)
		local leg = bodyPart(model, anchor, side .. " Leg", Vector3.new(0.78, 1.95, 0.9) * size,
			Vector3.new(direction * 0.53, -1.96, 0) * size, look.trousers, fabric)
		soften(arm, Vector3.new(1.12, 1.24, 1.05))
		soften(leg, Vector3.new(1.11, 1.35, 1.01))
	end
	if look.plate then
		local plate = bodyPart(model, anchor, "Shell", Vector3.new(2.3, 1.5, 0.4) * size, Vector3.new(0, 0.05, -0.61) * size,
			look.plate, skinMaterial)
		soften(plate, Vector3.new(1.06, 1.13, 1.19))
	end
	attachAvatar(model, enemy.id, position.Y - height)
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

local function travelClear(from, to, params)
	local drop = Vector3.yAxis * (from.Y - 1.25)
	return lineClear(from - drop, to - drop, params)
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
		if enemy.telegraphUntil then
			enemy.telegraphUntil = nil
			enemy.highlight.Enabled = false
		end
		enemy.lastMoveAt = now
		pose(enemy, "Stagger", now, enemy.pausedUntil - now)
		return nil
	end
	local pivot = enemy.model:GetPivot()
	local from = pivot.Position
	local to = Vector3.new(target.X, from.Y, target.Z)
	local displacement = to - from
	local distance = displacement.Magnitude
	local reach = if enemy.type == "containment_brute" then 7 else 4.6
	local inMeleeReach = (target - from).Magnitude <= reach and lineClear(from, target, params)
	if inMeleeReach and distance >= 0.05 and pivot.LookVector:Dot(displacement.Unit) < 0.999 then
		enemy.model:PivotTo(CFrame.lookAt(from, to))
	end

	if enemy.telegraphUntil then
		if now >= enemy.telegraphUntil then
			enemy.telegraphUntil = nil
			enemy.highlight.Enabled = false
			pose(enemy, "Strike", now, 0.42)
			if inMeleeReach then
				return enemy.stats.damage
			end
		else
			pose(enemy, "Windup", now, enemy.telegraphUntil - now)
		end
		return nil
	end

	if inMeleeReach then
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

	local directRoute = travelClear(from, to, params)
	if directRoute then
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
		if not travelClear(from, to, params) then
			approachPose(enemy, "Idle", now)
			return nil
		end
	end

	local movement = to - from
	if movement.Magnitude >= 0.05 then
		local direction = movement.Unit
		local speed = enemy.stats.speed + (if (enemy.rousedUntil or 0) > now then 2 else 0)
		local nextPosition = from + direction * math.min(movement.Magnitude, speed * delta)
		enemy.model:PivotTo(CFrame.lookAt(nextPosition, nextPosition + direction))
		enemy.lastMoveAt = now
		local closing = directRoute and distance <= reach + 2.2 and now >= enemy.nextAttack - 0.35
		approachPose(enemy, if closing then "Approach" else "Chase", now, speed)
	else
		approachPose(enemy, "Idle", now)
	end
	return nil
end

return Infected
