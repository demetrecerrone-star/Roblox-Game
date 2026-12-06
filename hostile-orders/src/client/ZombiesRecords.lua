local Presentation = require(script.Parent.Presentation)
local Color = Presentation.Color

local ZombiesRecords = {}
local fields = {
	{ "highestRound", "Highest round" },
	{ "kills", "Eliminations" },
	{ "revives", "Revives" },
	{ "extractions", "Extractions" },
}

local function label(parent, name, text, x, y, width, height, size, color, bold)
	local item = Presentation.label(parent, text, UDim2.fromOffset(x, y), UDim2.fromOffset(width, height), size, color, bold)
	item.Name = name
	return item
end

local function whole(value)
	return if type(value) == "number" and value == value and value >= 0 and value < math.huge then math.floor(value) else 0
end

function ZombiesRecords.open(context)
	local shared = context.shared
	local player = context.player
	local catalog = require(shared:WaitForChild("ZombiesCatalog"))
	local progression = require(shared:WaitForChild("Progression"))
	local root = Presentation.frame(context.panel, "ZombiesLifetimeRecords", UDim2.fromOffset(24, 110),
		UDim2.fromOffset(824, 306), nil, 1)
	local data = Presentation.frame(root, "ZombiesRecordData", UDim2.fromOffset(0, 0), UDim2.fromOffset(824, 306), nil, 1)
	data.Visible = false

	local overview = Presentation.frame(data, "ZombiesRankCard", UDim2.fromOffset(0, 0), UDim2.fromOffset(824, 82), Color.Surface)
	Presentation.stroke(overview)
	local rank = label(overview, "ZombiesRecordRank", "", 14, 9, 324, 33, 23, Color.Text, true)
	local saveStatus = label(overview, "ZombiesRecordSaveStatus", "", 14, 44, 324, 23, 14, Color.Warning)
	local xp = label(overview, "ZombiesRecordXP", "", 358, 11, 451, 26, 15, Color.Accent, true)
	local track = Presentation.frame(overview, "ZombiesRankTrack", UDim2.fromOffset(358, 47),
		UDim2.fromOffset(451, 10), Color.Background)
	local fill = Presentation.frame(track, "ZombiesRankFill", UDim2.fromOffset(0, 0), UDim2.fromScale(0, 1), Color.Accent)

	local cards = {}
	for index, map in ipairs(catalog.Maps) do
		local card = Presentation.frame(data, "ZombiesRecordMap" .. index, UDim2.fromOffset((index - 1) * 279, 96),
			UDim2.fromOffset(266, 210), Color.Surface)
		Presentation.stroke(card)
		label(card, "MapTitle", map.name, 13, 8, 240, 34, 19, Color.Text, true)
		local values = {}
		for row, field in ipairs(fields) do
			local y = 46 + (row - 1) * 30
			label(card, "Metric" .. row, field[2], 13, y, 138, 27, 15, Color.Muted)
			local value = label(card, field[1], "", 152, y, 100, 27, 17, Color.Text, true)
			value.TextXAlignment = Enum.TextXAlignment.Right
			values[field[1]] = value
		end
		Presentation.frame(card, "QuestRule", UDim2.fromOffset(13, 172), UDim2.fromOffset(240, 1), Color.Border)
		cards[index] = { values = values, quest = label(card, "QuestStatus", "", 13, 177, 240, 25, 14, Color.Muted, true) }
	end

	local back = context.panel:FindFirstChild("Back")
	local status = label(root, "ZombiesRecordsStatus", "Loading your Zombies records…", 0, 5, 824, 43, 17, Color.Muted)
	local retry
	local busy = false
	local requestedStatus

	local function setRetry(visible)
		retry.Visible = visible
		retry.Selectable = visible
		retry.Active = visible
		if back then
			back.NextSelectionDown = if visible then retry else nil
		end
	end

	local function showLoading()
		data.Visible = false
		status.Visible = true
		status.Text = "Loading your Zombies records…"
		status.TextColor3 = Color.Muted
		setRetry(false)
	end

	local function showRecords(snapshot)
		local current = math.clamp(whole(snapshot.zombiesRank), 1, progression.MaximumRank)
		local required = progression.rankXPRequired(current)
		local earned = math.min(whole(snapshot.zombiesXP), required)
		rank.Text = string.format("Zombies Rank %d", current)
		xp.Text = if required == 0 then "MAX RANK" else string.format("%d / %d XP to Rank %d", earned, required, current + 1)
		fill.Size = UDim2.fromScale(if required == 0 then 1 else earned / required, 1)
		saveStatus.Text = if snapshot.savePending then "Profile save pending" else ""
		for index, map in ipairs(catalog.Maps) do
			local record = snapshot.zombiesRecords[map.id]
			record = if type(record) == "table" then record else {}
			local card = cards[index]
			for _, field in ipairs(fields) do
				local key = field[1]
				local value = whole(record[key])
				card.values[key].Text = if key == "highestRound" and value == 0 then "—" else tostring(value)
			end
			local complete = record.questComplete == true
			card.quest.Text = if complete then "Story quest complete" else "Story quest incomplete"
			card.quest.TextColor3 = if complete then Color.Accent else Color.Muted
		end
		data.Visible = true
		status.Visible = false
	end

	local function request(profileStatus)
		if busy then
			return
		end
		requestedStatus = profileStatus
		busy = true
		showLoading()
		task.spawn(function()
			local ok, snapshot = pcall(function()
				local remote = shared:FindFirstChild("ProfileRequest") or shared:WaitForChild("ProfileRequest", 5)
				return remote and remote:InvokeServer("get")
			end)
			busy = false
			if not root.Parent then
				return
			end
			if ok and type(snapshot) == "table" and type(snapshot.zombiesRank) == "number"
				and type(snapshot.zombiesRecords) == "table" then
				showRecords(snapshot)
			else
				status.Text = "Could not load your Zombies records. Try again."
				status.TextColor3 = Color.Warning
				setRetry(true)
			end
		end)
	end

	retry = Presentation.button(root, "RetryZombiesRecords", "RETRY", UDim2.fromOffset(0, 58), UDim2.fromOffset(152, 48), function()
		request(player:GetAttribute("ProfileStatus"))
	end)
	retry.NextSelectionUp = back
	setRetry(false)

	local function refresh()
		local profileStatus = player:GetAttribute("ProfileStatus")
		if busy or profileStatus == requestedStatus then
			return
		end
		if not profileStatus or profileStatus == "Loading" then
			requestedStatus = profileStatus
			showLoading()
		else
			request(profileStatus)
		end
	end
	refresh()
	return back, refresh
end

return table.freeze(ZombiesRecords)
