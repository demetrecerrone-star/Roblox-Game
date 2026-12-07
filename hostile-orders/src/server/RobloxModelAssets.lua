local Players = game:GetService("Players")
local ServerStorage = game:GetService("ServerStorage")

local Assets = {}
local civilianOutfits = {
	Civilian = 131929496,
	CivilianWoman = 131929497,
}
local bodyNames = {
	"Head", "UpperTorso", "LowerTorso",
	"LeftUpperArm", "LeftLowerArm", "LeftHand", "RightUpperArm", "RightLowerArm", "RightHand",
	"LeftUpperLeg", "LeftLowerLeg", "LeftFoot", "RightUpperLeg", "RightLowerLeg", "RightFoot",
}
local function findTemplate(name)
	local templates = ServerStorage:FindFirstChild("HostileOrdersModelTemplates")
	return templates and templates:FindFirstChild(name)
end

local civilianModels = {}
local loading = false

local function takeBody(source)
	local root = source:FindFirstChild("HumanoidRootPart")
	if not root or not root:IsA("BasePart") then
		return nil
	end
	local body = Instance.new("Model")
	for _, name in ipairs(bodyNames) do
		local original = source:FindFirstChild(name)
		if not original or not original:IsA("BasePart") then
			body:Destroy()
			return nil
		end
		local part = original:Clone()
		for _, entry in ipairs(part:GetChildren()) do
			if not (entry:IsA("SpecialMesh") or entry:IsA("SurfaceAppearance") or entry:IsA("Decal")) then
				entry:Destroy()
			else
				entry:ClearAllChildren()
			end
		end
		part.CFrame = root.CFrame:ToObjectSpace(original.CFrame)
		part.Anchored = true
		part.CanCollide = false
		part.CanTouch = false
		part.CanQuery = false
		part.Parent = body
	end
	body.PrimaryPart = body:FindFirstChild("UpperTorso")
	return body
end

local function loadCivilian(name, outfitId)
	local description = Players:GetHumanoidDescriptionFromOutfitIdAsync(outfitId)
	local ok, source = pcall(function()
		return Players:CreateHumanoidModelFromDescriptionAsync(description, Enum.HumanoidRigType.R15)
	end)
	description:Destroy()
	if not ok then
		return nil
	end
	local body = takeBody(source)
	source:Destroy()
	if body then
		body.Name = name
		body:SetAttribute("RobloxOutfitId", outfitId)
	end
	return body
end

function Assets.warm()
	if loading then
		return
	end
	loading = true
	for name, outfitId in pairs(civilianOutfits) do
		if findTemplate(name) then
			continue
		end
		task.spawn(function()
			for attempt = 1, 2 do
				local ok, body = pcall(loadCivilian, name, outfitId)
				if ok and body then
					civilianModels[name] = body
					return
				end
				if attempt == 1 then
					task.wait(3)
				end
			end
		end)
	end
end

function Assets.clone(name)
	local source = findTemplate(name) or civilianModels[name]
	return if source and source:IsA("Model") then source:Clone() else nil
end

return table.freeze(Assets)
