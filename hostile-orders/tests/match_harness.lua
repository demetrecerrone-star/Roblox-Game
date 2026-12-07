-- The runner supplies the actual Match.lua source. Roblox services, clock,
-- characters, and the map and PvE runtime boundaries are simulated.
local Config = require("./Config")
local Arsenal = require("./Arsenal")
local Progression = require("./Progression")
local rules = require("./MatchRules")
local queueRules = require("./QueueRules")
local catalog = require("./ZombiesCatalog")

local function newRuntime()
	local time = 10
	local jobs, players, awards, parties = {}, {}, {}, {}
	local profileData, saveStates, receipts = {}, {}, {}
	local zombieStarts, failedPartyStarts = {}, 0

	local function schedule(at, thread, args)
		table.insert(jobs, { at = at, thread = thread, args = args })
	end

	local function spawn(callback, ...)
		schedule(time, coroutine.create(callback), table.pack(...))
	end

	local function advance(target)
		local iterations = 0
		while true do
			local index
			for position, job in ipairs(jobs) do
				if job.at <= target and (not index or job.at < jobs[index].at) then
					index = position
				end
			end
			if not index then
				break
			end
			iterations += 1
			assert(iterations < 20000, "mock scheduler did not advance")
			local job = table.remove(jobs, index)
			time = job.at
			local args = job.args
			local ok, nextDelay = coroutine.resume(job.thread, table.unpack(args, 1, args.n))
			assert(ok, debug.traceback(job.thread, tostring(nextDelay)))
			if coroutine.status(job.thread) ~= "dead" then
				schedule(time + (nextDelay or 0.01), job.thread, table.pack())
			end
		end
		time = target
	end

	local event
	local function attributes(tableValue)
		local values = {}
		local signals = {}
		tableValue.SetAttribute = function(_, key, value)
			local previous = values[key]
			values[key] = value
			if previous ~= value and signals[key] then
				signals[key]:emit()
			end
		end
		tableValue.GetAttribute = function(_, key)
			return values[key]
		end
		tableValue.GetAttributeChangedSignal = function(_, key)
			signals[key] = signals[key] or event()
			return signals[key]
		end
		return tableValue
	end

	event = function()
		local listeners = {}
		return {
			Connect = function(_, callback)
				local listener = { callback = callback }
				table.insert(listeners, listener)
				return { Disconnect = function() listener.disconnected = true end }
			end,
			Once = function(_, callback)
				table.insert(listeners, { callback = callback, once = true })
			end,
			emit = function(_, ...)
				local replies = table.clone(listeners)
				for index = #listeners, 1, -1 do
					if listeners[index].once then
						table.remove(listeners, index)
					end
				end
				for _, item in ipairs(replies) do
					if not item.disconnected then
						spawn(item.callback, ...)
					end
				end
			end,
		}
	end

	local function folder()
		local children = {}
		local parent
		local instance = attributes({ children = children })
		function instance:FindFirstChild(name)
			for _, child in ipairs(children) do
				if child.Name == name then
					return child
				end
			end
		end
		function instance:Destroy()
			for _, child in ipairs(table.clone(children)) do
				child:Destroy()
			end
			self.Parent = nil
		end
		return setmetatable(instance, {
			__index = function(_, key)
				if key == "Parent" then
					return parent
				end
			end,
			__newindex = function(self, key, value)
				if key ~= "Parent" then
					rawset(self, key, value)
					return
				end
				if parent then
					table.remove(parent.children, table.find(parent.children, self))
				end
				parent = value
				if parent then
					table.insert(parent.children, self)
				end
			end,
		})
	end

	local service = { PlayerAdded = event(), PlayerRemoving = event() }
	function service:GetPlayers()
		return table.clone(players)
	end
	function service:GetPlayerByUserId(id)
		for _, player in ipairs(players) do
			if player.UserId == id then
				return player
			end
		end
		return nil
	end

	local localParty = {
		getMembers = function(player)
			return parties[player] or { player }
		end,
		getId = function(player)
			return parties[player]
		end,
		isLeader = function(player)
			return not parties[player] or parties[player][1] == player
		end,
		remove = function(player)
			local party = parties[player]
			if party then
				table.remove(party, table.find(party, player))
				parties[player] = nil
			end
		end,
	}

	local mapCatalog = {}
	for i = 1, 5 do
		table.insert(mapCatalog, { Id = "map" .. i, Name = "Map " .. i })
	end
	local arena = { Position = { inArena = true } }
	local lobby = { Position = { inArena = false } }
	local maps = {
		Catalog = mapCatalog,
		BuildLobby = function() end,
		Build = function() return arena end,
		Destroy = function() end,
		GetSpawn = function(player) return if player.missingArenaSpawn then nil else arena end,
		GetLobbySpawn = function() return lobby end,
		IsInBounds = function(position) return position.inArena end,
	}

	local rangeUsers = {}
	local rangeLoadouts = {}
	local range = {
		isAssigned = function(player) return rangeUsers[player] == true end,
		assign = function(player) rangeUsers[player] = true end,
		remove = function(player)
			rangeUsers[player] = nil
			rangeLoadouts[player] = nil
		end,
		getSpawn = function(player) return if rangeUsers[player] then { Position = { range = true } } else nil end,
		canDamage = function() return false end,
		damageTarget = function() return false, false end,
		configure = function(player, option, value)
			assert(rangeUsers[player], "configuration routed outside the range")
			player.rangeConfiguration = { option, value }
			return true
		end,
		getLoadout = function(player) return rangeLoadouts[player] end,
		setLoadout = function(player, loadout) rangeLoadouts[player] = loadout end,
		recordShot = function(player, landed)
			if rangeUsers[player] then player.rangeHit = landed end
		end,
	}
	local campaignUsers = {}
	local campaign = {
		getSpawn = function(player) return if campaignUsers[player] then { Position = { campaign = true } } else nil end,
		isActive = function(player) return campaignUsers[player] == true end,
		isPlaying = function(player) return campaignUsers[player] == true and player:GetAttribute("CampaignPhase") == "Gameplay" end,
		canDamageTarget = function() return false end,
		start = function(player, mission, difficulty)
			if mission == "missing" then
				return false, "This campaign mission is unavailable."
			end
			campaignUsers[player] = true
			player:SetAttribute("CampaignPhase", "Gameplay")
			player:SetAttribute("CampaignCheckpoint", "M1-00")
			player:SetAttribute("CampaignDifficulty", difficulty or "Operator")
			return true
		end,
		stop = function(player)
			campaignUsers[player] = nil
			player:SetAttribute("CampaignPhase", nil)
		end,
		setDifficulty = function(player, difficulty)
			if not table.find({ "Recruit", "Operator", "Veteran", "Hardcore" }, difficulty) then
				return false
			end
			player:SetAttribute("CampaignDifficulty", difficulty)
			return true
		end,
		retry = function(player)
			player.campaignRetries = (player.campaignRetries or 0) + 1
			return true
		end,
	}
	local zombieUsers = {}
	local zombiePartyUsers = {}
	local zombieReservations = {}
	local zombies = {
		getSpawn = function(player) return if zombieUsers[player] then { Position = { zombies = true } } else nil end,
		isActive = function(player) return zombieUsers[player] == true end,
		isPlaying = function(player) return zombieUsers[player] == true end,
		canDamageTarget = function() return false end,
		bindCharacter = function() end,
		getLoadout = function() return nil end,
		start = function(player)
			if player.failZombiesSolo then
				return false
			end
			zombieUsers[player] = true
			return true
		end,
		startParty = function(roster, mapId, respawn)
			assert(catalog.MapById[mapId] and type(respawn) == "function")
			if failedPartyStarts > 0 then
				failedPartyStarts -= 1
				return false
			end
			table.insert(zombieStarts, { roster = table.clone(roster), map = mapId, time = time })
			for _, player in roster do
				zombieUsers[player] = true
				zombiePartyUsers[player] = true
			end
			return true
		end,
		invite = function(inviter, target)
			assert(zombiePartyUsers[inviter])
			target:SetAttribute("ZombiesInviteId", "invite-" .. target.UserId)
			return true
		end,
		declineInvite = function(target, token)
			if token == target:GetAttribute("ZombiesInviteId") then
				target:SetAttribute("ZombiesInviteId", nil)
			end
		end,
		acceptInvite = function(target, token)
			if token ~= target:GetAttribute("ZombiesInviteId") then
				return false
			end
			target:SetAttribute("ZombiesInviteId", nil)
			zombieUsers[target] = true
			return true
		end,
		stop = function(player)
			zombieUsers[player] = nil
			zombiePartyUsers[player] = nil
		end,
		disconnect = function(player)
			if zombiePartyUsers[player] then
				zombieReservations[player.UserId] = true
			end
			zombieUsers[player] = nil
			zombiePartyUsers[player] = nil
		end,
		hasReservedSeat = function(player)
			return zombieReservations[player.UserId] == true or player.reservedZombiesSeat == true
		end,
		tryRejoin = function(player)
			if not zombieReservations[player.UserId] then
				return false
			end
			assert(player:GetAttribute("ProfileStatus") == "Ready")
			zombieReservations[player.UserId] = nil
			zombieUsers[player] = true
			zombiePartyUsers[player] = true
			return true
		end,
		onPlayerDeath = function(player)
			player.zombiesDied = zombieUsers[player] == true
			return player.zombiesDied
		end,
	}
	local function getProfile(player)
		if player:GetAttribute("ProfileStatus") ~= "Ready" then
			return nil
		end
		local profile = profileData[player.UserId] or Progression.reconcile(nil)
		profileData[player.UserId] = profile
		return profile
	end
	local profiles = {
		get = getProfile,
		getOperator = function() return nil end,
		getLoadout = function(player, classId, mode)
			local preset = Arsenal.getPreset(classId)
			if preset then
				return preset
			end
			local slot = type(classId) == "string" and string.match(classId, "^class%.custom%.([1-5])$")
			local profile = slot and getProfile(player)
			if profile and profile.unlockedIds["feature.custom-classes"] then
				local loadout = Progression.validateLoadout(profile, profile.customLoadouts[slot] or Arsenal.Presets[1], mode)
				if loadout then
					loadout.id = classId
					return loadout
				end
			end
			return nil
		end,
		validatePracticeLoadout = function(_, supplied)
			if supplied == "valid-practice-draft" then return Arsenal.Presets[3] end
			return nil, "Invalid practice draft."
		end,
		awardMatch = function(player, id, reward)
			assert(player:GetAttribute("ProfileStatus") == "Ready", "reward given without ready profile")
			local ok, receipt = Progression.awardMatch(getProfile(player), id, reward, reward.finishedAt)
			if ok then
				table.insert(awards, { player = player, id = id, reward = reward })
				saveStates[player.UserId] = saveStates[player.UserId] or {}
				saveStates[player.UserId][id] = "pending"
			end
			return ok, receipt
		end,
		getMatchRewardStatus = function(player, id)
			local statuses = saveStates[player.UserId]
			return (getProfile(player) and statuses and statuses[id]) or "unavailable"
		end,
	}
	local crossUsers = {}
	local cross = {
		create = function(_, canRemain)
			return {
				Available = true,
				blocksActivity = function(player) return crossUsers[player] == "Joining" end,
				enqueue = function(player, mapId)
					if not canRemain(player) or not catalog.MapById[mapId] then
						return false, "Cross queue unavailable."
					end
					crossUsers[player] = "Waiting"
					player:SetAttribute("ZombiesCrossQueueStatus", "Waiting")
					return true
				end,
				cancel = function(player)
					if crossUsers[player] == "Waiting" then
						crossUsers[player] = nil
						player:SetAttribute("ZombiesCrossQueueStatus", "")
					end
				end,
				remove = function(player) crossUsers[player] = nil end,
				arrive = function() end,
				start = function() end,
			}
		end,
	}
	local reconnect = {
		create = function(_, canTransfer)
			return {
				blocksActivity = function(player) return player.mockReconnectBusy == true end,
				arrive = function() end,
				remove = function() end,
				advertise = function() end,
				restore = function() end,
				cancelOffer = function(player) player.mockReconnectOffer = nil end,
				decline = function(player, offer)
					if player.mockReconnectOffer ~= offer then
						return false
					end
					player.mockReconnectOffer = nil
					return true
				end,
				accept = function(player, offer, onAccept)
					if player.mockReconnectOffer ~= offer or not canTransfer(player, true) then
						return false, "Reconnect unavailable."
					end
					player.mockReconnectOffer = nil
					player.mockReconnectBusy = true
					onAccept()
					player:SetAttribute("ZombiesCrossQueueStatus", "Joining")
					return true
				end,
				start = function() end,
			}
		end,
	}

	local shared = { WaitForChild = function(_, key) return key end }
	local services = {
		HttpService = { GenerateGUID = function() return "mock-match" end },
		Players = service,
		ReplicatedStorage = { WaitForChild = function() return shared end },
	}
	local moduleMocks = {
		Arsenal = Arsenal,
		MatchRules = rules,
		QueueRules = queueRules,
		PartyService = localParty,
		MapService = maps,
		ProfileService = profiles,
		RangeService = range,
		OperatorService = { Apply = function() end },
		CampaignService = campaign,
		ZombiesService = zombies,
		ZombiesCrossService = cross,
		ZombiesReconnectService = reconnect,
		ZombiesCatalog = catalog,
	}
	local impl = assert(loadstring(serviceSource))
	setfenv(impl, setmetatable({
		getfenv = getfenv,
		game = { GetService = function(_, name) return assert(services[name], name) end },
		script = { Parent = { WaitForChild = function(_, name) return name end } },
		workspace = { GetServerTimeNow = function() return time end },
		require = function(name) return assert(moduleMocks[name], name) end,
		Random = { new = function() return { NextInteger = function(_, start) return start end } end },
		Instance = { new = function(class)
			assert(class == "Folder")
			return folder()
		end },
		Vector3 = { zero = {} },
		Enum = { HumanoidDisplayDistanceType = { None = "None" } },
		warn = function() end,
		task = {
			spawn = spawn,
			defer = spawn,
			wait = function(seconds) return coroutine.yield(seconds or 0.01) end,
			delay = function(seconds, callback, ...)
				schedule(time + seconds, coroutine.create(callback), table.pack(...))
			end,
		},
	}, { __index = getfenv() }))

	local state = folder()
	local remote = { OnServerEvent = event(), FireClient = function(_, player, action, packet)
		assert(action == "MatchReceipt")
		table.insert(receipts, { player = player, packet = packet })
	end }
	local config = table.clone(Config)
	config.VoteSeconds = 0.5
	config.LoadSeconds = 3
	config.CountdownSeconds = 0.5
	config.ResultsSeconds = 1
	config.ReconnectSeconds = 2
	config.EmptyTeamSeconds = 3
	config.MatchSeconds = 20
	config.KillLimit = 5
	config.BackfillTimeCutoff = 2
	config.BackfillScoreCutoff = 4
	local first = { Name = "Rookwell" }
	local second = { Name = "Harrow" }
	local runtime = impl().create(config, state, remote, first, second, function(player)
		player.rangeRefreshes = (player.rangeRefreshes or 0) + 1
	end)
	spawn(runtime.Start)
	advance(time)

	local fixture = {
		state = state, runtime = runtime, players = players, awards = awards, zombieStarts = zombieStarts, receipts = receipts,
		profile = getProfile,
	}
	function fixture.saveResult(player, id)
		saveStates[player.UserId][id] = "saved"
	end
	function fixture.latestResult(player)
		for index = #receipts, 1, -1 do
			if receipts[index].player == player then
				return receipts[index].packet
			end
		end
		return nil
	end
	function fixture.failZombiesStarts(attempts)
		failedPartyStarts = attempts
	end
	function fixture.now()
		return time
	end
	function fixture.add(id, profileStatus)
		local player = attributes({ UserId = id, DisplayName = "Player " .. id, Parent = service, spawns = {}, streamRequests = {} })
		player:SetAttribute("ProfileStatus", profileStatus or "Ready")
		function player:LoadCharacterAsync()
			local humanoid = { Health = 100, MaxHealth = 100, Died = event() }
			local root = { Position = { inArena = false } }
			local character = attributes({ humanoid = humanoid, root = root })
			function character:FindFirstChild(name)
				return if name == "HumanoidRootPart" then root else nil
			end
			function character:FindFirstChildOfClass(name)
				return if name == "Humanoid" then humanoid else nil
			end
			function character:PivotTo(target)
				root.Position = target.Position
			end
			player.Character = character
			player.spawnClass = runtime.GetLoadout(player).id
			table.insert(player.spawns, time)
		end
		function player:RequestStreamAroundAsync(position)
			table.insert(self.streamRequests, position)
			if position.inArena and self.failArenaStream then
				error("Simulated arena streaming failure")
			end
		end
		table.insert(players, player)
		service.PlayerAdded:emit(player)
		advance(time)
		return player
	end
	function fixture.remove(player)
		table.remove(players, table.find(players, player))
		player.Parent = nil
		service.PlayerRemoving:emit(player)
		advance(time)
	end
	function fixture.group(group)
		for _, player in ipairs(group) do
			parties[player] = group
		end
	end
	function fixture.action(player, ...)
		remote.OnServerEvent:emit(player, ...)
		advance(time)
	end
	function fixture.wait(duration)
		advance(time + duration)
	end
	function fixture.acknowledge(excluded)
		for _, player in ipairs(players) do
			local character = player.Character
			if player ~= excluded and character and character:GetAttribute("LoadGeneration") then
				fixture.action(player, "Ready", character:GetAttribute("LoadGeneration"))
			end
		end
	end
	function fixture.die(player)
		local humanoid = player.Character.humanoid
		humanoid.Health = 0
		humanoid.Died:emit()
		advance(time)
	end
	function fixture.phase(expected)
		assert(state:GetAttribute("Phase") == expected, "Expected phase " .. expected .. ", saw " .. tostring(state:GetAttribute("Phase")))
	end
	function fixture.await(expected, attempts)
		for _ = 1, attempts do
			if state:GetAttribute("Phase") == expected then
				return
			end
			fixture.wait(0.1)
		end
		fixture.phase(expected)
	end
	return fixture
end

local scenario = newRuntime()
for id = 1, 9 do
	scenario.add(id)
end
local roster = table.clone(scenario.players)
scenario.group({ roster[1], roster[2], roster[3] })
scenario.group({ roster[4], roster[5] })
scenario.group({ roster[6], roster[7], roster[8], roster[9] })
scenario.action(roster[2], "Queue", "Standard")
assert(scenario.state:GetAttribute("QueueStandard") == 0, "nonleader queued a party")
scenario.wait(0.2)
scenario.action(roster[1], "Queue", "Standard")
scenario.action(roster[4], "Queue", "Standard")
scenario.action(roster[6], "Queue", "Standard")
scenario.wait(1)
scenario.phase("Waiting")
assert(scenario.state:GetAttribute("QueueStandard") == 9, "party missing from queue")
roster[10] = scenario.add(10)
scenario.action(roster[10], "Queue", "Standard")
scenario.wait(0.3)
scenario.phase("MapVote")
local byTeam = {}
for _, player in ipairs(roster) do
	byTeam[player.Team] = (byTeam[player.Team] or 0) + 1
end
assert(byTeam[roster[1].Team] == 5 and byTeam[roster[6].Team] == 5 and roster[1].Team ~= roster[6].Team)
assert(roster[1].Team == roster[2].Team and roster[2].Team == roster[3].Team)
assert(roster[4].Team == roster[5].Team and roster[6].Team == roster[9].Team)
scenario.await("Loading", 7)
scenario.acknowledge(roster[10])
scenario.action(roster[10], "Ready", -1)
scenario.wait(0.4)
scenario.phase("Loading")
assert(scenario.state:GetAttribute("ReadyCount") == 9, "wrong-generation client acknowledgement accepted")
scenario.action(roster[10], "Ready", roster[10].Character:GetAttribute("LoadGeneration"))
scenario.await("Active", 12)
for _, member in ipairs(roster) do
	assert(member.Character.humanoid.DisplayDistanceType == "None", "Team Deathmatch must suppress default avatar name and health displays")
end

local scoreboard = assert(scenario.state:FindFirstChild("ScoreboardRoster"))
assert(scoreboard:GetAttribute("MatchId") == scenario.state:GetAttribute("MatchId") and #scoreboard.children == 10)
local returningRow = assert(scoreboard:FindFirstChild("3"))
assert(returningRow:GetAttribute("DisplayName") == roster[3].DisplayName and returningRow:GetAttribute("Connected"))

local returningTeam = roster[3].Team
local returningProfile = scenario.profile(roster[3])
returningProfile.unlockedIds["feature.custom-classes"] = true
returningProfile.customLoadouts["1"] = table.clone(Arsenal.Presets[2])
scenario.action(roster[3], "Class", "class.custom.1")
assert(roster[3]:GetAttribute("ClassId") == "class.custom.1" and roster[3].spawnClass == "class.assault")
scenario.remove(roster[3])
assert(returningRow:GetAttribute("Connected") == false, "Disconnect did not update the existing scoreboard row")
roster[3] = scenario.add(3, "Loading")
assert(not scenario.runtime.IsActive(roster[3]), "unloaded player skipped reconnect profile check")
roster[3]:SetAttribute("ProfileStatus", "Ready")
scenario.wait(0.05)
assert(scenario.runtime.IsActive(roster[3]) and roster[3].Team == returningTeam, "reserved reconnect did not restore team")
assert(scoreboard:FindFirstChild("3") == returningRow and returningRow:GetAttribute("Connected"), "Reconnect duplicated the row or left the status stale")
assert(roster[3]:GetAttribute("ClassId") == "class.custom.1" and roster[3].spawnClass == "class.custom.1", "reconnect lost the queued class")
returningProfile.unlockedIds["feature.custom-classes"] = nil
scenario.remove(roster[3])
roster[3] = scenario.add(3)
assert(scenario.runtime.IsActive(roster[3]) and roster[3].spawnClass == "class.assault")
assert(roster[3]:GetAttribute("ClassId") == "class.assault" and roster[3]:GetAttribute("ClassSelectionNotice") ~= "",
	"reconnect did not revalidate the retained class")

local backfilledTeam = roster[8].Team
scenario.remove(roster[8])
scenario.remove(roster[9])
local backfillA, backfillB = scenario.add(11), scenario.add(12)
scenario.group({ backfillA, backfillB })
scenario.action(backfillA, "Queue", "Standard")
scenario.wait(1)
assert(not scenario.runtime.IsActive(backfillA), "backfilled into reserved slot")
scenario.wait(1.25)
assert(scenario.runtime.IsActive(backfillA) and scenario.runtime.IsActive(backfillB) and backfillA.Team == backfilledTeam
	and backfillB.Team == backfilledTeam, "same-server party backfill failed")
assert(scenario.state:GetAttribute("QueueStandard") == 0)
assert(#scoreboard.children == 12 and scoreboard:FindFirstChild("8"):GetAttribute("Connected") == false,
	"Backfill must retain the departed participant and create both incoming rows")

local attacker, victim = roster[1], roster[6]
local beforeDeath = #victim.spawns
local inLife = victim.Character
assert(victim:GetAttribute("ClassSelectionRevision") == 0)
scenario.action(victim, "Class", "class.custom.5")
local invalidClassNotice = victim:GetAttribute("ClassSelectionNotice")
assert(victim:GetAttribute("ClassId") == "class.assault" and invalidClassNotice ~= "")
assert(victim:GetAttribute("ClassSelectionRevision") == 1)
scenario.wait(0.16)
scenario.action(victim, "Class", "class.custom.5")
assert(victim:GetAttribute("ClassSelectionNotice") == invalidClassNotice and victim:GetAttribute("ClassSelectionRevision") == 2)
scenario.wait(0.16)
scenario.action(victim, "Class", "class.recon")
assert(victim:GetAttribute("ClassId") == "class.recon" and victim:GetAttribute("ClassSelectionNotice") == "")
assert(victim:GetAttribute("ClassSelectionRevision") == 3)
assert(victim.Character == inLife and victim.spawnClass == "class.assault" and #victim.spawns == beforeDeath,
	"class selection replaced the deployed kit mid-life")
scenario.die(victim)
assert(victim:GetAttribute("RespawnAt") > 0 and victim:GetAttribute("Deaths") == 1, "active death did not schedule respawn")
assert(scoreboard:FindFirstChild(tostring(victim.UserId)):GetAttribute("Deaths") == 1)
scenario.wait(2.9)
assert(#victim.spawns == beforeDeath, "respawn happened before three seconds")
scenario.wait(0.15)
assert(#victim.spawns == beforeDeath + 1 and victim.Character.humanoid.Health == 100, "respawn did not restore Standard health")
assert(victim.spawnClass == "class.recon", "queued class was not applied to the respawn")
local streamRequestsBeforeRecovery = #victim.streamRequests
victim.Character.root.Position = { inArena = false }
victim.Character.root.AssemblyLinearVelocity = { falling = true }
victim.failArenaStream = true
scenario.wait(0.8)
assert(victim.Character.root.Position.inArena and not victim.Character.root.AssemblyLinearVelocity.falling,
	"out-of-bounds recovery did not reposition the current character and clear falling velocity")
assert(#victim.streamRequests == streamRequestsBeforeRecovery + 1 and victim.streamRequests[#victim.streamRequests].inArena,
	"out-of-bounds recovery did not request streaming at its new spawn")
assert(#victim.spawns == beforeDeath + 1 and victim:GetAttribute("Deaths") == 1,
	"out-of-bounds recovery incorrectly respawned the character or recorded a death")
victim.failArenaStream = false

scenario.runtime.OnAssist(roster[2], victim, "weapon.ar.01")
assert(scoreboard:FindFirstChild(tostring(roster[2].UserId)):GetAttribute("Assists") == 1)
for _ = 1, 6 do
	scenario.runtime.OnElimination(attacker, victim, "weapon.ar.01")
end
assert(scenario.state:GetAttribute(attacker.Team.Name) == 5, "score exceeded the kill limit")
scenario.wait(0.25)
scenario.phase("Results")
assert(scoreboard:FindFirstChild(tostring(attacker.UserId)):GetAttribute("Kills") == 5
	and scoreboard:FindFirstChild("8"):GetAttribute("Connected") == false, "Final score or departed row was lost on results")
assert(#scenario.awards == 10 and attacker:GetAttribute("LastMatchRewardStatus") == "Awarded")
local matchId = scenario.state:GetAttribute("MatchId")
local result = scenario.latestResult(attacker)
assert(result.matchId == matchId and result.status == "pending" and result.outcome == "win")
assert(result.playerXP == 900 and result.breakdown.eliminationXP == 500 and result.breakdown.victoryXP == 150)
assert(result.rankBefore.rank == 1 and result.rankAfter.rank == 2 and result.rankAfter.xp == 400)
assert(#result.weapons == 1 and result.weapons[1].id == "weapon.ar.01" and result.weapons[1].xp == 600)
assert(scenario.latestResult(victim).playerXP == 250 and scenario.latestResult(victim).outcome == "loss")
local packetCount = #scenario.receipts
scenario.action(attacker, "GetMatchReceipt", matchId)
assert(#scenario.receipts == packetCount + 1 and scenario.receipts[#scenario.receipts].player == attacker)
scenario.saveResult(attacker, matchId)
scenario.wait(1.2)
assert(scenario.latestResult(attacker).status == "saved" and #scenario.awards == 10, "save or resend reapplied rewards")
scenario.phase("Waiting")
assert(scenario.state:FindFirstChild("ScoreboardRoster") == nil, "The old scoreboard leaked into the lobby")
for _, player in ipairs(scenario.players) do
	assert(player.Team == nil and not player:GetAttribute("InMatch"), "results did not restore lobby")
end
local oldDeparture = scenario.add(8, "Loading")
assert(not scenario.latestResult(oldDeparture) and #scenario.awards == 10)
oldDeparture:SetAttribute("ProfileStatus", "Ready")
scenario.wait(0.05)
local lateReceipt = scenario.latestResult(oldDeparture)
assert(lateReceipt.matchId == matchId and lateReceipt.outcome == "abandoned" and lateReceipt.breakdown.completionXP == 0)
assert(#scenario.awards == 11, "same-server reconnect did not apply retained result once")
scenario.remove(oldDeparture)
local returned = scenario.add(8)
assert(scenario.latestResult(returned).matchId == matchId and #scenario.awards == 11, "repeat reconnect duplicated match application")

do
	local replayTest = newRuntime()
	local players = {}
	for id = 1, 10 do
		players[id] = replayTest.add(id + 100)
	end
	replayTest.group({ players[1], players[2] })
	replayTest.group({ players[3], players[4] })
	replayTest.group({ players[5], players[6] })
	for _, index in { 1, 3, 5, 7, 8, 9, 10 } do
		replayTest.action(players[index], "Queue", "Hardcore")
	end
	replayTest.await("Loading", 20)
	replayTest.acknowledge()
	replayTest.await("Active", 12)
	local replayId = replayTest.state:GetAttribute("MatchId")
	replayTest.action(players[1], "ResultsReplay", replayId, true)
	assert(players[1]:GetAttribute("ResultsReplay") == false, "Replay accepted before the match ended")
	replayTest.await("Results", 220)
	replayTest.action(players[2], "ResultsReplay", replayId, true)
	assert(players[2]:GetAttribute("ResultsReplay") == false and players[2]:GetAttribute("ResultsReplayNotice") ~= "",
		"A non-leader scheduled a replay for the party")
	replayTest.action(players[1], "ResultsReplay", "stale-match", true)
	assert(players[1]:GetAttribute("ResultsReplay") == false)
	replayTest.action(players[3], "GetMatchReceipt", replayId)
	replayTest.action(players[3], "ResultsReplay", replayId, true)
	assert(players[3]:GetAttribute("ResultsReplay") and players[4]:GetAttribute("ResultsReplay"),
		"An immediate replay click after fetching the receipt should confirm the party")
	assert(players[3]:GetAttribute("QueueMode") == "" and players[4]:GetAttribute("InMatch"),
		"Replay should preserve the results view until its timer closes")
	replayTest.action(players[5], "ResultsReplay", replayId, true)
	replayTest.remove(players[6])
	assert(players[5]:GetAttribute("ResultsReplay") == false and players[5]:GetAttribute("ResultsReplayNotice"):find("disconnected"),
		"A disconnected party member should cancel their pending replay")
	replayTest.action(players[7], "ResultsReplay", replayId, true)
	replayTest.action(players[9], "ResultsLobby", replayId)
	assert(not players[9]:GetAttribute("InMatch") and players[9].Team == nil and replayTest.latestResult(players[9]),
		"Returning to the lobby must keep the player's earned receipt")
	replayTest.wait(0.16)
	replayTest.action(players[1], "ResultsReplay", replayId, true)
	assert(players[1]:GetAttribute("ResultsReplay") and players[2]:GetAttribute("ResultsReplay"))
	replayTest.action(players[2], "ResultsLobby", replayId)
	assert(not players[2]:GetAttribute("InMatch") and players[1]:GetAttribute("ResultsReplay") == false,
		"Returning to the lobby must cancel a previously accepted party replay")
	replayTest.action(players[7], "ResultsReplay", replayId, false)
	assert(players[7]:GetAttribute("ResultsReplay") == false)
	replayTest.wait(1.2)
	replayTest.phase("Waiting")
	assert(players[3]:GetAttribute("QueueMode") == "Hardcore" and players[4]:GetAttribute("QueueMode") == "Hardcore"
		and replayTest.state:GetAttribute("QueueHardcore") == 2 and replayTest.state:GetAttribute("QueueStandard") == 0,
		"Only the intact confirmed party should rejoin the same playlist")
	assert(players[3]:GetAttribute("ResultsReplay") == false and players[5]:GetAttribute("QueueMode") == "")
end

local packing = newRuntime()
local packed = {}
for id = 1, 10 do
	packed[id] = packing.add(id)
end
packing.group({ packed[1], packed[2], packed[3], packed[4] })
packing.group({ packed[5], packed[6], packed[7], packed[8] })
packing.group({ packed[9], packed[10] })
for _, id in ipairs({ 1, 5, 9 }) do
	packing.action(packed[id], "Queue", "Standard")
end
packing.wait(0.3)
packing.phase("Waiting")
assert(packing.state:GetAttribute("QueueStandard") == 10, "ten players with split required were assigned")
packed[11], packed[12] = packing.add(11), packing.add(12)
packing.action(packed[11], "Queue", "Standard")
packing.action(packed[12], "Queue", "Standard")
packing.await("MapVote", 5)
assert(packing.state:GetAttribute("QueueStandard") == 2 and not packed[9]:GetAttribute("InMatch"), "incompatible party was allocated")
packing.remove(packed[11])
packing.await("Waiting", 5)
assert(packing.state:GetAttribute("QueueStandard") == 11, "vote cancellation lost queued players")

local timeout = newRuntime()
local timedOut = {}
for id = 1, 10 do
	timedOut[id] = timeout.add(id)
end
timeout.group({ timedOut[1], timedOut[2] })
timedOut[2].failArenaStream = true
for id, participant in ipairs(timedOut) do
	if id ~= 2 then
		timeout.action(participant, "Queue", "Standard")
	end
end
timeout.await("Loading", 10)
assert(timedOut[2].streamRequests[#timedOut[2].streamRequests].inArena, "stream failure was not exercised at the arena spawn")
timeout.acknowledge(timedOut[2])
timeout.await("Waiting", 35)
assert(timeout.state:GetAttribute("QueueStandard") == 8, "loading failure did not requeue the ready players")
assert(timedOut[1]:GetAttribute("QueueMode") == "" and timedOut[2]:GetAttribute("QueueMode") == "",
	"loading failure split the party or immediately retried its failed client")
assert(timedOut[1]:GetAttribute("QueueNotice") and timedOut[2]:GetAttribute("QueueNotice"))
assert(not timedOut[2].Character.root.Position.inArena and not timedOut[2].streamRequests[#timedOut[2].streamRequests].inArena,
	"stream timeout did not return the unready character to the lobby")

local missingAnchor = newRuntime()
local blockedPlayer = missingAnchor.add(1)
blockedPlayer.missingArenaSpawn = true
missingAnchor.action(blockedPlayer, "Queue", "Standard")
for id = 2, 10 do
	missingAnchor.action(missingAnchor.add(id), "Queue", "Standard")
end
missingAnchor.await("Loading", 10)
assert(not blockedPlayer.Character.root.Position.inArena and blockedPlayer.Character:GetAttribute("LoadGeneration") == nil,
	"the lobby fallback was marked as an arena spawn")
assert(not blockedPlayer.streamRequests[#blockedPlayer.streamRequests].inArena, "the fallback did not stream the lobby")
missingAnchor.acknowledge()
missingAnchor.wait(0.25)
assert(missingAnchor.state:GetAttribute("ReadyCount") == 9, "unplaced character counted toward arena readiness")
missingAnchor.await("Waiting", 35)
assert(missingAnchor.state:GetAttribute("QueueStandard") == 9 and not blockedPlayer:GetAttribute("InMatch"),
	"the missing spawn did not defer only the unplaced player after the loading timeout")

local loadingDeparture = newRuntime()
local loadingRoster = {}
for id = 1, 10 do
	loadingRoster[id] = loadingDeparture.add(id)
end
loadingDeparture.group({ loadingRoster[1], loadingRoster[2] })
for id, participant in ipairs(loadingRoster) do
	if id ~= 2 then
		loadingDeparture.action(participant, "Queue", "Standard")
	end
end
loadingDeparture.await("Loading", 10)
-- No one has had a chance to acknowledge streaming when this player leaves.
loadingDeparture.remove(loadingRoster[10])
loadingDeparture.await("Waiting", 5)
assert(loadingDeparture.state:GetAttribute("QueueStandard") == 9,
	"a departure during loading dropped the surviving players from matchmaking")
for id = 1, 9 do
	local participant = loadingRoster[id]
	assert(not participant:GetAttribute("InMatch") and participant:GetAttribute("QueueMode") == "Standard")
	assert(participant:GetAttribute("QueueNotice") == "", "a roster departure was reported as a streaming failure")
end

local hardcore = newRuntime()
for id = 1, 10 do
	hardcore.action(hardcore.add(id), "Queue", "Hardcore")
end
hardcore.await("Loading", 10)
hardcore.acknowledge()
hardcore.await("Active", 10)
local checkedPlayer = hardcore.players[1]
assert(checkedPlayer.Character.humanoid.Health == 30 and hardcore.runtime.GetMode(checkedPlayer) == "Hardcore")
local hardcoreProfile = hardcore.profile(checkedPlayer)
hardcoreProfile.unlockedIds["feature.custom-classes"] = true
hardcoreProfile.unlockedIds["equipment.stim"] = true
local stimClass = table.clone(Arsenal.Presets[1])
stimClass.tacticalId = "equipment.stim"
hardcoreProfile.customLoadouts["1"] = stimClass
hardcore.action(checkedPlayer, "Class", "class.custom.1")
assert(checkedPlayer:GetAttribute("ClassId") == "class.custom.1")
assert(hardcore.runtime.GetLoadout(checkedPlayer).tacticalId == "equipment.flashbang",
	"queued class bypassed Hardcore tactical validation")
local teammate
for _, candidate in ipairs(hardcore.players) do
	if candidate ~= checkedPlayer and candidate.Team == checkedPlayer.Team then
		teammate = candidate
		break
	end
end
assert(teammate and not hardcore.runtime.CanDamage(checkedPlayer, teammate), "spawn protection missing")
hardcore.wait(1.1)
assert(hardcore.runtime.CanDamage(checkedPlayer, teammate), "Hardcore friendly fire is disabled")
hardcore.wait(18.4)
local reservedId = teammate.UserId
hardcore.remove(teammate)
hardcore.wait(0.7)
hardcore.phase("Results")
assert(hardcore.state:GetAttribute("Winner") == "Draw" and #hardcore.awards == 9, "timeout did not record a draw")
local resumedAtResults = hardcore.add(reservedId)
local reservedReceipt = hardcore.latestResult(resumedAtResults)
assert(reservedReceipt and reservedReceipt.outcome == "draw" and reservedReceipt.playerXP == 325
	and reservedReceipt.breakdown.completionXP == 250 and #hardcore.awards == 10, "reserved disconnect lost completion credit")

local side = newRuntime()
local player = side.add(21)
side.action(player, "Queue", "Hardcore")
side.wait(0.2)
side.action(player, "RangeConfigure", "Distance", "Far")
assert(player.rangeConfiguration == nil)
side.wait(0.2)
side.action(player, "Range", "invalid-practice-draft")
assert(not player:GetAttribute("InRange") and side.state:GetAttribute("QueueHardcore") == 1)
assert(player:GetAttribute("LobbyNotice") == "Invalid practice draft.")
side.wait(0.2)
side.action(player, "Range")
assert(player:GetAttribute("InRange") and side.state:GetAttribute("QueueHardcore") == 0 and player.Character.root.Position.range)
assert(side.runtime.GetLoadout(player) == Arsenal.Presets[1])
side.wait(0.2)
side.action(player, "RangeConfigure", "Distance", "Far")
assert(player.rangeConfiguration[1] == "Distance" and player.rangeConfiguration[2] == "Far")
side.runtime.OnRangeShot(player, true)
assert(player.rangeHit == true)
local rangeSpawns = #player.spawns
side.wait(0.2)
side.action(player, "Range", "valid-practice-draft")
assert(side.runtime.GetLoadout(player) == Arsenal.Presets[3] and #player.spawns == rangeSpawns and player.rangeRefreshes == 1)
assert(player:GetAttribute("ClassId") == "class.assault", "practice draft changed the saved class selection")
side.wait(0.2)
side.action(player, "Class", Arsenal.Presets[2].id)
assert(side.runtime.GetLoadout(player) == Arsenal.Presets[2] and #player.spawns == rangeSpawns and player.rangeRefreshes == 2)
assert(player:GetAttribute("ClassId") == Arsenal.Presets[2].id and player:GetAttribute("ClassSelectionNotice") == "")
side.wait(0.2)
side.action(player, "ExitRange")
assert(not player:GetAttribute("InRange") and not player.Character.root.Position.range)
side.wait(0.2)
side.action(player, "CampaignStart", "M01", "Operator")
assert(side.runtime.GetMode(player) == "Campaign" and player.Character.root.Position.campaign)
local campaignSpawnCount = #player.spawns
side.wait(0.2)
side.action(player, "CampaignDifficulty", "Impossible", "M1-00")
assert(player:GetAttribute("CampaignDifficulty") == "Operator" and player:GetAttribute("CampaignPauseNotice") ~= "")
side.wait(0.2)
side.action(player, "CampaignDifficulty", "Veteran", "M1-00")
assert(player:GetAttribute("CampaignDifficulty") == "Veteran" and player:GetAttribute("CampaignPauseAction") == "CampaignDifficulty")
assert(#player.spawns == campaignSpawnCount, "difficulty change should not reload the player")
side.wait(0.2)
side.action(player, "CampaignRestart", "M1-01")
assert(player:GetAttribute("CampaignPauseNotice") ~= "" and not player.campaignRetries)
player:SetAttribute("CampaignPhase", "Ending")
side.wait(0.2)
side.action(player, "CampaignRestart", "M1-00")
assert(player:GetAttribute("CampaignPauseNotice") ~= "" and not player.campaignRetries)
player:SetAttribute("CampaignPhase", "Gameplay")
side.wait(0.2)
side.action(player, "CampaignRestart", "M1-00")
assert(player:GetAttribute("CampaignPauseAction") == "CampaignRestart" and player:GetAttribute("CampaignPauseNotice") == "")
assert(player.campaignRetries == 1 and #player.spawns == campaignSpawnCount + 1 and player.Character.root.Position.campaign)
side.wait(0.2)
side.action(player, "ZombiesStart", "quarantine_zero")
assert(side.runtime.GetMode(player) == "Campaign", "Zombies replaced an active Campaign")
side.wait(0.16)
side.action(player, "Class", Arsenal.Presets[1].id)
assert(player:GetAttribute("ClassId") == Arsenal.Presets[2].id and player:GetAttribute("ClassSelectionNotice") ~= "")
side.die(player)
side.wait(3.05)
assert(player.campaignRetries == 2 and player.Character.root.Position.campaign, "Campaign death did not restore checkpoint")
side.action(player, "CampaignLeave")
assert(side.runtime.GetMode(player) == "Standard" and not player.Character.root.Position.campaign)
side.wait(0.2)
side.action(player, "ZombiesStart", "quarantine_zero")
assert(side.runtime.GetMode(player) == "Zombies" and player.Character.root.Position.zombies)
side.wait(0.16)
side.action(player, "Class", Arsenal.Presets[1].id)
assert(player:GetAttribute("ClassId") == Arsenal.Presets[2].id and player:GetAttribute("ClassSelectionNotice") ~= "")
local zombieSpawnCount = #player.spawns
side.die(player)
side.wait(3.05)
assert(player.zombiesDied and #player.spawns == zombieSpawnCount, "multiplayer death timer overrode Zombies lifecycle")
side.action(player, "ZombiesLeave")
assert(side.runtime.GetMode(player) == "Standard" and not player.Character.root.Position.zombies)

local squad = newRuntime()
local leader = squad.add(31)
local loading = squad.add(32, "Loading")
local teammate = squad.add(33)
local fourth = squad.add(34)
local outsider = squad.add(35)
local roster = { leader, loading, teammate, fourth }
squad.group(roster)
assert(squad.state:GetAttribute("ZombiesCoopAvailable"))
squad.action(teammate, "ZombiesCoopStart", "quarantine_zero")
assert(not teammate.Character.root.Position.zombies and teammate:GetAttribute("ZombiesNotice") ~= "")
squad.action(leader, "ZombiesCoopStart", "quarantine_zero")
assert(not leader.Character.root.Position.zombies and leader:GetAttribute("ZombiesNotice") ~= "")
loading:SetAttribute("ProfileStatus", "Ready")
squad.wait(0.2)
squad.action(leader, "Queue", "Standard")
assert(squad.state:GetAttribute("QueueStandard") == 4)
squad.wait(0.2)
squad.action(leader, "ZombiesCoopStart", "quarantine_zero")
assert(squad.state:GetAttribute("QueueStandard") == 0)
for _, member in roster do
	assert(squad.runtime.GetMode(member) == "Zombies" and member.Character.root.Position.zombies)
end
assert(not outsider.Character.root.Position.zombies)
squad.action(teammate, "ZombiesLeave")
assert(squad.runtime.GetMode(teammate) == "Standard" and squad.runtime.GetMode(leader) == "Zombies")
squad.remove(fourth)
local returning = squad.add(34, "Loading")
assert(squad.runtime.GetMode(returning) == "Standard")
returning:SetAttribute("ProfileStatus", "Ready")
squad.wait(0.2)
assert(squad.runtime.GetMode(returning) == "Zombies" and returning.Character.root.Position.zombies)

squad.action(outsider, "Queue", "Standard")
squad.action(leader, "ZombiesInvite", outsider.UserId)
assert(outsider:GetAttribute("ZombiesInviteId") == nil)
squad.wait(0.2)
squad.action(outsider, "Leave")
squad.action(leader, "ZombiesInvite", outsider.UserId)
local invite = outsider:GetAttribute("ZombiesInviteId")
assert(invite == "invite-35")
local outsiderSpawns = #outsider.spawns
squad.wait(0.2)
squad.action(outsider, "ZombiesAcceptInvite", "unrelated-invite")
assert(squad.runtime.GetMode(outsider) == "Standard" and #outsider.spawns == outsiderSpawns)
squad.wait(0.2)
squad.action(outsider, "ZombiesDeclineInvite", invite)
assert(outsider:GetAttribute("ZombiesInviteId") == nil)
squad.action(leader, "ZombiesInvite", outsider.UserId)
squad.wait(0.2)
squad.action(outsider, "ZombiesQueue", "dead_freight")
assert(squad.state:GetAttribute("ZombiesPublicQueueCount") == 1)
squad.wait(0.2)
squad.action(outsider, "ZombiesAcceptInvite", invite)
assert(squad.state:GetAttribute("ZombiesPublicQueueCount") == 0)
assert(squad.runtime.GetMode(outsider) == "Zombies" and outsider.Character.root.Position.zombies)
assert(#outsider.spawns == outsiderSpawns + 1)
squad.wait(0.2)
squad.action(outsider, "ZombiesAcceptInvite", invite)
assert(#outsider.spawns == outsiderSpawns + 1, "replayed invite spawned an extra character")

local oversized = newRuntime()
local five = {}
for id = 41, 45 do
	table.insert(five, oversized.add(id))
end
oversized.group(five)
oversized.action(five[1], "ZombiesCoopStart", "quarantine_zero")
assert(oversized.runtime.GetMode(five[1]) == "Standard" and five[1]:GetAttribute("ZombiesNotice") ~= "")


local public = newRuntime()
local firstPublic, secondPublic, unready = public.add(51), public.add(52), public.add(53, "Loading")
assert(public.state:GetAttribute("ZombiesPublicQueueAvailable"))
assert(public.state:GetAttribute("ZombiesPublicQueueCount") == 0)
public.action(unready, "ZombiesQueue", "dead_freight")
assert(unready:GetAttribute("ZombiesQueueMap") == "" and unready:GetAttribute("ZombiesQueueNotice") ~= "")
public.action(firstPublic, "ZombiesQueue", "missing")
assert(public.state:GetAttribute("ZombiesPublicQueueCount") == 0)
public.wait(0.2)
firstPublic.reservedZombiesSeat = true
public.action(firstPublic, "ZombiesQueue", "dead_freight")
assert(firstPublic:GetAttribute("ZombiesQueueMap") == "")
firstPublic.reservedZombiesSeat = nil
public.wait(0.2)
public.action(firstPublic, "ZombiesQueue", "dead_freight")
assert(firstPublic:GetAttribute("ZombiesQueueCount") == 1 and firstPublic:GetAttribute("ZombiesQueueStartsAt") == 0)
public.wait(13)
assert(#public.zombieStarts == 0, "public queue launched a solo zombie match")
public.action(secondPublic, "ZombiesQueue", "silent_ridge")
local firstDeadline = public.now() + 12
assert(firstPublic:GetAttribute("ZombiesQueueStartsAt") == firstDeadline)
assert(public.state:GetAttribute("ZombiesPublicQueueStartsAt") == firstDeadline)
public.wait(0.3)
public.action(firstPublic, "ZombiesQueue", "quarantine_zero")
assert(firstPublic:GetAttribute("ZombiesQueueMap") == "quarantine_zero")
assert(firstPublic:GetAttribute("ZombiesQueueStartsAt") == firstDeadline and public.state:GetAttribute("ZombiesPublicQueueCount") == 2)
public.action(secondPublic, "ZombiesCancelQueue")
assert(secondPublic:GetAttribute("ZombiesQueueMap") == "" and secondPublic:GetAttribute("ZombiesQueueNotice") ~= "")
assert(firstPublic:GetAttribute("ZombiesQueueStartsAt") == 0 and public.state:GetAttribute("ZombiesPublicQueueCount") == 1)
public.wait(0.3)
public.action(secondPublic, "ZombiesQueue", "silent_ridge")
local freshDeadline = public.now() + 12
assert(firstPublic:GetAttribute("ZombiesQueueStartsAt") == freshDeadline and freshDeadline > firstDeadline)
public.wait(11.95)
assert(#public.zombieStarts == 0, "a pair launched before the twelve-second fill window")
public.wait(0.4)
local pair = public.zombieStarts[1]
assert(pair and #pair.roster == 2 and pair.roster[1] == firstPublic and pair.roster[2] == secondPublic)
assert(pair.map == "quarantine_zero", "changing preference must keep the oldest tie-break position")
assert(public.state:GetAttribute("ZombiesPublicQueueCount") == 0)
assert(firstPublic:GetAttribute("ZombiesQueueMap") == "" and #firstPublic.spawns == 2 and firstPublic.Character.root.Position.zombies)
assert(secondPublic:GetAttribute("ZombiesQueueMap") == "" and #secondPublic.spawns == 2 and secondPublic.Character.root.Position.zombies)
assert(not unready.Character.root.Position.zombies)

local full = newRuntime()
local publicRoster = {}
for id = 1, 6 do
	publicRoster[id] = full.add(id)
end
full.group({ publicRoster[1], publicRoster[6] })
for _, preference in { "dead_freight", "silent_ridge", "silent_ridge", "quarantine_zero", "dead_freight" } do
	local index = (full.state:GetAttribute("ZombiesPublicQueueCount") or 0) + 1
	full.action(publicRoster[index], "ZombiesQueue", preference)
end
full.wait(0.3)
local quartet = full.zombieStarts[1]
assert(quartet and quartet.map == "silent_ridge", "public map vote did not follow plurality")
assert(#quartet.roster == 4 and quartet.roster[1] == publicRoster[1] and quartet.roster[4] == publicRoster[4])
assert(not publicRoster[5].Character.root.Position.zombies and publicRoster[5]:GetAttribute("ZombiesQueueCount") == 1)
assert(not publicRoster[6].Character.root.Position.zombies and publicRoster[6]:GetAttribute("ZombiesQueueMap") == "",
	"individual opt-in silently grouped social party members")
assert(full.state:GetAttribute("ZombiesPublicQueueStartsAt") == 0)
full.remove(publicRoster[5])
assert(full.state:GetAttribute("ZombiesPublicQueueCount") == 0)

local switching = newRuntime()
local switcher, partner = switching.add(61), switching.add(62)
switching.action(switcher, "ZombiesQueue", "dead_freight")
switching.wait(0.2)
switching.action(switcher, "CampaignStart", "missing", "Operator")
assert(switcher:GetAttribute("ZombiesQueueMap") == "dead_freight")
switching.wait(0.2)
switching.action(switcher, "CampaignStart", "M01", "Operator")
assert(switcher:GetAttribute("ZombiesQueueMap") == "" and switcher.Character.root.Position.campaign)
switching.wait(0.2)
switching.action(switcher, "CampaignLeave")
switching.wait(0.2)
switching.action(switcher, "ZombiesQueue", "dead_freight")
switching.wait(0.2)
switching.action(switcher, "Range")
assert(switcher:GetAttribute("ZombiesQueueMap") == "" and switcher.Character.root.Position.range)
switching.wait(0.2)
switching.action(switcher, "ExitRange")
switching.wait(0.2)
switching.action(switcher, "ZombiesQueue", "dead_freight")
switching.wait(0.2)
switcher.failZombiesSolo = true
switching.action(switcher, "ZombiesStart", "quarantine_zero")
assert(switcher:GetAttribute("ZombiesQueueMap") == "dead_freight")
switching.wait(0.2)
switcher.failZombiesSolo = nil
switching.action(switcher, "ZombiesStart", "quarantine_zero")
assert(switcher:GetAttribute("ZombiesQueueMap") == "" and switcher.Character.root.Position.zombies)
switching.wait(0.2)
switching.action(switcher, "ZombiesLeave")
switching.wait(0.2)
switching.action(switcher, "ZombiesQueue", "silent_ridge")
switching.action(partner, "ZombiesQueue", "dead_freight")
switching.group({ switcher, partner })
switching.wait(0.2)
switching.action(partner, "ZombiesCoopStart", "quarantine_zero")
assert(switching.state:GetAttribute("ZombiesPublicQueueCount") == 2)
switching.action(switcher, "ZombiesCoopStart", "quarantine_zero")
assert(switching.state:GetAttribute("ZombiesPublicQueueCount") == 0)
assert(switcher.Character.root.Position.zombies and partner.Character.root.Position.zombies)
switching.wait(0.2)
switching.action(switcher, "ZombiesLeave")
switching.action(partner, "ZombiesLeave")
switching.wait(0.2)
switching.action(switcher, "ZombiesQueue", "silent_ridge")
switching.action(partner, "ZombiesQueue", "dead_freight")
switching.wait(0.2)
switching.action(switcher, "Queue", "Standard")
assert(switching.state:GetAttribute("ZombiesPublicQueueCount") == 0 and switching.state:GetAttribute("QueueStandard") == 2)
switching.wait(0.2)
switching.action(switcher, "ZombiesQueue", "dead_freight")
assert(switcher:GetAttribute("ZombiesQueueMap") == "" and switching.state:GetAttribute("QueueStandard") == 2,
	"public queue must not split or cancel an existing TDM party")
switching.wait(0.2)
switching.action(switcher, "Leave")
switching.wait(0.2)
switching.action(switcher, "ZombiesQueue", "dead_freight")
switcher:SetAttribute("ProfileStatus", "Loading")
switching.wait(0.3)
assert(switching.state:GetAttribute("ZombiesPublicQueueCount") == 0 and switcher:GetAttribute("ZombiesQueueMap") == "")

local retry = newRuntime()
local retryRoster = { retry.add(71), retry.add(72), retry.add(73) }
retry.failZombiesStarts(1)
retry.action(retryRoster[1], "ZombiesQueue", "dead_freight")
retry.action(retryRoster[2], "ZombiesQueue", "silent_ridge")
retry.action(retryRoster[3], "ZombiesQueue", "silent_ridge")
local retryOriginal = retry.state:GetAttribute("ZombiesPublicQueueStartsAt")
retry.wait(12.3)
assert(#retry.zombieStarts == 0 and retry.state:GetAttribute("ZombiesPublicQueueCount") == 3)
assert(retryRoster[1]:GetAttribute("ZombiesQueueNotice"):find("retrying"))
assert(retry.state:GetAttribute("ZombiesPublicQueueStartsAt") >= retryOriginal + 5)
retry.wait(5.1)
assert(#retry.zombieStarts == 1 and retry.zombieStarts[1].map == "silent_ridge" and #retry.zombieStarts[1].roster == 3)

local parallel = newRuntime()
for id = 1, 10 do
	parallel.action(parallel.add(id), "Queue", "Standard")
end
parallel.await("Loading", 10)
parallel.acknowledge()
parallel.await("Active", 12)
local visitingA, visitingB = parallel.add(81), parallel.add(82)
parallel.action(visitingA, "ZombiesQueue", "quarantine_zero")
parallel.action(visitingB, "ZombiesQueue", "dead_freight")
parallel.wait(12.3)
parallel.phase("Active")
assert(#parallel.zombieStarts == 1 and visitingA.Character.root.Position.zombies and visitingB.Character.root.Position.zombies,
	"active Team Deathmatch must not block the simultaneous public Zombies queue")

local crossFixture = newRuntime()
local crossover = crossFixture.add(91)
assert(crossFixture.state:GetAttribute("ZombiesCrossQueueAvailable"))
crossFixture.action(crossover, "ZombiesQueue", "dead_freight")
crossFixture.wait(0.2)
crossFixture.action(crossover, "ZombiesCrossQueue", "missing")
assert(crossover:GetAttribute("ZombiesQueueMap") == "dead_freight")
crossFixture.wait(0.2)
crossFixture.action(crossover, "ZombiesCrossQueue", "silent_ridge")
assert(crossover:GetAttribute("ZombiesQueueMap") == "" and crossover:GetAttribute("ZombiesCrossQueueStatus") == "Waiting")
crossFixture.wait(0.2)
crossFixture.action(crossover, "ZombiesQueue", "dead_freight")
assert(crossover:GetAttribute("ZombiesQueueMap") == "dead_freight" and crossover:GetAttribute("ZombiesCrossQueueStatus") == "")
crossFixture.wait(0.2)
crossFixture.action(crossover, "ZombiesCrossQueue", "silent_ridge")
crossFixture.wait(0.2)
crossFixture.action(crossover, "Range")
assert(crossover:GetAttribute("ZombiesCrossQueueStatus") == "" and crossover.Character.root.Position.range)

local reconnectFixture = newRuntime()
local returningZombies = reconnectFixture.add(101)
local originalOffer = "00000000-0000-4000-8000-000000000001"
local wrongOffer = "00000000-0000-4000-8000-000000000002"
reconnectFixture.action(returningZombies, "ZombiesCrossQueue", "dead_freight")
assert(returningZombies:GetAttribute("ZombiesCrossQueueStatus") == "Waiting")
returningZombies.mockReconnectOffer = originalOffer
reconnectFixture.wait(0.2)
reconnectFixture.action(returningZombies, "ZombiesCrossReconnect", wrongOffer)
assert(returningZombies:GetAttribute("ZombiesCrossQueueStatus") == "Waiting" and returningZombies.mockReconnectOffer == originalOffer)
reconnectFixture.wait(0.2)
reconnectFixture.action(returningZombies, "ZombiesCrossDeclineReconnect", originalOffer)
assert(returningZombies.mockReconnectOffer == nil and returningZombies:GetAttribute("ZombiesCrossQueueStatus") == "Waiting")
returningZombies.mockReconnectOffer = originalOffer
reconnectFixture.wait(0.2)
reconnectFixture.action(returningZombies, "ZombiesCrossReconnect", originalOffer)
assert(returningZombies:GetAttribute("ZombiesCrossQueueStatus") == "Joining" and returningZombies.mockReconnectBusy)
reconnectFixture.wait(0.2)
reconnectFixture.action(returningZombies, "Range")
assert(not returningZombies:GetAttribute("InRange") and #returningZombies.spawns == 1)

print("Passed Match lifecycle, independent public Zombies matchmaking, map preference, group timers, cancellation, retry, and activity isolation")
