local Layouts = require(script.Parent.CampaignLayouts)
local Models = require(script.Parent.CampaignModels)

local World = {FreightTerminalSide = 4.5}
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

local roomLights = {
	office = rgb(255, 228, 192),
	archive = rgb(225, 232, 255),
	clinic = rgb(222, 247, 240),
}

local function makeBoundary(parent, origin, zone, palette, indoor)
	local height = if indoor then 13.75 else 2.65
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
			if not indoor then
				block(parent, "PerimeterTrim", barrier.CFrame * CFrame.new(0, height / 2 + 0.12, 0),
					Vector3.new(0.76, 0.24, length), palette[3], Enum.Material.Metal, false)
			end
		end
		if indoor and entryHalf > 0 then
			local passageHeight = 10
			local center = edgePoint + Vector3.yAxis * ((height + passageHeight) / 2)
			block(parent, "RoomDoorHeader", CFrame.lookAt(center, center + tangent),
				Vector3.new(0.65, height - passageHeight, entryHalf * 2), palette[2], material, true)
		end
	end
end

local function scenery(parent, origin, zone, key, x, z, height, scale, yaw, solid)
	local frame = World.frame(origin, zone, x, z, height) * CFrame.Angles(0, yaw or 0, 0)
	local model = Models.place(parent, key, frame, scale)
	if model and solid then
		local size = model:GetAttribute("StoreSize") * scale
		local blocker = block(model, "SceneryCollision", frame * CFrame.new(0, size.Y / 2, 0), size,
			Color3.new(), Enum.Material.SmoothPlastic, true)
		blocker.Transparency = 1
	end
	return model
end

local function makeInterior(parent, origin, zone, palette, lightColor)
	local ceiling = 13.75
	block(parent, "RoomCeiling", World.frame(origin, zone, 0, 0, ceiling + 0.4),
		Vector3.new(zone.sideSize, 0.8, zone.forwardSize), palette[2]:Lerp(rgb(175, 181, 183), 0.32),
		palette[5], true)
	for _, side in {-1, 1} do
		for _, forward in {-13, 0, 13} do
			if forward ~= 0 or not Layouts.hasSideGate(zone, side) then
				scenery(parent, origin, zone, "CampaignWallPanel", side * (zone.sideSize / 2 - 0.76), forward, 0.25,
					1.23, side * math.pi / 2, false)
			end
		end
	end
	for _, forward in {-11, 11} do
		local fixture = scenery(parent, origin, zone, "CampaignCeilingFixture", 0, forward, ceiling - 3.18, 0.53, 0, false)
		local bulb = fixture and fixture:FindFirstChild("Bulb")
		if bulb then
			bulb.Color = lightColor
			bulb.Material = Enum.Material.Neon
			local light = Instance.new("PointLight")
			light.Color = lightColor
			light.Range = 25
			light.Brightness = 2.1
			light.Shadows = false
			light.Parent = bulb
		end
	end
end

-- Store props on the edges of the scene give each setting a distinct silhouette.
-- The central lane stays open for the cast, camera, and checkpoint approaches.
local sceneProps = {
	freight = {"CampaignCargoCrate", "CampaignCargoPallet"},
	dock = {"CampaignCargoCrate", "CampaignHarborVan"},
	plaza = {"CampaignCityBench", "CampaignCityPlanter"},
	street = {"CampaignBusShelter", "CampaignStreetLamp"},
	archive = {"CampaignFilingCabinet", "CampaignArchiveShelf"},
	office = {"CampaignOfficeChair", "CampaignWorkstation"},
	desert = {"CampaignRelayDish", "CampaignCargoPallet"},
	mountain = {"CampaignVentUnit", "CampaignCargoCrate"},
	relay = {"CampaignRelayDish", "CampaignUtilityPipe"},
	transit = {"CampaignStationSeating", "CampaignTransitKiosk"},
	clinic = {"CampaignSupplyCart", "CampaignStationSeating"},
	executive = {"CampaignConferenceTable", "CampaignCityPlanter"},
	foundry = {"CampaignDuct", "CampaignUtilityPipe"},
	coast = {"CampaignCityBench", "CampaignRelayDish"},
}

local skylineTowers = {
	["Dockside Training"] = 1,
	["Signal Platform"] = -1,
	["Coastal Station"] = 1,
}

local function dressScene(parent, origin, zone)
	local props = sceneProps[zone.style]
	for index, key in ipairs(props) do
		local side = if index == 1 then -1 else 1
		local scale = if key == "CampaignBusShelter" then 0.45 elseif key == "CampaignConferenceTable" then 0.58 else 0.8
		local x = side * math.min(zone.sideSize / 2 - 6, 13.5)
		scenery(parent, origin, zone, key, x, 11 + 3 * index, 0, scale, side * math.pi / 2, true)
	end
	local backdrop = if zone.style == "plaza" then "CampaignStreetFront"
		elseif zone.style == "executive" then "CampaignExecutiveFront"
		elseif zone.style == "freight" or zone.style == "dock" then "CampaignWharfOffice" else nil
	if backdrop then
		for _, side in {-1, 1} do
			scenery(parent, origin, zone, backdrop, side * (zone.sideSize / 2 + 13), 10, -2, 0.58,
				-side * math.pi / 2)
		end
	end
	if zone.name == "Evacuation Walk" then
		scenery(parent, origin, zone, "CampaignAmbulance", -zone.sideSize / 2 - 7, 7, -1, 0.8, math.pi)
	elseif zone.style == "plaza" then
		for _, side in {-1, 1} do
			scenery(parent, origin, zone, "CampaignParkTree", side * (zone.sideSize / 2 + 7), 17, -2.3, 1.2)
		end
	end
	local towerSide = skylineTowers[zone.name]
	if towerSide then
		scenery(parent, origin, zone, "CampaignWaterTower", towerSide * (zone.sideSize / 2 + 22), 12, -5.5, 1.48)
	end
	if zone.style == "dock" or zone.style == "coast" then
		for _, side in {-1, 1} do
			if not Layouts.hasSideGate(zone, side) then
				local edge = side * (zone.sideSize / 2 + 3.2)
				for _, forward in {-13, 0, 13} do
					scenery(parent, origin, zone, "CampaignQuayWall", edge, forward, -15.1, 0.94, side * math.pi / 2)
				end
				scenery(parent, origin, zone, "CampaignQuayPipe", edge + side * 5, 0, -6.2, 0.85, side * math.pi / 2)
			end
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
			if not Layouts.hasSideGate(zone, side) then
				for _, forward in {-10, -4, 2} do
					scenery(parent, origin, zone, "CampaignCargoCrate", x, forward, 0, 1.36, side * math.pi / 2, true)
				end
				scenery(parent, origin, zone, "CampaignCargoPallet", x, -4, 6.1, 1.36, side * math.pi / 2, true)
			end
			if style == "dock" then
				plot("PierPost", side * (sideEdge - 2), 13, -4, 3.4, 12, 3.4, base, Enum.Material.Metal, false)
			end
		end
		if zone.name == "Freight Stacks" then
			scenery(parent, origin, zone, "CampaignFreightConsole", World.FreightTerminalSide, -10, 0, 1, math.pi, true)
			for _, side in {-1, 1} do
				scenery(parent, origin, zone, "CampaignCargoPallet", side * 6.7, 0, 0, 1.05, side * math.pi / 2, true)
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
			if not Layouts.hasSideGate(zone, side) then
				for _, forward in {-12, 7} do
					scenery(parent, origin, zone, "CampaignStreetFront", side * (sideEdge - 2), forward, 0, 0.83,
						-side * math.pi / 2, true)
				end
			end
		end
	elseif style == "archive" or style == "office" then
		for _, side in {-1, 1} do
			local x = side * normalSide
			if style == "archive" then
				for _, row in {-9, 7} do
					if not Layouts.hasSideGate(zone, side) then
						scenery(parent, origin, zone, "CampaignArchiveShelf", x, row, 0, 0.94, side * math.pi / 2, true)
					end
				end
			else
				if not Layouts.hasSideGate(zone, side) then
					scenery(parent, origin, zone, "CampaignWorkstation", x, -8, 0, 0.95, side * math.pi / 2, true)
				end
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
			if not Layouts.hasSideGate(zone, side) then
				scenery(parent, origin, zone, "CampaignReceptionConsole", x - side * 2.9, -5, 0, 0.9,
					side * math.pi / 2, true)
			end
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
	if zone.name and (layout.theme == "Mountain" or layout.theme == "Coast" or layout.theme == "Desert") then
		for _, side in {-1, 1} do
			scenery(parent, origin, zone, "CampaignRockOutcrop", side * (zone.sideSize / 2 + 11.5), 10, -9.2,
				if layout.theme == "Mountain" then 2.45 else 1.7, math.rad(side * 24))
		end
	end
	local roomTone = roomLights[zone.style]
	if zone.name == "Executive Chamber" then
		roomTone = rgb(255, 226, 207)
	end
	makeBoundary(parent, origin, zone, palette, roomTone ~= nil)
	if roomTone then
		makeInterior(parent, origin, zone, palette, roomTone)
	end
	guideExit(parent, origin, zone, palette)
	if zone.name then
		architecture(parent, origin, zone, palette)
		dressScene(parent, origin, zone)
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
