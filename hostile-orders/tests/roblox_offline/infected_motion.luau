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
	function item:IsA(name)
		return self.ClassName == name or (name == 'BasePart'
			and (class == 'Part' or class == 'WedgePart' or class == 'CornerWedgePart' or class == 'MeshPart'))
	end
	function item:Clone()
		local copy = instance(class)
		for _, key in {'Name', 'CFrame', 'Size', 'Color', 'CanQuery', 'CanTouch', 'CanCollide', 'Anchored', 'CastShadow'} do
			copy[key] = self[key]
		end
		copy.Attributes = table.clone(self.Attributes)
		return copy
	end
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
	function item:Destroy()
		for index = #self.Children, 1, -1 do self.Children[index]:Destroy() end
		if self.Parent then
			local index = table.find(self.Parent.Children, self)
			if index then table.remove(self.Parent.Children, index) end
			self.Parent = nil
		end
		self.Destroyed = true
	end
	return item
end
local world = instance('Workspace')
world.Now = 100
world.DescendantAdded, world.DescendantRemoving = signal(), signal()
local raycastParts = world.Raycast
function world:Raycast(origin, direction, params)
	if self.blocked then return {} end
	return if params.FilterDescendantsInstances then raycastParts(self, origin, direction, params) else nil
end
local mobs = instance('Folder')
mobs.Parent = world
local templatesEnabled = false
local function instantiateTemplate(source)
	local copy = instance(source.ClassName)
	copy.Name = source.Name
	copy.Attributes = source:GetAttributes()
	if source:IsA('BasePart') then
		for _, key in {'CFrame', 'Size', 'Color', 'CanQuery', 'CanTouch', 'CanCollide', 'Anchored', 'CastShadow'} do
			copy[key] = source[key]
		end
	end
	for _, child in source:GetChildren() do
		instantiateTemplate(child).Parent = copy
	end
	return copy
end
local modelAssets = {
	clone = function(name)
		if templatesEnabled then
			local path = 'assets/roblox-model-templates/' .. name .. '.rbxmx'
			return instantiateTemplate(roblox.deserializeModel(fs.readFile(path))[1])
		end
		return nil
	end,
}
local scriptLoader = fixture.serverModuleLoader(world, {
	Instance = { new = instance },
	script = { Parent = { RobloxModelAssets = modelAssets } },
	require = function(dependency) return dependency end,
	task = { spawn = function(callback) callback() end },
})
local Infected = scriptLoader('ZombiesInfected')
local actors = {}
for index, entry in Catalog.Enemies do
	local actor = Infected.spawn(mobs, Vector3.new(index * 9, 0, 0), entry, { health = 100, damage = entry.damage, speed = entry.speed })
	actors[entry.id] = actor
	local model = actor.model
	assert(model:GetAttribute('InfectedPose') == 'Idle')
	assert(model.ModelStreamingMode == roblox.Enum.ModelStreamingMode.Atomic)
	assert(model.PrimaryPart.Name == 'PoseAnchor' and model.PrimaryPart.Transparency == 1 and not model.PrimaryPart.CanQuery)
	local head, torso = assert(model:FindFirstChild('Head')), assert(model:FindFirstChild('Torso'))
	assert(head.CanQuery and torso.CanQuery)
	local scale = if entry.id == 'containment_brute' then 1.56 elseif entry.id == 'crawler' then 0.65 else 1
	assert(head.Shape == roblox.Enum.PartType.Ball and head.Size == Vector3.new(1.25, 1.4, 1.25) * scale)
	assert(torso.Size == Vector3.new(2.05, 2.15, 1.1) * scale)
	local ray = { FilterDescendantsInstances = { model } }
	local function aimAt(part)
		local approach = part.CFrame.LookVector * 5
		return raycastParts(world, part.CFrame.Position + approach, -approach * 2, ray)
	end
	assert(aimAt(head).Instance == head, entry.name .. ' face must resolve to the Head hit region')
	local chestHit = aimAt(torso).Instance
	assert(chestHit == torso or chestHit == model:FindFirstChild('Shell'), entry.name .. ' chest must resolve to its body hit region')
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
local meleePivot = drifter.model:GetPivot().Position
local flanker = meleePivot + Vector3.zAxis * 3
assert(Infected.tick(drifter, flanker, {}, drifter.nextAttack, 0.10) == drifter.stats.damage)
assert(drifter.model:GetPivot().Position == meleePivot and drifter.model:GetPivot().LookVector:Dot(Vector3.zAxis) > 0.999,
	'Infected must face a target that moves behind their swing without lunging')
local elevationCheckAt = drifter.nextAttack + 0.05
assert(not Infected.tick(drifter, meleePivot + Vector3.yAxis * 8, {}, elevationCheckAt, 0.10),
	'Melee must miss a target directly above the infected but beyond its reach')
local geometry = instance('Folder')
local barrier = instance('Part')
barrier.Size = Vector3.new(2.8, 0.5, 0.55)
barrier.CFrame = CFrame.new(meleePivot + Vector3.new(0, 1.1, -1.4))
barrier.Parent = geometry
local geometryRay = { FilterDescendantsInstances = { geometry } }
local raisedTarget = meleePivot + Vector3.new(0, 2.2, -2.8)
assert(raycastParts(world, meleePivot, raisedTarget - meleePivot, geometryRay).Instance == barrier)
assert(not raycastParts(world, meleePivot, Vector3.new(0, 0, -2.8), geometryRay))
assert(not Infected.tick(drifter, raisedTarget, geometryRay, elevationCheckAt + 0.1, 0.10),
	'Melee must follow the actual line to the player even if the floor-level path is clear')
local kneeHeightTarget = drifter.model:GetPivot().Position + Vector3.new(0, 0.4, -2)
assert(Infected.tick(drifter, kneeHeightTarget, {}, elevationCheckAt + 0.2, 0.10) == drifter.stats.damage,
	'Melee must still hit a nearby, unobstructed target at ordinary playing height')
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
local windupAt = blockedTime + 0.1
assert(not Infected.tick(brute, bossTarget, {}, windupAt, 0.1) and brute.highlight.Enabled)
local staggerAt = windupAt + 0.2
brute.pausedUntil = staggerAt + 2.4
assert(not Infected.tick(brute, bossTarget, {}, staggerAt, 0.1))
assert(brute.model:GetAttribute('InfectedPose') == 'Stagger' and not brute.highlight.Enabled,
	'A stagger interrupts the boss telegraph and clears its glow')
assert(not Infected.tick(brute, bossTarget, {}, brute.pausedUntil, 0.1), 'Interrupted windup dealt damage on recovery')
local nextWindupAt = brute.nextAttack + 0.05
assert(not Infected.tick(brute, bossTarget, {}, nextWindupAt, 0.1) and brute.highlight.Enabled,
	'The next boss swing needs a fresh telegraph')
assert(Infected.tick(brute, bossTarget, {}, nextWindupAt + 0.8, 0.1) == brute.stats.damage)
local bruteOrigin = brute.model:GetPivot().Position
barrier.CFrame = CFrame.new(bruteOrigin + Vector3.new(0, 1.1, -2.5))
for _, saferTarget in { bossTarget + Vector3.yAxis * 8, bossTarget + Vector3.yAxis * 2.2 } do
	local swingAt = brute.nextAttack + 0.05
	assert(not Infected.tick(brute, bossTarget, geometryRay, swingAt, 0.1) and brute.highlight.Enabled)
	assert(not Infected.tick(brute, saferTarget, geometryRay, swingAt + 0.81, 0.1) and not brute.highlight.Enabled,
		'The brute must recheck actual reach and cover when its windup finishes')
end

local original = getfenv()
local heartbeat = signal()
local deferred = {}
world.CurrentCamera = { CFrame = CFrame.new(6, 0, 0) }
local batched = 0
local coreMoved, costumeMoved = 0, 0
function world:BulkMoveTo(parts, frames, mode)
	assert(mode == roblox.Enum.BulkMoveMode.FireCFrameChanged and #parts == #frames)
	batched += 1
	coreMoved, costumeMoved = 0, 0
	for index, part in parts do
		assert(part.Name ~= 'PoseAnchor' and part.Anchored)
		if part.Parent.Name == 'InfectedAppearance' then
			costumeMoved += 1
		else
			coreMoved += 1
		end
		part.CFrame = frames[index]
	end
end
local environment = setmetatable({
	game = { GetService = function(_, name) return if name == 'Workspace' then world else { Heartbeat = heartbeat } end },
	Instance = { new = instance },
	script = { Parent = { InfectedAppearance = 'InfectedAppearance' } },
	task = { defer = function(callback, argument)
		table.insert(deferred, function() callback(argument) end)
	end },
}, { __index = function(_, key) return roblox[key] or original[key] end })
local function loadClient(name)
	local chunk = luau.load(fs.readFile('src/client/' .. name .. '.lua'))
	return setfenv(chunk, environment)()
end
environment.require = loadClient
loadClient('ZombiesMotion.client')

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
assert(batched == 1 and coreMoved == 50)
local dressed = 0
for _, actor in actors do
	if actor.model:FindFirstChild('InfectedAppearance') then
		dressed += 1
	end
end
assert(dressed == 4, 'Only four costumes should be created in the first crowded animation batch')
world.Now += 0.05
heartbeat:Fire(0.05)
assert(batched == 2 and coreMoved == 50, 'All core rigs must animate while the detail queue fills')
local uniqueCostumePieces = {
	drifter = 'Torn Work Shirt',
	runner = 'Track Shoulder Stripe',
	crawler = 'Ripped Coverall',
	bulwark = 'Riot Shoulder Left',
	shrieker = 'Split Collar',
	hazard = 'Breathing Pack',
	stalker = 'Torn Cowl',
	containment_brute = 'Containment Collar',
}
local costumeParts = 0
for id, actor in actors do
	local costume = assert(actor.model:FindFirstChild('InfectedAppearance'), id .. ' did not get a nearby costume')
	assert(costume:FindFirstChild(uniqueCostumePieces[id]), id .. ' is missing its recognizable costume piece')
	local count = 0
	for _, part in costume:GetDescendants() do
		if part:IsA('BasePart') then
			count += 1
			assert(part.Anchored and not part.CanQuery and not part.CanTouch and not part.CanCollide and not part.CastShadow,
				'Costume pieces must be visual only')
		end
	end
	assert(count >= 4 and count <= 23, id .. ' exceeded the costume part budget')
	costumeParts += count
	local head = actor.model:FindFirstChild('Head')
	local approach = head.CFrame.LookVector * 5
	local hit = raycastParts(world, head.CFrame.Position + approach, -approach * 2, { FilterDescendantsInstances = { actor.model } })
	assert(hit and hit.Instance == head, 'A nearby costume must not intercept a headshot')
end
assert(costumeMoved == costumeParts, 'Nearby costumes must share the existing animation batch')
local drifterPivot = drifter.model.PrimaryPart.CFrame
local leg = drifter.model:FindFirstChild('Right Leg')
local crawler = actors.crawler.model
local crawlerArm = crawler:FindFirstChild('Left Arm')
assert(leg.CFrame ~= drifterPivot * leg:GetAttribute('InfectedRest'))
assert(crawlerArm.CFrame ~= crawler.PrimaryPart.CFrame * crawlerArm:GetAttribute('InfectedRest'))
assert((crawler:FindFirstChild('Head').CFrame.Position - (crawler.PrimaryPart.CFrame * crawler:FindFirstChild('Head'):GetAttribute('InfectedRest')).Position).Magnitude < 0.075)
local drifterCostume = assert(drifter.model:FindFirstChild('InfectedAppearance'))
local linkedPieces = {
	{ 'Eye Hollow Left', 'Head' },
	{ 'Torn Work Shirt', 'Torso' },
	{ 'Hand Left', 'Left Arm' },
	{ 'Boot Left', 'Left Leg' },
}
local sockets = {}
for _, pair in linkedPieces do
	local item = assert(drifterCostume:FindFirstChild(pair[1]), pair[1])
	local joint = assert(drifter.model:FindFirstChild(pair[2]), pair[2])
	table.insert(sockets, { item, joint, joint.CFrame:ToObjectSpace(item.CFrame) })
end
local firstLeg = leg.CFrame
world.Now += 0.13
heartbeat:Fire(0.07)
assert(leg.CFrame ~= firstLeg and drifter.model.PrimaryPart.CFrame == drifterPivot)
local function assertAttached()
	for _, socket in sockets do
		local item, joint, expected = table.unpack(socket)
		local relative = joint.CFrame:ToObjectSpace(item.CFrame)
		assert((relative.Position - expected.Position).Magnitude < 0.0003
			and relative.LookVector:Dot(expected.LookVector) > 0.9999
			and relative.UpVector:Dot(expected.UpVector) > 0.9999, item.Name .. ' detaches in motion')
	end
end
assertAttached()
drifterPivot = CFrame.new(drifterPivot.Position + Vector3.new(1.5, 0, -2.7)) * CFrame.Angles(0, math.rad(32), 0)
drifter.model:PivotTo(drifterPivot)
world.Now += 0.06
heartbeat:Fire(0.07)
assertAttached()
local torso = drifter.model:FindFirstChild('Torso')
local beforeHit = torso.CFrame
world.Now += 0.06
drifter.model:SetAttribute('Health', 95)
heartbeat:Fire(0.07)
assert(torso.CFrame ~= beforeHit and (torso.CFrame.Position - drifterPivot.Position).Magnitude < 0.11)
local function cameraDistance(studs)
	world.CurrentCamera.CFrame = CFrame.new(drifterPivot.Position - Vector3.xAxis * studs)
	world.Now += 0.05
	heartbeat:Fire(0.05)
	return drifter.model:FindFirstChild('InfectedAppearance')
end
assert(cameraDistance(74) == drifterCostume, 'Retain nearby detail when crossing the attach boundary')
assert(not cameraDistance(89) and drifterCostume.Destroyed, 'Release cosmetic detail beyond the detach boundary')
assert(not cameraDistance(74), 'Avoid rebuilding cosmetic detail within the hysteresis band')
local rebuilt = cameraDistance(70)
assert(rebuilt and rebuilt ~= drifterCostume, 'Rebuild detail as the infected approaches again')
world.CurrentCamera.CFrame = CFrame.new(300, 0, 0)
heartbeat:Fire(0.05)
assert(leg.CFrame == drifterPivot * leg:GetAttribute('InfectedRest'))
assert(not drifter.model:FindFirstChild('InfectedAppearance') and costumeMoved == 0)
local culledAt = batched
heartbeat:Fire(0.05)
assert(batched == culledAt, 'Culled rigs kept updating')
local streamedCostume = assert(cameraDistance(70))
world.DescendantRemoving:Fire(drifter.model)
drifter.model.Parent = nil
assert(#deferred == 1 and not streamedCostume.Destroyed)
deferred[1]()
assert(streamedCostume.Destroyed and not cameraDistance(70), 'Streamed-out rigs must release their local costumes')

templatesEnabled = true
local realDrifter = Infected.spawn(mobs, Vector3.new(4, 0, 1), Catalog.EnemyById.drifter, { health = 100 }).model
local realBulwark = Infected.spawn(mobs, Vector3.new(1, 0, 4), Catalog.EnemyById.bulwark, { health = 100 }).model
for _, model in {realDrifter, realBulwark} do
	local avatar = assert(model:FindFirstChild('RobloxAvatar'))
	local hitbox = assert(model:FindFirstChild('Head'))
	local head = assert(avatar:FindFirstChild('Head'))
	local expectedAsset = if model == realDrifter then 3924238625 else 3924234975
	assert(avatar:GetAttribute('RobloxAssetId') == expectedAsset)
	assert(head:IsA('MeshPart') and hitbox.Transparency == 1 and hitbox.CanQuery)
	assert((head.CFrame.Position - hitbox.CFrame.Position).Magnitude < 0.001)
	local bodyParts = 0
	for _, part in avatar:GetDescendants() do
		if part:IsA('BasePart') then
			assert(part.Anchored and not part.CanQuery and not part.CanTouch and not part.CanCollide)
			assert(model:FindFirstChild(part:GetAttribute('InfectedVisualJoint')))
			bodyParts += 1
		end
	end
	assert(bodyParts == (if model == realDrifter then 15 else 17))
	world.DescendantAdded:Fire(model)
end
world.CurrentCamera.CFrame = CFrame.identity
for _ = 1, 3 do
	world.Now += 0.05
	heartbeat:Fire(0.05)
end
local visualHead = realDrifter:FindFirstChild('RobloxAvatar'):FindFirstChild('Head')
local headHitbox = realDrifter:FindFirstChild('Head')
local relative = headHitbox.CFrame:ToObjectSpace(visualHead.CFrame)
assert((relative.Position - visualHead:GetAttribute('InfectedVisualRest').Position).Magnitude < 0.003)
local appearance = assert(realDrifter:FindFirstChild('InfectedAppearance'))
assert(appearance:FindFirstChild('Torn Work Shirt') and not appearance:FindFirstChild('Weathered Jaw'),
	'Official meshes should have class-specific dress details without a second procedural face')
print('Infected motion passed: eight costumes, visual-only geometry, pose attachment, hit regions, attack timing, distance and cadence budgets')
