local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")

local PartyService = {}
local capacity = 5
local inviteLifetime = 30
local partiesByPlayer = {}
local invites = {}

local function syncParty(player)
	local party = partiesByPlayer[player]
	player:SetAttribute("PartyId", party and party.id or "")
	player:SetAttribute("PartyLeader", party and party.leader.UserId or 0)
	player:SetAttribute("PartySize", party and #party.members or 1)
end

local function setInvite(player, invite)
	invites[player] = invite
	player:SetAttribute("PartyInviteFrom", invite and invite.sender.UserId or 0)
	player:SetAttribute("PartyInviteLabel", invite and invite.sender.DisplayName or "")
end

local function cancelSentInvites(sender)
	for player, invite in pairs(invites) do
		if invite.sender == sender then
			setInvite(player, nil)
		end
	end
end

local function syncMembers(party)
	for _, player in ipairs(party.members) do
		syncParty(player)
	end
end

function PartyService.getId(player)
	local party = partiesByPlayer[player]
	return party and party.id
end

function PartyService.getMembers(player)
	local party = partiesByPlayer[player]
	return if party then table.clone(party.members) else { player }
end

function PartyService.isLeader(player)
	local party = partiesByPlayer[player]
	return party == nil or party.leader == player
end

function PartyService.invite(player, targetUserId)
	if type(targetUserId) ~= "number" or targetUserId % 1 ~= 0 or math.abs(targetUserId) > 9007199254740991 then
		return false, "Choose a player in this lobby."
	end
	local target = Players:GetPlayerByUserId(targetUserId)
	if player.Parent ~= Players or not target or target == player then
		return false, "Choose another player in this lobby."
	end
	if not PartyService.isLeader(player) then
		return false, "The party leader sends invitations."
	end
	local party = partiesByPlayer[player]
	if party and #party.members >= capacity then
		return false, "The party is full."
	end
	if partiesByPlayer[target] then
		return false, "That player already belongs to a party."
	end
	local prior = invites[target]
	if prior and prior.expiresAt > os.clock() then
		return false, "That player already has a pending invitation."
	end

	local invite = { sender = player, expiresAt = os.clock() + inviteLifetime }
	setInvite(target, invite)
	task.delay(inviteLifetime, function()
		if invites[target] == invite then
			setInvite(target, nil)
		end
	end)
	return true
end

function PartyService.accept(player)
	local invite = invites[player]
	if not invite then
		return false, "There is no pending party invitation."
	end
	setInvite(player, nil)
	local sender = invite.sender
	if player.Parent ~= Players or sender.Parent ~= Players or os.clock() >= invite.expiresAt
		or not PartyService.isLeader(sender) then
		return false, "The party invitation has expired."
	end
	if partiesByPlayer[player] then
		return false, "Leave your current party before joining another."
	end

	local party = partiesByPlayer[sender]
	if party and #party.members >= capacity then
		return false, "The party is full."
	end
	if not party then
		party = {
			id = HttpService:GenerateGUID(false),
			leader = sender,
			members = { sender },
		}
		partiesByPlayer[sender] = party
		setInvite(sender, nil)
	end
	partiesByPlayer[player] = party
	cancelSentInvites(player)
	party.members[#party.members + 1] = player
	syncMembers(party)
	return true
end

function PartyService.leave(player)
	setInvite(player, nil)
	cancelSentInvites(player)
	local party = partiesByPlayer[player]
	if not party then
		return true
	end

	local members = party.members
	table.remove(members, table.find(members, player))
	partiesByPlayer[player] = nil
	syncParty(player)
	if #members == 1 then
		local remaining = members[1]
		partiesByPlayer[remaining] = nil
		cancelSentInvites(remaining)
		syncParty(remaining)
	elseif #members > 1 then
		if party.leader == player then
			party.leader = members[1]
		end
		syncMembers(party)
	end
	return true
end

function PartyService.remove(player)
	PartyService.leave(player)
end

local function setupPlayer(player)
	syncParty(player)
	setInvite(player, nil)
end
Players.PlayerAdded:Connect(setupPlayer)
for _, player in ipairs(Players:GetPlayers()) do
	setupPlayer(player)
end

return table.freeze(PartyService)
