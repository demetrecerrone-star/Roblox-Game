local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local CampaignCamera = require(script.Parent.CampaignCamera)

local player = Players.LocalPlayer
local matchState = ReplicatedStorage:WaitForChild("HostileOrders"):WaitForChild("MatchState")
local playerGui = player:WaitForChild("PlayerGui")
local hud = playerGui:WaitForChild("HostileOrdersHUD")

playerGui.ScreenOrientation = Enum.ScreenOrientation.LandscapeSensor

local spectating = false
local campaignCamera = CampaignCamera.new(player)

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

RunService:BindToRenderStep("HostileOrdersFieldOfView", Enum.RenderPriority.Camera.Value + 1, function(deltaTime)
	local camera = workspace.CurrentCamera
	if campaignCamera(camera, hud:GetAttribute("ReducedMotion"), workspace:GetServerTimeNow()) or not camera then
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
	if character and character:GetAttribute("Aiming") and hud:GetAttribute("GameplayVisible") and not hud:GetAttribute("ReducedMotion") then
		targetFov = targetFov * 0.8
	end
	camera.FieldOfView += (targetFov - camera.FieldOfView) * (1 - math.exp(-deltaTime * 15))
end)
