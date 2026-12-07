local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local shared = ReplicatedStorage:WaitForChild("HostileOrders")
local Rule = require(shared:WaitForChild("MatchRules"))
local QueueRules = require(shared:WaitForChild("QueueRules"))
local Parties = require(script.Parent:WaitForChild("PartyService"))
local Arsenal = require(shared:WaitForChild("Arsenal"))
local Maps = require(script.Parent:WaitForChild("MapService"))
local Profiles = require(script.Parent:WaitForChild("ProfileService"))
local Range = require(script.Parent:WaitForChild("RangeService"))
local Operators = require(script.Parent:WaitForChild("OperatorService"))
local Campaign = require(script.Parent:WaitForChild("CampaignService"))
local Zombies = require(script.Parent:WaitForChild("ZombiesService"))
local ZombiesCross = require(script.Parent:WaitForChild("ZombiesCrossService"))
local ZombiesReconnect = require(script.Parent:WaitForChild("ZombiesReconnectService"))
local ZombieCatalog = require(shared:WaitForChild("ZombiesCatalog"))

local Match = {}
local STARTER_CLASS_ID = "class.assault"
local PUBLIC_ZOMBIES_MIN = 2
local PUBLIC_ZOMBIES_MAX = 4
local PUBLIC_ZOMBIES_FILL_SECONDS = 12
local PUBLIC_ZOMBIES_RETRY_SECONDS = 5
local MATCH_RESULT_LIFETIME = 86400
local MATCH_RESULT_CHECK_SECONDS = 1
local MATCH_RESULT_WATCH_SECONDS = 60

local function now()
	return workspace:GetServerTimeNow()
end

local function setAttributes(instance, values)
	for name, value in values do
		instance:SetAttribute(name, value)
	end
end

local function updateScoreboard(record)
	setAttributes(record.scoreboard, {
		Connected = record.player ~= nil,
		Kills = record.kills,
		Deaths = record.deaths,
		Assists = record.assists,
	})
end

local function clearReplay(plan, notice)
	if not plan then
		return
	end
	for _, record in ipairs(plan.records) do
		record.replay = nil
		if record.player then
			setAttributes(record.player, { ResultsReplay = false, ResultsReplayNotice = notice or "" })
		end
	end
end

local function sendToLobby(player)
	player.Team = nil
	player.Neutral = true
	setAttributes(player, { InMatch = false, InRange = false, VoteMap = "", LastAttacker = "", RespawnAt = 0,
		ResultsReplay = false, ResultsReplayNotice = "" })
end

function Match.create(config, state, lobbyAction, rookwell, harrow, refreshRangeLoadout)
	local modes = { Standard = {}, Hardcore = {} }
	local teams = { Rookwell = rookwell, Harrow = harrow }
	local random = Random.new()
	local entries = {}
	local spawnGeneration = {}
	local spawnBusy = {}
	local clientReady = {}
	local recentActions = {}
	local recentReceiptRequests = {}
	local waitingForProfile = {}
	local matchResultsByUser = {}
	local lastResultShown = {}
	local publicZombiesQueue = {}
	local publicZombiesFillAt = 0
	local publicZombiesRetryAt = 0
	local lastMapId
	local current
	local cross
	local reconnect

	local function sendReceipt(player, result, status)
		if player.Parent ~= Players then
			return
		end
		local receipt = table.clone(result.receipt or result.summary)
		receipt.status = status
		result.status = status
		if result.finishedClock >= (lastResultShown[player] or 0)
			and (not entries[player] or (current and current.id == receipt.matchId)) then
			lastResultShown[player] = result.finishedClock
			setAttributes(player, {
				LastMatchId = receipt.matchId,
				LastMatchXP = receipt.playerXP or 0,
				LastMatchRewardStatus = if result.receipt and status ~= "unavailable" then "Awarded" else "Unavailable",
				LastMatchSaveStatus = status,
			})
		end
		lobbyAction:FireClient(player, "MatchReceipt", receipt)
	end

	local function watchMatchSave(player, result)
		if result.watcher == player then
			return
		end
		result.watcher = player
		task.spawn(function()
			local deadline = math.min(result.expiresAt, now() + MATCH_RESULT_WATCH_SECONDS)
			while result.watcher == player and player.Parent == Players and now() < deadline do
				task.wait(MATCH_RESULT_CHECK_SECONDS)
				if result.watcher ~= player or player.Parent ~= Players then
					break
				end
				local status = Profiles.getMatchRewardStatus(player, result.summary.matchId)
				if status ~= "pending" then
					sendReceipt(player, result, status)
					break
				end
			end
			if result.watcher == player then
				result.watcher = nil
			end
		end)
	end

	local function deliverMatchResult(player, result)
		local id = result.summary.matchId
		local status = Profiles.getMatchRewardStatus(player, id)
		if status == "unavailable" and Profiles.get(player) then
			local awarded, receipt = Profiles.awardMatch(player, id, result.awards)
			if awarded then
				result.receipt = receipt
				status = Profiles.getMatchRewardStatus(player, id)
			end
		end
		sendReceipt(player, result, status)
		if status == "pending" then
			watchMatchSave(player, result)
		end
	end

	local function deliverRecentMatchResults(player, onlyMatchId)
		local results = matchResultsByUser[player.UserId]
		if not results then
			return
		end
		if onlyMatchId then
			local result = results.byId[onlyMatchId]
			if result then
				deliverMatchResult(player, result)
			end
			return
		end
		for _, id in ipairs(results.order) do
			local result = results.byId[id]
			if result then
				deliverMatchResult(player, result)
			end
		end
	end

	local function retainMatchResult(userId, result)
		local results = matchResultsByUser[userId]
		if not results then
			results = { order = {}, byId = {} }
			matchResultsByUser[userId] = results
		end
		-- Only unresolved rewards and the latest completed result need to be
		-- delivered on reconnect. Durable statistics are already in the profile.
		for index = #results.order, 1, -1 do
			local previous = results.order[index]
			local status = results.byId[previous].status
			if status == "saved" or status == "session" then
				results.byId[previous] = nil
				table.remove(results.order, index)
			end
		end
		local id = result.summary.matchId
		results.order[#results.order + 1] = id
		results.byId[id] = result
		task.delay(MATCH_RESULT_LIFETIME, function()
			local index = table.find(results.order, id)
			if index then
				results.byId[id] = nil
				table.remove(results.order, index)
				if #results.order == 0 then
					matchResultsByUser[userId] = nil
				end
			end
		end)
	end

	local function queueCounts()
		for mode, queue in modes do
			state:SetAttribute("Queue" .. mode, #queue)
		end
	end

	local function removeFromQueue(player)
		for _, queue in modes do
			for index = #queue, 1, -1 do
				if queue[index].player == player then
					table.remove(queue, index)
				end
			end
		end
		player:SetAttribute("QueueMode", "")
		queueCounts()
	end

	local function enqueue(player, mode, queuedAt)
		removeFromQueue(player)
		table.insert(modes[mode], { player = player, queuedAt = queuedAt or now() })
		if queuedAt then
			table.sort(modes[mode], function(a, b)
				return a.queuedAt < b.queuedAt
			end)
		end
		player:SetAttribute("QueueMode", mode)
		player:SetAttribute("QueueNotice", "")
		queueCounts()
	end

	local function inLobby(player)
		return player.Parent == Players and not entries[player] and not Range.isAssigned(player)
			and not Zombies.isActive(player) and not Campaign.isActive(player)
	end

	local function unassigned(player)
		return inLobby(player) and not cross.blocksActivity(player) and not reconnect.blocksActivity(player)
	end

	local function isQueued(player)
		return modes[player:GetAttribute("QueueMode") or ""] ~= nil
	end

	local function canJoinZombies(player)
		return unassigned(player) and not isQueued(player) and Profiles.get(player) ~= nil
	end

	local function publishPublicZombiesQueue()
		local playerCount = #publicZombiesQueue
		local time = now()
		local startsAt = 0
		if playerCount < PUBLIC_ZOMBIES_MIN then
			publicZombiesFillAt = 0
			publicZombiesRetryAt = 0
		else
			if publicZombiesFillAt == 0 then
				publicZombiesFillAt = time + PUBLIC_ZOMBIES_FILL_SECONDS
			end
			local groupAt = if playerCount >= PUBLIC_ZOMBIES_MAX then time else publicZombiesFillAt
			startsAt = math.max(groupAt, publicZombiesRetryAt)
		end
		setAttributes(state, { ZombiesPublicQueueCount = playerCount, ZombiesPublicQueueStartsAt = startsAt })
		for _, entry in publicZombiesQueue do
			setAttributes(entry.player, { ZombiesQueueCount = playerCount, ZombiesQueueStartsAt = startsAt })
		end
	end

	local function removeFromPublicZombies(player, notice)
		for index, entry in publicZombiesQueue do
			if entry.player == player then
				table.remove(publicZombiesQueue, index)
				setAttributes(player, {
					ZombiesQueueMap = "",
					ZombiesQueueCount = 0,
					ZombiesQueueStartsAt = 0,
					ZombiesQueueNotice = notice or "",
				})
				publishPublicZombiesQueue()
				return
			end
		end
	end

	local function queuePublicZombies(player, mapId)
		if type(mapId) ~= "string" or not ZombieCatalog.MapById[mapId] then
			player:SetAttribute("ZombiesQueueNotice", "Choose a Zombies map preference.")
			return
		end
		if not canJoinZombies(player) then
			player:SetAttribute("ZombiesQueueNotice", "Return to this server's lobby, finish loading and leave any Team Deathmatch queue first.")
			return
		end
		if Zombies.hasReservedSeat(player) then
			player:SetAttribute("ZombiesQueueNotice", "Your previous Zombies squad is holding your reconnect seat.")
			return
		end
		cross.cancel(player)
		reconnect.cancelOffer(player)

		for _, entry in publicZombiesQueue do
			if entry.player == player then
				entry.mapId = mapId
				setAttributes(player, { ZombiesQueueMap = mapId, ZombiesQueueNotice = "" })
				return
			end
		end
		table.insert(publicZombiesQueue, { player = player, mapId = mapId })
		setAttributes(player, { ZombiesQueueMap = mapId, ZombiesQueueNotice = "" })
		publishPublicZombiesQueue()
	end

	local function leaveQueue(player)
		for _, member in Parties.getMembers(player) do
			removeFromQueue(member)
		end
	end

	local function partyAction(player, action, argument)
		local function canManage(member)
			return unassigned(member) and not isQueued(member)
		end
		local function reply(ok, reason)
			player:SetAttribute("PartyNotice", if ok then "" else reason)
		end
		if not canManage(player) then
			reply(false, "Return to the lobby and leave the queue first.")
		elseif action == "PartyLeave" then
			if #Parties.getMembers(player) == 1 then
				reply(Parties.leave(player))
			else
				for _, member in Parties.getMembers(player) do
					if not canManage(member) then
						reply(false, "Wait for your party to finish its current activity.")
						return
					end
				end
				reply(Parties.leave(player))
			end
		elseif action == "PartyAccept" then
			local inviterId = player:GetAttribute("PartyInviteFrom") or 0
			local inviter = if inviterId ~= 0 then Players:GetPlayerByUserId(inviterId) else nil
			if inviter and canManage(inviter) then
				reply(Parties.accept(player))
			else
				reply(false, "The invitation is unavailable.")
			end
		elseif action == "PartyInvite" and type(argument) == "number"
			and argument % 1 == 0 and math.abs(argument) <= 9007199254740991 then
			local target = Players:GetPlayerByUserId(argument)
			if target and canManage(target) then
				local ok, reason = Parties.invite(player, argument)
				player:SetAttribute("PartyNotice", if ok then "Invitation sent." else reason)
			else
				reply(false, "That player is unavailable.")
			end
		end
	end

	local function queueParty(player, mode)
		if not Parties.isLeader(player) or player:GetAttribute("QueueMode") == mode then
			return
		end
		local members = Parties.getMembers(player)
		for _, member in members do
			if not unassigned(member) or member:GetAttribute("ProfileStatus") ~= "Ready" then
				player:SetAttribute("PartyNotice", "Your party is still loading or one of its members is in a session.")
				return
			end
		end
		player:SetAttribute("PartyNotice", "")
		local queuedAt = now()
		for _, member in members do
			removeFromPublicZombies(member)
			cross.cancel(member)
			reconnect.cancelOffer(member)
			enqueue(member, mode, queuedAt)
		end
	end

	local function recordWeapon(record, weaponId)
		if not Arsenal.getWeapon(weaponId) then
			return nil
		end
		local weapon = record.weapons[weaponId] or { kills = 0, assists = 0 }
		record.weapons[weaponId] = weapon
		return weapon
	end

	local function activePlayers()
		local result = {}
		for player in entries do
			if player.Parent == Players then
				table.insert(result, player)
			end
		end
		return result
	end

	local function getMode(player)
		if player and Zombies.isActive(player) then
			return "Zombies"
		elseif player and Campaign.isActive(player) then
			return "Campaign"
		end
		return if current and (not player or entries[player]) then current.mode else "Standard"
	end

	local function isPvEPlayer(player)
		return Zombies.isPlaying(player) or Campaign.isPlaying(player)
	end

	local function canDamageTarget(player, model)
		return Range.canDamage(player, model) or Zombies.canDamageTarget(player, model) or Campaign.canDamageTarget(player, model)
	end

	local function damageTarget(player, model, amount, weaponId)
		if Zombies.isActive(player) then
			return Zombies.damageTarget(player, model, amount, weaponId)
		elseif Campaign.isActive(player) then
			return Campaign.damageTarget(player, model, amount, weaponId)
		end
		return Range.damageTarget(player, model, amount)
	end

	local function getVitalStats(player)
		local mode = getMode(player)
		if mode == "Zombies" then
			return player:GetAttribute("ZombiesMaxHealth") or ZombieCatalog.PlayerHealth, math.huge, 0
		elseif mode == "Campaign" then
			return config.StandardHealth, math.huge, 0
		elseif mode == "Hardcore" then
			return config.HardcoreHealth, math.huge, 0
		end
		return config.StandardHealth, config.RegenDelay, config.RegenPerSecond
	end

	local function modeId(player)
		return if getMode(player) == "Hardcore" then "mode.tdm.hardcore" else "mode.tdm.standard"
	end

	local function isActive(player)
		return current ~= nil and current.phase == "Active" and entries[player] ~= nil
	end

	local function requestSpawnStream(player, character, position)
		local generation = spawnGeneration[player]
		task.spawn(function()
			if player.Parent == Players and player.Character == character and spawnGeneration[player] == generation then
				pcall(player.RequestStreamAroundAsync, player, position, 3)
			end
		end)
	end

	local function spawnCharacter(player)
		local generation = (spawnGeneration[player] or 0) + 1
		spawnGeneration[player] = generation
		task.spawn(function()
			while spawnBusy[player] and spawnGeneration[player] == generation do
				task.wait()
			end
			if player.Parent ~= Players or spawnGeneration[player] ~= generation then
				return
			end
			spawnBusy[player] = true
			local ok, err = pcall(player.LoadCharacterAsync, player)
			spawnBusy[player] = nil
			if player.Parent ~= Players or spawnGeneration[player] ~= generation then
				return
			end
			local character = player.Character
			local humanoid = character and character:FindFirstChildOfClass("Humanoid")
			if not ok or not humanoid then
				warn("Hostile Orders failed to spawn", player.UserId, err)
				task.delay(1, function()
					if player.Parent == Players and spawnGeneration[player] == generation then
						spawnCharacter(player)
					end
				end)
				return
			end

			local entry = entries[player]
			local match = current
			local inArena = entry and match and match.mapId
			local target = if inArena then Maps.GetSpawn(player, activePlayers()) else
				Campaign.getSpawn(player) or Zombies.getSpawn(player) or Range.getSpawn(player)
			local foundArenaSpawn = inArena and target ~= nil
			target = target or Maps.GetLobbySpawn(player)
			if target then
				character:PivotTo(target)
				if foundArenaSpawn and (match.phase == "Loading" or match.phase == "Countdown") then
					character:SetAttribute("LoadGeneration", generation)
				end
				requestSpawnStream(player, character, target.Position)
			end
			local campaignFaction = player:GetAttribute("CampaignFaction")
			local faction = if entry then entry.team else campaignFaction or "Rookwell"
			local factionId = "faction." .. string.lower(faction)
			local operatorId = if campaignFaction then
				(if campaignFaction == "Harrow" then "sable" else "mason")
				else Profiles.getOperator(player, factionId)
			Operators.Apply(player, character, faction, operatorId)
			humanoid.MaxHealth = getVitalStats(player)
			humanoid.Health = humanoid.MaxHealth
			humanoid.WalkSpeed = config.WalkSpeed
			if entry then
				humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
			end
			character:SetAttribute("SpawnProtectedUntil", now() + config.SpawnProtectionSeconds)
			Zombies.bindCharacter(player, character)
			setAttributes(player, { RespawnAt = 0, LastAttacker = "" })
			humanoid.Died:Once(function()
				if player.Parent ~= Players or spawnGeneration[player] ~= generation then
					return
				end
				if Zombies.onPlayerDeath(player) then
					return
				end
				if Campaign.isActive(player) and not Campaign.retry(player) then
					return
				end
				local liveEntry = entries[player]
				if liveEntry and isActive(player) then
					liveEntry.deaths += 1
					player:SetAttribute("Deaths", liveEntry.deaths)
					updateScoreboard(liveEntry)
				end
				player:SetAttribute("RespawnAt", now() + config.RespawnSeconds)
				task.delay(config.RespawnSeconds, function()
					if player.Parent == Players and spawnGeneration[player] == generation then
						spawnCharacter(player)
					end
				end)
			end)
		end)
	end

	cross = ZombiesCross.create(config, function(player)
		return inLobby(player) and not isQueued(player) and not reconnect.blocksActivity(player)
			and Profiles.get(player) ~= nil and not Zombies.hasReservedSeat(player)
	end, function(roster, mapId)
		if not Zombies.startParty(roster, mapId, spawnCharacter) then
			return false
		end
		for _, player in roster do
			spawnCharacter(player)
		end
		return true
	end)

	reconnect = ZombiesReconnect.create(config, function(player, requireProfile)
		return inLobby(player) and not isQueued(player) and not cross.blocksActivity(player)
			and not Zombies.hasReservedSeat(player) and (not requireProfile or Profiles.get(player) ~= nil)
	end, Zombies.getReconnectSeat, function(player)
		if not Zombies.tryRejoin(player) then
			return false
		end
		spawnCharacter(player)
		return true
	end)

	local function tryStartPublicZombies()
		for index = #publicZombiesQueue, 1, -1 do
			local player = publicZombiesQueue[index].player
			if not canJoinZombies(player) or Zombies.hasReservedSeat(player) then
				removeFromPublicZombies(player, "Public Zombies queue entry cleared because this lobby or profile is unavailable.")
			end
		end
		local playerCount = #publicZombiesQueue
		local time = now()
		if playerCount < PUBLIC_ZOMBIES_MIN or time < publicZombiesRetryAt
			or (playerCount < PUBLIC_ZOMBIES_MAX and time < publicZombiesFillAt) then
			return
		end

		local roster, votes = {}, {}
		for index = 1, math.min(playerCount, PUBLIC_ZOMBIES_MAX) do
			local entry = publicZombiesQueue[index]
			roster[index] = entry.player
			votes[entry.mapId] = (votes[entry.mapId] or 0) + 1
		end
		local winningMap, mostVotes
		for index = 1, #roster do
			local mapId = publicZombiesQueue[index].mapId
			if not mostVotes or votes[mapId] > mostVotes then
				winningMap = mapId
				mostVotes = votes[mapId]
			end
		end

		if not Zombies.startParty(roster, winningMap, spawnCharacter) then
			publicZombiesRetryAt = time + PUBLIC_ZOMBIES_RETRY_SECONDS
			for _, player in roster do
				player:SetAttribute("ZombiesQueueNotice", "The squad map could not load. Still queued and retrying.")
			end
			publishPublicZombiesQueue()
			return
		end

		for _, player in roster do
			removeFromPublicZombies(player)
			spawnCharacter(player)
		end
		publicZombiesFillAt = 0
		publicZombiesRetryAt = 0
		publishPublicZombiesQueue()
	end

	local function markEntry(player, record)
		record.player = player
		record.disconnectedAt = nil
		updateScoreboard(record)
		entries[player] = record
		removeFromQueue(player)
		removeFromPublicZombies(player)
		cross.cancel(player)
		reconnect.cancelOffer(player)
		Range.remove(player)
		player:SetAttribute("InRange", false)
		player.Team = teams[record.team]
		player.Neutral = false
		local notice = ""
		if not Profiles.getLoadout(player, record.classId, modeId(player)) then
			record.classId = STARTER_CLASS_ID
			notice = "That class is unavailable for this match. Assault is selected."
		end
		setAttributes(player, {
			InMatch = true,
			ClassId = record.classId,
			ClassSelectionNotice = notice,
			Kills = record.kills,
			Deaths = record.deaths,
			Assists = record.assists,
			ReadyGeneration = 0,
			FriendlyEliminations = record.friendlyEliminations or 0,
			VoteMap = record.vote or "",
			LastAttacker = "",
			LastMatchXP = 0,
			LastMatchRewardStatus = "",
			LastMatchId = "",
			LastMatchSaveStatus = "",
		})
	end

	local function newRecord(match, player, team, queuedAt)
		local row = Instance.new("Folder")
		row.Name = tostring(player.UserId)
		setAttributes(row, { UserId = player.UserId, DisplayName = player.DisplayName, Team = team })
		local record = {
			userId = player.UserId,
			player = player,
			team = team,
			queuedAt = queuedAt,
			classId = player:GetAttribute("ClassId") or STARTER_CLASS_ID,
			kills = 0,
			deaths = 0,
			assists = 0,
			weapons = {},
			scoreboard = row,
		}
		updateScoreboard(record)
		row.Parent = match.scoreboard
		return record
	end

	local function countTeams(match, includeReserved)
		local count = { Rookwell = 0, Harrow = 0 }
		for _, record in match.roster do
			if record.player or (includeReserved and record.disconnectedAt and now() - record.disconnectedAt < config.ReconnectSeconds) then
				count[record.team] += 1
			end
		end
		return count
	end

	local function updateVotes(match)
		local counts = {}
		for _, record in match.roster do
			if record.player and record.vote then
				counts[record.vote] = (counts[record.vote] or 0) + 1
			end
		end
		for index, id in match.candidates do
			state:SetAttribute("VoteCount" .. index, counts[id] or 0)
		end
		return counts
	end

	local function setPhase(match, phase, seconds)
		match.phase = phase
		setAttributes(state, { Phase = phase, Remaining = seconds })
	end

	local function tryReconnect(player)
		local match = current
		if not match or match.phase ~= "Active" then
			return false
		end
		local record = match.roster[player.UserId]
		if not Profiles.get(player) or not record or record.player or not record.disconnectedAt
			or now() - record.disconnectedAt >= config.ReconnectSeconds then
			return false
		end
		markEntry(player, record)
		spawnCharacter(player)
		return true
	end

	local function fillVacancies(match)
		local remaining = math.ceil(match.deadline - now())
		if not Rule.canBackfill(remaining, match.scores.Rookwell, match.scores.Harrow, config) then
			return
		end

		local count = countTeams(match, true)
		local waiting = table.clone(modes[match.mode])
		local waitingByPlayer = {}
		local tried = {}
		for _, choice in ipairs(waiting) do
			waitingByPlayer[choice.player] = choice
		end
		for _, choice in ipairs(waiting) do
			if math.min(count.Rookwell, count.Harrow) >= config.TeamSize then
				break
			end
			local player = choice.player
			if not tried[player] then
				local team = if count.Rookwell <= count.Harrow then "Rookwell" else "Harrow"
				local members = Parties.getMembers(player)
				local canJoin = count[team] + #members <= config.TeamSize
				for _, member in members do
					tried[member] = true
					canJoin = canJoin and waitingByPlayer[member] ~= nil
						and unassigned(member) and Profiles.get(member) ~= nil and not match.roster[member.UserId]
				end
				if canJoin then
					for _, member in members do
						local record = newRecord(match, member, team, waitingByPlayer[member].queuedAt)
						match.roster[member.UserId] = record
						count[team] += 1
						markEntry(member, record)
						spawnCharacter(member)
					end
				end
			end
		end
	end

	local function avatarReady(player)
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		return root and humanoid and humanoid.Health > 0 and not spawnBusy[player]
			and clientReady[player] == spawnGeneration[player] and Profiles.get(player) and Maps.IsInBounds(root.Position)
	end

	local function restoreLobby(match, requeue, loadingFailure)
		local blockedParties = {}
		if loadingFailure then
			for player in entries do
				if not avatarReady(player) then
					blockedParties[Parties.getId(player) or player] = true
				end
			end
		end
		for _, record in match.roster do
			local player = record.player
			if player and player.Parent == Players then
				entries[player] = nil
				clientReady[player] = nil
				sendToLobby(player)
				if requeue and not blockedParties[Parties.getId(player) or player] then
					enqueue(player, match.mode, record.queuedAt)
				elseif loadingFailure then
					player:SetAttribute("QueueNotice", "The arena did not finish loading for your party. Queue again to retry.")
				end
				spawnCharacter(player)
			end
		end
		current = nil
		match.scoreboard:Destroy()
		Maps.Destroy()
		setAttributes(state, {
			Phase = "Waiting",
			Mode = "",
			MatchId = "",
			Map = "",
			MapId = "",
			Remaining = 0,
			Rookwell = 0,
			Harrow = 0,
			Winner = "",
			Vote1 = "",
			Vote2 = "",
			Vote3 = "",
		})
	end

	local function hasFullRoster(match)
		local count = countTeams(match, false)
		return count.Rookwell == config.TeamSize and count.Harrow == config.TeamSize
	end

	local function canReplay(match, player)
		return player.Parent == Players and entries[player] ~= nil and match.roster[player.UserId] == entries[player]
			and player:GetAttribute("ProfileStatus") == "Ready" and Profiles.get(player) ~= nil
	end

	local function setReplay(match, player, requested)
		if not Parties.isLeader(player) then
			player:SetAttribute("ResultsReplayNotice", "Only the party leader can change the replay queue.")
			return
		end
		local currentPlan = entries[player].replay
		if currentPlan then
			if not requested then
				clearReplay(currentPlan, "Replay canceled.")
			end
			return
		elseif not requested then
			return
		end
		local plan = { leader = player, records = {} }
		for _, member in ipairs(Parties.getMembers(player)) do
			if not canReplay(match, member) then
				player:SetAttribute("ResultsReplayNotice", "Your party can queue again from the lobby.")
				return
			end
			table.insert(plan.records, entries[member])
		end
		for _, record in ipairs(plan.records) do
			record.replay = plan
			setAttributes(record.player, { ResultsReplay = true, ResultsReplayNotice = "" })
		end
	end

	local function finishResults(match)
		local leaders = {}
		for _, record in match.roster do
			local plan, player = record.replay, record.player
			if plan and player == plan.leader then
				local members = Parties.getMembers(player)
				local complete = Parties.isLeader(player) and #members == #plan.records
				for _, member in ipairs(members) do
					complete = complete and canReplay(match, member) and entries[member].replay == plan
				end
				if complete then
					table.insert(leaders, player)
				end
			end
		end
		restoreLobby(match, false)
		for _, leader in ipairs(leaders) do
			queueParty(leader, match.mode)
		end
	end

	local function exitResults(player)
		local record = entries[player]
		clearReplay(record.replay, "Replay canceled because a party member returned to the lobby.")
		record.player = nil
		updateScoreboard(record)
		entries[player] = nil
		clientReady[player] = nil
		sendToLobby(player)
		spawnCharacter(player)
	end

	local function waitPhase(match, seconds, condition)
		local deadline = now() + seconds
		repeat
			state:SetAttribute("Remaining", math.max(0, math.ceil(deadline - now())))
			if condition and not condition() then
				return false
			end
			task.wait(0.2)
		until now() >= deadline
		return not condition or condition()
	end

	local function runMatch(mode, firstTeam, secondTeam)
		local match = {
			id = HttpService:GenerateGUID(false),
			mode = mode,
			phase = "MapVote",
			roster = {},
			scores = { Rookwell = 0, Harrow = 0 },
			candidates = {},
		}
		match.scoreboard = Instance.new("Folder")
		match.scoreboard.Name = "ScoreboardRoster"
		match.scoreboard:SetAttribute("MatchId", match.id)
		current = match

		if random:NextInteger(1, 2) == 2 then
			firstTeam, secondTeam = secondTeam, firstTeam
		end
		for team, choices in { Rookwell = firstTeam, Harrow = secondTeam } do
			for _, choice in choices do
				local record = newRecord(match, choice.player, team, choice.queuedAt)
				match.roster[record.userId] = record
				markEntry(choice.player, record)
			end
		end
		match.scoreboard.Parent = state

		local pool = {}
		for _, map in Maps.Catalog do
			if map.Id ~= lastMapId then
				table.insert(pool, map.Id)
			end
		end
		for index = 1, 3 do
			local candidate = table.remove(pool, random:NextInteger(1, #pool))
			match.candidates[index] = candidate
			state:SetAttribute("Vote" .. index, candidate)
			state:SetAttribute("VoteCount" .. index, 0)
		end
		setAttributes(state, { MatchId = match.id, Mode = mode, Winner = "", Rookwell = 0, Harrow = 0 })
		setPhase(match, "MapVote", config.VoteSeconds)
		local function stillFull()
			return hasFullRoster(match)
		end
		if not waitPhase(match, config.VoteSeconds, stillFull) then
			restoreLobby(match, true)
			return
		end

		local mapId = Rule.voteWinner(match.candidates, updateVotes(match), random)
		local buildOk, arena = pcall(Maps.Build, mapId)
		if not buildOk or not arena then
			warn("Hostile Orders could not load map", mapId, arena)
			restoreLobby(match, true)
			task.wait(3)
			return
		end

		match.mapId = mapId
		state:SetAttribute("MapId", mapId)
		for _, map in Maps.Catalog do
			if map.Id == mapId then
				state:SetAttribute("Map", map.Name)
				break
			end
		end

		setPhase(match, "Loading", config.LoadSeconds)
		for _, record in match.roster do
			spawnCharacter(record.player)
		end
		local loadDeadline = now() + config.LoadSeconds
		local ready = false
		local function readyToStart()
			local readyCount = 0
			for player in entries do
				if avatarReady(player) then
					readyCount += 1
				end
			end
			state:SetAttribute("ReadyCount", readyCount)
			return Rule.ready(config.TeamSize * 2, readyCount, config.TeamSize) and stillFull()
		end
		repeat
			ready = readyToStart()
			state:SetAttribute("Remaining", math.max(0, math.ceil(loadDeadline - now())))
			if not ready then
				task.wait(0.2)
			end
		until ready or not stillFull() or now() >= loadDeadline
		if not ready then
			-- A departed player can cancel the roster before the other clients finish streaming.
			restoreLobby(match, true, stillFull())
			task.wait(2)
			return
		end

		setPhase(match, "Countdown", config.CountdownSeconds)
		if not waitPhase(match, config.CountdownSeconds, stillFull) or not readyToStart() then
			restoreLobby(match, true, stillFull())
			task.wait(2)
			return
		end

		lastMapId = mapId
		match.deadline = now() + config.MatchSeconds
		for player in entries do
			if player.Character then
				player.Character:SetAttribute("SpawnProtectedUntil", now() + config.SpawnProtectionSeconds)
			end
		end
		setPhase(match, "Active", config.MatchSeconds)
		local winner
		local emptySince
		local nextBoundsCheck = now()
		repeat
			local remaining = math.max(0, math.ceil(match.deadline - now()))
			state:SetAttribute("Remaining", remaining)
			local count = countTeams(match, false)
			if math.min(count.Rookwell, count.Harrow) == 0 then
				emptySince = emptySince or now()
			else
				emptySince = nil
			end
			winner = Rule.outcome(remaining, match.scores.Rookwell, match.scores.Harrow, emptySince and now() - emptySince or 0, config)
			if not winner then
				fillVacancies(match)
				if now() >= nextBoundsCheck then
					nextBoundsCheck = now() + 0.5
					for player in entries do
						local character = player.Character
						local root = character and character:FindFirstChild("HumanoidRootPart")
						local humanoid = character and character:FindFirstChildOfClass("Humanoid")
						if root and humanoid and humanoid.Health > 0 and not spawnBusy[player] and not Maps.IsInBounds(root.Position) then
							local safe = Maps.GetSpawn(player, activePlayers())
							if safe then
								root.AssemblyLinearVelocity = Vector3.zero
								character:PivotTo(safe)
								requestSpawnStream(player, character, safe.Position)
							end
						end
					end
				end
				task.wait(0.2)
			end
		until winner

		local finishedAt, finishedClock = os.time(), now()
		state:SetAttribute("Winner", winner)
		setPhase(match, "Results", config.ResultsSeconds)
		for _, record in match.roster do
			local present = record.player and record.player.Parent == Players
			local reserved = record.disconnectedAt and finishedClock - record.disconnectedAt < config.ReconnectSeconds
			local outcome = if winner == "Abandoned" or not (present or reserved) then "abandoned"
				elseif winner == "Draw" then "draw" elseif winner == record.team then "win" else "loss"
			local summary = {
				matchId = match.id, outcome = outcome, kills = record.kills, assists = record.assists, deaths = record.deaths,
			}
			local awards = table.clone(summary)
			awards.finishedAt = finishedAt
			awards.weapons = record.weapons
			local result = {
				summary = summary, awards = awards, finishedClock = finishedClock, expiresAt = finishedClock + MATCH_RESULT_LIFETIME,
			}
			retainMatchResult(record.userId, result)
			local player = present and record.player or Players:GetPlayerByUserId(record.userId)
			if player then
				deliverMatchResult(player, result)
			end
		end
		waitPhase(match, config.ResultsSeconds, function()
			return next(entries) ~= nil
		end)
		finishResults(match)
	end

	local function onElimination(attacker, victim, weaponId)
		if not isActive(victim) or not isActive(attacker) or attacker == victim then
			return
		end
		local attackerEntry = entries[attacker]
		local victimEntry = entries[victim]
		victim:SetAttribute("LastAttacker", attacker.DisplayName)
		if attackerEntry.team == victimEntry.team then
			attackerEntry.friendlyEliminations = (attackerEntry.friendlyEliminations or 0) + 1
			attacker:SetAttribute("FriendlyEliminations", attackerEntry.friendlyEliminations)
			return
		end
		local team = attackerEntry.team
		if math.max(current.scores.Rookwell, current.scores.Harrow) >= config.KillLimit then
			return
		end
		attackerEntry.kills += 1
		attacker:SetAttribute("Kills", attackerEntry.kills)
		updateScoreboard(attackerEntry)
		local weapon = recordWeapon(attackerEntry, weaponId)
		if weapon then
			weapon.kills += 1
		end
		current.scores[team] += 1
		state:SetAttribute(team, current.scores[team])
		state:SetAttribute("FeedAttacker", attacker.DisplayName)
		state:SetAttribute("FeedVictim", victim.DisplayName)
		state:SetAttribute("FeedSequence", (state:GetAttribute("FeedSequence") or 0) + 1)
	end

	local function onAssist(attacker, victim, weaponId)
		if not isActive(attacker) or not isActive(victim) or entries[attacker].team == entries[victim].team then
			return
		end
		local entry = entries[attacker]
		entry.assists += 1
		attacker:SetAttribute("Assists", entry.assists)
		updateScoreboard(entry)
		local weapon = recordWeapon(entry, weaponId)
		if weapon then
			weapon.assists += 1
		end
	end

	local function scoringOpen()
		return current and current.phase == "Active" and now() < current.deadline
			and math.max(current.scores.Rookwell, current.scores.Harrow) < config.KillLimit
	end

	local function onWeaponUsed(player, weaponId)
		if isActive(player) and scoringOpen() then
			local weapon = recordWeapon(entries[player], weaponId)
			if weapon then
				weapon.used = true
			end
		end
	end

	local function canDamage(attacker, victim)
		return attacker ~= victim and isActive(attacker) and isActive(victim)
			and scoringOpen()
			and (current.mode == "Hardcore" or entries[attacker].team ~= entries[victim].team)
			and victim.Character ~= nil and (victim.Character:GetAttribute("SpawnProtectedUntil") or 0) <= now()
	end

	local function resumeActivity(player)
		if not unassigned(player) or isQueued(player) or not Profiles.get(player) then
			return false
		end
		if tryReconnect(player) then
			return true
		end
		if Zombies.tryRejoin(player) then
			removeFromPublicZombies(player)
			cross.cancel(player)
			reconnect.cancelOffer(player)
			reconnect.restore(player.UserId)
			spawnCharacter(player)
			return true
		end
		return false
	end

	local function stopWaitingForProfile(player)
		local connection = waitingForProfile[player]
		if connection then
			connection:Disconnect()
			waitingForProfile[player] = nil
		end
	end

	local function onPlayer(player)
		sendToLobby(player)
		setAttributes(player, {
			QueueMode = "",
			ZombiesQueueMap = "",
			ZombiesQueueCount = 0,
			ZombiesQueueStartsAt = 0,
			ZombiesQueueNotice = "",
			ClassId = STARTER_CLASS_ID,
			ClassSelectionNotice = "",
			ClassSelectionRevision = 0,
			Kills = 0,
			Deaths = 0,
			Assists = 0,
		})
		cross.arrive(player)
		reconnect.arrive(player)
		if Profiles.get(player) then
			deliverRecentMatchResults(player)
		end
		if resumeActivity(player) then
			return
		end
		spawnCharacter(player)
		if not Profiles.get(player) then
			local function checkProfile()
				if Profiles.get(player) then
					stopWaitingForProfile(player)
					deliverRecentMatchResults(player)
					resumeActivity(player)
				end
			end
			waitingForProfile[player] = player:GetAttributeChangedSignal("ProfileStatus"):Connect(checkProfile)
			checkProfile()
		end
	end

	local function onRemove(player)
		stopWaitingForProfile(player)
		removeFromPublicZombies(player)
		cross.remove(player)
		reconnect.remove(player)
		Parties.remove(player)
		Range.remove(player)
		Campaign.stop(player)
		Zombies.disconnect(player)
		reconnect.advertise(player.UserId)
		removeFromQueue(player)
		local record = entries[player]
		if record then
			clearReplay(record.replay, "Replay canceled because a party member disconnected.")
			record.player = nil
			record.disconnectedAt = now()
			updateScoreboard(record)
			entries[player] = nil
			if current and current.phase == "MapVote" then
				updateVotes(current)
			end
		end
		spawnGeneration[player] = nil
		clientReady[player] = nil
		recentActions[player] = nil
		recentReceiptRequests[player] = nil
		lastResultShown[player] = nil
	end

	local function startZombies(player, mapId, coOp)
		local members = if coOp then Parties.getMembers(player) else { player }
		if coOp and (not Parties.isLeader(player) or #members < 2 or #members > 4) then
			player:SetAttribute("ZombiesNotice", "A party leader can launch Zombies with two to four players.")
			return
		end
		for _, member in members do
			if not unassigned(member) or not Profiles.get(member) then
				player:SetAttribute("ZombiesNotice", if coOp then
					"Every party member needs to finish loading and return to the lobby."
					else "Progress is still loading. Try again in a moment.")
				return
			end
		end
		local started
		if coOp then
			started = Zombies.startParty(members, mapId, spawnCharacter)
		else
			started = Zombies.start(player, mapId)
		end
		if not started then
			player:SetAttribute("ZombiesNotice", "Could not start the Zombies session.")
			return
		end
		leaveQueue(player)
		for _, member in members do
			removeFromPublicZombies(member)
			cross.cancel(member)
			reconnect.cancelOffer(member)
			member:SetAttribute("ZombiesNotice", "")
			spawnCharacter(member)
		end
	end

	local function zombiesInvitationAction(player, action, argument)
		if action == "ZombiesInvite" then
			if not Zombies.isActive(player) or type(argument) ~= "number" or argument % 1 ~= 0
				or math.abs(argument) > 9007199254740991 then
				return
			end
			local target = Players:GetPlayerByUserId(argument)
			if target == nil or target == player or not canJoinZombies(target) then
				player:SetAttribute("ZombiesNotice", "That player needs to be in the lobby and out of the queue.")
				return
			end
			local sent, notice = Zombies.invite(player, target)
			player:SetAttribute("ZombiesNotice", notice or (if sent then "Zombies invitation sent." else "Could not send the invitation."))
		elseif type(argument) == "string" and #argument <= 100 then
			if action == "ZombiesDeclineInvite" then
				Zombies.declineInvite(player, argument)
			elseif not canJoinZombies(player) then
				player:SetAttribute("ZombiesNotice", "Return to the lobby and leave the queue before accepting.")
			else
				local accepted, notice = Zombies.acceptInvite(player, argument)
				player:SetAttribute("ZombiesNotice", notice or (if accepted then "" else "That invitation is no longer available."))
				if accepted then
					removeFromPublicZombies(player)
					cross.cancel(player)
					reconnect.cancelOffer(player)
					spawnCharacter(player)
				end
			end
		end
	end

	local function startRange(player, draft)
		local loadout
		if draft ~= nil then
			local reason
			loadout, reason = Profiles.validatePracticeLoadout(player, draft)
			if not loadout then
				local notice = if Range.isAssigned(player) then "RangeNotice" else "LobbyNotice"
				player:SetAttribute(notice, reason or "That loadout cannot be tested in the firing range.")
				return
			end
		end
		if Range.isAssigned(player) then
			if loadout then
				Range.setLoadout(player, loadout)
				player:SetAttribute("RangeNotice", "")
				if refreshRangeLoadout then refreshRangeLoadout(player) end
			end
			return
		end
		leaveQueue(player)
		Range.assign(player)
		Range.setLoadout(player, loadout)
		removeFromPublicZombies(player)
		cross.cancel(player)
		reconnect.cancelOffer(player)
		player:SetAttribute("LobbyNotice", "")
		player:SetAttribute("RangeNotice", "")
		player:SetAttribute("InRange", true)
		spawnCharacter(player)
	end

	local function selectClass(player, classId)
		local notice = ""
		if Zombies.isActive(player) or Campaign.isActive(player) then
			notice = "Choose a class in the lobby, Team Deathmatch, or the firing range."
		elseif type(classId) ~= "string" or not Profiles.getLoadout(player, classId, modeId(player)) then
			notice = "Choose an unlocked class for this playlist."
		else
			player:SetAttribute("ClassId", classId)
			local record = entries[player]
			if record then
				record.classId = classId
			elseif Range.isAssigned(player) then
				Range.setLoadout(player, nil)
				player:SetAttribute("RangeNotice", "")
				if refreshRangeLoadout then refreshRangeLoadout(player) end
			end
		end
		player:SetAttribute("ClassSelectionNotice", notice)
		player:SetAttribute("ClassSelectionRevision", (player:GetAttribute("ClassSelectionRevision") or 0) + 1)
	end

	local function onLobbyAction(player, action, argument, secondary)
		if type(action) ~= "string" then
			return
		end
		local cooldowns = if action == "GetMatchReceipt" then recentReceiptRequests else recentActions
		local time = now()
		if (cooldowns[player] or 0) > time then
			return
		end
		cooldowns[player] = time + 0.15
		if action == "GetMatchReceipt" then
			if type(argument) == "string" and #argument <= 100 then
				deliverRecentMatchResults(player, argument)
			elseif not argument and current and current.phase == "Results" then
				deliverRecentMatchResults(player, current.id)
			end
		elseif (action == "ResultsReplay" or action == "ResultsLobby") and current and current.phase == "Results"
			and entries[player] and argument == current.id then
			if action == "ResultsLobby" then
				exitResults(player)
			elseif type(secondary) == "boolean" then
				setReplay(current, player, secondary)
			end
		elseif action == "Queue" and type(argument) == "string" and modes[argument] and unassigned(player) then
			queueParty(player, argument)
		elseif action == "Leave" and unassigned(player) then
			leaveQueue(player)
		elseif action == "PartyInvite" or action == "PartyAccept" or action == "PartyLeave" then
			partyAction(player, action, argument)
		elseif action == "Ready" and entries[player] and current and (current.phase == "Loading" or current.phase == "Countdown") then
			local character = player.Character
			if character and type(argument) == "number" and argument == spawnGeneration[player]
				and character:GetAttribute("LoadGeneration") == argument then
				clientReady[player] = argument
				player:SetAttribute("ReadyGeneration", argument)
			end
		elseif action == "Vote" and current and current.phase == "MapVote" and entries[player]
			and type(argument) == "string" and table.find(current.candidates, argument) then
			entries[player].vote = argument
			player:SetAttribute("VoteMap", argument)
			updateVotes(current)
		elseif action == "Class" then
			selectClass(player, argument)
		elseif action == "Range" and (unassigned(player) or Range.isAssigned(player)) then
			startRange(player, argument)
		elseif action == "RangeConfigure" and Range.isAssigned(player) then
			if Range.configure(player, argument, secondary) then
				player:SetAttribute("RangeNotice", "")
			end
		elseif action == "ExitRange" and Range.isAssigned(player) then
			Range.remove(player)
			player:SetAttribute("InRange", false)
			player:SetAttribute("RangeNotice", nil)
			spawnCharacter(player)
		elseif (action == "ZombiesStart" or action == "ZombiesCoopStart") and unassigned(player)
			and type(argument) == "string" and ZombieCatalog.MapById[argument] then
			startZombies(player, argument, action == "ZombiesCoopStart")
		elseif action == "ZombiesQueue" then
			queuePublicZombies(player, argument)
		elseif action == "ZombiesCancelQueue" then
			removeFromPublicZombies(player, "You left the public Zombies queue.")
		elseif action == "ZombiesCrossQueue" and canJoinZombies(player) then
			local queued, notice = cross.enqueue(player, argument)
			if queued then
				removeFromPublicZombies(player)
				reconnect.cancelOffer(player)
			elseif notice then
				player:SetAttribute("ZombiesCrossQueueNotice", notice)
			end
		elseif action == "ZombiesCrossCancel" then
			cross.cancel(player)
		elseif action == "ZombiesCrossReconnect" and type(argument) == "string" and #argument == 36 then
			local accepted, notice = reconnect.accept(player, argument, function()
				removeFromPublicZombies(player)
				cross.cancel(player)
			end)
			if not accepted and notice then
				player:SetAttribute("ZombiesReconnectNotice", notice)
			end
		elseif action == "ZombiesCrossDeclineReconnect" and type(argument) == "string" and #argument == 36 then
			reconnect.decline(player, argument)
		elseif action == "ZombiesInvite" or action == "ZombiesAcceptInvite" or action == "ZombiesDeclineInvite" then
			zombiesInvitationAction(player, action, argument)
		elseif action == "ZombiesLeave" and Zombies.isActive(player) then
			Zombies.stop(player)
			spawnCharacter(player)
		elseif action == "ZombiesReady" then
			Zombies.ready(player)
		elseif action == "ZombiesSelfRevive" then
			Zombies.selfRevive(player)
		elseif action == "ZombiesExtraction" then
			Zombies.voteExtraction(player, argument)
		elseif action == "CampaignStart" and (unassigned(player) or player:GetAttribute("CampaignPhase") == "Debrief")
			and (type(argument) == "string" or type(argument) == "number") then
			local started, reason = Campaign.start(player, argument, secondary, spawnCharacter)
			player:SetAttribute("CampaignNotice", if started then "" else reason or "Could not start the campaign.")
			if started then
				leaveQueue(player)
				removeFromPublicZombies(player)
				cross.cancel(player)
				reconnect.cancelOffer(player)
				spawnCharacter(player)
			end
		elseif action == "CampaignLeave" and Campaign.isActive(player) then
			Campaign.stop(player)
			spawnCharacter(player)
		elseif action == "CampaignSkip" then
			Campaign.skip(player)
		elseif action == "CampaignDifficulty" or action == "CampaignRestart" then
			local character = player.Character
			local humanoid = character and character:FindFirstChildOfClass("Humanoid")
			local checkpoint = if action == "CampaignDifficulty" then secondary else argument
			local notice = ""
			if not Campaign.isPlaying(player) or not humanoid or humanoid.Health <= 0 or spawnBusy[player] then
				notice = "Wait until the campaign is ready."
			elseif type(checkpoint) ~= "string" or checkpoint == "" or checkpoint ~= player:GetAttribute("CampaignCheckpoint") then
				notice = "The checkpoint changed. Review it and try again."
			elseif action == "CampaignDifficulty" then
				if type(argument) == "string" and Campaign.setDifficulty(player, argument) then
					notice = "Difficulty updated."
				else
					notice = "Choose a campaign difficulty."
				end
			elseif Campaign.retry(player) then
				spawnCharacter(player)
			else
				notice = "The checkpoint could not be restarted."
			end
			player:SetAttribute("CampaignPauseNotice", notice)
			player:SetAttribute("CampaignPauseAction", action)
			player:SetAttribute("CampaignPauseRevision", (player:GetAttribute("CampaignPauseRevision") or 0) + 1)
		elseif action == "CampaignRetry" and Campaign.isActive(player) then
			if Campaign.retry(player) then
				spawnCharacter(player)
			end
		end
	end

	return {
		GetMode = getMode,
		IsActive = isActive,
		CanDamage = canDamage,
		IsRangePlayer = Range.isAssigned,
		IsPvEPlayer = isPvEPlayer,
		CanDamageTarget = canDamageTarget,
		DamageTarget = damageTarget,
		UsePvEEquipment = Zombies.useEquipment,
		GetVitalStats = getVitalStats,
		GetWeaponCamouflage = Profiles.getWeaponCamouflage,
		OnElimination = onElimination,
		OnAssist = onAssist,
		OnWeaponUsed = onWeaponUsed,
		OnRangeShot = Range.recordShot,
		GetLoadout = function(player)
			if Campaign.isActive(player) then
				return Arsenal.getPreset(STARTER_CLASS_ID)
			end
			return Range.getLoadout(player) or Zombies.getLoadout(player)
				or Profiles.getLoadout(player, player:GetAttribute("ClassId"), modeId(player))
				or Arsenal.getPreset(STARTER_CLASS_ID)
		end,
		Start = function()
			Maps.BuildLobby()
			setAttributes(state, {
				Phase = "Waiting",
				MatchId = "",
				Remaining = 0,
				Rookwell = 0,
				Harrow = 0,
				ZombiesAvailable = true,
				ZombiesCoopAvailable = true,
				ZombiesPublicQueueAvailable = true,
				ZombiesCrossQueueAvailable = cross.Available,
				CampaignAvailable = true,
			})
			queueCounts()
			publishPublicZombiesQueue()
			cross.start()
			reconnect.start()
			Players.PlayerAdded:Connect(onPlayer)
			Players.PlayerRemoving:Connect(onRemove)
			lobbyAction.OnServerEvent:Connect(onLobbyAction)
			for _, player in Players:GetPlayers() do
				task.spawn(onPlayer, player)
			end
			task.spawn(function()
				while true do
					tryStartPublicZombies()
					task.wait(0.25)
				end
			end)
			while true do
				local mode, firstTeam, secondTeam
				local oldest = math.huge
				for name, queue in modes do
					if #queue >= config.TeamSize * 2 then
						local first, second = QueueRules.select(queue, Parties.getId)
						if first then
							local candidate = math.min(first[1].queuedAt, second[1].queuedAt)
							if candidate < oldest then
								mode, firstTeam, secondTeam = name, first, second
								oldest = candidate
							end
						end
					end
				end
				if mode then
					runMatch(mode, firstTeam, secondTeam)
				else
					task.wait(0.25)
				end
			end
		end,
	}
end

return Match
