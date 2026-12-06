local WeaponPresentation = {}

local black = Color3.fromRGB(38, 44, 48)
local graphite = Color3.fromRGB(63, 71, 76)
local slate = Color3.fromRGB(83, 100, 111)
local ash = Color3.fromRGB(124, 134, 137)
local steel = Color3.fromRGB(111, 118, 121)
local bronze = Color3.fromRGB(143, 108, 74)
local olive = Color3.fromRGB(86, 98, 75)
local sand = Color3.fromRGB(143, 125, 96)
local walnut = Color3.fromRGB(105, 73, 52)
local rubber = Color3.fromRGB(28, 34, 36)
local lens = Color3.fromRGB(104, 151, 149)
local amber = Color3.fromRGB(196, 142, 75)

local masteryFinishes = {
	bronze = { body = Color3.fromRGB(129, 89, 62), trim = Color3.fromRGB(186, 137, 89) },
	silver = { body = Color3.fromRGB(119, 132, 142), trim = Color3.fromRGB(181, 196, 204) },
	gold = { body = Color3.fromRGB(151, 120, 63), trim = Color3.fromRGB(226, 185, 100) },
	platinum = { body = Color3.fromRGB(95, 119, 130), trim = Color3.fromRGB(163, 190, 195) },
	blackout = { body = Color3.fromRGB(22, 25, 27), trim = Color3.fromRGB(50, 57, 59), matte = true },
	ash = { body = Color3.fromRGB(94, 101, 103), trim = Color3.fromRGB(158, 160, 152), matte = true },
	hazard = { body = Color3.fromRGB(91, 82, 54), trim = Color3.fromRGB(192, 143, 61) },
	containment = { body = Color3.fromRGB(61, 86, 73), trim = Color3.fromRGB(139, 163, 117), matte = true },
	aftermath = { body = Color3.fromRGB(81, 75, 85), trim = Color3.fromRGB(156, 129, 119), matte = true },
	last_stand = { body = Color3.fromRGB(48, 60, 73), trim = Color3.fromRGB(167, 142, 103) },
}
local bodyPanels = { Body = true, TubeShroud = true, Rear = true, Blade = true, AxeHead = true }
local trimPanels = { Panel = true, MakerStripe = true, ForwardGrip = true, BladeInlay = true, CuttingEdge = true }

local function paintMastery(model, camouflageId)
	if type(camouflageId) ~= "string" or camouflageId == "" then
		return
	end
	local tier = string.match(camouflageId, "^camouflage%.zombies%.([%w_]+)%.")
		or string.match(camouflageId, "^camouflage%.([%w_]+)")
	local finish = masteryFinishes[tier]
	if not finish then
		return
	end
	model:SetAttribute("CamouflageFinish", camouflageId)
	for _, part in model:GetChildren() do
		if bodyPanels[part.Name] then
			part.Color = finish.body
			part.Material = if finish.matte then Enum.Material.SmoothPlastic else Enum.Material.Metal
		elseif trimPanels[part.Name] then
			part.Color = finish.trim
		end
	end
end

-- Dimensions describe the silhouette of a stylized Roblox prop in camera space.
local function profile(finish, trim, length, width, depth, style)
	return { finish = finish, trim = trim, length = length, width = width, depth = depth, style = style }
end

local profiles = {
	ar = {
		profile(black, steel, 1.18, 0.27, 0.32, "Angular"),
		profile(graphite, ash, 0.98, 0.24, 0.29, "Compact"),
		profile(graphite, bronze, 1.24, 0.35, 0.38, "Heavy"),
		profile(sand, graphite, 1.14, 0.30, 0.34, "Squared"),
		profile(black, slate, 1.40, 0.255, 0.30, "Precision"),
	},
	smg = {
		profile(black, steel, 0.94, 0.25, 0.29, "Compact"),
		profile(slate, graphite, 0.87, 0.21, 0.28, "Narrow"),
		profile(graphite, black, 0.94, 0.34, 0.35, "Heavy"),
		profile(ash, graphite, 0.76, 0.24, 0.25, "Light"),
		profile(black, slate, 1.06, 0.33, 0.32, "Wide"),
	},
	shotgun = {
		profile(black, walnut, 1.35, 0.32, 0.31, "Timber"),
		profile(graphite, steel, 1.07, 0.36, 0.35, "Compact"),
		profile(black, walnut, 1.37, 0.31, 0.27, "Twin"),
		profile(black, slate, 1.21, 0.39, 0.38, "Heavy"),
		profile(steel, graphite, 1.58, 0.31, 0.28, "Precision"),
	},
	lmg = {
		profile(black, steel, 1.44, 0.37, 0.40, "Wide"),
		profile(graphite, bronze, 1.58, 0.41, 0.43, "Heavy"),
		profile(black, graphite, 1.50, 0.37, 0.39, "Angular"),
		profile(olive, graphite, 1.22, 0.30, 0.34, "Light"),
		profile(graphite, slate, 1.65, 0.46, 0.47, "Drum"),
	},
	marksman = {
		profile(steel, graphite, 1.37, 0.29, 0.30, "Precision"),
		profile(sand, graphite, 1.28, 0.26, 0.29, "Narrow"),
		profile(black, steel, 1.47, 0.34, 0.35, "Heavy"),
		profile(olive, graphite, 1.11, 0.28, 0.31, "Compact"),
		profile(slate, ash, 1.64, 0.28, 0.30, "Precision"),
	},
	sniper = {
		profile(black, graphite, 1.54, 0.28, 0.34, "Precision"),
		profile(ash, graphite, 1.41, 0.24, 0.28, "Light"),
		profile(black, bronze, 1.73, 0.39, 0.41, "Heavy"),
		profile(graphite, slate, 1.59, 0.30, 0.33, "Angular"),
		profile(slate, steel, 1.91, 0.33, 0.35, "Precision"),
	},
	pistol = {
		profile(black, graphite, 0.62, 0.23, 0.24, "Compact"),
		profile(ash, graphite, 0.58, 0.19, 0.22, "Narrow"),
		profile(steel, black, 0.68, 0.27, 0.29, "Drum"),
		profile(graphite, ash, 0.65, 0.25, 0.27, "Squared"),
		profile(black, steel, 0.80, 0.29, 0.30, "Heavy"),
	},
	launcher = {
		profile(olive, graphite, 1.50, 0.43, 0.42, "Tube"),
		profile(steel, black, 1.05, 0.46, 0.49, "Drum"),
		profile(sand, graphite, 1.62, 0.52, 0.49, "Squared"),
		profile(black, slate, 1.54, 0.33, 0.33, "Tube"),
		profile(graphite, ash, 1.45, 0.52, 0.36, "Twin"),
	},
	melee = {
		profile(black, steel, 0.68, 0.15, 0.17, "Knife"),
		profile(graphite, ash, 0.76, 0.11, 0.13, "Dagger"),
		profile(graphite, black, 0.64, 0.19, 0.23, "Axe"),
		profile(olive, steel, 0.97, 0.22, 0.20, "Machete"),
		profile(black, amber, 0.75, 0.16, 0.17, "Engraved"),
	},
}

local function addPart(model, name, size, frame, color, form)
	local part = Instance.new(form == "Wedge" and "WedgePart" or "Part")
	part.Name = name
	part.Size = size
	part.CFrame = frame
	part.Color = color
	part.Material = color == rubber and Enum.Material.SmoothPlastic or Enum.Material.Metal
	if form == "Cylinder" then
		part.Shape = Enum.PartType.Cylinder
	end
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.Massless = true
	part.CastShadow = false
	part.Parent = model
	if model.PrimaryPart then
		local weld = Instance.new("WeldConstraint")
		weld.Part0 = model.PrimaryPart
		weld.Part1 = part
		weld.Parent = part
	end
	return part
end

local function box(model, name, size, position, color, form)
	return addPart(model, name, size, CFrame.new(position), color, form)
end

local function cylinder(model, name, diameter, length, position, color)
	return addPart(model, name, Vector3.new(length, diameter, diameter),
		CFrame.new(position) * CFrame.Angles(0, math.pi * 0.5, 0), color, "Cylinder")
end

local function marker(root, name, position)
	local attachment = Instance.new("Attachment")
	attachment.Name = name
	attachment.Position = position
	attachment.Parent = root
	return attachment
end

local function buildBlade(model, design)
	local width, length, depth = design.width, design.length, design.depth
	local grip = Vector3.new(0, -0.03, 0.12)
	model.PrimaryPart = box(model, "Grip", Vector3.new(0.14, 0.15, design.style == "Axe" and 0.83 or 0.41), Vector3.zero, rubber)
	box(model, "Guard", Vector3.new(width * 1.32, 0.12, 0.09), Vector3.new(0, 0, -0.20), design.finish)
	if design.style == "Axe" then
		addPart(model, "AxeHead", Vector3.new(0.62, depth, 0.36), CFrame.new(-0.10, 0, -0.42), design.finish, "Wedge")
		box(model, "CuttingEdge", Vector3.new(0.045, depth + 0.02, 0.32), Vector3.new(-0.39, 0, -0.42), design.trim)
	else
		box(model, "Blade", Vector3.new(width, 0.070, length * 0.72), Vector3.new(0, 0, -0.20 - length * 0.36), design.trim)
		addPart(model, "BladePoint", Vector3.new(width, 0.07, length * 0.28),
			CFrame.new(0, 0, -0.20 - length * 0.86) * CFrame.Angles(0, 0, math.pi), design.trim, "Wedge")
		local inlay = design.style == "Engraved" and amber or design.finish
		box(model, "BladeInlay", Vector3.new(width * 0.20, 0.072, length * 0.62), Vector3.new(0, 0, -0.26 - length * 0.30), inlay)
	end
	marker(model.PrimaryPart, "Muzzle", Vector3.new(0, 0, -0.20 - length))
	marker(model.PrimaryPart, "GripRight", grip)
	marker(model.PrimaryPart, "AimReference", Vector3.zero)
end

local function fitAddon(model, category, index, design)
	local width, depth, length = design.width, design.depth, design.length
	local finish = index == 4 and design.trim or graphite
	if category == "optics" then
		local rise = depth * 0.5 + 0.11 + index * 0.019
		local shape = if index <= 2 then "Block" else "Tube"
		local pos = Vector3.new(0, rise, length * 0.08)
		if shape == "Tube" then
			cylinder(model, "AttachmentOptics", width * 0.81, 0.29 + 0.055 * index, pos, finish)
		else
			box(model, "AttachmentOptics", Vector3.new(width * 0.73, 0.12 + 0.025 * index, 0.22), pos, finish)
		end
		local glass = box(model, "OpticLens", Vector3.new(width * 0.53, 0.075, 0.024),
			pos + Vector3.new(0, 0, 0.12 + math.max(0, index - 2) * 0.04), lens)
		glass.Transparency = 0.45
		model.PrimaryPart:FindFirstChild("AimReference").Position = Vector3.new(0, rise, pos.Z)
		model:FindFirstChild("Sight"):Destroy()
	elseif category == "muzzles" then
		local muzzle = model.PrimaryPart:FindFirstChild("Muzzle")
		local extension = 0.08 + 0.052 * index
		cylinder(model, "AttachmentMuzzle", width * (0.54 + 0.045 * index), extension,
			muzzle.Position - Vector3.new(0, 0, extension * 0.5 - 0.016), finish)
		muzzle.Position -= Vector3.new(0, 0, extension)
	elseif category == "barrels" then
		box(model, "AttachmentBarrel", Vector3.new(width * 0.73, depth * 0.42, 0.22 + index * 0.063),
			Vector3.new(0, -0.024, -length * 0.53), finish)
	elseif category == "underbarrels" then
		box(model, "AttachmentUnderbarrel", Vector3.new(width * 0.55, 0.12 + index * 0.029, 0.16 + index * 0.035),
			Vector3.new(0, -depth * 0.5 - 0.07, -length * 0.31), finish)
	elseif category == "magazines" then
		local panel = model:FindFirstChild("ReloadPart")
		if panel then
			panel.Size *= Vector3.new(1 + index * 0.025, 1 + index * 0.075, 1 + index * 0.035)
			panel.Color = finish
		end
	elseif category == "stocks" then
		box(model, "AttachmentStock", Vector3.new(width * 0.86, depth * 0.66, 0.20 + index * 0.038),
			Vector3.new(0, -0.02, length * 0.5 + 0.16), finish)
	elseif category == "rear-grips" then
		box(model, "AttachmentRearGrip", Vector3.new(width * 0.84, 0.13 + index * 0.016, 0.23),
			Vector3.new(0, -depth * 0.5 - 0.11, length * 0.16), finish)
	elseif category == "lasers" then
		local position = Vector3.new(width * 0.54, depth * 0.06, -length * 0.35)
		box(model, "AttachmentLaser", Vector3.new(0.08 + index * 0.009, 0.075, 0.20), position, finish)
		box(model, "Indicator", Vector3.new(0.018, 0.035, 0.04), position + Vector3.new(0.051, 0, -0.035), index % 2 == 0 and lens or amber)
	end
end

function WeaponPresentation.DecodeAttachments(encoded)
	local items = {}
	if type(encoded) ~= "string" or #encoded > 256 then
		return items
	end
	for item in string.gmatch(encoded, "[^,]+") do
		table.insert(items, item)
		if #items == 5 then
			break
		end
	end
	return items
end

function WeaponPresentation.Build(category, weaponId, attachmentIds, camouflageId)
	if type(attachmentIds) == "string" and camouflageId == nil then
		camouflageId, attachmentIds = attachmentIds, nil
	end
	local variant = math.clamp(tonumber(string.match(weaponId, "(%d+)$")) or 1, 1, 5)
	local design = (profiles[category] or profiles.ar)[variant]
	local model = Instance.new("Model")
	model.Name = "HostileOrdersWeapon"
	model:SetAttribute("PresentationStyle", design.style)
	if category == "melee" then
		buildBlade(model, design)
		paintMastery(model, camouflageId)
		return model
	end

	local length, width, depth = design.length, design.width, design.depth
	local finish, trim, style = design.finish, design.trim, design.style
	local compact = category == "pistol"
	local shoulderHeld = not compact and category ~= "launcher"
	local tube = style == "Tube"
	model.PrimaryPart = box(model, "Body", Vector3.new(width, depth, length), Vector3.zero, finish)
	if tube then
		model.PrimaryPart.Transparency = 1
		cylinder(model, "TubeShroud", depth, length, Vector3.zero, finish)
	end
	local right = Vector3.new(0.035, -depth * 0.5 - 0.085, length * 0.19)
	local left = Vector3.new(-width * 0.40, -depth * 0.30, -length * 0.34)
	marker(model.PrimaryPart, "GripRight", right)
	marker(model.PrimaryPart, "GripLeft", left)
	marker(model.PrimaryPart, "AimReference", Vector3.new(0, depth * 0.5 + 0.055, -length * 0.42))
	local frontLength = (category == "sniper" or category == "shotgun") and 0.43 or (compact and 0.11 or 0.26)
	local frontDepth = tube and depth * 1.10 or math.min(depth, width) * 0.62
	local front = Vector3.new(0, 0.043, -length * 0.5 - frontLength * 0.5 + 0.01)
	marker(model.PrimaryPart, "Muzzle", front - Vector3.new(0, 0, frontLength * 0.5))
	if style == "Twin" then
		local gap = width * 0.29
		cylinder(model, "FrontLeft", frontDepth * 0.79, frontLength, front - Vector3.new(gap, 0, 0), trim)
		cylinder(model, "FrontRight", frontDepth * 0.79, frontLength, front + Vector3.new(gap, 0, 0), trim)
	elseif tube or category == "sniper" or category == "shotgun" then
		cylinder(model, "Front", frontDepth, frontLength, front, trim)
	else
		box(model, "Front", Vector3.new(frontDepth, frontDepth, frontLength), front, rubber)
	end
	addPart(model, "Grip", Vector3.new(width * 0.70, 0.31, 0.23), CFrame.new(right) * CFrame.Angles(-0.28, 0, 0), rubber)
	box(model, "Top", Vector3.new(width * 0.64, 0.069, length * 0.64), Vector3.new(0, depth * 0.5 + 0.01, 0), rubber)
	local panelSize = Vector3.new(width * 1.025, depth * 0.40, length * (style == "Angular" and 0.57 or 0.52))
	box(model, "Panel", panelSize, Vector3.new(0, 0.005, length * 0.05), trim, style == "Angular" and "Wedge" or nil)
	box(model, "MakerStripe", Vector3.new(width * 1.04, 0.025 + variant * 0.008, length * 0.16),
		Vector3.new(0, 0.027, -length * 0.11), category == "lmg" and bronze or trim:Lerp(ash, 0.24))
	if shoulderHeld then
		local extension = style == "Compact" and 0.24 or 0.38
		box(model, "Rear", Vector3.new(width * 0.82, depth * 0.75, extension),
			Vector3.new(0, -0.05, length * 0.5 + extension * 0.35), style == "Timber" and walnut or rubber)
		box(model, "ForwardGrip", Vector3.new(width * 0.83, 0.13, length * 0.35),
			Vector3.new(0, -depth * 0.44, -length * 0.32), style == "Timber" and walnut or trim)
	end
	if style == "Drum" then
		cylinder(model, "ReloadPart", math.max(width, 0.27), length * 0.24, Vector3.new(0, -depth * 0.29, length * 0.16), trim)
	else
		local feedOffset = if compact then length * 0.19 else -length * 0.04
		box(model, "ReloadPart", Vector3.new(width * 0.73, depth * (category == "lmg" and 0.71 or 0.52), length * 0.23),
			Vector3.new(0, -depth * 0.58, feedOffset), rubber)
	end
	if category == "sniper" or category == "marksman" then
		local opticY = depth * 0.5 + 0.12
		cylinder(model, "Sight", width * 0.73, category == "sniper" and 0.44 or 0.32, Vector3.new(0, opticY, length * 0.16), rubber)
		model.PrimaryPart:FindFirstChild("AimReference").Position = Vector3.new(0, opticY, 0)
	else
		box(model, "Sight", Vector3.new(width * 0.42, 0.076, 0.10),
			model.PrimaryPart:FindFirstChild("AimReference").Position, trim)
	end

	local fitted = {}
	local fittedCount = 0
	for _, attachmentId in ipairs(attachmentIds or {}) do
		local family, appearance = string.match(attachmentId, "^attachment%.([%w%-]+)%.(%d+)$")
		local index = tonumber(appearance)
		if family and index and index >= 1 and index <= 5 and not fitted[family] then
			fitted[family] = true
			fitAddon(model, family, index, design)
			fittedCount += 1
			if fittedCount == 5 then
				break
			end
		end
	end
	paintMastery(model, camouflageId)
	return model
end

local equipmentLooks = {
	["equipment.frag"] = { shape = "Ball", size = Vector3.new(0.29, 0.29, 0.29), finish = olive, trim = ash },
	["equipment.sticky"] = { shape = "Block", size = Vector3.new(0.32, 0.21, 0.23), finish = graphite, trim = amber },
	["equipment.proximity-mine"] = { shape = "Block", size = Vector3.new(0.69, 0.15, 0.47), finish = black, trim = amber },
	["equipment.incendiary"] = { shape = "Cylinder", size = Vector3.new(0.34, 0.24, 0.24), finish = bronze, trim = amber },
	["equipment.flashbang"] = { shape = "Cylinder", size = Vector3.new(0.36, 0.20, 0.20), finish = ash, trim = slate },
	["equipment.smoke"] = { shape = "Cylinder", size = Vector3.new(0.32, 0.27, 0.27), finish = graphite, trim = ash },
	["equipment.stun"] = { shape = "Cylinder", size = Vector3.new(0.41, 0.19, 0.19), finish = slate, trim = lens },
	["equipment.decoy"] = { shape = "Block", size = Vector3.new(0.27, 0.14, 0.30), finish = graphite, trim = amber },
	["equipment.stim"] = { shape = "Block", size = Vector3.new(0.13, 0.14, 0.31), finish = ash, trim = lens },
}

function WeaponPresentation.BuildEquipment(id)
	if id == "equipment.throwing-knife" then
		return WeaponPresentation.Build("melee", "weapon.melee.02")
	end
	local design = equipmentLooks[id]
	if not design then
		return nil
	end
	local model = Instance.new("Model")
	model.Name = "HostileOrdersEquipmentProp"
	local body = box(model, "Case", design.size, Vector3.zero, design.finish, design.shape)
	if design.shape == "Ball" then
		body.Shape = Enum.PartType.Ball
	end
	model.PrimaryPart = body
	box(model, "Panel", Vector3.new(design.size.X * 0.78, 0.035, design.size.Z * 0.56),
		Vector3.new(0, design.size.Y * 0.47, 0), design.trim)
	box(model, "Edge", Vector3.new(design.size.X * 0.63, design.size.Y * 0.43, 0.04),
		Vector3.new(0, 0, -design.size.Z * 0.47), rubber)
	return model
end

return WeaponPresentation
