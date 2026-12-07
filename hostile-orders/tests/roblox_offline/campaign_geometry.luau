local fs = require("@lune/fs")
local Fixture = require("./geometry_fixture")
local Roblox = require("@lune/roblox")
local Catalog = require("../../src/shared/CampaignCatalog")
local workspace = Fixture.newInstance("Workspace")
local templates = {}
local function cloneStoreModel(key)
	local template = templates[key]
	if not template then
		template = Roblox.deserializeModel(fs.readFile("assets/roblox-model-templates/" .. key .. ".rbxmx"))[1]
		assert(template:GetAttribute("CreatorStoreAssetId") and template:GetAttribute("CreatorStoreModelName"), key)
		local meshes = 0
		for _, part in template:GetDescendants() do
			if part:IsA("BasePart") then
				assert(part.Anchored and not part.CanCollide and not part.CanQuery and not part.CanTouch, key)
			end
			if part:IsA("MeshPart") or part:IsA("SpecialMesh") then
				assert(part.MeshId ~= "", key .. " is missing its Store mesh")
				meshes += 1
			end
			assert(not part:IsA("LuaSourceContainer") and not part:IsA("ProximityPrompt"), key)
		end
		assert(meshes > 0, key)
		templates[key] = template
	end
	local model = Fixture.newInstance("Model")
	model.Name = template.Name
	model.GetAttribute = function(_, name) return template:GetAttribute(name) end
	model.GetDescendants = Fixture.parts
	model.FindFirstChild = function(self, name)
		for _, child in self.Children do
			if child.Name == name then
				return child
			end
		end
		return nil
	end
	for _, original in template:GetDescendants() do
		if original:IsA("BasePart") then
			local copy = Fixture.newInstance(original.ClassName)
			copy.Name = original.Name
			copy.Size = original.Size
			copy.CFrame = original.CFrame
			copy.CanCollide = original.CanCollide
			copy.CanQuery = original.CanQuery
			copy.IsA = function(_, name) return name == "BasePart" end
			copy.Parent = model
		end
	end
	return model
end

local module = Fixture.serverModuleLoader(workspace, {
	Instance = {new = Fixture.newInstance},
	script = {Parent = {
		CampaignLayouts = "CampaignLayouts", CampaignModels = "CampaignModels", RobloxModelAssets = "RobloxModelAssets",
	}},
}, {RobloxModelAssets = {clone = cloneStoreModel}})
local Layouts = module("CampaignLayouts")
local World = module("CampaignWorld")
local Models = module("CampaignModels")
local Cinematics = module("CampaignCinematics")
local CFrame, Vector3 = Roblox.CFrame, Roblox.Vector3

local assertions = 0
local function checked(ok, message)
	assertions += 1
	assert(ok, message)
end

for number, mission in Catalog.Missions do
	local geometry = Fixture.newInstance("Model")
	local origin = Vector3.new(480 * number, 0, 2800)
	local layout = Layouts.get(number)
	World.build(geometry, layout, origin)
	local params = {FilterDescendantsInstances = {geometry}}
	local parts = Fixture.parts(geometry)
	checked(#parts >= 60 and #parts <= 260, ("%s has %d parts outside its stage scenery budget"):format(mission.title, #parts))
	local expectedIndoors = 0
	for _, zone in layout.zones do
		if zone.style == "office" or zone.style == "archive" or zone.style == "clinic" or zone.name == "Executive Chamber" then
			expectedIndoors += 1
		end
	end
	local ceilings, lamps = 0, 0
	local sceneNames = {}
	local sceneMeshes = 0
	for _, child in geometry.Children do
		if child.ClassName == "Model" and child:GetAttribute("CreatorStoreAssetId") then
			sceneMeshes += 1
		end
	end
	checked(sceneMeshes >= #layout.zones * 2, mission.title .. " is missing its authored scene models")
	for index in mission.objectives do
		local key = Models.forObjective(mission.id, index)
		if key and key:match("^Campaign") then
			cloneStoreModel(key)
		end
	end
	for _, part in parts do
		if part.Name == "RoomCeiling" then
			ceilings += 1
		elseif part.Name == "Bulb" and part.Parent.Name == "CampaignCeilingFixture" then
			checked(#part.Children == 1 and part.Children[1].ClassName == "PointLight",
				mission.title .. " has an indoor fixture without a light")
			lamps += 1
		end
		if part.Name == "WaypointSign" then
			for _, child in part.Children do
				local caption = child.Children[1]
				if caption then
					sceneNames[caption.Text] = true
				end
			end
		end
	end

	checked(ceilings == expectedIndoors and lamps == expectedIndoors * 2, mission.title .. " is missing its interior set")
	local function clearFooting(point, expected)
		local footing = workspace:Raycast(point + Vector3.yAxis * 3, -Vector3.yAxis * 5, params)
		checked(footing ~= nil, mission.title .. " has a floor gap at " .. tostring(point))
		checked(math.abs(footing.Position.Y - point.Y) < 0.22, mission.title .. " has a step at a surface join")
		checked(footing.Instance.Name == expected or footing.Instance.Name == "WalkableLanding",
			mission.title .. " has an obstructed walking surface from " .. footing.Instance.Name)
	end

	for _, zone in layout.zones do
		checked(sceneNames[zone.name], zone.name .. " is missing its waypoint sign")
		local checkpoints = {
			World.point(origin, zone, 0, -zone.forwardSize / 2 + 6.5, 0),
			World.point(origin, zone, 0, zone.forwardSize / 2 - 8, 0),
		}
		for _, point in checkpoints do
			clearFooting(point, "WalkableLanding")
			checked(#workspace:GetPartBoundsInBox(CFrame.new(point + Vector3.yAxis * 3), Vector3.new(2.8, 4.5, 2.8),
				params) == 0, zone.name .. " has an obstructed checkpoint or main objective")
		end
	end

	for _, phase in {"Opening", "Ending"} do
		local opening = phase == "Opening"
		local zone = if opening then layout.zones[1] else layout.zones[4]
		local plan = Cinematics.build(number, phase, mission.operator, if opening then mission.opening else mission.ending)
		local function point(coordinates)
			return World.point(origin, zone, coordinates[1], coordinates[2], coordinates[3])
		end
		local function testSightLine(position, focus)
			local eye, target = point(position), point(focus)
			local hit = workspace:Raycast(eye, target - eye, params)
			checked(not hit, plan.name .. " has a blocked shot through " .. (hit and hit.Instance.Name or "nothing"))
			checked(#workspace:GetPartBoundsInBox(CFrame.new(eye), Vector3.new(0.7, 0.7, 0.7), params) == 0,
				plan.name .. " has a camera position intersecting scenery")
		end
		for _, actor in plan.cast do
			clearFooting(point(actor.stand), "WalkableLanding")
		end
		testSightLine(plan.comfort.position, plan.comfort.focus)
		for _, shot in plan.shots do
			for step = 0, 4 do
				local percent = step / 4
				local position = {}
				for axis = 1, 3 do
					position[axis] = shot.from[axis] + (shot.to[axis] - shot.from[axis]) * percent
				end
				testSightLine(position, shot.focus)
			end
		end
	end

	for index, leg in layout.legs do
		local start = origin + Vector3.new(leg.ax, leg.ay, leg.az)
		local finish = origin + Vector3.new(leg.bx, leg.by, leg.bz)
		local direction = Vector3.new(leg.dx, 0, leg.dz)
		local side = Vector3.new(-leg.dz, 0, leg.dx)
		for _, offset in {-4.9, 0, 4.9} do
			for sample = 0, 8 do
				clearFooting(start:Lerp(finish, sample / 8) + side * offset, "ConnectedWalkway")
			end
			local a = start - direction * 5 + side * offset + Vector3.yAxis * 2.85
			local b = finish + direction * 5 + side * offset + Vector3.yAxis * 2.85
			local blocked = workspace:Raycast(a, b - a, params)
			checked(not blocked, mission.title .. " route " .. index .. " is blocked by " .. (blocked and blocked.Instance.Name or "nothing"))
		end

		local before = layout.path[index]
		local after = layout.path[index + 1]
		for _, pair in {{before, start, -1}, {after, finish, 1}} do
			local portal = pair[2] + Vector3.yAxis * 2.85
			local center = origin + Vector3.new(pair[1].x, pair[1].y + 2.85, pair[1].z)
			local approach = workspace:Raycast(center, portal + direction * pair[3] * 0.01 - center, params)
			checked(not approach, mission.title .. " path to " .. (pair[1].name or "landing") .. " is blocked by " .. (approach and approach.Instance.Parent.Name .. "/" .. approach.Instance.Name or "nothing"))
		end
	end
end

print(("Campaign generated geometry passed %d checks over twelve mission environments."):format(assertions))
