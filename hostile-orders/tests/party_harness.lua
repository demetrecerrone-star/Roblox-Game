-- A runner supplies the unmodified Roblox service source before this file.
local users, delayed = {}, {}
local Players = {
	PlayerAdded = { Connect = function() end },
	GetPlayers = function()
		return users
	end,
	GetPlayerByUserId = function(_, id)
		local player = users[id]
		return if player and player.Parent then player else nil
	end,
}

for id = 1, 7 do
	local fields = {}
	users[id] = {
		Parent = Players,
		UserId = id,
		DisplayName = "Player " .. id,
		SetAttribute = function(_, name, value)
			fields[name] = value
		end,
		GetAttribute = function(_, name)
			return fields[name]
		end,
	}
end

local counter = 0
local http = {
	GenerateGUID = function()
		counter += 1
		return "party-" .. counter
	end,
}

local chunk = assert(loadstring(serviceSource))
setfenv(chunk, setmetatable({
	game = {
		GetService = function(_, name)
			return ({ Players = Players, HttpService = http })[name]
		end,
	},
	task = {
		delay = function(_, callback)
			table.insert(delayed, callback)
		end,
	},
}, { __index = getfenv() }))
local party = chunk()

local leader = users[1]
local invitee = users[2]
assert(leader:GetAttribute("PartySize") == 1)
assert(not party.invite(leader, leader.UserId), "self invitation accepted")
assert(not party.invite(leader, "2"), "malformed invitation accepted")
assert(not party.invite(leader, 99), "invitee outside lobby accepted")
assert(party.invite(leader, invitee.UserId))
assert(invitee:GetAttribute("PartyInviteFrom") == leader.UserId)
assert(invitee:GetAttribute("PartyInviteLabel") == leader.DisplayName)
assert(not party.invite(users[7], invitee.UserId), "pending invitation was overwritten")
assert(party.accept(invitee))
assert(party.getId(leader) == party.getId(invitee) and leader:GetAttribute("PartySize") == 2)
assert(party.isLeader(leader) and not party.isLeader(invitee))
assert(not party.invite(invitee, users[3].UserId), "nonleader invitation accepted")
assert(not party.invite(leader, invitee.UserId), "member received a redundant invitation")

for id = 3, 5 do
	assert(party.invite(leader, id))
	assert(party.accept(users[id]))
end
assert(#party.getMembers(leader) == 5 and leader:GetAttribute("PartySize") == 5)
assert(not party.invite(leader, 6), "sixth member accepted")
local copy = party.getMembers(invitee)
table.clear(copy)
assert(#party.getMembers(invitee) == 5, "caller mutated stored roster")

party.remove(leader)
assert(party.isLeader(invitee) and invitee:GetAttribute("PartyLeader") == invitee.UserId)
assert(#party.getMembers(invitee) == 4 and not party.getId(leader))
assert(party.invite(invitee, 6))
local oldTimer = delayed[#delayed]
assert(party.leave(users[6]))
assert(party.invite(invitee, 6))
oldTimer()
assert(users[6]:GetAttribute("PartyInviteFrom") == invitee.UserId, "old timer cleared a new invitation")
delayed[#delayed]()
assert(not party.accept(users[6]), "expired invitation accepted")
assert(party.invite(invitee, 7))
party.remove(invitee)
assert(users[7]:GetAttribute("PartyInviteFrom") == 0 and not party.accept(users[7]), "leaving leader invitation remained active")
assert(party.isLeader(users[3]))
party.leave(users[3])
party.leave(users[4])
assert(party.getId(users[5]) == nil and users[5]:GetAttribute("PartySize") == 1, "one-person party stayed active")
print("Passed Hostile Orders party lifecycle and security checks")
