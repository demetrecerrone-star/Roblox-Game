local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local player = Players.LocalPlayer
local matchState = ReplicatedStorage:WaitForChild("HostileOrders"):WaitForChild("MatchState")
local playerGui = player:WaitForChild("PlayerGui")
local hud = playerGui:WaitForChild("HostileOrdersHUD")

playerGui.ScreenOrientation = Enum.ScreenOrientation.LandscapeSensor

local function updateCameraMode()
	local phase = matchState:GetAttribute("Phase")
	local playing = player:GetAttribute("InRange") == true or player:GetAttribute("ZombiesActive") == true
		or player:GetAttribute("InCampaign") == true or player:GetAttribute("CampaignActive") == true
		or (player:GetAttribute("InMatch") == true and (phase == "Countdown" or phase == "Active"))
	playing = playing and hud:GetAttribute("MenuVisible") ~= true
	player.CameraMode = playing and Enum.CameraMode.LockFirstPerson or Enum.CameraMode.Classic
end

player:GetAttributeChangedSignal("InMatch"):Connect(updateCameraMode)
player:GetAttributeChangedSignal("InRange"):Connect(updateCameraMode)
player:GetAttributeChangedSignal("ZombiesActive"):Connect(updateCameraMode)
player:GetAttributeChangedSignal("InCampaign"):Connect(updateCameraMode)
player:GetAttributeChangedSignal("CampaignActive"):Connect(updateCameraMode)
hud:GetAttributeChangedSignal("MenuVisible"):Connect(updateCameraMode)
matchState:GetAttributeChangedSignal("Phase"):Connect(updateCameraMode)
updateCameraMode()

RunService:BindToRenderStep("HostileOrdersFieldOfView", Enum.RenderPriority.Camera.Value + 1, function(deltaTime)
	local camera = workspace.CurrentCamera
	if not camera then
		return
	end
	local targetFov = hud:GetAttribute("BaseFOV") or 75
	local character = player.Character
	if character and character:GetAttribute("Aiming") and hud:GetAttribute("GameplayVisible") then
		targetFov = targetFov * 0.8
	end
	camera.FieldOfView += (targetFov - camera.FieldOfView) * (1 - math.exp(-deltaTime * 15))
end)
