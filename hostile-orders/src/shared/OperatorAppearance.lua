local OperatorAppearance = {}

local function rgb(red, green, blue)
	return Color3.fromRGB(red, green, blue)
end

local palettes = {
	["faction.rookwell"] = {
		Trim = rgb(31, 43, 58), Plate = rgb(51, 69, 85), Trousers = rgb(58, 64, 74),
		Accent = rgb(147, 206, 235), Gloves = rgb(29, 38, 48), Default = "operator.mason",
	},
	["faction.harrow"] = {
		Trim = rgb(45, 46, 38), Plate = rgb(72, 76, 58), Trousers = rgb(64, 67, 55),
		Accent = rgb(228, 177, 100), Gloves = rgb(39, 42, 34), Default = "operator.graves",
	},
}

local appearances = {
	{"mason", "Mason", "rookwell", rgb(79, 92, 106), rgb(181, 133, 104), rgb(39, 37, 33), "Crop", true},
	{"vega", "Vega", "rookwell", rgb(45, 67, 93), rgb(157, 111, 87), rgb(33, 30, 31), "Tie", true},
	{"bishop", "Bishop", "rookwell", rgb(58, 67, 77), rgb(112, 77, 62), rgb(39, 36, 34), "Shaved", false},
	{"hale", "Hale", "rookwell", rgb(103, 110, 117), rgb(215, 164, 134), rgb(105, 50, 36), "Sweep", false},
	{"cross", "Cross", "rookwell", rgb(87, 103, 113), rgb(147, 100, 77), rgb(83, 55, 38), "Crop", false},
	{"graves", "Graves", "harrow", rgb(89, 96, 64), rgb(155, 109, 82), rgb(37, 32, 29), "Crop", true},
	{"sable", "Sable", "harrow", rgb(64, 67, 57), rgb(112, 78, 64), rgb(36, 29, 28), "Braid", false},
	{"slate", "Slate", "harrow", rgb(95, 101, 73), rgb(208, 157, 127), rgb(162, 130, 77), "Crop", true},
	{"nyx", "Nyx", "harrow", rgb(68, 80, 58), rgb(155, 115, 89), rgb(32, 30, 30), "Sweep", true},
	{"flint", "Flint", "harrow", rgb(76, 76, 63), rgb(177, 133, 103), rgb(88, 56, 42), "Beard", false},
}

local records = {}
local catalog = {}
for _, appearance in appearances do
	local id, name, faction, sleeve, skin, hair, style, headset = table.unpack(appearance)
	local operatorId = "operator." .. id
	local factionId = "faction." .. faction
	records[operatorId] = {Sleeve = sleeve, Skin = skin, Hair = hair, Style = style, Headset = headset, FactionId = factionId}
	table.insert(catalog, table.freeze({Id = operatorId, Name = name, FactionId = factionId}))
end
OperatorAppearance.Catalog = table.freeze(catalog)

local function accessory(folder, limb, name, scale, offset, color, material, rotation, shape)
	local part = Instance.new("Part")
	part.Name = name
	part.Size = limb.Size * scale
	part.CFrame = limb.CFrame * CFrame.new(limb.Size * offset) * (rotation or CFrame.identity)
	part.Color = color
	part.Material = material
	part.Shape = shape or Enum.PartType.Block
	part.Massless = true
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.CastShadow = false
	part.Parent = folder
	local weld = Instance.new("WeldConstraint")
	weld.Part0 = limb
	weld.Part1 = part
	weld.Parent = part
	return part
end

local function mark(parent, x, y, width, height, color, angle)
	local rect = Instance.new("Frame")
	rect.AnchorPoint = Vector2.new(0.5, 0.5)
	rect.Position = UDim2.fromScale(x, y)
	rect.Size = UDim2.fromScale(width, height)
	rect.BackgroundColor3 = color
	rect.BorderSizePixel = 0
	rect.Rotation = angle or 0
	rect.Parent = parent
	return rect
end

local function insignia(part, face, colors, rookwell)
	local gui = Instance.new("SurfaceGui")
	gui.Name = "FactionInsignia"
	gui.Face = face
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 160
	gui.LightInfluence = 0.18
	gui.MaxDistance = 115
	gui.Parent = part
	local glyph = mark(gui, 0.5, 0.5, 0.8, 0.84, colors.Trim)
	local accent = colors.Accent
	if rookwell then
		mark(glyph, 0.5, 0.12, 0.74, 0.06, accent)
		mark(glyph, 0.18, 0.39, 0.06, 0.55, accent)
		mark(glyph, 0.82, 0.39, 0.06, 0.55, accent)
		mark(glyph, 0.34, 0.73, 0.38, 0.055, accent, 37)
		mark(glyph, 0.66, 0.73, 0.38, 0.055, accent, -37)
		mark(glyph, 0.5, 0.51, 0.29, 0.34, accent)
		mark(glyph, 0.5, 0.64, 0.44, 0.09, accent)
		for index = -1, 1 do
			mark(glyph, 0.5 + index * 0.15, 0.33, 0.08, 0.15, accent)
		end
	else
		mark(glyph, 0.5, 0.12, 0.46, 0.055, accent)
		mark(glyph, 0.5, 0.88, 0.46, 0.055, accent)
		mark(glyph, 0.2, 0.28, 0.34, 0.055, accent, -58)
		mark(glyph, 0.81, 0.72, 0.34, 0.055, accent, -58)
		mark(glyph, 0.2, 0.72, 0.34, 0.055, accent, 58)
		mark(glyph, 0.81, 0.28, 0.34, 0.055, accent, 58)
		for index = -1, 1 do
			mark(glyph, 0.5 + index * 0.16, 0.5, 0.095, 0.45, accent, 28)
		end
	end
end

local function dressHead(folder, head, record, colors)
	local style = record.Style
	local smooth = Enum.Material.SmoothPlastic
	if style ~= "Shaved" then
		local tall = style == "Sweep" and 0.4 or 0.29
		accessory(folder, head, "Hair Crown", Vector3.new(0.9, tall, 0.9), Vector3.new(0, 0.38, 0.07),
			record.Hair, smooth, CFrame.Angles(0, 0, style == "Sweep" and -0.12 or 0), Enum.PartType.Ball)
	end
	if style == "Tie" or style == "Braid" then
		local count = style == "Braid" and 3 or 2
		for segment = 1, count do
			accessory(folder, head, "Tied Hair", Vector3.new(0.31, 0.32, 0.28),
				Vector3.new(0, 0.32 - 0.16 * segment, 0.45 + 0.035 * segment), record.Hair, smooth, nil, Enum.PartType.Ball)
		end
	elseif style == "Beard" then
		accessory(folder, head, "Beard", Vector3.new(0.55, 0.21, 0.24), Vector3.new(0, -0.35, -0.43),
			record.Hair, smooth, nil, Enum.PartType.Ball)
	end
	if record.Headset then
		for _, side in {-1, 1} do
			accessory(folder, head, "Headset Earpiece", Vector3.new(0.12, 0.33, 0.3),
				Vector3.new(0.47 * side, 0.03, 0.08), colors.Trim, smooth, nil, Enum.PartType.Ball)
		end
		accessory(folder, head, "Headset Microphone", Vector3.new(0.3, 0.068, 0.08),
			Vector3.new(0.28, -0.16, -0.43), colors.Trim, smooth, CFrame.Angles(0, 0.32, 0), Enum.PartType.Ball)
	end
end

local function dressBody(folder, character, torso, record, palette)
	local rookwell = record.FactionId == "faction.rookwell"
	local fabric = Enum.Material.Fabric
	local metal = Enum.Material.SmoothPlastic
	for _, side in {-1, 1} do
		local face = side == -1 and Enum.NormalId.Front or Enum.NormalId.Back
		accessory(folder, torso, "Field Vest", Vector3.new(0.86, 0.8, 0.17), Vector3.new(0, 0.03, 0.49 * side), palette.Trim, fabric)
		accessory(folder, torso, "Armor Panel", Vector3.new(0.72, 0.55, 0.12), Vector3.new(0, 0.02, 0.59 * side),
			palette.Plate, metal, nil, rookwell and Enum.PartType.Block or Enum.PartType.Ball)
		local patch = accessory(folder, torso, "Faction Patch", Vector3.new(side == 1 and 0.36 or 0.26, 0.31, 0.04),
			Vector3.new(side == -1 and -0.2 or 0, 0.13, 0.66 * side), palette.Trim, fabric)
		insignia(patch, face, palette, rookwell)
		for _, strap in {-1, 1} do
			accessory(folder, torso, "Shoulder Strap", Vector3.new(0.105, 0.22, 0.052),
				Vector3.new(0.29 * strap, 0.35, 0.579 * side), palette.Plate, fabric)
		end
	end
	accessory(folder, torso, "Utility Panel", Vector3.new(0.57, 0.23, 0.11),
		Vector3.new(0, -0.25, -0.6), palette.Trim, fabric)
	for _, index in {-1, 0, 1} do
		accessory(folder, torso, "Utility Panel Stitch", Vector3.new(0.026, 0.17, 0.025),
			Vector3.new(0.145 * index, -0.25, -0.665), palette.Plate, fabric)
	end
	for _, shoulder in {"Left", "Right"} do
		local limb = character:FindFirstChild(shoulder .. "UpperArm") or character:FindFirstChild(shoulder .. " Arm")
		if limb then
			local side = shoulder == "Left" and -1 or 1
			local rotation = rookwell and CFrame.Angles(0, 0, side * 0.16) or CFrame.identity
			accessory(folder, limb, "Shoulder Panel", Vector3.new(0.34, 0.33, 1.01), Vector3.new(0.4 * side, 0.25, 0),
				palette.Plate, fabric, rotation, rookwell and Enum.PartType.Block or Enum.PartType.Ball)
			accessory(folder, limb, "Faction Arm Band", Vector3.new(0.11, 0.095, 0.62), Vector3.new(0.51 * side, 0.05, 0),
				palette.Accent, fabric)
			if not rookwell then
				accessory(folder, limb, "Faction Arm Band", Vector3.new(0.11, 0.054, 0.5),
					Vector3.new(0.51 * side, -0.083, 0), palette.Accent, fabric)
			end
		end
		local leg = character:FindFirstChild(shoulder .. "LowerLeg")
		if leg then
			accessory(folder, leg, "Reinforced Knee Panel", Vector3.new(0.62, 0.26, 0.105),
				Vector3.new(0, 0.31, -0.49), palette.Trim, fabric, nil, Enum.PartType.Ball)
		end
	end
end

function OperatorAppearance.Apply(_player, character, factionShortName, operatorId, keepRigHeadwear)
	if type(factionShortName) ~= "string" then
		return nil
	end
	local faction = string.lower(factionShortName)
	local factionId = palettes[faction] and faction or "faction." .. faction
	local palette = palettes[factionId]
	local torso = character:FindFirstChild("UpperTorso") or character:FindFirstChild("Torso")
	local head = character:FindFirstChild("Head")
	if not palette or not torso or not head then
		return nil
	end
	local selectedId = type(operatorId) == "string" and string.lower(operatorId) or palette.Default
	if not records[selectedId] and records["operator." .. selectedId] then
		selectedId = "operator." .. selectedId
	end
	if not records[selectedId] or records[selectedId].FactionId ~= factionId then
		selectedId = palette.Default
	end
	local record = records[selectedId]

	local oldUniform = character:FindFirstChild("HostileOrdersUniform")
	if oldUniform then
		oldUniform:Destroy()
	end
	local colors = character:FindFirstChildOfClass("BodyColors") or Instance.new("BodyColors")
	colors.HeadColor3 = record.Skin
	colors.TorsoColor3 = record.Sleeve
	colors.LeftArmColor3 = record.Sleeve
	colors.RightArmColor3 = record.Sleeve
	colors.LeftLegColor3 = palette.Trousers
	colors.RightLegColor3 = palette.Trousers
	colors.Parent = character
	for _, side in {"Left", "Right"} do
		local hand = character:FindFirstChild(side .. "Hand")
		local foot = character:FindFirstChild(side .. "Foot")
		if hand then hand.Color = palette.Gloves end
		if foot then foot.Color = palette.Trim end
	end
	local folder = Instance.new("Folder")
	folder.Name = "HostileOrdersUniform"
	folder.Parent = character
	if not keepRigHeadwear then
		dressHead(folder, head, record, palette)
	end
	dressBody(folder, character, torso, record, palette)
	character:SetAttribute("OperatorId", selectedId)
	character:SetAttribute("UniformSleeve", record.Sleeve)
	character:SetAttribute("UniformGlove", palette.Gloves)
	return selectedId
end

local function createPreviewBody()
	local model = Instance.new("Model")
	local sizes = {
		{ "Head", Vector3.new(0.78, 0.88, 0.73), Vector3.new(0, 2.48, 0), Enum.PartType.Ball },
		{ "UpperTorso", Vector3.new(1.45, 0.94, 0.72), Vector3.new(0, 1.62, 0) },
		{ "LowerTorso", Vector3.new(1.18, 0.52, 0.68), Vector3.new(0, 0.90, 0) },
	}
	for _, side in ipairs({ -1, 1 }) do
		local name = side < 0 and "Left" or "Right"
		table.insert(sizes, { name .. "UpperArm", Vector3.new(0.42, 0.70, 0.48), Vector3.new(0.93 * side, 1.62, 0), nil, -side * 0.16 })
		table.insert(sizes, { name .. "LowerArm", Vector3.new(0.38, 0.62, 0.44), Vector3.new(1.02 * side, 1.00, -0.08), nil, -side * 0.10 })
		table.insert(sizes, { name .. "Hand", Vector3.new(0.38, 0.36, 0.40), Vector3.new(1.06 * side, 0.56, -0.10) })
		table.insert(sizes, { name .. "UpperLeg", Vector3.new(0.61, 0.82, 0.64), Vector3.new(0.32 * side, 0.27, 0) })
		table.insert(sizes, { name .. "LowerLeg", Vector3.new(0.55, 0.83, 0.60), Vector3.new(0.35 * side, -0.55, 0) })
		table.insert(sizes, { name .. "Foot", Vector3.new(0.57, 0.35, 0.76), Vector3.new(0.35 * side, -1.11, -0.09) })
	end
	for _, spec in ipairs(sizes) do
		local limb = Instance.new("Part")
		limb.Name = spec[1]
		limb.Size = spec[2]
		limb.CFrame = CFrame.new(spec[3]) * CFrame.Angles(0, 0, spec[5] or 0)
		limb.Shape = spec[4] or Enum.PartType.Block
		limb.Material = limb.Name == "Head" and Enum.Material.SmoothPlastic or Enum.Material.Fabric
		limb.Anchored = true
		limb.CanCollide = false
		limb.CanTouch = false
		limb.CanQuery = false
		limb.Parent = model
	end
	model.PrimaryPart = model:FindFirstChild("UpperTorso")
	return model
end

-- Match and menu uniforms share the same faction colors.
function OperatorAppearance.BuildPreview(factionId, operatorId, template)
	local model = if template then template:Clone() else createPreviewBody()
	model.Name = "OperatorPreview"
	local selected = OperatorAppearance.Apply(nil, model, factionId, operatorId, template ~= nil)
	if not selected then
		model:Destroy()
		return nil
	end
	local palette = palettes[records[selected].FactionId]
	local record = records[selected]
	for _, limb in ipairs(model:GetChildren()) do
		if limb:IsA("BasePart") then
			local tint = if limb.Name == "Head" then record.Skin
				elseif string.find(limb.Name, "Leg") then palette.Trousers
				elseif string.find(limb.Name, "Hand") then palette.Gloves
				elseif string.find(limb.Name, "Foot") then palette.Trim
				else record.Sleeve
			limb.Color = if template then limb.Color:Lerp(tint, 0.48) else tint
		end
	end

	local uniform = model:FindFirstChild("HostileOrdersUniform")
	if not template then
		local head = model:FindFirstChild("Head")
		local eye = rgb(32, 34, 33)
		for _, side in ipairs({ -1, 1 }) do
			accessory(uniform, head, "Eye", Vector3.new(0.082, 0.05, 0.035), Vector3.new(0.16 * side, 0.035, -0.468),
				eye, Enum.Material.SmoothPlastic, CFrame.Angles(0, -side * 0.08, 0), Enum.PartType.Ball)
			accessory(uniform, head, "Brow", Vector3.new(0.12, 0.024, 0.028), Vector3.new(0.16 * side, 0.105, -0.465),
				record.Hair, Enum.Material.SmoothPlastic, CFrame.Angles(0, 0, side * 0.13))
		end
		accessory(uniform, head, "Nose", Vector3.new(0.13, 0.19, 0.058), Vector3.new(0, -0.03, -0.49),
			record.Skin:Lerp(rgb(158, 113, 91), 0.20), Enum.Material.SmoothPlastic, nil, Enum.PartType.Ball)
		accessory(uniform, head, "Mouth", Vector3.new(0.15, 0.023, 0.026), Vector3.new(0, -0.16, -0.475),
			record.Skin:Lerp(rgb(76, 47, 43), 0.29), Enum.Material.SmoothPlastic, nil, Enum.PartType.Ball)
	end
	-- ViewportFrame omits nested surface UI, so use a small physical faction mark in this model.
	local torso = model.PrimaryPart
	for _, side in ipairs({ -1, 1 }) do
		accessory(uniform, torso, "Preview Insignia", Vector3.new(0.057, 0.20, 0.025),
			Vector3.new(-0.20 + side * 0.052, 0.13, -0.696), palette.Accent, Enum.Material.SmoothPlastic,
			CFrame.Angles(0, 0, side * 0.42))
	end
	return model
end

return OperatorAppearance
