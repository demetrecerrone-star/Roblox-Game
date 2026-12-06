local fs = require("@lune/fs")
local Roblox = require("@lune/roblox")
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
	script = {Parent = {OperatorService = "OperatorService"}},
	require = function(name) assert(name == "OperatorService") return Operators end,
	TweenInfo = {new = function(seconds) return seconds end},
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
	assert(parts >= 23 and parts <= 70)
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
print("Campaign cast verified all ten operator uniforms, three civilian wardrobes, complete scene coverage, floor/head alignment, and dialogue poses.")
