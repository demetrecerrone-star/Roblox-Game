local Presentation = require(script.Parent.Presentation)
local Color = Presentation.Color

local ZombiesLore = {}

local function label(parent, name, text, x, y, width, height, size, color, bold)
	local item = Presentation.label(parent, text, UDim2.fromOffset(x, y), UDim2.fromOffset(width, height), size, color, bold)
	item.Name = name
	return item
end

function ZombiesLore.open(context, mode)
	local parent, player = context.panel, context.player
	local field = mode == "field"
	local catalog = require(context.shared:WaitForChild("ZombiesCatalog"))
	local progress = label(parent, "LoreProgress", "", 24, 99, 824, 26, 15, Color.Accent, true)
	local hint = label(parent, "LoreHint", "", 24, 131, 280, 56, 15, Color.Muted)
	hint.TextWrapped = true
	hint.TextTruncate = Enum.TextTruncate.None
	hint.TextYAlignment = Enum.TextYAlignment.Top

	local card = Presentation.frame(parent, "LoreReader", UDim2.fromOffset(324, 134), UDim2.fromOffset(524, 282), Color.Surface)
	Presentation.stroke(card)
	local title = label(card, "LoreTitle", "", 15, 10, 492, 32, 22, Color.Text, true)
	local source = label(card, "LoreSource", "", 15, 45, 492, 26, 14, Color.Accent)
	local scroll = Presentation.scroller(card, "LoreText", UDim2.fromOffset(15, 78), UDim2.fromOffset(495, 191))
	local body = Presentation.label(scroll, "", UDim2.fromOffset(0, 0), UDim2.new(1, -12, 0, 19), 16, Color.Text)
	body.Name = "LoreBody"
	body.TextWrapped = true
	body.TextTruncate = Enum.TextTruncate.None
	body.TextYAlignment = Enum.TextYAlignment.Top
	body.AutomaticSize = Enum.AutomaticSize.Y

	local mapIndex = 1
	local recordId
	local snapshot
	local busy = false
	local failed
	local requestedKey
	local retryAt = 0
	local mapButtons, recordButtons = {}, {}

	local function display()
		local map = snapshot and snapshot.maps[mapIndex]
		if not map then
			title.Text, source.Text, body.Text = "Field intelligence", "", "Select a site or recover records during a Zombies run."
			if failed then
				title.Text = "Records unavailable"
				body.Text = failed
			end
		else
			local selected
			for _, record in map.records do
				if record.id == recordId then
					selected = record
					break
				end
			end
			title.Text = selected and selected.title or map.title
			source.Text = selected and selected.source or ""
			if selected then
				body.Text = selected.body
			elseif not field and not map.unlocked then
				body.Text = "Complete this site's story quest to unlock its records."
			elseif map.summary then
				body.Text = map.summary
			elseif #map.records == 0 then
				body.Text = "Recovered records will appear here for your squad."
			else
				body.Text = "Select a recovered record to read it. The squad can read every record recovered in this run."
			end
		end
		scroll.CanvasPosition = Vector2.zero
		for index, button in mapButtons do
			local known = snapshot and snapshot.maps[index]
			button.Text = catalog.Maps[index].name .. (known and not known.unlocked and "  •  Locked" or "")
		end
		for index, button in recordButtons do
			local record = map and map.records[index]
			button.Visible = record ~= nil
			button.Selectable = record ~= nil
			button.Active = record ~= nil
			button.Text = record and record.title or ""
		end
	end

	local function selectedMap()
		local map = snapshot and snapshot.maps[mapIndex]
		return map and map.mapId
	end

	if not field then
		for index in catalog.Maps do
			mapButtons[index] = Presentation.button(parent, "LoreMap" .. index, "", UDim2.fromOffset(24, 132 + (index - 1) * 45),
				UDim2.fromOffset(280, 39), function()
					mapIndex, recordId = index, nil
					display()
				end)
		end
		hint.Visible = false
	end

	for index = 1, 3 do
		local top = if field then 200 else 276
		recordButtons[index] = Presentation.button(parent, "LoreRecord" .. index, "", UDim2.fromOffset(24, top + (index - 1) * 44),
			UDim2.fromOffset(280, 39), function()
				local map = snapshot and snapshot.maps[mapIndex]
				local record = map and map.records[index]
				if record then
					recordId = record.id
					display()
				end
			end)
	end

	local function refreshKey()
		if not field then
			return "archive:" .. tostring(player:GetAttribute("ProfileStatus"))
		end
		return table.concat({
			player:GetAttribute("ZombiesSessionId") or "",
			player:GetAttribute("ZombiesRecords") or 0,
			player:GetAttribute("ZombiesQuestStage") or "",
		}, ":")
	end

	local function refresh()
		local key = refreshKey()
		if busy or key == requestedKey or os.clock() < retryAt then
			return
		end
		busy = true
		requestedKey = key
		task.spawn(function()
			local ok, result, message = pcall(function()
				local remote = context.shared:FindFirstChild("ProfileRequest") or context.shared:WaitForChild("ProfileRequest", 5)
				if not remote then
					return nil, "Your saved records could not be reached."
				end
				return remote:InvokeServer("getZombiesLore", mode)
			end)
			busy = false
			if not card.Parent then
				return
			end
			if ok and type(result) == "table" and result.mode == mode and type(result.maps) == "table"
				and (not field or result.sessionId == player:GetAttribute("ZombiesSessionId")) then
				local previousMap = selectedMap()
				snapshot = result
				failed = nil
				if previousMap ~= selectedMap() then
					recordId = nil
				end
			else
				failed = if ok and type(message) == "string" then message else "The records did not load. Select Retry to try again."
				retryAt = os.clock() + 0.5
			end
			display()
		end)
	end

	local retry = Presentation.button(card, "RetryLore", "RETRY", UDim2.fromOffset(15, 229), UDim2.fromOffset(100, 34), function()
		requestedKey = nil
		refresh()
	end)
	retry.Visible = false
	retry.Selectable = false
	display()
	refresh()
	return mapButtons[1] or recordButtons[1], function()
		refresh()
		retry.Visible = failed ~= nil and not busy
		retry.Selectable = retry.Visible
		if field then
			progress.Text = "Recover records while your squad investigates the site"
			hint.Text = player:GetAttribute("ZombiesQuestHint") or (snapshot and snapshot.hint) or "Field records are loading"
		else
			local count = 0
			if snapshot then
				for _, map in snapshot.maps do
					count += if map.unlocked then 1 else 0
				end
			end
			progress.Text = if snapshot then string.format("%d/%d sites archived", count, #catalog.Maps) else "Loading your saved archive"
		end
	end
end

return table.freeze(ZombiesLore)
