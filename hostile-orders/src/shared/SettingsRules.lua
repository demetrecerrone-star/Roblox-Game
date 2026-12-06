local SettingsRules = {}

local defaults = table.freeze({
	fieldOfView = 75,
	uiScale = 1,
	reduceFlashes = true,
	reducedMotion = false,
	subtitles = true,
	campaignNarration = false,
	lookSensitivity = 1,
	lookSensitivityY = 1,
	aimSensitivity = 1,
	aimSensitivityY = 1,
	scopeSensitivity = 1,
	scopeSensitivityY = 1,
	invertX = false,
	invertY = false,
	controllerDeadzone = 0.15,
	vibration = true,
	toggleAim = false,
	touchScale = 1,
	touchOpacity = 1,
	touchLeftHanded = false,
	touchOffsets = table.freeze({}),
	masterVolume = 1,
	musicVolume = 1,
	effectsVolume = 1,
	voiceVolume = 1,
	announcerVolume = 1,
})
SettingsRules.Defaults = defaults

local limits = table.freeze({
	fieldOfView = { 60, 95 },
	uiScale = { 0.85, 1.30 },
	lookSensitivity = { 0.25, 2 },
	lookSensitivityY = { 0.25, 2 },
	aimSensitivity = { 0.25, 2 },
	aimSensitivityY = { 0.25, 2 },
	scopeSensitivity = { 0.25, 2 },
	scopeSensitivityY = { 0.25, 2 },
	controllerDeadzone = { 0.05, 0.35 },
	touchScale = { 0.75, 1.35 },
	touchOpacity = { 0.35, 1 },
	masterVolume = { 0, 1 },
	musicVolume = { 0, 1 },
	effectsVolume = { 0, 1 },
	voiceVolume = { 0, 1 },
	announcerVolume = { 0, 1 },
})

local touchControls = table.freeze({
	fire = true, aim = true, swap = true, reload = true, stance = true, sprint = true, melee = true, inspect = true,
	lethal = true, tactical = true, jump = true, scoreboard = true, pause = true, interact = true,
})
SettingsRules.TouchControls = touchControls

local verticalSensitivity = {
	lookSensitivityY = "lookSensitivity",
	aimSensitivityY = "aimSensitivity",
	scopeSensitivityY = "scopeSensitivity",
}

local function inRange(value, minimum, maximum)
	return type(value) == "number" and value >= minimum and value <= maximum
end

local function validValue(key, value)
	local range = limits[key]
	if range then
		return inRange(value, range[1], range[2])
	end
	return type(defaults[key]) == "boolean" and type(value) == "boolean"
end

local function validOffset(name, value)
	if not touchControls[name] or type(value) ~= "table"
		or not inRange(value.x, -0.45, 0.45) or not inRange(value.y, -0.45, 0.45) then
		return false
	end
	for axis in pairs(value) do
		if axis ~= "x" and axis ~= "y" then
			return false
		end
	end
	return true
end

function SettingsRules.reconcile(stored)
	local result = table.clone(defaults)
	result.touchOffsets = {}
	if type(stored) ~= "table" then
		return result
	end

	for key in pairs(defaults) do
		if validValue(key, stored[key]) then
			result[key] = stored[key]
		end
	end
	-- A profile from before per-axis settings used the same multiplier on both axes.
	for vertical, horizontal in pairs(verticalSensitivity) do
		if not validValue(vertical, stored[vertical]) then
			result[vertical] = result[horizontal]
		end
	end
	if type(stored.touchOffsets) == "table" then
		for name in pairs(touchControls) do
			local value = stored.touchOffsets[name]
			if validOffset(name, value) and (value.x ~= 0 or value.y ~= 0) then
				result.touchOffsets[name] = { x = value.x, y = value.y }
			end
		end
	end
	return result
end

function SettingsRules.apply(stored, patch)
	if type(patch) ~= "table" then
		return nil, "Invalid settings update."
	end

	-- Stage the entire patch on a copy so that errors never partially apply.
	local result = SettingsRules.reconcile(stored)
	local changed = false
	for key, value in pairs(patch) do
		if key == "touchOffsets" then
			if type(value) ~= "table" then
				return nil, "Invalid touch layout."
			end
			for name, offset in pairs(value) do
				if not validOffset(name, offset) then
					return nil, "Invalid touch button or position."
				end
				local prior = result.touchOffsets[name]
				if offset.x == 0 and offset.y == 0 then
					if prior then
						result.touchOffsets[name] = nil
						changed = true
					end
				elseif not prior or prior.x ~= offset.x or prior.y ~= offset.y then
					result.touchOffsets[name] = { x = offset.x, y = offset.y }
					changed = true
				end
			end
		elseif not validValue(key, value) then
			return nil, "Invalid setting or value."
		elseif result[key] ~= value then
			result[key] = value
			changed = true
		end
	end
	return result, nil, changed
end

return table.freeze(SettingsRules)
