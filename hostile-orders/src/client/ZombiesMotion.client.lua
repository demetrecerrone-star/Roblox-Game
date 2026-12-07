local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")
local InfectedAppearance = require(script.Parent.InfectedAppearance)
local InfectedVisualAssets = require(script.Parent.InfectedVisualAssets)

local animationStep = 1 / 24
local distanceLimitSquared = 126 * 126
local dressDistanceSquared, undressDistanceSquared = 72 * 72, 88 * 88
local costumeBuildsPerUpdate = 4
local identity = CFrame.identity
local rigs = {}
local moveParts, moveFrames = {}, {}

local function motion(frequency, legSwing, armSwing, reach, lean, sway, attack)
	return { frequency = frequency, legSwing = legSwing, armSwing = armSwing, reach = reach, lean = lean, sway = sway, attack = attack }
end

local motions = {
	drifter = motion(1.00, 0.31, 0.20, 0.31, -0.11, 0.065, 0.44),
	runner = motion(1.78, 0.51, 0.39, 0.04, -0.07, 0.033, 0.49),
	crawler = motion(1.18, 0.34, 0.36, 0.46, -0.26, 0.09, 0.50),
	bulwark = motion(0.73, 0.20, 0.12, 0.28, -0.02, 0.022, 0.40),
	shrieker = motion(1.30, 0.27, 0.23, 0.19, -0.01, 0.079, 0.44),
	hazard = motion(0.92, 0.25, 0.16, 0.25, -0.046, 0.10, 0.37),
	stalker = motion(1.43, 0.34, 0.24, 0.12, -0.123, 0.04, 0.51),
	containment_brute = motion(0.63, 0.26, 0.16, 0.18, 0.012, 0.032, 0.58),
}

local posedParts = {
	Torso = true, Head = true, Shell = true,
	["Left Arm"] = true, ["Right Arm"] = true,
	["Left Leg"] = true, ["Right Leg"] = true,
}

local function clearAppearance(rig)
	if rig.appearance then
		rig.appearance.folder:Destroy()
		rig.appearance = nil
	end
end

local function refreshAvatar(rig)
	local ready = rig.visualRequest ~= nil and rig.visualRequest.ready
	if ready == rig.usingAvatar then
		return
	end
	clearAppearance(rig)
	rig.usingAvatar = ready
	for _, visual in ipairs(rig.visualParts) do
		visual.Transparency = if ready then visual:GetAttribute("InfectedVisualTransparency") else 1
	end
	for _, joint in pairs(rig.joints) do
		joint.part.LocalTransparencyModifier = if ready then 1 else 0
	end
end

local function ownerOfVisual(item)
	local ancestor = item.Parent
	while ancestor do
		if ancestor.Name == "RobloxAvatar" then
			return rigs[ancestor.Parent]
		end
		if rigs[ancestor] then
			return nil
		end
		ancestor = ancestor.Parent
	end
	return nil
end

local function watch(item)
	local parentRig = rigs[item.Parent] or ownerOfVisual(item)
	if parentRig and (item:IsA("BasePart") or item.Name == "RobloxAvatar") then
		parentRig.dirty = true
	elseif item:IsA("Model") then
		local enemyType = item:GetAttribute("InfectedType")
		if motions[enemyType] and not rigs[item] then
			rigs[item] = { kind = enemyType, shape = motions[enemyType], joints = {}, dirty = true, health = item:GetAttribute("Health") }
		end
	end
end

Workspace.DescendantAdded:Connect(watch)
Workspace.DescendantRemoving:Connect(function(item)
	local removed = rigs[item]
	if removed then
		rigs[item] = nil
		task.defer(clearAppearance, removed)
	else
		local parentRig = rigs[item.Parent] or ownerOfVisual(item)
		if parentRig and (item:IsA("BasePart") or item.Name == "RobloxAvatar") then
			parentRig.dirty = true
		end
	end
end)
for _, descendant in Workspace:GetDescendants() do
	watch(descendant)
end

local function findJoints(model, rig)
	local updated = {}
	for _, child in model:GetChildren() do
		if posedParts[child.Name] and child:IsA("BasePart") then
			local rest = child:GetAttribute("InfectedRest")
			if typeof(rest) == "CFrame" then
				local former = rig.joints[child.Name]
				updated[child.Name] = if former and former.part == child then former else {
					part = child,
					rest = rest,
					pivotY = child.Size.Y * 0.40,
					offset = identity,
				}
			end
		end
	end
	rig.joints = updated
	local avatar = model:FindFirstChild("RobloxAvatar")
	local visuals, visualParts = {}, {}
	if avatar then
		for _, part in ipairs(avatar:GetDescendants()) do
			local jointName = part:GetAttribute("InfectedVisualJoint")
			local rest = part:GetAttribute("InfectedVisualRest")
			if part:IsA("BasePart") and updated[jointName] and typeof(rest) == "CFrame"
				and type(part:GetAttribute("InfectedVisualTransparency")) == "number" then
				local pieces = visuals[jointName] or {}
				table.insert(pieces, { part = part, rest = rest })
				visuals[jointName] = pieces
				table.insert(visualParts, part)
			end
		end
	end
	rig.visuals, rig.visualParts = visuals, visualParts
	local enoughParts = avatar and #visualParts >= 15 and #visualParts == avatar:GetAttribute("InfectedVisualCount")
	rig.visualRequest = if enoughParts then InfectedVisualAssets.prepare(visualParts) else nil
	rig.usingAvatar = nil
	rig.dirty = false
end

local function swing(pivotY, pitch, roll)
	return CFrame.new(0, pivotY, 0) * CFrame.Angles(pitch, 0, roll) * CFrame.new(0, -pivotY, 0)
end

local function limbGoal(name, joint, shape, gait, reach, brace, strike, flinch, lean, roll, bob, crawler)
	if name == "Torso" or name == "Shell" then
		local bend = lean + 0.065 * brace - 0.072 * strike + 0.055 * flinch
		return CFrame.new(0, bob, 0) * CFrame.Angles(bend, 0, roll)
	elseif name == "Head" then
		return CFrame.new(0, bob * 0.55, 0)
			* CFrame.Angles(0.035 - 0.045 * brace + 0.08 * strike + 0.09 * flinch, 0, shape.sway * 1.55 - roll)
	end
	local side = string.sub(name, 1, 4) == "Left" and -1 or 1
	if string.sub(name, -3) == "Arm" then
		local pitch = reach + side * (gait * shape.armSwing + shape.sway * 1.3) + shape.attack * strike - 0.22 * brace
		local armsApart = side * (0.034 + 0.19 * brace + 0.12 * flinch + (crawler and 0.14 or 0))
		return swing(joint.pivotY, math.clamp(pitch, -0.51, 0.72), armsApart)
	end
	local legTuck = crawler and 0.12 or 0
	return swing(joint.pivotY, gait * shape.legSwing * -side - legTuck + 0.09 * strike, side * legTuck * 0.52)
end

local function queuePieces(pieces, frame)
	if pieces then
		for _, piece in ipairs(pieces) do
			table.insert(moveParts, piece.part)
			table.insert(moveFrames, frame * piece.rest)
		end
	end
end

local function move(rig, anchor, name, started, finished, speed, now, delta)
	local shape = rig.shape
	local age = math.max(0, now - started)
	local gait = 0
	local brace, strike = 0, 0
	local reach = shape.reach
	local lean, roll, bob = shape.lean, 0, 0
	local flinch = math.clamp(1 - (now - (rig.hurtAt or -math.huge)) / 0.22, 0, 1)
	if name == "Chase" or name == "Approach" then
		local cycle = (age * shape.frequency * math.clamp(speed / 8, 0.72, 1.36)) * (2 * math.pi) + rig.phase
		gait = math.sin(cycle)
		roll = gait * shape.sway
		bob = math.abs(math.cos(cycle)) * (rig.kind == "containment_brute" and 0.093 or 0.066)
		if rig.kind == "runner" then
			lean -= 0.23
			bob -= 0.06
		end
		if name == "Approach" then
			reach += 0.22
			gait *= 0.67
		end
	elseif name == "Windup" and finished > started then
		local fraction = math.clamp(age / (finished - started), 0, 1)
		brace = 0.24 + 0.76 * fraction
		reach += 0.25 * brace
	elseif name == "Strike" and finished > started then
		local fraction = math.clamp(age / (finished - started), 0, 1)
		strike = (1 - fraction) ^ 1.4
	elseif name == "Stagger" then
		flinch = math.max(flinch, 0.64)
		reach *= 0.58
	else
		bob = math.sin(age * 3 + rig.phase) * 0.022
	end

	local alpha = 1 - math.exp(-delta * (name == "Strike" and 24 or 16))
	local details = rig.appearance and rig.appearance.byJoint
	for partName, joint in pairs(rig.joints) do
		if joint.part.Parent then
			local goal = limbGoal(partName, joint, shape, gait, reach, brace, strike, flinch, lean, roll, bob, rig.kind == "crawler")
			joint.offset = joint.offset:Lerp(goal, alpha)
			local torsoBound = partName == "Torso" or partName == "Shell"
			local frame = anchor * (if torsoBound then joint.offset * joint.rest else joint.rest * joint.offset)
			table.insert(moveParts, joint.part)
			table.insert(moveFrames, frame)
			if rig.usingAvatar then
				queuePieces(rig.visuals[partName], frame)
			end
			queuePieces(details and details[partName], frame)
		end
	end
end

local accumulated = 0
RunService.Heartbeat:Connect(function(delta)
	accumulated += delta
	if accumulated < animationStep then
		return
	end
	local elapsed = math.min(accumulated, 0.11)
	accumulated = 0
	local camera = Workspace.CurrentCamera
	if not camera then
		return
	end
	local now = Workspace:GetServerTimeNow()
	local costumeBudget = costumeBuildsPerUpdate
	table.clear(moveParts)
	table.clear(moveFrames)
	for model, rig in pairs(rigs) do
		local pivot = model.PrimaryPart
		if not pivot or not model.Parent then
			continue
		end
		if rig.dirty then
			findJoints(model, rig)
		end
		refreshAvatar(rig)
		local health = model:GetAttribute("Health")
		if health and rig.health and health < rig.health then
			rig.hurtAt = now
		end
		rig.health = health
		local anchor = pivot.CFrame
		local distance = anchor.Position - camera.CFrame.Position
		local distanceSquared = distance:Dot(distance)
		if distanceSquared > undressDistanceSquared then
			clearAppearance(rig)
		elseif distanceSquared <= dressDistanceSquared and not rig.appearance and costumeBudget > 0 then
			rig.appearance = InfectedAppearance.open(model, rig.joints, rig.kind, rig.usingAvatar)
			if rig.appearance then
				costumeBudget -= 1
			end
		end
		if distanceSquared > distanceLimitSquared then
			if rig.visible then
				for partName, joint in pairs(rig.joints) do
					if joint.part.Parent then
						local frame = anchor * joint.rest
						table.insert(moveParts, joint.part)
						table.insert(moveFrames, frame)
					if rig.usingAvatar then
						queuePieces(rig.visuals[partName], frame)
					end
					end
					joint.offset = identity
				end
				rig.visible = false
			end
			continue
		end
		rig.visible = true
		rig.phase = rig.phase or model:GetAttribute("InfectedStrideOffset") or 0
		move(rig, anchor, model:GetAttribute("InfectedPose"), model:GetAttribute("InfectedPoseStartAt") or now,
			model:GetAttribute("InfectedPoseEndAt") or 0, model:GetAttribute("InfectedPoseSpeed") or 0, now, elapsed)
	end
	if #moveParts > 0 then
		Workspace:BulkMoveTo(moveParts, moveFrames, Enum.BulkMoveMode.FireCFrameChanged)
	end
end)
