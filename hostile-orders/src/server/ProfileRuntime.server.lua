local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local shared = ReplicatedStorage:WaitForChild("HostileOrders")
local ProfileService = require(script.Parent.ProfileService)
local CombatService = require(script.Parent.CombatService)
local Zombies = require(script.Parent.ZombiesService)
local ZombiesLore = require(script.Parent.ZombiesLoreCatalog)

local request = Instance.new("RemoteFunction")
request.Name = "ProfileRequest"
local nextRequest = {}
local nextSettingsRequest = {}

request.OnServerInvoke = function(player, action, argument, payload)
	local now = os.clock()
	local settingsAction = action == "getSettings" or action == "setSettings" or action == "resetSettings"
	local requestTimes = settingsAction and nextSettingsRequest or nextRequest
	if (requestTimes[player] or 0) > now then
		return nil, "Please wait before trying again."
	end
	local readOnly = action == "get" or action == "getZombiesLore"
	requestTimes[player] = now + ((settingsAction or readOnly) and 0.25 or 1)

	if action == "get" then
		return ProfileService.snapshot(player)
	elseif action == "getSettings" then
		return ProfileService.getSettings(player)
	elseif action == "getZombiesLore" then
		if argument == "field" then
			return Zombies.getFieldRecords(player)
		elseif argument == "archive" then
			local profile = ProfileService.get(player)
			if profile then
				return ZombiesLore.archive(profile.zombiesRecords)
			end
			return nil, "Your saved archive is still loading."
		end
		return nil, "Choose field records or the saved archive."
	end
	local match = shared:FindFirstChild("MatchState")
	local activeMatch = player:GetAttribute("InMatch") and match and match:GetAttribute("Phase") == "Active"
	if activeMatch and (action == "setLoadout" or action == "resetLoadout" or action == "prestige") then
		return nil, "Class and Prestige changes are available between matches."
	end
	if action == "equipWeaponCamouflage"
		and (player:GetAttribute("InMatch") or player:GetAttribute("ZombiesActive") or player:GetAttribute("InCampaign")) then
		return nil, "Camouflage changes are available between sessions."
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
	elseif action == "equipWeaponCamouflage" then
		ok, reason = ProfileService.equipWeaponCamouflage(player, argument, payload)
	elseif action == "setSettings" then
		ok, reason = ProfileService.setSettings(player, argument)
	elseif action == "resetSettings" then
		ok, reason = ProfileService.resetSettings(player)
	elseif action == "prestige" and argument == true then
		ok, reason = ProfileService.prestige(player)
	else
		return nil, "Invalid profile request."
	end
	if not ok then
		return nil, reason
	end
	if player:GetAttribute("InRange") == true then
		local classId = player:GetAttribute("ClassId") or ""
		local changesCurrentClass = (action == "setLoadout" or action == "resetLoadout")
			and tonumber(string.match(classId, "^class%.custom%.([1-5])$")) == tonumber(argument)
		if changesCurrentClass or action == "equipWeaponCamouflage" then
			CombatService.RefreshRangeLoadout(player)
		end
	end
	return ProfileService.snapshot(player)
end

Players.PlayerRemoving:Connect(function(player)
	nextRequest[player] = nil
	nextSettingsRequest[player] = nil
end)
request.Parent = shared
