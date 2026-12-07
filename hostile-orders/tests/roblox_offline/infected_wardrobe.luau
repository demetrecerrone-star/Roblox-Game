local fs = require('@lune/fs')
local luau = require('@lune/luau')
local roblox = require('@lune/roblox')
local CFrame, Vector3 = roblox.CFrame, roblox.Vector3
local original = getfenv()

local function loadModule(path, globals)
	return setfenv(luau.load(fs.readFile(path)), setmetatable(globals, {
		__index = function(_, key) return roblox[key] or original[key] end,
	}))()
end

local assets = {
	clone = function(name)
		return roblox.deserializeModel(fs.readFile('assets/roblox-model-templates/' .. name .. '.rbxmx'))[1]
	end,
}
local infected = loadModule('src/server/ZombiesInfected.lua', {
	game = { GetService = function() return { GetServerTimeNow = function() return 100 end } end },
	script = { Parent = { RobloxModelAssets = assets } },
	require = function(dependency) return dependency end,
})
local appearance = loadModule('src/client/InfectedAppearance.lua', {})

local function radius(part, axis)
	local frame, half = part.CFrame, part.Size * 0.5
	return math.abs(frame.RightVector:Dot(axis)) * half.X + math.abs(frame.UpVector:Dot(axis)) * half.Y
		+ math.abs(frame.LookVector:Dot(axis)) * half.Z
end

local function checkContact(piece, surface)
	local a, b = piece.CFrame, surface.CFrame
	local aAxes, bAxes = { a.RightVector, a.UpVector, a.LookVector }, { b.RightVector, b.UpVector, b.LookVector }
	local offset = a.Position - b.Position
	local function check(axis)
		if axis.Magnitude > 0.001 then
			local normal = axis.Unit
			assert(math.abs(offset:Dot(normal)) <= radius(piece, normal) + radius(surface, normal) + 0.001,
				piece.Name .. ' floats away from ' .. surface.Name)
		end
	end
	for _, aAxis in ipairs(aAxes) do
		check(aAxis)
		for _, bAxis in ipairs(bAxes) do
			check(aAxis:Cross(bAxis))
		end
	end
	for _, bAxis in ipairs(bAxes) do
		check(bAxis)
	end
end

local wave = roblox.Instance.new('Folder')
local drifter = infected.spawn(wave, Vector3.zero, { id = 'drifter', name = 'Drifter' }, { health = 100 }).model
local slowBody = drifter.RobloxAvatar.UpperTorso
for _, wardrobe in ipairs({
	{ 'runner', 'Track Shoulder Stripe', 'LeftUpperArm' },
	{ 'crawler', 'Grimy Bandage', 'Head' },
	{ 'bulwark', 'Riot Vest Scuff', 'UpperTorso' },
	{ 'containment_brute', 'Field Plate Overlap', 'UpperTorso' },
}) do
	local kind, detailName, surfaceName = table.unpack(wardrobe)
	local model = infected.spawn(wave, Vector3.zero, { id = kind, name = kind }, { health = 100 }).model
	local avatar = assert(model:FindFirstChild('RobloxAvatar'))
	local surface = assert(avatar:FindFirstChild(surfaceName))
	if kind == 'runner' then
		local jacket = avatar.UpperTorso
		assert(jacket.MeshId ~= slowBody.MeshId and jacket.Size.X < slowBody.Size.X, 'Runner needs a distinct slim body mesh')
		assert(jacket.Color.R > 0.84 and jacket.Color.G < 0.5 and jacket.Color.B < 0.25, 'Runner jacket must read as orange at distance')
		assert(jacket.Color == model.Torso.Color and avatar.Head.MeshId == drifter.RobloxAvatar.Head.MeshId)
	end
	local jointName = surface:GetAttribute('InfectedVisualJoint')
	local joint = assert(model:FindFirstChild(jointName))
	local joints = {}
	for _, part in ipairs(model:GetChildren()) do
		if part:IsA('BasePart') then joints[part.Name] = { part = part } end
	end
	local initialFrame = joint.CFrame
	local initialMount
	for _, pose in ipairs({ CFrame.identity, CFrame.new(0, 0.16, -0.24) * CFrame.Angles(0.61, -0.30, 0.1) }) do
		joint.CFrame = initialFrame * pose
		surface.CFrame = joint.CFrame * surface:GetAttribute('InfectedVisualRest')
		local costume = assert(appearance.open(model, joints, kind, true))
		local piece = assert(costume.folder:FindFirstChild(detailName))
		assert(not piece.CanQuery and not piece.CanCollide and not piece.CanTouch)
		checkContact(piece, surface)
		local mount = surface.CFrame:ToObjectSpace(piece.CFrame)
		if initialMount then
			assert((mount.Position - initialMount.Position).Magnitude < 0.001)
			assert(mount.LookVector:Dot(initialMount.LookVector) > 0.9999)
		end
		initialMount = mount
		if kind == 'bulwark' then
			assert(avatar:FindFirstChild('Accessories'):FindFirstChild('Helmet'))
			assert(not costume.folder:FindFirstChild('Cracked Riot Helmet') and not costume.folder:FindFirstChild('Remaining Visor'))
		end
		costume.folder:Destroy()
	end
	local fallback = assert(appearance.open(model, joints, kind, false))
	assert(fallback.folder:FindFirstChild('Weathered Jaw'))
	if kind == 'bulwark' then
		assert(fallback.folder:FindFirstChild('Cracked Riot Helmet') and fallback.folder:FindFirstChild('Remaining Visor'))
	end
	model:Destroy()
end
wave:Destroy()
print('Infected wardrobe passed real-mesh contact, rotated attachments, and complete fallback costumes')
