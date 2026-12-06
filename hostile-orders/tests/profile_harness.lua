-- A runner supplies the unmodified Roblox service source before this file.
local Arsenal = require("./Arsenal")
local Progression = require("./Progression")
local data = {}
local failure = false
local ownerCount = 0
local store = {}
function store:UpdateAsync(key, update)
	if failure then
		error("injected datastore failure")
	end
	local result = update(data[key])
	if result then
		data[key] = result
	end
	return result
end
local players = {}
players.PlayerAdded = { Connect = function() end }
players.PlayerRemoving = { Connect = function() end }
players.GetPlayers = function() return {} end
local shared = { WaitForChild = function(_, name) return name end }
local textService = {}
function textService:FilterStringAsync(text)
	return { GetNonChatStringForUserAsync = function() return "filtered " .. text end }
end
local services = {
	DataStoreService = { GetDataStore = function() return store end },
	HttpService = { GenerateGUID = function() ownerCount += 1; return "lease-" .. ownerCount end },
	Players = players,
	ReplicatedStorage = { WaitForChild = function() return shared end },
	RunService = { IsStudio = function() return false end },
	TextService = textService,
}
local game = {
	GetService = function(_, name) return assert(services[name], name) end,
	BindToClose = function() end,
}
local function server()
	local chunk = assert(loadstring(serviceSource))
	local deferred = {}
	local env = {
		game = game,
		require = function(module)
			return ({ Arsenal = Arsenal, Progression = Progression })[module]
		end,
		task = {
			spawn = function() end,
			delay = function() end,
			wait = function() end,
			defer = function(callback, ...)
				table.insert(deferred, { callback, ... })
			end,
		},
		Enum = { TextFilterContext = { PrivateChat = {} } },
		warn = function() end,
	}
	setmetatable(env, { __index = getfenv() })
	setfenv(chunk, env)
	return chunk(), deferred
end
local function player(id)
	local attributes = {}
	return {
		UserId = id,
		Parent = players,
		SetAttribute = function(_, key, value) attributes[key] = value end,
		GetAttribute = function(_, key) return attributes[key] end,
	}
end

local first, deferred = server()
local second = server()
local one = player(7)
local two = player(7)

assert(first.load(one))
assert(not second.load(two), "second server acquired an active lease")
assert(second.getLoadout(two, "class.custom.1") == nil, "locked class accepted")
local awardId = "recorded-match"
local event = { outcome = "win", kills = 20 }
assert(first.awardMatch(one, awardId, event))
assert(first.snapshot(one).savePending)
assert(not first.awardMatch(one, awardId, event), "duplicate recorded before save")
assert(#deferred == 1)
failure = true
assert(not first.save(one), "save failure returned success")
assert(first.snapshot(one).savePending, "failed write lost pending revision")
assert(data["player:7"].profile.lifetimeStats.kills == 0, "failed save mutated stored profile")
failure = false
assert(first.save(one))
assert(not first.snapshot(one).savePending, "successful write did not advance revision")
assert(data["player:7"].profile.lifetimeStats.kills == 20)
assert(first.snapshot(one).playerRank >= 5, "custom classes should have unlocked")
local preset = table.clone(Arsenal.getPreset("class.assault"))
preset.displayName = "practice"
assert(first.setCustomLoadout(one, "1", preset))
assert(first.getLoadout(one, "class.custom.1").displayName == "filtered practice")
first.unload(one)
assert(data["player:7"].lease == nil, "release failed to clear lease")
assert(second.load(two))
assert(second.getLoadout(two, "class.custom.1").displayName == "filtered practice")
assert(not second.awardMatch(two, awardId, event), "duplicate credited after reconnect")
assert(second.resetCustomLoadout(two, 1))
assert(second.getLoadout(two, "class.custom.1").displayName == "Custom 1")
local record = data["player:7"]
record.lease = { owner = "other-server", expiresAt = os.time() + 120 }
assert(not second.save(two), "old server overwrote a newer lease")
assert(second.snapshot(two) == nil, "server kept accepting changes after lease loss")

local legacyOwner = player(8)
data["player:8"] = { profile = { schemaVersion = 15 }, lease = nil }
assert(not first.load(legacyOwner), "future profile was overwritten")
assert(data["player:8"].profile.schemaVersion == 15)
local campaignPlayer = player(9)
assert(first.getOperator(campaignPlayer, "faction.harrow") == "operator.graves")
assert(first.load(campaignPlayer))
assert(first.selectOperator(campaignPlayer, "faction.harrow", "operator.slate"))
assert(not first.selectOperator(campaignPlayer, "faction.rookwell", "operator.slate"))
assert(first.snapshot(campaignPlayer).selectedOperatorsByFaction["faction.harrow"] == "operator.slate")
local campaign = { version = 1, unlockedMission = 2 }
assert(first.saveCampaignProgress(campaignPlayer, campaign))
campaign.unlockedMission = 999
assert(first.getCampaignProgress(campaignPlayer).unlockedMission == 2, "campaign save kept caller table")
assert(first.save(campaignPlayer))
assert(data["player:9"].profile.campaignProgress.unlockedMission == 2)
print("Passed Hostile Orders profile persistence assertions using a mocked DataStore")
