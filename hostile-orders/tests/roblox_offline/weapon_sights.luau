local fs = require("@lune/fs")
local luau = require("@lune/luau")
local roblox = require("@lune/roblox")

local Vector2, Vector3, CFrame = roblox.Vector2, roblox.Vector3, roblox.CFrame
local instances = {}
local compile = luau.load(fs.readFile("src/client/WeaponSights.lua"))
setfenv(compile, setmetatable({ Instance = {
	new = function(kind)
		local object = { ClassName = kind }
		table.insert(instances, object)
		return object
	end,
} }, { __index = function(_, key) return roblox[key] or getfenv()[key] end }))
local sights = compile()

local function close(actual, expected)
	assert(math.abs(actual - expected) < 1e-5, `Expected {expected}, got {actual}`)
end

local function fakeModel(kind, radius)
	return {
		PrimaryPart = { FindFirstChild = function() return { Position = Vector3.new(0.02, 0.25, 0.31) } end },
		GetAttribute = function(_, key)
			return ({ SightType = kind, SightApertureRadius = radius })[key]
		end,
	}
end

for _, kind in ipairs({ "Iron", "Reflex", "Scope" }) do
	local sight = assert(sights.read(fakeModel(kind, 0.10)))
	for _, near in ipairs({ -0.1, -0.3, -0.5 }) do
		local pose = sights.pose(sight, near)
		local aperture = pose:PointToWorldSpace(sight.origin)
		close(aperture.X, 0)
		close(aperture.Y, 0)
		assert(aperture.Z < near - 0.25, "The ocular aperture must render beyond the near plane.")
		assert(sights.aligned(sight, pose))
		local recoil = pose * CFrame.new(0, 0, 0.17)
		assert(sights.aligned(sight, recoil), "Axial ADS recoil must not move the center mark.")
		assert(not sights.aligned(sight, recoil * CFrame.new(0.03, 0, 0)), "A translated weapon is not aligned.")
		assert(not sights.aligned(sight, pose * CFrame.Angles(0, 0.18, 0)), "A rotated weapon is not aligned.")
	end
end
assert(sights.read(fakeModel(nil, 0.12)) == nil)
assert(sights.read(fakeModel("Scope", 0)) == nil)

local function find(name)
	for _, instance in ipairs(instances) do
		if instance.Name == name then
			return instance
		end
	end
	error(`Expected GUI object {name}`)
end

local render = sights.mount({})
local overlay = find("HostileOrdersSightPicture")
local scope = find("Scope")
local reflex = find("Reflex")
local rim = find("LensEdge")
assert(not overlay.Enabled and overlay.DisplayOrder < 7)
assert(overlay.ScreenInsets == roblox.Enum.ScreenInsets.None and not overlay.ClipToDeviceSafeArea)
assert(not render("Iron") and not overlay.Enabled and not reflex.Visible)
assert(not render("Reflex") and overlay.Enabled and reflex.Visible and not scope.Visible)
assert(reflex.Position.X.Scale == 0.5 and reflex.Position.Y.Scale == 0.5)

for _, viewport in ipairs({ Vector2.new(568, 294), Vector2.new(932, 409), Vector2.new(1920, 1080) }) do
	overlay.AbsoluteSize = viewport
	assert(render("Scope") and overlay.Enabled and scope.Visible and not reflex.Visible)
	local radius = sights.scopeRadius(viewport)
	local aimPoint = find("AimPoint")
	close(aimPoint.Position.X.Scale, 0.5)
	close(aimPoint.Position.Y.Scale, 0.5)
	close(rim.Size.X.Offset, rim.Size.Y.Offset)
	assert(rim.Size.X.Offset > radius * 1.9 and rim.Size.X.Offset < radius * 2)
	assert(find("Top").Size.X.Scale == 1 and find("Bottom").Position.Y.Scale == 1)
	assert(find("Bottom").AnchorPoint.Y == 1 and find("Top").Size == find("Bottom").Size)
	local leftCount, rightCount = 0, 0
	for _, instance in ipairs(instances) do
		if instance.Name == "VignetteLeft" or instance.Name == "VignetteRight" then
			assert(instance.Position.X.Offset == 0)
			local y = instance.Position.Y.Offset
			local width, height = instance.Size.X.Offset, instance.Size.Y.Offset
			local index = if instance.Name == "VignetteLeft" then leftCount + 1 else rightCount + 1
			local midpoint = -radius + (index - 0.5) * radius * 2 / 56
			local halfChord = math.sqrt(math.max(0, radius * radius - midpoint * midpoint))
			assert(y >= 0 and y + height <= viewport.Y and width == math.ceil(viewport.X / 2 - halfChord))
			if instance.Name == "VignetteLeft" then
				assert(instance.Position.X.Scale == 0)
				leftCount += 1
			else
				assert(instance.Position.X.Scale == 1 and instance.AnchorPoint.X == 1)
				rightCount += 1
			end
		end
	end
	assert(leftCount == rightCount and leftCount > 24)
end
assert(not render(nil) and not overlay.Enabled and not scope.Visible)

print("Weapon sights passed: centered aim and axial recoil, clear near plane, scope viewport and reticle layout, and optic visibility gates.")
