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

function ResponsiveLayout.centered(viewportWidth, requestedWidth, leftEdge, rightEdge)
	local left = math.max(0, leftEdge)
	local right = math.max(left + 1, math.min(viewportWidth, rightEdge))
	local width = math.max(1, math.min(requestedWidth, right - left))
	local x = math.clamp(math.floor((viewportWidth - width) * 0.5), left, right - width)
	return x, width
end

local function placeTouchAmmo(viewport, settings, y, width, height, pad, gap)
	local blocked = {}
	for _, action in ipairs(TouchLayout.actions) do
		local x, centerY, size = TouchLayout.bounds(action.key, viewport, settings)
		x, centerY = x * viewport.X, centerY * viewport.Y
		local radius = size * 0.5 + gap
		if centerY + radius > y and centerY - radius < y + height then
			table.insert(blocked, { left = x - radius, right = x + radius })
		end
	end
	table.sort(blocked, function(a, b)
		return a.left < b.left
	end)
	local right = viewport.X - pad
	table.insert(blocked, { left = right, right = right })
	local ideal = math.floor((viewport.X - width) * 0.5)
	local start, closest, distance = pad, ideal, math.huge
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
	return closest
end

function ResponsiveLayout.hud(viewport, touch, minimap, scoreboard, leftHanded, sideMode, equipment, touchSettings)
	local width, height = math.max(1, viewport.X), math.max(1, viewport.Y)
	local compact = width < 620 or height < 265
	local mapSize = compact and 78 or 104
	local pad = compact and 9 or 15
	local actionWidth = compact and 56 or 65
	local gap = compact and 6 or 7
	local pauseX = width - pad - actionWidth - (scoreboard and actionWidth + gap or 0)
	local scoreX = width - pad - actionWidth
	local cornerAmmo = touch and compact and sideMode and not leftHanded
	local left = minimap and pad + mapSize + gap or pad
	if cornerAmmo then
		left = pad + 132 + gap
	end
	local right = touch and pauseX - gap or width - pad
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
				lastTouchAmmoX = placeTouchAmmo(viewport, touchSettings, ammoY, ammoWidth, ammoHeight, pad, gap)
				lastTouchSettings, lastTouchViewport = touchSettings, viewport
			end
			ammoX = lastTouchAmmoX
		end
	elseif cornerAmmo then
		ammoX, ammoY = pad, 8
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

return ResponsiveLayout
