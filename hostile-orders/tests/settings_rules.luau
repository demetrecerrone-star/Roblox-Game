local rules = require("../src/shared/SettingsRules")

local defaults = rules.reconcile(nil)
assert(defaults.fieldOfView == 75 and defaults.reduceFlashes and defaults.subtitles)
assert(defaults.uiScale == 1 and defaults.touchOpacity == 1 and not defaults.touchLeftHanded)
assert(not defaults.toggleAim and not defaults.reducedMotion and next(defaults.touchOffsets) == nil)
assert(rules.reconcile(false).controllerDeadzone == 0.15)
local legacy = rules.reconcile({ lookSensitivity = 1.5, aimSensitivity = 0.75, scopeSensitivity = 0.5 })
assert(legacy.lookSensitivityY == 1.5 and legacy.aimSensitivityY == 0.75 and legacy.scopeSensitivityY == 0.5)
local split = assert(rules.apply(legacy, { lookSensitivity = 2, aimSensitivityY = 0.25, scopeSensitivityY = 1.25 }))
assert(split.lookSensitivity == 2 and split.lookSensitivityY == 1.5)
assert(split.aimSensitivity == 0.75 and split.aimSensitivityY == 0.25)
assert(split.scopeSensitivity == 0.5 and split.scopeSensitivityY == 1.25)
assert(rules.reconcile(split).scopeSensitivityY == 1.25 and rules.reconcile(split).lookSensitivityY == 1.5)
assert(rules.reconcile({ aimSensitivity = 0.75, aimSensitivityY = math.huge }).aimSensitivityY == 0.75)
assert(not rules.apply(split, { lookSensitivityY = 0.24 }))

local stored = {
	lookSensitivity = 0 / 0,
	masterVolume = math.huge,
	invertX = true,
	invertY = "true",
	touchScale = 1.35,
	uiScale = 0.88,
	touchOffsets = {
		fire = { x = 0.45, y = -0.45 },
		melee = { x = 0.1, y = nil },
		pause = { x = 0, y = 0 },
		arbitraryControl = { x = 0.2, y = 0.3 },
	},
}
local reconciled = rules.reconcile(stored)
assert(reconciled.lookSensitivity == 1 and reconciled.masterVolume == 1)
assert(reconciled.invertX and not reconciled.invertY)
assert(reconciled.touchScale == 1.35 and reconciled.uiScale == 0.88)
assert(reconciled.touchOffsets.fire.x == 0.45 and reconciled.touchOffsets.melee == nil)
assert(reconciled.touchOffsets.pause == nil and reconciled.touchOffsets.arbitraryControl == nil)

local patch = { touchOffsets = { aim = { x = -0.12, y = 0.34 } }, reduceFlashes = false, toggleAim = true }
local merged, reason, changed = rules.apply(reconciled, patch)
assert(merged and not reason and changed)
assert(merged.touchOffsets.fire.x == 0.45 and merged.touchOffsets.aim.y == 0.34)
assert(not merged.reduceFlashes and merged.toggleAim)
assert(reconciled.touchOffsets.aim == nil and stored.touchOffsets.fire.x == 0.45)
patch.touchOffsets.aim.y = -0.2
assert(merged.touchOffsets.aim.y == 0.34)

local reset = rules.apply(merged, { touchOffsets = { fire = { x = 0, y = 0 } } })
assert(reset.touchOffsets.fire == nil and reset.touchOffsets.aim.y == 0.34)
local inspectLayout = rules.apply(reset, { touchOffsets = { inspect = { x = 0.12, y = -0.08 } } })
assert(inspectLayout.touchOffsets.inspect.x == 0.12 and reset.touchOffsets.inspect == nil)
local identical, _, noChange = rules.apply(reset, { uiScale = 0.88, touchOffsets = { fire = { x = 0, y = 0 } } })
assert(identical and not noChange)
assert(not rules.apply(reset, { fieldOfView = 100, toggleAim = false }))
assert(reset.toggleAim and reset.fieldOfView == 75)
assert(not rules.apply(reset, { uiScale = 0 / 0 }))
assert(not rules.apply(reset, { scopeSensitivity = -math.huge }))
assert(not rules.apply(reset, { controllerDeadzone = 0.34, rankXP = 1000 }))
assert(not rules.apply(reset, { touchOffsets = { swap = { x = 0, y = 0, z = 0 } } }))
assert(not rules.apply(reset, { touchOffsets = { known = { x = 0, y = 0 } } }))
assert(not rules.apply(reset, { touchOffsets = false }))
assert(not rules.apply(reset, ""))
print("Passed Hostile Orders settings validation, merge and migration assertions")
