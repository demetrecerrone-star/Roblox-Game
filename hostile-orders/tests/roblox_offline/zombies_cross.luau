local fs = require("@lune/fs")
local rules = require("../../src/server/ZombiesCrossRules")
local catalog = require("../../src/shared/ZombiesCatalog")
local source = fs.readFile("src/server/ZombiesCrossService.lua")

local time = 100
local tasks = {}
local serial = 0
local updates = {}
local partitions = {}
local transfers = {}

local function schedule(at, thread, args)
	table.insert(tasks, { at = at, thread = thread, args = args })
end

local function spawn(callback, ...)
	schedule(time, coroutine.create(callback), table.pack(...))
end

local function advance(seconds)
	local deadline = time + seconds
	local count = 0
	while true do
		local nextIndex
		for index, item in tasks do
			if item.at <= deadline and (not nextIndex or item.at < tasks[nextIndex].at) then
				nextIndex = index
			end
		end
		if not nextIndex then
			break
		end
		count += 1
		assert(count < 20000, "cross-server fixture did not advance")
		local item = table.remove(tasks, nextIndex)
		time = item.at
		local ok, wait = coroutine.resume(item.thread, table.unpack(item.args, 1, item.args.n))
		assert(ok, debug.traceback(item.thread, tostring(wait)))
		if coroutine.status(item.thread) ~= "dead" then
			schedule(time + (wait or 0.001), item.thread, table.pack())
		end
	end
	time = deadline
end

local function copy(value)
	if type(value) ~= "table" then
		return value
	end
	local result = {}
	for key, field in value do
		result[key] = copy(field)
	end
	return result
end

local function server(name, spec)
	spec = spec or {}
	local localPlayers = {}
	local ticketRequests = 0
	local modes = {}
	local squads = {}
	local callbacks = {}
	local network = { failUpdates = false, failTeleports = 0, failSaves = 0 }
	local matchType = spec.platform or "Default"
	local memory = {
		GetHashMap = function(_, storeName)
			assert(storeName == "HostileOrdersZombiesCross_v1")
			ticketRequests += 1
			return {
				UpdateAsync = function(_, key, transform, expiration)
					assert(key == matchType and expiration == rules.StoreSeconds)
					if network.failUpdates then
						error("memory unavailable")
					end
					updates[#updates + 1] = { server = name, partition = key }
					transform(copy(partitions[key]))
					partitions[key] = copy(transform(copy(partitions[key])))
					return copy(partitions[key])
				end,
			}
		end,
	}
	local teleport = {
		TeleportInitFailed = { Connect = function(_, handler) table.insert(callbacks, handler) end },
		TeleportAsync = function(_, place, party, options)
			assert(place == rules.PlaceId and #party == 1)
			assert(type(options.ReservedServerId) == "string" and #options.ReservedServerId == 36)
			assert(options.TeleportData.match ~= options.ReservedServerId)
			local keys = 0
			for _ in options.TeleportData do
				keys += 1
			end
			assert(keys == 2 and options.ReservedServerAccessCode == nil)
			table.insert(transfers, { player = party[1], id = options.ReservedServerId, source = name, data = options.TeleportData, options = options })
			if network.failTeleports > 0 then
				network.failTeleports -= 1
				error("transport unavailable")
			end
		end,
	}
	local services = {
		HttpService = { GenerateGUID = function()
			serial += 1
			return string.format("00000000-0000-4000-8000-%012d", serial)
		end },
		Players = localPlayers,
		MemoryStoreService = memory,
		RunService = { IsStudio = function() return spec.studio == true end },
		TeleportService = teleport,
		ReplicatedStorage = { WaitForChild = function()
			return { WaitForChild = function(_, module) return module end }
		end },
	}
	local dependencies = {
		ZombiesCrossRules = rules,
		ZombiesCatalog = catalog,
		ProfileService = {
			save = function(player)
				player.saves += 1
				if network.failSaves > 0 then
					network.failSaves -= 1
					return false
				end
				return not player.unready
			end,
			get = function(player) return if player.unready then nil else {} end,
		},
	}
	local chunk = assert(loadstring(source))
	setfenv(chunk, setmetatable({
		game = {
			PlaceId = spec.place or rules.PlaceId, GameId = spec.universe or rules.UniverseId, JobId = name,
			PrivateServerId = spec.reserved or "", PrivateServerOwnerId = spec.owner or 0,
			MatchmakingType = { Name = matchType },
			GetService = function(_, service) return assert(services[service], service) end,
		},
		script = { Parent = { WaitForChild = function(_, module) return module end } },
		workspace = { GetServerTimeNow = function() return time end },
		require = function(module) return assert(dependencies[module], module) end,
		task = { spawn = spawn, wait = function(seconds) return coroutine.yield(seconds) end },
		Instance = { new = function(class)
			assert(class == "TeleportOptions")
			return { SetTeleportData = function(options, data) options.TeleportData = data end }
		end },
	}, { __index = getfenv() }))

	local context = chunk().create({ CrossServerZombiesEnabled = spec.disabled ~= true }, function(player)
		return player.Parent == localPlayers and not player.unready and not modes[player]
	end, function(roster, map)
		for _, player in roster do
			assert(player.Parent == localPlayers and not player.unready and not modes[player])
			modes[player] = "Zombies"
		end
		table.insert(squads, { roster = roster, map = map })
		return true
	end)
	context.start()
	advance(0)
	local fixture = { context = context, localPlayers = localPlayers, network = network, squads = squads, ticketRequests = ticketRequests }
	function fixture.player(id, joinData, unready)
		local player = { Parent = localPlayers, UserId = id, attributes = {}, saves = 0, unready = unready }
		function player:SetAttribute(field, value)
			player.attributes[field] = value
		end
		function player:GetJoinData()
			return joinData
		end
		context.arrive(player)
		return player
	end
	function fixture.teleportFailure(player, place, options)
		for _, callback in callbacks do
			callback(player, "Failure", "Synthetic failure", place, options)
		end
	end
	return fixture
end

local blocked = {
	server("studio", { studio = true }),
	server("unrelated-universe", { universe = 1299 }),
	server("unrelated-place", { place = 2599 }),
	server("vip", { owner = 3, reserved = "regular-vip" }),
	server("disabled", { disabled = true }),
}
for _, mock in blocked do
	assert(not mock.context.Available and mock.ticketRequests == 0)
	assert(not mock.context.enqueue(mock.player(80), "dead_freight"))
end

local originA, originB = server("origin-a"), server("origin-b")
local xboxA = server("xbox-a", { platform = "XboxOnly" })
local p1, p2, x1 = originA.player(1), originB.player(2), xboxA.player(3)
assert(originA.context.Available and xboxA.context.Available)
assert(not originA.context.enqueue(p1, "forged-map"))
assert(originA.context.enqueue(p1, "dead_freight") and xboxA.context.enqueue(x1, "silent_ridge"))
advance(14)
assert(#transfers == 0, "Default and Xbox-only must not form a match")
assert(originB.context.enqueue(p2, "quarantine_zero"))
originA.network.failSaves = 1
advance(11)
assert(#transfers == 0)
advance(7)
assert(#transfers == 2 and p1.saves >= 2 and p2.saves == 1)
local a, b
for _, transfer in transfers do
	if transfer.player == p1 then a = transfer else b = transfer end
end
assert(a.id == b.id and a.data.match == b.data.match)
assert(originA.context.blocksActivity(p1) and originB.context.blocksActivity(p2))
assert(not originA.context.enqueue(p1, "silent_ridge"))
originA.context.cancel(p1)
assert(originA.context.blocksActivity(p1), "already-dispatched transfer cannot become an activity race")
local function relocate(origin, player)
	player.Parent = nil
	origin.context.remove(player)
end
relocate(originA, p1)
relocate(originB, p2)

local arrivalHub = server("target", { reserved = a.id })
assert(not arrivalHub.context.Available and arrivalHub.ticketRequests == 1)
local function joinData(data)
	return { TeleportData = data, SourceGameId = rules.UniverseId, SourcePlaceId = rules.PlaceId }
end
local forged = arrivalHub.player(998, joinData(a.data))
local otherSource = arrivalHub.player(1, { TeleportData = a.data, SourceGameId = 88, SourcePlaceId = rules.PlaceId })
assert(not arrivalHub.context.blocksActivity(otherSource))
local incomingA = arrivalHub.player(1, joinData(a.data))
local incomingB = arrivalHub.player(2, joinData(b.data), true)
local incorrectReserved = server("wrong-target", { reserved = b.data.match })
local routedWrong = incorrectReserved.player(2, joinData(b.data))
advance(3)
assert(not arrivalHub.context.blocksActivity(forged) and forged.attributes.ZombiesCrossQueueStatus == "Error")
assert(not incorrectReserved.context.blocksActivity(routedWrong))
assert(arrivalHub.context.blocksActivity(incomingA) and arrivalHub.context.blocksActivity(incomingB) and #arrivalHub.squads == 0)
local conflicting = server("duplicate-job", { reserved = a.id })
local contested = conflicting.player(2, joinData(b.data))
advance(3)
assert(not conflicting.context.blocksActivity(contested) and #conflicting.squads == 0)
incomingB.unready = false
advance(3)
assert(#arrivalHub.squads == 1 and #arrivalHub.squads[1].roster == 2 and arrivalHub.squads[1].map == "dead_freight")
assert(not arrivalHub.context.blocksActivity(incomingA) and not arrivalHub.context.blocksActivity(incomingB))
local copied = arrivalHub.player(1, joinData(a.data))
assert(not arrivalHub.context.blocksActivity(copied) and #arrivalHub.squads == 1)
xboxA.context.cancel(x1)
advance(3)

local recoveryA, recoveryB = server("recover-a"), server("recover-b")
local r1, r2 = recoveryA.player(11), recoveryB.player(12)
assert(recoveryA.context.enqueue(r1, "quarantine_zero"))
assert(recoveryB.context.enqueue(r2, "quarantine_zero"))
recoveryA.network.failTeleports = 1
recoveryB.network.failTeleports = 3
local prev = #transfers
advance(22)
assert(#transfers == prev + 5)
local byPlayer = {}
for index = prev + 1, #transfers do
	local attempt = transfers[index]
	local previous = byPlayer[attempt.player]
	assert(not previous or previous == attempt.id)
	byPlayer[attempt.player] = attempt.id
end
assert(r2.attributes.ZombiesCrossQueueStatus == "Error" and not recoveryB.context.blocksActivity(r2))
assert(recoveryA.context.blocksActivity(r1))
relocate(recoveryA, r1)
local partialTransfer
for index = prev + 1, #transfers do
	if transfers[index].player == r1 then
		partialTransfer = transfers[index]
	end
end
local incomplete = server("partial", { reserved = partialTransfer.id })
local soloArrival = incomplete.player(11, joinData(partialTransfer.data))
advance(49)
assert(#incomplete.squads == 0 and soloArrival.attributes.ZombiesCrossQueueStatus == "Error")
assert(not incomplete.context.blocksActivity(soloArrival))

local unavailable = server("memory-unavailable")
local stopped = unavailable.player(21)
unavailable.network.failUpdates = true
assert(unavailable.context.enqueue(stopped, "silent_ridge"))
advance(3)
assert(stopped.attributes.ZombiesCrossQueueStatus == "Waiting")
unavailable.context.cancel(stopped)
assert(stopped.attributes.ZombiesCrossQueueStatus == "")
unavailable.network.failUpdates = false
advance(3)
assert(not partitions.Default.entries["21"])

assert(#updates > 0)
print("Cross-server Zombies passed exact game and platform scoping, atomic two-job claims, profile handoff, admission, replay, retry, and fallback.")
