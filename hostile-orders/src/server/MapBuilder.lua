local RobloxModelAssets = require(script.Parent.RobloxModelAssets)

local MapBuilder = {}
MapBuilder.__index = MapBuilder

local white = Color3.fromRGB(235, 236, 228)
local railSize = 0.4

function MapBuilder.new(parent, palette)
	return setmetatable({Parent = parent, Palette = palette, ChartCount = 0}, MapBuilder)
end

function MapBuilder:ChartFootprint(x, z, width, depth, kind)
	self.ChartCount += 1
	self.Parent:SetAttribute("ChartCenter" .. self.ChartCount, Vector3.new(x, 0, z))
	self.Parent:SetAttribute("ChartSize" .. self.ChartCount, Vector3.new(width, 0, depth))
	self.Parent:SetAttribute("ChartKind" .. self.ChartCount, kind or "Structure")
end

function MapBuilder:Part(name, size, position, role, options)
	options = options or {}
	local material = self.Palette[role]
	local part = Instance.new("Part")
	part.Name = name
	part.Color = options.Color or material[1]
	part.Material = options.Material or material[2]
	part.Size = size
	part.CFrame = typeof(position) == "CFrame" and position or CFrame.new(position)
	part.Anchored = true
	part.CanCollide = options.Collide ~= false
	part.CanTouch = false
	part.CanQuery = part.CanCollide or options.Query == true
	part.CastShadow = options.Shadow ~= false
	part.Shape = options.Shape or Enum.PartType.Block
	part.Reflectance = options.Reflectance or 0
	part.Transparency = options.Transparency or 0
	if options.WallRun then
		part:SetAttribute("HostileOrdersWallRun", true)
		part:SetAttribute("WallRunnable", true)
	end
	if options.Vault then
		part:SetAttribute("Vaultable", true)
	end
	part.Parent = self.Parent
	return part
end

function MapBuilder:Detail(name, size, position, role, options)
	local visual = table.clone(options or {})
	visual.Collide = false
	visual.Query = false
	visual.Shadow = visual.Shadow == true
	local part = self:Part(name, size, position, role, visual)
	part:SetAttribute("MapDetail", true)
	return part
end

function MapBuilder:Prop(key, frame, scale)
	local model = RobloxModelAssets.clone(key)
	if not model then
		return nil
	end
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") then
			local rest = part.CFrame
			part.Size *= scale
			part.CFrame = frame * CFrame.new(rest.Position * scale) * (rest - rest.Position)
			part:SetAttribute("MapDetail", true)
		end
	end
	model.Parent = self.Parent
	return model
end

function MapBuilder:Pipe(name, from, to, diameter, role)
	local middle = (from + to) / 2
	local direction = (to - from).Unit
	local up = math.abs(direction:Dot(Vector3.yAxis)) > 0.99 and Vector3.xAxis or Vector3.yAxis
	local frame = CFrame.lookAt(middle, to, up) * CFrame.Angles(0, math.pi / 2, 0)
	return self:Detail(name, Vector3.new((to - from).Magnitude, diameter, diameter), frame, role,
		{Shape = Enum.PartType.Cylinder})
end

function MapBuilder:Mark(name, x, z, width, depth, options)
	options = options or {}
	local position = CFrame.new(x, (options.Y or 0) + 0.035, z) * CFrame.Angles(0, options.Angle or 0, 0)
	return self:Detail(name, Vector3.new(width, 0.06, depth), position, options.Role or "Accent", options)
end

function MapBuilder:Deck(name, x, z, width, depth, top, role, gap)
	local function slab(left, right, front, back)
		if right > left and back > front then
			self:Part(name, Vector3.new(right - left, 1, back - front),
				Vector3.new((left + right) / 2, top - 0.5, (front + back) / 2), role)
		end
	end
	local left, right = x - width / 2, x + width / 2
	local front, back = z - depth / 2, z + depth / 2
	if gap then
		slab(left, gap[1], front, back)
		slab(gap[2], right, front, back)
		slab(gap[1], gap[2], front, gap[3])
		slab(gap[1], gap[2], gap[4], back)
	else
		slab(left, right, front, back)
	end
end

function MapBuilder:Wall(name, from, to, height, role, openings, wallRun)
	local delta = to - from
	local length = delta.Magnitude
	local direction = delta.Unit
	local function segment(start, finish, bottom, top)
		if finish > start and top > bottom then
			local center = from + direction * ((start + finish) / 2) + Vector3.yAxis * ((bottom + top) / 2)
			local frame = CFrame.lookAt(center, center + direction)
			self:Part(name, Vector3.new(1.5, top - bottom, finish - start), frame, role,
				{WallRun = wallRun and bottom == 0 and finish - start >= 10})
		end
	end
	local cursor = 0
	for _, opening in openings or {} do
		local start = length / 2 + opening[1] - opening[2] / 2
		local finish = start + opening[2]
		assert(start > cursor and finish < length, "Invalid wall opening for " .. name)
		segment(cursor, start, 0, height)
		segment(start, finish, opening[3], height)
		cursor = finish
	end
	segment(cursor, length, 0, height)
end

function MapBuilder:Rail(name, from, to)
	local function beam(lower, upper)
		local center = (lower + upper) / 2
		self:Part(name, Vector3.new(railSize, railSize, (upper - lower).Magnitude),
			CFrame.lookAt(center, upper), "Trim")
	end
	beam(from + 4 * Vector3.yAxis, to + 4 * Vector3.yAxis)
	beam(from + 2 * Vector3.yAxis, to + 2 * Vector3.yAxis)
	local count = math.max(1, math.ceil((to - from).Magnitude / 12))
	for index = 0, count do
		self:Part(name .. " Post", Vector3.new(railSize, 4, railSize),
			from:Lerp(to, index / count) + 2 * Vector3.yAxis, "Trim")
	end
end

function MapBuilder:Stairs(name, x, z, y, rise, run, facing, width)
	local steps = math.ceil(rise / 0.7)
	local stepRise = rise / steps
	local stepRun = run / steps
	local direction = Vector3.new(0, 0, facing)
	local origin = Vector3.new(x, y, z)
	for index = 1, steps do
		local center = origin + direction * ((index - 0.5) * stepRun)
		local treadHeight = index * stepRise
		local treadDepth = stepRun + 0.15
		self:Part(name .. " Tread", Vector3.new(width, treadHeight, treadDepth),
			center + Vector3.yAxis * (treadHeight / 2), "Trim")
	end
	for _, side in {-1, 1} do
		local base = origin + Vector3.xAxis * (width / 2 * side)
		self:Rail(name .. " Rail", base, base + direction * run + rise * Vector3.yAxis)
	end
end

function MapBuilder:Sign(name, position, width, height, face)
	local board = self:Part(name, Vector3.new(width, height, 0.25), position, "Trim", {Collide = false})
	local gui = Instance.new("SurfaceGui")
	gui.Face = face or Enum.NormalId.Front
	gui.LightInfluence = 0.2
	gui.PixelsPerStud = 24
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.Parent = board
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Text = string.upper(name)
	label.TextColor3 = white
	label.TextScaled = true
	label.Font = Enum.Font.GothamBold
	label.Parent = gui
end

function MapBuilder:Light(position, brightness, range)
	local fixture = self:Part("Utility Light", Vector3.new(6, 0.3, 1), position,
		"Lamp", {Collide = false, Shadow = false})
	local light = Instance.new("PointLight")
	light.Color = fixture.Color
	light.Range = range or 30
	light.Brightness = brightness or 1.2
	light.Parent = fixture
end

function MapBuilder:Facade(name, from, to, outward, height, opening, style, upper)
	local direction = (to - from).Unit
	local length = (to - from).Magnitude
	local function band(label, offset, y, width, tall, role, depth, profile)
		local position = (from + to) / 2 + direction * offset + Vector3.yAxis * y + outward * (0.78 + depth / 2)
		local frame = CFrame.lookAt(position, position + direction)
		self:Detail(name .. " " .. label, Vector3.new(depth, tall, width), frame, role, profile)
	end
	band("Fascia", 0, height - 0.55, length + 0.9, 1.08, "Panel", 0.45)
	if opening then
		local offset, openingWidth, openingHeight = table.unpack(opening)
		band("Header", offset, openingHeight + 0.31, openingWidth + 1.1, 0.56, "Accent", 0.16)
		for _, side in {-1, 1} do
			band("Door Jamb", offset + (openingWidth / 2 + 0.25) * side, openingHeight / 2,
				0.46, openingHeight, "Trim", 0.34)
		end
	end
	if style == "Shelter" then
		return
	end
	if style == "Glazed" and not opening then
		band("Upper Glazing", 0, height * 0.51, length - 9, 4.4, "Glazing", 0.16, {Reflectance = 0.12})
		band("Transom", 0, height * 0.48, length - 9, 0.3, "Panel", 0.24)
		return
	end
	local inset = opening and (length - opening[2]) / 4 or length / 3
	local span = math.max(4, inset * 0.72)
	local windowY = height * (upper and 0.52 or 0.66)
	for _, side in {-1, 1} do
		local offset = side * (length / 2 - inset)
		if style == "Glazed" or style == "Barracks" then
			band("Glazing", offset, windowY, span, 3.8, "Glazing", 0.18, {Reflectance = 0.1})
			band("Sill", offset, windowY - 1.85, span + 0.8, 0.36, "Panel", 0.4)
		elseif style == "Bunker" then
			band("Glazing Strip", offset, windowY, span, 1.35, "Glazing", 0.21)
		else
			band("Vent Plate", offset, windowY, span, 2.3, "Panel", 0.16)
			band("Vent Opening", offset, windowY, span * 0.88, 0.68, "Glazing", 0.27)
		end
	end
end

function MapBuilder:Building(name, x, z, width, depth, layout)
	layout = layout or {}
	self:ChartFootprint(x, z, width, depth)
	local levelCount = layout.Levels or 1
	local floorHeight = layout.Height or 14
	local openWidth = layout.Wide and 18 or 12
	local doorHeight = 12
	local left, right, front, back = x - width / 2, x + width / 2, z - depth / 2, z + depth / 2
	local function shell(y, height, exterior)
		local walls = {
			{Vector3.new(left, y, front), Vector3.new(right, y, front), 0, -Vector3.zAxis},
			{Vector3.new(left, y, back), Vector3.new(right, y, back), 0, Vector3.zAxis},
			{Vector3.new(left, y, front), Vector3.new(left, y, back), -depth / 5, -Vector3.xAxis},
			{Vector3.new(right, y, front), Vector3.new(right, y, back), depth / 5, Vector3.xAxis},
		}
		for index, wall in walls do
			local role = layout.Open and "Trim" or "Wall"
			local widthAtWall = index <= 2 and openWidth or 9
			if layout.Open then
				widthAtWall = (wall[2] - wall[1]).Magnitude * 0.65
				wall[3] = 0
			end
			local openings = exterior and {{wall[3], widthAtWall, doorHeight}} or {}
			self:Wall(name .. " Wall", wall[1], wall[2], height, role, openings, exterior)
			if layout.Style and index <= 2 then
				self:Facade(name, wall[1], wall[2], wall[4], height, openings[1], layout.Style, not exterior)
			end
		end
	end

	shell(0, floorHeight, true)
	local deckCount = levelCount - 1 + (layout.Roof and 1 or 0)
	for level = 1, deckCount do
		local y = level * floorHeight
		local stairOffset = level % 2 == 1 and width / 2 - 10 or -width / 2 + 10
		local stairX = x + stairOffset
		local stairStart = z - 15
		local run = 30
		local gap = {stairX - 5, stairX + 5, stairStart - 1, stairStart + run}
		local deckWidth = width
		local deckX = x
		if layout.Mezzanine and level == 1 then
			deckWidth = width * 0.56
			deckX = right - deckWidth / 2
		end
		self:Deck(name .. " Upper Deck", deckX, z, deckWidth, depth, y, "Floor", gap)
		self:Stairs(name .. " Stair", stairX, stairStart, y - floorHeight, floorHeight, run, 1, 8)
		self:Rail("Stairwell Guard", Vector3.new(gap[1], y, gap[3]), Vector3.new(gap[2], y, gap[3]))
		self:Rail("Stairwell Guard", Vector3.new(gap[1], y, gap[3]), Vector3.new(gap[1], y, gap[4]))
		self:Rail("Stairwell Guard", Vector3.new(gap[2], y, gap[3]), Vector3.new(gap[2], y, gap[4]))
		self:Light(Vector3.new(x - width / 7, y - 1.25, z + depth / 4))
		if level < levelCount then
			shell(y, floorHeight, false)
		end
		if layout.Mezzanine and level == 1 then
			local edge = deckX - deckWidth / 2
			self:Rail("Mezzanine Guard", Vector3.new(edge, y, front), Vector3.new(edge, y, back))
		end
	end

	local top = floorHeight * levelCount
	if layout.Roof then
		local a = Vector3.new(left, top, front)
		local b = Vector3.new(right, top, front)
		local c = Vector3.new(right, top, back)
		local d = Vector3.new(left, top, back)
		self:Rail("Roof Guard", a, b)
		self:Rail("Roof Guard", b, c)
		self:Rail("Roof Guard", c, d)
		self:Rail("Roof Guard", d, a)
	else
		self:Deck(name .. " Roof", x, z, width + 1, depth + 1, top, "Trim")
	end
	self:Light(Vector3.new(x, top - 1.25, z))
	self:Sign(name, Vector3.new(x, math.min(13, floorHeight - 0.5), front - 0.85), math.min(28, width - 2), 1.7)
	if layout.Rooms then
		local middle = Vector3.new(x - width / 5, 0, z)
		self:Wall(name .. " Partition", middle - Vector3.zAxis * depth * 0.34,
			middle + Vector3.zAxis * depth * 0.34, 8, "Wall", {{0, 7, 7.5}}, false)
	end
end

function MapBuilder:Crate(x, z, width, height, depth, role, y)
	local center = Vector3.new(x, (y or 0) + height / 2, z)
	self:Part("Modular Cover", Vector3.new(width, height, depth), center, role,
		{Vault = height <= 4.5, WallRun = height >= 8 and math.max(width, depth) >= 10})
	for _, offset in {-0.37, 0.37} do
		self:Part("Corner Frame", Vector3.new(0.55, height + 0.12, depth + 0.12),
			center + Vector3.xAxis * (width * offset), "Trim", {Collide = false})
	end
end

function MapBuilder:Accent(name, x, z, width, y, depth)
	self:Part(name, Vector3.new(width, 0.12, depth), Vector3.new(x, y + 0.06, z),
		"Accent", {Collide = false, Shadow = false})
end

return MapBuilder
