local Layouts = require(script.Parent.CampaignLayouts)

local World = {}
local rgb = Color3.fromRGB

local themes = {
	Harbor = {rgb(48, 58, 66), rgb(87, 94, 91), rgb(213, 137, 68), rgb(28, 67, 78), Enum.Material.Metal},
	Downtown = {rgb(55, 58, 65), rgb(106, 96, 91), rgb(205, 151, 96), rgb(57, 60, 68), Enum.Material.Concrete},
	Desert = {rgb(132, 102, 72), rgb(177, 146, 102), rgb(246, 195, 110), rgb(128, 91, 57), Enum.Material.Sandstone},
	Relay = {rgb(51, 64, 62), rgb(88, 103, 96), rgb(101, 204, 177), rgb(44, 72, 62), Enum.Material.Metal},
	Foundry = {rgb(63, 55, 53), rgb(102, 77, 65), rgb(222, 153, 107), rgb(66, 57, 58), Enum.Material.Brick},
	Mountain = {rgb(64, 75, 89), rgb(145, 158, 165), rgb(198, 227, 243), rgb(48, 61, 74), Enum.Material.Slate},
	Transit = {rgb(65, 68, 73), rgb(101, 104, 110), rgb(240, 189, 83), rgb(50, 56, 62), Enum.Material.Concrete},
	Research = {rgb(99, 118, 120), rgb(197, 214, 214), rgb(90, 196, 181), rgb(52, 81, 83), Enum.Material.Marble},
	Archive = {rgb(49, 53, 65), rgb(92, 100, 121), rgb(184, 178, 246), rgb(45, 48, 64), Enum.Material.Metal},
	Coast = {rgb(69, 85, 97), rgb(132, 164, 168), rgb(98, 208, 221), rgb(25, 75, 87), Enum.Material.Slate},
	Campus = {rgb(72, 85, 78), rgb(158, 155, 121), rgb(232, 192, 125), rgb(53, 75, 57), Enum.Material.Brick},
	Executive = {rgb(52, 48, 61), rgb(119, 94, 105), rgb(235, 172, 144), rgb(50, 43, 57), Enum.Material.Marble},
}

local function block(parent, name, frame, size, color, material, solid)
	local object = Instance.new("Part")
	object.Name = name
	object.CFrame = frame
	object.Size = size
	object.Color = color
	object.Material = material
	object.Anchored = true
	object.CanCollide = solid
	object.CanTouch = false
	object.CanQuery = solid
	object.TopSurface = Enum.SurfaceType.Smooth
	object.BottomSurface = Enum.SurfaceType.Smooth
	object.Parent = parent
	return object
end

function World.point(origin, zone, side, forward, height)
	return origin + Vector3.new(Layouts.anchor(zone, side, forward, height))
end

function World.direction(zone)
	return Vector3.new(zone.dx, 0, zone.dz)
end

function World.frame(origin, zone, side, forward, height)
	local point = World.point(origin, zone, side, forward, height)
	return CFrame.lookAt(point, point + World.direction(zone))
end

function World.accent(layout)
	return themes[layout.theme][3]
end

local function zoneSign(parent, zone, origin, palette)
	local center = -zone.forwardSize / 2 + 7
	local frame = World.frame(origin, zone, 0, center, 8.5)
	local sign = block(parent, "WaypointSign", frame, Vector3.new(15, 2.35, 0.4), palette[1], Enum.Material.Metal, false)
	local front = Instance.new("SurfaceGui")
	front.Face = Enum.NormalId.Back
	front.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	front.PixelsPerStud = 32
	front.LightInfluence = 0
	front.Parent = sign
	local caption = Instance.new("TextLabel")
	caption.BackgroundTransparency = 1
	caption.Size = UDim2.fromScale(1, 1)
	caption.Font = Enum.Font.GothamMedium
	caption.Text = zone.name
	caption.TextScaled = true
	caption.TextColor3 = palette[3]
	caption.Parent = front
	block(parent, "WaypointHighlight", frame * CFrame.new(0, -1.23, 0), Vector3.new(15, 0.12, 0.48),
		palette[3], Enum.Material.Neon, false)
	local fill = Instance.new("PointLight")
	fill.Color = palette[3]:Lerp(rgb(255, 244, 219), 0.52)
	fill.Range = 17
	fill.Brightness = 1.15
	fill.Shadows = false
	fill.Parent = sign
end

local ENTRIES = {
	{key = "East", dx = 1, dz = 0}, {key = "West", dx = -1, dz = 0},
	{key = "South", dx = 0, dz = 1}, {key = "North", dx = 0, dz = -1},
}

local function makeBoundary(parent, origin, zone, palette)
	local indoor = zone.style == "office" or zone.style == "archive" or zone.style == "clinic"
	local height = if indoor then 8.5 else 2.65
	local material = if indoor then palette[5] else Enum.Material.Metal
	for _, side in ENTRIES do
		local normalExtent = (if side.dx ~= 0 then zone.width else zone.depth) / 2
		local tangentExtent = (if side.dx ~= 0 then zone.depth else zone.width) / 2
		local entryHalf = if zone.gates[side.key] then Layouts.PathWidth / 2 + 0.25 else 0
		local edgePoint = origin + Vector3.new(zone.x + side.dx * (normalExtent - 0.325), zone.y, zone.z + side.dz * (normalExtent - 0.325))
		local tangent = Vector3.new(-side.dz, 0, side.dx)
		for _, sign in {-1, 1} do
			local length = tangentExtent - entryHalf
			local position = edgePoint + tangent * (sign * (entryHalf + length / 2))
			local frame = CFrame.lookAt(position + Vector3.yAxis * (height / 2), position + Vector3.yAxis * (height / 2) + tangent)
			local barrier = block(parent, "Perimeter", frame, Vector3.new(0.65, height, length), palette[2], material, true)
			block(parent, "PerimeterTrim", barrier.CFrame * CFrame.new(0, height / 2 + 0.12, 0),
				Vector3.new(0.76, 0.24, length), palette[3], Enum.Material.Metal, false)
		end
	end
end

local function architecture(parent, origin, zone, palette)
	local sideEdge = zone.sideSize / 2
	local normalSide = sideEdge - 5
	local function plot(name, x, z, y, sx, sy, sz, color, material, solid, alpha)
		if math.abs(x) > 8 and Layouts.hasSideGate(zone, math.sign(x)) then
			return
		end
		local object = block(parent, name, World.frame(origin, zone, x, z, y), Vector3.new(sx, sy, sz),
			color, material or palette[5], solid == true)
		if alpha then
			object.Transparency = alpha
		end
	end
	local base, light, accent = palette[1], palette[2], palette[3]
	local style = zone.style
	if style == "freight" or style == "dock" then
		for _, side in {-1, 1} do
			local x = side * normalSide
			plot("FreightContainer", x, -4, 4.05, 7.6, 8.1, 17.2, if side > 0 then accent:Lerp(base, 0.43) else light, Enum.Material.Metal, true)
			for z = -11, 3, 2 do
				plot("ContainerRib", x + side * -3.86, z, 4.05, 0.25, 7.9, 0.38, base, Enum.Material.Metal, false)
			end
			if style == "dock" then
				plot("PierPost", side * (sideEdge - 2), 13, -4, 3.4, 12, 3.4, base, Enum.Material.Metal, false)
			end
		end
		if zone.name == "Freight Stacks" then
			plot("Freight Control Desk", 0, -10, 1.25, 3.5, 2.5, 2.15, base, Enum.Material.Metal, true)
			plot("Freight Control Display", 0, -9.62, 3.03, 2.45, 0.95, 0.24, accent, Enum.Material.Neon, false)
			for _, side in {-1, 1} do
				plot("Freight Pallet Cover", side * 6.7, 0, 1.35, 4.15, 2.7, 3.15, light, Enum.Material.WoodPlanks, true)
			end
		end
		if style == "freight" then
			plot("OverheadCargoFrame", 0, 10, 15.2, zone.sideSize - 8, 1.8, 1.3, accent, Enum.Material.Metal, false)
			for _, side in {-1, 1} do
				plot("CargoFramePost", side * (sideEdge - 5), 10, 7.2, 1.8, 14.4, 1.8, accent, Enum.Material.Metal, true)
			end
		end
	elseif style == "street" then
		for _, side in {-1, 1} do
			local x = side * (sideEdge - 5)
			plot("StreetFrontage", x, 0, 8.5, 8, 17, 31, if side > 0 then light else base, Enum.Material.Brick, true)
			for index = -1, 1 do
				for _, height in {3.6, 10.6} do
					plot("StreetGlass", x - side * 4.11, index * 8, height, 0.12, 4.5, 4.9, accent:Lerp(base, 0.35), Enum.Material.Glass, false)
				end
			end
			plot("StreetAwning", x - side * 1.8, 0, 6.1, 10, 0.32, 29, accent, Enum.Material.Metal, false)
		end
	elseif style == "archive" or style == "office" then
		for _, side in {-1, 1} do
			local x = side * normalSide
			if style == "archive" then
				for _, row in {-9, 7} do
					plot("RecordShelf", x, row, 3.9, 6.6, 7.8, 8.6, base, Enum.Material.Metal, true)
					for level = 1, 3 do
						plot("ArchiveIndex", x - side * 3.38, row, level * 2, 0.18, 0.8, 7.8, accent:Lerp(light, level / 6), Enum.Material.SmoothPlastic, false)
					end
				end
			else
				plot("OfficeDesk", x, -8, 1.65, 7.4, 3.3, 10.5, base, Enum.Material.Wood, true)
				plot("DeskMonitor", x, -8, 4.0, 0.8, 2, 3.8, accent, Enum.Material.SmoothPlastic, false)
				plot("OfficePartition", x, 10, 3.9, 0.38, 7.8, 9, light, Enum.Material.Glass, true, 0.35)
			end
		end
	elseif style == "desert" or style == "mountain" then
		for _, side in {-1, 1} do
			local x = side * normalSide
			plot("ShelterWall", x, 2, 4.7, 8, 9.4, 22, light, palette[5], true)
			plot("ShelterCap", x, 2, 9.55, 8.7, 0.4, 22.7, if style == "mountain" then accent else base, palette[5], false)
			plot("FieldLamp", x - side * 4.09, 2, 5.8, 0.2, 0.35, 12, accent, Enum.Material.Neon, false)
		end
	elseif style == "relay" then
		for _, side in {-1, 1} do
			local x = side * normalSide
			plot("RelayTowerBase", x, 7, 2.8, 7.4, 5.6, 7.4, base, Enum.Material.Metal, true)
			plot("RelayMast", x, 7, 10.1, 2.8, 14.8, 2.8, light, Enum.Material.Metal, false)
			for height = 8, 16, 3 do
				plot("MastFrame", x, 7, height, 5.8, 0.46, 5.8, accent, Enum.Material.Metal, false)
			end
			plot("RelayBeacon", x, 7, 17.65, 0.7, 0.7, 0.7, accent, Enum.Material.Neon, false)
		end
	elseif style == "transit" then
		for _, side in {-1, 1} do
			for _, offset in {-11, 10} do
				plot("PlatformSupport", side * (sideEdge - 5), offset, 6.25, 1.6, 12.5, 1.6, base, Enum.Material.Metal, true)
			end
			plot("PlatformCanopy", side * (sideEdge - 5), 0, 12.75, 13.5, 1, 30, light, Enum.Material.Metal, false)
			plot("PlatformEdge", side * 9.6, 0, 0.027, 0.52, 0.045, 32, accent, Enum.Material.SmoothPlastic, false)
		end
	elseif style == "clinic" then
		for _, side in {-1, 1} do
			local x = side * normalSide
			plot("ClinicPartition", x, -4, 4.4, 0.42, 8.8, 22, light, Enum.Material.Glass, true, 0.38)
			plot("ClinicCounter", x + side * 1.8, -5, 1.65, 3.2, 3.3, 13, base, Enum.Material.SmoothPlastic, true)
			plot("ClinicFrame", x, -4, 8.9, 0.63, 0.26, 22.5, accent, Enum.Material.Metal, false)
		end
	elseif style == "executive" then
		for _, side in {-1, 1} do
			for _, offset in {-13, 1, 15} do
				local x = side * (sideEdge - 7)
				plot("ExecutivePillar", x, offset, 7.3, 2.6, 14.6, 3.3, light, Enum.Material.Marble, true)
				plot("ExecutiveBand", x, offset, 6.2, 2.76, 0.38, 3.47, accent, Enum.Material.Metal, false)
			end
			plot("GalleryCanopy", side * (sideEdge - 7), 0, 14.7, 10, 0.7, 35, base, Enum.Material.Marble, false)
		end
	elseif style == "foundry" then
		for _, side in {-1, 1} do
			plot("FoundryChamber", side * normalSide, 0, 4.4, 8, 8.8, 22, light, Enum.Material.Brick, true)
			plot("FoundryFlue", side * normalSide, -5, 12.5, 3, 7.5, 3, base, Enum.Material.Metal, false)
			plot("FoundryBeam", side * (sideEdge - 4), 6, 9.04, 8.8, 0.48, 20, accent, Enum.Material.Metal, false)
		end
	elseif style == "plaza" or style == "coast" then
		for _, side in {-1, 1} do
			local x = side * (sideEdge - 5.5)
			for _, offset in {-7, 9} do
				plot("Planter", x, offset, 1.7, 6.2, 3.4, 5.5, base, Enum.Material.Slate, true)
				plot("Topiary", x, offset, 4.1, 3.9, 2.4, 3.75, rgb(86, 116, 86), Enum.Material.Grass, false)
			end
		end
	end
	-- Trim is below the root collider, leaving the route open from each checkpoint.
	for _, side in {-1, 1} do
		plot("WalkwayInlay", side * 6.3, 0, 0.036, 0.2, 0.07, zone.forwardSize - 3, accent, Enum.Material.Metal, false)
	end
end

local function guideExit(parent, origin, zone, palette)
	if not zone.exitDx then
		return
	end
	local direction = Vector3.new(zone.exitDx, 0, zone.exitDz)
	local extent = (if zone.exitDx ~= 0 then zone.width else zone.depth) / 2
	local position = origin + Vector3.new(zone.x, zone.y + 0.075, zone.z) + direction * (extent - 4.25)
	local frame = CFrame.lookAt(position, position + direction)
	for _, side in {-1, 1} do
		local mark = frame * CFrame.new(side * 0.79, 0, 0.56) * CFrame.Angles(0, side * math.rad(48), 0)
		block(parent, "RouteChevron", mark, Vector3.new(0.22, 0.08, 2.8), palette[3], Enum.Material.Neon, false)
	end
end

local function makeLanding(parent, origin, zone, palette, layout)
	local position = origin + Vector3.new(zone.x, zone.y, zone.z)
	local footing = palette[4]
	block(parent, "WalkableLanding", CFrame.new(position - Vector3.yAxis),
		Vector3.new(zone.width, 2, zone.depth), palette[1], palette[5], true)
	block(parent, "LandingFooting", CFrame.new(position - Vector3.yAxis * 4.7),
		Vector3.new(zone.width + 1, 6, zone.depth + 1), footing, if layout.theme == "Desert" then Enum.Material.Sandstone else Enum.Material.Slate, false)
	if layout.theme == "Mountain" or layout.theme == "Coast" or layout.theme == "Desert" then
		for _, side in {-1, 1} do
			local rough = position + Vector3.new(side * (zone.width / 2 + 5), -6.4, side * 4)
			local shape = CFrame.new(rough) * CFrame.Angles(0, math.rad(side * 24), 0)
			block(parent, "WeatheredOutcrop", shape, Vector3.new(12.5, 9.5, 19), footing:Lerp(palette[2], 0.24),
				palette[5], false)
		end
	end
	makeBoundary(parent, origin, zone, palette)
	guideExit(parent, origin, zone, palette)
	if zone.name then
		architecture(parent, origin, zone, palette)
		zoneSign(parent, zone, origin, palette)
	end
end

local function makeConnector(parent, origin, leg, palette)
	local start = origin + Vector3.new(leg.ax, leg.ay, leg.az)
	local finish = origin + Vector3.new(leg.bx, leg.by, leg.bz)
	local middle = start:Lerp(finish, 0.5)
	local frame = CFrame.lookAt(middle, finish)
	local distance = (finish - start).Magnitude
	local wide = Layouts.PathWidth
	-- The extra shoe overlap covers the junction between a sloped top and a flat landing.
	block(parent, "ConnectedWalkway", frame * CFrame.new(0, -0.6, 0), Vector3.new(wide, 1.2, distance + 0.3),
		palette[1], palette[5], true)
	for _, side in {-1, 1} do
		block(parent, "WalkwayBarrier", frame * CFrame.new(side * (wide / 2 - 0.34), 0.98, 0),
			Vector3.new(0.68, 2, distance), palette[2], Enum.Material.Metal, true)
		block(parent, "WalkwayEdge", frame * CFrame.new(side * (wide / 2 - 0.34), 2.03, 0),
			Vector3.new(0.77, 0.13, distance), palette[3], Enum.Material.Neon, false)
	end
end

function World.build(parent, layout, origin)
	local palette = themes[layout.theme]
	parent:SetAttribute("CampaignTheme", layout.theme)
	if layout.theme == "Harbor" or layout.theme == "Coast" then
		local water = block(parent, "WaterBackdrop", CFrame.new(origin + Vector3.new(35, -8, 60)),
			Vector3.new(340, 0.5, 360), palette[4], Enum.Material.Glass, false)
		water.Reflectance = 0.18
	end
	for _, zone in layout.path do
		makeLanding(parent, origin, zone, palette, layout)
	end
	for _, leg in layout.legs do
		makeConnector(parent, origin, leg, palette)
	end
end

return table.freeze(World)
