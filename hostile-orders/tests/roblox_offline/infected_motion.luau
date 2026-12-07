-- From hostile-orders/, run: lune run tests/roblox_offline/infected_motion.luau
local fixture = require('./geometry_fixture')
local Catalog = require('../../src/shared/ZombiesCatalog')
local roblox = require('@lune/roblox')
local fs = require('@lune/fs')
local luau = require('@lune/luau')
local Vector3, CFrame = roblox.Vector3, roblox.CFrame
local basePartProperties = {
	'CFrame', 'Size', 'Color', 'CanQuery', 'CanTouch', 'CanCollide', 'Anchored', 'CastShadow', 'Transparency',
}

local function signal()
	local handlers = {}
	return {
		Connect = function(_, callback) table.insert(handlers, callback) end,
		Fire = function(_, ...) for _, callback in handlers do callback(...) end end,
	}
end
local function instance(class)
	local item = fixture.newInstance(class)
	item.Transparency = 0
	item.LocalTransparencyModifier = 0
	function item:IsA(name)
		return self.ClassName == name or (name == 'BasePart'
			and (class == 'Part' or class == 'WedgePart' or class == 'CornerWedgePart' or class == 'MeshPart'))
	end
	function item:Clone()
		local copy = instance(class)
		copy.Name = self.Name
		for _, key in basePartProperties do
			copy[key] = self[key]
		end
		copy.MeshId, copy.TextureID = self.MeshId, self.TextureID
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
		for _, key in basePartProperties do
			copy[key] = source[key]
		end
	end
	if source:IsA('MeshPart') then
		copy.MeshId, copy.TextureID = source.MeshId, source.TextureID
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
local runner = actors.runner
local runnerStart = runner.model:GetPivot().Position
barrier.Size = Vector3.new(3, 2, 1)
barrier.CFrame = CFrame.new(runnerStart.X, 1, runnerStart.Z - 3)
local distantTarget = runnerStart - Vector3.zAxis * 12
assert(not raycastParts(world, runnerStart, distantTarget - runnerStart, geometryRay))
assert(not Infected.tick(runner, distantTarget, geometryRay, 101, 0.1))
assert(runner.model:GetPivot().Position == runnerStart, 'Runner chase must route around a crate below torso height')
barrier.Size = Vector3.new(2.8, 0.5, 0.55)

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
local scheduled = {}
local preloads = {}
local fetchStatus = {}
local assetStatus = roblox.Enum.AssetFetchStatus
local contentProvider = {}

function contentProvider:PreloadAsync(targets, callback)
	local request = { targets = table.clone(targets), ids = {}, thread = coroutine.running() }
	local seen = {}
	for _, target in request.targets do
		assert(type(target) == 'table' and target:IsA('MeshPart'), 'Mesh preloading requires typed instances')
		assert(not target.Parent and not target.Destroyed, 'Use detached meshes that can survive a zombie streaming out')
		for _, id in {target.MeshId, target.TextureID} do
			if id ~= '' and not seen[id] then
				assert(type(id) == 'string' and id:match('^rbxassetid://%d+$'), 'Expected exact mesh and texture references')
				seen[id] = true
				table.insert(request.ids, id)
			end
		end
	end
	table.insert(preloads, request)
	for _, id in request.ids do
		fetchStatus[id] = assetStatus.Loading
	end
	local failedId = coroutine.yield()
	for _, id in request.ids do
		local status = if id == failedId then assetStatus.Failure else assetStatus.Success
		fetchStatus[id] = status
		if callback then
			callback(id, status)
		end
	end
	request.finished = true
end

function contentProvider:GetAssetFetchStatus(id)
	return fetchStatus[id] or assetStatus.None
end

local function resumeWork(thread, ...)
	local ok, err = coroutine.resume(thread, ...)
	assert(ok, err)
end

local function runScheduled()
	for index = #scheduled, 1, -1 do
		local work = scheduled[index]
		if work.at <= world.Now then
			table.remove(scheduled, index)
			resumeWork(work.thread)
		end
	end
end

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
	game = { GetService = function(_, name)
		if name == 'Workspace' then return world end
		if name == 'ContentProvider' then return contentProvider end
		assert(name == 'RunService', name)
		return { Heartbeat = heartbeat }
	end },
	Instance = { new = instance },
	script = { Parent = { InfectedAppearance = 'InfectedAppearance', InfectedVisualAssets = 'InfectedVisualAssets' } },
	task = {
		defer = function(callback, argument) table.insert(deferred, function() callback(argument) end) end,
		spawn = function(callback, ...) resumeWork(coroutine.create(callback), ...) end,
		wait = function(seconds)
			table.insert(scheduled, { thread = coroutine.running(), at = world.Now + seconds })
			return coroutine.yield()
		end,
	},
}, { __index = function(_, key) return roblox[key] or original[key] end })
local clientModules = {}
local function loadClient(name)
	if clientModules[name] then return clientModules[name] end
	local chunk = luau.load(fs.readFile('src/client/' .. name .. '.lua'))
	local module = setfenv(chunk, environment)()
	clientModules[name] = module
	return module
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
local secondDrifter = Infected.spawn(mobs, Vector3.new(0, 0, 2), Catalog.EnemyById.drifter, { health = 100 }).model
local function avatarOf(model)
	return assert(model:FindFirstChild('RobloxAvatar'))
end
local function assertVisualState(model, ready)
	local avatar = avatarOf(model)
	for _, part in avatar:GetDescendants() do
		if part:IsA('MeshPart') then
			local expected = if ready then part:GetAttribute('InfectedVisualTransparency') else 1
			assert(part.Transparency == expected, part.Name .. ' has the wrong imported-mesh visibility')
		end
	end
	for _, proxy in model:GetChildren() do
		if proxy:IsA('BasePart') and proxy ~= model.PrimaryPart then
			assert(proxy.Transparency == 0 and proxy.CanQuery, 'The server-side fallback must remain visible and queryable')
			assert(proxy.LocalTransparencyModifier == (if ready then 1 else 0), 'The local body swap must be all at once')
		end
	end
end
local function advance(frames)
	for _ = 1, frames do
		world.Now += 0.05
		runScheduled()
		heartbeat:Fire(0.05)
	end
end
for _, model in {realDrifter, realBulwark, secondDrifter} do
	local avatar = assert(model:FindFirstChild('RobloxAvatar'))
	local hitbox = assert(model:FindFirstChild('Head'))
	local head = assert(avatar:FindFirstChild('Head'))
	local expectedAsset = if model == realBulwark then 3924234975 else 3924238625
	assert(avatar:GetAttribute('RobloxAssetId') == expectedAsset)
	assert(head:IsA('MeshPart') and hitbox.CanQuery)
	assert((head.CFrame.Position - hitbox.CFrame.Position).Magnitude < 0.001)
	local bodyParts = 0
	for _, part in avatar:GetDescendants() do
		if part:IsA('BasePart') then
			assert(part.Anchored and not part.CanQuery and not part.CanTouch and not part.CanCollide)
			assert(model:FindFirstChild(part:GetAttribute('InfectedVisualJoint')))
			bodyParts += 1
		end
	end
	assert(bodyParts == (if model == realBulwark then 17 else 15))
	assert(avatar:GetAttribute('InfectedVisualCount') == bodyParts)
	assertVisualState(model, false)
	world.DescendantAdded:Fire(model)
end
world.CurrentCamera.CFrame = CFrame.identity
advance(3)
assert(#preloads == 2, 'Matching Drifters must share one pending mesh request')
assertVisualState(realDrifter, false)
assertVisualState(secondDrifter, false)
assertVisualState(realBulwark, false)
local fallbackAppearance = assert(realDrifter:FindFirstChild('InfectedAppearance'))
assert(fallbackAppearance:FindFirstChild('Weathered Jaw'), 'Fallback needs its full procedural wardrobe')

local drifterAsset = avatarOf(realDrifter):FindFirstChild('UpperTorso').MeshId
local drifterPreload, bulwarkPreload
for _, request in preloads do
	if table.find(request.ids, drifterAsset) then
		drifterPreload = request
	else
		bulwarkPreload = request
	end
end
assert(drifterPreload and bulwarkPreload, 'Each native body needs its own visual dependency set')

local function assertDependencies(model, request)
	local expected = {}
	for _, part in avatarOf(model):GetDescendants() do
		if part:IsA('MeshPart') then
			for _, id in {part.MeshId, part.TextureID} do
				if id ~= '' then expected[id] = true end
			end
		end
	end
	for _, id in request.ids do
		assert(expected[id], 'Duplicate or unrelated preload entry ' .. id)
		expected[id] = nil
	end
	assert(next(expected) == nil, 'Preload must include all body meshes and textures')
end
assertDependencies(realDrifter, drifterPreload)
assertDependencies(realBulwark, bulwarkPreload)

resumeWork(bulwarkPreload.thread)
resumeWork(drifterPreload.thread, drifterAsset)
advance(3)
assertVisualState(realBulwark, true)
assertVisualState(realDrifter, false)
assertVisualState(secondDrifter, false)
assert(#preloads == 2 and #scheduled == 1, 'Failure should queue one delayed retry')
assert(realDrifter:FindFirstChild('InfectedAppearance') == fallbackAppearance)
assert(not drifterPreload.targets[1].Destroyed and bulwarkPreload.targets[1].Destroyed,
	'Release finished preload clones while preserving the retry targets')

world.Now = scheduled[1].at + 0.01
runScheduled()
assert(#preloads == 3 and table.find(preloads[3].ids, drifterAsset), 'Retry should reuse the exact Drifter dependencies')
assert(preloads[3].targets[1] == drifterPreload.targets[1], 'Retry should reuse the detached typed instances')
assertVisualState(realDrifter, false)
resumeWork(preloads[3].thread)
advance(3)
assertVisualState(realDrifter, true)
assertVisualState(secondDrifter, true)
assert(#preloads == 3 and #scheduled == 0 and fallbackAppearance.Destroyed)

local cachedDrifter = Infected.spawn(mobs, Vector3.new(2, 0, 2), Catalog.EnemyById.drifter, { health = 100 }).model
world.DescendantAdded:Fire(cachedDrifter)
advance(3)
assertVisualState(cachedDrifter, true)
assert(#preloads == 3, 'A newly streamed Drifter must reuse its already loaded dependencies')

local visualHead = avatarOf(realDrifter):FindFirstChild('Head')
local headHitbox = realDrifter:FindFirstChild('Head')
local relative = headHitbox.CFrame:ToObjectSpace(visualHead.CFrame)
assert((relative.Position - visualHead:GetAttribute('InfectedVisualRest').Position).Magnitude < 0.003)
local appearance = assert(realDrifter:FindFirstChild('InfectedAppearance'))
assert(appearance:FindFirstChild('Torn Work Shirt') and not appearance:FindFirstChild('Weathered Jaw'),
	'Official meshes should have class-specific dress details without a second procedural face')

local streamedHead = visualHead:Clone()
streamedHead.Transparency = 1
world.DescendantRemoving:Fire(visualHead)
visualHead:Destroy()
advance(3)
assertVisualState(realDrifter, false)
assert(realDrifter:FindFirstChild('InfectedAppearance'):FindFirstChild('Weathered Jaw'),
	'Partial streaming must restore the fallback look')
streamedHead.Parent = avatarOf(realDrifter)
world.DescendantAdded:Fire(streamedHead)
advance(3)
assertVisualState(realDrifter, true)
assert(#preloads == 3, 'Streaming a known piece back in should reuse the verified dependencies')

local failedDrifter = Infected.spawn(mobs, Vector3.new(2, 0, 4), Catalog.EnemyById.drifter, { health = 100 }).model
local missingTexture = 'rbxassetid://1'
avatarOf(failedDrifter):FindFirstChild('Head').TextureID = missingTexture
world.DescendantAdded:Fire(failedDrifter)
advance(3)
assert(#preloads == 4 and table.find(preloads[4].ids, missingTexture), 'A changed texture must have its own readiness result')
resumeWork(preloads[4].thread, missingTexture)
assert(#scheduled == 1)
world.Now = scheduled[1].at + 0.01
runScheduled()
assert(#preloads == 5 and table.find(preloads[5].ids, missingTexture))
resumeWork(preloads[5].thread, missingTexture)
advance(50)
assertVisualState(failedDrifter, false)
assertVisualState(realDrifter, true)
assert(#preloads == 5 and #scheduled == 0, 'A permanently failed fetch should stop retrying without hiding the fallback')
for _, request in preloads do
	for _, target in request.targets do
		assert(target.Destroyed, 'Completed or permanently failed requests must release their detached clones')
	end
end
print('Infected motion passed: eight costumes, mesh readiness and retry, pose attachment, hit regions, attack timing, distance and cadence budgets')
