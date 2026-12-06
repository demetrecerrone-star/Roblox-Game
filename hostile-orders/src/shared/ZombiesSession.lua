local Catalog = require(if script then script.Parent.ZombiesCatalog else "./ZombiesCatalog")
local Rules = require(if script then script.Parent.ZombiesRules else "./ZombiesRules")
local Arsenal = require(if script then script.Parent.Arsenal else "./Arsenal")

local Session = {}

local function resetLoadout(player)
	player.health = Catalog.PlayerHealth
	player.maxHealth = Catalog.PlayerHealth
	player.credits = Catalog.StarterCredits
	player.weapons = { { id = Catalog.StarterFirearm, tier = 0 } }
	player.melee = Catalog.BaselineMelee
	player.lethal = 1
	player.tactical = 1
	player.upgrades = {}
	player.upgradeCount = 0
	player.lastDamageAt = nil
	player.downedUntil = nil
	player.protectedUntil = 0
	player.state = "Alive"
end

local function newPlayer(solo)
	local player = {
		connected = true,
		departed = false,
		damageSequence = 0,
		selfRevives = if solo then 1 else 0,
		weaponXP = {},
		weaponKills = {},
		eliminations = 0,
		revives = 0,
		repairCredits = 0,
	}
	resetLoadout(player)
	return player
end

local function present(session, playerId)
	local player = session.players[playerId]
	return if player and player.connected and not player.departed then player else nil
end

local function living(session, playerId)
	local player = present(session, playerId)
	return if player and player.state == "Alive" and player.arrived ~= false then player else nil
end

local function award(session, playerId, suffix, payload)
	payload.playerId = playerId
	payload.rewardId = if payload.firstQuest then session.map.rewardId else session.id .. ":" .. suffix
	payload.mapId = session.map.id
	table.insert(session.rewards, payload)
end

local function awardCombat(session, playerId, suffix, payload)
	local player = session.players[playerId]
	payload.weaponXP = player.weaponXP
	payload.weaponKills = player.weaponKills
	payload.eliminations = player.eliminations
	payload.revives = player.revives
	award(session, playerId, suffix, payload)
	player.weaponXP = {}
	player.weaponKills = {}
	player.eliminations = 0
	player.revives = 0
end

local function awardRemainingCombat(session, playerId, suffix)
	local player = session.players[playerId]
	if player.revives > 0 or player.eliminations > 0 or next(player.weaponXP) ~= nil then
		awardCombat(session, playerId, suffix, { final = true, zombiesXP = 0 })
	end
end

local function finish(session, result)
	for playerId, player in session.players do
		if not player.departed then
			awardRemainingCombat(session, playerId, "final")
		end
	end
	session.phase = "Ended"
	session.result = result
	session.phaseEndsAt = nil
	session.enemies = {}
	session.enemyCount = 0
	session.revives = {}
end

function Session.abandon(session)
	if session.phase ~= "Ended" then
		finish(session, "Defeat")
	end
end

local function prepare(session, time)
	session.phase = "Preparation"
	session.phaseEndsAt = time + Catalog.PreparationSeconds
	session.ready = {}
	session.votes = {}
end

local function invalidateExpiredReservations(session, time)
	for _, player in session.players do
		if not player.connected and not player.departed and time >= player.reservedUntil then
			player.departed = true
			player.state = "Eliminated"
		end
	end
end

local function eliminate(session, playerId, player)
	player.state = "Eliminated"
	player.upgrades = {}
	player.upgradeCount = 0
	player.health = 0
	player.downedUntil = nil
	session.revives[playerId] = nil
	Session.cancelRevive(session, playerId)
end

function Session.eliminatePlayer(session, playerId)
	local player = present(session, playerId)
	if session.phase == "Ended" or not player or player.state == "Eliminated" then
		return false
	end
	eliminate(session, playerId, player)
	return true
end

function Session.leave(session, playerId)
	local player = session.players[playerId]
	if not player or player.departed then
		return false
	end
	awardRemainingCombat(session, playerId, "final")
	eliminate(session, playerId, player)
	player.connected = false
	player.departed = true
	player.reservedUntil = nil
	session.votes[playerId] = nil
	session.ready[playerId] = nil
	return true
end

local function canSurvive(session)
	for _, player in session.players do
		if not player.departed and (player.state == "Alive" or (player.state == "Downed" and player.selfRevives > 0)) then
			return true
		end
	end
	return false
end

function Session.new(options)
	local map = Catalog.MapById[options.mapId]
	if not map or type(options.id) ~= "string" or #options.id == 0 or #options.playerIds < 1
		or #options.playerIds > 4 or (options.solo and #options.playerIds ~= 1) then
		return nil
	end
	local solo = options.solo == true or (options.solo == nil and #options.playerIds == 1)
	local session = {
		id = options.id,
		map = map,
		solo = solo,
		lateJoin = not solo and options.lateJoin == true,
		players = {},
		round = 0,
		enemies = {},
		enemyCount = 0,
		spawnCount = 0,
		revives = {},
		rewards = {},
		pickups = {},
		nextPickupId = 0,
		dropAt = -math.huge,
		zones = { [1] = true },
		powerInteractions = {},
		powered = false,
		questRecords = {},
		questRecordCount = 0,
	}
	for _, playerId in options.playerIds do
		if type(playerId) ~= "number" or playerId % 1 ~= 0 or session.players[playerId] then
			return nil
		end
		session.players[playerId] = newPlayer(solo)
	end
	prepare(session, options.now)
	return session
end

function Session.disconnect(session, playerId, time)
	local player = present(session, playerId)
	if not player or session.phase == "Ended" then
		return false
	end
	player.connected = false
	player.reservedUntil = time + Catalog.ReconnectSeconds
	session.votes[playerId] = nil
	session.ready[playerId] = nil
	Session.cancelRevive(session, playerId)
	if session.revives[playerId] then
		session.revives[playerId] = nil
	end
	return true
end

function Session.hasReconnectSeat(session, playerId, time)
	local player = session.players[playerId]
	return session.phase ~= "Ended" and player ~= nil and not player.connected and not player.departed
		and player.reservedUntil > time
end

function Session.openSeats(session, time)
	if not session.lateJoin or session.round >= Catalog.LateJoinCutoffRound
		or (session.phase ~= "Preparation" and session.phase ~= "Wave") then
		return 0
	end
	local occupied, hasLivingPlayer = 0, false
	for playerId, player in session.players do
		if player.connected or Session.hasReconnectSeat(session, playerId, time) then
			occupied += 1
		end
		if player.connected and player.arrived ~= false and player.state == "Alive" then
			hasLivingPlayer = true
		end
	end
	return if hasLivingPlayer then math.max(0, 4 - occupied) else 0
end

function Session.canLateJoin(session, playerId, time)
	return type(playerId) == "number" and playerId % 1 == 0
		and session.players[playerId] == nil and Session.openSeats(session, time) > 0
end

function Session.arrive(session, playerId, time)
	local player = present(session, playerId)
	if player and player.arrived == false then
		player.arrived = true
		player.firstFullRound = math.max(player.firstFullRound, session.round + 1)
		player.protectedUntil = time + Catalog.ReviveProtectionSeconds
	end
end

function Session.join(session, playerId, time)
	if session.phase == "Ended" or type(playerId) ~= "number" or playerId % 1 ~= 0 then
		return false
	end
	invalidateExpiredReservations(session, time)
	local player = session.players[playerId]
	if player then
		if player.connected or player.departed then
			return false
		end
		player.connected = true
		player.reservedUntil = nil
		if player.state == "Downed" and time >= player.downedUntil then
			eliminate(session, playerId, player)
		end
		return true
	end
	if not Session.canLateJoin(session, playerId, time) then
		return false
	end
	local newcomer = newPlayer(false)
	newcomer.arrived = false
	newcomer.firstFullRound = session.round + 1
	session.players[playerId] = newcomer
	return true
end

function Session.setReady(session, playerId, isReady)
	if session.phase ~= "Preparation" or not living(session, playerId) then
		return false
	end
	session.ready[playerId] = isReady == true
	return true
end

local function beginWave(session)
	local count = 0
	for _, player in session.players do
		if player.connected and player.arrived ~= false then
			count += 1
			if player.state == "Eliminated" then
				resetLoadout(player)
			end
		end
		player.repairCredits = 0
	end
	if count == 0 then
		return false
	end

	session.round += 1
	session.plan = Rules.roundPlan(session.round, count)
	session.pending = table.clone(session.plan.counts)
	session.repairReceipts = {}
	session.spawnCount = 0
	session.nextType = 1
	session.phase = "Wave"
	session.phaseEndsAt = nil
	return true
end

function Session.spawnNext(session)
	if session.phase ~= "Wave" or session.enemyCount >= session.plan.concurrency then
		return nil
	end
	local hasLivingPlayer = false
	for _, player in session.players do
		if player.connected and player.arrived ~= false and player.state == "Alive" then
			hasLivingPlayer = true
			break
		end
	end
	if not hasLivingPlayer then
		return nil
	end
	local index
	if session.pending[8] > 0 then
		index = 8
	else
		for offset = 0, 6 do
			local attempt = (session.nextType + offset - 1) % 7 + 1
			if session.pending[attempt] > 0 then
				index = attempt
				session.nextType = attempt % 7 + 1
				break
			end
		end
	end
	if not index then
		return nil
	end

	session.pending[index] -= 1
	session.spawnCount += 1
	session.enemyCount += 1
	local token = string.format("%d:%d", session.round, session.spawnCount)
	session.enemies[token] = index
	local enemy = Catalog.Enemies[index]
	return token, enemy, Rules.infectedStats(session.plan, enemy)
end

function Session.recycleEnemy(session, token)
	local index = session.enemies[token]
	if session.phase ~= "Wave" or not index then
		return false
	end
	session.pending[index] += 1
	session.enemies[token] = nil
	session.enemyCount -= 1
	return true
end

local function tryDrop(session, time, eligibilityRoll, typeRoll)
	if time < session.dropAt + Catalog.DropCooldown then
		return nil
	end
	local eligible = false
	for _, player in session.players do
		if player.connected and player.arrived ~= false and player.state == "Alive" then
			eligible = true
			break
		end
	end
	local pickup = eligible and Rules.pickup(eligibilityRoll, typeRoll)
	if not pickup then
		return nil
	end
	session.nextPickupId += 1
	session.dropAt = time
	local token = session.nextPickupId
	session.pickups[token] = pickup
	return token, pickup
end

local function recordWeaponXP(player, weaponId, kind, eliminated)
	if type(weaponId) ~= "string" or not Arsenal.WeaponsById[weaponId] then
		return
	end
	local credit = Catalog.WeaponXP[kind]
	player.weaponXP[weaponId] = math.min(Catalog.WeaponXP.roundCap, (player.weaponXP[weaponId] or 0) + credit)
	if eliminated then
		player.weaponKills[weaponId] = (player.weaponKills[weaponId] or 0) + 1
	end
end

function Session.defeatEnemy(session, token, killerId, weaponId, assists, drop)
	local index = session.enemies[token]
	if session.phase ~= "Wave" or not index then
		return false
	end
	session.enemies[token] = nil
	session.enemyCount -= 1

	local kind = if index == 1 then "basic" elseif index == 8 then "boss" else "special"
	local killer = present(session, killerId)
	if killer and killer.arrived ~= false and killer.state ~= "Eliminated" then
		killer.credits += Catalog.Reward[kind]
		killer.eliminations += 1
		recordWeaponXP(killer, weaponId, kind, true)
	end
	for playerId, assistWeaponId in assists or {} do
		local assistant = present(session, playerId)
		if playerId ~= killerId and assistant and assistant.arrived ~= false and assistant.state ~= "Eliminated" then
			assistant.credits += if index == 8 then Catalog.Reward.boss else Catalog.Reward.assist
			if index == 8 then
				recordWeaponXP(assistant, assistWeaponId, "boss", false)
			end
		end
	end
	-- A drop attempt is tied to this enemy token and a valid server-provided location.
	if killer and killer.arrived ~= false and killer.state ~= "Eliminated" and drop then
		local pickupToken, pickupId = tryDrop(session, drop.time, drop.chanceRoll, drop.kindRoll)
		return true, pickupToken, pickupId
	end
	return true
end

function Session.claimPickup(session, playerId, token)
	if not living(session, playerId) or session.phase == "Ended" or not session.pickups[token] then
		return nil
	end

	local pickup = session.pickups[token]
	session.pickups[token] = nil
	if pickup == "credit_bonus" or pickup == "emergency_aid" or pickup == "supply_charge" then
		for _, player in session.players do
			if player.connected and player.arrived ~= false and player.state == "Alive" then
				if pickup == "credit_bonus" then
					player.credits += 250
				elseif pickup == "emergency_aid" then
					player.health = math.min(player.maxHealth, player.health + 50)
				else
					local capacity = 1 + (if player.upgrades.supply_harness then 1 else 0)
					player.lethal = math.min(capacity, player.lethal + 1)
					player.tactical = math.min(capacity, player.tactical + 1)
				end
			end
		end
	end
	-- The engine owns ammo counts and physical barricades.
	return pickup
end

function Session.damage(session, playerId, amount, time)
	local player = living(session, playerId)
	if not player or session.phase == "Ended" or player.protectedUntil > time
		or type(amount) ~= "number" or not (amount > 0 and amount < math.huge) then
		return false
	end

	player.health = math.max(0, player.health - amount)
	player.lastDamageAt = time
	player.damageSequence += 1
	if player.health == 0 then
		player.state = "Downed"
		player.downedUntil = time + Catalog.BleedoutSeconds
	end
	return true
end

function Session.regenerate(session, playerId, time, elapsed, rate)
	local player = living(session, playerId)
	if not player or session.phase == "Ended" or not player.lastDamageAt then
		return false
	end

	local delay = if player.upgrades.rapid_recovery then Catalog.UpgradeById.rapid_recovery.regenerationDelay else Catalog.RegenerationDelay
	local availableTime = math.min(elapsed, time - player.lastDamageAt - delay)
	if availableTime <= 0 then
		return false
	end
	player.health = math.min(player.maxHealth, player.health + rate * availableTime)
	return true
end

local function reanimate(player, time)
	player.health = player.maxHealth * 0.5
	player.protectedUntil = time + Catalog.ReviveProtectionSeconds
	player.lastDamageAt = time
	player.downedUntil = nil
	player.state = "Alive"
end

function Session.selfRevive(session, playerId, time)
	local player = present(session, playerId)
	if not player or session.phase == "Ended" or player.state ~= "Downed"
		or player.selfRevives == 0 or time >= player.downedUntil then
		return false
	end
	player.selfRevives -= 1
	reanimate(player, time)
	return true
end

function Session.beginRevive(session, medicId, targetId, time)
	local medic = living(session, medicId)
	local target = present(session, targetId)
	if session.phase == "Ended" or not medic or not target or target.state ~= "Downed"
		or session.revives[targetId] or time >= target.downedUntil then
		return false
	end
	for _, revive in session.revives do
		if revive.medicId == medicId then
			return false
		end
	end

	local seconds = if medic.upgrades.team_medic then Catalog.UpgradeById.team_medic.reviveSeconds else Catalog.ReviveSeconds
	session.revives[targetId] = { medicId = medicId, endsAt = time + seconds, damageSequence = medic.damageSequence }
	return true
end

function Session.cancelRevive(session, medicId)
	for targetId, revive in session.revives do
		if revive.medicId == medicId then
			session.revives[targetId] = nil
			return true
		end
	end
	return false
end

function Session.finishRevive(session, medicId, targetId, time)
	local revive = session.revives[targetId]
	local medic = living(session, medicId)
	local target = present(session, targetId)
	if not revive or revive.medicId ~= medicId or time < revive.endsAt then
		return false
	end

	session.revives[targetId] = nil
	if session.phase == "Ended" or not medic or medic.damageSequence ~= revive.damageSequence
		or not target or target.state ~= "Downed" or time >= target.downedUntil then
		return false
	end

	medic.revives += 1
	reanimate(target, time)
	return true
end

function Session.voteExtraction(session, playerId, accept)
	local player = present(session, playerId)
	if session.phase ~= "ExtractionVote" or not player or player.arrived == false or player.state == "Eliminated" then
		return false
	end
	session.votes[playerId] = accept == true
	return true
end

local function waveIsClear(session)
	if session.enemyCount > 0 then
		return false
	end
	for _, remaining in session.pending do
		if remaining > 0 then
			return false
		end
	end
	return true
end

local function completeWave(session, time)
	for playerId, player in session.players do
		if not player.departed and player.arrived ~= false then
			if session.round >= (player.firstFullRound or 1) then
				player.credits += Catalog.Reward.round
				awardCombat(session, playerId, "round:" .. session.round, {
					zombiesXP = Catalog.ZombiesXP.round,
					round = session.round,
				})
				if session.questGoalRound and session.round >= session.questGoalRound then
					award(session, playerId, "quest", { zombiesXP = Catalog.ZombiesXP.firstQuest, firstQuest = true })
				end
			else
				awardRemainingCombat(session, playerId, "participation:" .. session.round)
			end
		end
	end
	if session.questGoalRound and session.round >= session.questGoalRound then
		session.questComplete = true
		session.questGoalRound = nil
	end

	if session.plan.extractionEligible then
		session.phase = "ExtractionVote"
		session.phaseEndsAt = time + Catalog.VoteSeconds
		session.votes = {}
	else
		prepare(session, time)
	end
end

local function resolveExtractionVote(session, time)
	local eligible = 0
	local yes = 0
	local total = 0
	for playerId, player in session.players do
		if player.connected and player.arrived ~= false and player.state ~= "Eliminated" then
			eligible += 1
			if session.votes[playerId] ~= nil then
				total += 1
				if session.votes[playerId] then
					yes += 1
				end
			end
		end
	end
	if eligible == 0 or (total < eligible and time < session.phaseEndsAt) then
		return
	end
	if yes > eligible / 2 then
		session.phase = "Extraction"
		session.phaseEndsAt = time + Catalog.ExtractionSeconds
	else
		prepare(session, time)
	end
end

function Session.step(session, time, extractionParticipants)
	if session.phase == "Ended" then
		return
	end
	invalidateExpiredReservations(session, time)
	for playerId, player in session.players do
		if player.state == "Downed" and time >= player.downedUntil then
			eliminate(session, playerId, player)
		end
	end
	if not canSurvive(session) then
		finish(session, "Defeat")
		return
	end
	if session.phase == "Preparation" then
		local eligible, ready = 0, 0
		for playerId, player in session.players do
			if player.connected and player.arrived ~= false and player.state == "Alive" then
				eligible += 1
				ready += if session.ready[playerId] then 1 else 0
			end
		end
		if (eligible > 0 and ready == eligible) or time >= session.phaseEndsAt then
			beginWave(session)
		end
	elseif session.phase == "Wave" and waveIsClear(session) then
		completeWave(session, time)
	elseif session.phase == "ExtractionVote" then
		resolveExtractionVote(session, time)
	elseif session.phase == "Extraction" and time >= session.phaseEndsAt then
		Session.completeExtraction(session, time, extractionParticipants or {})
	end
end

function Session.completeExtraction(session, time, participantsInZone)
	if session.phase ~= "Extraction" or time < session.phaseEndsAt or not canSurvive(session) then
		return false
	end
	local reachedZone = false
	for playerId in participantsInZone do
		if living(session, playerId) then
			reachedZone = true
			break
		end
	end
	if not reachedZone then
		prepare(session, time)
		return false
	end
	for playerId, player in session.players do
		if not player.departed and player.arrived ~= false then
			awardCombat(session, playerId, "extraction", { zombiesXP = Catalog.ZombiesXP.extraction, extracted = true })
		end
	end
	finish(session, "Extracted")
	return true
end

local function canBuy(session, playerId, price)
	local player = living(session, playerId)
	return if session.phase ~= "Ended" and player and player.credits >= price then player else nil
end

function Session.openZone(session, playerId, zone)
	if type(zone) ~= "number" or not session.map.zones[zone] or session.zones[zone] then
		return false
	end
	local accessible = false
	for _, pair in session.map.connections do
		if (pair[1] == zone and session.zones[pair[2]]) or (pair[2] == zone and session.zones[pair[1]]) then
			accessible = true
			break
		end
	end
	local price = Catalog.DoorPrices[if zone <= 3 then 1 elseif zone <= 5 then 2 else 3]
	local buyer = accessible and canBuy(session, playerId, price)
	if not buyer then
		return false
	end
	buyer.credits -= price
	session.zones[zone] = true
	return true
end

function Session.activatePowerInteraction(session, playerId, index)
	if session.phase == "Ended" or not living(session, playerId) or not session.zones[session.map.powerZone]
		or type(index) ~= "number" or not session.map.powerInteractions[index] or session.powerInteractions[index] then
		return false
	end
	session.powerInteractions[index] = true
	session.powered = session.powerInteractions[1] == true and session.powerInteractions[2] == true
	return true
end

function Session.collectRecord(session, playerId, index)
	if session.phase == "Ended" or not living(session, playerId) or not session.powered
		or type(index) ~= "number" or not session.map.records[index] or session.questRecords[index]
		or not session.zones[session.map.recordZones[index]] then
		return false
	end
	session.questRecords[index] = true
	session.questRecordCount += 1
	return true
end

function Session.activateQuest(session, playerId)
	if session.phase == "Ended" or not living(session, playerId) or session.questRecordCount ~= 3
		or session.questGoalRound or session.questComplete then
		return false
	end
	session.questGoalRound = session.round + 1
	return true
end

function Session.buySurvivalUpgrade(session, playerId, upgradeId)
	local upgrade = Catalog.UpgradeById[upgradeId]
	if not upgrade or not session.powered then
		return false
	end
	local player = canBuy(session, playerId, upgrade.price)
	if not player or player.upgrades[upgradeId] or player.upgradeCount >= Catalog.MaxSurvivalUpgrades then
		return false
	end
	player.credits -= upgrade.price
	player.upgrades[upgradeId] = true
	player.upgradeCount += 1
	if upgrade.extraHealth then
		player.maxHealth += upgrade.extraHealth
		player.health += upgrade.extraHealth
	end
	if upgrade.extraEquipment then
		player.lethal += upgrade.extraEquipment
		player.tactical += upgrade.extraEquipment
	end
	return true
end

function Session.buyRefit(session, playerId, slot)
	local player = living(session, playerId)
	local weapon = player and player.weapons[slot]
	local tier = weapon and Catalog.Refits[weapon.tier + 1]
	if not session.powered or not tier or not canBuy(session, playerId, tier.price) then
		return false
	end
	player.credits -= tier.price
	weapon.tier += 1
	return true
end

function Session.cacheOdds(session, playerId)
	local player = living(session, playerId)
	if not player then
		return {}
	end
	local excluded = {}
	for _, weapon in player.weapons do
		excluded[weapon.id] = true
	end
	return Rules.cacheTiers(Arsenal.Weapons, excluded)
end

local function weaponSlot(buyer, requestedSlot, confirmed)
	local nextSlot = #buyer.weapons + 1
	if nextSlot <= 2 then
		return nextSlot
	end
	if (requestedSlot == 1 or requestedSlot == 2) and confirmed == true then
		return requestedSlot
	end
	return nil
end

function Session.buyCacheWeapon(session, playerId, rarityRoll, itemRoll, requestedSlot, confirmed)
	local buyer = canBuy(session, playerId, Catalog.CachePrice)
	local slot = buyer and weaponSlot(buyer, requestedSlot, confirmed)
	if not slot then
		return nil
	end
	local weaponId = Rules.cacheWeapon(Session.cacheOdds(session, playerId), rarityRoll, itemRoll)
	if not weaponId then
		return nil
	end

	buyer.credits -= Catalog.CachePrice
	buyer.weapons[slot] = { id = weaponId, tier = 0 }
	return weaponId, slot
end

function Session.buyRackWeapon(session, playerId, weaponId, price, requestedSlot, confirmed)
	local weapon = Arsenal.WeaponsById[weaponId]
	if not weapon or weapon.category == "melee" or type(price) ~= "number" or not (price >= 750 and price <= 2000) then
		return nil
	end
	local buyer = canBuy(session, playerId, price)
	if not buyer then
		return nil
	end
	for slot, owned in buyer.weapons do
		if owned.id == weaponId then
			return nil, slot
		end
	end
	local slot = weaponSlot(buyer, requestedSlot, confirmed)
	if not slot then
		return nil
	end
	buyer.credits -= price
	buyer.weapons[slot] = { id = weaponId, tier = 0 }
	return slot
end

function Session.buyAmmo(session, playerId, slot, canRefill)
	local player = living(session, playerId)
	local weapon = player and player.weapons[slot]
	if not weapon or not canRefill then
		return false
	end
	local tier = Catalog.Refits[weapon.tier]
	local price = if tier then tier.ammoPrice else 250
	if not canBuy(session, playerId, price) then
		return false
	end
	player.credits -= price
	return true
end

function Session.useEquipment(session, playerId, equipmentSlot)
	local player = living(session, playerId)
	if not player or session.phase == "Ended" or (equipmentSlot ~= "lethal" and equipmentSlot ~= "tactical")
		or player[equipmentSlot] == 0 then
		return false
	end
	player[equipmentSlot] -= 1
	return true
end

function Session.buyEquipmentRefill(session, playerId)
	local buyer = canBuy(session, playerId, Catalog.EquipmentRefillPrice)
	if not buyer then
		return false
	end
	local capacity = 1 + (if buyer.upgrades.supply_harness then 1 else 0)
	if buyer.lethal == capacity and buyer.tactical == capacity then
		return false
	end
	buyer.credits -= Catalog.EquipmentRefillPrice
	buyer.lethal = capacity
	buyer.tactical = capacity
	return true
end

function Session.rewardBarricadeRepair(session, playerId, receipt)
	local player = living(session, playerId)
	if not player or session.phase ~= "Wave" or player.repairCredits >= Catalog.Reward.repairCap
		or type(receipt) ~= "string" or session.repairReceipts[receipt] then
		return false
	end
	session.repairReceipts[receipt] = true
	player.credits += Catalog.Reward.repair
	player.repairCredits += Catalog.Reward.repair
	return true
end

function Session.drainRewards(session)
	local rewards = session.rewards
	session.rewards = {}
	return rewards
end

return table.freeze(Session)
