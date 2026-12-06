local Players = game:GetService("Players")

local Presentation = require(script.Parent.Presentation)
local Color = Presentation.Color

local PartyPanel = {}

function PartyPanel.open(panel, player, lobby)
	local members = Presentation.label(panel, "", UDim2.fromOffset(24, 115), UDim2.fromOffset(370, 34), 19, Color.Text, true)
	local invitation = Presentation.label(panel, "", UDim2.fromOffset(24, 159), UDim2.fromOffset(370, 31), 15, Color.Accent)
	local status = Presentation.label(panel, "", UDim2.fromOffset(24, 371), UDim2.fromOffset(824, 37), 15, Color.Warning)
	local accept = Presentation.button(panel, "AcceptParty", "ACCEPT INVITE", UDim2.fromOffset(24, 201), UDim2.fromOffset(224, 47), function()
		lobby:FireServer("PartyAccept")
	end)
	local leave = Presentation.button(panel, "LeaveParty", "LEAVE PARTY", UDim2.fromOffset(24, 263), UDim2.fromOffset(224, 47), function()
		lobby:FireServer("PartyLeave")
	end)
	local title = Presentation.label(panel, "INVITE PLAYERS", UDim2.fromOffset(408, 112), UDim2.fromOffset(439, 32), 17, Color.Text, true)
	local invites = Presentation.scroller(panel, "Invitees", UDim2.fromOffset(408, 153), UDim2.fromOffset(440, 204))
	local lastInvitees

	return nil, function()
		local party = player:GetAttribute("PartyId") or ""
		local leaderId = player:GetAttribute("PartyLeader") or 0
		local invited = (player:GetAttribute("PartyInviteFrom") or 0) ~= 0
		local isLeader = leaderId == 0 or leaderId == player.UserId
		local leader = Players:GetPlayerByUserId(leaderId)
		local playerCount = player:GetAttribute("PartySize") or 1
		local queued = (player:GetAttribute("QueueMode") or "") ~= ""
		members.Text = party == "" and "Playing solo" or string.format("Party  •  %d / 5 members", playerCount)
		invitation.Text = invited and ("Invite from " .. (player:GetAttribute("PartyInviteLabel") or "another player"))
			or (leader and leader ~= player and ("Leader  •  " .. leader.DisplayName) or "")
		accept.Visible = not queued and invited and party == ""
		leave.Visible = not queued and party ~= ""
		title.Visible = not queued and isLeader and playerCount < 5
		invites.Visible = title.Visible
		status.Text = queued and "Cancel your multiplayer queue to manage the party." or (player:GetAttribute("PartyNotice") or "")

		local eligible = {}
		local keys = {}
		if invites.Visible then
			for _, other in ipairs(Players:GetPlayers()) do
				if other ~= player and (other:GetAttribute("PartyId") or "") == ""
					and (other:GetAttribute("QueueMode") or "") == "" and not other:GetAttribute("InMatch")
					and not other:GetAttribute("InRange") and not other:GetAttribute("InCampaign")
					and not other:GetAttribute("ZombiesActive") then
					table.insert(eligible, other)
					table.insert(keys, tostring(other.UserId))
				end
			end
		end
		local key = table.concat(keys, ",")
		if key == lastInvitees then
			return
		end
		lastInvitees = key
		Presentation.clear(invites)
		if #eligible == 0 then
			local empty = Presentation.label(invites, "No lobby players available to invite", UDim2.fromOffset(0, 0), UDim2.new(1, -10, 0, 43), 14, Color.Muted)
			empty.LayoutOrder = 1
		end
		for index, other in ipairs(eligible) do
			Presentation.listButton(invites, "Invite" .. other.UserId, other.DisplayName .. "   •   Invite", function()
				lobby:FireServer("PartyInvite", other.UserId)
			end, index)
		end
	end
end

return PartyPanel
