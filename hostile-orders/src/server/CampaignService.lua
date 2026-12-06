local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local shared = ReplicatedStorage:WaitForChild("HostileOrders")
local Catalog = require(shared:WaitForChild("CampaignCatalog"))
local Rules = require(shared:WaitForChild("CampaignRules"))
local Profiles = require(script.Parent:WaitForChild("ProfileService"))

local Campaign = {}
local sessions = {}
local occupiedSlots = {}
local ROOM_STEP = 64
local PALETTES = {
	{ Color3.fromRGB(58, 68, 77), Color3.fromRGB(88, 135, 155), Enum.Material.Metal },
	{ Color3.fromRGB(76, 79, 78), Color3.fromRGB(192, 116, 76), Enum.Material.Concrete },
	{ Color3.fromRGB(104, 87, 66), Color3.fromRGB(229, 188, 113), Enum.Material.Sandstone },
	{ Color3.fromRGB(52, 69, 71), Color3.fromRGB(72, 187, 150), Enum.Material.Metal },
	{ Color3.fromRGB(81, 72, 63), Color3.fromRGB(189, 145, 110), Enum.Material.Brick },
	{ Color3.fromRGB(62, 70, 78), Color3.fromRGB(126, 174, 203), Enum.Material.Slate },
	{ Color3.fromRGB(75, 75, 62), Color3.fromRGB(229, 185, 102), Enum.Material.Concrete },
	{ Color3.fromRGB(77, 86, 84), Color3.fromRGB(110, 191, 167), Enum.Material.Marble },
	{ Color3.fromRGB(70, 71, 75), Color3.fromRGB(126, 140, 189), Enum.Material.Metal },
	{ Color3.fromRGB(56, 71, 83), Color3.fromRGB(91, 190, 206), Enum.Material.Plastic },
	{ Color3.fromRGB(83, 78, 71), Color3.fromRGB(218, 170, 126), Enum.Material.Brick },
	{ Color3.fromRGB(66, 67, 72), Color3.fromRGB(201, 150, 135), Enum.Material.Marble },
}

local function rootOf(player)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if root and humanoid and humanoid.Health > 0 then
		return root, humanoid
	end
	return nil, nil
end

local function part(parent, name, position, size, color, material, collide)
	local object = Instance.new("Part")
	object.Name = name
	object.Position = position
	object.Size = size
	object.Color = color
	object.Material = material
	object.Anchored = true
	object.CanCollide = collide
	object.TopSurface = Enum.SurfaceType.Smooth
	object.BottomSurface = Enum.SurfaceType.Smooth
	object.Parent = parent
	return object
end

local function setDisplay(session, objective, subtitle, speaker)
	local state = session.state
	local player = session.player
	player:SetAttribute("CampaignTitle", state.mission.title)
	player:SetAttribute("CampaignPhase", state.phase)
	player:SetAttribute("CampaignObjective", objective)
	player:SetAttribute("CampaignCheckpoint", state.checkpoint.id)
	player:SetAttribute("CampaignDifficulty", state.checkpoint.difficulty)
	player:SetAttribute("CampaignSubtitle", subtitle or "")
	player:SetAttribute("CampaignSpeaker", speaker or "")
	player:SetAttribute("CampaignNotice", objective)
end

local function makeRoom(session, room, origin, colors)
	local base, accent, material = colors[1], colors[2], colors[3]
	local function structure(name, x, y, z, size, color, surface)
		part(session.world, name, origin + Vector3.new(x, y, z), size, color, surface, true)
	end

	structure("Floor", 0, -1, 0, Vector3.new(52, 2, ROOM_STEP), base, material)
	structure("Left Wall", -26, 5, 0, Vector3.new(2, 12, ROOM_STEP), base, material)
	structure("Right Wall", 26, 5, 0, Vector3.new(2, 12, ROOM_STEP), base, material)
	if room == 1 then
		structure("Entry Wall", 0, 5, -31, Vector3.new(52, 12, 2), base, material)
	end
	if room == 4 then
		structure("Exit Wall", 0, 5, 31, Vector3.new(52, 12, 2), base, material)
	else
		structure("Gate Left", -17, 5, 31, Vector3.new(18, 12, 2), base, material)
		structure("Gate Right", 17, 5, 31, Vector3.new(18, 12, 2), base, material)
		structure("Gate Lintel", 0, 10, 31, Vector3.new(16, 3, 2), accent, Enum.Material.Metal)
	end

	-- Keep the central route open from each checkpoint to its destination.
	local side = if (room + session.state.mission.number) % 2 == 0 then 1 else -1
	structure("Storage", side * 16, 2, 4, Vector3.new(7, 4, 13), base:Lerp(accent, 0.25), material)
	structure("Bench", side * -16, 1.5, -5, Vector3.new(7, 3, 8), base:Lerp(accent, 0.32), material)
	structure("Floor Guide", 0, 0.035, 28, Vector3.new(12, 0.07, 3), accent, Enum.Material.Neon)
end

local function allocateSlot()
	local slot = 1
	while occupiedSlots[slot] do
		slot += 1
	end
	occupiedSlots[slot] = true
	return slot
end

local function createWorld(session)
	local world = Instance.new("Model")
	world.Name = ("%s_%d"):format(session.state.mission.id, session.player.UserId)
	world.ModelStreamingMode = Enum.ModelStreamingMode.PersistentPerPlayer
	world.Parent = Workspace
	world:AddPersistentPlayer(session.player)
	session.world = world
	local colors = PALETTES[session.state.mission.number]
	for room = 1, 4 do
		makeRoom(session, room, session.origin + Vector3.new(0, 0, (room - 1) * ROOM_STEP), colors)
	end
end

local function roomCenter(session, room)
	return session.origin + Vector3.new(0, 0, (room - 1) * ROOM_STEP)
end

local function currentRoom(session)
	local state = session.state
	local nextIndex = state.checkpoint.objectiveIndex + 1
	local nextObjective = state.mission.objectives[nextIndex]
	if state.phase == "Ending" and nextObjective and nextObjective.kind == "ending" then
		return nextIndex - 1
	end
	return math.clamp(nextIndex, 1, 4)
end

local function preparePrompt(session, name, action, position, callback)
	local device = part(session.stage, name, position, Vector3.new(2.6, 2.5, 1.4),
		PALETTES[session.state.mission.number][2], Enum.Material.Neon, false)
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = action
	prompt.ObjectText = name
	prompt.RequiresLineOfSight = false
	prompt.MaxActivationDistance = 10
	prompt.HoldDuration = 0.25
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.GamepadKeyCode = Enum.KeyCode.DPadRight
	prompt.Parent = device
	prompt.Triggered:Connect(function(player)
		if sessions[player] ~= session or not device:IsDescendantOf(session.stage) then
			return
		end
		local root = rootOf(player)
		if root and (root.Position - device.Position).Magnitude <= 12 then
			callback(player)
		end
	end)
	return device
end

local function publishProgress(player, progress)
	local evidenceIds = {}
	for _, mission in Catalog.Missions do
		for _, item in mission.evidence do
			if progress.evidence[item.id] then
				table.insert(evidenceIds, item.id)
			end
		end
	end
	player:SetAttribute("CampaignUnlockedThrough", progress.unlockedMission)
	player:SetAttribute("CampaignHasCheckpoint", progress.checkpoint ~= nil)
	player:SetAttribute("CampaignEvidence", table.concat(evidenceIds, ","))
end

local function save(session)
	local progress = session.state.progress
	Profiles.saveCampaignProgress(session.player, progress)
	publishProgress(session.player, progress)
end

local function actor(session, name, position, color, hostile)
	local model = Instance.new("Model")
	model.Name = name
	local torso = part(model, "HumanoidRootPart", position + Vector3.new(0, 2.6, 0),
		Vector3.new(2, 2.2, 1.2), color, Enum.Material.SmoothPlastic, false)
	model.PrimaryPart = torso
	part(model, "Head", position + Vector3.new(0, 4.2, 0),
		Vector3.new(1.2, 1, 1.1), Color3.fromRGB(175, 160, 143), Enum.Material.SmoothPlastic, false)
	for _, side in { -1, 1 } do
		part(model, "Arm", position + Vector3.new(side * 1.3, 2.65, 0),
			Vector3.new(0.55, 1.9, 0.7), color, Enum.Material.SmoothPlastic, false)
		part(model, "Leg", position + Vector3.new(side * 0.52, 0.9, 0),
			Vector3.new(0.8, 1.8, 0.95), color, Enum.Material.SmoothPlastic, false)
	end
	local humanoid = Instance.new("Humanoid")
	humanoid.RequiresNeck = false
	humanoid.BreakJointsOnDeath = false
	humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	humanoid.MaxHealth = 55
	humanoid.Health = 55
	humanoid.Parent = model
	model.Parent = session.stage
	if hostile then
		session.targets[model] = true
	end
	humanoid.Died:Connect(function()
		session.targets[model] = nil
		model:Destroy()
	end)
	return model, humanoid
end

local function setStage(session)
	if session.stage then
		session.stage:Destroy()
	end
	local stage = Instance.new("Folder")
	stage.Name = "CurrentStage"
	stage.Parent = session.world
	session.stage = stage
	session.targets = {}
	return stage
end

local showStage
local function objectiveComplete(session, objective)
	if Rules.completeObjective(session.state, objective.id) then
		save(session)
		showStage(session)
	end
end

local function finishScene(session, phase)
	if not Rules.finishCinematic(session.state, phase) then
		return false
	end
	save(session)
	showStage(session)
	return true
end

local function evidenceProps(session)
	for index, evidence in session.state.mission.evidence do
		if not session.state.evidence[evidence.id] then
			local missionNumber = session.state.mission.number
			local side = if (index + missionNumber) % 2 == 0 then 1 else -1
			local position = roomCenter(session, index) + Vector3.new(side * 15, 1.25, 14 + index)
			local device
			device = preparePrompt(session, evidence.title, "Collect evidence", position, function()
				if Rules.collectEvidence(session.state, evidence.id) then
					device:Destroy()
					setDisplay(session, Rules.currentObjective(session.state).prompt, "Evidence collected · " .. evidence.title)
				end
			end)
		end
	end
end

local function cinematic(session, stage)
	local state = session.state
	local phase = state.phase
	local opening = phase == "Opening"
	local lines = if opening then state.mission.opening else state.mission.ending
	local title = if opening then "Briefing" else "Closing scene"
	local location = roomCenter(session, currentRoom(session))
	local function finish()
		if session.stage == stage then
			finishScene(session, phase)
		end
	end
	local start = location + (if opening then Vector3.new(0, 1.25, -17) else Vector3.new(0, 1.25, 18))
	preparePrompt(session, title, "Skip scene", start, finish)
	local visitors = {}
	local column = 0
	for _, line in lines do
		if line.speaker ~= state.mission.operator and not visitors[line.speaker] then
			column += 1
			local side = if column % 2 == 0 then -1 else 1
			actor(session, line.speaker, start + Vector3.new(side * (3 + column), -1.25, 2 + column),
				Color3.fromRGB(94, 112, 129), false)
			visitors[line.speaker] = true
		end
	end
	setDisplay(session, title, if opening then state.mission.briefing else "")
	task.spawn(function()
		-- Wait for the normal character spawn before beginning a new scene.
		while stage:IsDescendantOf(Workspace) do
			local root = rootOf(session.player)
			if root and (root.Position - location).Magnitude < ROOM_STEP then
				break
			end
			task.wait(0.25)
		end
		for _, line in lines do
			if not stage.Parent then
				return
			end
			setDisplay(session, title, line.text, line.speaker)
			task.wait(math.clamp(#line.text / 13, 3.2, 7))
		end
		if stage.Parent then
			finish()
		end
	end)
end

local function escortObjective(session, stage, objective, center)
	local companion = actor(session, "Escort", center + Vector3.new(-3, 0, -10), Color3.fromRGB(87, 132, 150), false)
	local startPrompt
	startPrompt = preparePrompt(session, "Escort", "Start escort", center + Vector3.new(0, 1.25, -9), function()
		startPrompt:Destroy()
		preparePrompt(session, "Safe point", "Finish escort", center + Vector3.new(0, 1.25, 19), function()
			local target = center + Vector3.new(0, 2.6, 19)
			if companion.Parent and (companion:GetPivot().Position - target).Magnitude < 10 then
				objectiveComplete(session, objective)
			else
				setDisplay(session, objective.prompt, "Wait for your companion to reach the safe point.")
			end
		end)
		task.spawn(function()
			while stage.Parent and companion.Parent do
				local root = rootOf(session.player)
				if root then
					local pos = companion:GetPivot().Position
					local goal = center + Vector3.new(
						math.clamp(root.Position.X - center.X, -7, 7), 2.6,
						math.clamp(root.Position.Z - center.Z - 4, -11, 20)
					)
					local delta = goal - pos
					if delta.Magnitude > 0.7 then
						local nextPosition = pos + delta.Unit * math.min(1.8, delta.Magnitude)
						companion:PivotTo(CFrame.lookAt(nextPosition, nextPosition + delta.Unit))
					end
				end
				task.wait(0.15)
			end
		end)
	end)
end

local function encounter(session, stage, objective, center)
	local starter
	starter = preparePrompt(session, "Encounter", "Begin", center + Vector3.new(0, 1.25, -10), function()
		starter:Destroy()
		local targets = {}
		for index = 1, 3 do
			local position = center + Vector3.new((index - 2) * 5, 0, 12 + index * 2)
			local model, humanoid = actor(session, "Opposing guard", position, Color3.fromRGB(124, 83, 79), true)
			targets[index] = { model = model, humanoid = humanoid }
		end
		task.spawn(function()
			local elapsed = 0
			local previous = os.clock()
			local nextDamage = os.clock() + 2.2
			while stage.Parent do
				local alive = 0
				local root, humanoid = rootOf(session.player)
				if not root then
					return
				end
				local inRoom = math.abs(root.Position.Z - center.Z) <= 29
				local current = os.clock()
				if inRoom then
					elapsed += current - previous
				end
				previous = current
				local threatInRange = false
				for _, entry in targets do
					if entry.model.Parent and entry.humanoid.Health > 0 then
						alive += 1
						local pos = entry.model:GetPivot().Position
						local goal = Vector3.new(root.Position.X, pos.Y, root.Position.Z)
						local delta = goal - pos
						if inRoom and delta.Magnitude > 7 then
							local nextPosition = pos + delta.Unit * math.min(0.8, delta.Magnitude)
							entry.model:PivotTo(CFrame.lookAt(nextPosition, nextPosition + delta.Unit))
						end
						threatInRange = threatInRange or (inRoom and delta.Magnitude <= 16)
					end
				end
				if alive == 0 or elapsed >= 20 then
					objectiveComplete(session, objective)
					return
				end
				if threatInRange and current >= nextDamage then
					local difficulty = Catalog.Difficulties[session.state.checkpoint.difficulty]
					nextDamage = current + 1.55 / difficulty.response
					humanoid:TakeDamage(8 * difficulty.damage)
				end
				task.wait(0.18)
			end
		end)
	end)
end

local function gameplay(session, stage)
	local center = roomCenter(session, currentRoom(session))
	local objective = Rules.currentObjective(session.state)
	setDisplay(session, objective.prompt, session.state.mission.setting)
	evidenceProps(session)

	if objective.interactions then
		for index, id in objective.interactions do
			local device
			device = preparePrompt(session, session.state.mission.evidence[index].title, "Copy record",
				center + Vector3.new((index - 2) * 7, 1.25, 7 + index * 5), function()
					local accepted, finished = Rules.recordObjectiveInteraction(session.state, objective.id, id)
					if accepted and not finished then
						device:Destroy()
					elseif finished then
						save(session)
						showStage(session)
					end
				end)
		end
	elseif objective.kind == "escort" then
		escortObjective(session, stage, objective, center)
	elseif objective.kind == "defend" or objective.kind == "survive" then
		encounter(session, stage, objective, center)
	else
		local action = if objective.kind == "collect" then "Recover" elseif objective.kind == "dialogue" then "Speak" else "Continue"
		preparePrompt(session, objective.prompt, action, center + Vector3.new(0, 1.25, 18), function()
			objectiveComplete(session, objective)
		end)
	end
end

showStage = function(session)
	local stage = setStage(session)
	local state = session.state
	session.player:SetAttribute("CampaignNextMission", nil)
	if state.phase == "Opening" or state.phase == "Ending" then
		cinematic(session, stage)
	elseif state.phase == "Gameplay" then
		gameplay(session, stage)
	elseif state.phase == "Debrief" then
		local summary = Rules.debrief(state)
		setDisplay(session, ("Mission complete · %d/%d evidence"):format(#summary.evidence, #state.mission.evidence), summary.outcome)
		if summary.nextMission then
			session.player:SetAttribute("CampaignNextMission", summary.nextMission)
			preparePrompt(session, Catalog.Missions[summary.nextMission].title, "Start next mission",
				roomCenter(session, 4) + Vector3.new(0, 1.25, 13), function(player)
					if Campaign.start(player, summary.nextMission, state.checkpoint.difficulty) then
						session.spawnNext(player)
					end
				end)
		end
	end
end

function Campaign.start(player, missionId, difficulty, spawnNext)
	if difficulty ~= nil and not Catalog.Difficulties[difficulty] then
		return false, "Choose a campaign difficulty."
	end
	local progress = Profiles.getCampaignProgress(player)
	if not progress then
		return false, "Campaign progress is still loading."
	end
	if progress.version == nil then
		progress = Rules.newProgress()
	end
	if not Rules.isProgress(progress) then
		return false, "Campaign progress could not be restored."
	end
	local state
	local reason
	if missionId == "continue" then
		state, reason = Rules.resume(progress)
		if state and difficulty then
			Rules.setDifficulty(state, difficulty)
		end
	else
		local missionNumber = if type(missionId) == "number" then missionId
			elseif type(missionId) == "string" then tonumber(missionId:match("^M(%d+)$") or missionId)
			else nil
		missionNumber = missionNumber or (if missionId == nil then 1 else -1)
		local mission = Catalog.Missions[missionNumber]
		local checkpoint = progress.checkpoint
		if checkpoint and checkpoint.missionNumber == missionNumber and not checkpoint.endingFinished then
			state, reason = Rules.resume(progress)
			if state and difficulty then
				Rules.setDifficulty(state, difficulty)
			end
		else
			local replay = mission and progress.completed[mission.id] ~= nil
				or checkpoint and not checkpoint.endingFinished
			state, reason = Rules.start(progress, missionNumber, difficulty, { replay = replay })
		end
	end
	if not state then
		return false, if reason == "noCheckpoint" then "There is no saved campaign checkpoint." else "This campaign mission is unavailable."
	end

	local previousSession = sessions[player]
	Campaign.stop(player)
	local slot = allocateSlot()
	local session = {
		player = player,
		state = state,
		slot = slot,
		origin = Vector3.new(slot * 175, 0, 2800),
		spawnNext = spawnNext or (previousSession and previousSession.spawnNext) or function(owner)
			local spawn = Campaign.getSpawn(owner)
			if owner.Character and spawn then
				owner.Character:PivotTo(spawn)
			end
		end,
	}
	sessions[player] = session
	player:SetAttribute("InCampaign", true)
	player:SetAttribute("CampaignFaction", state.mission.faction)
	createWorld(session)
	save(session)
	showStage(session)
	return true
end

function Campaign.getSpawn(player)
	local session = sessions[player]
	if not session then
		return nil
	end
	local room = roomCenter(session, currentRoom(session))
	local position = room + Vector3.new(0, 3.5, -21)
	return CFrame.lookAt(position, position + Vector3.zAxis)
end

function Campaign.isActive(player)
	return sessions[player] ~= nil
end

function Campaign.isPlaying(player)
	local session = sessions[player]
	return session ~= nil and session.state.phase == "Gameplay"
end

function Campaign.canDamageTarget(player, model)
	local session = sessions[player]
	return session ~= nil and session.state.phase == "Gameplay" and session.targets[model] == true
end

function Campaign.damageTarget(player, model, amount)
	if not Campaign.canDamageTarget(player, model) or not (type(amount) == "number" and amount > 0 and amount < math.huge) then
		return false, false
	end
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 then
		return false, false
	end
	humanoid:TakeDamage(amount)
	return true, humanoid.Health <= 0
end

function Campaign.skip(player)
	local session = sessions[player]
	if not session then
		return false
	end
	local phase = session.state.phase
	return (phase == "Opening" or phase == "Ending") and finishScene(session, phase)
end

function Campaign.retry(player)
	local session = sessions[player]
	if not session then
		return false
	end
	Rules.fail(session.state, "playerDefeated")
	if Rules.retry(session.state) then
		showStage(session)
		return true
	end
	return false
end

function Campaign.setDifficulty(player, difficulty)
	local session = sessions[player]
	if not session or not Rules.setDifficulty(session.state, difficulty) then
		return false
	end
	save(session)
	player:SetAttribute("CampaignDifficulty", difficulty)
	return true
end

function Campaign.stop(player)
	local session = sessions[player]
	if not session then
		return
	end
	sessions[player] = nil
	occupiedSlots[session.slot] = nil
	session.world:Destroy()
	player:SetAttribute("InCampaign", false)
	player:SetAttribute("CampaignFaction", nil)
	player:SetAttribute("CampaignTitle", nil)
	player:SetAttribute("CampaignPhase", nil)
	player:SetAttribute("CampaignObjective", nil)
	player:SetAttribute("CampaignCheckpoint", nil)
	player:SetAttribute("CampaignSubtitle", nil)
	player:SetAttribute("CampaignSpeaker", nil)
	player:SetAttribute("CampaignNotice", nil)
	player:SetAttribute("CampaignNextMission", nil)
end

Players.PlayerRemoving:Connect(Campaign.stop)

local function watchProfile(player)
	local function sync()
		if player:GetAttribute("ProfileStatus") == "Ready" then
			local progress = Profiles.getCampaignProgress(player)
			local valid = Rules.isProgress(progress)
			publishProgress(player, if valid then progress else Rules.newProgress())
			if not sessions[player] then
				player:SetAttribute("CampaignDifficulty", if valid then progress.difficulty else "Operator")
			end
		end
	end
	player:GetAttributeChangedSignal("ProfileStatus"):Connect(sync)
	sync()
end

Players.PlayerAdded:Connect(watchProfile)
for _, player in Players:GetPlayers() do
	watchProfile(player)
end

return table.freeze(Campaign)
