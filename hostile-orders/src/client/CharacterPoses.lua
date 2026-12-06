local CharacterPoses = {}

local identity = CFrame.identity
local jointNames = {
	root = "root", rootjoint = "root", lowertorso = "root", torso = "root",
	waist = "waist", uppertorso = "waist", neck = "neck", head = "neck",
	lefthip = "leftHip", leftupperleg = "leftHip", leftleg = "leftHip",
	righthip = "rightHip", rightupperleg = "rightHip", rightleg = "rightHip",
	leftknee = "leftKnee", leftlowerleg = "leftKnee",
	rightknee = "rightKnee", rightlowerleg = "rightKnee",
	leftankle = "leftAnkle", leftfoot = "leftAnkle",
	rightankle = "rightAnkle", rightfoot = "rightAnkle",
}

local function rotation(pitch, yaw, roll)
	return CFrame.Angles(math.rad(pitch), math.rad(yaw), math.rad(roll))
end

local function pose(pitch, height, preserve, legs, stride)
	return {
		frames = {
			root = CFrame.new(0, height, 0) * rotation(pitch, 0, 0),
			waist = rotation(-pitch * 0.14, 0, 0),
			neck = rotation(-pitch * 0.54, 0, 0),
			leftHip = rotation(legs.leftHip, 0, -legs.spread),
			rightHip = rotation(legs.rightHip, 0, legs.spread),
			leftKnee = rotation(legs.leftKnee or 0, 0, 0),
			rightKnee = rotation(legs.rightKnee or 0, 0, 0),
			leftAnkle = rotation(-(legs.leftKnee or 0) * 0.28, 0, 0),
			rightAnkle = rotation(-(legs.rightKnee or 0) * 0.28, 0, 0),
		},
		preserve = preserve,
		stride = stride or 0,
	}
end

local poses = {
	Sprint = pose(-13, -0.08, 0.90, { leftHip = 5, rightHip = 5, spread = 0 }),
	TacticalSprint = pose(-22, -0.12, 0.80, { leftHip = 7, rightHip = 4, spread = 3 }),
	Crouch = pose(-11, -0.43, 0.27, { leftHip = -23, rightHip = -29, leftKnee = 49, rightKnee = 51, spread = 6 }, 18),
	Prone = pose(-76, -1.08, 0.04, { leftHip = 13, rightHip = 11, leftKnee = 12, rightKnee = 10, spread = 8 }, 10),
	Downed = pose(-70, -1.00, 0.10, { leftHip = 14, rightHip = 6, leftKnee = 15, rightKnee = 23, spread = 5 }, 8),
	Slide = pose(21, -0.62, 0.08, { leftHip = -40, rightHip = -64, leftKnee = 23, rightKnee = 12, spread = 6 }),
	Vault = pose(-31, 0.02, 0.15, { leftHip = -41, rightHip = -52, leftKnee = 45, rightKnee = 37, spread = 4 }),
	Mantle = pose(-23, -0.07, 0.20, { leftHip = -50, rightHip = -19, leftKnee = 61, rightKnee = 25, spread = 4 }),
}

local wallPoses = {}
for _, side in { -1, 1 } do
	local sameLeft = side == -1
	local wallPose = pose(-13, -0.09, 0.21, {
		leftHip = sameLeft and -10 or -42,
		rightHip = sameLeft and -42 or -10,
		leftKnee = sameLeft and 51 or 24,
		rightKnee = sameLeft and 24 or 51,
		spread = 6,
	}, 22)
	wallPose.frames.root *= rotation(0, 0, -17 * side)
	wallPose.frames.waist *= rotation(-4, 0, 4 * side)
	wallPose.frames.neck *= rotation(4, 0, 8 * side)
	wallPoses[side] = wallPose
end

local function normalized(name)
	return string.lower((string.gsub(name or "", "[%s_%-]", "")))
		:gsub("rigattachment$", "")
end

function CharacterPoses.JointKey(name, connectedPartName)
	return jointNames[normalized(name)] or jointNames[normalized(connectedPartName)]
end

function CharacterPoses.Get(state, side)
	if state == "WallRun" then
		return wallPoses[side == -1 and -1 or 1]
	end
	return poses[state]
end

function CharacterPoses.TraversalWeight(started, ends, now)
	if started > 0 and ends > started then
		local phase = math.clamp((now - started) / (ends - started), 0, 1)
		return 0.32 + 0.68 * math.sin(math.pi * phase)
	end
	return 1
end

function CharacterPoses.Sample(poseConfig, jointKey, strideCycle, movement, weight)
	local offset = poseConfig and poseConfig.frames[jointKey]
	if not offset then
		return identity, 1
	end
	if poseConfig.stride > 0 and movement > 0 then
		local side = (jointKey == "leftHip" or jointKey == "leftKnee") and -1 or 1
		local swing = math.sin(strideCycle) * movement * side * poseConfig.stride
		if jointKey == "leftHip" or jointKey == "rightHip" then
			offset *= rotation(swing, 0, 0)
		elseif jointKey == "leftKnee" or jointKey == "rightKnee" then
			offset *= rotation(math.max(0, -0.56 * swing), 0, 0)
		end
	end
	return identity:Lerp(offset, weight), 1 + (poseConfig.preserve - 1) * weight
end

function CharacterPoses.PlanarIndicator(cameraSpaceDirection)
	local onRadar = Vector2.new(cameraSpaceDirection.X, cameraSpaceDirection.Z)
	if onRadar.Magnitude <= 0.01 then
		return nil
	end
	local direction = onRadar.Unit
	return direction, math.deg(math.atan2(direction.Y, direction.X)) + 90
end

return CharacterPoses
