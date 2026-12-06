local Arsenal = require(if script then script.Parent.Arsenal else "./Arsenal")
local Zombies = require(if script then script.Parent.ZombiesCatalog else "./ZombiesCatalog")
local Challenges = require(if script then script.Parent.ChallengeRules else "./ChallengeRules")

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

local milestoneNames = {
	[10] = "Patrol Gloves", [20] = "Alternate Headgear", [30] = "Field Uniform Variant", [40] = "Faction Patch Set",
	[50] = "Veteran Outfit", [60] = "Alternate Vest", [70] = "Winter Uniform", [80] = "Industrial Uniform",
	[90] = "Elite Field Outfit", [100] = "Command Outfit",
}
local categoryNames = {
	ar = "Assault Rifles", smg = "Submachine Guns", shotgun = "Shotguns", lmg = "Light Machine Guns",
	marksman = "Marksman Rifles", sniper = "Sniper Rifles", pistol = "Pistols", launcher = "Launchers", melee = "Melee",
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

function Progression.getChallenges(profile, now)
	return Challenges.list(profile, now)
end

function Progression.claimChallenge(profile, id, now)
	local ok, result = Challenges.claim(profile, id, now)
	if ok then
		awardPlayerXP(profile, result)
	end
	return ok, result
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

local function rankSnapshot(profile)
	return { rank = profile.playerRank, xp = profile.rankXP, xpRequired = Progression.rankXPRequired(profile.playerRank) }
end

local function appliedXP(startLevel, startXP, finalLevel, finalXP, required)
	local applied = finalXP - startXP
	for level = startLevel, finalLevel - 1 do
		applied += required(level)
	end
	return applied
end

local function rankUnlocks(profile, previouslyUnlocked, previousCosmetics)
	local unlocks = {}
	for kind, catalog in pairs({ weapon = Arsenal.Weapons, perk = Arsenal.Perks, equipment = Arsenal.Equipment }) do
		for _, item in ipairs(catalog) do
			if profile.unlockedIds[item.id] and not previouslyUnlocked[item.id] then
				unlocks[#unlocks + 1] = { id = item.id, name = item.displayName, kind = kind, rank = item.unlockRank }
			end
		end
	end
	if profile.unlockedIds["feature.custom-classes"] and not previouslyUnlocked["feature.custom-classes"] then
		unlocks[#unlocks + 1] = { id = "feature.custom-classes", name = "Custom Classes", kind = "feature", rank = 5 }
	end
	for id in pairs(profile.ownedCosmetics) do
		if profile.ownedCosmetics[id] == true and not previousCosmetics[id] then
			local milestone = tonumber(string.match(id, "^cosmetic%.operator%.milestone%.(%d+)$"))
			local tier, asset = string.match(id, "^camouflage%.(%l+)%.(.+)$")
			local weapon = asset and Arsenal.getWeapon(asset)
			local tierName = tier and (string.upper(string.sub(tier, 1, 1)) .. string.sub(tier, 2))
			if milestone and milestoneNames[milestone] then
				unlocks[#unlocks + 1] = { id = id, name = milestoneNames[milestone], kind = "cosmetic", rank = milestone }
			elseif id == "camouflage.blackout" then
				unlocks[#unlocks + 1] = { id = id, name = "Blackout", kind = "camouflage" }
			elseif tier == "platinum" and categoryNames[asset] then
				unlocks[#unlocks + 1] = { id = id, name = "Platinum " .. categoryNames[asset], kind = "camouflage" }
			elseif weapon and tierName then
				unlocks[#unlocks + 1] = { id = id, name = weapon.displayName .. " " .. tierName, kind = "camouflage" }
			end
		end
	end
	return unlocks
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
	local finishedAt = if awards.finishedAt == nil then now else awards.finishedAt
	if not validReceiptTime(finishedAt, now) then
		return false, "Expired match award."
	end

	recordReceipt(profile.matchReceipts, matchId, now)
	local rankBefore = rankSnapshot(profile)
	local previouslyUnlocked = table.clone(profile.unlockedIds)
	local previousCosmetics = table.clone(profile.ownedCosmetics)
	local previousChallenges = Challenges.list(profile, now)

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

	local breakdown = {
		eliminationXP = totals.kills * 100,
		assistXP = totals.assists * 50,
		completionXP = totals.matches * 250,
		victoryXP = totals.wins * 150,
		drawXP = totals.draws * 75,
	}
	local playerXP = breakdown.eliminationXP + breakdown.assistXP + breakdown.completionXP + breakdown.victoryXP + breakdown.drawXP
	awardPlayerXP(profile, playerXP)

	local weaponXP = {}
	local weapons = {}
	local attachments = {}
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
				local used = weaponEvents.used == true or kills + assists > 0
				local eliminationXP, assistXP, completionXP = kills * 100, assists * 50, (completed and used and 100 or 0)
				local xp = eliminationXP + assistXP + completionXP
				if xp > 0 then
					local before = profile.weaponProgressById[id]
					local levelBefore, xpBefore = before and before.level or 1, before and before.xp or 0
					awardWeaponXP(profile, id, xp)
					local after = profile.weaponProgressById[id]
					weaponXP[id] = xp
					weapons[#weapons + 1] = {
						id = id, name = weapon.displayName, xp = xp,
						eliminationXP = eliminationXP, assistXP = assistXP, completionXP = completionXP,
						levelBefore = levelBefore, xpBefore = xpBefore, levelAfter = after.level, xpAfter = after.xp,
						appliedXP = appliedXP(levelBefore, xpBefore, after.level, after.xp, Progression.weaponXPRequired),
					}
					for _, attachmentId in ipairs(weapon.compatibleAttachmentIds) do
						local level = weapon.attachmentUnlockRanks[attachmentId]
						if levelBefore < level and level <= after.level then
							local attachment = Arsenal.getAttachment(attachmentId)
							attachments[#attachments + 1] = {
								id = id .. ":" .. attachmentId,
								weaponId = id, attachmentId = attachmentId,
								name = weapon.displayName .. " · " .. attachment.displayName, kind = "attachment",
							}
						end
					end
					updateMastery(profile, id, kills, completed)
					totals[weapon.category] = (totals[weapon.category] or 0) + kills
				end
			end
		end
	end
	updateCompletionCosmetics(profile)
	if completed then
		Challenges.creditMatch(profile, totals, math.min(finishedAt, now), now)
	end
	local challenges = {}
	for _, challenge in ipairs(previousChallenges) do
		local progress = count(profile.challengeProgress[challenge.id], challenge.target)
		challenges[#challenges + 1] = {
			id = challenge.id, name = challenge.name, cadence = challenge.cadence,
			before = challenge.progress, after = progress, target = challenge.target,
			completed = challenge.progress < challenge.target and progress == challenge.target,
		}
	end
	local unlocks = rankUnlocks(profile, previouslyUnlocked, previousCosmetics)
	table.sort(unlocks, function(a, b)
		return (a.rank or math.huge) < (b.rank or math.huge) or (a.rank == b.rank and a.id < b.id)
	end)
	for _, attachment in ipairs(attachments) do
		unlocks[#unlocks + 1] = attachment
	end
	local rankAfter = rankSnapshot(profile)
	return true, {
		matchId = matchId, outcome = outcome, playerXP = playerXP, weaponXP = weaponXP,
		kills = totals.kills, deaths = totals.deaths, assists = totals.assists,
		breakdown = breakdown, rankBefore = rankBefore, rankAfter = rankAfter,
		appliedPlayerXP = appliedXP(rankBefore.rank, rankBefore.xp, rankAfter.rank, rankAfter.xp, Progression.rankXPRequired),
		unlocks = unlocks, weapons = weapons, challenges = challenges,
	}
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
