local QueueRules = require("../src/shared/QueueRules")

local function entriesFor(sizes)
	local queue = {}
	for groupId, size in ipairs(sizes) do
		for _ = 1, size do
			local index = #queue + 1
			queue[index] = { player = { group = groupId }, queuedAt = index }
		end
	end
	return queue
end

local function key(player)
	return player.group
end

local function verify(queue, first, second)
	assert(#first == 5 and #second == 5, "teams do not have five members")
	local assignments, seen = {}, {}
	for team, entries in ipairs({ first, second }) do
		local last = 0
		for _, entry in ipairs(entries) do
			assert(entry.queuedAt >= last, "team order changed")
			assert(not seen[entry.player], "duplicate player")
			assert(assignments[entry.player.group] == nil or assignments[entry.player.group] == team, "party was split")
			last = entry.queuedAt
			seen[entry.player] = true
			assignments[entry.player.group] = team
		end
	end
	for _, entry in ipairs(queue) do
		if assignments[entry.player.group] then
			assert(seen[entry.player], "selected party lost a player")
		end
	end
end

local complete = entriesFor({ 3, 2, 4, 1, 5 })
local a, b = QueueRules.select(complete, key)
verify(complete, a, b)
for _, team in ipairs({ a, b }) do
	for _, entry in ipairs(team) do
		assert(entry.queuedAt <= 10, "later group displaced a ready roster")
	end
end
assert(not QueueRules.select(entriesFor({ 4, 4, 2 }), key), "populated queue with no valid split started")
assert(not QueueRules.select(entriesFor({ 6, 4, 5 }), key), "oversized party allowed")
assert(not QueueRules.select({}, key), "an empty queue started")
local interleaved = entriesFor({ 3, 2, 4, 1 })
interleaved[2], interleaved[4] = interleaved[4], interleaved[2]
for index, entry in ipairs(interleaved) do
	entry.queuedAt = index
end
local first, second = QueueRules.select(interleaved, key)
verify(interleaved, first, second)
local duplicates = entriesFor({ 5, 4 })
table.insert(duplicates, duplicates[1])
assert(not QueueRules.select(duplicates, key), "duplicate player counted toward roster")

local function exhaustive(sizes, index, left, right)
	if left == 0 and right == 0 then
		return true
	end
	local size = sizes[index]
	if not size then
		return false
	end
	return exhaustive(sizes, index + 1, left, right)
		or (size <= left and exhaustive(sizes, index + 1, left - size, right))
		or (size <= right and exhaustive(sizes, index + 1, left, right - size))
end

local seed = 824643
for _ = 1, 200 do
	local sizes = {}
	for index = 1, 8 do
		seed = (48271 * seed) % 2147483647
		sizes[index] = seed % 6 + 1
	end
	local queue = entriesFor(sizes)
	local left, right = QueueRules.select(queue, key)
	assert((left ~= nil) == exhaustive(sizes, 1, 5, 5), "bounded packing disagrees with exhaustive search")
	if left then
		verify(queue, left, right)
	end
end

print("Passed 206 Hostile Orders queue packing scenarios")
