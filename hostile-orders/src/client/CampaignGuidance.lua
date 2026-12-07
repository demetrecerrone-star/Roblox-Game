local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Catalog = require(ReplicatedStorage:WaitForChild("HostileOrders"):WaitForChild("CampaignCatalog"))
local Presentation = require(script.Parent.Presentation)
local Color = Presentation.Color

local CampaignGuidance = {}

local function directionText(offset)
	local angle = math.deg(math.atan2(offset.X, -offset.Z))
	if math.abs(angle) >= 155 then
		return "Turn around"
	elseif math.abs(angle) >= 14 then
		return if angle > 0 then "Turn right" else "Turn left"
	end
	return if offset.Y >= 0 then "Look up" else "Look down"
end

local function clearOfTouchButtons(parent, x, y)
	local layer = parent:FindFirstChild("TouchActions")
	if not layer or not layer.Visible then
		return false
	end
	for _, button in ipairs(layer:GetChildren()) do
		if button:IsA("GuiButton") and button.Visible then
			local offset = button.AbsolutePosition - parent.AbsolutePosition
			local size = button.AbsoluteSize
			if x >= offset.X - 12 and x <= offset.X + size.X + 12 and y >= offset.Y - 12 and y <= offset.Y + size.Y + 12 then
				return false
			end
		end
	end
	return true
end

function CampaignGuidance.mount(parent, player)
	local marker = Presentation.frame(parent, "CampaignWaypointMarker", UDim2.fromOffset(0, 0), UDim2.fromOffset(180, 38), nil, 1)
	marker.AnchorPoint = Vector2.new(0.5, 0)
	marker.Visible = false
	local diamond = Presentation.frame(marker, "Diamond", UDim2.new(0.5, -4, 0, 1), UDim2.fromOffset(8, 8), Color.Accent)
	diamond.Rotation = 45
	Presentation.stroke(diamond, Color.Background)
	local plate = Presentation.frame(marker, "Plate", UDim2.fromOffset(0, 14), UDim2.new(1, 0, 0, 21), Color.Background, 0.18)
	Presentation.stroke(plate, Color.Border)
	local caption = Presentation.label(plate, "", UDim2.fromOffset(5, 0), UDim2.new(1, -10, 1, 0), 13, Color.Text, true)
	caption.Name = "CampaignWaypointLabel"
	caption.TextXAlignment = Enum.TextXAlignment.Center
	return function(show)
		if not show or player:GetAttribute("CampaignPhase") ~= "Gameplay" or player:GetAttribute("CampaignCameraActive") == true then
			marker.Visible = false
			return nil
		end
		local target = player:GetAttribute("CampaignWaypoint")
		local label = player:GetAttribute("CampaignWaypointLabel")
		local camera = workspace.CurrentCamera
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if typeof(target) ~= "Vector3" or type(label) ~= "string" or label == "" or not camera or not root or not humanoid or humanoid.Health <= 0 then
			marker.Visible = false
			return nil
		end

		local difficulty = Catalog.Difficulties[player:GetAttribute("CampaignDifficulty")]
		local fullGuidance = not difficulty or difficulty.guidance
		local distance = if fullGuidance then string.format("   •   %d studs", math.round((target - root.Position).Magnitude)) else ""
		local waypoint = target + Vector3.yAxis * 1.1
		local projected, onScreen = camera:WorldToScreenPoint(waypoint)
		if not onScreen or projected.Z <= 0 then
			marker.Visible = false
			return if fullGuidance then directionText(camera.CFrame:PointToObjectSpace(waypoint)) .. distance else nil
		end

		local viewport = parent.AbsoluteSize
		local x = projected.X - parent.AbsolutePosition.X
		local y = projected.Y - parent.AbsolutePosition.Y
		local touch = UserInputService.PreferredInput == Enum.PreferredInput.Touch
		local horizontalMargin = if touch then 24 else 98
		local centerClear = math.abs(x - viewport.X * 0.5) > (if touch then 17 else 95)
			or math.abs(y - viewport.Y * 0.5) > (if touch then 19 else 29)
		local hint = label .. distance
		if character:GetAttribute("Aiming") == true or not centerClear or x < horizontalMargin or x > viewport.X - horizontalMargin
			or y < 109 or y > viewport.Y - 78 or (touch and not clearOfTouchButtons(parent, x, y)) then
			marker.Visible = false
			return hint
		end

		marker.Position = UDim2.fromOffset(x, y)
		caption.Text = hint
		plate.Visible = not touch
		marker.Visible = true
		return if touch then hint else nil
	end
end

return CampaignGuidance
