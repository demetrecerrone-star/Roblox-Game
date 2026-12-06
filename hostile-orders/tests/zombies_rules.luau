local Arsenal = require("../src/shared/Arsenal")
local Catalog = require("../src/shared/ZombiesCatalog")
local Rules = require("../src/shared/ZombiesRules")
local Session = require("../src/shared/ZombiesSession")

local function newSession(ids, mapId, lateJoin)
	return assert(Session.new({
		id = "zombies-test",
		mapId = mapId or "quarantine_zero",
		playerIds = ids,
		now = 0,
		lateJoin = lateJoin,
	}))
end

local baseAt40 = Rules.roundPlan(40, 1).baseHealth
for players = 1, 4 do
	for round = 1, 100 do
		local plan = assert(Rules.roundPlan(round, players))
		local expected = math.ceil((6 + 3 * round) * (1 + 0.55 * (players - 1)))
		assert(plan.regularTotal == expected)
		assert(plan.concurrency == math.min(32, 12 + 5 * players))
		assert(plan.total == (if round % 10 == 0 then 1 + math.floor(expected / 2) else expected))
		assert(plan.extractionEligible == (round >= 10 and round % 5 == 0))
		assert(plan.baseHealth <= baseAt40)
		if round >= 40 then
			assert(plan.baseHealth == baseAt40)
		end
		local allocated = 0
		for index, amount in plan.counts do
			allocated += amount
			local enemy = Catalog.Enemies[index]
			assert(amount % 1 == 0 and amount >= 0)
			assert(round >= enemy.unlockRound or amount == 0)
			if amount > 0 then
				local stats = Rules.infectedStats(plan, enemy)
				assert(stats.health >= 1 and stats.health <= baseAt40 * 5)
				assert(stats.speed <= 18 and stats.damage <= 44)
			end
		end
		assert(allocated == plan.total)
		assert(plan.counts[8] == (if round % 10 == 0 then 1 else 0))
	end
end
assert(Rules.roundPlan(0, 1) == nil)
assert(Rules.roundPlan(5, 5) == nil)
assert(Rules.roundPlan(math.huge, 1) == nil)
assert(Rules.roundPlan(5, 1).counts[2] > 0)
assert(Rules.pickup(0.08, 0) == nil)
assert(Rules.pickup(0, 0) == "ammo_supply")
assert(Rules.pickup(0, 0.99) == "supply_charge")
assert(Rules.zombiesMastery(999) == "containment")
assert(Rules.zombiesMastery(2000) == "last_stand")

for _, map in Catalog.Maps do
	assert(#map.zones == 6 and #map.records == 3 and #map.powerInteractions == 2)
	local reached = { [1] = true }
	for _ = 1, #map.zones do
		for _, pair in map.connections do
			if reached[pair[1]] or reached[pair[2]] then
				reached[pair[1]], reached[pair[2]] = true, true
			end
		end
	end
	for zone = 1, #map.zones do
		assert(reached[zone], map.name .. " has a disconnected zone")
	end
end

local function simulate(ids)
	local session = newSession(ids)
	local now = 0
	for round = 1, 100 do
		for _, playerId in ids do
			assert(Session.setReady(session, playerId, true))
		end
		Session.step(session, now)
		assert(session.phase == "Wave" and session.round == round)
		local spawned = 0
		while spawned < session.plan.total do
			local tokens = {}
			while true do
				local token, enemy = Session.spawnNext(session)
				if not token then
					break
				end
				assert(enemy.unlockRound <= round)
				table.insert(tokens, token)
			end
			assert(#tokens > 0 and #tokens <= session.plan.concurrency)
			for _, token in tokens do
				assert(Session.defeatEnemy(session, token, ids[1], Catalog.StarterFirearm))
				assert(not Session.defeatEnemy(session, token, ids[1], Catalog.StarterFirearm))
				spawned += 1
			end
		end
		assert(session.enemyCount == 0 and Session.spawnNext(session) == nil)
		Session.step(session, now)
		local rewards = Session.drainRewards(session)
		assert(#rewards == #ids)
		for _, reward in rewards do
			assert(reward.round == round and reward.zombiesXP == 100)
			assert((reward.weaponXP[Catalog.StarterFirearm] or 0) <= 500)
		end
		assert(#Session.drainRewards(session) == 0)
		if session.phase == "ExtractionVote" then
			for _, playerId in ids do
				assert(Session.voteExtraction(session, playerId, false))
			end
			Session.step(session, now)
		end
		assert(session.phase == "Preparation")
		now += 30
	end
end

simulate({ 1 })
simulate({ 1, 2, 3, 4 })

local solo = newSession({ 1 })
assert(Session.damage(solo, 1, 150, 1))
Session.step(solo, 1)
assert(solo.players[1].state == "Downed" and solo.phase ~= "Ended")
assert(Session.selfRevive(solo, 1, 1))
assert(solo.players[1].health == 75 and solo.players[1].selfRevives == 0)
assert(not Session.damage(solo, 1, 1000, 1.9))
assert(Session.damage(solo, 1, 1000, 2))
assert(not Session.selfRevive(solo, 1, 2))
Session.step(solo, 2)
assert(solo.result == "Defeat")

local team = newSession({ 11, 22 }, "dead_freight", true)
assert(Session.damage(team, 11, 200, 1))
assert(Session.beginRevive(team, 22, 11, 1))
assert(not Session.finishRevive(team, 22, 11, 3))
assert(Session.damage(team, 22, 5, 3))
assert(not Session.finishRevive(team, 22, 11, 5))
assert(Session.beginRevive(team, 22, 11, 5))
assert(Session.finishRevive(team, 22, 11, 9))
assert(team.players[11].health == 75)
assert(Session.disconnect(team, 11, 10))
assert(Session.join(team, 11, 99))
assert(team.players[11].health == 75)
assert(Session.join(team, 33, 99))
assert(Session.join(team, 44, 99))
assert(not Session.join(team, 55, 99))
assert(Session.disconnect(team, 11, 100))
assert(not Session.join(team, 11, 190))
assert(Session.join(team, 55, 190))

local reservedDowned = newSession({ 61, 62 })
assert(Session.damage(reservedDowned, 61, 200, 1))
assert(Session.beginRevive(reservedDowned, 62, 61, 1))
assert(Session.disconnect(reservedDowned, 61, 2))
assert(not Session.finishRevive(reservedDowned, 62, 61, 5))
assert(Session.join(reservedDowned, 61, 15))
assert(reservedDowned.players[61].state == "Downed" and reservedDowned.players[61].downedUntil == 31)
assert(Session.disconnect(reservedDowned, 61, 16))
assert(Session.join(reservedDowned, 61, 32))
assert(reservedDowned.players[61].state == "Eliminated")
assert(Session.setReady(reservedDowned, 62, true))
Session.step(reservedDowned, 32)
assert(reservedDowned.phase == "Wave" and reservedDowned.players[61].state == "Alive")
assert(reservedDowned.players[61].credits == Catalog.StarterCredits)

local late = newSession({ 81, 82 }, "dead_freight", true)
assert(Session.openSeats(late, 0) == 2)
Session.step(late, 12)
assert(late.phase == "Wave")
assert(Session.disconnect(late, 82, 13))
assert(Session.openSeats(late, 13) == 2)
assert(Session.join(late, 83, 13))
assert(Session.join(late, 84, 13))
assert(not Session.join(late, 85, 13) and Session.openSeats(late, 13) == 0)
assert(not Session.setReady(late, 83, true))
Session.arrive(late, 83, 14)
assert(late.players[83].credits == 500 and late.players[83].weapons[1].id == Catalog.StarterFirearm)
assert(late.players[83].firstFullRound == 2 and late.players[83].selfRevives == 0)
assert(not Session.damage(late, 83, 10, 14.5))
assert(Session.join(late, 82, 16), "the reconnect reservation must win over extra late joins")
late.questGoalRound = 1
assert(Session.defeatEnemy(late, Session.spawnNext(late), 83, Catalog.StarterFirearm))
while true do
	local enemy = Session.spawnNext(late)
	if not enemy then
		break
	end
	assert(Session.defeatEnemy(late, enemy, 81, Catalog.StarterFirearm))
end
Session.step(late, 17)
assert(late.phase == "Preparation" and late.players[83].credits == 600 and late.players[84].credits == 500)
local newcomerRecord
for _, reward in Session.drainRewards(late) do
	assert(reward.playerId ~= 84, "an avatar still loading cannot receive past round receipts")
	if reward.playerId == 83 then
		assert(not newcomerRecord and reward.final and reward.eliminations == 1 and reward.zombiesXP == 0 and not reward.firstQuest)
		newcomerRecord = reward
	end
end
assert(newcomerRecord)
Session.arrive(late, 84, 18)
Session.step(late, 32)
assert(late.phase == "Wave" and late.round == 2)
for _ = 1, late.plan.total do
	assert(Session.defeatEnemy(late, Session.spawnNext(late), 81, Catalog.StarterFirearm))
end
Session.step(late, 34)
local paid = {}
for _, reward in Session.drainRewards(late) do
	assert(reward.round == 2 and reward.zombiesXP == 100)
	paid[reward.playerId] = true
end
assert(paid[83] and paid[84])
assert(Session.leave(late, 84))
assert(not Session.join(late, 84, 34), "voluntary leave must not reset the same account's starter credits")

local cutoff = newSession({ 91, 92 }, "quarantine_zero", true)
cutoff.round = 4
assert(Session.canLateJoin(cutoff, 93, 11.99))
Session.step(cutoff, 12)
assert(cutoff.round == 5 and Session.openSeats(cutoff, 12) == 0)
assert(not Session.join(cutoff, 93, 12))
assert(Session.disconnect(cutoff, 92, 13))
assert(Session.join(cutoff, 92, 20), "round five must close late joins without closing reserved reconnects")
local closed = newSession({ 93, 94 }, "silent_ridge", false)
assert(not Session.join(closed, 95, 0) and Session.openSeats(closed, 0) == 0)

local shop = newSession({ 111 }, "silent_ridge")
local buyer = shop.players[111]
buyer.credits = 100000
assert(not Session.openZone(shop, 111, 6))
for _, zone in { 2, 3, 4, 5, 6 } do
	assert(Session.openZone(shop, 111, zone))
	assert(not Session.openZone(shop, 111, zone))
end
assert(Session.activatePowerInteraction(shop, 111, 1))
assert(not shop.powered)
assert(Session.activatePowerInteraction(shop, 111, 2))
assert(shop.powered)
for index = 1, #shop.map.records do
	assert(Session.collectRecord(shop, 111, index))
	assert(not Session.collectRecord(shop, 111, index))
end
assert(Session.activateQuest(shop, 111))
assert(not Session.activateQuest(shop, 111))

assert(Session.buySurvivalUpgrade(shop, 111, "trauma_kit"))
assert(buyer.maxHealth == 200)
assert(not Session.buySurvivalUpgrade(shop, 111, "trauma_kit"))
for _, upgrade in { "endurance", "team_medic", "supply_harness" } do
	assert(Session.buySurvivalUpgrade(shop, 111, upgrade))
end
assert(not Session.buySurvivalUpgrade(shop, 111, "quick_handling"))
assert(buyer.lethal == 2)
assert(Session.useEquipment(shop, 111, "lethal"))
assert(Session.buyEquipmentRefill(shop, 111))
assert(not Session.buyEquipmentRefill(shop, 111))
local firstOdds = Session.cacheOdds(shop, 111)
assert(firstOdds[1].probability == 0.6 and firstOdds[3].probability == 0.1)
local ninety = Session.buyCacheWeapon(shop, 111, 0.99, 0.99)
assert(ninety and Arsenal.getWeapon(ninety) and #buyer.weapons == 2)
assert(not Session.buyCacheWeapon(shop, 111, 0, 0, 2, false))
for _ = 1, 3 do
	assert(Session.buyRefit(shop, 111, 2))
end
assert(not Session.buyRefit(shop, 111, 2))
assert(Session.buyAmmo(shop, 111, 2, true))
assert(not Session.buyAmmo(shop, 111, 2, false))
assert(Session.buyCacheWeapon(shop, 111, 0, 0, 2, true) ~= ninety)
assert(buyer.weapons[2].tier == 0)

Session.step(shop, 12)
assert(shop.phase == "Wave")
local token = Session.spawnNext(shop)
assert(Session.recycleEnemy(shop, token))
assert(not Session.recycleEnemy(shop, token))
local nextToken = Session.spawnNext(shop)
assert(nextToken ~= token)
local killed, pickup = Session.defeatEnemy(shop, nextToken, 111, Catalog.StarterFirearm, nil, {
	time = 20, chanceRoll = 0, kindRoll = 0.4,
})
assert(killed and pickup)
local balance = buyer.credits
assert(Session.claimPickup(shop, 111, pickup) == "credit_bonus")
assert(buyer.credits == balance + 250 and not Session.claimPickup(shop, 111, pickup))
for index = 1, 6 do
	local receipt = "repair-" .. index
	assert(Session.rewardBarricadeRepair(shop, 111, receipt))
	assert(not Session.rewardBarricadeRepair(shop, 111, receipt))
end
assert(not Session.rewardBarricadeRepair(shop, 111, "repair-7"))
while true do
	local enemy = Session.spawnNext(shop)
	if not enemy then
		break
	end
	assert(Session.defeatEnemy(shop, enemy, 111, Catalog.StarterFirearm))
end
Session.step(shop, 22)
assert(shop.questComplete and not Session.activateQuest(shop, 111))
local completed = Session.drainRewards(shop)
assert(#completed == 2 and completed[2].firstQuest and completed[2].rewardId == shop.map.rewardId)

local function extractionSession(yesVote2, zoneParticipants)
	local session = newSession({ 1, 2 })
	session.round = 9
	Session.step(session, 12)
	for _ = 1, session.plan.total do
		assert(Session.defeatEnemy(session, Session.spawnNext(session), 1, Catalog.StarterFirearm))
	end
	Session.step(session, 20)
	assert(session.phase == "ExtractionVote")
	assert(Session.voteExtraction(session, 1, true))
	assert(Session.voteExtraction(session, 2, yesVote2))
	Session.step(session, 21)
	if yesVote2 then
		assert(session.phase == "Extraction")
		Session.step(session, 80, zoneParticipants)
		assert(session.phase == "Extraction")
		Session.step(session, 81, zoneParticipants)
	end
	return session
end

assert(extractionSession(false, {}).phase == "Preparation")
assert(extractionSession(true, {}).phase == "Preparation")
local escape = extractionSession(true, { [1] = true })
assert(escape.result == "Extracted")
local extractionRewards = Session.drainRewards(escape)
assert(#extractionRewards == 4 and extractionRewards[4].zombiesXP == 500)

print("Zombies simulations passed for rounds 1 through 100 with one to four player wave plans and full solo and four-player sessions.")
