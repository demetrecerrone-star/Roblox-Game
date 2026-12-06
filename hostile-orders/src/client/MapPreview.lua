local MapPreview = {}
local rgb = Color3.fromRGB

-- Original site-plan illustrations with normalized placements for the vote cards.
local designs = {
	black_harbor = {
		base = rgb(39, 59, 69), ground = rgb(61, 78, 85), building = rgb(106, 132, 140), accent = rgb(224, 144, 83),
		features = {
			{0.48, 0.45, 0.83, 0.73, "ground"},
			{0.24, 0.30, 0.045, 0.25, "accent"}, {0.29, 0.35, 0.035, 0.28, "accent"},
			{0.35, 0.31, 0.038, 0.22, "accent"}, {0.18, 0.34, 0.045, 0.22, "building"},
			{0.57, 0.32, 0.19, 0.36, "building"}, {0.79, 0.32, 0.15, 0.30, "building"},
			{0.60, 0.64, 0.13, 0.19, "building"}, {0.80, 0.68, 0.10, 0.13, "building"},
			{0.23, 0.65, 0.03, 0.28, "accent", 32}, {0.34, 0.69, 0.23, 0.035, "accent", -15},
			{0.36, 0.91, 0.38, 0.013, "building", 0, 0.45},
		},
	},
	lockdown = {
		base = rgb(60, 63, 67), ground = rgb(79, 83, 86), building = rgb(144, 151, 158), accent = rgb(234, 210, 153),
		features = {
			{0.50, 0.45, 0.88, 0.15, "ground"}, {0.38, 0.50, 0.10, 0.91, "ground"},
			{0.70, 0.50, 0.08, 0.91, "ground"}, {0.31, 0.49, 0.32, 0.014, "accent", 0, 0.35},
			{0.23, 0.27, 0.20, 0.26, "ground"}, {0.23, 0.27, 0.070, 0.091, "accent", 36},
			{0.53, 0.25, 0.16, 0.31, "building"}, {0.52, 0.19, 0.11, 0.11, "ground"},
			{0.81, 0.24, 0.14, 0.13, "building"}, {0.81, 0.35, 0.14, 0.058, "building"},
			{0.23, 0.68, 0.18, 0.30, "building"}, {0.23, 0.68, 0.16, 0.035, "ground"},
			{0.52, 0.69, 0.13, 0.19, "ground"}, {0.82, 0.67, 0.08, 0.13, "building"},
			{0.80, 0.82, 0.12, 0.06, "building"},
		},
	},
	dustline = {
		base = rgb(94, 70, 49), ground = rgb(140, 114, 82), building = rgb(182, 159, 121), accent = rgb(240, 183, 106),
		features = {
			{0.49, 0.51, 0.85, 0.73, "ground"},
			{0.27, 0.28, 0.025, 0.21, "accent", 22}, {0.31, 0.28, 0.025, 0.21, "accent", -22},
			{0.29, 0.27, 0.084, 0.034, "accent"},
			{0.50, 0.30, 0.17, 0.23, "building"}, {0.75, 0.28, 0.16, 0.28, "building"},
			{0.25, 0.65, 0.25, 0.27, "building"}, {0.25, 0.65, 0.18, 0.17, "ground"},
			{0.47, 0.62, 0.04, 0.14, "building"}, {0.54, 0.71, 0.06, 0.14, "building"},
			{0.78, 0.65, 0.13, 0.10, "base", -25}, {0.88, 0.70, 0.13, 0.10, "base", 32},
			{0.93, 0.49, 0.12, 0.12, "base", 28},
		},
	},
	ironworks = {
		base = rgb(57, 48, 47), ground = rgb(84, 72, 66), building = rgb(136, 114, 101), accent = rgb(238, 147, 72),
		features = {
			{0.48, 0.5, 0.87, 0.74, "ground"},
			{0.22, 0.32, 0.26, 0.36, "building"},
			{0.22, 0.32, 0.13, 0.22, "base"}, {0.22, 0.31, 0.08, 0.14, "accent"},
			{0.36, 0.32, 0.035, 0.42, "accent", 0, 0.25},
			{0.53, 0.34, 0.16, 0.28, "building"}, {0.79, 0.34, 0.14, 0.25, "building"},
			{0.22, 0.68, 0.12, 0.10, "building"}, {0.50, 0.68, 0.15, 0.23, "building"},
			{0.79, 0.66, 0.15, 0.12, "building"}, {0.66, 0.68, 0.22, 0.023, "accent", 0, 0.18},
		},
	},
	whiteout = {
		base = rgb(57, 78, 93), ground = rgb(134, 159, 172), building = rgb(79, 112, 126), accent = rgb(223, 239, 241),
		features = {
			{0.50, 0.48, 0.88, 0.71, "ground"},
			{0.49, 0.32, 0.19, 0.34, "building"}, {0.48, 0.30, 0.07, 0.17, "accent", 35},
			{0.76, 0.33, 0.16, 0.27, "building"}, {0.23, 0.66, 0.16, 0.21, "building"},
			{0.49, 0.65, 0.19, 0.22, "building"}, {0.49, 0.65, 0.11, 0.12, "base"},
			{0.76, 0.67, 0.10, 0.11, "accent"}, {0.82, 0.7, 0.08, 0.14, "building", -32},
			{0.28, 0.91, 0.31, 0.11, "accent", -12}, {0.70, 0.91, 0.29, 0.13, "accent", 19},
		},
	},
}

local function feature(parent, design, spec)
	local x, y, width, height, role, rotation, transparency = table.unpack(spec)
	local element = Instance.new("Frame")
	element.Name = role
	element.Size = UDim2.fromScale(width, height)
	element.Position = UDim2.fromScale(x, y)
	element.AnchorPoint = Vector2.new(0.5, 0.5)
	element.Rotation = rotation or 0
	element.BorderSizePixel = 0
	element.BackgroundColor3 = design[role]
	element.BackgroundTransparency = transparency or 0
	element.Parent = parent
end

function MapPreview.mount(parent, mapId)
	local existing = parent:FindFirstChild("MapArtwork")
	if existing then
		if existing:GetAttribute("MapId") == mapId then
			return existing
		end
		existing:Destroy()
	end
	local design = designs[mapId]
	if not design then
		return nil
	end
	local art = Instance.new("Frame")
	art.Name = "MapArtwork"
	art.Size = UDim2.fromScale(1, 1)
	art.BackgroundColor3 = design.base
	art.BorderSizePixel = 0
	art.ClipsDescendants = true
	art:SetAttribute("MapId", mapId)
	for _, placement in design.features do
		feature(art, design, placement)
	end
	art.Parent = parent
	return art
end

return MapPreview
