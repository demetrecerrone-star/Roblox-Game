local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local MovementService = {}

local VAULT_REACH = 5
local WALL_REACH = 3.5
local UPDATE_INTERVAL = 1 / 20
local REQUEST_INTERVALS = {
	Aim = 0.05,
	Sprint = 0.08,
	TacticalSprint = 0.08,
	Stance = 0.1,
	Slide = 0.35,
	Vault = 0.5,
	WallRun = 0.12,
}

local function clock()
	return Workspace:GetServerTimeNow()
end

local function rayParams(character)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { character }
	params.RespectCanCollide = true
	return params
end

local function grounded(state)
	return state.humanoid.FloorMaterial ~= Enum.Material.Air
end

local function characterReady(state)
	return state.character.Parent and state.root.Parent and state.humanoid.Health > 0
end

local function destroyDrive(state)
	if state.drive then
		state.drive:Destroy()
		state.drive = nil
		state.driveVelocity = nil
	end
end

local function drive(state, velocity)
	destroyDrive(state)
	local actuator = Instance.new("LinearVelocity")
	actuator.Name = "HostileOrdersTraversal"
	actuator.Attachment0 = state.attachment
	actuator.RelativeTo = Enum.ActuatorRelativeTo.World
	actuator.VelocityConstraintMode = Enum.VelocityConstraintMode.Vector
	actuator.MaxForce = state.root.AssemblyMass * 130
	actuator.VectorVelocity = velocity
	actuator.Parent = state.root
	state.drive = actuator
	state.driveVelocity = velocity
end

local function setState(state, movement, now)
	if state.motion == movement then
		return
	end
	state.motion = movement
	state.character:SetAttribute("MovementStartAt", now)
	state.character:SetAttribute("MovementFinishAt", state.traversalEnds or 0)
	state.character:SetAttribute("WallRunSide", state.wallSide or 0)
	state.character:SetAttribute("MovementState", movement)
end

local function setAim(state, enabled)
	state.character:SetAttribute("Aiming", enabled)
	if enabled then
		state.sprint = false
		state.tactical = false
	end
end

local function stopTraversal(state)
	destroyDrive(state)
	state.traversal = nil
	state.traversalEnds = nil
	state.wallSide = nil
end

local function updateState(state, now)
	local movement = state.traversal
	local speed = 16
	local offset = 0
	if state.player:GetAttribute("ZombiesState") == "Downed" then
		movement = "Downed"
		speed = 5
		offset = -1.15
	elseif movement == "Slide" then
		speed = 0
		offset = -0.65
	elseif movement == "WallRun" or movement == "Vault" or movement == "Mantle" then
		speed = 0
	elseif state.stance == "Crouch" then
		movement = "Crouch"
		speed = 10
		offset = -0.65
	elseif state.stance == "Prone" then
		movement = "Prone"
		speed = 6
		offset = -1.15
	elseif state.sprint then
		movement = state.tactical and "TacticalSprint" or "Sprint"
		speed = state.tactical and 28 or 24
		if state.character:GetAttribute("perk.fleetfoot") then
			speed *= 1.05
		end
	else
		movement = "Stand"
		if state.character:GetAttribute("Aiming") then
			speed = 11
		end
	end
	local stunScale = if now < (state.character:GetAttribute("StunnedUntil") or 0) then 0.8 else 1
	if state.drive then
		local velocity = state.driveVelocity
		local adjusted = Vector3.new(velocity.X * stunScale, velocity.Y, velocity.Z * stunScale)
		if state.drive.VectorVelocity ~= adjusted then
			state.drive.VectorVelocity = adjusted
		end
	end
	speed *= stunScale * (state.character:GetAttribute("MobilityScale") or 1)
	setState(state, movement, now)
	state.humanoid.WalkSpeed = speed
	state.humanoid.CameraOffset = Vector3.new(0, offset, 0)
end

local function horizontal(direction)
	local flat = Vector3.new(direction.X, 0, direction.Z)
	return flat.Magnitude > 0.01 and flat.Unit or Vector3.new(0, 0, -1)
end

local function wallHit(state, side)
	local normal = horizontal(state.root.CFrame.RightVector) * side
	local hit = Workspace:Raycast(state.root.Position, normal * WALL_REACH, state.ray)
	if not hit or math.abs(hit.Normal.Y) > 0.25 then
		return nil
	end
	local part = hit.Instance
	if part:GetAttribute("HostileOrdersWallRun") or CollectionService:HasTag(part, "HostileOrdersWallRun") then
		return hit
	end
	return nil
end

local function wallRun(state, side, now)
	if grounded(state) or state.wallUsed or not state.sprint or (side ~= -1 and side ~= 1) then
		return
	end
	local velocity = state.root.AssemblyLinearVelocity
	local planarVelocity = Vector3.new(velocity.X, 0, velocity.Z)
	if planarVelocity.Magnitude < 10 then
		return
	end
	local hit = wallHit(state, side)
	if not hit then
		return
	end
	local tangent = Vector3.yAxis:Cross(hit.Normal).Unit
	local projection = tangent:Dot(planarVelocity)
	if math.abs(projection) < 8 then
		return
	end
	if projection < 0 then
		tangent = -tangent
	end
	state.wallUsed = true
	state.wallSide = side
	state.traversal = "WallRun"
	state.traversalEnds = now + (state.character:GetAttribute("perk.traverse") and 0.8 or 2 / 3)
	drive(state, tangent * 24 + Vector3.yAxis * 0.8 - hit.Normal * 2)
end

local function slide(state, now)
	if not grounded(state) or not state.sprint then
		return
	end
	local motion = state.root.AssemblyLinearVelocity
	if Vector3.new(motion.X, 0, motion.Z).Magnitude < 12 then
		return
	end
	state.stance = "Crouch"
	state.sprint = false
	state.tactical = false
	state.traversal = "Slide"
	state.traversalEnds = now + 0.45 * (state.character:GetAttribute("perk.momentum") and 1.15 or 1)
	drive(state, horizontal(motion) * 26 - Vector3.yAxis * 3)
end

local function vault(state, now)
	local forward = horizontal(state.root.CFrame.LookVector)
	local origin = state.root.Position
	local hit = Workspace:Raycast(origin - Vector3.yAxis * 1.25, forward * VAULT_REACH, state.ray)
	if not hit or not hit.Instance:GetAttribute("Vaultable") then
		return
	end
	local beyond = hit.Position + forward * 1.2
	local top = Workspace:Raycast(beyond + Vector3.yAxis * 8, -Vector3.yAxis * 9, state.ray)
	if not top or top.Instance ~= hit.Instance or top.Normal.Y < 0.8 then
		return
	end
	local rootHeight = state.root.Size.Y * 0.5 + state.humanoid.HipHeight + 0.15
	local rise = top.Position.Y + rootHeight - origin.Y
	if rise < 0.8 or rise > 6.5 then
		return
	end
	local raised = Vector3.new(beyond.X, top.Position.Y + rootHeight, beyond.Z)
	local headClearance = Vector3.yAxis * 1.6
	if Workspace:Raycast(origin, Vector3.yAxis * (rise + 1.6), state.ray)
		or Workspace:Raycast(Vector3.new(origin.X, raised.Y, origin.Z), raised - Vector3.new(origin.X, raised.Y, origin.Z), state.ray)
		or Workspace:Raycast(raised, headClearance, state.ray)
	then
		return
	end
	local overlap = OverlapParams.new()
	overlap.FilterType = Enum.RaycastFilterType.Exclude
	overlap.FilterDescendantsInstances = { state.character }
	overlap.RespectCanCollide = true
	local placement = CFrame.lookAt(raised, raised + forward)
	if #Workspace:GetPartBoundsInBox(placement, Vector3.new(2.1, 2.8, 1.7), overlap) > 0 then
		return
	end
	state.stance = "Stand"
	state.sprint = false
	state.tactical = false
	state.traversal = rise >= 3.5 and "Mantle" or "Vault"
	state.traversalEnds = now + 0.2 / (state.character:GetAttribute("perk.parkour") and 1.20 or 1)
	state.character:PivotTo(placement)
	state.root.AssemblyLinearVelocity = Vector3.zero
end

function MovementService.Start(context)
	local states = {}
	local connections = {}
	local function canMove(player)
		return context.IsActive(player)
			or (context.IsRangePlayer and context.IsRangePlayer(player))
			or (context.IsPvEPlayer and context.IsPvEPlayer(player))
	end

	local function untrack(player)
		local state = states[player]
		if state then
			stopTraversal(state)
			states[player] = nil
		end
		if connections[player] then
			connections[player]:Disconnect()
			connections[player] = nil
		end
	end

	local function track(player)
		if connections[player] then
			return
		end
		local function addCharacter(character)
			local humanoid = character:WaitForChild("Humanoid", 5)
			local root = character:WaitForChild("HumanoidRootPart", 5)
			if not humanoid or not root or player.Character ~= character or player.Parent ~= Players then
				return
			end
			local old = states[player]
			if old and old.character == character then
				return
			end
			if old then
				stopTraversal(old)
			end
			local attachment = Instance.new("Attachment")
			attachment.Name = "MovementAttachment"
			attachment.Parent = root
			local state = {
				player = player,
				character = character,
				humanoid = humanoid,
				root = root,
				attachment = attachment,
				ray = rayParams(character),
				stance = "Stand",
				lastRequest = {},
			}
			states[player] = state
			setAim(state, false)
			updateState(state, clock())
		end
		connections[player] = player.CharacterAdded:Connect(addCharacter)
		if player.Character then
			task.spawn(addCharacter, player.Character)
		end
	end
	Players.PlayerAdded:Connect(track)
	Players.PlayerRemoving:Connect(untrack)
	for _, player in Players:GetPlayers() do
		track(player)
	end

	context.MovementRemote.OnServerEvent:Connect(function(player, action, value)
		local state = states[player]
		local interval = type(action) == "string" and REQUEST_INTERVALS[action]
		if not interval or not state or not characterReady(state) or not canMove(player) then
			return
		end
		local now = clock()
		local releasing = value == false and (action == "Aim" or action == "Sprint" or action == "TacticalSprint")
		if not releasing then
			if now - (state.lastRequest[action] or -math.huge) < interval then
				return
			end
			state.lastRequest[action] = now
		end
		if state.traversal and action ~= "Aim" and action ~= "Sprint" and action ~= "TacticalSprint" then
			return
		end
		if action == "Aim" and type(value) == "boolean" then
			setAim(state, value)
		elseif (action == "Sprint" or action == "TacticalSprint") and type(value) == "boolean" then
			state.sprint = value
			state.tactical = action == "TacticalSprint" and value
			if value then
				state.stance = "Stand"
				setAim(state, false)
			end
		elseif action == "Stance" and (value == "Stand" or value == "Crouch" or value == "Prone") then
			state.stance = value
			state.sprint = false
			state.tactical = false
		elseif action == "Slide" then
			slide(state, now)
		elseif action == "Vault" then
			vault(state, now)
		elseif action == "WallRun" then
			wallRun(state, value, now)
		end
		updateState(state, now)
	end)

	local elapsed = 0
	RunService.Heartbeat:Connect(function(delta)
		elapsed += delta
		if elapsed < UPDATE_INTERVAL then
			return
		end
		elapsed = 0
		local now = clock()
		for player, state in pairs(states) do
			if not characterReady(state) then
				stopTraversal(state)
				continue
			end
			local onGround = grounded(state)
			if onGround and state.traversal ~= "WallRun" then
				state.wallUsed = false
			end
			if not canMove(player) then
				stopTraversal(state)
				state.stance = "Stand"
				state.sprint = false
				state.tactical = false
				if state.character:GetAttribute("Aiming") then
					setAim(state, false)
				end
			elseif state.traversal then
				local wallLost = state.traversal == "WallRun" and (onGround or not wallHit(state, state.wallSide))
				if now >= state.traversalEnds or wallLost then
					stopTraversal(state)
				end
			end
			updateState(state, now)
		end
	end)
end

return MovementService
