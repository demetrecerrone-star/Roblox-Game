-- The mock services verify UI routing and input contracts without a Roblox engine or display.
local fs = require("@lune/fs")
assert(fs.isDir("src/client"), "Run this test from hostile-orders/")
local roblox = require("@lune/roblox")
local service = {}
local modules = {}
local buttonActions = {}
local renderSteps = {}

local function signal()
	local callbacks = {}
	return {
		Connect = function(_, callback)
			table.insert(callbacks, callback)
			return { Disconnect = function() end }
		end,
		Fire = function(_, ...)
			for _, callback in table.clone(callbacks) do
				callback(...)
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
				InputBegan = true, InputEnded = true, JumpRequest = true, WindowFocusReleased = true, WindowFocused = true,
				MenuOpened = true, CharacterRemoving = true, Heartbeat = true, PromptShown = true,
				PromptHidden = true, FocusLost = true,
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
	"Controls", "Presentation", "Loadouts", "MatchHud.client", "SideModes", "PartyPanel", "MapPreview",
	"SettingsController", "SettingsPanel", "TouchLayout", "Camera.client", "CampaignCamera", "GameplayLook",
	"ModelPreview", "ZombiesInvitations", "WeaponActions", "ResponsiveLayout", "ZombiesReconnect", "RangePanel",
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
		require = runModule,
		task = workspaceTask,
		script = descriptor,
	}, {
		__index = function(_, key)
			return roblox[key] or getfenv()[key]
		end,
	}))
	local result = chunk()
	modules[descriptor] = result
	return result
end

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
	if action == "setLoadout" then
		self.State.customLoadouts[tostring(slot)] = supplied
		self.State.savePending = true
	elseif action == "setSettings" then
		self.State.settings = assert(settingsRules.apply(self.State.settings, slot))
	elseif action == "getSettings" then
		return { settings = self.State.settings, savePending = false }
	elseif action == "selectOperator" then
		self.State.selectedOperatorsByFaction[slot] = supplied
	elseif action == "equipWeaponCamouflage" then
		local camouflages = runModule(shared.CamouflageCatalog)
		assert(camouflages.canEquip(self.State.ownedCosmetics, slot, supplied))
		self.State.equippedCosmetics[slot] = supplied
	end
	return self.State
end

service.UserInputService.PreferredInput = roblox.Enum.PreferredInput.Gamepad
player:SetAttribute("ProfileStatus", "Ready")
runModule(client["MatchHud.client"])
runModule(client["Camera.client"])
local screen = playerGui:FindFirstChild("HostileOrdersHUD")
local cover = playerGui:FindFirstChild("HostileOrdersAimOverlay")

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
	for _, dimensions in ipairs(compactSizes) do
		local viewport = roblox.Vector2.new(table.unpack(dimensions))
		for _, leftHanded in ipairs({ false, true }) do
			for _, scale in ipairs({ 0.75, 1, 1.35 }) do
				local prior = {}
				for _, control in ipairs(touch.actions) do
					local options = { touchScale = scale, touchLeftHanded = leftHanded, touchOffsets = {} }
					local fractionX, fractionY, pixels = touch.bounds(control.key, viewport, options)
					local x, y, radius = fractionX * viewport.X, fractionY * viewport.Y, pixels * 0.5
					assert(x >= radius and y >= radius and x + radius <= viewport.X and y + radius <= viewport.Y)
					for _, bounds in ipairs(prior) do
						assert(math.abs(bounds[1] - x) >= bounds[3] + radius or math.abs(bounds[2] - y) >= bounds[3] + radius,
							"Default touch buttons overlap at compact viewport: " .. control.key)
					end
					table.insert(prior, { x, y, radius })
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
local titleArt = assert(find("BlackHarborTitleArtwork"))
local titleFallback = assert(find("TitleFallback"))
assert(titleArt.Image == "rbxthumb://type=GameThumbnail&id=140058432352225&w=768&h=432")
assert(titleFallback.Visible)
titleArt.IsLoaded = true
frame()
assert(not titleFallback.Visible and service.GuiService.SelectedObject.Name == "Continue")
click("Continue")
assert(not find("BlackHarborTitleArtwork"), "title art remained mounted when leaving the title screen")
assert(screen:GetAttribute("BaseFOV") == 80, "Persisted FOV loaded")
click("Settings")
auditMenu("Settings")
click("FieldOfView")
click("ReduceMotion")
click("ToggleAim")
click("Vibration")
click("LookSettings")
click("LookSensitivity")
click("AimSensitivity")
click("ScopeSensitivity")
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
click("SaveSettings")
assert(profile.State.settings.fieldOfView == 85 and profile.State.settings.reducedMotion and profile.State.settings.toggleAim)
assert(profile.State.settings.touchLeftHanded and profile.State.settings.touchScale > 1)
assert(profile.State.settings.touchOffsets.fire.x > 0)
assert(profile.State.settings.musicVolume == 0.20 and profile.State.settings.effectsVolume == 0)
assert(player:GetAttribute("HOMasterVolume") == 1 and player:GetAttribute("HOMusicVolume") == 0.20 and player:GetAttribute("HOEffectsVolume") == 0)
assert(screen:GetAttribute("ReducedMotion"))
assert(profile.State.settings.vibration == false and player:GetAttribute("HOControllerVibration") == false)
assert(profile.State.settings.lookSensitivity == 1.25 and profile.State.settings.aimSensitivity == 1.25)
assert(profile.State.settings.scopeSensitivity == 1.25 and profile.State.settings.invertY)
assert(profile.State.settings.controllerDeadzone == 0.20 and screen:GetAttribute("ControllerDeadzone") == 0.20)
click("Back")
click("JoinStandard")
action("Queue", "Standard")
player:SetAttribute("InMatch", true)
state:SetAttribute("Phase", "MapVote")
state:SetAttribute("Vote1", "black_harbor")
state:SetAttribute("Vote2", "whiteout")
state:SetAttribute("Vote3", "ironworks")
frame()
assert(find("MapArtwork"), "Map vote artwork did not mount")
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
local map = create("Model", "HostileOrdersMap", world)
map:SetAttribute("Width", 420)
map:SetAttribute("Depth", 340)
frame()
assert(cover.Enabled and cover.Reticle.Visible)
assert(find("TeamMinimap").Visible and find("Friendly"))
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
input("Scoreboard")
assert(find("Rows"))
auditMenu("Scoreboard")
click("Back")
service.UserInputService.PreferredInput = roblox.Enum.PreferredInput.Touch
service.UserInputService:GetPropertyChangedSignal("PreferredInput"):Fire()
frame()
assert(find("TouchActions").Visible and find("TouchFIRE").Text == "FIRE")
do
	local safe = find("Screen")
	local original = safe.AbsoluteSize
	for _, dimensions in ipairs(compactSizes) do
		safe.AbsoluteSize = roblox.Vector2.new(table.unpack(dimensions))
		safe:GetPropertyChangedSignal("AbsoluteSize"):Fire()
		frame()
		local clock, pause = find("MatchClock"), find("Pause")
		local minimap = find("TeamMinimap")
		assert(clock.Position.X.Offset + clock.Size.X.Offset < pause.Position.X.Offset, "Score does not overlap pause.")
		assert(minimap.Position.X.Offset + minimap.Size.X.Offset < clock.Position.X.Offset, "Minimap does not overlap score.")
	end
	safe.AbsoluteSize = original
	safe:GetPropertyChangedSignal("AbsoluteSize"):Fire()
	frame()
end
assert(find("TouchFIRE").Position.X.Scale < 0.25, "Left-side touch settings are applied to the in-match HUD.")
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
click("Category1")
click("Attachment1")
assert(find("AttachmentOptics"), "Gunsmith preview should create the selected optic geometry")
click("Back")
click("Back")
click("SaveClass")
assert(#profile.State.customLoadouts["1"].attachments["weapon.ar.01"] == 1)
click("SelectCustom")
action("Class", "class.custom.1")
click("Back")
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
player:SetAttribute("RangeShots", 4)
player:SetAttribute("RangeHits", 3)
player:SetAttribute("RangeKnockdowns", 1)
player:SetAttribute("RangeLastDamage", 37)
player:SetAttribute("RangeLastTimeToKill", 0.25)
frame()
assert(find("MatchClock"):FindFirstChild("Label").Text == "ACCURACY 75%  •  DOWN 1")
input("Pause")
auditMenu("Range Pause")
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
closeAngle(pitch, nativePitch * -1.25)
assert(camera.CFrame.Position == eye and camera.CameraSubject == humanoid and camera.CameraType == roblox.Enum.CameraType.Custom)

player.Character:SetAttribute("Aiming", true)
screen:SetAttribute("AimSensitivity", 0.5)
screen:SetAttribute("ScopeSensitivity", 0.25)
player.Character:SetAttribute("WeaponCategory", "ar")
camera.CFrame = start
frame()
local normalAim = gameplayLook.nativeDelta(start, camera.CFrame)
closeAngle(normalAim, nativeYaw * 0.5)
player.Character:SetAttribute("WeaponAttachments", "attachment.optics.05")
camera.CFrame = start
frame()
local scopeAim = gameplayLook.nativeDelta(start, camera.CFrame)
closeAngle(scopeAim, nativeYaw * 0.25)
player.Character:SetAttribute("Aiming", false)

service.UserInputService.PreferredInput = roblox.Enum.PreferredInput.Gamepad
camera.CFrame = start
service.UserInputService.AxisX = 0.1
frame()
yaw, pitch = gameplayLook.nativeDelta(start, camera.CFrame)
closeAngle(yaw, 0)
closeAngle(pitch, 0)
camera.CFrame = start
service.UserInputService.AxisX = 0.5
frame()
yaw = gameplayLook.nativeDelta(start, camera.CFrame)
assert(yaw < 0, "The right-stick input outside the chosen dead zone rotates the view.")
service.UserInputService.AxisX = 0
screen:SetAttribute("LookSensitivity", 1)
screen:SetAttribute("InvertLookY", false)
screen:SetAttribute("ControllerDeadzone", 0.15)
camera.CFrame = start
frame()
assert(camera.CFrame == roblox.CFrame.new(eye) * roblox.CFrame.fromOrientation(nativePitch, nativeYaw, 0), "Defaults keep the native view unchanged.")
screen:SetAttribute("LookSensitivity", 1.25)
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
frame()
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
partner:SetAttribute("ZombiesActive", true)
partner:SetAttribute("ZombiesSessionId", "sample-coop")
partner:SetAttribute("ZombiesState", "Alive")
partner:SetAttribute("ZombiesReady", true)
partner.Character = create("Model", "PartnerCharacter", world)
local teammateHumanoid = create("Humanoid", "Humanoid", partner.Character)
teammateHumanoid.Health = 75
frame()
assert(find("SurvivalTeam").Visible and string.find(find("Survivor1").Text, "READY", 1, true))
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
frame()
assert(not cover.Enabled and find("SurvivalTeam").Visible and not find("ActivityPrimary"), "Co-op downed state preserves the active world HUD.")
player:SetAttribute("ZombiesState", "Eliminated")
player:SetAttribute("ZombiesRespawnRound", 3)
frame()
assert(screen:GetAttribute("ZombiesSpectateId") == partner.UserId and world.CurrentCamera.CameraSubject == teammateHumanoid)
player:SetAttribute("ZombiesState", "Alive")
frame()
assert(screen:GetAttribute("ZombiesSpectateId") == 0 and world.CurrentCamera.CameraSubject == humanoid)
player:SetAttribute("ZombiesPhase", "ExtractionVote")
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
auditMenu("Campaign Cinematic")
assert(world.CurrentCamera.CameraType == roblox.Enum.CameraType.Scriptable and world.CurrentCamera.FieldOfView == 64)
assert(world.CurrentCamera.CFrame.Position == roblox.Vector3.new(1, 6, 2), "Reduced motion holds the comfort frame")
screen:SetAttribute("ReducedMotion", false)
frame()
assert(world.CurrentCamera.CFrame.Position.X > 0 and world.CurrentCamera.CFrame.Position.X < 4)
click("ActivityPrimary")
action("CampaignSkip")
player:SetAttribute("CampaignPhase", "Gameplay")
frame()
assert(world.CurrentCamera.CameraType == roblox.Enum.CameraType.Custom)
assert(cover.Enabled and cover.Reticle.Visible)
player:SetAttribute("CampaignPhase", "Debrief")
player:SetAttribute("CampaignNextMission", 2)
frame()
click("ActivityPrimary")
action("CampaignStart", 2, "Operator")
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
print("Offline client fixture passed: title, 5v5 queue, map vote, readiness, both HUD rules, touch and gamepad routing, party invite, persisted settings, native first-person look tuning, compact landscape and Xbox menu focus, touch layout, settings audio, viewport weapon/attachment/operator and earned camouflage, range, Zombies local and cross-server queues, invitations, reconnect and spectating, and Campaign cinematic/skip/next.")
