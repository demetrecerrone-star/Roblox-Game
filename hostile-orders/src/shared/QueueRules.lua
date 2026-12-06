local QueueRules = {}
local teamSize = 5
local width = teamSize + 1
local complete = teamSize * width + teamSize

local function groupEntries(queue, keyFor)
	local groups, byKey, seen = {}, {}, {}
	for index, entry in ipairs(queue) do
		local player = entry.player
		if player and not seen[player] then
			seen[player] = true
			local key = keyFor(player) or player
			local group = byKey[key]
			if not group then
				group = {}
				groups[#groups + 1] = group
				byKey[key] = group
			end
			group[#group + 1] = { entry = entry, index = index }
		end
	end
	return groups
end

local function push(states, index, state, group, team)
	if states[index] == nil then
		states[index] = { previous = state, group = group, team = team }
	end
end

local function unpackTeams(solution)
	local byTeam = { {}, {} }
	while solution.group do
		local team = byTeam[solution.team]
		for _, item in ipairs(solution.group) do
			team[#team + 1] = item
		end
		solution = solution.previous
	end

	local result = { {}, {} }
	for team, items in ipairs(byTeam) do
		table.sort(items, function(a, b)
			return a.index < b.index
		end)
		for _, item in ipairs(items) do
			result[team][#result[team] + 1] = item.entry
		end
	end
	return result[1], result[2]
end

function QueueRules.select(queue, keyFor)
	-- Each state is occupied slots on the first and second teams. A party
	-- transitions as a unit, and old states allow later groups to fill gaps.
	local states = { [0] = {} }
	for _, group in ipairs(groupEntries(queue, keyFor)) do
		local size = #group
		if size <= teamSize then
			local nextStates = table.clone(states)
			for index = 0, complete do
				local state = states[index]
				if state then
					local first, second = math.floor(index / width), index % width
					if first + size <= teamSize then
						push(nextStates, index + size * width, state, group, 1)
					end
					if second + size <= teamSize then
						push(nextStates, index + size, state, group, 2)
					end
				end
			end
			if nextStates[complete] then
				return unpackTeams(nextStates[complete])
			end
			states = nextStates
		end
	end
	return nil
end

return table.freeze(QueueRules)
