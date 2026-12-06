-- A runner supplies the unmodified Roblox service source before this file.
local Arsenal = require("./Arsenal")
local Progression = require("./Progression")
local SettingsRules = require("./SettingsRules")
local CamouflageCatalog = require("./CamouflageCatalog")
local data = {}
local failure = false
local studio = false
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
	RunService = { IsStudio = function() return studio end },
	TextService = textService,
}
local game = {
	GetService = function(_, name) return assert(services[name], name) end,
	BindToClose = function() end,
}
local function server()
	local chunk = assert(loadstring(serviceSource))
	local deferred = {}
	local delayed = {}
	local env = {
		game = game,
		require = function(module)
			return ({ Arsenal = Arsenal, Progression = Progression, SettingsRules = SettingsRules, CamouflageCatalog = CamouflageCatalog })[module]
		end,
		task = {
			spawn = function() end,
			delay = function(duration, callback)
				table.insert(delayed, { duration = duration, callback = callback })
			end,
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
	return chunk(), deferred, delayed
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

local first, deferred, delayed = server()
local second = server()
local one = player(7)
local two = player(7)

assert(first.load(one))
assert(not second.load(two), "second server acquired an active lease")
assert(second.getLoadout(two, "class.custom.1") == nil, "locked class accepted")
assert(first.validatePracticeLoadout(one, Arsenal.getPreset("class.assault")) == nil, "locked practice editing accepted")
local awardId = "recorded-match"
local event = { outcome = "win", kills = 20 }
assert(first.awardMatch(one, awardId, event))
assert(first.getMatchRewardStatus(one, awardId) == "pending", "unwritten receipt was reported saved")
assert(first.getMatchRewardStatus(one, "absent") == "unavailable")
assert(first.snapshot(one).savePending)
assert(not first.awardMatch(one, awardId, event), "duplicate recorded before save")
assert(#deferred == 1)
failure = true
assert(not first.save(one), "save failure returned success")
assert(first.getMatchRewardStatus(one, awardId) == "pending", "failed save changed receipt status")
assert(first.snapshot(one).savePending, "failed write lost pending revision")
assert(data["player:7"].profile.lifetimeStats.kills == 0, "failed save mutated stored profile")
failure = false
assert(first.save(one))
assert(first.getMatchRewardStatus(one, awardId) == "saved", "saved receipt status was not confirmed")
assert(not first.snapshot(one).savePending, "successful write did not advance revision")
assert(data["player:7"].profile.lifetimeStats.kills == 20)
assert(first.snapshot(one).playerRank >= 5, "custom classes should have unlocked")
local preset = table.clone(Arsenal.getPreset("class.assault"))
preset.displayName = "practice"
assert(first.validatePracticeLoadout(one, preset).primaryId == preset.primaryId)
assert(first.validatePracticeLoadout(one, { primaryId = "not-a-weapon" }) == nil)
assert(first.snapshot(one).customLoadouts["1"] == nil, "practice validation saved a temporary loadout")
assert(first.setCustomLoadout(one, "1", preset))
assert(first.getLoadout(one, "class.custom.1").displayName == "filtered practice")
first.unload(one)
assert(data["player:7"].lease == nil, "release failed to clear lease")
assert(second.load(two))
assert(second.getMatchRewardStatus(two, awardId) == "saved", "reloaded durable receipt was reported pending")
assert(second.getLoadout(two, "class.custom.1").displayName == "filtered practice")
assert(not second.awardMatch(two, awardId, event), "duplicate credited after reconnect")
assert(second.resetCustomLoadout(two, 1))
assert(second.getMatchRewardStatus(two, awardId) == "saved", "unrelated dirty mutation changed a saved receipt")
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

local settingsPlayer = player(10)
data["player:10"] = { profile = { schemaVersion = 1, playerRank = 19, settings = { archivedOption = true } } }
assert(first.load(settingsPlayer))
assert(first.getSettings(settingsPlayer).settings.fieldOfView == 75, "older profiles missed defaults")
assert(first.getSettings(settingsPlayer).settings.archivedOption == nil, "unrecognized setting was exposed")
local baselineDelays = #delayed
assert(first.setSettings(settingsPlayer, { fieldOfView = 90, reduceFlashes = false, touchOffsets = { fire = { x = 0.1, y = 0.2 } } }))
assert(first.setSettings(settingsPlayer, { subtitles = false, touchOffsets = { aim = { x = -0.2, y = 0 } } }))
assert(#delayed == baselineDelays + 1 and delayed[#delayed].duration == 3, "settings queued multiple writes")
assert(not first.setSettings(settingsPlayer, { fieldOfView = 85, touchOffsets = { aim = { x = 0, y = 100 } } }))
local snapshot = first.snapshot(settingsPlayer)
assert(snapshot.settings.fieldOfView == 90 and not snapshot.settings.reduceFlashes and not snapshot.settings.subtitles)
assert(snapshot.settings.touchOffsets.fire.x == 0.1 and snapshot.settings.touchOffsets.aim.x == -0.2)
snapshot.settings.touchOffsets.aim.x = 20
assert(first.getSettings(settingsPlayer).settings.touchOffsets.aim.x == -0.2, "settings snapshot exposed mutable state")
assert(first.getSettings(settingsPlayer).savePending and snapshot.playerRank == 19)
assert(data["player:10"].profile.settings.fieldOfView == nil, "settings persisted before coalesced write")
delayed[#delayed].callback()
assert(not first.getSettings(settingsPlayer).savePending and data["player:10"].profile.settings.fieldOfView == 90)
assert(data["player:10"].profile.settings.archivedOption == true, "unknown stored preference was overwritten")
assert(data["player:10"].profile.playerRank == 19, "settings altered rank data")
first.unload(settingsPlayer)
local returning = player(10)
assert(second.load(returning))
assert(second.getSettings(returning).settings.touchOffsets.aim.x == -0.2, "settings did not survive reconnect")
assert(second.resetSettings(returning))
second.unload(returning)
assert(data["player:10"].profile.settings.fieldOfView == 75 and next(data["player:10"].profile.settings.touchOffsets) == nil,
	"settings reset did not persist on unload")
assert(data["player:10"].profile.settings.archivedOption == true and data["player:10"].profile.playerRank == 19)

local artist = player(11)
local rifle = "weapon.ar.01"
local earnedCamo = "camouflage.bronze." .. rifle
local lockedCamo = "camouflage.gold." .. rifle
data["player:11"] = { profile = { schemaVersion = 1, ownedCosmetics = { [earnedCamo] = true } } }
assert(first.load(artist))
assert(not first.equipWeaponCamouflage(artist, rifle, lockedCamo))
assert(not first.equipWeaponCamouflage(artist, "weapon.ar.02", earnedCamo))
assert(first.equipWeaponCamouflage(artist, rifle, earnedCamo))
assert(first.getWeaponCamouflage(artist, rifle) == earnedCamo)
local camouflageView = first.snapshot(artist)
assert(camouflageView.equippedCosmetics[rifle] == earnedCamo and camouflageView.savePending)
camouflageView.equippedCosmetics[rifle] = lockedCamo
assert(first.getWeaponCamouflage(artist, rifle) == earnedCamo)
first.unload(artist)
local artistRejoin = player(11)
assert(second.load(artistRejoin))
assert(second.getWeaponCamouflage(artistRejoin, rifle) == earnedCamo)
assert(second.equipWeaponCamouflage(artistRejoin, rifle, CamouflageCatalog.DefaultId))
assert(second.getWeaponCamouflage(artistRejoin, rifle) == nil)
second.unload(artistRejoin)
assert(data["player:11"].profile.equippedCosmetics[rifle] == nil)
assert(data["player:11"].profile.ownedCosmetics[earnedCamo])
studio = true
local studioServer = server()
local localPlayer = player(99)
assert(studioServer.load(localPlayer))
assert(studioServer.awardMatch(localPlayer, "studio", event))
assert(studioServer.getMatchRewardStatus(localPlayer, "studio") == "session", "Studio XP displayed as durable")
assert(studioServer.save(localPlayer) and data["player:99"] == nil, "Studio receipt reached the live datastore")
print("Passed Hostile Orders profile persistence assertions using a mocked DataStore")
