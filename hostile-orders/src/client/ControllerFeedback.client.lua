local GuiService = game:GetService("GuiService")
local HapticService = game:GetService("HapticService")
local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")

local player = Players.LocalPlayer
local hud = player:WaitForChild("PlayerGui"):WaitForChild("HostileOrdersHUD")
local smallMotor = Enum.VibrationMotor.Small
local largeMotor = Enum.VibrationMotor.Large
local cues = {
	ShotPulse = { intensity = 0.13, duration = 0.045, interval = 0.12, motors = { smallMotor, largeMotor } },
	DamagePulse = { intensity = 0.24, duration = 0.080, interval = 0.15, motors = { largeMotor, smallMotor } },
}

local connections = {}
local characterConnections = {}
local lastCue = {}
local active
local character
local humanoid
local windowFocused = true
local disposed = false

local function connect(group, signal, callback)
	table.insert(group, signal:Connect(callback))
end

local function disconnect(group)
	for _, connection in ipairs(group) do
		connection:Disconnect()
	end
	table.clear(group)
end

local function setMotor(gamepad, motor, intensity)
	return pcall(HapticService.SetMotor, HapticService, gamepad, motor, intensity)
end

local function stop()
	local pulse = active
	active = nil
	if pulse then
		setMotor(pulse.gamepad, pulse.motor, 0)
	end
end

local function chooseMotor(motors)
	local gamepads = UserInputService:GetConnectedGamepads()
	local gamepad = UserInputService:GetLastInputType()
	if not table.find(gamepads, gamepad) then
		gamepad = gamepads[1]
	end
	if not gamepad or not HapticService:IsVibrationSupported(gamepad) then
		return nil, nil
	end
	for _, motor in ipairs(motors) do
		if HapticService:IsMotorSupported(gamepad, motor) then
			return gamepad, motor
		end
	end
	return nil, nil
end

local function play(name)
	if disposed or not windowFocused or GuiService.MenuIsOpen
		or player:GetAttribute("HOControllerVibration") ~= true or hud:GetAttribute("GameplayVisible") ~= true
		or UserInputService.PreferredInput ~= Enum.PreferredInput.Gamepad
		or player.Character ~= character or not humanoid or humanoid.Health <= 0
		or (name == "ShotPulse" and active and active.name == "DamagePulse") then
		return
	end
	local cue = cues[name]
	local now = os.clock()
	if now - (lastCue[name] or -math.huge) < cue.interval then
		return
	end
	local gamepad, motor = chooseMotor(cue.motors)
	if not gamepad then
		return
	end
	stop()
	if not setMotor(gamepad, motor, cue.intensity) then
		return
	end
	lastCue[name] = now
	local pulse = { name = name, gamepad = gamepad, motor = motor }
	active = pulse
	task.delay(cue.duration, function()
		if active == pulse then
			stop()
		end
	end)
end

local function bindCharacter(nextCharacter)
	stop()
	disconnect(characterConnections)
	table.clear(lastCue)
	character, humanoid = nextCharacter, nil
	if not nextCharacter then
		return
	end
	local function findHumanoid(child)
		if not humanoid and child:IsA("Humanoid") then
			humanoid = child
			connect(characterConnections, humanoid.Died, stop)
		end
	end
	connect(characterConnections, nextCharacter.ChildAdded, findHumanoid)
	local currentHumanoid = nextCharacter:FindFirstChildOfClass("Humanoid")
	if currentHumanoid then
		findHumanoid(currentHumanoid)
	end
	for name in pairs(cues) do
		local last = nextCharacter:GetAttribute(name) or 0
		connect(characterConnections, nextCharacter:GetAttributeChangedSignal(name), function()
			local value = nextCharacter:GetAttribute(name)
			if type(value) == "number" and value > last then
				last = value
				play(name)
			end
		end)
	end
end

local function dispose()
	if disposed then
		return
	end
	disposed = true
	bindCharacter(nil)
	disconnect(connections)
end

connect(connections, player.CharacterAdded, bindCharacter)
connect(connections, player.CharacterRemoving, function(previous)
	if previous == character then
		bindCharacter(nil)
	end
end)
connect(connections, player:GetAttributeChangedSignal("HOControllerVibration"), stop)
connect(connections, hud:GetAttributeChangedSignal("GameplayVisible"), stop)
connect(connections, UserInputService:GetPropertyChangedSignal("PreferredInput"), stop)
connect(connections, UserInputService.LastInputTypeChanged, stop)
connect(connections, UserInputService.GamepadDisconnected, function(gamepad)
	if active and active.gamepad == gamepad then
		stop()
	end
end)
connect(connections, UserInputService.WindowFocusReleased, function()
	windowFocused = false
	stop()
end)
connect(connections, UserInputService.WindowFocused, function()
	windowFocused = true
end)
connect(connections, GuiService.MenuOpened, stop)
connect(connections, hud.Destroying, dispose)
connect(connections, script.Destroying, dispose)
bindCharacter(player.Character)
