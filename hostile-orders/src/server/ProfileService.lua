local DataStoreService = game:GetService("DataStoreService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TextService = game:GetService("TextService")

local shared = ReplicatedStorage:WaitForChild("HostileOrders")
local Arsenal = require(shared:WaitForChild("Arsenal"))
local Progression = require(shared:WaitForChild("Progression"))
local SettingsRules = require(shared:WaitForChild("SettingsRules"))
local CamouflageCatalog = require(shared:WaitForChild("CamouflageCatalog"))

local ProfileService = {}
local store = not RunService:IsStudio() and DataStoreService:GetDataStore("HostileOrdersPlayerProfiles_v1") or nil
local leaseDuration = 120
local autosaveInterval = 40
local settingsSaveDelay = 3
local sessions = {}
local retries = {}
local closing = false

local function deepCopy(value)
	if type(value) ~= "table" then
		return value
	end
	local copy = {}
	for key, entry in pairs(value) do
		copy[key] = deepCopy(entry)
	end
	return copy
end

local function keyFor(player)
	return "player:" .. tostring(player.UserId)
end

local function syncAttributes(player, profile)
	player:SetAttribute("Rank", profile.playerRank)
	player:SetAttribute("RankXP", profile.rankXP)
	player:SetAttribute("Prestige", profile.prestige)
	player:SetAttribute("HostileOrdersRank", profile.playerRank)
	player:SetAttribute("HostileOrdersRankXP", profile.rankXP)
	player:SetAttribute("HostileOrdersPrestige", profile.prestige)
end

local function setStatus(player, status, message)
	player:SetAttribute("ProfileStatus", status)
	player:SetAttribute("HostileOrdersProfileStatus", message or status)
end

local function loadStoredProfile(player, session)
	local unavailable
	local ok, saved = pcall(function()
		return store:UpdateAsync(keyFor(player), function(current)
			local currentProfile
			if current ~= nil then
				if type(current) ~= "table" or current.profile == nil then
					unavailable = "The saved profile could not be read."
					return nil
				end
				local lease = current.lease
				if type(lease) == "table" and type(lease.expiresAt) == "number"
					and lease.expiresAt > os.time() and lease.owner ~= session.owner then
					unavailable = "Your profile is still active in another session."
					return nil
				end
				currentProfile = deepCopy(current.profile)
			end
			local profile, message = Progression.reconcile(currentProfile)
			if not profile then
				unavailable = message
				return nil
			end
			unavailable = nil
			return { profile = profile, lease = { owner = session.owner, expiresAt = os.time() + leaseDuration } }
		end)
	end)
	if not ok then
		warn("[Hostile Orders] Profile datastore load failed for user " .. player.UserId)
		return nil, "Progress could not be loaded. Retrying."
	end
	return saved and deepCopy(saved.profile), unavailable
end

function ProfileService.load(player)
	if closing or player.Parent ~= Players then
		return nil
	end
	if sessions[player] then
		return sessions[player].profile
	end
	retries[player] = nil
	local session = { owner = HttpService:GenerateGUID(false), revision = 0, savedRevision = 0 }
	sessions[player] = session
	setStatus(player, "Loading")

	local profile, message
	if store then
		profile, message = loadStoredProfile(player, session)
	else
		profile = Progression.reconcile(nil)
	end
	if not profile then
		sessions[player] = nil
		if not closing and player.Parent == Players then
			retries[player] = true
			setStatus(player, "Unavailable", message or "Progress could not be loaded. Retrying.")
			task.delay(12, function()
				if retries[player] then
					ProfileService.load(player)
				end
			end)
		end
		return nil
	end

	session.profile = profile
	if closing or session.leaving or player.Parent ~= Players then
		ProfileService.unload(player)
	else
		syncAttributes(player, profile)
		setStatus(player, "Ready", not store and "Studio test profile" or nil)
	end
	return profile
end

local function writeSnapshot(player, session, release)
	if not store then
		session.savedRevision = session.revision
		return true
	end
	if session.saving then
		return false, "Pending save."
	end
	if session.lostLease then
		return false, "Session expired."
	end

	session.saving = true
	local revision = session.revision
	local snapshot = deepCopy(session.profile)
	local lostLease = false
	local ok, saved = pcall(function()
		return store:UpdateAsync(keyFor(player), function(current)
			local lease = type(current) == "table" and current.lease
			if type(lease) ~= "table" or lease.owner ~= session.owner then
				lostLease = true
				return nil
			end
			lostLease = false
			local record = { profile = snapshot }
			if not release then
				record.lease = { owner = session.owner, expiresAt = os.time() + leaseDuration }
			end
			return record
		end)
	end)
	session.saving = false
	if not ok or not saved then
		if lostLease then
			session.lostLease = true
		end
		if player.Parent == Players then
			setStatus(player, lostLease and "Unavailable" or "SavePending", lostLease and "Session expired." or "Save pending.")
		end
		if not ok then
			warn("[Hostile Orders] Profile datastore save failed for user " .. player.UserId)
		end
		return false, lostLease and "Session expired." or "Save pending."
	end

	session.savedRevision = revision
	if not release and player.Parent == Players then
		setStatus(player, "Ready")
	end
	return true
end

function ProfileService.get(player)
	local session = sessions[player]
	if session and not session.leaving and not session.lostLease then
		return session.profile
	end
	return nil
end

function ProfileService.save(player)
	local session = sessions[player]
	if not session or not session.profile or session.leaving then
		return false, "Progress is not available."
	end
	return writeSnapshot(player, session, false)
end

function ProfileService.unload(player)
	retries[player] = nil
	local session = sessions[player]
	if not session or session.releasing then
		return
	end
	session.leaving = true
	if not session.profile then
		return
	end
	session.releasing = true
	for attempt = 1, 6 do
		if writeSnapshot(player, session, true) or session.lostLease then
			break
		end
		if attempt < 6 then
			task.wait(attempt * 0.5)
		end
	end
	sessions[player] = nil
end

local function markChanged(player, session)
	session.revision += 1
	syncAttributes(player, session.profile)
end

function ProfileService.awardMatch(player, matchId, awards)
	local profile = ProfileService.get(player)
	if not profile then
		return false, "Progress is not available."
	end
	local ok, result = Progression.awardMatch(profile, matchId, awards, os.time())
	if ok then
		local session = sessions[player]
		markChanged(player, session)
		local revisions = session.matchRewardRevisions or {}
		session.matchRewardRevisions = revisions
		for id, revision in pairs(revisions) do
			if revision <= session.savedRevision or not profile.matchReceipts[id] then
				revisions[id] = nil
			end
		end
		revisions[matchId] = session.revision
		task.defer(ProfileService.save, player)
	end
	return ok, result
end

function ProfileService.getMatchRewardStatus(player, matchId)
	local profile = ProfileService.get(player)
	if not profile or not profile.matchReceipts[matchId] then
		return "unavailable"
	elseif not store then
		return "session"
	end
	local session = sessions[player]
	local revision = session.matchRewardRevisions and session.matchRewardRevisions[matchId]
	return if revision and revision > session.savedRevision then "pending" else "saved"
end

function ProfileService.awardZombies(player, rewardId, event)
	local profile = ProfileService.get(player)
	if not profile then
		return false, "unavailable"
	end
	local ok, status = Progression.awardZombies(profile, rewardId, event, os.time())
	if ok then
		markChanged(player, sessions[player])
		task.defer(ProfileService.save, player)
	end
	return ok, status
end

function ProfileService.claimChallenge(player, id)
	local profile = ProfileService.get(player)
	if not profile then
		return false, "Progress is not available."
	end
	local ok, result = Progression.claimChallenge(profile, id, os.time())
	if ok then
		markChanged(player, sessions[player])
		task.defer(ProfileService.save, player)
	end
	return ok, result
end

function ProfileService.prestige(player)
	local profile = ProfileService.get(player)
	if not profile then
		return false, "Progress is not available."
	end
	local ok, result = Progression.prestige(profile)
	if ok then
		markChanged(player, sessions[player])
		task.defer(ProfileService.save, player)
	end
	return ok, result
end

function ProfileService.getCampaignProgress(player)
	local profile = ProfileService.get(player)
	return profile and deepCopy(profile.campaignProgress)
end

function ProfileService.saveCampaignProgress(player, progress)
	local profile = ProfileService.get(player)
	if not profile or type(progress) ~= "table" or progress.version ~= 1 then
		return false, "Campaign progress is unavailable."
	end
	profile.campaignProgress = deepCopy(progress)
	markChanged(player, sessions[player])
	task.defer(ProfileService.save, player)
	return true
end

function ProfileService.getOperator(player, factionId)
	return Progression.getOperator(ProfileService.get(player), factionId)
end

function ProfileService.selectOperator(player, factionId, operatorId)
	local profile = ProfileService.get(player)
	if not profile then
		return false, "Progress is not available."
	end
	if not Progression.selectOperator(profile, factionId, operatorId) then
		return false, "Choose an operator from this faction."
	end
	markChanged(player, sessions[player])
	task.defer(ProfileService.save, player)
	return true
end

function ProfileService.getWeaponCamouflage(player, weaponId)
	return CamouflageCatalog.equipped(ProfileService.get(player), weaponId)
end

function ProfileService.equipWeaponCamouflage(player, weaponId, camouflageId)
	local profile = ProfileService.get(player)
	if not profile then
		return false, "Progress is not available."
	end
	if not CamouflageCatalog.get(weaponId, camouflageId) then
		return false, "Choose a camouflage designed for this weapon."
	end
	if not CamouflageCatalog.canEquip(profile.ownedCosmetics, weaponId, camouflageId) then
		return false, "Earn this mastery camouflage before equipping it."
	end
	local selection = if camouflageId == CamouflageCatalog.DefaultId then nil else camouflageId
	if profile.equippedCosmetics[weaponId] ~= selection then
		profile.equippedCosmetics[weaponId] = selection
		markChanged(player, sessions[player])
		task.defer(ProfileService.save, player)
	end
	return true
end

function ProfileService.getSettings(player)
	local profile = ProfileService.get(player)
	if not profile then
		return nil, player:GetAttribute("HostileOrdersProfileStatus") or "Loading settings."
	end
	local session = sessions[player]
	return {
		settings = SettingsRules.reconcile(profile.settings),
		savePending = session.savedRevision < session.revision,
	}
end

function ProfileService.setSettings(player, patch)
	local profile = ProfileService.get(player)
	if not profile then
		return false, player:GetAttribute("HostileOrdersProfileStatus") or "Loading settings."
	end
	local settings, reason, changed = SettingsRules.apply(profile.settings, patch)
	if not settings then
		return false, reason
	end
	if changed then
		for key in pairs(patch) do
			profile.settings[key] = settings[key]
		end
		local session = sessions[player]
		session.revision += 1
		if not session.settingsSaveScheduled then
			session.settingsSaveScheduled = true
			task.delay(settingsSaveDelay, function()
				if sessions[player] == session then
					session.settingsSaveScheduled = false
					if session.savedRevision < session.revision then
						ProfileService.save(player)
					end
				end
			end)
		end
	end
	return true
end

function ProfileService.resetSettings(player)
	local snapshot, reason = ProfileService.getSettings(player)
	if not snapshot then
		return false, reason
	end
	local patch = table.clone(SettingsRules.Defaults)
	patch.touchOffsets = {}
	for name in pairs(snapshot.settings.touchOffsets) do
		patch.touchOffsets[name] = { x = 0, y = 0 }
	end
	return ProfileService.setSettings(player, patch)
end

function ProfileService.snapshot(player)
	local profile = ProfileService.get(player)
	if not profile then
		return nil, player:GetAttribute("HostileOrdersProfileStatus") or "Loading progress."
	end
	return {
		playerRank = profile.playerRank,
		rankXP = profile.rankXP,
		rankXPRequired = Progression.rankXPRequired(profile.playerRank),
		prestige = profile.prestige,
		unlockedIds = deepCopy(profile.unlockedIds),
		weaponProgressById = deepCopy(profile.weaponProgressById),
		masteryById = deepCopy(profile.masteryById),
		customLoadouts = deepCopy(profile.customLoadouts),
		selectedOperatorsByFaction = deepCopy(profile.selectedOperatorsByFaction),
		ownedCosmetics = deepCopy(profile.ownedCosmetics),
		equippedCosmetics = deepCopy(profile.equippedCosmetics),
		lifetimeStats = deepCopy(profile.lifetimeStats),
		zombiesRank = profile.zombiesRank,
		zombiesXP = profile.zombiesXP,
		zombiesRecords = deepCopy(profile.zombiesRecords),
		challenges = Progression.getChallenges(profile, os.time()),
		settings = SettingsRules.reconcile(profile.settings),
		savePending = sessions[player].savedRevision < sessions[player].revision,
	}
end

local function slotKey(slot)
	local numeric = tonumber(slot)
	if numeric and numeric % 1 == 0 and numeric >= 1 and numeric <= Progression.CustomClassCount then
		return tostring(numeric)
	end
	return nil
end

function ProfileService.getLoadout(player, classId, modeId)
	local preset = Arsenal.getPreset(classId)
	if preset then
		return preset
	end
	local slot = type(classId) == "string" and string.match(classId, "^class%.custom%.([1-5])$")
	local profile = slot and ProfileService.get(player)
	if profile and profile.unlockedIds["feature.custom-classes"] then
		local custom = profile.customLoadouts[slot]
		local loadout = Progression.validateLoadout(profile, custom or Arsenal.getPreset("class.assault"), modeId)
		if loadout then
			loadout.id = classId
			loadout.displayName = (custom and custom.displayName) or "Custom " .. slot
			return loadout
		end
	end
	return nil
end

function ProfileService.validatePracticeLoadout(player, supplied)
	local profile = ProfileService.get(player)
	if not profile or not profile.unlockedIds["feature.custom-classes"] then
		return nil, "Custom classes unlock at rank 5."
	end
	return Progression.validateLoadout(profile, supplied, "mode.tdm.standard")
end

local function filterName(player, name)
	if type(name) ~= "string" or name == "" then
		return nil
	end
	if #name > 64 or not utf8.len(name) then
		return nil, "Enter a shorter class name."
	end
	local ok, filtered = pcall(function()
		local result = TextService:FilterStringAsync(name, player.UserId, Enum.TextFilterContext.PrivateChat)
		return result:GetNonChatStringForUserAsync(player.UserId)
	end)
	if not ok then
		return nil, "The name filter is unavailable."
	end
	return filtered
end

function ProfileService.setCustomLoadout(player, slot, supplied)
	local profile = ProfileService.get(player)
	if not profile then
		return false, "Progress is not available."
	end
	if not profile.unlockedIds["feature.custom-classes"] then
		return false, "Custom classes unlock at rank 5."
	end
	local key = slotKey(slot)
	if not key then
		return false, "Choose a custom class slot from 1 to 5."
	end
	local loadout, invalid = Progression.validateLoadout(profile, supplied, "mode.tdm.standard")
	if not loadout then
		return false, invalid
	end
	local previous = profile.customLoadouts[key]
	if supplied.displayName and not (previous and supplied.displayName == previous.displayName) then
		local name, reason = filterName(player, supplied.displayName)
		if reason then
			return false, reason
		end
		loadout.displayName = name
	elseif previous then
		loadout.displayName = previous.displayName
	end
	if ProfileService.get(player) ~= profile or profile.customLoadouts[key] ~= previous then
		return false, "The class changed. Refresh it and try again."
	end
	profile.customLoadouts[key] = loadout
	markChanged(player, sessions[player])
	task.defer(ProfileService.save, player)
	return true
end

function ProfileService.resetCustomLoadout(player, slot)
	local profile = ProfileService.get(player)
	local key = slotKey(slot)
	if not profile or not profile.unlockedIds["feature.custom-classes"] or not key then
		return false, "Custom class is unavailable."
	end
	profile.customLoadouts[key] = nil
	markChanged(player, sessions[player])
	task.defer(ProfileService.save, player)
	return true
end

Players.PlayerAdded:Connect(function(player)
	task.spawn(ProfileService.load, player)
end)
Players.PlayerRemoving:Connect(ProfileService.unload)
for _, player in ipairs(Players:GetPlayers()) do
	task.spawn(ProfileService.load, player)
end

task.spawn(function()
	while not closing do
		task.wait(autosaveInterval)
		for player, session in pairs(sessions) do
			if session.profile and not session.leaving then
				task.spawn(ProfileService.save, player)
			end
		end
	end
end)

game:BindToClose(function()
	closing = true
	for player in pairs(sessions) do
		task.spawn(ProfileService.unload, player)
	end
	local deadline = os.clock() + 25
	while next(sessions) and os.clock() < deadline do
		task.wait(0.1)
	end
end)

return table.freeze(ProfileService)
