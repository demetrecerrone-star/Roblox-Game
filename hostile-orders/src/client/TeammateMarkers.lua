local Players = game:GetService("Players")

local Presentation = require(script.Parent.Presentation)
local Color = Presentation.Color

local TeammateMarkers = {}
local maxDistance = 110
local offset = Vector3.new(0, 1.15, 0)

local function makeBadge(parent)
	local badge = Instance.new("BillboardGui")
	badge.Name = "HostileOrdersTeammateMarker"
	badge.Size = UDim2.fromOffset(18, 11)
	badge.StudsOffsetWorldSpace = offset
	badge.MaxDistance = maxDistance
	badge.AlwaysOnTop = false
	badge.LightInfluence = 0
	badge.Enabled = false
	for _, side in ipairs({ -1, 1 }) do
		local arm = Presentation.frame(badge, "Chevron", UDim2.fromOffset(9 + side * 2.5, 5), UDim2.fromOffset(7, 2), Color.Text)
		arm.AnchorPoint = Vector2.new(0.5, 0.5)
		arm.Rotation = -side * 35
		Presentation.stroke(arm, Color.Background)
	end
	badge.Parent = parent
	return badge
end

local function visibleTo(camera, character, head, ray)
	local origin = camera.CFrame.Position
	local direction = head.Position - origin
	if direction.Magnitude > maxDistance then
		return false
	end
	local _, onScreen = camera:WorldToViewportPoint(head.Position + offset)
	if not onScreen then
		return false
	end
	local hit = workspace:Raycast(origin, direction, ray)
	return not hit or hit.Instance:IsDescendantOf(character)
end

function TeammateMarkers.mount(playerGui, player, state)
	local tracked = {}
	local generation = 0
	local ray = RaycastParams.new()
	ray.FilterType = Enum.RaycastFilterType.Exclude
	return function(show)
		generation += 1
		local camera = workspace.CurrentCamera
		local map = show and workspace:FindFirstChild("HostileOrdersMap")
		local team, character = player.Team, player.Character
		if map and camera and team and character and map:GetAttribute("MapId") == state:GetAttribute("MapId") then
			ray.FilterDescendantsInstances = { character, camera }
			for _, member in ipairs(Players:GetPlayers()) do
				if member == player or member.Team ~= team or member:GetAttribute("InMatch") ~= true then
					continue
				end
				local ally = member.Character
				local head = ally and ally:FindFirstChild("Head")
				local humanoid = ally and ally:FindFirstChildOfClass("Humanoid")
				if not (head and head:IsA("BasePart") and humanoid and humanoid.Health > 0) then
					continue
				end
				local entry = tracked[member]
				local visible = visibleTo(camera, ally, head, ray)
				if visible and not entry then
					entry = { badge = makeBadge(playerGui) }
					tracked[member] = entry
				end
				if entry then
					entry.generation = generation
					entry.badge.Adornee = head
					entry.badge.Enabled = visible
				end
			end
		end
		for member, entry in pairs(tracked) do
			if entry.generation ~= generation then
				entry.badge:Destroy()
				tracked[member] = nil
			end
		end
	end
end

return TeammateMarkers
