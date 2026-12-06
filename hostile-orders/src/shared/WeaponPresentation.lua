local WeaponPresentation = {}

local sizes = {
	ar = Vector3.new(0.26, 0.35, 1.48),
	smg = Vector3.new(0.29, 0.34, 1.16),
	shotgun = Vector3.new(0.32, 0.29, 1.66),
	lmg = Vector3.new(0.38, 0.39, 1.82),
	marksman = Vector3.new(0.27, 0.30, 1.72),
	sniper = Vector3.new(0.29, 0.32, 2.05),
	pistol = Vector3.new(0.23, 0.28, 0.78),
	launcher = Vector3.new(0.49, 0.49, 1.9),
	melee = Vector3.new(0.14, 0.21, 0.47),
}
local colors = {
	Color3.fromRGB(72, 83, 89),
	Color3.fromRGB(113, 104, 82),
	Color3.fromRGB(77, 91, 78),
	Color3.fromRGB(72, 75, 90),
	Color3.fromRGB(105, 86, 69),
}
local accent = Color3.fromRGB(137, 151, 150)
local rubber = Color3.fromRGB(35, 41, 45)

local function addPart(model, name, size, at, color, material)
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.CFrame = at
	part.Color = color
	part.Material = material or Enum.Material.Metal
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.Massless = true
	part.CastShadow = false
	part.Parent = model
	local root = model.PrimaryPart
	if root then
		local weld = Instance.new("WeldConstraint")
		weld.Part0 = root
		weld.Part1 = part
		weld.Parent = part
	end
	return part
end

function WeaponPresentation.Build(category, weaponId)
	local variant = math.clamp(tonumber(string.match(weaponId, "(%d+)$")) or 1, 1, #colors)
	local finish = colors[variant]
	local dimensions = sizes[category] or sizes.ar
	local width, height = dimensions.X, dimensions.Y
	local length = dimensions.Z * (1 + (variant - 3) * 0.025)
	local model = Instance.new("Model")
	model.Name = "HostileOrdersWeapon"
	model.PrimaryPart = addPart(model, "Body", Vector3.new(width, height, length), CFrame.identity, finish)
	local marker = Instance.new("Attachment")
	marker.Name = "Muzzle"
	marker.Position = Vector3.new(0, 0.035, -length * 0.5 - 0.32)
	marker.Parent = model.PrimaryPart

	if category == "melee" then
		addPart(model, "Handle", Vector3.new(width * 1.2, height * 0.95, 0.34),
			CFrame.new(0, 0, 0.14), rubber, Enum.Material.SmoothPlastic)
		addPart(model, "Guard", Vector3.new(0.27, height * 1.28, 0.07), CFrame.new(0, 0, -0.16), finish)
		addPart(model, "FictionalBlade", Vector3.new(0.07, height * 0.76, 0.61 + variant * 0.035),
			CFrame.new(0, 0, -0.47), accent)
	else
		local compact = category == "pistol"
		local grip = compact and 0.29 or 0.33
		addPart(model, "Grip", Vector3.new(width * 0.88, grip, 0.24),
			CFrame.new(0, -height * 0.5 - grip * 0.28, length * 0.18) * CFrame.Angles(-0.27, 0, 0),
			rubber, Enum.Material.SmoothPlastic)
		addPart(model, "Front", Vector3.new(width * 0.58, height * 0.51, 0.36),
			CFrame.new(0, 0.035, -length * 0.5 - 0.16), rubber)
		addPart(model, "Top", Vector3.new(width * 0.74, 0.062, length * 0.77),
			CFrame.new(0, height * 0.51, -length * 0.065), rubber)
		addPart(model, "Panel", Vector3.new(width * 1.025, height * 0.42, length * 0.55),
			CFrame.new(0, 0.017, -length * 0.055), finish:Lerp(accent, 0.26))
		if compact then
			addPart(model, "Sight", Vector3.new(width * 0.33, 0.07, 0.10),
				CFrame.new(0, height * 0.51 + 0.037, -length * 0.36), accent)
		else
			addPart(model, "Rear", Vector3.new(width * 0.91, height * 0.87, 0.42),
				CFrame.new(0, -0.027, length * 0.5 + 0.13), rubber)
			addPart(model, "Lower", Vector3.new(width * 0.75, height * 0.43, length * 0.44),
				CFrame.new(0, -height * 0.52, -length * 0.27), rubber)
			if category == "sniper" or category == "marksman" then
				addPart(model, "Optic", Vector3.new(width * 0.87, 0.17, 0.45),
					CFrame.new(0, height * 0.5 + 0.1, length * 0.12), rubber)
			elseif category ~= "launcher" then
				addPart(model, "Sight", Vector3.new(width * 0.42, 0.1, 0.10),
					CFrame.new(0, height * 0.51 + 0.060, -length * 0.37), accent)
			end
			if category == "ar" or category == "smg" or category == "lmg" then
				addPart(model, "Magazine", Vector3.new(width * 0.81, height * 0.74, 0.32 + variant * 0.018),
					CFrame.new(0, -height * 0.62, -length * 0.06) * CFrame.Angles(0.12, 0, 0), rubber)
			end
		end
	end
	return model
end

return WeaponPresentation
