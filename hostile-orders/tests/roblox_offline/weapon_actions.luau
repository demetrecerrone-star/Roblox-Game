-- From hostile-orders/, run: lune run tests/roblox_offline/weapon_actions.luau
local fs = require('@lune/fs')
local luau = require('@lune/luau')
local roblox = require('@lune/roblox')
local program = luau.load(fs.readFile('src/client/WeaponActions.lua'))
setfenv(program, setmetatable({ CFrame = roblox.CFrame }, { __index = getfenv() }))
local actions = program()
local identity = roblox.CFrame.identity

assert(actions.Progress(50, 54, 52) == 0.5)
assert(actions.Progress(50, 54, 49.5) == 0 and actions.Progress(50, 54, 55) == 1)
assert(not actions.Progress(0, 0, 100) and not actions.Progress(60, 50, 55))

for _, category in { 'ar', 'smg', 'shotgun', 'lmg', 'marksman', 'sniper', 'pistol', 'launcher' } do
	for _, empty in { false, true } do
		local pose, hand, prop = actions.Reload(category, 0, empty, false)
		assert(pose == identity and hand == identity and prop == identity)
		pose, hand, prop = actions.Reload(category, 0.42, empty, false)
		assert(pose.Position.Y < 0 and hand.Position.Y < 0 and prop.Position.Y < 0)
		pose, hand, prop = actions.Reload(category, 1, empty, false)
		assert(pose == identity and hand == identity and prop == identity)
	end
	local emptyPose, emptyHand = actions.Reload(category, 0.79, true, false)
	local tactical = actions.Reload(category, 0.79, false, false)
	local reducedPose, reducedHand = actions.Reload(category, 0.79, true, true)
	assert(emptyPose.Position.Y < tactical.Position.Y and emptyHand.Position.Y < 0)
	assert(reducedPose.Position.Magnitude < emptyPose.Position.Magnitude)
	assert(reducedHand.Position.Magnitude < emptyHand.Position.Magnitude)
end
assert(actions.CanInspect('Stand', false, false, false) and actions.CanInspect('Prone', false, false, false))
assert(not actions.CanInspect('Sprint', false, false, false) and not actions.CanInspect('Downed', false, false, false))
assert(not actions.CanInspect('Stand', true, false, false) and not actions.CanInspect('Stand', false, true, false))
assert(not actions.CanInspect('Stand', false, false, true))
assert(actions.Inspect('ar', 0, false) == identity and actions.Inspect('ar', 1, false) == identity)
assert(actions.Inspect('ar', 0.4, true).Position.Magnitude < actions.Inspect('ar', 0.4, false).Position.Magnitude)
assert(actions.Holster(0, false) == identity and actions.Draw(1, false, true) == identity)
assert(actions.Holster(0.45, false).Position.Y < actions.Holster(0.45, true).Position.Y)
assert(actions.Draw(0.25, false, true).Position.Y == actions.Draw(0, false, true).Position.Y)
assert(actions.Draw(0.66, false, true).Position.Y > actions.Draw(0.36, false, true).Position.Y)
print('Weapon action poses passed: partial-magazine and empty reloads, hand recovery, inspect gating, draw/holster sequencing, and reduced motion')
