local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local player = Players.LocalPlayer
local shared = ReplicatedStorage:WaitForChild("HostileOrders")
local WeaponPresentation = require(shared:WaitForChild("WeaponPresentation"))
local CharacterPoses = require(script.Parent:WaitForChild("CharacterPoses"))
local WeaponActions = require(script.Parent:WaitForChild("WeaponActions"))
local WeaponSights = require(script.Parent:WaitForChild("WeaponSights"))
local playerGui = player:WaitForChild("PlayerGui")
local gui = playerGui:WaitForChild("HostileOrdersHUD")
local renderSight = WeaponSights.mount(playerGui)

local hipPose = CFrame.new(0.59, -0.59, -1.59)
local stancePoses = {
	Sprint = CFrame.new(0.63, -0.78, -1.43) * CFrame.Angles(-0.23, 0.20, -0.28),
	TacticalSprint = CFrame.new(0.74, -0.55, -1.39) * CFrame.Angles(0.47, 0.14, -0.39),
	Crouch = CFrame.new(0.51, -0.57, -1.59),
	Prone = CFrame.new(0.42, -0.48, -1.59) * CFrame.Angles(0.04, 0, 0.07),
	Downed = CFrame.new(0.54, -0.80, -1.55) * CFrame.Angles(-0.21, 0.09, -0.14),
	Slide = CFrame.new(0.59, -0.76, -1.49) * CFrame.Angles(-0.05, 0.13, -0.24),
	Vault = CFrame.new(0.63, -1.19, -1.48) * CFrame.Angles(-0.43, 0.04, -0.27),
	Mantle = CFrame.new(0.62, -1.20, -1.45) * CFrame.Angles(-0.37, 0.02, -0.36),
}
local recoilByCategory = { ar = 0.099, smg = 0.069, shotgun = 0.171, lmg = 0.11, marksman = 0.12,
	sniper = 0.156, pistol = 0.100, launcher = 0.174 }
local cadenceByState = { Sprint = 15, TacticalSprint = 18, Crouch = 9, Prone = 7, Downed = 6 }

local current
local special
local outgoing
local lastCharacter
local lastUniform
local lastWorldWeapon
local hiddenParts = {}

local function solidPart(model, name, color, size, frame, material)
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.Color = color
	part.Material = material
	part.CFrame = frame
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.CastShadow = false
	part.Parent = model
	return part
end

local function addArm(model, side, grip, sleeve, glove)
	local sign = if side == "Right" then 1 else -1
	local armEnd = grip + Vector3.new(sign * 0.26, -0.30, 0.57)
	local armStart = grip + Vector3.new(0, -0.01, 0.07)
	local length = (armEnd - armStart).Magnitude
	local frame = CFrame.lookAt((armEnd + armStart) * 0.5, armStart)
	solidPart(model, side .. "Sleeve", sleeve, Vector3.new(0.245, 0.235, length), frame, Enum.Material.Fabric)
	solidPart(model, side .. "Cuff", glove, Vector3.new(0.247, 0.237, 0.072),
		CFrame.lookAt(armStart, grip), Enum.Material.Fabric)
	solidPart(model, side .. "Glove", glove, Vector3.new(0.22, 0.19, 0.25),
		CFrame.new(grip) * CFrame.Angles(-0.14, sign * 0.19, -sign * 0.12), Enum.Material.SmoothPlastic)
end

local function readyModel(model, camera, character, withSupportArm)
	local sleeve = character:GetAttribute("UniformSleeve") or Color3.fromRGB(51, 69, 65)
	local glove = character:GetAttribute("UniformGlove") or Color3.fromRGB(41, 46, 44)
	local root = model.PrimaryPart
	local right = root:FindFirstChild("GripRight")
	local left = root:FindFirstChild("GripLeft")
	addArm(model, "Right", if right then right.Position else Vector3.new(0.025, -0.12, 0.16), sleeve, glove)
	if withSupportArm and left then
		addArm(model, "Left", left.Position, sleeve, glove)
	end
	local parts = {}
	for _, child in ipairs(model:GetDescendants()) do
		if child:IsA("BasePart") then
			child.Anchored = true
			table.insert(parts, child)
		elseif child:IsA("WeldConstraint") then
			child:Destroy()
		end
	end
	model.Name = "HostileOrdersFirstPerson"
	model.Parent = camera
	return parts
end

local function buildView(camera, character, id, encoded, camouflage)
	local category = character:GetAttribute("WeaponCategory") or string.match(id, "^weapon%.([%w%-]+)%.") or "ar"
	local model = WeaponPresentation.Build(category, id, WeaponPresentation.DecodeAttachments(encoded), camouflage)
	local muzzle = model.PrimaryPart:FindFirstChild("Muzzle")
	local reloadPart = model:FindFirstChild("ReloadPart")
	local rel = reloadPart and model:GetPivot():ToObjectSpace(reloadPart.CFrame)
	local glint
	if muzzle and category ~= "melee" then
		local muzzlePosition = muzzle.Position + Vector3.new(0, 0, -0.032)
		glint = solidPart(model, "ShotGlint", Color3.fromRGB(223, 175, 105), Vector3.new(0.084, 0.084, 0.15),
			CFrame.new(muzzlePosition), Enum.Material.Neon)
		glint.Transparency = 1
	end
	local parts = readyModel(model, camera, character, category ~= "melee")
	local support = {}
	for _, name in { "LeftGlove", "LeftCuff", "LeftSleeve" } do
		local part = model:FindFirstChild(name)
		if part then
			table.insert(support, { part = part, rest = model:GetPivot():ToObjectSpace(part.CFrame) })
		end
	end
	return {
		model = model,
		id = id,
		category = category,
		attachments = encoded,
		camouflage = camouflage,
		slot = character:GetAttribute("WeaponSlot"),
		position = hipPose,
		sight = WeaponSights.read(model),
		parts = parts,
		reloadPart = reloadPart,
		reloadOffset = rel,
		support = support,
		glint = glint,
		glintUntil = 0,
		shot = character:GetAttribute("ShotPulse") or 0,
		melee = character:GetAttribute("MeleePulse") or 0,
		equipment = character:GetAttribute("EquipmentPulse") or 0,
		damage = character:GetAttribute("DamagePulse") or 0,
		inspect = character:GetAttribute("LocalInspectPulse") or 0,
		recoil = 0,
		flinch = 0,
		step = 0,
		raisedAt = os.clock(),
	}
end

local function occludeView(view, occluded)
	if view.occluded == occluded then
		return
	end
	view.occluded = occluded
	for _, part in ipairs(view.parts) do
		part.LocalTransparencyModifier = if occluded then 1 else 0
	end
end

local function showAvatar()
	for child, previous in pairs(hiddenParts) do
		if child.Parent and child.LocalTransparencyModifier == 1 then
			child.LocalTransparencyModifier = previous
		end
	end
	table.clear(hiddenParts)
	lastUniform = nil
	lastWorldWeapon = nil
end

local function hideAvatar(character)
	local uniform = character:FindFirstChild("HostileOrdersUniform")
	local worldWeapon = character:FindFirstChild("HostileOrdersWeapon")
	if uniform ~= lastUniform or worldWeapon ~= lastWorldWeapon then
		showAvatar()
		lastUniform, lastWorldWeapon = uniform, worldWeapon
		for _, source in { uniform or false, worldWeapon or false } do
			if source then
				for _, child in source:GetDescendants() do
					if child:IsA("BasePart") then
						hiddenParts[child] = child.LocalTransparencyModifier
					end
				end
			end
		end
	end
	for child in pairs(hiddenParts) do
		if child.Parent and child.LocalTransparencyModifier ~= 1 then
			child.LocalTransparencyModifier = 1
		end
	end
end

local function clearSpecial()
	if special then
		special.model:Destroy()
		special = nil
	end
end

local function clearOutgoing()
	if outgoing then
		outgoing.view.model:Destroy()
		outgoing = nil
	end
end

local function destroyView()
	renderSight(nil)
	clearSpecial()
	clearOutgoing()
	if current then
		current.model:Destroy()
		current = nil
	end
end

local function replaceView(camera, character, id, encoded, camouflage, serverNow)
	clearSpecial()
	clearOutgoing()
	local startAt = character:GetAttribute("WeaponSwapStartAt") or 0
	local finishAt = character:GetAttribute("WeaponSwapFinishAt") or 0
	local phase = WeaponActions.Progress(startAt, finishAt, serverNow)
	local swapping = current and current.model.Parent == camera and current.slot ~= character:GetAttribute("WeaponSlot")
		and phase ~= nil
	if current then
		if swapping and phase < 0.45 then
			occludeView(current, false)
			if current.glint then
				current.glint.Transparency = 1
			end
			outgoing = { view = current, startAt = startAt, finishAt = finishAt }
		else
			current.model:Destroy()
		end
	end
	current = buildView(camera, character, id, encoded, camouflage)
	if swapping then
		current.swapStartAt = startAt
		current.swapFinishAt = finishAt
	end
end

local function animateOutgoing(camera, serverNow, reducedMotion, interrupted)
	if not outgoing then
		return
	end
	local phase = WeaponActions.Progress(outgoing.startAt, outgoing.finishAt, serverNow) or 1
	if interrupted or phase >= 0.45 then
		clearOutgoing()
		return
	end
	outgoing.view.model:PivotTo(camera.CFrame * outgoing.view.position * WeaponActions.Holster(phase, reducedMotion))
end

local function startSpecial(camera, character, kind, id, timestamp)
	if type(id) ~= "string" then
		return
	end
	local camouflage = character:GetAttribute("MeleeCamouflage")
	local model = if kind == "Melee" then WeaponPresentation.Build("melee", id, nil, camouflage) else WeaponPresentation.BuildEquipment(id)
	if not model then
		return
	end
	clearSpecial()
	readyModel(model, camera, character, false)
	special = {
		model = model,
		start = timestamp,
		time = kind == "Melee" and 0.34 or 0.42,
		kind = kind,
		id = id,
	}
end

local function animateSpecial(camera, timestamp, reducedMotion)
	if not special then
		return false
	end
	local progress = (timestamp - special.start) / special.time
	if progress >= 1 then
		clearSpecial()
		return false
	end
	local arc = math.sin(math.pi * progress)
	local reach = reducedMotion and 0.11 or 0.42
	if special.kind == "Melee" then
		local sweep = reducedMotion and 0.13 or 0.68
		special.model:PivotTo(camera.CFrame * CFrame.new(0.63 - arc * sweep, -0.79 + arc * 0.31, -1.28 - arc * reach)
			* CFrame.Angles(0.14, -0.19 - sweep * arc, -0.32 * arc))
	elseif special.id == "equipment.stim" then
		special.model:PivotTo(camera.CFrame * CFrame.new(0.40 - arc * 0.14, -0.91 + arc * 0.28, -1.25 - arc * 0.12)
			* CFrame.Angles(-0.12 * arc, 0.34 * arc, 0.16 * arc))
	elseif special.id == "equipment.proximity-mine" then
		special.model:PivotTo(camera.CFrame * CFrame.new(0.48 - arc * 0.16, -0.97 + arc * 0.13, -1.22 - arc * reach)
			* CFrame.Angles(-0.22 * arc, 0.08, 0.06))
	else
		special.model:PivotTo(camera.CFrame * CFrame.new(0.40 - arc * 0.24, -0.91 + arc * 0.41, -1.23 - arc * reach)
			* CFrame.Angles(-0.3 * arc, 0, 0.14))
	end
	return true
end

RunService:BindToRenderStep("HostileOrdersWeaponView", Enum.RenderPriority.Camera.Value + 4, function(delta)
	local character = player.Character
	local camera = workspace.CurrentCamera
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local visible = gui:GetAttribute("GameplayVisible") == true and camera and humanoid and humanoid.Health > 0
		and gui:GetAttribute("MenuVisible") ~= true and (gui:GetAttribute("ZombiesSpectateId") or 0) == 0
		and camera.CameraType == Enum.CameraType.Custom and camera.CameraSubject == humanoid
		and player.CameraMode == Enum.CameraMode.LockFirstPerson and not GuiService.MenuIsOpen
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
	local encoded = character:GetAttribute("WeaponAttachments") or ""
	local camouflage = character:GetAttribute("WeaponCamouflage") or ""
	local serverNow = workspace:GetServerTimeNow()
	if not current or current.id ~= id or current.attachments ~= encoded or current.camouflage ~= camouflage or current.model.Parent ~= camera then
		replaceView(camera, character, id, encoded, camouflage, serverNow)
	end

	local timestamp = os.clock()
	local reducedMotion = gui:GetAttribute("ReducedMotion") == true
	local reducedEffects = gui:GetAttribute("ReducedEffects") ~= false
	local aiming = character:GetAttribute("Aiming") == true
	local stance = character:GetAttribute("MovementState") or "Stand"
	local aimPose = aiming and current.sight and (stance == "Stand" or stance == "Crouch" or stance == "Prone" or stance == "WallRun")
		and WeaponSights.pose(current.sight, camera.NearPlaneZ)
	local shot = character:GetAttribute("ShotPulse") or 0
	local melee = character:GetAttribute("MeleePulse") or 0
	local equipment = character:GetAttribute("EquipmentPulse") or 0
	local damage = character:GetAttribute("DamagePulse") or 0
	local inspect = character:GetAttribute("LocalInspectPulse") or 0
	local actionStarted = shot ~= current.shot or melee ~= current.melee or equipment ~= current.equipment
	if shot ~= current.shot then
		local wasHoldingProp = special ~= nil or outgoing ~= nil
		clearSpecial()
		if wasHoldingProp then
			current.position = aimPose or hipPose
		end
		current.shot = shot
		local control = character:GetAttribute("WeaponControl") or 65
		local impulse = (recoilByCategory[current.category] or 0.10) * (1.20 - control * 0.005)
		current.recoil = math.min(current.recoil * 0.48 + impulse, 0.19)
		current.glintUntil = timestamp + 0.047
	end
	if damage ~= current.damage then
		current.damage = damage
		current.flinch = character:GetAttribute("perk.composure") and 0.052 or 0.065
		current.inspectStart = nil
	end
	if melee ~= current.melee then
		current.melee = melee
		startSpecial(camera, character, "Melee", character:GetAttribute("MeleeWeaponId"), timestamp)
	end
	if equipment ~= current.equipment then
		current.equipment = equipment
		startSpecial(camera, character, character:GetAttribute("EquipmentAction"), character:GetAttribute("EquipmentItem"), timestamp)
	end

	if actionStarted then
		current.drawInterrupted = true
		current.inspectStart = nil
	end
	animateOutgoing(camera, serverNow, reducedMotion, actionStarted)

	local target = stancePoses[stance] or hipPose
	local reloading = character:GetAttribute("Reloading")
	local hasSpecial = animateSpecial(camera, timestamp, reducedMotion)
	local quickHands = character:GetAttribute("perk.quick-hands") == true
	local networkDraw = current.swapStartAt and WeaponActions.Progress(current.swapStartAt, current.swapFinishAt, serverNow)
	local localDraw = math.clamp((timestamp - current.raisedAt) / (quickHands and 0.16 or 0.19), 0, 1)
	local drawProgress = current.drawInterrupted and 1 or networkDraw or localDraw
	local inspectAllowed = WeaponActions.CanInspect(stance, aiming, reloading, hasSpecial or drawProgress < 1 or actionStarted)
	if not inspectAllowed or inspect == 0 then
		current.inspectStart = nil
	end
	if inspect ~= current.inspect then
		current.inspect = inspect
		if inspectAllowed and inspect > 0 and not current.inspectStart then
			current.inspectStart = timestamp
		end
	end
	local inspectDuration = reducedMotion and 0.77 or 1.14
	local inspection = current.inspectStart and math.clamp((timestamp - current.inspectStart) / inspectDuration, 0, 1)
	if inspection == 1 then
		current.inspectStart = nil
		inspection = nil
	end
	local handPose, propPose
	local sightInUse = aimPose and not hasSpecial and not reloading and not inspection
	if hasSpecial then
		target = hipPose * CFrame.new(0, -0.79, 0) * CFrame.Angles(-0.32, 0, -0.21)
	elseif reloading then
		local fraction = WeaponActions.Progress(character:GetAttribute("ReloadStartAt") or 0,
			character:GetAttribute("ReloadFinishAt") or 0, serverNow) or 0
		local bodyPose
		bodyPose, handPose, propPose = WeaponActions.Reload(current.category, fraction, character:GetAttribute("ReloadEmpty"), reducedMotion)
		target = hipPose * bodyPose
	elseif inspection then
		target *= WeaponActions.Inspect(current.category, inspection, reducedMotion)
	elseif sightInUse then
		target = aimPose
	elseif stance == "Vault" or stance == "Mantle" then
		local weight = CharacterPoses.TraversalWeight(
			character:GetAttribute("MovementStartAt") or 0,
			character:GetAttribute("MovementFinishAt") or 0,
			serverNow
		)
		target = hipPose:Lerp(target, weight * (reducedMotion and 0.56 or 1))
	elseif stance == "WallRun" and not reducedMotion then
		local side = character:GetAttribute("WallRunSide") or 0
		target = hipPose * CFrame.Angles(0.02, -0.05 * side, -0.19 * side)
	end
	local ready = character:GetAttribute("perk.ready-up") and 16.5 or 15
	local interpolation = ready * (character:GetAttribute("AimScale") or 1)
	if timestamp - current.raisedAt < 0.24 and quickHands then
		interpolation *= 1.15
	end
	if sightInUse and reducedMotion and drawProgress >= 1 then
		current.position = target
	else
		current.position = current.position:Lerp(target, 1 - math.exp(-delta * interpolation))
	end
	local move = if aiming or reducedMotion then 0 else math.min(1, humanoid.MoveDirection.Magnitude)
	current.step += delta * (cadenceByState[stance] or 11)
	local bob = math.sin(current.step) * 0.032 * move
	local sway = math.cos(current.step * 0.5) * 0.021 * move
	local recoil = current.recoil * (reducedMotion and 0.25 or 1)
	local flinch = current.flinch * (reducedMotion and 0 or 1)
	current.recoil *= math.exp(-delta * 19)
	current.flinch *= math.exp(-delta * 11)
	local localPose = current.position * CFrame.new(sway, bob, recoil)
	if not sightInUse then
		localPose *= CFrame.Angles(recoil * 0.46 - flinch, 0, flinch * 0.66)
	end
	if drawProgress < 1 then
		localPose *= WeaponActions.Draw(drawProgress, reducedMotion, networkDraw ~= nil)
	end
	local kind = sightInUse and drawProgress >= 1 and WeaponSights.aligned(current.sight, localPose) and current.sight.kind
	local scopeVisible = renderSight(kind or nil)
	occludeView(current, scopeVisible)
	local pivot = camera.CFrame * localPose
	current.model:PivotTo(pivot)
	if handPose or current.reloadingProp then
		local offset = handPose or CFrame.identity
		for _, support in current.support do
			support.part.CFrame = pivot * offset * support.rest
		end
		if current.reloadPart then
			current.reloadPart.CFrame = pivot * current.reloadOffset * (propPose or CFrame.identity)
		end
	end
	current.reloadingProp = handPose ~= nil
	if current.glint then
		current.glint.Transparency = if not reducedEffects and timestamp < current.glintUntil then 0.42 else 1
	end
end)
