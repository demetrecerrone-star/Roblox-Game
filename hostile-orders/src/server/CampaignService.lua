local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local shared = ReplicatedStorage:WaitForChild("HostileOrders")
local Catalog = require(shared:WaitForChild("CampaignCatalog"))
local Rules = require(shared:WaitForChild("CampaignRules"))
local Profiles = require(script.Parent:WaitForChild("ProfileService"))
local Layouts = require(script.Parent.CampaignLayouts)
local World = require(script.Parent.CampaignWorld)
local Models = require(script.Parent.CampaignModels)
local Cinematics = require(script.Parent.CampaignCinematics)
local Screen = require(script.Parent.CampaignSceneSession)
local Cast = require(script.Parent.CampaignCast)
local Actors = require(script.Parent.CampaignActors)

local Campaign = {}
local sessions = {}
local occupiedSlots = {}
local encounterHoldSeconds = 20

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

local function setObjective(player, objective)
	player:SetAttribute("CampaignObjective", objective)
	player:SetAttribute("CampaignNotice", objective)
end

local function setDisplay(session, objective, subtitle, speaker)
	local state = session.state
	local player = session.player
	player:SetAttribute("CampaignTitle", state.mission.title)
	player:SetAttribute("CampaignPhase", state.phase)
	setObjective(player, objective)
	player:SetAttribute("CampaignCheckpoint", state.checkpoint.id)
	player:SetAttribute("CampaignDifficulty", state.checkpoint.difficulty)
	player:SetAttribute("CampaignSubtitle", subtitle or "")
	player:SetAttribute("CampaignSpeaker", speaker or "")
end

local function setWaypoint(session, position, label)
	session.player:SetAttribute("CampaignWaypoint", position)
	session.player:SetAttribute("CampaignWaypointLabel", label)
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
	World.build(world, session.layout, session.origin)
	world.Parent = Workspace
	world:AddPersistentPlayer(session.player)
	session.world = world
end

local function currentZone(session)
	local index = math.clamp(session.state.checkpoint.objectiveIndex + 1, 1, #session.layout.zones)
	return session.layout.zones[index]
end

local function localPoint(session, zone, side, forward, height)
	return World.point(session.origin, zone, side, forward, height)
end

local function insideZone(session, zone, position)
	local relative = position - session.origin
	return math.abs(relative.X - zone.x) <= zone.width / 2
		and math.abs(relative.Z - zone.z) <= zone.depth / 2
		and relative.Y >= zone.y - 4 and relative.Y <= zone.y + 15
end

local function recoverFallenPlayer(session)
	local player = session.player
	task.spawn(function()
		local arrivedCharacter
		while sessions[player] == session do
			local root = rootOf(player)
			if root then
				local relative = root.Position - session.origin
				local onRoute = Layouts.contains(session.layout, relative.X, relative.Z, 5)
				local aboveFloor = relative.Y >= session.layout.minY - 4
				if onRoute and aboveFloor then
					arrivedCharacter = player.Character
				elseif arrivedCharacter == player.Character and not aboveFloor then
					local spawn = Campaign.getSpawn(player)
					if spawn then
						player.Character:PivotTo(spawn)
						root.AssemblyLinearVelocity = Vector3.zero
						player:SetAttribute("CampaignNotice", "Returned to the last safe landing.")
					end
				end
			end
			task.wait(0.2)
		end
	end)
end

local function preparePrompt(session, name, action, position, callback, visual)
	local device = part(session.stage, name, position, Vector3.one * 0.2, Color3.new(), Enum.Material.SmoothPlastic, false)
	device.Transparency = 1
	device.CanQuery = false
	device.CanTouch = false
	if visual then
		local frame = visual.frame
		if visual.actor then
			local rig = Cast.create(visual.key, frame.Position, frame.Position + frame.LookVector)
			rig.model.Parent = device
		else
			if visual.surface then
				local scale = if visual.surface == "CampaignEvidenceTable" then 1.04 else 0.78
				local surface = Models.place(device, visual.surface, frame, scale)
				if surface then
					frame += Vector3.yAxis * surface:GetAttribute("StoreSize").Y * scale
					device.Position = frame.Position + Vector3.yAxis * 0.42
				end
			end
			Models.place(device, visual.key, frame, visual.scale)
		end
	end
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

local function actor(session, name, position, hostile)
	local appearance = name
	if hostile then
		appearance = if session.state.mission.number == 12 then "ExecutiveSecurity" else "RelaySecurity"
	end
	local model, humanoid = Actors.create(session.stage, name, position, appearance)
	if hostile then
		session.targets[model] = true
	end
	humanoid.Died:Connect(function()
		session.targets[model] = nil
		model:Destroy()
	end)
	return model, humanoid
end

local function releaseCamera(session)
	if session.camera then
		Screen.finish(session.camera)
		session.camera = nil
	end
end

local function setStage(session)
	releaseCamera(session)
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
		local state = session.state
		local nextObjective = state.mission.objectives[state.checkpoint.objectiveIndex + 1]
		if state.phase == "Ending" and nextObjective and nextObjective.kind == "ending" then
			local spawn = Campaign.getSpawn(session.player)
			if spawn and session.player.Character then
				session.player.Character:PivotTo(spawn)
				local root = rootOf(session.player)
				if root then
					root.AssemblyLinearVelocity = Vector3.zero
				end
			end
		end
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

local function promptVisual(session, zone, key, side, forward, scale, surface)
	if not key then
		return nil
	end
	local frame = World.frame(session.origin, zone, side, forward, 0) * CFrame.Angles(0, math.pi, 0)
	local actorVisual = not key:match("^Campaign")
	if not surface and (key == "CampaignBriefcase" or key == "CampaignDispatchRecord") then
		surface = "CampaignRecordsDesk"
	end
	return { key = key, frame = frame, scale = scale, actor = actorVisual, surface = surface }
end

local function evidenceProps(session)
	for index, evidence in session.state.mission.evidence do
		if not session.state.evidence[evidence.id] then
			local missionNumber = session.state.mission.number
			local side = if (index + missionNumber) % 2 == 0 then 1 else -1
			local zone = session.layout.zones[index]
			local forward = 4.5
			local position = localPoint(session, zone, side * 10.8, forward, 0.42)
			local model = if index == 2 then "CampaignBriefcase" else "CampaignDispatchRecord"
			local device
			device = preparePrompt(session, evidence.title, "Collect evidence", position, function()
				if Rules.collectEvidence(session.state, evidence.id) then
					device:Destroy()
					session.player:SetAttribute("CampaignSubtitle", "Evidence collected · " .. evidence.title)
				end
			end, promptVisual(session, zone, model, side * 10.8, forward, 0.78, "CampaignEvidenceTable"))
		end
	end
end

local function scenePoint(session, zone, coordinates)
	return localPoint(session, zone, coordinates[1], coordinates[2], coordinates[3])
end

local function sceneCamera(session, zone, position, focus)
	return CFrame.lookAt(scenePoint(session, zone, position), scenePoint(session, zone, focus))
end

local function cinematic(session, stage)
	local state = session.state
	local phase = state.phase
	local opening = phase == "Opening"
	local lines = if opening then state.mission.opening else state.mission.ending
	local zone = currentZone(session)
	local plan = Cinematics.build(state.mission.number, phase, state.mission.operator, lines)

	local function stillCurrent()
		return sessions[session.player] == session and session.stage == stage and stage:IsDescendantOf(Workspace)
	end

	local function finish()
		if stillCurrent() then
			finishScene(session, phase)
		end
	end

	local skipAt = if opening then -zone.forwardSize / 2 + 11 else zone.forwardSize / 2 - 11
	preparePrompt(session, plan.name, "Skip scene", localPoint(session, zone, 0, skipAt, 1.15), finish)
	local rigs = {}
	for _, role in plan.cast do
		local position = scenePoint(session, zone, role.stand)
		local facing = scenePoint(session, zone, role.facing)
		local rig = Cast.create(role.name, position, facing)
		rig.model.Parent = stage
		table.insert(rigs, rig)
	end

	setDisplay(session, plan.name, if opening then state.mission.briefing else "")
	task.spawn(function()
		local root
		while stillCurrent() do
			local candidate = rootOf(session.player)
			if candidate and insideZone(session, zone, candidate.Position) then
				root = candidate
				break
			end
			task.wait(0.2)
		end
		if not root or not stillCurrent() then
			return
		end
		root.AssemblyLinearVelocity = Vector3.zero
		local camera = Screen.begin(session.player, root)
		session.camera = camera
		local establishingPosition = scenePoint(session, zone, plan.shots[1].from)
		pcall(session.player.RequestStreamAroundAsync, session.player, establishingPosition, 3)
		if not stillCurrent() then
			return
		end
		if rootOf(session.player) ~= root then
			showStage(session)
			return
		end

		local comfort = sceneCamera(session, zone, plan.comfort.position, plan.comfort.focus)
		local cuePrefix = state.mission.number .. ":" .. phase .. ":"
		for index, shot in plan.shots do
			if not stillCurrent() then
				return
			end
			local first = sceneCamera(session, zone, shot.from, shot.focus)
			local last = sceneCamera(session, zone, shot.to, shot.focus)
			if shot.speaker then
				Cast.cue(rigs, shot.speaker, index)
			end
			setDisplay(session, plan.name, shot.text or (if opening then state.mission.briefing else ""), shot.speaker)
			Screen.publish(camera, first, last, comfort, Workspace:GetServerTimeNow(), shot.duration, shot.fov, cuePrefix .. (index - 1))
			task.wait(shot.duration)
		end

		if opening and stillCurrent() and root.Parent == session.player.Character then
			local forward = World.direction(zone)
			local head = root.Parent:FindFirstChild("Head")
			local destination = if head then head.Position else root.Position + Vector3.yAxis * 1.3
			local approach = destination - forward * 1.15 + Vector3.yAxis * 0.25
			setDisplay(session, plan.name, "")
			Screen.publish(camera, CFrame.lookAt(approach, approach + forward),
				CFrame.lookAt(destination, destination + forward), comfort, Workspace:GetServerTimeNow(), 0.72, 72)
			task.wait(0.72)
		end
		finish()
	end)
end

local escortByMission = {
	[2] = "Evacuee", [3] = "Departing worker", [5] = "Witness", [8] = "Mercer",
	[11] = "Graves", [12] = "Witness",
}

local function escortObjective(session, stage, objective, zone)
	local companionName = escortByMission[session.state.mission.number] or "Companion"
	local start = localPoint(session, zone, -2.75, -9, 0)
	local destination = localPoint(session, zone, 0, zone.forwardSize / 2 - 7, 0)
	local companion = actor(session, companionName, start, false)
	local meetingPoint = start + Vector3.yAxis * 1.15
	local safePoint = destination + Vector3.yAxis * 1.15
	setWaypoint(session, meetingPoint, companionName)
	local startPrompt
	startPrompt = preparePrompt(session, companionName, "Start escort", meetingPoint, function()
		startPrompt:Destroy()
		setDisplay(session, "Guide " .. companionName .. " to the safe point", zone.name)
		setWaypoint(session, safePoint, "Safe point")
		preparePrompt(session, "Safe point", "Finish escort", safePoint, function()
			if companion.Parent and (companion:GetPivot().Position - destination).Magnitude < 10 then
				objectiveComplete(session, objective)
			else
				setDisplay(session, "Wait here for " .. companionName, zone.name)
			end
		end, promptVisual(session, zone, "CampaignCargoPallet", -3.2, zone.forwardSize / 2 - 7, 0.52))
		task.spawn(function()
			local actorFrame = World.frame(session.origin, zone, 0, 0, 0)
			local arrivalStarted
			while stage.Parent do
				local root = rootOf(session.player)
				if root and insideZone(session, zone, root.Position) then
					local playerPosition = actorFrame:PointToObjectSpace(root.Position)
					local forward = math.clamp(-playerPosition.Z - 3.25, -12, zone.forwardSize / 2 - 5.5)
					local side = math.clamp(playerPosition.X, -6, 6)
					local nearExit = (root.Position - destination).Magnitude < 11.5
					arrivalStarted = if nearExit then arrivalStarted or os.clock() else nil
					local target = if nearExit then destination + Vector3.yAxis * 2.6 else localPoint(session, zone, side, forward, 2.6)
					if not companion.Parent then
						companion = actor(session, companionName, target - Vector3.yAxis * 2.6, false)
					end
					local position = companion:GetPivot().Position
					local delta = target - position
					local waiting = arrivalStarted and os.clock() - arrivalStarted > 5.5
					if delta.Magnitude > 0.7 then
						local nextPosition = if waiting then target else position + delta.Unit * math.min(1.8, delta.Magnitude)
						companion:PivotTo(CFrame.lookAt(nextPosition, nextPosition + delta.Unit))
					end
				else
					arrivalStarted = nil
				end
				task.wait(0.15)
			end
		end)
	end)
end

local function encounter(session, stage, objective, zone)
	local details = objective.encounter
	local station = if details then details.station else "Encounter"
	local action = if details then details.action else "Begin"
	local holdInstruction = if details then details.status else "Hold the area"
	local holdSeconds = if details then details.seconds else encounterHoldSeconds
	local side = if details then World.FreightTerminalSide else 0
	local startingPoint = localPoint(session, zone, side, if details then -12 else -10, 1.15)
	local support
	if details and details.support then
		support = Cast.create(details.support, localPoint(session, zone, side - 1.9, -7.7, 0), startingPoint)
		support.model.Parent = stage
	end
	setWaypoint(session, startingPoint, if details then station else "Start encounter")
	local starter
	starter = preparePrompt(session, station, action, startingPoint, function()
		starter:Destroy()
		if support then
			Cast.cue({support}, support.name, 1)
		end
		setWaypoint(session, localPoint(session, zone, 0, 0, 1.15), zone.name)
		local targets = {}
		local actorFrame = World.frame(session.origin, zone, 0, 0, 0)
		local targetCount = if details then details.guards elseif objective.kind == "survive" then 4 else 3
		for index = 1, targetCount do
			local position = localPoint(session, zone, (index - (targetCount + 1) / 2) * 4.25, 10 + index * 1.7, 0)
			local model, humanoid = actor(session, "Opposing guard", position, true)
			local sight = RaycastParams.new()
			sight.FilterType = Enum.RaycastFilterType.Exclude
			sight.FilterDescendantsInstances = {model}
			targets[index] = {model = model, humanoid = humanoid, sight = sight}
		end
		task.spawn(function()
			local elapsed = 0
			local previous = os.clock()
			local nextDamage = os.clock() + 2.2
			local previousObjective
			while stage.Parent do
				local alive = 0
				local root, humanoid = rootOf(session.player)
				if not root then
					return
				end
				local inRoom = insideZone(session, zone, root.Position)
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
						local localPlayer = actorFrame:PointToObjectSpace(root.Position)
						local goal = localPoint(session, zone, math.clamp(localPlayer.X, -8, 8),
							math.clamp(-localPlayer.Z, -zone.forwardSize / 2 + 4, zone.forwardSize / 2 - 4), 2.6)
						local delta = goal - pos
						if inRoom and delta.Magnitude > 7 then
							local nextPosition = pos + delta.Unit * math.min(0.8, delta.Magnitude)
							entry.model:PivotTo(CFrame.lookAt(nextPosition, nextPosition + delta.Unit))
						end
						local sightLine = root.Position - pos
						if not threatInRange and inRoom and sightLine.Magnitude <= 16 then
							local obstruction = Workspace:Raycast(pos, sightLine, entry.sight)
							threatInRange = not obstruction or obstruction.Instance:IsDescendantOf(root.Parent)
						end
					end
				end
				if alive == 0 or elapsed >= holdSeconds then
					objectiveComplete(session, objective)
					return
				end
				local remaining = math.ceil(holdSeconds - elapsed)
				local status = if inRoom then string.format("%s · %ds · %d %s", holdInstruction, remaining, alive, if alive == 1 then "guard" else "guards")
					else string.format("Return to the marked area · %ds left", remaining)
				if status ~= previousObjective then
					setObjective(session.player, status)
					previousObjective = status
				end
				if threatInRange and current >= nextDamage then
					local difficulty = Catalog.Difficulties[session.state.checkpoint.difficulty]
					nextDamage = current + 1.55 / difficulty.response
					humanoid:TakeDamage(8 * difficulty.damage)
				end
				task.wait(0.18)
			end
		end)
	end, if details then nil else promptVisual(session, zone, "CampaignFreightConsole", 0, -10, 0.86))
end

local function gameplay(session, stage)
	local zone = currentZone(session)
	local objective = Rules.currentObjective(session.state)
	setDisplay(session, objective.prompt, zone.name)
	evidenceProps(session)

	if objective.interactions then
		local devices = {}
		local function trackNextRecord()
			for recordIndex in ipairs(objective.interactions) do
				local device = devices[recordIndex]
				if device then
					setWaypoint(session, device.Position, device.Name)
					return
				end
			end
		end
		for index, id in objective.interactions do
			devices[index] = preparePrompt(session, session.state.mission.evidence[index].title, "Copy record",
				localPoint(session, zone, (index - 2) * 7, 7 + index * 3, 1.45), function()
					local accepted, finished = Rules.recordObjectiveInteraction(session.state, objective.id, id)
					if accepted and not finished then
						devices[index]:Destroy()
						devices[index] = nil
						local copied = 0
						for _ in session.state.interactions do
							copied += 1
						end
						setDisplay(session, ("%s · %d/%d"):format(objective.prompt, copied, #objective.interactions), zone.name)
						trackNextRecord()
					elseif finished then
						save(session)
						showStage(session)
					end
				end, promptVisual(session, zone, "CampaignFilingCabinet", (index - 2) * 7, 7 + index * 3, 0.7))
		end
		trackNextRecord()
	elseif objective.kind == "escort" then
		escortObjective(session, stage, objective, zone)
	elseif objective.kind == "defend" or objective.kind == "survive" then
		encounter(session, stage, objective, zone)
	else
		local action = if objective.kind == "collect" then "Recover"
			elseif objective.kind == "dialogue" then "Speak"
			elseif objective.kind == "interact" then "Operate"
			else "Regroup"
		local forward = zone.forwardSize / 2 - 8
		local position = localPoint(session, zone, 0, forward, if objective.kind == "collect" then 0.36 else 1.15)
		local device = preparePrompt(session, objective.prompt, action, position, function()
			objectiveComplete(session, objective)
		end, promptVisual(session, zone, Models.forObjective(session.state.mission.id,
			session.state.checkpoint.objectiveIndex + 1), 0, forward, 0.8))
		setWaypoint(session, device.Position, zone.name)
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
				localPoint(session, currentZone(session), 0, 13, 1.15), function(player)
					if Campaign.start(player, summary.nextMission, state.checkpoint.difficulty) then
						session.spawnNext(player)
					end
				end)
		end
	end
	if state.phase ~= "Gameplay" then
		setWaypoint(session, nil, nil)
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
		origin = Vector3.new(slot * Layouts.SlotSpacing, 0, 2800),
		layout = Layouts.get(state.mission.number),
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
	recoverFallenPlayer(session)
	save(session)
	showStage(session)
	return true
end

function Campaign.getSpawn(player)
	local session = sessions[player]
	if not session then
		return nil
	end
	local zone = currentZone(session)
	return World.frame(session.origin, zone, 0, -zone.forwardSize / 2 + 6.5, 3.5)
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
	releaseCamera(session)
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
	setWaypoint(session, nil, nil)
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
