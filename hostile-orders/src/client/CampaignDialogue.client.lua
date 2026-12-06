local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")

local player = Players.LocalPlayer
local catalog = require(ReplicatedStorage:WaitForChild("HostileOrders"):WaitForChild("CampaignCatalog"))

local voiceBySpeaker = {
	Mason = "3", Vega = "4", Hale = "1", Cross = "7", Sable = "6", Graves = "5", Flint = "3",
	Nyx = "2", Mercer = "8", Witness = "4", Vale = "1",
}
local cacheLimit = 14
local requestsPerMinute = 6
local starts = {}
local entries = {}
local keys = {}
local loading = 0
local holder, wire, playing, cue, seenPacket
local unavailable, queued, disposed = false, false, false

local function volume(attribute)
	local value = player:GetAttribute(attribute)
	return if type(value) == "number" and value == value then math.clamp(value, 0, 1) else 1
end

local function gain()
	return 0.75 * volume("HOMasterVolume") * volume("HOCampaignVoiceVolume")
end

local function stop()
	if playing then
		wire.SourceInstance = nil
		pcall(playing.Pause, playing)
		playing = nil
	end
end

local function getGraph()
	if unavailable then return nil end
	if holder then return holder end
	local folder = Instance.new("Folder")
	local ok, link = pcall(function()
		folder.Name = "HostileOrdersCampaignSpeech"
		folder.Parent = SoundService
		local output = Instance.new("AudioDeviceOutput")
		output.Player = player
		output.Parent = folder
		local connection = Instance.new("Wire")
		connection.TargetInstance = output
		connection.Parent = folder
		return connection
	end)
	if not ok then
		folder:Destroy()
		unavailable = true
		return nil
	end
	holder, wire = folder, link
	return holder
end

local function stillSpeaking(request)
	return not disposed and player:GetAttribute("HOCampaignNarration") == true
		and player:GetAttribute("InCampaign") == true and player:GetAttribute("CampaignCameraActive") == true
		and player:GetAttribute("CampaignDialogueCue") == request.packet
		and player:GetAttribute("CampaignPhase") == request.phase
end

local function playIfCurrent(key)
	if not cue or cue.key ~= key or not stillSpeaking(cue) or gain() <= 0 then return end
	local entry = entries[key]
	local elapsed = workspace:GetServerTimeNow() - cue.started
	if not entry or not entry.ready or playing == entry.source or elapsed > 0.9 then return end
	local remaining = cue.duration - math.max(0, elapsed)
	local audio = entry.source
	if remaining <= 0.6 or audio.TimeLength <= 0 or audio.TimeLength > remaining * 1.25 then return end
	local ok = pcall(function()
		audio.TimePosition = 0
		audio.PlaybackSpeed = math.clamp(audio.TimeLength / math.max(remaining - 0.06, 0.55), 1, 1.25)
		audio.Volume = gain()
		wire.SourceInstance = audio
		audio:Play()
	end)
	if ok then
		playing = audio
	else
		wire.SourceInstance = nil
	end
end

local function remove(key)
	entries[key].source:Destroy()
	entries[key] = nil
	table.remove(keys, table.find(keys, key))
end

local function hasBudget()
	local now = os.clock()
	while starts[1] and now - starts[1] >= 60 do
		table.remove(starts, 1)
	end
	return #starts < requestsPerMinute and (#starts < 4 or now - starts[#starts - 3] >= 1)
end

local function warm(key, line, packet)
	if not line or entries[key] or loading >= 2 or #line.text > 300 or not hasBudget() or not getGraph() then return end
	if #keys >= cacheLimit then
		for _, prior in keys do
			local entry = entries[prior]
			if entry.ready and entry.source ~= playing and (not cue or cue.key ~= prior) then
				remove(prior)
				break
			end
		end
		if #keys >= cacheLimit then return end
	end
	local ok, source = pcall(function()
		local audio = Instance.new("AudioTextToSpeech")
		audio.Name = "CampaignLine"
		audio.AutoLocalize = false
		audio.VoiceId = voiceBySpeaker[line.speaker] or "3"
		audio.Text = line.text
		audio.Parent = holder
		return audio
	end)
	if not ok then
		unavailable = true
		return
	end
	local entry = {source = source, ready = false}
	entries[key] = entry
	table.insert(keys, key)
	loading += 1
	task.spawn(function()
		if disposed or player:GetAttribute("HOCampaignNarration") ~= true or gain() <= 0
			or player:GetAttribute("InCampaign") ~= true or player:GetAttribute("CampaignCameraActive") ~= true
			or player:GetAttribute("CampaignDialogueCue") ~= packet or not hasBudget() then
			loading -= 1
			if not disposed then remove(key) end
			return
		end
		table.insert(starts, os.clock())
		local loaded, status = pcall(function() return source:LoadAsync() end)
		loading -= 1
		if disposed then return end
		if loaded and status == Enum.AssetFetchStatus.Success and source.IsLoaded then
			entry.ready = true
			playIfCurrent(key)
		else
			remove(key)
		end
	end)
end

local function refresh()
	queued = false
	if disposed then return end
	local enabled = player:GetAttribute("HOCampaignNarration") == true and gain() > 0
	if not enabled or not player:GetAttribute("CampaignCameraActive") or not player:GetAttribute("InCampaign") then
		stop()
		cue, seenPacket = nil, nil
		return
	end
	local packet = player:GetAttribute("CampaignDialogueCue")
	if type(packet) ~= "string" then
		stop()
		cue = nil
		return
	end
	if packet == seenPacket then return end
	local key, missionId, phase, rawIndex, startedText, durationText = string.match(packet, "^((%d+):(%a+):(%d+)):([%d.]+):([%d.]+)$")
	local mission = catalog.Missions[tonumber(missionId) or 0]
	local index = tonumber(rawIndex)
	local lines = mission and (if phase == "Opening" then mission.opening elseif phase == "Ending" then mission.ending else nil)
	local started = tonumber(startedText)
	local duration = tonumber(durationText)
	stop()
	cue = nil
	if phase ~= player:GetAttribute("CampaignPhase") or not lines or not index or index > #lines
		or type(started) ~= "number" or not (started > 0 and started < math.huge)
		or type(duration) ~= "number" or not (duration > 1 and duration < 8) then
		return
	end
	seenPacket = packet
	local elapsed = workspace:GetServerTimeNow() - started
	if elapsed >= duration then return end
	if index > 0 and elapsed <= 0.9 then
		cue = {key = key, phase = phase, packet = packet, started = started, duration = duration}
		warm(key, lines[index], packet)
		playIfCurrent(key)
	end
	if lines[index + 1] then
		warm(string.format("%s:%s:%d", missionId, phase, index + 1), lines[index + 1], packet)
	end
end

local function queueRefresh()
	if not queued and not disposed then
		queued = true
		task.defer(refresh)
	end
end

for _, attribute in { "InCampaign", "CampaignPhase", "CampaignCameraActive", "CampaignDialogueCue",
	"HOCampaignNarration" } do
	player:GetAttributeChangedSignal(attribute):Connect(queueRefresh)
end
for _, attribute in { "HOMasterVolume", "HOCampaignVoiceVolume" } do
	player:GetAttributeChangedSignal(attribute):Connect(function()
		if playing then playing.Volume = gain() end
		queueRefresh()
	end)
end
script.Destroying:Once(function()
	disposed = true
	stop()
	if holder then holder:Destroy() end
end)
queueRefresh()
