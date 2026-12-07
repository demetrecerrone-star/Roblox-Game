local fs = require("@lune/fs")
local Roblox = require("@lune/roblox")
local catalog = require("../../src/shared/AudioCatalog")

local function signal()
	local listeners = {}
	return {
		Connect = function(_, callback)
			listeners[callback] = true
			return { Disconnect = function() listeners[callback] = nil end }
		end,
		Fire = function(_, ...)
			for callback in listeners do
				callback(...)
			end
		end,
	}
end

local function fixture(values)
	local events = {}
	return {
		GetAttribute = function(_, key) return values[key] end,
		SetAttribute = function(_, key, value)
			if value ~= values[key] then
				values[key] = value
				if events[key] then events[key]:Fire() end
			end
		end,
		GetAttributeChangedSignal = function(_, key)
			events[key] = events[key] or signal()
			return events[key]
		end,
	}
end

local function createCharacter()
	local character = fixture({ WeaponCategory = "ar" })
	local footstep = { Volume = 0.8, IsA = function(_, class) return class == "Sound" end }
	character.root = { FindFirstChild = function(_, name) return if name == "Running" then footstep else nil end }
	footstep.Parent = character.root
	character.FindFirstChild = function(self, name)
		assert(name == "HumanoidRootPart")
		return self.root
	end
	return character
end

local function createPlayer(values)
	local player = fixture(values)
	player.Character = createCharacter()
	player.CharacterAdded = signal()
	player.CharacterRemoving = signal()
	return player
end

local player = createPlayer({ HOMasterVolume = 0.50, HOEffectsVolume = 0.40 })
local remote = createPlayer({ InMatch = true })
local matchState = fixture({ Phase = "Waiting", Mode = "Standard" })
local world = { ChildAdded = signal(), Now = 100 }
function world:FindFirstChild() return nil end
function world:GetServerTimeNow() return self.Now end
local preloadedSounds = {}
local services = {
	Players = {
		LocalPlayer = player,
		PlayerAdded = signal(),
		PlayerRemoving = signal(),
		GetPlayers = function() return { player, remote } end,
	},
	ReplicatedStorage = {
		WaitForChild = function(_, name)
			assert(name == "HostileOrders")
			return { WaitForChild = function(_, child) return if child == "MatchState" then matchState else child end }
		end,
	},
	SoundService = {},
	Workspace = world,
	RunService = { Heartbeat = signal() },
	ContentProvider = { PreloadAsync = function(_, sounds) preloadedSounds = table.clone(sounds) end },
}

-- Simulate experience grants while keeping the production catalog's routing and IDs.
for _, clip in catalog.clips do
	clip.granted = true
end

local instances = {}
local played = {}
local scriptChunk = assert(loadstring(fs.readFile("src/client/GameAudio.client.lua")))
setfenv(scriptChunk, setmetatable({
	game = { GetService = function(_, name) return assert(services[name]) end },
	Enum = Roblox.Enum,
	NumberRange = Roblox.NumberRange,
	Instance = { new = function(class)
		local object = { ClassName = class, IsLoaded = false, Loaded = signal() }
		function object:Play()
			self.IsPlaying = true
			table.insert(played, self)
		end
		function object:Stop() self.IsPlaying = false end
		table.insert(instances, object)
		return object
	end },
	require = function(name) assert(name == "AudioCatalog") return catalog end,
	task = { spawn = function(callback) callback() end },
}, { __index = getfenv(scriptChunk) }))
scriptChunk()

local remaining = table.clone(catalog.clips)
local previews = {}
for _, sound in preloadedSounds do
	local key = sound.Name:match("^HostileOrders_(.+)$")
	local category = key:match("^range_(.+)$")
	if category then
		local clip = catalog.rangeShots[category]
		assert(clip and sound.SoundId == "rbxassetid://" .. clip.id)
		assert(sound.PlaybackRegionsEnabled and sound.PlaybackRegion.Min == 0)
		assert(math.abs(sound.PlaybackRegion.Max - clip.previewEnd) < 0.0001)
		previews[category] = previews[category] or {}
		table.insert(previews[category], sound)
		if category ~= "shotgun" then
			sound.IsLoaded = true
			sound.Loaded:Fire()
		end
	else
		local clip = remaining[key]
		assert(clip and sound.SoundId == "rbxassetid://" .. clip.id, "Unexpected asset in audio preload")
		remaining[key] = nil
	end
end
assert(next(remaining) == nil, "An audio cue missed the preload")
for category in catalog.rangeShots do
	assert(#previews[category] == 2, "Each preview should reuse exactly two voices")
	assert(player:GetAttribute("HORangePreviewReady_" .. category) == (category ~= "shotgun"))
end
assert(instances[1].Name == "HostileOrdersEffects" and math.abs(instances[1].Volume - 0.2) < 0.001)
assert(instances[2].Name == "HostileOrdersMusic" and instances[2].Volume == 0.5)
assert(#played == 1 and played[1].Name == "HostileOrders_staging" and played[1].Looped)
local openingMusic = played[1]
local runnerSound = player.Character.root:FindFirstChild("Running")
player.Character:SetAttribute("perk.quiet-step", true)
services.RunService.Heartbeat:Fire(0.3)
assert(math.abs(runnerSound.Volume - 0.8 * 0.20 * 0.65) < 0.001)
services.RunService.Heartbeat:Fire(0.3)
assert(math.abs(runnerSound.Volume - 0.8 * 0.20 * 0.65) < 0.001, "footstep volume compounded")
player:SetAttribute("InMatch", true)
assert(not openingMusic.IsPlaying)
remote.Character:SetAttribute("ShotPulse", 1)
assert(#played == 1)
matchState:SetAttribute("Phase", "Active")
assert(played[#played].Name == "HostileOrders_round")
remote.Character:SetAttribute("WeaponCategory", "shotgun")
for pulse = 2, 4 do remote.Character:SetAttribute("ShotPulse", pulse) end
assert(played[3].Name == "HostileOrders_heavy" and played[3].Parent == remote.Character.root)
assert(played[3] ~= played[4] and played[3] == played[5], "positional voices escaped their pool")
player.Character:SetAttribute("HitPulse", 1)
assert(played[6].Name == "HostileOrders_hit" and played[6].Parent == services.SoundService)
matchState:SetAttribute("Mode", "Hardcore")
player.Character:SetAttribute("HitPulse", 2)
player.Character:SetAttribute("EliminationPulse", 1)
assert(#played == 6, "Hardcore exposed hit feedback")
player:SetAttribute("HOMasterVolume", 0)
assert(instances[1].Volume == 0 and instances[2].Volume == 0)
services.RunService.Heartbeat:Fire(0.3)
assert(runnerSound.Volume == 0)
player.Character:SetAttribute("perk.quiet-step", nil)
player:SetAttribute("HOMasterVolume", 1)
player:SetAttribute("HOEffectsVolume", 1)
services.RunService.Heartbeat:Fire(0.3)
assert(math.abs(runnerSound.Volume - 0.8) < 0.001)
services.Players.PlayerRemoving:Fire(remote)
remote.Character:SetAttribute("ShotPulse", 5)
assert(#played == 6, "disconnected player still emitted audio")
player:SetAttribute("InMatch", false)
assert(#played == 7 and openingMusic.IsPlaying)

local markers = { Name = "HostileOrdersEquipment", ChildAdded = signal(), ChildRemoved = signal() }
function markers:IsA(name) return name == "Folder" end
function markers:GetChildren() return {} end
world.ChildAdded:Fire(markers)
local decoy = fixture({ DecoyReportPulse = 1, DecoyReportAt = world.Now })
decoy.Name = "MatchDecoy"
decoy.PrimaryPart = {}
function decoy:IsA(name) return name == "Model" end
markers.ChildAdded:Fire(decoy)
assert(#played == 7, "A decoy leaked audio into the lobby.")
player:SetAttribute("InMatch", true)
world.Now += 0.02
decoy:SetAttribute("DecoyReportAt", world.Now)
assert(#played == 8 and played[8].Name == "HostileOrders_shot" and played[8].Parent == decoy.PrimaryPart)
assert(played[8].SoundGroup == instances[1], "Decoy output bypassed the effects mixer.")
world.Now += 1
decoy:SetAttribute("DecoyReportAt", world.Now - 0.75)
assert(#played == 8, "An already expired report replayed.")
catalog.clips.shot.granted = false
decoy:SetAttribute("DecoyReportAt", world.Now)
assert(#played == 8, "An ungranted decoy clip played.")
catalog.clips.shot.granted = true
player:SetAttribute("InRange", true)
world.Now += 0.08
decoy:SetAttribute("DecoyReportAt", world.Now)
assert(#played == 8, "A decoy leaked audio into practice.")
player:SetAttribute("InRange", false)
markers.ChildRemoved:Fire(decoy)
world.Now += 0.08
decoy:SetAttribute("DecoyReportAt", world.Now)
assert(#played == 8, "A removed decoy still emitted audio.")

local function assertCue(index, key)
	local voice = played[index]
	assert(#played == index and voice.Name == "HostileOrders_" .. key, "Expected exactly one " .. key .. " cue")
	assert(voice.SoundId == "rbxassetid://" .. catalog.clips[key].id, "Incorrect asset ID for " .. key)
	assert(voice.Parent == services.SoundService and voice.SoundGroup == instances[1], "Incorrect local effect routing")
end

matchState:SetAttribute("Mode", "Standard")
player.Character:SetAttribute("Reloading", true)
assertCue(9, "reload")
player.Character:SetAttribute("Reloading", false)
assert(#played == 9, "Finishing a reload replayed the reload cue")
player.Character:SetAttribute("EquipmentPulse", 1)
assertCue(10, "equipment")
player.Character:SetAttribute("MeleePulse", 1)
assertCue(11, "equipment")
player.Character:SetAttribute("EliminationPulse", 2)
assertCue(12, "confirm")
matchState:SetAttribute("Phase", "Results")
assertCue(13, "round")

player:SetAttribute("InRange", true)
local character = player.Character
local function expectShot(category, pulse, sound)
	character:SetAttribute("WeaponCategory", category)
	local previous = #played
	character:SetAttribute("ShotPulse", pulse)
	assert(#played == previous + 1)
	local fired = played[#played]
	assert(fired.SoundGroup == instances[1] and fired.Parent == services.SoundService)
	if sound then
		assert(fired == sound, "Incorrect Creator Store preview")
		assert(fired.TimePosition == fired.PlaybackRegion.Min, "Preview started before its selected report")
	else
		assert(fired.Name == "HostileOrders_shot", "The standard shot did not play")
		assert(fired.TimePosition == 0)
	end
end
expectShot("ar", 1, previews.ar[1])
expectShot("ar", 2, previews.ar[2])
previews.ar[1].TimePosition = 0.2
expectShot("ar", 3, previews.ar[1])
expectShot("pistol", 4, previews.pistol[1])
player:SetAttribute("HORangeOriginalShots", true)
assert(not previews.ar[1].IsPlaying and not previews.ar[2].IsPlaying and not previews.pistol[1].IsPlaying)
expectShot("ar", 5)
player:SetAttribute("HORangeOriginalShots", false)
expectShot("ar", 6, previews.ar[2])
catalog.clips.heavy.granted = false
expectShot("shotgun", 7)
previews.shotgun[2].IsLoaded = true
previews.shotgun[2].Loaded:Fire()
assert(player:GetAttribute("HORangePreviewReady_shotgun") == true)
expectShot("shotgun", 8, previews.shotgun[2])
expectShot("smg", 9)
player:SetAttribute("InCampaign", true)
player:SetAttribute("InRange", false)
for _, pair in previews do
	assert(not pair[1].IsPlaying and not pair[2].IsPlaying, "A preview continued playing after leaving the range")
end
expectShot("ar", 10)

print("Audio client mock passed session routing, Creator Store previews and fallback, mixing, positional playback, decoys, Hardcore feedback, and disconnect cleanup")
