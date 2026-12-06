local fixture = require("./geometry_fixture")
local roblox = require("@lune/roblox")
local Arsenal = require("../../src/shared/Arsenal")
local Catalog = require("../../src/shared/ZombiesCatalog")
local Rules = require("../../src/shared/ZombiesRules")
local Session = require("../../src/shared/ZombiesSession")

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
		self.PersistentPlayer = player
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
local rewards = {}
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
	ReplicatedStorage = { WaitForChild = function()
		return { WaitForChild = function(_, name) return name end }
	end },
}
local dependencies = {
	Arsenal = Arsenal, ZombiesCatalog = Catalog, ZombiesRules = Rules, ZombiesSession = Session,
	CombatService = {
		GetEquippedSlot = function() return 1 end,
		RefreshLoadout = function() return true end,
		Restock = function() return true end,
	},
	ProfileService = {
		awardZombies = function(player, id, record)
			assert(record.rewardId == id and record.playerId == player.UserId and not rewards[id])
			rewards[id] = record
			return true
		end,
	},
}
local rawLoader
rawLoader = fixture.serverModuleLoader(workspace, {
	game = { GetService = function(_, name) return services[name] end },
	Instance = { new = instance },
	script = { Parent = { WaitForChild = function(_, name) return name end } },
	require = function(name) return dependencies[name] or rawLoader(name) end,
	RaycastParams = { new = function() return {} end },
	Random = { new = function() return { NextNumber = function() return 0.9 end } end },
	task = { spawn = function(callback) callback() end, delay = function() end },
})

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
assert(service.useEquipment(owner, "Tactical", roblox.Vector3.new(0, 0, -1)))
assert(not service.useEquipment(owner, "Tactical", roblox.Vector3.new(0, 0, -1)))
assert(not avatar:GetAttribute("TacticalReady"))

local arena = assert(workspace:FindFirstChild("HostileOrdersZombies_1"))
assert(arena.PersistentPlayer == owner)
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
assert(rewards["offline-1:round:1"].zombiesXP == 100)
assert(rewards["offline-1:round:1"].weaponKills[Catalog.StarterFirearm] == 9)
assert(service.onPlayerDeath(owner) and service.isActive(owner) and not service.isPlaying(owner))
assert(owner:GetAttribute("ZombiesResult") == "Defeat")
service.stop(owner)
assert(arena.Destroyed and not service.isActive(owner))
assert(service.start(owner, "silent_ridge"))
service.stop(owner)
service.stop(opponent)
print("Solo Zombies world startup, isolation, combat, wave payout, equipment charge and cleanup passed offline.")
