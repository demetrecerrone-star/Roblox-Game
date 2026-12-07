local TweenService = game:GetService("TweenService")
local Operators = require(script.Parent.OperatorService)
local Assets = require(script.Parent.RobloxModelAssets)

local Cast = {}
local rgb = Color3.fromRGB
local fabric = Enum.Material.Fabric
local smooth = Enum.Material.SmoothPlastic
local actingTime = TweenInfo.new(0.3, Enum.EasingStyle.Sine, Enum.EasingDirection.Out)
local cameraHeadHeight = 4.2

local operatorsByName = {}
for _, identity in Operators.Catalog do
	operatorsByName[identity.Name] = identity
end

local wardrobes = {
	Mercer = {
		skin = rgb(172, 123, 98), hair = rgb(70, 62, 59), coat = rgb(173, 190, 194),
		shirt = rgb(73, 105, 112), trousers = rgb(62, 76, 82), shoes = rgb(43, 50, 54),
	},
	Witness = {
		skin = rgb(115, 77, 63), hair = rgb(55, 35, 29), coat = rgb(179, 134, 79),
		shirt = rgb(77, 111, 111), trousers = rgb(76, 71, 66), shoes = rgb(50, 44, 39), body = "CivilianWoman",
	},
	Vale = {
		skin = rgb(216, 165, 136), hair = rgb(131, 118, 113), coat = rgb(54, 49, 66),
		shirt = rgb(165, 168, 175), trousers = rgb(45, 42, 51), shoes = rgb(31, 29, 34), body = "CivilianWoman",
	},
	RelaySecurity = {
		skin = rgb(155, 111, 90), hair = rgb(49, 41, 40), coat = rgb(63, 73, 79),
		shirt = rgb(132, 102, 89), trousers = rgb(61, 64, 70), shoes = rgb(38, 42, 49),
		guard = true, trim = rgb(175, 111, 86), crest = "Relay jacket patch",
	},
	ExecutiveSecurity = {
		skin = rgb(194, 143, 112), hair = rgb(65, 52, 46), coat = rgb(59, 53, 66),
		shirt = rgb(109, 82, 95), trousers = rgb(52, 50, 62), shoes = rgb(34, 33, 42),
		guard = true, trim = rgb(204, 152, 132), crest = "Executive jacket patch",
	},
}

local function part(parent, name, frame, size, color, material, options)
	local object = Instance.new("Part")
	object.Name = name
	object.Size = size
	object.CFrame = frame
	object.Color = color
	object.Material = material
	object.Anchored = true
	object.CanCollide = false
	object.CanTouch = false
	object.CanQuery = false
	object.Shape = if options and options.round then Enum.PartType.Ball else Enum.PartType.Block
	if options and options.roll then
		object.CFrame *= CFrame.Angles(0, 0, options.roll)
	end
	object.Parent = parent
	return object
end

local function tailoring(model, name, style, native)
	local torso = Vector3.new(0, 1.62, 0)
	local torsoPart, head = model:FindFirstChild("UpperTorso"), model:FindFirstChild("Head")
	local torsoScale = torsoPart.Size / Vector3.new(1.38, 0.96, 0.7)
	local headScale = head.Size / Vector3.new(0.78, 0.88, 0.73)
	local clothing = Instance.new("Folder")
	clothing.Name = "CampaignWardrobe"
	clothing.Parent = model
	local function trim(label, position, size, color, options)
		part(clothing, label, torsoPart.CFrame * CFrame.new((position - torso) * torsoScale), size * torsoScale, color, fabric, options)
	end
	local function feature(label, position, size, color, options)
		local object = part(clothing, label, head.CFrame * CFrame.new(position * headScale), size * headScale, color, smooth, options)
		object:SetAttribute("HeadFeature", true)
	end

	if not native then
		feature("Hair cap", Vector3.new(0, 0.31, 0.09), Vector3.new(0.77, 0.36, 0.72), style.hair, {round = true})
		feature("Hair part", Vector3.new(0.16, 0.2, -0.16), Vector3.new(0.43, 0.23, 0.52), style.hair, {round = true, roll = 0.24})
		for _, sign in {-1, 1} do
			feature("Eye", Vector3.new(sign * 0.134, 0.03, -0.341), Vector3.new(0.075, 0.042, 0.032),
				rgb(40, 37, 36), {round = true})
			feature("Brow", Vector3.new(sign * 0.137, 0.093, -0.34), Vector3.new(0.099, 0.026, 0.029),
				style.hair, {roll = sign * 0.12})
		end
		feature("Mouth", Vector3.new(0, -0.139, -0.344), Vector3.new(0.14, 0.025, 0.026),
			style.skin:Lerp(rgb(83, 48, 44), 0.36), {round = true})
	end

	if name == "Mercer" then
		for _, sign in {-1, 1} do
			trim("Lab coat front", torso + Vector3.new(sign * 0.43, -0.61, -0.31),
				Vector3.new(0.48, 1.34, 0.19), style.coat)
			trim("Coat lapel", torso + Vector3.new(sign * 0.26, 0.16, -0.382), Vector3.new(0.21, 0.44, 0.05),
				style.coat:Lerp(rgb(232, 242, 241), 0.51), {roll = sign * 0.37})
			for _, offset in {-0.055, 0.055} do
				feature("Glasses frame", Vector3.new(sign * 0.138, 0.031 + offset, -0.375), Vector3.new(0.205, 0.02, 0.038),
					rgb(61, 76, 84))
			end
		end
		feature("Glasses bridge", Vector3.new(0, 0.038, -0.379), Vector3.new(0.075, 0.023, 0.033), rgb(61, 76, 84))
		trim("Research badge", torso + Vector3.new(-0.47, 0.1, -0.426),
			Vector3.new(0.14, 0.24, 0.046), rgb(234, 238, 228))
	elseif name == "Vale" then
		for _, sign in {-1, 1} do
			trim("Suit lapel", torso + Vector3.new(sign * 0.26, 0.18, -0.376), Vector3.new(0.235, 0.49, 0.054),
				rgb(82, 69, 87), {roll = sign * 0.29})
			for _, y in {-0.12, -0.31} do
				trim("Suit button", torso + Vector3.new(sign * 0.17, y, -0.421), Vector3.new(0.059, 0.059, 0.04),
					rgb(143, 128, 141), {round = true})
			end
		end
		trim("Silk tie", torso + Vector3.new(0, 0.17, -0.423), Vector3.new(0.105, 0.47, 0.054), rgb(153, 93, 104))
		trim("Pocket square", torso + Vector3.new(-0.39, 0.13, -0.416), Vector3.new(0.215, 0.073, 0.04), rgb(224, 198, 190))
	elseif style.guard and native then
		trim(style.crest, torso + Vector3.new(-0.39, 0.12, -0.435), Vector3.new(0.22, 0.105, 0.046), style.trim)
	elseif style.guard then
		feature("Cap shell", Vector3.new(0, 0.335, 0.05), Vector3.new(0.86, 0.35, 0.78), style.coat, {round = true})
		feature("Cap brim", Vector3.new(0, 0.275, -0.27), Vector3.new(0.68, 0.075, 0.43), style.shoes, {round = true})
		trim("Security jacket front", torso + Vector3.new(0, -0.06, -0.339),
			Vector3.new(1.13, 0.74, 0.13), style.shirt)
		trim("Zip piping", torso + Vector3.new(0, -0.04, -0.412),
			Vector3.new(0.046, 0.69, 0.035), style.shoes)
		for _, sign in {-1, 1} do
			trim("Jacket collar", torso + Vector3.new(sign * 0.285, 0.29, -0.37),
				Vector3.new(0.34, 0.11, 0.058), style.shoes, {roll = sign * 0.17})
			trim("Utility pocket", torso + Vector3.new(sign * 0.34, -0.21, -0.422),
				Vector3.new(0.28, 0.19, 0.074), style.coat)
		end
		trim(style.crest, torso + Vector3.new(-0.39, 0.12, -0.435), Vector3.new(0.22, 0.105, 0.046), style.trim)
	else
		trim("Wrapped scarf", torso + Vector3.new(0, 0.37, -0.32), Vector3.new(0.85, 0.21, 0.26), style.shirt)
		trim("Scarf tail", torso + Vector3.new(0.16, 0.1, -0.399), Vector3.new(0.21, 0.48, 0.08), style.shirt, {roll = 0.2})
		for _, sign in {-1, 1} do
			trim("Cardigan pocket", torso + Vector3.new(sign * 0.39, -0.23, -0.366),
				Vector3.new(0.32, 0.23, 0.066), style.coat:Lerp(rgb(97, 72, 50), 0.28))
		end
	end
end

local function makeWardrobeRig(name)
	local style = wardrobes[name] or wardrobes.Witness
	local model = Instance.new("Model")
	local function limb(label, x, y, z, width, height, depth, color, isHead)
		return part(model, label, CFrame.new(x, y, z), Vector3.new(width, height, depth), color,
			if isHead then smooth else fabric, if isHead then {round = true} else nil)
	end

	limb("Head", 0, 2.48, 0, 0.78, 0.88, 0.73, style.skin, true)
	model.PrimaryPart = limb("UpperTorso", 0, 1.62, 0, 1.38, 0.96, 0.7, style.coat)
	limb("LowerTorso", 0, 0.9, 0, 1.11, 0.51, 0.65, style.trousers)
	for _, sign in {-1, 1} do
		local side = if sign == -1 then "Left" else "Right"
		limb(side .. "UpperArm", 0.88 * sign, 1.62, 0, 0.4, 0.7, 0.46, style.coat)
		limb(side .. "LowerArm", 0.92 * sign, 1.01, -0.03, 0.36, 0.57, 0.4, style.coat)
		limb(side .. "Hand", 0.94 * sign, 0.59, -0.05, 0.33, 0.33, 0.36, style.skin)
		limb(side .. "UpperLeg", 0.31 * sign, 0.27, 0, 0.54, 0.82, 0.58, style.trousers)
		limb(side .. "LowerLeg", 0.32 * sign, -0.55, 0, 0.49, 0.83, 0.55, style.trousers)
		limb(side .. "Foot", 0.32 * sign, -1.11, -0.1, 0.51, 0.35, 0.69, style.shoes)
	end
	tailoring(model, name, style)
	return model
end

local function poseGroup(partName)
	if partName == "Head" then
		return "Head"
	elseif partName == "RightLowerArm" or partName == "RightHand" then
		return "Arm"
	end
	return nil
end

local function tint(part, color)
	part.Color = if part:IsA("MeshPart") and part.TextureID ~= "" then Color3.new(1, 1, 1):Lerp(color, 0.4) else color
end

local function dressOperator(model, identity)
	local hasHeadwear = false
	for _, detail in model:GetDescendants() do
		if detail:GetAttribute("RobloxBodyPart") == "Head" then
			hasHeadwear = true
			break
		end
	end
	Operators.Apply(nil, model, identity.FactionId, identity.Id)
	local colors = model:FindFirstChildOfClass("BodyColors")
	local skin, shirt, trousers = colors.HeadColor3, colors.TorsoColor3, colors.LeftLegColor3
	colors:Destroy()
	for _, limb in model:GetChildren() do
		if limb:IsA("BasePart") then
			local color = if limb.Name == "Head" then skin
				elseif limb.Name:find("Hand") or limb.Name:find("Foot") then limb.Color
				elseif limb.Name:find("Leg") then trousers else shirt
			tint(limb, color)
		end
	end
	if hasHeadwear then
		for _, detail in model:FindFirstChild("HostileOrdersUniform"):GetChildren() do
			if detail.Name == "Hair Crown" or detail.Name == "Tied Hair" then
				detail:Destroy()
			end
		end
	end
end

local function outfit(name)
	local identity = operatorsByName[name]
	local style = wardrobes[name] or wardrobes.Witness
	local asset = if name == "ExecutiveSecurity" or (identity and identity.FactionId == "faction.harrow") then "SoldierAlt"
		elseif identity or style.guard then "Soldier" else style.body or "Civilian"
	local model = Assets.clone(asset)
	if not model then
		return if identity then Operators.BuildPreview(identity.FactionId, identity.Id) else makeWardrobeRig(name)
	end
	if identity then
		dressOperator(model, identity)
	else
		for _, limb in model:GetChildren() do
			if limb:IsA("BasePart") then
				local color = if limb.Name == "Head" or limb.Name:find("Hand") then style.skin
					elseif limb.Name:find("Foot") then style.shoes
					elseif limb.Name:find("Leg") or limb.Name == "LowerTorso" then style.trousers else style.coat
				tint(limb, color)
			end
		end
		tailoring(model, name, style, true)
	end
	return model
end

local function floorOf(foot)
	local frame, half = foot.CFrame, foot.Size * 0.5
	return frame.Position.Y - math.abs(frame.RightVector.Y) * half.X - math.abs(frame.UpVector.Y) * half.Y
		- math.abs(frame.LookVector.Y) * half.Z
end

local function fit(model, stage, headHeight, groups)
	local head = model:FindFirstChild("Head")
	local sourceFloor = math.min(floorOf(model:FindFirstChild("LeftFoot")), floorOf(model:FindFirstChild("RightFoot")))
	local headPosition = head.CFrame.Position
	local scale = headHeight / (headPosition.Y - sourceFloor)
	local neutral = CFrame.new(headPosition.X, sourceFloor, headPosition.Z)
	for _, limb in model:GetDescendants() do
		if limb:IsA("BasePart") then
			local group = if limb:GetAttribute("HeadFeature") then "Head" else poseGroup(limb:GetAttribute("RobloxBodyPart") or limb.Name)
			local weld = limb:FindFirstChildOfClass("WeldConstraint")
			if weld then
				group = if weld.Part0 then poseGroup(weld.Part0.Name) else group
				weld:Destroy()
			end
			-- Freeze the cosmetic weld's authored pose with the rest of this non-physical rig.
			local localPose = neutral:ToObjectSpace(limb.CFrame)
			limb.Anchored = true
			limb.CanCollide = false
			limb.CanTouch = false
			limb.CanQuery = false
			limb.Size *= scale
			local mesh = limb:FindFirstChildOfClass("SpecialMesh")
			if mesh then
				if mesh.MeshType == Enum.MeshType.FileMesh then
					mesh.Scale *= scale
				end
				mesh.Offset *= scale
			end
			limb.CFrame = stage * CFrame.new(localPose.Position * scale) * localPose.Rotation
			if groups and group then
				table.insert(groups[group], {part = limb, rest = limb.CFrame})
			end
		end
	end
	return head
end

local function lookAtFloor(position, target)
	local flat = Vector3.new(target.X, position.Y, target.Z)
	return if (flat - position).Magnitude > 0.001 then CFrame.lookAt(position, flat) else CFrame.new(position)
end

function Cast.create(name, position, lookAt)
	local model = outfit(name)
	model.Name = name
	local stage = lookAtFloor(position, lookAt)
	local groups = {Head = {}, Arm = {}}
	local head = fit(model, stage, cameraHeadHeight, groups)
	local forearm = model:FindFirstChild("RightLowerArm")
	return {
		name = name,
		model = model,
		stage = stage,
		groups = groups,
		neck = head.CFrame * CFrame.new(0, -head.Size.Y * 0.29, 0),
		elbow = forearm.CFrame * CFrame.new(0, forearm.Size.Y * 0.44, 0),
	}
end

function Cast.attachGameplay(actor, appearance, floor)
	local root = actor.PrimaryPart
	local head = actor:FindFirstChild("Head")
	local model = outfit(appearance)
	model.Name = "GameplayAppearance"
	local stage = lookAtFloor(floor, floor + root.CFrame.LookVector)
	fit(model, stage, head.CFrame.Position.Y - floor.Y)
	model.Parent = actor
	return model
end

local function pose(pieces, joint, rotation)
	for _, member in pieces do
		local target = if rotation == CFrame.identity then member.rest else joint * rotation * joint:ToObjectSpace(member.rest)
		if member.part.CFrame ~= target then
			TweenService:Create(member.part, actingTime, {CFrame = target}):Play()
		end
	end
end

function Cast.cue(rigs, name, beat)
	local speaker
	for _, rig in rigs do
		if rig.name == name then
			speaker = rig
			break
		end
	end
	if not speaker then
		return
	end
	for _, rig in rigs do
		local speaking = rig == speaker
		local partner = rig.stage:PointToObjectSpace(speaker.stage.Position)
		local yaw = if speaking then 0.04 else math.clamp(-math.atan2(partner.X, -partner.Z), -0.34, 0.34)
		local pitch = if speaking then (if beat % 2 == 0 then 0.075 else -0.07) else 0.035
		pose(rig.groups.Head, rig.neck, CFrame.Angles(pitch, yaw, 0))
		local lift = if speaking then (if beat % 3 == 0 then 0.27 else 0.18) else 0
		pose(rig.groups.Arm, rig.elbow, CFrame.Angles(lift, 0, if speaking then -0.07 else 0))
	end
end

return table.freeze(Cast)
