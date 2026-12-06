local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local shared = ReplicatedStorage:WaitForChild("HostileOrders")
local Rule = require(shared:WaitForChild("MatchRules"))
local Arsenal = require(shared:WaitForChild("Arsenal"))
local Maps = require(script.Parent:WaitForChild("MapService"))
local Profiles = require(script.Parent:WaitForChild("ProfileService"))
local Range = require(script.Parent:WaitForChild("RangeService"))
local Operators = require(script.Parent:WaitForChild("OperatorService"))

local Match = {}

local function now()
	return workspace:GetServerTimeNow()
end

local function setAttributes(instance, values)
	for name, value in values do
		instance:SetAttribute(name, value)
	end
end

local function sendToLobby(player)
	player.Team = nil
	player.Neutral = true
	setAttributes(player, { InMatch = false, InRange = false, VoteMap = "", LastAttacker = "", RespawnAt = 0 })
end

function Match.create(config, state, lobbyAction, rookwell, harrow)
	local modes = { Standard = {}, Hardcore = {} }
	local teams = { Rookwell = rookwell, Harrow = harrow }
	local random = Random.new()
	local entries = {}
	local spawnGeneration = {}
	local spawnBusy = {}
	local recentActions = {}
	local lastMapId
	local current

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
		queueCounts()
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
		return if current and (not player or entries[player]) then current.mode else "Standard"
	end

	local function modeId(player)
		return if getMode(player) == "Hardcore" then "mode.tdm.hardcore" else "mode.tdm.standard"
	end

	local function isActive(player)
		return current ~= nil and current.phase == "Active" and entries[player] ~= nil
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
			local target = if inArena then Maps.GetSpawn(player, activePlayers()) else Range.getSpawn(player)
			target = target or Maps.GetLobbySpawn(player)
			if target then
				character:PivotTo(target)
				if inArena and match.phase == "Loading" then
					task.spawn(function()
						pcall(player.RequestStreamAroundAsync, player, target.Position, 3)
					end)
				end
			end
			local faction = if entry then entry.team else "Rookwell"
			local factionId = "faction." .. string.lower(faction)
			Operators.Apply(player, character, faction, Profiles.getOperator(player, factionId))
			humanoid.MaxHealth = if inArena and match.mode == "Hardcore" then config.HardcoreHealth else config.StandardHealth
			humanoid.Health = humanoid.MaxHealth
			humanoid.WalkSpeed = config.WalkSpeed
			character:SetAttribute("SpawnProtectedUntil", now() + config.SpawnProtectionSeconds)
			setAttributes(player, { RespawnAt = 0, LastAttacker = "" })
			humanoid.Died:Once(function()
				if player.Parent ~= Players or spawnGeneration[player] ~= generation then
					return
				end
				local liveEntry = entries[player]
				if liveEntry and isActive(player) then
					liveEntry.deaths += 1
					player:SetAttribute("Deaths", liveEntry.deaths)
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

	local function markEntry(player, record)
		record.player = player
		record.disconnectedAt = nil
		entries[player] = record
		removeFromQueue(player)
		Range.remove(player)
		player:SetAttribute("InRange", false)
		player.Team = teams[record.team]
		player.Neutral = false
		setAttributes(player, {
			InMatch = true,
			Kills = record.kills,
			Deaths = record.deaths,
			Assists = record.assists,
			FriendlyEliminations = record.friendlyEliminations or 0,
			VoteMap = record.vote or "",
			LastAttacker = "",
			LastMatchXP = 0,
			LastMatchRewardStatus = "",
		})
	end

	local function newRecord(player, team, queuedAt)
		return {
			userId = player.UserId,
			player = player,
			team = team,
			queuedAt = queuedAt,
			kills = 0,
			deaths = 0,
			assists = 0,
			weapons = {},
		}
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
		if not record or record.player or not record.disconnectedAt or now() - record.disconnectedAt >= config.ReconnectSeconds then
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
		for _, choice in table.clone(modes[match.mode]) do
			if math.min(count.Rookwell, count.Harrow) >= config.TeamSize then
				break
			end
			local player = choice.player
			if player.Parent == Players and not match.roster[player.UserId] then
				local team = if count.Rookwell <= count.Harrow then "Rookwell" else "Harrow"
				local record = newRecord(player, team, choice.queuedAt)
				match.roster[player.UserId] = record
				count[team] += 1
				markEntry(player, record)
				spawnCharacter(player)
			end
		end
	end

	local function restoreLobby(match, requeue)
		for _, record in match.roster do
			local player = record.player
			if player and player.Parent == Players then
				entries[player] = nil
				sendToLobby(player)
				if requeue then
					enqueue(player, match.mode, record.queuedAt)
				end
				spawnCharacter(player)
			end
		end
		current = nil
		Maps.Destroy()
		setAttributes(state, {
			Phase = "Waiting",
			Mode = "",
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

	local function runMatch(mode)
		local match = {
			id = HttpService:GenerateGUID(false),
			mode = mode,
			phase = "MapVote",
			roster = {},
			scores = { Rookwell = 0, Harrow = 0 },
			candidates = {},
		}
		current = match

		local selected = {}
		for index = 1, config.TeamSize * 2 do
			selected[index] = modes[mode][index]
		end
		for index = #selected, 2, -1 do
			local other = random:NextInteger(1, index)
			selected[index], selected[other] = selected[other], selected[index]
		end
		for index, choice in selected do
			local team = if index % 2 == 1 then "Rookwell" else "Harrow"
			local record = newRecord(choice.player, team, choice.queuedAt)
			match.roster[record.userId] = record
			markEntry(choice.player, record)
		end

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
		setAttributes(state, { Mode = mode, Winner = "", Rookwell = 0, Harrow = 0 })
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
		repeat
			local readyCount = 0
			for player in entries do
				local character = player.Character
				local root = character and character:FindFirstChild("HumanoidRootPart")
				local humanoid = character and character:FindFirstChildOfClass("Humanoid")
				if root and humanoid and humanoid.Health > 0 and not spawnBusy[player] and Maps.IsInBounds(root.Position) then
					readyCount += 1
				end
			end
			ready = Rule.ready(config.TeamSize * 2, readyCount, config.TeamSize) and stillFull()
			state:SetAttribute("Remaining", math.max(0, math.ceil(loadDeadline - now())))
			if not ready then
				task.wait(0.2)
			end
		until ready or not stillFull() or now() >= loadDeadline
		if not ready then
			restoreLobby(match, true)
			return
		end

		setPhase(match, "Countdown", config.CountdownSeconds)
		if not waitPhase(match, config.CountdownSeconds, stillFull) then
			restoreLobby(match, true)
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
							end
						end
					end
				end
				task.wait(0.2)
			end
		until winner

		setPhase(match, "Results", config.ResultsSeconds)
		state:SetAttribute("Winner", winner)
		for _, record in match.roster do
			local player = record.player
			if player and player.Parent == Players then
				local outcome = if winner == "Abandoned" then "abandoned" elseif winner == "Draw" then "draw" elseif winner == record.team then "win" else "loss"
				local awarded, award = Profiles.awardMatch(player, match.id, {
					outcome = outcome,
					kills = record.kills,
					assists = record.assists,
					deaths = record.deaths,
					finishedAt = os.time(),
					weapons = record.weapons,
				})
				player:SetAttribute("LastMatchXP", if awarded then award.playerXP else 0)
				player:SetAttribute("LastMatchRewardStatus", if awarded then "Awarded" else "Unavailable")
			end
		end
		waitPhase(match, config.ResultsSeconds)
		restoreLobby(match, false)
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
		if now() >= current.deadline or math.max(current.scores.Rookwell, current.scores.Harrow) >= config.KillLimit then
			return
		end
		attackerEntry.kills += 1
		attacker:SetAttribute("Kills", attackerEntry.kills)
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
		local weapon = recordWeapon(entry, weaponId)
		if weapon then
			weapon.assists += 1
		end
	end

	local function onWeaponUsed(player, weaponId)
		if isActive(player) then
			local weapon = recordWeapon(entries[player], weaponId)
			if weapon then
				weapon.used = true
			end
		end
	end

	local function canDamage(attacker, victim)
		return attacker ~= victim and isActive(attacker) and isActive(victim)
			and now() < current.deadline and math.max(current.scores.Rookwell, current.scores.Harrow) < config.KillLimit
			and (current.mode == "Hardcore" or entries[attacker].team ~= entries[victim].team)
			and victim.Character ~= nil and (victim.Character:GetAttribute("SpawnProtectedUntil") or 0) <= now()
	end

	local function onPlayer(player)
		sendToLobby(player)
		setAttributes(player, {
			QueueMode = "",
			ClassId = "class.assault",
			Kills = 0,
			Deaths = 0,
			Assists = 0,
		})
		if not tryReconnect(player) then
			spawnCharacter(player)
		end
	end

	local function onRemove(player)
		Range.remove(player)
		removeFromQueue(player)
		local record = entries[player]
		if record then
			record.player = nil
			record.disconnectedAt = now()
			entries[player] = nil
			if current and current.phase == "MapVote" then
				updateVotes(current)
			end
		end
		spawnGeneration[player] = nil
		recentActions[player] = nil
	end

	local function onLobbyAction(player, action, argument)
		if type(action) ~= "string" or (recentActions[player] or 0) > now() then
			return
		end
		recentActions[player] = now() + 0.15
		if action == "Queue" and player:GetAttribute("ProfileStatus") == "Ready"
			and type(argument) == "string" and modes[argument] and not entries[player] and not Range.isAssigned(player) then
			if player:GetAttribute("QueueMode") ~= argument then
				enqueue(player, argument)
			end
		elseif action == "Leave" and not entries[player] then
			removeFromQueue(player)
		elseif action == "Vote" and current and current.phase == "MapVote" and entries[player]
			and type(argument) == "string" and table.find(current.candidates, argument) then
			entries[player].vote = argument
			player:SetAttribute("VoteMap", argument)
			updateVotes(current)
		elseif action == "Class" and type(argument) == "string" and Profiles.getLoadout(player, argument, modeId(player)) then
			player:SetAttribute("ClassId", argument)
		elseif action == "Range" and not entries[player] and not Range.isAssigned(player) then
			removeFromQueue(player)
			Range.assign(player)
			player:SetAttribute("InRange", true)
			spawnCharacter(player)
		elseif action == "ExitRange" and Range.isAssigned(player) then
			Range.remove(player)
			player:SetAttribute("InRange", false)
			spawnCharacter(player)
		end
	end

	return {
		GetMode = getMode,
		IsActive = isActive,
		CanDamage = canDamage,
		IsRangePlayer = Range.isAssigned,
		CanDamageTarget = Range.canDamage,
		OnElimination = onElimination,
		OnAssist = onAssist,
		OnWeaponUsed = onWeaponUsed,
		GetLoadout = function(player)
			return Profiles.getLoadout(player, player:GetAttribute("ClassId"), modeId(player))
				or Arsenal.getPreset("class.assault")
		end,
		Start = function()
			Maps.BuildLobby()
			setAttributes(state, { Phase = "Waiting", Remaining = 0, Rookwell = 0, Harrow = 0 })
			queueCounts()
			Players.PlayerAdded:Connect(onPlayer)
			Players.PlayerRemoving:Connect(onRemove)
			lobbyAction.OnServerEvent:Connect(onLobbyAction)
			for _, player in Players:GetPlayers() do
				task.spawn(onPlayer, player)
			end
			while true do
				local mode
				local oldest = math.huge
				for name, queue in modes do
					if #queue >= config.TeamSize * 2 and queue[1].queuedAt < oldest then
						mode = name
						oldest = queue[1].queuedAt
					end
				end
				if mode then
					runMatch(mode)
				else
					task.wait(0.25)
				end
			end
		end,
	}
end

return Match
