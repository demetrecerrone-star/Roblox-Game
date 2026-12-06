local fs = require("@lune/fs")
local roblox = require("@lune/roblox")
local Catalog = require("../../src/shared/CampaignCatalog")

local function signal()
	local listeners = {}
	return {
		Connect = function(_, callback) table.insert(listeners, callback) end,
		Once = function(_, callback) table.insert(listeners, callback) end,
		Fire = function(_, ...) for _, callback in listeners do callback(...) end end,
	}
end

local now = 1000
local values, events = {}, {}
local deferred, loading = {}, {}
local played, loaded = {}, {}
local build = {}

local player = {}
function player:GetAttribute(name)
	return values[name]
end
function player:GetAttributeChangedSignal(name)
	events[name] = events[name] or signal()
	return events[name]
end
function player:SetAttribute(name, value)
	if values[name] ~= value then
		values[name] = value
		if events[name] then events[name]:Fire() end
	end
end

local scriptMock = {Destroying = signal()}
local function instance(class)
	local object = {ClassName = class, TimeLength = 2, stopped = 0}
	function object:Destroy() self.destroyed = true end
	function object:Pause() self.stopped += 1 end
	function object:Play() table.insert(played, {self, self.Text, self.VoiceId}) end
	function object:LoadAsync()
		table.insert(loaded, self)
		self.IsLoaded = not self.rejectLoad
		return if self.IsLoaded then roblox.Enum.AssetFetchStatus.Success else roblox.Enum.AssetFetchStatus.Failure
	end
	table.insert(build, object)
	return object
end

local resources = {
	Players = {LocalPlayer = player},
	SoundService = {},
	ReplicatedStorage = {WaitForChild = function(_, name)
		assert(name == "HostileOrders")
		return {WaitForChild = function(_, child) return child end}
	end},
}

local source = assert(loadstring(fs.readFile("src/client/CampaignDialogue.client.lua")))
setfenv(source, setmetatable({
	game = {GetService = function(_, name) return assert(resources[name], name) end},
	workspace = {GetServerTimeNow = function() return now end},
	os = {clock = function() return now end},
	script = scriptMock,
	Instance = {new = instance},
	Enum = roblox.Enum,
	require = function(name) assert(name == "CampaignCatalog") return Catalog end,
	task = {
		defer = function(callback) table.insert(deferred, callback) end,
		spawn = function(callback) table.insert(loading, callback) end,
	},
}, {__index = getfenv(source)}))

local function flush(queue)
	while #queue > 0 do table.remove(queue, 1)() end
end

local function packet(mission, phase, line, start)
	return ("%d:%s:%d:%.4f:4.500"):format(mission, phase, line, start or now)
end

local function shot(phase, index)
	player:SetAttribute("CampaignPhase", phase)
	player:SetAttribute("CampaignDialogueCue", packet(1, phase, index))
	flush(deferred)
end

source()
player:SetAttribute("InCampaign", true)
player:SetAttribute("CampaignCameraActive", true)
shot("Opening", 0)
assert(#build == 0, "the default subtitle-only setting allocated speech resources")

player:SetAttribute("HOCampaignNarration", true)
player:SetAttribute("HOMasterVolume", 0.8)
player:SetAttribute("HOCampaignVoiceVolume", 0.5)
flush(deferred)
assert(#loading == 1 and #played == 0)
flush(loading)
assert(#loaded == 1 and loaded[1].Text == Catalog.Missions[1].opening[1].text)
local wire = assert(build[3])
assert(wire.ClassName == "Wire" and wire.TargetInstance.Player == player)

now += 3
shot("Opening", 1)
assert(#played == 1 and played[1][3] == "4" and wire.SourceInstance == loaded[1])
assert(math.abs(loaded[1].Volume - 0.3) < 0.000001)
player:SetAttribute("CampaignSubtitle", "A client-controlled value must never be spoken.")
player:SetAttribute("HOCampaignVoiceVolume", 0.4)
flush(deferred)
assert(#played == 1 and math.abs(loaded[1].Volume - 0.24) < 0.000001)
flush(loading)

now += 4.5
shot("Opening", 2)
assert(#played == 2 and played[2][3] == "3" and loaded[1].stopped == 1)
player:SetAttribute("CampaignCameraActive", false)
flush(deferred)
flush(loading)
assert(#played == 2 and wire.SourceInstance == nil, "skip must stop both active and pending dialogue")

player:SetAttribute("CampaignCameraActive", true)
now += 5
player:SetAttribute("CampaignDialogueCue", packet(99, "Opening", 1))
flush(deferred)
assert(#played == 2 and #loading == 0, "unrecognized cue called the speech service")
shot("Opening", 1)
assert(#played == 3 and played[3][1] == loaded[1], "replayed line should reuse cached speech")
now += 5
player:SetAttribute("CampaignDialogueCue", packet(1, "Opening", 3, now - 1.5))
flush(deferred)
flush(loading)
assert(#played == 3, "a late line played over a different shot")

player:SetAttribute("CampaignDialogueCue", packet(5, "Opening", 2, now - 7))
flush(deferred)
assert(#loading == 0 and #played == 3, "an expired cue spent speech requests")

for index = 1, #Catalog.Missions[1].ending do
	now += 3
	shot("Ending", index)
	flush(loading)
end
assert(#loaded == 6, "campaign speech exceeded the per-minute default request allowance")
now += 61
shot("Ending", 4)
flush(loading)
assert(#loaded == 7 and #played > 3, "spoken dialogue did not resume after the request window")
player:SetAttribute("HOCampaignNarration", false)
flush(deferred)
assert(wire.SourceInstance == nil)
player:SetAttribute("HOCampaignNarration", true)
player:SetAttribute("CampaignPhase", "Opening")
player:SetAttribute("CampaignDialogueCue", packet(2, "Opening", 0))
flush(deferred)
assert(#loading == 1)
player:SetAttribute("HOCampaignNarration", false)
flush(deferred)
flush(loading)
assert(#loaded == 7, "a queued request started after narration was disabled")
scriptMock.Destroying:Fire()
assert(build[1].destroyed, "campaign speech resources were retained after destruction")

for _, mission in Catalog.Missions do
	for _, phase in {mission.opening, mission.ending} do
		for _, line in phase do
			assert(#line.text <= 300, "a campaign line exceeds the supported synthesis length")
		end
	end
end

print("Campaign dialogue mock passed opt-in, authored cues, scheduled speech, volume, skip cleanup, caching, and rate limits")
