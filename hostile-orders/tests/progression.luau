local Arsenal = require("../src/shared/Arsenal")
local Progression = require("../src/shared/Progression")
local checked = 0
local function check(condition, message)
	assert(condition, message)
	checked += 1
end

check(#Arsenal.Weapons == 45, "incorrect weapon count")
check(#Arsenal.Attachments == 40, "incorrect attachment count")
check(#Arsenal.Perks == 15, "incorrect perk count")
check(#Arsenal.Equipment == 10, "incorrect equipment count")
check(#Arsenal.Presets == 5, "incorrect preset count")
local seen = {}
for _, weapon in ipairs(Arsenal.Weapons) do
	check(not seen[weapon.id], "duplicate weapons")
	seen[weapon.id] = true
	check(weapon.damage > 0 and weapon.minDamage <= weapon.damage and weapon.fireInterval > 0, "invalid game balance")
	if weapon.category == "melee" then
		check(#weapon.compatibleAttachmentIds == 0 and weapon.reserve == 0, "invalid melee setup")
	elseif weapon.category == "launcher" then
		for _, attachmentId in ipairs(weapon.compatibleAttachmentIds) do
			check(Arsenal.getAttachment(attachmentId).category == "optics", "unsupported launcher option")
		end
	end
	for index, attachmentId in ipairs(weapon.compatibleAttachmentIds) do
		local expected = 2 + math.floor(28 * (index - 1) / math.max(1, #weapon.compatibleAttachmentIds - 1))
		check(Arsenal.getAttachmentUnlockRank(weapon.id, attachmentId) == expected, "wrong attachment level")
		local stats = Arsenal.getWeaponStats(weapon.id, { attachmentId })
		check(stats.capacity >= weapon.capacity and stats.damage == weapon.damage, "invalid attachment stat modifiers")
	end
end

local playerXP = 0
for rank = 1, 99 do
	playerXP += Progression.rankXPRequired(rank)
end
check(playerXP == 292050, "incorrect player XP curve")
local weaponXP = 0
for level = 1, 29 do
	weaponXP += Progression.weaponXPRequired(level)
end
check(weaponXP == 17400, "incorrect weapon XP curve")

local default = Progression.reconcile(nil)
local primary = Arsenal.getWeapon("weapon.ar.01")
local assault = Arsenal.getPreset("class.assault")
local now = 1796536800
check(default.unlockedIds[assault.primaryId] and default.unlockedIds["operator.slate"], "starter unlocks absent")
check(not default.unlockedIds["feature.custom-classes"], "custom slots were unlocked early")
for _, preset in ipairs(Arsenal.Presets) do
	check(Progression.validateLoadout(default, preset, "mode.tdm.standard"), "starter class invalid")
end

local loadout = table.clone(assault)
loadout.attachments = { [primary.id] = { primary.compatibleAttachmentIds[1] } }
check(not Progression.validateLoadout(default, loadout), "locked attachment accepted")
default.weaponProgressById[primary.id] = { level = 30, xp = 0 }
check(Progression.validateLoadout(default, loadout), "unlocked attachment rejected")
loadout.attachments[primary.id] = { primary.compatibleAttachmentIds[1], primary.compatibleAttachmentIds[2] }
check(not Progression.validateLoadout(default, loadout), "duplicate category accepted")
loadout.attachments[primary.id] = {
	"attachment.optics.01", "attachment.muzzles.01", "attachment.barrels.01",
	"attachment.underbarrels.01", "attachment.magazines.01", "attachment.stocks.01",
}
check(not Progression.validateLoadout(default, loadout), "six attachments accepted")
loadout.attachments[primary.id] = { [2] = primary.compatibleAttachmentIds[1] }
check(not Progression.validateLoadout(default, loadout), "non-contiguous attachments accepted")
loadout.attachments = {}
loadout.perkIds = { "perk.fleetfoot", "perk.parkour", "perk.fortitude" }
check(not Progression.validateLoadout(default, loadout), "duplicate or locked perks accepted")

check(Progression.getOperator(default, "faction.rookwell") == "operator.mason", "wrong faction default")
check(Progression.selectOperator(default, "faction.harrow", "operator.slate"), "owned operator denied")
check(not Progression.selectOperator(default, "faction.rookwell", "operator.slate"), "cross-faction selection accepted")
check(not Progression.selectOperator(default, "faction.harrow", nil), "missing operator accepted")
check(Progression.getOperator(default, "faction.harrow") == "operator.slate", "selection was lost")

local high = Progression.reconcile({ schemaVersion = 1, playerRank = 100 })
local highLoadout = table.clone(assault)
highLoadout.tacticalId = "equipment.stim"
check(Progression.validateLoadout(high, highLoadout, "mode.tdm.standard").tacticalId == "equipment.stim", "Standard stim denied")
check(Progression.validateLoadout(high, highLoadout, "mode.tdm.hardcore").tacticalId == "equipment.flashbang", "Hardcore stim accepted")
check(Progression.prestige(high), "rank 100 prestige denied")
check(high.playerRank == 1 and high.prestige == 1 and high.unlockedIds["weapon.melee.05"], "Prestige failed to preserve ownership")
check(not Progression.prestige(high), "unearned reset allowed")
for _ = 2, 10 do
	high.playerRank = 100
	check(Progression.prestige(high), "additional prestige denied")
end
high.playerRank = 100
check(not Progression.prestige(high), "prestige exceeded cap")
check(not Progression.reconcile({ schemaVersion = 2 }), "future schema rewritten")

local record = Progression.reconcile(nil)
local award = { outcome = "win", kills = 2, deaths = 3, assists = 1, weapons = { [primary.id] = { kills = 2, assists = 1 } } }
local ok, result = Progression.awardMatch(record, "match-a", award, now)
check(ok and result.playerXP == 650 and result.weaponXP[primary.id] == 350, "wrong match XP")
check(record.playerRank == 2 and record.rankXP == 150, "wrong rank after match")
check(record.lifetimeStats.deaths == 3 and record.lifetimeStats.wins == 1, "incorrect stats")
check(not Progression.awardMatch(record, "match-a", award, now), "duplicate match credited")
award.finishedAt = now - 86401
check(not Progression.awardMatch(record, "match-b", award, now), "expired match credited")
local secondary = Arsenal.getWeapon("weapon.pistol.01")
local budgetOK, budget = Progression.awardMatch(record, "shared-kill-budget", {
	outcome = "loss",
	kills = 1,
	weapons = { [primary.id] = { kills = 1 }, [secondary.id] = { kills = 1, used = true } },
}, now)
check(budgetOK and budget.weaponXP[primary.id] + budget.weaponXP[secondary.id] == 300, "a kill was credited to two weapons")

local mastery = Progression.reconcile(nil)
for index = 1, 5 do
	check(Progression.awardMatch(mastery, "gold-match-" .. index,
		{ outcome = "win", kills = 50, weapons = { [primary.id] = { kills = 50 } } }, now), "valid gold award denied")
	local expected = index == 1 and "bronze" or (index == 5 and "gold" or "silver")
	check(Progression.getWeaponMastery(mastery, primary.id) == expected, "incorrect mastery tier")
end
for _, weapon in ipairs(Arsenal.Weapons) do
	mastery.masteryById[weapon.id] = { kills = 250, roleEvents = 50 }
end
check(Progression.awardMatch(mastery, "all-gold", { outcome = "draw" }, now), "valid draw denied")
check(mastery.ownedCosmetics["camouflage.blackout"], "all Gold weapons did not unlock Blackout")
local challenges = Progression.getChallenges(mastery, now)
check(#challenges == 8, "incorrect challenge count")
mastery.challengeProgress[challenges[1].id] = challenges[1].target
check(Progression.claimChallenge(mastery, challenges[1].id, now), "completed reward denied")
check(not Progression.claimChallenge(mastery, challenges[1].id, now), "duplicate challenge credited")
check(not Progression.claimChallenge(mastery, challenges[1].id, now + 86400 * 8), "expired challenge credited")

local zombies = Progression.reconcile(nil)
local wave = {
	mapId = "quarantine_zero",
	rewardId = "survival-test:round:1",
	zombiesXP = 100,
	round = 1,
	weaponXP = { [primary.id] = 900 },
	weaponKills = { [primary.id] = 100 },
	eliminations = 103,
	revives = 2,
}
check(Progression.awardZombies(zombies, wave.rewardId, wave, now), "valid Zombies wave denied")
check(zombies.zombiesXP == 100 and zombies.rankXP == 0, "Zombies player rank mixed with multiplayer")
check(zombies.weaponProgressById[primary.id].level == 2 and zombies.weaponProgressById[primary.id].xp == 250, "weapon XP cap failed")
check(zombies.masteryById[primary.id].zombiesKills == 100 and zombies.masteryById[primary.id].kills == 0, "Zombies mastery mixed with multiplayer")
check(zombies.ownedCosmetics["camouflage.zombies.ash." .. primary.id], "Zombies Ash mastery missing")
local zombiesRecord = zombies.zombiesRecords.quarantine_zero
check(zombiesRecord.kills == 103 and zombiesRecord.revives == 2, "Zombies records lost equipment kills or teammate revives")
check(not Progression.awardZombies(zombies, wave.rewardId, wave, now), "duplicate Zombies wave credited")
check(zombiesRecord.kills == 103 and zombiesRecord.revives == 2, "duplicate Zombies wave changed durable combat totals")
local anotherAccount = Progression.reconcile(nil)
local teammateWave = { mapId = wave.mapId, rewardId = wave.rewardId, round = 1, zombiesXP = 100, eliminations = 7, revives = 1 }
check(Progression.awardZombies(anotherAccount, teammateWave.rewardId, teammateWave, now), "same wave receipt failed for distinct account")
check(anotherAccount.zombiesRecords.quarantine_zero.kills == 7 and anotherAccount.zombiesRecords.quarantine_zero.revives == 1,
	"co-op progression merged teammate records")
local partial = { mapId = wave.mapId, rewardId = "survival-test:final", zombiesXP = 0, final = true, eliminations = 3, revives = 1 }
check(Progression.awardZombies(zombies, partial.rewardId, partial, now), "valid final combat statistics denied")
check(zombiesRecord.kills == 106 and zombiesRecord.revives == 3 and zombiesRecord.highestRound == 1 and zombies.zombiesXP == 100,
	"final combat statistics changed rank or wave completion")
check(not Progression.awardZombies(zombies, partial.rewardId, partial, now), "duplicate final combat statistics credited")
local quest = {
	mapId = "quarantine_zero",
	rewardId = "cosmetic.zombies.quarantine_zero.calling_card",
	zombiesXP = 1000,
	firstQuest = true,
}
check(Progression.awardZombies(zombies, quest.rewardId, quest, now), "valid Zombies quest denied")
check(zombies.ownedCosmetics[quest.rewardId] and zombies.zombiesRecords.quarantine_zero.questComplete, "Zombies quest not recorded")
check(not Progression.awardZombies(zombies, quest.rewardId, quest, now + 86400 * 20), "duplicate Zombies quest credited after receipt expiry")

print(string.format("Passed %d Hostile Orders catalog and progression assertions", checked))
