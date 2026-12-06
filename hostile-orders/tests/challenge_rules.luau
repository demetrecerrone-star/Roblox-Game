local Arsenal = require("../src/shared/Arsenal")
local Progression = require("../src/shared/Progression")

local daySeconds = 86400
local monday = (4 + 7 * 2800) * daySeconds
local weekSeconds = 7 * daySeconds
local profile = Progression.reconcile(nil)
local starterCategories = {}
for _, weapon in ipairs(Arsenal.Weapons) do
	if weapon.unlockRank == 1 then
		starterCategories[weapon.category] = weapon.id
	end
end
local general = { matches = true, wins = true, assists = true, kills = true }
local rotationCoverage = { daily = {}, weekly = {} }

for offset = 0, daySeconds * 70, daySeconds do
	local now = monday + offset + 12
	local challenges = Progression.getChallenges(profile, now)
	local count, seen = { daily = 0, weekly = 0 }, { daily = {}, weekly = {} }
	assert(#challenges == 8)
	for _, challenge in ipairs(challenges) do
		local cadence, stat = challenge.cadence, challenge.stat
		count[cadence] += 1
		assert(not seen[cadence][stat], "duplicate challenge objective in the same cadence")
		seen[cadence][stat] = true
		rotationCoverage[cadence][stat] = true
		assert(starterCategories[stat] or general[stat], "rank-one player cannot enter this challenge")
		assert(challenge.startsAt <= now and now < challenge.resetsAt)
		assert(challenge.progress == 0 and not challenge.claimed)
		if cadence == "daily" then
			assert(challenge.resetsAt - challenge.startsAt == daySeconds)
			assert(challenge.startsAt % daySeconds == 0 and challenge.xp >= 300 and challenge.xp <= 750)
		else
			assert(challenge.resetsAt - challenge.startsAt == weekSeconds)
			assert((challenge.startsAt + 3 * daySeconds) % weekSeconds == 0)
			assert(challenge.xp >= 1000 and challenge.xp <= 2500)
		end
	end
	assert(count.daily == 3 and count.weekly == 5)
end
for _, coverage in pairs(rotationCoverage) do
	for category in pairs(starterCategories) do
		assert(coverage[category], "starter category absent from rotation")
	end
	for stat in pairs(general) do
		assert(coverage[stat], "general objective absent from rotation")
	end
end

local function byId(challenges)
	local result = {}
	for _, challenge in ipairs(challenges) do
		result[challenge.id] = challenge
	end
	return result
end

local function ids(profileData, time)
	local result = {}
	for index, challenge in ipairs(Progression.getChallenges(profileData, time)) do
		result[index] = challenge.id
	end
	return result
end

local beforeMonday, afterMonday = ids(profile, monday - 1), ids(profile, monday)
local beforeTuesday, afterTuesday = ids(profile, monday + daySeconds - 1), ids(profile, monday + daySeconds)
for rank = 1, 8 do
	assert(beforeMonday[rank] ~= afterMonday[rank], "Monday UTC did not reset both cadences")
	if rank <= 3 then
		assert(beforeTuesday[rank] ~= afterTuesday[rank], "daily did not reset")
	else
		assert(beforeTuesday[rank] == afterTuesday[rank], "weekly reset on Tuesday")
	end
end

-- Users with v9 challenge progress or claims retain those exact active IDs.
local legacyOrder = { "matches", "victories", "assists", "eliminations", "assault", "vanguard", "support", "recon" }
local legacyDay = math.floor(monday / daySeconds)
local legacyWeek = math.floor((legacyDay + 3) / 7)
local legacyDailyId = string.format("challenge.daily.%d.%s", legacyDay, legacyOrder[legacyDay % #legacyOrder + 1])
local legacyWeeklyId = string.format("challenge.weekly.%d.%s", legacyWeek, legacyOrder[legacyWeek % #legacyOrder + 1])
local migrated = Progression.reconcile({
	schemaVersion = 1,
	challengeProgress = { [legacyDailyId] = 100, [legacyWeeklyId] = 4 },
	claimedRewardIds = { [legacyWeeklyId] = true, ["cosmetic.zombies.quarantine_zero.calling_card"] = true },
})
local legacy = byId(Progression.getChallenges(migrated, monday))
assert(legacy[legacyDailyId].progress == legacy[legacyDailyId].target, "legacy progress was regenerated")
assert(legacy[legacyWeeklyId].progress == 4 and legacy[legacyWeeklyId].claimed, "legacy claim was lost")
local claimed, xp = Progression.claimChallenge(migrated, legacyDailyId, monday)
assert(claimed and xp == legacy[legacyDailyId].xp)
assert(not Progression.claimChallenge(migrated, legacyDailyId, monday))
local nextDay = byId(Progression.getChallenges(migrated, monday + daySeconds))
assert(nextDay[legacyDailyId] == nil and nextDay[legacyWeeklyId].claimed)
assert(not Progression.claimChallenge(migrated, legacyDailyId, monday + daySeconds))
local nextWeek = byId(Progression.getChallenges(migrated, monday + weekSeconds))
assert(nextWeek[legacyWeeklyId] == nil)

local weaponEvents = {}
local stats = { kills = 0, matches = 1, wins = 1, assists = 9 }
for category, id in pairs(starterCategories) do
	weaponEvents[id] = { kills = 6, used = true }
	stats[category] = 6
	stats.kills += 6
end
local tuesday = monday + daySeconds
local delayed = Progression.reconcile(nil)
local function award(id, finishedAt, appliedAt, outcome)
	return Progression.awardMatch(delayed, id, {
		outcome = outcome or "win",
		finishedAt = finishedAt,
		kills = stats.kills,
		assists = stats.assists,
		weapons = weaponEvents,
	}, appliedAt)
end
assert(award("near-tuesday-still-weekly", tuesday - 1, tuesday + 1))
for _, row in ipairs(Progression.getChallenges(delayed, tuesday + 1)) do
	local expected = if row.cadence == "weekly" then math.min(row.target, stats[row.stat]) else 0
	assert(row.progress == expected, "delayed older-day award credited wrong challenge window")
end
assert(award("abandoned-does-not-count", tuesday + 2, tuesday + 2, "abandoned"))
for _, row in ipairs(Progression.getChallenges(delayed, tuesday + 2)) do
	local expected = if row.cadence == "weekly" then math.min(row.target, stats[row.stat]) else 0
	assert(row.progress == expected, "abandoned match advanced a challenge")
end
assert(not award("near-tuesday-still-weekly", tuesday - 1, tuesday + 3), "replayed match advanced a challenge")
assert(award("finish-exactly-midnight", tuesday, tuesday + 4))
for _, row in ipairs(Progression.getChallenges(delayed, tuesday + 4)) do
	local expected = if row.cadence == "weekly" then stats[row.stat] * 2 else stats[row.stat]
	assert(row.progress == math.min(row.target, expected), "midnight award failed to enter new day")
end
assert(award("expired-week-still-rank-reward", monday + weekSeconds - 1, monday + weekSeconds + 1))
for _, row in ipairs(Progression.getChallenges(delayed, monday + weekSeconds + 1)) do
	assert(row.progress == 0, "older-week result advanced new challenges")
end
assert(delayed.lifetimeStats.kills == stats.kills * 4, "clock rollover suppressed rank statistics")

local noUse = Progression.reconcile(nil)
local completed, reward = Progression.awardMatch(noUse, "only-booleans", {
	outcome = "loss",
	weapons = { ["weapon.ar.01"] = { used = "truthy" }, ["weapon.smg.01"] = { used = true } },
}, monday)
assert(completed and reward.weaponXP["weapon.ar.01"] == nil, "malformed use flag earned weapon XP")
assert(reward.weaponXP["weapon.smg.01"] == 100, "actual weapon participation did not earn completion XP")
assert(not Progression.awardMatch(noUse, "malformed-time", { outcome = "loss", finishedAt = false }, monday))
assert(noUse.matchReceipts["malformed-time"] == nil, "malformed result created a receipt")
print("Passed Hostile Orders challenge rotations, UTC boundaries, v9 continuity, and match reward eligibility")
