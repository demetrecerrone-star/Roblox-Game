local Appearance = {}

local rgb = Color3.fromRGB
local vector = Vector3.new
local fabric = Enum.Material.Fabric
local rubber = Enum.Material.SmoothPlastic
local skinSurface = Enum.Material.Plastic
local rounded = Enum.PartType.Ball
local charcoal = rgb(38, 38, 35)
local socket = rgb(57, 52, 48)
local silt = rgb(117, 110, 92)
local bone = rgb(179, 176, 150)

local avatarMounts = {
	["Track Shoulder Stripe"] = { "LeftUpperArm", vector(0, 0.03, -0.40) },
	["Right Shoulder Stripe"] = { "RightUpperArm", vector(0, 0.03, -0.40) },
	["Grimy Bandage"] = { "Head", vector(0.22, -0.17, -0.37) },
	["Cracked Riot Helmet"] = { "Head", vector(0, 0.32, 0.06) },
	["Remaining Visor"] = { "Head", vector(-0.19, 0.16, -0.42) },
	["Riot Vest Scuff"] = { "UpperTorso", vector(0.16, 0.04, -0.41) },
	["Field Plate Overlap"] = { "UpperTorso", vector(0.05, -0.14, -0.39) },
}

local outfits = {
	drifter = function(add, coat)
		add("Torso", "Torn Work Shirt", vector(0.38, 0.81, 0.19), vector(-0.284, 0.33, -0.52),
			rgb(95, 103, 83), fabric, nil, -0.25, 0.19)
		add("Torso", "Loose Lapel", vector(0.23, 0.63, 0.15), vector(0.19, 0.43, -0.529), coat:Lerp(charcoal, 0.34), fabric, nil, 0.42)
		add("Head", "Sunken Cheek", vector(0.15, 0.28, 0.10), vector(-0.358, -0.21, -0.474), rgb(109, 105, 87), skinSurface, rounded, -0.37, 0.48)
		add("Torso", "Work Pocket", vector(0.39, 0.32, 0.15), vector(0.49, 0.25, -0.51), coat:Lerp(charcoal, 0.32), fabric, nil, 0.11, -0.18)
		add("Head", "Matted Hair", vector(1.13, 0.37, 1.08), vector(-0.063, 0.41, 0.092), rgb(66, 61, 49), fabric, rounded, -0.095)
	end,
	runner = function(add, coat)
		add("Left Arm", "Track Shoulder Stripe", vector(0.22, 0.62, 0.12), vector(0.035, 0.59, -0.35),
			rgb(244, 224, 175), fabric, nil, -0.14)
		add("Right Arm", "Right Shoulder Stripe", vector(0.22, 0.62, 0.12), vector(-0.035, 0.59, -0.35),
			rgb(244, 224, 175), fabric, nil, 0.14)
		add("Torso", "Windbreaker Zip", vector(0.075, 1.63, 0.30), vector(0.02, 0.04, -0.53), charcoal, fabric, rounded, 0.09)
		add("Torso", "Dropped Hood", vector(1.13, 0.72, 0.52), vector(0, 0.63, 0.51), coat:Lerp(charcoal, 0.29), fabric, rounded)
		add("Head", "Swept Hair", vector(1.06, 0.41, 0.96), vector(0.10, 0.43, 0.08), rgb(71, 53, 41), fabric, rounded, -0.21)
	end,
	crawler = function(add, coat)
		add("Torso", "Ripped Coverall", vector(0.91, 1.41, 0.33), vector(-0.19, -0.08, -0.50),
			coat:Lerp(rgb(146, 149, 133), 0.48), fabric, rounded, -0.26)
		add("Right Leg", "Worn Kneepad", vector(0.71, 0.64, 0.29), vector(0.055, -0.08, -0.43), rgb(64, 70, 67), rubber, rounded, 0.13)
		add("Right Arm", "Loose Cuff", vector(0.69, 0.32, 0.78), vector(-0.02, -0.58, 0.02), charcoal, fabric, nil, 0.11)
		add("Head", "Grimy Bandage", vector(0.33, 0.12, 0.12), vector(0.316, -0.183, -0.487), rgb(128, 126, 112), fabric, nil, 0.23, -0.61)
	end,
	bulwark = function(add)
		local plate = rgb(88, 98, 97)
		add("Head", "Cracked Riot Helmet", vector(1.40, 0.67, 1.38), vector(-0.07, 0.38, 0.09), rgb(67, 77, 78), rubber, rounded, -0.13)
		add("Head", "Remaining Visor", vector(0.57, 0.14, 0.18), vector(-0.263, 0.245, -0.64), rgb(104, 113, 105), rubber, nil, 0.12)
		add("Left Arm", "Riot Shoulder Left", vector(0.86, 0.83, 0.96), vector(-0.08, 0.61, -0.06), plate, rubber, rounded, 0.16)
		add("Right Arm", "Riot Shoulder Right", vector(0.82, 0.76, 0.88), vector(0.07, 0.61, -0.06), plate, rubber, rounded, -0.17)
		add("Torso", "Riot Vest Scuff", vector(0.81, 0.125, 0.15), vector(0.31, 0.32, -0.765), rgb(126, 129, 107), fabric, rounded, -0.22)
	end,
	shrieker = function(add, coat)
		add("Torso", "Split Collar", vector(1.15, 0.31, 0.33), vector(-0.09, 0.76, -0.48),
			coat:Lerp(rgb(166, 156, 130), 0.51), fabric, rounded, -0.19)
		add("Torso", "Frayed Medic Badge", vector(0.41, 0.28, 0.091), vector(0.58, 0.35, -0.59), rgb(155, 143, 105), fabric, nil, 0.12)
		add("Head", "Scraggly Hair", vector(1.18, 0.52, 0.83), vector(-0.14, 0.29, 0.23), rgb(84, 78, 56), fabric, rounded, -0.30)
	end,
	hazard = function(add, coat)
		add("Head", "Torn Protective Hood", vector(1.38, 1.41, 0.78), vector(0.01, 0.06, 0.28), coat, fabric, rounded)
		add("Head", "Broken Mask Filter", vector(0.24, 0.29, 0.28), vector(0.33, -0.28, -0.50), charcoal, rubber, rounded)
		add("Torso", "Breathing Pack", vector(0.86, 1.49, 0.62), vector(0.13, 0.12, 0.64), rgb(70, 75, 60), rubber, rounded, -0.14)
		add("Torso", "Pack Harness", vector(0.19, 1.77, 0.28), vector(-0.39, 0, -0.51), charcoal, fabric, rounded, -0.16)
		add("Right Arm", "Warning Cuff", vector(0.61, 0.27, 0.73), vector(0.015, -0.35, -0.01), rgb(193, 166, 91), fabric, nil, -0.06)
	end,
	stalker = function(add, coat)
		add("Head", "Torn Cowl", vector(1.41, 1.4, 1.08), vector(-0.05, 0.13, 0.28), coat:Lerp(charcoal, 0.36), fabric, rounded, 0.13)
		add("Torso", "Cowl Drape", vector(1.14, 0.51, 0.89), vector(0, 0.83, 0.22), coat:Lerp(charcoal, 0.39), fabric, rounded)
		add("Torso", "Torn Lining", vector(0.46, 1.39, 0.32), vector(-0.31, 0.06, -0.50), rgb(112, 102, 102), fabric, rounded, 0.26)
	end,
	containment_brute = function(add)
		local plate = rgb(113, 108, 88)
		add("Torso", "Containment Collar", vector(1.71, 0.36, 1.02), vector(0, 0.99, 0.03), rgb(79, 84, 73), rubber, rounded)
		add("Left Arm", "Broken Containment Pauldron", vector(0.98, 1.02, 1.02), vector(-0.13, 0.69, -0.095), plate, rubber, rounded, 0.17)
		add("Right Arm", "Containment Splint", vector(0.73, 0.92, 0.83), vector(0.04, -0.29, -0.09), plate, rubber, nil, -0.05)
		add("Torso", "Field Plate Overlap", vector(1.29, 0.34, 0.18), vector(0.13, 0.23, -0.78), rgb(137, 124, 91), fabric, rounded, 0.085)
		add("Head", "Damaged Face Guard", vector(0.39, 0.70, 0.21), vector(-0.51, -0.17, -0.27), rgb(82, 83, 70), rubber, nil, -0.18)
	end,
}

function Appearance.open(model, joints, kind, usingAvatar)
	local head, torso = joints.Head, joints.Torso
	if not (head and torso and joints["Left Arm"] and joints["Right Arm"] and joints["Left Leg"] and joints["Right Leg"]) then
		return nil
	end
	local folder = Instance.new("Folder")
	folder.Name = "InfectedAppearance"
	local byJoint = {}
	local scale = torso.part.Size.X / 2.05
	local skin, coat = head.part.Color, torso.part.Color
	local bruised = skin:Lerp(silt, 0.42)
	local avatar = usingAvatar and model:FindFirstChild("RobloxAvatar")
	local accessories = avatar and avatar:FindFirstChild("Accessories")
	local nativeHelmet = accessories and accessories:FindFirstChild("Helmet")
	local function add(limb, name, size, offset, color, material, shape, roll, yaw)
		if avatar and name == "Sunken Cheek" or nativeHelmet and (name == "Cracked Riot Helmet" or name == "Remaining Visor") then
			return
		end
		local anchor = CFrame.new(offset * scale)
		local mount = avatar and avatarMounts[name]
		if mount then
			local surface = avatar:FindFirstChild(mount[1])
			local surfaceRest = surface and surface:GetAttribute("InfectedVisualRest")
			if not surface or not surface:IsA("BasePart") or surface:GetAttribute("InfectedVisualJoint") ~= limb or typeof(surfaceRest) ~= "CFrame" then
				return
			end
			anchor = surfaceRest * CFrame.new(surface.Size * mount[2])
		end
		local rest = anchor * CFrame.Angles(0, yaw or 0, roll or 0)
		local part = Instance.new("Part")
		part.Name = name
		part.Size = size * scale
		part.CFrame = joints[limb].part.CFrame * rest
		part.Color = color
		part.Material = material
		part.Shape = shape or Enum.PartType.Block
		part.Anchored = true
		part.CanCollide = false
		part.CanTouch = false
		part.CanQuery = false
		part.CastShadow = false
		part.Parent = folder
		byJoint[limb] = byJoint[limb] or {}
		table.insert(byJoint[limb], { part = part, rest = rest })
	end

	if avatar then
		outfits[kind](add, coat)
		folder.Parent = model
		return { folder = folder, byJoint = byJoint }
	end

	local shrieker = kind == "shrieker"
	add("Head", "Weathered Jaw", vector(0.79, 0.42, 0.80), vector(-0.024, if shrieker then -0.456 else -0.38, -0.227),
		bruised, skinSurface, rounded, -0.105)
	add("Head", "Nose Bridge", vector(0.15, 0.24, 0.13), vector(0.018, 0.015, -0.597), bruised, skinSurface, rounded, -0.04)
	add("Head", "Mouth Shadow", vector(0.45, if shrieker then 0.21 else 0.135, 0.055), vector(-0.022, -0.30, -0.569),
		socket, fabric, rounded, -0.115)
	add("Head", "Chipped Teeth", vector(0.215, 0.032, 0.028), vector(0.01, -0.278, -0.596), bone, fabric, nil, -0.115)
	add("Torso", "Neck", vector(0.59, 0.60, 0.66), vector(0.012, 1.04, -0.03), bruised, skinSurface, rounded, -0.075)
	add("Torso", "Work Belt", vector(1.76, 0.48, 0.98), vector(0.021, -0.864, 0.018), coat:Lerp(charcoal, 0.60), fabric, rounded, -0.065)
	for _, side in ipairs({ "Left", "Right" }) do
		local sign = if side == "Left" then -1 else 1
		local eyeY = 0.124 + sign * 0.025
		add("Head", "Eye Hollow " .. side, vector(0.35, 0.151, 0.077), vector(sign * 0.216, eyeY, -0.562),
			socket, fabric, rounded, sign * 0.29, sign * -0.30)
		add("Head", "Clouded Eye " .. side, vector(0.104, 0.036, 0.03), vector(sign * 0.202, eyeY - 0.008, -0.595),
			bone, fabric, rounded, sign * 0.29, sign * -0.30)
		local arm, leg = side .. " Arm", side .. " Leg"
		local shoulder = coat:Lerp(silt, if side == "Left" then 0.11 else 0.23)
		add(arm, "Shouldered Sleeve " .. side, vector(0.81, 1.15, 0.81), vector(sign * -0.095, 0.49, 0.012),
			shoulder, fabric, rounded, sign * 0.065)
		add(arm, "Jacket Cuff " .. side, vector(0.58, 0.47, 0.68), vector(sign * 0.002, -0.58, -0.012),
			shoulder:Lerp(charcoal, 0.28), fabric, rounded, sign * 0.075)
		add(arm, "Hand " .. side, vector(0.45, 0.63, 0.58), vector(sign * 0.03, -0.94, -0.096),
			bruised, skinSurface, rounded, sign * -0.085)
		add(leg, "Boot " .. side, vector(0.80, 0.48, 1.18), vector(0, -0.94, -0.168),
			charcoal, rubber, rounded, sign * 0.025)
	end
	outfits[kind](add, coat)
	folder.Parent = model
	return { folder = folder, byJoint = byJoint }
end

return Appearance
