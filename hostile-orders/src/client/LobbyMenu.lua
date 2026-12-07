local Presentation = require(script.Parent.Presentation)
local SideModes = require(script.Parent.SideModes)
local ZombiesInvitations = require(script.Parent.ZombiesInvitations)
local ZombiesReconnect = require(script.Parent.ZombiesReconnect)

local LobbyMenu = {}
local Color = Presentation.Color
local rgb = Color3.fromRGB
local composition = {
	Standard = { Background = rgb(37, 53, 48), Highlight = rgb(50, 70, 61), Outline = rgb(108, 128, 99) },
	Hardcore = { Background = rgb(54, 49, 44), Highlight = rgb(73, 60, 49), Outline = rgb(140, 111, 76) },
	Zombies = { Background = rgb(83, 59, 54), Highlight = rgb(105, 73, 63), Outline = rgb(168, 118, 95) },
	Campaign = { Background = rgb(47, 69, 74), Highlight = rgb(57, 85, 91), Outline = rgb(97, 139, 147) },
}

local playlists = {
	{ mode = "Standard", color = Color.Accent, rules = "100 HP • Regeneration • Full HUD" },
	{ mode = "Hardcore", color = Color.Harrow, rules = "30 HP • Friendly fire • Minimal HUD" },
}

local function bounds(item, x, y, width, height)
	item.Position = UDim2.fromOffset(x, y)
	item.Size = UDim2.fromOffset(width, height)
end

local function distribute(items, x, y, width, height, gap)
	local visible = {}
	for _, item in ipairs(items) do
		if item.Visible then
			table.insert(visible, item)
		end
	end
	local count = #visible
	local space = math.max(0, width - gap * (count - 1))
	for index, item in ipairs(visible) do
		local start = math.floor((index - 1) * space / count)
		local finish = math.floor(index * space / count)
		bounds(item, x + start + gap * (index - 1), y, finish - start, height)
	end
end

function LobbyMenu.open(context)
	local player, state, lobby, go = context.player, context.state, context.lobby, context.navigate
	local parent = context.parent
	local empty = UDim2.fromOffset(0, 0)
	local function label(name, text, size, color, bold)
		local element = Presentation.label(parent, text, empty, empty, size, color, bold)
		element.Name = name
		return element
	end
	local function button(name, text, callback, palette)
		local element = Presentation.button(parent, name, text, empty, empty, callback, false, palette)
		element.TextWrapped = true
		element.TextTruncate = Enum.TextTruncate.None
		return element
	end
	local function route(name, text, page)
		return button(name, text, function() go(page or name) end)
	end
	local function queuedMode()
		return player:GetAttribute("QueueMode") or ""
	end
	local function canQueue()
		local leader = player:GetAttribute("PartyLeader") or 0
		return leader == 0 or leader == player.UserId
	end
	local function canBrowse(mode)
		return queuedMode() == "" and state:GetAttribute(mode .. "Available") == true
	end
	local function enabled(item, available)
		item.Selectable = available
		item.Active = available
		item.TextTransparency = if available then 0 else 0.28
	end

	local titleBand = Presentation.frame(parent, "LobbyTitleBand", empty, empty, rgb(32, 49, 51))
	local title = label("LobbyTitle", "HOSTILE ORDERS", 23, Color.Text, true)
	title.Font = Enum.Font.GothamBlack
	local rank = label("LobbyRank", "", 12, Color.Accent, true)
	local class = label("LobbyClass", "", 12, Color.Muted, false)
	rank.TextXAlignment, class.TextXAlignment = Enum.TextXAlignment.Right, Enum.TextXAlignment.Right
	local activeMode = label("LobbyMultiplayer", "MULTIPLAYER", 15, Color.Background, true)
	activeMode.BackgroundColor3 = Color.Accent
	activeMode.BackgroundTransparency = 0
	activeMode.TextXAlignment = Enum.TextXAlignment.Center
	local modeCorner = Instance.new("UICorner")
	modeCorner.CornerRadius = UDim.new(0, 3)
	modeCorner.Parent = activeMode
	local zombiesMode = button("LobbyZombies", "ZOMBIES", function()
		if canBrowse("Zombies") then go("ZombiesMenu") end
	end, composition.Zombies)
	local campaignMode = button("LobbyCampaign", "CAMPAIGN", function()
		if canBrowse("Campaign") then go("CampaignMenu") end
	end, composition.Campaign)
	local status = label("LobbyQueueStatus", "", 13, Color.Text, false)

	local queueButtons, details = {}, {}
	for index, playlist in ipairs(playlists) do
		local mode = playlist.mode
		local card = button("Join" .. mode, "", function()
			if queuedMode() == mode then
				lobby:FireServer("Leave")
			elseif canQueue() then
				lobby:FireServer("Queue", mode)
			end
		end, composition[mode])
		card.TextXAlignment = Enum.TextXAlignment.Left
		card.TextYAlignment = Enum.TextYAlignment.Top
		card.TextColor3 = playlist.color
		local padding = Instance.new("UIPadding")
		padding.PaddingLeft, padding.PaddingRight = UDim.new(0, 9), UDim.new(0, 7)
		padding.PaddingTop = UDim.new(0, 5)
		padding.Parent = card
		local detail = Presentation.label(card, playlist.rules, UDim2.fromOffset(0, 22), UDim2.new(1, 0, 0, 15), 12, Color.Muted)
		detail.Name = mode .. "QueueDetail"
		queueButtons[index], details[index] = card, detail
	end

	local party = route("Party", "PARTY")
	local range = button("FiringRange", "FIRING RANGE", function()
		if queuedMode() == "" then lobby:FireServer("Range") end
	end)
	local utility = { route("Loadouts", "LOADOUTS"), route("Barracks", "BARRACKS"), party, route("Settings", "SETTINGS"), range }
	local cancel = button("CancelZombiesQueue", "CANCEL ZOMBIES QUEUE", function()
		if SideModes.crossQueueState(player) == "Waiting" then
			lobby:FireServer("ZombiesCrossCancel")
		elseif SideModes.zombiesQueueMap(player) then
			lobby:FireServer("ZombiesCancelQueue")
		end
	end)
	local rejoin = button("ZombiesReconnectOffer", "REJOIN ZOMBIES", function()
		if ZombiesReconnect.offer(player) then go("ZombiesReconnect") end
	end)
	local invite = button("ZombiesInbox", "ZOMBIES INVITE", function()
		if ZombiesInvitations.current(player) then go("ZombiesInbox") end
	end)
	local extra = { cancel, rejoin, invite, route("ComingSoon", "MODE DETAILS", "Modes"), route("Credits", "CREDITS") }
	local modes = { activeMode, zombiesMode, campaignMode }
	local lastWidth, lastHeight = 458, 208
	local lastVisibility

	local function layout(width, height)
		lastWidth, lastHeight = math.max(1, width), math.max(1, height)
		local wide = lastWidth >= 740 and lastHeight >= 300
		local tight = lastWidth < 440 or lastHeight < 208
		local inset = if wide then 16 else 6
		local gap = if wide then 9 else 5
		local railWidth = math.floor(lastWidth * 0.26)
		local x = if wide then railWidth + inset * 2 else inset
		local areaWidth = math.max(1, lastWidth - x - inset)
		local roomy = not wide and lastHeight >= 285
		local tapHeight = if wide then 56 elseif roomy then 50 else 44
		local cardHeight = if wide then 68 elseif roomy then 54 elseif tight then 58 else 50
		local headerHeight = if tight then 28 else 34
		local modeY = if wide then inset else inset + headerHeight + 4
		local cardsY = modeY + tapHeight + 4
		local statusY = cardsY + cardHeight + 2
		local primaryY = statusY + 20
		local extrasY = primaryY + tapHeight + 4
		local contentHeight = extrasY + tapHeight + inset

		local inlineRank = not wide and lastWidth >= 395
		local prestige = player:GetAttribute("Prestige") or 0
		local level = player:GetAttribute("Rank") or 1
		rank.Text = if tight and prestige == 0 then "RANK " .. level
			elseif tight then string.format("RANK %d · P%d", level, prestige)
			else string.format("RANK %d  •  PRESTIGE %d", level, prestige)
		class.Visible = wide or lastWidth >= 558
		title.Text = if wide then "HOSTILE\nORDERS" else "HOSTILE ORDERS"
		title.TextSize = if wide then math.floor(railWidth * 0.143) elseif tight then 22 else 24
		rank.TextSize, class.TextSize = if wide then 14 else 12, if wide then 14 else 12
		rank.TextXAlignment = if wide then Enum.TextXAlignment.Left else Enum.TextXAlignment.Right
		class.TextXAlignment = rank.TextXAlignment
		local rankWidth = if tight then 92 else 174
		if wide then
			bounds(titleBand, inset, inset, railWidth, contentHeight - inset * 2)
			bounds(title, inset + 14, inset + 11, railWidth - 28, 120)
			bounds(rank, inset + 14, inset + 140, railWidth - 28, 24)
			bounds(class, inset + 14, inset + 166, railWidth - 28, 24)
		else
			local titleWidth = if inlineRank then math.min(areaWidth - rankWidth - 20, 258) else areaWidth - 16
			bounds(titleBand, inset, inset, areaWidth, headerHeight)
			bounds(title, inset + 8, inset, titleWidth, headerHeight)
			bounds(class, inset + titleWidth + 11, inset, math.max(1, areaWidth - titleWidth - rankWidth - 20), headerHeight)
			if inlineRank then
				bounds(rank, inset + areaWidth - rankWidth - 8, inset, rankWidth, headerHeight)
			else
				bounds(rank, x, contentHeight - inset + 3, areaWidth - 4, 20)
				contentHeight += 23
			end
		end
		titleBand.BackgroundTransparency = if wide then 0.14 else 0
		bounds(status, x + 4, statusY, areaWidth - 8, 18)
		distribute(modes, x, modeY, areaWidth, tapHeight, gap)
		distribute(queueButtons, x, cardsY, areaWidth, cardHeight, gap)
		distribute(utility, x, primaryY, areaWidth, tapHeight, gap)
		distribute(extra, x, extrasY, areaWidth, tapHeight, gap)
		for _, mode in ipairs(modes) do
			mode.TextSize = if wide then 19 elseif tight then 13 else 15
		end
		for index, card in ipairs(queueButtons) do
			card.TextSize = if wide then 18 elseif tight then 14 else 15
			local detail = details[index]
			detail.Position = UDim2.fromOffset(0, if wide then 33 else 20)
			detail.Size = UDim2.new(1, 0, 0, if tight then 32 else 21)
			detail.TextWrapped = tight
			detail.TextSize = if wide then 14 else 12
		end
		for _, row in ipairs({ utility, extra }) do
			for _, item in ipairs(row) do
				item.TextSize = if wide then 15 else 12
			end
		end
		return contentHeight
	end

	local function update()
		local queue = queuedMode()
		local classId = player:GetAttribute("ClassId") or ""
		local preset = context.arsenal.getPreset(classId)
		local custom = string.match(classId, "^class%.custom%.([1-5])$")
		class.Text = "CLASS  " .. (preset and preset.displayName or (custom and "Custom " .. custom or "Assault"))
		party.Text = if (player:GetAttribute("PartyInviteFrom") or 0) ~= 0 then "PARTY INVITE"
			else string.format("PARTY  %d/5", player:GetAttribute("PartySize") or 1)
		enabled(zombiesMode, canBrowse("Zombies"))
		enabled(campaignMode, canBrowse("Campaign"))
		range.Visible = queue == ""

		local crossState = SideModes.crossQueueState(player)
		local localQueue = SideModes.describeZombiesQueue(player, context.zombiesCatalog)
		local zombiesQueue = SideModes.describeCrossQueue(player, context.zombiesCatalog) or localQueue
		if zombiesQueue and lastWidth < 650 and (crossState == "Waiting" or (localQueue and not crossState)) then
			zombiesQueue = zombiesQueue:gsub("   •   ", "  •  "):gsub("Zombies public", "Zombies")
				:gsub("Waiting to match", "Waiting"):gsub(" to launch", "")
		end
		cancel.Visible = crossState == "Waiting" or localQueue ~= nil
		cancel.Text = if crossState == "Waiting" then "CANCEL CROSS-SERVER" else "CANCEL ZOMBIES QUEUE"
		invite.Visible = ZombiesInvitations.current(player) ~= nil
		local inviter = player:GetAttribute("ZombiesInviteName") or ""
		invite.Text = if inviter ~= "" then "ZOMBIES INVITE\n" .. inviter else "ZOMBIES INVITE"
		rejoin.Visible = ZombiesReconnect.offer(player) ~= nil
		local notice = ""
		for _, attribute in ipairs({ "ZombiesReconnectNotice", "QueueNotice", "LobbyNotice", "PartyNotice" }) do
			local value = player:GetAttribute(attribute)
			if type(value) == "string" and value ~= "" then
				notice = value
				break
			end
		end
		status.Text = zombiesQueue or (if notice ~= "" then notice elseif queue ~= "" then queue .. " queue  •  Waiting for 5v5"
			elseif invite.Visible and rejoin.Visible then "Zombies invite and reconnect available below"
			elseif invite.Visible then "Zombies invite available below" elseif rejoin.Visible then "Reconnect to your Zombies squad below"
			else "5v5 TDM  •  First to 50  •  8 minutes")

		local leaderEligible = canQueue()
		for index, playlist in ipairs(playlists) do
			local mode = playlist.mode
			local count = state:GetAttribute("Queue" .. mode) or 0
			local current = queue == mode
			local card = queueButtons[index]
			card.Text = if current and lastWidth < 440 then "CANCEL QUEUE"
				elseif current then "CANCEL " .. string.upper(mode) .. " QUEUE" else string.upper(mode) .. " TDM"
			details[index].Text = if current then count .. " waiting"
				elseif leaderEligible then (if count > 0 then count .. " waiting  •  " else "") .. playlist.rules
				else "Party leader queues"
			enabled(card, current or leaderEligible)
		end
		local visibility = table.concat({ tostring(range.Visible), tostring(cancel.Visible), tostring(rejoin.Visible), tostring(invite.Visible),
			tostring(player:GetAttribute("Rank")), tostring(player:GetAttribute("Prestige")) })
		if visibility ~= lastVisibility then
			lastVisibility = visibility
			layout(lastWidth, lastHeight)
		end
	end

	update()
	return queueButtons[1], update, layout
end

return LobbyMenu
