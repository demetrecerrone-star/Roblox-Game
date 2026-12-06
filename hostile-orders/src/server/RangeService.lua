local Range = {}
local booths = {}
local positions = {}

local function part(parent, name, size, position, color, collides)
	local object = Instance.new("Part")
	object.Name = name
	object.Anchored = true
	object.CanCollide = collides
	object.CanTouch = false
	object.Size = size
	object.Position = position
	object.Color = color
	object.Material = Enum.Material.SmoothPlastic
	object.TopSurface = Enum.SurfaceType.Smooth
	object.BottomSurface = Enum.SurfaceType.Smooth
	object.Parent = parent
	return object
end

local function buildTarget(booth, parent, index, point)
	local target = Instance.new("Model")
	target.Name = "Practice Target " .. index
	local color = Color3.fromRGB(239, 157, 57)
	local root = part(target, "HumanoidRootPart", Vector3.new(1, 1, 1), point, color, false)
	root.Transparency = 1
	root.CanQuery = false
	local torso = part(target, "Torso", Vector3.new(3, 3, 0.7), point, color, false)
	torso.Material = Enum.Material.Neon
	local head = part(target, "Head", Vector3.new(1.4, 1.4, 0.8), point + Vector3.new(0, 2.15, 0), color, false)
	head.Shape = Enum.PartType.Ball
	local humanoid = Instance.new("Humanoid")
	humanoid.RequiresNeck = false
	humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	humanoid.BreakJointsOnDeath = false
	humanoid.Parent = target
	booth.targets[target] = true
	target.Parent = parent
	humanoid.Died:Once(function()
		booth.targets[target] = nil
		target:Destroy()
		task.delay(1, function()
			if parent.Parent then
				buildTarget(booth, parent, index, point)
			end
		end)
	end)
end

function Range.assign(player)
	if booths[player] then
		return
	end
	local index = 1
	while positions[index] do
		index += 1
	end
	positions[index] = true
	local booth = { index = index, targets = {} }
	booths[player] = booth

	local origin = Vector3.new(index * 150, 0, 1100)
	local parent = Instance.new("Model")
	parent.Name = "PracticeBooth"
	parent.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	booth.model = parent
	booth.spawn = CFrame.lookAt(origin + Vector3.new(0, 4, 27), origin + Vector3.new(0, 4, 0))

	local dark = Color3.fromRGB(35, 43, 49)
	local wall = Color3.fromRGB(70, 83, 87)
	part(parent, "Floor", Vector3.new(36, 2, 80), origin - Vector3.new(0, 1, 0), dark, true)
	part(parent, "LeftWall", Vector3.new(1, 15, 80), origin + Vector3.new(-18, 7, 0), wall, true)
	part(parent, "RightWall", Vector3.new(1, 15, 80), origin + Vector3.new(18, 7, 0), wall, true)
	part(parent, "TargetWall", Vector3.new(36, 15, 1), origin + Vector3.new(0, 7, -40), wall, true)
	part(parent, "EntryWall", Vector3.new(36, 15, 1), origin + Vector3.new(0, 7, 40), wall, true)
	part(parent, "Roof", Vector3.new(36, 1, 80), origin + Vector3.new(0, 15, 0), dark, true)

	for indexInBooth, offset in { Vector3.new(-9, 4, 7), Vector3.new(0, 4, -11), Vector3.new(9, 4, -28) } do
		local point = origin + offset
		local marker = part(parent, "TargetMarker", Vector3.new(5, 0.2, 4), point - Vector3.new(0, 3.8, 0), wall, false)
		marker.CanQuery = false
		buildTarget(booth, parent, indexInBooth, point)
	end
	parent.Parent = workspace
end

function Range.remove(player)
	local booth = booths[player]
	if booth then
		booths[player] = nil
		positions[booth.index] = nil
		booth.model:Destroy()
	end
end

function Range.getSpawn(player)
	local booth = booths[player]
	return booth and booth.spawn
end

function Range.isAssigned(player)
	return booths[player] ~= nil
end

function Range.canDamage(player, model)
	local booth = booths[player]
	return booth ~= nil and booth.targets[model] == true
end

return table.freeze(Range)
