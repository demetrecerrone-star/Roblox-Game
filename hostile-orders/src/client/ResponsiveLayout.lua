local TouchLayout = require(script.Parent.TouchLayout)

local ResponsiveLayout = {}

local panelWidth, panelHeight = 872, 438
local lastTouchSettings, lastTouchViewport, lastTouchAmmoX
ResponsiveLayout.PanelWidth = panelWidth
ResponsiveLayout.PanelHeight = panelHeight

function ResponsiveLayout.panel(viewport, density, scrolling, gamepad)
	local x = gamepad and math.clamp(math.floor(viewport.X * 0.025), 11, 40) or 11
	local y = gamepad and math.clamp(math.floor(viewport.Y * 0.025), 8, 24) or 8
	local width = math.max(1, viewport.X - 2 * x)
	local height = math.max(1, viewport.Y - 2 * y)
	local wideScale = math.min(width / panelWidth, 1.1)
	local tallScale = height / panelHeight
	local preferred = scrolling and math.max(tallScale, 0.76) or tallScale
	local scale = math.max(0.001, math.min(wideScale, preferred) * math.min(density, 1))
	local contentHeight = math.ceil(panelHeight * scale - 0.0001)
	return {
		x = x, y = y, width = width, height = height, scale = scale,
		top = math.max(0, math.floor((height - contentHeight) * 0.5)),
		canvasHeight = math.max(height, contentHeight),
		scrolls = scrolling and contentHeight > height,
	}
end

function ResponsiveLayout.nativeMenu(viewport, maximumWidth, gamepad)
	local x = if gamepad then math.clamp(math.floor(viewport.X * 0.025), 11, 40) else 11
	local y = if gamepad then math.clamp(math.floor(viewport.Y * 0.025), 8, 24) else 8
	local width, height = math.max(1, viewport.X - 2 * x), math.max(1, viewport.Y - 2 * y)
	return { x = x, y = y, width = width, height = height, contentWidth = math.min(width, maximumWidth) }
end

function ResponsiveLayout.centered(viewportWidth, requestedWidth, leftEdge, rightEdge)
	local left = math.max(0, leftEdge)
	local right = math.max(left + 1, math.min(viewportWidth, rightEdge))
	local width = math.max(1, math.min(requestedWidth, right - left))
	local x = math.clamp(math.floor((viewportWidth - width) * 0.5), left, right - width)
	return x, width
end

local function touchColumns(viewport, settings, y, height, gap)
	local blocked = {}
	for _, action in ipairs(TouchLayout.actions) do
		local x, centerY, size = TouchLayout.bounds(action.key, viewport, settings)
		x, centerY = x * viewport.X, centerY * viewport.Y
		local radius = size * 0.5 + gap
		if centerY + radius > y and centerY - radius < y + height then
			table.insert(blocked, { left = x - radius, right = x + radius })
		end
	end
	return blocked
end

local function sortedColumns(blocked)
	table.sort(blocked, function(a, b)
		return a.left < b.left
	end)
	return blocked
end

local function centerGap(viewportWidth, blocked, width, pad)
	local right = viewportWidth - pad
	local ideal = math.floor((viewportWidth - width) * 0.5)
	local start, closest, distance = pad, nil, math.huge
	for _, interval in ipairs(blocked) do
		local finish = math.min(right, math.floor(interval.left))
		if finish - start >= width then
			local candidate = math.clamp(ideal, start, finish - width)
			if math.abs(candidate - ideal) < distance then
				closest, distance = candidate, math.abs(candidate - ideal)
			end
		end
		start = math.max(start, math.ceil(interval.right))
	end
	if right - start >= width then
		local candidate = math.clamp(ideal, start, right - width)
		if math.abs(candidate - ideal) < distance then
			closest = candidate
		end
	end
	return closest
end

function ResponsiveLayout.isCompact(viewport)
	return viewport.X < 620 or viewport.Y < 265
end

function ResponsiveLayout.hud(viewport, touch, minimap, scoreboard, leftHanded, sideMode, equipment, touchSettings, zombies)
	local width, height = math.max(1, viewport.X), math.max(1, viewport.Y)
	local compact = ResponsiveLayout.isCompact(viewport)
	local mapSize = compact and 78 or 104
	local pad = compact and 9 or 15
	local actionWidth = compact and 56 or 65
	local gap = compact and 6 or 7
	local pauseX = width - pad - actionWidth - (scoreboard and actionWidth + gap or 0)
	local scoreX = width - pad - actionWidth
	local cornerAmmo = touch and compact and sideMode and (not leftHanded or zombies)
	local left = minimap and pad + mapSize + gap or pad
	local right = touch and pauseX - gap or width - pad
	if cornerAmmo then
		if leftHanded then
			right -= 132 + gap
		else
			left = pad + 132 + gap
		end
	end
	local clockX, clockWidth = ResponsiveLayout.centered(width, 290, left, right)
	local noticeX, noticeWidth = ResponsiveLayout.centered(width, 330, left, width - pad)
	local healthWidth = compact and 105 or 118
	local ammoWidth = compact and 132 or 181
	local healthX = touch and leftHanded and width - pad - healthWidth or pad
	local healthY = touch and (minimap and not leftHanded and mapSize + 15 or 61) or height - 66
	local ammoX = width - pad - ammoWidth
	local ammoY = height - 62
	local ammoHeight = equipment and 78 or 49
	if equipment then
		ammoY = math.max(0, height - pad - ammoHeight)
		if touch then
			if touchSettings ~= lastTouchSettings or viewport ~= lastTouchViewport then
				lastTouchAmmoX = centerGap(width, sortedColumns(touchColumns(viewport, touchSettings, ammoY, ammoHeight, gap)), ammoWidth, pad)
					or math.floor((width - ammoWidth) * 0.5)
				lastTouchSettings, lastTouchViewport = touchSettings, viewport
			end
			ammoX = lastTouchAmmoX
		end
	elseif cornerAmmo then
		ammoX, ammoY = if leftHanded then math.max(pad, pauseX - gap - ammoWidth) else pad, 8
	elseif touch and not leftHanded then
		if compact then
			ammoX = math.max(pad, math.floor((width - ammoWidth) * 0.5))
			ammoY = 86
		else
			ammoX = width - 385
		end
	end
	return {
		mapSize = mapSize, pad = pad, actionWidth = actionWidth, scoreX = scoreX, pauseX = pauseX,
		clockX = clockX, clockWidth = clockWidth, noticeX = noticeX, noticeWidth = noticeWidth,
		healthX = healthX, healthY = math.max(0, healthY), healthWidth = healthWidth,
		ammoX = ammoX, ammoY = math.max(0, ammoY), ammoWidth = ammoWidth, ammoHeight = ammoHeight,
	}
end

function ResponsiveLayout.zombiesUpgrades(viewport, touchSettings, count, obstacles)
	local compact = ResponsiveLayout.isCompact(viewport)
	local pad = if compact then 9 else 15
	local height, gap = 22, 4
	local candidates = if compact then { 54, 40, 32 } else { 109, 68, 40, 32 }
	for _, y in ipairs({ viewport.Y - pad - height, viewport.Y - height, viewport.Y - pad - height - 26 }) do
		if y < viewport.Y * 0.5 + 15 then
			continue
		end
		local blocked = if touchSettings then touchColumns(viewport, touchSettings, y, height, gap) else {}
		for _, frame in ipairs(obstacles) do
			if frame.Visible then
				local position, size = frame.Position, frame.Size
				local x, top = position.X.Offset, position.Y.Offset
				if top < y + height + gap and top + size.Y.Offset + gap > y then
					table.insert(blocked, { left = x - gap, right = x + size.X.Offset + gap })
				end
			end
		end
		sortedColumns(blocked)
		for _, badgeWidth in ipairs(candidates) do
			local width = badgeWidth * count + gap * (count - 1)
			local x = centerGap(viewport.X, blocked, width, pad)
			if x then
				return { x = x, y = y, width = width, height = height, badgeWidth = badgeWidth, gap = gap }
			end
		end
	end
	return nil
end

return ResponsiveLayout
