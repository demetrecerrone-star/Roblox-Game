local Catalog = require("../src/shared/CampaignCatalog")
local Rules = require("../src/shared/CampaignRules")

assert(#Catalog.Missions == 12)
assert(Catalog.Difficulties.Recruit.damage == 0.65 and Catalog.Difficulties.Operator.damage == 1)
assert(Catalog.Difficulties.Veteran.damage == 1.35 and Catalog.Difficulties.Hardcore.damage == 1.65)

local profile = Rules.newProgress()
assert(Rules.start(profile, 2) == nil)
assert(Rules.start(profile, 1, "Invalid") == nil)

for number, mission in Catalog.Missions do
	assert(mission.number == number and #mission.objectives == 4 and #mission.evidence == 3)
	assert(#mission.opening >= 3 and #mission.ending >= 3)
	assert(mission.checkpoints[1] == ("M%d-00"):format(number))
	assert(mission.checkpoints[5] == ("M%d-04"):format(number))
	local state = assert(Rules.start(profile, number, "Operator"))
	assert(state.phase == "Opening" and Rules.currentObjective(state) == nil)
	assert(Rules.start(profile, number, "Operator") == nil)
	assert(Rules.finishCinematic(state, "Opening"))
	assert(not Rules.finishCinematic(state, "Opening"))
	assert(Rules.resume(profile).phase == "Gameplay")
	assert(not Rules.collectEvidence(state, "other-mission"))
	assert(not Rules.completeObjective(state, mission.objectives[2].id))

	local evidence = mission.evidence[1].id
	assert(Rules.collectEvidence(state, evidence))
	assert(not Rules.collectEvidence(state, evidence))
	assert(Rules.fail(state, "playerDefeated"))
	assert(state.phase == "Failed" and not Rules.completeObjective(state, mission.objectives[1].id))
	assert(Rules.retry(state))
	assert(not state.evidence[evidence] and not profile.evidence[evidence])
	assert(Rules.collectEvidence(state, evidence))

	for index, objective in mission.objectives do
		if objective.kind == "ending" then
			assert(state.phase == "Ending" and not Rules.completeObjective(state, objective.id))
			break
		end
		assert(Rules.currentObjective(state).id == objective.id)
		if objective.interactions then
			assert(not Rules.completeObjective(state, objective.id))
			assert(not Rules.recordObjectiveInteraction(state, objective.id, "irrelevant"))
			local accepted, finished = Rules.recordObjectiveInteraction(state, objective.id, objective.interactions[1])
			assert(accepted and not finished)
			assert(not Rules.recordObjectiveInteraction(state, objective.id, objective.interactions[1]))
			assert(Rules.fail(state, "objectiveFailed") and Rules.retry(state))
			assert(Rules.collectEvidence(state, evidence))
			for interactionIndex, interactionId in objective.interactions do
				accepted, finished = Rules.recordObjectiveInteraction(state, objective.id, interactionId)
				assert(accepted and finished == (interactionIndex == #objective.interactions))
			end
		else
			assert(Rules.completeObjective(state, objective.id))
		end
		assert(state.checkpoint.id == mission.checkpoints[index + 1])
		assert(profile.evidence[evidence])
	end

	assert(state.phase == "Ending" and Rules.resume(profile).phase == "Ending")
	assert(Rules.finishCinematic(state, "Ending"))
	assert(not Rules.finishCinematic(state, "Ending"))
	assert(state.phase == "Debrief" and profile.completed[mission.id].Operator)
	assert(profile.checkpoint.id == mission.checkpoints[5])
	assert(Rules.resume(profile).phase == "Debrief")
	assert(Rules.debrief(state).evidence[1].id == evidence)
	assert(profile.unlockedMission == math.min(12, number + 1))
end

assert(profile.rewards["calling_card.contract_day"])
assert(profile.rewards["emblem.hostile_orders_completion"])
assert(profile.rewards["cosmetic.hostile_orders_completion"])
assert(Catalog.Missions[12].ending[5].scene == "Epilogue")

local mainCheckpoint = profile.checkpoint
local replay = assert(Rules.start(profile, 1, "Veteran", { replay = true }))
assert(Rules.finishCinematic(replay, "Opening"))
assert(Rules.setDifficulty(replay, "Recruit") and Rules.setDifficulty(replay, "Hardcore"))
for _, objective in Catalog.Missions[1].objectives do
	assert(Rules.completeObjective(replay, objective.id))
end
assert(Rules.finishCinematic(replay, "Ending"))
assert(profile.completed.M1.Recruit and profile.completed.M1.Operator and not profile.completed.M1.Hardcore)
assert(profile.checkpoint == mainCheckpoint)
local saved = table.clone(profile)
saved.checkpoint = table.clone(profile.checkpoint)
saved.checkpoint.id = "M1-00"
assert(Rules.resume(saved) == nil)

print("Campaign passed all 12 mission transitions, difficulty, checkpoint, retry, evidence, replay and cosmetic checks.")
