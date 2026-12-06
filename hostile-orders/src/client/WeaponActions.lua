local WeaponActions = {}

local identity = CFrame.identity
local blends = {
	pistol = { weight = 0.82, settle = 0.85, inspect = 0.90 },
	smg = { weight = 0.90, settle = 1.00, inspect = 1.00 },
	shotgun = { weight = 1.07, settle = 1.04, inspect = 0.94 },
	lmg = { weight = 1.17, settle = 1.08, inspect = 0.75 },
	sniper = { weight = 1.04, settle = 1.06, inspect = 0.78 },
	launcher = { weight = 1.20, settle = 1.13, inspect = 0.70 },
	melee = { weight = 1.00, settle = 1.00, inspect = 0.92 },
}
local standard = { weight = 1.00, settle = 1.00, inspect = 1.00 }
local calmStances = { Stand = true, Crouch = true, Prone = true }

local function smooth(progress)
	local t = math.clamp(progress, 0, 1)
	return t * t * (3 - 2 * t)
end

local function riseBetween(progress, low, high)
	return smooth((progress - low) / (high - low))
end

local function envelope(progress, start, rising, falling, finish)
	return riseBetween(progress, start, rising) * (1 - riseBetween(progress, falling, finish))
end

function WeaponActions.Progress(startAt, finishAt, now)
	if startAt <= 0 or finishAt <= startAt then
		return nil
	end
	return math.clamp((now - startAt) / (finishAt - startAt), 0, 1)
end

function WeaponActions.Reload(category, progress, empty, reduced)
	local style = blends[category] or standard
	local scale = reduced and 0.44 or 1
	local dip = envelope(progress, 0, 0.22, if empty then 0.78 else 0.64, 1) * style.weight
	local exchange = envelope(progress, 0.14, if empty then 0.41 else 0.34, 0.55, if empty then 0.78 else 0.68)
	local settle = if empty then envelope(progress, 0.68, 0.78, 0.81, 0.98) * style.settle else 0
	local drop = dip * (empty and 0.40 or 0.27) * scale
	local body = CFrame.new(-0.09 * dip * scale, -drop - 0.052 * settle * scale, 0.08 * dip * scale)
		* CFrame.Angles((-0.18 * dip - 0.12 * settle) * scale, 0.18 * dip * scale, 0.20 * dip * scale)
	local hand = CFrame.new(-0.076 * exchange * scale, (-0.21 * exchange - 0.045 * settle) * scale, 0.07 * exchange * scale)
		* CFrame.Angles(0.05 * settle * scale, 0, 0.13 * exchange * scale)
	local prop = CFrame.new(-0.06 * exchange * scale, -0.20 * exchange * scale, 0.11 * exchange * scale)
	return body, hand, prop
end

function WeaponActions.CanInspect(stance, aiming, reloading, busy)
	return calmStances[stance] == true and not aiming and not reloading and not busy
end

function WeaponActions.Inspect(category, progress, reduced)
	local style = blends[category] or standard
	local scale = style.inspect * (reduced and 0.44 or 1)
	local presentation = envelope(progress, 0, 0.27, 0.63, 1) * scale
	local turn = envelope(progress, 0.24, 0.51, 0.59, 0.86) * scale
	return CFrame.new(-0.20 * presentation, 0.079 * presentation, 0.012 * presentation)
		* CFrame.Angles(0.12 * presentation, -0.31 * presentation + 0.13 * turn, -0.25 * presentation)
end

function WeaponActions.Holster(progress, reduced)
	local weight = riseBetween(progress, 0, 0.45)
	local shift = CFrame.new(0.035 * weight, -(reduced and 0.49 or 0.86) * weight, 0.09 * weight)
	return shift * (if reduced then identity else CFrame.Angles(-0.23 * weight, 0.02 * weight, -0.12 * weight))
end

function WeaponActions.Draw(progress, reduced, afterHolster)
	local delay = afterHolster and 0.39 or 0
	local weight = 1 - riseBetween(progress, delay, 1)
	local depth = if afterHolster then (reduced and 0.85 or 1.07) else (reduced and 0.36 or 0.69)
	local shift = CFrame.new(0.025 * weight, -depth * weight, 0.05 * weight)
	return shift * (if reduced then identity else CFrame.Angles(-0.20 * weight, 0, -0.10 * weight))
end

return WeaponActions
