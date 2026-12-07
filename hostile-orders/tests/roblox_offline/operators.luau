local fixture = require('./geometry_fixture')
local roblox = require('@lune/roblox')
local fs = require('@lune/fs')
local appearance = assert(loadstring(fs.readFile('src/shared/OperatorAppearance.lua')))
setfenv(appearance, setmetatable({}, {
	__index = function(_, key) return roblox[key] or getfenv()[key] end,
}))
local generated = appearance()
local remotes = { WaitForChild = function(_, name) return name end }
local replicated = { WaitForChild = function(_, name) assert(name == 'HostileOrders') return remotes end }
local loadModule = fixture.serverModuleLoader(nil, {
	game = { GetService = function(_, name) assert(name == 'ReplicatedStorage') return replicated end },
	require = function(name) assert(name == 'OperatorAppearance') return generated end,
})
local operators = loadModule('OperatorService')
local rigs = {
	{'Head', 'UpperTorso', 'LeftUpperArm', 'RightUpperArm', 'LeftHand', 'RightHand', 'LeftFoot', 'RightFoot'},
	{'Head', 'Torso', 'Left Arm', 'Right Arm', 'Left Leg', 'Right Leg'},
}

assert(#operators.Catalog == 10)
for _, partNames in rigs do
	for _, record in operators.Catalog do
		local character = roblox.Instance.new('Model')
		for _, partName in partNames do
			local limb = roblox.Instance.new('Part')
			limb.Name = partName
			limb.Size = roblox.Vector3.new(2, 1.2, 1.1)
			limb.CFrame = roblox.CFrame.new(5, 5, 5)
			limb.Parent = character
		end
		assert(operators.Apply(nil, character, record.FactionId, record.Id) == record.Id)
		local uniform = assert(character:FindFirstChild('HostileOrdersUniform'))
		local pieces = uniform:GetChildren()
		assert(#pieces >= 10 and #pieces <= 30)
		local insignias = 0
		for _, part in pieces do
			assert(part.Massless and not part.CanCollide and not part.CanTouch and not part.CanQuery)
			local weld = assert(part:FindFirstChildOfClass('WeldConstraint'))
			assert(weld.Part1 == part and weld.Part0.Parent == character)
			if part:FindFirstChild('FactionInsignia') then
				insignias += 1
			end
		end
		assert(insignias == 2 and typeof(character:GetAttribute('UniformSleeve')) == 'Color3')
		assert(operators.Apply(nil, character, 'Harrow', 'operator.mason') == 'operator.graves')
		assert(uniform.Parent == nil)
		assert(character:GetAttribute('OperatorId') == 'operator.graves')
	end
end
for _, record in ipairs(operators.Catalog) do
	local preview = assert(operators.BuildPreview(record.FactionId, record.Id))
	assert(preview:GetAttribute('OperatorId') == record.Id and preview.PrimaryPart ~= nil)
	assert(preview:FindFirstChild('LeftFoot').Color ~= preview:FindFirstChild('Head').Color)
	local uniform = assert(preview:FindFirstChild('HostileOrdersUniform'))
	assert(uniform:FindFirstChild('Eye') and uniform:FindFirstChild('Preview Insignia'))
end
local soldier = roblox.deserializeModel(fs.readFile('assets/roblox-model-templates/Soldier.rbxmx'))[1]
for _, record in ipairs(operators.Catalog) do
	local preview = assert(operators.BuildPreview(record.FactionId, record.Id, soldier))
	assert(preview:GetAttribute('OperatorId') == record.Id and preview:GetAttribute('RobloxAssetId') == 3924234975)
	assert(preview.Head:IsA('MeshPart') and preview.PrimaryPart.Name == 'UpperTorso')
	assert(preview:FindFirstChild('Accessories') and preview.HostileOrdersUniform:FindFirstChild('Preview Insignia'))
	assert(not preview.HostileOrdersUniform:FindFirstChild('Eye'), 'The Roblox model should keep its native face')
end
print('All 10 operators passed avatar uniform and official soldier preview checks')
