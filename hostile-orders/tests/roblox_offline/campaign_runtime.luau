-- Runs the production campaign runtime with deterministic Roblox signals, motion, time and profile storage.
local FS = require("@lune/fs")
local Roblox = require("@lune/roblox")
local Catalog = require("../../src/shared/CampaignCatalog")
local Rules = require("../../src/shared/CampaignRules")
local Vector3, CFrame = Roblox.Vector3, Roblox.CFrame

local now = 100
local scheduled = {}
local function schedule(thread, at)
	table.insert(scheduled, {thread = thread, at = at})
end
local taskClock = {
	spawn = function(callback)
		schedule(coroutine.create(callback), now)
	end,
	wait = function(seconds)
		return coroutine.yield(seconds or 1 / 60)
	end,
}
local function advance(seconds)
	local untilTime = now + seconds
	local iterations = 0
	while true do
		local index, earliest
		for position, item in scheduled do
			if item.at <= untilTime and (not earliest or item.at < earliest) then
				index, earliest = position, item.at
			end
		end
		if not index then
			break
		end
		iterations += 1
		assert(iterations < 25000, "Mock Roblox scheduler did not settle")
		now = earliest
		local record = table.remove(scheduled, index)
		local ok, delay = coroutine.resume(record.thread)
		assert(ok, if ok then nil else debug.traceback(record.thread, tostring(delay)))
		if coroutine.status(record.thread) ~= "dead" then
			assert(type(delay) == "number" and delay > 0, "Campaign task did not yield a positive wait")
			schedule(record.thread, now + delay)
		end
	end
	now = untilTime
end

local function signal()
	local callbacks = {}
	return {
		Connect = function(_, callback)
			table.insert(callbacks, callback)
			return {Disconnect = function()
				local index = table.find(callbacks, callback)
				if index then
					table.remove(callbacks, index)
				end
			end}
		end,
		Fire = function(_, ...)
			for _, callback in table.clone(callbacks) do
				callback(...)
			end
		end,
	}
end

local methods = {}
local metatable = {
	__index = function(self, key)
		return methods[key] or self.properties[key]
	end,
	__newindex = function(self, key, value)
		local properties = self.properties
		if key == "Parent" then
			local previous = properties.Parent
			if previous == value then
				return
			end
			if previous then
				table.remove(previous.children, table.find(previous.children, self))
			end
			if value then
				table.insert(value.children, self)
			end
		elseif key == "CFrame" and properties.ClassName == "Part" then
			properties.Position = value.Position
		elseif key == "Position" and properties.ClassName == "Part" then
			properties.CFrame = CFrame.new(value) * properties.CFrame.Rotation
		end
		properties[key] = value
	end,
}

local function instance(class)
	local properties = {ClassName = class, Name = class}
	local item = setmetatable({properties = properties, attributes = {}, children = {}, signals = {}}, metatable)
	if class == "Part" then
		properties.CFrame = CFrame.identity
		properties.Position = Vector3.zero
		properties.Size = Vector3.new(1, 1, 1)
	elseif class == "Humanoid" then
		properties.Health = 100
		properties.Died = signal()
	elseif class == "ProximityPrompt" then
		properties.Triggered = signal()
	end
	return item
end

function methods:IsA(class)
	return self.ClassName == class or (self.ClassName == "Part" and class == "BasePart")
end
function methods:GetChildren()
	return table.clone(self.children)
end
function methods:GetDescendants()
	local descendants = {}
	local function collect(node)
		for _, child in node.children do
			table.insert(descendants, child)
			collect(child)
		end
	end
	collect(self)
	return descendants
end
function methods:FindFirstChild(name)
	for _, child in self.children do
		if child.Name == name then
			return child
		end
	end
	return nil
end
function methods:FindFirstChildOfClass(class)
	for _, child in self.children do
		if child.ClassName == class then
			return child
		end
	end
	return nil
end
function methods:IsDescendantOf(ancestor)
	local parent = self.Parent
	while parent do
		if parent == ancestor then
			return true
		end
		parent = parent.Parent
	end
	return false
end
function methods:Destroy()
	for _, child in self:GetChildren() do
		child:Destroy()
	end
	self.Parent = nil
	self.Destroyed = true
end
function methods:GetAttribute(name)
	return self.attributes[name]
end
function methods:SetAttribute(name, value)
	if self.attributes[name] ~= value then
		self.attributes[name] = value
		if self.signals[name] then
			self.signals[name]:Fire()
		end
	end
end
function methods:GetAttributeChangedSignal(name)
	self.signals[name] = self.signals[name] or signal()
	return self.signals[name]
end
function methods:GetPivot()
	return self.PrimaryPart and self.PrimaryPart.CFrame or CFrame.identity
end
function methods:PivotTo(destination)
	local old = self:GetPivot()
	for _, child in self:GetDescendants() do
		if child:IsA("BasePart") then
			child.CFrame = destination * old:ToObjectSpace(child.CFrame)
		end
	end
end
function methods:TakeDamage(damage)
	if self.Health > 0 then
		self.Health = math.max(0, self.Health - damage)
		if self.Health == 0 then
			self.Died:Fire()
		end
	end
end
function methods:AddPersistentPlayer(player)
	assert(self.ModelStreamingMode == Roblox.Enum.ModelStreamingMode.PersistentPerPlayer)
	assert(self.Parent and player)
	self.PersistentPlayer = player
end
function methods:RequestStreamAroundAsync(position, timeout)
	self.StreamRequests = (self.StreamRequests or 0) + 1
	assert(typeof(position) == "Vector3" and timeout == 3)
	if self.StreamDelay then
		taskClock.wait(self.StreamDelay)
	end
end

local world = instance("Workspace")
world.GetServerTimeNow = function()
	return now
end
world.Raycast = function()
	return nil
end
local players = instance("Players")
players.PlayerAdded = signal()
players.PlayerRemoving = signal()
players.GetPlayers = methods.GetChildren
local shared = {WaitForChild = function(_, name) return name end}
local services = {
	Workspace = world,
	Players = players,
	ReplicatedStorage = {WaitForChild = function(_, name)
		assert(name == "HostileOrders")
		return shared
	end},
	TweenService = {Create = function(_, part, _, changes)
		return {Play = function()
			local cf = changes.CFrame
			assert(part:IsA("BasePart") and typeof(cf) == "CFrame")
			part.CFrame = cf
		end}
	end},
}

local function copy(value)
	if type(value) ~= "table" then
		return value
	end
	local result = {}
	for key, item in value do
		result[key] = copy(item)
	end
	return result
end
local stored, saves = {}, 0
local assetFolder = "assets/roblox-model-templates"
local modelSizes = {}
for _, file in FS.readDir(assetFolder) do
	local key = file:match("^(Campaign.+)%.rbxmx$")
	if key then
		local imported = Roblox.deserializeModel(FS.readFile(assetFolder .. "/" .. file))[1]
		modelSizes[key] = imported:GetAttribute("StoreSize")
	end
end
local modules = {
	CampaignCatalog = Catalog,
	CampaignRules = Rules,
	RobloxModelAssets = {clone = function(key)
		if not key:match("^Campaign") then
			return nil
		end
		local model = instance("Model")
		model.Name = key
		local size = assert(modelSizes[key], key)
		model:SetAttribute("StoreSize", size)
		local body = instance("Part")
		body.Size = size
		body.CFrame = CFrame.new(0, size.Y / 2, 0)
		body.Parent = model
		return model
	end},
	ProfileService = {
		getCampaignProgress = function(player)
			if player:GetAttribute("ProfileStatus") ~= "Ready" then
				return nil
			end
			return copy(stored[player.UserId] or {})
		end,
		saveCampaignProgress = function(player, data)
			assert(player.Parent == players and Rules.isProgress(data))
			stored[player.UserId] = copy(data)
			saves += 1
			return true
		end,
	},
}

local parent = setmetatable({WaitForChild = function(_, name) return name end}, {
	__index = function(_, key) return key end,
})
local function requireRuntime(name)
	if modules[name] then
		return modules[name]
	end
	local path = (if name == "OperatorAppearance" then "src/shared/" else "src/server/") .. name .. ".lua"
	local chunk = assert(loadstring(FS.readFile(path), path))
	local base = getfenv(chunk)
	setfenv(chunk, setmetatable({
		game = {GetService = function(_, service) return assert(services[service], service) end},
		script = {Parent = parent},
		Instance = {new = instance},
		TweenInfo = {new = function(seconds) return seconds end},
		RaycastParams = {new = function() return {} end},
		task = taskClock,
		os = {clock = function() return now end},
		require = requireRuntime,
	}, {
		__index = function(_, key) return Roblox[key] or base[key] end,
	}))
	modules[name] = chunk()
	return modules[name]
end

local Campaign = requireRuntime("CampaignService")
local function newPlayer(id)
	local player = instance("Player")
	player.UserId, player.Parent = id, players
	players.PlayerAdded:Fire(player)
	player:SetAttribute("ProfileStatus", "Ready")
	return player
end
local function spawn(player)
	if player.Character then
		player.Character:Destroy()
	end
	local character = instance("Model")
	character.Name, character.Parent = "Character" .. player.UserId, world
	local root = instance("Part")
	root.Name, root.Anchored, root.Parent = "HumanoidRootPart", false, character
	character.PrimaryPart = root
	local head = instance("Part")
	head.Name, head.Position, head.Parent = "Head", Vector3.yAxis * 1.3, character
	local humanoid = instance("Humanoid")
	humanoid.Parent = character
	player.Character = character
	character:PivotTo(assert(Campaign.getSpawn(player)))
	return root, humanoid
end
local function disconnect(player)
	players.PlayerRemoving:Fire(player)
	assert(player:GetAttribute("CampaignWaypoint") == nil and player:GetAttribute("CampaignWaypointLabel") == nil)
	if player.Character then
		assert(not player.Character.PrimaryPart.Anchored, "Campaign cleanup left the avatar anchored")
		player.Character:Destroy()
	end
	player:Destroy()
	assert(not Campaign.isActive(player))
end

local function stageFor(player)
	for _, item in world:GetChildren() do
		if item.PersistentPlayer == player then
			return assert(item:FindFirstChild("CurrentStage"))
		end
	end
	error("Campaign stage unavailable")
end
local function verifyPlacedRecord(anchor, surfaceName)
	local surface = assert(anchor:FindFirstChild(surfaceName), "Missing records table")
	local record = anchor:FindFirstChild("CampaignDispatchRecord") or anchor:FindFirstChild("CampaignBriefcase")
	assert(record, "Missing record or case on the table")
	local top = surface:FindFirstChildOfClass("Part")
	local document = record:FindFirstChildOfClass("Part")
	local surfaceY = top.Position.Y + top.Size.Y / 2
	assert(math.abs(document.Position.Y - document.Size.Y / 2 - surfaceY) < 0.002, "The record must rest on the tabletop")
	assert(anchor.Position.Y > surfaceY and anchor.Position.Y - surfaceY < 0.6, "The record prompt must sit above its table")
end

local function findPrompt(player, action, object)
	local found
	for _, item in stageFor(player):GetDescendants() do
		if item:IsA("ProximityPrompt") and item.ActionText == action and (not object or item.ObjectText == object) then
			assert(not found, "Ambiguous prompt: " .. action)
			local anchor = item.Parent
			assert(anchor.Transparency == 1 and not anchor.CanCollide and not anchor.CanTouch and not anchor.CanQuery)
			if action ~= "Start backup" and action ~= "Start escort" and action ~= "Skip scene" and action ~= "Start next mission" then
				local visual = assert(anchor:FindFirstChildOfClass("Model"), "Missing model for " .. item.ObjectText)
				local part = assert(visual:FindFirstChildOfClass("Part"))
				assert((anchor.Position - part.Position).Magnitude < 8, item.ObjectText .. " is too far from its model")
			end
			if action == "Collect evidence" then
				verifyPlacedRecord(anchor, "CampaignEvidenceTable")
			elseif action == "Recover" or item.ObjectText == "Exchange records" then
				verifyPlacedRecord(anchor, "CampaignRecordsDesk")
			end
			found = item
		end
	end
	return found
end
local function goTo(player, prompt)
	local position = prompt.Parent.Position + Vector3.yAxis * 1.5
	local rootFrame = player.Character.PrimaryPart.CFrame
	player.Character:PivotTo(CFrame.new(position) * rootFrame.Rotation)
end
local function perform(player, action, object)
	local prompt = assert(findPrompt(player, action, object), "Missing prompt: " .. action .. " " .. tostring(object))
	goTo(player, prompt)
	prompt.Triggered:Fire(player)
	return prompt
end
local function checkPhase(player, phase, checkpoint)
	assert(player:GetAttribute("CampaignPhase") == phase, "Expected phase " .. phase)
	assert(player:GetAttribute("CampaignCheckpoint") == checkpoint, "Expected " .. checkpoint)
	assert(Campaign.isPlaying(player) == (phase == "Gameplay"))
	if phase == "Gameplay" then
		assert(typeof(player:GetAttribute("CampaignWaypoint")) == "Vector3" and type(player:GetAttribute("CampaignWaypointLabel")) == "string")
	else
		assert(player:GetAttribute("CampaignWaypoint") == nil and player:GetAttribute("CampaignWaypointLabel") == nil)
	end
end

local function checkWaypoint(player, prompt)
	assert(prompt and (player:GetAttribute("CampaignWaypoint") - prompt.Parent.Position).Magnitude < 0.001,
		"The current objective must point to the required interaction.")
end

local owner = newPlayer(31)
local outsider = newPlayer(62)
assert(not Campaign.start(owner, 2, "Operator"))
assert(not Campaign.start(owner, "continue"))
assert(not Campaign.start(owner, 1, "impossible"))
assert(Campaign.start(outsider, 1, "Operator", spawn))
spawn(outsider)
assert(Campaign.start(owner, "M1", "Recruit", spawn))
spawn(owner)
assert((Campaign.getSpawn(owner).Position - Campaign.getSpawn(outsider).Position).Magnitude > 400)
assert(Campaign.skip(outsider))

local completedObjectives, hostileKills, restarted = 0, 0, 0
for number, mission in Catalog.Missions do
	checkPhase(owner, "Opening", mission.checkpoints[1])
	assert(owner:GetAttribute("CampaignTitle") == mission.title and owner:GetAttribute("CampaignFaction") == mission.faction)
	assert(stored[31].checkpoint.missionNumber == number and not stored[31].checkpoint.openingFinished)

	if number == 2 then
		owner.StreamDelay = 0.9
		advance(0.3)
		assert(owner.Character.PrimaryPart.Anchored and owner:GetAttribute("CampaignCameraActive") ~= true)
		assert(Campaign.skip(owner))
		advance(1)
		owner.StreamDelay = nil
		assert(not owner.Character.PrimaryPart.Anchored and not owner:GetAttribute("CampaignCameraActive"))
	elseif number == 10 then
		advance(29)
		assert(owner:GetAttribute("CampaignPhase") == "Gameplay")
		assert(not owner.Character.PrimaryPart.Anchored and not owner:GetAttribute("CampaignCameraActive"))
	else
		advance(0.3)
		assert(owner:GetAttribute("CampaignCameraActive") and owner.Character.PrimaryPart.Anchored)
		assert(typeof(owner:GetAttribute("CampaignCameraFrom")) == "CFrame")
		assert(owner:GetAttribute("CampaignDialogueCue"):find(("^%d:Opening:0:"):format(number)))
		if number == 1 then
			advance(2.6)
			local cue = owner:GetAttribute("CampaignDialogueCue")
			assert(cue:find("^1:Opening:1:") and owner:GetAttribute("CampaignSubtitle") == mission.opening[1].text)
		end
		local openingPrompt = assert(findPrompt(owner, "Skip scene"))
		openingPrompt.Triggered:Fire(outsider)
		checkPhase(owner, "Opening", mission.checkpoints[1])
		perform(owner, "Skip scene")
	end
	checkPhase(owner, "Gameplay", mission.checkpoints[1])
	assert(not owner.Character.PrimaryPart.Anchored and stored[31].checkpoint.openingFinished)
	assert(owner:GetAttribute("CampaignDialogueCue") == nil, "finished scenes must clear their speech cue")
	assert(not Campaign.skip(owner))

	for index, objective in mission.objectives do
		if objective.kind == "ending" then
			checkPhase(owner, "Ending", mission.checkpoints[index])
			break
		end
		checkPhase(owner, "Gameplay", mission.checkpoints[index])

		local evidence = mission.evidence[index]
		if evidence then
			local collectible = perform(owner, "Collect evidence", evidence.title)
			assert(collectible.Parent == nil)
			if number == 1 and index == 1 then
				assert(not stored[31].evidence[evidence.id])
				assert(Campaign.retry(owner))
				spawn(owner)
				restarted += 1
				collectible.Triggered:Fire(owner)
				assert(findPrompt(owner, "Collect evidence", evidence.title))
				perform(owner, "Collect evidence", evidence.title)
			end
		end

		if objective.interactions then
			checkWaypoint(owner, findPrompt(owner, "Copy record", mission.evidence[1].title))
			local recordA = perform(owner, "Copy record", mission.evidence[1].title)
			assert(owner:GetAttribute("CampaignObjective"):find("1/3", 1, true))
			checkWaypoint(owner, findPrompt(owner, "Copy record", mission.evidence[2].title))
			recordA.Triggered:Fire(owner)
			checkPhase(owner, "Gameplay", mission.checkpoints[index])
			assert(Campaign.retry(owner))
			spawn(owner)
			restarted += 1
			checkWaypoint(owner, findPrompt(owner, "Copy record", mission.evidence[1].title))
			perform(owner, "Copy record", mission.evidence[1].title)
			perform(owner, "Collect evidence", mission.evidence[1].title)
			assert(owner:GetAttribute("CampaignObjective"):find("1/3", 1, true), "Optional evidence must leave the displayed terminal count intact")
			for recordIndex = 2, #mission.evidence do
				local record = mission.evidence[recordIndex]
				checkWaypoint(owner, findPrompt(owner, "Copy record", record.title))
				perform(owner, "Copy record", record.title)
			end
		elseif objective.kind == "escort" then
			checkWaypoint(owner, findPrompt(owner, "Start escort"))
			perform(owner, "Start escort")
			local safe = assert(findPrompt(owner, "Finish escort"))
			checkWaypoint(owner, safe)
			goTo(owner, safe)
			safe.Triggered:Fire(owner)
			checkPhase(owner, "Gameplay", mission.checkpoints[index])
			assert(owner:GetAttribute("CampaignObjective"):find("Wait here", 1, true))
			for _, actor in stageFor(owner):GetChildren() do
				if actor:IsA("Model") then
					assert(not Campaign.canDamageTarget(owner, actor))
					if number == 8 then
						actor:Destroy()
					end
				end
			end
			advance(6)
			perform(owner, "Finish escort")
		elseif objective.kind == "defend" or objective.kind == "survive" then
			local details = objective.encounter
			local action = if details then details.action else "Begin"
			local starter = assert(findPrompt(owner, action))
			checkWaypoint(owner, starter)
			local startPosition = starter.Parent.Position
			if number == 1 then
				assert(starter.ObjectText == "Freight terminal" and action == "Start backup")
				local stage = stageFor(owner)
				assert(stage:FindFirstChild("Vega"), "Vega must be present at the terminal")
				local terminal
				for _, item in stage.Parent:GetDescendants() do
					if item.Name == "CampaignFreightConsole" then
						assert(not terminal, "Freight Stacks must have one terminal")
						terminal = item:FindFirstChildOfClass("Part")
					end
				end
				assert(terminal and (terminal.Position - startPosition).Magnitude < 3,
					"The freight terminal prompt must be next to its model")
				starter.Triggered:Fire(outsider)
				assert(starter.Parent ~= nil, "A different session started the freight defense")
			end
			perform(owner, action)
			assert((owner:GetAttribute("CampaignWaypoint") - startPosition).Magnitude >= 9, "An active encounter must guide players to its area")
			advance(0)
			local count = if details then details.guards elseif objective.kind == "defend" then 3 else 4
			local holdStatus = if details then details.status else "Hold the area"
			local holdSeconds = if details then details.seconds else 20
			assert(owner:GetAttribute("CampaignObjective") == string.format("%s · %ds · %d guards", holdStatus, holdSeconds, count),
				"An active encounter must show the hold timer and remaining guards")
			local combatants = {}
			for _, item in stageFor(owner):GetChildren() do
				if item:IsA("Model") and item.Name == "Opposing guard" then
					table.insert(combatants, item)
				end
			end
			assert(#combatants == count)
			for _, guard in combatants do
				assert(Campaign.canDamageTarget(owner, guard) and not Campaign.canDamageTarget(outsider, guard))
				assert(not Campaign.damageTarget(outsider, guard, 60))
				assert(not Campaign.damageTarget(owner, guard:FindFirstChild("GameplayAppearance"), 60))
			end
			if objective.kind == "defend" then
				for guardIndex, guard in combatants do
					local hit, killed = Campaign.damageTarget(owner, guard, 55)
					assert(hit and killed and not Campaign.canDamageTarget(owner, guard) and guard.Destroyed)
					hostileKills += 1
					if guardIndex == count - 1 then
						advance(0.2)
						assert(owner:GetAttribute("CampaignObjective"):find(" · 1 guard", 1, true))
					end
				end
				advance(0.4)
			else
				local safe = owner.Character:GetPivot()
				owner.Character:PivotTo(CFrame.new(safe.Position + Vector3.new(120, 0, 0)))
				advance(22)
				checkPhase(owner, "Gameplay", mission.checkpoints[index])
				assert(owner:GetAttribute("CampaignObjective") == "Return to the marked area · 20s left")
				owner.Character:PivotTo(safe)
				local body = owner.Character:FindFirstChildOfClass("Humanoid")
				local initialHealth = body.Health
				advance(10)
				assert(body.Health < initialHealth and body.Health > 0)
				checkPhase(owner, "Gameplay", mission.checkpoints[index])
				local inside = assert(tonumber(owner:GetAttribute("CampaignObjective"):match("(%d+)s")))
				assert(inside >= 9 and inside <= 11, "The displayed countdown must show the actual time remaining")
				owner.Character:PivotTo(CFrame.new(safe.Position + Vector3.new(120, 0, 0)))
				advance(14)
				checkPhase(owner, "Gameplay", mission.checkpoints[index])
				assert(owner:GetAttribute("CampaignObjective") == string.format("Return to the marked area · %ds left", inside))
				owner.Character:PivotTo(safe)
				advance(11)
			end
		else
			local action = if objective.kind == "collect" then "Recover"
				elseif objective.kind == "dialogue" then "Speak"
				elseif objective.kind == "interact" then "Operate"
				else "Regroup"
			local prompt = assert(findPrompt(owner, action, objective.prompt))
			checkWaypoint(owner, prompt)
			if number == 1 and index == 1 then
				local old = owner.Character:GetPivot()
				owner.Character:PivotTo(CFrame.new(prompt.Parent.Position + Vector3.new(0, 10, 80)))
				prompt.Triggered:Fire(owner)
				owner.Character:PivotTo(old)
				prompt.Triggered:Fire(outsider)
				checkPhase(owner, "Gameplay", mission.checkpoints[index])
			end
			perform(owner, action, objective.prompt)
		end
		completedObjectives += 1
		assert(stored[31].checkpoint.id == mission.checkpoints[index + 1])
		if evidence then
			assert(stored[31].evidence[evidence.id], evidence.id .. " was lost despite completing its checkpoint")
		end
		if number == 1 and index == 1 then
			local main = stored[31].checkpoint.id
			disconnect(owner)
			owner = newPlayer(31)
			assert(owner:GetAttribute("CampaignHasCheckpoint"))
			assert(Campaign.start(owner, "continue", nil, spawn))
			spawn(owner)
			checkPhase(owner, "Gameplay", main)
			restarted += 1
			assert(owner:GetAttribute("CampaignEvidence"):find(mission.evidence[1].id, 1, true))
		elseif number == 2 and index == 2 then
			local saved = stored[31].checkpoint.id
			local mortal = owner.Character:FindFirstChildOfClass("Humanoid")
			mortal:TakeDamage(1000)
			local escort = assert(findPrompt(owner, "Start escort"))
			goTo(owner, escort)
			escort.Triggered:Fire(owner)
			assert(not findPrompt(owner, "Finish escort"))
			assert(Campaign.retry(owner))
			spawn(owner)
			restarted += 1
			checkPhase(owner, "Gameplay", saved)
			checkWaypoint(owner, findPrompt(owner, "Start escort"))
		elseif number == 5 and index == 1 then
			assert(Campaign.setDifficulty(owner, "Veteran"))
			assert(owner:GetAttribute("CampaignDifficulty") == "Veteran" and stored[31].checkpoint.difficulty == "Veteran")
			assert(Campaign.setDifficulty(owner, "Recruit"))
		elseif number == 6 and index == 2 then
			local saved = stored[31].checkpoint.id
			local landing = Campaign.getSpawn(owner)
			owner.Character:PivotTo(landing)
			advance(0.25)
			owner.Character:PivotTo(CFrame.new(landing.Position - Vector3.yAxis * 35))
			advance(0.25)
			assert((owner.Character.PrimaryPart.Position - landing.Position).Magnitude < 0.01)
			assert(stored[31].checkpoint.id == saved)
		end
	end

	local closingId = mission.checkpoints[if number == 12 then 4 else 5]
	checkPhase(owner, "Ending", closingId)
	if number == 7 then
		advance(0.25)
		assert(owner:GetAttribute("CampaignCameraActive") and owner.Character.PrimaryPart.Anchored)
		disconnect(owner)
		owner = newPlayer(31)
		assert(Campaign.start(owner, "continue", nil, spawn))
		spawn(owner)
		checkPhase(owner, "Ending", closingId)
		restarted += 1
	end
	advance(0.25)
	assert(owner:GetAttribute("CampaignCameraActive"))
	assert(owner:GetAttribute("CampaignDialogueCue"):find(("^%d:Ending:0:"):format(number)))
	if number == 3 then
		advance(32)
	elseif number % 2 == 1 then
		perform(owner, "Skip scene")
	else
		assert(Campaign.skip(owner))
	end
	checkPhase(owner, "Debrief", mission.checkpoints[5])
	assert(not owner:GetAttribute("CampaignCameraActive") and not owner.Character.PrimaryPart.Anchored)
	assert(owner:GetAttribute("CampaignDialogueCue") == nil)
	assert(stored[31].completed[mission.id].Recruit and stored[31].checkpoint.endingFinished)
	assert(stored[31].unlockedMission == math.min(number + 1, #Catalog.Missions))
	assert(not Campaign.skip(owner) and not Campaign.retry(owner))
	assert(owner:GetAttribute("CampaignObjective"):find("3/3 evidence", 1, true))
	if number < #Catalog.Missions then
		perform(owner, "Start next mission", Catalog.Missions[number + 1].title)
	end
end

assert(completedObjectives == 47 and hostileKills == 5 and restarted == 5 and saves > 80)
assert(stored[31].rewards["calling_card.contract_day"])
assert(stored[31].rewards["emblem.hostile_orders_completion"] and stored[31].rewards["cosmetic.hostile_orders_completion"])
assert(Campaign.start(owner, 1, "Hardcore", spawn))
spawn(owner)
assert(Campaign.skip(owner))
perform(owner, "Operate", Catalog.Missions[1].objectives[1].prompt)
assert(stored[31].checkpoint.id == "M12-04" and stored[31].checkpoint.endingFinished)
disconnect(owner)
disconnect(outsider)
advance(40)
assert(#world:GetChildren() == 0 and #scheduled == 0)
print(("CampaignService runtime verified 12 missions, %d gameplay objectives, all evidence/debriefs, %d checkpoint reloads, and %d persisted snapshots."):format(completedObjectives, restarted, saves))
