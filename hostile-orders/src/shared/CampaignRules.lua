local Catalog = require(if script then script.Parent.CampaignCatalog else "./CampaignCatalog")

local Rules = {}
local VERSION = 1
local failReasons = {
	playerDefeated = true,
	objectiveFailed = true,
	essentialCompanionLost = true,
}

function Rules.newProgress()
	return {
		version = VERSION,
		unlockedMission = 1,
		difficulty = "Operator",
		completed = {},
		evidence = {},
		rewards = {},
	}
end

function Rules.isProgress(progress)
	return type(progress) == "table"
		and progress.version == VERSION
		and type(progress.unlockedMission) == "number"
		and Catalog.Missions[progress.unlockedMission] ~= nil
		and Catalog.Difficulties[progress.difficulty] ~= nil
		and type(progress.completed) == "table"
		and type(progress.evidence) == "table"
		and type(progress.rewards) == "table"
end

local function copyCheckpoint(checkpoint)
	local copy = table.clone(checkpoint)
	copy.evidence = table.clone(checkpoint.evidence)
	return copy
end

local function setPhase(state)
	local checkpoint = state.checkpoint
	local nextObjective = state.mission.objectives[checkpoint.objectiveIndex + 1]
	if checkpoint.endingFinished then
		state.phase = "Debrief"
	elseif not checkpoint.openingFinished then
		state.phase = "Opening"
	elseif nextObjective and nextObjective.kind ~= "ending" then
		state.phase = "Gameplay"
	else
		state.phase = "Ending"
	end
end

local function restoreState(progress, mission, checkpoint, replay)
	local state = {
		progress = progress,
		mission = mission,
		checkpoint = copyCheckpoint(checkpoint),
		replay = replay,
		evidence = table.clone(checkpoint.evidence),
		interactions = {},
	}
	setPhase(state)
	return state
end

local function saveCheckpoint(state)
	if not state.replay then
		state.progress.checkpoint = copyCheckpoint(state.checkpoint)
	end
end

function Rules.start(progress, missionNumber, difficulty, options)
	if not Rules.isProgress(progress) then
		return nil, "invalidProgress"
	end
	local mission = Catalog.Missions[missionNumber]
	if not mission or missionNumber > progress.unlockedMission then
		return nil, "missionLocked"
	end
	difficulty = difficulty or progress.difficulty
	if not Catalog.Difficulties[difficulty] then
		return nil, "invalidDifficulty"
	end

	options = options or {}
	local replay = options.replay == true
	local previous = progress.checkpoint
	if not replay and previous and not previous.endingFinished and options.replace ~= true then
		return nil, "activeCampaign"
	end

	local checkpoint = {
		id = mission.checkpoints[1],
		missionNumber = missionNumber,
		objectiveIndex = 0,
		difficulty = difficulty,
		lowestDifficulty = difficulty,
		openingFinished = false,
		endingFinished = false,
		evidence = {},
	}
	local state = restoreState(progress, mission, checkpoint, replay)
	progress.difficulty = difficulty
	saveCheckpoint(state)
	return state
end

function Rules.resume(progress)
	if not Rules.isProgress(progress) then
		return nil, "invalidProgress"
	end
	local checkpoint = progress.checkpoint
	if type(checkpoint) ~= "table" then
		return nil, "noCheckpoint"
	end
	local mission = Catalog.Missions[checkpoint.missionNumber]
	local index = checkpoint.objectiveIndex
	if not mission or checkpoint.missionNumber > progress.unlockedMission
		or type(index) ~= "number" or mission.checkpoints[index + 1] ~= checkpoint.id
		or checkpoint.id == nil or not Catalog.Difficulties[checkpoint.difficulty]
		or not Catalog.Difficulties[checkpoint.lowestDifficulty] or type(checkpoint.evidence) ~= "table"
		or type(checkpoint.openingFinished) ~= "boolean" or type(checkpoint.endingFinished) ~= "boolean"
		or (not checkpoint.openingFinished and index ~= 0)
		or (checkpoint.endingFinished and index ~= #mission.objectives)
	then
		return nil, "invalidCheckpoint"
	end
	return restoreState(progress, mission, checkpoint, false)
end

function Rules.currentObjective(state)
	if state.phase == "Gameplay" then
		return state.mission.objectives[state.checkpoint.objectiveIndex + 1]
	end
	return nil
end

function Rules.collectEvidence(state, evidenceId)
	if state.phase ~= "Gameplay" or state.evidence[evidenceId] then
		return false
	end
	for _, evidence in state.mission.evidence do
		if evidenceId == evidence.id then
			state.evidence[evidenceId] = true
			return true
		end
	end
	return false
end

local function advanceObjective(state)
	local checkpoint = state.checkpoint
	checkpoint.objectiveIndex += 1
	checkpoint.id = state.mission.checkpoints[checkpoint.objectiveIndex + 1]
	checkpoint.evidence = table.clone(state.evidence)
	for evidenceId in state.evidence do
		state.progress.evidence[evidenceId] = true
	end
	state.interactions = {}
	saveCheckpoint(state)
	setPhase(state)
end

function Rules.completeObjective(state, objectiveId)
	local objective = Rules.currentObjective(state)
	if not objective or objective.id ~= objectiveId or objective.interactions then
		return false
	end
	advanceObjective(state)
	return true
end

function Rules.recordObjectiveInteraction(state, objectiveId, interactionId)
	local objective = Rules.currentObjective(state)
	if not objective or objective.id ~= objectiveId or not objective.interactions
		or not table.find(objective.interactions, interactionId) or state.interactions[interactionId]
	then
		return false, false
	end

	state.interactions[interactionId] = true
	for _, required in objective.interactions do
		if not state.interactions[required] then
			return true, false
		end
	end
	advanceObjective(state)
	return true, true
end

function Rules.finishCinematic(state, phase)
	if state.phase ~= phase then
		return false
	end
	local checkpoint = state.checkpoint
	if phase == "Opening" then
		checkpoint.openingFinished = true
	elseif phase == "Ending" then
		local nextObjective = state.mission.objectives[checkpoint.objectiveIndex + 1]
		if nextObjective and nextObjective.kind == "ending" then
			advanceObjective(state)
		end
		checkpoint.endingFinished = true
		local progress = state.progress
		local mission = state.mission
		progress.unlockedMission = math.min(#Catalog.Missions, math.max(progress.unlockedMission, mission.number + 1))
		local completions = progress.completed[mission.id] or {}
		completions[checkpoint.lowestDifficulty] = true
		progress.completed[mission.id] = completions
		for _, rewardId in mission.rewards do
			progress.rewards[rewardId] = true
		end
	else
		return false
	end
	saveCheckpoint(state)
	setPhase(state)
	return true
end

function Rules.setDifficulty(state, difficulty)
	local settings = Catalog.Difficulties[difficulty]
	if not settings or state.phase == "Debrief" then
		return false
	end
	local checkpoint = state.checkpoint
	checkpoint.difficulty = difficulty
	if settings.level < Catalog.Difficulties[checkpoint.lowestDifficulty].level then
		checkpoint.lowestDifficulty = difficulty
	end
	state.progress.difficulty = difficulty
	saveCheckpoint(state)
	return true
end

function Rules.fail(state, reason)
	if state.phase ~= "Gameplay" or not failReasons[reason] then
		return false
	end
	state.failure = reason
	state.phase = "Failed"
	return true
end

function Rules.retry(state)
	if state.phase == "Debrief" then
		return false
	end
	state.evidence = table.clone(state.checkpoint.evidence)
	state.interactions = {}
	state.failure = nil
	setPhase(state)
	return true
end

function Rules.debrief(state)
	if state.phase ~= "Debrief" then
		return nil
	end
	local evidence = {}
	for _, item in state.mission.evidence do
		if state.checkpoint.evidence[item.id] then
			table.insert(evidence, item)
		end
	end
	return {
		missionId = state.mission.id,
		difficulty = state.checkpoint.lowestDifficulty,
		outcome = state.mission.outcome,
		evidence = evidence,
		nextMission = if state.mission.number < #Catalog.Missions then state.mission.number + 1 else nil,
	}
end

return table.freeze(Rules)
