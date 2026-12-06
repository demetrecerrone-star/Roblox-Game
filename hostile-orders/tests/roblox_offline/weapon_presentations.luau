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
local built = 0
for _, weapon in arsenal.Weapons do
	local model = builder.Build(weapon.category, weapon.id)
	assert(model.PrimaryPart and model.PrimaryPart:FindFirstChild('Muzzle'))
	local partCount = 0
	for _, part in model:GetChildren() do
		assert(part:IsA('BasePart') and part.CanCollide == false and part.CanQuery == false)
		assert(part.Size.X > 0 and part.Size.Y > 0 and part.Size.Z > 0)
		partCount += 1
	end
	assert(partCount >= 4 and partCount <= 10)
	model:Destroy()
	built += 1
end
assert(built == 45)
print('All 45 procedural weapon presentations construct with valid noncolliding parts in Lune')
