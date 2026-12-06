local HttpService = game:GetService("HttpService")
local MemoryStoreService = game:GetService("MemoryStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TeleportService = game:GetService("TeleportService")

local Profiles = require(script.Parent:WaitForChild("ProfileService"))
local Scope = require(script.Parent:WaitForChild("ZombiesCrossRules"))
local Rules = require(script.Parent:WaitForChild("ZombiesReconnectRules"))
local shared = ReplicatedStorage:WaitForChild("HostileOrders")
local Catalog = require(shared:WaitForChild("ZombiesCatalog"))

local Reconnect = {}
local POLL = 2
local ADVERTISE_INTERVAL = 4
local MAX_TELEPORT_TRIES = 2

local function clock()
	return workspace:GetServerTimeNow()
end

local function clearOffer(player)
	player:SetAttribute("ZombiesReconnectOfferId", "")
	player:SetAttribute("ZombiesReconnectMap", "")
	player:SetAttribute("ZombiesReconnectExpiresAt", 0)
end

local function setStatus(player, status, notice, mapId)
	player:SetAttribute("ZombiesCrossQueueStatus", status)
	player:SetAttribute("ZombiesCrossQueueNotice", notice or "")
	player:SetAttribute("ZombiesCrossQueueMap", mapId or "")
	player:SetAttribute("ZombiesReconnectNotice", if status == "Error" then notice or "" else "")
end

function Reconnect.create(config, canTransfer, getLocalSeat, resumeLocalSeat)
	local enabled = config.CrossServerZombiesEnabled == true and game.GameId == Scope.UniverseId
		and game.PlaceId == Scope.PlaceId and game.JobId ~= "" and not RunService:IsStudio()
	local origin = game.JobId
	local reservedId = game.PrivateServerId
	local destination = enabled and reservedId ~= "" and game.PrivateServerOwnerId == 0
	local source = enabled and reservedId == ""
	local store
	if destination or source then
		local ok, value = pcall(MemoryStoreService.GetHashMap, MemoryStoreService, "HostileOrdersZombiesReconnect_v1")
		if ok then
			store = value
		else
			destination, source = false, false
		end
	end
	local platform = if store then game.MatchmakingType.Name else ""
	local advertised = {}
	local retirements = {}
	local offers = {}
	local probes = {}
	local outgoing = {}
	local incoming = {}
	local nextHeartbeat = 0

	local function seatKey(userId)
		return "seat:" .. platform .. ":" .. tostring(userId)
	end

	local function heartbeatKey(jobId)
		return "job:" .. platform .. ":" .. jobId
	end

	local function read(key)
		local ok, result = pcall(store.GetAsync, store, key)
		return if ok then result else nil
	end

	local function update(userId, ttl, transform)
		local ok, result = pcall(store.UpdateAsync, store, seatKey(userId), transform, ttl)
		return ok, result
	end

	local function verifyHeartbeat(seat, now)
		return Rules.active(seat, now) and Rules.live(seat, read(heartbeatKey(seat.jobId)), clock())
	end

	local function pruneLocalSeat(userId)
		local record = advertised[userId]
		if record then
			advertised[userId] = nil
			retirements[userId] = record
		end
	end

	local function maintainAdvertisements()
		local now = clock()
		for userId, record in advertised do
			if not Rules.active(record, now) or not Rules.matchesLocal(record, getLocalSeat(userId)) then
				pruneLocalSeat(userId)
			end
		end
		if next(advertised) and now >= nextHeartbeat then
			local ok, result = pcall(store.SetAsync, store, heartbeatKey(origin), {
				reservedId = reservedId, jobId = origin, expiresAt = now + Rules.HeartbeatSeconds,
			}, Rules.HeartbeatSeconds)
			nextHeartbeat = now + (if ok and result ~= false then ADVERTISE_INTERVAL else POLL)
		end
		for userId, record in advertised do
			if not record.written then
				local _, committed = update(userId, math.max(1, math.ceil(record.expiresAt - now)), function(current)
					return Rules.advertise(current, {
						nonce = record.nonce, jobId = origin, reservedId = reservedId, sessionId = record.sessionId,
						mapId = record.mapId, expiresAt = record.expiresAt,
					}, now)
				end)
				record.written = Rules.sameSeat(committed, record)
			end
		end
		for userId, record in retirements do
			if record.expiresAt <= now then
				retirements[userId] = nil
			else
				local ok = update(userId, 3, function(current)
					return Rules.close(current, record)
				end)
				if ok and retirements[userId] == record then
					retirements[userId] = nil
				end
			end
		end
	end

	local function presentOffer(player)
		local now = clock()
		if not canTransfer(player, false) then
			return false
		end
		local seat = read(seatKey(player.UserId))
		if not Rules.active(seat, now) or not Catalog.MapById[seat.mapId] or not verifyHeartbeat(seat, now)
			or not canTransfer(player, false) or probes[player] == nil then
			return false
		end
		if seat.claim and seat.claim.expiresAt > clock() then
			local probe = probes[player]
			if seat.claim.expiresAt < seat.expiresAt and probe then
				probe.at = seat.claim.expiresAt + 0.2
				probe.tries = math.min(probe.tries, 2)
			end
			return false
		end
		local offerId = HttpService:GenerateGUID(false)
		offers[player] = { id = offerId, seat = seat }
		player:SetAttribute("ZombiesReconnectMap", seat.mapId)
		player:SetAttribute("ZombiesReconnectExpiresAt", seat.expiresAt)
		player:SetAttribute("ZombiesReconnectNotice", "")
		player:SetAttribute("ZombiesReconnectOfferId", offerId)
		return true
	end

	local function releaseClaim(player, transfer)
		task.spawn(function()
			local now = clock()
			if transfer.seat.expiresAt > now then
				update(player.UserId, math.max(1, math.ceil(transfer.seat.expiresAt - now)), function(current)
					return Rules.release(current, transfer.seat, transfer.token, origin)
				end)
			end
		end)
	end

	local function failOutgoing(player, transfer, notice)
		if outgoing[player] ~= transfer then
			return
		end
		outgoing[player] = nil
		releaseClaim(player, transfer)
		if player.Parent == Players then
			setStatus(player, "Error", notice)
			if transfer.seat.expiresAt > clock() then
				probes[player] = { tries = 0, at = clock() + 3 }
			end
		end
	end

	local function dispatch(player, transfer)
		if transfer.dispatched or transfer.inFlight or clock() < transfer.nextAttempt then
			return
		end
		transfer.inFlight = true
		task.spawn(function()
			local now = clock()
			local ttl = math.max(1, math.ceil(transfer.seat.expiresAt - now))
			if not transfer.claimed then
				local ok, claimed = update(player.UserId, ttl, function(current)
					return Rules.claim(current, transfer.seat, transfer.token, origin, now)
				end)
				if outgoing[player] ~= transfer or player.Parent ~= Players then
					releaseClaim(player, transfer)
					return
				end
				if not ok or not Rules.hasClaim(claimed, transfer.token, clock()) then
					failOutgoing(player, transfer, "That reconnect seat is unavailable. You can keep playing in this lobby.")
					return
				end
				transfer.claimed = true
			end
			if not verifyHeartbeat(transfer.seat, clock()) or not canTransfer(player, true) then
				failOutgoing(player, transfer, "The previous Zombies server is unavailable. Local modes are ready.")
				return
			end
			local saved, profileSaved = pcall(Profiles.save, player)
			if outgoing[player] ~= transfer or player.Parent ~= Players then
				releaseClaim(player, transfer)
				return
			end
			if not saved or not profileSaved then
				transfer.inFlight = false
				transfer.nextAttempt = clock() + POLL
				setStatus(player, "Joining", "Saving progress before reconnecting.", transfer.seat.mapId)
				return
			end
			now = clock()
			local ok, armed = update(player.UserId, math.max(1, math.ceil(transfer.seat.expiresAt - now)), function(current)
				return Rules.arm(current, transfer.seat, transfer.token, origin, now)
			end)
			if outgoing[player] ~= transfer or player.Parent ~= Players then
				releaseClaim(player, transfer)
				return
			end
			if not ok or not Rules.hasClaim(armed, transfer.token, clock(), true) then
				failOutgoing(player, transfer, "The reconnect window expired. You can keep playing in this lobby.")
				return
			end
			if not verifyHeartbeat(armed, clock()) or outgoing[player] ~= transfer
				or player.Parent ~= Players or not canTransfer(player, true) then
				failOutgoing(player, transfer, "The previous Zombies server is unavailable. Local modes are ready.")
				return
			end

			local route = Instance.new("TeleportOptions")
			route.ReservedServerId = armed.reservedId
			route:SetTeleportData({ protocol = Rules.Protocol, token = transfer.token })
			transfer.dispatched = true
			transfer.tries += 1
			transfer.dispatchAt = clock()
			local sent = pcall(TeleportService.TeleportAsync, TeleportService, Scope.PlaceId, { player }, route)
			transfer.inFlight = false
			if not sent then
				transfer.dispatched = false
				transfer.nextAttempt = clock() + POLL
			end
		end)
	end

	local function maintainOutgoing()
		local now = clock()
		for player, transfer in outgoing do
			if player.Parent ~= Players then
				outgoing[player] = nil
				if not transfer.dispatched then
					releaseClaim(player, transfer)
				end
			elseif now >= transfer.seat.expiresAt or now >= transfer.deadline then
				failOutgoing(player, transfer, "The reconnect window expired. You can keep playing in this lobby.")
			elseif transfer.dispatched and not transfer.inFlight and now >= transfer.dispatchAt + 10 then
				transfer.dispatched = false
				transfer.nextAttempt = now + POLL
			elseif not transfer.dispatched and not transfer.inFlight and transfer.tries >= MAX_TELEPORT_TRIES then
				failOutgoing(player, transfer, "The transfer failed. You can keep playing in this lobby.")
			else
				dispatch(player, transfer)
			end
		end
	end

	local function releaseAdmission(player, arrival)
		local seat = advertised[player.UserId]
		if arrival and seat then
			task.spawn(function()
				local now = clock()
				if seat.expiresAt > now then
					update(player.UserId, math.max(1, math.ceil(seat.expiresAt - now)), function(current)
						return Rules.releaseAdmission(current, seat, arrival.token, origin)
					end)
				end
			end)
		end
	end

	local function retractArrival(player, notice)
		if notice then
			releaseAdmission(player, incoming[player])
		end
		incoming[player] = nil
		if player.Parent == Players then
			setStatus(player, if notice then "Error" else "", notice)
		end
	end

	local function maintainIncoming()
		for player, arrival in incoming do
			local now = clock()
			if player.Parent ~= Players then
				releaseAdmission(player, arrival)
				incoming[player] = nil
			elseif now >= arrival.deadline then
				retractArrival(player, "The reconnect seat expired. Local modes are available.")
			else
				local localSeat = getLocalSeat(player.UserId)
				if not localSeat then
					retractArrival(player, "The previous Zombies session ended. Local modes are available.")
				else
					local seat = read(seatKey(player.UserId))
					if incoming[player] ~= arrival or player.Parent ~= Players then
						continue
					end
					now = clock()
					if not seat then
						continue
					end
					if not Rules.hasClaim(seat, arrival.token, now, true) or seat.jobId ~= origin or seat.reservedId ~= reservedId
						or not Rules.matchesLocal(seat, localSeat) or not Rules.sameSeat(seat, advertised[player.UserId]) then
						retractArrival(player, "This reconnect could not be verified. Local modes are available.")
					elseif Profiles.get(player) then
						local _, admitted = update(player.UserId, math.max(1, math.ceil(seat.expiresAt - now)), function(current)
							return Rules.admit(current, seat, arrival.token, origin, now)
						end)
						if incoming[player] == arrival and player.Parent == Players
							and Rules.hasClaim(admitted, arrival.token, clock(), true) and admitted.claim.admittingJob == origin
							and Rules.matchesLocal(admitted, getLocalSeat(player.UserId)) and resumeLocalSeat(player) then
							pruneLocalSeat(player.UserId)
							retractArrival(player)
						end
					end
				end
			end
		end
	end

	return {
		blocksActivity = function(player) return outgoing[player] ~= nil or incoming[player] ~= nil end,
		arrive = function(player)
			if source then
				probes[player] = { tries = 0, at = clock() }
			elseif destination then
				local join = player:GetJoinData()
				local data = join and join.TeleportData
				if join and join.SourceGameId == Scope.UniverseId and join.SourcePlaceId == Scope.PlaceId
					and type(data) == "table" and data.protocol == Rules.Protocol and type(data.token) == "string" and #data.token == 36 then
					incoming[player] = { token = data.token, deadline = clock() + Rules.ClaimSeconds }
					setStatus(player, "Joining", "Checking your reserved Zombies seat.")
				end
			end
		end,
		advertise = function(userId)
			if not destination then
				return
			end
			local seat = getLocalSeat(userId)
			if seat then
				advertised[userId] = {
					nonce = HttpService:GenerateGUID(false), reservedId = reservedId, jobId = origin,
					sessionId = seat.sessionId, mapId = seat.mapId, expiresAt = seat.expiresAt,
				}
				nextHeartbeat = 0
			end
		end,
		restore = function(userId)
			pruneLocalSeat(userId)
		end,
		cancelOffer = function(player)
			probes[player] = nil
			offers[player] = nil
			clearOffer(player)
		end,
		decline = function(player, offerId)
			local offer = offers[player]
			if offer and offer.id == offerId then
				offers[player] = nil
				clearOffer(player)
				return true
			end
			return false
		end,
		accept = function(player, offerId, onAccept)
			local offer = offers[player]
			if not source or outgoing[player] or not offer or offer.id ~= offerId
				or not Rules.active(offer.seat, clock()) or not canTransfer(player, true) then
				return false, "That reconnect offer is unavailable."
			end
			offers[player] = nil
			clearOffer(player)
			outgoing[player] = {
				seat = offer.seat, token = HttpService:GenerateGUID(false), tries = 0, nextAttempt = 0,
				deadline = math.min(offer.seat.expiresAt, clock() + Rules.ClaimSeconds),
			}
			if onAccept then
				onAccept()
			end
			setStatus(player, "Joining", "Returning to your Zombies squad.", offer.seat.mapId)
			return true
		end,
		remove = function(player)
			releaseAdmission(player, incoming[player])
			probes[player], offers[player], incoming[player] = nil, nil, nil
			local transfer = outgoing[player]
			outgoing[player] = nil
			if transfer and not transfer.dispatched then
				releaseClaim(player, transfer)
			end
		end,
		start = function()
			if source then
				TeleportService.TeleportInitFailed:Connect(function(player, _, _, placeId, options)
					local transfer = outgoing[player]
					if transfer and transfer.dispatched and placeId == Scope.PlaceId and options
						and options.ReservedServerId == transfer.seat.reservedId then
						local data = options:GetTeleportData()
						if type(data) == "table" and data.protocol == Rules.Protocol and data.token == transfer.token then
							transfer.dispatched = false
							transfer.nextAttempt = clock() + POLL
						end
					end
				end)
			end
			if source or destination then
				task.spawn(function()
					while true do
						if source then
							for player, probe in probes do
								if player.Parent ~= Players or probe.tries >= 3 then
									probes[player] = nil
								elseif clock() >= probe.at then
									probe.tries += 1
									probe.at = clock() + 4
									if presentOffer(player) then
										probes[player] = nil
									end
								end
							end
							for player, offer in offers do
								if player.Parent ~= Players or clock() >= offer.seat.expiresAt then
									offers[player] = nil
									if player.Parent == Players then
										clearOffer(player)
									end
								end
							end
							maintainOutgoing()
						else
							maintainAdvertisements()
							maintainIncoming()
						end
						task.wait(POLL)
					end
				end)
			end
		end,
	}
end

return table.freeze(Reconnect)
