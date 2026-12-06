local Rules = {
	UniverseId = 10777926426,
	PlaceId = 140058432352225,
	Protocol = "hostile-orders-zombies-v1",
	MaximumEntries = 48,
	MaximumMatches = 24,
	FillSeconds = 12,
	WaitingSeconds = 12,
	TicketSeconds = 90,
	AssemblySeconds = 45,
	StoreSeconds = 120,
}

local function copy(stored, now)
	local state = { entries = {}, matches = {} }
	if type(stored) ~= "table" or type(stored.matches) ~= "table" or type(stored.entries) ~= "table" then
		return state
	end
	for id, match in stored.matches do
		if match.deadline > now then
			state.matches[id] = match
		end
	end
	for user, entry in stored.entries do
		if entry.deadline > now and (not entry.match or state.matches[entry.match]) then
			state.entries[user] = entry
		end
	end
	return state
end

local function removeOwnEntries(state, removals, origin)
	for user, nonce in removals do
		local entry = state.entries[user]
		if entry and entry.nonce == nonce and entry.origin == origin then
			state.entries[user] = nil
		end
	end
end

local function queueRequests(state, input)
	local total = 0
	for _ in state.entries do
		total += 1
	end
	for _, request in input.requests do
		local user = request.user
		local previous = state.entries[user]
		local sameRequest = previous and previous.nonce == request.nonce and previous.origin == input.origin
		if (not previous and total < Rules.MaximumEntries) or (sameRequest and not previous.match) then
			total += if previous then 0 else 1
			state.entries[user] = {
				origin = input.origin,
				nonce = request.nonce,
				map = request.map,
				at = if previous then previous.at else input.now,
				deadline = input.now + Rules.WaitingSeconds,
			}
		end
	end
end

local function matchWaiting(state, input)
	local ordered = {}
	for user, entry in state.entries do
		if not entry.match then
			table.insert(ordered, { user = user, at = entry.at, map = entry.map })
		end
	end
	if #ordered < 2 then
		return
	end
	table.sort(ordered, function(a, b)
		if a.at == b.at then
			return a.user < b.user
		end
		return a.at < b.at
	end)
	if #ordered < 4 and input.now < ordered[2].at + Rules.FillSeconds then
		return
	end
	local matchCount = 0
	for _ in state.matches do
		matchCount += 1
	end
	if matchCount >= Rules.MaximumMatches or state.matches[input.matchId] then
		return
	end

	local count = math.min(4, #ordered)
	local votes = {}
	for index = 1, count do
		local map = ordered[index].map
		votes[map] = (votes[map] or 0) + 1
	end
	local map = ordered[1].map
	local users = {}
	local deadline = input.now + Rules.TicketSeconds
	for index = 1, count do
		local choice = ordered[index]
		if votes[choice.map] > votes[map] then
			map = choice.map
		end
		table.insert(users, choice.user)
		local entry = table.clone(state.entries[choice.user])
		entry.match = input.matchId
		entry.deadline = deadline
		state.entries[choice.user] = entry
	end
	state.matches[input.matchId] = { reservedId = input.reservedId, users = users, map = map, deadline = deadline }
end

function Rules.sourceUpdate(stored, input)
	local state = copy(stored, input.now)
	removeOwnEntries(state, input.removals, input.origin)
	queueRequests(state, input)
	matchWaiting(state, input)
	return state
end

local function availableMatch(state, id, destination)
	local match = state.matches[id]
	if match and not match.startToken and match.reservedId == destination.reservedId
		and (not match.destinationJob or match.destinationJob == destination.jobId) then
		return match
	end
	return nil
end

function Rules.prepareDeparture(stored, input)
	local state = copy(stored, input.now)
	local entry = state.entries[input.user]
	local match = state.matches[input.matchId]
	if not entry or entry.origin ~= input.origin or entry.nonce ~= input.nonce or entry.match ~= input.matchId
		or not match or match.startToken or match.reservedId ~= input.reservedId then
		return state
	end
	entry = table.clone(entry)
	entry.transferToken = input.transferToken
	state.entries[input.user] = entry
	return state
end

function Rules.arrive(stored, input)
	local state = copy(stored, input.now)
	local match = availableMatch(state, input.matchId, input)
	local entry = state.entries[input.user]
	if not match or not entry or not entry.transferToken or entry.match ~= input.matchId or not table.find(match.users, input.user) then
		return state
	end
	if not match.destinationJob then
		match = table.clone(match)
		match.destinationJob = input.jobId
		state.matches[input.matchId] = match
	end
	return state
end

function Rules.canStage(state, id, destination, user, now)
	if type(state) ~= "table" or type(state.matches) ~= "table" or type(state.entries) ~= "table" then
		return false
	end
	local match = availableMatch(state, id, destination)
	local entry = state.entries[user]
	return match ~= nil and match.deadline > now and match.destinationJob == destination.jobId
		and entry ~= nil and entry.transferToken ~= nil and entry.deadline > now and entry.match == id
		and table.find(match.users, user) ~= nil
end

function Rules.start(stored, input)
	local state = copy(stored, input.now)
	local match = availableMatch(state, input.matchId, input)
	if not match or match.destinationJob ~= input.jobId or #input.users < 2 or #input.users > 4 then
		return state
	end
	local seen, launchUsers = {}, {}
	for _, user in input.users do
		if not seen[user] and Rules.canStage(state, input.matchId, input, user, input.now) then
			table.insert(launchUsers, user)
			seen[user] = true
		end
	end
	if #launchUsers < 2 then
		return state
	end

	match = table.clone(match)
	match.startToken = input.startToken
	match.launchUsers = launchUsers
	match.deadline = math.min(match.deadline, input.now + 8)
	state.matches[input.matchId] = match
	for _, user in match.users do
		local entry = state.entries[user]
		if entry and entry.match == input.matchId then
			state.entries[user] = nil
		end
	end
	return state
end

return table.freeze(Rules)
