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
	ContentProvider = { PreloadAsync = function(_, sounds) assert(#sounds == 8) end },
}

-- Exercise every cue with mock assets, including those awaiting an experience grant.
local routing = table.clone(catalog)
routing.clips = {}
for key, clip in catalog.clips do
	routing.clips[key] = table.clone(clip)
	routing.clips[key].granted = true
end
routing.shotClip = function(category)
	return if category == "shotgun" then "heavy" else "shot"
end

local instances = {}
local played = {}
local scriptChunk = assert(loadstring(fs.readFile("src/client/GameAudio.client.lua")))
setfenv(scriptChunk, setmetatable({
	game = { GetService = function(_, name) return assert(services[name]) end },
	Enum = Roblox.Enum,
	Instance = { new = function(class)
		local object = { ClassName = class }
		function object:Play()
			self.IsPlaying = true
			table.insert(played, self)
		end
		function object:Stop() self.IsPlaying = false end
		table.insert(instances, object)
		return object
	end },
	require = function(name) assert(name == "AudioCatalog") return routing end,
	task = { spawn = function(callback) callback() end },
}, { __index = getfenv(scriptChunk) }))
scriptChunk()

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
routing.clips.shot.granted = false
decoy:SetAttribute("DecoyReportAt", world.Now)
assert(#played == 8, "An ungranted decoy clip played.")
routing.clips.shot.granted = true
player:SetAttribute("InRange", true)
world.Now += 0.08
decoy:SetAttribute("DecoyReportAt", world.Now)
assert(#played == 8, "A decoy leaked audio into practice.")
player:SetAttribute("InRange", false)
markers.ChildRemoved:Fire(decoy)
world.Now += 0.08
decoy:SetAttribute("DecoyReportAt", world.Now)
assert(#played == 8, "A removed decoy still emitted audio.")

print("Audio client mock passed mix levels, staging, bounded positional playback, scoped decoy reports, Hardcore feedback and disconnect cleanup")
