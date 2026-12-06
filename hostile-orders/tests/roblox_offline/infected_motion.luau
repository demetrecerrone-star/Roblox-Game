-- From hostile-orders/, run: lune run tests/roblox_offline/infected_motion.luau
local fixture = require('./geometry_fixture')
local Catalog = require('../../src/shared/ZombiesCatalog')
local roblox = require('@lune/roblox')
local fs = require('@lune/fs')
local luau = require('@lune/luau')
local Vector3, CFrame = roblox.Vector3, roblox.CFrame

local function signal()
	local handlers = {}
	return {
		Connect = function(_, callback) table.insert(handlers, callback) end,
		Fire = function(_, ...) for _, callback in handlers do callback(...) end end,
	}
end
local function instance(class)
	local item = fixture.newInstance(class)
	function item:IsA(name) return self.ClassName == name or (name == 'BasePart' and self.ClassName == 'Part') end
	function item:GetAttribute(name) return self.Attributes[name] end
	function item:GetChildren() return self.Children end
	function item:GetDescendants()
		local descendants = {}
		for _, child in self.Children do
			table.insert(descendants, child)
			for _, subitem in child:GetDescendants() do table.insert(descendants, subitem) end
		end
		return descendants
	end
	function item:GetPivot() return self.PrimaryPart.CFrame end
	function item:PivotTo(frame)
		self.PrimaryPart.CFrame = frame
		for _, child in self.Children do
			local rest = child:GetAttribute('InfectedRest')
			if rest then child.CFrame = frame * rest end
		end
	end
	function item:FindFirstChild(name)
		for _, child in self.Children do if child.Name == name then return child end end
		return nil
	end
	return item
end
local world = instance('Workspace')
world.Now = 100
world.DescendantAdded, world.DescendantRemoving = signal(), signal()
function world:Raycast() return if self.blocked then {} else nil end
local mobs = instance('Folder')
mobs.Parent = world
local scriptLoader = fixture.serverModuleLoader(world, {
	Instance = { new = instance },
	task = { spawn = function(callback) callback() end },
})
local Infected = scriptLoader('ZombiesInfected')
local actors = {}
for index, entry in Catalog.Enemies do
	local actor = Infected.spawn(mobs, Vector3.new(index * 9, 0, 0), entry, { health = 100, damage = entry.damage, speed = entry.speed })
	actors[entry.id] = actor
	local model = actor.model
	assert(model:GetAttribute('InfectedPose') == 'Idle')
	assert(model.PrimaryPart.Name == 'PoseAnchor' and model.PrimaryPart.Transparency == 1 and not model.PrimaryPart.CanQuery)
	assert(model:FindFirstChild('Head').CanQuery and model:FindFirstChild('Torso').CanQuery)
	local coreParts = 0
	for _, part in model:GetChildren() do
		if part:IsA('BasePart') then
			assert(not part.CanCollide and not part.CanTouch and part.Anchored)
			assert(typeof(part:GetAttribute('InfectedRest')) == 'CFrame')
			coreParts += 1
		end
	end
	assert(coreParts <= 8)
end
local drifter = actors.drifter
local start = drifter.model:GetPivot().Position
assert(not Infected.tick(drifter, start - Vector3.zAxis * 18, {}, 100.10, 0.10))
assert((drifter.model:GetPivot().Position - start).Magnitude > 0 and drifter.model:GetAttribute('InfectedPose') == 'Chase')
local follow = drifter.model:GetPivot().Position - Vector3.zAxis * 5.4
assert(not Infected.tick(drifter, follow, {}, 100.2, 0.10))
assert(drifter.model:GetAttribute('InfectedPose') == 'Approach')
local inReach = drifter.model:GetPivot().Position - Vector3.zAxis * 2
assert(Infected.tick(drifter, inReach, {}, 100.35, 0.10) == drifter.stats.damage)
assert(drifter.model:GetAttribute('InfectedPose') == 'Strike')
local strikeEnd = drifter.model:GetAttribute('InfectedPoseEndAt')
assert(strikeEnd > 100.35 and not Infected.tick(drifter, inReach, {}, 100.40, 0.05))
assert(drifter.model:GetAttribute('InfectedPose') == 'Strike')
assert(not Infected.tick(drifter, inReach, {}, drifter.nextAttack - 0.28, 0.1))
assert(drifter.model:GetAttribute('InfectedPose') == 'Windup')
assert(Infected.tick(drifter, inReach, {}, drifter.nextAttack, 0.10) == drifter.stats.damage)
local brute = actors.containment_brute
local bossTarget = brute.model:GetPivot().Position - Vector3.zAxis * 5
assert(not Infected.tick(brute, bossTarget, {}, 100.0, 0.1))
assert(brute.highlight.Enabled and brute.model:GetAttribute('InfectedPoseEndAt') == 100.8)
assert(not Infected.tick(brute, bossTarget, {}, 100.79, 0.1))
assert(Infected.tick(brute, bossTarget, {}, 100.80, 0.1) == brute.stats.damage)
assert(not brute.highlight.Enabled and brute.model:GetAttribute('InfectedPose') == 'Strike')
local blockedTime = brute.nextAttack
world.blocked = true
assert(not Infected.tick(brute, bossTarget, {}, blockedTime + 0.05, 0.1))
assert(not brute.highlight.Enabled, 'Blocked line started a boss attack')
world.blocked = false
brute.pausedUntil = blockedTime + 1
assert(not Infected.tick(brute, bossTarget, {}, blockedTime + 0.1, 0.1))
assert(brute.model:GetAttribute('InfectedPose') == 'Stagger')

local original = getfenv()
local heartbeat = signal()
world.CurrentCamera = { CFrame = CFrame.identity }
local batched = 0
local moved = 0
function world:BulkMoveTo(parts, frames, mode)
	assert(mode == roblox.Enum.BulkMoveMode.FireCFrameChanged and #parts == #frames)
	batched += 1
	moved = #parts
	for index, part in parts do
		assert(part.Name ~= 'PoseAnchor' and part.Anchored)
		part.CFrame = frames[index]
	end
end
local motionScript = luau.load(fs.readFile('src/client/ZombiesMotion.client.lua'))
setfenv(motionScript, setmetatable({
	game = { GetService = function(_, name) return if name == 'Workspace' then world else { Heartbeat = heartbeat } end },
}, { __index = function(_, key) return roblox[key] or original[key] end }))
motionScript()

for _, actor in pairs(actors) do
	local model = actor.model
	model:SetAttribute('InfectedPose', 'Chase')
	model:SetAttribute('InfectedPoseStartAt', 100)
	model:SetAttribute('InfectedPoseSpeed', actor.stats.speed)
end
world.Now = 100.52
heartbeat:Fire(0.024)
assert(batched == 0, 'Motion exceeded the budgeted cadence')
heartbeat:Fire(0.026)
assert(batched == 1 and moved == 50)
local drifterPivot = drifter.model.PrimaryPart.CFrame
local leg = drifter.model:FindFirstChild('Right Leg')
local crawler = actors.crawler.model
local crawlerArm = crawler:FindFirstChild('Left Arm')
assert(leg.CFrame ~= drifterPivot * leg:GetAttribute('InfectedRest'))
assert(crawlerArm.CFrame ~= crawler.PrimaryPart.CFrame * crawlerArm:GetAttribute('InfectedRest'))
assert((crawler:FindFirstChild('Head').CFrame.Position - (crawler.PrimaryPart.CFrame * crawler:FindFirstChild('Head'):GetAttribute('InfectedRest')).Position).Magnitude < 0.075)
local firstLeg = leg.CFrame
world.Now += 0.13
heartbeat:Fire(0.07)
assert(leg.CFrame ~= firstLeg and drifter.model.PrimaryPart.CFrame == drifterPivot)
local torso = drifter.model:FindFirstChild('Torso')
local beforeHit = torso.CFrame
world.Now += 0.06
drifter.model:SetAttribute('Health', 95)
heartbeat:Fire(0.07)
assert(torso.CFrame ~= beforeHit and (torso.CFrame.Position - drifterPivot.Position).Magnitude < 0.11)
world.CurrentCamera.CFrame = CFrame.new(300, 0, 0)
heartbeat:Fire(0.05)
assert(leg.CFrame == drifterPivot * leg:GetAttribute('InfectedRest'))
local culledAt = batched
heartbeat:Fire(0.05)
assert(batched == culledAt, 'Culled rigs kept updating')
print('Infected motion passed: eight silhouettes, preserved hit regions and attack timing, crawler and boss poses, distance and cadence budgets')
