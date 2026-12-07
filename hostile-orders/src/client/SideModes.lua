local Presentation = require(script.Parent.Presentation)
local ResponsiveLayout = require(script.Parent.ResponsiveLayout)
local CampaignGuidance = require(script.Parent.CampaignGuidance)
local Color = Presentation.Color
local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")

local SideModes = {}
local difficulties = { "Recruit", "Operator", "Veteran", "Hardcore" }

local function teammates(player)
	local sessionId = player:GetAttribute("ZombiesSessionId")
	local others = {}
	if type(sessionId) ~= "string" or sessionId == "" then
		return others
	end
	for _, member in ipairs(Players:GetPlayers()) do
		if member ~= player and member:GetAttribute("ZombiesActive") == true
			and member:GetAttribute("ZombiesSessionId") == sessionId then
			table.insert(others, member)
		end
	end
	table.sort(others, function(a, b)
		return a.UserId < b.UserId
	end)
	return others
end

function SideModes.active(player)
	if player:GetAttribute("ZombiesActive") == true then
		return "Zombies"
	elseif player:GetAttribute("InCampaign") == true or player:GetAttribute("CampaignActive") == true then
		return "Campaign"
	end
	return nil
end

function SideModes.interlude(player, mode)
	if mode == "Zombies" then
		local phase = player:GetAttribute("ZombiesPhase")
		local playerState = player:GetAttribute("ZombiesState")
		if phase == "Ended" then
			return "Survival ended"
		elseif phase == "ExtractionVote" and player:GetAttribute("ZombiesCoop") ~= true then
			return "Extraction vote"
		elseif playerState == "Downed" and player:GetAttribute("ZombiesCoop") ~= true then
			return "Downed"
		end
	elseif mode == "Campaign" then
		local phase = player:GetAttribute("CampaignPhase")
		if phase and phase ~= "" and phase ~= "Gameplay" then
			return phase
		end
	end
	return nil
end

function SideModes.canControl(player)
	local mode = SideModes.active(player)
	local playerState = player:GetAttribute("ZombiesState")
	return mode == "Zombies" and playerState ~= "Downed" and playerState ~= "Eliminated"
		and SideModes.interlude(player, mode) == nil
		or (mode == "Campaign" and player:GetAttribute("CampaignPhase") == "Gameplay")
end

local function menuButton(parent, name, text, x, y, width, height, action)
	return Presentation.button(parent, name, text, UDim2.fromOffset(x, y), UDim2.fromOffset(width, height), action)
end

local function menuLabel(parent, text, x, y, width, height, size, color, bold)
	return Presentation.label(parent, text, UDim2.fromOffset(x, y), UDim2.fromOffset(width, height), size, color, bold)
end

local function placeModeElement(element, x, y, width, height)
	element.Position = UDim2.fromOffset(x, y)
	element.Size = UDim2.fromOffset(width, height)
end

local function modeButton(parent, name, text, action, primary)
	local button = Presentation.button(parent, name, text, UDim2.fromOffset(0, 0), UDim2.fromOffset(0, 0), action, primary)
	button.TextWrapped = true
	button.TextTruncate = Enum.TextTruncate.None
	local padding = Instance.new("UIPadding")
	padding.PaddingLeft = UDim.new(0, 6)
	padding.PaddingRight = UDim.new(0, 6)
	padding.Parent = button
	return button
end

local function modeText(parent, name, text, size, color, bold)
	local label = menuLabel(parent, text, 0, 0, 0, 0, size, color, bold)
	label.Name = name
	label.TextWrapped = true
	label.TextTruncate = Enum.TextTruncate.None
	return label
end

local function modeHeader(context, title, subtitle)
	local heading = modeText(context.panel, "ModeTitle", title, 24, Color.Text, true)
	local detail = menuLabel(context.panel, subtitle, 0, 0, 0, 0, 14, Color.Muted)
	local back = modeButton(context.panel, "Back", "BACK", context.back)
	return back, detail, function(width)
		local backWidth = math.min(104, math.floor(width / 3))
		placeModeElement(heading, 0, 0, width - backWidth - 8, 32)
		placeModeElement(detail, 0, 32, width - backWidth - 8, 20)
		placeModeElement(back, width - backWidth, 0, backWidth, 48)
	end
end

function SideModes.zombiesQueueMap(player)
	if player:GetAttribute("InMatch") == true or player:GetAttribute("InRange") == true or SideModes.active(player) then
		return nil
	end
	local mapId = player:GetAttribute("ZombiesQueueMap")
	return type(mapId) == "string" and mapId ~= "" and mapId or nil
end

function SideModes.describeZombiesQueue(player, catalog)
	local mapId = SideModes.zombiesQueueMap(player)
	if not mapId then
		return nil
	end
	local map = catalog.MapById[mapId]
	local count = player:GetAttribute("ZombiesQueueCount") or 1
	local startAt = player:GetAttribute("ZombiesQueueStartsAt") or 0
	local remaining = math.ceil(math.max(0, startAt - workspace:GetServerTimeNow()))
	local countdown = startAt > 0 and string.format("   •   %ds to launch", remaining) or ""
	return string.format("Zombies public   •   %d waiting   •   %s preferred%s", count, map and map.name or "Map", countdown)
end

function SideModes.crossQueueState(player)
	if player:GetAttribute("InMatch") == true or player:GetAttribute("InRange") == true or SideModes.active(player) then
		return nil
	end
	local status = player:GetAttribute("ZombiesCrossQueueStatus")
	if status == "Waiting" or status == "Joining" or status == "Error" then
		return status
	end
	return nil
end

function SideModes.describeCrossQueue(player, catalog)
	local state = SideModes.crossQueueState(player)
	if state == "Waiting" then
		local map = catalog.MapById[player:GetAttribute("ZombiesCrossQueueMap") or ""]
		return "Cross-server Zombies   •   Waiting to match" .. (map and ("   •   " .. map.name .. " preferred") or "")
	elseif state == "Joining" then
		return "Joining a Zombies server…"
	elseif state == "Error" then
		local notice = player:GetAttribute("ZombiesCrossQueueNotice")
		return type(notice) == "string" and notice ~= "" and notice or "Could not join the cross-server queue."
	end
	return nil
end

function SideModes.crossQueueMenu(context)
	local catalog = require(context.shared:WaitForChild("ZombiesCatalog"))
	local status = menuLabel(context.panel, "", 24, 106, 824, 39, 17, Color.Accent, true)
	status.Name = "CrossQueueStatus"
	local queueButtons = {}
	for index, map in ipairs(catalog.Maps) do
		local panel = Presentation.frame(context.panel, "CrossMap" .. index, UDim2.fromOffset(24 + (index - 1) * 280, 155), UDim2.fromOffset(264, 182), Color.Surface)
		Presentation.stroke(panel)
		menuLabel(panel, map.name, 14, 12, 237, 35, 21, Color.Text, true)
		local description = menuLabel(panel, map.objective, 14, 51, 236, 54, 15, Color.Muted)
		description.TextWrapped = true
		description.TextYAlignment = Enum.TextYAlignment.Top
		queueButtons[index] = menuButton(panel, "CrossQueueMap" .. index, "", 14, 113, 236, 48, function()
			local state = SideModes.crossQueueState(context.player)
			local selected = context.player:GetAttribute("ZombiesCrossQueueMap")
			if state == "Waiting" and selected == map.id then
				context.lobby:FireServer("ZombiesCrossCancel")
			elseif state ~= "Joining" and context.state:GetAttribute("ZombiesCrossQueueAvailable") == true
				and (context.player:GetAttribute("QueueMode") or "") == "" then
				context.lobby:FireServer("ZombiesCrossQueue", map.id)
			end
		end)
	end
	local notice = menuLabel(context.panel, "", 24, 354, 824, 47, 15, Color.Muted)
	notice.TextWrapped = true
	return queueButtons[1], function()
		local state = SideModes.crossQueueState(context.player)
		local active = context.state:GetAttribute("ZombiesCrossQueueAvailable") == true
		local selected = context.player:GetAttribute("ZombiesCrossQueueMap")
		local tdm = (context.player:GetAttribute("QueueMode") or "") ~= ""
		status.Text = SideModes.describeCrossQueue(context.player, catalog) or "Choose a map preference to enter the cross-server queue"
		status.TextColor3 = state == "Error" and Color.Warning or Color.Accent
		notice.Text = tdm and "Leave the multiplayer queue before joining."
			or (active and "The queue can move you to another Roblox server when a squad forms." or "Cross-server matchmaking is unavailable.")
		for index, button in ipairs(queueButtons) do
			local current = state == "Waiting" and selected == catalog.Maps[index].id
			local enabled = current or (active and not tdm and state ~= "Joining")
			button.Selectable = enabled
			button.Active = enabled
			button.TextTransparency = enabled and 0 or 0.36
			button.Text = current and "CANCEL QUEUE" or (state == "Waiting" and "PREFER THIS MAP" or "QUEUE CROSS-SERVER")
		end
	end
end

function SideModes.zombiesMenu(context)
	local catalog = require(context.shared:WaitForChild("ZombiesCatalog"))
	local back, detail, placeHeader = modeHeader(context, "ZOMBIES", "Survival")
	local cards = {}
	local function coopStatus()
		local available = context.state:GetAttribute("ZombiesCoopAvailable") == true
		if not available then
			return false, ""
		end
		local size = context.player:GetAttribute("PartySize") or 1
		local leader = context.player:GetAttribute("PartyLeader") or 0
		if size < 2 then
			return false, "Invite friends from the party menu to play co-op."
		elseif size > 4 then
			return false, "A Zombies party can have up to four players."
		elseif leader ~= context.player.UserId then
			return false, "Your party leader chooses the co-op map."
		end
		return true, string.format("Your party of %d will deploy together.", size)
	end
	local archive = modeButton(context.panel, "ZombiesLoreArchive", "LORE ARCHIVE", function()
		context.navigate("ZombiesLoreArchive")
	end)
	local records = modeButton(context.panel, "ZombiesRecordsMenu", "RECORDS", function()
		context.navigate("ZombiesRecords")
	end)
	local party = modeButton(context.panel, "ZombiesParty", "PARTY", function()
		context.navigate("Party")
	end)
	local cross = modeButton(context.panel, "ZombiesCrossQueueMenu", "CROSS-SERVER", function()
		if context.state:GetAttribute("ZombiesCrossQueueAvailable") == true or SideModes.crossQueueState(context.player) == "Waiting" then
			context.navigate("ZombiesCrossQueue")
		end
	end)
	local allTools = { party, cross, records, archive }
	for index, map in ipairs(catalog.Maps) do
		local panel = Presentation.frame(context.panel, map.id, UDim2.fromOffset(0, 0), UDim2.fromOffset(0, 0), Color.Panel)
		Presentation.stroke(panel)
		local title = modeText(panel, "MapName", map.name, 17, Color.Text, true)
		local objective = modeText(panel, "MapObjective", map.objective, 13, Color.Muted)
		objective.TextYAlignment = Enum.TextYAlignment.Top
		local play = modeButton(panel, "Play" .. index, "PLAY SOLO", function()
			context.lobby:FireServer("ZombiesStart", map.id)
		end, true)
		local coop = modeButton(panel, "Coop" .. index, "DEPLOY PARTY", function()
			if coopStatus() then
				context.lobby:FireServer("ZombiesCoopStart", map.id)
			end
		end)
		local public = modeButton(panel, "ZombiesQueue" .. index, "QUEUE PUBLIC", function()
			local queued = SideModes.zombiesQueueMap(context.player)
			if context.state:GetAttribute("ZombiesPublicQueueAvailable") == true then
				if queued == map.id then
					context.lobby:FireServer("ZombiesCancelQueue")
				elseif (context.player:GetAttribute("QueueMode") or "") == "" then
					context.lobby:FireServer("ZombiesQueue", map.id)
				end
			end
		end)
		cards[index] = { panel = panel, title = title, objective = objective, play = play, coop = coop, public = public }
	end
	local status = modeText(context.panel, "ZombiesQueueStatus", "", 14, Color.Muted, true)
	local noticeLabel = modeText(context.panel, "ZombiesMenuNotice", "", 14, Color.Muted)
	local measured = false
	local function layout(width, height)
		if width < 180 then
			return height
		end
		measured = true
		placeHeader(width)
		local density = context.readSettings().uiScale
		local narrowButtonHeight = math.ceil(48 + 80 * math.max(0, density - 1))
		local inColumns = width >= 450
		local gap = 10
		local cardY = 56
		local contentY = cardY
		local cardWidth = if inColumns then math.floor((width - gap * (#cards - 1)) / #cards) else width
		local activeColumns = {}
		for index, card in ipairs(cards) do
			local x = if inColumns then (index - 1) * (cardWidth + gap) else 0
			local y = if inColumns then cardY else contentY
			local inset = 10
			local inside = cardWidth - inset * 2
			local titleHeight = if inColumns then math.ceil(40 * math.max(1, density)) else 26
			local horizontal = not inColumns and cardWidth >= 280
			local primaryWidth = if horizontal then math.clamp(math.floor(inside * 0.33), 96, 148) else inside
			local textWidth = if horizontal then inside - primaryWidth - gap else inside
			local objectiveHeight = math.ceil((if textWidth < 165 then 48 else 38) * math.max(1, density))
			placeModeElement(card.title, inset, 8, textWidth, titleHeight)
			local briefingFirst = y + titleHeight + objectiveHeight + 62 <= height
			local objectiveY = if horizontal or briefingFirst then titleHeight + 8 else titleHeight + 66
			local playX = if horizontal then cardWidth - inset - primaryWidth else inset
			local playY = if horizontal then 12 elseif briefingFirst then objectiveY + objectiveHeight + 4 else titleHeight + 12
			placeModeElement(card.play, playX, playY, primaryWidth, 50)
			placeModeElement(card.objective, inset, objectiveY, textWidth, objectiveHeight)
			local rowY = math.max(objectiveY + objectiveHeight, playY + 50) + 4
			local coOp = card.coop.Visible
			local public = card.public.Visible
			local sameRow = horizontal and coOp and public
			local actionWidth = if sameRow then math.floor((inside - gap) / 2) else inside
			local actionHeight = if actionWidth < 180 then narrowButtonHeight else 48
			if sameRow then
				placeModeElement(card.coop, inset, rowY, actionWidth, actionHeight)
				placeModeElement(card.public, inset + actionWidth + gap, rowY, actionWidth, actionHeight)
				rowY += actionHeight + 6
			else
				for _, option in ipairs({ card.coop, card.public }) do
					if option.Visible then
						placeModeElement(option, inset, rowY, inside, actionHeight)
						rowY += actionHeight + 6
					end
				end
			end
			local cardHeight = rowY + 4
			placeModeElement(card.panel, x, y, cardWidth, cardHeight)
			contentY = math.max(contentY, y + cardHeight + gap)
			local actions = { card.play }
			for _, option in ipairs({ card.play, card.coop, card.public }) do
				option.NextSelectionUp, option.NextSelectionDown = nil, nil
				option.NextSelectionLeft, option.NextSelectionRight = nil, nil
				if option ~= card.play and option.Visible and option.Selectable then
					table.insert(actions, option)
				end
			end
			activeColumns[index] = actions
			if sameRow and card.coop.Selectable and card.public.Selectable then
				card.coop.NextSelectionRight, card.public.NextSelectionLeft = card.public, card.coop
			end
		end
		local tools = {}
		for _, button in ipairs(allTools) do
			if button.Visible then
				table.insert(tools, button)
			end
		end
		local utilityColumns = if inColumns then #tools else 2
		local toolWidth = math.floor((width - gap * (utilityColumns - 1)) / utilityColumns)
		local toolHeight = if toolWidth < 180 then narrowButtonHeight else 48
		local finalActions = {}
		back.NextSelectionDown = cards[1].play
		for column, actions in ipairs(activeColumns) do
			local preceding = activeColumns[column - 1]
			local following = activeColumns[column + 1]
			for row, action in ipairs(actions) do
				if inColumns then
					action.NextSelectionLeft = preceding and preceding[row]
					action.NextSelectionRight = following and following[row]
				end
				action.NextSelectionUp = actions[row - 1] or (not inColumns and preceding and preceding[#preceding]) or back
				action.NextSelectionDown = actions[row + 1]
					or (not inColumns and following and following[1]) or tools[if inColumns then column else 1] or tools[1]
			end
			finalActions[column] = actions[#actions]
		end
		for index, tool in ipairs(tools) do
			local column = (index - 1) % utilityColumns + 1
			local row = math.floor((index - 1) / utilityColumns)
			placeModeElement(tool, (column - 1) * (toolWidth + gap), contentY + row * (toolHeight + 6), toolWidth, toolHeight)
			tool.NextSelectionLeft = if column > 1 then tools[index - 1] else nil
			tool.NextSelectionRight = if column < utilityColumns then tools[index + 1] else nil
			tool.NextSelectionUp = tools[index - utilityColumns] or finalActions[if inColumns then math.min(column, #cards) else #cards]
			tool.NextSelectionDown = tools[index + utilityColumns]
		end
		contentY += math.ceil(#tools / utilityColumns) * (toolHeight + 6)
		local statusHeight = if width < 500 then math.ceil(48 * math.max(1, density)) else 36
		for _, message in ipairs({ status, noticeLabel }) do
			if message.Visible then
				placeModeElement(message, 2, contentY, width - 4, statusHeight)
				contentY += statusHeight + 2
			end
		end
		return contentY + 4
	end

	local function update()
		local available = context.state:GetAttribute("ZombiesCoopAvailable") == true
		local crossState = SideModes.crossQueueState(context.player)
		local showCross = context.state:GetAttribute("ZombiesCrossQueueAvailable") == true or crossState == "Waiting"
		local needsLayout = cross.Visible ~= showCross or party.Visible ~= available
		cross.Visible = showCross
		cross.Text = crossState == "Waiting" and "CROSS-SERVER QUEUED" or "CROSS-SERVER"
		local public = context.state:GetAttribute("ZombiesPublicQueueAvailable") == true
		local queued = SideModes.zombiesQueueMap(context.player)
		local canPublicQueue = (context.player:GetAttribute("QueueMode") or "") == ""
		local canLaunch, summary = coopStatus()
		detail.Text = if queued then "Public queue active" elseif crossState == "Waiting" then "Cross-server queue active"
			elseif public or available then "Solo and co-op survival" else "Solo survival"
		party.Visible = available
		for index, card in ipairs(cards) do
			local isPreference = queued == catalog.Maps[index].id
			needsLayout = needsLayout or card.public.Visible ~= public or card.public.Selectable ~= canPublicQueue or card.coop.Selectable ~= canLaunch
			card.public.Visible = public
			card.public.Selectable = canPublicQueue
			card.public.Active = canPublicQueue
			card.public.TextTransparency = canPublicQueue and 0 or 0.38
			card.public.Text = isPreference and "CANCEL PUBLIC QUEUE" or (queued and "PREFER THIS MAP" or "QUEUE PUBLIC")
			card.coop.Visible = available
			card.coop.Selectable = canLaunch
			card.coop.Active = canLaunch
			card.coop.TextTransparency = canLaunch and 0 or 0.38
		end
		local notice = context.player:GetAttribute("ZombiesQueueNotice")
		if type(notice) ~= "string" or notice == "" then
			notice = context.player:GetAttribute("ZombiesNotice")
		end
		local hasNotice = type(notice) == "string" and notice ~= ""
		if public then
			local queueSummary = SideModes.describeZombiesQueue(context.player, catalog)
			local publicCount = context.state:GetAttribute("ZombiesPublicQueueCount") or 0
			local publicStart = context.state:GetAttribute("ZombiesPublicQueueStartsAt") or 0
			local waiting = publicCount > 0 and string.format("   •   %d waiting", publicCount) or ""
			local countdown = publicStart > 0 and string.format("   •   %ds to launch", math.max(0, math.ceil(publicStart - workspace:GetServerTimeNow()))) or ""
			status.Text = queueSummary or ("Public queue   •   2–4 players in this server" .. waiting .. countdown)
			noticeLabel.Text = hasNotice and notice or (queued and "Starting another mode leaves the public queue." or (summary ~= "" and summary or "Your map choice is a preference."))
			status.TextColor3 = queued and Color.Accent or Color.Muted
			noticeLabel.TextColor3 = hasNotice and Color.Warning or Color.Muted
		else
			status.Text = hasNotice and notice or summary
			status.TextColor3 = hasNotice and Color.Warning or Color.Muted
			noticeLabel.Text = ""
		end
		local showStatus = status.Text ~= ""
		local showNotice = noticeLabel.Text ~= ""
		needsLayout = needsLayout or status.Visible ~= showStatus or noticeLabel.Visible ~= showNotice
		status.Visible = showStatus
		noticeLabel.Visible = showNotice
		if needsLayout and measured and context.reflow then
			context.reflow()
		end
	end
	update()
	return cards[1].play, update, layout
end

function SideModes.campaignPause(panel, player, lobby, onRestart)
	menuLabel(panel, "DIFFICULTY", 374, 126, 474, 27, 17, Color.Text, true)
	local options = {}
	local sentAt, revision
	for index, difficulty in ipairs(difficulties) do
		local x = 374 + ((index - 1) % 2) * 242
		local y = 158 + math.floor((index - 1) / 2) * 54
		options[difficulty] = menuButton(panel, "CampaignDifficulty" .. difficulty, "", x, y, 232, 46, function()
			local checkpoint = player:GetAttribute("CampaignCheckpoint")
			if not sentAt and type(checkpoint) == "string" and checkpoint ~= "" and player:GetAttribute("CampaignDifficulty") ~= difficulty then
				sentAt = workspace:GetServerTimeNow()
				revision = player:GetAttribute("CampaignPauseRevision")
				lobby:FireServer("CampaignDifficulty", difficulty, checkpoint)
			end
		end)
	end
	local notice = menuLabel(panel, "", 374, 267, 474, 43, 15, Color.Muted)
	notice.Name = "CampaignPauseNotice"
	notice.TextWrapped = true
	local restart = menuButton(panel, "CampaignRestart", "RESTART CHECKPOINT", 374, 335, 474, 56, function()
		local checkpoint = player:GetAttribute("CampaignCheckpoint")
		if not sentAt and type(checkpoint) == "string" and checkpoint ~= "" then
			onRestart()
		end
	end)
	return function()
		local active = player:GetAttribute("CampaignDifficulty")
		local checkpoint = player:GetAttribute("CampaignCheckpoint")
		for _, difficulty in ipairs(difficulties) do
			local button = options[difficulty]
			button.Text = string.upper(difficulty) .. (active == difficulty and "   •   ACTIVE" or "")
			button.TextColor3 = if active == difficulty then Color.Accent else Color.Text
		end
		if sentAt then
			if player:GetAttribute("CampaignPauseAction") == "CampaignDifficulty" and player:GetAttribute("CampaignPauseRevision") ~= revision then
				sentAt = nil
				notice.Text = player:GetAttribute("CampaignPauseNotice") or ""
			elseif workspace:GetServerTimeNow() - sentAt >= 5 then
				sentAt = nil
				notice.Text = "No response. Try changing difficulty again."
			else
				notice.Text = "Changing difficulty…"
			end
		end
		restart.Active = not sentAt and type(checkpoint) == "string" and checkpoint ~= ""
		restart.TextTransparency = if restart.Active then 0 else 0.4
	end
end

function SideModes.confirmCampaignRestart(context)
	local player = context.player
	local checkpoint = player:GetAttribute("CampaignCheckpoint")
	local title = player:GetAttribute("CampaignTitle") or "Campaign"
	menuLabel(context.panel, title .. (type(checkpoint) == "string" and "   •   " .. checkpoint or ""),
		24, 121, 824, 35, 22, Color.Text, true)
	local body = menuLabel(context.panel, "You will return to the last saved checkpoint. Actions and evidence collected since that checkpoint will be lost.",
		24, 172, 760, 65, 19, Color.Muted)
	body.TextWrapped = true
	local notice = menuLabel(context.panel, "", 24, 250, 824, 35, 15, Color.Warning)
	notice.Name = "CampaignRestartNotice"
	local sentAt, revision
	local cancel = menuButton(context.panel, "CancelCampaignRestart", "BACK TO PAUSE", 24, 315, 360, 55, function()
		context.navigate("Pause")
	end)
	local confirm = menuButton(context.panel, "ConfirmCampaignRestart", "RESTART CHECKPOINT", 488, 315, 360, 55, function()
		if not sentAt and type(checkpoint) == "string" and checkpoint ~= "" and checkpoint == player:GetAttribute("CampaignCheckpoint") then
			sentAt = workspace:GetServerTimeNow()
			revision = player:GetAttribute("CampaignPauseRevision")
			context.lobby:FireServer("CampaignRestart", checkpoint)
		end
	end)
	return cancel, function()
		local current = type(checkpoint) == "string" and checkpoint ~= "" and checkpoint == player:GetAttribute("CampaignCheckpoint")
		if sentAt then
			if player:GetAttribute("CampaignPauseAction") == "CampaignRestart" and player:GetAttribute("CampaignPauseRevision") ~= revision then
				sentAt = nil
				local response = player:GetAttribute("CampaignPauseNotice") or ""
				if response == "" then
				task.defer(context.navigate, nil)
					return
				end
				notice.Text = response
			elseif workspace:GetServerTimeNow() - sentAt >= 5 then
				sentAt = nil
				notice.Text = "No response. Try restarting the checkpoint again."
			else
				notice.Text = "Restarting checkpoint…"
			end
		elseif not current then
			notice.Text = "The checkpoint changed. Return to Campaign to review it."
		end
		confirm.Active = not sentAt and current
		confirm.TextTransparency = if confirm.Active then 0 else 0.4
	end
end

function SideModes.campaignMenu(context, initialDifficulty)
	local catalog = require(context.shared:WaitForChild("CampaignCatalog"))
	local back, _, placeHeader = modeHeader(context, "CAMPAIGN", string.format("Solo story • %d missions", #catalog.Missions))
	local found = table.find(difficulties, initialDifficulty) or 2
	local selected = nil
	local inspected = nil
	local levelButton
	local function difficultyText()
		return "DIFFICULTY\n" .. difficulties[found]
	end
	levelButton = modeButton(context.panel, "Difficulty", difficultyText(), function()
		found = found % #difficulties + 1
		levelButton.Text = difficultyText()
	end)
	levelButton.TextSize = 14
	local start = modeButton(context.panel, "ContinueCampaign", "", function()
		local choice = selected or (context.player:GetAttribute("CampaignHasCheckpoint") == true and "continue" or 1)
		context.lobby:FireServer("CampaignStart", choice, difficulties[found])
	end, true)
	local status = modeText(context.panel, "CampaignMenuNotice", "", 14, Color.Warning)
	local brief = Presentation.frame(context.panel, "CampaignBriefing", UDim2.fromOffset(0, 0), UDim2.fromOffset(0, 0), Color.Panel)
	Presentation.stroke(brief)
	local briefTitle = modeText(brief, "BriefingTitle", "", 16, Color.Text, true)
	local summary = modeText(brief, "MissionSummary", "", 14, Color.Muted)
	summary.TextYAlignment = Enum.TextYAlignment.Top
	local evidence = modeButton(context.panel, "EvidenceArchive", "EVIDENCE ARCHIVE", function()
		context.navigate("Evidence")
	end)

	local listTitle = modeText(context.panel, "CampaignMissionHeading", "MISSIONS", 16, Color.Text, true)
	local list = Presentation.scroller(context.panel, "CampaignMissions", UDim2.fromOffset(0, 0), UDim2.fromOffset(0, 0))
	local options = {}
	local function showSelection()
		local unlocked = context.player:GetAttribute("CampaignUnlockedThrough") or 1
		local hasCheckpoint = context.player:GetAttribute("CampaignHasCheckpoint") == true
		local mission = catalog.Missions[inspected or 1]
		local selectedMission = selected and catalog.Missions[selected]
		start.Text = if selectedMission then "PLAY " .. string.upper(selectedMission.title)
			elseif hasCheckpoint then "CONTINUE CAMPAIGN" else "PLAY CONTRACT DAY"
		briefTitle.Text = if not inspected and hasCheckpoint then "Saved checkpoint" else mission.title
		summary.Text = if not inspected and hasCheckpoint then "Continue from your last saved checkpoint."
			elseif inspected and inspected > unlocked then "Complete the preceding mission to unlock this mission."
			else mission.briefing
	end
	local missionRow = 52
	for index, mission in ipairs(catalog.Missions) do
		local option = Presentation.listButton(list, "Mission" .. index, mission.title, function()
			inspected = index
			local unlocked = context.player:GetAttribute("CampaignUnlockedThrough") or 1
			if index <= unlocked then
				selected = index
			end
			showSelection()
		end, index)
		option.Size = UDim2.new(1, -10, 0, missionRow)
		option.TextWrapped = true
		option.TextTruncate = Enum.TextTruncate.None
		option:FindFirstChildOfClass("UIPadding").PaddingRight = UDim.new(0, 8)
		options[index] = option
	end
	back.NextSelectionDown = levelButton
	start.NextSelectionUp, start.NextSelectionRight = back, levelButton
	levelButton.NextSelectionUp, levelButton.NextSelectionLeft, levelButton.NextSelectionDown = back, start, evidence
	evidence.NextSelectionUp, evidence.NextSelectionDown = levelButton, options[1]
	local measured = false
	local function layout(width, height)
		if width < 180 then
			return height
		end
		measured = true
		placeHeader(width)
		local gap = 10
		local difficultyWidth = math.clamp(math.floor(width * 0.33), 94, 204)
		placeModeElement(start, 0, 60, width - difficultyWidth - gap, 52)
		placeModeElement(levelButton, width - difficultyWidth, 60, difficultyWidth, 52)
		local contentY = 122
		local density = context.readSettings().uiScale
		if status.Visible then
			local statusHeight = if width < 500 then math.ceil(42 * math.max(1, density)) else 32
			placeModeElement(status, 2, contentY, width - 4, statusHeight)
			contentY += statusHeight + 4
		end
		local inColumns = width >= 420
		local listWidth = if inColumns then math.floor((width - gap) * 0.54) else width
		local briefX = if inColumns then listWidth + gap else 0
		local briefWidth = width - briefX
		local summaryHeight = math.ceil((if briefWidth < 235 then 82 elseif briefWidth < 360 then 58 else 44) * math.max(1, density))
		local briefHeight = 44 + summaryHeight
		placeModeElement(brief, briefX, contentY, briefWidth, briefHeight)
		placeModeElement(briefTitle, 11, 4, briefWidth - 22, 34)
		placeModeElement(summary, 11, 39, briefWidth - 22, summaryHeight)
		local evidenceY = contentY + briefHeight + gap
		placeModeElement(evidence, briefX, evidenceY, briefWidth, 48)
		local listY = if inColumns then contentY else evidenceY + 58
		placeModeElement(listTitle, 0, listY, listWidth, 25)
		local listHeight = if inColumns then math.clamp(height - listY - 31, 164, 350) else #options * (missionRow + 5) - 5
		placeModeElement(list, 0, listY + 29, listWidth, listHeight)
		if not inColumns and list.ScrollingEnabled ~= false then
			list.CanvasPosition = Vector2.zero
		end
		list.ScrollingEnabled = inColumns
		list.ScrollBarThickness = if inColumns then 5 else 0
		start.NextSelectionDown = if inColumns then options[1] else evidence
		evidence.NextSelectionLeft = if inColumns then options[1] else nil
		for index, option in ipairs(options) do
			option.NextSelectionUp = options[index - 1] or (if inColumns then start else evidence)
			option.NextSelectionDown = options[index + 1]
			option.NextSelectionRight = if inColumns then evidence else nil
		end
		return math.max(listY + 29 + listHeight, evidenceY + 48) + 4
	end

	local function update()
		local unlocked = context.player:GetAttribute("CampaignUnlockedThrough") or 1
		showSelection()
		for index, option in ipairs(options) do
			local mission = catalog.Missions[index]
			option.Text = mission.title .. (unlocked >= index and "" or "   •   Locked")
			option.TextColor3 = if inspected == index then Color.Accent elseif unlocked >= index then Color.Text else Color.Muted
		end
		status.Text = context.player:GetAttribute("CampaignNotice") or context.player:GetAttribute("LobbyNotice") or ""
		local showStatus = status.Text ~= ""
		if status.Visible ~= showStatus then
			status.Visible = showStatus
			if measured and context.reflow then
				context.reflow()
			end
		end
	end
	update()
	return start, update, layout
end

function SideModes.evidenceMenu(context)
	local catalog = require(context.shared:WaitForChild("CampaignCatalog"))
	local evidence = {}
	local csv = context.player:GetAttribute("CampaignEvidence") or ""
	for id in string.gmatch(csv, "[^,]+") do
		evidence[id] = true
	end
	local list = Presentation.scroller(context.panel, "EvidenceRecords", UDim2.fromOffset(24, 117), UDim2.fromOffset(824, 284))
	local total = 0
	for _, mission in ipairs(catalog.Missions) do
		for _, record in ipairs(mission.evidence) do
			if evidence[record.id] then
				total += 1
				local row = Presentation.label(list, mission.title .. "  •  " .. record.title, UDim2.fromOffset(0, 0), UDim2.new(1, -12, 0, 42), 17, Color.Text)
				row.LayoutOrder = total
			end
		end
	end
	if total == 0 then
		menuLabel(context.panel, "Collect evidence during missions to add it to the archive.", 24, 135, 821, 43, 17, Color.Muted)
	end
	return context.panel:FindFirstChild("Back")
end

function SideModes.buildCinematic(context, interlude)
	local strip = Presentation.frame(context.panel, "CampaignLowerThird", UDim2.fromOffset(24, 297), UDim2.fromOffset(824, 123), Color.Background, 0.1)
	Presentation.stroke(strip)
	local heading = menuLabel(strip, "", 15, 8, 616, 23, 16, Color.Accent, true)
	heading.Name = "CampaignSceneTitle"
	local subtitles = menuLabel(strip, "", 15, 32, 610, 51, 19, Color.Text, true)
	subtitles.Name = "CampaignSceneSubtitle"
	subtitles.TextWrapped = true
	subtitles.TextYAlignment = Enum.TextYAlignment.Top
	local notice = menuLabel(strip, "", 15, 86, 610, 25, 13, Color.Muted)
	local skip = menuButton(strip, "ActivityPrimary", "SKIP SCENE", 645, 9, 165, 49, function()
		context.lobby:FireServer("CampaignSkip")
	end)
	menuButton(strip, "ActivityLeave", "RETURN TO LOBBY", 645, 66, 165, 43, function()
		context.lobby:FireServer("CampaignLeave")
	end)
	return skip, function()
		local title = context.player:GetAttribute("CampaignTitle") or "Campaign"
		heading.Text = title .. (interlude == "Opening" and "   •   BRIEFING" or "   •   CLOSING SCENE")
		local text = context.player:GetAttribute("CampaignSubtitle")
		local speaker = context.player:GetAttribute("CampaignSpeaker")
		if context.readSettings().subtitles and type(text) == "string" and text ~= "" then
			subtitles.Text = type(speaker) == "string" and speaker ~= "" and (speaker .. "  •  " .. text) or text
		else
			subtitles.Text = ""
		end
		notice.Text = context.player:GetAttribute("CampaignNotice") or ""
	end
end

local function zombiesCountdown(player, attribute, now)
	local deadline = player:GetAttribute(attribute)
	return if type(deadline) == "number" then math.max(0, math.ceil(deadline - now))
		else math.max(0, math.ceil(player:GetAttribute("ZombiesRemaining") or 0))
end

local function reviveProgress(player, now)
	local startedAt = player:GetAttribute("ZombiesReviveStartedAt")
	local endsAt = player:GetAttribute("ZombiesReviveEndsAt")
	if type(startedAt) == "number" and type(endsAt) == "number" and endsAt > now and endsAt > startedAt then
		return math.ceil(endsAt - now), math.clamp((now - startedAt) / (endsAt - startedAt), 0, 1)
	end
	return nil, 0
end

function SideModes.buildInterlude(context, mode, interlude)
	local player = context.player
	local detail = menuLabel(context.panel, "", 24, 111, 816, 184, 22, Color.Text)
	detail.TextWrapped = true
	detail.TextYAlignment = Enum.TextYAlignment.Top
	local extra = menuLabel(context.panel, "", 24, 300, 790, 34, 17, Color.Muted)
	local primary
	local function action(text, callback)
		primary = menuButton(context.panel, "ActivityPrimary", text, 24, 365, 268, 49, callback)
	end
	local leave = mode == "Zombies" and "ZombiesLeave" or "CampaignLeave"
	local secondary = menuButton(context.panel, "ActivityLeave", "BACK TO MENU", 313, 365, 268, 49, function()
		context.lobby:FireServer(leave)
	end)
	if mode == "Zombies" then
		if interlude == "Downed" then
			action("SELF-REVIVE", function()
				context.lobby:FireServer("ZombiesSelfRevive")
			end)
		elseif interlude == "Extraction vote" then
			action("VOTE TO EXTRACT", function()
				context.lobby:FireServer("ZombiesExtraction", true)
			end)
			secondary:Destroy()
			secondary = menuButton(context.panel, "Stay", "KEEP SURVIVING", 313, 365, 268, 49, function()
				context.lobby:FireServer("ZombiesExtraction", false)
			end)
		end
	elseif interlude == "Failed" then
		action("RETRY CHECKPOINT", function()
			context.lobby:FireServer("CampaignRetry")
		end)
	elseif interlude == "Debrief" then
		action("NEXT MISSION", function()
			local nextMission = player:GetAttribute("CampaignNextMission")
			if type(nextMission) == "number" then
				context.lobby:FireServer("CampaignStart", nextMission, player:GetAttribute("CampaignDifficulty") or "Operator")
			end
		end)
	end
	return primary or secondary, function()
		if mode == "Zombies" then
			local now = workspace:GetServerTimeNow()
			local phaseRemaining = zombiesCountdown(player, "ZombiesPhaseEndsAt", now)
			local bleedout = zombiesCountdown(player, "ZombiesBleedoutEndsAt", now)
			if primary and interlude == "Downed" then
				primary.Visible = (player:GetAttribute("ZombiesSelfRevives") or 0) > 0
			end
			if interlude == "Extraction vote" then
				detail.Text = "Vote to attempt extraction or continue to the next wave."
				local choice = player:GetAttribute("ZombiesVoteChoice")
				local extract = player:GetAttribute("ZombiesVotesExtract") or 0
				local stay = player:GetAttribute("ZombiesVotesStay") or 0
				primary.Text = choice == "Extract" and "VOTED TO EXTRACT" or "VOTE TO EXTRACT"
				secondary.Text = choice == "Stay" and "VOTED TO STAY" or "KEEP SURVIVING"
				extra.Text = string.format("Extract %d    •    Stay %d    •    Vote ends in %ds", extract, stay, phaseRemaining)
				if player:GetAttribute("ZombiesState") == "Downed" then
					extra.Text ..= string.format("    •    Bleedout in %ds", bleedout)
				end
			elseif interlude == "Downed" then
				detail.Text = primary.Visible and "Use your self-revive to return to the fight." or "Your self-revive has been used."
				extra.Text = string.format("Bleedout in %ds", bleedout)
				if player:GetAttribute("ZombiesPhase") == "Extraction" then
					extra.Text ..= string.format("    •    Extraction ends in %ds", phaseRemaining)
				end
			else
				local result = player:GetAttribute("ZombiesResult")
				local resultLabels = { Extracted = "Extraction complete", Defeat = "Defeated", Abandoned = "Session ended" }
				detail.Text = (resultLabels[result] or "Session complete") .. "  •  Round " .. (player:GetAttribute("ZombiesRound") or 1)
			end
		else
			if primary and interlude == "Debrief" then
				primary.Visible = type(player:GetAttribute("CampaignNextMission")) == "number"
			end
			local subtitle = player:GetAttribute("CampaignSubtitle")
			local speaker = player:GetAttribute("CampaignSpeaker")
			if (not context.readSettings or context.readSettings().subtitles) and subtitle and subtitle ~= "" then
				detail.Text = (speaker and speaker ~= "" and (speaker .. "\n") or "") .. subtitle
			else
				detail.Text = player:GetAttribute("CampaignObjective") or ""
			end
			local notice = player:GetAttribute("CampaignNotice") or ""
			extra.Text = notice ~= "" and notice or (player:GetAttribute("CampaignObjective") or "")
		end
	end
end

function SideModes.mountHud(parent, player, lobby, screen)
	local notice = Presentation.label(parent, "", UDim2.new(0.5, -254, 0, 62), UDim2.fromOffset(508, 44), 16, Color.Text, true)
	notice.Name = "ActivityNotice"
	notice.TextXAlignment = Enum.TextXAlignment.Center
	notice.TextWrapped = true
	notice.Visible = false
	local updateCampaignGuidance = CampaignGuidance.mount(parent, player)

	local team = Presentation.frame(parent, "SurvivalTeam", UDim2.fromOffset(15, 119), UDim2.fromOffset(183, 117), Color.Background, 0.18)
	Presentation.stroke(team)
	team.Visible = false
	local teamHeading = menuLabel(team, "", 9, 3, 165, 21, 12, Color.Text, true)
	teamHeading.Name = "SurvivalTeamHeading"
	local rows = {}
	for i = 1, 3 do
		local row = Presentation.frame(team, "Survivor" .. i, UDim2.fromOffset(9, 25 + (i - 1) * 19),
			UDim2.new(1, -18, 0, 18), nil, 1)
		local name = menuLabel(row, "", 0, 0, 90, 18, 12, Color.Muted)
		name.Name = "SurvivorName"
		name.Size = UDim2.new(1, -72, 1, 0)
		local condition = menuLabel(row, "", 0, 0, 68, 18, 12, Color.Muted, true)
		condition.Name = "SurvivorCondition"
		condition.Position = UDim2.new(1, -68, 0, 0)
		condition.TextXAlignment = Enum.TextXAlignment.Right
		rows[i] = { frame = row, name = name, condition = condition }
	end
	local teamFooter = menuLabel(team, "", 9, 86, 165, 16, 11, Color.Muted)
	local reviveTrack = Presentation.frame(parent, "ZombiesReviveTrack", UDim2.fromOffset(0, 105),
		UDim2.fromOffset(0, 3), Color.Border)
	local reviveFill = Presentation.frame(reviveTrack, "ZombiesReviveFill", UDim2.fromOffset(0, 0), UDim2.fromScale(0, 1), Color.Accent)
	reviveTrack.Visible = false
	local waiting = false
	local watching = 0

	local function spectate(nextPlayer)
		local available = {}
		for _, member in ipairs(teammates(player)) do
			local character = member.Character
			local humanoid = character and character:FindFirstChildOfClass("Humanoid")
			if member:GetAttribute("ZombiesState") == "Alive" and humanoid and humanoid.Health > 0 then
				table.insert(available, member)
			end
		end
		local current = 0
		for index, member in ipairs(available) do
			if member.UserId == watching then
				current = index
				break
			end
		end
		local target
		if #available > 0 then
			target = available[current > 0 and not nextPlayer and current or current % #available + 1]
		end
		local id = target and target.UserId or 0
		if watching ~= id or screen:GetAttribute("ZombiesSpectateId") ~= id then
			watching = id
			screen:SetAttribute("ZombiesSpectateId", id)
		end
		return target, #available
	end

	local function tryVote(accept)
		if player:GetAttribute("ZombiesCoop") == true and player:GetAttribute("ZombiesPhase") == "ExtractionVote"
			and player:GetAttribute("ZombiesState") ~= "Eliminated" then
			lobby:FireServer("ZombiesExtraction", accept)
			return true
		end
		return false
	end

	local function tryAction()
		if SideModes.active(player) ~= "Zombies" then
			return false
		end
		if tryVote(true) then
			return true
		end
		local healthState = player:GetAttribute("ZombiesState")
		if healthState == "Eliminated" then
			spectate(true)
			return true
		elseif healthState == "Downed" then
			if (player:GetAttribute("ZombiesSelfRevives") or 0) > 0 then
				lobby:FireServer("ZombiesSelfRevive")
				return true
			end
			return false
		elseif player:GetAttribute("ZombiesPhase") == "Preparation" then
			if player:GetAttribute("ZombiesReady") ~= true then
				waiting = true
				lobby:FireServer("ZombiesReady")
			end
			return true
		end
		return false
	end

	local ready = Presentation.button(parent, "WaveReady", "START WAVE", UDim2.new(0.5, -112, 0, 112), UDim2.fromOffset(224, 43), tryAction)
	ready.Selectable = false
	ready.Visible = false
	local stay = Presentation.button(parent, "VoteStay", "KEEP SURVIVING", UDim2.new(0.5, 7, 0, 112), UDim2.fromOffset(168, 43), function()
		tryVote(false)
	end)
	stay.Selectable = false
	stay.Visible = false

	local function updateTeam(phase, roster, members, now)
		local reserves = player:GetAttribute("ZombiesReserves") or 0
		team.Visible = roster > 1 or reserves > 0
		if not team.Visible then
			return
		end
		local alive = player:GetAttribute("ZombiesAlive") or roster
		teamHeading.Text = string.format("TEAM   %d / %d ACTIVE", alive, roster)
		teamFooter.Text = reserves > 0 and string.format("%d reconnecting", reserves) or ""
		local teamSize = math.floor(math.min(183, parent.AbsoluteSize.X * 0.29))
		local touch = UserInputService.PreferredInput == Enum.PreferredInput.Touch
		local leftHanded = touch and screen:GetAttribute("TouchLeftHanded") == true
		local teamY = touch and (parent.AbsoluteSize.Y < 265 and 111 or 124) or 68
		local teamX = leftHanded and parent.AbsoluteSize.X - teamSize - 12 or 12
		team.Size = UDim2.fromOffset(teamSize, reserves > 0 and 106 or 88)
		team.Position = UDim2.fromOffset(teamX, teamY)
		teamHeading.Size = UDim2.new(1, -18, 0, 21)
		teamFooter.Size = UDim2.new(1, -18, 0, 16)
		for index, row in ipairs(rows) do
			local member = members[index]
			row.frame.Visible = member ~= nil
			if member then
				local state = member:GetAttribute("ZombiesState")
				local suffix
				if state == "Downed" then
					local revival = if member:GetAttribute("ZombiesReviveRole") == "Receiving" then reviveProgress(member, now) else nil
					suffix = if revival then string.format("REVIVE %ds", revival)
						else string.format("DOWN %ds", zombiesCountdown(member, "ZombiesBleedoutEndsAt", now))
				elseif state == "Eliminated" then
					suffix = "OUT"
				elseif phase == "Preparation" then
					suffix = member:GetAttribute("ZombiesReady") == true and "READY" or "WAITING"
				else
					suffix = string.format("%d HP", member:GetAttribute("ZombiesHealth") or 0)
				end
				row.name.Text = member.DisplayName
				row.condition.Text = suffix
				row.condition.TextColor3 = state == "Downed" and Color.Warning or Color.Muted
			end
		end
	end

	return function(mode)
		local campaignHint = updateCampaignGuidance(mode == "Campaign")
		notice.Visible = mode ~= nil
		ready.Visible = false
		stay.Visible = false
		team.Visible = false
		reviveTrack.Visible = false
		ready.Position = UDim2.new(0.5, -112, 0, 112)
		ready.Size = UDim2.fromOffset(224, 43)
		if mode ~= "Zombies" or player:GetAttribute("ZombiesState") ~= "Eliminated" then
			if watching ~= 0 then
				watching = 0
				screen:SetAttribute("ZombiesSpectateId", 0)
			end
		end
		if mode == "Zombies" then
			local phase = player:GetAttribute("ZombiesPhase")
			local state = player:GetAttribute("ZombiesState")
			local roster = player:GetAttribute("ZombiesRoster") or 1
			local now = workspace:GetServerTimeNow()
			updateTeam(phase, roster, teammates(player), now)
			local viewport = parent.AbsoluteSize
			local left = team.Visible and team.Position.X.Offset == 12 and 24 + team.Size.X.Offset or 12
			local right = team.Visible and team.Position.X.Offset ~= 12 and viewport.X - team.Size.X.Offset - 24 or viewport.X - 12
			local noticeX, noticeWidth = ResponsiveLayout.centered(viewport.X, 508, left, right)
			notice.Position, notice.Size = UDim2.fromOffset(noticeX, 60), UDim2.fromOffset(noticeWidth, 44)
			local buttonSize = math.min(224, noticeWidth)
			ready.Position, ready.Size = UDim2.fromOffset(noticeX + (noticeWidth - buttonSize) * 0.5, 109), UDim2.fromOffset(buttonSize, 43)
			if phase ~= "Preparation" then
				waiting = false
			end
			local objective = player:GetAttribute("ZombiesObjective")
			local questHint = player:GetAttribute("ZombiesQuestHint")
			local phaseRemaining = zombiesCountdown(player, "ZombiesPhaseEndsAt", now)
			local bleedout = zombiesCountdown(player, "ZombiesBleedoutEndsAt", now)
			local reviveRole = player:GetAttribute("ZombiesReviveRole")
			local reviveSeconds, progress = reviveProgress(player, now)
			local receiving = state == "Downed" and reviveRole == "Receiving" and reviveSeconds
			local giving = state == "Alive" and reviveRole == "Giving" and reviveSeconds
			if giving or receiving then
				reviveTrack.Visible = true
				reviveTrack.Position = UDim2.fromOffset(noticeX, 104)
				reviveTrack.Size = UDim2.fromOffset(noticeWidth, 3)
				reviveFill.Size = UDim2.fromScale(progress, 1)
			end
			local downedStatus = if receiving
				then string.format("REVIVING %ds   •   Bleedout %ds", receiving, bleedout)
				else string.format("DOWNED   •   Bleedout %ds", bleedout)
			local input = UserInputService.PreferredInput
			local suffix = input == Enum.PreferredInput.Gamepad and "  •  D-PAD RIGHT" or (input == Enum.PreferredInput.KeyboardAndMouse and "  •  J" or "")
			local generalNotice = objective == nil or objective == "" or objective == "Standard wave" or objective == "Special wave"
			notice.Text = if generalNotice and type(questHint) == "string" and questHint ~= ""
				then questHint else (objective and objective ~= "" and objective or "Survive the next wave")
			notice.TextColor3 = Color.Text
			if state == "Eliminated" then
				local target, candidateCount = spectate(false)
				local returnRound = player:GetAttribute("ZombiesRespawnRound")
				local reviveText = returnRound and returnRound > 0 and ("Return at round " .. returnRound) or "Waiting to redeploy"
				notice.Text = target and ("Spectating " .. target.DisplayName .. "   •   " .. reviveText) or reviveText
				ready.Visible = candidateCount > 1
				ready.Text = "NEXT TEAMMATE" .. suffix
			elseif phase == "ExtractionVote" and player:GetAttribute("ZombiesCoop") == true then
				local extract = player:GetAttribute("ZombiesVotesExtract") or 0
				local keepGoing = player:GetAttribute("ZombiesVotesStay") or 0
				local choice = player:GetAttribute("ZombiesVoteChoice")
				local leftSuffix = input == Enum.PreferredInput.Gamepad and "  /  ←" or (input == Enum.PreferredInput.KeyboardAndMouse and "  /  K" or "")
				local rightSuffix = input == Enum.PreferredInput.Gamepad and "  /  →" or (input == Enum.PreferredInput.KeyboardAndMouse and "  /  J" or "")
				notice.Text = string.format("Vote ends in %ds   •   %d extract / %d stay", phaseRemaining, extract, keepGoing)
				if state == "Downed" then
					notice.Text ..= "\n" .. downedStatus
					notice.TextColor3 = Color.Warning
				end
				ready.Visible = true
				stay.Visible = true
				local optionWidth = math.min(168, (noticeWidth - 8) * 0.5)
				local choiceX = noticeX + (noticeWidth - 2 * optionWidth - 8) * 0.5
				ready.Position, ready.Size = UDim2.fromOffset(choiceX, 109), UDim2.fromOffset(optionWidth, 43)
				stay.Position, stay.Size = UDim2.fromOffset(choiceX + optionWidth + 8, 109), UDim2.fromOffset(optionWidth, 43)
				ready.Text = (choice == "Extract" and "VOTED TO EXTRACT" or "EXTRACT") .. rightSuffix
				stay.Text = (choice == "Stay" and "VOTED TO STAY" or "KEEP SURVIVING") .. leftSuffix
			elseif state == "Downed" then
				notice.TextColor3 = Color.Warning
				notice.Text = downedStatus
				if phase == "Extraction" then
					notice.Text ..= string.format("\nExtraction ends in %ds", phaseRemaining)
				elseif not receiving and (player:GetAttribute("ZombiesAlive") or 0) > 0 then
					notice.Text ..= "\nTeammates can revive you"
				end
				ready.Visible = (player:GetAttribute("ZombiesSelfRevives") or 0) > 0
				ready.Text = "SELF-REVIVE" .. suffix
			elseif phase == "Preparation" then
				local confirmed = player:GetAttribute("ZombiesReady")
				local playerReady = confirmed == true or (confirmed == nil and waiting)
				local count = player:GetAttribute("ZombiesReadyCount") or (playerReady and 1 or 0)
				local active = player:GetAttribute("ZombiesAlive") or roster
				notice.Text = string.format("Prepare for the next wave   •   %d/%d ready   •   %ds", count, active, phaseRemaining)
				ready.Visible = not playerReady
				ready.Text = (roster > 1 and "READY" or "START WAVE") .. suffix
			elseif phase == "Extraction" then
				notice.Text ..= string.format("   •   %ds", phaseRemaining)
			end
			if giving then
				local progressText = string.format("Reviving teammate   •   %ds", giving)
				if phase == "ExtractionVote" or phase == "Preparation" then
					notice.Text ..= "\n" .. progressText
				elseif phase == "Extraction" then
					notice.Text = string.format("Extraction ends in %ds\n%s", phaseRemaining, progressText)
				else
					notice.Text = progressText
				end
			end
		elseif mode == "Campaign" then
			local x, width = ResponsiveLayout.centered(parent.AbsoluteSize.X, 508, 12, parent.AbsoluteSize.X - 12)
			notice.Position, notice.Size = UDim2.fromOffset(x, 61), UDim2.fromOffset(width, 44)
			notice.TextColor3 = Color.Text
			notice.Text = player:GetAttribute("CampaignObjective") or ""
			if campaignHint then
				notice.Text ..= "\n" .. campaignHint
			end
		end
	end, tryAction, function()
		return SideModes.active(player) == "Zombies" and tryVote(false)
	end
end

return SideModes
