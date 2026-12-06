local HttpService = game:GetService("HttpService")
local MemoryStoreService = game:GetService("MemoryStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TeleportService = game:GetService("TeleportService")

local Profiles = require(script.Parent:WaitForChild("ProfileService"))
local Rules = require(script.Parent:WaitForChild("ZombiesCrossRules"))
local shared = ReplicatedStorage:WaitForChild("HostileOrders")
local Catalog = require(shared:WaitForChild("ZombiesCatalog"))

local Cross = {}
local POLL_INTERVAL = 2
local MAX_TRIES = 3

local function clock()
	return workspace:GetServerTimeNow()
end

local function key(player)
	return tostring(player.UserId)
end

local function attributes(player, status, map, notice)
	player:SetAttribute("ZombiesCrossQueueStatus", status)
	player:SetAttribute("ZombiesCrossQueueMap", map or "")
	player:SetAttribute("ZombiesCrossQueueNotice", notice or "")
end

local function scopeEnabled(config)
	return config.CrossServerZombiesEnabled == true and game.GameId == Rules.UniverseId
		and game.PlaceId == Rules.PlaceId and not RunService:IsStudio() and game.JobId ~= ""
end

function Cross.create(config, canRemain, startSquad)
	local enabled = scopeEnabled(config)
	local source = enabled and game.PrivateServerId == ""
	local destination = enabled and game.PrivateServerId ~= "" and game.PrivateServerOwnerId == 0
	local store
	if source or destination then
		local ok, result = pcall(MemoryStoreService.GetHashMap, MemoryStoreService, "HostileOrdersZombiesCross_v1")
		if ok then
			store = result
		else
			source = false
			destination = false
		end
	end
	local partition = if store then game.MatchmakingType.Name else nil
	local origin = game.JobId
	local localQueue = {}
	local arrivals = {}
	local removals = {}
	local assembly
	local closedMatch

	local function update(transform)
		local ok, snapshot = pcall(store.UpdateAsync, store, partition, transform, Rules.StoreSeconds)
		return if ok and type(snapshot) == "table" then snapshot else nil
	end

	local function removeSource(player, reason, leaving)
		local record = localQueue[player]
		if not record then
			return
		end
		localQueue[player] = nil
		if not leaving or not record.dispatched then
			removals[key(player)] = record.nonce
		end
		if not leaving then
			attributes(player, if reason then "Error" else "", "", reason)
		end
	end

	local function teleportFailed(player, record)
		if localQueue[player] ~= record then
			return
		end
		record.dispatched = false
		if record.tries >= MAX_TRIES or clock() >= record.deadline then
			removeSource(player, "Could not transfer to the Zombies squad. You can queue again or play here.")
		else
			record.nextAttempt = clock() + POLL_INTERVAL
			attributes(player, "Joining", record.map, "Transfer interrupted. Retrying the same squad.")
		end
	end

	local function dispatch(player, record)
		if record.inFlight or record.dispatched or clock() < record.nextAttempt then
			return
		end
		record.inFlight = true
		task.spawn(function()
			local ok, saved = pcall(Profiles.save, player)
			if localQueue[player] ~= record or player.Parent ~= Players then
				record.inFlight = false
				return
			end
			if clock() >= record.deadline or not canRemain(player) then
				record.inFlight = false
				removeSource(player, "The Zombies transfer window closed. Queue again to retry.")
				return
			end
			if not ok or not saved then
				record.inFlight = false
				record.nextAttempt = clock() + POLL_INTERVAL
				attributes(player, "Joining", record.map, "Saving progress before transfer.")
				return
			end

			local input = {
				user = key(player), now = clock(), origin = origin, nonce = record.nonce, matchId = record.match,
				reservedId = record.reservedId, transferToken = HttpService:GenerateGUID(false),
			}
			local snapshot = update(function(stored)
				return Rules.prepareDeparture(stored, input)
			end)
			if localQueue[player] ~= record or player.Parent ~= Players then
				record.inFlight = false
				return
			end
			if not snapshot then
				record.inFlight = false
				record.nextAttempt = clock() + POLL_INTERVAL
				attributes(player, "Joining", record.map, "Confirming the squad transfer. Retrying.")
				return
			end
			local entry = snapshot.entries[input.user]
			if not entry or entry.transferToken ~= input.transferToken or clock() >= record.deadline then
				record.inFlight = false
				removeSource(player, "That Zombies squad is no longer available.")
				return
			end

			local route = Instance.new("TeleportOptions")
			route.ReservedServerId = record.reservedId
			route:SetTeleportData({ protocol = Rules.Protocol, match = record.match })
			record.tries += 1
			record.dispatched = true
			record.dispatchAt = clock()
			local sent = pcall(TeleportService.TeleportAsync, TeleportService, Rules.PlaceId, { player }, route)
			record.inFlight = false
			if not sent and record.dispatched then
				teleportFailed(player, record)
			end
		end)
	end

	local function sourceTick()
		local hasWork = next(localQueue) ~= nil or next(removals) ~= nil
		if not hasWork then
			return
		end
		local time = clock()
		local requests = {}
		for player, record in localQueue do
			if player.Parent ~= Players then
				removeSource(player, nil, true)
			elseif not canRemain(player) or (record.deadline and time >= record.deadline) then
				removeSource(player, "The Zombies queue or transfer expired. You can queue again.")
			elseif not record.match then
				table.insert(requests, { user = key(player), nonce = record.nonce, map = record.map })
			elseif record.dispatched and not record.inFlight and time >= record.dispatchAt + 12 then
				teleportFailed(player, record)
			end
		end

		local pending = table.clone(removals)
		local input = {
			now = time, origin = origin, requests = requests, removals = pending,
			matchId = HttpService:GenerateGUID(false), reservedId = HttpService:GenerateGUID(false),
		}
		local snapshot = update(function(stored)
			return Rules.sourceUpdate(stored, input)
		end)
		if not snapshot then
			for player, record in localQueue do
				if not record.match then
					attributes(player, "Waiting", record.map, "Cross-server matchmaking is temporarily unavailable. Retrying.")
				end
			end
			return
		end
		for user, nonce in pending do
			if removals[user] == nonce then
				removals[user] = nil
			end
		end
		for player, record in localQueue do
			local entry = snapshot.entries[key(player)]
			local ticket = entry and snapshot.matches[entry.match]
			if entry and entry.nonce == record.nonce and entry.origin == origin then
				if entry.match and ticket and not ticket.startToken then
					if not record.match then
						record.match = entry.match
						record.map = ticket.map
						record.deadline = ticket.deadline
						record.reservedId = ticket.reservedId
						attributes(player, "Joining", record.map, "Squad found. Preparing transfer.")
					end
					if record.match == entry.match then
						dispatch(player, record)
					end
				elseif not record.match then
					attributes(player, "Waiting", record.map, "Searching other servers for a Zombies squad.")
				end
			elseif record.match and not record.dispatched then
				removeSource(player, "That Zombies squad is unavailable. Queue again to retry.")
			elseif not record.match then
				attributes(player, "Waiting", record.map, "Waiting for a cross-server queue slot.")
			end
		end
	end

	local function destinationAddress(input)
		input.reservedId = game.PrivateServerId
		input.jobId = origin
		return input
	end

	local function dropArrival(player, notice)
		arrivals[player] = nil
		if player.Parent == Players then
			attributes(player, if notice then "Error" else "", "", notice)
		end
	end

	local function closeAssembly(notice)
		closedMatch = if assembly then assembly.match else closedMatch
		assembly = nil
		for player in arrivals do
			dropArrival(player, notice)
		end
	end

	local function destinationTick()
		local time = clock()
		for player, arrival in arrivals do
			if player.Parent ~= Players then
				arrivals[player] = nil
			elseif time >= arrival.deadline then
				dropArrival(player, "The Zombies squad could not assemble. Local modes are available.")
			elseif not arrival.approved then
				local input = destinationAddress({ now = time, matchId = arrival.match, user = key(player) })
				local snapshot = update(function(stored)
					return Rules.arrive(stored, input)
				end)
				if snapshot then
					local ticket = snapshot.matches[arrival.match]
					if not ticket or not Catalog.MapById[ticket.map]
						or not Rules.canStage(snapshot, arrival.match, input, input.user, time) then
						dropArrival(player, "That Zombies transfer could not be verified.")
					else
						arrival.approved = true
						if not assembly then
							assembly = {
								match = arrival.match,
								map = ticket.map,
								expected = #ticket.users,
								deadline = math.min(time + Rules.AssemblySeconds, ticket.deadline - POLL_INTERVAL),
							}
						end
						if assembly.match ~= arrival.match then
							dropArrival(player, "That Zombies squad is no longer available.")
						else
							arrival.deadline = math.min(arrival.deadline, assembly.deadline + 8)
							attributes(player, "Joining", ticket.map, "Waiting for squad members and saved progress.")
						end
					end
				end
			end
		end
		if not assembly then
			return
		end

		local roster, users = {}, {}
		for player, arrival in arrivals do
			if arrival.approved and arrival.match == assembly.match and Profiles.get(player) then
				table.insert(roster, player)
				table.insert(users, key(player))
			end
		end
		if time < assembly.deadline and #roster < assembly.expected then
			return
		end
		if #roster < 2 then
			closeAssembly("Fewer than two squad members arrived. Local modes are available.")
			return
		end

		local input = destinationAddress({
			now = time, matchId = assembly.match, users = users, startToken = HttpService:GenerateGUID(false),
		})
		local snapshot = update(function(stored)
			return Rules.start(stored, input)
		end)
		if not snapshot then
			if time >= assembly.deadline + 6 then
				closeAssembly("The squad assignment could not be confirmed. Local modes are available.")
			end
			return
		end
		local ticket = snapshot.matches[assembly.match]
		if not ticket or ticket.startToken ~= input.startToken then
			if time >= assembly.deadline then
				closeAssembly("That Zombies squad is no longer available.")
			end
			return
		end

		local connected = {}
		for _, player in roster do
			if player.Parent == Players and arrivals[player] and Profiles.get(player)
				and table.find(ticket.launchUsers, key(player)) then
				table.insert(connected, player)
			end
		end
		if #connected >= 2 and startSquad(connected, assembly.map) then
			for _, player in connected do
				dropArrival(player)
			end
			closeAssembly("You arrived after this Zombies squad deployed. Local modes are available.")
		else
			closeAssembly("The Zombies squad could not deploy. Local modes are available.")
		end
	end

	return {
		Available = source,
		blocksActivity = function(player)
			local record = localQueue[player]
			return arrivals[player] ~= nil or (record ~= nil and record.match ~= nil)
		end,
		enqueue = function(player, map)
			if not source or type(map) ~= "string" or not Catalog.MapById[map] or not canRemain(player) then
				return false, "Cross-server Zombies is unavailable here."
			end
			local record = localQueue[player]
			if record then
				if record.match then
					return false, "Your Zombies squad transfer is already in progress."
				end
				record.map = map
			else
				localQueue[player] = { nonce = HttpService:GenerateGUID(false), map = map, tries = 0, nextAttempt = 0 }
			end
			attributes(player, "Waiting", map, "Searching other servers for a Zombies squad.")
			return true
		end,
		cancel = function(player)
			if localQueue[player] and not localQueue[player].match then
				removeSource(player)
			end
		end,
		remove = function(player)
			removeSource(player, nil, true)
			arrivals[player] = nil
		end,
		arrive = function(player)
			if not destination then
				return
			end
			local join = player:GetJoinData()
			local data = join and join.TeleportData
			local matchesSource = join and join.SourceGameId == Rules.UniverseId and join.SourcePlaceId == Rules.PlaceId
			if matchesSource and type(data) == "table" and data.protocol == Rules.Protocol
				and type(data.match) == "string" and #data.match == 36 then
				if closedMatch == data.match then
					attributes(player, "Error", "", "That Zombies squad is no longer available.")
					return
				end
				arrivals[player] = { match = data.match, deadline = clock() + Rules.AssemblySeconds }
				attributes(player, "Joining", "", "Checking the Zombies squad assignment.")
			end
		end,
		start = function()
			if source then
				TeleportService.TeleportInitFailed:Connect(function(player, _, _, placeId, options)
					local record = localQueue[player]
					if record and record.dispatched and placeId == Rules.PlaceId and options
						and options.ReservedServerId == record.reservedId then
						teleportFailed(player, record)
					end
				end)
			end
			if source or destination then
				task.spawn(function()
					while true do
						if source then
							sourceTick()
						elseif next(arrivals) or assembly then
							destinationTick()
						end
						task.wait(POLL_INTERVAL)
					end
				end)
			end
		end,
	}
end

return table.freeze(Cross)
