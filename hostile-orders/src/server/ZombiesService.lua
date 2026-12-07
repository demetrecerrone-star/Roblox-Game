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
local Lore = require(script.Parent:WaitForChild("ZombiesLoreCatalog"))
local Maps = require(script.Parent:WaitForChild("ZombiesMap"))
local Profiles = require(script.Parent:WaitForChild("ProfileService"))

local Zombies = {}
local sessions = {}
local runs = {}
local reservations = {}
local invites = {}
local mapSlots = {}
local REVIVE_DISTANCE = 9
local REVIVE_MOVEMENT_TOLERANCE = 2.2
local ASSIST_WINDOW = 10
local INVITE_SECONDS = 30
local HAZARD_RADIUS = 6.5

local function clock()
	return Workspace:GetServerTimeNow()
end

local function getPlayerState(run, player)
	return run.session.players[player.UserId]
end

local function attribute(player, name, value)
	local key = "Zombies" .. name
	if player:GetAttribute(key) ~= value then
		player:SetAttribute(key, value)
	end
end

local function clearInvite(target)
	if invites[target] then
		invites[target] = nil
		attribute(target, "InviteId", "")
		attribute(target, "InviteFrom", 0)
		attribute(target, "InviteName", "")
		attribute(target, "InviteMap", "")
		attribute(target, "InviteExpiresAt", 0)
	end
end

local function hasActiveReservation(player, time)
	local run = reservations[player.UserId]
	if run and Session.hasReconnectSeat(run.session, player.UserId, time) then
		return true
	end
	reservations[player.UserId] = nil
	return false
end

local function inviteAvailable(target, offer, time)
	return offer.expiresAt > time and target.Parent == Players and offer.inviter.Parent == Players
		and sessions[offer.inviter] == offer.run and not sessions[target]
		and not hasActiveReservation(target, time) and Session.canLateJoin(offer.run.session, target.UserId, time)
end

local function pruneInvites(time)
	for target, offer in invites do
		if not inviteAvailable(target, offer, time) then
			clearInvite(target)
		end
	end
end

local function status(run, message, player)
	if player then
		attribute(player, "Objective", message)
		attribute(player, "Notice", message)
	else
		run.objective = message
		for _, seat in run.seats do
			if seat.player then
				attribute(seat.player, "Objective", message)
				attribute(seat.player, "Notice", message)
			end
		end
	end
end

local function counts(session)
	local roster, alive, ready, yes, no, reserves = 0, 0, 0, 0, 0, 0
	for playerId, participant in session.players do
		if participant.connected then
			roster += 1
			local living = participant.state == "Alive" and participant.arrived ~= false
			alive += if living then 1 else 0
			ready += if living and session.ready[playerId] then 1 else 0
			if participant.arrived ~= false and participant.state ~= "Eliminated" then
				yes += if session.votes[playerId] == true then 1 else 0
				no += if session.votes[playerId] == false then 1 else 0
			end
		elseif not participant.departed then
			reserves += 1
		end
	end
	return { roster = roster, alive = alive, ready = ready, yes = yes, no = no, reserves = reserves }
end

local function reviveTiming(run, playerId)
	for targetId, hold in run.reviveHolds do
		local attempt = run.session.revives[targetId]
		if attempt and (targetId == playerId or attempt.medicId == playerId) then
			return hold.startedAt, attempt.endsAt, if targetId == playerId then "Receiving" else "Giving"
		end
	end
	return 0, 0, ""
end

local function reflect(run, player, now, summary)
	local session = run.session
	local participant = getPlayerState(run, player)
	summary = summary or counts(session)
	attribute(player, "Phase", session.phase)
	attribute(player, "Round", session.round)
	attribute(player, "Credits", participant.credits)
	attribute(player, "Health", math.ceil(participant.health))
	attribute(player, "MaxHealth", participant.maxHealth)
	attribute(player, "State", participant.state)
	local bleedout = participant.state == "Downed" and session.phase ~= "Ended" and participant.downedUntil or nil
	local deadline = bleedout or session.phaseEndsAt
	attribute(player, "Remaining", if deadline then math.max(0, math.ceil(deadline - now)) else 0)
	attribute(player, "PhaseEndsAt", session.phaseEndsAt or 0)
	attribute(player, "BleedoutEndsAt", bleedout or 0)
	local reviveStartedAt, reviveEndsAt, reviveRole = reviveTiming(run, player.UserId)
	attribute(player, "ReviveStartedAt", reviveStartedAt)
	attribute(player, "ReviveEndsAt", reviveEndsAt)
	attribute(player, "ReviveRole", reviveRole)
	attribute(player, "Result", session.result or "")
	attribute(player, "SelfRevives", participant.selfRevives)
	attribute(player, "Enemies", session.enemyCount + run.extractionEnemies)
	attribute(player, "Powered", session.powered)
	attribute(player, "Records", session.questRecordCount)
	attribute(player, "QuestComplete", session.questComplete == true)
	local stage, hint = Lore.progress(session)
	attribute(player, "QuestStage", stage)
	attribute(player, "QuestHint", hint)
	attribute(player, "Roster", summary.roster)
	attribute(player, "Alive", summary.alive)
	attribute(player, "Ready", participant.state == "Alive" and participant.arrived ~= false and session.ready[player.UserId] == true)
	attribute(player, "ReadyCount", summary.ready)
	attribute(player, "VoteChoice", if session.votes[player.UserId] == true then "Extract"
		elseif session.votes[player.UserId] == false then "Stay" else "")
	attribute(player, "VotesExtract", summary.yes)
	attribute(player, "VotesStay", summary.no)
	attribute(player, "Reserves", summary.reserves)
	attribute(player, "RespawnRound", if participant.state == "Eliminated" and session.phase ~= "Ended" then session.round + 1 else 0)
	local open = Session.openSeats(session, now)
	attribute(player, "OpenSeats", open)
	attribute(player, "LateJoinOpen", open > 0 and participant.arrived ~= false and participant.state == "Alive")
end

local function syncHealth(run, player)
	local seat = run.seats[player.UserId]
	local avatar = seat.character
	local target = avatar and avatar:FindFirstChildOfClass("Humanoid")
	if not target or target.Health <= 0 then
		return
	end
	local participant = getPlayerState(run, player)
	target.MaxHealth = participant.maxHealth
	local health = math.max(1, participant.health)
	if target.Health ~= health then
		target.Health = health
	end
	avatar:SetAttribute("LethalReady", participant.lethal > 0)
	avatar:SetAttribute("TacticalReady", participant.tactical > 0)
	attribute(avatar, "LethalCharges", participant.lethal)
	attribute(avatar, "TacticalCharges", participant.tactical)
	local upgradeMask = 0
	for index, upgrade in ipairs(Catalog.Upgrades) do
		if participant.upgrades[upgrade.id] then
			upgradeMask = bit32.bor(upgradeMask, bit32.lshift(1, index - 1))
		end
	end
	attribute(avatar, "UpgradeMask", upgradeMask)
	avatar:SetAttribute("perk.quick-hands", participant.upgrades.quick_handling == true)
	avatar:SetAttribute("perk.fleetfoot", participant.upgrades.endurance == true)
	local root = avatar:FindFirstChild("HumanoidRootPart")
	if root then
		if participant.state == "Eliminated" and not root.Anchored then
			root.Anchored = true
			seat.anchoredDuringElimination = true
		elseif seat.anchoredDuringElimination and participant.state ~= "Eliminated" then
			root.Anchored = false
			seat.anchoredDuringElimination = false
		end
	end
end

local function queueRewards(run)
	for _, reward in Session.drainRewards(run.session) do
		reward.finishedAt = os.time()
		local seat = run.seats[reward.playerId]
		if seat then
			table.insert(seat.pendingRewards, reward)
		end
	end
end

local function sendRewards(seat)
	local player = seat.player
	if not player or seat.savingRewards or #seat.pendingRewards == 0 then
		return
	end
	seat.savingRewards = true
	task.spawn(function()
		while seat.player == player and #seat.pendingRewards > 0 do
			local reward = seat.pendingRewards[1]
			local ok, recorded, reason = pcall(Profiles.awardZombies, player, reward.rewardId, reward)
			if not ok or (not recorded and reason == "unavailable") then
				break
			end
			table.remove(seat.pendingRewards, 1)
		end
		seat.savingRewards = false
	end)
end

local function currentRoot(run, player)
	local seat = run.seats[player.UserId]
	local character = seat and seat.character
	return if seat and seat.player == player and character and character == player.Character
		then character:FindFirstChild("HumanoidRootPart") else nil
end

local function addPrompt(run, part, objectText, actionText, callback)
	return Maps.addPrompt(part, objectText, actionText, function(player)
		if sessions[player] ~= run or run.session.phase == "Ended" or getPlayerState(run, player).state ~= "Alive" then
			return
		end
		local root = currentRoot(run, player)
		if not root or (root.Position - part.Position).Magnitude > 13 then
			return
		end
		local obstruction = Workspace:Raycast(root.Position, part.Position - root.Position, run.rays)
		if obstruction and obstruction.Instance ~= part then
			return
		end
		callback(player)
		reflect(run, player, clock())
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
	marker.Size = Vector3.new(0.05, 2 * HAZARD_RADIUS, 2 * HAZARD_RADIUS)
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
	Maps.dressPickup(item, position, pickup)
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
				for _, seat in run.seats do
					if seat.player and Zombies.isPlaying(seat.player) then
						Combat.Restock(seat.player)
					end
				end
			end
			status(run, name .. " collected", player)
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
		status(run, name, player)
	else
		status(run, "Check credits and the selected slot.", player)
	end
end

local function allowReplace(run, player, key)
	local seat = run.seats[player.UserId]
	if #getPlayerState(run, player).weapons < 2 then
		seat.confirm = nil
		return true
	end
	if seat.confirm and seat.confirm.key == key and seat.confirm.untilTime > clock() then
		seat.confirm = nil
		return true
	end
	seat.confirm = { key = key, untilTime = clock() + 5 }
	status(run, "Interact again to replace your second firearm.", player)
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
				Maps.openRoutes(map, session.zones)
			else
				status(run, "A connected zone and " .. price .. " credits are required.", player)
			end
		end)
	end

	local weaponId = if session.map.id == "quarantine_zero" then "weapon.smg.01"
		elseif session.map.id == "dead_freight" then "weapon.shotgun.01" else "weapon.ar.01"
	local weaponName = Arsenal.WeaponsById[weaponId].displayName
	local rack = Maps.makeStation(map, 1, "Supply Rack", Vector3.new(-8, 1.4, 9))
	addPrompt(run, rack, weaponName, "Buy  750", function(player)
		if not allowReplace(run, player, "rack") then
			return
		end
		local slot = Session.buyRackWeapon(session, player.UserId, weaponId, 750, 2, true)
		refreshedBuy(run, player, slot ~= nil, slot, weaponName .. " supplied")
	end)

	local ammo = Maps.makeStation(map, 1, "Ammunition", Vector3.new(8, 1.4, 9))
	addPrompt(run, ammo, "Ammunition", "Refill  250+", function(player)
		local slot = Combat.GetEquippedSlot(player)
		local owner = getPlayerState(run, player)
		local weapon = owner.weapons[slot]
		local tier = weapon and Catalog.Refits[weapon.tier]
		local price = if tier then tier.ammoPrice else 250
		if weapon and owner.credits >= price and Combat.Restock(player, slot) and Session.buyAmmo(session, player.UserId, slot, true) then
			status(run, "Reserve ammo refilled", player)
		else
			status(run, "Equip a firearm with room in reserve and enough credits.", player)
		end
	end)

	local charges = Maps.makeStation(map, 1, "Equipment Supply", Vector3.new(8, 1.4, -9))
	addPrompt(run, charges, "Equipment Supply", "Refill  300", function(player)
		if Session.buyEquipmentRefill(session, player.UserId) then
			syncHealth(run, player)
			status(run, "Equipment replenished", player)
		else
			status(run, "Charges are full or credits are insufficient.", player)
		end
	end)

	local cache = Maps.makeStation(map, 1, "Mystery Box", Vector3.new(0, 1.4, -9))
	addPrompt(run, cache, "Mystery Box · 60/30/10", "Open  950", function(player)
		if not allowReplace(run, player, "cache") then
			return
		end
		local granted, slot = Session.buyCacheWeapon(session, player.UserId, run.random:NextNumber(),
			run.random:NextNumber(), 2, true)
		local label = granted and Arsenal.WeaponsById[granted].displayName
		refreshedBuy(run, player, granted ~= nil, slot, (label or "Firearm") .. " supplied")
	end)

	for index, label in session.map.powerInteractions do
		local kind = if session.map.id == "silent_ridge" and index == 2 then "breaker" elseif index == 1 then "relay" else "generator"
		local component = Maps.makeStation(map, session.map.powerZone, label,
			Vector3.new(if index == 1 then -8 else 8, 1.4, 8), kind)
		local prompt
		prompt = addPrompt(run, component, label, "Activate", function(player)
			if Session.activatePowerInteraction(session, player.UserId, index) then
				prompt.Enabled = false
				status(run, if session.powered then "Facility power restored" else "One more interaction restores power.")
			end
		end)
	end
	for index, label in session.map.records do
		local record = Maps.makeStation(map, session.map.recordZones[index], label, Vector3.new(6, 1.4, if index == 2 then -7 else 6), "record")
		local prompt
		prompt = addPrompt(run, record, label, "Recover", function(player)
			if Session.collectRecord(session, player.UserId, index) then
				prompt.Enabled = false
				status(run, label .. " recovered   •   Field Records in the menu")
			else
				status(run, "Restore facility power first.", player)
			end
		end)
	end
	local relay = Maps.makeStation(map, session.map.extractionZone, "Evidence Terminal", Vector3.new(0, 1.4, -10))
	addPrompt(run, relay, session.map.objective, "Start objective", function(player)
		if Session.activateQuest(session, player.UserId) then
			status(run, "Evidence ready. Survive through wave " .. session.questGoalRound .. ".")
		else
			status(run, "Recover all three records first.", player)
		end
	end)

	local refit = Maps.makeStation(map, session.map.powerZone, "Field Refit", Vector3.new(0, 1.4, -8))
	addPrompt(run, refit, "Field Refit", "Upgrade  5,000+", function(player)
		if Session.buyRefit(session, player.UserId, Combat.GetEquippedSlot(player)) then
			status(run, "Firearm refit applied", player)
		else
			status(run, "Check power, firearm refit tier and credits.", player)
		end
	end)

	local upgradeOffsets = { Vector3.new(-8, 1.4, -2), Vector3.new(8, 1.4, -2) }
	for index, upgrade in Catalog.Upgrades do
		local zone = 2 + math.floor((index - 1) / #upgradeOffsets)
		local station = Maps.makeStation(map, zone, upgrade.name, upgradeOffsets[(index - 1) % #upgradeOffsets + 1], upgrade.id)
		addPrompt(run, station, upgrade.name, "Buy  " .. upgrade.price, function(player)
			if Session.buySurvivalUpgrade(session, player.UserId, upgrade.id) then
				syncHealth(run, player)
				status(run, upgrade.name .. " equipped", player)
			else
				status(run, "Check power, credits and your four-upgrade limit.", player)
			end
		end)
	end
end

local function livingTargets(run)
	local targets = {}
	for _, seat in run.seats do
		local player = seat.player
		if player and Zombies.isPlaying(player) then
			local root = currentRoot(run, player)
			if root then
				table.insert(targets, { player = player, root = root })
			end
		end
	end
	return targets
end

local function selectSpawn(run, targets)
	local bestPosition, bestPriority
	for index, spawns in run.map.spawnByZone do
		if not run.session.zones[index] then
			continue
		end
		for _, position in spawns do
			local closestDistance = math.huge
			local concealed = true
			for _, target in targets do
				local playerPosition = target.root.Position
				local separation = position - playerPosition
				closestDistance = math.min(closestDistance, separation.Magnitude)
				concealed = concealed and Workspace:Raycast(playerPosition, separation, run.rays) ~= nil
			end
			if closestDistance < 13 then
				continue
			end
			local occupied = false
			for _, actor in run.enemies do
				if (actor.model:GetPivot().Position - position).Magnitude < 4 then
					occupied = true
					break
				end
			end
			if not occupied then
				local priority = closestDistance + (if concealed then 30 else 0) + 16 * run.random:NextNumber()
				if not bestPriority or priority > bestPriority then
					bestPosition, bestPriority = position, priority
				end
			end
		end
	end
	return bestPosition
end

local function updateSpawns(run, targets, now)
	local session = run.session
	if now < run.nextSpawn or #targets == 0 then
		return
	end
	local position = selectSpawn(run, targets)
	if not position then
		return
	end

	local token, enemy, stats
	if session.phase == "Wave" then
		token, enemy, stats = Session.spawnNext(session)
	elseif run.extractionEnemies < math.min(session.plan.concurrency, 5 + 3 * #targets) then
		enemy = Catalog.EnemyById[if run.random:NextNumber() > 0.45 then "runner" else "drifter"]
		stats = Rules.infectedStats(session.plan, enemy)
	end
	if not enemy then
		return
	end
	local actor = Infected.spawn(run.map.entities, position, enemy, stats)
	actor.token = token
	actor.sources = {}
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

local function updateEnemies(run, targets, now, delta)
	for _, actor in run.enemies do
		local nearest, closest
		local position = actor.model:GetPivot().Position
		for _, candidate in targets do
			if Zombies.isPlaying(candidate.player) then
				local distance = (candidate.root.Position - position).Magnitude
				if not closest or distance < closest then
					nearest, closest = candidate, distance
				end
			end
		end
		if nearest then
			local damage = Infected.tick(actor, nearest.root.Position, run.rays, now, delta)
			if damage then
				Session.damage(run.session, nearest.player.UserId, damage, now)
			end
		end
		if now - actor.lastMoveAt >= 12 then
			retireEnemy(run, actor)
		elseif actor.type == "shrieker" and now >= actor.nextSpecialAt then
			actor.nextSpecialAt = now + 9
			for _, candidate in run.enemies do
				if candidate ~= actor and (candidate.model:GetPivot().Position - position).Magnitude <= 24 then
					candidate.rousedUntil = now + 3
				end
			end
		end
	end
end

local function updateHazards(run, targets, now)
	for index = #run.hazards, 1, -1 do
		local hazard = run.hazards[index]
		if now >= hazard.expiresAt then
			hazard.part:Destroy()
			table.remove(run.hazards, index)
		elseif targets and now >= hazard.nextDamageAt then
			hazard.nextDamageAt = now + 1
			for _, target in targets do
				if (hazard.part.Position - target.root.Position).Magnitude < HAZARD_RADIUS then
					Session.damage(run.session, target.player.UserId, 8, now)
				end
			end
		end
	end
end

local function discardRevivePrompt(seat)
	if seat.revivePrompt then
		seat.revivePrompt:Destroy()
		seat.revivePrompt = nil
	end
end

local function reviveRoots(run, medic, target)
	if not medic or not target or medic == target or sessions[medic] ~= run or sessions[target] ~= run
		or not Zombies.isPlaying(medic) or getPlayerState(run, target).state ~= "Downed" then
		return nil
	end
	local medicRoot, targetRoot = currentRoot(run, medic), currentRoot(run, target)
	if not medicRoot or not targetRoot then
		return nil
	end
	local offset = targetRoot.Position - medicRoot.Position
	if offset.Magnitude > REVIVE_DISTANCE or Workspace:Raycast(medicRoot.Position, offset, run.rays) then
		return nil
	end
	return medicRoot, targetRoot
end

local function holdRevive(run, medic, target)
	local medicRoot, targetRoot = reviveRoots(run, medic, target)
	if not medicRoot then
		return
	end
	local now = clock()
	if Session.beginRevive(run.session, medic.UserId, target.UserId, now) then
		run.reviveHolds[target.UserId] = {
			medic = medic,
			medicPosition = medicRoot.Position,
			targetPosition = targetRoot.Position,
			startedAt = now,
		}
	end
end

local function progressRevive(run, targetId, now)
	local hold = run.reviveHolds[targetId]
	local attempt = run.session.revives[targetId]
	if not hold or not attempt then
		run.reviveHolds[targetId] = nil
		return
	end
	local target = run.seats[targetId].player
	local medicRoot, targetRoot = reviveRoots(run, hold.medic, target)
	if not medicRoot or (medicRoot.Position - hold.medicPosition).Magnitude > REVIVE_MOVEMENT_TOLERANCE
		or (targetRoot.Position - hold.targetPosition).Magnitude > REVIVE_MOVEMENT_TOLERANCE
		or getPlayerState(run, hold.medic).damageSequence ~= attempt.damageSequence then
		Session.cancelRevive(run.session, hold.medic.UserId)
		run.reviveHolds[targetId] = nil
		return
	end
	if now >= attempt.endsAt then
		run.reviveHolds[targetId] = nil
		if Session.finishRevive(run.session, hold.medic.UserId, targetId, now) then
			status(run, "Teammate revived.", hold.medic)
			status(run, "Revived by a teammate.", target)
			syncHealth(run, target)
			discardRevivePrompt(run.seats[targetId])
		end
	end
end

local function createRevivePrompt(run, player, runSeat, root)
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "ZombiesRevive"
	prompt.ActionText = "Hold to Revive"
	prompt.ObjectText = player.DisplayName
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.GamepadKeyCode = Enum.KeyCode.ButtonX
	prompt.HoldDuration = Catalog.ReviveSeconds
	prompt.MaxActivationDistance = REVIVE_DISTANCE
	prompt.RequiresLineOfSight = true
	prompt.PromptButtonHoldBegan:Connect(function(medic)
		holdRevive(run, medic, player)
	end)
	prompt.PromptButtonHoldEnded:Connect(function(medic)
		local hold = run.reviveHolds[player.UserId]
		if hold and hold.medic == medic then
			progressRevive(run, player.UserId, clock())
			if run.reviveHolds[player.UserId] == hold then
				Session.cancelRevive(run.session, medic.UserId)
				run.reviveHolds[player.UserId] = nil
			end
		end
	end)
	prompt.Triggered:Connect(function(medic)
		local hold = run.reviveHolds[player.UserId]
		if hold and hold.medic == medic then
			progressRevive(run, player.UserId, clock())
		end
	end)
	runSeat.revivePrompt = prompt
	prompt.Parent = root
end

local function updateRevives(run, now)
	for targetId in run.reviveHolds do
		progressRevive(run, targetId, now)
	end
	for _, seat in run.seats do
		local player = seat.player
		local root = if player then currentRoot(run, player) else nil
		if not run.session.solo and run.session.phase ~= "Ended" and root and getPlayerState(run, player).state == "Downed" then
			if not seat.revivePrompt then
				createRevivePrompt(run, player, seat, root)
			end
		else
			discardRevivePrompt(seat)
		end
	end
end

local function returnEliminatedToPlay(run, previousStates)
	for playerId, before in previousStates do
		local seat = run.seats[playerId]
		if before == "Eliminated" and seat.player and run.session.players[playerId].state == "Alive" then
			local player = seat.player
			seat.awaitingRespawn = true
			seat.confirm = nil
			seat.character = nil
			task.spawn(function()
				if sessions[player] == run and seat.player == player then
					run.respawn(player)
				end
			end)
		end
	end
end

local function checkArenaPosition(run, player, root)
	local offset = root.Position - run.map.origin
	if math.abs(offset.X) > run.map.halfWidth + 4 or math.abs(offset.Z) > run.map.halfDepth + 4 or offset.Y < -3 or offset.Y > 35 then
		run.seats[player.UserId].character:PivotTo(Zombies.getSpawn(player))
	end
end

local function retireRun(run)
	runs[run] = nil
	mapSlots[run.mapSlot] = nil
	for playerId, seat in run.seats do
		if reservations[playerId] == run then
			reservations[playerId] = nil
		end
		discardRevivePrompt(seat)
	end
	run.map.model:Destroy()
end

local function step(run, now, delta)
	local session = run.session
	local previousPhase = session.phase
	local previousStates = {}
	local claimants = {}
	if previousPhase ~= "Ended" then
		updateRevives(run, now)
		for playerId, seat in run.seats do
			local player = seat.player
			previousStates[playerId] = session.players[playerId].state
			local root = if player then currentRoot(run, player) else nil
			if root then
				checkArenaPosition(run, player, root)
				if previousPhase == "Extraction" then
					local target = run.map.centerByZone[session.map.extractionZone]
					if (root.Position - target).Magnitude < 16 then
						claimants[playerId] = true
					end
				end
				Session.regenerate(session, playerId, now, delta, 19)
			end
		end
		if run.started or counts(session).roster == 0 then
			Session.step(session, now, claimants)
		end
		if session.phase == "Extraction" and previousPhase ~= "Extraction" then
			session.zones[session.map.extractionZone] = true
			local gate = run.map.gates[session.map.extractionZone]
			if gate and gate.Parent then
				gate:Destroy()
			end
			status(run, "Reach " .. session.map.zones[session.map.extractionZone] .. " and survive.")
		elseif session.phase == "Wave" and previousPhase ~= "Wave" then
			returnEliminatedToPlay(run, previousStates)
			status(run, session.plan.kind .. " wave")
		elseif session.phase == "ExtractionVote" and previousPhase ~= "ExtractionVote" then
			status(run, "Extraction is available before the next wave.")
		elseif (previousPhase == "Extraction" and session.phase ~= "Extraction") or session.phase == "Ended" then
			clearEnemies(run)
			run.extractionEnemies = 0
			updateRevives(run, now)
		end
	end
	queueRewards(run)
	local summary = counts(session)
	if summary.roster == 0 and (summary.reserves == 0 or session.phase == "Ended") then
		retireRun(run)
		return
	end
	local targets = if session.phase == "Wave" or session.phase == "Extraction" then livingTargets(run) else nil
	if targets and #targets > 0 then
		updateSpawns(run, targets, now)
		updateEnemies(run, targets, now, delta)
		updateHazards(run, targets, now)
		summary = counts(session)
	else
		updateHazards(run, nil, now)
	end
	if now >= run.nextRewardAttempt then
		for _, seat in run.seats do
			sendRewards(seat)
		end
		run.nextRewardAttempt = now + 2
	end
	for playerId, seat in run.seats do
		local player = seat.player
		if player then
			syncHealth(run, player)
			reflect(run, player, now, summary)
		elseif session.players[playerId].departed and reservations[playerId] == run then
			reservations[playerId] = nil
		end
	end
end

local function attach(run, seat, player)
	seat.player = player
	seat.character = nil
	seat.awaitingRespawn = getPlayerState(run, player).arrived == false
	seat.anchoredDuringElimination = false
	sessions[player] = run
	clearInvite(player)
	attribute(player, "SessionId", run.session.id)
	attribute(player, "Coop", not run.session.solo)
	attribute(player, "Map", run.session.map.name)
	attribute(player, "MapId", run.session.map.id)
	status(run, run.objective, player)
	reflect(run, player, clock())
	attribute(player, "Active", true)
end

local function startRoster(roster, mapId, solo, respawn, allowLateJoin)
	if not Catalog.MapById[mapId] then
		return false
	end
	local playerIds = {}
	local time = clock()
	for index, player in roster do
		if player.Parent ~= Players or sessions[player] or hasActiveReservation(player, time) then
			return false
		end
		playerIds[index] = player.UserId
	end
	local session = Session.new({
		id = HttpService:GenerateGUID(false),
		mapId = mapId,
		now = time,
		playerIds = playerIds,
		solo = solo,
		lateJoin = allowLateJoin,
	})
	if not session then
		return false
	end
	local slot = 1
	while mapSlots[slot] do
		slot += 1
	end
	mapSlots[slot] = true
	local ok, map = pcall(Maps.build, session.map, slot, roster)
	if not ok then
		mapSlots[slot] = nil
		warn("Hostile Orders could not build Zombies map", mapId, map)
		return false
	end
	map.model:SetAttribute("ZombiesSessionId", session.id)
	local rayParams = RaycastParams.new()
	rayParams.FilterType = Enum.RaycastFilterType.Include
	rayParams.FilterDescendantsInstances = { map.geometry }
	local run = {
		session = session, map = map, mapSlot = slot, random = Random.new(), rays = rayParams,
		enemies = {}, hazards = {}, seats = {}, reviveHolds = {}, nextSpawn = 0, nextRewardAttempt = 0,
		extractionEnemies = 0, respawn = respawn, objective = "Use the supply station before the first wave.",
	}
	local populated, err = pcall(populateStations, run)
	if not populated then
		mapSlots[slot] = nil
		map.model:Destroy()
		warn("Hostile Orders could not stage Zombies stations", mapId, err)
		return false
	end
	runs[run] = true
	for index, player in roster do
		local seat = { index = index, pendingRewards = {} }
		run.seats[player.UserId] = seat
		attach(run, seat, player)
	end
	return true
end

function Zombies.start(player, mapId)
	return startRoster({ player }, mapId, true, nil)
end

function Zombies.startParty(roster, mapId, respawn, allowLateJoin)
	if type(roster) ~= "table" or #roster < 2 or #roster > 4 or type(respawn) ~= "function" then
		return false
	end
	return startRoster(roster, mapId, false, respawn, allowLateJoin ~= false)
end

local function findOpenSeatIndex(run, time)
	local occupied = {}
	for playerId, seat in run.seats do
		local participant = run.session.players[playerId]
		if participant.connected or Session.hasReconnectSeat(run.session, playerId, time) then
			occupied[seat.index] = true
		end
	end
	for index = 1, 4 do
		if not occupied[index] then
			return index
		end
	end
	return nil
end

function Zombies.invite(inviter, target)
	local run = sessions[inviter]
	local time = clock()
	if not run or not Zombies.isPlaying(inviter) or Session.openSeats(run.session, time) == 0 then
		return false, "Squad invites close when the squad fills or round five starts."
	end
	if not target or target == inviter or target.Parent ~= Players or sessions[target] or not Profiles.get(target)
		or hasActiveReservation(target, time) or not Session.canLateJoin(run.session, target.UserId, time) then
		return false, "That player is unavailable for a squad invite."
	end
	local existing = invites[target]
	if existing and inviteAvailable(target, existing, time) then
		return false, "That player already has a squad invite."
	end
	clearInvite(target)
	local offer = {
		id = HttpService:GenerateGUID(false),
		run = run,
		inviter = inviter,
		expiresAt = time + INVITE_SECONDS,
	}
	invites[target] = offer
	attribute(target, "InviteFrom", inviter.UserId)
	attribute(target, "InviteName", inviter.DisplayName)
	attribute(target, "InviteMap", run.session.map.name)
	attribute(target, "InviteExpiresAt", offer.expiresAt)
	attribute(target, "InviteId", offer.id)
	return true
end

function Zombies.acceptInvite(target, requestId)
	local offer = invites[target]
	if not offer or offer.id ~= requestId then
		return false, "That squad invite is unavailable."
	end
	local time = clock()
	if not inviteAvailable(target, offer, time) then
		clearInvite(target)
		return false, "That squad invite has closed."
	end
	if not Profiles.get(target) then
		return false, "Progress is still loading. Try again in a moment."
	end
	local run = offer.run
	local index = findOpenSeatIndex(run, time)
	if not index then
		clearInvite(target)
		return false, "That squad is full."
	end
	if not pcall(run.map.model.AddPersistentPlayer, run.map.model, target) then
		return false, "Could not load the squad map. Try again in a moment."
	end
	if not Session.join(run.session, target.UserId, time) then
		pcall(run.map.model.RemovePersistentPlayer, run.map.model, target)
		clearInvite(target)
		return false, "That squad is unavailable."
	end
	local seat = { index = index, pendingRewards = {} }
	run.seats[target.UserId] = seat
	attach(run, seat, target)
	pruneInvites(time)
	return true
end

function Zombies.declineInvite(target, requestId)
	local offer = invites[target]
	if not offer or offer.id ~= requestId then
		return false, "That squad invite is unavailable."
	end
	clearInvite(target)
	return true
end

function Zombies.hasReservedSeat(player)
	return hasActiveReservation(player, clock())
end

function Zombies.getReconnectSeat(userId)
	local run = reservations[userId]
	if not run or not Session.hasReconnectSeat(run.session, userId, clock()) then
		return nil
	end
	local reservation = run.session.players[userId]
	return { sessionId = run.session.id, mapId = run.session.map.id, expiresAt = reservation.reservedUntil }
end

function Zombies.tryRejoin(player)
	local playerId = player.UserId
	local run = reservations[playerId]
	local time = clock()
	if not run or sessions[player] or player.Parent ~= Players or not Profiles.get(player)
		or not hasActiveReservation(player, time) then
		return false
	end
	if not pcall(run.map.model.AddPersistentPlayer, run.map.model, player) then
		return false
	end
	if not Session.join(run.session, playerId, time) then
		pcall(run.map.model.RemovePersistentPlayer, run.map.model, player)
		hasActiveReservation(player, time)
		return false
	end
	reservations[playerId] = nil
	attach(run, run.seats[playerId], player)
	return true
end

function Zombies.getSpawn(player)
	local run = sessions[player]
	if not run then
		return nil
	end
	local seat = run.seats[player.UserId]
	local start = run.map.centerByZone[1]
	local x = if run.session.solo then 0 else (seat.index - 2.5) * 2.4
	local center = start + Vector3.new(x, 3.6, 1)
	local look = Vector3.new(center.X, center.Y, run.map.origin.Z)
	return CFrame.lookAt(center, look)
end

function Zombies.bindCharacter(player, character)
	local run = sessions[player]
	if run then
		if not run.started then
			run.session.phaseEndsAt = clock() + Catalog.PreparationSeconds
			run.started = true
		end
		local seat = run.seats[player.UserId]
		discardRevivePrompt(seat)
		Session.arrive(run.session, player.UserId, clock())
		seat.character = character
		seat.awaitingRespawn = false
		seat.anchoredDuringElimination = false
		syncHealth(run, player)
	end
end

function Zombies.isActive(player)
	return sessions[player] ~= nil
end

function Zombies.isPlaying(player)
	local run = sessions[player]
	return run ~= nil and run.session.phase ~= "Ended" and getPlayerState(run, player).state == "Alive"
		and not run.seats[player.UserId].awaitingRespawn
end

function Zombies.getLoadout(player)
	local run = sessions[player]
	if not run then
		return nil
	end
	local owner = getPlayerState(run, player)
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

function Zombies.getFieldRecords(player)
	local run = sessions[player]
	if not run then
		return nil, "Field records are available during a Zombies run."
	end
	return Lore.field(run.session)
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
	local now = clock()
	actor.sources[player.UserId] = { time = now, weaponId = weaponId }
	local multiplier = 1.35
	for _, slot in getPlayerState(run, player).weapons do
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
	local position = model:GetPivot().Position
	if actor.token then
		local assists = {}
		for playerId, source in actor.sources do
			if playerId ~= player.UserId and now - source.time <= ASSIST_WINDOW then
				assists[playerId] = source.weaponId
			end
		end
		local _, pickupToken, pickup = Session.defeatEnemy(run.session, actor.token, player.UserId, weaponId, assists, {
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
	local character = run.seats[player.UserId].character
	local head = character and character:FindFirstChild("Head")
	if not head or not Session.useEquipment(run.session, player.UserId, if action == "Lethal" then "lethal" else "tactical") then
		return false
	end
	syncHealth(run, player)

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
		syncHealth(run, player)
		reflect(run, player, clock())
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
	local seat = run.seats[player.UserId]
	discardRevivePrompt(seat)
	seat.character = nil
	if run.session.solo then
		Session.abandon(run.session)
		clearEnemies(run)
		run.extractionEnemies = 0
	else
		Session.eliminatePlayer(run.session, player.UserId)
	end
	reflect(run, player, clock())
	return true
end

local function detach(run, player)
	local seat = run.seats[player.UserId]
	queueRewards(run)
	sendRewards(seat)
	sessions[player] = nil
	discardRevivePrompt(seat)
	if seat.anchoredDuringElimination and seat.character then
		local root = seat.character:FindFirstChild("HumanoidRootPart")
		if root then
			root.Anchored = false
		end
	end
	seat.player = nil
	seat.character = nil
	seat.confirm = nil
	pcall(run.map.model.RemovePersistentPlayer, run.map.model, player)
	attribute(player, "Active", false)
	attribute(player, "Coop", false)
	attribute(player, "LateJoinOpen", false)
	for _, name in { "SessionId", "Map", "MapId", "Phase", "State", "Result", "Notice", "Objective", "VoteChoice", "QuestStage", "QuestHint", "ReviveRole" } do
		attribute(player, name, "")
	end
	for _, name in { "Roster", "Alive", "ReadyCount", "VotesExtract", "VotesStay", "Reserves", "RespawnRound", "OpenSeats",
		"Remaining", "PhaseEndsAt", "BleedoutEndsAt", "ReviveStartedAt", "ReviveEndsAt" } do
		attribute(player, name, 0)
	end
	attribute(player, "Ready", false)
	local summary = counts(run.session)
	if summary.roster == 0 and (summary.reserves == 0 or run.session.phase == "Ended") then
		retireRun(run)
	end
end

function Zombies.stop(player)
	local run = sessions[player]
	if run then
		Session.leave(run.session, player.UserId)
		detach(run, player)
	end
end

function Zombies.disconnect(player)
	clearInvite(player)
	local run = sessions[player]
	if not run then
		return
	end
	if Session.disconnect(run.session, player.UserId, clock()) then
		reservations[player.UserId] = run
	else
		Session.leave(run.session, player.UserId)
	end
	detach(run, player)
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
	for run in runs do
		step(run, now, stepDelta)
	end
	pruneInvites(now)
end)

return table.freeze(Zombies)
