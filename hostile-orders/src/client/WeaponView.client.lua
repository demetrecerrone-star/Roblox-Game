local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local player = Players.LocalPlayer
local shared = ReplicatedStorage:WaitForChild("HostileOrders")
local WeaponPresentation = require(shared:WaitForChild("WeaponPresentation"))
local gui = player:WaitForChild("PlayerGui"):WaitForChild("HostileOrdersHUD")

local model
local weaponId
local lastCharacter
local lastShot
local recoil = 0
local position = CFrame.new(0.64, -0.62, -1.68)
local hiddenChildren = {}
local hiddenSources = {}

local function armPart(view, name, color, size, offset)
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.Color = color
	part.Material = string.find(name, "Sleeve") and Enum.Material.Fabric or Enum.Material.SmoothPlastic
	part.CFrame = offset
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.CastShadow = false
	part.Parent = view
end

local function buildView(camera, character, id)
	local category = character:GetAttribute("WeaponCategory") or string.match(id, "^weapon%.([%w%-]+)%.") or "ar"
	local view = WeaponPresentation.Build(category, id)
	view.Name = "HostileOrdersFirstPerson"
	local sleeve = character:GetAttribute("UniformSleeve") or Color3.fromRGB(51, 69, 65)
	local glove = character:GetAttribute("UniformGlove") or Color3.fromRGB(41, 46, 44)
	local compact = category == "pistol" or category == "melee"
	armPart(view, "RightGlove", glove, Vector3.new(0.23, 0.24, 0.27), CFrame.new(0.045, -0.27, compact and 0.13 or 0.28))
	armPart(view, "RightSleeve", sleeve, Vector3.new(0.24, 0.25, 0.62), CFrame.new(0.15, -0.38, compact and 0.50 or 0.60) * CFrame.Angles(-0.42, 0.24, 0))
	if category ~= "melee" then
		armPart(view, "LeftGlove", glove, Vector3.new(0.24, 0.18, 0.25), CFrame.new(-0.05, -0.24, compact and 0.04 or -0.36))
		armPart(view, "LeftSleeve", sleeve, Vector3.new(0.245, 0.24, 0.66), CFrame.new(-0.28, -0.35, compact and 0.34 or -0.06) * CFrame.Angles(-0.30, -0.48, 0))
	end
	for _, child in ipairs(view:GetDescendants()) do
		if child:IsA("BasePart") then
			child.Anchored = true
		end
	end
	view.Parent = camera
	return view
end

local function showAvatar()
	for _, child in ipairs(hiddenChildren) do
		if child.Parent then
			child.LocalTransparencyModifier = 0
		end
	end
	table.clear(hiddenChildren)
	table.clear(hiddenSources)
end

local function hideAvatar(character)
	local uniform = character:FindFirstChild("HostileOrdersUniform")
	local worldWeapon = character:FindFirstChild("HostileOrdersWeapon")
	if hiddenSources.uniform ~= uniform or hiddenSources.weapon ~= worldWeapon then
		showAvatar()
		hiddenSources.uniform = uniform
		hiddenSources.weapon = worldWeapon
		for _, source in pairs(hiddenSources) do
			for _, child in ipairs(source:GetDescendants()) do
				if child:IsA("BasePart") then
					table.insert(hiddenChildren, child)
				end
			end
		end
	end
	for _, child in ipairs(hiddenChildren) do
		if child.Parent and child.LocalTransparencyModifier ~= 1 then
			child.LocalTransparencyModifier = 1
		end
	end
end

local function destroyView()
	if model then
		model:Destroy()
		model = nil
	end
	weaponId = nil
	lastShot = nil
	recoil = 0
end

RunService:BindToRenderStep("HostileOrdersWeaponView", Enum.RenderPriority.Camera.Value + 4, function(delta)
	local character = player.Character
	local camera = workspace.CurrentCamera
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local visible = gui:GetAttribute("GameplayVisible") == true and camera and humanoid and humanoid.Health > 0
	if not visible or lastCharacter ~= character then
		destroyView()
		showAvatar()
		lastCharacter = character
		if not visible then
			return
		end
	end
	hideAvatar(character)
	local id = character:GetAttribute("WeaponId")
	if type(id) ~= "string" or id == "" then
		destroyView()
		return
	end
	if not model or weaponId ~= id or model.Parent ~= camera then
		destroyView()
		model = buildView(camera, character, id)
		weaponId = id
		lastShot = character:GetAttribute("ShotPulse")
	end

	local reduced = gui:GetAttribute("ReducedEffects")
	local aiming = character:GetAttribute("Aiming")
	local state = character:GetAttribute("MovementState")
	local firing = character:GetAttribute("ShotPulse")
	local target = aiming and CFrame.new(0, -0.23, -1.54) or CFrame.new(0.64, -0.61, -1.66)
	if character:GetAttribute("Reloading") then
		target = CFrame.new(0.56, -0.97, -1.56) * CFrame.Angles(-0.30, 0.23, 0.26)
	elseif state == "Sprint" or state == "TacticalSprint" then
		target = CFrame.new(0.66, -0.82, -1.42) * CFrame.Angles(-0.22, 0.20, -0.29)
	end
	if firing ~= lastShot then
		lastShot = firing
		recoil = reduced and 0.022 or 0.087
	end
	recoil *= math.exp(-delta * 18)
	local move = not aiming and not reduced and math.min(1, humanoid.MoveDirection.Magnitude) or 0
	local bob = math.sin(os.clock() * 11) * 0.037 * move
	local interpolation = (character:GetAttribute("perk.ready-up") and 16.5 or 15) * (character:GetAttribute("AimScale") or 1)
	position = position:Lerp(target, 1 - math.exp(-delta * interpolation))
	model:PivotTo(camera.CFrame * position * CFrame.new(0, bob, recoil))
end)
