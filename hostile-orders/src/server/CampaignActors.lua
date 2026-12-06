local Cast = require(script.Parent.CampaignCast)

local Actors = {}

local function hitbox(model, name, position, size)
	local object = Instance.new("Part")
	object.Name = name
	object.CFrame = CFrame.new(position)
	object.Size = size
	object.Material = Enum.Material.SmoothPlastic
	object.Transparency = 1
	object.CastShadow = false
	object.Anchored = true
	object.CanCollide = false
	object.CanTouch = true
	object.CanQuery = true
	object.TopSurface = Enum.SurfaceType.Smooth
	object.BottomSurface = Enum.SurfaceType.Smooth
	object.Parent = model
	return object
end

function Actors.create(stage, name, position, appearance)
	local model = Instance.new("Model")
	model.Name = name
	model.PrimaryPart = hitbox(model, "HumanoidRootPart", position + Vector3.new(0, 2.6, 0), Vector3.new(2, 2.2, 1.2))
	hitbox(model, "Head", position + Vector3.new(0, 4.2, 0), Vector3.new(1.2, 1, 1.1))
	for _, side in {-1, 1} do
		hitbox(model, "Arm", position + Vector3.new(side * 1.3, 2.65, 0), Vector3.new(0.55, 1.9, 0.7))
		hitbox(model, "Leg", position + Vector3.new(side * 0.52, 0.9, 0), Vector3.new(0.8, 1.8, 0.95))
	end
	local humanoid = Instance.new("Humanoid")
	humanoid.RequiresNeck = false
	humanoid.BreakJointsOnDeath = false
	humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	humanoid.MaxHealth = 55
	humanoid.Health = 55
	humanoid.Parent = model

	Cast.attachGameplay(model, appearance, position)
	model.Parent = stage
	return model, humanoid
end

return table.freeze(Actors)
