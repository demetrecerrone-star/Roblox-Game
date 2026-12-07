-- From hostile-orders/, run: lune run tests/roblox_offline/weapon_presentations.luau
local fs = require('@lune/fs')
assert(fs.isDir('src/shared'), 'Run this test from hostile-orders/')
local luau = require('@lune/luau')
local roblox = require('@lune/roblox')
local root = 'src/shared/'
local arsenal = luau.load(fs.readFile(root .. 'Arsenal.lua'))()
local shared = roblox.Instance.new('Folder')
local templates = roblox.Instance.new('Folder')
templates.Name = 'RobloxWeaponTemplates'
templates.Parent = shared
local imported = {
	['weapon.pistol.01'] = { category = 'pistol', asset = '118912302094201', mesh = 'rbxassetid://2492922600' },
	['weapon.shotgun.01'] = { category = 'shotgun', asset = '104068096273092', mesh = 'rbxassetid://2492972199' },
}
for id in pairs(imported) do
	local elements = roblox.deserializeModel(fs.readFile('assets/roblox-weapon-templates/' .. id .. '.rbxmx'))
	local model = elements[1]
	assert(#elements == 1 and model:IsA('Model') and model.Name == id)
	for _, piece in model:GetDescendants() do
		assert(piece:IsA('MeshPart') and piece.MeshId ~= '' and #piece:GetChildren() == 0)
	end
	model.Parent = templates
end
local rejectedMesh
local contentProvider = {}
function contentProvider:PreloadAsync(pieces, complete)
	for _, piece in pieces do
		assert(piece:IsA('MeshPart'))
		complete(piece.MeshId, if piece.MeshId == rejectedMesh then roblox.Enum.AssetFetchStatus.Failure
			else roblox.Enum.AssetFetchStatus.Success)
	end
end
local compile = luau.load(fs.readFile(root .. 'WeaponPresentation.lua'))
setfenv(compile, setmetatable({
	script = { Parent = shared },
	game = { GetService = function(_, name) assert(name == 'ContentProvider') return contentProvider end },
	task = { spawn = function(preload) preload() end },
}, {
	__index = function(_, key) return roblox[key] or getfenv()[key] end,
}))
local builder = compile()
local axes = { 'X', 'Y', 'Z' }

local function shapeSignature(model, maximum)
	assert(model.PrimaryPart and model.PrimaryPart.CFrame == roblox.CFrame.identity)
	local geometry = {}
	for _, part in model:GetChildren() do
		assert(part:IsA('BasePart') and not part.CanCollide and not part.CanTouch and not part.CanQuery and part.Massless)
		assert(part.Size.X > 0 and part.Size.Y > 0 and part.Size.Z > 0)
		table.insert(geometry, table.concat({ part.Name, part.ClassName, tostring(part.Size), tostring(part.CFrame) }, '/'))
	end
	assert(#geometry >= 3 and #geometry <= maximum, string.format('Presentation used %d parts', #geometry))
	table.sort(geometry)
	return table.concat(geometry, '|')
end

local function rayHitsPart(origin, part)
	if part.Transparency >= 1 then
		return false
	end
	local from = part.CFrame:PointToObjectSpace(origin)
	local direction = part.CFrame:VectorToObjectSpace(-roblox.Vector3.zAxis)
	local half = part.Size * 0.5
	local entry, exit = 0, 4
	for _, key in ipairs(axes) do
		local value, step, bound = from[key], direction[key], half[key]
		if math.abs(step) < 0.000001 then
			if math.abs(value) >= bound then
				return false
			end
		else
			local first, second = (-bound - value) / step, (bound - value) / step
			entry = math.max(entry, math.min(first, second))
			exit = math.min(exit, math.max(first, second))
			if entry > exit then
				return false
			end
		end
	end
	return true
end

local function assertClearSight(model, category, attachments)
	local kind = model:GetAttribute('SightType')
	local zoom = model:GetAttribute('SightZoom')
	local descriptor = builder.sightInfo(category, attachments)
	assert(kind == descriptor.kind and zoom == descriptor.zoom, 'Geometry and scope classification disagree')
	local aim = model.PrimaryPart:FindFirstChild('AimReference').Position
	local radius = model:GetAttribute('SightApertureRadius')
	local depth = model:GetAttribute('SightDepth')
	assert(aim.X == 0 and aim.Y > 0 and aim.Z > 0)
	assert(radius >= 0.022 - 0.00001 and radius <= 0.143 + 0.00001)
	if kind == 'Iron' then
		local post = model:FindFirstChild('Sight')
		local rearLeft = model:FindFirstChild('SightRearLeft')
		local rearRight = model:FindFirstChild('SightRearRight')
		assert(depth == 0 and post.Size.X < 0.025 and post.Size.Y < 0.034)
		assert(post.CFrame.Position.X == 0 and post.CFrame.Position.Z < rearLeft.CFrame.Position.Z)
		assert(rearRight.CFrame.Position.X == -rearLeft.CFrame.Position.X)
	else
		assert(depth > 0 and not model:FindFirstChild('OpticLens'))
		local catchesHousing = false
		for _, part in model:GetChildren() do
			if string.match(part.Name, '^Optic') and rayHitsPart(aim + roblox.Vector3.new(0, radius + 0.003, 0.17), part) then
				catchesHousing = true
				break
			end
		end
		assert(catchesHousing, 'Optic aperture is missing its surrounding frame')
	end
	local eye = aim + roblox.Vector3.zAxis * 0.28
	for sample = 0, 16 do
		local radiusAtSample = sample == 0 and 0 or radius * 0.96
		local angle = sample * math.pi / 8
		local rayOrigin = eye + roblox.Vector3.new(math.cos(angle) * radiusAtSample, math.sin(angle) * radiusAtSample, 0)
		for _, part in model:GetChildren() do
			assert(not rayHitsPart(rayOrigin, part), string.format('%s obstructs the %s sight on %s', part.Name, kind, category))
		end
	end
end

local signatures = {}
for _, weapon in arsenal.Weapons do
	local model = builder.Build(weapon.category, weapon.id)
	assert(model.PrimaryPart:FindFirstChild('Muzzle') and model.PrimaryPart:FindFirstChild('GripRight'))
	assert(model.PrimaryPart:FindFirstChild('AimReference'))
	local shape = shapeSignature(model, 19)
	assert(signatures[shape] == nil, weapon.id .. ' has the same geometry as ' .. tostring(signatures[shape]))
	signatures[shape] = weapon.id
	if weapon.category ~= 'melee' then
		assertClearSight(model, weapon.category)
	else
		assert(model:GetAttribute('SightType') == nil)
	end
	model:Destroy()

	for _, attachmentId in ipairs(weapon.compatibleAttachmentIds) do
		if string.match(attachmentId, '^attachment%.optics%.') then
			local optics = builder.Build(weapon.category, weapon.id, { attachmentId })
			shapeSignature(optics, 20)
			assertClearSight(optics, weapon.category, attachmentId)
			optics:Destroy()
		end
	end
end
assert(#arsenal.Weapons == 45)

for id, source in imported do
	local model = builder.Build(source.category, id)
	assert(model:GetAttribute('VisualAssetId') == source.asset and model.PrimaryPart.Transparency == 1)
	local receiver = model:FindFirstChild('RobloxReceiver')
	assert(receiver and receiver:IsA('MeshPart') and receiver.MeshId == source.mesh and receiver.TextureID ~= '')
	assert(receiver:FindFirstChildOfClass('WeldConstraint').Part0 == model.PrimaryPart)
	local reload = model:FindFirstChild('ReloadPart')
	assert(reload and reload:FindFirstChildOfClass('WeldConstraint').Part0 == model.PrimaryPart)
	if source.category == 'pistol' then
		assert(reload:IsA('MeshPart') and reload.MeshId == 'rbxassetid://2492925447')
	else
		assert(model:FindFirstChild('RobloxPump'):IsA('MeshPart'))
	end
	local gun = builder.Build(source.category, id, nil, 'camouflage.blackout')
	assert(gun:FindFirstChild('RobloxReceiver').TextureID == '' and gun:GetAttribute('CamouflageFinish') == 'camouflage.blackout')
	gun:Destroy()
	templates.Name = 'UnavailableWeaponTemplates'
	local fallback = builder.Build(source.category, id)
	assert(fallback.PrimaryPart.Transparency == 0 and fallback:GetAttribute('VisualAssetId') == nil)
	for _, marker in { 'GripRight', 'GripLeft', 'Muzzle', 'AimReference' } do
		assert(model.PrimaryPart:FindFirstChild(marker).Position == fallback.PrimaryPart:FindFirstChild(marker).Position)
	end
	assertClearSight(fallback, source.category)
	fallback:Destroy()
	model:Destroy()
	templates.Name = 'RobloxWeaponTemplates'
	local original = templates:FindFirstChild(id)
	local inaccessible = original:Clone()
	original.Parent = nil
	inaccessible.Parent = templates
	rejectedMesh = source.mesh
	local rejected = builder.Build(source.category, id)
	assert(rejected.PrimaryPart.Transparency == 0 and rejected:GetAttribute('VisualAssetId') == nil)
	assertClearSight(rejected, source.category)
	rejected:Destroy()
	inaccessible:Destroy()
	original.Parent = templates
end

local ar = 'weapon.ar.01'
local baseline = builder.Build('ar', ar)
local baseGeometry = shapeSignature(baseline, 14)
local baseColor = baseline.PrimaryPart.Color
local attachments = {
	'attachment.optics.03', 'attachment.muzzles.02', 'attachment.barrels.04',
	'attachment.underbarrels.01', 'attachment.lasers.03', 'attachment.stocks.02',
}
local customized = builder.Build('ar', ar, attachments)
assert(shapeSignature(customized, 24) ~= baseGeometry)
assert(customized:FindFirstChild('AttachmentOptics') and not customized:FindFirstChild('Sight'))
assert(customized:FindFirstChild('AttachmentMuzzle') and customized:FindFirstChild('Indicator'))
assert(not customized:FindFirstChild('AttachmentStock'))
assert(customized.PrimaryPart:FindFirstChild('Muzzle').Position.Z < baseline.PrimaryPart:FindFirstChild('Muzzle').Position.Z)
assert(#builder.DecodeAttachments(table.concat(attachments, ',')) == 5)
assert(#builder.DecodeAttachments(string.rep('x', 257)) == 0)
assertClearSight(customized, 'ar', attachments)
assert(builder.sightInfo('sniper').zoom == 2.7 and builder.sightInfo('marksman').zoom == 1.9)
assert(builder.sightInfo('launcher', { 'attachment.optics.03' }).zoom == 1.6)
assert(builder.sightInfo('sniper', 'attachment.optics.01').kind == 'Reflex')
assert(builder.sightInfo('ar', {
	'attachment.muzzles.01', 'attachment.barrels.01', 'attachment.underbarrels.01',
	'attachment.magazines.01', 'attachment.stocks.01', 'attachment.optics.03',
}).kind == 'Iron')
for _, attachment in arsenal.Attachments do
	local variant = builder.Build('ar', ar, { attachment.id })
	assert(shapeSignature(variant, 20) ~= baseGeometry, attachment.id .. ' has no cosmetic effect')
	assertClearSight(variant, 'ar', attachment.id)
	variant:Destroy()
end

local camouflageIds = {
	'camouflage.bronze.' .. ar, 'camouflage.silver.' .. ar, 'camouflage.gold.' .. ar,
	'camouflage.platinum.ar', 'camouflage.blackout', 'camouflage.zombies.ash.' .. ar,
	'camouflage.zombies.hazard.' .. ar, 'camouflage.zombies.containment.' .. ar,
	'camouflage.zombies.aftermath.' .. ar, 'camouflage.zombies.last_stand.' .. ar,
}
local painted = {}
for _, id in camouflageIds do
	local styled = builder.Build('ar', ar, nil, id)
	assert(styled:GetAttribute('CamouflageFinish') == id and styled.PrimaryPart.Color ~= baseColor)
	assert(shapeSignature(styled, 14) == baseGeometry)
	local color = tostring(styled.PrimaryPart.Color)
	assert(not painted[color], 'Mastery finish duplicates ' .. tostring(painted[color]))
	painted[color] = id
	styled:Destroy()
end
local blackout = builder.Build('ar', ar, 'camouflage.blackout')
assert(blackout.PrimaryPart.Material == roblox.Enum.Material.SmoothPlastic)
assert(blackout:FindFirstChild('MakerStripe').Color ~= blackout.PrimaryPart.Color)
blackout:Destroy()

for _, equipment in arsenal.Equipment do
	local model = builder.BuildEquipment(equipment.id)
	assert(model)
	shapeSignature(model, 6)
	model:Destroy()
end
assert(#arsenal.Equipment == 10)
customized:Destroy()
baseline:Destroy()
print('Weapon presentations passed: 45 distinct geometries, every compatible optic aperture, all attachment options, ten finishes, and ten equipment props')
