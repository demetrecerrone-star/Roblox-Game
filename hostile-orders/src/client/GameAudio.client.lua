local ContentProvider = game:GetService("ContentProvider")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local Workspace = game:GetService("Workspace")

local player = Players.LocalPlayer
local shared = ReplicatedStorage:WaitForChild("HostileOrders")
local matchState = shared:WaitForChild("MatchState")
local catalog = require(shared:WaitForChild("AudioCatalog"))

local function soundGroup(name)
	local group = Instance.new("SoundGroup")
	group.Name = name
	group.Parent = SoundService
	return group
end

local effects = soundGroup("HostileOrdersEffects")
local music = soundGroup("HostileOrdersMusic")

local function volume(attribute)
	local value = player:GetAttribute(attribute)
	return if type(value) == "number" and value == value then math.clamp(value, 0, 1) else 1
end

local function updateMixer()
	local master = volume("HOMasterVolume")
	effects.Volume = master * volume("HOEffectsVolume")
	music.Volume = master * volume("HOMusicVolume")
end

for _, attribute in { "HOMasterVolume", "HOEffectsVolume", "HOMusicVolume" } do
	player:GetAttributeChangedSignal(attribute):Connect(updateMixer)
end
updateMixer()

local footstepMix = {}
local mixElapsed = 0
RunService.Heartbeat:Connect(function(delta)
	mixElapsed += delta
	if mixElapsed < 0.25 then
		return
	end
	mixElapsed = 0
	local heard = {}
	for _, source in Players:GetPlayers() do
		local character = source.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		local sound = root and root:FindFirstChild("Running")
		if not sound or not (sound:IsA("Sound") or sound:IsA("AudioPlayer")) then
			continue
		end
		heard[sound] = true
		local scale = effects.Volume * (if character:GetAttribute("perk.quiet-step") then 0.65 else 1)
		local prior = footstepMix[sound]
		local baseline = if prior and math.abs(sound.Volume - prior.applied) <= 0.001 then prior.baseline else sound.Volume
		local adjusted = baseline * scale
		if math.abs(sound.Volume - adjusted) > 0.001 then
			sound.Volume = adjusted
		end
		if scale == 1 then
			footstepMix[sound] = nil
		else
			footstepMix[sound] = { baseline = baseline, applied = adjusted }
		end
	end
	for sound, prior in footstepMix do
		if not heard[sound] then
			if sound.Parent and math.abs(sound.Volume - prior.applied) <= 0.001 then
				sound.Volume = prior.baseline
			end
			footstepMix[sound] = nil
		end
	end
end)

local function makeSound(key, clip, parent)
	local sound = Instance.new("Sound")
	sound.Name = "HostileOrders_" .. key
	sound.SoundId = "rbxassetid://" .. clip.id
	sound.Volume = clip.volume
	sound.Looped = clip.looped == true
	sound.SoundGroup = if clip.looped then music else effects
	sound.RollOffMode = Enum.RollOffMode.InverseTapered
	sound.RollOffMinDistance = clip.minDistance or 8
	sound.RollOffMaxDistance = clip.maxDistance or 90
	if clip.finish then
		sound.PlaybackRegionsEnabled = true
		sound.PlaybackRegion = NumberRange.new(clip.start or 0, clip.finish)
	end
	sound.Parent = parent
	return sound
end

local function playSound(sound, clip)
	sound.TimePosition = clip.start or 0
	sound:Play()
end

local localVoices = {}
local preload = {}
for key, clip in catalog.clips do
	if not clip.disabled then
		local first = makeSound(key, clip, SoundService)
		local second = if clip.looped or key == "growl" then nil else makeSound(key, clip, SoundService)
		localVoices[key] = { cursor = 1, first, second }
		table.insert(preload, first)
		if second then
			table.insert(preload, second)
		end
	end
end

for category, key in catalog.weaponShots do
	local pair = localVoices[key]
	local function updateReadiness()
		player:SetAttribute("HORangePreviewReady_" .. category, pair[1].IsLoaded or pair[2].IsLoaded)
	end
	pair[1].Loaded:Connect(updateReadiness)
	pair[2].Loaded:Connect(updateReadiness)
	updateReadiness()
end

task.spawn(function()
	pcall(function() ContentProvider:PreloadAsync(preload) end)
end)

local function canPlay(key)
	local pair = localVoices[key]
	return pair and (key == "shot" or pair[1].IsLoaded or (pair[2] and pair[2].IsLoaded))
end

local function play(key, parent, voices)
	if not canPlay(key) then
		return false
	end
	local pair = voices[key]
	if not pair then
		pair = { cursor = 1 }
		voices[key] = pair
	end
	local index = pair.cursor
	local clip = catalog.clips[key]
	if voices == localVoices and key ~= "shot" and not pair[index].IsLoaded then
		index = 3 - index
	end
	local sound = pair[index]
	if not sound or sound.Parent ~= parent then
		sound = makeSound(key, clip, parent)
		pair[index] = sound
	end
	playSound(sound, clip)
	pair.cursor = 3 - index
	return true
end

local decoys = {}
local function watchDecoy(source)
	if source.Name ~= "MatchDecoy" or not source:IsA("Model") or decoys[source] then
		return
	end
	local voices = {}
	local heard = -math.huge
	local function emit()
		local emitted = source:GetAttribute("DecoyReportAt")
		if type(emitted) ~= "number" or emitted <= heard then
			return
		end
		heard = emitted
		local activity, phase = catalog.activity(player, matchState)
		local age = Workspace:GetServerTimeNow() - emitted
		if activity == "Match" and phase == "Active" and age >= -0.10 and age < 0.60 and source.PrimaryPart then
			play("shot", source.PrimaryPart, voices)
		end
	end
	decoys[source] = source:GetAttributeChangedSignal("DecoyReportAt"):Connect(emit)
	emit()
end

local function watchEquipment(folder)
	if folder.Name ~= "HostileOrdersEquipment" or not folder:IsA("Folder") then
		return
	end
	folder.ChildAdded:Connect(watchDecoy)
	folder.ChildRemoved:Connect(function(source)
		if decoys[source] then
			decoys[source]:Disconnect()
			decoys[source] = nil
		end
	end)
	for _, source in folder:GetChildren() do
		watchDecoy(source)
	end
end

Workspace.ChildAdded:Connect(watchEquipment)
local equipment = Workspace:FindFirstChild("HostileOrdersEquipment")
if equipment then
	watchEquipment(equipment)
end

local function watchPlayer(source)
	local characterConnections = {}
	local function unbind()
		for _, connection in characterConnections do
			connection:Disconnect()
		end
		table.clear(characterConnections)
	end
	local function bind(character)
		unbind()
		local private = source == player
		local voices = if private then localVoices else {}
		local function emit(key)
			if source.Character ~= character or not catalog.canHear(player, source, matchState) then
				return false
			end
			local parent = if private then SoundService else character:FindFirstChild("HumanoidRootPart")
			return parent ~= nil and play(key, parent, voices)
		end
		local function listen(attribute, callback)
			table.insert(characterConnections, character:GetAttributeChangedSignal(attribute):Connect(callback))
		end
		listen("ShotPulse", function()
			local inRange = private and catalog.activity(player, matchState) == "Range"
			local key = catalog.weaponShots[character:GetAttribute("WeaponCategory")]
			if inRange and player:GetAttribute("HORangeOriginalShots") == true then
				emit("shot")
			elseif key and emit(key) then
				return
			elseif inRange or key == "shot_ar" or not emit("shot_ar") then
				emit("shot")
			end
		end)
		listen("Reloading", function()
			if character:GetAttribute("Reloading") == true then
				emit("reload")
			end
		end)
		listen("EquipmentPulse", function() emit("equipment") end)
		listen("MeleePulse", function() emit("melee") end)
		if private then
			for attribute, key in { HitPulse = "hit", EliminationPulse = "confirm" } do
				listen(attribute, function()
					local activity = catalog.activity(player, matchState)
					if activity ~= "Match" or matchState:GetAttribute("Mode") ~= "Hardcore" then
						emit(key)
					end
				end)
			end
		end
	end

	local added = source.CharacterAdded:Connect(bind)
	local removing = source.CharacterRemoving:Connect(unbind)
	if source.Character then
		bind(source.Character)
	end
	return function()
		unbind()
		added:Disconnect()
		removing:Disconnect()
	end
end

local observers = {}
local function observe(other)
	if not observers[other] then
		observers[other] = watchPlayer(other)
	end
end

Players.PlayerAdded:Connect(observe)
Players.PlayerRemoving:Connect(function(other)
	if observers[other] then
		observers[other]()
		observers[other] = nil
	end
end)
for _, other in Players:GetPlayers() do
	observe(other)
end

local infectedFolder, growl
local nextGrowlAt = 0
local lastGrowled = {}
local growlCooldown = 5

local function clearInfectedSound()
	if growl then
		growl:Destroy()
		growl = nil
	end
end

RunService.Heartbeat:Connect(function()
	local phase = player:GetAttribute("ZombiesPhase")
	if player:GetAttribute("ZombiesActive") ~= true or (phase ~= "Wave" and phase ~= "Extraction") then
		return
	end
	local now = Workspace:GetServerTimeNow()
	if now < nextGrowlAt or not canPlay("growl") then
		return
	end
	nextGrowlAt = now + 0.3
	local session = player:GetAttribute("ZombiesSessionId")
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not root or type(session) ~= "string" or session == "" then
		return
	end
	if not infectedFolder or not infectedFolder.Parent or infectedFolder.Parent:GetAttribute("ZombiesSessionId") ~= session then
		infectedFolder = nil
		for _, arena in Workspace:GetChildren() do
			if arena:GetAttribute("ZombiesSessionId") == session then
				infectedFolder = arena:FindFirstChild("Infected")
				break
			end
		end
	end
	if not infectedFolder then
		return
	end

	for model, playedAt in lastGrowled do
		if now - playedAt >= growlCooldown then
			lastGrowled[model] = nil
		end
	end
	local target, targetKind
	local closest = math.huge
	local radius = catalog.clips.growl.maxDistance - 5
	for _, model in infectedFolder:GetChildren() do
		local kind = model:GetAttribute("InfectedType")
		local emitter = if kind and model:IsA("Model") then model.PrimaryPart else nil
		if not emitter or (model:GetAttribute("Health") or 0) <= 0 or lastGrowled[model] then
			continue
		end
		local offset = emitter.Position - root.Position
		local distanceSquared = offset:Dot(offset)
		if distanceSquared < radius * radius and distanceSquared < closest then
			closest = distanceSquared
			target = model
			targetKind = kind
		end
	end
	if target then
		clearInfectedSound()
		local clip = catalog.clips.growl
		growl = makeSound("growl", clip, target.PrimaryPart)
		growl.PlaybackSpeed = if targetKind == "runner" or targetKind == "shrieker" then 1.12
			elseif targetKind == "containment_brute" or targetKind == "bulwark" then 0.82 else 1
		playSound(growl, clip)
		lastGrowled[target] = now
		nextGrowlAt = now + 1.55
	end
end)

local function stopLocalCue(key)
	for _, sound in ipairs(localVoices[key]) do
		if sound.IsPlaying then
			sound:Stop()
		end
	end
end

local function resetInfectedAudio()
	clearInfectedSound()
	infectedFolder = nil
	nextGrowlAt = 0
	table.clear(lastGrowled)
	stopLocalCue("wave")
	stopLocalCue("extraction")
end

player:GetAttributeChangedSignal("ZombiesSessionId"):Connect(resetInfectedAudio)

local previousActivity
local function updateActivityAudio()
	local activity = catalog.activity(player, matchState)
	if previousActivity and (activity ~= previousActivity
		or (activity == "Range" and player:GetAttribute("HORangeOriginalShots") == true)) then
		for _, key in catalog.weaponShots do
			stopLocalCue(key)
		end
	end
	if activity ~= "Zombies" then
		resetInfectedAudio()
	end
	previousActivity = activity
	local staging = localVoices.staging and localVoices.staging[1]
	if staging then
		if activity == "Lobby" then
			if not staging.IsPlaying then staging:Play() end
		else
			staging:Stop()
		end
	end
end

for _, attribute in { "InMatch", "InCampaign", "InRange", "ZombiesActive", "HORangeOriginalShots" } do
	player:GetAttributeChangedSignal(attribute):Connect(updateActivityAudio)
end
updateActivityAudio()

matchState:GetAttributeChangedSignal("Phase"):Connect(function()
	local activity, phase = catalog.activity(player, matchState)
	if activity == "Match" and (phase == "Active" or phase == "Results") then
		play("round", SoundService, localVoices)
	end
end)
player:GetAttributeChangedSignal("ZombiesPhase"):Connect(function()
	local phase = player:GetAttribute("ZombiesPhase")
	if phase ~= "Wave" and phase ~= "Extraction" then
		clearInfectedSound()
		return
	end
	if player:GetAttribute("ZombiesActive") == true then
		play(if phase == "Wave" then "wave" else "extraction", SoundService, localVoices)
	end
end)
