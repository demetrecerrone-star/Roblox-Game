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
	sound.RollOffMinDistance = 8
	sound.RollOffMaxDistance = 90
	if clip.previewEnd then
		sound.PlaybackRegionsEnabled = true
		sound.PlaybackRegion = NumberRange.new(0, clip.previewEnd)
	end
	sound.Parent = parent
	return sound
end

local function playSound(sound)
	sound.TimePosition = 0
	sound:Play()
end

local localVoices = {}
local preload = {}
for key, clip in catalog.clips do
	if clip.granted then
		local sound = makeSound(key, clip, SoundService)
		localVoices[key] = { cursor = 1, sound }
		table.insert(preload, sound)
	end
end
local rangeShots = {}
for category, clip in catalog.rangeShots do
	local key = "range_" .. category
	local first = makeSound(key, clip, SoundService)
	local second = makeSound(key, clip, SoundService)
	rangeShots[category] = { cursor = 1, first, second }
	local function updateReadiness()
		player:SetAttribute("HORangePreviewReady_" .. category, first.IsLoaded or second.IsLoaded)
	end
	first.Loaded:Connect(updateReadiness)
	second.Loaded:Connect(updateReadiness)
	updateReadiness()
	table.insert(preload, first)
	table.insert(preload, second)
end
if #preload > 0 then
	task.spawn(function()
		pcall(function() ContentProvider:PreloadAsync(preload) end)
	end)
end

local function play(key, parent, voices)
	local clip = catalog.clips[key]
	if not clip.granted then
		return
	end
	local pair = voices[key]
	if not pair then
		pair = { cursor = 1 }
		voices[key] = pair
	end
	local index = pair.cursor
	local sound = pair[index]
	if not sound or sound.Parent ~= parent then
		sound = makeSound(key, clip, parent)
		pair[index] = sound
	end
	playSound(sound)
	pair.cursor = 3 - index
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
				return
			end
			local parent = if private then SoundService else character:FindFirstChild("HumanoidRootPart")
			if parent then
				play(key, parent, voices)
			end
		end
		local function listen(attribute, callback)
			table.insert(characterConnections, character:GetAttributeChangedSignal(attribute):Connect(callback))
		end
		listen("ShotPulse", function()
			local category = character:GetAttribute("WeaponCategory")
			local pair = rangeShots[category]
			if private and source.Character == character and pair and player:GetAttribute("HORangeOriginalShots") ~= true
				and catalog.activity(player, matchState) == "Range" then
				local index = pair.cursor
				if not pair[index].IsLoaded then
					index = 3 - index
				end
				local sound = pair[index]
				if sound.IsLoaded then
					playSound(sound)
					pair.cursor = 3 - index
					return
				end
			end
			emit(catalog.shotClip(category))
		end)
		listen("Reloading", function()
			if character:GetAttribute("Reloading") == true then
				emit("reload")
			end
		end)
		for _, attribute in { "EquipmentPulse", "MeleePulse" } do
			listen(attribute, function() emit("equipment") end)
		end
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

local function updateActivityAudio()
	local activity = catalog.activity(player, matchState)
	if activity ~= "Range" or player:GetAttribute("HORangeOriginalShots") == true then
		for _, pair in rangeShots do
			for _, sound in ipairs(pair) do
				if sound.IsPlaying then
					sound:Stop()
				end
			end
		end
	end
	local staging = localVoices.staging and localVoices.staging[1]
	if not staging then
		return
	end
	if activity == "Lobby" then
		if not staging.IsPlaying then
			staging:Play()
		end
	else
		staging:Stop()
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
	if player:GetAttribute("ZombiesActive") and (phase == "Wave" or phase == "Extraction") then
		play("round", SoundService, localVoices)
	end
end)
