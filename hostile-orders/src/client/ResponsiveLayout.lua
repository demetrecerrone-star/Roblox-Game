local ResponsiveLayout = {}

local panelWidth, panelHeight = 872, 438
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

function ResponsiveLayout.hud(viewport, touch, minimap, scoreboard, leftHanded, sideMode)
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
	if cornerAmmo then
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
		ammoX = ammoX, ammoY = math.max(0, ammoY), ammoWidth = ammoWidth,
	}
end

return ResponsiveLayout
