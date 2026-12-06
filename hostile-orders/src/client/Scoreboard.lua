local Presentation = require(script.Parent.Presentation)
local Color = Presentation.Color

local Scoreboard = {}
local pageSize = 5
local columns = {
	{ key = "name", title = "PLAYER", x = 11, width = 159 },
	{ key = "kills", title = "K", x = 176, width = 25 },
	{ key = "deaths", title = "D", x = 206, width = 25 },
	{ key = "assists", title = "A", x = 236, width = 25 },
	{ key = "score", title = "SCORE", x = 266, width = 58 },
	{ key = "status", title = "STATUS", x = 331, width = 62 },
}

local function label(parent, name, text, x, y, width, height, size, color, centered)
	local element = Presentation.label(parent, text, UDim2.fromOffset(x, y), UDim2.fromOffset(width, height), size, color, true)
	element.Name = name
	if centered then
		element.TextXAlignment = Enum.TextXAlignment.Center
	end
	return element
end

local function byScore(a, b)
	if a.score ~= b.score then
		return a.score > b.score
	elseif a.kills ~= b.kills then
		return a.kills > b.kills
	elseif a.deaths ~= b.deaths then
		return a.deaths < b.deaths
	end
	return a.id < b.id
end

local function readRoster(state)
	local entries = { Rookwell = {}, Harrow = {} }
	local roster = state:FindFirstChild("ScoreboardRoster")
	if roster and roster:GetAttribute("MatchId") == state:GetAttribute("MatchId") then
		for _, row in ipairs(roster:GetChildren()) do
			local team = entries[row:GetAttribute("Team")]
			local playerId = row:GetAttribute("UserId")
			if team and type(playerId) == "number" then
				local name = row:GetAttribute("DisplayName") or "Player"
				local kills = row:GetAttribute("Kills") or 0
				local deaths = row:GetAttribute("Deaths") or 0
				local assists = row:GetAttribute("Assists") or 0
				table.insert(team, {
					id = playerId, name = name, kills = kills, deaths = deaths, assists = assists,
					score = kills * 100 + assists * 50,
					status = row:GetAttribute("Connected") and "IN MATCH" or "LEFT",
				})
			end
		end
	end
	return entries
end

function Scoreboard.open(panel, player, state)
	local root = Presentation.frame(panel, "Rows", UDim2.fromOffset(24, 105), UDim2.fromOffset(824, 302), nil, 1)
	local cards = {}
	for index, team in ipairs({ "Rookwell", "Harrow" }) do
		local card = Presentation.frame(root, team, UDim2.fromOffset((index - 1) * 420, 0), UDim2.fromOffset(404, 234), Color.Background, 0.24)
		Presentation.stroke(card)
		Presentation.frame(card, "FactionColor", UDim2.fromOffset(0, 0), UDim2.fromOffset(404, 2), Color[team])
		label(card, "Faction", string.upper(team), 11, 7, 244, 28, 18, Color[team])
		local total = label(card, "TeamScore", "", 326, 7, 67, 28, 20, Color[team], true)
		for _, column in ipairs(columns) do
			label(card, column.key .. "Header", column.title, column.x, 38, column.width, 20, 12, Color.Muted, column.key ~= "name")
		end
		local rows = {}
		for indexOnPage = 1, pageSize do
			local row = Presentation.frame(card, "Row" .. indexOnPage, UDim2.fromOffset(0, 60 + (indexOnPage - 1) * 33),
				UDim2.fromOffset(404, 31), Color.Surface, 0.36)
			row.Visible = false
			local values = {}
			for _, column in ipairs(columns) do
				values[column.key] = label(row, column.key, "", column.x, 0, column.width, 31, 13, Color.Text, column.key ~= "name")
			end
			rows[indexOnPage] = { row = row, values = values }
		end
		cards[team] = { rows = rows, total = total }
	end

	local page, pageCount = 1, 1
	local refresh
	local function changePage(step)
		page = math.clamp(page + step, 1, pageCount)
		refresh()
	end
	local previous = Presentation.button(root, "ScoreboardPrevious", "PREVIOUS", UDim2.fromOffset(0, 251), UDim2.fromOffset(134, 42), function()
		changePage(-1)
	end)
	local nextPage = Presentation.button(root, "ScoreboardNext", "NEXT", UDim2.fromOffset(690, 251), UDim2.fromOffset(134, 42), function()
		changePage(1)
	end)
	local footer = label(root, "ScoreboardFooter", "", 143, 251, 538, 42, 13, Color.Muted, true)
	previous.NextSelectionRight, nextPage.NextSelectionLeft = nextPage, previous
	local back = panel:FindFirstChild("Back")
	if back then
		previous.NextSelectionUp, nextPage.NextSelectionUp = back, back
	end

	refresh = function()
		local entries = readRoster(state)
		pageCount = math.max(1, math.ceil(math.max(#entries.Rookwell, #entries.Harrow) / pageSize))
		page = math.min(page, pageCount)
		previous.Visible, nextPage.Visible = pageCount > 1, pageCount > 1
		previous.TextTransparency = if page == 1 then 0.45 else 0
		nextPage.TextTransparency = if page == pageCount then 0.45 else 0
		if back then
			back.NextSelectionDown = if pageCount > 1 then nextPage else nil
		end
		footer.Text = if #entries.Rookwell + #entries.Harrow == 0 then "Loading match roster…"
			elseif pageCount > 1 then string.format("Page %d of %d   •   100 per elimination   •   50 per assist", page, pageCount)
			else "100 per elimination   •   50 per assist"
		for team, card in pairs(cards) do
			local roster = entries[team]
			table.sort(roster, byScore)
			card.total.Text = tostring(state:GetAttribute(team) or 0)
			for index, widget in ipairs(card.rows) do
				local entry = roster[(page - 1) * pageSize + index]
				widget.row.Visible = entry ~= nil
				if entry then
					local localPlayer = entry.id == player.UserId
					local connected = entry.status == "IN MATCH"
					widget.row.BackgroundColor3 = if localPlayer then Color.Hover else Color.Surface
					for _, column in ipairs(columns) do
						local cell = widget.values[column.key]
						cell.Text = tostring(entry[column.key])
						cell.TextColor3 = if not connected then Color.Muted elseif localPlayer then Color.Accent else Color.Text
					end
				end
			end
		end
	end
	return refresh
end

return Scoreboard
