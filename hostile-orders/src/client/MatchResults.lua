local Presentation = require(script.Parent.Presentation)
local Color = Presentation.Color

local MatchResults = {}

local winners = {
	Rookwell = "Rookwell Defense Group wins",
	Harrow = "Harrow Strategic Services wins",
	Draw = "Draw",
	Abandoned = "Match abandoned",
}
local breakdown = {
	{ "eliminationXP", "Eliminations" },
	{ "assistXP", "Assists" },
	{ "completionXP", "Match completion" },
	{ "victoryXP", "Victory bonus" },
	{ "drawXP", "Draw bonus" },
}
local sections = {
	{ id = "weapons", title = "WEAPONS", empty = "No weapon XP earned." },
	{ id = "unlocks", title = "UNLOCKS", empty = "No new unlocks." },
	{ id = "challenges", title = "CHALLENGES", empty = "No challenge progress this match." },
}
local unlockKinds = {
	weapon = "Weapon", perk = "Perk", equipment = "Equipment", feature = "Feature",
	cosmetic = "Cosmetic", camouflage = "Camouflage", attachment = "Attachment",
}
local pageSize = 3

local function number(value)
	if type(value) == "number" and value >= 0 and value < math.huge then
		return math.floor(value)
	end
	return nil
end

local function progression(before, after, prefix)
	if before and after and before ~= after then
		return string.format("%s %d → %d", prefix, before, after)
	elseif after then
		return string.format("%s %d", prefix, after)
	end
	return ""
end

local function gather(receipt, tab)
	local items = {}
	local entries = receipt and receipt[tab]
	if type(entries) ~= "table" then
		return items
	end
	for _, entry in ipairs(entries) do
		if type(entry) ~= "table" or type(entry.name) ~= "string" or entry.name == "" then
			continue
		end
		if tab == "weapons" then
			local xp = number(entry.xp)
			if xp then
				local level = progression(number(entry.levelBefore), number(entry.levelAfter), "Level")
				local currentXP = number(entry.xpAfter)
				if currentXP and level ~= "" and entry.levelAfter < 30 then
					level ..= string.format("   •   %d weapon XP at this level", currentXP)
				end
				local applied = number(entry.appliedXP)
				if applied and applied < xp then
					level ..= string.format("   •   %d XP applied", applied)
				end
				table.insert(items, { name = entry.name, value = string.format("+%d XP", xp), detail = level, xp = xp })
			end
		elseif tab == "unlocks" then
			table.insert(items, { name = entry.name, detail = unlockKinds[entry.kind] or "Unlocked" })
		else
			local before, after, target = number(entry.before), number(entry.after), number(entry.target)
			if before and after and target and after > before then
				local cadence = if entry.cadence == "weekly" then "Weekly challenge" elseif entry.cadence == "daily" then "Daily challenge" else "Challenge progress"
				local progress = string.format("%d → %d / %d", before, after, target)
				local detail = entry.completed == true and "Completed   •   Claim in Barracks" or cadence
				table.insert(items, { name = entry.name, detail = detail, value = progress })
			end
		end
	end
	if tab == "weapons" then
		table.sort(items, function(a, b)
			return a.xp == b.xp and a.name < b.name or a.xp > b.xp
		end)
	end
	return items
end

function MatchResults.observe(lobby)
	local receipts = {}
	local ids = {}
	lobby.OnClientEvent:Connect(function(action, packet)
		if action ~= "MatchReceipt" or type(packet) ~= "table" or type(packet.matchId) ~= "string"
			or packet.matchId == "" or #packet.matchId > 100 then
			return
		end
		local id = packet.matchId
		local previous = receipts[id]
		if previous and (previous.status == "saved" or previous.status == "session") and packet.status == "pending" then
			return
		end
		if not previous then
			table.insert(ids, id)
			if #ids > 3 then
				receipts[table.remove(ids, 1)] = nil
			end
		end
		receipts[id] = packet
	end)
	return function(id)
		return type(id) == "string" and id ~= "" and receipts[id] or nil
	end
end

local function label(parent, name, x, y, width, height, fontSize, color, bold)
	local element = Presentation.label(parent, "", UDim2.fromOffset(x, y), UDim2.fromOffset(width, height), fontSize, color, bold)
	element.Name = name
	return element
end

local function button(parent, name, caption, x, y, width, height, callback)
	return Presentation.button(parent, name, caption, UDim2.fromOffset(x, y), UDim2.fromOffset(width, height), callback)
end

local function right(element)
	element.TextXAlignment = Enum.TextXAlignment.Right
	return element
end

function MatchResults.open(panel, player, state, lobby, receiptFor, onScoreboard)
	local summary = label(panel, "ResultsWinner", 24, 105, 470, 40, 27, Color.Text, true)
	local scores = right(label(panel, "ResultsTeamScore", 503, 108, 345, 35, 17, Color.Accent, true))
	local stats = label(panel, "ResultsPersonalStats", 24, 146, 824, 27, 15, Color.Muted)
	Presentation.frame(panel, "ResultsDivider", UDim2.fromOffset(24, 177), UDim2.fromOffset(824, 1), Color.Border)

	local total = label(panel, "ResultsTotalXP", 24, 187, 377, 30, 23, Color.Accent, true)
	local rank = label(panel, "ResultsRank", 24, 218, 156, 26, 17, Color.Text, true)
	local rankXP = right(label(panel, "ResultsRankXP", 183, 218, 218, 26, 14, Color.Muted))
	local track = Presentation.frame(panel, "ResultsRankTrack", UDim2.fromOffset(24, 245), UDim2.fromOffset(377, 5), Color.Border)
	local fill = Presentation.frame(track, "ResultsRankFill", UDim2.fromOffset(0, 0), UDim2.fromScale(0, 1), Color.Accent)
	local xpRows = {}
	for index, row in ipairs(breakdown) do
		local y = 257 + (index - 1) * 24
		local description = label(panel, "XPLabel" .. row[1], 24, y, 252, 21, 15, Color.Muted)
		local amount = right(label(panel, "XPValue" .. row[1], 281, y, 120, 21, 15, Color.Text, true))
		description.Text = row[2]
		xpRows[index] = { description, amount }
	end

	local displayed
	local items = {}
	local selected = "weapons"
	local page = 1
	local renderSection
	local tabButtons = {}
	for index, section in ipairs(sections) do
		tabButtons[index] = button(panel, "ResultsTab" .. section.id, section.title, 422 + (index - 1) * 144, 187, 138, 42, function()
			selected = section.id
			page = 1
			renderSection()
		end)
		tabButtons[index].TextSize = 13
	end
	local empty = label(panel, "ResultsSectionEmpty", 422, 237, 426, 108, 16, Color.Muted)
	empty.TextWrapped = true
	empty.TextYAlignment = Enum.TextYAlignment.Top
	local itemRows = {}
	for index = 1, pageSize do
		local y = 234 + (index - 1) * 39
		local name = label(panel, "ResultsItemName" .. index, 422, y, 305, 21, 16, Color.Text, true)
		local value = right(label(panel, "ResultsItemValue" .. index, 727, y, 121, 21, 14, Color.Accent, true))
		local detail = label(panel, "ResultsItemDetail" .. index, 422, y + 20, 426, 17, 13, Color.Muted)
		itemRows[index] = { name, value, detail }
	end
	local previous = button(panel, "ResultsPrevious", "‹", 726, 354, 56, 33, function()
		page -= 1
		renderSection()
	end)
	local nextPage = button(panel, "ResultsNext", "›", 792, 354, 56, 33, function()
		page += 1
		renderSection()
	end)
	local pageLabel = label(panel, "ResultsPage", 422, 357, 295, 29, 14, Color.Muted)

	local save = label(panel, "ResultsSaveStatus", 24, 380, 366, 23, 15, Color.Muted)
	local replayNotice = label(panel, "ResultsReplayNotice", 24, 403, 366, 24, 13, Color.Accent)
	local remaining = label(panel, "ResultsCountdown", 396, 396, 86, 26, 13, Color.Muted)
	local returnToLobby = button(panel, "ResultsLobby", "LOBBY", 483, 388, 81, 41, function()
		lobby:FireServer("ResultsLobby", state:GetAttribute("MatchId"))
	end)
	local scoreboard = button(panel, "Scoreboard", "SCOREBOARD", 572, 388, 124, 41, onScoreboard)
	local replay = button(panel, "ResultsReplay", "PLAY AGAIN", 704, 388, 144, 41, function()
		lobby:FireServer("ResultsReplay", state:GetAttribute("MatchId"), player:GetAttribute("ResultsReplay") ~= true)
	end)
	returnToLobby.NextSelectionRight, scoreboard.NextSelectionLeft = scoreboard, returnToLobby

	renderSection = function()
		local collection = items[selected] or {}
		local totalPages = math.max(1, math.ceil(#collection / pageSize))
		page = math.clamp(page, 1, totalPages)
		for index, section in ipairs(sections) do
			local current = section.id == selected
			local buttonInstance = tabButtons[index]
			local count = #(items[section.id] or {})
			buttonInstance.Text = (current and "•  " or "") .. section.title .. (count > 0 and (" " .. count) or "")
			if current then
				if displayed and type(displayed[selected]) == "table" then
					empty.Text = section.empty
				else
					empty.Text = displayed and "Reward details unavailable." or "Waiting for the match receipt…"
				end
			end
		end
		empty.Visible = #collection == 0
		for index, row in ipairs(itemRows) do
			local item = collection[(page - 1) * pageSize + index]
			row[1].Visible, row[2].Visible, row[3].Visible = item ~= nil, item ~= nil, item ~= nil
			if item then
				row[1].Text, row[2].Text, row[3].Text = item.name, item.value or "", item.detail or ""
			end
		end
		previous.Visible = totalPages > 1
		nextPage.Visible = totalPages > 1
		previous.Selectable, previous.Active = page > 1, page > 1
		nextPage.Selectable, nextPage.Active = page < totalPages, page < totalPages
		previous.TextTransparency = previous.Selectable and 0 or 0.4
		nextPage.TextTransparency = nextPage.Selectable and 0 or 0.4
		pageLabel.Text = totalPages > 1 and string.format("Page %d / %d", page, totalPages) or ""
	end

	local function renderPayout(receipt)
		local old = displayed
		displayed = receipt
		items = {}
		for _, section in ipairs(sections) do
			items[section.id] = gather(receipt, section.id)
		end
		if receipt and (not old or old.matchId ~= receipt.matchId) then
			selected = #items.unlocks > 0 and "unlocks" or (#items.weapons > 0 and "weapons" or (#items.challenges > 0 and "challenges" or "weapons"))
			page = 1
		end
		local rankAfter = receipt and type(receipt.rankAfter) == "table" and receipt.rankAfter
		local rankBefore = receipt and type(receipt.rankBefore) == "table" and receipt.rankBefore
		local after = rankAfter and number(rankAfter.rank)
		rank.Text = progression(rankBefore and number(rankBefore.rank), after, "Rank")
		local xpAfter = rankAfter and number(rankAfter.xp)
		local required = rankAfter and number(rankAfter.xpRequired)
		rankXP.Text = ""
		track.Visible = false
		if after == 100 then
			local earned = number(receipt.playerXP)
			local applied = number(receipt.appliedPlayerXP)
			rankXP.Text = earned and applied and applied < earned
				and string.format("Max rank   •   %d XP applied", applied) or "Maximum rank"
		elseif required and required > 0 and xpAfter then
			rankXP.Text = string.format("%d / %d rank XP", xpAfter, required)
			track.Visible = true
			fill.Size = UDim2.fromScale(math.clamp(xpAfter / required, 0, 1), 1)
		end
		for index, item in ipairs(breakdown) do
			local fields = if receipt and type(receipt.breakdown) == "table" then receipt.breakdown else nil
			local xp = fields and number(fields[item[1]])
			local row = xpRows[index]
			row[1].Visible, row[2].Visible = xp ~= nil, xp ~= nil
			row[2].Text = xp and string.format("+%d XP", xp) or ""
		end
		renderSection()
	end

	renderPayout(nil)
	lobby:FireServer("GetMatchReceipt")

	return scoreboard, function()
		local matchId = state:GetAttribute("MatchId")
		local canReplay = (player:GetAttribute("PartySize") or 1) <= 1 or player:GetAttribute("PartyLeader") == player.UserId
		local requested = player:GetAttribute("ResultsReplay") == true
		replay.Visible = canReplay
		replay.Text = if requested then "CANCEL QUEUE" else "PLAY AGAIN"
		scoreboard.NextSelectionRight = if canReplay then replay else nil
		replay.NextSelectionLeft = scoreboard
		local notice = player:GetAttribute("ResultsReplayNotice") or ""
		if notice == "" then
			if requested then
				notice = string.format("Queuing %s TDM after results.", state:GetAttribute("Mode") or "")
			elseif not canReplay then
				notice = "The party leader can queue again."
			end
		end
		replayNotice.Text = notice
		local receipt = receiptFor(matchId)
		if receipt ~= displayed then
			renderPayout(receipt)
		end
		summary.Text = winners[state:GetAttribute("Winner")] or "Match complete"
		scores.Text = string.format("Rookwell  %02d     •     %02d  Harrow", state:GetAttribute("Rookwell") or 0, state:GetAttribute("Harrow") or 0)
		local kills = receipt and number(receipt.kills) or player:GetAttribute("Kills") or 0
		local deaths = receipt and number(receipt.deaths) or player:GetAttribute("Deaths") or 0
		local assists = receipt and number(receipt.assists) or player:GetAttribute("Assists") or 0
		stats.Text = string.format("Eliminations %d     Deaths %d     Assists %d", kills, deaths, assists)
		local xp = receipt and number(receipt.playerXP)
		local status = receipt and receipt.status
		if not receipt then
			local identified = type(matchId) == "string" and matchId ~= ""
			local attributed = identified and player:GetAttribute("LastMatchId") == matchId
			if not identified or attributed then
				local legacy = player:GetAttribute("LastMatchRewardStatus")
				if attributed then
					status = player:GetAttribute("LastMatchSaveStatus")
				end
				if legacy == "Awarded" then
					xp = number(player:GetAttribute("LastMatchXP"))
				elseif legacy == "Unavailable" then
					status = "unavailable"
				end
			end
		end
		total.Text = xp and string.format("+%d MATCH XP", xp) or "MATCH REWARDS"
		if status == "saved" then
			save.Text = "Saved to profile"
		elseif status == "session" then
			save.Text = "Applied for this playtest session"
		elseif status == "pending" then
			save.Text = "Applied   •   Profile save pending"
		elseif status == "unavailable" then
			save.Text = xp and "Profile save unavailable" or "Match rewards unavailable"
		else
			save.Text = "Waiting for the match receipt…"
		end
		if status == "saved" then
			save.TextColor3 = Color.Accent
		elseif status == "unavailable" then
			save.TextColor3 = Color.Warning
		else
			save.TextColor3 = Color.Muted
		end
		local seconds = number(state:GetAttribute("Remaining"))
		remaining.Text = seconds and seconds > 0 and string.format("Lobby in %ds", seconds) or "Returning to lobby"
	end
end

return MatchResults
