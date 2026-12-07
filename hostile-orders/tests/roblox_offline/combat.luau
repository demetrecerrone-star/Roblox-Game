-- From hostile-orders/, run: lune run tests/roblox_offline/combat.luau
local fs = require('@lune/fs')
assert(fs.isDir('src/shared'), 'Run this test from hostile-orders/')
local luau = require('@lune/luau')
local roblox = require('@lune/roblox')
local base = 'src/'
local Vector3 = roblox.Vector3
local events = function()
	local listeners = {}
	return {
		Connect = function(_, handler)
			table.insert(listeners, handler)
			local index = #listeners
			return { Disconnect = function() listeners[index] = false end }
		end,
		Once = function(self, handler)
			local connection
			connection = self:Connect(function(...)
				connection:Disconnect()
				handler(...)
			end)
			return connection
		end,
		Fire = function(_, ...)
			for _, handler in listeners do
				if handler then handler(...) end
			end
		end,
	}
end
local seconds = 100
local timers = {}
local heartbeat = events()
local function runTask(thread, ...)
	local ok, delay = coroutine.resume(thread, ...)
	assert(ok, delay)
	if coroutine.status(thread) == 'suspended' then
		table.insert(timers, { time = seconds + delay, callback = function() runTask(thread) end })
	end
end
local function advance(duration)
	seconds += duration
	for i = #timers, 1, -1 do
		if timers[i].time <= seconds then
			table.remove(timers, i).callback()
		end
	end
	heartbeat:Fire(duration)
end
local lastMovementDrive
local function object(kind)
	local value = { Name = kind, Destroying = events() }
	if kind == 'LinearVelocity' then
		lastMovementDrive = value
	end
	function value:Destroy()
		self.Destroying:Fire()
		self.Parent = nil
	end
	return value
end
local function model(name)
	local attrs = {}
	local signals = {}
	local body = object(name)
	body.Parent = true
	local head = object('Head')
	head.Parent = body
	head.Position = Vector3.zero
	function head:FindFirstAncestorOfClass() return body end
	local root = { CFrame = roblox.CFrame.identity, Position = Vector3.zero, Parent = body }
	local humanoid = { Health = 100, MaxHealth = 100, HealthChanged = events(), Died = events(), CameraOffset = Vector3.zero }
	function humanoid:TakeDamage(value)
		if self.Health == 0 then return end
		self.Health = math.max(0, self.Health - value)
		self.HealthChanged:Fire(self.Health)
		if self.Health == 0 then self.Died:Fire() end
	end
	body.contents = { Head = head, HumanoidRootPart = root, Humanoid = humanoid }
	function body:FindFirstChild(name) return self.contents[name] end
	function body:WaitForChild(name) return self:FindFirstChild(name) end
	function body:FindFirstChildOfClass(name) return self:FindFirstChild(name) end
	function body:GetAttribute(name) return attrs[name] end
	function body:GetAttributeChangedSignal(name)
		signals[name] = signals[name] or events()
		return signals[name]
	end
	function body:SetAttribute(name, value)
		if attrs[name] == value then
			return
		end
		attrs[name] = value
		if signals[name] then
			signals[name]:Fire()
		end
	end
	return body
end
local players = { PlayerAdded = events(), PlayerRemoving = events(), roster = {} }
function players:GetPlayers() return self.roster end
function players:GetPlayerFromCharacter(character)
	for _, player in self.roster do
		if player.Character == character then return player end
	end
end
local function player(name, team)
	local p = { Name = name, Character = model(name), Parent = players, CharacterAdded = events(), Team = team, mode = 'Standard', activity = 'match' }
	local attributes = {}
	function p:GetAttribute(key) return attributes[key] end
	function p:SetAttribute(key, value) attributes[key] = value end
	table.insert(players.roster, p)
	return p
end
local attacker = player('Attacker', 'Rookwell')
local enemy = player('Enemy', 'Harrow')
local ally = player('Ally', 'Rookwell')
attacker.Character.contents.HumanoidRootPart.Position = Vector3.zAxis * 7
local npc = model('Test Hologram')
local rangeTargetA = model('Lane A')
local rangeTargetB = model('Lane B')
local immuneTarget = model('Immune target')
local rangeTargets = { [rangeTargetA] = true, [rangeTargetB] = true, [immuneTarget] = true }
local workspaceMock = { hit = enemy.Character.contents.Head }
function workspaceMock:GetServerTimeNow() return seconds end
function workspaceMock:Raycast(_, vector)
	local hit = self.hit
	if self.pelletHits then
		hit = table.remove(self.pelletHits, 1)
	end
	if hit then return { Instance = hit, Position = vector.Unit * 8, Normal = Vector3.zAxis } end
end
local thirdPersonCamo
local weaponPresentation = { Build = function(_, _, _, camouflage)
	if camouflage then
		thirdPersonCamo = camouflage
	end
	local view = object('Weapon')
	view.PrimaryPart = object('WeaponRoot')
	view.PivotTo = function() end
	return view
end }
local equipment = { Create = function()
	return {
		HitProp = function() return false end,
		RemoveActor = function() end,
		ClearIfInactive = function() end,
		Use = function() return true end,
	}
end }
local arsenal = luau.load(fs.readFile(base .. 'shared/Arsenal.lua'))()
local assets = { Arsenal = arsenal, WeaponPresentation = weaponPresentation }
function assets:WaitForChild(name) return self[name] end
local poseUpdates = 0
local services = {
	Debris = { AddItem = function() end },
	Players = players,
	ReplicatedStorage = { WaitForChild = function() return assets end },
	RunService = { Heartbeat = heartbeat },
	TweenService = { Create = function(_, joint, _, goal)
		return {
			Cancel = function() end,
			Play = function()
				assert(joint.Name == 'WeaponMount')
				joint.C0 = goal.C0
				poseUpdates += 1
			end,
		}
	end },
	Workspace = workspaceMock,
}
local env = setmetatable({
	game = { GetService = function(_, name) return services[name] end },
	script = { Parent = { WaitForChild = function() return equipment end } },
	require = function(module) return module end,
	task = {
		spawn = function(fn, ...) runTask(coroutine.create(fn), ...) end,
		wait = function(delay) coroutine.yield(delay) end,
		delay = function(delay, fn) table.insert(timers, { time = seconds + delay, callback = fn }) end,
	},
	Instance = { new = object },
	Random = { new = function()
		return { NextNumber = function(_, a, b) return if a then (a + b)/2 else 0.25 end }
	end },
	RaycastParams = { new = function() return {} end },
	TweenInfo = { new = function() return {} end },
	Vector3 = Vector3,
	CFrame = roblox.CFrame,
	Color3 = roblox.Color3,
	Enum = roblox.Enum,
}, { __index = getfenv() })
local load = luau.load(fs.readFile(base .. 'server/CombatService.lua'))
setfenv(load, env)
local combat = load()
local remote = { OnServerEvent = events() }
local scored, assisted, used, npcHits, pveEquipmentUsed = 0, 0, 0, 0, 0
local testLoadouts = {}
local rangeStats, targetDamageCalls = {}, {}
combat.Start({
	CombatRemote = remote,
	IsActive = function(p) return p.activity == 'match' end,
	IsRangePlayer = function(p) return p.activity == 'range' end,
	IsPvEPlayer = function(p) return p.activity == 'pve' end,
	UsePvEEquipment = function(p, action, aim)
		assert(p.activity == 'pve' and action == 'Lethal' and aim.Magnitude == 1)
		pveEquipmentUsed += 1
		return true
	end,
	CanDamage = function(source, target) return source.mode == 'Hardcore' or source.Team ~= target.Team end,
	GetMode = function(p) return p.mode end,
	GetLoadout = function(p) return testLoadouts[p] end,
	GetWeaponCamouflage = function(p, id)
		return if p == attacker and id == 'weapon.ar.01' then 'camouflage.blackout' else nil
	end,
	OnElimination = function() scored += 1 end,
	OnAssist = function() assisted += 1 end,
	OnWeaponUsed = function() used += 1 end,
	OnRangeShot = function(p, hitAny)
		assert(p.activity == 'range' and type(hitAny) == 'boolean')
		local counts = rangeStats[p] or { shots = 0, hits = 0 }
		counts.shots += 1
		counts.hits += if hitAny then 1 else 0
		rangeStats[p] = counts
	end,
	CanDamageTarget = function(p, candidate)
		return (p.activity ~= 'match' and candidate == npc) or (p.activity == 'range' and rangeTargets[candidate] == true)
	end,
	DamageTarget = function(_, candidate, damageValue, weaponId)
		if rangeTargets[candidate] then
			targetDamageCalls[candidate] = (targetDamageCalls[candidate] or 0) + 1
			if candidate == immuneTarget then
				return false, false
			end
			local humanoid = candidate.contents.Humanoid
			local before = humanoid.Health
			humanoid:TakeDamage(damageValue)
			return humanoid.Health < before, humanoid.Health <= 0
		end
		assert(candidate == npc)
		assert(weaponId == 'weapon.ar.01')
		npcHits += 1
		local health = candidate.contents.Humanoid
		health:TakeDamage(damageValue)
		return true, health.Health == 0
	end,
})
local function fire(p, aim)
	remote.OnServerEvent:Fire(p, 'Fire', aim or -Vector3.zAxis)
end
local function ammo(p) return p.Character:GetAttribute('Ammo') end
assert(ammo(attacker) == 30)
assert(thirdPersonCamo == 'camouflage.blackout' and attacker.Character:GetAttribute('WeaponCamouflage') == thirdPersonCamo)
assert(enemy.Character:GetAttribute('WeaponCamouflage') == '')
fire(attacker, Vector3.new(0 / 0, 0, 0))
assert(ammo(attacker) == 30 and enemy.Character.contents.Humanoid.Health == 100)
fire(attacker)
assert(ammo(attacker) == 29 and enemy.Character.contents.Humanoid.Health < 100)
assert(enemy.Character:GetAttribute('DamagePulse') == 1)
assert(enemy.Character:GetAttribute('DamageDirection') == Vector3.zAxis and enemy.Character:GetAttribute('DamageDirectionAt') == seconds)
fire(attacker)
assert(ammo(attacker) == 29, 'Accepted a shot before cadence elapsed')
advance(0.4)
workspaceMock.hit = ally.Character.contents.Head
fire(attacker)
assert(ally.Character.contents.Humanoid.Health == 100, 'Standard team damage')
advance(0.4)
workspaceMock.hit = enemy.Character.contents.Head
enemy.Character:SetAttribute('SpawnProtectedUntil', seconds + 1)
local damaged = enemy.Character.contents.Humanoid.Health
fire(attacker)
assert(enemy.Character.contents.Humanoid.Health == damaged, 'Damaged protected spawn')
remote.OnServerEvent:Fire(attacker, 'Reload')
assert(attacker.Character:GetAttribute('Reloading') == true)
assert(attacker.Character:GetAttribute('ReloadEmpty') == false)
assert(attacker.Character:GetAttribute('ReloadStartAt') == seconds)
assert(attacker.Character:GetAttribute('ReloadFinishAt') > seconds)
assert(poseUpdates == 1)
advance(2.5)
assert(ammo(attacker) == 30 and attacker.Character:GetAttribute('Reserve') == 87)
assert(attacker.Character:GetAttribute('ReloadFinishAt') == 0 and poseUpdates == 2)
fire(ally)
for _ = 1, 5 do advance(0.4); fire(attacker) end
assert(scored == 1 and assisted == 1, 'Elimination or assist was duplicated or uncredited')
attacker.activity = 'range'
workspaceMock.hit = npc.contents.Head
advance(0.4)
local usedBefore = used
fire(attacker)
assert(npcHits == 1 and used == usedBefore and scored == 1, 'Range mutated match progression')
assert(rangeStats[attacker].shots == 1 and rangeStats[attacker].hits == 1)
workspaceMock.hit = nil
advance(0.2)
local rangeAmmo = ammo(attacker)
local rangeShot = attacker.Character:GetAttribute('ShotPulse')
remote.OnServerEvent:Fire(attacker, 'Melee', -Vector3.zAxis)
assert(attacker.Character:GetAttribute('MeleePulse') == 1 and ammo(attacker) == rangeAmmo)
assert(attacker.Character:GetAttribute('ShotPulse') == rangeShot)
assert(rangeStats[attacker].shots == 1, 'Melee incremented firearm accuracy statistics')
attacker.activity = 'pve'
attacker.mode = 'Zombies'
workspaceMock.hit = npc.contents.Head
advance(1)
fire(attacker)
assert(npcHits == 2 and used == usedBefore, 'PvE is not routed without match stats')
assert(rangeStats[attacker].shots == 1, 'PvE fired into the Range shot feed')
workspaceMock.hit = ally.Character.contents.Head
advance(0.4)
fire(attacker)
assert(ally.Character.contents.Humanoid.Health == 100, 'PvE weapon damaged a player')
attacker.activity = 'match'
attacker.mode = 'Hardcore'
attacker.Character = model('Attacker')
attacker.CharacterAdded:Fire(attacker.Character)
assert(attacker.Character.contents.Humanoid.MaxHealth == 30)
attacker.Character.contents.Humanoid:TakeDamage(10)
advance(6)
assert(attacker.Character.contents.Humanoid.Health == 20, 'Hardcore regenerated')
ally.Character.contents.Humanoid:TakeDamage(10)
advance(6)
assert(ally.Character.contents.Humanoid.Health == 100, 'Standard failed to regenerate')
local recovering = ally.Character.contents.Humanoid
recovering:TakeDamage(60)
advance(4.9)
assert(recovering.Health == 40, 'Standard regenerated during the damage delay')
advance(0.2)
assert(math.abs(recovering.Health - 42) < 0.001, 'Standard counted time before the regeneration delay expired')
advance(0.5)
assert(math.abs(recovering.Health - 52) < 0.001, 'Standard did not observe its recovery rate')
print('Combat mock passed: loadout, invalid aim, cadence, friendly-fire rules, protection, reload, assist/kill deduplication, isolated practice/PvE damage, mode healing')
local zombie = player('Survivor', nil)
zombie.activity = 'pve'
zombie.mode = 'Zombies'
testLoadouts[zombie] = { primaryId = 'weapon.pistol.01', id = 'class.assault' }
players.PlayerAdded:Fire(zombie)
assert(zombie.Character:GetAttribute('SecondaryAvailable') == false)
assert(zombie.Character:GetAttribute('DeployedClassId') == nil)
assert(combat.GetEquippedSlot(zombie) == 1)
workspaceMock.hit = nil
fire(zombie)
assert(ammo(zombie) == 14)
local health = zombie.Character.contents.Humanoid
health:TakeDamage(20)
testLoadouts[zombie].secondaryId = 'weapon.ar.02'
assert(combat.RefreshLoadout(zombie, 2))
assert(zombie.Character:GetAttribute('SecondaryAvailable') == true)
assert(ammo(zombie) == 14 and health.Health == 80 and combat.GetEquippedSlot(zombie) == 1)
remote.OnServerEvent:Fire(zombie, 'Reload')
advance(2.5)
assert(ammo(zombie) == 15 and zombie.Character:GetAttribute('Reserve') == 44)
assert(combat.Restock(zombie, 1))
assert(ammo(zombie) == 15 and zombie.Character:GetAttribute('Reserve') == 45)
assert(not combat.Restock(zombie, 1) and health.Health == 80)
remote.OnServerEvent:Fire(zombie, 'Lethal', 'invalid')
assert(pveEquipmentUsed == 0)
remote.OnServerEvent:Fire(zombie, 'Lethal', -Vector3.zAxis * 1.3)
remote.OnServerEvent:Fire(zombie, 'Lethal', -Vector3.zAxis)
assert(pveEquipmentUsed == 1, 'PvE equipment did not enforce aim validation and cooldown')
assert(zombie.Character:GetAttribute('EquipmentPulse') == 1 and zombie.Character:GetAttribute('EquipmentAction') == 'Lethal')
assert(not combat.RefreshRangeLoadout(zombie), 'Range refresh admitted a PvE player')
print('Zombies combat mock passed: starter slot, purchase capacity, ammo carryover, reserve restock and health preservation')

local tester = player('RangeTester', nil)
tester.activity = 'range'
testLoadouts[tester] = { id = 'class.assault', primaryId = 'weapon.ar.01', perkIds = { 'perk.fleetfoot' } }
players.PlayerAdded:Fire(tester)
assert(tester.Character:GetAttribute('DeployedClassId') == 'class.assault')
local reserveAtStart = tester.Character:GetAttribute('Reserve')
workspaceMock.hit = nil
for _ = 1, 30 do
	advance(0.30)
	fire(tester)
end
assert(ammo(tester) == 0)
assert(rangeStats[tester].shots == 30 and rangeStats[tester].hits == 0)
remote.OnServerEvent:Fire(tester, 'Reload')
assert(tester.Character:GetAttribute('ReloadEmpty') and tester.Character:GetAttribute('Reloading'))
local reloadEnds = tester.Character:GetAttribute('ReloadFinishAt')
remote.OnServerEvent:Fire(tester, 'Slot', 2)
assert(not tester.Character:GetAttribute('ReloadEmpty') and not tester.Character:GetAttribute('Reloading'))
assert(tester.Character:GetAttribute('WeaponSwapStartAt') == seconds)
local swapEnds = tester.Character:GetAttribute('WeaponSwapFinishAt')
assert(swapEnds > seconds and ammo(tester) == 15)
advance(0.10)
fire(tester)
assert(ammo(tester) == 15, 'Swap presentation changed the fire lock')
advance(swapEnds - seconds + 0.01)
fire(tester)
assert(ammo(tester) == 14)
advance(reloadEnds - seconds + 0.01)
remote.OnServerEvent:Fire(tester, 'Slot', 1)
assert(ammo(tester) == 0, 'Canceled empty reload restored ammo')
advance(0.25)
remote.OnServerEvent:Fire(tester, 'Reload')
assert(tester.Character:GetAttribute('ReloadEmpty'))
advance(1.5)
assert(ammo(tester) == 0 and tester.Character:GetAttribute('Reloading'))
advance(0.81)
assert(ammo(tester) == 30 and not tester.Character:GetAttribute('ReloadEmpty'))
print('Weapon action timing passed: empty reload start/cancel/finish and the original swap fire lock')

for _ = 1, 4 do
	for _ = 1, 30 do
		advance(0.30)
		fire(tester)
	end
	assert(ammo(tester) == 0)
	remote.OnServerEvent:Fire(tester, 'Reload')
	advance(2.31)
	assert(ammo(tester) == 30 and tester.Character:GetAttribute('Reserve') == reserveAtStart)
end
assert(type(reserveAtStart) == 'number' and reserveAtStart < math.huge)
assert(rangeStats[tester].shots == 151 and rangeStats[tester].hits == 0 and used == usedBefore)

fire(tester)
local exactCharacter = tester.Character
assert(exactCharacter:GetAttribute('perk.fleetfoot') == true)
testLoadouts[tester].perkIds = { 'perk.rapid-load' }
testLoadouts[tester].id = 'class.custom.1'
assert(combat.RefreshRangeLoadout(tester) and tester.Character == exactCharacter)
assert(exactCharacter:GetAttribute('perk.fleetfoot') == nil and exactCharacter:GetAttribute('perk.rapid-load') == true)
assert(exactCharacter:GetAttribute('DeployedClassId') == 'class.custom.1')
assert(combat.GetEquippedSlot(tester) == 1 and ammo(tester) == 29)
remote.OnServerEvent:Fire(tester, 'Reload')
local rapidReloadEnds = exactCharacter:GetAttribute('ReloadFinishAt')
assert(math.abs((rapidReloadEnds - seconds) - 2.3 / 1.15) < 0.0001)
advance(2.01)

testLoadouts[tester].primaryId = 'weapon.shotgun.01'
assert(combat.RefreshRangeLoadout(tester) and exactCharacter:GetAttribute('WeaponId') == 'weapon.shotgun.01')
local before = rangeStats[tester].shots
workspaceMock.pelletHits = {
	rangeTargetA.contents.Head, rangeTargetA.contents.Head, rangeTargetB.contents.Head, false, false, false,
}
fire(tester)
assert(rangeStats[tester].shots == before + 1 and rangeStats[tester].hits == 1)
assert(targetDamageCalls[rangeTargetA] == 1 and targetDamageCalls[rangeTargetB] == 1)
workspaceMock.pelletHits = nil
workspaceMock.hit = immuneTarget.contents.Head
advance(2)
fire(tester)
assert(rangeStats[tester].shots == before + 2 and rangeStats[tester].hits == 1, 'Rejected target damage was counted as a hit')
fire(tester)
assert(rangeStats[tester].shots == before + 2, 'Rejected cadence attempt counted as a shot')

testLoadouts[tester].primaryId = 'weapon.ar.04'
assert(combat.RefreshRangeLoadout(tester))
workspaceMock.hit = nil
advance(2)
local burstStart = rangeStats[tester].shots
local burstInterval = exactCharacter:GetAttribute('FireInterval')
assert(exactCharacter:GetAttribute('FireTriggerInterval') == burstInterval * 3)
fire(tester)
assert(rangeStats[tester].shots == burstStart + 1)
advance(burstInterval + 0.001)
assert(rangeStats[tester].shots == burstStart + 2)
advance(burstInterval + 0.001)
assert(rangeStats[tester].shots == burstStart + 3 and ammo(tester) == exactCharacter:GetAttribute('Magazine') - 3)
assert(rangeStats[tester].hits == 1 and used == usedBefore)
advance(2)
fire(tester)
local beforeSprint = ammo(tester)
exactCharacter:SetAttribute('MovementState', 'Sprint')
advance(burstInterval + 0.001)
exactCharacter:SetAttribute('MovementState', 'Stand')
advance(burstInterval + 0.001)
assert(ammo(tester) == beforeSprint, 'A burst continued after sprint interrupted it')
print('Firing Range passed: unlimited reserve, unchanged cadence, per-bullet accuracy, isolated progression, and instant perk/loadout refresh')

local deployment = player('DeploymentTester', 'Harrow')
testLoadouts[deployment] = arsenal.getPreset('class.assault')
players.PlayerAdded:Fire(deployment)
local previousKit = deployment.Character
assert(previousKit:GetAttribute('DeployedClassId') == 'class.assault')
deployment:SetAttribute('ClassId', 'class.recon')
local recon = arsenal.getPreset('class.recon')
testLoadouts[deployment] = recon
assert(not combat.RefreshRangeLoadout(deployment))
assert(previousKit:GetAttribute('DeployedClassId') == 'class.assault' and previousKit:GetAttribute('WeaponId') == 'weapon.ar.01')
deployment.Character = model('DeploymentRespawn')
deployment.CharacterAdded:Fire(deployment.Character)
assert(deployment.Character:GetAttribute('DeployedClassId') == recon.id)
assert(deployment.Character:GetAttribute('WeaponId') == recon.primaryId)
print('Class deployment passed: queued choice stays separate from the equipped kit until a new character spawns')

services.CollectionService = { HasTag = function() return false end }
local movementLoad = luau.load(fs.readFile(base .. 'server/MovementService.lua'))
setfenv(movementLoad, env)
local movement = movementLoad()
local moveRemote = { OnServerEvent = events() }
for _, p in players.roster do
	local humanoid = p.Character.contents.Humanoid
	humanoid.FloorMaterial = roblox.Enum.Material.Grass
	local root = p.Character.contents.HumanoidRootPart
	root.AssemblyMass = 10
	root.AssemblyLinearVelocity = -Vector3.zAxis * 24
end
movement.Start({
	MovementRemote = moveRemote,
	IsActive = function(p) return p.activity == 'match' end,
	IsRangePlayer = function(p) return p.activity == 'range' end,
	IsPvEPlayer = function(p) return p.activity == 'pve' end,
})
local function move(action, value)
	moveRemote.OnServerEvent:Fire(attacker, action, value)
end
local function state()
	return attacker.Character:GetAttribute('MovementState')
end
local humanoid = attacker.Character.contents.Humanoid
assert(state() == 'Stand' and humanoid.WalkSpeed == 16)
move('Sprint', true)
assert(state() == 'Sprint' and humanoid.WalkSpeed == 24)
move('Slide')
assert(state() == 'Slide')
local slideVelocity = lastMovementDrive.VectorVelocity
attacker.Character:SetAttribute('StunnedUntil', seconds + 0.20)
advance(0.07)
assert(state() == 'Slide' and math.abs(lastMovementDrive.VectorVelocity.Z - slideVelocity.Z * 0.8) < 0.001)
assert(lastMovementDrive.VectorVelocity.Y == slideVelocity.Y)
advance(0.14)
assert(lastMovementDrive.VectorVelocity == slideVelocity)
advance(0.34)
assert(state() == 'Crouch' and humanoid.WalkSpeed == 10)
move('TacticalSprint', true)
assert(state() == 'TacticalSprint' and humanoid.WalkSpeed == 28)
move('Aim', true)
assert(state() == 'Stand' and humanoid.WalkSpeed == 11)
advance(0.2)
move('Sprint', true)
humanoid.FloorMaterial = roblox.Enum.Material.Air
local wall = { GetAttribute = function(_, field) return field == 'HostileOrdersWallRun' end }
workspaceMock.hit = nil
workspaceMock.Raycast = function() return { Instance = wall, Normal = -Vector3.xAxis, Position = Vector3.xAxis * 2 } end
move('WallRun', 1)
assert(state() == 'WallRun' and attacker.Character:GetAttribute('WallRunSide') == 1)
assert(attacker.Character:GetAttribute('MovementStartAt') == seconds)
assert(attacker.Character:GetAttribute('MovementFinishAt') > seconds)
local wallVelocity = lastMovementDrive.VectorVelocity
attacker.Character:SetAttribute('StunnedUntil', seconds + 0.17)
advance(0.06)
assert(state() == 'WallRun' and math.abs(lastMovementDrive.VectorVelocity.Z - wallVelocity.Z * 0.8) < 0.001)
assert(lastMovementDrive.VectorVelocity.Y == wallVelocity.Y)
advance(0.13)
assert(lastMovementDrive.VectorVelocity == wallVelocity)
advance(0.51)
assert(state() == 'Sprint' and attacker.Character:GetAttribute('WallRunSide') == 0)
assert(attacker.Character:GetAttribute('MovementFinishAt') == 0)
move('WallRun', 1)
assert(state() == 'Sprint', 'Repeated wall run without landing')
humanoid.FloorMaterial = roblox.Enum.Material.Grass
advance(0.15)
humanoid.FloorMaterial = roblox.Enum.Material.Air
move('WallRun', 1)
assert(state() == 'WallRun', 'Landing did not restore wall-run eligibility')
humanoid.FloorMaterial = roblox.Enum.Material.Grass
advance(0.75)
move('Aim', true)
assert(attacker.Character:GetAttribute('Aiming') and humanoid.WalkSpeed == 11)
move('Aim', false)
assert(not attacker.Character:GetAttribute('Aiming') and humanoid.WalkSpeed == 16, 'Quick ADS release left aim held')
move('Sprint', true)
assert(state() == 'Sprint')
move('Sprint', false)
assert(state() == 'Stand' and humanoid.WalkSpeed == 16, 'Quick sprint release left sprint held')
move('TacticalSprint', true)
assert(state() == 'TacticalSprint')
move('Sprint', false)
assert(state() == 'Stand', 'Regular sprint release could not clear tactical sprint')
zombie:SetAttribute('ZombiesState', 'Downed')
zombie.activity = 'pveDowned'
advance(0.1)
assert(zombie.Character:GetAttribute('MovementState') == 'Downed' and health.WalkSpeed == 5)
print('Movement mock passed: sprint, tactical sprint, crouch, slide, aim speed, wall-run duration and landing reset')
