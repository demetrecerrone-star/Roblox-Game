local Catalog = require("../src/shared/CampaignCatalog")
local Cinematics = require("../src/server/CampaignCinematics")
local Screen = require("../src/server/CampaignSceneSession")

local shotCount = 0
local sceneNames, openingFrames = {}, {}
for number, mission in Catalog.Missions do
	for _, phase in {"Opening", "Ending"} do
		local dialogue = if phase == "Opening" then mission.opening else mission.ending
		local scene = Cinematics.build(number, phase, mission.operator, dialogue)
		assert(not sceneNames[scene.name])
		sceneNames[scene.name] = true
		assert(scene.cast[1].name == mission.operator)
		local knownCast = {}
		for _, role in scene.cast do
			assert(not knownCast[role.name])
			knownCast[role.name] = true
			assert(#role.stand == 3 and #role.facing == 3)
		end
		assert(#scene.shots == #dialogue + 1 and #scene.comfort.position == 3)
		local establish = scene.shots[1]
		local frameKey = table.concat(establish.from, ",")
		assert(not openingFrames[frameKey], "Author an independent establishing camera for each scene")
		openingFrames[frameKey] = true
		assert(establish.from[1] ~= establish.to[1] or establish.from[2] ~= establish.to[2])
		assert(establish.speaker == nil)

		for index, line in dialogue do
			local shot = scene.shots[index + 1]
			assert(shot.text == line.text and shot.speaker == line.speaker)
			assert(knownCast[shot.speaker])
		end
		for _, shot in scene.shots do
			assert(shot.duration >= 2 and shot.duration <= 7)
			assert(shot.fov >= 40 and shot.fov <= 74)
			assert(#shot.from == 3 and #shot.to == 3 and #shot.focus == 3)
			assert(shot.from[3] >= 4 and shot.to[3] >= 4)
			shotCount += 1
		end
	end
end

local writes, attributes = {}, {}
local player = {}
function player:SetAttribute(name, value)
	table.insert(writes, name)
	attributes[name] = value
end
function player:GetAttribute(name)
	return attributes[name]
end
local root = {Parent = {}, Anchored = false}
local first = Screen.begin(player, root)
assert(root.Anchored)
assert(Screen.publish(first, "wide", "medium", "comfort", 100, 3, 64))
assert(writes[#writes] == "CampaignCameraRevision")
assert(attributes.CampaignCameraRevision == 1 and attributes.CampaignCameraActive)
assert(attributes.CampaignCameraComfort == "comfort")
assert(Screen.publish(first, "medium", "single", "comfort", 103, 4, 49))
assert(attributes.CampaignCameraRevision == 2 and attributes.CampaignCameraFrom == "medium")
Screen.finish(first)
assert(not root.Anchored and attributes.CampaignCameraActive == false)
assert(attributes.CampaignCameraFrom == nil and attributes.CampaignCameraComfort == nil)
assert(attributes.CampaignCameraRevision == 3)

local initiallyAnchored = {Parent = {}, Anchored = true}
local resumed = Screen.begin(player, initiallyAnchored)
assert(Screen.publish(resumed, "new wide", "new end", "comfort", 107, 3, 65))
Screen.finish(first)
assert(not Screen.publish(first, "stale", "stale", "stale", 99, 4, 62))
assert(attributes.CampaignCameraFrom == "new wide" and attributes.CampaignCameraActive)
Screen.finish(resumed)
assert(initiallyAnchored.Anchored and attributes.CampaignCameraActive == false)
assert(attributes.CampaignCameraRevision == 5)

print(("Campaign camera plans passed 24 scenes and %d shots, dialogue order, reduced-motion frames, and lifecycle restoration."):format(shotCount))
