-- From hostile-orders/, run: lune run tests/roblox_offline/weapon_presentations.luau
local fs = require('@lune/fs')
assert(fs.isDir('src/shared'), 'Run this test from hostile-orders/')
local luau = require('@lune/luau')
local roblox = require('@lune/roblox')
local root = 'src/shared/'
local arsenal = luau.load(fs.readFile(root .. 'Arsenal.lua'))()
local compile = luau.load(fs.readFile(root .. 'WeaponPresentation.lua'))
setfenv(compile, setmetatable({}, { __index = function(_, key) return roblox[key] or getfenv()[key] end }))
local builder = compile()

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

local signatures = {}
for _, weapon in arsenal.Weapons do
	local model = builder.Build(weapon.category, weapon.id)
	assert(model.PrimaryPart:FindFirstChild('Muzzle') and model.PrimaryPart:FindFirstChild('GripRight'))
	assert(model.PrimaryPart:FindFirstChild('AimReference'))
	local shape = shapeSignature(model, 12)
	assert(signatures[shape] == nil, weapon.id .. ' has the same geometry as ' .. tostring(signatures[shape]))
	signatures[shape] = weapon.id
	model:Destroy()
end
assert(#arsenal.Weapons == 45)

local ar = 'weapon.ar.01'
local baseline = builder.Build('ar', ar)
local baseGeometry = shapeSignature(baseline, 12)
local baseColor = baseline.PrimaryPart.Color
local attachments = {
	'attachment.optics.03', 'attachment.muzzles.02', 'attachment.barrels.04',
	'attachment.underbarrels.01', 'attachment.lasers.03', 'attachment.stocks.02',
}
local customized = builder.Build('ar', ar, attachments)
assert(shapeSignature(customized, 19) ~= baseGeometry)
assert(customized:FindFirstChild('AttachmentOptics') and not customized:FindFirstChild('Sight'))
assert(customized:FindFirstChild('AttachmentMuzzle') and customized:FindFirstChild('Indicator'))
assert(not customized:FindFirstChild('AttachmentStock'))
assert(customized.PrimaryPart:FindFirstChild('Muzzle').Position.Z < baseline.PrimaryPart:FindFirstChild('Muzzle').Position.Z)
assert(#builder.DecodeAttachments(table.concat(attachments, ',')) == 5)
assert(#builder.DecodeAttachments(string.rep('x', 257)) == 0)
for _, attachment in arsenal.Attachments do
	local variant = builder.Build('ar', ar, { attachment.id })
	assert(shapeSignature(variant, 15) ~= baseGeometry, attachment.id .. ' has no cosmetic effect')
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
	assert(shapeSignature(styled, 12) == baseGeometry)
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
print('Weapon presentations passed: 45 distinct geometries, all attachment options, ten mastery finishes, and ten equipment props')
