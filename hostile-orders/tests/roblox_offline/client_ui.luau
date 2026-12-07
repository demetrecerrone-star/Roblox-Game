-- The mock services verify UI routing and input contracts without a Roblox engine or display.
local fs = require("@lune/fs")
assert(fs.isDir("src/client"), "Run this test from hostile-orders/")
local roblox = require("@lune/roblox")
local LoreCatalog = require("../../src/server/ZombiesLoreCatalog")
local service = {}
local modules = {}
local buttonActions = {}
local renderSteps = {}

local function signal()
	local callbacks = {}
	return {
		Count = function() return #callbacks end,
		Connect = function(_, callback)
			local connection = { callback = callback, connected = true }
			table.insert(callbacks, connection)
			return { Disconnect = function()
				if connection.connected then
					connection.connected = false
					table.remove(callbacks, table.find(callbacks, connection))
				end
			end }
		end,
		Fire = function(_, ...)
			for _, connection in table.clone(callbacks) do
				if connection.connected then
					connection.callback(...)
				end
			end
		end,
	}
end

local classes = {
	Frame = true, TextLabel = true, TextButton = true, TextBox = true, ScrollingFrame = true, ViewportFrame = true,
	ImageLabel = true,
}
local functions = {}
local fakeInstance = {}
function fakeInstance.new(class)
	return setmetatable({
		ClassName = class, Name = class, Children = {}, Attributes = {}, Events = {},
		Visible = true, AbsoluteSize = roblox.Vector2.new(932, 409),
		AbsolutePosition = roblox.Vector2.zero, CanvasPosition = roblox.Vector2.zero,
		AbsoluteWindowSize = roblox.Vector2.new(932, 409), AbsoluteCanvasSize = roblox.Vector2.new(932, 409),
	}, {
		__index = function(self, key)
			if key == "Parent" then
				return rawget(self, "ParentNode")
			end
			if functions[key] then
				return functions[key]
			end
			local child = functions.FindFirstChild(self, key)
			if child then
				return child
			end
			local eventNames = {
				Activated = true, SelectionGained = true, SelectionLost = true, MouseEnter = true, MouseLeave = true,
				InputBegan = true, InputChanged = true, InputEnded = true, TouchMoved = true, JumpRequest = true,
				WindowFocusReleased = true, WindowFocused = true, Destroying = true,
				MenuOpened = true, CharacterRemoving = true, Heartbeat = true, PromptShown = true,
				PromptHidden = true, FocusLost = true, OnClientEvent = true,
			}
			if eventNames[key] then
				self.Events[key] = self.Events[key] or signal()
				return self.Events[key]
			end
			return nil
		end,
		__newindex = function(self, key, value)
			if key == "Parent" then
				local previous = rawget(self, "ParentNode")
				if previous then
					table.remove(previous.Children, table.find(previous.Children, self))
				end
				rawset(self, "ParentNode", value)
				if value then
					table.insert(value.Children, self)
				end
			else
				rawset(self, key, value)
			end
		end,
	})
end

function functions:FindFirstChild(name)
	for _, child in self.Children do
		if child.Name == name then
			return child
		end
	end
end

function functions:WaitForChild(name)
	return self:FindFirstChild(name)
end

function functions:GetBoundingBox()
	local largest = roblox.Vector3.new(0.1, 0.1, 0.1)
	for _, part in ipairs(self:GetDescendants()) do
		if part:IsA("BasePart") then
			local position, size = part.CFrame.Position, part.Size
			largest = roblox.Vector3.new(
				math.max(largest.X, math.abs(position.X) * 2 + size.X),
				math.max(largest.Y, math.abs(position.Y) * 2 + size.Y),
				math.max(largest.Z, math.abs(position.Z) * 2 + size.Z)
			)
		end
	end
	return roblox.CFrame.identity, largest
end

function functions:FindFirstChildOfClass(class)
	for _, child in self.Children do
		if child.ClassName == class then
			return child
		end
	end
end

function functions:GetChildren()
	return table.clone(self.Children)
end

function functions:GetDescendants()
	local result = {}
	local function visit(node)
		for _, child in node.Children do
			table.insert(result, child)
			visit(child)
		end
	end
	visit(self)
	return result
end

function functions:IsA(class)
	return self.ClassName == class
		or (class == "GuiObject" and classes[self.ClassName])
		or (class == "GuiButton" and self.ClassName == "TextButton")
		or (class == "BasePart" and (self.ClassName == "Part" or self.ClassName == "WedgePart"))
end

function functions:IsDescendantOf(parent)
	local node = self.Parent
	while node do
		if node == parent then
			return true
		end
		node = node.Parent
	end
	return false
end

function functions:Destroy()
	if self.Events.Destroying then
		self.Events.Destroying:Fire()
	end
	for _, child in self:GetChildren() do
		child:Destroy()
	end
	self.Parent = nil
end

function functions:GetAttribute(name)
	return self.Attributes[name]
end

function functions:SetAttribute(name, value)
	self.Attributes[name] = value
	if self.Events["attr:" .. name] then
		self.Events["attr:" .. name]:Fire()
	end
end

function functions:GetAttributeChangedSignal(name)
	local key = "attr:" .. name
	self.Events[key] = self.Events[key] or signal()
	return self.Events[key]
end

function functions:GetPropertyChangedSignal(name)
	local key = "prop:" .. name
	self.Events[key] = self.Events[key] or signal()
	return self.Events[key]
end

function functions:FireServer(...)
	self.LastAction = table.pack(...)
end

function functions:BindActionAtPriority(name, callback)
	buttonActions[name] = callback
end

function functions:BindToRenderStep(name, priority, callback)
	renderSteps[name] = { priority = priority, callback = callback }
end

local function create(class, name, parent)
	local node = fakeInstance.new(class)
	node.Name = name or class
	node.Parent = parent
	return node
end

for _, name in ipairs({
	"Players", "GuiService", "ReplicatedStorage", "RunService", "UserInputService",
	"ContextActionService", "ProximityPromptService", "VRService",
}) do
	service[name] = create(name)
end

local nativeInputSettings = { GamepadCameraSensitivity = 1, GetCameraYInvertValue = function() return 1 end }
service.UserInputService.GetConnectedGamepads = function()
	return { roblox.Enum.UserInputType.Gamepad1 }
end
service.UserInputService.GetLastInputType = function()
	return roblox.Enum.UserInputType.Gamepad1
end
service.UserInputService.GetGamepadState = function(self)
	return { { KeyCode = roblox.Enum.KeyCode.Thumbstick2, Position = roblox.Vector3.new(self.AxisX or 0, self.AxisY or 0, 0) } }
end
local time = 300
local world = create("Workspace")
function world:GetServerTimeNow()
	return time
end
world.CurrentCamera = { CFrame = roblox.CFrame.identity, FieldOfView = 75, CameraType = roblox.Enum.CameraType.Custom, Focus = roblox.CFrame.identity }

local player = create("Player", "SampleUser", service.Players)
player.UserId = 12
player.DisplayName = "Sample User"
local partner = create("Player", "SecondUser", service.Players)
partner.UserId = 34
partner.DisplayName = "Second User"
local lobbyPlayer = create("Player", "LobbyUser", service.Players)
lobbyPlayer.UserId = 56
lobbyPlayer.DisplayName = "Lobby Player"
lobbyPlayer:SetAttribute("ProfileStatus", "Ready")
service.Players.LocalPlayer = player
function service.Players:GetPlayers()
	return { player, partner, lobbyPlayer }
end
function service.Players:GetPlayerByUserId(id)
	return id == player.UserId and player or (id == partner.UserId and partner or (id == lobbyPlayer.UserId and lobbyPlayer or nil))
end
local playerGui = create("PlayerGui", "PlayerGui", player)
create("Folder", "PlayerScripts", player)
player.Character = create("Model", "Character", world)
local humanoid = create("Humanoid", "Humanoid", player.Character)
humanoid.Health = 100
humanoid.MaxHealth = 100
local rootPart = create("Part", "HumanoidRootPart", player.Character)
rootPart.Position = roblox.Vector3.zero
player.Character:SetAttribute("Ammo", 30)
player.Character:SetAttribute("Reserve", 90)
player.Character:SetAttribute("WeaponId", "weapon.ar.01")
player.Character:SetAttribute("WeaponName", "RDX-4 Sentinel")
player.Character:SetAttribute("FireInterval", 0.20)
player.Character:SetAttribute("MovementState", "Stand")

local shared = create("Folder", "HostileOrders", service.ReplicatedStorage)
local state = create("Folder", "MatchState", shared)
state:SetAttribute("Phase", "Waiting")
local remotes = create("Folder", "Remotes", shared)
local lobby = create("RemoteEvent", "LobbyAction", remotes)
local combat = create("RemoteEvent", "CombatAction", remotes)
local movement = create("RemoteEvent", "MovementAction", remotes)
local profile = create("RemoteFunction", "ProfileRequest", shared)
local kinds = {
	"Arsenal", "Progression", "CampaignCatalog", "ZombiesCatalog", "SettingsRules", "CamouflageCatalog",
	"ChallengeRules", "OperatorAppearance", "WeaponPresentation",
}
for _, kind in ipairs(kinds) do
	local item = create("ModuleScript", kind, shared)
	item.FilePath = "./src/shared/" .. kind .. ".lua"
end
local client = create("Folder", "Client")
for _, name in ipairs({
	"Controls", "Presentation", "Loadouts", "MatchHud.client", "SideModes", "PartyPanel", "MapPreview", "TeamMinimap", "TeammateMarkers",
	"SettingsController", "SettingsPanel", "TouchLayout", "Camera.client", "CampaignCamera", "CampaignGuidance", "GameplayLook",
	"ModelPreview", "ZombiesInvitations", "WeaponActions", "ResponsiveLayout", "ZombiesReconnect", "ZombiesLore", "ZombiesRecords",
	"ZombiesCombatHud", "RangePanel",
	"MatchResults", "Scoreboard", "TouchHudEditor", "DeploymentClasses", "TitleMenu", "LobbyMenu", "MenuBackdrop",
}) do
	local item = create("ModuleScript", name, client)
	item.FilePath = "./src/client/" .. name .. ".lua"
end

local workspaceTask = {
	spawn = function(callback, ...) callback(...) end,
	defer = function(callback, ...) callback(...) end,
	delay = function(_, callback, ...) callback(...) end,
}
local function runModule(descriptor)
	if modules[descriptor] then
		return modules[descriptor]
	end
	local chunk = assert(loadstring(fs.readFile(descriptor.FilePath), descriptor.FilePath))
	setfenv(chunk, setmetatable({
		game = { PlaceId = 140058432352225, GetService = function(_, name) return assert(service[name], name) end },
		workspace = world,
		UserSettings = function() return { GameSettings = nativeInputSettings } end,
		Instance = fakeInstance,
		RaycastParams = { new = function() return {} end },
		require = runModule,
		task = workspaceTask,
		script = descriptor,
		os = if descriptor.Name == "Controls" or descriptor.Name == "DeploymentClasses"
			then setmetatable({ clock = function() return time end }, { __index = os }) else os,
	}, {
		__index = function(_, key)
			return roblox[key] or getfenv()[key]
		end,
	}))
	local result = chunk()
	modules[descriptor] = result
	return result
end

local fieldLore
function profile:InvokeServer(action, slot, supplied)
	self.LastAction = table.pack(action, slot, supplied)
	local arsenal = runModule(shared.Arsenal)
	local progression = runModule(shared.Progression)
	local settingsRules = runModule(shared.SettingsRules)
	if not self.State then
		self.State = progression.newProfile()
		self.State.playerRank = 5
		self.State.unlockedIds["feature.custom-classes"] = true
		self.State.weaponProgressById[arsenal.Presets[1].primaryId] = { level = 30, xp = 0 }
		self.State.rankXPRequired = 700
		self.State.settings = settingsRules.reconcile({ fieldOfView = 80 })
		self.State.ownedCosmetics["camouflage.bronze.weapon.ar.01"] = true
	end
	if action == "get" and self.FailRecordsRead then
		return nil, "Progress unavailable."
	elseif action == "setLoadout" then
		self.State.customLoadouts[tostring(slot)] = supplied
		self.State.savePending = true
	elseif action == "setSettings" then
		self.State.settings = assert(settingsRules.apply(self.State.settings, slot))
	elseif action == "getSettings" then
		return { settings = self.State.settings, savePending = false }
	elseif action == "getZombiesLore" then
		if slot == "archive" then
			return LoreCatalog.archive(self.State.zombiesRecords)
		elseif slot == "field" and fieldLore then
			return LoreCatalog.field(fieldLore)
		end
		return nil, "Field records are available during a Zombies run."
	elseif action == "selectOperator" then
		self.State.selectedOperatorsByFaction[slot] = supplied
	elseif action == "equipWeaponCamouflage" then
		local camouflages = runModule(shared.CamouflageCatalog)
		assert(camouflages.canEquip(self.State.ownedCosmetics, slot, supplied))
		self.State.equippedCosmetics[slot] = supplied
	end
	return self.State
end

do
	local settingsRules = runModule(shared.SettingsRules)
	local settingsController = runModule(client.SettingsController)
	local loadingPlayer = create("Player", "LoadingPlayer")
	local scope = create("Folder", "LoadingProfile")
	local request = create("RemoteFunction", "ProfileRequest", scope)
	local saved = settingsRules.reconcile({ fieldOfView = 80, musicVolume = 0.4 })
	local resume = {}
	local originalDelay = workspaceTask.delay
	workspaceTask.delay = function(_, callback)
		table.insert(resume, callback)
	end
	function request:InvokeServer(action, patch)
		if loadingPlayer:GetAttribute("ProfileStatus") ~= "Ready" then
			return nil, "Loading settings."
		end
		if action == "getSettings" then
			self.Reads = (self.Reads or 0) + 1
			if (self.RejectReads or 0) > 0 then
				self.RejectReads -= 1
				return nil, "Please wait before trying again."
			end
		elseif action == "setSettings" then
			if self.RejectSave then
				self.RejectSave = false
				return nil, "Please wait before trying again."
			end
			saved = assert(settingsRules.apply(saved, patch))
		end
		return { settings = saved }
	end
	local controller = settingsController.new(loadingPlayer, scope, settingsRules, function() end)
	loadingPlayer:SetAttribute("ProfileStatus", "Loading")
	controller.edit({ lookSensitivityY = 1.25 })
	controller.save()
	loadingPlayer:SetAttribute("ProfileStatus", "Ready")
	assert(controller.get().fieldOfView == 80 and controller.get().lookSensitivityY == 1.25,
		"Loading the profile must preserve edits made on the title screen.")
	assert(#resume == 1, "A settings save requested during profile loading must run when the profile is ready.")
	table.remove(resume, 1)()
	assert(saved.lookSensitivityY == 1.25 and saved.musicVolume == 0.4)

	request.RejectSave = true
	controller.edit({ lookSensitivityY = 1.5 })
	controller.save()
	assert(#resume == 1 and saved.lookSensitivityY == 1.25,
		"The settings request cooldown must delay a save without losing the pending change.")
	controller.edit({ lookSensitivityY = 1.75 })
	table.remove(resume, 1)()
	assert(#resume == 0 and saved.lookSensitivityY == 1.75 and controller.status() == "Settings applied")

	request.RejectReads = 1
	local readsBefore = request.Reads
	local recovered = settingsController.new(loadingPlayer, scope, settingsRules, function() end)
	assert(request.Reads == readsBefore + 1 and #resume == 1, "Startup should retry a failed settings read once.")
	recovered.edit({ lookSensitivityY = 2 })
	recovered.save()
	table.remove(resume, 1)()
	assert(recovered.get().fieldOfView == 80 and recovered.get().lookSensitivityY == 2)
	assert(saved.lookSensitivityY == 1.75 and #resume == 1, "Queued edits must wait for the settings request cooldown.")
	table.remove(resume, 1)()
	assert(request.Reads == readsBefore + 2 and saved.lookSensitivityY == 2 and #resume == 0)

	request.RejectReads = 2
	readsBefore = request.Reads
	settingsController.new(loadingPlayer, scope, settingsRules, function() end)
	assert(#resume == 1)
	table.remove(resume, 1)()
	assert(request.Reads == readsBefore + 2 and #resume == 0, "Persistent settings load failures must stop after one retry.")
	workspaceTask.delay = originalDelay
end

service.UserInputService.PreferredInput = roblox.Enum.PreferredInput.Gamepad
player:SetAttribute("ProfileStatus", "Ready")
runModule(client["MatchHud.client"])
runModule(client["Camera.client"])
local screen = playerGui:FindFirstChild("HostileOrdersHUD")
local cover = playerGui:FindFirstChild("HostileOrdersAimOverlay")
local harborBackdrop = assert(playerGui:FindFirstChild("HostileOrdersMenuBackdrop"))

local function find(name)
	for _, item in screen:GetDescendants() do
		if item.Name == name then
			return item
		end
	end
	return nil
end
local function click(name)
	local item = assert(find(name), "Missing button " .. name)
	assert(item:IsA("GuiButton"), name)
	item.Activated:Fire()
end
local function frame()
	time += 0.1
	service.RunService.Heartbeat:Fire(0.1)
	local ordered = {}
	for _, render in pairs(renderSteps) do
		table.insert(ordered, render)
	end
	table.sort(ordered, function(a, b) return a.priority < b.priority end)
	for _, render in ipairs(ordered) do
		render.callback(0.1)
	end
end
local compactSizes = { { 480, 224 }, { 568, 250 }, { 674, 300 }, { 1280, 720 } }

local function contrast(first, second)
	local function luminance(color)
		local function linear(value)
			return if value <= 0.04045 then value / 12.92 else ((value + 0.055) / 1.055) ^ 2.4
		end
		return 0.2126 * linear(color.R) + 0.7152 * linear(color.G) + 0.0722 * linear(color.B)
	end
	local a, b = luminance(first), luminance(second)
	return (math.max(a, b) + 0.05) / (math.min(a, b) + 0.05)
end

local function validateMenuBounds(page)
	local viewport = assert(find("MenuViewport"), page)
	local menu = assert(find("Menu"), page)
	local scale = menu:FindFirstChildOfClass("UIScale").Scale
	local size = menu.Size
	assert(size.X.Offset * scale <= viewport.Size.X.Offset + 0.01, page .. " width")
	assert(menu.Position.Y.Offset + size.Y.Offset * scale <= viewport.CanvasSize.Y.Offset + 0.01, page .. " height")
	if not viewport.ScrollingEnabled then
		assert(menu.Position.Y.Offset + size.Y.Offset * scale <= viewport.Size.Y.Offset + 0.01, page .. " clip")
	end
	local function inspect(container, width, height, left, top)
		if container:IsA("ScrollingFrame") then
			return
		end
		for _, child in ipairs(container:GetChildren()) do
			if child:IsA("GuiObject") and child.Visible and child.Size and child.Position then
				local anchor = child.AnchorPoint or roblox.Vector2.zero
				local w = child.Size.X.Scale * width + child.Size.X.Offset
				local h = child.Size.Y.Scale * height + child.Size.Y.Offset
				local x = left + child.Position.X.Scale * width + child.Position.X.Offset - anchor.X * w
				local y = top + child.Position.Y.Scale * height + child.Position.Y.Offset - anchor.Y * h
				if child:IsA("GuiButton") and child.Active then
					assert(x >= -1 and y >= -1 and x + w <= size.X.Offset + 1 and y + h <= size.Y.Offset + 1,
						page .. " control out of bounds: " .. child.Name)
				end
				inspect(child, w, h, x, y)
			end
		end
	end
	inspect(menu, size.X.Offset, size.Y.Offset, 0, 0)
end

local function auditMenu(page)
	local safe = assert(find("Screen"))
	local original = safe.AbsoluteSize
	for _, dimensions in ipairs(compactSizes) do
		safe.AbsoluteSize = roblox.Vector2.new(table.unpack(dimensions))
		safe:GetPropertyChangedSignal("AbsoluteSize"):Fire()
		frame()
		validateMenuBounds(page)
	end
	safe.AbsoluteSize = original
	safe:GetPropertyChangedSignal("AbsoluteSize"):Fire()
	frame()
end

do
	local touch = runModule(client.TouchLayout)
	local layout = runModule(client.ResponsiveLayout)
	local function overlaps(a, b)
		return a.x < b.x + b.w and a.x + a.w > b.x and a.y < b.y + b.h and a.y + a.h > b.y
	end
	for _, dimensions in ipairs(compactSizes) do
		local viewport = roblox.Vector2.new(table.unpack(dimensions))
		for _, leftHanded in ipairs({ false, true }) do
			for _, scale in ipairs({ 0.75, 1, 1.35 }) do
				local prior = {}
				local options = { touchScale = scale, touchLeftHanded = leftHanded, touchOffsets = {} }
				local hud = layout.hud(viewport, true, true, true, leftHanded, false, true, options)
				assert(hud.ammoY > viewport.Y * 0.5 + 12, "The equipment card must clear the center of aim.")
				assert(hud.ammoX >= 0 and hud.ammoX + hud.ammoWidth <= viewport.X and hud.ammoY + hud.ammoHeight <= viewport.Y,
					"The equipment card stays inside the safe viewport.")
				for _, control in ipairs(touch.actions) do
					local fractionX, fractionY, pixels = touch.bounds(control.key, viewport, options)
					local x, y, radius = fractionX * viewport.X, fractionY * viewport.Y, pixels * 0.5
					assert(x >= radius and y >= radius and x + radius <= viewport.X and y + radius <= viewport.Y)
					assert(x + radius <= hud.ammoX or x - radius >= hud.ammoX + hud.ammoWidth
						or y + radius <= hud.ammoY or y - radius >= hud.ammoY + hud.ammoHeight,
						"The equipment card must leave room for the touch " .. control.key .. " action.")
					for _, bounds in ipairs(prior) do
						assert(math.abs(bounds[1] - x) >= bounds[3] + radius or math.abs(bounds[2] - y) >= bounds[3] + radius,
							"Default touch buttons overlap at compact viewport: " .. control.key)
					end
					table.insert(prior, { x, y, radius })
				end
				local compact = layout.isCompact(viewport)
				local zombies = layout.hud(viewport, true, false, false, leftHanded, true, not compact, options, true)
				local ammo = { x = zombies.ammoX, y = zombies.ammoY, w = zombies.ammoWidth, h = zombies.ammoHeight }
				local health = { x = zombies.healthX, y = zombies.healthY, w = zombies.healthWidth, h = 49 }
				local teamWidth = math.floor(math.min(183, viewport.X * 0.29))
				local squad = { x = if leftHanded then viewport.X - teamWidth - 12 else 12,
					y = if viewport.Y < 265 then 111 else 124, w = teamWidth, h = 106 }
				local obstacles = {}
				for _, box in ipairs({ ammo, health, squad }) do
					table.insert(obstacles, { Visible = true, Position = roblox.UDim2.fromOffset(box.x, box.y),
						Size = roblox.UDim2.fromOffset(box.w, box.h) })
				end
				local badges = assert(layout.zombiesUpgrades(viewport, options, 4, obstacles), "Zombies needs room for four upgrade badges")
				local strip = { x = badges.x, y = badges.y, w = badges.width, h = badges.height }
				assert(strip.x >= 0 and strip.x + strip.w <= viewport.X and strip.y + strip.h <= viewport.Y)
				assert(strip.y > viewport.Y * 0.5 + 12, "Zombie upgrades must clear the center of aim.")
				for _, box in ipairs({ ammo, health, squad }) do
					assert(not overlaps(strip, box), "Zombies upgrade badges must clear the ammo, health, and squad panels.")
				end
				if compact then
					assert(ammo.y == 8 and ammo.h == 49, "Compact Zombies must fit equipment inside the corner ammo card.")
					assert(not overlaps(ammo, health) and not overlaps(ammo, squad))
					assert(ammo.x + ammo.w <= zombies.clockX or ammo.x >= zombies.clockX + zombies.clockWidth,
						"Mirrored compact ammo must keep the Zombies round header clear.")
				end
				for _, bounds in ipairs(prior) do
					local x, y, radius = bounds[1], bounds[2], bounds[3]
					local button = { x = x - radius, y = y - radius, w = radius * 2, h = radius * 2 }
					assert(not overlaps(strip, button), "Zombies upgrade badges must not cover touch actions.")
					assert(not overlaps(ammo, button), "Zombies equipment must not cover touch actions.")
				end
			end
		end
	end
end

local function action(name, ...)
	local event = lobby.LastAction
	assert(event and event[1] == name, "Expected " .. name .. ", got " .. tostring(event and event[1]))
	for i, expected in ipairs({ ... }) do
		assert(event[i + 1] == expected, name .. " argument " .. i)
	end
end
local function input(name)
	buttonActions["HostileOrders" .. name](name, roblox.Enum.UserInputState.Begin)
end

assert(service.GuiService.SelectedObject.Name == "Continue")
do
	assert(harborBackdrop.Enabled and harborBackdrop.DisplayOrder < screen.DisplayOrder and harborBackdrop.DisplayOrder < cover.DisplayOrder)
	assert(harborBackdrop.ScreenInsets == roblox.Enum.ScreenInsets.None and not harborBackdrop.ClipToDeviceSafeArea)
	local sky = assert(harborBackdrop:FindFirstChild("HarborSky"))
	local scene = assert(sky:FindFirstChild("BlackHarborScene"))
	local wash = assert(sky:FindFirstChild("HarborWash"))
	assert(scene.CurrentCamera and scene.BackgroundTransparency == 1 and wash.ZIndex > (scene.ZIndex or 1))
	assert(sky.Size == roblox.UDim2.fromScale(1, 1) and scene.Size == sky.Size)
	local skyColors = sky:FindFirstChildOfClass("UIGradient").Color.Keypoints
	assert(sky.BackgroundColor3 == roblox.Color3.new(1, 1, 1), "A white base preserves the sky gradient's colors.")
	assert(skyColors[2].Value.G > 0.5 and skyColors[2].Value.B > 0.45, "The harbor horizon should be bright enough to show.")
	local harbor = scene:FindFirstChild("Harbor")
	assert(#harbor:GetChildren() <= 90 and harbor:FindFirstChild("Gantry Beam") and harbor:FindFirstChild("Patrol Hull"))
end
do
	local inputService = service.UserInputService
	local safe = assert(find("Screen"))
	local original = safe.AbsoluteSize
	inputService.PreferredInput = roblox.Enum.PreferredInput.Touch
	inputService:GetPropertyChangedSignal("PreferredInput"):Fire()
	for _, dimensions in ipairs({ { 480, 224 }, { 568, 250 }, { 674, 300 }, { 932, 409 }, { 320, 192 } }) do
		safe.AbsoluteSize = roblox.Vector2.new(table.unpack(dimensions))
		safe:GetPropertyChangedSignal("AbsoluteSize"):Fire()
		frame()
		validateMenuBounds("Native Android title")
		local menu, viewport = assert(find("Menu")), assert(find("MenuViewport"))
		local art, dock = assert(find("TitleKeyArt")), assert(find("TitleModePanel"))
		local play, settings = assert(find("Continue")), assert(find("TitleSettings"))
		assert(menu:FindFirstChildOfClass("UIScale").Scale == 1)
		assert(math.abs(art.Size.Y.Offset - art.Size.X.Offset * 9 / 16) <= 0.5, "Keep the complete title art in frame.")
		assert(play.Text == "PLAY" and play.Size.Y.Offset >= 48 and settings.Size.Y.Offset >= 44)
		assert(play.Size.X.Offset >= 44 and settings.Size.X.Offset >= 44)
		if dimensions[1] >= 480 then
			assert(not viewport.ScrollingEnabled and art.Position.X.Offset + art.Size.X.Offset <= dock.Position.X.Offset)
			assert(play.Position.Y.Offset + play.Size.Y.Offset <= settings.Position.Y.Offset)
		else
			assert(art.Position.Y.Offset + art.Size.Y.Offset <= dock.Position.Y.Offset and viewport.ScrollingEnabled)
			assert(play.Position.X.Offset + play.Size.X.Offset <= settings.Position.X.Offset)
		end
	end
	safe.AbsoluteSize = roblox.Vector2.new(480, 224)
	safe:GetPropertyChangedSignal("AbsoluteSize"):Fire()
	click("TitleSettings")
	assert(find("LookSettings") and not find("Continue"))
	click("Back")
	assert(find("Continue") and not find("JoinStandard"), "Backing out of title settings returns to the title.")
	safe.AbsoluteSize = original
	safe:GetPropertyChangedSignal("AbsoluteSize"):Fire()
	inputService.PreferredInput = roblox.Enum.PreferredInput.Gamepad
	inputService:GetPropertyChangedSignal("PreferredInput"):Fire()
	frame()
	assert(service.GuiService.SelectedObject.Name == "Continue" and find("Continue").Text == "A  PLAY")
	assert(find("Continue").NextSelectionDown == find("TitleSettings"))
end
local titleArt = assert(find("BlackHarborTitleArtwork"))
local titleFallback = assert(find("TitleFallback"))
local titleVersion = assert(find("TitleBuildVersion"))
assert(titleVersion.Text == "")
state:SetAttribute("PlaceVersion", 22)
frame()
assert(titleVersion.Text == "Build 22", "The title should show the server's place revision.")
state:SetAttribute("PlaceVersion", 0)
frame()
assert(titleVersion.Text == "Local build")
assert(titleArt.Image == "rbxthumb://type=GameThumbnail&id=140058432352225&w=768&h=432")
assert(titleFallback.Visible)
assert(find("TitleWordmarkHostile").Text == "HOSTILE" and find("TitleWordmarkOrders").Text == "ORDERS")
assert(find("TitleWordmarkHostile").TextScaled and find("TitleWordmarkOrders").TextScaled)
titleArt.IsLoaded = true
frame()
assert(not titleFallback.Visible and service.GuiService.SelectedObject.Name == "Continue")
click("Continue")
assert(not find("BlackHarborTitleArtwork"), "title art remained mounted when leaving the title screen")
assert(harborBackdrop.Enabled and find("MenuBackground").BackgroundTransparency == 1 and find("Menu").BackgroundTransparency >= 0.4,
	"The lobby should let the harbor scene show behind the controls.")
assert(screen:GetAttribute("BaseFOV") == 80, "Persisted FOV loaded")
click("Settings")
auditMenu("Settings")
click("FieldOfView")
click("ReduceMotion")
click("ToggleAim")
click("Vibration")
click("LookSettings")
auditMenu("Per-axis look settings")
click("LookSensitivity")
click("LookSensitivityY")
click("LookSensitivityY")
click("AimSensitivity")
click("AimSensitivityY")
click("AimSensitivityY")
click("AimSensitivityY")
click("ScopeSensitivity")
click("ScopeSensitivityY")
click("InvertY")
click("RightStickDeadzone")
click("TouchSettings")
auditMenu("Touch Settings")
click("TouchScale")
click("TouchSide")
click("Positionfire")
click("MoveRight")
click("AudioSettings")
click("MusicVolume")
click("MusicVolume")
click("EffectsVolume")
click("CampaignNarration")
click("CampaignVoiceVolume")
click("CampaignVoiceVolume")
click("SaveSettings")
assert(profile.State.settings.fieldOfView == 85 and profile.State.settings.reducedMotion and profile.State.settings.toggleAim)
assert(profile.State.settings.touchLeftHanded and profile.State.settings.touchScale > 1)
assert(profile.State.settings.touchOffsets.fire.x > 0)
assert(profile.State.settings.musicVolume == 0.20 and profile.State.settings.effectsVolume == 0)
assert(player:GetAttribute("HOMasterVolume") == 1 and player:GetAttribute("HOMusicVolume") == 0.20 and player:GetAttribute("HOEffectsVolume") == 0)
assert(profile.State.settings.campaignNarration and profile.State.settings.voiceVolume == 0.20)
assert(player:GetAttribute("HOCampaignNarration") and player:GetAttribute("HOCampaignVoiceVolume") == 0.20)
assert(screen:GetAttribute("ReducedMotion"))
assert(profile.State.settings.vibration == false and player:GetAttribute("HOControllerVibration") == false)
assert(profile.State.settings.lookSensitivity == 1.25 and profile.State.settings.aimSensitivity == 1.25)
assert(profile.State.settings.scopeSensitivity == 1.25 and profile.State.settings.invertY)
assert(profile.State.settings.lookSensitivityY == 1.5 and screen:GetAttribute("LookSensitivityY") == 1.5)
assert(profile.State.settings.aimSensitivityY == 1.75 and screen:GetAttribute("AimSensitivityY") == 1.75)
assert(profile.State.settings.scopeSensitivityY == 1.25 and screen:GetAttribute("ScopeSensitivityY") == 1.25)
assert(profile.State.settings.controllerDeadzone == 0.20 and screen:GetAttribute("ControllerDeadzone") == 0.20)
do
	local inputService = service.UserInputService
	local safe = assert(find("Screen"))
	local beforeEditorListeners = inputService.InputChanged:Count()
	local function chooseInput(preference)
		inputService.PreferredInput = preference
		inputService:GetPropertyChangedSignal("PreferredInput"):Fire()
		frame()
	end
	local function openEditor()
		click("OpenTouchHudEditor")
		assert(not find("MenuViewport").Visible and screen:GetAttribute("MenuVisible"), "The fullscreen editor must keep gameplay modal.")
		return assert(find("TouchHudEditor")), assert(find("EditTouchFIRE"))
	end
	local function fingerAt(button, viewport)
		local finger = create("InputObject")
		finger.UserInputType = roblox.Enum.UserInputType.Touch
		finger.UserInputState = roblox.Enum.UserInputState.Begin
		finger.Position = roblox.Vector3.new(button.Position.X.Scale * viewport.X, button.Position.Y.Scale * viewport.Y, 0)
		return finger
	end
	local function moveFinger(finger, position)
		finger.Position = position
		finger.UserInputState = roblox.Enum.UserInputState.Change
		inputService.InputChanged:Fire(finger, true)
	end
	local function releaseFinger(finger)
		finger.UserInputState = roblox.Enum.UserInputState.End
		inputService.InputEnded:Fire(finger, true)
	end

	click("TouchSettings")
	frame()
	assert(not find("OpenTouchHudEditor").Visible and find("MoveRight").Selectable, "Xbox keeps the selectable nudge controls.")
	chooseInput(roblox.Enum.PreferredInput.Touch)
	assert(find("OpenTouchHudEditor").Visible)
	auditMenu("Touch Settings with fullscreen editor")
	do
		local originalViewport = safe.AbsoluteSize
		local settingsTabs = { "DisplaySettings", "LookSettings", "TouchSettings", "AudioSettings" }
		for _, dimensions in ipairs({ { 480, 224 }, { 568, 250 }, { 674, 300 }, { 932, 409 } }) do
			safe.AbsoluteSize = roblox.Vector2.new(table.unpack(dimensions))
			safe:GetPropertyChangedSignal("AbsoluteSize"):Fire()
			frame()
			for _, tabName in ipairs(settingsTabs) do
				click(tabName)
				frame()
				validateMenuBounds("Native Android " .. tabName)
				local menu, viewport = assert(find("Menu")), assert(find("MenuViewport"))
				assert(menu:FindFirstChildOfClass("UIScale").Scale == 1, "Touch settings must use physical pixel sizing.")
				assert(viewport.ScrollingEnabled, "The full settings page must remain scrollable in landscape.")
				local function rect(element)
					if element == menu then
						return { x = 0, y = 0, width = menu.Size.X.Offset, height = menu.Size.Y.Offset }
					end
					local parent = rect(element.Parent)
					local anchor = element.AnchorPoint or roblox.Vector2.zero
					local width = parent.width * element.Size.X.Scale + element.Size.X.Offset
					local height = parent.height * element.Size.Y.Scale + element.Size.Y.Offset
					return { x = parent.x + parent.width * element.Position.X.Scale + element.Position.X.Offset - width * anchor.X,
						y = parent.y + parent.height * element.Position.Y.Scale + element.Position.Y.Offset - height * anchor.Y,
						width = width, height = height }
				end
				local targets = {}
				for _, item in ipairs(menu:GetDescendants()) do
					if item:IsA("GuiButton") and item.Visible then
						local box = rect(item)
						assert(box.width >= 44 and box.height >= 44, "Touch target is smaller than 44px: " .. item.Name)
						for _, other in ipairs(targets) do
							assert(box.x + box.width <= other.x + 0.01 or other.x + other.width <= box.x + 0.01
								or box.y + box.height <= other.y + 0.01 or other.y + other.height <= box.y + 0.01,
								"Touch targets overlap: " .. item.Name .. " and " .. other.name)
						end
						box.name = item.Name
						table.insert(targets, box)
					end
				end
				local tabs = rect(assert(find("SettingsTabs")))
				assert(tabs.y + tabs.height <= viewport.Size.Y.Offset, "Settings tabs must be available before scrolling.")
				local apply = rect(assert(find("SaveSettings")))
				assert(apply.y + apply.height <= viewport.CanvasSize.Y.Offset, "Apply must be reachable by scrolling.")
				if tabName == "TouchSettings" then
					local launcher = rect(assert(find("OpenTouchHudEditor")))
					assert(launcher.y + launcher.height <= viewport.Size.Y.Offset, "Drag to Edit HUD must be available before scrolling.")
				end
			end
		end
		safe.AbsoluteSize = originalViewport
		safe:GetPropertyChangedSignal("AbsoluteSize"):Fire()
		frame()
		click("LookSettings")
		local horizontal = screen:GetAttribute("LookSensitivity")
		local vertical = screen:GetAttribute("LookSensitivityY")
		click("LookSensitivityY")
		assert(screen:GetAttribute("LookSensitivityY") ~= vertical and screen:GetAttribute("LookSensitivity") == horizontal)
		for _ = 1, 7 do click("LookSensitivityY") end
		assert(screen:GetAttribute("LookSensitivityY") == vertical)
		click("DisplaySettings")
		local reduceFlashes = profile.State.settings.reduceFlashes
		click("ReduceFlash")
		click("SaveSettings")
		frame()
		assert(profile.LastAction[1] == "setSettings" and profile.State.settings.reduceFlashes ~= reduceFlashes)
		assert(find("SettingsStatus").Text == "Settings applied")
		click("ReduceFlash")
		click("SaveSettings")
		assert(profile.State.settings.reduceFlashes == reduceFlashes)
		click("TouchSettings")
	end
	local saved = profile.State.settings.touchOffsets.fire
	local editor, fireButton = openEditor()
	local viewport = safe.AbsoluteSize
	local finger = fingerAt(fireButton, viewport)
	local startPosition = fireButton.Position
	local startTouch = finger.Position
	fireButton.InputBegan:Fire(finger)
	local other = fingerAt(fireButton, viewport)
	fireButton.InputBegan:Fire(other)
	moveFinger(other, other.Position + roblox.Vector3.new(150, 55, 0))
	releaseFinger(other)
	assert(fireButton.Position == startPosition, "A second touch should not steal the drag.")
	local moved = roblox.Vector3.new(viewport.X * 0.04, viewport.Y * -0.06, 0)
	moveFinger(finger, startTouch + moved)
	local draggedPosition = fireButton.Position
	assert(math.abs(draggedPosition.X.Scale - startPosition.X.Scale - 0.04) < 0.001)
	assert(math.abs(draggedPosition.Y.Scale - startPosition.Y.Scale + 0.06) < 0.001)
	assert(profile.State.settings.touchOffsets.fire == saved, "The profile should stay unchanged until Apply.")
	releaseFinger(finger)
	moveFinger(finger, startTouch + moved * 2)
	assert(fireButton.Position == draggedPosition, "Releasing outside the button must stop the drag.")
	click("TouchHudApply")
	assert(profile.LastAction[1] == "setSettings" and not find("TouchHudEditor") and find("OpenTouchHudEditor").Visible)
	local applied = profile.State.settings.touchOffsets.fire
	assert(math.abs(applied.x - saved.x - 0.04) < 0.001 and math.abs(applied.y - saved.y + 0.06) < 0.001)
	assert(editor.Parent == nil)

	editor, fireButton = openEditor()
	local savedPosition = fireButton.Position
	click("TouchHudReset")
	assert(fireButton.Position ~= savedPosition)
	click("TouchHudCancel")
	assert(profile.State.settings.touchOffsets.fire == applied and not find("TouchHudEditor"))
	editor, fireButton = openEditor()
	assert(fireButton.Position == savedPosition, "Reopening must show the last applied position.")
	local resizingFinger = fingerAt(fireButton, viewport)
	fireButton.InputBegan:Fire(resizingFinger)
	for _, dimensions in ipairs(compactSizes) do
		local compact = roblox.Vector2.new(table.unpack(dimensions))
		editor.AbsoluteSize = compact
		editor:GetPropertyChangedSignal("AbsoluteSize"):Fire()
		for _, control in ipairs(editor:GetChildren()) do
			if control:IsA("GuiButton") then
				local anchor = control.AnchorPoint or roblox.Vector2.zero
				local width, height = control.Size.X.Offset, control.Size.Y.Offset
				local x = control.Position.X.Scale * compact.X + control.Position.X.Offset - anchor.X * width
				local y = control.Position.Y.Scale * compact.Y + control.Position.Y.Offset - anchor.Y * height
				assert(x >= 0 and x + width <= compact.X and y >= 0 and y + height <= compact.Y,
					"Editor should keep every control inside the safe area: " .. control.Name)
			end
		end
		local afterResize = fireButton.Position
		moveFinger(resizingFinger, resizingFinger.Position + roblox.Vector3.new(40, 40, 0))
		assert(fireButton.Position == afterResize, "A touch captured under the old viewport must be released after a resize.")
	end
	input("Back")
	assert(not find("TouchHudEditor") and find("OpenTouchHudEditor").Visible, "Backing out should keep the Touch Controls tab open.")
	openEditor()
	chooseInput(roblox.Enum.PreferredInput.Gamepad)
	assert(not find("TouchHudEditor") and find("MenuViewport").Visible and find("MoveRight").Selectable)
	assert(inputService.InputChanged:Count() == beforeEditorListeners, "Closing the editor must release global drag listeners.")
end
click("Back")
do
	local safe = assert(find("Screen"))
	local inputService = service.UserInputService
	local original = safe.AbsoluteSize
	local previousInput = inputService.PreferredInput
	local function preference(value)
		inputService.PreferredInput = value
		inputService:GetPropertyChangedSignal("PreferredInput"):Fire()
		frame()
	end
	state:SetAttribute("ZombiesAvailable", true)
	state:SetAttribute("CampaignAvailable", true)
	preference(roblox.Enum.PreferredInput.Touch)
	for _, dimensions in ipairs({ { 320, 192 }, { 360, 200 }, { 480, 224 }, { 568, 250 }, { 674, 300 }, { 932, 409 } }) do
		safe.AbsoluteSize = roblox.Vector2.new(table.unpack(dimensions))
		safe:GetPropertyChangedSignal("AbsoluteSize"):Fire()
		frame()
		local viewport, menu = find("MenuViewport"), find("Menu")
		local scale = menu:FindFirstChildOfClass("UIScale").Scale
		local wordmark, band = assert(find("LobbyTitle")), assert(find("LobbyTitleBand"))
		assert(wordmark.Text:gsub("\n", " ") == "HOSTILE ORDERS" and wordmark.TextSize >= 18)
		assert(wordmark.Size.X.Offset >= wordmark.TextSize * (if dimensions[1] < 800 then 9 else 4.4))
		assert(contrast(wordmark.TextColor3, band.BackgroundColor3) >= 7)
		for _, name in ipairs({ "LobbyMultiplayer", "LobbyZombies", "LobbyCampaign", "JoinStandard", "JoinHardcore" }) do
			local control = assert(find(name))
			assert(contrast(control.TextColor3, control.BackgroundColor3) >= 4.5, name .. " needs stronger contrast")
		end
		local core = { "JoinStandard", "JoinHardcore", "LobbyZombies", "LobbyCampaign" }
		if dimensions[1] >= 480 then
			for _, name in ipairs({ "Loadouts", "Barracks", "Party", "Settings", "FiringRange" }) do
				table.insert(core, name)
			end
		end
		local buttons = {}
		for _, name in ipairs(core) do
			local control = assert(find(name), name)
			assert(control.Visible and control.Selectable and control.Size.Y.Offset * scale >= 44 and control.Size.X.Offset * scale >= 44,
				"Compact lobby target is too small: " .. name)
			assert(menu.Position.Y.Offset + (control.Position.Y.Offset + control.Size.Y.Offset) * scale <= viewport.Size.Y.Offset,
				"Core lobby route requires scrolling: " .. name)
			for _, other in ipairs(buttons) do
				assert(control.Position.X.Offset + control.Size.X.Offset <= other.Position.X.Offset
					or other.Position.X.Offset + other.Size.X.Offset <= control.Position.X.Offset
					or control.Position.Y.Offset + control.Size.Y.Offset <= other.Position.Y.Offset
					or other.Position.Y.Offset + other.Size.Y.Offset <= control.Position.Y.Offset,
					"Compact lobby actions overlap: " .. name .. " and " .. other.Name)
			end
			table.insert(buttons, control)
		end
		validateMenuBounds("Compact lobby")
	end
	for _, dimensions in ipairs({ { 360, 200 }, { 480, 224 }, { 932, 409 } }) do
		safe.AbsoluteSize = roblox.Vector2.new(table.unpack(dimensions))
		safe:GetPropertyChangedSignal("AbsoluteSize"):Fire()
		for _, route in ipairs({ { from = "LobbyZombies", play = "Play1" }, { from = "LobbyCampaign", play = "ContinueCampaign" } }) do
			click(route.from)
			frame()
			validateMenuBounds(route.from)
			local viewport, menu = find("MenuViewport"), find("Menu")
			assert(harborBackdrop.Enabled and menu.BackgroundTransparency == 1 and menu:FindFirstChildOfClass("UIScale").Scale == 1)
			local controls = { "Back", route.play }
			if route.play == "Play1" and dimensions[1] >= 480 then
				table.insert(controls, "Play2")
				table.insert(controls, "Play3")
			elseif route.play == "ContinueCampaign" then
				table.insert(controls, "Difficulty")
			end
			for _, name in ipairs(controls) do
				local button = assert(find(name), name)
				assert(button.Visible and button.Active and button.Size.Y.Offset >= 44 and button.Size.X.Offset >= 44, name .. " touch target")
				local bottom = button.Size.Y.Offset
				local ancestor = button
				while ancestor ~= viewport do
					bottom += ancestor.Position.Y.Offset
					ancestor = ancestor.Parent
				end
				assert(bottom <= viewport.Size.Y.Offset,
					name .. " should be visible immediately at " .. dimensions[1] .. "x" .. dimensions[2])
			end
			click("Back")
		end
	end
	safe.AbsoluteSize = original
	safe:GetPropertyChangedSignal("AbsoluteSize"):Fire()
	frame()
	click("LobbyZombies")
	assert(not find("JoinStandard") and find("ZombiesRecordsMenu"), "The lobby must open Zombies directly.")
	click("Back")
	assert(find("JoinStandard"), "Back from direct Zombies entry returns to the lobby.")
	click("LobbyCampaign")
	assert(not find("JoinStandard") and find("Mission1"), "The lobby must open Campaign directly.")
	click("Back")
	assert(find("JoinStandard"), "Back from direct Campaign entry returns to the lobby.")
	player:SetAttribute("QueueMode", "Standard")
	frame()
	assert(not find("LobbyZombies").Selectable and not find("LobbyCampaign").Selectable)
	click("JoinStandard")
	action("Leave")
	player:SetAttribute("QueueMode", "")
	state:SetAttribute("ZombiesAvailable", nil)
	state:SetAttribute("CampaignAvailable", nil)
	preference(previousInput)
	assert(service.GuiService.SelectedObject and service.GuiService.SelectedObject.Name == "JoinStandard", "The lobby defaults to Standard gamepad focus.")
	state:SetAttribute("ZombiesAvailable", true)
	state:SetAttribute("CampaignAvailable", true)
	for _, route in ipairs({ { from = "LobbyZombies", play = "Play1" }, { from = "LobbyCampaign", play = "ContinueCampaign" } }) do
		click(route.from)
		assert(service.GuiService.SelectedObject == find(route.play))
		input("Back")
		assert(service.GuiService.SelectedObject == find("JoinStandard"))
	end
	state:SetAttribute("ZombiesAvailable", nil)
	state:SetAttribute("CampaignAvailable", nil)
end
click("JoinStandard")
action("Queue", "Standard")
player:SetAttribute("InMatch", true)
state:SetAttribute("Phase", "MapVote")
state:SetAttribute("Vote1", "black_harbor")
state:SetAttribute("Vote2", "whiteout")
state:SetAttribute("Vote3", "ironworks")
frame()
assert(find("MapArtwork"), "Map vote artwork did not mount")
assert(not harborBackdrop.Enabled, "The menu backdrop must clear on entering a match.")
auditMenu("Map Vote")
click("Map1")
action("Vote", "black_harbor")
state:SetAttribute("Phase", "Loading")
state:SetAttribute("Map", "Black Harbor")
state:SetAttribute("ReadyCount", 8)
frame()
local loading = false
for _, item in screen:GetDescendants() do
	if item:IsA("TextLabel") and item.Text == "8 / 10 players ready" then
		loading = true
	end
end
assert(loading, "Loading UI did not reflect the replicated readiness count.")

local team = create("Team", "Rookwell")
player.Team = team
state:SetAttribute("Phase", "Active")
state:SetAttribute("Mode", "Standard")
state:SetAttribute("MapId", "black_harbor")
local map = create("Model", "HostileOrdersMap", world)
map:SetAttribute("MapId", "black_harbor")
map:SetAttribute("Width", 420)
map:SetAttribute("Depth", 340)
map:SetAttribute("ChartCount", 1)
map:SetAttribute("ChartCenter1", roblox.Vector3.new(0, 0, -85))
map:SetAttribute("ChartSize1", roblox.Vector3.new(86, 0, 88))
map:SetAttribute("ChartKind1", "Structure")
map:SetAttribute("ChartZone2", "Warehouse A")
map:SetAttribute("ChartZone5", "Customs Office")
frame()
assert(cover.Enabled and cover.Reticle.Visible)
do
	local minimap = find("TeamMinimap")
	local chart = minimap.Chart
	local outline = chart.Footprints.Structure
	local heading = chart.TeamMarkers.OwnHeading
	assert(minimap.Visible and heading.Rotation == 0)
	assert(math.abs(chart.Size.X.Scale / chart.Size.Y.Scale - 420 / 340) < 0.001)
	assert(math.abs(outline.Position.Y.Scale - 0.25) < 0.001 and math.abs(outline.Size.X.Scale - 86 / 420) < 0.001)
	assert(find("MatchNotice").Text == "Customs Office")
	local originalCamera = world.CurrentCamera.CFrame
	world.CurrentCamera.CFrame = roblox.CFrame.lookAt(roblox.Vector3.zero, roblox.Vector3.new(1, 0, 0))
	rootPart.Position = roblox.Vector3.new(0, 0, -85)
	local npcTeam = create("Team", "Harrow")
	partner.Team = team
	partner:SetAttribute("InMatch", true)
	local allyCharacter = create("Model", "AllyCharacter", world)
	partner.Character = allyCharacter
	local allyHumanoid = create("Humanoid", "Humanoid", allyCharacter)
	allyHumanoid.Health = 100
	local allyRoot = create("Part", "HumanoidRootPart", allyCharacter)
	allyRoot.Position = roblox.Vector3.new(21, 14, -85)
	frame()
	assert(math.abs(heading.Rotation - 90) < 0.001 and find("MatchNotice").Text == "Warehouse A")
	local ally = assert(chart.TeamMarkers.Friendly)
	assert(ally.Elevation.Text == "▲" and math.abs(ally.Position.X.Scale - 0.55) < 0.001)
	allyRoot.Position = roblox.Vector3.new(21, -14, -85)
	frame()
	assert(ally.Elevation.Text == "▼")
	allyHumanoid.Health = 0
	frame()
	assert(not chart.TeamMarkers.Friendly, "Eliminated teammates must disappear from the map.")
	allyHumanoid.Health = 100
	partner.Team = npcTeam
	frame()
	assert(not chart.TeamMarkers.Friendly, "Opponent positions must never appear in the minimap.")
	state:SetAttribute("MapId", "whiteout")
	frame()
	assert(not minimap.Visible, "A stale streamed map must not appear during a map change.")
	state:SetAttribute("MapId", "black_harbor")
	partner.Team, partner.Character = nil, nil
	partner:SetAttribute("InMatch", false)
	allyCharacter:Destroy()
	rootPart.Position = roblox.Vector3.zero
	world.CurrentCamera.CFrame = originalCamera
	frame()
end
do
	local blockedBy
	local projected = true
	local camera = world.CurrentCamera
	function camera:WorldToViewportPoint()
		return roblox.Vector3.new(25, 30, 45), projected
	end
	function world:Raycast(origin, _, params)
		assert(origin == camera.CFrame.Position and params.FilterType == roblox.Enum.RaycastFilterType.Exclude)
		assert(params.FilterDescendantsInstances[1] == player.Character and params.FilterDescendantsInstances[2] == camera)
		return blockedBy and { Instance = blockedBy }
	end
	local function spawnTeammate()
		local ally = create("Model", "MarkerTarget", world)
		local life = create("Humanoid", "Humanoid", ally)
		life.Health = 100
		local head = create("Part", "Head", ally)
		head.Position = roblox.Vector3.new(0, 1, -45)
		partner.Character = ally
		return ally, life, head
	end
	local function marker()
		return playerGui:FindFirstChild("HostileOrdersTeammateMarker")
	end
	local ally, life, head = spawnTeammate()
	partner.Team = create("Team", "Harrow")
	partner:SetAttribute("InMatch", true)
	frame()
	assert(not marker(), "Enemy players cannot receive a marker.")
	partner.Team = team
	partner:SetAttribute("InMatch", false)
	frame()
	assert(not marker(), "Only active match participants can receive a marker.")
	partner:SetAttribute("InMatch", true)
	frame()
	local badge = assert(marker())
	assert(badge.Enabled and badge.Adornee == head and badge.AlwaysOnTop == false and #badge:GetChildren() == 2)
	local wall = create("Part", "Precinct Wall", map)
	blockedBy = wall
	frame()
	assert(not badge.Enabled, "The line of sight check hides allies behind cover.")
	blockedBy = head
	frame()
	assert(badge.Enabled, "The ally's own geometry is a valid line of sight hit.")
	blockedBy = nil
	projected = false
	frame()
	assert(not badge.Enabled, "Off-screen characters must not render markers.")
	projected = true
	head.Position = roblox.Vector3.new(0, 1, -120)
	frame()
	assert(not badge.Enabled, "Long-distance ally positions must not render markers.")
	head.Position = roblox.Vector3.new(0, 1, -45)
	state:SetAttribute("Mode", "Hardcore")
	frame()
	assert(badge.Enabled and not find("TeamMinimap").Visible and not cover.Reticle.Visible,
		"Hardcore retains the ally cue with its reduced HUD.")
	state:SetAttribute("Mode", "Standard")
	player.Character:SetAttribute("FlashUntil", time + 1)
	frame()
	assert(not marker(), "A flash should also obscure ally identification.")
	player.Character:SetAttribute("FlashUntil", 0)
	frame()
	assert(marker().Enabled)
	input("Pause")
	assert(not marker() and find("Resume"), "Menus must hide the ally marker.")
	click("Resume")
	assert(marker().Enabled)
	humanoid.Health = 0
	frame()
	assert(not marker(), "Eliminated viewers cannot see ally markers.")
	humanoid.Health = 100
	life.Health = 0
	frame()
	assert(not marker(), "An eliminated teammate cannot have an overhead marker.")
	ally:Destroy()
	partner.Character = nil
	partner:SetAttribute("InMatch", false)
	frame()
	assert(not marker())
	local returned, _, newHead = spawnTeammate()
	partner:SetAttribute("InMatch", true)
	frame()
	assert(marker().Enabled and marker().Adornee == newHead, "Reconnect and respawn bind to the new head only.")
	state:SetAttribute("MapId", "whiteout")
	frame()
	assert(not marker(), "A stale streamed arena cannot provide a line of sight.")
	state:SetAttribute("MapId", "black_harbor")
	frame()
	assert(marker().Enabled)
	player:SetAttribute("InRange", true)
	frame()
	assert(not marker(), "Markers belong to Team Deathmatch only.")
	player:SetAttribute("InRange", false)
	partner.Team, partner.Character = nil, nil
	partner:SetAttribute("InMatch", false)
	returned:Destroy()
	wall:Destroy()
	world.Raycast = nil
	camera.WorldToViewportPoint = nil
	frame()
end
local beforeInspect = combat.LastAction
input("Inspect")
assert(player.Character:GetAttribute("LocalInspectPulse") == 1 and combat.LastAction == beforeInspect)
input("Fire")
assert(combat.LastAction[1] == "Fire" and combat.LastAction[2] == roblox.CFrame.identity.LookVector)
assert(player.Character:GetAttribute("LocalInspectPulse") == 0)
buttonActions.HostileOrdersFire("Fire", roblox.Enum.UserInputState.End)
local gamepadAim = { KeyCode = roblox.Enum.KeyCode.ButtonL2 }
local aimAction = buttonActions.HostileOrdersAim
aimAction("Aim", roblox.Enum.UserInputState.Begin, gamepadAim)
assert(movement.LastAction[1] == "Aim" and movement.LastAction[2] == true)
aimAction("Aim", roblox.Enum.UserInputState.End, gamepadAim)
assert(movement.LastAction[2] == true, "Toggled aim persists after release")
aimAction("Aim", roblox.Enum.UserInputState.Begin, gamepadAim)
assert(movement.LastAction[2] == false)
do
	state:SetAttribute("MatchId", "scoreboard-fixture")
	state:SetAttribute("Rookwell", 9)
	state:SetAttribute("Harrow", 7)
	local roster = create("Folder", "ScoreboardRoster", state)
	roster:SetAttribute("MatchId", "old-match")
	local function addRow(id, name, faction, kills, deaths, assists, connected)
		local row = create("Folder", tostring(id), roster)
		for key, value in pairs({ UserId = id, DisplayName = name, Team = faction, Kills = kills, Deaths = deaths,
			Assists = assists, Connected = connected }) do
			row:SetAttribute(key, value)
		end
		return row
	end
	addRow(player.UserId, player.DisplayName, "Rookwell", 2, 1, 1, true)
	local departed = addRow(21, "Departed player", "Rookwell", 1, 3, 4, false)
	addRow(22, "Tie by kills", "Rookwell", 2, 4, 2, true)
	addRow(23, "Tie by ID", "Rookwell", 2, 4, 2, true)
	addRow(24, "Another player", "Rookwell", 0, 3, 1, true)
	addRow(25, "Past the first page", "Rookwell", 0, 1, 0, true)
	addRow(26, "Harrow player", "Harrow", 1, 2, 1, true)
	input("Scoreboard")
	assert(find("ScoreboardFooter").Text == "Loading match roster…", "The previous match's score must never show in a new match.")
	roster:SetAttribute("MatchId", "scoreboard-fixture")
	frame()
	local rows = assert(find("Rows"))
	local rookwell = rows.Rookwell
	assert(rookwell.TeamScore.Text == "9" and rows.Harrow.TeamScore.Text == "7")
	assert(rookwell.Row1:FindFirstChild("name").Text == "Tie by kills" and rookwell.Row2:FindFirstChild("name").Text == "Tie by ID")
	assert(rookwell.Row3:FindFirstChild("name").Text == "Departed player" and rookwell.Row3.score.Text == "300"
		and rookwell.Row3.status.Text == "LEFT", "Assists must affect sort order, and absent players must keep their scores.")
	departed:SetAttribute("Connected", true)
	frame()
	assert(rookwell.Row3.status.Text == "IN MATCH", "A reconnect must update its existing row.")
	auditMenu("Scoreboard")
	click("ScoreboardNext")
	assert(rookwell.Row1:FindFirstChild("name").Text == "Past the first page" and not rookwell.Row2.Visible)
	click("ScoreboardPrevious")
	assert(rookwell.Row1:FindFirstChild("name").Text == "Tie by kills")
	click("Back")
	roster:Destroy()
	state:SetAttribute("MatchId", "")
end
do
	local pause = buttonActions.HostileOrdersPause
	local begin = roblox.Enum.UserInputState.Begin
	local up = { KeyCode = roblox.Enum.KeyCode.DPadUp }
	local menu = { KeyCode = roblox.Enum.KeyCode.ButtonStart }
	local keyboardPause = { KeyCode = roblox.Enum.KeyCode.P }
	local pass, sink = roblox.Enum.ContextActionResult.Pass, roblox.Enum.ContextActionResult.Sink
	assert(pause("Pause", begin, up) == sink and find("Resume"), "D-pad Up opens the match menu during play.")
	local selection = service.GuiService.SelectedObject
	assert(pause("Pause", begin, up) == pass and find("Resume") and service.GuiService.SelectedObject == selection,
		"D-pad Up must pass through for native focus inside the match menu.")
	click("ChangeClass")
	local picker = assert(find("DeploymentClasses"))
	assert(pause("Pause", begin, up) == pass and find("DeploymentClasses") == picker,
		"D-pad Up must pass through inside the class picker.")
	local back = buttonActions.HostileOrdersBack
	assert(back("Back", begin, { KeyCode = roblox.Enum.KeyCode.ButtonB }) == sink and find("Resume"))
	assert(pause("Pause", begin, menu) == sink and not find("Resume"), "Menu still closes the match menu.")
	assert(pause("Pause", begin, keyboardPause) == sink and find("Resume"), "P still opens the match menu.")
	assert(pause("Pause", begin, keyboardPause) == sink and not find("Resume"), "P still closes the match menu.")
end
assert(not find("EquipmentReadout").Visible, "The HUD must wait for the active character's equipment to replicate.")
player.Character:SetAttribute("LethalName", "Frag Grenade")
player.Character:SetAttribute("TacticalName", "Flashbang")
player.Character:SetAttribute("LethalReady", true)
player.Character:SetAttribute("TacticalReady", true)
frame()
assert(find("EquipmentReadout").Visible and find("LethalName").Text == "Frag Grenade" and find("TacticalName").Text == "Flashbang")
assert(find("LethalHint").Visible and find("LethalHint").Text == "RB" and find("TacticalHint").Visible and find("TacticalHint").Text == "LB")
assert(find("LethalCount").Text == "1" and find("TacticalCount").Text == "1")
service.UserInputService.PreferredInput = roblox.Enum.PreferredInput.Touch
service.UserInputService:GetPropertyChangedSignal("PreferredInput"):Fire()
frame()
assert(find("TouchActions").Visible and find("TouchFIRE").Text == "FIRE")
assert(find("EquipmentReadout").Visible and not find("LethalHint").Visible and not find("TacticalHint").Visible)
player.Character:SetAttribute("LethalReady", false)
frame()
assert(find("LethalCount").Text == "0" and find("TacticalCount").Text == "1" and find("TouchFIRE").Visible)
do
	local roster = runModule(shared.Arsenal)
	local assault, nextClass = roster.Presets[1], roster.Presets[2]
	local olderClass = table.clone(assault)
	olderClass.displayName = nil
	local priorCustomSlot = profile.State.customLoadouts["5"]
	profile.State.customLoadouts["5"] = olderClass
	player:SetAttribute("ClassId", assault.id)
	player:SetAttribute("ClassSelectionRevision", 0)
	player.Character:SetAttribute("DeployedClassId", assault.id)
	click("Pause")
	click("ChangeClass")
	auditMenu("Deployment class picker")
	assert(find("DeployedClass").Text:find(assault.displayName, 1, true))
	assert(find("DeployPreset2").Text:find(roster.getWeapon(nextClass.primaryId).displayName, 1, true))
	assert(find("DeployCustom5").Selectable and find("DeployCustom5").Text:find("Custom 5", 1, true),
		"Older custom classes without a saved name still need a usable selection.")
	local previousKit = player.Character:GetAttribute("WeaponId")
	click("DeployPreset2")
	action("Class", nextClass.id)
	frame()
	assert(find("NextSpawnClass").Text:find(assault.displayName, 1, true), "A local button press must not claim confirmation.")
	player:SetAttribute("ClassId", nextClass.id)
	player:SetAttribute("ClassSelectionRevision", 1)
	frame()
	assert(find("NextSpawnClass").Text:find(nextClass.displayName, 1, true))
	assert(find("DeployedClass").Text:find(assault.displayName, 1, true) and player.Character:GetAttribute("WeaponId") == previousKit)
	click("DeployPreset3")
	action("Class", roster.Presets[3].id)
	player:SetAttribute("ClassSelectionNotice", "This class is unavailable.")
	player:SetAttribute("ClassSelectionRevision", 2)
	frame()
	assert(find("DeploymentStatus").Text:find("This class is unavailable.", 1, true))
	click("DeployPreset3")
	assert(find("DeploymentStatus").Text:find("Requesting", 1, true))
	player:SetAttribute("ClassSelectionRevision", 3)
	frame()
	assert(find("DeploymentStatus").Text:find("This class is unavailable.", 1, true), "An identical denial needs a fresh acknowledgement.")
	player:SetAttribute("ClassSelectionNotice", "")
	click("DeployPreset3")
	for _ = 1, 29 do frame() end
	assert(find("DeploymentStatus").Text:find("try again", 1, true), "A missing reply should leave visible retry feedback.")
	assert(find("NextSpawnClass").Text:find(nextClass.displayName, 1, true), "An unconfirmed request must not replace the queued class.")
	profile.State.customLoadouts["5"] = priorCustomSlot
	click("Back")
	assert(find("Resume"), "Backing out of class selection from Pause should return to Pause.")
	click("Resume")

	humanoid.Health = 0
	player:SetAttribute("RespawnAt", time + 3)
	frame()
	assert(find("RespawnClass").Visible, "Touch players need a class shortcut on the redeployment screen.")
	click("RespawnClass")
	assert(find("DeploymentClasses") and not find("MatchHud").Visible)
	input("Back")
	assert(not find("DeploymentClasses") and find("RespawnClass").Visible)

	service.UserInputService.PreferredInput = roblox.Enum.PreferredInput.Gamepad
	service.UserInputService:GetPropertyChangedSignal("PreferredInput"):Fire()
	frame()
	assert(find("RespawnClass").Text:find("D-PAD LEFT", 1, true))
	input("ActivitySecondary")
	local picker = assert(find("DeploymentClasses"))
	assert(service.GuiService.SelectedObject and service.GuiService.SelectedObject:IsDescendantOf(picker),
		"Using the controller shortcut must focus a class.")
	humanoid.Health = 100
	player:SetAttribute("RespawnAt", 0)
	player.Character:SetAttribute("DeployedClassId", nextClass.id)
	frame()
	assert(find("DeployedClass").Text:find(nextClass.displayName, 1, true), "The picker should follow the server's deployed class change.")
	input("Back")
	assert(not find("RespawnClass").Visible and not find("DeploymentClasses"))
	service.UserInputService.PreferredInput = roblox.Enum.PreferredInput.Touch
	service.UserInputService:GetPropertyChangedSignal("PreferredInput"):Fire()
	frame()
end
do
	local safe = find("Screen")
	local original = safe.AbsoluteSize
	state:SetAttribute("FeedAttacker", "First Player")
	state:SetAttribute("FeedVictim", "Second Player")
	state:SetAttribute("FeedSequence", (state:GetAttribute("FeedSequence") or 0) + 1)
	for _, dimensions in ipairs(compactSizes) do
		safe.AbsoluteSize = roblox.Vector2.new(table.unpack(dimensions))
		safe:GetPropertyChangedSignal("AbsoluteSize"):Fire()
		frame()
		local clock, pause = find("MatchClock"), find("Pause")
		local minimap = find("TeamMinimap")
		assert(clock.Position.X.Offset + clock.Size.X.Offset < pause.Position.X.Offset, "Score does not overlap pause.")
		assert(minimap.Position.X.Offset + minimap.Size.X.Offset < clock.Position.X.Offset, "Minimap does not overlap score.")
		local notice, elimination = find("MatchNotice"), find("EliminationFeed1")
		assert(elimination.Visible and notice.Position.X.Offset + notice.Size.X.Offset < elimination.Position.X.Offset,
			"The current area and kill feed must have separate space.")
	end
	safe.AbsoluteSize = original
	safe:GetPropertyChangedSignal("AbsoluteSize"):Fire()
	frame()
end
assert(find("TouchFIRE").Position.X.Scale < 0.25, "Left-side touch settings are applied to the in-match HUD.")
local expectedFireX, expectedFireY = runModule(client.TouchLayout).bounds("fire", find("TouchActions").AbsoluteSize, profile.State.settings)
assert(math.abs(find("TouchFIRE").Position.X.Scale - expectedFireX) < 0.001
	and math.abs(find("TouchFIRE").Position.Y.Scale - expectedFireY) < 0.001, "Gameplay must use the applied editor position.")
local touchInspect = assert(find("TouchINSPECT"))
touchInspect.InputBegan:Fire({ UserInputType = roblox.Enum.UserInputType.Touch })
assert(player.Character:GetAttribute("LocalInspectPulse") == 1 and touchInspect.Position.X.Scale < 0.40)
click("Scoreboard")
assert(find("Rows"))
click("Back")
service.UserInputService.PreferredInput = roblox.Enum.PreferredInput.Gamepad
service.UserInputService:GetPropertyChangedSignal("PreferredInput"):Fire()
state:SetAttribute("Mode", "Hardcore")
frame()
assert(not cover.Reticle.Visible and not find("TeamMinimap").Visible and not find("Ammo").Visible)
assert(not find("EquipmentReadout").Visible, "Hardcore keeps the equipment readout hidden.")
local veil = assert(cover:FindFirstChild("FlashEffect"))
player.Character:SetAttribute("FlashUntil", time + 0.35)
frame()
assert(veil.Visible and veil.BackgroundColor3 == roblox.Color3.fromRGB(28, 36, 42),
	"Reduced flashes must preserve the tactical impairment.")
for _ = 1, 4 do frame() end
assert(not veil.Visible, "Flashbang veil outlasted the server expiry.")

state:SetAttribute("MatchId", "test-result-13")
state:SetAttribute("Phase", "Results")
state:SetAttribute("Winner", "Rookwell")
state:SetAttribute("Rookwell", 50)
state:SetAttribute("Harrow", 27)
state:SetAttribute("Remaining", 7)
player:SetAttribute("Kills", 6)
player:SetAttribute("Deaths", 1)
player:SetAttribute("Assists", 2)
player:SetAttribute("LastMatchId", "stale-result")
player:SetAttribute("LastMatchXP", 99999)
player:SetAttribute("LastMatchRewardStatus", "Awarded")
player:SetAttribute("LastMatchSaveStatus", "saved")
lobby.OnClientEvent:Fire("MatchReceipt", { matchId = "stale-result", playerXP = 99999, status = "saved" })
frame()
action("GetMatchReceipt")
assert(find("ResultsWinner").Text == "Rookwell Defense Group wins")
assert(find("ResultsCountdown").Text == "Lobby in 7s")
assert(find("ResultsSaveStatus").Text == "Waiting for the match receipt…")
assert(find("ResultsTotalXP").Text == "MATCH REWARDS")
assert(not find("XPValueeliminationXP").Visible)
auditMenu("Post-match Results")
do
	state:SetAttribute("Mode", "Hardcore")
	assert(find("ResultsReplay").Text == "PLAY AGAIN")
	click("ResultsReplay")
	action("ResultsReplay", "test-result-13", true)
	frame()
	assert(find("ResultsReplay").Text == "PLAY AGAIN", "The next queue should stay unconfirmed until the server replies.")
	player:SetAttribute("ResultsReplay", true)
	frame()
	assert(find("ResultsReplay").Text == "CANCEL QUEUE" and find("ResultsReplayNotice").Text:find("Hardcore TDM", 1, true))
	click("ResultsReplay")
	action("ResultsReplay", "test-result-13", false)
	player:SetAttribute("ResultsReplay", false)
	player:SetAttribute("PartySize", 2)
	player:SetAttribute("PartyLeader", partner.UserId)
	frame()
	assert(not find("ResultsReplay").Visible and find("ResultsReplayNotice").Text == "The party leader can queue again.")
	click("ResultsLobby")
	action("ResultsLobby", "test-result-13")
	player:SetAttribute("PartySize", 1)
	player:SetAttribute("PartyLeader", 0)
	frame()
end
player:SetAttribute("LastMatchId", "test-result-13")
player:SetAttribute("LastMatchXP", 1100)
player:SetAttribute("LastMatchSaveStatus", "pending")
frame()
assert(find("ResultsTotalXP").Text == "+1100 MATCH XP")
assert(not find("XPValueeliminationXP").Visible, "A summary does not fabricate reward lines while receipt is in flight.")

local receipt = {
	matchId = "test-result-13",
	status = "pending",
	outcome = "win",
	playerXP = 1100,
	breakdown = { eliminationXP = 600, assistXP = 100, completionXP = 250, victoryXP = 150, drawXP = 0 },
	rankBefore = { rank = 5, xp = 300, xpRequired = 700 },
	rankAfter = { rank = 6, xp = 700, xpRequired = 750 },
	unlocks = { { id = "unlock-example", name = "Mock earned attachment", kind = "attachment" } },
	weapons = {
		{ id = "a", name = "Weapon A", xp = 175, levelBefore = 1, levelAfter = 2, xpBefore = 210, xpAfter = 85 },
		{ id = "b", name = "Weapon B", xp = 375, levelBefore = 2, levelAfter = 3, xpBefore = 120, xpAfter = 10 },
		{ id = "c", name = "Weapon C", xp = 100, levelBefore = 8, levelAfter = 8, xpBefore = 100, xpAfter = 200 },
		{ id = "d", name = "Weapon D", xp = 30, levelBefore = 30, levelAfter = 30, xpBefore = 0, xpAfter = 0, appliedXP = 0 },
	},
	challenges = { { id = "challenge-example", name = "Complete matches", cadence = "daily", before = 1, after = 2, target = 2, completed = true } },
	kills = 6,
	deaths = 1,
	assists = 2,
}
lobby.OnClientEvent:Fire("MatchReceipt", receipt)
frame()
assert(find("ResultsTotalXP").Text == "+1100 MATCH XP")
assert(find("XPValueeliminationXP").Visible and find("XPValueeliminationXP").Text == "+600 XP")
assert(find("XPValuedrawXP").Text == "+0 XP")
assert(find("ResultsRank").Text == "Rank 5 → 6" and find("ResultsRankXP").Text == "700 / 750 rank XP")
assert(find("ResultsSaveStatus").Text == "Applied   •   Profile save pending")
assert(find("ResultsItemName1").Text == "Mock earned attachment")
click("ResultsTabweapons")
assert(find("ResultsItemName1").Text == "Weapon B" and find("ResultsItemValue1").Text == "+375 XP")
click("ResultsNext")
assert(find("ResultsItemName1").Text == "Weapon D" and find("ResultsPage").Text == "Page 2 / 2")
assert(find("ResultsItemDetail1").Text == "Level 30   •   0 XP applied")
click("ResultsTabchallenges")
assert(find("ResultsItemValue1").Text == "1 → 2 / 2")
local savedReceipt = table.clone(receipt)
savedReceipt.status = "saved"
lobby.OnClientEvent:Fire("MatchReceipt", savedReceipt)
frame()
assert(find("ResultsSaveStatus").Text == "Saved to profile")
lobby.OnClientEvent:Fire("MatchReceipt", receipt)
frame()
assert(find("ResultsSaveStatus").Text == "Saved to profile", "A stale pending receipt cannot replace saved status")
local finishedRoster = create("Folder", "ScoreboardRoster", state)
finishedRoster:SetAttribute("MatchId", "test-result-13")
local finalRow = create("Folder", "21", finishedRoster)
for key, value in pairs({ UserId = 21, DisplayName = "Departed player", Team = "Harrow", Kills = 4, Deaths = 5, Assists = 1,
	Connected = false }) do
	finalRow:SetAttribute(key, value)
end
click("Scoreboard")
local finalHarrow = assert(find("Rows")).Harrow
assert(finalHarrow.TeamScore.Text == "27" and finalHarrow.Row1.status.Text == "LEFT" and finalHarrow.Row1.score.Text == "450")
click("Back")
finishedRoster:Destroy()
assert(find("ResultsTotalXP").Text == "+1100 MATCH XP")
state:SetAttribute("MatchId", "unavailable-result")
lobby.OnClientEvent:Fire("MatchReceipt", { matchId = "unavailable-result", status = "unavailable" })
frame()
assert(find("ResultsSaveStatus").Text == "Match rewards unavailable")
assert(not find("XPValueeliminationXP").Visible and find("ResultsTotalXP").Text == "MATCH REWARDS")
state:SetAttribute("MatchId", "session-result")
lobby.OnClientEvent:Fire("MatchReceipt", {
	matchId = "session-result", status = "session", playerXP = 250, appliedPlayerXP = 0,
	rankBefore = { rank = 100, xp = 0, xpRequired = 0 },
	rankAfter = { rank = 100, xp = 0, xpRequired = 0 },
})
frame()
assert(find("ResultsSaveStatus").Text == "Applied for this playtest session")
assert(find("ResultsRankXP").Text == "Max rank   •   0 XP applied" and not find("ResultsRankTrack").Visible)

player:SetAttribute("InMatch", false)
state:SetAttribute("Phase", "Waiting")
frame()
click("Party")
auditMenu("Party")
click("Invite34")
action("PartyInvite", 34)
click("Back")
click("Loadouts")
auditMenu("Loadouts")
click("Custom1")
click("PickprimaryId")
assert(find("WeaponSelectionPreview") and find("ModelViewport").CurrentCamera, "Weapon preview should be backed by a viewport camera")
click("Item1")
click("UseWeapon")
click("Gunsmith1")
assert(find("GunsmithPreview") and find("HostileOrdersWeapon"))
assert(find("TestInRange"), "Gunsmith did not provide a firing-range shortcut")
do
	local lastProfileCall = profile.LastAction
	local previousInput = service.UserInputService.PreferredInput
	service.UserInputService.PreferredInput = roblox.Enum.PreferredInput.Touch
	service.UserInputService:GetPropertyChangedSignal("PreferredInput"):Fire()
	click("Category1")
	click("Attachment1")
	assert(find("AttachmentOptics") and find("AttachmentPreviewName").Text == "Reflex")
	assert(find("GunsmithRatingaccuracy").Text:find("75 → 80", 1, true))
	assert(find("GunsmithRatinghandling").Text:find("68 → 65", 1, true))
	assert(find("ApplyAttachment").Active and profile.LastAction == lastProfileCall)
	auditMenu("Touch gunsmith comparison")
	click("Back")
	assert(not find("AttachmentOptics") and find("GunsmithRatingaccuracy").Text:find("75 → 75", 1, true),
		"Leaving a preview should not change the draft")
	click("Category1")
	click("Attachment1")
	click("ApplyAttachment")
	assert(find("AttachmentOptics") and find("ApplyAttachment").Text == "CURRENT FIT")
	assert(profile.LastAction == lastProfileCall, "Equipping into a draft must not write to the profile")
	local arsenal = runModule(shared.Arsenal)
	local primary = arsenal.getWeapon("weapon.ar.01")
	local weaponProgress = profile.State.weaponProgressById[primary.id]
	local originalLevel = weaponProgress.level
	weaponProgress.level = 1
	service.UserInputService.PreferredInput = roblox.Enum.PreferredInput.Gamepad
	service.UserInputService:GetPropertyChangedSignal("PreferredInput"):Fire()
	local locked = find("Attachment2")
	locked.SelectionGained:Fire()
	local required = arsenal.getAttachmentUnlockRank(primary.id, primary.compatibleAttachmentIds[2])
	assert(find("AttachmentPreviewName").Text == "Holographic"
		and find("ApplyAttachment").Text == "WEAPON LEVEL " .. required and not find("ApplyAttachment").Active)
	assert(find("GunsmithRatingrange").Text:find("65 → 70", 1, true) and find("GunsmithRatingaccuracy").Text:find("80 → 75", 1, true),
		"Replacement preview must compare against the currently fitted attachment")
	assert(locked.NextSelectionLeft == find("ApplyAttachment") and find("ApplyAttachment").NextSelectionRight == locked)
	click("ApplyAttachment")
	weaponProgress.level = originalLevel
	click("RemoveAttachment")
	assert(find("ApplyAttachment").Text == "REMOVE ATTACHMENT")
	assert(find("GunsmithRatingaccuracy").Text:find("80 → 75", 1, true))
	service.UserInputService.PreferredInput = previousInput
	service.UserInputService:GetPropertyChangedSignal("PreferredInput"):Fire()
end
click("Back")
click("Back")
click("SaveClass")
assert(#profile.State.customLoadouts["1"].attachments["weapon.ar.01"] == 1)
assert(profile.State.customLoadouts["1"].attachments["weapon.ar.01"][1] == "attachment.optics.01")
click("SelectCustom")
action("Class", "class.custom.1")
click("Back")
do
	local record = table.clone(profile.State.customLoadouts["1"])
	local original = profile.State.customLoadouts["5"]
	record.attachments = { ["weapon.ar.01"] = {
		"attachment.optics.01", "attachment.muzzles.01", "attachment.barrels.01", "attachment.underbarrels.01", "attachment.magazines.03",
	} }
	profile.State.customLoadouts["5"] = record
	click("Custom5")
	click("Gunsmith1")
	click("Category6")
	local arsenal = runModule(shared.Arsenal)
	local weapon = arsenal.getWeapon("weapon.ar.01")
	local stockIndex = table.find(weapon.compatibleAttachmentIds, "attachment.stocks.01")
	assert(stockIndex)
	click("Attachment" .. stockIndex)
	assert(find("ApplyAttachment").Text == "REMOVE ONE FIRST" and not find("ApplyAttachment").Active)
	assert(find("GunsmithMagazineReload").Text:find("Mag 35 → 35", 1, true), "A full preview must not silently discard the fitted magazine")
	click("Back")
	click("Category5")
	click("Attachment" .. table.find(weapon.compatibleAttachmentIds, "attachment.magazines.04"))
	assert(find("ApplyAttachment").Active and find("GunsmithMagazineReload").Text:find("Mag 35 → 39", 1, true),
		"A same-category replacement can preview and apply with all five slots in use")
	click("ApplyAttachment")
	assert(find("GunsmithMagazineReload").Text:find("Mag 39 → 39", 1, true))
	click("RemoveAttachment")
	click("ApplyAttachment")
	assert(find("GunsmithMagazineReload").Text:find("Mag 30 → 30", 1, true) and #record.attachments[weapon.id] == 5)
	click("Back")
	click("Back")
	click("Back")
	profile.State.customLoadouts["5"] = original
end
click("Back")
click("Barracks")
auditMenu("Barracks")
click("Operators")
auditMenu("Operators")
click("OperatorVega")
assert(find("OperatorModel") and find("OperatorPreview"):GetAttribute("OperatorId") == "operator.vega")
click("UseOperator")
assert(profile.State.selectedOperatorsByFaction["faction.rookwell"] == "operator.vega")
click("Back")
click("Camouflage")
click("CamouflageWeapon1")
local lastProfileAction = profile.LastAction
click("CamouflageFinish3")
assert(profile.LastAction == lastProfileAction, "Locked camouflage should not call the server")
assert(find("HostileOrdersWeapon"):GetAttribute("CamouflageFinish") == "camouflage.silver.weapon.ar.01")
click("CamouflageFinish2")
assert(profile.State.equippedCosmetics["weapon.ar.01"] == "camouflage.bronze.weapon.ar.01")
click("Back")
click("Back")
click("Back")
click("FiringRange")
action("Range")
player:SetAttribute("InRange", true)
player:SetAttribute("RangeDistance", "Mid")
player:SetAttribute("RangeMovement", "Stationary")
player:SetAttribute("RangeTargetHealth", 100)
service.UserInputService.PreferredInput = roblox.Enum.PreferredInput.Touch
frame()
assert(find("MatchNotice").Text == "Hold FIRE and drag to aim.")
player:SetAttribute("RangeShots", 4)
player:SetAttribute("RangeHits", 3)
player:SetAttribute("RangeKnockdowns", 1)
player:SetAttribute("RangeLastDamage", 37)
player:SetAttribute("RangeLastTimeToKill", 0.25)
frame()
assert(find("MatchClock"):FindFirstChild("Label").Text == "ACCURACY 75%  •  DOWN 1")
assert(find("MatchNotice").Text:find("DAMAGE", 1, true), "Practice results replace the touch gesture hint after firing.")
service.UserInputService.PreferredInput = roblox.Enum.PreferredInput.Gamepad
input("Pause")
auditMenu("Range Pause")
do
	local before = lobby.LastAction
	local original = assert(find("RangeOriginalShotAudio"))
	local creatorStore = assert(find("RangeCreatorStoreShotAudio"))
	local status = assert(find("RangeShotAudioStatus"))
	assert(original.NextSelectionRight == creatorStore and creatorStore.NextSelectionLeft == original)
	player.Character:SetAttribute("WeaponCategory", "ar")
	player:SetAttribute("HORangePreviewReady_ar", false)
	frame()
	assert(status.Text == "Preview unavailable • using original")
	player:SetAttribute("HORangePreviewReady_ar", true)
	frame()
	assert(status.Text == "Preview ready")
	click("RangeOriginalShotAudio")
	frame()
	assert(player:GetAttribute("HORangeOriginalShots") == true and status.Text == "")
	service.UserInputService.PreferredInput = roblox.Enum.PreferredInput.Touch
	auditMenu("Range Pause Touch")
	click("RangeCreatorStoreShotAudio")
	frame()
	assert(player:GetAttribute("HORangeOriginalShots") == false and status.Text == "Preview ready")
	player.Character:SetAttribute("WeaponCategory", "smg")
	frame()
	assert(status.Text == "Original audio for this weapon")
	assert(lobby.LastAction == before, "The local comparison should never send a server request")
	service.UserInputService.PreferredInput = roblox.Enum.PreferredInput.Gamepad
end
click("Resume")

-- Play a synthetic native camera update through the real pre/post ordering.
world.CurrentCamera.CameraSubject = humanoid
local gameplayLook = runModule(client.GameplayLook)
local camera = world.CurrentCamera
local eye = roblox.Vector3.new(2, 3.5, 1)
local start = roblox.CFrame.new(eye)
local nativePitch, nativeYaw = 0.04, 0.10
renderSteps.NativeFixtureCamera = {
	priority = roblox.Enum.RenderPriority.Camera.Value,
	callback = function()
		camera.CFrame = roblox.CFrame.new(eye) * roblox.CFrame.fromOrientation(nativePitch, nativeYaw, 0)
	end,
}
local function closeAngle(value, expected)
	assert(math.abs(value - expected) < 0.0001)
end

service.UserInputService.PreferredInput = roblox.Enum.PreferredInput.Touch
camera.CFrame = start
frame()
local yaw, pitch = gameplayLook.nativeDelta(start, camera.CFrame)
closeAngle(yaw, nativeYaw * 1.25)
closeAngle(pitch, nativePitch * -1.5)
assert(camera.CFrame.Position == eye and camera.CameraSubject == humanoid and camera.CameraType == roblox.Enum.CameraType.Custom)

service.UserInputService.PreferredInput = roblox.Enum.PreferredInput.KeyboardAndMouse
camera.CFrame = start
frame()
yaw, pitch = gameplayLook.nativeDelta(start, camera.CFrame)
closeAngle(yaw, nativeYaw * 1.25)
closeAngle(pitch, nativePitch * -1.5)
service.UserInputService.PreferredInput = roblox.Enum.PreferredInput.Touch
player.Character:SetAttribute("Aiming", true)
screen:SetAttribute("AimSensitivity", 0.5)
screen:SetAttribute("ScopeSensitivity", 0.25)
player.Character:SetAttribute("WeaponCategory", "ar")
camera.CFrame = start
frame()
local normalAim, normalPitch = gameplayLook.nativeDelta(start, camera.CFrame)
closeAngle(normalAim, nativeYaw * 0.5)
closeAngle(normalPitch, nativePitch * -1.75)
local ironFov = camera.FieldOfView
player.Character:SetAttribute("WeaponAttachments", "attachment.optics.05")
camera.CFrame = start
frame()
local scopeAim, scopePitch = gameplayLook.nativeDelta(start, camera.CFrame)
closeAngle(scopeAim, nativeYaw * 0.25)
closeAngle(scopePitch, nativePitch * -1.25)
assert(camera.FieldOfView < ironFov, "A magnified scope should narrow the camera beyond regular ADS, even with reduced motion.")
local scopedFov = camera.FieldOfView
player.Character:SetAttribute("Reloading", true)
camera.CFrame = start
frame()
local reloadYaw, reloadPitch = gameplayLook.nativeDelta(start, camera.CFrame)
closeAngle(reloadYaw, nativeYaw * 1.25)
closeAngle(reloadPitch, nativePitch * -1.5)
assert(camera.FieldOfView == screen:GetAttribute("BaseFOV"), "Lowering the optic to reload should release ADS zoom.")
player.Character:SetAttribute("Reloading", false)
player.Character:SetAttribute("WeaponCategory", "sniper")
player.Character:SetAttribute("WeaponAttachments", "attachment.optics.01")
camera.CFrame = start
frame()
local reflexAim, reflexPitch = gameplayLook.nativeDelta(start, camera.CFrame)
closeAngle(reflexAim, nativeYaw * 0.5)
closeAngle(reflexPitch, nativePitch * -1.75)
assert(camera.FieldOfView == ironFov and camera.FieldOfView > scopedFov, "A mounted reflex must override the stock sniper scope.")
player.Character:SetAttribute("Aiming", false)
player.Character:SetAttribute("WeaponCategory", "ar")
player.Character:SetAttribute("WeaponAttachments", nil)

do
	local inputService = service.UserInputService
	local fireButton = assert(find("TouchFIRE"))
	local function newFinger()
		local finger = create("InputObject")
		finger.UserInputType = roblox.Enum.UserInputType.Touch
		finger.UserInputState = roblox.Enum.UserInputState.Begin
		return finger
	end
	local function drag(finger, x, y)
		finger.Delta = roblox.Vector3.new(x, y, 0)
		inputService.TouchMoved:Fire(finger, true)
	end
	local function fireFrame()
		camera.CFrame = start
		frame()
	end

	camera.ViewportSize = roblox.Vector2.new(900, 450)
	player.Character:SetAttribute("Automatic", false)
	local savedPitch, savedYaw = nativePitch, nativeYaw
	nativePitch, nativeYaw = 0, 0
	local trigger, other = newFinger(), newFinger()
	camera.CFrame = start
	local before = combat.LastAction
	fireButton.InputBegan:Fire(trigger)
	assert(combat.LastAction ~= before and combat.LastAction[1] == "Fire", "Fire should shoot on the initial touch.")
	local initialShot = combat.LastAction
	fireButton.InputBegan:Fire(other)
	drag(other, 180, 160)
	inputService.InputEnded:Fire(other, true)
	drag(trigger, 45, -15)
	fireFrame()
	yaw, pitch = gameplayLook.nativeDelta(start, camera.CFrame)
	closeAngle(yaw, -math.rad(12) * 1.25)
	closeAngle(pitch, -math.rad(4) * 1.5)
	assert(combat.LastAction == initialShot, "Holding Fire must respect the trigger cadence.")
	nativeYaw = 0.12
	drag(trigger, 15, 0)
	fireFrame()
	yaw = gameplayLook.nativeDelta(start, camera.CFrame)
	closeAngle(yaw, (0.12 - math.rad(4)) * 1.25)
	assert(combat.LastAction ~= initialShot and combat.LastAction[1] == "Fire"
		and combat.LastAction[2] == camera.CFrame.LookVector, "Repeated fire must use the newly aimed camera direction.")
	local heldShot = combat.LastAction
	inputService.InputEnded:Fire(trigger, true)
	for _ = 1, 3 do fireFrame() end
	assert(combat.LastAction == heldShot, "Lifting off outside the button must stop repeat fire.")

	player.Character:SetAttribute("FireTriggerInterval", 0.60)
	local burstTrigger = newFinger()
	fireButton.InputBegan:Fire(burstTrigger)
	local burstShot = combat.LastAction
	assert(burstShot ~= heldShot)
	screen:SetAttribute("LookSensitivity", 1)
	screen:SetAttribute("LookSensitivityY", 1)
	screen:SetAttribute("InvertLookY", false)
	drag(burstTrigger, 30, 15)
	fireFrame()
	yaw, pitch = gameplayLook.nativeDelta(start, camera.CFrame)
	closeAngle(yaw, nativeYaw - math.rad(8))
	closeAngle(pitch, -math.rad(4))
	screen:SetAttribute("LookSensitivity", 1.25)
	screen:SetAttribute("LookSensitivityY", 1.5)
	screen:SetAttribute("InvertLookY", true)
	for _ = 1, 4 do fireFrame() end
	assert(combat.LastAction == burstShot, "A held burst weapon must wait for its full burst cadence.")
	for _ = 1, 2 do fireFrame() end
	assert(combat.LastAction ~= burstShot, "A held burst weapon should send the next trigger pull.")
	local beforeCancel = combat.LastAction
	drag(burstTrigger, 70, 60)
	burstTrigger.UserInputState = roblox.Enum.UserInputState.Cancel
	burstTrigger:GetPropertyChangedSignal("UserInputState"):Fire()
	for _ = 1, 7 do fireFrame() end
	assert(combat.LastAction == beforeCancel, "A canceled touch must stop fire without relying on InputEnded.")
	yaw = gameplayLook.nativeDelta(start, camera.CFrame)
	closeAngle(yaw, nativeYaw * 1.25)
	player.Character:SetAttribute("FireTriggerInterval", nil)

	local interrupted = newFinger()
	fireButton.InputBegan:Fire(interrupted)
	local beforeFocusLoss = combat.LastAction
	assert(beforeFocusLoss ~= beforeCancel)
	drag(interrupted, 45, 30)
	inputService.WindowFocusReleased:Fire()
	for _ = 1, 3 do fireFrame() end
	assert(combat.LastAction == beforeFocusLoss, "Losing focus must clear held Fire and pending drag.")
	inputService.WindowFocused:Fire()

	local oldFire = newFinger()
	fireButton.InputBegan:Fire(oldFire)
	local beforeInputSwap = combat.LastAction
	assert(beforeInputSwap ~= beforeFocusLoss)
	drag(oldFire, 45, 30)
	inputService.PreferredInput = roblox.Enum.PreferredInput.Gamepad
	inputService:GetPropertyChangedSignal("PreferredInput"):Fire()
	inputService.PreferredInput = roblox.Enum.PreferredInput.Touch
	inputService:GetPropertyChangedSignal("PreferredInput"):Fire()
	drag(oldFire, 30, 15)
	fireFrame()
	yaw = gameplayLook.nativeDelta(start, camera.CFrame)
	closeAngle(yaw, nativeYaw * 1.25)
	for _ = 1, 3 do fireFrame() end
	assert(combat.LastAction == beforeInputSwap and oldFire:GetPropertyChangedSignal("UserInputState"):Count() == 0,
		"Switching input must discard the old fire touch and its drag even before the next frame.")

	local lowButton = assert(find("TouchLOW"))
	local stanceOwner, incidentalTouch = newFinger(), newFinger()
	local previousStance = movement.LastAction
	lowButton.InputBegan:Fire(stanceOwner)
	for _ = 1, 3 do fireFrame() end
	lowButton.InputBegan:Fire(incidentalTouch)
	inputService.InputEnded:Fire(incidentalTouch, true)
	assert(movement.LastAction == previousStance, "Another finger must not finish a held LOW press.")
	for _ = 1, 2 do fireFrame() end
	assert(movement.LastAction[1] == "Stance" and movement.LastAction[2] == "Prone", "The first LOW touch owns the hold timer.")
	local prone = movement.LastAction
	inputService.InputEnded:Fire(stanceOwner, true)
	assert(movement.LastAction == prone, "Releasing after a prone hold must not crouch again.")
	assert(stanceOwner:GetPropertyChangedSignal("UserInputState"):Count() == 0)

	local tap = newFinger()
	lowButton.InputBegan:Fire(tap)
	inputService.InputEnded:Fire(tap, true)
	assert(movement.LastAction ~= prone and movement.LastAction[1] == "Stance" and movement.LastAction[2] == "Crouch",
		"Lifting the tracked touch outside the button must finish a short press.")
	local crouched = movement.LastAction
	tap.UserInputState = roblox.Enum.UserInputState.End
	tap:GetPropertyChangedSignal("UserInputState"):Fire()
	assert(movement.LastAction == crouched, "Two release notifications must still produce one stance action.")

	local firing, canceledLow = newFinger(), newFinger()
	fireButton.InputBegan:Fire(firing)
	lowButton.InputBegan:Fire(canceledLow)
	local whileFiring = combat.LastAction
	canceledLow.UserInputState = roblox.Enum.UserInputState.Cancel
	canceledLow:GetPropertyChangedSignal("UserInputState"):Fire()
	for _ = 1, 6 do fireFrame() end
	assert(movement.LastAction == crouched, "Canceling LOW must leave no queued stance action.")
	assert(combat.LastAction ~= whileFiring and combat.LastAction[1] == "Fire", "Canceling LOW must not interrupt a held FIRE touch.")
	inputService.InputEnded:Fire(firing, true)

	local oldTouch = newFinger()
	lowButton.InputBegan:Fire(oldTouch)
	inputService.PreferredInput = roblox.Enum.PreferredInput.Gamepad
	inputService:GetPropertyChangedSignal("PreferredInput"):Fire()
	inputService.PreferredInput = roblox.Enum.PreferredInput.Touch
	inputService:GetPropertyChangedSignal("PreferredInput"):Fire()
	for _ = 1, 6 do fireFrame() end
	assert(movement.LastAction == crouched, "Switching to a controller must abandon the touch hold immediately.")

	local lostTouch = newFinger()
	lowButton.InputBegan:Fire(lostTouch)
	inputService.WindowFocusReleased:Fire()
	inputService.WindowFocused:Fire()
	for _ = 1, 6 do fireFrame() end
	assert(movement.LastAction == crouched, "A LOW touch that lost focus must never complete after returning.")

	player.Character:SetAttribute("Automatic", nil)
	nativePitch, nativeYaw = savedPitch, savedYaw
end

service.UserInputService.PreferredInput = roblox.Enum.PreferredInput.Gamepad
do
	local stanceAction = buttonActions.HostileOrdersStance
	local inputState = roblox.Enum.UserInputState
	local buttonB = { KeyCode = roblox.Enum.KeyCode.ButtonB }
	local beforeCancel = movement.LastAction
	stanceAction("Stance", inputState.Begin, buttonB)
	stanceAction("Stance", inputState.Cancel, buttonB)
	for _ = 1, 5 do frame() end
	assert(movement.LastAction == beforeCancel, "A canceled controller stance press should not crouch or go prone.")
	stanceAction("Stance", inputState.Begin, buttonB)
	stanceAction("Stance", inputState.End, buttonB)
	assert(movement.LastAction[1] == "Stance" and movement.LastAction[2] == "Crouch")
	stanceAction("Stance", inputState.Begin, buttonB)
	for _ = 1, 5 do frame() end
	assert(movement.LastAction[1] == "Stance" and movement.LastAction[2] == "Prone")
	stanceAction("Stance", inputState.End, buttonB)
	player.Character:SetAttribute("MovementState", "Sprint")
	stanceAction("Stance", inputState.Begin, buttonB)
	stanceAction("Stance", inputState.End, buttonB)
	assert(movement.LastAction[1] == "Slide")
	player.Character:SetAttribute("MovementState", "Stand")
end
camera.CFrame = start
service.UserInputService.AxisX = 0.1
frame()
yaw, pitch = gameplayLook.nativeDelta(start, camera.CFrame)
closeAngle(yaw, 0)
closeAngle(pitch, 0)
camera.CFrame = start
service.UserInputService.AxisX = 0.5
service.UserInputService.AxisY = 0.4
frame()
yaw, pitch = gameplayLook.nativeDelta(start, camera.CFrame)
local stickYaw, stickPitch = gameplayLook.thumbstickDelta(roblox.Vector2.new(0.5, 0.4), 0.20, 0.1, 1, 1)
closeAngle(yaw, stickYaw * 1.25)
closeAngle(pitch, stickPitch * -1.5)
service.UserInputService.AxisX = 0
service.UserInputService.AxisY = 0
screen:SetAttribute("LookSensitivity", 1)
screen:SetAttribute("LookSensitivityY", 1)
screen:SetAttribute("InvertLookY", false)
screen:SetAttribute("ControllerDeadzone", 0.15)
camera.CFrame = start
frame()
assert(camera.CFrame == roblox.CFrame.new(eye) * roblox.CFrame.fromOrientation(nativePitch, nativeYaw, 0), "Defaults keep the native view unchanged.")
screen:SetAttribute("LookSensitivity", 1.25)
screen:SetAttribute("LookSensitivityY", 1.5)
screen:SetAttribute("InvertLookY", true)
screen:SetAttribute("ControllerDeadzone", 0.20)
input("Pause")
camera.CFrame = start
frame()
assert(camera.CFrame == roblox.CFrame.new(eye) * roblox.CFrame.fromOrientation(nativePitch, nativeYaw, 0), "Pause menu does not tune the native view.")
renderSteps.NativeFixtureCamera = nil
assert(find("RangeStatsSummary").Text == "ACCURACY 75%  •  DOWN 1")
click("RangeDistanceFar")
action("RangeConfigure", "Distance", "Far")
click("RangeMovementMoving")
action("RangeConfigure", "Movement", "Moving")
click("RangeHealthHardcore")
action("RangeConfigure", "Health", "Hardcore")
click("RangeResetStats")
action("RangeConfigure", "ResetStats", true)
click("ExitRange")
action("ExitRange")
player:SetAttribute("InRange", false)
state:SetAttribute("ZombiesAvailable", true)
state:SetAttribute("CampaignAvailable", true)
player:SetAttribute("ZombiesInviteId", "offer-a")
player:SetAttribute("ZombiesInviteFrom", lobbyPlayer.UserId)
player:SetAttribute("ZombiesInviteName", lobbyPlayer.DisplayName)
player:SetAttribute("ZombiesInviteMap", "Dead Freight")
player:SetAttribute("ZombiesInviteExpiresAt", time + 25)
player:SetAttribute("QueueMode", "Standard")
frame()
assert(find("ZombiesInbox").Visible)
click("ZombiesInbox")
frame()
assert(not find("AcceptZombiesInvite").Selectable)
click("CancelQueueForInvite")
action("Leave")
player:SetAttribute("QueueMode", "")
frame()
click("AcceptZombiesInvite")
action("ZombiesAcceptInvite", "offer-a")
player:SetAttribute("ZombiesInviteId", "offer-b")
frame()
click("DeclineZombiesInvite")
action("ZombiesDeclineInvite", "offer-b")
player:SetAttribute("ZombiesInviteId", "")
player:SetAttribute("ZombiesReconnectOfferId", "regroup-1")
player:SetAttribute("ZombiesReconnectExpiresAt", time + 40)
player:SetAttribute("ZombiesReconnectMap", "dead_freight")
player:SetAttribute("ZombiesInviteId", "offer-overlay")
player:SetAttribute("ZombiesInviteExpiresAt", time + 60)
player:SetAttribute("QueueMode", "Standard")
frame()
assert(find("ZombiesReconnectOffer").Visible and find("ZombiesInbox").Visible, "A reconnect offer does not replace squad invitations.")
click("ZombiesReconnectOffer")
auditMenu("Zombies Reconnect")
assert(not find("ResumeZombiesSession").Selectable)
local blockedOfferAction = lobby.LastAction
click("ResumeZombiesSession")
assert(lobby.LastAction == blockedOfferAction)
player:SetAttribute("QueueMode", "")
frame()
click("ResumeZombiesSession")
action("ZombiesCrossReconnect", "regroup-1")
player:SetAttribute("ZombiesCrossQueueStatus", "Joining")
frame()
assert(find("ZombiesTransferStatus") and not find("DeclineZombiesReconnect"))
player:SetAttribute("ZombiesCrossQueueStatus", "Error")
player:SetAttribute("ZombiesReconnectNotice", "Could not reconnect. Try again.")
frame()
assert(find("ResumeZombiesSession"))
click("DeclineZombiesReconnect")
action("ZombiesCrossDeclineReconnect", "regroup-1")
player:SetAttribute("ZombiesReconnectExpiresAt", time - 1)
player:SetAttribute("ZombiesCrossQueueStatus", "")
player:SetAttribute("ZombiesReconnectNotice", "")
player:SetAttribute("ZombiesInviteId", "")
frame()
assert(not find("ZombiesReconnectOffer").Visible)
click("ComingSoon")
click("ZombiesMenu")
auditMenu("Zombies")
do
	local previousRank, previousXP, previousRecords = profile.State.zombiesRank, profile.State.zombiesXP, profile.State.zombiesRecords
	local previousPending = profile.State.savePending
	profile.State.zombiesRank = 4
	profile.State.zombiesXP = 225
	profile.State.zombiesRecords = {
		quarantine_zero = { highestRound = 15, kills = 240, revives = 3, extractions = 2, questComplete = true },
		dead_freight = { highestRound = 8, kills = 47, revives = 1 },
	}
	profile.State.savePending = true
	player:SetAttribute("ProfileStatus", "Loading")
	click("ZombiesRecordsMenu")
	assert(find("ZombiesRecordsStatus").Text == "Loading your Zombies records…")
	assert(not find("ZombiesRecordData").Visible and not find("RetryZombiesRecords").Visible)
	player:SetAttribute("ProfileStatus", "Ready")
	frame()
	assert(profile.LastAction[1] == "get" and find("ZombiesRecordData").Visible)
	assert(find("ZombiesRecordRank").Text == "Zombies Rank 4" and find("ZombiesRecordXP").Text == "225 / 650 XP to Rank 5")
	assert(find("ZombiesRecordSaveStatus").Text == "Profile save pending")
	assert(service.GuiService.SelectedObject == find("Back"))
	local quarantine = assert(find("ZombiesRecordMap1"))
	assert(quarantine:FindFirstChild("MapTitle").Text == "Quarantine Zero")
	assert(quarantine:FindFirstChild("highestRound").Text == "15" and quarantine:FindFirstChild("kills").Text == "240")
	assert(quarantine:FindFirstChild("revives").Text == "3" and quarantine:FindFirstChild("extractions").Text == "2")
	assert(quarantine:FindFirstChild("QuestStatus").Text == "Story quest complete")
	local freight = assert(find("ZombiesRecordMap2"))
	assert(freight:FindFirstChild("kills").Text == "47" and freight:FindFirstChild("extractions").Text == "0")
	assert(freight:FindFirstChild("QuestStatus").Text == "Story quest incomplete")
	local ridge = assert(find("ZombiesRecordMap3"))
	assert(ridge:FindFirstChild("highestRound").Text == "—" and ridge:FindFirstChild("kills").Text == "0")
	auditMenu("Zombies Records")
	input("Back")
	assert(find("ZombiesRecordsMenu") and not find("ZombiesLifetimeRecords"))

	service.UserInputService.PreferredInput = roblox.Enum.PreferredInput.Touch
	service.UserInputService:GetPropertyChangedSignal("PreferredInput"):Fire()
	profile.FailRecordsRead = true
	click("ZombiesRecordsMenu")
	assert(find("RetryZombiesRecords").Visible and not find("ZombiesRecordData").Visible)
	assert(find("ZombiesRecordsStatus").Text == "Could not load your Zombies records. Try again.")
	auditMenu("Zombies Records retry")
	profile.FailRecordsRead = false
	profile.State.zombiesRank = 100
	profile.State.zombiesXP = 0
	profile.State.savePending = false
	click("RetryZombiesRecords")
	assert(find("ZombiesRecordXP").Text == "MAX RANK" and find("ZombiesRankFill").Size.X.Scale == 1)
	assert(not find("RetryZombiesRecords").Visible and find("ZombiesRecordSaveStatus").Text == "")
	click("Back")
	assert(find("ZombiesRecordsMenu"))
	service.UserInputService.PreferredInput = roblox.Enum.PreferredInput.Gamepad
	service.UserInputService:GetPropertyChangedSignal("PreferredInput"):Fire()
	profile.State.zombiesRank, profile.State.zombiesXP, profile.State.zombiesRecords = previousRank, previousXP, previousRecords
	profile.State.savePending = previousPending
end
profile.State.zombiesRecords.quarantine_zero = { questComplete = true }
click("ZombiesLoreArchive")
auditMenu("Zombies Lore Archive")
assert(profile.LastAction[1] == "getZombiesLore" and profile.LastAction[2] == "archive")
assert(find("LoreProgress").Text == "1/3 sites archived")
click("LoreRecord1")
assert(find("LoreTitle").Text == "Intake Record" and find("LoreBody").Text:find("Fourteen people"))
click("LoreMap2")
assert(not find("LoreRecord1").Visible and find("LoreBody").Text:find("unlock"))
input("Back")
assert(find("ZombiesLoreArchive"))
assert(not find("ZombiesQueue1").Visible, "The public queue stays hidden until the server enables it.")
state:SetAttribute("ZombiesPublicQueueAvailable", true)
state:SetAttribute("ZombiesPublicQueueCount", 1)
frame()
assert(find("ZombiesQueue1").Visible and string.find(find("ZombiesQueueStatus").Text, "1 waiting", 1, true))
click("ZombiesQueue2")
action("ZombiesQueue", "dead_freight")
player:SetAttribute("ZombiesQueueMap", "dead_freight")
player:SetAttribute("ZombiesQueueCount", 2)
player:SetAttribute("ZombiesQueueStartsAt", time + 10)
frame()
assert(find("ZombiesQueue2").Text == "CANCEL PUBLIC QUEUE")
assert(find("ZombiesQueue3").Text == "PREFER THIS MAP")
assert(string.find(find("ZombiesQueueStatus").Text, "Dead Freight preferred", 1, true))
assert(string.find(find("ZombiesQueueStatus").Text, "to launch", 1, true))
click("ZombiesQueue3")
action("ZombiesQueue", "silent_ridge")
player:SetAttribute("ZombiesQueueMap", "silent_ridge")
service.UserInputService.PreferredInput = roblox.Enum.PreferredInput.Touch
service.UserInputService:GetPropertyChangedSignal("PreferredInput"):Fire()
frame()
click("ZombiesQueue3")
action("ZombiesCancelQueue")
player:SetAttribute("ZombiesQueueMap", "dead_freight")
click("Back")
click("Back")
frame()
assert(find("CancelZombiesQueue").Visible)
assert(string.find(find("LobbyQueueStatus").Text, "Dead Freight preferred", 1, true))
click("CancelZombiesQueue")
action("ZombiesCancelQueue")
player:SetAttribute("ZombiesQueueMap", "")
frame()
assert(not find("CancelZombiesQueue").Visible)
service.UserInputService.PreferredInput = roblox.Enum.PreferredInput.Gamepad
service.UserInputService:GetPropertyChangedSignal("PreferredInput"):Fire()
click("ComingSoon")
click("ZombiesMenu")
frame()
assert(not find("ZombiesCrossQueueMenu").Visible, "Cross-server queue is explicitly feature-gated.")
state:SetAttribute("ZombiesCrossQueueAvailable", true)
frame()
click("ZombiesCrossQueueMenu")
auditMenu("Cross-server Zombies")
click("CrossQueueMap1")
action("ZombiesCrossQueue", "quarantine_zero")
player:SetAttribute("ZombiesCrossQueueStatus", "Waiting")
player:SetAttribute("ZombiesCrossQueueMap", "quarantine_zero")
frame()
assert(find("CrossQueueMap1").Text == "CANCEL QUEUE" and find("CrossQueueMap3").Text == "PREFER THIS MAP")
assert(string.find(find("CrossQueueStatus").Text, "Quarantine Zero preferred", 1, true))
click("CrossQueueMap3")
action("ZombiesCrossQueue", "silent_ridge")
player:SetAttribute("ZombiesCrossQueueMap", "silent_ridge")
player:SetAttribute("ZombiesCrossQueueStatus", "Joining")
frame()
assert(find("ZombiesTransferStatus") and not find("CrossQueueMap3") and not find("Back"), "A transfer locks gameplay launch and cancellation.")
input("Back")
frame()
assert(find("ZombiesTransferStatus"))
player:SetAttribute("ZombiesCrossQueueStatus", "Error")
player:SetAttribute("ZombiesCrossQueueNotice", "Transfer failed. Try again.")
frame()
assert(find("CrossQueueStatus").Text == "Transfer failed. Try again.")
click("CrossQueueMap2")
action("ZombiesCrossQueue", "dead_freight")
player:SetAttribute("ZombiesCrossQueueStatus", "Waiting")
player:SetAttribute("ZombiesCrossQueueMap", "dead_freight")
click("Back")
click("Back")
click("Back")
frame()
assert(find("CancelZombiesQueue").Text == "CANCEL CROSS-SERVER")
click("CancelZombiesQueue")
action("ZombiesCrossCancel")
player:SetAttribute("ZombiesCrossQueueStatus", "")
player:SetAttribute("ZombiesCrossQueueMap", "")
player:SetAttribute("ZombiesCrossQueueNotice", "")
frame()
click("ComingSoon")
click("ZombiesMenu")
player:SetAttribute("QueueMode", "Standard")
frame()
assert(not find("ZombiesQueue1").Selectable)
local priorLobbyAction = lobby.LastAction
click("ZombiesQueue1")
assert(lobby.LastAction == priorLobbyAction, "TDM queue is preserved if the public queue button is activated.")
player:SetAttribute("QueueMode", "")
frame()
click("Play2")
action("ZombiesStart", "dead_freight")
player:SetAttribute("ZombiesActive", true)
player:SetAttribute("ZombiesPhase", "Preparation")
player:SetAttribute("ZombiesSessionId", "lore-fixture")
player:SetAttribute("ZombiesQuestHint", "Recover the field records   •   1/3")
player:SetAttribute("ZombiesQuestStage", "Records")
player:SetAttribute("ZombiesRecords", 1)
local zombiesMaps = runModule(shared.ZombiesCatalog)
fieldLore = {
	id = "lore-fixture", map = zombiesMaps.MapById.dead_freight, powered = true,
	zones = { [4] = true }, questRecordCount = 1, questRecords = { [3] = true },
}
frame()
input("Pause")
click("ZombiesFieldRecords")
auditMenu("Zombies Field Records")
assert(profile.LastAction[1] == "getZombiesLore" and profile.LastAction[2] == "field")
assert(find("LoreHint").Text:find("1/3") and find("LoreRecord1").Text == "Departure Manifest" and not find("LoreRecord2").Visible)
click("LoreRecord1")
assert(find("LoreBody").Text:find("evacuation roster"))
fieldLore.questRecords[1] = true
fieldLore.questRecordCount = 2
player:SetAttribute("ZombiesRecords", 2)
player:SetAttribute("ZombiesQuestHint", "Recover the field records   •   2/3")
frame()
assert(find("LoreRecord1").Text == "Inbound Manifest" and find("LoreTitle").Text == "Departure Manifest",
	"always keep the selected record when the squad recovers a lower-index entry")
input("Back")
click("Resume")
fieldLore = nil
input("ActivityPrimary")
action("ZombiesReady")
player:SetAttribute("ZombiesPhase", "ExtractionVote")
frame()
click("ActivityPrimary")
action("ZombiesExtraction", true)
player:SetAttribute("ZombiesActive", false)
state:SetAttribute("ZombiesCoopAvailable", true)
player:SetAttribute("PartySize", 2)
player:SetAttribute("PartyLeader", partner.UserId)
frame()
click("ComingSoon")
click("ZombiesMenu")
frame()
assert(not find("Coop1").Selectable)
click("Coop1")
action("ZombiesExtraction", true)
player:SetAttribute("PartyLeader", player.UserId)
frame()
assert(find("Coop1").Selectable)
click("Coop1")
action("ZombiesCoopStart", "quarantine_zero")

player:SetAttribute("ZombiesActive", true)
player:SetAttribute("ZombiesCoop", true)
player:SetAttribute("ZombiesRoster", 2)
player:SetAttribute("ZombiesAlive", 2)
player:SetAttribute("ZombiesSessionId", "sample-coop")
player:SetAttribute("ZombiesPhase", "Preparation")
player:SetAttribute("ZombiesState", "Alive")
player:SetAttribute("ZombiesReady", false)
player:SetAttribute("ZombiesReadyCount", 1)
player:SetAttribute("ZombiesPhaseEndsAt", time + 10)
partner:SetAttribute("ZombiesActive", true)
partner:SetAttribute("ZombiesSessionId", "sample-coop")
partner:SetAttribute("ZombiesState", "Alive")
partner:SetAttribute("ZombiesReady", true)
partner.Character = create("Model", "PartnerCharacter", world)
local teammateHumanoid = create("Humanoid", "Humanoid", partner.Character)
teammateHumanoid.Health = 75
frame()
local survivorRow = assert(find("Survivor1"))
assert(find("SurvivalTeam").Visible and survivorRow:FindFirstChild("SurvivorCondition").Text == "READY")
assert(string.find(find("ActivityNotice").Text, "1/2 ready", 1, true) and string.find(find("ActivityNotice").Text, "10s", 1, true))
do
	local kit = player.Character
	kit:SetAttribute("ZombiesLethalCharges", 2)
	kit:SetAttribute("ZombiesTacticalCharges", 1)
	kit:SetAttribute("ZombiesUpgradeMask", 39) -- Trauma, Recovery, Handling, Supply
	frame()
	local readout = assert(find("EquipmentReadout"))
	assert(readout.Visible and find("LethalName").Text == "Frag Grenade" and find("TacticalName").Text == "Flashbang")
	assert(find("LethalCount").Text == "2" and find("TacticalCount").Text == "1")
	assert(find("LethalHint").Visible and find("LethalHint").Text == "RB" and find("TacticalHint").Text == "LB")
	local upgrades = assert(find("ZombiesSurvivalUpgrades"))
	assert(upgrades.Visible and upgrades:FindFirstChild("supply_harness").Visible and upgrades:FindFirstChild("trauma_kit").Visible)
	assert(upgrades:FindFirstChild("rapid_recovery").Visible and upgrades:FindFirstChild("quick_handling").Visible)
	assert(not upgrades:FindFirstChild("endurance").Visible)
	local originalInput = service.UserInputService.PreferredInput
	local safe, hud = assert(find("Screen")), assert(find("MatchHud"))
	local previousSafe, previousHud = safe.AbsoluteSize, hud.AbsoluteSize
	service.UserInputService.PreferredInput = roblox.Enum.PreferredInput.Touch
	service.UserInputService:GetPropertyChangedSignal("PreferredInput"):Fire()
	safe.AbsoluteSize, hud.AbsoluteSize = roblox.Vector2.new(480, 224), roblox.Vector2.new(480, 224)
	kit:SetAttribute("ZombiesLethalCharges", 0)
	kit:SetAttribute("ZombiesTacticalCharges", 2)
	kit:SetAttribute("ZombiesUpgradeMask", 24) -- Endurance and Team Medic
	frame()
	assert(not readout.Visible and find("ZombiesEquipmentCompact").Visible)
	assert(find("ZombiesFragCount").Text == "FRAG 0" and find("ZombiesFlashCount").Text == "FLASH 2")
	assert(upgrades.Visible and upgrades:FindFirstChild("endurance").Visible and upgrades:FindFirstChild("team_medic").Visible)
	assert(not upgrades:FindFirstChild("trauma_kit").Visible and not upgrades:FindFirstChild("supply_harness").Visible)
	safe.AbsoluteSize, hud.AbsoluteSize = previousSafe, previousHud
	service.UserInputService.PreferredInput = originalInput
	service.UserInputService:GetPropertyChangedSignal("PreferredInput"):Fire()
	frame()
end
player:SetAttribute("ZombiesLateJoinOpen", true)
player:SetAttribute("ZombiesOpenSeats", 2)
input("Pause")
frame()
click("ZombiesInvitePanel")
frame()
click("InviteZombies56")
action("ZombiesInvite", 56)
click("Back")
click("Resume")
click("WaveReady")
action("ZombiesReady")
player:SetAttribute("ZombiesReady", true)
frame()
assert(not find("WaveReady").Visible)
player:SetAttribute("ZombiesPhase", "Wave")
player:SetAttribute("ZombiesState", "Downed")
player:SetAttribute("ZombiesAlive", 1)
player:SetAttribute("ZombiesPhaseEndsAt", 0)
player:SetAttribute("ZombiesBleedoutEndsAt", time + 23)
player:SetAttribute("ZombiesRemaining", 99)
frame()
assert(not cover.Enabled and find("SurvivalTeam").Visible and not find("ActivityPrimary"), "Co-op downed state preserves the active world HUD.")
assert(not find("ZombiesSurvivalUpgrades").Visible and not find("EquipmentReadout").Visible, "Downed Zombies players must not see the live equipment HUD.")
assert(string.find(find("ActivityNotice").Text, "Bleedout 23s", 1, true) and not find("ZombiesReviveTrack").Visible)
player:SetAttribute("ZombiesReviveRole", "Receiving")
player:SetAttribute("ZombiesReviveStartedAt", time - 1)
player:SetAttribute("ZombiesReviveEndsAt", time + 3)
player:SetAttribute("ZombiesPhase", "ExtractionVote")
player:SetAttribute("ZombiesPhaseEndsAt", time + 8)
frame()
local reviveTrack = assert(find("ZombiesReviveTrack"))
assert(reviveTrack.Visible and find("ZombiesReviveFill").Size.X.Scale > 0.25)
assert(string.find(find("ActivityNotice").Text, "Vote ends in 8s", 1, true) and string.find(find("ActivityNotice").Text, "Bleedout 23s", 1, true))
assert(string.find(find("ActivityNotice").Text, "REVIVING 3s", 1, true))
assert(find("WaveReady").Visible and find("VoteStay").Visible)
local inputBefore = service.UserInputService.PreferredInput
service.UserInputService.PreferredInput = roblox.Enum.PreferredInput.Touch
service.UserInputService:GetPropertyChangedSignal("PreferredInput"):Fire()
frame()
click("VoteStay")
action("ZombiesExtraction", false)
assert(reviveTrack.Visible)
service.UserInputService.PreferredInput = inputBefore
service.UserInputService:GetPropertyChangedSignal("PreferredInput"):Fire()
input("ActivityPrimary")
action("ZombiesExtraction", true)
player:SetAttribute("ZombiesReviveRole", "")
player:SetAttribute("ZombiesReviveEndsAt", 0)
frame()
assert(not reviveTrack.Visible and string.find(find("ActivityNotice").Text, "Bleedout 23s", 1, true))
player:SetAttribute("ZombiesPhase", "Extraction")
player:SetAttribute("ZombiesPhaseEndsAt", time + 60)
frame()
assert(string.find(find("ActivityNotice").Text, "Extraction ends in 60s", 1, true))
assert(string.find(find("ActivityNotice").Text, "Bleedout 23s", 1, true))
player:SetAttribute("ZombiesState", "Eliminated")
player:SetAttribute("ZombiesBleedoutEndsAt", 0)
player:SetAttribute("ZombiesRespawnRound", 3)
frame()
assert(screen:GetAttribute("ZombiesSpectateId") == partner.UserId and world.CurrentCamera.CameraSubject == teammateHumanoid)
player:SetAttribute("ZombiesState", "Alive")
frame()
assert(screen:GetAttribute("ZombiesSpectateId") == 0 and world.CurrentCamera.CameraSubject == humanoid)
do
	local originalName = partner.DisplayName
	partner.DisplayName = "A long teammate display name that needs truncation"
	partner:SetAttribute("ZombiesState", "Downed")
	partner:SetAttribute("ZombiesBleedoutEndsAt", time + 18)
	partner:SetAttribute("ZombiesReviveRole", "Receiving")
	partner:SetAttribute("ZombiesReviveStartedAt", time - 2)
	partner:SetAttribute("ZombiesReviveEndsAt", time + 2)
	player:SetAttribute("ZombiesReviveRole", "Giving")
	player:SetAttribute("ZombiesReviveStartedAt", time - 2)
	player:SetAttribute("ZombiesReviveEndsAt", time + 2)
	local hud = assert(find("MatchHud"))
	local viewport = hud.AbsoluteSize
	local previousHand = screen:GetAttribute("TouchLeftHanded")
	service.UserInputService.PreferredInput = roblox.Enum.PreferredInput.Touch
	service.UserInputService:GetPropertyChangedSignal("PreferredInput"):Fire()
	for _, leftHanded in ipairs({ false, true }) do
		screen:SetAttribute("TouchLeftHanded", leftHanded)
		hud.AbsoluteSize = roblox.Vector2.new(480, 224)
		frame()
		local condition = survivorRow:FindFirstChild("SurvivorCondition")
		assert(condition.Text == "REVIVE 2s" and survivorRow:FindFirstChild("SurvivorName").Text == partner.DisplayName)
		assert(condition.Size.X.Offset == 68 and condition.Position.X.Scale == 1, "teammate condition must stay pinned to its own column")
		assert(reviveTrack.Visible and find("ZombiesReviveFill").Size.X.Scale > 0.5)
		assert(string.find(find("ActivityNotice").Text, "Reviving teammate", 1, true))
		assert(reviveTrack.Position.X.Offset >= 0 and reviveTrack.Position.X.Offset + reviveTrack.Size.X.Offset <= 480)
	end
	partner:SetAttribute("ZombiesReviveEndsAt", 0)
	player:SetAttribute("ZombiesReviveEndsAt", 0)
	frame()
	assert(not reviveTrack.Visible and survivorRow:FindFirstChild("SurvivorCondition").Text == "DOWN 18s")
	partner:SetAttribute("ZombiesState", "Alive")
	partner.DisplayName = originalName
	hud.AbsoluteSize = viewport
	screen:SetAttribute("TouchLeftHanded", previousHand)
	service.UserInputService.PreferredInput = inputBefore
	service.UserInputService:GetPropertyChangedSignal("PreferredInput"):Fire()
end
player:SetAttribute("ZombiesPhase", "ExtractionVote")
player:SetAttribute("ZombiesPhaseEndsAt", time + 15)
player:SetAttribute("ZombiesVoteChoice", "Stay")
player:SetAttribute("ZombiesVotesStay", 1)
frame()
assert(string.find(find("VoteStay").Text, "VOTED TO STAY", 1, true) and cover.Enabled)
input("ActivityPrimary")
action("ZombiesExtraction", true)
input("ActivitySecondary")
action("ZombiesExtraction", false)
player:SetAttribute("ZombiesActive", false)
partner:SetAttribute("ZombiesActive", false)
frame()
assert(not find("ZombiesSurvivalUpgrades").Visible and not find("ZombiesEquipmentCompact").Visible)
click("ComingSoon")
click("CampaignMenu")
auditMenu("Campaign")
do
	local missionList = assert(find("CampaignMissions"))
	local selected = assert(find("Mission12"))
	missionList.AbsoluteWindowSize = roblox.Vector2.new(560, 230)
	missionList.AbsoluteCanvasSize = roblox.Vector2.new(560, 560)
	missionList.AbsolutePosition = roblox.Vector2.new(12, 80)
	selected.AbsolutePosition = roblox.Vector2.new(20, 552)
	selected.AbsoluteSize = roblox.Vector2.new(540, 42)
	service.GuiService.SelectedObject = selected
	service.GuiService:GetPropertyChangedSignal("SelectedObject"):Fire()
	assert(missionList.CanvasPosition.Y > 0, "Selecting a lower Xbox list row scrolls it into view.")
end
click("ContinueCampaign")
action("CampaignStart", 1, "Operator")
player:SetAttribute("InCampaign", true)
player:SetAttribute("CampaignPhase", "Opening")
player:SetAttribute("CampaignCameraActive", true)
player:SetAttribute("CampaignCameraFrom", roblox.CFrame.new(0, 4, 2))
player:SetAttribute("CampaignCameraTo", roblox.CFrame.new(4, 4, 2))
player:SetAttribute("CampaignCameraComfort", roblox.CFrame.new(1, 6, 2))
player:SetAttribute("CampaignCameraStartedAt", time)
player:SetAttribute("CampaignCameraDuration", 2)
player:SetAttribute("CampaignCameraFov", 56)
player:SetAttribute("CampaignCameraRevision", 1)
player:SetAttribute("CampaignSubtitle", "Follow me.")
frame()
assert(find("CampaignLowerThird").Visible and string.find(find("CampaignSceneSubtitle").Text, "Follow me.", 1, true))
assert(not harborBackdrop.Enabled and find("MenuBackground").BackgroundTransparency == 1,
	"The menu backdrop must clear during Campaign cinematics.")
auditMenu("Campaign Cinematic")
assert(world.CurrentCamera.CameraType == roblox.Enum.CameraType.Scriptable and world.CurrentCamera.FieldOfView == 64)
assert(world.CurrentCamera.CFrame.Position == roblox.Vector3.new(1, 6, 2), "Reduced motion holds the comfort frame")
screen:SetAttribute("ReducedMotion", false)
frame()
assert(world.CurrentCamera.CFrame.Position.X > 0 and world.CurrentCamera.CFrame.Position.X < 4)
click("ActivityPrimary")
action("CampaignSkip")
player:SetAttribute("CampaignPhase", "Gameplay")
player:SetAttribute("CampaignCameraActive", false)
frame()
assert(world.CurrentCamera.CameraType == roblox.Enum.CameraType.Custom)
assert(cover.Enabled and cover.Reticle.Visible)
do
	local camera = world.CurrentCamera
	local originalCamera = camera.CFrame
	local previousInput = service.UserInputService.PreferredInput
	local hud = assert(find("MatchHud"))
	local viewport = hud.AbsoluteSize
	local marker = assert(find("CampaignWaypointMarker"))
	local notice = assert(find("ActivityNotice"))
	local projected = roblox.Vector3.new(300, 170, 30)
	local onScreen = true
	function camera:WorldToScreenPoint()
		return projected, onScreen
	end
	local origin = rootPart.Position
	camera.CFrame = roblox.CFrame.new(origin)
	player:SetAttribute("CampaignObjective", "Recover the dispatch records")
	player:SetAttribute("CampaignWaypoint", origin + roblox.Vector3.new(0, 0, -30))
	player:SetAttribute("CampaignWaypointLabel", "Dispatch Office")
	service.UserInputService.PreferredInput = roblox.Enum.PreferredInput.Gamepad
	service.UserInputService:GetPropertyChangedSignal("PreferredInput"):Fire()
	frame()
	assert(marker.Visible and marker.Plate.Visible and find("CampaignWaypointLabel").Text:find("Dispatch Office", 1, true))
	assert(find("CampaignWaypointLabel").Text:find("30 studs", 1, true))
	input("Pause")
	assert(not marker.Visible)
	click("Resume")
	assert(marker.Visible)
	onScreen = false
	player:SetAttribute("CampaignWaypoint", origin + roblox.Vector3.new(40, 0, -30))
	frame()
	assert(not marker.Visible and notice.Text:find("Turn right", 1, true) and notice.Text:find("50 studs", 1, true))
	player:SetAttribute("CampaignWaypoint", origin + roblox.Vector3.new(0, 0, 40))
	frame()
	assert(not marker.Visible and notice.Text:find("Turn around", 1, true))
	for _, difficulty in ipairs({ "Veteran", "Hardcore" }) do
		player:SetAttribute("CampaignDifficulty", difficulty)
		onScreen = false
		frame()
		assert(not marker.Visible and notice.Text == "Recover the dispatch records", difficulty .. " should omit offscreen navigation hints")
		onScreen = true
		frame()
		assert(marker.Visible and find("CampaignWaypointLabel").Text == "Dispatch Office",
			difficulty .. " should keep the essential objective marker without a distance readout")
	end
	player:SetAttribute("CampaignDifficulty", "Operator")
	onScreen = true
	service.UserInputService.PreferredInput = roblox.Enum.PreferredInput.Touch
	service.UserInputService:GetPropertyChangedSignal("PreferredInput"):Fire()
	hud.AbsoluteSize = roblox.Vector2.new(480, 224)
	projected = roblox.Vector3.new(215, 135, 30)
	local touchBounds = {}
	for _, button in ipairs(find("TouchActions"):GetChildren()) do
		if button:IsA("GuiButton") then
			touchBounds[button] = { button.AbsolutePosition, button.AbsoluteSize }
			button.AbsolutePosition = roblox.Vector2.new(402, 155)
			button.AbsoluteSize = roblox.Vector2.new(40, 40)
		end
	end
	frame()
	frame()
	assert(marker.Visible and not marker.Plate.Visible and notice.Text:find("Dispatch Office", 1, true),
		"Android should show a clear diamond and put the waypoint text in the objective band")
	find("TouchFIRE").AbsolutePosition = roblox.Vector2.new(200, 120)
	frame()
	assert(not marker.Visible and notice.Text:find("Dispatch Office", 1, true), "A custom touch button should hide the overlapping diamond")
	for button, bounds in pairs(touchBounds) do
		button.AbsolutePosition, button.AbsoluteSize = bounds[1], bounds[2]
	end
	hud.AbsoluteSize = viewport
	player:SetAttribute("CampaignPhase", "Ending")
	frame()
	assert(not marker.Visible and not notice.Visible)
	player:SetAttribute("CampaignWaypoint", nil)
	player:SetAttribute("CampaignWaypointLabel", nil)
	player:SetAttribute("CampaignPhase", "Gameplay")
	camera.WorldToScreenPoint = nil
	camera.CFrame = originalCamera
	service.UserInputService.PreferredInput = previousInput
	service.UserInputService:GetPropertyChangedSignal("PreferredInput"):Fire()
	frame()
end
do
	local previousInput = service.UserInputService.PreferredInput
	player:SetAttribute("CampaignTitle", "Contract Day")
	player:SetAttribute("CampaignCheckpoint", "M1-00")
	player:SetAttribute("CampaignDifficulty", "Operator")
	service.UserInputService.PreferredInput = roblox.Enum.PreferredInput.Gamepad
	service.UserInputService:GetPropertyChangedSignal("PreferredInput"):Fire()
	input("Pause")
	auditMenu("Campaign Pause")
	for _, difficulty in ipairs({ "Recruit", "Operator", "Veteran", "Hardcore" }) do
		assert(find("CampaignDifficulty" .. difficulty).Selectable)
	end
	local veteran = find("CampaignDifficultyVeteran")
	service.GuiService.SelectedObject = veteran
	veteran.Activated:Fire()
	action("CampaignDifficulty", "Veteran", "M1-00")
	assert(find("CampaignDifficultyOperator").Text:find("ACTIVE", 1, true))
	assert(not veteran.Text:find("ACTIVE", 1, true), "Difficulty selection must await server confirmation")
	player:SetAttribute("CampaignDifficulty", "Veteran")
	player:SetAttribute("CampaignPauseAction", "CampaignDifficulty")
	player:SetAttribute("CampaignPauseNotice", "Difficulty updated.")
	player:SetAttribute("CampaignPauseRevision", 1)
	frame()
	assert(veteran.Text:find("ACTIVE", 1, true) and find("CampaignPauseNotice").Text == "Difficulty updated.")
	local before = lobby.LastAction
	click("CampaignRestart")
	auditMenu("Campaign Restart Confirmation")
	assert(service.GuiService.SelectedObject == find("CancelCampaignRestart") and lobby.LastAction == before)
	input("Back")
	assert(find("CampaignRestart") and not find("ConfirmCampaignRestart") and lobby.LastAction == before)
	click("CampaignRestart")
	player:SetAttribute("CampaignCheckpoint", "M1-01")
	frame()
	assert(not find("ConfirmCampaignRestart").Active and find("CampaignRestartNotice").Text:find("changed", 1, true))
	click("ConfirmCampaignRestart")
	assert(lobby.LastAction == before, "a stale confirmation must not restart a newer checkpoint")
	click("CancelCampaignRestart")
	click("Resume")
	service.UserInputService.PreferredInput = roblox.Enum.PreferredInput.Touch
	service.UserInputService:GetPropertyChangedSignal("PreferredInput"):Fire()
	frame()
	click("Pause")
	click("CampaignRestart")
	click("ConfirmCampaignRestart")
	action("CampaignRestart", "M1-01")
	frame()
	assert(find("ConfirmCampaignRestart") and not find("ConfirmCampaignRestart").Active)
	player:SetAttribute("CampaignPauseAction", "CampaignRestart")
	player:SetAttribute("CampaignPauseNotice", "")
	player:SetAttribute("CampaignPauseRevision", 2)
	frame()
	frame()
	assert(not find("ConfirmCampaignRestart") and cover.Enabled, "Restart should resume after the server accepts")
	service.UserInputService.PreferredInput = previousInput
	service.UserInputService:GetPropertyChangedSignal("PreferredInput"):Fire()
end
player:SetAttribute("CampaignPhase", "Debrief")
player:SetAttribute("CampaignNextMission", 2)
frame()
click("ActivityPrimary")
action("CampaignStart", 2, "Veteran")
player:SetAttribute("InCampaign", false)
player:SetAttribute("CampaignPhase", "")
frame()
click("Loadouts")
click("Custom1")
click("Gunsmith1")
local beforePractice = profile.LastAction
click("TestInRange")
action("Range")
assert(lobby.LastAction[2].primaryId == "weapon.ar.01" and #lobby.LastAction[2].attachments["weapon.ar.01"] == 1)
assert(profile.LastAction == beforePractice, "testing a draft must not save the class")
print("Offline client fixture passed: title, 5v5 queue, map vote, readiness, both HUD rules, touch and gamepad routing, party invite, persisted settings, native first-person look tuning, compact landscape and Xbox menu focus, authoritative post-match receipts, touch layout, settings audio, viewport weapon/attachment/operator and earned camouflage, range, Zombies local and cross-server queues, invitations, reconnect and spectating, and Campaign cinematic/skip/next.")
