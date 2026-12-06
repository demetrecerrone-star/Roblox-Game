-- Run from hostile-orders/ with lune run tests/roblox_offline/range_runtime.luau.
local fixture = require("./geometry_fixture")
local roblox = require("@lune/roblox")
local Config = require("../../src/shared/Config")
local Vector3, CFrame = roblox.Vector3, roblox.CFrame

local workspace = fixture.newInstance("Workspace")
workspace.Now = 100
local timers = {}
local listeners = {}
local heartbeat = {}
function heartbeat:Connect(handler)
	local connection = { Connected = true, Handler = handler }
	function connection:Disconnect()
		self.Connected = false
	end
	table.insert(listeners, connection)
	return connection
end

local function listenerCount()
	local count = 0
	for _, connection in listeners do
		if connection.Connected then count += 1 end
	end
	return count
end

local function advance(seconds)
	workspace.Now += seconds
	for index = #timers, 1, -1 do
		if timers[index].Time <= workspace.Now then
			local timer = table.remove(timers, index)
			timer.Callback()
		end
	end
	for _, connection in listeners do
		if connection.Connected then connection.Handler(seconds) end
	end
end

local container = { WaitForChild = function(_, name)
	assert(name == "Config")
	return name
end }
local storage = { WaitForChild = function(_, name)
	assert(name == "HostileOrders")
	return container
end }
local services = { Workspace = workspace, RunService = { Heartbeat = heartbeat }, ReplicatedStorage = storage }

local function newInstance(class)
	local model = fixture.newInstance(class)
	if class == "Model" then
		function model:PivotTo(frame)
			local previous = self.PrimaryPart.CFrame
			local transform = frame * previous:Inverse()
			for _, child in self.Children do
				if child.ClassName == "Part" then child.CFrame = transform * child.CFrame end
			end
		end
	end
	return model
end

local loadModule = fixture.serverModuleLoader(workspace, {
	Instance = { new = newInstance },
	game = { GetService = function(_, name) return assert(services[name]) end },
	require = function(name)
		assert(name == "Config")
		return Config
	end,
	task = { delay = function(seconds, callback)
		table.insert(timers, { Time = workspace.Now + seconds, Callback = callback })
	end },
})
local Range = loadModule("RangeService")

local function named(parent, name)
	for _, child in parent.Children do
		if not child.Destroyed and child.Name == name then return child end
	end
end

local function targetCount(booth)
	local count = 0
	for _, child in booth.Children do
		if not child.Destroyed and child.ClassName == "Model" then count += 1 end
	end
	return count
end

local function expectResult(hit, eliminated, expectedHit, expectedEliminated)
	assert(hit == expectedHit and eliminated == expectedEliminated)
end

local player = newInstance("Player")
local other = newInstance("Player")
local spectator = newInstance("Player")
assert(not Range.configure(spectator, "ResetStats"))
assert(not Range.setLoadout(spectator, {}))
assert(not Range.recordShot(spectator, true))
assert(Range.getSpawn(spectator) == nil)
Range.assign(player)
Range.assign(other)
Range.assign(player)
assert(Range.isAssigned(player) and Range.isAssigned(other) and #workspace.Children == 2)
local booth, otherBooth = workspace.Children[1], workspace.Children[2]
local playerSpawn = Range.getSpawn(player).Position
local otherSpawn = Range.getSpawn(other).Position
assert(otherSpawn.X - playerSpawn.X == 150)
assert(player.Attributes.RangeDistance == "Mid" and player.Attributes.RangeMovement == "Stationary")
assert(player.Attributes.RangeTargetHealth == Config.StandardHealth and targetCount(booth) == 3)
local draft = { primaryId = "weapon.ar.01" }
assert(Range.setLoadout(player, draft) and Range.getLoadout(player) == draft and Range.getLoadout(other) == nil)
assert(Range.setLoadout(player, nil) and Range.getLoadout(player) == nil)
assert(Range.setLoadout(player, draft))

local practiceTarget = assert(named(booth, "Practice Target 2"))
local otherTarget = assert(named(otherBooth, "Practice Target 2"))
local collision = { FilterDescendantsInstances = { booth, otherBooth } }
local boothCollision = { FilterDescendantsInstances = { booth } }
local roomOrigin = playerSpawn - Vector3.new(0, 4, 27)
local entrance = roomOrigin + Vector3.new(0, 3.15, 37)
assert(not workspace:Raycast(entrance, Vector3.new(0, 0, 64), boothCollision),
	"Players must have a clear central route between the firing line and the course")
assert(not workspace:Raycast(entrance + Vector3.new(0, 2.5, 0), Vector3.new(0, 0, 8), boothCollision),
	"The opening must have clearance for a standing avatar")
for _, depth in { 39.9, 40.1, 50, 70, 101 } do
	local floor = assert(workspace:Raycast(roomOrigin + Vector3.new(0, 4, depth), Vector3.new(0, -5, 0), boothCollision))
	assert(floor.Position.Y == roomOrigin.Y and floor.Normal.Y == 1, "The route must have a continuous, level floor")
end

local function checkTraversal(name, expectedMantle)
	local obstacle = assert(named(booth, name))
	local center = obstacle.CFrame.Position
	local approach = Vector3.new(center.X, roomOrigin.Y + 3.15, center.Z - obstacle.Size.Z * 0.5 - 4)
	local hit = assert(workspace:Raycast(approach - Vector3.new(0, 1.25, 0), Vector3.new(0, 0, 5), boothCollision))
	assert(hit.Instance == obstacle and obstacle.Attributes.Vaultable == true)
	local beyond = hit.Position + Vector3.new(0, 0, 1.2)
	local top = assert(workspace:Raycast(beyond + Vector3.new(0, 8, 0), Vector3.new(0, -9, 0), boothCollision))
	local rise = top.Position.Y - roomOrigin.Y
	assert(top.Instance == obstacle and rise >= 0.8 and rise <= 6.5 and (rise >= 3.5) == expectedMantle)
	local raised = Vector3.new(beyond.X, top.Position.Y + 3.15, beyond.Z)
	assert(not workspace:Raycast(approach, Vector3.new(0, rise + 1.6, 0), boothCollision))
	local launch = Vector3.new(approach.X, raised.Y, approach.Z)
	assert(not workspace:Raycast(launch, raised - launch, boothCollision))
	assert(not workspace:Raycast(raised, Vector3.new(0, 1.6, 0), boothCollision))
	assert(#workspace:GetPartBoundsInBox(CFrame.new(raised), Vector3.new(2.1, 2.8, 1.7), boothCollision) == 0)
end

checkTraversal("Vault Barrier", false)
checkTraversal("Mantle Platform", true)
local runWall = assert(named(booth, "Wall Run Panel"))
for _, depth in { 59, 73, 87 } do
	local side = assert(workspace:Raycast(roomOrigin + Vector3.new(3.2, 6, depth), Vector3.new(3.5, 0, 0), boothCollision))
	assert(side.Instance == runWall and side.Normal.X == -1 and math.abs(side.Normal.Y) < 0.25)
end
assert(runWall.Attributes.WallRunnable and runWall.Attributes.HostileOrdersWallRun)
local slideStart = roomOrigin + Vector3.new(13.5, 2, 53)
assert(not workspace:Raycast(slideStart, Vector3.new(0, 0, 42), boothCollision), "The slide lane must remain clear")
assert(named(booth, "MOVEMENT COURSE").Children[1].Children[1].Text == "MOVEMENT COURSE")
local practiceAim = practiceTarget.PrimaryPart.CFrame.Position - playerSpawn
local validHit = assert(workspace:Raycast(playerSpawn, practiceAim, collision))
assert(validHit.Instance.Name == "Torso" and validHit.Instance.Parent == practiceTarget)
local crossAim = otherTarget.PrimaryPart.CFrame.Position - playerSpawn
local blockedRay = assert(workspace:Raycast(playerSpawn, crossAim, collision))
assert(blockedRay.Instance.Name == "RightWall" and blockedRay.Instance.Parent == booth)
assert(not Range.canDamage(other, practiceTarget) and not Range.canDamage(player, otherTarget))
local hit, eliminated = Range.damageTarget(other, practiceTarget, 40)
expectResult(hit, eliminated, false, false)
for _, invalid in { math.huge, -math.huge, 0 / 0, 0, -1, "45" } do
	hit, eliminated = Range.damageTarget(player, practiceTarget, invalid)
	expectResult(hit, eliminated, false, false)
end
assert(player.Attributes.RangeLastDamage == 0 and player.Attributes.RangeKnockdowns == 0 and other.Attributes.RangeLastDamage == 0)
assert(not Range.configure(player, "Distance", "OutOfBounds"))
assert(not Range.configure(player, "Movement", {}))
assert(not Range.configure(player, "Health", 500))
assert(not Range.configure(player, "Unknown", "Mid"))
assert(not Range.recordShot(player, "hit"))
assert(named(booth, "Practice Target 2") == practiceTarget)

Range.recordShot(player, false)
hit, eliminated = Range.damageTarget(player, practiceTarget, 40)
expectResult(hit, eliminated, true, false)
Range.recordShot(player, true)
assert(player.Attributes.RangeLastDamage == 40 and player.Attributes.RangeKnockdowns == 0)
advance(0.75)
hit, eliminated = Range.damageTarget(player, practiceTarget, 90)
expectResult(hit, eliminated, true, true)
Range.recordShot(player, true)
assert(player.Attributes.RangeLastDamage == Config.StandardHealth - 40)
assert(player.Attributes.RangeLastTimeToKill == 0.75 and player.Attributes.RangeKnockdowns == 1)
assert(player.Attributes.RangeShots == 3 and player.Attributes.RangeHits == 2)
assert(not Range.canDamage(player, practiceTarget) and targetCount(booth) == 2)
advance(0.99)
assert(targetCount(booth) == 2)
advance(0.02)
assert(targetCount(booth) == 3 and named(booth, "Practice Target 2") ~= practiceTarget)

local function targetPosition(ownerBooth)
	return assert(named(ownerBooth, "Practice Target 2")).PrimaryPart.CFrame.Position
end

local mid = targetPosition(booth)
assert(Range.configure(player, "Distance", "Close"))
local close = targetPosition(booth)
assert(Range.configure(player, "Distance", "Far"))
local far = targetPosition(booth)
assert(close.Z > mid.Z and mid.Z > far.Z and far.Z > playerSpawn.Z - 66)
assert(player.Attributes.RangeShots == 3 and player.Attributes.RangeHits == 2 and Range.getLoadout(player) == draft)
assert(Range.configure(player, "Health", "Hardcore"))
assert(player.Attributes.RangeTargetHealth == Config.HardcoreHealth and other.Attributes.RangeTargetHealth == Config.StandardHealth)
local hardcore = assert(named(booth, "Practice Target 2"))
hit, eliminated = Range.damageTarget(player, hardcore, Config.HardcoreHealth + 10)
expectResult(hit, eliminated, true, true)
assert(player.Attributes.RangeLastDamage == Config.HardcoreHealth and player.Attributes.RangeLastTimeToKill == 0)
assert(Range.configure(player, "ResetStats"))
assert(player.Attributes.RangeShots == 0 and player.Attributes.RangeHits == 0 and player.Attributes.RangeKnockdowns == 0)
assert(player.Attributes.RangeLastDamage == 0 and player.Attributes.RangeLastTimeToKill == 0)
advance(1.01)
assert(targetCount(booth) == 3, "An older pending respawn rebuilt a stale target")

assert(Range.configure(player, "Movement", "Moving"))
assert(listenerCount() == 1)
local before = targetPosition(booth)
local stationary = targetPosition(otherBooth)
advance(0.85)
local after = targetPosition(booth)
assert(math.abs(after.X - before.X) > 0.5 and math.abs(after.X - playerSpawn.X) < 4)
assert(after.Z == before.Z and targetPosition(otherBooth) == stationary)
assert(Range.configure(player, "Movement", "Stationary") and listenerCount() == 0)
local resetPosition = targetPosition(booth)
advance(0.5)
assert(targetPosition(booth) == resetPosition and resetPosition.X == playerSpawn.X)
assert(Range.configure(player, "Movement", "Moving") and Range.configure(other, "Movement", "Moving"))
assert(listenerCount() == 1)
local retired = assert(named(booth, "Practice Target 2"))
hit, eliminated = Range.damageTarget(player, retired, Config.HardcoreHealth)
expectResult(hit, eliminated, true, true)
Range.remove(player)
assert(booth.Destroyed and not Range.isAssigned(player) and Range.getLoadout(player) == nil)
assert(player.Attributes.RangeDistance == nil and player.Attributes.RangeLastDamage == nil)
assert(listenerCount() == 1)
Range.remove(other)
assert(otherBooth.Destroyed and listenerCount() == 0)
Range.assign(player)
local replacement = workspace.Children[3]
advance(1.01)
assert(Range.getSpawn(player).Position == playerSpawn and Range.getLoadout(player) == nil and targetCount(replacement) == 3)
assert(player.Attributes.RangeMovement == "Stationary" and player.Attributes.RangeTargetHealth == Config.StandardHealth)
Range.remove(player)
assert(listenerCount() == 0)
print("Firing range cases passed: collision isolation, presets, motion, session statistics, and vault, mantle, wall-run and slide course geometry.")
