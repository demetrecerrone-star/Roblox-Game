local Presentation = require(script.Parent.Presentation)
local Color = Presentation.Color
local UserInputService = game:GetService("UserInputService")

local SideModes = {}
local difficulties = { "Recruit", "Operator", "Veteran", "Hardcore" }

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
		if phase == "Ended" then
			return "Survival ended"
		elseif phase == "ExtractionVote" then
			return "Extraction vote"
		elseif player:GetAttribute("ZombiesState") == "Downed" then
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
	return mode == "Zombies" and SideModes.interlude(player, mode) == nil
		or (mode == "Campaign" and player:GetAttribute("CampaignPhase") == "Gameplay")
end

local function menuButton(parent, name, text, x, y, width, height, action)
	return Presentation.button(parent, name, text, UDim2.fromOffset(x, y), UDim2.fromOffset(width, height), action)
end

local function menuLabel(parent, text, x, y, width, height, size, color, bold)
	return Presentation.label(parent, text, UDim2.fromOffset(x, y), UDim2.fromOffset(width, height), size, color, bold)
end

function SideModes.zombiesMenu(context)
	local catalog = require(context.shared:WaitForChild("ZombiesCatalog"))
	local first
	for index, map in ipairs(catalog.Maps) do
		local x = 24 + (index - 1) * 279
		local panel = Presentation.frame(context.panel, map.id, UDim2.fromOffset(x, 124), UDim2.fromOffset(266, 218), Color.Surface)
		Presentation.stroke(panel)
		menuLabel(panel, map.name, 13, 12, 240, 37, 20, Color.Text, true)
		local objective = menuLabel(panel, map.objective, 13, 53, 238, 68, 15, Color.Muted)
		objective.TextWrapped = true
		objective.TextYAlignment = Enum.TextYAlignment.Top
		local play = menuButton(panel, "Play" .. index, "PLAY SOLO", 13, 150, 240, 51, function()
			context.lobby:FireServer("ZombiesStart", map.id)
		end)
		first = first or play
	end
	local status = menuLabel(context.panel, "", 24, 371, 824, 32, 14, Color.Warning)
	return first, function()
		status.Text = context.player:GetAttribute("ZombiesNotice") or context.player:GetAttribute("LobbyNotice") or ""
	end
end

function SideModes.campaignMenu(context, initialDifficulty)
	local catalog = require(context.shared:WaitForChild("CampaignCatalog"))
	local found = table.find(difficulties, initialDifficulty) or 2
	local selected = nil
	local levelButton
	levelButton = menuButton(context.panel, "Difficulty", difficulties[found], 603, 114, 246, 46, function()
		found = found % #difficulties + 1
		levelButton.Text = difficulties[found]
	end)

	local summary = menuLabel(context.panel, "", 604, 166, 244, 106, 15, Color.Muted)
	summary.TextWrapped = true
	summary.TextYAlignment = Enum.TextYAlignment.Top
	local start = menuButton(context.panel, "ContinueCampaign", "", 603, 285, 246, 55, function()
		local choice = selected or (context.player:GetAttribute("CampaignHasCheckpoint") == true and "continue" or 1)
		context.lobby:FireServer("CampaignStart", choice, difficulties[found])
	end)

	local list = Presentation.scroller(context.panel, "CampaignMissions", UDim2.fromOffset(24, 114), UDim2.fromOffset(560, 253))
	local options = {}
	for index, mission in ipairs(catalog.Missions) do
		options[index] = Presentation.listButton(list, "Mission" .. index, mission.title, function()
			local unlocked = context.player:GetAttribute("CampaignUnlockedThrough") or 1
			if index > unlocked then
				summary.Text = "Complete the preceding mission to unlock " .. mission.title .. "."
				return
			end
			selected = index
			summary.Text = mission.briefing
			start.Text = "PLAY " .. string.upper(mission.title)
		end, index)
	end
	local status = menuLabel(context.panel, "", 24, 374, 824, 31, 14, Color.Warning)
	menuButton(context.panel, "EvidenceArchive", "EVIDENCE ARCHIVE", 603, 349, 246, 43, function()
		context.navigate("Evidence")
	end)
	return start, function()
		local unlocked = context.player:GetAttribute("CampaignUnlockedThrough") or 1
		if not selected then
			start.Text = context.player:GetAttribute("CampaignHasCheckpoint") == true and "CONTINUE CAMPAIGN" or "PLAY CONTRACT DAY"
		end
		for index, option in ipairs(options) do
			local mission = catalog.Missions[index]
			option.Text = mission.title .. (unlocked >= index and "" or "   •   Locked")
		end
		status.Text = context.player:GetAttribute("CampaignNotice") or context.player:GetAttribute("LobbyNotice") or ""
	end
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
	elseif interlude == "Opening" or interlude == "Ending" then
		action("SKIP", function()
			context.lobby:FireServer("CampaignSkip")
		end)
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
			local remaining = player:GetAttribute("ZombiesRemaining") or 0
			if primary and interlude == "Downed" then
				primary.Visible = (player:GetAttribute("ZombiesSelfRevives") or 0) > 0
			end
			if interlude == "Extraction vote" then
				detail.Text = "Vote to attempt extraction or continue to the next wave."
				extra.Text = string.format("Time remaining  %ds", math.ceil(math.max(0, remaining)))
			elseif interlude == "Downed" then
				detail.Text = primary.Visible and "Use your self-revive to return to the fight." or "Your self-revive has been used."
				extra.Text = string.format("Bleedout  %ds", math.ceil(math.max(0, remaining)))
			else
				local result = player:GetAttribute("ZombiesResult")
				local resultLabels = { extracted = "Extraction complete", defeated = "Defeated", abandoned = "Session ended" }
				detail.Text = (resultLabels[result] or "Session complete") .. "  •  Round " .. (player:GetAttribute("ZombiesRound") or 1)
			end
		else
			if primary and interlude == "Debrief" then
				primary.Visible = type(player:GetAttribute("CampaignNextMission")) == "number"
			end
			local subtitle = player:GetAttribute("CampaignSubtitle")
			local speaker = player:GetAttribute("CampaignSpeaker")
			if subtitle and subtitle ~= "" then
				detail.Text = (speaker and speaker ~= "" and (speaker .. "\n") or "") .. subtitle
			else
				detail.Text = player:GetAttribute("CampaignObjective") or ""
			end
			local notice = player:GetAttribute("CampaignNotice") or ""
			extra.Text = notice ~= "" and notice or (player:GetAttribute("CampaignObjective") or "")
		end
	end
end

function SideModes.mountHud(parent, player, lobby)
	local notice = Presentation.label(parent, "", UDim2.new(0.5, -254, 0, 62), UDim2.fromOffset(508, 44), 17, Color.Text, true)
	notice.TextXAlignment = Enum.TextXAlignment.Center
	notice.TextWrapped = true
	local waiting = false
	local function readyForWave()
		waiting = true
		lobby:FireServer("ZombiesReady")
	end
	local ready = Presentation.button(parent, "WaveReady", "START WAVE", UDim2.new(0.5, -103, 0, 112), UDim2.fromOffset(206, 43), readyForWave)
	ready.Selectable = false

	return function(mode)
		notice.Visible = mode ~= nil
		ready.Visible = false
		if mode == "Zombies" then
			local phase = player:GetAttribute("ZombiesPhase")
			if phase ~= "Preparation" then
				waiting = false
			end
			local objective = player:GetAttribute("ZombiesObjective")
			notice.Text = objective and objective ~= "" and objective or "Survive the next wave"
			ready.Visible = phase == "Preparation"
			local input = UserInputService.PreferredInput
			local suffix = input == Enum.PreferredInput.Gamepad and "  •  D-PAD RIGHT" or (input == Enum.PreferredInput.KeyboardAndMouse and "  •  J" or "")
			ready.Text = waiting and "READY" or ("START WAVE" .. suffix)
			if phase == "Preparation" or phase == "Extraction" then
				local countdown = player:GetAttribute("ZombiesRemaining") or 0
				notice.Text ..= string.format("   •   %ds", countdown)
			end
		elseif mode == "Campaign" then
			notice.Text = player:GetAttribute("CampaignObjective") or ""
		end
	end, function()
		if SideModes.active(player) == "Zombies" and player:GetAttribute("ZombiesPhase") == "Preparation" then
			readyForWave()
			return true
		end
		return false
	end
end

return SideModes
