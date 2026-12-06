local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Presentation = require(script.Parent.Presentation)
local MatchResults = require(script.Parent.MatchResults)
local Scoreboard = require(script.Parent.Scoreboard)
local ResponsiveLayout = require(script.Parent.ResponsiveLayout)
local Controls = require(script.Parent.Controls)
local Loadouts = require(script.Parent.Loadouts)
local DeploymentClasses = require(script.Parent.DeploymentClasses)
local SideModes = require(script.Parent.SideModes)
local ZombiesInvitations = require(script.Parent.ZombiesInvitations)
local ZombiesReconnect = require(script.Parent.ZombiesReconnect)
local ZombiesLore = require(script.Parent.ZombiesLore)
local ZombiesRecords = require(script.Parent.ZombiesRecords)
local ZombiesCombatHud = require(script.Parent.ZombiesCombatHud)
local PartyPanel = require(script.Parent.PartyPanel)
local MapPreview = require(script.Parent.MapPreview)
local TeamMinimap = require(script.Parent.TeamMinimap)
local TeammateMarkers = require(script.Parent.TeammateMarkers)
local RangePanel = require(script.Parent.RangePanel)
local SettingsController = require(script.Parent.SettingsController)
local SettingsPanel = require(script.Parent.SettingsPanel)
local TouchHudEditor = require(script.Parent.TouchHudEditor)
local Color = Presentation.Color

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local shared = ReplicatedStorage:WaitForChild("HostileOrders")
local state = shared:WaitForChild("MatchState")
local remotes = shared:WaitForChild("Remotes")
local lobby = shared:FindFirstChild("LobbyAction") or remotes:WaitForChild("LobbyAction")
local matchReceipt = MatchResults.observe(lobby)
local Arsenal = require(shared:WaitForChild("Arsenal"))
local ZombiesCatalog = require(shared:WaitForChild("ZombiesCatalog"))
local SettingsRules = require(shared:WaitForChild("SettingsRules"))
local function inRange()
	return player:GetAttribute("InRange") == true
end

local mapNames = {
	black_harbor = "Black Harbor",
	lockdown = "Lockdown",
	dustline = "Dustline",
	ironworks = "Ironworks",
	whiteout = "Whiteout",
}

local gui = Instance.new("ScreenGui")
gui.Name = "HostileOrdersHUD"
gui.ResetOnSpawn = false
gui.DisplayOrder = 8
gui.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
gui.SafeAreaCompatibility = Enum.SafeAreaCompatibility.None
gui.ClipToDeviceSafeArea = true
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
gui:SetAttribute("BaseFOV", 75)
gui:SetAttribute("ReducedEffects", true)
gui:SetAttribute("ReducedMotion", false)
gui.Parent = playerGui

local full = Presentation.frame(gui, "Screen", UDim2.fromScale(0, 0), UDim2.fromScale(1, 1), nil, 1)
local matchHud = Presentation.frame(full, "MatchHud", UDim2.fromScale(0, 0), UDim2.fromScale(1, 1), nil, 1)
local updateSideHud, sidePrimary, sideSecondary = SideModes.mountHud(matchHud, player, lobby, gui)
local touchLayer = Presentation.frame(matchHud, "TouchActions", UDim2.fromScale(0, 0), UDim2.fromScale(1, 1), nil, 1)
touchLayer.Visible = false

local scoreCard = Presentation.frame(matchHud, "MatchClock", UDim2.new(0.5, -145, 0, 8), UDim2.fromOffset(290, 48), Color.Background, 0.12)
Presentation.stroke(scoreCard)
local score = Presentation.label(scoreCard, "", UDim2.fromOffset(5, 0), UDim2.new(1, -10, 1, 0), 14, Color.Text, true)
score.TextXAlignment = Enum.TextXAlignment.Center
Presentation.frame(scoreCard, "RookwellStripe", UDim2.fromOffset(0, 0), UDim2.new(0.24, 0, 0, 3), Color.Rookwell)
Presentation.frame(scoreCard, "HarrowStripe", UDim2.fromScale(0.76, 0), UDim2.new(0.24, 0, 0, 3), Color.Harrow)

local aimOverlay = Instance.new("ScreenGui")
aimOverlay.Name = "HostileOrdersAimOverlay"
aimOverlay.IgnoreGuiInset = true
aimOverlay.ScreenInsets = Enum.ScreenInsets.None
aimOverlay.SafeAreaCompatibility = Enum.SafeAreaCompatibility.None
aimOverlay.ClipToDeviceSafeArea = false
aimOverlay.ResetOnSpawn = false
aimOverlay.DisplayOrder = 7
aimOverlay.Parent = playerGui

local flash = Presentation.frame(aimOverlay, "FlashEffect", UDim2.fromScale(0, 0), UDim2.fromScale(1, 1), Color.Text, 0.54)
flash.Visible = false

local reticle = Presentation.frame(aimOverlay, "Reticle", UDim2.fromScale(0.5, 0.5), UDim2.fromOffset(24, 24), nil, 1)
reticle.AnchorPoint = Vector2.new(0.5, 0.5)
for _, stroke in ipairs({ { 0, 11, 6, 2 }, { 18, 11, 6, 2 }, { 11, 0, 2, 6 }, { 11, 18, 2, 6 } }) do
	Presentation.frame(reticle, "ReticleLine", UDim2.fromOffset(stroke[1], stroke[2]), UDim2.fromOffset(stroke[3], stroke[4]), Color.Text)
end
local hit = Presentation.label(aimOverlay, "×", UDim2.new(0.5, -12, 0.5, -13), UDim2.fromOffset(24, 26), 21, Color.Accent, true)
hit.TextXAlignment = Enum.TextXAlignment.Center
hit.Visible = false

local mapPanel, updateMinimap = TeamMinimap.mount(matchHud, player, state)
local updateTeammateMarkers = TeammateMarkers.mount(playerGui, player, state)

local health = Presentation.frame(matchHud, "Health", UDim2.new(0, 16, 1, -66), UDim2.fromOffset(118, 49), Color.Background, 0.16)
Presentation.stroke(health)
local healthLabel = Presentation.label(health, "", UDim2.fromOffset(10, 3), UDim2.new(1, -20, 0, 26), 14, Color.Text, true)
local healthTrack = Presentation.frame(health, "Track", UDim2.fromOffset(10, 34), UDim2.new(1, -20, 0, 4), Color.Border)
local healthFill = Presentation.frame(healthTrack, "Fill", UDim2.fromOffset(0, 0), UDim2.fromScale(1, 1), Color.Accent)

local ammo = Presentation.frame(matchHud, "Ammo", UDim2.new(1, -193, 1, -66), UDim2.fromOffset(181, 49), Color.Background, 0.16)
Presentation.stroke(ammo)
local weaponLabel = Presentation.label(ammo, "", UDim2.fromOffset(10, 2), UDim2.new(1, -20, 0, 21), 13, Color.Muted, true)
weaponLabel.TextXAlignment = Enum.TextXAlignment.Right
local ammoLabel = Presentation.label(ammo, "", UDim2.fromOffset(10, 20), UDim2.new(1, -20, 0, 25), 17, Color.Text, true)
ammoLabel.TextXAlignment = Enum.TextXAlignment.Right
local reloadTrack = Presentation.frame(ammo, "ReloadTrack", UDim2.fromOffset(0, 46), UDim2.new(1, 0, 0, 3), Color.Border)
local reloadFill = Presentation.frame(reloadTrack, "ReloadProgress", UDim2.fromOffset(0, 0), UDim2.fromScale(0, 1), Color.Accent)
reloadTrack.Visible = false
local equipmentReadout = Presentation.frame(ammo, "EquipmentReadout", UDim2.fromOffset(8, 49), UDim2.new(1, -16, 0, 27), nil, 1)
equipmentReadout.Visible = false
Presentation.frame(equipmentReadout, "Divider", UDim2.fromOffset(0, 0), UDim2.new(1, 0, 0, 1), Color.Border)
local equipmentSlots = {
	{ category = "Lethal", button = "RB", zombiesName = Arsenal.EquipmentById[ZombiesCatalog.StarterLethal].displayName },
	{ category = "Tactical", button = "LB", zombiesName = Arsenal.EquipmentById[ZombiesCatalog.StarterTactical].displayName },
}
for index, slot in ipairs(equipmentSlots) do
	local y = 1 + (index - 1) * 13
	slot.hint = Presentation.label(equipmentReadout, slot.button, UDim2.fromOffset(0, y), UDim2.fromOffset(22, 13), 10, Color.Muted, true)
	slot.hint.Name = slot.category .. "Hint"
	slot.name = Presentation.label(equipmentReadout, "", UDim2.fromOffset(0, y), UDim2.new(1, -15, 0, 13), 11, Color.Text)
	slot.name.Name = slot.category .. "Name"
	slot.count = Presentation.label(equipmentReadout, "", UDim2.new(1, -13, 0, y), UDim2.fromOffset(13, 13), 11, Color.Accent, true)
	slot.count.Name = slot.category .. "Count"
	slot.count.TextXAlignment = Enum.TextXAlignment.Right
end
local updateZombiesCombatHud = ZombiesCombatHud.mount(matchHud, ammo, health, ZombiesCatalog)

local respawn = Presentation.frame(matchHud, "Respawn", UDim2.new(0.5, -154, 0.5, -41), UDim2.fromOffset(308, 82), Color.Background, 0.1)
Presentation.stroke(respawn)
local respawnTitle = Presentation.label(respawn, "Redeploying", UDim2.fromOffset(12, 7), UDim2.new(1, -24, 0, 33), 24, Color.Text, true)
respawn.AnchorPoint = Vector2.new(0.5, 0.5)
respawn.Position = UDim2.fromScale(0.5, 0.5)
respawnTitle.TextXAlignment = Enum.TextXAlignment.Center
local respawnDetail = Presentation.label(respawn, "", UDim2.fromOffset(12, 42), UDim2.new(1, -24, 0, 25), 14, Color.Muted)
respawnDetail.TextXAlignment = Enum.TextXAlignment.Center

local recentEliminations = {}
local feed = {}
for index = 1, 3 do
	local row = Presentation.label(matchHud, "", UDim2.new(1, -254, 0, 61 + (index - 1) * 18), UDim2.fromOffset(240, 18), 12, Color.Muted, true)
	row.Name = "EliminationFeed" .. index
	row.TextXAlignment = Enum.TextXAlignment.Right
	row.Visible = false
	feed[index] = row
end
state:GetAttributeChangedSignal("FeedSequence"):Connect(function()
	task.defer(function()
		if player:GetAttribute("InMatch") ~= true or state:GetAttribute("Phase") ~= "Active" or state:GetAttribute("Mode") == "Hardcore" then
			return
		end
		local attacker = state:GetAttribute("FeedAttacker")
		local victim = state:GetAttribute("FeedVictim")
		if type(attacker) == "string" and attacker ~= "" and type(victim) == "string" and victim ~= "" then
			table.insert(recentEliminations, 1, { label = attacker .. "  ›  " .. victim, untilAt = os.clock() + 4.5 })
			if #recentEliminations > #feed then
				table.remove(recentEliminations)
			end
		end
	end)
end)

local matchNotice = Presentation.label(matchHud, "", UDim2.new(0.5, -200, 0, 63), UDim2.fromOffset(400, 22), 13, Color.Text, true)
matchNotice.Name = "MatchNotice"
matchNotice.TextXAlignment = Enum.TextXAlignment.Center

local panelShade = Presentation.frame(full, "MenuBackground", UDim2.fromScale(0, 0), UDim2.fromScale(1, 1), Color.Background, 0.05)
local gradient = Instance.new("UIGradient")
gradient.Color = ColorSequence.new(Color3.fromRGB(188, 201, 190), Color3.fromRGB(90, 103, 97))
gradient.Rotation = 30
gradient.Parent = panelShade
local panelWindow = Instance.new("ScrollingFrame")
panelWindow.Name = "MenuViewport"
panelWindow.BackgroundTransparency = 1
panelWindow.BorderSizePixel = 0
panelWindow.Active = true
panelWindow.Selectable = false
panelWindow.ScrollingDirection = Enum.ScrollingDirection.Y
panelWindow.ElasticBehavior = Enum.ElasticBehavior.Never
panelWindow.ScrollBarImageColor3 = Color.Muted
panelWindow.ClipsDescendants = true
panelWindow.Parent = panelShade
local panel = Presentation.frame(panelWindow, "Menu", UDim2.fromScale(0.5, 0), UDim2.fromOffset(ResponsiveLayout.PanelWidth, ResponsiveLayout.PanelHeight), Color.Panel)
panel.AnchorPoint = Vector2.new(0.5, 0)
local panelScale = Instance.new("UIScale")
panelScale.Parent = panel
local panelStroke = Presentation.stroke(panel)
local panelBody = Presentation.frame(panel, "Content", UDim2.fromOffset(0, 0), UDim2.fromScale(1, 1), nil, 1)

local opened = false
local overlay
local previousPhase
local previousInMatch
local previousInRange
local previousActivity
local previousInterlude
local renderedPage
local preferredButton
local updatePanel
local panelDensity = 1
local menuAllowsScroll = false
local lastFocus = {}
local lastCharacter
local lastHitPulse
local hitUntil = 0
local controls
local characterDeathAt
local render
local loadoutEditor
local closeTouchEditor
local deploymentBack

local function inMatch()
	return player:GetAttribute("InMatch") == true
end

local function timeText(seconds)
	local whole = math.max(0, math.floor(seconds or 0))
	return string.format("%02d:%02d", math.floor(whole / 60), whole % 60)
end

local function fitPanel()
	local layout = ResponsiveLayout.panel(full.AbsoluteSize, panelDensity, menuAllowsScroll, UserInputService.PreferredInput == Enum.PreferredInput.Gamepad)
	panelWindow.Position = UDim2.fromOffset(layout.x, layout.y)
	panelWindow.Size = UDim2.fromOffset(layout.width, layout.height)
	panelWindow.CanvasSize = UDim2.new(1, 0, 0, layout.canvasHeight)
	panelWindow.ScrollingEnabled = layout.scrolls
	panelWindow.ScrollBarThickness = layout.scrolls and 5 or 0
	panelWindow.CanvasPosition = Vector2.new(0, math.clamp(panelWindow.CanvasPosition.Y, 0, layout.canvasHeight - layout.height))
	panel.Position = UDim2.new(0.5, 0, 0, layout.top)
	panelScale.Scale = layout.scale
end

local function settingChanged(settings)
	panelDensity = settings.uiScale
	gui:SetAttribute("BaseFOV", settings.fieldOfView)
	gui:SetAttribute("ReducedEffects", settings.reduceFlashes)
	gui:SetAttribute("ReducedMotion", settings.reducedMotion)
	gui:SetAttribute("TouchLeftHanded", settings.touchLeftHanded)
	gui:SetAttribute("LookSensitivity", settings.lookSensitivity)
	gui:SetAttribute("LookSensitivityY", settings.lookSensitivityY)
	gui:SetAttribute("AimSensitivity", settings.aimSensitivity)
	gui:SetAttribute("AimSensitivityY", settings.aimSensitivityY)
	gui:SetAttribute("ScopeSensitivity", settings.scopeSensitivity)
	gui:SetAttribute("ScopeSensitivityY", settings.scopeSensitivityY)
	gui:SetAttribute("InvertLookX", settings.invertX)
	gui:SetAttribute("InvertLookY", settings.invertY)
	gui:SetAttribute("ControllerDeadzone", settings.controllerDeadzone)
	player:SetAttribute("HOMasterVolume", settings.masterVolume)
	player:SetAttribute("HOMusicVolume", settings.musicVolume)
	player:SetAttribute("HOEffectsVolume", settings.effectsVolume)
	player:SetAttribute("HOCampaignNarration", settings.campaignNarration)
	player:SetAttribute("HOCampaignVoiceVolume", settings.voiceVolume)
	player:SetAttribute("HOControllerVibration", settings.vibration)
	fitPanel()
end

local playerSettings = SettingsController.new(player, shared, SettingsRules, settingChanged)
settingChanged(playerSettings.get())

local function scaleMenuText()
	for _, element in ipairs(panelBody:GetDescendants()) do
		if element:IsA("TextLabel") or element:IsA("TextButton") or element:IsA("TextBox") then
			local baseSize = element:GetAttribute("OriginalTextSize")
			if baseSize or panelDensity > 1 then
				if not baseSize then
					baseSize = element.TextSize
					element:SetAttribute("OriginalTextSize", baseSize)
				end
				element.TextSize = math.round(baseSize * math.max(panelDensity, 1))
			end
		end
	end
end

full:GetPropertyChangedSignal("AbsoluteSize"):Connect(fitPanel)
fitPanel()

local function visibleSelection(target)
	while target and target ~= panelBody do
		if target:IsA("GuiObject") and not target.Visible then
			return false
		end
		target = target.Parent
	end
	return target == panelBody
end

local function selectable(target)
	return target and target.Parent and (target:IsA("GuiButton") or target:IsA("TextBox"))
		and target.Selectable ~= false and visibleSelection(target)
end

local function focusMenu()
	if UserInputService.PreferredInput ~= Enum.PreferredInput.Gamepad or GuiService.MenuIsOpen or closeTouchEditor then
		return
	end
	local current = GuiService.SelectedObject
	if not panelShade.Visible then
		if current and current:IsDescendantOf(full) then
			GuiService.SelectedObject = nil
		end
		return
	end
	if selectable(current) then
		return
	end
	local descendants = panelBody:GetDescendants()
	local previousName = renderedPage and lastFocus[renderedPage]
	if previousName then
		for _, candidate in ipairs(descendants) do
			if candidate.Name == previousName and selectable(candidate) then
				GuiService.SelectedObject = candidate
				return
			end
		end
	end
	if selectable(preferredButton) then
		GuiService.SelectedObject = preferredButton
		return
	end
	for _, guiObject in ipairs(descendants) do
		if selectable(guiObject) then
			GuiService.SelectedObject = guiObject
			return
		end
	end
end

GuiService:GetPropertyChangedSignal("SelectedObject"):Connect(function()
	local selected = GuiService.SelectedObject
	if UserInputService.PreferredInput == Enum.PreferredInput.Gamepad and not GuiService.MenuIsOpen and selectable(selected) then
		task.defer(function()
			if GuiService.SelectedObject == selected and selectable(selected) then
				Presentation.revealSelection(panelShade, selected)
			end
		end)
	end
end)

local function menuButton(name, caption, x, y, width, height, callback)
	return Presentation.button(panelBody, name, caption, UDim2.fromOffset(x, y), UDim2.fromOffset(width, height), callback)
end

local function label(text, x, y, width, height, fontSize, color, bold)
	return Presentation.label(panelBody, text, UDim2.fromOffset(x, y), UDim2.fromOffset(width, height), fontSize, color, bold)
end

local function dismissTouchEditor()
	if closeTouchEditor then
		closeTouchEditor()
		closeTouchEditor = nil
		panelWindow.Visible = true
	end
end

local function navigate(name)
	if overlay == "Settings" and name ~= "Settings" then
		playerSettings.save()
	end
	overlay = name
	render()
end

local function openDeployment(fromPause)
	deploymentBack = if fromPause then "Pause" else nil
	navigate("Deployment")
end

local function header(title, detail, backAction)
	label(title, 24, 16, 650, 43, 34, Color.Text, true)
	label(detail, 24, 60, 820, 25, 15, Color.Muted)
	Presentation.frame(panelBody, "HeaderRule", UDim2.fromOffset(24, 96), UDim2.fromOffset(824, 1), Color.Border)
	if backAction then
		menuButton("Back", "BACK", 730, 22, 118, 44, backAction)
	end
end

local function buildTitle()
	local backdrop = Color3.fromRGB(20, 25, 30)
	local keyArt = Presentation.frame(panelBody, "TitleKeyArt", UDim2.fromOffset(24, 57), UDim2.fromOffset(576, 324), backdrop)
	keyArt.ClipsDescendants = true
	Presentation.stroke(keyArt)
	local accent = Presentation.frame(keyArt, "TitleAccent", UDim2.fromOffset(36, 109), UDim2.fromOffset(4, 105), Color.Accent)
	local fallback = Presentation.label(keyArt, "HOSTILE\nORDERS", UDim2.fromOffset(56, 84), UDim2.fromOffset(500, 154), 57, Color.Text, true)
	fallback.Name = "TitleFallback"
	local artwork = Instance.new("ImageLabel")
	artwork.Name = "BlackHarborTitleArtwork"
	artwork.Size = UDim2.fromScale(1, 1)
	artwork.BackgroundTransparency = 1
	artwork.BorderSizePixel = 0
	artwork.ScaleType = Enum.ScaleType.Fit
	if game.PlaceId > 0 then
		artwork.Image = ("rbxthumb://type=GameThumbnail&id=%d&w=768&h=432"):format(game.PlaceId)
	end
	artwork.Parent = keyArt

	local menu = Presentation.frame(panelBody, "TitleModePanel", UDim2.fromOffset(620, 57), UDim2.fromOffset(228, 324), Color.Surface)
	Presentation.stroke(menu)
	Presentation.frame(menu, "TitleRule", UDim2.fromOffset(26, 41), UDim2.fromOffset(44, 2), Color.Accent)
	Presentation.label(menu, "Multiplayer", UDim2.fromOffset(26, 63), UDim2.fromOffset(178, 33), 24, Color.Text, true)
	Presentation.label(menu, "Zombies", UDim2.fromOffset(26, 103), UDim2.fromOffset(178, 33), 24, Color.Text, true)
	Presentation.label(menu, "Campaign", UDim2.fromOffset(26, 143), UDim2.fromOffset(178, 33), 24, Color.Text, true)
	preferredButton = Presentation.button(menu, "Continue", "PLAY", UDim2.fromOffset(26, 199), UDim2.fromOffset(176, 57), function()
		opened = true
		render()
	end)
	preferredButton.TextSize = 19
	local prompt = Presentation.label(menu, "", UDim2.fromOffset(26, 263), UDim2.fromOffset(176, 26), 13, Color.Muted)
	prompt.TextXAlignment = Enum.TextXAlignment.Center
	local build = Presentation.label(menu, "", UDim2.fromOffset(26, 294), UDim2.fromOffset(176, 20), 12, Color.Muted, true)
	build.Name = "TitleBuildVersion"
	build.TextXAlignment = Enum.TextXAlignment.Center
	updatePanel = function()
		accent.Visible = not artwork.IsLoaded
		fallback.Visible = accent.Visible
		prompt.Text = if UserInputService.PreferredInput == Enum.PreferredInput.Gamepad then "Press A to play" else ""
		local version = state:GetAttribute("PlaceVersion")
		build.Text = if type(version) == "number" then (if version > 0 then string.format("Build %d", version) else "Local build") else ""
	end
end

local function buildLobby()
	header("HOSTILE ORDERS", "MULTIPLAYER     •     TEAM DEATHMATCH")
	local rank = label("", 640, 30, 208, 30, 15, Color.Accent, true)
	rank.TextXAlignment = Enum.TextXAlignment.Right
	local queueStatus = label("", 24, 310, 824, 27, 16, Color.Accent, true)
	queueStatus.Name = "LobbyQueueStatus"
	local inviteBanner = menuButton("ZombiesInbox", "ZOMBIES INVITE", 24, 307, 285, 32, function()
		navigate("ZombiesInbox")
	end)
	inviteBanner.Visible = false
	local reconnectBanner = menuButton("ZombiesReconnectOffer", "REJOIN ZOMBIES", 635, 307, 213, 32, function()
		if ZombiesReconnect.offer(player) then
			navigate("ZombiesReconnect")
		end
	end)
	reconnectBanner.Visible = false
	local selectedClass = label("", 24, 346, 443, 25, 14, Color.Muted)
	local cancelZombies = menuButton("CancelZombiesQueue", "CANCEL ZOMBIES QUEUE", 265, 340, 196, 40, function()
		if SideModes.crossQueueState(player) == "Waiting" then
			lobby:FireServer("ZombiesCrossCancel")
		elseif SideModes.zombiesQueueMap(player) then
			lobby:FireServer("ZombiesCancelQueue")
		end
	end)
	cancelZombies.TextSize = 13
	cancelZombies.Visible = false
	local joinButtons = {}
	local playlists = {
		{ "Standard", "100 health, regeneration, full HUD", "Friendly fire off" },
		{ "Hardcore", "30 health, minimal HUD", "Friendly fire on, no healing or stim" },
	}
	for index, playlist in ipairs(playlists) do
		local mode, rules, secondaryRule = playlist[1], playlist[2], playlist[3]
		local x = 24 + (index - 1) * 420
		local card = Presentation.frame(panelBody, mode .. "Card", UDim2.fromOffset(x, 113), UDim2.fromOffset(404, 189), Color.Surface)
		Presentation.stroke(card)
		Presentation.frame(card, "Accent", UDim2.fromOffset(0, 0), UDim2.fromOffset(404, 3), index == 1 and Color.Accent or Color.Harrow)
		Presentation.label(card, mode .. " TDM", UDim2.fromOffset(15, 10), UDim2.fromOffset(375, 37), 25, Color.Text, true)
		Presentation.label(card, rules, UDim2.fromOffset(15, 52), UDim2.fromOffset(375, 22), 15, Color.Muted)
		Presentation.label(card, secondaryRule, UDim2.fromOffset(15, 77), UDim2.fromOffset(375, 21), 14, Color.Muted)
		Presentation.label(card, "5v5  •  First to 50  •  8 minutes", UDim2.fromOffset(15, 103), UDim2.fromOffset(375, 24), 14, Color.Text)
		joinButtons[index] = Presentation.button(card, "Join" .. mode, "QUEUE", UDim2.fromOffset(15, 133), UDim2.fromOffset(374, 43), function()
			if player:GetAttribute("QueueMode") == mode then
				lobby:FireServer("Leave")
			else
				local leader = player:GetAttribute("PartyLeader") or 0
				if leader == 0 or leader == player.UserId then
					lobby:FireServer("Queue", mode)
				end
			end
		end)
	end
	preferredButton = joinButtons[1]

	local partyButton = menuButton("Party", "PARTY", 472, 340, 165, 40, function()
		navigate("Party")
	end)
	local rangeButton = menuButton("FiringRange", "FIRING RANGE", 648, 340, 200, 40, function()
		lobby:FireServer("Range")
	end)
	menuButton("Loadouts", "LOADOUTS", 24, 385, 185, 40, function()
		navigate("Loadouts")
	end)
	menuButton("Barracks", "BARRACKS", 219, 385, 154, 40, function()
		navigate("Barracks")
	end)
	menuButton("Settings", "SETTINGS", 383, 385, 145, 40, function()
		navigate("Settings")
	end)
	menuButton("ComingSoon", "OTHER MODES", 538, 385, 160, 40, function()
		navigate("Modes")
	end)
	menuButton("Credits", "CREDITS", 708, 385, 140, 40, function()
		navigate("Credits")
	end)

	updatePanel = function()
		local queue = player:GetAttribute("QueueMode")
		local classId = player:GetAttribute("ClassId")
		local class = Arsenal.getPreset(classId or "")
		rank.Text = string.format("RANK %d   |   PRESTIGE %d", player:GetAttribute("Rank") or 1, player:GetAttribute("Prestige") or 0)
		selectedClass.Text = "Class  •  " .. (class and class.displayName or (classId and string.match(classId, "^class%.custom%.(%d)$") and "Custom " .. string.match(classId, "%d$") or "Assault"))
		local queued = queue and queue ~= ""
		queueStatus.Text = queued and (queue .. " queue  •  Waiting for a full 5v5 match") or "Select a playlist to queue"
		rangeButton.Visible = not queued
		local crossState = SideModes.crossQueueState(player)
		local crossQueue = SideModes.describeCrossQueue(player, ZombiesCatalog)
		local localQueue = SideModes.describeZombiesQueue(player, ZombiesCatalog)
		local zombiesQueue = crossQueue or localQueue
		cancelZombies.Visible = crossState == "Waiting" or localQueue ~= nil
		cancelZombies.Text = crossState == "Waiting" and "CANCEL CROSS-SERVER" or "CANCEL ZOMBIES QUEUE"
		selectedClass.Size = UDim2.fromOffset(cancelZombies.Visible and 232 or 443, 25)
		local inviteId = ZombiesInvitations.current(player)
		inviteBanner.Visible = inviteId ~= nil
		reconnectBanner.Visible = ZombiesReconnect.offer(player) ~= nil
		queueStatus.Visible = not inviteBanner.Visible or zombiesQueue ~= nil
		local statusX = inviteBanner.Visible and 324 or 24
		local statusEnd = reconnectBanner.Visible and 626 or 848
		queueStatus.Position = UDim2.fromOffset(statusX, 310)
		queueStatus.Size = UDim2.fromOffset(statusEnd - statusX, 27)
		if inviteId then
			local inviter = player:GetAttribute("ZombiesInviteName") or ""
			inviteBanner.Text = inviter ~= "" and ("ZOMBIES INVITE   •   " .. inviter) or "ZOMBIES INVITE"
		end
		local leader = player:GetAttribute("PartyLeader") or 0
		local isPartyMember = leader ~= 0 and leader ~= player.UserId
		local partySize = player:GetAttribute("PartySize") or 1
		partyButton.Text = (player:GetAttribute("PartyInviteFrom") or 0) ~= 0 and "PARTY INVITE" or ("PARTY  " .. partySize .. "/5")
		if zombiesQueue then
			queueStatus.Text = zombiesQueue
		else
			for _, attribute in ipairs({ "ZombiesReconnectNotice", "QueueNotice", "LobbyNotice", "PartyNotice" }) do
				local notice = player:GetAttribute(attribute)
				if type(notice) == "string" and notice ~= "" then
					queueStatus.Text = notice
					break
				end
			end
		end
		for index, playlist in ipairs(playlists) do
			local mode = playlist[1]
			local count = state:GetAttribute("Queue" .. mode) or 0
			joinButtons[index].Text = queue == mode and ("CANCEL QUEUE  •  " .. count .. " WAITING")
				or (isPartyMember and "PARTY LEADER QUEUES" or ("QUEUE " .. string.upper(mode) .. "  •  " .. count .. " WAITING"))
		end
	end
end

local function buildParty()
	header("PARTY", "Queue together with up to four other players.", function()
		navigate(nil)
	end)
	preferredButton, updatePanel = PartyPanel.open(panelBody, player, lobby)
	preferredButton = preferredButton or panelBody:FindFirstChild("Back")
end

local function buildVote()
	header("VOTE FOR A MAP", "")
	local detail = label("", 24, 59, 706, 27, 16, Color.Muted)
	local options = {}
	local thumbnails = {}
	for index = 1, 3 do
		local x = 24 + (index - 1) * 280
		local thumbnail = Presentation.frame(panelBody, "Thumbnail" .. index, UDim2.fromOffset(x, 118), UDim2.fromOffset(264, 131), Color.Surface)
		Presentation.stroke(thumbnail)
		thumbnails[index] = thumbnail
		local option = menuButton("Map" .. index, "", x, 253, 264, 83, function()
			local id = state:GetAttribute("Vote" .. index)
			if mapNames[id] then
				lobby:FireServer("Vote", id)
			end
		end)
		option.TextSize = 20
		option.TextWrapped = true
		options[index] = option
	end
	preferredButton = options[1]
	menuButton("Loadouts", "CHANGE CLASS", 24, 360, 250, 53, function()
		navigate("Loadouts")
	end)
	updatePanel = function()
		detail.Text = (state:GetAttribute("Mode") or "Standard") .. " TDM   •   " .. timeText(state:GetAttribute("Remaining"))
		local voteMap = player:GetAttribute("VoteMap")
		for index, option in ipairs(options) do
			local mapId = state:GetAttribute("Vote" .. index)
			option.Visible = mapNames[mapId] ~= nil
			thumbnails[index].Visible = option.Visible
			MapPreview.mount(thumbnails[index], mapId)
			if option.Visible then
				local votes = state:GetAttribute("VoteCount" .. index) or 0
				local suffix = voteMap == mapId and " • Selected" or ""
				option.Text = string.format("%s\n%d %s%s", mapNames[mapId], votes, votes == 1 and "vote" or "votes", suffix)
			end
		end
	end
end

local function buildLoading()
	header("LOADING MAP", "")
	local map = label("", 24, 124, 824, 70, 46, Color.Text, true)
	local readiness = label("", 24, 222, 824, 36, 21, Color.Accent, true)
	local timer = label("", 24, 270, 824, 30, 16, Color.Muted)
	updatePanel = function()
		map.Text = state:GetAttribute("Map") or "Multiplayer"
		readiness.Text = string.format("%d / 10 players ready", state:GetAttribute("ReadyCount") or 0)
		timer.Text = "Loading time remaining  •  " .. timeText(state:GetAttribute("Remaining"))
	end
end

local function buildCountdown()
	header("MATCH STARTING", "")
	local detail = label("", 24, 61, 690, 24, 15, Color.Muted)
	local countdown = label("", 27, 144, 818, 130, 92, Color.Accent, true)
	countdown.TextXAlignment = Enum.TextXAlignment.Center
	local faction = label("", 27, 277, 818, 49, 28, Color.Text, true)
	faction.TextXAlignment = Enum.TextXAlignment.Center
	updatePanel = function()
		detail.Text = string.format("%s   •   %s TDM", state:GetAttribute("Map") or "", state:GetAttribute("Mode") or "Standard")
		countdown.Text = tostring(state:GetAttribute("Remaining") or 0)
		local teamName = player.Team and player.Team.Name
		faction.Text = teamName == "Rookwell" and "Rookwell Defense Group" or (teamName == "Harrow" and "Harrow Strategic Services" or "")
	end
end

local function buildResults()
	header("MATCH RESULTS", state:GetAttribute("Map") or "")
	preferredButton, updatePanel = MatchResults.open(panelBody, player, state, lobby, matchReceipt, function()
		navigate("Scoreboard")
	end)
end

local function buildScoreboard()
	header("SCOREBOARD", state:GetAttribute("Map") or "", function()
		navigate(nil)
	end)
	preferredButton = panelBody:FindFirstChild("Back")
	updatePanel = Scoreboard.open(panelBody, player, state)
end

local function buildPause()
	local practicing = inRange()
	local activity = SideModes.active(player)
	local title = practicing and "FIRING RANGE" or (activity and string.upper(activity) or "MATCH MENU")
	local detail = practicing and "Movement course behind the firing line  •  No XP" or "The session continues while this menu is open."
	header(title, detail, function()
		navigate(nil)
	end)
	preferredButton = menuButton("Resume", "RESUME", 24, 128, 332, 56, function()
		navigate(nil)
	end)
	if not activity then
		menuButton("ChangeClass", "CHANGE CLASS", 24, 197, 332, 56, function()
			if practicing then
				navigate("Loadouts")
			else
				openDeployment(true)
			end
		end)
	elseif activity == "Zombies" then
		menuButton("ZombiesFieldRecords", "FIELD RECORDS", 374, 197, 332, 56, function()
			navigate("ZombiesFieldRecords")
		end)
		local inviteButton = menuButton("ZombiesInvitePanel", "INVITE TO SQUAD", 24, 197, 332, 56, function()
			navigate("ZombiesInvitePanel")
		end)
		updatePanel = function()
			inviteButton.Visible = ZombiesInvitations.canInvite(player)
		end
	elseif activity == "Campaign" then
		updatePanel = SideModes.campaignPause(panelBody, player, lobby, function()
			navigate("CampaignRestart")
		end)
	end
	menuButton("MatchSettings", "SETTINGS", 24, 266, 332, 56, function()
		navigate("Settings")
	end)
	local exitAction = practicing and "ExitRange" or (activity and activity .. "Leave")
	local caption = practicing and "EXIT FIRING RANGE" or (activity and "RETURN TO LOBBY" or "SCOREBOARD")
	menuButton(exitAction or "Scoreboard", caption, 24, 335, 332, 56, function()
		if exitAction then
			lobby:FireServer(exitAction)
		else
			navigate("Scoreboard")
		end
	end)
	if practicing then
		updatePanel = RangePanel.mount(panelBody, player, lobby)
	end
end

local function buildDeployment()
	header("CHANGE CLASS", "Choose your loadout for the next spawn.", function()
		navigate(deploymentBack)
	end)
	preferredButton = panelBody:FindFirstChild("Back")
	loadoutEditor = DeploymentClasses.open({
		parent = panelBody, player = player, shared = shared, arsenal = Arsenal, lobby = lobby,
		focus = function(target)
			preferredButton = target
			focusMenu()
		end,
	})
	updatePanel = loadoutEditor.refresh
end

local function buildSettings()
	header("SETTINGS", "Display, controls, and audio preferences.", function()
		navigate((inMatch() or inRange() or SideModes.active(player)) and "Pause" or nil)
	end)
	preferredButton, updatePanel = SettingsPanel.open(panelBody, playerSettings, function(target)
		preferredButton = target
		focusMenu()
	end, function()
		if closeTouchEditor or UserInputService.PreferredInput == Enum.PreferredInput.Gamepad then
			return
		end
		panelWindow.Visible = false
		closeTouchEditor = TouchHudEditor.open(full, playerSettings.get(), function(offsets)
			playerSettings.edit({ touchOffsets = offsets })
			playerSettings.save()
			dismissTouchEditor()
		end, dismissTouchEditor)
	end)
end

local function buildModes()
	header("GAME MODES", "", function()
		navigate(nil)
	end)
	preferredButton = panelBody:FindFirstChild("Back")
	local modeButtons = {}
	local descriptions = {}
	for index, mode in ipairs({ "Zombies", "Campaign" }) do
		local y = 120 + (index - 1) * 135
		label(mode, 24, y, 400, 42, 24, Color.Text, true)
		descriptions[index] = label("", 24, y + 46, 485, 30, 15, Color.Muted)
		modeButtons[index] = menuButton(mode .. "Menu", "OPEN PREVIEW", 566, y + 13, 261, 52, function()
			if state:GetAttribute(mode .. "Available") == true then
				navigate(mode .. "Menu")
			end
		end)
	end
	updatePanel = function()
		local queued = (player:GetAttribute("QueueMode") or "") ~= ""
		for index, mode in ipairs({ "Zombies", "Campaign" }) do
			local available = state:GetAttribute(mode .. "Available") == true
			local coop = mode == "Zombies" and state:GetAttribute("ZombiesCoopAvailable") == true
			local public = mode == "Zombies" and state:GetAttribute("ZombiesPublicQueueAvailable") == true
			local summary = public and "Solo, private party, or public co-op" or (coop and "Solo or 2–4 players in a party" or "Solo graybox preview")
			descriptions[index].Text = available and (queued and "Leave your multiplayer queue to open this preview." or summary) or "In development"
			modeButtons[index].Visible = available and not queued
		end
	end
end

local function sideContext()
	return {
		panel = panelBody, shared = shared, state = state, player = player, lobby = lobby,
		navigate = navigate, readSettings = playerSettings.get,
	}
end

local function buildZombiesInbox()
	header("ZOMBIES SQUAD INVITATION", "Joining is optional. Your multiplayer party stays the same.", function()
		navigate(nil)
	end)
	preferredButton, updatePanel = ZombiesInvitations.inbox(panelBody, player, lobby, function()
		navigate(nil)
	end)
end

local function buildZombiesReconnect()
	header("REJOIN ZOMBIES", "Your previous squad has an active session.", function()
		navigate(nil)
	end)
	preferredButton, updatePanel = ZombiesReconnect.open(panelBody, player, lobby, ZombiesCatalog, function()
		navigate(nil)
	end)
end

local function buildZombiesInvitePanel()
	header("INVITE TO ZOMBIES", "Invite a player who is waiting in the lobby.", function()
		navigate("Pause")
	end)
	preferredButton, updatePanel = ZombiesInvitations.roster(panelBody, player, lobby)
	preferredButton = preferredButton or panelBody:FindFirstChild("Back")
end

local function buildZombies()
	local coop = state:GetAttribute("ZombiesCoopAvailable") == true
	local public = state:GetAttribute("ZombiesPublicQueueAvailable") == true
	local detail = public and "SOLO, PRIVATE PARTY, OR PUBLIC QUEUE" or (coop and "SOLO OR PARTY SURVIVAL" or "SOLO SURVIVAL PREVIEW")
	header("ZOMBIES", detail, function()
		navigate("Modes")
	end)
	preferredButton, updatePanel = SideModes.zombiesMenu(sideContext())
end

local function buildZombiesLore(mode)
	local field = mode == "field"
	header(if field then "FIELD RECORDS" else "ZOMBIES LORE ARCHIVE", if field then "CURRENT INVESTIGATION" else "COMPLETED INVESTIGATIONS", function()
		navigate(if field then "Pause" else "ZombiesMenu")
	end)
	preferredButton, updatePanel = ZombiesLore.open(sideContext(), mode)
end

local function buildZombiesRecords()
	header("ZOMBIES RECORDS", "LIFETIME SURVIVAL STATS", function()
		navigate("ZombiesMenu")
	end)
	preferredButton, updatePanel = ZombiesRecords.open(sideContext())
end

local function buildZombiesCrossQueue()
	header("CROSS-SERVER ZOMBIES", "Public co-op with players across Roblox servers", function()
		navigate("ZombiesMenu")
	end)
	preferredButton, updatePanel = SideModes.crossQueueMenu(sideContext())
end

local function buildZombiesTransfer()
	header("JOINING A ZOMBIES SERVER", "Keep Roblox open while the squad connects.")
	local status = label("", 24, 128, 824, 45, 20, Color.Accent, true)
	status.Name = "ZombiesTransferStatus"
	updatePanel = function()
		local notice = player:GetAttribute("ZombiesCrossQueueNotice")
		status.Text = type(notice) == "string" and notice ~= "" and notice or "Connecting to the squad…"
	end
end

local function buildCampaign()
	header("CAMPAIGN", "SOLO STORY PREVIEW", function()
		navigate("Modes")
	end)
	preferredButton, updatePanel = SideModes.campaignMenu(sideContext(), player:GetAttribute("CampaignDifficulty"))
end

local function buildCampaignRestart()
	header("RESTART CHECKPOINT", "CAMPAIGN", function()
		navigate("Pause")
	end)
	lastFocus.CampaignRestart = nil
	preferredButton, updatePanel = SideModes.confirmCampaignRestart(sideContext())
end

local function buildEvidence()
	header("EVIDENCE ARCHIVE", "CAMPAIGN", function()
		navigate("CampaignMenu")
	end)
	preferredButton = SideModes.evidenceMenu(sideContext())
end

local function sceneInterlude(activity, interlude)
	return activity == "Campaign" and (interlude == "Opening" or interlude == "Ending")
end

local function buildInterlude(activity, interlude)
	if sceneInterlude(activity, interlude) then
		preferredButton, updatePanel = SideModes.buildCinematic(sideContext(), interlude)
		return
	end
	local title = interlude
	if activity == "Campaign" then
		title = player:GetAttribute("CampaignTitle") or "Campaign"
	end
	header(title, activity == "Zombies" and "ZOMBIES SURVIVAL" or "CAMPAIGN")
	preferredButton, updatePanel = SideModes.buildInterlude(sideContext(), activity, interlude)
end

local function buildCredits()
	header("CREDITS", "HOSTILE ORDERS", function()
		navigate(nil)
	end)
	label("Game design and project direction by Meech", 24, 130, 824, 39, 25, Color.Text, true)
	preferredButton = panelBody:FindFirstChild("Back")
end

local function panelAction(action, shortcutOnly)
	if SideModes.crossQueueState(player) == "Joining" or (shortcutOnly and renderedPage ~= nil) then
		return false
	end
	if action == "Back" then
		if closeTouchEditor then
			dismissTouchEditor()
			return true
		end
		if overlay then
			if overlay == "Deployment" then
				navigate(deploymentBack)
			elseif overlay == "Settings" and (inMatch() or inRange() or SideModes.active(player)) then
				navigate("Pause")
			elseif overlay == "CampaignRestart" then
				navigate("Pause")
			elseif overlay == "ZombiesInvitePanel" or overlay == "ZombiesFieldRecords" then
				navigate("Pause")
			elseif overlay == "ZombiesCrossQueue" or overlay == "ZombiesLoreArchive" or overlay == "ZombiesRecords" then
				navigate("ZombiesMenu")
			elseif overlay == "Evidence" then
				navigate("CampaignMenu")
			elseif overlay == "ZombiesMenu" or overlay == "CampaignMenu" then
				navigate("Modes")
			elseif loadoutEditor and loadoutEditor.back and (overlay == "Loadouts" or overlay == "Barracks") then
				loadoutEditor.back()
			else
				navigate(nil)
			end
			return true
		end
		return false
	end
	local activity = SideModes.active(player)
	if activity and (action == "Primary" or action == "Secondary") then
		local handler = action == "Primary" and sidePrimary or sideSecondary
		return renderedPage == nil and handler()
	end
	if action == "Secondary" and renderedPage == nil and inMatch() and state:GetAttribute("Phase") == "Active" then
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if (humanoid and humanoid.Health <= 0) or (not humanoid and (player:GetAttribute("RespawnAt") or 0) > 0) then
			openDeployment(false)
			return true
		end
	end
	if inRange() or activity then
		if action == "Pause" and not SideModes.interlude(player, activity) then
			navigate(if overlay == "Pause" then nil else "Pause")
			return true
		end
		return false
	end
	if not inMatch() or action == "Primary" or action == "Secondary" then
		return false
	end
	local phase = state:GetAttribute("Phase")
	if phase ~= "Active" and phase ~= "Results" then
		return false
	end
	if action == "Pause" and phase == "Results" then
		return false
	end
	if overlay == action then
		navigate(nil)
	else
		navigate(action)
	end
	return true
end

local scoreboardButton = Presentation.button(matchHud, "Scoreboard", "SCORE", UDim2.new(1, -79, 0, 8), UDim2.fromOffset(65, 42), function()
	panelAction("Scoreboard")
end)
scoreboardButton.Selectable = false
scoreboardButton.TextSize = 12
local pauseButton = Presentation.button(matchHud, "Pause", "MENU", UDim2.new(1, -151, 0, 8), UDim2.fromOffset(65, 42), function()
	panelAction("Pause")
end)
pauseButton.Selectable = false
pauseButton.TextSize = 12

local respawnClass = Presentation.button(respawn, "RespawnClass", "CHANGE CLASS", UDim2.new(0.5, 0, 1, -24), UDim2.new(0.76, 0, 0, 37), function()
	panelAction("Secondary")
end)
respawnClass.AnchorPoint = Vector2.new(0.5, 0.5)
respawnClass.Selectable = false
respawnClass.TextSize = 13

local builders = {
	Title = buildTitle,
	Lobby = buildLobby,
	Party = buildParty,
	MapVote = buildVote,
	Loading = buildLoading,
	Countdown = buildCountdown,
	Results = buildResults,
	Scoreboard = buildScoreboard,
	Pause = buildPause,
	Deployment = buildDeployment,
	Settings = buildSettings,
	Modes = buildModes,
	ZombiesMenu = buildZombies,
	ZombiesCrossQueue = buildZombiesCrossQueue,
	ZombiesTransfer = buildZombiesTransfer,
	ZombiesInbox = buildZombiesInbox,
	ZombiesReconnect = buildZombiesReconnect,
	ZombiesInvitePanel = buildZombiesInvitePanel,
	ZombiesLoreArchive = function() buildZombiesLore("archive") end,
	ZombiesFieldRecords = function() buildZombiesLore("field") end,
	ZombiesRecords = buildZombiesRecords,
	CampaignMenu = buildCampaign,
	CampaignRestart = buildCampaignRestart,
	Evidence = buildEvidence,
	Credits = buildCredits,
}

local function buildLoadouts(page)
	local title = page == "Loadouts" and "LOADOUTS" or "BARRACKS"
	header(title, "", function()
		if loadoutEditor and loadoutEditor.back then
			loadoutEditor.back()
		else
			navigate(nil)
		end
	end)
	local editor = Loadouts.open(page, {
		parent = panelBody,
		arsenal = Arsenal,
		shared = shared,
		lobby = lobby,
		player = player,
		canEdit = function()
			return not inMatch() or state:GetAttribute("Phase") ~= "Active"
		end,
		onTestRange = if page == "Loadouts" and not inMatch() and not SideModes.active(player) then function(draft)
			lobby:FireServer("Range", draft)
			navigate(nil)
		end else nil,
		onClose = function()
			navigate(nil)
		end,
		focus = function(button)
			preferredButton = button
			focusMenu()
		end,
	})
	loadoutEditor = editor
	updatePanel = editor.refresh
end

local function phasePage(phase, joined, activity, interlude)
	if SideModes.crossQueueState(player) == "Joining" then
		return "ZombiesTransfer"
	end
	if activity and interlude then
		return "SideInterlude"
	end
	if overlay then
		return overlay
	end
	if joined and (phase == "MapVote" or phase == "Loading" or phase == "Countdown" or phase == "Results") then
		return phase
	end
	if activity or inRange() or (joined and phase == "Active") then
		return nil
	end
	return opened and "Lobby" or "Title"
end

local function updateMatchHud(phase, joined, modalPage, activity)
	local practicing = inRange()
	matchHud.Visible = (activity ~= nil or practicing or (joined and phase == "Active")) and modalPage == nil
	local showCombatHud = matchHud.Visible and (not activity or SideModes.canControl(player))
	if gui:GetAttribute("GameplayVisible") ~= showCombatHud then
		gui:SetAttribute("GameplayVisible", showCombatHud)
	end
	aimOverlay.Enabled = showCombatHud
	if not matchHud.Visible then
		updateTeammateMarkers(false)
		updateSideHud(nil)
		updateZombiesCombatHud(nil)
		if not joined or phase ~= "Active" then
			table.clear(recentEliminations)
		end
		return
	end
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local alive = humanoid and humanoid.Health > 0
	local hardcore = not activity and not practicing and state:GetAttribute("Mode") == "Hardcore"
	local preferredInput = UserInputService.PreferredInput
	local touch = preferredInput == Enum.PreferredInput.Touch
	if character ~= lastCharacter then
		lastCharacter = character
		lastHitPulse = character and character:GetAttribute("HitPulse")
		hitUntil = 0
		characterDeathAt = nil
	end

	if activity == "Zombies" then
		score.Text = string.format("ROUND %d   •   %d CREDITS", player:GetAttribute("ZombiesRound") or 1, player:GetAttribute("ZombiesCredits") or 0)
	elseif activity == "Campaign" then
		score.Text = player:GetAttribute("CampaignTitle") or "CAMPAIGN"
	elseif practicing then
		score.Text = RangePanel.scoreText(player)
	else
		score.Text = string.format("RW  %02d      %s      %02d  HS", state:GetAttribute("Rookwell") or 0, timeText(state:GetAttribute("Remaining")), state:GetAttribute("Harrow") or 0)
	end
	updateSideHud(activity)
	local zone = updateMinimap(joined and not activity and not practicing and not hardcore and alive == true)
	local status = if practicing then player:GetAttribute("RangeNotice") elseif not activity then player:GetAttribute("MatchNotice") else nil
	local time = workspace:GetServerTimeNow()
	if character and (character:GetAttribute("FlashUntil") or 0) > time then
		matchNotice.Text = "Disoriented"
	elseif character and (character:GetAttribute("StunnedUntil") or 0) > time then
		matchNotice.Text = "Stunned"
	elseif character and (character:GetAttribute("EquipmentWarningUntil") or 0) > time then
		matchNotice.Text = "Equipment nearby"
	elseif type(status) == "string" and status ~= "" then
		matchNotice.Text = status
	elseif practicing then
		matchNotice.Text = if touch and (player:GetAttribute("RangeShots") or 0) == 0
			then "Hold FIRE and drag to aim."
			else RangePanel.hitText(player)
	elseif not practicing and not activity then
		local faction = player.Team and player.Team.Name
		matchNotice.Text = zone or (faction == "Rookwell" and "Rookwell Defense Group" or (faction == "Harrow" and "Harrow Strategic Services" or ""))
	else
		matchNotice.Text = ""
	end
	for index, row in ipairs(feed) do
		local entry = recentEliminations[index]
		row.Visible = joined and not hardcore and entry ~= nil and os.clock() < entry.untilAt
		row.Text = entry and entry.label or ""
	end
	pauseButton.Visible = touch
	scoreboardButton.Visible = touch and not practicing and not activity
	local viewport = full.AbsoluteSize
	local touchSettings = touch and playerSettings.get()
	local leftHanded = touchSettings and touchSettings.touchLeftHanded
	local zombiesCombat = activity == "Zombies" and showCombatHud and alive == true
	local zombiesEquipment = zombiesCombat and type(character:GetAttribute("ZombiesLethalCharges")) == "number"
		and type(character:GetAttribute("ZombiesTacticalCharges")) == "number"
	local compactZombiesEquipment = zombiesEquipment and touch and ResponsiveLayout.isCompact(viewport)
	local tdmEquipment = showCombatHud and alive == true and joined and phase == "Active" and not hardcore and not practicing and not activity
		and type(character:GetAttribute("LethalReady")) == "boolean" and type(character:GetAttribute("TacticalReady")) == "boolean"
	equipmentReadout.Visible = tdmEquipment or (zombiesEquipment and not compactZombiesEquipment)
	local layout = ResponsiveLayout.hud(viewport, touch, mapPanel.Visible, scoreboardButton.Visible, leftHanded,
		activity ~= nil, equipmentReadout.Visible, touchSettings, activity == "Zombies")
	local size = UDim2.fromOffset(layout.actionWidth, 42)
	pauseButton.Position, pauseButton.Size = UDim2.fromOffset(layout.pauseX, 8), size
	scoreboardButton.Position, scoreboardButton.Size = UDim2.fromOffset(layout.scoreX, 8), size
	scoreCard.Position, scoreCard.Size = UDim2.fromOffset(layout.clockX, 8), UDim2.fromOffset(layout.clockWidth, 48)
	mapPanel.Position, mapPanel.Size = UDim2.fromOffset(layout.pad, 8), UDim2.fromOffset(layout.mapSize, layout.mapSize)
	health.Position, health.Size = UDim2.fromOffset(layout.healthX, layout.healthY), UDim2.fromOffset(layout.healthWidth, 49)
	ammo.Position, ammo.Size = UDim2.fromOffset(layout.ammoX, layout.ammoY), UDim2.fromOffset(layout.ammoWidth, layout.ammoHeight)
	respawnClass.Visible = showCombatHud and joined and phase == "Active" and not alive and not activity
	respawnClass.Text = if preferredInput == Enum.PreferredInput.Gamepad then "D-PAD LEFT  CHANGE CLASS"
		elseif preferredInput == Enum.PreferredInput.KeyboardAndMouse then "K  CHANGE CLASS" else "CHANGE CLASS"
	respawn.Size = UDim2.fromOffset(math.max(1, math.min(308, viewport.X - 22)), respawnClass.Visible and 124 or 82)
	local noticeX, noticeWidth = layout.noticeX, layout.noticeWidth
	if joined and not hardcore and not activity and not practicing then
		local feedWidth = math.max(1, math.min(240, math.floor(viewport.X * 0.30)))
		local feedX = math.max(0, viewport.X - layout.pad - feedWidth)
		for index, row in ipairs(feed) do
			row.Position, row.Size = UDim2.fromOffset(feedX, 61 + (index - 1) * 18), UDim2.fromOffset(feedWidth, 18)
		end
		if feed[1].Visible then
			local leftEdge = mapPanel.Visible and (layout.pad + layout.mapSize + 6) or layout.pad
			noticeX, noticeWidth = ResponsiveLayout.centered(viewport.X, 330, leftEdge, feedX - 6)
		end
	end
	matchNotice.Position, matchNotice.Size = UDim2.fromOffset(noticeX, activity and 155 or 61), UDim2.fromOffset(noticeWidth, 22)
	matchNotice.Visible = matchNotice.Text ~= ""
	reticle.Visible = showCombatHud and alive and not hardcore and not character:GetAttribute("Aiming")
	health.Visible = showCombatHud and alive and not hardcore
	ammo.Visible = showCombatHud and alive and not hardcore
	updateZombiesCombatHud(if zombiesCombat then character else nil, compactZombiesEquipment, viewport, if touch then touchSettings else nil)
	respawn.Visible = showCombatHud and not alive and not activity
	if alive then
		characterDeathAt = nil
		healthLabel.Text = string.format("HEALTH  %d", math.ceil(humanoid.Health))
		healthFill.Size = UDim2.fromScale(math.clamp(humanoid.Health / math.max(1, humanoid.MaxHealth), 0, 1), 1)
		weaponLabel.Text = string.upper(character:GetAttribute("WeaponName") or "")
		local magazine = character:GetAttribute("Ammo") or 0
		local reserve = character:GetAttribute("Reserve") or 0
		local loading = character:GetAttribute("Reloading") == true
		weaponLabel.Position = UDim2.fromOffset(10, if compactZombiesEquipment then 0 else 2)
		weaponLabel.Size = UDim2.new(1, -20, 0, if compactZombiesEquipment then 15 else 21)
		ammoLabel.Position = UDim2.fromOffset(10, if compactZombiesEquipment then 13 else 20)
		ammoLabel.Size = UDim2.new(1, -20, 0, if compactZombiesEquipment then 20 else 25)
		ammoLabel.Text = if loading then "RELOADING" elseif practicing then string.format("%02d  /  ∞", magazine)
			else string.format("%02d  /  %d", magazine, reserve)
		if equipmentReadout.Visible then
			local showHint = preferredInput == Enum.PreferredInput.Gamepad
			local inset = showHint and 24 or 0
			for index, slot in ipairs(equipmentSlots) do
				local charges = if zombiesEquipment then character:GetAttribute("Zombies" .. slot.category .. "Charges")
					elseif character:GetAttribute(slot.category .. "Ready") then 1 else 0
				local name = character:GetAttribute(slot.category .. "Name")
				slot.hint.Visible = showHint
				slot.name.Position = UDim2.fromOffset(inset, 1 + (index - 1) * 13)
				slot.name.Size = UDim2.new(1, -15 - inset, 0, 13)
				slot.name.Text = if zombiesEquipment then slot.zombiesName elseif type(name) == "string" and name ~= "" then name else slot.category
				slot.name.TextColor3 = if charges > 0 then Color.Text else Color.Muted
				slot.count.Text = tostring(charges)
				slot.count.TextColor3 = if charges > 0 then Color.Accent else Color.Muted
			end
		end
		local reloadStart = character:GetAttribute("ReloadStartAt") or 0
		local reloadFinish = character:GetAttribute("ReloadFinishAt") or 0
		reloadTrack.Visible = loading and reloadStart > 0 and reloadFinish > reloadStart
		if reloadTrack.Visible then
			reloadFill.Size = UDim2.fromScale(math.clamp((time - reloadStart) / (reloadFinish - reloadStart), 0, 1), 1)
		end
		local pulse = character:GetAttribute("HitPulse")
		if pulse ~= nil and pulse ~= lastHitPulse then
			lastHitPulse = pulse
			hitUntil = os.clock() + 0.17
		end
	else
		characterDeathAt = characterDeathAt or workspace:GetServerTimeNow()
		local replicated = player:GetAttribute("RespawnAt")
		local respawnAt = type(replicated) == "number" and replicated > 0 and replicated or characterDeathAt + 3
		local remaining = math.max(0, math.ceil(respawnAt - workspace:GetServerTimeNow()))
		respawnTitle.Text = remaining > 0 and ("Redeploying in " .. remaining) or "Redeploying"
		local attacker = player:GetAttribute("LastAttacker")
		respawnDetail.Text = attacker and attacker ~= "" and ("Eliminated by " .. attacker) or ""
	end
	local flashUntil = character and character:GetAttribute("FlashUntil") or 0
	flash.Visible = showCombatHud and alive == true and flashUntil > time
	updateTeammateMarkers(showCombatHud and alive == true and joined and phase == "Active" and not practicing and not activity
		and not flash.Visible and not GuiService.MenuIsOpen)
	if flash.Visible then
		flash.BackgroundColor3 = if playerSettings.get().reduceFlashes then Color3.fromRGB(28, 36, 42) else Color.Text
	end
	hit.Visible = alive and not hardcore and os.clock() < hitUntil
end

render = function()
	local phase = state:GetAttribute("Phase") or "Waiting"
	local joined = inMatch()
	local practicing = inRange()
	local activity = SideModes.active(player)
	local interlude = SideModes.interlude(player, activity)
	local activityChanged = activity ~= previousActivity or interlude ~= previousInterlude
	if joined ~= previousInMatch or practicing ~= previousInRange or activityChanged or (phase ~= previousPhase and joined and phase ~= "MapVote") then
		if overlay == "Settings" then
			playerSettings.save()
		end
		overlay = nil
	end
	previousInMatch = joined
	previousInRange = practicing
	previousPhase = phase
	previousActivity = activity
	previousInterlude = interlude
	local page = phasePage(phase, joined, activity, interlude)
	if page ~= renderedPage or (page == "SideInterlude" and activityChanged) then
		dismissTouchEditor()
		local selection = GuiService.SelectedObject
		if renderedPage and selectable(selection) then
			lastFocus[renderedPage] = selection.Name
		end
		if loadoutEditor and loadoutEditor.close then
			loadoutEditor.close()
		end
		loadoutEditor = nil
		updatePanel = nil
		preferredButton = nil
		renderedPage = page
		panelShade.Visible = page ~= nil
		local cinematic = page == "SideInterlude" and sceneInterlude(activity, interlude)
		menuAllowsScroll = not cinematic and page ~= "Title"
		panelWindow.CanvasPosition = Vector2.zero
		fitPanel()
		panelShade.BackgroundTransparency = cinematic and 1 or 0.05
		panel.BackgroundTransparency = cinematic and 1 or 0
		panelStroke.Enabled = not cinematic
		gui:SetAttribute("MenuVisible", page ~= nil)
		Presentation.clear(panelBody)
		if page then
			if page == "Loadouts" or page == "Barracks" then
				buildLoadouts(page)
			elseif page == "SideInterlude" then
				buildInterlude(activity, interlude)
			else
				builders[page]()
			end
		end
		if controls then
			if page then
				controls:Disable()
			else
				controls:Enable()
			end
		end
		focusMenu()
	end
	if updatePanel then
		updatePanel()
	end
	if page then
		scaleMenuText()
		if UserInputService.PreferredInput == Enum.PreferredInput.Gamepad then
			focusMenu()
		end
	end
	updateMatchHud(phase, joined, page, activity)
end

UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(function()
	if UserInputService.PreferredInput == Enum.PreferredInput.Gamepad then
		dismissTouchEditor()
	end
	fitPanel()
	render()
	focusMenu()
end)

task.spawn(function()
	local playerScripts = player:WaitForChild("PlayerScripts")
	local playerModule = playerScripts:WaitForChild("PlayerModule", 10)
	if playerModule then
		local ok, module = pcall(require, playerModule)
		if ok and module.GetControls then
			controls = module:GetControls()
			if renderedPage then
				controls:Disable()
			end
		end
	end
end)

local elapsed = 0
RunService.Heartbeat:Connect(function(deltaTime)
	elapsed += deltaTime
	if elapsed >= 0.085 then
		elapsed = 0
		render()
	end
end)

render()
task.spawn(function()
	Controls.start(player, remotes, touchLayer, Presentation.touchButton, function()
		return (SideModes.canControl(player) or inRange() or (inMatch() and state:GetAttribute("Phase") == "Active")) and renderedPage == nil
	end, panelAction, playerSettings.get)
end)
