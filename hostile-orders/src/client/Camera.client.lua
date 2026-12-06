local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local VRService = game:GetService("VRService")
local CampaignCamera = require(script.Parent.CampaignCamera)
local GameplayLook = require(script.Parent.GameplayLook)

local player = Players.LocalPlayer
local shared = ReplicatedStorage:WaitForChild("HostileOrders")
local matchState = shared:WaitForChild("MatchState")
local WeaponPresentation = require(shared:WaitForChild("WeaponPresentation"))
local playerGui = player:WaitForChild("PlayerGui")
local hud = playerGui:WaitForChild("HostileOrdersHUD")

playerGui.ScreenOrientation = Enum.ScreenOrientation.LandscapeSensor

local spectating = false
local campaignCamera = CampaignCamera.new(player)
local nativeSettings = UserSettings().GameSettings
local beforeCamera
local windowFocused = true
local lastSight, lastCategory, lastAttachments
local aimStances = { Stand = true, Crouch = true, Prone = true, WallRun = true }

local function aimingSight(character)
	if not character or character:GetAttribute("Aiming") ~= true or character:GetAttribute("Reloading")
		or not aimStances[character:GetAttribute("MovementState") or "Stand"] then
		return nil
	end
	local category = character:GetAttribute("WeaponCategory")
	local attachments = character:GetAttribute("WeaponAttachments")
	if not lastSight or category ~= lastCategory or attachments ~= lastAttachments then
		lastSight = WeaponPresentation.sightInfo(category, attachments)
		lastCategory, lastAttachments = category, attachments
	end
	return lastSight
end

UserInputService.WindowFocusReleased:Connect(function()
	windowFocused = false
	beforeCamera = nil
end)
UserInputService.WindowFocused:Connect(function()
	windowFocused = true
end)

local function eligibleLook(camera, humanoid)
	return camera and humanoid and humanoid.Health > 0 and camera.CameraSubject == humanoid
		and camera.CameraType == Enum.CameraType.Custom and player.CameraMode == Enum.CameraMode.LockFirstPerson
		and windowFocused and not VRService.VREnabled and not GuiService.MenuIsOpen
		and hud:GetAttribute("GameplayVisible") == true and hud:GetAttribute("MenuVisible") ~= true
		and (hud:GetAttribute("ZombiesSpectateId") or 0) == 0
end

local function rightStick()
	local gamepads = UserInputService:GetConnectedGamepads()
	local last = UserInputService:GetLastInputType()
	local gamepad = table.find(gamepads, last) and last or gamepads[1]
	if gamepad then
		for _, input in ipairs(UserInputService:GetGamepadState(gamepad)) do
			if input.KeyCode == Enum.KeyCode.Thumbstick2 then
				return Vector2.new(input.Position.X, input.Position.Y)
			end
		end
	end
	return nil
end

local function updateCameraMode()
	local phase = matchState:GetAttribute("Phase")
	local playing = player:GetAttribute("InRange") == true or player:GetAttribute("ZombiesActive") == true
		or player:GetAttribute("InCampaign") == true or player:GetAttribute("CampaignActive") == true
		or (player:GetAttribute("InMatch") == true and (phase == "Countdown" or phase == "Active"))
	playing = playing and hud:GetAttribute("MenuVisible") ~= true
		and (hud:GetAttribute("ZombiesSpectateId") or 0) == 0
	player.CameraMode = playing and Enum.CameraMode.LockFirstPerson or Enum.CameraMode.Classic
end

player:GetAttributeChangedSignal("InMatch"):Connect(updateCameraMode)
player:GetAttributeChangedSignal("InRange"):Connect(updateCameraMode)
player:GetAttributeChangedSignal("ZombiesActive"):Connect(updateCameraMode)
player:GetAttributeChangedSignal("InCampaign"):Connect(updateCameraMode)
player:GetAttributeChangedSignal("CampaignActive"):Connect(updateCameraMode)
hud:GetAttributeChangedSignal("MenuVisible"):Connect(updateCameraMode)
hud:GetAttributeChangedSignal("ZombiesSpectateId"):Connect(updateCameraMode)
matchState:GetAttributeChangedSignal("Phase"):Connect(updateCameraMode)
updateCameraMode()

-- Sample the starting view before Roblox processes its own camera input.
RunService:BindToRenderStep("HostileOrdersLookSample", Enum.RenderPriority.Camera.Value - 1, function()
	beforeCamera = nil
	local camera = workspace.CurrentCamera
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not eligibleLook(camera, humanoid) then
		return
	end
	local preferred = UserInputService.PreferredInput
	if preferred ~= Enum.PreferredInput.Gamepad and preferred ~= Enum.PreferredInput.Touch
		and preferred ~= Enum.PreferredInput.KeyboardAndMouse then
		return
	end
	local horizontal, vertical = GameplayLook.sensitivity(hud, aimingSight(character))
	local invertX = hud:GetAttribute("InvertLookX") == true
	local invertY = hud:GetAttribute("InvertLookY") == true
	local customDeadzone = GameplayLook.customDeadzone(hud, preferred)
	if preferred == Enum.PreferredInput.Touch or horizontal ~= 1 or vertical ~= 1 or invertX or invertY or customDeadzone then
		beforeCamera = {
			camera = camera, humanoid = humanoid, preferred = preferred, frame = camera.CFrame, horizontal = horizontal, vertical = vertical,
			invertX = invertX, invertY = invertY, customDeadzone = customDeadzone,
		}
	end
end)

local function tuneLook(camera, character, deltaTime, fireDrag)
	local sample = beforeCamera
	beforeCamera = nil
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not sample or sample.camera ~= camera or sample.humanoid ~= humanoid
		or sample.preferred ~= UserInputService.PreferredInput or not eligibleLook(camera, humanoid) then
		return
	end
	local hasFireDrag = sample.preferred == Enum.PreferredInput.Touch and fireDrag ~= Vector2.zero
	if not hasFireDrag and sample.horizontal == 1 and sample.vertical == 1 and not sample.invertX and not sample.invertY and not sample.customDeadzone then
		return
	end
	local frame = camera.CFrame
	-- A respawn, teleport, or native recenter should keep its original view.
	if (frame.Position - sample.frame.Position).Magnitude > 8 then
		return
	end
	local yaw, pitch = GameplayLook.nativeDelta(sample.frame, frame)
	if math.abs(yaw) > math.rad(62) or math.abs(pitch) > math.rad(62) then
		return
	end
	local stick = sample.customDeadzone and rightStick()
	if stick then
		local sensitivity = math.clamp(nativeSettings.GamepadCameraSensitivity or 1, 0.1, 5)
		local nativeInvert = nativeSettings:GetCameraYInvertValue()
		yaw, pitch = GameplayLook.thumbstickDelta(stick, hud:GetAttribute("ControllerDeadzone") or 0.15, deltaTime, sensitivity, nativeInvert)
	end
	if hasFireDrag then
		-- The Fire button consumes its own input. Other fingers still use Roblox's native look.
		local dragYaw, dragPitch = GameplayLook.touchDragDelta(fireDrag, camera.ViewportSize)
		yaw += dragYaw
		pitch += dragPitch
	end
	camera.CFrame = GameplayLook.adjustFrame(
		sample.frame, frame, yaw, pitch, sample.horizontal, sample.vertical, sample.invertX, sample.invertY
	)
end

RunService:BindToRenderStep("HostileOrdersFieldOfView", Enum.RenderPriority.Camera.Value + 1, function(deltaTime)
	local camera = workspace.CurrentCamera
	local fireDrag = GameplayLook.takeFireDrag()
	if campaignCamera(camera, hud:GetAttribute("ReducedMotion"), workspace:GetServerTimeNow()) or not camera then
		beforeCamera = nil
		return
	end
	local targetId = hud:GetAttribute("ZombiesSpectateId") or 0
	if targetId ~= 0 and player:GetAttribute("ZombiesState") == "Eliminated" then
		local teammate = Players:GetPlayerByUserId(targetId)
		if teammate and teammate:GetAttribute("ZombiesSessionId") == player:GetAttribute("ZombiesSessionId") then
			local teammateCharacter = teammate.Character
			local target = teammateCharacter and teammateCharacter:FindFirstChildOfClass("Humanoid")
			if target and target.Health > 0 and camera.CameraSubject ~= target then
				camera.CameraSubject = target
				spectating = true
			end
		end
	elseif spectating then
		local character = player.Character
		local target = character and character:FindFirstChildOfClass("Humanoid")
		if target then
			camera.CameraSubject = target
			spectating = false
		end
	end

	local targetFov = hud:GetAttribute("BaseFOV") or 75
	local character = player.Character
	tuneLook(camera, character, deltaTime, fireDrag)
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local sight = eligibleLook(camera, humanoid) and aimingSight(character)
	if sight then
		targetFov = if sight.kind == "Scope" then math.deg(2 * math.atan(math.tan(math.rad(targetFov * 0.5)) / sight.zoom))
			else targetFov * 0.8
	end
	if hud:GetAttribute("ReducedMotion") then
		camera.FieldOfView = targetFov
	else
		camera.FieldOfView += (targetFov - camera.FieldOfView) * (1 - math.exp(-deltaTime * 15))
	end
end)
