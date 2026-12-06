local Players = game:GetService("Players")

local Presentation = require(script.Parent.Presentation)
local Color = Presentation.Color

local Invitations = {}

function Invitations.current(player)
	local id = player:GetAttribute("ZombiesInviteId")
	local expiresAt = player:GetAttribute("ZombiesInviteExpiresAt")
	if type(id) == "string" and id ~= "" and type(expiresAt) == "number" and expiresAt > workspace:GetServerTimeNow() then
		return id, expiresAt
	end
	return nil, 0
end

function Invitations.canInvite(player)
	return player:GetAttribute("ZombiesActive") == true and player:GetAttribute("ZombiesState") == "Alive"
		and player:GetAttribute("ZombiesLateJoinOpen") == true and (player:GetAttribute("ZombiesOpenSeats") or 0) > 0
end

local function label(parent, text, x, y, width, height, size, color, bold)
	return Presentation.label(parent, text, UDim2.fromOffset(x, y), UDim2.fromOffset(width, height), size, color, bold)
end

local function action(parent, name, text, x, y, width, callback)
	return Presentation.button(parent, name, text, UDim2.fromOffset(x, y), UDim2.fromOffset(width, 52), callback)
end

local function feedback(player)
	local inviteNotice = player:GetAttribute("ZombiesInviteNotice")
	if type(inviteNotice) == "string" and inviteNotice ~= "" then
		return inviteNotice
	end
	return player:GetAttribute("ZombiesNotice") or ""
end

local function isAvailable(player)
	return player:GetAttribute("ProfileStatus") == "Ready" and (player:GetAttribute("QueueMode") or "") == ""
		and player:GetAttribute("InMatch") ~= true and player:GetAttribute("InRange") ~= true
		and player:GetAttribute("ZombiesActive") ~= true and player:GetAttribute("InCampaign") ~= true
end

function Invitations.inbox(panel, player, lobby, onClose)
	local heading = label(panel, "", 24, 115, 824, 54, 29, Color.Text, true)
	local map = label(panel, "", 24, 178, 824, 36, 20, Color.Accent, true)
	local description = label(panel, "", 24, 226, 824, 33, 16, Color.Muted)
	local response = label(panel, "", 24, 265, 824, 32, 15, Color.Warning)
	local accept = action(panel, "AcceptZombiesInvite", "JOIN SQUAD", 24, 348, 267, function()
		local id = Invitations.current(player)
		if id and isAvailable(player) then
			lobby:FireServer("ZombiesAcceptInvite", id)
		end
	end)
	local decline = action(panel, "DeclineZombiesInvite", "DECLINE", 304, 348, 267, function()
		local id = Invitations.current(player)
		if id then
			lobby:FireServer("ZombiesDeclineInvite", id)
		end
		onClose()
	end)
	local leaveQueue = action(panel, "CancelQueueForInvite", "LEAVE MULTIPLAYER QUEUE", 584, 348, 264, function()
		lobby:FireServer("Leave")
	end)
	return accept, function()
		local id, expiresAt = Invitations.current(player)
		local queued = (player:GetAttribute("QueueMode") or "") ~= ""
		local enabled = id ~= nil and isAvailable(player)
		accept.Selectable = enabled
		accept.Active = enabled
		accept.TextTransparency = enabled and 0 or 0.36
		accept.Visible = id ~= nil
		decline.Visible = id ~= nil
		leaveQueue.Visible = id ~= nil and queued
		if id then
			local inviter = player:GetAttribute("ZombiesInviteName")
			local mapName = player:GetAttribute("ZombiesInviteMap")
			heading.Text = (inviter and inviter ~= "" and inviter or "A player") .. " invited you"
			map.Text = mapName and mapName ~= "" and mapName or "Zombies Co-op"
			local remaining = math.max(0, math.ceil(expiresAt - workspace:GetServerTimeNow()))
			description.Text = queued and "Leave the multiplayer queue to accept." or string.format("Join the active squad   •   %ds remaining", remaining)
		else
			heading.Text = "This invitation has closed"
			map.Text = ""
			description.Text = ""
		end
		response.Text = feedback(player)
	end
end

function Invitations.roster(panel, player, lobby)
	local status = label(panel, "", 24, 116, 824, 35, 17, Color.Accent, true)
	local response = label(panel, "", 24, 381, 824, 35, 15, Color.Muted)
	local list = Presentation.scroller(panel, "ZombiesInviteTargets", UDim2.fromOffset(24, 160), UDim2.fromOffset(824, 207))
	local lastSignature

	return nil, function()
		local open = Invitations.canInvite(player)
		local seats = player:GetAttribute("ZombiesOpenSeats") or 0
		status.Text = open and string.format("%d open %s     •     Join window ends at round 5", seats, seats == 1 and "seat" or "seats")
			or "The squad cannot invite players right now."
		response.Text = feedback(player)
		local eligible, signature = {}, {}
		if open then
			for _, target in ipairs(Players:GetPlayers()) do
				if target ~= player and isAvailable(target) then
					table.insert(eligible, target)
					table.insert(signature, tostring(target.UserId))
				end
			end
		end
		local key = tostring(open) .. "/" .. table.concat(signature, ",")
		if key == lastSignature then
			return
		end
		lastSignature = key
		Presentation.clear(list)
		if #eligible == 0 and open then
			label(list, "No available players in this server's lobby.", 0, 0, 800, 42, 15, Color.Muted)
		end
		for index, target in ipairs(eligible) do
			Presentation.listButton(list, "InviteZombies" .. target.UserId, target.DisplayName .. "   •   Invite to squad", function()
				if Invitations.canInvite(player) and isAvailable(target) then
					lobby:FireServer("ZombiesInvite", target.UserId)
				end
			end, index)
		end
	end
end

return Invitations
