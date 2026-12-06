local fs = require("@lune/fs")
local roblox = require("@lune/roblox")
local Enum = roblox.Enum

local function signal()
	local callbacks = {}
	return {
		Connect = function(_, callback)
			local connection = { active = true }
			function connection:Disconnect()
				self.active = false
			end
			table.insert(callbacks, { callback, connection })
			return connection
		end,
		Fire = function(_, ...)
			for _, record in ipairs(table.clone(callbacks)) do
				if record[2].active then
					record[1](...)
				end
			end
		end,
	}
end

local function object(fields, attributes)
	fields = fields or {}
	attributes = attributes or {}
	local changed = {}
	function fields:GetAttribute(name)
		return attributes[name]
	end
	function fields:GetAttributeChangedSignal(name)
		changed[name] = changed[name] or signal()
		return changed[name]
	end
	function fields:SetAttribute(name, value)
		if attributes[name] ~= value then
			attributes[name] = value
			self:GetAttributeChangedSignal(name):Fire()
		end
	end
	return fields
end

local function avatar()
	local humanoid = { Health = 100, Died = signal(), IsA = function(_, class) return class == "Humanoid" end }
	local character = object({ ChildAdded = signal() })
	function character:FindFirstChildOfClass(class)
		assert(class == "Humanoid")
		return humanoid
	end
	return character, humanoid
end

local hud = object({ Destroying = signal() }, { GameplayVisible = true })
local character, humanoid = avatar()
local player = object({
	Character = character, CharacterAdded = signal(), CharacterRemoving = signal(),
}, { HOControllerVibration = true })
local gui = { WaitForChild = function(_, name) assert(name == "HostileOrdersHUD") return hud end }
function player:WaitForChild(name)
	assert(name == "PlayerGui")
	return gui
end
local gamepad1, gamepad2 = Enum.UserInputType.Gamepad1, Enum.UserInputType.Gamepad2
local preferredInput = signal()
local input = {
	PreferredInput = Enum.PreferredInput.Gamepad, Last = gamepad2,
	LastInputTypeChanged = signal(), GamepadDisconnected = signal(),
	WindowFocusReleased = signal(), WindowFocused = signal(),
	GetConnectedGamepads = function() return { gamepad1, gamepad2 } end,
	GetLastInputType = function(self) return self.Last end,
	GetPropertyChangedSignal = function(_, property)
		assert(property == "PreferredInput")
		return preferredInput
	end,
}
local output = {}
local failLarge = false
local haptic = {
	IsVibrationSupported = function(_, inputType)
		return inputType == gamepad2
	end,
	IsMotorSupported = function(_, inputType, motor)
		return inputType == gamepad2 and (motor == Enum.VibrationMotor.Small or not failLarge)
	end,
	SetMotor = function(_, inputType, motor, intensity)
		assert(inputType == gamepad2, "Only last supported gamepad can be written")
		table.insert(output, { motor = motor, intensity = intensity })
	end,
}
local interface = { MenuIsOpen = false, MenuOpened = signal() }
local services = { GuiService = interface, HapticService = haptic, Players = { LocalPlayer = player }, UserInputService = input }
local time = 0
local pending = {}
local function step(dt)
	time += dt
	for index = #pending, 1, -1 do
		if pending[index][1] <= time then
			local callback = table.remove(pending, index)[2]
			callback()
		end
	end
end

local run = assert(loadstring(fs.readFile("src/client/ControllerFeedback.client.lua")))
local scriptLifecycle = { Destroying = signal() }
setfenv(run, setmetatable({
	Enum = Enum,
	game = { GetService = function(_, name) return assert(services[name]) end },
	script = scriptLifecycle,
	task = { delay = function(dt, callback) table.insert(pending, { time + dt, callback }) end },
	os = { clock = function() return time end },
}, { __index = getfenv(run) }))
run()

local function emit(name)
	character:SetAttribute(name, (character:GetAttribute(name) or 0) + 1)
end
local function motorIs(motor, intensity)
	assert(output[#output] and output[#output].motor == motor and output[#output].intensity == intensity,
		"Unexpected controller vibration state")
end

local small, large = Enum.VibrationMotor.Small, Enum.VibrationMotor.Large
emit("ShotPulse")
motorIs(small, 0.13)
step(0.045)
motorIs(small, 0)
local afterPulse = #output
emit("ShotPulse")
assert(#output == afterPulse, "Burst cadence should leave gaps between feedback")

step(0.20)
emit("ShotPulse")
step(0.02)
emit("DamagePulse")
motorIs(large, 0.24)
step(0.03)
motorIs(large, 0.24)
step(0.051)
motorIs(large, 0)

step(0.20)
failLarge = true
emit("DamagePulse")
motorIs(small, 0.24)
player:SetAttribute("HOControllerVibration", false)
motorIs(small, 0)
local afterOptOut = #output
step(0.20)
emit("ShotPulse")
emit("DamagePulse")
assert(#output == afterOptOut)

player:SetAttribute("HOControllerVibration", true)
emit("ShotPulse")
motorIs(small, 0.13)
input.PreferredInput = Enum.PreferredInput.Touch
preferredInput:Fire()
motorIs(small, 0)
local afterTouch = #output
step(0.20)
emit("DamagePulse")
assert(#output == afterTouch, "Touch must not create a controller pulse")

input.PreferredInput = Enum.PreferredInput.Gamepad
preferredInput:Fire()
emit("ShotPulse")
input.GamepadDisconnected:Fire(gamepad2)
motorIs(small, 0)

step(0.20)
emit("DamagePulse")
input.WindowFocusReleased:Fire()
motorIs(small, 0)
local afterBlur = #output
step(0.20)
emit("ShotPulse")
assert(#output == afterBlur)
input.WindowFocused:Fire()

emit("ShotPulse")
hud:SetAttribute("GameplayVisible", false)
motorIs(small, 0)
hud:SetAttribute("GameplayVisible", true)
step(0.20)
emit("ShotPulse")
humanoid.Health = 0
humanoid.Died:Fire()
motorIs(small, 0)
local afterDeath = #output
step(0.20)
emit("DamagePulse")
assert(#output == afterDeath, "Dead characters cannot create a vibration pulse")

player.CharacterRemoving:Fire(character)
character, humanoid = avatar()
player.Character = character
player.CharacterAdded:Fire(character)
emit("ShotPulse")
motorIs(small, 0.13)
hud.Destroying:Fire()
motorIs(small, 0)
local afterDisposal = #output
step(0.20)
emit("DamagePulse")
assert(#output == afterDisposal)
print("Offline controller feedback passed accepted pulses, motor fallback, caps, opt-out, input and focus changes, death, and disposal.")
