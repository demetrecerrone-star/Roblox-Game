local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local player = Players.LocalPlayer
local shared = ReplicatedStorage:WaitForChild("HostileOrders")
local state = shared:WaitForChild("MatchState")
local lobby = shared:WaitForChild("Remotes"):WaitForChild("LobbyAction")
local ray = RaycastParams.new()
ray.FilterType = Enum.RaycastFilterType.Include
ray.RespectCanCollide = true

while true do
	local phase = state:GetAttribute("Phase")
	if (phase == "Loading" or phase == "Countdown") and player:GetAttribute("InMatch") then
		local character = player.Character
		local generation = character and character:GetAttribute("LoadGeneration")
		local root = character and character:FindFirstChild("HumanoidRootPart")
		local map = Workspace:FindFirstChild("HostileOrdersMap")
		if root and generation and player:GetAttribute("ReadyGeneration") ~= generation
			and map and map:GetAttribute("MapId") == state:GetAttribute("MapId") then
			ray.FilterDescendantsInstances = { map }
			local floor = Workspace:Raycast(root.Position, Vector3.new(0, -9, 0), ray)
			if floor then
				lobby:FireServer("Ready", generation)
			end
		end
	end
	task.wait(0.45)
end
