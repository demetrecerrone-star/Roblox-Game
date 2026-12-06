local ContentProvider = game:GetService("ContentProvider")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")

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

local function makeSound(key, parent)
	local clip = catalog.clips[key]
	local sound = Instance.new("Sound")
	sound.Name = "HostileOrders_" .. key
	sound.SoundId = "rbxassetid://" .. clip.id
	sound.Volume = clip.volume
	sound.Looped = clip.looped == true
	sound.SoundGroup = if clip.looped then music else effects
	sound.RollOffMode = Enum.RollOffMode.InverseTapered
	sound.RollOffMinDistance = 8
	sound.RollOffMaxDistance = 90
	sound.Parent = parent
	return sound
end

local localVoices = {}
local preload = {}
for key, clip in catalog.clips do
	if clip.granted then
		local sound = makeSound(key, SoundService)
		localVoices[key] = { cursor = 1, sound }
		table.insert(preload, sound)
	end
end
if #preload > 0 then
	task.spawn(function()
		pcall(function() ContentProvider:PreloadAsync(preload) end)
	end)
end

local function play(key, parent, voices)
	if not catalog.clips[key].granted then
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
		sound = makeSound(key, parent)
		pair[index] = sound
	end
	sound.TimePosition = 0
	sound:Play()
	pair.cursor = 3 - index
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
			emit(catalog.shotClip(character:GetAttribute("WeaponCategory")))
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

local function updateStaging()
	local staging = localVoices.staging and localVoices.staging[1]
	if not staging then
		return
	end
	if catalog.activity(player, matchState) == "Lobby" then
		if not staging.IsPlaying then
			staging:Play()
		end
	else
		staging:Stop()
	end
end

for _, attribute in { "InMatch", "InCampaign", "InRange", "ZombiesActive" } do
	player:GetAttributeChangedSignal(attribute):Connect(updateStaging)
end
updateStaging()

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
