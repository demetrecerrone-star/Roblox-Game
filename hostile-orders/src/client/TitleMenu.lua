local UserInputService = game:GetService("UserInputService")

local Presentation = require(script.Parent.Presentation)
local Color = Presentation.Color
local TitleMenu = {}

local function place(control, x, y, width, height)
	control.Position = UDim2.fromOffset(x, y)
	control.Size = UDim2.fromOffset(width, height)
end

function TitleMenu.open(parent, state, onPlay, onSettings)
	local art = Presentation.frame(parent, "TitleKeyArt", UDim2.fromOffset(0, 0), UDim2.fromOffset(0, 0), Color.Background)
	art.ClipsDescendants = true
	Presentation.stroke(art)
	local fallback = Presentation.label(art, "HOSTILE\nORDERS", UDim2.fromScale(0.075, 0.15), UDim2.fromScale(0.85, 0.7), 54, Color.Text, true)
	fallback.Name = "TitleFallback"
	fallback.TextScaled = true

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
