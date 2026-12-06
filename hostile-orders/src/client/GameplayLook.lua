local GameplayLook = {}

local pitchLimit = math.rad(78)
local defaultDeadzone = 0.15
local fireDrag = Vector2.zero

local function angles(direction)
	return math.atan2(-direction.X, -direction.Z), math.asin(math.clamp(direction.Y, -1, 1))
end

function GameplayLook.sensitivity(hud, sight)
	local key = if not sight then "LookSensitivity" elseif sight.kind == "Scope" then "ScopeSensitivity" else "AimSensitivity"
	local horizontal = hud:GetAttribute(key) or 1
	return horizontal, hud:GetAttribute(key .. "Y") or horizontal
end

function GameplayLook.nativeDelta(previous, current)
	local previousYaw, previousPitch = angles(previous.LookVector)
	local currentYaw, currentPitch = angles(current.LookVector)
	local yaw = (currentYaw - previousYaw + math.pi) % (2 * math.pi) - math.pi
	return yaw, currentPitch - previousPitch
end

function GameplayLook.thumbstickDelta(stick, deadzone, deltaTime, nativeSensitivity, nativeInvert)
	local magnitude = math.min(stick.Magnitude, 1)
	if magnitude <= deadzone then
		return 0, 0
	end
	local direction = stick.Unit
	local response = ((magnitude - deadzone) / (1 - deadzone)) ^ 1.6
	local amount = response * math.clamp(deltaTime, 0, 0.1) * nativeSensitivity
	return -direction.X * math.rad(150) * amount, direction.Y * math.rad(116) * nativeInvert * amount
end

function GameplayLook.addFireDrag(delta)
	fireDrag += delta
end

function GameplayLook.takeFireDrag()
	local delta = fireDrag
	fireDrag = Vector2.zero
	return delta
end

function GameplayLook.touchDragDelta(delta, viewport)
	local radiansPerPixel = math.rad(120) / math.max(1, viewport.Y)
	return -delta.X * radiansPerPixel, -delta.Y * radiansPerPixel
end

function GameplayLook.adjustFrame(previous, current, yawDelta, pitchDelta, horizontal, vertical, invertX, invertY)
	local baseYaw, basePitch = angles(previous.LookVector)
	local yaw = baseYaw + yawDelta * horizontal * (invertX and -1 or 1)
	local pitch = math.clamp(basePitch + pitchDelta * vertical * (invertY and -1 or 1), -pitchLimit, pitchLimit)
	return CFrame.new(current.Position) * CFrame.fromOrientation(pitch, yaw, 0)
end

function GameplayLook.customDeadzone(hud, preferredInput)
	return preferredInput == Enum.PreferredInput.Gamepad and (hud:GetAttribute("ControllerDeadzone") or defaultDeadzone) ~= defaultDeadzone
end

return GameplayLook
