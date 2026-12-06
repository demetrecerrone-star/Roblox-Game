local Progression = require("../src/shared/Progression")
local Arsenal = require("../src/shared/Arsenal")

local day = 86400
local now = (4 + 7 * 2800) * day
local chosen = Arsenal.getWeapon("weapon.ar.01")
local second = Arsenal.getWeapon("weapon.pistol.01")
local oldCosmetic = "cosmetic.operator.milestone.10"
local profile = assert(Progression.reconcile({
	schemaVersion = 1,
	playerRank = 9,
	rankXP = 890,
	weaponProgressById = {
		[chosen.id] = { level = 1, xp = 249 },
		[second.id] = { level = 30, xp = 0 },
	},
	masteryById = { [chosen.id] = { kills = 49, roleEvents = 0, zombiesKills = 7 } },
}))
assert(not profile.ownedCosmetics[oldCosmetic])

local objectives = Progression.getChallenges(profile, now)
local challenge = objectives[1]
assert(challenge.id and challenge.target > 0)
profile.challengeProgress[challenge.id] = challenge.target - 1
local award = {
	outcome = "win", kills = 8, assists = 3, deaths = 4, finishedAt = now,
	weapons = {
		[chosen.id] = { kills = 7, assists = 2, used = true },
		[second.id] = { kills = 1, assists = 1, used = true },
	},
}
local ok, result = Progression.awardMatch(profile, "m1", award, now)
assert(ok and result.matchId == "m1" and result.outcome == "win" and result.playerXP == 1350)
assert(result.kills == 8 and result.assists == 3 and result.deaths == 4)
assert(result.breakdown.eliminationXP == 800 and result.breakdown.assistXP == 150)
assert(result.breakdown.completionXP == 250 and result.breakdown.victoryXP == 150 and result.breakdown.drawXP == 0)
assert(result.rankBefore.rank == 9 and result.rankBefore.xp == 890 and result.rankBefore.xpRequired == 900)
assert(result.rankAfter.rank == 11 and result.rankAfter.xp == 390 and result.rankAfter.xpRequired == 1000)
assert(result.appliedPlayerXP == result.playerXP and profile.playerRank == result.rankAfter.rank)
assert(#result.weapons == 2 and result.weapons[1].id == chosen.id and result.weapons[2].id == second.id)
local primary = result.weapons[1]
assert(primary.xp == 900 and result.weaponXP[chosen.id] == 900)
assert(primary.eliminationXP == 700 and primary.assistXP == 100 and primary.completionXP == 100)
assert(primary.levelBefore == 1 and primary.xpBefore == 249 and primary.levelAfter == 4 and primary.xpAfter == 324)
assert(primary.appliedXP == 900)
local capped = result.weapons[2]
assert(capped.xp == 250 and capped.levelBefore == 30 and capped.levelAfter == 30 and capped.appliedXP == 0)

local unlocks = {}
local attachmentCount = 0
for _, unlock in ipairs(result.unlocks) do
	assert(not unlocks[unlock.id] and #unlock.name > 0)
	unlocks[unlock.id] = unlock
	if unlock.kind == "attachment" then
		assert(unlock.weaponId == chosen.id and unlock.attachmentId)
		attachmentCount += 1
	end
end
assert(unlocks["weapon.launcher.01"].kind == "weapon")
assert(unlocks["perk.parkour"].kind == "perk")
assert(unlocks[oldCosmetic].kind == "cosmetic" and unlocks[oldCosmetic].name == "Patrol Gloves")
assert(unlocks["camouflage.bronze." .. chosen.id].kind == "camouflage")
assert(attachmentCount > 0 and not unlocks["feature.custom-classes"] and not unlocks[second.id])

local seenChallenge = false
for _, row in ipairs(result.challenges) do
	assert(row.before <= row.after and row.after <= row.target)
	if row.id == challenge.id then
		assert(row.before == challenge.target - 1 and row.after == challenge.target and row.completed, "new challenge completion missing")
		seenChallenge = true
		assert(not profile.claimedRewardIds[row.id], "match receipt claimed challenge XP prematurely")
	end
end
assert(seenChallenge and not Progression.awardMatch(profile, "m1", award, now))
local stillCompleted, draw = Progression.awardMatch(profile, "m2", { outcome = "draw" }, now)
assert(stillCompleted and draw.playerXP == 325 and draw.breakdown.drawXP == 75 and draw.breakdown.victoryXP == 0)
assert(#draw.unlocks == 0 and #draw.weapons == 0, "old unlocks were advertised as new")
for _, row in ipairs(draw.challenges) do
	assert(not row.completed or row.before < row.target, "previous completion was reported twice")
end

local atMax = assert(Progression.reconcile({ schemaVersion = 1, playerRank = 100 }))
local full, cappedPlayer = Progression.awardMatch(atMax, "max", { outcome = "abandoned", kills = 2, assists = 1 }, now + day)
assert(full and cappedPlayer.playerXP == 250 and cappedPlayer.appliedPlayerXP == 0)
assert(cappedPlayer.breakdown.completionXP == 0 and cappedPlayer.breakdown.victoryXP == 0 and cappedPlayer.breakdown.drawXP == 0)
assert(cappedPlayer.rankBefore.xpRequired == 0 and cappedPlayer.rankAfter.xpRequired == 0)
print("Passed exact match receipt XP, rank and weapon transitions, new unlocks, challenge deltas, caps and duplicate prevention")
