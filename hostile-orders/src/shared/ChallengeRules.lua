local ChallengeRules = {}
local daySeconds = 86400
local weekSeconds = 7 * daySeconds

local templates = {
	matches = { name = "Complete matches", stat = "matches", dailyTarget = 2, weeklyTarget = 10, dailyXP = 450, weeklyXP = 1500 },
	victories = { name = "Win matches", stat = "wins", dailyTarget = 2, weeklyTarget = 8, dailyXP = 550, weeklyXP = 2000 },
	assists = { name = "Earn assists", stat = "assists", dailyTarget = 8, weeklyTarget = 35, dailyXP = 600, weeklyXP = 1750 },
	eliminations = { name = "Earn eliminations", stat = "kills", dailyTarget = 15, weeklyTarget = 70, dailyXP = 500, weeklyXP = 1500 },
	assault = { name = "Earn assault rifle eliminations", stat = "ar", dailyTarget = 10, weeklyTarget = 40, dailyXP = 450, weeklyXP = 1500 },
	vanguard = { name = "Earn submachine gun eliminations", stat = "smg", dailyTarget = 10, weeklyTarget = 40, dailyXP = 450, weeklyXP = 1500 },
	enforcer = { name = "Earn shotgun eliminations", stat = "shotgun", dailyTarget = 8, weeklyTarget = 35, dailyXP = 500, weeklyXP = 1750 },
	support = { name = "Earn light machine gun eliminations", stat = "lmg", dailyTarget = 10, weeklyTarget = 40, dailyXP = 500, weeklyXP = 1500 },
	recon = { name = "Earn sniper rifle eliminations", stat = "sniper", dailyTarget = 8, weeklyTarget = 35, dailyXP = 650, weeklyXP = 2000 },
	sidearm = { name = "Earn pistol eliminations", stat = "pistol", dailyTarget = 6, weeklyTarget = 25, dailyXP = 600, weeklyXP = 1800 },
	melee = { name = "Earn melee eliminations", stat = "melee", dailyTarget = 5, weeklyTarget = 20, dailyXP = 650, weeklyXP = 2000 },
}
local legacyRotation = { "matches", "victories", "assists", "eliminations", "assault", "vanguard", "support", "recon" }
local general = { "matches", "victories", "assists", "eliminations" }
local starterCategories = { "assault", "vanguard", "enforcer", "support", "recon", "sidearm", "melee" }

local function rotations(cycle, weekly)
	if weekly then
		local start = cycle * 3
		return {
			general[start % #general + 1],
			general[(start + 1) % #general + 1],
			starterCategories[start % #starterCategories + 1],
			starterCategories[(start + 1) % #starterCategories + 1],
			starterCategories[(start + 2) % #starterCategories + 1],
		}
	end
	return {
		general[cycle % #general + 1],
		starterCategories[cycle % #starterCategories + 1],
		starterCategories[(cycle + 3) % #starterCategories + 1],
	}
end

local function selected(profile, prefix, cycle, weekly)
	local legacy = {}
	local retainLegacy = false
	for index = 1, weekly and 5 or 3 do
		local key = legacyRotation[(cycle + (index - 1) * 3) % #legacyRotation + 1]
		local id = prefix .. key
		legacy[index] = { id = id, key = key }
		if profile.challengeProgress[id] ~= nil or profile.claimedRewardIds[id] == true then
			retainLegacy = true
		end
	end
	if retainLegacy then
		return legacy
	end

	local choices = {}
	for index, key in ipairs(rotations(cycle, weekly)) do
		choices[index] = { id = prefix .. "v2." .. key, key = key }
	end
	return choices
end

local function count(value, maximum)
	if type(value) ~= "number" or value ~= value or value == math.huge or value == -math.huge then
		return 0
	end
	return math.clamp(math.floor(value), 0, maximum)
end

function ChallengeRules.list(profile, now)
	local day = math.floor(now / daySeconds)
	-- Unix day zero is Thursday. Start weekly periods at Monday 00:00 UTC.
	local week = math.floor((day + 3) / 7)
	local challenges = {}
	for _, weekly in ipairs({ false, true }) do
		local cycle = weekly and week or day
		local startsAt = weekly and (week * 7 - 3) * daySeconds or day * daySeconds
		local resetsAt = startsAt + (weekly and weekSeconds or daySeconds)
		local cadence = weekly and "weekly" or "daily"
		local prefix = string.format("challenge.%s.%d.", cadence, cycle)
		for _, choice in ipairs(selected(profile, prefix, cycle, weekly)) do
			local template = templates[choice.key]
			local target = weekly and template.weeklyTarget or template.dailyTarget
			challenges[#challenges + 1] = {
				id = choice.id,
				name = template.name,
				stat = template.stat,
				target = target,
				xp = weekly and template.weeklyXP or template.dailyXP,
				cadence = cadence,
				startsAt = startsAt,
				resetsAt = resetsAt,
				progress = count(profile.challengeProgress[choice.id], target),
				claimed = profile.claimedRewardIds[choice.id] == true,
			}
		end
	end
	return challenges
end

function ChallengeRules.creditMatch(profile, totals, finishedAt, now)
	local progress = {}
	local claims = {}
	for _, challenge in ipairs(ChallengeRules.list(profile, now)) do
		local contribution = 0
		if finishedAt >= challenge.startsAt and finishedAt < challenge.resetsAt then
			contribution = count(totals[challenge.stat], challenge.target)
		end
		progress[challenge.id] = math.min(challenge.target, challenge.progress + contribution)
		if challenge.claimed then
			claims[challenge.id] = true
		end
	end
	for id, claimed in pairs(profile.claimedRewardIds) do
		if type(id) ~= "string" or string.sub(id, 1, 10) ~= "challenge." then
			claims[id] = claimed
		end
	end
	profile.challengeProgress = progress
	profile.claimedRewardIds = claims
end

function ChallengeRules.claim(profile, id, now)
	for _, challenge in ipairs(ChallengeRules.list(profile, now)) do
		if id == challenge.id then
			if challenge.claimed then
				return false, "Challenge reward already claimed."
			elseif challenge.progress < challenge.target then
				return false, "Challenge is incomplete."
			end
			profile.claimedRewardIds[id] = true
			return true, challenge.xp
		end
	end
	return false, "Challenge has expired."
end

return table.freeze(ChallengeRules)
