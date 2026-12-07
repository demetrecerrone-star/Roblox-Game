local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Teams = game:GetService("Teams")

local shared = ReplicatedStorage:WaitForChild("HostileOrders")
local Config = require(shared:WaitForChild("Config"))
local Match = require(script.Parent:WaitForChild("Match"))
local CombatService = require(script.Parent:WaitForChild("CombatService"))
local MovementService = require(script.Parent:WaitForChild("MovementService"))
local RobloxModelAssets = require(script.Parent:WaitForChild("RobloxModelAssets"))

Players.CharacterAutoLoads = false
RobloxModelAssets.warm()

local function child(className, name, parent)
	local instance = Instance.new(className)
	instance.Name = name
	instance.Parent = parent
	return instance
end

local rookwell = child("Team", "Rookwell", Teams)
rookwell.TeamColor = BrickColor.new("Navy blue")
rookwell.AutoAssignable = false
local harrow = child("Team", "Harrow", Teams)
harrow.TeamColor = BrickColor.new("Earth green")
harrow.AutoAssignable = false

local state = child("Folder", "MatchState", shared)
state:SetAttribute("PlaceVersion", game.PlaceVersion)
local remotes = child("Folder", "Remotes", shared)
local lobbyAction = child("RemoteEvent", "LobbyAction", remotes)
local combatRemote = child("RemoteEvent", "CombatAction", remotes)
local movementRemote = child("RemoteEvent", "MovementAction", remotes)

local context = Match.create(Config, state, lobbyAction, rookwell, harrow, function(player)
	CombatService.RefreshRangeLoadout(player)
end)
context.CombatRemote = combatRemote
context.MovementRemote = movementRemote
CombatService.Start(context)
MovementService.Start(context)
context.Start()
