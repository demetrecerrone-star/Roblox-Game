local Players=game:GetService("Players")
local Teams=game:GetService("Teams")
local config=require(game:GetService("ReplicatedStorage"):WaitForChild("HostileOrders"):WaitForChild("Config"))
local function team(name,color)
 local t=Instance.new("Team")
 t.Name=name; t.TeamColor=BrickColor.new(color); t.AutoAssignable=false; t.Parent=Teams
 return t
end
local rook=team("Rookwell","Navy blue")
local harrow=team("Harrow","Earth green")
Players.RespawnTime=config.RespawnSeconds
local function setup(p)
 local a,b=#rook:GetPlayers(),#harrow:GetPlayers()
 if math.min(a,b)<config.TeamSize then p.Team=a<=b and rook or harrow else p.Neutral=true end
 local function character(c)
  local h=c:WaitForChild("Humanoid")
  h.MaxHealth=config.StandardHealth; h.Health=h.MaxHealth; h.WalkSpeed=config.WalkSpeed
 end
 p.CharacterAdded:Connect(character)
 if p.Character then task.spawn(character,p.Character) end
end
Players.PlayerAdded:Connect(setup)
for _,p in Players:GetPlayers() do setup(p) end
