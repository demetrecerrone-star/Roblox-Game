local fixture = require("./geometry_fixture")
local roblox = require("@lune/roblox")
local Arsenal = require("../../src/shared/Arsenal")
local Catalog = require("../../src/shared/ZombiesCatalog")
local Rules = require("../../src/shared/ZombiesRules")
local Session = require("../../src/shared/ZombiesSession")
local Progression = require("../../src/shared/Progression")

local function signal()
	local callbacks = {}
	return {
		Connect = function(_, callback)
			table.insert(callbacks, callback)
		end,
		Fire = function(_, ...)
			for _, callback in callbacks do
				callback(...)
			end
		end,
	}
end

local function instance(class)
	local item = fixture.newInstance(class)
	if class == "ProximityPrompt" then
		item.Triggered = signal()
		item.PromptButtonHoldBegan = signal()
		item.PromptButtonHoldEnded = signal()
	end
	function item:FindFirstChild(name)
		for _, child in self.Children do
			if not child.Destroyed and child.Name == name then
				return child
			end
		end
		return nil
	end
	function item:FindFirstChildOfClass(name)
		for _, child in self.Children do
			if not child.Destroyed and child.ClassName == name then
				return child
			end
		end
		return nil
	end
	function item:GetPivot()
		return self.Pivot or self.PrimaryPart.CFrame
	end
	function item:PivotTo(pivot)
		self.Pivot = pivot
		if self.Root then
			self.Root.Position = pivot.Position
		end
	end
	function item:AddPersistentPlayer(player)
		assert(player and self.ModelStreamingMode == roblox.Enum.ModelStreamingMode.PersistentPerPlayer)
		assert(not player.BlockStreaming, "The team map could not attach.")
		self.PersistentPlayers = self.PersistentPlayers or {}
		self.PersistentPlayers[player] = true
	end
	function item:RemovePersistentPlayer(player)
		self.PersistentPlayers[player] = nil
	end
	function item:GetAttribute(name)
		return self.Attributes[name]
	end
	return item
end

local heartbeat = signal()
local workspace = instance("Workspace")
workspace.Now = 100
function workspace:Raycast()
	return nil
end
local players = instance("Players")
players.PlayerRemoving = signal()
local shared = instance("Folder")
shared.WaitForChild = function(_, name) return name end
local rewards = {}
local profiles = {}
local function profile(player)
	profiles[player.UserId] = profiles[player.UserId] or assert(Progression.reconcile(nil))
	return profiles[player.UserId]
end
local token = 0
local services = {
	Workspace = workspace,
	Players = players,
	Debris = { AddItem = function() end },
	RunService = { Heartbeat = heartbeat },
	HttpService = { GenerateGUID = function()
		token += 1
		return "offline-" .. token
	end },
	ReplicatedStorage = { WaitForChild = function() return shared end },
}
local dependencies = {
	Arsenal = Arsenal, ZombiesCatalog = Catalog, ZombiesRules = Rules, ZombiesSession = Session,
	RobloxModelAssets = { clone = function(key)
		return if key:match("^Campaign") or key:match("^Zombies") then fixture.cloneStoreModel(key) else nil
	end },
	CombatService = {
		GetEquippedSlot = function() return 1 end,
		RefreshLoadout = function() return true end,
		Restock = function() return true end,
	},
	ProfileService = {
		get = function(player) return if player.ProfileLoading then nil else profile(player) end,
		awardZombies = function(player, id, record)
			if player.BlockZombiesRewards then
				return false, "unavailable"
			end
			local account = rewards[player.UserId] or {}
			assert(record.rewardId == id and record.playerId == player.UserId and not account[id])
			local applied, reason = Progression.awardZombies(profile(player), id, record, record.finishedAt)
			assert(applied, reason)
			account[id] = record
			rewards[player.UserId] = account
			return true
		end,
	},
}
local rawLoader
rawLoader = fixture.serverModuleLoader(workspace, {
	game = { GetService = function(_, name) return services[name] end },
	Instance = { new = instance },
	script = { Parent = {
		WaitForChild = function(_, name) return name end,
		ProfileService = "ProfileService", CombatService = "CombatService", ZombiesService = "ZombiesService",
		ZombiesLoreCatalog = "ZombiesLoreCatalog", RobloxModelPlacement = "RobloxModelPlacement", RobloxModelAssets = "RobloxModelAssets",
	} },
	os = { clock = function() return workspace.Now end, time = os.time },
	require = function(name) return dependencies[name] or rawLoader(name) end,
	RaycastParams = { new = function() return {} end },
	Random = { new = function() return { NextNumber = function() return 0.9 end } end },
	task = { spawn = function(callback) callback() end, delay = function() end },
})

local damageNext, damageAmount, coopTest, hazardOnNextSpawn
local productionInfected = rawLoader("ZombiesInfected")
dependencies.ZombiesInfected = {
	spawn = function(parent, position, enemy, stats)
		if hazardOnNextSpawn then
			hazardOnNextSpawn = false
			enemy = Catalog.EnemyById.hazard
		end
		return productionInfected.spawn(parent, position, enemy, stats)
	end,
	tick = function(enemy, target, params, time, delta)
		if not coopTest then
			return productionInfected.tick(enemy, target, params, time, delta)
		end
		enemy.lastMoveAt = time
		if damageNext and (damageNext - target).Magnitude < 0.01 then
			local hit = damageAmount or 500
			damageNext, damageAmount = nil, nil
			return hit
		end
		return nil
	end,
}
local service = rawLoader("ZombiesService")
local owner = instance("Player")
owner.UserId, owner.Parent = 41, players
local opponent = instance("Player")
opponent.UserId, opponent.Parent = 79, players
assert(not service.start(owner, "wrong-map"))
assert(service.start(owner, "quarantine_zero"))
assert(service.start(opponent, "dead_freight"))
assert(not service.start(owner, "silent_ridge"))
assert((service.getSpawn(owner).Position - service.getSpawn(opponent).Position).Magnitude > 170)
assert(service.isActive(owner) and service.isPlaying(owner))
assert(service.getLoadout(owner).primaryId == Catalog.StarterFirearm and service.getLoadout(owner).secondaryId == nil)

local avatar = instance("Model")
local root = instance("Part")
root.Name, root.Parent = "HumanoidRootPart", avatar
avatar.Root = root
local humanoid = instance("Humanoid")
humanoid.Health, humanoid.Parent = 100, avatar
local head = instance("Part")
head.Name, head.Parent = "Head", avatar
head.Position = service.getSpawn(owner).Position
owner.Character = avatar
avatar:PivotTo(service.getSpawn(owner))
service.bindCharacter(owner, avatar)
assert(humanoid.Health == 150 and humanoid.MaxHealth == 150)
assert(avatar:GetAttribute("LethalReady") and avatar:GetAttribute("TacticalReady"))
assert(avatar:GetAttribute("ZombiesLethalCharges") == 1 and avatar:GetAttribute("ZombiesTacticalCharges") == 1)
assert(avatar:GetAttribute("ZombiesUpgradeMask") == 0)
assert(service.useEquipment(owner, "Tactical", roblox.Vector3.new(0, 0, -1)))
assert(not service.useEquipment(owner, "Tactical", roblox.Vector3.new(0, 0, -1)))
assert(not avatar:GetAttribute("TacticalReady") and avatar:GetAttribute("ZombiesTacticalCharges") == 0)

local arena = assert(workspace:FindFirstChild("HostileOrdersZombies_1"))
assert(arena.PersistentPlayers[owner])
local mobs = assert(arena:FindFirstChild("Infected"))
assert(service.ready(owner))
for _ = 1, 9 do
	workspace.Now += 0.6
	heartbeat:Fire(0.6)
	local enemy
	for _, item in mobs.Children do
		if not item.Destroyed then
			assert(not enemy)
			enemy = item
		end
	end
	assert(enemy and enemy:GetAttribute("InfectedType") == "drifter")
	assert(service.canDamageTarget(owner, enemy))
	assert(not service.canDamageTarget(opponent, enemy))
	assert(not service.damageTarget(opponent, enemy, 1000, Catalog.StarterFirearm))
	local hit, eliminated = service.damageTarget(owner, enemy, 1000, Catalog.StarterFirearm)
	assert(hit and eliminated)
	assert(not service.damageTarget(owner, enemy, 1000, Catalog.StarterFirearm))
end
workspace.Now += 0.6
heartbeat:Fire(0.6)
assert(owner:GetAttribute("ZombiesPhase") == "Preparation")
assert(owner:GetAttribute("ZombiesCredits") == 1500)
workspace.Now += 2.1
heartbeat:Fire(2.1)
assert(rewards[owner.UserId]["offline-1:round:1"].zombiesXP == 100)
assert(rewards[owner.UserId]["offline-1:round:1"].weaponKills[Catalog.StarterFirearm] == 9)
assert(service.onPlayerDeath(owner) and service.isActive(owner) and not service.isPlaying(owner))
assert(owner:GetAttribute("ZombiesResult") == "Defeat")
service.stop(owner)
assert(arena.Destroyed and not service.isActive(owner))
assert(service.start(owner, "silent_ridge"))
service.stop(owner)
service.stop(opponent)
print("Solo Zombies world startup, isolation, combat, wave payout, equipment charge and cleanup passed offline.")

local function advance(seconds)
	workspace.Now += seconds
	heartbeat:Fire(seconds)
end

local function newPlayer(userId)
	local player = instance("Player")
	player.UserId, player.Parent, player.DisplayName = userId, players, "Operator " .. userId
	return player
end

local function bind(player)
	local character = instance("Model")
	local playerRoot = instance("Part")
	playerRoot.Name, playerRoot.Parent = "HumanoidRootPart", character
	character.Root = playerRoot
	local body = instance("Humanoid")
	body.Health, body.Parent = 100, character
	player.Character = character
	character:PivotTo(service.getSpawn(player))
	service.bindCharacter(player, character)
	return character, body
end

local function findInfected(arenaModel)
	local folder = arenaModel:FindFirstChild("Infected")
	for _, enemy in folder.Children do
		if not enemy.Destroyed then
			return enemy
		end
	end
	return nil
end

coopTest = true
local leader, medic, lost, returning = newPlayer(101), newPlayer(102), newPlayer(103), newPlayer(104)
local roster = { leader, medic, lost, returning }
local respawns = {}
local function respawn(player)
	respawns[player] = (respawns[player] or 0) + 1
	bind(player)
end
assert(not service.startParty({ leader, leader }, "quarantine_zero", respawn))
assert(not service.startParty({ leader }, "quarantine_zero", respawn))
assert(not service.startParty({ leader, medic, lost, returning, owner }, "quarantine_zero", respawn))
assert(service.startParty(roster, "quarantine_zero", respawn))
local firstCoopArena = assert(workspace:FindFirstChild("HostileOrdersZombies_1"))
local sessionId = assert(leader:GetAttribute("ZombiesSessionId"))
for _, player in roster do
	bind(player)
	assert(player:GetAttribute("ZombiesSessionId") == sessionId)
	assert(player:GetAttribute("ZombiesSelfRevives") == 0)
	assert(firstCoopArena.PersistentPlayers[player])
end
local outsider = newPlayer(999)
assert(service.start(outsider, "dead_freight"))
bind(outsider)
assert(outsider:GetAttribute("ZombiesSessionId") ~= sessionId)
assert(service.ready(leader))
advance(0.2)
assert(leader:GetAttribute("ZombiesReadyCount") == 1)
assert(leader:GetAttribute("ZombiesPhase") == "Preparation")
assert(leader:GetAttribute("ZombiesPhaseEndsAt") > workspace.Now and leader:GetAttribute("ZombiesBleedoutEndsAt") == 0)
assert(leader:GetAttribute("ZombiesPhaseEndsAt") == medic:GetAttribute("ZombiesPhaseEndsAt"))
for _, player in { medic, lost, returning } do
	assert(service.ready(player))
end
advance(0.6)
assert(leader:GetAttribute("ZombiesRoster") == 4 and medic:GetAttribute("ZombiesPhase") == "Wave")
assert(medic:GetAttribute("ZombiesPhaseEndsAt") == 0, "the ready deadline must clear as combat starts")

local firstEnemy = assert(findInfected(firstCoopArena))
assert(service.canDamageTarget(leader, firstEnemy) and service.canDamageTarget(medic, firstEnemy))
assert(not service.canDamageTarget(outsider, firstEnemy))
assert(service.damageTarget(medic, firstEnemy, 10, Catalog.StarterFirearm))
assert(service.damageTarget(leader, firstEnemy, 1000, Catalog.StarterFirearm))
assert(leader:GetAttribute("ZombiesCredits") == 500)
advance(0.6)
assert(leader:GetAttribute("ZombiesCredits") == 600)
assert(medic:GetAttribute("ZombiesCredits") == 540)
assert(lost:GetAttribute("ZombiesCredits") == 500)

local nextEnemy = assert(findInfected(firstCoopArena))
local leaderRoot = leader.Character.Root
local medicRoot = medic.Character.Root
local enemyPosition = nextEnemy:GetPivot().Position
leaderRoot.Position = enemyPosition + roblox.Vector3.new(0, 0, 1)
medicRoot.Position = enemyPosition + roblox.Vector3.new(0, 0, 4)
outsider.Character.Root.Position = medicRoot.Position
damageNext = leaderRoot.Position
advance(0.2)
advance(0.2)
assert(leader:GetAttribute("ZombiesState") == "Downed" and not service.isPlaying(leader))
local bleedout = leader:GetAttribute("ZombiesBleedoutEndsAt")
assert(bleedout > workspace.Now and bleedout <= workspace.Now + Catalog.BleedoutSeconds)
assert(leader:GetAttribute("ZombiesPhaseEndsAt") == 0 and medic:GetAttribute("ZombiesBleedoutEndsAt") == 0)
assert(not service.selfRevive(leader))
local prompt = assert(leaderRoot:FindFirstChild("ZombiesRevive"))
prompt.PromptButtonHoldBegan:Fire(outsider)
advance(4.1)
assert(leader:GetAttribute("ZombiesState") == "Downed")
assert(leader:GetAttribute("ZombiesReviveEndsAt") == 0 and outsider:GetAttribute("ZombiesReviveEndsAt") == 0)
prompt.PromptButtonHoldBegan:Fire(medic)
advance(0.2)
assert(leader:GetAttribute("ZombiesReviveRole") == "Receiving" and medic:GetAttribute("ZombiesReviveRole") == "Giving")
local startedAt = leader:GetAttribute("ZombiesReviveStartedAt")
local endsAt = leader:GetAttribute("ZombiesReviveEndsAt")
assert(endsAt - startedAt == Catalog.ReviveSeconds and medic:GetAttribute("ZombiesReviveEndsAt") == endsAt)
assert(leader:GetAttribute("ZombiesBleedoutEndsAt") == bleedout, "revive must not replace the bleedout deadline")
medicRoot.Position += roblox.Vector3.new(3, 0, 0)
advance(0.2)
assert(leader:GetAttribute("ZombiesState") == "Downed")
assert(leader:GetAttribute("ZombiesReviveEndsAt") == 0 and medic:GetAttribute("ZombiesReviveRole") == "", "movement must clear the revive")
medicRoot.Position -= roblox.Vector3.new(3, 0, 0)
prompt.PromptButtonHoldBegan:Fire(medic)
advance(1)
prompt.PromptButtonHoldEnded:Fire(medic)
advance(0.2)
assert(leader:GetAttribute("ZombiesState") == "Downed")
assert(leader:GetAttribute("ZombiesReviveRole") == "" and medic:GetAttribute("ZombiesReviveEndsAt") == 0, "release must clear the revive")
prompt.PromptButtonHoldBegan:Fire(medic)
advance(0.2)
assert(leader:GetAttribute("ZombiesReviveRole") == "Receiving")
damageNext, damageAmount = medicRoot.Position, 5
advance(0.2)
advance(0.2)
assert(damageNext == nil and leader:GetAttribute("ZombiesReviveRole") == "" and medic:GetAttribute("ZombiesReviveEndsAt") == 0,
	"damage to the medic must clear the revive without completing it")
prompt.PromptButtonHoldBegan:Fire(medic)
advance(4.1)
assert(leader:GetAttribute("ZombiesState") == "Alive" and service.isPlaying(leader))
assert(leader:GetAttribute("ZombiesHealth") == 75)
assert(leader:GetAttribute("ZombiesBleedoutEndsAt") == 0 and leader:GetAttribute("ZombiesReviveEndsAt") == 0
	and medic:GetAttribute("ZombiesReviveRole") == "")
assert(not leaderRoot:FindFirstChild("ZombiesRevive"))
assert(service.onPlayerDeath(lost))
assert(lost:GetAttribute("ZombiesState") == "Eliminated" and lost:GetAttribute("ZombiesRespawnRound") == 2)
assert(not service.isPlaying(lost) and service.isActive(lost))

local returningCredits = returning:GetAttribute("ZombiesCredits")
service.disconnect(returning)
assert(not service.isActive(returning) and not firstCoopArena.Destroyed)
advance(0.2)
assert(leader:GetAttribute("ZombiesReserves") == 1)
local oldPlayer = returning
returning = newPlayer(oldPlayer.UserId)
returning.ProfileLoading = true
assert(not service.tryRejoin(returning))
returning.ProfileLoading = false
assert(service.tryRejoin(returning))
assert(firstCoopArena.PersistentPlayers[returning] and not firstCoopArena.PersistentPlayers[oldPlayer])
assert(returning:GetAttribute("ZombiesSessionId") == sessionId and returning:GetAttribute("ZombiesCredits") == returningCredits)
bind(returning)
roster[4] = returning

medic.BlockZombiesRewards = true
local defeated = 1
for _ = 1, 100 do
	local infected = findInfected(firstCoopArena)
	if infected then
		assert(service.damageTarget(leader, infected, 1000, Catalog.StarterFirearm))
		defeated += 1
	end
	advance(0.6)
	if leader:GetAttribute("ZombiesPhase") == "Preparation" then
		break
	end
end
assert(defeated == Rules.roundPlan(1, 4).total)
assert(leader:GetAttribute("ZombiesPhase") == "Preparation")
advance(2.1)
assert(not rewards[medic.UserId], "unavailable profile should not accept a wave reward")
service.disconnect(medic)
medic = newPlayer(medic.UserId)
assert(service.tryRejoin(medic))
bind(medic)
roster[2] = medic
advance(2.1)
for _, player in roster do
	local record = assert(rewards[player.UserId][sessionId .. ":round:1"])
	assert(record.playerId == player.UserId and record.zombiesXP == 100)
end
local leaderWave = rewards[leader.UserId][sessionId .. ":round:1"]
local medicWave = rewards[medic.UserId][sessionId .. ":round:1"]
assert(leaderWave.weaponKills[Catalog.StarterFirearm] == defeated and leaderWave.eliminations == defeated and leaderWave.revives == 0)
assert(medicWave.weaponKills[Catalog.StarterFirearm] == nil and medicWave.eliminations == 0 and medicWave.revives == 1)

assert(not service.ready(lost))
for _, player in { leader, medic, returning } do
	assert(service.ready(player))
end
advance(0.6)
assert(respawns[lost] == 1 and lost:GetAttribute("ZombiesRound") == 2 and service.isPlaying(lost))
assert(lost:GetAttribute("ZombiesCredits") == 500 and lost:GetAttribute("ZombiesHealth") == 150)
assert(service.damageTarget(leader, assert(findInfected(firstCoopArena)), 1000, Catalog.StarterLethal))
service.stop(leader)
local finalCombat = assert(rewards[leader.UserId][sessionId .. ":final"])
assert(finalCombat.eliminations == 1 and finalCombat.zombiesXP == 0 and finalCombat.final == true)
assert(not firstCoopArena.Destroyed and service.isPlaying(medic))
for _, player in { medic, lost, returning } do
	service.disconnect(player)
end
assert(not firstCoopArena.Destroyed)
advance(91)
assert(firstCoopArena.Destroyed)
assert(not service.tryRejoin(newPlayer(medic.UserId)))
service.stop(outsider)
print("Four-player Zombies runtime passed shared waves, isolated credits and rewards, cooperative revives, reconnect and next-wave return.")

for size = 2, 3 do
	local smaller = {}
	for seat = 1, size do
		smaller[seat] = newPlayer(1100 + size * 10 + seat)
	end
	assert(service.startParty(smaller, "silent_ridge", respawn))
	local smallerArena = assert(workspace:FindFirstChild("HostileOrdersZombies_1"))
	for _, player in smaller do
		bind(player)
		assert(player:GetAttribute("ZombiesCoop") and player:GetAttribute("ZombiesRoster") == size)
		assert(service.ready(player))
	end
	advance(0.6)
	assert(smaller[1]:GetAttribute("ZombiesPhase") == "Wave")
	local smallerKills = 0
	for _ = 1, 80 do
		local infected = findInfected(smallerArena)
		if infected then
			assert(service.damageTarget(smaller[1], infected, 1000, Catalog.StarterFirearm))
			smallerKills += 1
		end
		advance(0.6)
		if smaller[1]:GetAttribute("ZombiesPhase") == "Preparation" then
			break
		end
	end
	assert(smallerKills == Rules.roundPlan(1, size).total)
	for _, player in smaller do
		service.stop(player)
	end
	assert(smallerArena.Destroyed)
end
print("Two- and three-player Zombies sessions reached the next preparation with their approved wave sizes.")

local function playCurrentWave(arenaModel, player)
	local count = 0
	for _ = 1, 160 do
		local infected = findInfected(arenaModel)
		if infected then
			assert(service.damageTarget(player, infected, 1000, Catalog.StarterFirearm))
			count += 1
		end
		advance(0.6)
		if player:GetAttribute("ZombiesPhase") == "Preparation" then
			return count
		end
	end
	error("The offline Zombies wave failed to end.")
end

do
	local tester = newPlayer(879)
	assert(service.start(tester, "quarantine_zero"))
	bind(tester)
	local hazardArena = assert(workspace:FindFirstChild("HostileOrdersZombies_1"))
	assert(service.ready(tester))
	advance(0.6)
	local beforeHazard = Rules.roundPlan(1, 1).total - 1
	for defeated = 1, beforeHazard do
		assert(service.damageTarget(tester, assert(findInfected(hazardArena)), 1000, Catalog.StarterFirearm))
		hazardOnNextSpawn = defeated == beforeHazard
		advance(0.6)
	end
	local hazard = assert(findInfected(hazardArena))
	assert(hazard:GetAttribute("InfectedType") == "hazard")
	assert(service.damageTarget(tester, hazard, 1000, Catalog.StarterFirearm))
	local effects = assert(hazardArena:FindFirstChild("Effects"))
	local warning = assert(effects:FindFirstChild("Contamination Warning"))
	assert(warning.Shape == roblox.Enum.PartType.Cylinder and warning.Size.Y == 13 and warning.Size.Z == 13,
		"The warning disk must represent the maximum 6.5-stud damage radius.")
	advance(0.2)
	assert(tester:GetAttribute("ZombiesPhase") == "Preparation" and not warning.Destroyed)
	advance(4.7)
	assert(not warning.Destroyed, "The contamination warning should last its full five seconds.")
	advance(0.2)
	assert(tester:GetAttribute("ZombiesPhase") == "Preparation" and warning.Destroyed,
		"Expired contamination warnings must disappear even between waves.")
	service.stop(tester)
	print("Hazard warning matched its radius and expired during preparation.")
end

do
	local survivor, downed = newPlayer(880), newPlayer(881)
	assert(service.startParty({ survivor, downed }, "quarantine_zero", respawn))
	bind(survivor)
	bind(downed)
	local extractionArena = assert(workspace:FindFirstChild("HostileOrdersZombies_1"))
	for round = 1, 9 do
		assert(service.ready(survivor) and service.ready(downed))
		advance(0.6)
		assert(playCurrentWave(extractionArena, survivor) == Rules.roundPlan(round, 2).total)
	end
	assert(service.ready(survivor) and service.ready(downed))
	advance(0.6)
	local eliminated = 0
	local planned = Rules.roundPlan(10, 2).total
	for _ = 1, 160 do
		local enemy = findInfected(extractionArena)
		if enemy then
			if eliminated == planned - 1 then
				downed.Character.Root.Position = enemy:GetPivot().Position + roblox.Vector3.new(0, 0, 1)
				damageNext = downed.Character.Root.Position
				advance(0.2)
				assert(downed:GetAttribute("ZombiesState") == "Downed")
			end
			local hit, defeated = service.damageTarget(survivor, enemy, 10000, Catalog.StarterFirearm)
			assert(hit and defeated)
			eliminated += 1
		end
		advance(0.6)
		if survivor:GetAttribute("ZombiesPhase") == "ExtractionVote" then
			break
		end
	end
	assert(eliminated == planned and downed:GetAttribute("ZombiesPhase") == "ExtractionVote")
	local voteDeadline = downed:GetAttribute("ZombiesPhaseEndsAt")
	local bleedout = downed:GetAttribute("ZombiesBleedoutEndsAt")
	assert(voteDeadline == workspace.Now + Catalog.VoteSeconds and bleedout > voteDeadline)
	assert(survivor:GetAttribute("ZombiesPhaseEndsAt") == voteDeadline)
	assert(service.voteExtraction(survivor, true) and service.voteExtraction(downed, true))
	advance(0.2)
	assert(downed:GetAttribute("ZombiesPhase") == "Extraction")
	assert(downed:GetAttribute("ZombiesPhaseEndsAt") == workspace.Now + Catalog.ExtractionSeconds
		and downed:GetAttribute("ZombiesBleedoutEndsAt") == bleedout)
	advance(bleedout - workspace.Now + 0.2)
	assert(downed:GetAttribute("ZombiesState") == "Eliminated" and downed:GetAttribute("ZombiesBleedoutEndsAt") == 0)
	assert(survivor:GetAttribute("ZombiesPhase") == "Extraction" and survivor:GetAttribute("ZombiesPhaseEndsAt") > workspace.Now)
	service.stop(downed)
	assert(downed:GetAttribute("ZombiesPhaseEndsAt") == 0 and downed:GetAttribute("ZombiesReviveEndsAt") == 0)
	service.stop(survivor)
	print("Zombies runtime passed an actual round-10 vote and extraction with independent bleedout and phase deadlines.")
end

local squadLead, squadMate = newPlayer(201), newPlayer(202)
local lateGuest, lastSeat, standby = newPlayer(203), newPlayer(204), newPlayer(205)
assert(service.startParty({ squadLead, squadMate }, "quarantine_zero", respawn))
bind(squadLead)
bind(squadMate)
local inviteArena = assert(workspace:FindFirstChild("HostileOrdersZombies_1"))
local inviteSession = squadLead:GetAttribute("ZombiesSessionId")
assert(squadLead:GetAttribute("ZombiesLateJoinOpen") and squadLead:GetAttribute("ZombiesOpenSeats") == 2)
assert(not service.invite(lateGuest, squadMate))
assert(not service.invite(squadLead, squadMate))

lateGuest.ProfileLoading = true
assert(not service.invite(squadLead, lateGuest))
lateGuest.ProfileLoading = false
assert(service.invite(squadLead, lateGuest))
local firstOffer = lateGuest:GetAttribute("ZombiesInviteId")
assert(type(firstOffer) == "string" and firstOffer ~= "")
assert(lateGuest:GetAttribute("ZombiesInviteFrom") == squadLead.UserId)
assert(lateGuest:GetAttribute("ZombiesInviteMap") == "Quarantine Zero")
assert(not service.acceptInvite(standby, firstOffer))
assert(not service.acceptInvite(lateGuest, "forged-offer"))
assert(not service.invite(squadMate, lateGuest))
assert(service.declineInvite(lateGuest, firstOffer))
assert(not service.acceptInvite(lateGuest, firstOffer))

assert(service.ready(squadLead) and service.ready(squadMate))
advance(0.6)
assert(squadLead:GetAttribute("ZombiesPhase") == "Wave")
assert(service.invite(squadMate, lateGuest))
local consent = lateGuest:GetAttribute("ZombiesInviteId")
assert(consent ~= firstOffer)
lateGuest.ProfileLoading = true
assert(not service.acceptInvite(lateGuest, consent))
assert(lateGuest:GetAttribute("ZombiesInviteId") == consent)
lateGuest.ProfileLoading = false
lateGuest.BlockStreaming = true
assert(not service.acceptInvite(lateGuest, consent))
assert(not service.isActive(lateGuest) and lateGuest:GetAttribute("ZombiesInviteId") == consent)
lateGuest.BlockStreaming = false
assert(service.acceptInvite(lateGuest, consent))
assert(service.isActive(lateGuest) and not service.isPlaying(lateGuest))
assert(not service.acceptInvite(lateGuest, consent))
assert(lateGuest:GetAttribute("ZombiesCredits") == 500 and lateGuest:GetAttribute("ZombiesSessionId") == inviteSession)
assert(lateGuest:GetAttribute("ZombiesInviteId") == "" and inviteArena.PersistentPlayers[lateGuest])
assert(not respawns[lateGuest], "Gameplay must spawn once through the Match handoff only")
bind(lateGuest)
assert(service.isPlaying(lateGuest))

service.disconnect(squadMate)
assert(service.invite(squadLead, lastSeat) and service.invite(squadLead, standby))
local lastSeatOffer = lastSeat:GetAttribute("ZombiesInviteId")
local competingOffer = standby:GetAttribute("ZombiesInviteId")
assert(service.acceptInvite(lastSeat, lastSeatOffer))
assert(not service.acceptInvite(standby, competingOffer))
assert(standby:GetAttribute("ZombiesInviteId") == "")
assert(not service.invite(squadLead, standby))
local originalMate = squadMate
squadMate = newPlayer(originalMate.UserId)
squadMate.BlockStreaming = true
assert(not service.tryRejoin(squadMate))
squadMate.BlockStreaming = false
assert(service.tryRejoin(squadMate), "an accepted invite must not steal a reconnect seat")
bind(squadMate)
assert((service.getSpawn(squadMate).Position - service.getSpawn(lastSeat).Position).Magnitude > 1)
assert(service.damageTarget(lateGuest, assert(findInfected(inviteArena)), 1000, Catalog.StarterFirearm))
advance(0.6)
assert(playCurrentWave(inviteArena, squadLead) + 1 == Rules.roundPlan(1, 2).total)
advance(2.1)
assert(rewards[lateGuest.UserId][inviteSession .. ":participation:1"].eliminations == 1)
assert(not rewards[lateGuest.UserId][inviteSession .. ":round:1"])
assert(not rewards[lastSeat.UserId])
assert(lastSeat:GetAttribute("ZombiesCredits") == 500)
assert(rewards[squadMate.UserId][inviteSession .. ":round:1"].zombiesXP == 100)
bind(lastSeat)
for _, player in { squadLead, squadMate, lateGuest, lastSeat } do
	assert(service.ready(player))
end
advance(0.6)
assert(playCurrentWave(inviteArena, squadLead) == Rules.roundPlan(2, 4).total)
advance(2.1)
assert(rewards[lateGuest.UserId][inviteSession .. ":round:2"].zombiesXP == 100)
assert(rewards[lastSeat.UserId][inviteSession .. ":round:2"].zombiesXP == 100)
for _, player in { squadLead, squadMate, lateGuest, lastSeat } do
	service.stop(player)
end
assert(inviteArena.Destroyed)

local closer, closerMate, waiting = newPlayer(211), newPlayer(212), newPlayer(213)
assert(service.startParty({ closer, closerMate }, "silent_ridge", respawn))
bind(closer)
bind(closerMate)
local closingArena = assert(workspace:FindFirstChild("HostileOrdersZombies_1"))
assert(service.invite(closerMate, waiting))
local staleOffer = waiting:GetAttribute("ZombiesInviteId")
advance(30.1)
assert(not service.acceptInvite(waiting, staleOffer))
assert(waiting:GetAttribute("ZombiesInviteId") == "")
assert(playCurrentWave(closingArena, closer) == Rules.roundPlan(1, 2).total)
for round = 2, 4 do
	assert(service.ready(closer) and service.ready(closerMate))
	advance(0.6)
	assert(playCurrentWave(closingArena, closer) == Rules.roundPlan(round, 2).total)
end
assert(closer:GetAttribute("ZombiesRound") == 4)
assert(service.invite(closer, waiting))
local beforeFive = waiting:GetAttribute("ZombiesInviteId")
assert(service.ready(closer) and service.ready(closerMate))
advance(0.6)
assert(closer:GetAttribute("ZombiesRound") == 5)
assert(not closer:GetAttribute("ZombiesLateJoinOpen") and closer:GetAttribute("ZombiesOpenSeats") == 0)
assert(not service.acceptInvite(waiting, beforeFive) and not service.invite(closer, waiting))
assert(waiting:GetAttribute("ZombiesInviteId") == "")
service.stop(closer)
service.stop(closerMate)
assert(closingArena.Destroyed)
assert(service.startParty({ closer, closerMate }, "silent_ridge", respawn, false))
assert(not service.invite(closer, waiting))
service.stop(closer)
service.stop(closerMate)
assert(service.start(waiting, "silent_ridge"))
assert(not service.invite(waiting, closer))
service.stop(waiting)
print("Zombie squad invites passed explicit consent, starter loadout, account receipts, 90-second reserves, cap races and the round-five cutoff.")

rawLoader("ProfileRuntime.server")
local profileRequest = assert(shared:FindFirstChild("ProfileRequest"))
local function read(player, mode)
	advance(0.3)
	return profileRequest.OnServerInvoke(player, "getZombiesLore", mode)
end

local function usePrompt(terrain, name, player, nearby)
	local station = assert(terrain:FindFirstChild(name))
	local prompt = assert(station:FindFirstChildOfClass("ProximityPrompt"))
	if nearby then
		player.Character.Root.Position = station.Position + roblox.Vector3.new(0, 1, 1)
	end
	prompt.Triggered:Fire(player)
	return prompt
end

for mapIndex, map in Catalog.Maps do
	local reader = newPlayer(1500 + mapIndex * 10)
	local teammate = newPlayer(reader.UserId + 1)
	local visitor = newPlayer(reader.UserId + 2)
	assert(service.startParty({ reader, teammate }, map.id, respawn))
	bind(reader)
	bind(teammate)
	local storyArena = assert(workspace:FindFirstChild("HostileOrdersZombies_1"))
	local geometry = assert(storyArena:FindFirstChild("Environment"))
	local stations = assert(storyArena:FindFirstChild("Stations"))
	assert(reader:GetAttribute("ZombiesQuestStage") == "Access")
	local before = assert(read(reader, "field"))
	assert(before.mode == "field" and before.maps[1].mapId == map.id and #before.maps[1].records == 0)
	assert(not read(visitor, "field"), "a lobby user cannot read another squad's field records")
	local locked = assert(read(reader, "archive"))
	assert(not locked.maps[mapIndex].unlocked and #locked.maps[mapIndex].records == 0 and locked.maps[mapIndex].summary == nil)
	assert(not read(reader, map.id), "remote must only expose the two permitted scopes")
	local firstRecordPrompt = usePrompt(stations, map.records[1], reader, true)
	assert(firstRecordPrompt.Enabled ~= false and reader:GetAttribute("ZombiesRecords") == 0)
	for round = 1, 3 do
		assert(service.ready(reader) and service.ready(teammate))
		advance(0.6)
		assert(playCurrentWave(storyArena, reader) == Rules.roundPlan(round, 2).total)
		local teammateCredits = teammate:GetAttribute("ZombiesCredits")
		local firstZone = round * 2
		for zone = firstZone, math.min(firstZone + 1, #map.zones) do
			local gate = assert(geometry:FindFirstChild(map.zones[zone] .. " Gate"))
			usePrompt(geometry, gate.Name, reader, true)
			assert(gate.Destroyed, "funded quest route did not open")
		end
		assert(teammate:GetAttribute("ZombiesCredits") == teammateCredits, "squad unlocks must charge only the buyer")
	end

	for _, child in geometry.Children do
		assert(child.Name ~= "Shortcut Gate" or child.Destroyed, "Unlocked room pairs must open both shortcut gates")
	end
	assert(reader:GetAttribute("ZombiesQuestStage") == "Power")
	local switch1 = usePrompt(stations, map.powerInteractions[1], reader, true)
	assert(switch1.Enabled == false and not reader:GetAttribute("ZombiesPowered"))
	usePrompt(stations, map.powerInteractions[2], teammate, true)
	advance(0.2)
	assert(reader:GetAttribute("ZombiesPowered") and reader:GetAttribute("ZombiesQuestStage") == "Records")
	reader.Character.Root.Position = service.getSpawn(reader).Position
	usePrompt(stations, map.records[1], reader, false)
	assert(reader:GetAttribute("ZombiesRecords") == 0, "records still require proximity")

	usePrompt(stations, map.records[3], reader, true)
	local teammateRead = assert(read(teammate, "field"))
	assert(#teammateRead.maps[1].records == 1 and teammateRead.maps[1].records[1].title == map.records[3])
	local record = teammateRead.maps[1].records[1]
	assert(type(record.source) == "string" and #record.body > 80)
	assert(teammate:GetAttribute("ZombiesRecords") == 1)
	usePrompt(stations, map.records[3], teammate, true)
	assert(teammate:GetAttribute("ZombiesRecords") == 1, "duplicate prompts must not count twice")
	usePrompt(stations, map.records[1], teammate, true)
	usePrompt(stations, map.records[2], reader, true)
	advance(0.2)
	assert(reader:GetAttribute("ZombiesQuestStage") == "Transmit")
	assert(#assert(read(reader, "field")).maps[1].records == 3)
	assert(not assert(read(teammate, "archive")).maps[mapIndex].unlocked,
		"recovering files alone must not unlock a durable archive")
	usePrompt(stations, "Evidence Terminal", reader, true)
	assert(reader:GetAttribute("ZombiesQuestStage") == "Defend")
	assert(reader:GetAttribute("ZombiesQuestHint"):find("wave 4"))

	teammate.BlockZombiesRewards = true
	assert(service.ready(reader) and service.ready(teammate))
	advance(0.6)
	assert(playCurrentWave(storyArena, reader) == Rules.roundPlan(4, 2).total)
	advance(2.1)
	assert(reader:GetAttribute("ZombiesQuestComplete") and reader:GetAttribute("ZombiesQuestStage") == "Complete")
	local unlocked = assert(read(reader, "archive")).maps[mapIndex]
	assert(unlocked.unlocked and #unlocked.records == 3 and #unlocked.summary > 50)
	assert(profile(reader).claimedRewardIds[map.rewardId] == true)
	assert(not assert(read(teammate, "archive")).maps[mapIndex].unlocked,
		"one account's archived rewards must not change another account's state")
	assert(not assert(read(visitor, "archive")).maps[mapIndex].unlocked)
	teammate.BlockZombiesRewards = false
	advance(2.1)
	assert(assert(read(teammate, "archive")).maps[mapIndex].unlocked)
	assert(rewards[reader.UserId][map.rewardId].zombiesXP == 1000 and rewards[teammate.UserId][map.rewardId].zombiesXP == 1000)

	if mapIndex == 2 then
		local credits = reader:GetAttribute("ZombiesCredits")
		assert(credits >= 1200)
		local mystery = usePrompt(stations, "Mystery Box", reader, true)
		assert(mystery.ObjectText:find("Mystery Box", 1, true) and reader:GetAttribute("ZombiesCredits") == credits - 950)
		usePrompt(stations, "Ammunition", reader, true)
		assert(reader:GetAttribute("ZombiesCredits") == credits - 1200)
	end

	if mapIndex == 1 then
		local avatar = reader.Character
		local supplyBit = bit32.lshift(1, table.find(Catalog.Upgrades, Catalog.UpgradeById.supply_harness) - 1)
		usePrompt(stations, "Supply Harness", reader, true)
		assert(avatar:GetAttribute("ZombiesUpgradeMask") == supplyBit and avatar:GetAttribute("ZombiesLethalCharges") == 2
			and avatar:GetAttribute("ZombiesTacticalCharges") == 2, "a real powered upgrade must publish both extra charges")
		assert(teammate.Character:GetAttribute("ZombiesUpgradeMask") == 0
			and teammate.Character:GetAttribute("ZombiesTacticalCharges") == 1, "upgrades and charges stay on the buyer")
		local head = instance("Part")
		head.Name, head.Parent, head.Position = "Head", avatar, avatar.Root.Position
		local aim = roblox.Vector3.new(0, 1, 0)
		assert(service.useEquipment(reader, "Lethal", aim))
		assert(avatar:GetAttribute("ZombiesLethalCharges") == 1 and avatar:GetAttribute("LethalReady"))
		assert(service.useEquipment(reader, "Lethal", aim))
		assert(avatar:GetAttribute("ZombiesLethalCharges") == 0 and not avatar:GetAttribute("LethalReady"))
		assert(not service.useEquipment(reader, "Lethal", aim), "an empty slot cannot spend twice")
		assert(service.useEquipment(reader, "Tactical", aim) and avatar:GetAttribute("ZombiesTacticalCharges") == 1)
		usePrompt(stations, "Equipment Supply", reader, true)
		assert(avatar:GetAttribute("ZombiesLethalCharges") == 2 and avatar:GetAttribute("ZombiesTacticalCharges") == 2)

		assert(service.ready(reader) and service.ready(teammate))
		advance(0.6)
		local enemy = assert(findInfected(storyArena))
		local position = enemy:GetPivot().Position
		avatar.Root.Position = position + roblox.Vector3.new(0, 0, 1)
		teammate.Character.Root.Position = position + roblox.Vector3.new(0, 0, 4)
		damageNext = avatar.Root.Position
		advance(0.2)
		advance(0.2)
		assert(reader:GetAttribute("ZombiesState") == "Downed" and avatar:GetAttribute("ZombiesUpgradeMask") == supplyBit)
		local revivePrompt = assert(avatar.Root:FindFirstChild("ZombiesRevive"))
		revivePrompt.PromptButtonHoldBegan:Fire(teammate)
		advance(Catalog.ReviveSeconds + 0.2)
		assert(reader:GetAttribute("ZombiesState") == "Alive" and avatar:GetAttribute("ZombiesUpgradeMask") == supplyBit
			and avatar:GetAttribute("ZombiesLethalCharges") == 2, "revival must restore the upgrade and charges on the live HUD")
		advance(Catalog.ReviveProtectionSeconds + 0.2)
		damageNext = avatar.Root.Position
		advance(0.2)
		assert(reader:GetAttribute("ZombiesState") == "Downed")
		advance(Catalog.BleedoutSeconds + 0.2)
		assert(reader:GetAttribute("ZombiesState") == "Eliminated" and avatar:GetAttribute("ZombiesUpgradeMask") == 0,
			"elimination must clear the lost survival upgrades")
	end

	service.stop(reader)
	service.stop(teammate)
	assert(not read(reader, "field"))
	local returningReader = newPlayer(reader.UserId)
	assert(assert(read(returningReader, "archive")).maps[mapIndex].unlocked, "the archive must follow the stored account after a session")
	if mapIndex == 1 then
		assert(service.start(returningReader, map.id))
		local fresh = bind(returningReader)
		assert(fresh:GetAttribute("ZombiesUpgradeMask") == 0 and fresh:GetAttribute("ZombiesLethalCharges") == 1
			and fresh:GetAttribute("ZombiesTacticalCharges") == 1, "survival upgrades never carry into a new run")
		service.stop(returningReader)
		print("Live Zombies prompt fixtures passed equipment spend/refill, powered Supply Harness, revive retention and elimination reset.")
	end
end
print("All three Zombies quest prompt chains passed stage feedback, shared field reads, normal wave completion, independent saved archives, and reward retry.")
