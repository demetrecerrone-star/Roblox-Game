-- Offline pose evaluation and render contract. This does not simulate a Roblox rig solver.
local fs = require('@lune/fs')
local luau = require('@lune/luau')
local roblox = require('@lune/roblox')
local Vector3, CFrame = roblox.Vector3, roblox.CFrame
local globals = getfenv()
local types = setmetatable({}, { __index = function(_, key) return roblox[key] or globals[key] end })
local loader = luau.load(fs.readFile('src/client/CharacterPoses.lua'))
setfenv(loader, types)
local poses = loader()
assert(poses.JointKey('RootJoint') == 'root' and poses.JointKey('RootRigAttachment') == 'root')
assert(poses.JointKey('Left Hip') == 'leftHip' and poses.JointKey('AnimatorJoint', 'RightLowerLeg') == 'rightKnee')
assert(poses.JointKey('WeaponMount', 'Body') == nil and poses.Get('Stand') == nil)
for _, state in { 'Sprint', 'TacticalSprint', 'Prone', 'Crouch', 'Downed', 'Slide', 'Vault', 'Mantle', 'WallRun' } do
	local profile = poses.Get(state, 1)
	local root, retainBase = poses.Sample(profile, 'root', 0, 0, 1)
	assert(root ~= CFrame.identity and retainBase >= 0 and retainBase <= 1, state)
end
local left = poses.Sample(poses.Get('WallRun', -1), 'root', 0, 1, 1)
local right = poses.Sample(poses.Get('WallRun', 1), 'root', 0, 1, 1)
assert(left.UpVector.X < 0 and right.UpVector.X > 0)
assert(poses.TraversalWeight(10, 11, 10.5) == 1 and poses.TraversalWeight(10, 11, 10) < 0.4)
assert(poses.TraversalWeight(10, 11, 11.2) < 0.4 and poses.TraversalWeight(0, 0, 100) == 1)
local ahead, rotation = poses.PlanarIndicator(-Vector3.zAxis)
assert(ahead == roblox.Vector2.new(0, -1) and rotation == 0)
assert(poses.PlanarIndicator(Vector3.yAxis) == nil)

local function event()
	local callbacks = {}
	return {
		Connect = function(_, callback)
			table.insert(callbacks, callback)
			local index = #callbacks
			return { Disconnect = function() callbacks[index] = false end }
		end,
		Fire = function(_, ...)
			for _, callback in callbacks do
				if callback then callback(...) end
			end
		end,
	}
end

local function object(className, name, fields, children)
	local attributes = {}
	local item = fields or {}
	item.Name = name
	function item:IsA(class) return class == className end
	function item:GetAttribute(key) return attributes[key] end
	function item:SetAttribute(key, value) attributes[key] = value end
	function item:FindFirstChild(key) return children and children[key] or nil end
	function item:WaitForChild(key) return assert(self:FindFirstChild(key), key) end
	function item:FindFirstChildOfClass(class)
		for _, child in pairs(children or {}) do
			if child:IsA(class) then return child end
		end
		return nil
	end
	return item
end
local idleAnimation = CFrame.Angles(0, 0.06, 0)
local function avatar(name, jointClass, kinematic)
	local root = object('Part', 'HumanoidRootPart', { Position = Vector3.zero, AssemblyLinearVelocity = Vector3.new(6, 0, -7) })
	local humanoid = object('Humanoid', 'Humanoid', { Health = 100, CameraOffset = Vector3.zero })
	local child = object('Part', 'LowerTorso')
	local c0 = CFrame.Angles(-math.pi * 0.5, 0, math.pi)
	local joint = object(jointClass, if jointClass == 'Motor6D' then 'RootJoint' else 'UpgradedJoint', {
		C0 = c0,
		Part1 = child,
		IsKinematic = kinematic,
		Attachment0 = { CFrame = CFrame.identity },
		Attachment1 = { Parent = child },
		Transform = idleAnimation,
	})
	local character = object('Model', name, { DescendantAdded = event(), DescendantRemoving = event(), Parent = true }, {
		HumanoidRootPart = root,
		Humanoid = humanoid,
	})
	joint.Parent = character
	function character:GetDescendants() return { joint } end
	return character, root, humanoid, joint
end
local hud = object('ScreenGui', 'HostileOrdersHUD')
local aimOverlay = object('ScreenGui', 'HostileOrdersAimOverlay')
local playerGui = object('PlayerGui', 'PlayerGui', {}, { HostileOrdersHUD = hud, HostileOrdersAimOverlay = aimOverlay })
hud.Parent = playerGui
local localCharacter, _, localHumanoid, localJoint = avatar('Local', 'Motor6D', true)
local upgradedCharacter, _, _, upgradedJoint = avatar('Upgraded', 'AnimationConstraint', true)
local physicsCharacter, _, _, physicsJoint = avatar('Physics', 'AnimationConstraint', false)
local player = object('Player', 'Local', {
	Character = localCharacter, CameraMode = roblox.Enum.CameraMode.LockFirstPerson,
}, { PlayerGui = playerGui })
local upgraded = object('Player', 'Upgraded', { Character = upgradedCharacter })
local physics = object('Player', 'Physics', { Character = physicsCharacter })
local roster = { player, upgraded, physics }
local camera = object('Camera', 'Camera', {
	CFrame = CFrame.identity,
	CameraType = roblox.Enum.CameraType.Custom,
	ViewportSize = roblox.Vector2.new(1366, 768),
})
local shared = object('Folder', 'HostileOrders', {}, { MatchState = object('Folder', 'MatchState') })
local match = shared:FindFirstChild('MatchState')
local render
local now = 100
local runService = {
	PreAnimation = event(),
	PreSimulation = event(),
	BindToRenderStep = function(_, _, priority, callback)
		assert(priority > roblox.Enum.RenderPriority.Camera.Value)
		render = callback
	end,
}
local services = {
	Players = { LocalPlayer = player, GetPlayers = function() return roster end, PlayerRemoving = event() },
	RunService = runService,
	ReplicatedStorage = object('ReplicatedStorage', 'ReplicatedStorage', {}, { HostileOrders = shared }),
}
local madeFrames = {}
local motionLoader = luau.load(fs.readFile('src/client/CharacterMotion.client.lua'))
setfenv(motionLoader, setmetatable({
	game = { GetService = function(_, name) return assert(services[name], name) end },
	script = { Parent = { WaitForChild = function() return poses end } },
	workspace = { CurrentCamera = camera, GetServerTimeNow = function() return now end },
	require = function(module) return module end,
	Instance = { new = function(class)
		local item = object(class)
		if class == 'Frame' then table.insert(madeFrames, item) end
		return item
	end },
}, { __index = types }))
motionLoader()
local warning = madeFrames[1]

localCharacter:SetAttribute('MovementState', 'Crouch')
upgradedCharacter:SetAttribute('MovementState', 'Prone')
physicsCharacter:SetAttribute('MovementState', 'Vault')
runService.PreAnimation:Fire(1/60)
runService.PreSimulation:Fire(1/60)
assert(localJoint.Transform ~= idleAnimation and upgradedJoint.Transform ~= idleAnimation)
assert(physicsJoint.Transform == idleAnimation, 'Procedural layer attempted to pose a physics-driven joint')
runService.PreAnimation:Fire(1/60)
assert(localJoint.Transform == idleAnimation and upgradedJoint.Transform == idleAnimation, 'Animation base was not restored')
localCharacter:SetAttribute('MovementState', 'Stand')
now += 1
runService.PreSimulation:Fire(1/60)
assert(localJoint.Transform == idleAnimation, 'Standing fallback retained an obsolete pose')

hud:SetAttribute('GameplayVisible', true)
player:SetAttribute('InMatch', true)
match:SetAttribute('Mode', 'Standard')
render(1/60)
local cameraBaseline = CFrame.new(0, -0.65, 0)
camera.CFrame = cameraBaseline
localHumanoid.CameraOffset = Vector3.new(0, -0.65, 0)
localCharacter:SetAttribute('MovementState', 'Crouch')
localCharacter:SetAttribute('DamageDirection', -Vector3.zAxis)
localCharacter:SetAttribute('DamageDirectionAt', now)
render(1/60)
assert(camera.CFrame.Position.Y > cameraBaseline.Position.Y and camera.CFrame.Position.Y < 0, 'Crouch transition was abrupt')
assert(warning.Visible and warning.Position.Y.Offset < 0 and warning.Rotation == 0)
match:SetAttribute('Mode', 'Hardcore')
hud:SetAttribute('ReducedMotion', true)
camera.CFrame = cameraBaseline
render(1/60)
assert(camera.CFrame == cameraBaseline and not warning.Visible, 'Reduced motion or Hardcore fallback failed')
print('Character motion passed: R6 and upgraded R15 blends, Animator restoration, traversal timing, camera easing, reduced motion, and Standard damage direction')
