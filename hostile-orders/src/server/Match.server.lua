local Players=game:GetService("Players")
local Teams=game:GetService("Teams")
local RS=game:GetService("ReplicatedStorage")
local folder=RS:WaitForChild("HostileOrders")
local cfg=require(folder:WaitForChild("Config"))
local state=Instance.new("Folder")
state.Name="MatchState"; state.Parent=folder
local function set(k,v) state:SetAttribute(k,v) end
local function ready()
 local a,b=Teams:FindFirstChild("Rookwell"),Teams:FindFirstChild("Harrow")
 return a and b and #a:GetPlayers()==cfg.TeamSize and #b:GetPlayers()==cfg.TeamSize
end
while true do
 set("Phase","Waiting"); set("Rookwell",0); set("Harrow",0); set("Remaining",cfg.MatchSeconds)
 repeat task.wait(1) until ready()
 set("Phase","Countdown")
 for i=5,1,-1 do set("Remaining",i); task.wait(1); if not ready() then break end end
 if ready() then
  set("Phase","Active")
  local deadline=workspace:GetServerTimeNow()+cfg.MatchSeconds
  repeat
   set("Remaining",math.max(0,math.ceil(deadline-workspace:GetServerTimeNow())))
   task.wait(0.25)
  until workspace:GetServerTimeNow()>=deadline or state:GetAttribute("Rookwell")>=cfg.KillLimit or state:GetAttribute("Harrow")>=cfg.KillLimit
  local a,b=state:GetAttribute("Rookwell"),state:GetAttribute("Harrow")
  set("Winner",a==b and "Draw" or (a>b and "Rookwell" or "Harrow"))
  set("Phase","Results"); task.wait(10)
 end
end
