local Players=game:GetService("Players")
local state=game:GetService("ReplicatedStorage"):WaitForChild("HostileOrders"):WaitForChild("MatchState")
local gui=Instance.new("ScreenGui"); gui.Name="HostileOrdersHUD"; gui.ResetOnSpawn=false
local label=Instance.new("TextLabel"); label.Size=UDim2.fromScale(.48,.08); label.Position=UDim2.fromScale(.26,.03)
label.BackgroundColor3=Color3.fromRGB(28,32,36); label.TextColor3=Color3.new(1,1,1); label.TextScaled=true; label.Parent=gui
gui.Parent=Players.LocalPlayer:WaitForChild("PlayerGui")
local function update()
 local t=state:GetAttribute("Remaining") or 0
 label.Text=string.format("%s | %d : %d | %02d:%02d",state:GetAttribute("Phase") or "Waiting",state:GetAttribute("Rookwell") or 0,state:GetAttribute("Harrow") or 0,math.floor(t/60),t%60)
end
state.AttributeChanged:Connect(update); update()
