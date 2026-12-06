local ReplicatedStorage = game:GetService("ReplicatedStorage")
local shared = ReplicatedStorage:WaitForChild("HostileOrders")
return require(shared:WaitForChild("OperatorAppearance"))
