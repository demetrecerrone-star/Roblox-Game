local Debris = game:GetService("Debris")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local shared = ReplicatedStorage:WaitForChild("HostileOrders")
local Arsenal = require(shared:WaitForChild("Arsenal"))
local Catalog = require(shared:WaitForChild("ZombiesCatalog"))
local Rules = require(shared:WaitForChild("ZombiesRules"))
local Session = require(shared:WaitForChild("ZombiesSession"))
local Combat = require(script.Parent:WaitForChild("CombatService"))
local Infected = require(script.Parent:WaitForChild("ZombiesInfected"))
local Maps = require(script.Parent:WaitForChild("ZombiesMap"))
local Profiles = require(script.Parent:WaitForChild("ProfileService"))

local Zombies = {}
local sessions = {}
local mapSlots = {}

local function clock()
	return Workspace:GetServerTimeNow()
end

local function getPlayerState(run)
	return run.session.players[run.player.UserId]
end

local function attribute(player, name, value)
	local key = "Zombies" .. name
	if player:GetAttribute(key) ~= value then
		player:SetAttribute(key, value)
	end
end

local function status(run, message)
	attribute(run.player, "Objective", message)
	attribute(run.player, "Notice", message)
end

local function reflect(run, now)
	local player = run.player
	local session = run.session
	local participant = getPlayerState(run)
	attribute(player, "Phase", session.phase)
	attribute(player, "Round", session.round)
	attribute(player, "Credits", participant.credits)
	attribute(player, "Health", math.ceil(participant.health))
	attribute(player, "MaxHealth", participant.maxHealth)
	attribute(player, "State", participant.state)
	local deadline = if participant.state == "Downed" and session.phase ~= "Ended" then participant.downedUntil else session.phaseEndsAt
	attribute(player, "Remaining", if deadline then math.max(0, math.ceil(deadline - now)) else 0)
	attribute(player, "Result", session.result or "")
	attribute(player, "SelfRevives", participant.selfRevives)
	attribute(player, "Enemies", session.enemyCount + run.extractionEnemies)
	attribute(player, "Powered", session.powered)
	attribute(player, "Records", session.questRecordCount)
	attribute(player, "QuestComplete", session.questComplete == true)
end

local function syncHealth(run)
	local avatar = run.character
	local target = avatar and avatar:FindFirstChildOfClass("Humanoid")
	if not target or target.Health <= 0 then
		return
	end
	local participant = getPlayerState(run)
	target.MaxHealth = participant.maxHealth
	local health = math.max(1, participant.health)
	if target.Health ~= health then
		target.Health = health
	end
	avatar:SetAttribute("LethalReady", participant.lethal > 0)
	avatar:SetAttribute("TacticalReady", participant.tactical > 0)
	avatar:SetAttribute("perk.quick-hands", participant.upgrades.quick_handling == true)
	avatar:SetAttribute("perk.fleetfoot", participant.upgrades.endurance == true)
end

local function queueRewards(run)
	for _, reward in Session.drainRewards(run.session) do
		reward.finishedAt = os.time()
		table.insert(run.pendingRewards, reward)
	end
end

local function sendRewards(run)
	if run.savingRewards or #run.pendingRewards == 0 then
		return
	end
	run.savingRewards = true
	task.spawn(function()
		while #run.pendingRewards > 0 do
			local reward = run.pendingRewards[1]
			local ok, recorded, reason = pcall(Profiles.awardZombies, run.player, reward.rewardId, reward)
			if not ok or (not recorded and reason == "unavailable") then
				break
			end
			table.remove(run.pendingRewards, 1)
		end
		run.savingRewards = false
	end)
end

local function addPrompt(run, part, objectText, actionText, callback)
	return Maps.addPrompt(part, objectText, actionText, function(player)
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if player ~= run.player or sessions[player] ~= run or not root or run.session.phase == "Ended"
			or (root.Position - part.Position).Magnitude > 13 or getPlayerState(run).state ~= "Alive" then
			return
		end
		local obstruction = Workspace:Raycast(root.Position, part.Position - root.Position, run.rays)
		if obstruction and obstruction.Instance ~= part then
			return
		end
		callback(player)
		reflect(run, clock())
	end)
end

local function removeEnemy(run, enemy)
	run.enemies[enemy.model] = nil
	enemy.model:Destroy()
end

local function clearEnemies(run)
	for _, enemy in run.enemies do
		removeEnemy(run, enemy)
	end
	for _, hazard in run.hazards do
		hazard.part:Destroy()
	end
	table.clear(run.hazards)
end

local function makeHazard(run, position, now)
	if #run.hazards >= 4 then
		return
	end
	local marker = Instance.new("Part")
	marker.Name = "Contamination Warning"
	marker.Anchored = true
	marker.CanCollide, marker.CanTouch, marker.CanQuery = false, false, false
	marker.Shape = Enum.PartType.Cylinder
	marker.Material = Enum.Material.Neon
	marker.Color = Color3.fromRGB(203, 142, 74)
	marker.Transparency = 0.52
	marker.Size = Vector3.new(0.05, 11, 11)
	marker.CFrame = CFrame.new(position.X, 0.12, position.Z) * CFrame.Angles(0, 0, math.pi * 0.5)
	marker.Parent = run.map.effects
	table.insert(run.hazards, { part = marker, expiresAt = now + 5, nextDamageAt = now + 0.75 })
end

local function makePickup(run, position, token, pickup)
	local item = Instance.new("Part")
	item.Name = pickup
	item.Anchored = true
	item.CanCollide, item.CanTouch, item.CanQuery = false, false, false
	item.Material = Enum.Material.Neon
	item.Color = run.map.accent
	item.Size = Vector3.new(1.1, 1.1, 1.1)
	item.CFrame = CFrame.new(position.X, 1.25, position.Z) * CFrame.Angles(0, math.rad(45), math.rad(45))
	item.Parent = run.map.effects
	local name = pickup
	for _, candidate in Catalog.Pickups do
		if candidate.id == pickup then
			name = candidate.name
			break
		end
	end
	addPrompt(run, item, name, "Collect", function(player)
		local collected = Session.claimPickup(run.session, player.UserId, token)
		if collected then
			if collected == "ammo_supply" then
				Combat.Restock(player)
			end
			status(run, name .. " collected")
			item:Destroy()
		end
	end)
	task.delay(20, function()
		if item.Parent then
			run.session.pickups[token] = nil
			item:Destroy()
		end
	end)
end

local function refreshedBuy(run, player, result, slot, name)
	if result then
		Combat.RefreshLoadout(player, slot)
		status(run, name)
	else
		status(run, "Check credits and the selected slot.")
	end
end

local function allowReplace(run, key)
	if #getPlayerState(run).weapons < 2 then
		run.confirm = nil
		return true
	end
	if run.confirm and run.confirm.key == key and run.confirm.untilTime > clock() then
		run.confirm = nil
		return true
	end
	run.confirm = { key = key, untilTime = clock() + 5 }
	status(run, "Interact again to replace your second firearm.")
	return false
end

local function populateStations(run)
	local session, map = run.session, run.map
	for zone, gate in map.gates do
		local price = Catalog.DoorPrices[if zone <= 3 then 1 elseif zone <= 5 then 2 else 3]
		addPrompt(run, gate, session.map.zones[zone], "Open  " .. price, function(player)
			if Session.openZone(session, player.UserId, zone) then
				status(run, session.map.zones[zone] .. " opened")
				gate:Destroy()
			else
				status(run, "A connected zone and " .. price .. " credits are required.")
			end
		end)
	end

	local weaponId = if session.map.id == "quarantine_zero" then "weapon.smg.01"
		elseif session.map.id == "dead_freight" then "weapon.shotgun.01" else "weapon.ar.01"
	local weaponName = Arsenal.WeaponsById[weaponId].displayName
	local rack = Maps.makeStation(map, 1, "Supply Rack", Vector3.new(-8, 1.4, 9))
	addPrompt(run, rack, weaponName, "Buy  750", function(player)
		if not allowReplace(run, "rack") then
			return
		end
		local slot = Session.buyRackWeapon(session, player.UserId, weaponId, 750, 2, true)
		refreshedBuy(run, player, slot ~= nil, slot, weaponName .. " supplied")
	end)

	local ammo = Maps.makeStation(map, 1, "Ammunition", Vector3.new(8, 1.4, 9))
	addPrompt(run, ammo, "Ammunition", "Refill  250+", function(player)
		local slot = Combat.GetEquippedSlot(player)
		local owner = getPlayerState(run)
		local weapon = owner.weapons[slot]
		local tier = weapon and Catalog.Refits[weapon.tier]
		local price = if tier then tier.ammoPrice else 250
		if weapon and owner.credits >= price and Combat.Restock(player, slot) and Session.buyAmmo(session, player.UserId, slot, true) then
			status(run, "Reserve ammo refilled")
		else
			status(run, "Equip a firearm with room in reserve and enough credits.")
		end
	end)

	local charges = Maps.makeStation(map, 1, "Equipment Supply", Vector3.new(8, 1.4, -9))
	addPrompt(run, charges, "Equipment Supply", "Refill  300", function(player)
		if Session.buyEquipmentRefill(session, player.UserId) then
			syncHealth(run)
			status(run, "Equipment replenished")
		else
			status(run, "Charges are full or credits are insufficient.")
		end
	end)

	local cache = Maps.makeStation(map, 1, "Supply Cache", Vector3.new(0, 1.4, -9))
	addPrompt(run, cache, "Supply Cache · 60/30/10", "Open  950", function(player)
		if not allowReplace(run, "cache") then
			return
		end
		local granted, slot = Session.buyCacheWeapon(session, player.UserId, run.random:NextNumber(),
			run.random:NextNumber(), 2, true)
		local label = granted and Arsenal.WeaponsById[granted].displayName
		refreshedBuy(run, player, granted ~= nil, slot, (label or "Firearm") .. " supplied")
	end)

	for index, label in session.map.powerInteractions do
		local component = Maps.makeStation(map, session.map.powerZone, label, Vector3.new(if index == 1 then -8 else 8, 1.4, 8))
		local prompt
		prompt = addPrompt(run, component, label, "Activate", function(player)
			if Session.activatePowerInteraction(session, player.UserId, index) then
				prompt.Enabled = false
				status(run, if session.powered then "Facility power restored" else "One more interaction restores power.")
			end
		end)
	end
	for index, label in session.map.records do
		local record = Maps.makeStation(map, session.map.recordZones[index], label, Vector3.new(6, 1.4, if index == 2 then -7 else 6))
		local prompt
		prompt = addPrompt(run, record, label, "Recover", function(player)
			if Session.collectRecord(session, player.UserId, index) then
				prompt.Enabled = false
				status(run, label .. " recovered")
			else
				status(run, "Restore facility power first.")
			end
		end)
	end
	local relay = Maps.makeStation(map, session.map.extractionZone, "Evidence Terminal", Vector3.new(0, 1.4, -10))
	addPrompt(run, relay, session.map.objective, "Start objective", function(player)
		if Session.activateQuest(session, player.UserId) then
			status(run, "Evidence ready. Survive through wave " .. session.questGoalRound .. ".")
		else
			status(run, "Recover all three records first.")
		end
	end)

	local refit = Maps.makeStation(map, session.map.powerZone, "Field Refit", Vector3.new(0, 1.4, -8))
	addPrompt(run, refit, "Field Refit", "Upgrade  5,000+", function(player)
		if Session.buyRefit(session, player.UserId, Combat.GetEquippedSlot(player)) then
			status(run, "Firearm refit applied")
		else
			status(run, "Check power, firearm refit tier and credits.")
		end
	end)

	local upgradeOffsets = { Vector3.new(-8, 1.4, -2), Vector3.new(8, 1.4, -2) }
	for index, upgrade in Catalog.Upgrades do
		local zone = 2 + math.floor((index - 1) / #upgradeOffsets)
		local station = Maps.makeStation(map, zone, upgrade.name, upgradeOffsets[(index - 1) % #upgradeOffsets + 1])
		addPrompt(run, station, upgrade.name, "Buy  " .. upgrade.price, function(player)
			if Session.buySurvivalUpgrade(session, player.UserId, upgrade.id) then
				status(run, upgrade.name .. " equipped")
			else
				status(run, "Check power, credits and your four-upgrade limit.")
			end
		end)
	end
end

local function selectSpawn(run, playerPosition)
	local options = {}
	for index, spawns in run.map.spawnByZone do
		if run.session.zones[index] then
			for _, position in spawns do
				local distance = (position - playerPosition).Magnitude
				if distance >= 13 then
					local occupied = false
					for _, actor in run.enemies do
						if (actor.model:GetPivot().Position - position).Magnitude < 4 then
							occupied = true
							break
						end
					end
					if not occupied then
						local cover = Workspace:Raycast(playerPosition, position - playerPosition, run.rays)
						local concealment = if cover then 30 else 0
						table.insert(options, { position = position, priority = distance + concealment + 16 * run.random:NextNumber() })
					end
				end
			end
		end
	end
	table.sort(options, function(a, b)
		return a.priority > b.priority
	end)
	return if options[1] then options[1].position else nil
end

local function updateSpawns(run, root, now)
	local session = run.session
	if now < run.nextSpawn or getPlayerState(run).state ~= "Alive" then
		return
	end
	if session.phase ~= "Wave" and session.phase ~= "Extraction" then
		return
	end
	local position = selectSpawn(run, root.Position)
	if not position then
		return
	end

	local token, enemy, stats
	if session.phase == "Wave" then
		token, enemy, stats = Session.spawnNext(session)
	elseif run.extractionEnemies < 8 then
		enemy = Catalog.EnemyById[if run.random:NextNumber() > 0.45 then "runner" else "drifter"]
		stats = Rules.infectedStats(session.plan, enemy)
	end
	if not enemy then
		return
	end
	local actor = Infected.spawn(run.map.entities, position, enemy, stats)
	actor.token = token
	actor.nextSpecialAt = now + 3
	run.enemies[actor.model] = actor
	if not token then
		run.extractionEnemies += 1
	end
	run.nextSpawn = now + (if session.phase == "Extraction" then 1.0 else 0.52)
end

local function retireEnemy(run, enemy)
	if enemy.token then
		Session.recycleEnemy(run.session, enemy.token)
	else
		run.extractionEnemies -= 1
	end
	removeEnemy(run, enemy)
end

local function updateEnemies(run, root, now, delta)
	local playerId = run.player.UserId
	for _, actor in run.enemies do
		local damage = Infected.tick(actor, root.Position, run.rays, now, delta)
		if damage then
			Session.damage(run.session, playerId, damage, now)
		end
		if now - actor.lastMoveAt >= 12 then
			retireEnemy(run, actor)
		elseif actor.type == "shrieker" and now >= actor.nextSpecialAt then
			actor.nextSpecialAt = now + 9
			local position = actor.model:GetPivot().Position
			for _, candidate in run.enemies do
				if candidate ~= actor and (candidate.model:GetPivot().Position - position).Magnitude <= 24 then
					candidate.rousedUntil = now + 3
				end
			end
		end
	end
	for index = #run.hazards, 1, -1 do
		local hazard = run.hazards[index]
		if now >= hazard.expiresAt then
			hazard.part:Destroy()
			table.remove(run.hazards, index)
		elseif now >= hazard.nextDamageAt and (hazard.part.Position - root.Position).Magnitude < 6.5 then
			hazard.nextDamageAt = now + 1
			Session.damage(run.session, playerId, 8, now)
		end
	end
end

local function step(run, now, delta)
	local session = run.session
	local character = run.character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not root or character ~= run.player.Character then
		return
	end
	local previousPhase = session.phase
	if previousPhase ~= "Ended" then
		local offset = root.Position - run.map.origin
		if math.abs(offset.X) > run.map.halfWidth + 4 or math.abs(offset.Z) > run.map.halfDepth + 4 or offset.Y < -3 or offset.Y > 35 then
			character:PivotTo(Zombies.getSpawn(run.player))
		end
		local claimants = {}
		if previousPhase == "Extraction" then
			local target = run.map.centerByZone[session.map.extractionZone]
			if (root.Position - target).Magnitude < 16 then
				claimants[run.player.UserId] = true
			end
		end
		Session.regenerate(session, run.player.UserId, now, delta, 19)
		Session.step(session, now, claimants)
		if session.phase == "Extraction" and previousPhase ~= "Extraction" then
			session.zones[session.map.extractionZone] = true
			local gate = run.map.gates[session.map.extractionZone]
			if gate and gate.Parent then
				gate:Destroy()
			end
			status(run, "Reach " .. session.map.zones[session.map.extractionZone] .. " and survive.")
		elseif session.phase == "Wave" and previousPhase ~= "Wave" then
			status(run, session.plan.kind .. " wave")
		elseif session.phase == "ExtractionVote" and previousPhase ~= "ExtractionVote" then
			status(run, "Extraction is available before the next wave.")
		elseif (previousPhase == "Extraction" and session.phase ~= "Extraction") or session.phase == "Ended" then
			clearEnemies(run)
			run.extractionEnemies = 0
		end
		queueRewards(run)
	end
	if getPlayerState(run).state == "Alive" and (session.phase == "Wave" or session.phase == "Extraction") then
		updateSpawns(run, root, now)
		updateEnemies(run, root, now, delta)
	end
	if now >= run.nextRewardAttempt then
		sendRewards(run)
		run.nextRewardAttempt = now + 2
	end
	syncHealth(run)
	reflect(run, now)
end

function Zombies.start(player, mapId)
	if sessions[player] or not Catalog.MapById[mapId] or player.Parent ~= Players then
		return false
	end

	local slot = 1
	while mapSlots[slot] do
		slot += 1
	end
	mapSlots[slot] = true
	local session = Session.new({
		id = HttpService:GenerateGUID(false),
		mapId = mapId,
		now = clock(),
		playerIds = { player.UserId },
	})
	local ok, map = pcall(Maps.build, session.map, slot, player)
	if not ok then
		mapSlots[slot] = nil
		warn("Hostile Orders could not build Zombies map", mapId, map)
		return false
	end
	local rayParams = RaycastParams.new()
	rayParams.FilterType = Enum.RaycastFilterType.Include
	rayParams.FilterDescendantsInstances = { map.geometry }
	local run = {
		player = player, session = session, map = map, mapSlot = slot, random = Random.new(), rays = rayParams,
		enemies = {}, hazards = {}, pendingRewards = {}, nextSpawn = 0, nextRewardAttempt = 0, extractionEnemies = 0,
	}
	local populated, err = pcall(populateStations, run)
	if not populated then
		mapSlots[slot] = nil
		map.model:Destroy()
		warn("Hostile Orders could not stage Zombies stations", mapId, err)
		return false
	end
	sessions[player] = run
	attribute(player, "Active", true)
	attribute(player, "Map", session.map.name)
	attribute(player, "MapId", mapId)
	status(run, "Use the supply station before the first wave.")
	reflect(run, clock())
	return true
end

function Zombies.getSpawn(player)
	local run = sessions[player]
	if not run then
		return nil
	end
	local center = run.map.centerByZone[1] + Vector3.new(0, 3.6, 1)
	local look = Vector3.new(center.X, center.Y, run.map.origin.Z)
	return CFrame.lookAt(center, look)
end

function Zombies.bindCharacter(player, character)
	local run = sessions[player]
	if run then
		if not run.character then
			run.session.phaseEndsAt = clock() + Catalog.PreparationSeconds
		end
		run.character = character
		syncHealth(run)
	end
end

function Zombies.isActive(player)
	return sessions[player] ~= nil
end

function Zombies.isPlaying(player)
	local run = sessions[player]
	return run ~= nil and run.session.phase ~= "Ended" and getPlayerState(run).state == "Alive"
end

function Zombies.getLoadout(player)
	local run = sessions[player]
	if not run then
		return nil
	end
	local owner = getPlayerState(run)
	return {
		primaryId = owner.weapons[1].id,
		secondaryId = if owner.weapons[2] then owner.weapons[2].id else nil,
		meleeId = Catalog.BaselineMelee,
		lethalId = Catalog.StarterLethal,
		tacticalId = Catalog.StarterTactical,
		perkIds = {},
		attachments = {},
	}
end

function Zombies.canDamageTarget(player, model)
	local run = sessions[player]
	return Zombies.isPlaying(player) and run.enemies[model] ~= nil
end

function Zombies.damageTarget(player, model, amount, weaponId)
	if not Zombies.canDamageTarget(player, model) or not (amount > 0 and amount < math.huge) then
		return false
	end
	local run = sessions[player]
	local actor = run.enemies[model]
	local multiplier = 1.35
	for _, slot in getPlayerState(run).weapons do
		if slot.id == weaponId and slot.tier > 0 then
			multiplier *= Catalog.Refits[slot.tier].damageMultiplier
			break
		end
	end
	actor.health = math.max(0, actor.health - amount * multiplier)
	model:SetAttribute("Health", math.ceil(actor.health))
	if actor.health > 0 then
		return true, false
	end
	local now = clock()
	local position = model:GetPivot().Position
	if actor.token then
		local _, pickupToken, pickup = Session.defeatEnemy(run.session, actor.token, player.UserId, weaponId, nil, {
			time = now, chanceRoll = run.random:NextNumber(), kindRoll = run.random:NextNumber(),
		})
		if pickup then
			makePickup(run, position, pickupToken, pickup)
		end
	else
		run.extractionEnemies -= 1
	end
	if actor.type == "hazard" then
		makeHazard(run, position, now)
	end
	removeEnemy(run, actor)
	return true, true
end

function Zombies.useEquipment(player, action, aim)
	local run = sessions[player]
	if not run or not Zombies.isPlaying(player) or typeof(aim) ~= "Vector3"
		or (action ~= "Lethal" and action ~= "Tactical") then
		return false
	end
	local character = run.character
	local head = character and character:FindFirstChild("Head")
	if not head or not Session.useEquipment(run.session, player.UserId, if action == "Lethal" then "lethal" else "tactical") then
		return false
	end
	syncHealth(run)

	local ray = Workspace:Raycast(head.Position, aim * 29, run.rays)
	local center = if ray then ray.Position + ray.Normal * 0.25 else head.Position + aim * 29
	local marker = Instance.new("Part")
	marker.Name = "Equipment Effect"
	marker.Anchored = true
	marker.CanCollide, marker.CanTouch, marker.CanQuery = false, false, false
	marker.Shape = Enum.PartType.Ball
	marker.Size = Vector3.new(2, 2, 2)
	marker.Color = if action == "Lethal" then Color3.fromRGB(214, 135, 67) else Color3.fromRGB(137, 171, 186)
	marker.Transparency = 0.35
	marker.Position = center
	marker.Parent = run.map.effects
	Debris:AddItem(marker, 0.4)
	local now = clock()
	for _, enemy in run.enemies do
		local displacement = enemy.model:GetPivot().Position - center
		local distance = displacement.Magnitude
		if distance <= 13 and not Workspace:Raycast(center, displacement, run.rays) then
			if action == "Lethal" then
				Zombies.damageTarget(player, enemy.model, 126 * (1 - 0.7 * distance / 13), Catalog.StarterLethal)
			else
				enemy.pausedUntil = now + 2.4
			end
		end
	end
	return true
end

function Zombies.ready(player)
	local run = sessions[player]
	return run ~= nil and Session.setReady(run.session, player.UserId, true)
end

function Zombies.selfRevive(player)
	local run = sessions[player]
	if run and Session.selfRevive(run.session, player.UserId, clock()) then
		syncHealth(run)
		reflect(run, clock())
		return true
	end
	return false
end

function Zombies.voteExtraction(player, accept)
	local run = sessions[player]
	return run ~= nil and type(accept) == "boolean" and Session.voteExtraction(run.session, player.UserId, accept)
end

function Zombies.onPlayerDeath(player)
	local run = sessions[player]
	if not run then
		return false
	end
	Session.abandon(run.session)
	clearEnemies(run)
	run.extractionEnemies = 0
	reflect(run, clock())
	return true
end

function Zombies.stop(player)
	local run = sessions[player]
	if not run then
		return
	end
	queueRewards(run)
	sendRewards(run)
	sessions[player] = nil
	mapSlots[run.mapSlot] = nil
	run.map.model:Destroy()
	attribute(player, "Active", false)
	attribute(player, "Map", "")
	attribute(player, "MapId", "")
	attribute(player, "Phase", "")
	attribute(player, "State", "")
	attribute(player, "Result", "")
	attribute(player, "Notice", "")
	attribute(player, "Objective", "")
end

local elapsed = 0
RunService.Heartbeat:Connect(function(delta)
	elapsed += delta
	if elapsed < 0.12 then
		return
	end
	local now = clock()
	local stepDelta = math.min(elapsed, 0.3)
	elapsed = 0
	for _, run in sessions do
		step(run, now, stepDelta)
	end
end)

return table.freeze(Zombies)
