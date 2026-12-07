local fs = require("@lune/fs")
local Roblox = require("@lune/roblox")
local Fixture = require("./geometry_fixture")
local Catalog = require("../../src/shared/CampaignCatalog")
local Cinematics = require("../../src/server/CampaignCinematics")

local function load(path, globals)
	local module = assert(loadstring(fs.readFile(path), path))
	local base = getfenv(module)
	setfenv(module, setmetatable(globals or {}, {
		__index = function(_, key)
			return Roblox[key] or base[key]
		end,
	}))
	return module()
end

local Operators = load("src/shared/OperatorAppearance.lua")
local useNative = false
local bundled = false
local function cloneNative(key)
	if not useNative then return nil end
	if bundled then
		local model = Roblox.deserializeModel(fs.readFile("assets/roblox-model-templates/" .. key .. ".rbxmx"))[1]
		model:SetAttribute("TestSource", key)
		return model
	end
	local rig = Roblox.Instance.new("Model")
	rig:SetAttribute("TestSource", key)
	local proxy = Operators.BuildPreview("faction.rookwell", "operator.mason")
	for _, limb in proxy:GetChildren() do
		if limb:IsA("BasePart") then
			local mesh = Roblox.Instance.new("MeshPart")
			mesh.Name = limb.Name
			mesh.Size = limb.Size * (if key == "Soldier" then 1.36 else 1.12)
			mesh.CFrame = limb.CFrame + Roblox.Vector3.new(0.12, 0.32, -0.08)
			mesh.TextureID = "rbxassetid://1"
			mesh.Parent = rig
		end
	end
	proxy:Destroy()
	local gear = Roblox.Instance.new("Folder")
	gear.Name = "NativeGear"
	gear.Parent = rig
	for _, spec in { {"Helmet", "Head"}, {"Glove Trim", "RightHand"} } do
		local part = Roblox.Instance.new("Part")
		part.Name = spec[1]
		part.Size = Roblox.Vector3.new(0.3, 0.2, 0.2)
		part.CFrame = rig:FindFirstChild(spec[2]).CFrame * Roblox.CFrame.new(0, 0.43, 0.14)
		part:SetAttribute("RobloxBodyPart", spec[2])
		part.Parent = gear
	end
	rig.PrimaryPart = rig:FindFirstChild("UpperTorso")
	return rig
end
local recorded = {}
local tween = {}
function tween:Create(part, _, values)
	return {
		Play = function()
			table.insert(recorded, part.Name)
			part.CFrame = values.CFrame
		end,
	}
end

local Cast = load("src/server/CampaignCast.lua", {
	game = {GetService = function(_, name) assert(name == "TweenService") return tween end},
	script = {Parent = {OperatorService = "OperatorService", RobloxModelAssets = "RobloxModelAssets"}},
	require = function(name)
		if name == "RobloxModelAssets" then return {clone = cloneNative} end
		assert(name == "OperatorService")
		return Operators
	end,
	TweenInfo = {new = function(seconds) return seconds end},
})
local Actors = load("src/server/CampaignActors.lua", {
	script = {Parent = {CampaignCast = "CampaignCast"}},
	require = function(name) assert(name == "CampaignCast") return Cast end,
})

local function near(actual, expected)
	assert(math.abs(actual - expected) < 0.002, ("expected %s, got %s"):format(expected, actual))
end

local function inspect(name, floor, facing)
	local rig = Cast.create(name, floor, facing)
	local model = rig.model
	assert(model.Name == name and model.PrimaryPart and model:FindFirstChildOfClass("Humanoid") == nil)
	local head = model:FindFirstChild("Head")
	near(head.CFrame.Position.Y - floor.Y, 4.2)
	for _, side in {"Left", "Right"} do
		local foot = model:FindFirstChild(side .. "Foot")
		near(foot.CFrame.Position.Y - foot.Size.Y / 2, floor.Y)
	end
	local parts = 0
	for _, descendant in model:GetDescendants() do
		if descendant:IsA("BasePart") then
			parts += 1
			assert(descendant.Anchored and not descendant.CanCollide and not descendant.CanTouch and not descendant.CanQuery)
		end
		assert(not descendant:IsA("WeldConstraint") and not descendant:IsA("Accessory"))
	end
	assert(parts >= (if useNative then 15 else 23) and parts <= 70)
	return rig
end

local rigs = {}
for _, identity in Operators.Catalog do
	local floor = Roblox.Vector3.new(19, 21, 13)
	local rig = inspect(identity.Name, floor, floor + Roblox.Vector3.new(-3, 0, -6))
	local model = rig.model
	assert(model:GetAttribute("OperatorId") == identity.Id)
	assert(model:FindFirstChild("HostileOrdersUniform"):FindFirstChild("Faction Patch"))
	rigs[identity.Name] = rig
end

local wardrobe = {Mercer = "Research badge", Witness = "Wrapped scarf", Vale = "Silk tie"}
local torsoColors = {}
for name, costumeFeature in wardrobe do
	local floor = Roblox.Vector3.new(21, 2, -13)
	local rig = inspect(name, floor, floor + Roblox.Vector3.new(4, 0, 3))
	assert(rig.model:FindFirstChild("CampaignWardrobe"):FindFirstChild(costumeFeature))
	local color = tostring(rig.model.PrimaryPart.Color)
	assert(not torsoColors[color], "Civilian scene characters need different outfits")
	torsoColors[color] = true
	rigs[name] = rig
end

for number, mission in Catalog.Missions do
	for _, phase in {"Opening", "Ending"} do
		local lines = if phase == "Opening" then mission.opening else mission.ending
		for _, role in Cinematics.build(number, phase, mission.operator, lines).cast do
			assert(rigs[role.name], role.name .. " is missing a campaign appearance")
		end
	end
end

local mason = rigs.Mason.model
local vega = rigs.Vega.model
local masonArm, vegaArm = mason:FindFirstChild("RightLowerArm"), vega:FindFirstChild("RightLowerArm")
local masonHead = mason:FindFirstChild("Head")
local mocap = masonArm.CFrame
local vegaRest = vegaArm.CFrame
local headRest = masonHead.CFrame
local hair = mason:FindFirstChild("HostileOrdersUniform"):FindFirstChild("Hair Crown")
local hairRest = hair.CFrame
local foot = mason:FindFirstChild("LeftFoot")
local footRest = foot.CFrame
Cast.cue({rigs.Mason, rigs.Vega}, "Mason", 2)
assert(masonArm.CFrame ~= mocap and vegaArm.CFrame == vegaRest and masonHead.CFrame ~= headRest and hair.CFrame ~= hairRest)
assert(foot.CFrame == footRest and #recorded > 4)
Cast.cue({rigs.Mason, rigs.Vega}, "Vega", 3)
assert((masonArm.CFrame.Position - mocap.Position).Magnitude < 0.002 and vegaArm.CFrame ~= vegaRest)
assert(foot.CFrame == footRest)

useNative = true
local nativeFloor = Roblox.Vector3.new(30, 8, 12)
local nativeFacing = nativeFloor + Roblox.Vector3.new(5, 4, -6)
local soldier = inspect("Mason", nativeFloor, nativeFacing)
assert(soldier.model:GetAttribute("TestSource") == "Soldier" and soldier.model:FindFirstChild("Head"):IsA("MeshPart"))
assert(not soldier.model.HostileOrdersUniform:FindFirstChild("Hair Crown"))
assert(soldier.model.HostileOrdersUniform:FindFirstChild("Faction Patch"))
local helmet = soldier.model.NativeGear.Helmet
local glove = soldier.model.NativeGear["Glove Trim"]
local helmetAt, gloveAt = helmet.CFrame, glove.CFrame
Cast.cue({soldier}, "Mason", 2)
assert(helmet.CFrame ~= helmetAt and glove.CFrame ~= gloveAt, "Imported gear must follow the speaking head and arm")
for name, marker in wardrobe do
	local civilian = inspect(name, nativeFloor, nativeFacing).model
	assert(civilian:GetAttribute("TestSource") == (if name == "Mercer" then "Civilian" else "CivilianWoman"))
	assert(civilian.Head:IsA("MeshPart") and civilian.CampaignWardrobe:FindFirstChild(marker))
	assert(not civilian.CampaignWardrobe:FindFirstChild("Eye"), "Imported meshes keep their native faces")
end

local workspace = Fixture.newInstance("Workspace")
local function mirrorGeometry(actor, kind)
	local group = Fixture.newInstance("Model")
	for _, object in actor:GetDescendants() do
		if object:IsA("BasePart") then
			local authoritative = object.Parent == actor
			if kind == "combined" or (kind == "gameplay" and authoritative) or (kind == "cosmetic" and not authoritative) then
				local copy = Fixture.newInstance("Part")
				copy.CFrame = object.CFrame
				copy.Size = object.Size
				copy.Name = object.Name
				copy.Original = object
				copy.CanQuery = if kind == "cosmetic" then true else object.CanQuery
				copy.Parent = group
			end
		end
	end
	return {FilterDescendantsInstances = {group}}
end

local Vector3 = Roblox.Vector3
local stage = Roblox.Instance.new("Model")
local subjects = {
	{ name = "Mercer", appearance = "Mercer", marker = "Research badge" },
	{ name = "Witness", appearance = "Witness", marker = "Wrapped scarf" },
	{ name = "Graves", appearance = "Graves" },
	{ name = "Opposing guard", appearance = "RelaySecurity", marker = "Relay jacket patch" },
	{ name = "Opposing guard", appearance = "ExecutiveSecurity", marker = "Executive jacket patch" },
}
local guardColors = {}
local comparisons = 0
local cosmeticOnly = 0
for index, subject in subjects do
	local floor = Vector3.new(12 * index, 9, -7)
	local actor, humanoid = Actors.create(stage, subject.name, floor, subject.appearance)
	assert(actor.Parent == stage and actor.Name == subject.name and humanoid.Parent == actor)
	assert(humanoid.Health == 55 and humanoid.MaxHealth == 55 and not humanoid.RequiresNeck and not humanoid.BreakJointsOnDeath)
	local root = actor.PrimaryPart
	local head = actor:FindFirstChild("Head")
	assert(root.Name == "HumanoidRootPart")
	near((root.CFrame.Position - (floor + Vector3.new(0, 2.6, 0))).Magnitude, 0)
	near((root.Size - Vector3.new(2, 2.2, 1.2)).Magnitude, 0)
	near((head.Size - Vector3.new(1.2, 1, 1.1)).Magnitude, 0)
	near((head.CFrame.Position - (floor + Vector3.new(0, 4.2, 0))).Magnitude, 0)
	local hitboxes = 0
	for _, body in actor:GetChildren() do
		if body:IsA("BasePart") then
			hitboxes += 1
			assert(body.Anchored and body.CanQuery and body.CanTouch and not body.CanCollide and body.Transparency == 1)
			assert(body.Material == Roblox.Enum.Material.SmoothPlastic)
		end
	end
	assert(hitboxes == 6)
	local appearance = actor:FindFirstChild("GameplayAppearance")
	assert(appearance and appearance ~= actor and not appearance:FindFirstChildOfClass("Humanoid"))
	assert(appearance.Head:IsA("MeshPart"))
	if subject.marker then
		assert(appearance:FindFirstChild("CampaignWardrobe"):FindFirstChild(subject.marker))
	else
		assert(appearance:GetAttribute("OperatorId") == "operator.graves")
	end
	if subject.name == "Opposing guard" then
		assert(appearance:GetAttribute("TestSource") == (if subject.appearance == "ExecutiveSecurity" then "SoldierAlt" else "Soldier"))
		local guardColor = tostring(appearance.PrimaryPart.Color)
		assert(not guardColors[guardColor])
		guardColors[guardColor] = true
	end
	local visualHead = appearance:FindFirstChild("Head")
	assert((visualHead.CFrame.Position - head.CFrame.Position).Magnitude < 0.002)
	local visualFoot = appearance:FindFirstChild("LeftFoot")
	near(visualFoot.CFrame.Position.Y - visualFoot.Size.Y / 2, floor.Y)
	for _, detail in appearance:GetDescendants() do
		if detail:IsA("BasePart") then
			assert(detail.Anchored and not detail.CanQuery and not detail.CanTouch and not detail.CanCollide)
		end
	end

	local reference = mirrorGeometry(actor, "gameplay")
	local detailed = mirrorGeometry(actor, "combined")
	local hypothetical = mirrorGeometry(actor, "cosmetic")
	for x = -1.7, 1.7, 0.17 do
		for y = 0.25, 4.95, 0.1 do
			local origin = floor + Vector3.new(x, y, -8)
			local direction = Vector3.zAxis * 16
			local before = workspace:Raycast(origin, direction, reference)
			local after = workspace:Raycast(origin, direction, detailed)
			assert((before and before.Instance.Original) == (after and after.Instance.Original))
			if after then
				assert(after.Instance.Original.Parent == actor)
				near((after.Position - before.Position).Magnitude, 0)
			elseif workspace:Raycast(origin, direction, hypothetical) then
				cosmeticOnly += 1
			end
			comparisons += 1
		end
	end
end
bundled = true
for _, name in {"Mason", "Vega", "Graves", "Sable", "Mercer", "Witness", "Vale", "RelaySecurity", "ExecutiveSecurity"} do
	local rig = Cast.create(name, nativeFloor, nativeFacing)
	local model = rig.model
	local left, right = model.LeftFoot, model.RightFoot
	near(math.min(left.CFrame.Position.Y - left.Size.Y / 2, right.CFrame.Position.Y - right.Size.Y / 2), nativeFloor.Y)
	near(model.Head.CFrame.Position.Y - nativeFloor.Y, 4.2)
	local headMesh = if model.Head:IsA("MeshPart") then model.Head else model.Head:FindFirstChildOfClass("SpecialMesh")
	assert(headMesh and (headMesh.MeshId ~= "" or headMesh.MeshType == Roblox.Enum.MeshType.Head), name)
	local asset = model:GetAttribute("TestSource")
	if name == "Sable" or name == "ExecutiveSecurity" then
		assert(asset == "SoldierAlt", name)
	end
	if asset == "Civilian" or asset == "CivilianWoman" then
		assert(model:GetAttribute("RobloxOutfitId"), name)
		assert(model.RobloxAvatarAccessories:FindFirstChild("Roblox Hair"), name .. " is missing imported hair")
	end
	Cast.cue({rig}, name, 1)
	model:Destroy()
end

assert(cosmeticOnly > 15, "The test must cover rays that would hit a queried costume part")
print(("Campaign cast verified scene and gameplay appearances, floor/head alignment, dialogue poses, and %d unchanged gameplay rays."):format(comparisons))
