local Arsenal = require(if script then script.Parent.Arsenal else "./Arsenal")
local Zombies = require(if script then script.Parent.ZombiesCatalog else "./ZombiesCatalog")

local Progression = {
	SchemaVersion = 1,
	MaximumRank = 100,
	MaximumPrestige = 10,
	MaximumWeaponLevel = 30,
	CustomClassRank = 5,
	CustomClassCount = 5,
}

local receiptLifetime = 86400
local standard = "mode.tdm.standard"
local prestigeTitles = {
	"Iron Recruit", "Field Veteran", "Vanguard", "Sentinel", "Black Harbor",
	"Iron Command", "Ghost Division", "Sovereign", "High Command", "Hostile Elite",
}
Progression.PrestigeTitles = table.freeze(prestigeTitles)

local operatorIds = {
	["faction.rookwell"] = { "operator.mason", "operator.vega", "operator.bishop", "operator.hale", "operator.cross" },
	["faction.harrow"] = { "operator.graves", "operator.sable", "operator.slate", "operator.nyx", "operator.flint" },
}

function Progression.getOperator(profile, factionId)
	local factionOperators = operatorIds[factionId]
	if not factionOperators then
		return nil
	end
	local selected = profile and profile.selectedOperatorsByFaction[factionId]
	return if selected and table.find(factionOperators, selected) then selected else factionOperators[1]
end

function Progression.selectOperator(profile, factionId, operatorId)
	local factionOperators = operatorIds[factionId]
	if not factionOperators or not table.find(factionOperators, operatorId) or not profile.unlockedIds[operatorId] then
		return false
	end
	profile.selectedOperatorsByFaction[factionId] = operatorId
	return true
end

local function count(value, maximum)
	if type(value) ~= "number" or value ~= value or value == math.huge or value == -math.huge then
		return 0
	end
	return math.clamp(math.floor(value), 0, maximum or 9007199254740991)
end

function Progression.newProfile()
	return {
		schemaVersion = Progression.SchemaVersion,
		playerRank = 1,
		rankXP = 0,
		prestige = 0,
		unlockedIds = {},
		weaponProgressById = {},
		masteryById = {},
		customLoadouts = {},
		selectedOperatorsByFaction = { ["faction.rookwell"] = "operator.mason", ["faction.harrow"] = "operator.graves" },
		ownedCosmetics = {},
		equippedCosmetics = {},
		challengeProgress = {},
		claimedRewardIds = {},
		matchReceipts = {},
		zombiesReceipts = {},
		lifetimeStats = { kills = 0, deaths = 0, assists = 0, matches = 0, wins = 0, draws = 0 },
		zombiesRank = 1,
		zombiesXP = 0,
		zombiesRecords = {},
		campaignProgress = {},
		settings = {},
	}
end

function Progression.rankXPRequired(rank)
	return rank < Progression.MaximumRank and 500 + 50 * (rank - 1) or 0
end

function Progression.weaponXPRequired(level)
	return level < Progression.MaximumWeaponLevel and 250 + 25 * (level - 1) or 0
end

local function unlockRankItems(profile)
	for _, catalog in ipairs({ Arsenal.Weapons, Arsenal.Perks, Arsenal.Equipment }) do
		for _, item in ipairs(catalog) do
			if profile.playerRank >= item.unlockRank then
				profile.unlockedIds[item.id] = true
			end
		end
	end
	if profile.playerRank >= Progression.CustomClassRank then
		profile.unlockedIds["feature.custom-classes"] = true
	end
	for level = 10, profile.playerRank, 10 do
		profile.ownedCosmetics[string.format("cosmetic.operator.milestone.%02d", level)] = true
	end
	for _, factionOperators in pairs(operatorIds) do
		for _, id in ipairs(factionOperators) do
			profile.unlockedIds[id] = true
		end
	end
end

local function advance(level, xp, added, required, cap)
	xp += added
	while level < cap and xp >= required(level) do
		xp -= required(level)
		level += 1
	end
	return level, level == cap and 0 or xp
end

function Progression.reconcile(stored)
	if stored ~= nil and type(stored) ~= "table" then
		return nil, "The saved profile could not be read."
	end
	if stored and stored.schemaVersion ~= nil and stored.schemaVersion ~= Progression.SchemaVersion then
		return nil, "The saved profile uses an unsupported version."
	end

	local profile = Progression.newProfile()
	for key, default in pairs(profile) do
		if stored and key ~= "schemaVersion" and type(stored[key]) == type(default) then
			profile[key] = stored[key]
		end
	end
	profile.playerRank = math.max(1, count(profile.playerRank, Progression.MaximumRank))
	profile.rankXP = count(profile.rankXP, 292050)
	profile.playerRank, profile.rankXP =
		advance(profile.playerRank, profile.rankXP, 0, Progression.rankXPRequired, Progression.MaximumRank)
	profile.prestige = count(profile.prestige, Progression.MaximumPrestige)
	profile.zombiesRank = math.max(1, count(profile.zombiesRank, Progression.MaximumRank))
	profile.zombiesXP = count(profile.zombiesXP, 292050)
	profile.zombiesRank, profile.zombiesXP =
		advance(profile.zombiesRank, profile.zombiesXP, 0, Progression.rankXPRequired, Progression.MaximumRank)

	for _, name in ipairs({ "kills", "deaths", "assists", "matches", "wins", "draws" }) do
		profile.lifetimeStats[name] = count(profile.lifetimeStats[name])
	end
	for id, record in pairs(profile.weaponProgressById) do
		if type(record) ~= "table" then
			profile.weaponProgressById[id] = nil
		else
			record.level = math.max(1, count(record.level, Progression.MaximumWeaponLevel))
			record.xp = count(record.xp, 17400)
			record.level, record.xp =
				advance(record.level, record.xp, 0, Progression.weaponXPRequired, Progression.MaximumWeaponLevel)
		end
	end
	for id, record in pairs(profile.masteryById) do
		if type(record) ~= "table" then
			profile.masteryById[id] = nil
		else
			record.kills = count(record.kills)
			record.roleEvents = count(record.roleEvents)
			record.zombiesKills = count(record.zombiesKills)
		end
	end
	for factionId in pairs(operatorIds) do
		profile.selectedOperatorsByFaction[factionId] = Progression.getOperator(profile, factionId)
	end
	unlockRankItems(profile)
	return profile
end

local function awardPlayerXP(profile, xp)
	profile.playerRank, profile.rankXP =
		advance(profile.playerRank, profile.rankXP, xp, Progression.rankXPRequired, Progression.MaximumRank)
	unlockRankItems(profile)
end

local function awardWeaponXP(profile, id, xp)
	local weapon = profile.weaponProgressById[id] or { level = 1, xp = 0 }
	weapon.level, weapon.xp =
		advance(weapon.level, weapon.xp, xp, Progression.weaponXPRequired, Progression.MaximumWeaponLevel)
	profile.weaponProgressById[id] = weapon
	return weapon.level
end

function Progression.getWeaponMastery(profile, id)
	local record = profile.masteryById[id]
	if not record then
		return nil
	end
	if record.kills >= 250 and record.roleEvents >= 50 then
		return "gold"
	elseif record.kills >= 100 and record.roleEvents >= 25 then
		return "silver"
	elseif record.kills >= 50 then
		return "bronze"
	end
	return nil
end

local function updateMastery(profile, id, kills, completed)
	local record = profile.masteryById[id] or { kills = 0, roleEvents = 0, zombiesKills = 0 }
	if completed then
		local beforeBronze = math.max(0, 50 - record.kills)
		record.roleEvents += math.max(0, kills - beforeBronze)
	end
	record.kills += kills
	profile.masteryById[id] = record
	local tier = Progression.getWeaponMastery(profile, id)
	if tier then
		profile.ownedCosmetics["camouflage." .. tier .. "." .. id] = true
		if tier == "silver" or tier == "gold" then
			profile.ownedCosmetics["camouflage.bronze." .. id] = true
		end
		if tier == "gold" then
			profile.ownedCosmetics["camouflage.silver." .. id] = true
		end
	end
end

local function updateCompletionCosmetics(profile)
	local goldCounts = {}
	for _, weapon in ipairs(Arsenal.Weapons) do
		if Progression.getWeaponMastery(profile, weapon.id) == "gold" then
			goldCounts[weapon.category] = (goldCounts[weapon.category] or 0) + 1
		end
	end
	local platinumCategories = 0
	for _, category in ipairs(Arsenal.WeaponCategories) do
		if goldCounts[category] == 5 then
			profile.ownedCosmetics["camouflage.platinum." .. category] = true
			platinumCategories += 1
		end
	end
	if platinumCategories == #Arsenal.WeaponCategories then
		profile.ownedCosmetics["camouflage.blackout"] = true
	end
end

local challengeTemplates = {
	{ id = "matches", name = "Complete matches", stat = "matches", dailyTarget = 2, weeklyTarget = 10, dailyXP = 450, weeklyXP = 1500 },
	{ id = "victories", name = "Win matches", stat = "wins", dailyTarget = 2, weeklyTarget = 8, dailyXP = 550, weeklyXP = 2000 },
	{ id = "assists", name = "Earn assists", stat = "assists", dailyTarget = 8, weeklyTarget = 35, dailyXP = 600, weeklyXP = 1750 },
	{ id = "eliminations", name = "Earn eliminations", stat = "kills", dailyTarget = 15, weeklyTarget = 70, dailyXP = 500, weeklyXP = 1500 },
	{ id = "assault", name = "Earn assault rifle eliminations", stat = "ar", dailyTarget = 10, weeklyTarget = 40, dailyXP = 450, weeklyXP = 1500 },
	{ id = "vanguard", name = "Earn submachine gun eliminations", stat = "smg", dailyTarget = 10, weeklyTarget = 40, dailyXP = 450, weeklyXP = 1500 },
	{ id = "support", name = "Earn light machine gun eliminations", stat = "lmg", dailyTarget = 10, weeklyTarget = 40, dailyXP = 500, weeklyXP = 1500 },
	{ id = "recon", name = "Earn sniper rifle eliminations", stat = "sniper", dailyTarget = 8, weeklyTarget = 35, dailyXP = 650, weeklyXP = 2000 },
}

function Progression.getChallenges(profile, now)
	local day = math.floor(now / 86400)
	local week = math.floor((day + 3) / 7)
	local challenges = {}
	for _, weekly in ipairs({ false, true }) do
		local period = weekly and week or day
		for index = 1, weekly and 5 or 3 do
			local template = challengeTemplates[(period + (index - 1) * 3) % #challengeTemplates + 1]
			local cadence = weekly and "weekly" or "daily"
			local id = string.format("challenge.%s.%d.%s", cadence, period, template.id)
			challenges[#challenges + 1] = {
				id = id,
				name = template.name,
				stat = template.stat,
				target = weekly and template.weeklyTarget or template.dailyTarget,
				xp = weekly and template.weeklyXP or template.dailyXP,
				cadence = cadence,
				progress = count(profile.challengeProgress[id]),
				claimed = profile.claimedRewardIds[id] == true,
			}
		end
	end
	return challenges
end

local function updateChallenges(profile, totals, now)
	local currentProgress = {}
	local currentClaims = {}
	for _, challenge in ipairs(Progression.getChallenges(profile, now)) do
		currentProgress[challenge.id] = math.min(challenge.target, challenge.progress + (totals[challenge.stat] or 0))
		if challenge.claimed then
			currentClaims[challenge.id] = true
		end
	end
	for id, claimed in pairs(profile.claimedRewardIds) do
		if type(id) ~= "string" or string.sub(id, 1, 10) ~= "challenge." then
			currentClaims[id] = claimed
		end
	end
	profile.challengeProgress = currentProgress
	profile.claimedRewardIds = currentClaims
end

function Progression.claimChallenge(profile, id, now)
	for _, challenge in ipairs(Progression.getChallenges(profile, now)) do
		if id == challenge.id then
			if challenge.claimed then
				return false, "Challenge reward already claimed."
			elseif challenge.progress < challenge.target then
				return false, "Challenge is incomplete."
			end
			profile.claimedRewardIds[id] = true
			awardPlayerXP(profile, challenge.xp)
			return true, challenge.xp
		end
	end
	return false, "Challenge has expired."
end

local function validReceiptTime(finishedAt, now)
	return type(finishedAt) == "number" and finishedAt == finishedAt
		and finishedAt <= now + 120 and finishedAt >= now - receiptLifetime
end

local function recordReceipt(receipts, id, now)
	receipts[id] = now
	for storedId, receivedAt in pairs(receipts) do
		if type(receivedAt) ~= "number" or receivedAt < now - receiptLifetime then
			receipts[storedId] = nil
		end
	end
end

function Progression.awardMatch(profile, matchId, awards, now)
	if type(matchId) ~= "string" or #matchId == 0 or #matchId > 100 or type(awards) ~= "table" then
		return false, "Invalid match award."
	end
	if profile.matchReceipts[matchId] then
		return false, "Match already recorded."
	end

	local outcome = awards.outcome
	local completed = outcome == "win" or outcome == "loss" or outcome == "draw"
	if not completed and outcome ~= "abandoned" then
		return false, "Invalid match result."
	end
	local finishedAt = awards.finishedAt or now
	if not validReceiptTime(finishedAt, now) then
		return false, "Expired match award."
	end

	recordReceipt(profile.matchReceipts, matchId, now)

	local totals = {
		kills = count(awards.kills, 50),
		deaths = count(awards.deaths, 200),
		assists = count(awards.assists, 50),
		matches = completed and 1 or 0,
		wins = outcome == "win" and 1 or 0,
		draws = outcome == "draw" and 1 or 0,
	}
	for key, value in pairs(totals) do
		profile.lifetimeStats[key] += value
	end

	local playerXP = totals.kills * 100 + totals.assists * 50 + totals.matches * 250
	playerXP += totals.wins * 150 + totals.draws * 75
	awardPlayerXP(profile, playerXP)

	local weaponXP = {}
	if type(awards.weapons) == "table" then
		local killsRemaining, assistsRemaining = totals.kills, totals.assists
		for _, weapon in ipairs(Arsenal.Weapons) do
			local id = weapon.id
			local weaponEvents = awards.weapons[id]
			if type(weaponEvents) == "table" then
				local kills = count(weaponEvents.kills, killsRemaining)
				local assists = count(weaponEvents.assists, assistsRemaining)
				killsRemaining -= kills
				assistsRemaining -= assists
				local used = weaponEvents.used or kills + assists > 0
				local xp = kills * 100 + assists * 50 + (completed and used and 100 or 0)
				if xp > 0 then
					awardWeaponXP(profile, id, xp)
					weaponXP[id] = xp
					updateMastery(profile, id, kills, completed)
					totals[weapon.category] = (totals[weapon.category] or 0) + kills
				end
			end
		end
	end
	updateCompletionCosmetics(profile)
	if completed then
		updateChallenges(profile, totals, now)
	end
	return true, { playerXP = playerXP, weaponXP = weaponXP }
end

function Progression.awardZombies(profile, rewardId, event, now)
	if type(rewardId) ~= "string" or #rewardId == 0 or #rewardId > 100 or type(event) ~= "table" then
		return false, "invalid"
	end
	local map = Zombies.MapById[event.mapId]
	if not map or event.rewardId ~= rewardId or not validReceiptTime(event.finishedAt or now, now) then
		return false, "invalid"
	end
	if profile.zombiesReceipts[rewardId] or profile.claimedRewardIds[rewardId] then
		return false, "duplicate"
	end

	local rankXP
	local round = count(event.round)
	local final = event.final == true
	if event.firstQuest == true and rewardId == map.rewardId and round == 0 and not event.extracted and not final then
		rankXP = Zombies.ZombiesXP.firstQuest
	elseif event.extracted == true and round == 0 and not event.firstQuest and not final and rewardId ~= map.rewardId then
		rankXP = Zombies.ZombiesXP.extraction
	elseif round > 0 and not event.firstQuest and not event.extracted and not final and rewardId ~= map.rewardId then
		rankXP = Zombies.ZombiesXP.round
	elseif final and round == 0 and not event.firstQuest and not event.extracted and rewardId ~= map.rewardId then
		rankXP = 0
	end
	if not rankXP or event.zombiesXP ~= rankXP then
		return false, "invalid"
	end

	local records = profile.zombiesRecords[map.id]
	if type(records) ~= "table" then
		records = {}
		profile.zombiesRecords[map.id] = records
	end
	if event.firstQuest then
		profile.claimedRewardIds[rewardId] = true
		profile.ownedCosmetics[rewardId] = true
		records.questComplete = true
	else
		recordReceipt(profile.zombiesReceipts, rewardId, now)
		if event.extracted then
			records.extractions = count(records.extractions) + 1
		end
	end
	profile.zombiesRank, profile.zombiesXP =
		advance(profile.zombiesRank, profile.zombiesXP, rankXP, Progression.rankXPRequired, Progression.MaximumRank)
	if round > 0 then
		records.highestRound = math.max(count(records.highestRound), round)
	end
	if round > 0 or event.extracted or final then
		records.revives = count(records.revives) + count(event.revives)
		local weaponEliminations = 0
		local weaponXP = type(event.weaponXP) == "table" and event.weaponXP or {}
		local weaponKills = type(event.weaponKills) == "table" and event.weaponKills or {}
		for _, weapon in ipairs(Arsenal.Weapons) do
			local id = weapon.id
			local xp = count(weaponXP[id], Zombies.WeaponXP.roundCap)
			if xp > 0 then
				awardWeaponXP(profile, id, xp)
			end
			local kills = count(weaponKills[id])
			if kills > 0 then
				local mastery = profile.masteryById[id] or { kills = 0, roleEvents = 0, zombiesKills = 0 }
				mastery.zombiesKills += kills
				profile.masteryById[id] = mastery
				weaponEliminations += kills
				for _, tier in ipairs(Zombies.Mastery) do
					if mastery.zombiesKills >= tier.kills then
						profile.ownedCosmetics["camouflage.zombies." .. tier.id .. "." .. id] = true
					end
				end
			end
		end
		records.kills = count(records.kills) + math.max(weaponEliminations, count(event.eliminations))
	end
	return true, "recorded"
end

function Progression.prestige(profile)
	if profile.playerRank ~= Progression.MaximumRank or profile.prestige >= Progression.MaximumPrestige then
		return false, "Prestige requires rank 100 and fewer than ten resets."
	end
	unlockRankItems(profile)
	profile.prestige += 1
	profile.playerRank = 1
	profile.rankXP = 0
	profile.ownedCosmetics[string.format("emblem.prestige.%02d", profile.prestige)] = true
	profile.ownedCosmetics[string.format("calling-card.prestige.%02d", profile.prestige)] = true
	return true
end

local function itemAvailable(profile, record)
	return record and (profile.unlockedIds[record.id] == true or profile.playerRank >= record.unlockRank)
end

local function cleanAttachments(profile, supplied, loadout)
	if supplied == nil then
		return {}
	end
	if type(supplied) ~= "table" then
		return nil
	end
	local attachments = {}
	for weaponId, ids in pairs(supplied) do
		if (weaponId ~= loadout.primaryId and weaponId ~= loadout.secondaryId) or type(ids) ~= "table" then
			return nil
		end
		local weapon = Arsenal.getWeapon(weaponId)
		local weaponLevel = (profile.weaponProgressById[weaponId] or {}).level or 1
		local categoryUsed, selected = {}, {}
		local attachmentCount = 0
		for index, id in pairs(ids) do
			local attachment = Arsenal.getAttachment(id)
			local unlockLevel = weapon.attachmentUnlockRanks[id]
			if type(index) ~= "number" or index % 1 ~= 0 or index < 1 or index > Arsenal.MaximumAttachments
				or not attachment or not unlockLevel or weaponLevel < unlockLevel or categoryUsed[attachment.category] then
				return nil
			end
			categoryUsed[attachment.category] = true
			selected[index] = id
			attachmentCount += 1
		end
		for index = 1, attachmentCount do
			if selected[index] == nil then
				return nil
			end
		end
		attachments[weaponId] = selected
	end
	return attachments
end

function Progression.validateLoadout(profile, supplied, modeId)
	if type(supplied) ~= "table" then
		return nil, "Invalid loadout."
	end
	local primary = Arsenal.getWeapon(supplied.primaryId)
	local secondary = Arsenal.getWeapon(supplied.secondaryId)
	if not itemAvailable(profile, primary) or not itemAvailable(profile, secondary)
		or not Arsenal.isPrimary(primary) or Arsenal.isPrimary(secondary) then
		return nil, "Select an unlocked primary and secondary weapon."
	end
	local lethal = Arsenal.getEquipment(supplied.lethalId)
	local tactical = Arsenal.getEquipment(supplied.tacticalId)
	if not itemAvailable(profile, lethal) or not itemAvailable(profile, tactical)
		or lethal.category ~= "lethal" or tactical.category ~= "tactical" then
		return nil, "Select unlocked lethal and tactical equipment."
	end
	if not Arsenal.isEquipmentAllowed(tactical, modeId or standard) then
		tactical = Arsenal.getEquipment("equipment.flashbang")
	end

	if type(supplied.perkIds) ~= "table" then
		return nil, "Select one unlocked perk in each category."
	end
	local byCategory = {}
	for key, id in pairs(supplied.perkIds) do
		local perk = Arsenal.getPerk(id)
		if type(key) ~= "number" or key % 1 ~= 0 or key < 1 or key > #Arsenal.PerkCategories
			or not itemAvailable(profile, perk) or byCategory[perk.category] then
			return nil, "Select one unlocked perk in each category."
		end
		byCategory[perk.category] = perk.id
	end
	local ids = {}
	for index, category in ipairs(Arsenal.PerkCategories) do
		if not byCategory[category] then
			return nil, "Select one unlocked perk in each category."
		end
		ids[index] = byCategory[category]
	end

	local loadout = {
		primaryId = primary.id,
		secondaryId = secondary.id,
		lethalId = lethal.id,
		tacticalId = tactical.id,
		perkIds = ids,
	}
	local attachments = cleanAttachments(profile, supplied.attachments, loadout)
	if not attachments then
		return nil, "Select up to five unlocked compatible attachments, one in each category."
	end
	loadout.attachments = attachments
	return loadout
end

return table.freeze(Progression)
