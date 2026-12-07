local UserInputService = game:GetService("UserInputService")

local Presentation = require(script.Parent.Presentation)
local Color = Presentation.Color
local TitleMenu = {}

local function place(control, x, y, width, height)
	control.Position = UDim2.fromOffset(x, y)
	control.Size = UDim2.fromOffset(width, height)
end

local function drawFallback(art)
	local rgb = Color3.fromRGB
	local fallback = Presentation.frame(art, "TitleFallback", UDim2.fromScale(0, 0), UDim2.fromScale(1, 1), rgb(255, 255, 255))
	local gradient = Instance.new("UIGradient")
	gradient.Color = ColorSequence.new(rgb(51, 74, 69), rgb(22, 32, 37))
	gradient.Rotation = 26
	gradient.Parent = fallback

	local function shape(name, x, y, w, h, color)
		return Presentation.frame(fallback, name, UDim2.fromScale(x, y), UDim2.fromScale(w, h), color)
	end
	local function beam(x1, y1, x2, y2, thickness)
		local dx, dy = x2 - x1, (y2 - y1) * 9 / 16
		local girder = shape("HarborGirder", (x1 + x2) * 0.5, (y1 + y2) * 0.5,
			math.sqrt(dx * dx + dy * dy), thickness, rgb(30, 45, 47))
		girder.AnchorPoint = Vector2.new(0.5, 0.5)
		girder.Rotation = math.deg(math.atan2(dy, dx))
	end

	-- A harbor silhouette keeps the title screen presentable while Roblox is fetching the key art.
	beam(0.77, 0.17, 0.77, 0.84, 0.043)
	beam(0.61, 0.39, 0.97, 0.39, 0.038)
	beam(0.77, 0.17, 0.61, 0.39, 0.016)
	beam(0.77, 0.17, 0.97, 0.39, 0.016)
	beam(0.70, 0.39, 0.70, 0.58, 0.012)
	beam(0.75, 0.39, 0.75, 0.58, 0.012)
	shape("HarborCargo", 0.675, 0.56, 0.10, 0.10, rgb(78, 91, 73))
	shape("HarborQuay", 0, 0.85, 1, 0.15, rgb(23, 34, 36))
	shape("HarborHorizon", 0, 0.85, 1, 0.012, rgb(80, 103, 93))
	shape("HarborWarehouse", 0.82, 0.69, 0.16, 0.16, rgb(34, 47, 48))
	for index = 0, 2 do
		shape("HarborWindow", 0.84 + index * 0.044, 0.73, 0.025, 0.032, rgb(187, 155, 103))
	end

	local mark = shape("TitleWordmarkAccent", 0.061, 0.25, 0.009, 0.43, Color.Accent)
	mark.ZIndex = 2
	local function word(name, text, y, color)
		local wordmark = Presentation.label(fallback, text, UDim2.fromScale(0.09, y), UDim2.fromScale(0.55, 0.235), 48, color, true)
		wordmark.Name = name
		wordmark.Font = Enum.Font.GothamBlack
		wordmark.TextScaled = true
		wordmark.TextTruncate = Enum.TextTruncate.None
		wordmark.ZIndex = 2
	end
	word("TitleWordmarkHostile", "HOSTILE", 0.23, Color.Text)
	word("TitleWordmarkOrders", "ORDERS", 0.455, Color.Accent)
	return fallback
end

function TitleMenu.open(parent, state, onPlay, onSettings)
	local art = Presentation.frame(parent, "TitleKeyArt", UDim2.fromOffset(0, 0), UDim2.fromOffset(0, 0), Color.Background)
	art.ClipsDescendants = true
	Presentation.stroke(art)
	local fallback = drawFallback(art)

	local artwork = Instance.new("ImageLabel")
	artwork.Name = "BlackHarborTitleArtwork"
	artwork.Size = UDim2.fromScale(1, 1)
	artwork.BackgroundTransparency = 1
	artwork.BorderSizePixel = 0
	artwork.ScaleType = Enum.ScaleType.Fit
	if game.PlaceId > 0 then
		artwork.Image = ("rbxthumb://type=GameThumbnail&id=%d&w=768&h=432"):format(game.PlaceId)
	end
	artwork.Parent = art

	local dock = Presentation.frame(parent, "TitleModePanel", UDim2.fromOffset(0, 0), UDim2.fromOffset(0, 0), Color.Panel)
	Presentation.stroke(dock)
	local rule = Presentation.frame(dock, "TitleRule", UDim2.fromOffset(0, 0), UDim2.fromScale(1, 0), Color.Accent)
	rule.Size = UDim2.new(1, 0, 0, 2)
	local play = Presentation.button(dock, "Continue", "PLAY", UDim2.fromOffset(0, 0), UDim2.fromOffset(0, 0), onPlay, true)
	play.TextSize = 22
	local settings = Presentation.button(dock, "TitleSettings", "SETTINGS", UDim2.fromOffset(0, 0), UDim2.fromOffset(0, 0), onSettings)
	settings.TextSize = 15
	local build = Presentation.label(dock, "", UDim2.fromOffset(0, 0), UDim2.fromOffset(0, 0), 13, Color.Muted, true)
	build.Name = "TitleBuildVersion"
	build.TextXAlignment = Enum.TextXAlignment.Center
	play.NextSelectionDown = settings
	settings.NextSelectionUp = play

	local function layout(width, height)
		if width < 80 then
			return height
		end
		local gap = if width < 650 then 12 else 20
		local stacked = width < 368
		local dockWidth = if stacked then width else math.clamp(math.round(width * 0.27), 138, 290)
		local artSpace = if stacked then width else width - gap - dockWidth
		local artWidth = math.floor(math.min(artSpace, if stacked then width else math.max(height, 150) * 16 / 9))
		local artHeight = math.round(artWidth * 9 / 16)
		local dockHeight = if stacked then 91 else math.max(150, artHeight)
		local contentHeight = if stacked then artHeight + gap + dockHeight else dockHeight
		local artX = math.floor((artSpace - artWidth) / 2)
		local artY = if stacked then 0 else math.floor((contentHeight - artHeight) / 2)
		local inset = if dockWidth < 180 then 10 else 18
		place(art, artX, artY, artWidth, artHeight)
		place(dock, if stacked then 0 else width - dockWidth, if stacked then artHeight + gap else 0, dockWidth, dockHeight)
		if stacked then
			local buttonWidth = math.floor((dockWidth - inset * 2 - 8) / 2)
			place(play, inset, 10, buttonWidth, 48)
			place(settings, inset + buttonWidth + 8, 10, buttonWidth, 48)
			place(build, inset, 62, dockWidth - 2 * inset, 21)
			play.NextSelectionRight = settings
			settings.NextSelectionLeft = play
		else
			local playHeight = math.clamp(math.floor(dockHeight * 0.24), 48, 68)
			local settingsHeight = math.clamp(math.floor(dockHeight * 0.18), 44, 55)
			local y = math.max(9, math.floor((dockHeight - playHeight - settingsHeight - 42) / 2))
			place(play, inset, y, dockWidth - 2 * inset, playHeight)
			place(settings, inset, y + playHeight + 8, dockWidth - 2 * inset, settingsHeight)
			place(build, inset, dockHeight - 30, dockWidth - 2 * inset, 21)
			play.NextSelectionRight = nil
			settings.NextSelectionLeft = nil
		end
		return math.ceil(contentHeight)
	end

	local function update()
		fallback.Visible = not artwork.IsLoaded
		play.Text = if UserInputService.PreferredInput == Enum.PreferredInput.Gamepad then "A  PLAY" else "PLAY"
		local version = state:GetAttribute("PlaceVersion")
		build.Text = if type(version) ~= "number" then "" elseif version > 0 then string.format("Build %d", version) else "Local build"
	end
	return play, update, layout
end

return TitleMenu
