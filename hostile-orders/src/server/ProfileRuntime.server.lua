local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local shared = ReplicatedStorage:WaitForChild("HostileOrders")
local ProfileService = require(script.Parent.ProfileService)

local request = Instance.new("RemoteFunction")
request.Name = "ProfileRequest"
local nextRequest = {}

request.OnServerInvoke = function(player, action, argument, payload)
	local now = os.clock()
	if (nextRequest[player] or 0) > now then
		return nil, "Please wait before trying again."
	end
	nextRequest[player] = now + (action == "get" and 0.25 or 1)

	if action == "get" then
		return ProfileService.snapshot(player)
	end
	local match = shared:FindFirstChild("MatchState")
	local activeMatch = player:GetAttribute("InMatch") and match and match:GetAttribute("Phase") == "Active"
	if activeMatch and (action == "setLoadout" or action == "resetLoadout" or action == "prestige") then
		return nil, "Class and Prestige changes are available between matches."
	end
	local ok, reason
	if action == "setLoadout" then
		ok, reason = ProfileService.setCustomLoadout(player, argument, payload)
	elseif action == "resetLoadout" then
		ok, reason = ProfileService.resetCustomLoadout(player, argument)
	elseif action == "claimChallenge" then
		ok, reason = ProfileService.claimChallenge(player, argument)
	elseif action == "selectOperator" then
		ok, reason = ProfileService.selectOperator(player, argument, payload)
	elseif action == "prestige" and argument == true then
		ok, reason = ProfileService.prestige(player)
	else
		return nil, "Invalid profile request."
	end
	if not ok then
		return nil, reason
	end
	return ProfileService.snapshot(player)
end

Players.PlayerRemoving:Connect(function(player)
	nextRequest[player] = nil
end)
request.Parent = shared
