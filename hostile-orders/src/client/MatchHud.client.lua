local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Presentation = require(script.Parent.Presentation)
local Controls = require(script.Parent.Controls)
local Loadouts = require(script.Parent.Loadouts)
local Color = Presentation.Color

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local shared = ReplicatedStorage:WaitForChild("HostileOrders")
local state = shared:WaitForChild("MatchState")
local remotes = shared:WaitForChild("Remotes")
local lobby = shared:FindFirstChild("LobbyAction") or remotes:WaitForChild("LobbyAction")
local Arsenal = require(shared:WaitForChild("Arsenal"))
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
gui.ClipToDeviceSafeArea = true
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
gui:SetAttribute("BaseFOV", 75)
gui:SetAttribute("ReducedEffects", true)
gui.Parent = playerGui

local full = Presentation.frame(gui, "Screen", UDim2.fromScale(0, 0), UDim2.fromScale(1, 1), nil, 1)
local matchHud = Presentation.frame(full, "MatchHud", UDim2.fromScale(0, 0), UDim2.fromScale(1, 1), nil, 1)
local touchLayer = Presentation.frame(matchHud, "TouchActions", UDim2.fromScale(0, 0), UDim2.fromScale(1, 1), nil, 1)
touchLayer.Visible = false

local scoreCard = Presentation.frame(matchHud, "MatchClock", UDim2.new(0.5, -145, 0, 8), UDim2.fromOffset(290, 48), Color.Background, 0.12)
Presentation.stroke(scoreCard)
local score = Presentation.label(scoreCard, "", UDim2.fromOffset(5, 0), UDim2.new(1, -10, 1, 0), 14, Color.Text, true)
score.TextXAlignment = Enum.TextXAlignment.Center
Presentation.frame(scoreCard, "RookwellStripe", UDim2.fromOffset(0, 0), UDim2.fromOffset(73, 3), Color.Rookwell)
Presentation.frame(scoreCard, "HarrowStripe", UDim2.new(1, -73, 0, 0), UDim2.fromOffset(73, 3), Color.Harrow)

local aimOverlay = Instance.new("ScreenGui")
aimOverlay.Name = "HostileOrdersAimOverlay"
aimOverlay.IgnoreGuiInset = true
aimOverlay.ScreenInsets = Enum.ScreenInsets.None
aimOverlay.ClipToDeviceSafeArea = false
aimOverlay.ResetOnSpawn = false
aimOverlay.DisplayOrder = 7
aimOverlay.Parent = playerGui

local reticle = Presentation.frame(aimOverlay, "Reticle", UDim2.fromScale(0.5, 0.5), UDim2.fromOffset(24, 24), nil, 1)
reticle.AnchorPoint = Vector2.new(0.5, 0.5)
for _, stroke in ipairs({ { 0, 11, 6, 2 }, { 18, 11, 6, 2 }, { 11, 0, 2, 6 }, { 11, 18, 2, 6 } }) do
	Presentation.frame(reticle, "ReticleLine", UDim2.fromOffset(stroke[1], stroke[2]), UDim2.fromOffset(stroke[3], stroke[4]), Color.Text)
end
local hit = Presentation.label(aimOverlay, "×", UDim2.new(0.5, -12, 0.5, -13), UDim2.fromOffset(24, 26), 21, Color.Accent, true)
hit.TextXAlignment = Enum.TextXAlignment.Center
hit.Visible = false

local mapPanel = Presentation.frame(matchHud, "TeamMinimap", UDim2.fromOffset(15, 8), UDim2.fromOffset(104, 104), Color.Background, 0.16)
Presentation.stroke(mapPanel)
Presentation.frame(mapPanel, "EastWest", UDim2.new(0, 5, 0.5, 0), UDim2.new(1, -10, 0, 1), Color.Border, 0.25)
Presentation.frame(mapPanel, "NorthSouth", UDim2.new(0.5, 0, 0, 5), UDim2.new(0, 1, 1, -10), Color.Border, 0.25)
Presentation.label(mapPanel, "N", UDim2.new(0.5, 5, 0, 2), UDim2.fromOffset(13, 13), 10, Color.Muted, true)
local mapMarkers = {}

local health = Presentation.frame(matchHud, "Health", UDim2.new(0, 16, 1, -66), UDim2.fromOffset(118, 49), Color.Background, 0.16)
Presentation.stroke(health)
local healthLabel = Presentation.label(health, "", UDim2.fromOffset(10, 3), UDim2.fromOffset(96, 26), 14, Color.Text, true)
local healthTrack = Presentation.frame(health, "Track", UDim2.fromOffset(10, 34), UDim2.fromOffset(96, 4), Color.Border)
local healthFill = Presentation.frame(healthTrack, "Fill", UDim2.fromOffset(0, 0), UDim2.fromScale(1, 1), Color.Accent)

local ammo = Presentation.frame(matchHud, "Ammo", UDim2.new(1, -193, 1, -66), UDim2.fromOffset(181, 49), Color.Background, 0.16)
Presentation.stroke(ammo)
local weaponLabel = Presentation.label(ammo, "", UDim2.fromOffset(10, 2), UDim2.fromOffset(161, 21), 13, Color.Muted, true)
weaponLabel.TextXAlignment = Enum.TextXAlignment.Right
local ammoLabel = Presentation.label(ammo, "", UDim2.fromOffset(10, 20), UDim2.fromOffset(161, 25), 17, Color.Text, true)
ammoLabel.TextXAlignment = Enum.TextXAlignment.Right

local respawn = Presentation.frame(matchHud, "Respawn", UDim2.new(0.5, -154, 0.5, -41), UDim2.fromOffset(308, 82), Color.Background, 0.1)
Presentation.stroke(respawn)
local respawnTitle = Presentation.label(respawn, "Redeploying", UDim2.fromOffset(12, 7), UDim2.new(1, -24, 0, 33), 24, Color.Text, true)
respawnTitle.TextXAlignment = Enum.TextXAlignment.Center
local respawnDetail = Presentation.label(respawn, "", UDim2.fromOffset(12, 42), UDim2.new(1, -24, 0, 25), 14, Color.Muted)
respawnDetail.TextXAlignment = Enum.TextXAlignment.Center

local matchNotice = Presentation.label(matchHud, "", UDim2.new(0.5, -200, 0, 63), UDim2.fromOffset(400, 22), 13, Color.Text, true)
matchNotice.TextXAlignment = Enum.TextXAlignment.Center
local flash = Presentation.frame(matchHud, "FlashEffect", UDim2.fromScale(0, 0), UDim2.fromScale(1, 1), Color.Text, 0.8)
flash.Visible = false

local panelShade = Presentation.frame(full, "MenuBackground", UDim2.fromScale(0, 0), UDim2.fromScale(1, 1), Color.Background, 0.05)
local gradient = Instance.new("UIGradient")
gradient.Color = ColorSequence.new(Color3.fromRGB(188, 201, 190), Color3.fromRGB(90, 103, 97))
gradient.Rotation = 30
gradient.Parent = panelShade
local panel = Presentation.frame(panelShade, "Menu", UDim2.fromScale(0.5, 0.5), UDim2.fromOffset(872, 438), Color.Panel)
panel.AnchorPoint = Vector2.new(0.5, 0.5)
local panelScale = Instance.new("UIScale")
panelScale.Parent = panel
Presentation.stroke(panel)
local panelBody = Presentation.frame(panel, "Content", UDim2.fromOffset(0, 0), UDim2.fromScale(1, 1), nil, 1)

local opened = false
local overlay
local previousPhase
local previousInMatch
local previousInRange
local renderedPage
local preferredButton
local updatePanel
local panelDensity = 1
local lastCharacter
local lastHitPulse
local hitUntil = 0
local controls
local reduceEffects = true
local characterDeathAt
local render
local loadoutEditor

local function inMatch()
	return player:GetAttribute("InMatch") == true
end

local function timeText(seconds)
	local whole = math.max(0, math.floor(seconds or 0))
	return string.format("%02d:%02d", math.floor(whole / 60), whole % 60)
end

local function fitPanel()
	local size = full.AbsoluteSize
	local fit = math.min((size.X - 22) / 872, (size.Y - 16) / 438, 1.1)
	panelScale.Scale = math.max(0.15, fit * panelDensity)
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

local function focusMenu()
	if UserInputService.PreferredInput ~= Enum.PreferredInput.Gamepad then
		return
	end
	local current = GuiService.SelectedObject
	if not panelShade.Visible then
		if current and current:IsDescendantOf(full) then
			GuiService.SelectedObject = nil
		end
		return
	end
	if current and current:IsDescendantOf(panelBody) and visibleSelection(current) then
		return
	end
	if preferredButton and preferredButton.Parent and visibleSelection(preferredButton) then
		GuiService.SelectedObject = preferredButton
		return
	end
	for _, guiObject in ipairs(panelBody:GetDescendants()) do
		if guiObject:IsA("GuiButton") and guiObject.Selectable and visibleSelection(guiObject) then
			GuiService.SelectedObject = guiObject
			return
		end
	end
end

local function menuButton(name, caption, x, y, width, height, callback)
	return Presentation.button(panelBody, name, caption, UDim2.fromOffset(x, y), UDim2.fromOffset(width, height), callback)
end

local function label(text, x, y, width, height, fontSize, color, bold)
	return Presentation.label(panelBody, text, UDim2.fromOffset(x, y), UDim2.fromOffset(width, height), fontSize, color, bold)
end

local function navigate(name)
	overlay = name
	render()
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
	Presentation.frame(panelBody, "TitleAccent", UDim2.fromOffset(42, 102), UDim2.fromOffset(5, 118), Color.Accent)
	label("HOSTILE ORDERS", 64, 104, 745, 89, 66, Color.Text, true)
	label("Multiplayer • Team Deathmatch", 66, 184, 710, 34, 23, Color.Muted)
	preferredButton = menuButton("Continue", "CONTINUE", 66, 267, 258, 56, function()
		opened = true
		render()
	end)
	local prompt = label("", 66, 333, 460, 30, 14, Color.Muted)
	updatePanel = function()
		local input = UserInputService.PreferredInput
		prompt.Text = input == Enum.PreferredInput.Gamepad and "Press A to continue"
			or (input == Enum.PreferredInput.Touch and "Tap to continue" or "")
	end
end

local function buildLobby()
	header("HOSTILE ORDERS", "MULTIPLAYER     •     TEAM DEATHMATCH")
	local rank = label("", 640, 30, 208, 30, 15, Color.Accent, true)
	rank.TextXAlignment = Enum.TextXAlignment.Right
	local queueStatus = label("", 24, 319, 824, 25, 16, Color.Accent, true)
	local selectedClass = label("", 24, 346, 568, 25, 14, Color.Muted)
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
				lobby:FireServer("Queue", mode)
			end
		end)
	end
	preferredButton = joinButtons[1]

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
		for index, playlist in ipairs(playlists) do
			local mode = playlist[1]
			local count = state:GetAttribute("Queue" .. mode) or 0
			joinButtons[index].Text = queue == mode and ("CANCEL QUEUE  •  " .. count .. " WAITING")
				or ("QUEUE " .. string.upper(mode) .. "  •  " .. count .. " WAITING")
		end
	end
end

local function buildVote()
	header("VOTE FOR A MAP", "")
	local detail = label("", 24, 59, 706, 27, 16, Color.Muted)
	local options = {}
	for index = 1, 3 do
		local x = 24 + (index - 1) * 280
		local option = menuButton("Map" .. index, "", x, 130, 264, 132, function()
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
			if option.Visible then
				local votes = state:GetAttribute("VoteCount" .. index) or 0
				local suffix = voteMap == mapId and " • Selected" or ""
				option.Text = string.format("%s\n%d %s%s", mapNames[mapId], votes, votes == 1 and "vote" or "votes", suffix)
			end
		end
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
	local summary = label("", 24, 119, 824, 52, 33, Color.Text, true)
	local resultScore = label("", 24, 175, 824, 45, 22, Color.Accent, true)
	local stats = label("", 24, 228, 824, 33, 17, Color.Muted)
	local progress = label("", 24, 272, 824, 29, 15, Color.Muted)
	preferredButton = menuButton("Scoreboard", "SCOREBOARD", 24, 366, 240, 50, function()
		navigate("Scoreboard")
	end)
	updatePanel = function()
		local winner = state:GetAttribute("Winner") or ""
		local outcomes = {
			Rookwell = "Rookwell Defense Group wins",
			Harrow = "Harrow Strategic Services wins",
			Draw = "Draw",
			Abandoned = "Match abandoned",
		}
		summary.Text = outcomes[winner] or "Match complete"
		resultScore.Text = string.format("Rookwell  %02d     •     %02d  Harrow", state:GetAttribute("Rookwell") or 0, state:GetAttribute("Harrow") or 0)
		stats.Text = string.format("Eliminations %d     Deaths %d     Assists %d", player:GetAttribute("Kills") or 0, player:GetAttribute("Deaths") or 0, player:GetAttribute("Assists") or 0)
		local reward = player:GetAttribute("LastMatchRewardStatus")
		local xp = player:GetAttribute("LastMatchXP")
		local rewardText = type(xp) == "number" and xp > 0 and (xp .. " XP") or ""
		if reward and reward ~= "" then
			rewardText = rewardText ~= "" and (rewardText .. "  •  " .. reward) or reward
		end
		progress.Text = rewardText ~= "" and rewardText or "Returning to lobby after results"
	end
end

local function buildScoreboard()
	header("SCOREBOARD", state:GetAttribute("Map") or "", function()
		navigate(nil)
	end)
	local columns = { { "PLAYER", 34, 482 }, { "K", 526, 95 }, { "D", 631, 95 }, { "A", 736, 95 } }
	for _, column in ipairs(columns) do
		label(column[1], column[2], 100, column[3], 26, 14, Color.Muted, true)
	end
	local rows = Presentation.frame(panelBody, "Rows", UDim2.fromOffset(34, 129), UDim2.fromOffset(800, 294), nil, 1)
	preferredButton = panelBody:FindFirstChild("Back")
	local previousScoreKey
	updatePanel = function()
		local entries = { Rookwell = {}, Harrow = {} }
		local keys = {}
		for _, contender in ipairs(Players:GetPlayers()) do
			local teamName = contender.Team and contender.Team.Name
			if contender:GetAttribute("InMatch") == true and entries[teamName] then
				local entry = {
					name = contender.DisplayName,
					id = contender.UserId,
					kills = contender:GetAttribute("Kills") or 0,
					deaths = contender:GetAttribute("Deaths") or 0,
					assists = contender:GetAttribute("Assists") or 0,
				}
				table.insert(entries[teamName], entry)
				table.insert(keys, table.concat({ teamName, entry.id, entry.kills, entry.deaths, entry.assists }, "/"))
			end
		end
		local scoreKey = table.concat(keys, ",")
		if scoreKey == previousScoreKey then
			return
		end
		previousScoreKey = scoreKey
		Presentation.clear(rows)
		local y = 0
		for _, teamName in ipairs({ "Rookwell", "Harrow" }) do
			Presentation.label(rows, teamName, UDim2.fromOffset(0, y), UDim2.fromOffset(482, 22), 14, Color[teamName], true)
			y += 22
			table.sort(entries[teamName], function(a, b)
				if a.kills ~= b.kills then
					return a.kills > b.kills
				elseif a.assists ~= b.assists then
					return a.assists > b.assists
				elseif a.deaths ~= b.deaths then
					return a.deaths < b.deaths
				end
				return a.id < b.id
			end)
			for _, entry in ipairs(entries[teamName]) do
				local color = entry.id == player.UserId and Color.Accent or Color.Text
				Presentation.label(rows, entry.name, UDim2.fromOffset(0, y), UDim2.fromOffset(482, 22), 14, color)
				Presentation.label(rows, tostring(entry.kills), UDim2.fromOffset(492, y), UDim2.fromOffset(95, 22), 14, color)
				Presentation.label(rows, tostring(entry.deaths), UDim2.fromOffset(597, y), UDim2.fromOffset(95, 22), 14, color)
				Presentation.label(rows, tostring(entry.assists), UDim2.fromOffset(702, y), UDim2.fromOffset(95, 22), 14, color)
				y += 24
			end
		end
	end
end

local function buildPause()
	local practicing = inRange()
	header(practicing and "FIRING RANGE" or "MATCH MENU", practicing and "Practice sessions award no XP." or "The match continues while this menu is open.", function()
		navigate(nil)
	end)
	preferredButton = menuButton("Resume", "RESUME", 24, 128, 332, 56, function()
		navigate(nil)
	end)
	menuButton("ChangeClass", "CHANGE CLASS", 24, 197, 332, 56, function()
		navigate("Loadouts")
	end)
	menuButton("MatchSettings", "SETTINGS", 24, 266, 332, 56, function()
		navigate("Settings")
	end)
	menuButton(practicing and "ExitRange" or "Scoreboard", practicing and "EXIT FIRING RANGE" or "SCOREBOARD", 24, 335, 332, 56, function()
		if practicing then
			lobby:FireServer("ExitRange")
		else
			navigate("Scoreboard")
		end
	end)
end

local function buildSettings()
	header("SETTINGS", "These settings apply for this session.", function()
		navigate((inMatch() or inRange()) and "Pause" or nil)
	end)
	label("Field of view", 24, 128, 330, 48, 20, Color.Text, true)
	label("Menu text size", 24, 207, 330, 48, 20, Color.Text, true)
	label("Reduce flash effects", 24, 286, 330, 48, 20, Color.Text, true)
	local fovButton
	fovButton = menuButton("FieldOfView", tostring(gui:GetAttribute("BaseFOV")), 410, 128, 260, 48, function()
		local nextFov = (gui:GetAttribute("BaseFOV") or 75) + 5
		if nextFov > 95 then
			nextFov = 60
		end
		gui:SetAttribute("BaseFOV", nextFov)
		fovButton.Text = tostring(nextFov)
	end)
	local densityButton
	densityButton = menuButton("TextSize", panelDensity == 1 and "STANDARD" or "COMPACT", 410, 207, 260, 48, function()
		panelDensity = panelDensity == 1 and 0.88 or 1
		densityButton.Text = panelDensity == 1 and "STANDARD" or "COMPACT"
		fitPanel()
	end)
	local effectsButton
	effectsButton = menuButton("ReduceFlash", reduceEffects and "ON" or "OFF", 410, 286, 260, 48, function()
		reduceEffects = not reduceEffects
		gui:SetAttribute("ReducedEffects", reduceEffects)
		effectsButton.Text = reduceEffects and "ON" or "OFF"
	end)
	preferredButton = fovButton
end

local function buildModes()
	header("GAME MODES", "Multiplayer is available in this build.", function()
		navigate(nil)
	end)
	label("Zombies", 24, 127, 440, 42, 24, Color.Text, true)
	label("In development", 24, 172, 680, 25, 15, Color.Muted)
	label("Campaign", 24, 233, 440, 42, 24, Color.Text, true)
	label("In development", 24, 278, 680, 25, 15, Color.Muted)
	preferredButton = panelBody:FindFirstChild("Back")
end

local function buildCredits()
	header("CREDITS", "HOSTILE ORDERS", function()
		navigate(nil)
	end)
	label("Game design and project direction by Meech", 24, 130, 824, 39, 25, Color.Text, true)
	preferredButton = panelBody:FindFirstChild("Back")
end

local function panelAction(action)
	if action == "Back" then
		if overlay then
			if overlay == "Settings" and (inMatch() or inRange()) then
				navigate("Pause")
			elseif loadoutEditor and loadoutEditor.back and (overlay == "Loadouts" or overlay == "Barracks") then
				loadoutEditor.back()
			else
				navigate(nil)
			end
			return true
		end
		return false
	end
	if inRange() then
		if action == "Pause" then
			navigate(if overlay == "Pause" then nil else "Pause")
			return true
		end
		return false
	end
	if not inMatch() then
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

local builders = {
	Title = buildTitle,
	Lobby = buildLobby,
	MapVote = buildVote,
	Countdown = buildCountdown,
	Results = buildResults,
	Scoreboard = buildScoreboard,
	Pause = buildPause,
	Settings = buildSettings,
	Modes = buildModes,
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

local function phasePage(phase, joined)
	if overlay then
		return overlay
	end
	if joined and (phase == "MapVote" or phase == "Countdown" or phase == "Results") then
		return phase
	end
	if inRange() or (joined and phase == "Active") then
		return nil
	end
	return opened and "Lobby" or "Title"
end

local function updateMinimap(show)
	local arena = workspace:FindFirstChild("HostileOrdersMap")
	local width = arena and arena:GetAttribute("Width")
	local depth = arena and arena:GetAttribute("Depth")
	mapPanel.Visible = show and type(width) == "number" and width > 0 and type(depth) == "number" and depth > 0
	if not mapPanel.Visible then
		return
	end
	local liveMarkers = {}
	for _, member in ipairs(Players:GetPlayers()) do
		if member.Team == player.Team and member:GetAttribute("InMatch") == true then
			local character = member.Character
			local status = character and character:FindFirstChildOfClass("Humanoid")
			local rootPart = character and character:FindFirstChild("HumanoidRootPart")
			if rootPart and status and status.Health > 0 then
				local x = 0.5 + rootPart.Position.X / width
				local y = 0.5 + rootPart.Position.Z / depth
				if x >= 0 and x <= 1 and y >= 0 and y <= 1 then
					liveMarkers[member] = true
					local marker = mapMarkers[member]
					if not marker then
						local own = member == player
						local size = own and 8 or 5
						marker = Presentation.frame(mapPanel, "Friendly", UDim2.fromScale(x, y), UDim2.fromOffset(size, size), own and Color.Accent or Color.Text)
						marker.AnchorPoint = Vector2.new(0.5, 0.5)
						marker.Rotation = own and 45 or 0
						mapMarkers[member] = marker
					end
					marker.Position = UDim2.fromScale(0.05 + x * 0.90, 0.05 + y * 0.90)
				end
			end
		end
	end
	for member, marker in pairs(mapMarkers) do
		if not liveMarkers[member] then
			marker:Destroy()
			mapMarkers[member] = nil
		end
	end
end

local function updateMatchHud(phase, joined, modalPage)
	local practicing = inRange()
	matchHud.Visible = (practicing or (joined and phase == "Active")) and modalPage == nil
	if gui:GetAttribute("GameplayVisible") ~= matchHud.Visible then
		gui:SetAttribute("GameplayVisible", matchHud.Visible)
	end
	aimOverlay.Enabled = matchHud.Visible
	if not matchHud.Visible then
		return
	end
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local alive = humanoid and humanoid.Health > 0
	local hardcore = not practicing and state:GetAttribute("Mode") == "Hardcore"
	local touch = UserInputService.PreferredInput == Enum.PreferredInput.Touch
	if character ~= lastCharacter then
		lastCharacter = character
		lastHitPulse = character and character:GetAttribute("HitPulse")
		hitUntil = 0
		characterDeathAt = nil
	end

	score.Text = practicing and "FIRING RANGE   •   NO XP" or string.format("RW  %02d      %s      %02d  HS", state:GetAttribute("Rookwell") or 0, timeText(state:GetAttribute("Remaining")), state:GetAttribute("Harrow") or 0)
	local status = player:GetAttribute("MatchNotice")
	matchNotice.Text = type(status) == "string" and status or ""
	pauseButton.Visible = touch
	pauseButton.Position = UDim2.new(1, practicing and -79 or -151, 0, 8)
	updateMinimap(not practicing and not hardcore and alive == true)
	health.Position = touch and UDim2.fromOffset(15, mapPanel.Visible and 121 or 68) or UDim2.new(0, 16, 1, -66)
	scoreboardButton.Visible = touch and not practicing
	reticle.Visible = alive and not hardcore and not character:GetAttribute("Aiming")
	health.Visible = alive and not hardcore
	ammo.Visible = alive and not hardcore
	respawn.Visible = not alive
	if alive then
		characterDeathAt = nil
		healthLabel.Text = string.format("HEALTH  %d", math.ceil(humanoid.Health))
		healthFill.Size = UDim2.fromScale(math.clamp(humanoid.Health / math.max(1, humanoid.MaxHealth), 0, 1), 1)
		weaponLabel.Text = string.upper(character:GetAttribute("WeaponName") or "")
		ammo.Position = touch and UDim2.new(1, -385, 1, -61) or UDim2.new(1, -193, 1, -66)
		local magazine = character:GetAttribute("Ammo") or 0
		local reserve = character:GetAttribute("Reserve") or 0
		ammoLabel.Text = character:GetAttribute("Reloading") and "RELOADING" or string.format("%02d  /  %d", magazine, reserve)
		local pulse = character:GetAttribute("HitPulse")
		if pulse ~= nil and pulse ~= lastHitPulse then
			lastHitPulse = pulse
			hitUntil = os.clock() + 0.17
		end
	else
		characterDeathAt = characterDeathAt or workspace:GetServerTimeNow()
		local respawnAt = player:GetAttribute("RespawnAt") or characterDeathAt + 3
		local remaining = math.max(0, math.ceil(respawnAt - workspace:GetServerTimeNow()))
		respawnTitle.Text = remaining > 0 and ("Redeploying in " .. remaining) or "Redeploying"
		local attacker = player:GetAttribute("LastAttacker")
		respawnDetail.Text = attacker and attacker ~= "" and ("Eliminated by " .. attacker) or ""
	end
	local flashUntil = character and character:GetAttribute("FlashUntil") or 0
	flash.Visible = not reduceEffects and alive and flashUntil > workspace:GetServerTimeNow()
	hit.Visible = alive and not hardcore and os.clock() < hitUntil
end

render = function()
	local phase = state:GetAttribute("Phase") or "Waiting"
	local joined = inMatch()
	local practicing = inRange()
	if joined ~= previousInMatch or practicing ~= previousInRange or (phase ~= previousPhase and joined and phase ~= "MapVote") then
		overlay = nil
	end
	previousInMatch = joined
	previousInRange = practicing
	previousPhase = phase
	local page = phasePage(phase, joined)
	if page ~= renderedPage then
		if loadoutEditor and loadoutEditor.close then
			loadoutEditor.close()
		end
		loadoutEditor = nil
		updatePanel = nil
		preferredButton = nil
		renderedPage = page
		panelShade.Visible = page ~= nil
		Presentation.clear(panelBody)
		if page then
			if page == "Loadouts" or page == "Barracks" then
				buildLoadouts(page)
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
	updateMatchHud(phase, joined, page)
end

UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(function()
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
		return (inRange() or (inMatch() and state:GetAttribute("Phase") == "Active")) and renderedPage == nil
	end, panelAction)
end)
