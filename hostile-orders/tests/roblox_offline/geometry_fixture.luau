-- Anchored box queries for offline geometry checks. Roblox physics and rig navigation require engine tests.
local fs = require('@lune/fs')
local roblox = require('@lune/roblox')

local Fixture = {}
local methods = {}
local metatable = {
	__index = methods,
	__newindex = function(self, key, value)
		if key == 'Parent' and value then
			table.insert(value.Children, self)
		end
		rawset(self, key, value)
	end,
}

function methods:SetAttribute(name, value)
	self.Attributes[name] = value
end

function methods:Destroy()
	self.Destroyed = true
end

function Fixture.newInstance(class)
	return setmetatable({ClassName = class, Children = {}, Attributes = {}, CanCollide = true, CanQuery = true}, metatable)
end

function Fixture.parts(container, result)
	result = result or {}
	for _, child in container.Children do
		if not child.Destroyed then
			if child.ClassName == 'Part' or child.ClassName == 'MeshPart' then
				table.insert(result, child)
			end
			Fixture.parts(child, result)
		end
	end
	return result
end

local axes = {'X', 'Y', 'Z'}

function Fixture.projection(frame, halfSize, axis)
	return math.abs(frame.RightVector[axis]) * halfSize.X
		+ math.abs(frame.UpVector[axis]) * halfSize.Y
		+ math.abs(frame.LookVector[axis]) * halfSize.Z
end

function methods:GetPartBoundsInBox(frame, size, params)
	local hits = {}
	for _, container in params.FilterDescendantsInstances do
		for _, part in Fixture.parts(container) do
			if part.CanCollide then
				local delta = frame.Position - part.CFrame.Position
				local overlaps = true
				for _, axis in axes do
					local limit = Fixture.projection(frame, size / 2, axis)
						+ Fixture.projection(part.CFrame, part.Size / 2, axis)
					if math.abs(delta[axis]) >= limit then
						overlaps = false
						break
					end
				end
				if overlaps then
					table.insert(hits, part)
				end
			end
		end
	end
	return hits
end

function methods:Raycast(origin, direction, params)
	local bestTime, result = 1, nil
	for _, container in params.FilterDescendantsInstances do
		for _, part in Fixture.parts(container) do
			if not part.CanQuery then
				continue
			end
			local offset = part.CFrame:PointToObjectSpace(origin)
			local movement = part.CFrame:VectorToObjectSpace(direction)
			local halfSize = part.Size / 2
			local startTime, endTime = 0, 1
			local normal = roblox.Vector3.new(0, 0, 0)
			for _, axis in axes do
				local delta = movement[axis]
				if math.abs(delta) < 1e-6 then
					if math.abs(offset[axis]) > halfSize[axis] then
						startTime, endTime = 1, 0
						break
					end
				else
					local near = (-halfSize[axis] - offset[axis]) / delta
					local far = (halfSize[axis] - offset[axis]) / delta
					local firstHit = math.min(near, far)
					if firstHit > startTime then
						startTime = firstHit
						local sign = -math.sign(delta)
						normal = roblox.Vector3.new(axis == 'X' and sign or 0, axis == 'Y' and sign or 0, axis == 'Z' and sign or 0)
					end
					endTime = math.min(endTime, math.max(near, far))
				end
			end
			if startTime <= endTime and startTime < bestTime then
				bestTime = startTime
				result = {
					Instance = part,
					Position = origin + direction * startTime,
					Normal = part.CFrame:VectorToWorldSpace(normal),
				}
			end
		end
	end
	return result
end

function methods:GetServerTimeNow()
	return self.Now
end

function Fixture.serverModuleLoader(workspace, overrides, mocks)
	local modules = table.clone(mocks or {})
	local function loadModule(name)
		if not modules[name] then
			local source = fs.readFile(string.format('src/server/%s.lua', name))
			local chunk = assert(loadstring(source, name))
			local globals = {
				CFrame = roblox.CFrame,
				Vector3 = roblox.Vector3,
				Vector2 = roblox.Vector2,
				Color3 = roblox.Color3,
				Enum = roblox.Enum,
				UDim2 = roblox.UDim2,
				Instance = roblox.Instance,
				game = {GetService = function() return workspace end},
				script = {Parent = {MapBuilder = 'MapBuilder', MapLayouts = 'MapLayouts', RobloxModelAssets = 'RobloxModelAssets'}},
				require = loadModule,
				warn = print,
			}
			for key, value in overrides or {} do
				globals[key] = value
			end
			setfenv(chunk, setmetatable(globals, {__index = getfenv(chunk)}))
			modules[name] = chunk()
		end
		return modules[name]
	end
	return loadModule
end

local templates = {}
function Fixture.cloneStoreModel(key)
	local template = templates[key]
	if not template then
		template = roblox.deserializeModel(fs.readFile("assets/roblox-model-templates/" .. key .. ".rbxmx"))[1]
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

return Fixture
