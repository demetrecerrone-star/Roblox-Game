local TouchLayout = {}

TouchLayout.actions = {
	{ key = "fire", label = "FIRE", right = 45, bottom = 122, size = 66 },
	{ key = "aim", label = "AIM", right = 45, bottom = 196, size = 48 },
	{ key = "swap", label = "SWAP", right = 112, bottom = 55, size = 48 },
	{ key = "reload", label = "LOAD", right = 112, bottom = 113, size = 48 },
	{ key = "stance", label = "LOW", right = 170, bottom = 55, size = 48 },
	{ key = "sprint", label = "RUN", right = 170, bottom = 113, size = 48 },
	{ key = "melee", label = "MELEE", right = 228, bottom = 55, size = 48 },
	{ key = "inspect", label = "INSPECT", right = 228, bottom = 113, size = 48 },
	{ key = "lethal", label = "LETHAL", right = 103, bottom = 175, size = 48 },
	{ key = "tactical", label = "TACT", right = 161, bottom = 175, size = 48 },
}

local byKey = {}
for _, action in ipairs(TouchLayout.actions) do
	byKey[action.key] = action
end

function TouchLayout.bounds(key, viewport, options)
	local action = byKey[key]
	local height = math.max(1, viewport.Y)
	local width = math.max(1, viewport.X)
	local leftShift = options.touchLeftHanded and math.min(54, height * 0.16) or 0
	local scale = math.min(math.min(1, height / 326, width / 570) * options.touchScale,
		math.max(0.01, (height - leftShift - 4) / 220))
	local size = math.min(action.size * scale, width, height)
	local x = width - action.right * scale
	local y = height - action.bottom * scale
	if options.touchLeftHanded then
		x = width - x
		-- Leave room for Roblox's native movement stick at the bottom left.
		y -= leftShift
	end
	local offset = options.touchOffsets[key]
	if offset then
		x += offset.x * width
		y += offset.y * height
	end
	local marginX = math.min(size * 0.5 + 4, width * 0.5)
	local marginY = math.min(size * 0.5 + 4, height * 0.5)
	return math.clamp(x, marginX, width - marginX) / width,
		math.clamp(y, marginY, height - marginY) / height, size
end

function TouchLayout.apply(button, key, viewport, options, sizeFactor)
	local x, y, size = TouchLayout.bounds(key, viewport, options)
	local factor = sizeFactor or 1
	button.AnchorPoint = Vector2.new(0.5, 0.5)
	button.Position = UDim2.fromScale(x, y)
	button.Size = UDim2.fromOffset(size * factor, size * factor)
	button.BackgroundTransparency = 1 - options.touchOpacity * 0.8
end

return TouchLayout
