local fixture = require('./geometry_fixture')
local roblox = require('@lune/roblox')
local loadModule = fixture.serverModuleLoader()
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
print('All 10 R15 and R6 appearances passed faction, collision and replacement checks')
