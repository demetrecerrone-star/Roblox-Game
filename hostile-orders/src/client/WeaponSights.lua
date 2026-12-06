local WeaponSights = {}

local maskColor = Color3.fromRGB(9, 12, 13)
local rimColor = Color3.fromRGB(40, 47, 47)
local reticleColor = Color3.fromRGB(222, 227, 213)
local dotColor = Color3.fromRGB(244, 119, 89)
local maskBands = 56

function WeaponSights.read(model)
	local reference = model.PrimaryPart:FindFirstChild("AimReference")
	local kind = model:GetAttribute("SightType")
	local radius = model:GetAttribute("SightApertureRadius")
	if not reference or (kind ~= "Iron" and kind ~= "Reflex" and kind ~= "Scope")
		or type(radius) ~= "number" or radius <= 0 then
		return nil
	end
	return { kind = kind, origin = reference.Position, radius = radius }
end

function WeaponSights.pose(sight, nearPlane)
	local eyeRelief = if sight.kind == "Scope" then 0.77 else 0.94
	local distance = math.max(math.abs(nearPlane) + 0.27, eyeRelief)
	-- The aperture lies on the camera's actual center ray. The bore uses local -Z.
	return CFrame.new(-sight.origin - Vector3.new(0, 0, distance))
end

function WeaponSights.aligned(sight, pose)
	local center = pose:PointToWorldSpace(sight.origin)
	return center.Z < 0 and pose.LookVector.Z < -0.999
		and Vector2.new(center.X, center.Y).Magnitude <= math.min(0.018, sight.radius * 0.15)
end

function WeaponSights.scopeRadius(viewport)
	return math.min(viewport.X, viewport.Y) * 0.414
end

local function frame(parent, name, color)
	local element = Instance.new("Frame")
	element.Name = name
	element.BackgroundColor3 = color or maskColor
	element.BorderSizePixel = 0
	element.Parent = parent
	return element
end

local function rounded(element)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.5, 0)
	corner.Parent = element
end

local function box(element, x, y, width, height)
	element.Position = UDim2.new(0.5, x, 0.5, y)
	element.Size = UDim2.fromOffset(math.max(0, width), math.max(0, height))
end

local function centerBox(element, x, y, width, height)
	element.AnchorPoint = Vector2.new(0.5, 0.5)
	box(element, x, y, width, height)
end

local function dot(parent, name, diameter, color, outline)
	local element = frame(parent, name, outline)
	centerBox(element, 0, 0, diameter + 2, diameter + 2)
	rounded(element)
	local light = frame(element, "Center", color)
	centerBox(light, 0, 0, diameter, diameter)
	rounded(light)
	return element
end

function WeaponSights.mount(playerGui)
	local overlay = Instance.new("ScreenGui")
	overlay.Name = "HostileOrdersSightPicture"
	overlay.ResetOnSpawn = false
	overlay.IgnoreGuiInset = true
	overlay.ScreenInsets = Enum.ScreenInsets.None
	overlay.SafeAreaCompatibility = Enum.SafeAreaCompatibility.None
	overlay.ClipToDeviceSafeArea = false
	-- MatchHud's flash, hit feedback, and safe-area controls render in layers 7 and 8.
	overlay.DisplayOrder = 6
	overlay.Enabled = false
	overlay.Parent = playerGui

	local reflex = dot(overlay, "Reflex", 3, dotColor, maskColor)
	reflex.Visible = false
	local scope = frame(overlay, "Scope")
	scope.BackgroundTransparency = 1
	scope.Size = UDim2.fromScale(1, 1)
	scope.Visible = false
	local top, bottom = frame(scope, "Top"), frame(scope, "Bottom")
	bottom.AnchorPoint = Vector2.new(0, 1)
	bottom.Position = UDim2.fromScale(0, 1)
	local mask = {}
	for index = 1, maskBands do
		mask[index] = { left = frame(scope, "VignetteLeft"), right = frame(scope, "VignetteRight") }
		mask[index].right.AnchorPoint = Vector2.new(1, 0)
	end
	local glassEdge = frame(scope, "LensEdge")
	glassEdge.BackgroundTransparency = 1
	rounded(glassEdge)
	local edge = Instance.new("UIStroke")
	edge.Color = rimColor
	edge.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	edge.Parent = glassEdge

	local horizontal = {}
	local vertical = {}
	for index = 1, 2 do
		horizontal[index] = frame(scope, "Windage", reticleColor)
		horizontal[index].BackgroundTransparency = 0.17
		vertical[index] = frame(scope, "Elevation", reticleColor)
		vertical[index].BackgroundTransparency = 0.17
	end
	dot(scope, "AimPoint", 2, reticleColor, maskColor)

	local previousKind, previousViewport, scopeReady
	return function(kind)
		if kind ~= previousKind then
			overlay.Enabled = kind == "Reflex" or kind == "Scope"
			reflex.Visible = kind == "Reflex"
			scope.Visible = kind == "Scope"
			previousKind = kind
		end
		if kind ~= "Scope" then
			return false
		end
		-- Camera.ViewportSize excludes device cutouts. This GUI covers the rendered viewport.
		local viewport = overlay.AbsoluteSize
		if viewport == previousViewport then
			return scopeReady
		end
		previousViewport = viewport
		scopeReady = viewport.X > 2 and viewport.Y > 2
		if not scopeReady then
			return false
		end

		local radius = WeaponSights.scopeRadius(viewport)
		local halfWidth, halfHeight = viewport.X / 2, viewport.Y / 2
		top.Size = UDim2.new(1, 0, 0, math.ceil(halfHeight - radius))
		bottom.Size = top.Size
		local height = radius * 2 / maskBands
		-- Unrotated bands cover the periphery. The circular rim conceals their edges.
		for index, band in ipairs(mask) do
			local y = -radius + (index - 1) * height
			local midpoint = y + height / 2
			local halfChord = math.sqrt(math.max(0, radius * radius - midpoint * midpoint))
			local topPixel = math.floor(halfHeight + y)
			local bottomPixel = math.ceil(halfHeight + y + height)
			band.left.Position = UDim2.fromOffset(0, topPixel)
			band.right.Position = UDim2.new(1, 0, 0, topPixel)
			band.left.Size = UDim2.fromOffset(math.ceil(halfWidth - halfChord), bottomPixel - topPixel)
			band.right.Size = band.left.Size
		end
		centerBox(glassEdge, 0, 0, radius * 2 - height, radius * 2 - height)
		edge.Thickness = math.max(2, height + 1)
		for index = 1, 2 do
			local side = if index == 1 then -1 else 1
			local length = radius * 0.53
			local distance = length / 2 + 5
			centerBox(horizontal[index], side * distance, 0, length, 1)
			centerBox(vertical[index], 0, side * distance, 1, length)
		end
		return true
	end
end

return WeaponSights
