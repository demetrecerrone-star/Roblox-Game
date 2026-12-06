local Players = game:GetService("Players")
local Presentation = require(script.Parent.Presentation)
local Color = Presentation.Color

local TeamMinimap = {}

local function makeMarker(parent, own)
	local size = own and 14 or 7
	local marker = Presentation.frame(parent, if own then "OwnHeading" else "Friendly", UDim2.fromScale(0.5, 0.5),
		UDim2.fromOffset(size, size), Color.Text, own and 1 or 0)
	marker.AnchorPoint = Vector2.new(0.5, 0.5)
	marker.ZIndex = own and 3 or 2
	if own then
		for _, side in {-1, 1} do
			local wing = Presentation.frame(marker, "Chevron", UDim2.fromOffset(7 + side * 2.7, 6),
				UDim2.fromOffset(3, 9), Color.Accent)
			wing.AnchorPoint = Vector2.new(0.5, 0.5)
			wing.Rotation = -side * 37
			Presentation.stroke(wing, Color.Background)
		end
	else
		Presentation.stroke(marker, Color.Background)
		local elevation = Presentation.label(marker, "", UDim2.fromOffset(7, -4), UDim2.fromOffset(11, 13), 10, Color.Text, true)
		elevation.Name = "Elevation"
		elevation.TextStrokeColor3 = Color.Background
		elevation.TextStrokeTransparency = 0.15
	end
	return marker
end

local function drawFootprint(chart, map, index, width, depth)
	local center = map:GetAttribute("ChartCenter" .. index)
	local size = map:GetAttribute("ChartSize" .. index)
	if typeof(center) ~= "Vector3" or typeof(size) ~= "Vector3" then
		return
	end
	local kind = map:GetAttribute("ChartKind" .. index)
	local color = if kind == "Landmark" then Color.Harrow elseif kind == "Underground" then Color.Rookwell else Color.Muted
	local feature = Presentation.frame(chart, kind or "Structure", UDim2.fromScale(0.5 + center.X / width, 0.5 + center.Z / depth),
		UDim2.fromScale(size.X / width, size.Z / depth), color, kind == "Underground" and 0.72 or 0.52)
	feature.AnchorPoint = Vector2.new(0.5, 0.5)
	Presentation.stroke(feature, color, 0.4)
end

function TeamMinimap.mount(parent, player, state)
	local panel = Presentation.frame(parent, "TeamMinimap", UDim2.fromOffset(15, 8), UDim2.fromOffset(104, 104), Color.Background, 0.08)
	Presentation.stroke(panel)
	local north = Presentation.label(panel, "N", UDim2.fromScale(0.5, 0), UDim2.fromOffset(20, 13), 10, Color.Text, true)
	north.Name = "North"
	north.AnchorPoint = Vector2.new(0.5, 0)
	north.TextXAlignment = Enum.TextXAlignment.Center
	local chart = Presentation.frame(panel, "Chart", UDim2.fromScale(0.5, 0.54), UDim2.fromScale(0.88, 0.75), Color.Surface)
	chart.AnchorPoint = Vector2.new(0.5, 0.5)
	Presentation.stroke(chart)
	local shapeLayer = Presentation.frame(chart, "Footprints", UDim2.fromScale(0, 0), UDim2.fromScale(1, 1), nil, 1)
	shapeLayer.ClipsDescendants = true
	for _, fraction in {1 / 3, 2 / 3} do
		Presentation.frame(chart, "ZoneDivider", UDim2.fromScale(fraction, 0), UDim2.new(0, 1, 1, 0), Color.Border, 0.44)
	end
	Presentation.frame(chart, "ZoneDivider", UDim2.fromScale(0, 0.5), UDim2.new(1, 0, 0, 1), Color.Border, 0.44)
	local markerLayer = Presentation.frame(chart, "TeamMarkers", UDim2.fromScale(0, 0), UDim2.fromScale(1, 1), nil, 1)
	markerLayer.ZIndex = 2
	local activeMap
	local markers = {}
	local frameNumber = 0
	local footprintCount

	local function update(show)
		local map = if show then workspace:FindFirstChild("HostileOrdersMap") else nil
		local width = map and map:GetAttribute("Width")
		local depth = map and map:GetAttribute("Depth")
		local team = player.Team
		panel.Visible = map ~= nil and team ~= nil and map:GetAttribute("MapId") == state:GetAttribute("MapId")
			and type(width) == "number" and width > 0 and type(depth) == "number" and depth > 0
		if not panel.Visible then
			return nil
		end

		local count = map:GetAttribute("ChartCount") or 0
		if map ~= activeMap or count ~= footprintCount then
			activeMap, footprintCount = map, count
			Presentation.clear(shapeLayer)
			local scale = math.min(0.88 / width, 0.75 / depth)
			chart.Size = UDim2.fromScale(width * scale, depth * scale)
			for index = 1, count do
				drawFootprint(shapeLayer, map, index, width, depth)
			end
		end

		frameNumber += 1
		local zone
		local ownRoot = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		for _, member in ipairs(Players:GetPlayers()) do
			if member.Team ~= team or member:GetAttribute("InMatch") ~= true then
				continue
			end
			local character = member.Character
			local humanoid = character and character:FindFirstChildOfClass("Humanoid")
			local root = character and character:FindFirstChild("HumanoidRootPart")
			if not root or not humanoid or humanoid.Health <= 0 then
				continue
			end
			local position = root.Position
			local x, y = 0.5 + position.X / width, 0.5 + position.Z / depth
			if x < 0 or x > 1 or y < 0 or y > 1 then
				continue
			end
			local own = member == player
			local entry = markers[member]
			if not entry then
				entry = { view = makeMarker(markerLayer, own) }
				markers[member] = entry
			end
			entry.seen = frameNumber
			local marker = entry.view
			marker.Position = UDim2.fromScale(x, y)
			if own then
				local camera = workspace.CurrentCamera
				local heading = camera and camera.CFrame.LookVector or root.CFrame.LookVector
				if math.abs(heading.X) + math.abs(heading.Z) > 0.01 then
					marker.Rotation = math.deg(math.atan2(heading.X, -heading.Z))
				end
				local index = math.min(2, math.floor(x * 3)) + (y < 0.5 and 1 or 4)
				zone = map:GetAttribute("ChartZone" .. index)
			else
				local difference = ownRoot and (position.Y - ownRoot.Position.Y) or 0
				marker.Elevation.Text = if difference >= 8 then "▲" elseif difference <= -8 then "▼" else ""
			end
		end
		for member, entry in pairs(markers) do
			if entry.seen ~= frameNumber then
				entry.view:Destroy()
				markers[member] = nil
			end
		end
		return zone
	end

	return panel, update
end

return TeamMinimap
