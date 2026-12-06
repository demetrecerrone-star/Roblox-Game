local fs = require("@lune/fs")
local catalog = require("../../src/shared/ZombiesCatalog")
local Session = require("../../src/shared/ZombiesSession")
local scope = require("../../src/server/ZombiesCrossRules")
local rules = require("../../src/server/ZombiesReconnectRules")
local source = fs.readFile("src/server/ZombiesReconnectService.lua")

local time = 100
local serial = 0
local jobs, memory, transfers = {}, {}, {}

local function clone(value)
	if type(value) ~= "table" then
		return value
	end
	local copy = {}
	for key, child in value do
		copy[key] = clone(child)
	end
	return copy
end

local function guid()
	serial += 1
	return string.format("00000000-0000-4000-8000-%012d", serial)
end

local function spawn(callback)
	table.insert(jobs, { at = time, thread = coroutine.create(callback) })
end

local function advance(seconds)
	local endAt = time + seconds
	local steps = 0
	while true do
		local nextIndex
		for index, job in jobs do
			if job.at <= endAt and (not nextIndex or job.at < jobs[nextIndex].at) then
				nextIndex = index
			end
		end
		if not nextIndex then
			break
		end
		steps += 1
		assert(steps < 10000, "reconnect scheduler did not progress")
		local job = table.remove(jobs, nextIndex)
		time = job.at
		local ok, delay = coroutine.resume(job.thread)
		assert(ok, debug.traceback(job.thread, tostring(delay)))
		if coroutine.status(job.thread) ~= "dead" then
			job.at = time + (delay or 0.01)
			table.insert(jobs, job)
		end
	end
	time = endAt
end

local function server(id, options)
	options = options or {}
	local platform = options.platform or "Default"
	local reservedId = options.reserved or ""
	local gamePlayers, callbacks = {}, {}
	local network = { stopped = false, failWrites = false, failSaves = 0, failTravel = 0, failAttach = 0 }
	local restores = {}
	local match = options.session
	local mapLookups = 0
	local function read(key)
		local item = memory[key]
		return if item and item.expiresAt > time then clone(item.record) else nil
	end
	local hash = {
		GetAsync = function(_, key)
			if network.stopped then error("job network unavailable") end
			return read(key)
		end,
		SetAsync = function(_, key, value, ttl)
			if network.stopped or network.failWrites then error("memory unavailable") end
			memory[key] = { record = clone(value), expiresAt = time + ttl }
			return true
		end,
		UpdateAsync = function(_, key, transform, ttl)
			if network.stopped or network.failWrites then error("memory unavailable") end
			transform(read(key))
			local nextValue = transform(read(key))
			if nextValue == nil then
				return nil
			end
			memory[key] = { record = clone(nextValue), expiresAt = time + ttl }
			return clone(nextValue)
		end,
	}
	local services = {
		HttpService = { GenerateGUID = guid },
		Players = gamePlayers,
		RunService = { IsStudio = function() return options.studio == true end },
		ReplicatedStorage = { WaitForChild = function()
			return { WaitForChild = function(_, module) return module end }
		end },
		MemoryStoreService = { GetHashMap = function(_, name)
			assert(name == "HostileOrdersZombiesReconnect_v1")
			mapLookups += 1
			return hash
		end },
		TeleportService = {
			TeleportInitFailed = { Connect = function(_, callback) table.insert(callbacks, callback) end },
			TeleportAsync = function(_, placeId, players, teleport)
				assert(placeId == scope.PlaceId and #players == 1)
				assert(teleport.ReservedServerId ~= "" and teleport.ReservedServerId ~= teleport.TeleportData.token)
				assert(teleport.TeleportData.protocol == rules.Protocol)
				local fields = 0
				for _ in teleport.TeleportData do fields += 1 end
				assert(fields == 2, "teleport data must only identify the protocol and opaque claim")
				table.insert(transfers, { player = players[1], job = id, options = teleport })
				if network.failTravel > 0 then
					network.failTravel -= 1
					error("transport refused")
				end
			end,
		},
	}
	local dependencies = {
		ZombiesCatalog = catalog, ZombiesReconnectRules = rules, ZombiesCrossRules = scope,
		ProfileService = {
			get = function(player) return if player.unready then nil else {} end,
			save = function(player)
				player.saved += 1
				if network.failSaves > 0 then
					network.failSaves -= 1
					return false
				end
				return not player.unready
			end,
		},
	}
	local impl = assert(loadstring(source))
	setfenv(impl, setmetatable({
		game = {
			GameId = options.universe or scope.UniverseId, PlaceId = options.place or scope.PlaceId, JobId = id,
			PrivateServerId = reservedId, PrivateServerOwnerId = options.vip or 0, MatchmakingType = { Name = platform },
			GetService = function(_, name) return assert(services[name], name) end,
		},
		workspace = { GetServerTimeNow = function() return time end },
		script = { Parent = { WaitForChild = function(_, name) return name end } },
		require = function(name) return assert(dependencies[name], name) end,
		task = { spawn = spawn, wait = function(secs) return coroutine.yield(secs) end },
		Instance = { new = function(class)
			assert(class == "TeleportOptions")
			return {
				SetTeleportData = function(self, data) self.TeleportData = data end,
				GetTeleportData = function(self) return self.TeleportData end,
			}
		end },
	}, { __index = getfenv() }))

	local context = impl().create({ CrossServerZombiesEnabled = not options.disabled }, function(player, requireProfile)
		return player.Parent == gamePlayers and not player.occupied and (not requireProfile or not player.unready)
	end, function(userId)
		if match and Session.hasReconnectSeat(match, userId, time) then
			return { sessionId = match.id, mapId = match.map.id, expiresAt = match.players[userId].reservedUntil }
		end
		return nil
	end, function(player)
		if network.failAttach > 0 then
			network.failAttach -= 1
			return false
		end
		if not match or not Session.join(match, player.UserId, time) then
			return false
		end
		table.insert(restores, { userId = player.UserId, session = match, map = match.map.id, round = match.round })
		return true
	end)
	context.start()
	advance(0)
	local fixture = { context = context, network = network, restores = restores, mapLookups = mapLookups }
	function fixture.join(userId, data, unready)
		local player = { UserId = userId, Parent = gamePlayers, saved = 0, unready = unready, attrs = {} }
		function player:SetAttribute(field, value) player.attrs[field] = value end
		function player:GetJoinData() return data end
		context.arrive(player)
		return player
	end
	function fixture.failure(player, placeId, opts)
		for _, callback in callbacks do callback(player, "Failure", "Synthetic failure", placeId, opts) end
	end
	function fixture.leave(player)
		player.Parent = nil
		context.remove(player)
	end
	return fixture
end

local function session(userId, partnerId)
	local match = assert(Session.new({
		id = guid(), mapId = "dead_freight", playerIds = { userId, partnerId }, now = time - 12,
	}))
	Session.step(match, time)
	assert(match.round == 1 and match.phase == "Wave")
	match.players[userId].credits = 1740
	return match
end

local function joinData(transfer)
	return { SourceGameId = scope.UniverseId, SourcePlaceId = scope.PlaceId, TeleportData = transfer.options.TeleportData }
end

local running = session(41, 42)
local reserved = guid()
local arena = server("original-reserved-job", { reserved = reserved, session = running })
local lobby = server("different-public-job")
assert(Session.disconnect(running, 41, time))
arena.context.advertise(41)
local guest = lobby.join(41)
advance(5)
local offer = guest.attrs.ZombiesReconnectOfferId
assert(type(offer) == "string" and #offer == 36)
assert(guest.attrs.ZombiesReconnectMap == "dead_freight" and guest.attrs.ZombiesReconnectExpiresAt == running.players[41].reservedUntil)
assert(not lobby.context.accept(guest, "forged-offer"))
assert(guest.attrs.ZombiesReconnectOfferId == offer)
guest.unready = true
assert(not lobby.context.accept(guest, offer))
guest.unready = false
local replacementCalled = false
assert(lobby.context.accept(guest, offer, function()
	replacementCalled = true
	guest:SetAttribute("ZombiesCrossQueueStatus", "")
end))
assert(replacementCalled and guest.attrs.ZombiesCrossQueueStatus == "Joining")
assert(not lobby.context.accept(guest, offer), "an accepted offer must not create repeat departures")
lobby.network.failSaves = 1
advance(1)
assert(#transfers == 0, "no departure before profile save")
advance(5)
assert(#transfers == 1 and guest.saved >= 2 and lobby.context.blocksActivity(guest))
local departure = transfers[1]
assert(departure.job == "different-public-job" and departure.options.ReservedServerId == reserved)
lobby.failure(guest, 555, departure.options)
advance(2)
assert(#transfers == 1, "unrelated teleport must not trigger a retry")
lobby.leave(guest)
local returned = arena.join(41, joinData(departure), true)
advance(4)
assert(#arena.restores == 0 and arena.context.blocksActivity(returned), "destination must wait for the profile lease")
arena.network.failAttach = 1
returned.unready = false
advance(5)
assert(#arena.restores == 1 and not arena.context.blocksActivity(returned))
assert(arena.restores[1].session == running and arena.restores[1].round == 1 and running.players[41].credits == 1740)
local replay = arena.join(41, joinData(departure))
advance(3)
assert(not arena.context.blocksActivity(replay) and #arena.restores == 1)

local lostSession = session(51, 52)
local lostReserved = guid()
local lost = server("lost-original-job", { reserved = lostReserved, session = lostSession })
assert(Session.disconnect(lostSession, 51, time))
lost.context.advertise(51)
local deadGuest = lobby.join(51)
advance(5)
local deadOffer = deadGuest.attrs.ZombiesReconnectOfferId
assert(type(deadOffer) == "string" and #deadOffer == 36)
lost.network.stopped = true
advance(rules.HeartbeatSeconds + 1)
assert(lobby.context.accept(deadGuest, deadOffer))
advance(3)
assert(#transfers == 1 and not lobby.context.blocksActivity(deadGuest) and deadGuest.attrs.ZombiesCrossQueueStatus == "Error")
local freshReplacement = server("lost-replacement-job", { reserved = lostReserved })
local misrouted = freshReplacement.join(51, {
	SourceGameId = scope.UniverseId, SourcePlaceId = scope.PlaceId, TeleportData = { protocol = rules.Protocol, token = guid() },
})
advance(3)
assert(not freshReplacement.context.blocksActivity(misrouted) and #freshReplacement.restores == 0)

local conflictSession = session(61, 62)
local conflictReserved = guid()
local conflictArena = server("conflict-arena", { reserved = conflictReserved, session = conflictSession })
assert(Session.disconnect(conflictSession, 61, time))
conflictArena.context.advertise(61)
local lobbyB = server("second-public-job")
local xbox = server("xbox-only-lobby", { platform = "XboxOnly" })
local wrong = server("wrong-place", { place = 223 })
local first, duplicate = lobby.join(61), lobbyB.join(61)
local otherPool, wrongPlace = xbox.join(61), wrong.join(61)
advance(6)
assert(not otherPool.attrs.ZombiesReconnectOfferId and not wrongPlace.attrs.ZombiesReconnectOfferId and wrong.mapLookups == 0)
assert(lobby.context.accept(first, first.attrs.ZombiesReconnectOfferId))
assert(lobbyB.context.accept(duplicate, duplicate.attrs.ZombiesReconnectOfferId))
advance(4)
assert(#transfers == 2 and (not lobby.context.blocksActivity(first) or not lobbyB.context.blocksActivity(duplicate)),
	"only one source job may acquire the available account's reconnect claim")
local winning = transfers[2]
local sourceFixture = if winning.player == first then lobby else lobbyB
sourceFixture.failure(winning.player, scope.PlaceId, winning.options)
advance(4)
assert(#transfers == 3 and transfers[3].options.ReservedServerId == conflictReserved)
sourceFixture.leave(winning.player)
local originalData = joinData(transfers[3])
originalData.SourcePlaceId = 123
local falseSource = conflictArena.join(61, originalData)
assert(not conflictArena.context.blocksActivity(falseSource))
local replacement = server("replacement-conflict-job", { reserved = conflictReserved, session = conflictSession })
local wrongJob = replacement.join(61, joinData(transfers[3]))
advance(4)
assert(not replacement.context.blocksActivity(wrongJob) and #replacement.restores == 0, "replacement job must never reclaim old private-server state")
local correct = conflictArena.join(61, joinData(transfers[3]))
advance(4)
assert(#conflictArena.restores == 1 and not conflictArena.context.blocksActivity(correct))

local expirySession = session(71, 72)
local expiryArena = server("expiry-arena", { reserved = guid(), session = expirySession })
assert(Session.disconnect(expirySession, 71, time))
expiryArena.context.advertise(71)
local expires = lobby.join(71)
advance(5)
local oldOffer = expires.attrs.ZombiesReconnectOfferId
assert(lobby.context.decline(expires, oldOffer) and not lobby.context.accept(expires, oldOffer))
local offerAgain = lobbyB.join(71)
advance(5)
assert(type(offerAgain.attrs.ZombiesReconnectOfferId) == "string", "decline must not consume the real seat")
advance(91)
assert(not lobbyB.context.accept(offerAgain, oldOffer) and offerAgain.attrs.ZombiesReconnectOfferId == "")
assert(#transfers == 3 and #expiryArena.restores == 0)

print("Cross-server reconnect passed two-job recovery with intact session, profile save/lease and retry, dead/replacement jobs, exact platform and scope, offer expiry, and atomic duplicate prevention.")
