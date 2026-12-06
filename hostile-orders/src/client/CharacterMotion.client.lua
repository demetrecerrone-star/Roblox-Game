local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Poses = require(script.Parent:WaitForChild("CharacterPoses"))
local player = Players.LocalPlayer
local hud = player:WaitForChild("PlayerGui"):WaitForChild("HostileOrdersHUD")
local aimOverlay = hud.Parent:WaitForChild("HostileOrdersAimOverlay")
local match = ReplicatedStorage:WaitForChild("HostileOrders"):WaitForChild("MatchState")
local identity = CFrame.identity
local avatarTracks = {}
local renderDistanceSquared = 140 * 140

local function isAnimatable(item)
	return item:IsA("Motor6D") or item:IsA("AnimationConstraint")
end

local function jointInfo(item)
	local socket, child
	if item:IsA("Motor6D") then
		socket, child = item.C0.Rotation, item.Part1
	elseif item:IsA("AnimationConstraint") and item.IsKinematic and item.Attachment0 and item.Attachment1 then
		socket, child = item.Attachment0.CFrame.Rotation, item.Attachment1.Parent
	end
	if not socket then
		return nil
	end
	local key = Poses.JointKey(item.Name, child and child.Name)
	return key, socket
end

local function restoreRig(track)
	for _, joint in pairs(track.joints) do
		local item = joint.item
		if joint.applied and item.Parent and item.Transform == joint.applied then
			item.Transform = joint.base
		end
		joint.applied = nil
	end
end

local function newTrack(character)
	local track = { character = character, dirty = true, joints = {}, strideCycle = 0, activeUntil = 0 }
	track.added = character.DescendantAdded:Connect(function(item)
		if isAnimatable(item) then
			track.dirty = true
		end
	end)
	track.removed = character.DescendantRemoving:Connect(function(item)
		if isAnimatable(item) then
			track.dirty = true
		end
	end)
	return track
end

local function untrack(user)
	local track = avatarTracks[user]
	if track then
		restoreRig(track)
		track.added:Disconnect()
		track.removed:Disconnect()
		avatarTracks[user] = nil
	end
end

local function resolveJoints(track)
	track.dirty = false
	local joints = {}
	for _, item in track.character:GetDescendants() do
		if isAnimatable(item) then
			local key, socket = jointInfo(item)
			if key and (not joints[key] or (item:IsA("AnimationConstraint") and not joints[key].constraint)) then
				local cached = track.joints[key]
				joints[key] = if cached and cached.item == item then cached else {
					item = item,
					constraint = item:IsA("AnimationConstraint"),
					basis = socket,
					inverse = socket:Inverse(),
					blend = identity,
					preserve = 1,
				}
			end
		end
	end
	track.joints = joints
end

Players.PlayerRemoving:Connect(untrack)
RunService.PreAnimation:Connect(function()
	for _, track in pairs(avatarTracks) do
		restoreRig(track)
	end
end)

RunService.PreSimulation:Connect(function(delta)
	local camera = workspace.CurrentCamera
	if not camera then
		return
	end
	local now = workspace:GetServerTimeNow()
	local alpha = 1 - math.exp(-math.min(delta, 0.10) * 15)
	for _, user in Players:GetPlayers() do
		local character = user.Character
		local track = avatarTracks[user]
		if track and track.character ~= character then
			untrack(user)
			track = nil
		end
		if not character or not character.Parent then
			continue
		end
		local humanoid = character:FindFirstChildOfClass("Humanoid")
		local root = character:FindFirstChild("HumanoidRootPart")
		if not humanoid or not root or humanoid.Health <= 0 then
			continue
		end
		local distance = root.Position - camera.CFrame.Position
		if distance:Dot(distance) > renderDistanceSquared then
			continue
		end
		local state = character:GetAttribute("MovementState")
		local side = character:GetAttribute("WallRunSide")
		local pose = Poses.Get(state, side)
		if not pose and (not track or now > track.activeUntil) then
			continue
		end
		if not track then
			track = newTrack(character)
			avatarTracks[user] = track
		end
		if track.dirty then
			resolveJoints(track)
		end
		if pose then
			track.activeUntil = now + 0.30
		end
		local velocity = root.AssemblyLinearVelocity
		local planarSpeed = math.sqrt(velocity.X * velocity.X + velocity.Z * velocity.Z)
		track.strideCycle = (track.strideCycle + math.min(delta, 0.10) * (7 + planarSpeed * 0.32)) % (math.pi * 2)
		local amount = math.clamp(planarSpeed / 8, 0, 1)
		local weight = 1
		if state == "Vault" or state == "Mantle" then
			weight = Poses.TraversalWeight(character:GetAttribute("MovementStartAt") or 0, character:GetAttribute("MovementFinishAt") or 0, now)
		end
		for key, joint in pairs(track.joints) do
			if joint.item.Parent and (not joint.constraint or joint.item.IsKinematic) then
				local target, keepAnimation = Poses.Sample(pose, key, track.strideCycle, amount, weight)
				joint.blend = joint.blend:Lerp(target, alpha)
				joint.preserve += (keepAnimation - joint.preserve) * alpha
				joint.base = joint.item.Transform
				joint.item.Transform = joint.inverse * joint.blend * joint.basis * identity:Lerp(joint.base, joint.preserve)
				joint.applied = joint.item.Transform
			end
		end
	end
end)

local cameraOffsetY
local banking = 0
local lastCamera, lastCameraFrame, unmodifiedFrame, cameraCharacter
local threatDuration = 0.61
local threat = Instance.new("Frame")
threat.Name = "DamageDirection"
threat.Size = UDim2.fromOffset(27, 4)
threat.AnchorPoint = Vector2.new(0.5, 0.5)
threat.BorderSizePixel = 0
threat.BackgroundColor3 = Color3.fromRGB(240, 149, 97)
threat.Visible = false
threat.ZIndex = 8
threat.Parent = aimOverlay
local rounded = Instance.new("UICorner")
rounded.CornerRadius = UDim.new(0, 2)
rounded.Parent = threat
local outline = Instance.new("UIStroke")
outline.Color = Color3.fromRGB(56, 38, 34)
outline.Transparency = 0.36
outline.Thickness = 1
outline.Parent = threat

local function renderThreat(camera, character)
	local mode = match:GetAttribute("Mode")
	local directional = character:GetAttribute("DamageDirection")
	local damageAt = character:GetAttribute("DamageDirectionAt") or 0
	local age = workspace:GetServerTimeNow() - damageAt
	if mode ~= "Standard" or not player:GetAttribute("InMatch") or age < 0 or age > threatDuration or typeof(directional) ~= "Vector3" then
		threat.Visible = false
		return
	end
	local forward = camera.CFrame.LookVector
	local flatForward = Vector3.new(forward.X, 0, forward.Z)
	local relative = camera.CFrame:VectorToObjectSpace(directional)
	if flatForward.Magnitude > 0.01 then
		local heading = flatForward.Unit
		relative = Vector3.new(directional:Dot(heading:Cross(Vector3.yAxis)), 0, -directional:Dot(heading))
	end
	local screenDirection, rotation = Poses.PlanarIndicator(relative)
	if not screenDirection then
		threat.Visible = false
		return
	end
	local viewport = camera.ViewportSize
	local radius = math.clamp(math.min(viewport.X, viewport.Y) * 0.112, 41, 82)
	local fade = math.clamp((age - 0.12) / (threatDuration - 0.12), 0, 1)
	threat.Position = UDim2.new(0.5, screenDirection.X * radius, 0.5, screenDirection.Y * radius)
	threat.Rotation = rotation
	threat.BackgroundTransparency = 0.17 + 0.83 * fade
	outline.Transparency = 0.36 + 0.64 * fade
	threat.Visible = true
end

RunService:BindToRenderStep("HostileOrdersCharacterMotion", Enum.RenderPriority.Camera.Value + 2, function(delta)
	local camera = workspace.CurrentCamera
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local frame = camera and camera.CFrame
	local restoring = lastCamera ~= nil and camera == lastCamera and frame == lastCameraFrame
	if restoring then
		frame = unmodifiedFrame
	end
	if not camera or not frame or not humanoid or humanoid.Health <= 0 or camera.CameraType == Enum.CameraType.Scriptable
		or player.CameraMode ~= Enum.CameraMode.LockFirstPerson
		or hud:GetAttribute("GameplayVisible") ~= true or hud:GetAttribute("MenuVisible") == true
	then
		if restoring and camera and frame then
			camera.CFrame = frame
		end
		threat.Visible = false
		cameraOffsetY = nil
		banking = 0
		lastCameraFrame, unmodifiedFrame, lastCamera, cameraCharacter = nil, nil, nil, nil
		return
	end
	if cameraCharacter ~= character or lastCamera ~= camera then
		cameraOffsetY = humanoid.CameraOffset.Y
		banking = 0
		cameraCharacter = character
	end
	local reduced = hud:GetAttribute("ReducedMotion") == true
	local state = character:GetAttribute("MovementState")
	local aim = character:GetAttribute("Aiming") == true
	local height = humanoid.CameraOffset.Y
	local alpha = 1 - math.exp(-math.min(delta, 0.10) * 18)
	cameraOffsetY = if reduced then height else cameraOffsetY + (height - cameraOffsetY) * alpha
	local targetBank = 0
	if not reduced and not aim and state == "WallRun" then
		targetBank = math.clamp(character:GetAttribute("WallRunSide") or 0, -1, 1) * -0.082
	end
	banking = if reduced then 0 else banking + (targetBank - banking) * alpha
	unmodifiedFrame = frame
	camera.CFrame = (frame + Vector3.yAxis * (cameraOffsetY - height)) * CFrame.Angles(0, 0, banking)
	lastCamera, lastCameraFrame = camera, camera.CFrame
	renderThreat(camera, character)
end)
