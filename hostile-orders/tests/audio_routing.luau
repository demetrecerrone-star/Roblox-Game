local audio = require("../src/shared/AudioCatalog")
local arsenal = require("../src/shared/Arsenal")

local function attrs(values)
	return { GetAttribute = function(_, attribute) return values[attribute] end }
end

local state = { Phase = "Active" }
local match = attrs(state)
local lobby = attrs({})
local range = attrs({ InRange = true })
local campaign = attrs({ InCampaign = true })
local playerOne = attrs({ InMatch = true })
local playerTwo = attrs({ InMatch = true })
local zombieOne = attrs({ ZombiesActive = true, ZombiesSessionId = "first" })
local zombieTeammate = attrs({ ZombiesActive = true, ZombiesSessionId = "first" })
local zombieOutsider = attrs({ ZombiesActive = true, ZombiesSessionId = "second" })
local zombieWaiting = attrs({ ZombiesActive = true })
local zombieUnassigned = attrs({ ZombiesActive = true })

assert(audio.activity(lobby, match) == "Lobby")
assert(not audio.canHear(lobby, lobby, match) and not audio.canHear(lobby, playerOne, match))
assert(audio.canHear(playerOne, playerOne, match) and audio.canHear(playerOne, playerTwo, match))
assert(not audio.canHear(playerOne, range, match) and not audio.canHear(playerOne, zombieOne, match))
state.Phase = "Loading"
assert(not audio.canHear(playerOne, playerOne, match) and not audio.canHear(playerOne, playerTwo, match))
assert(audio.canHear(range, range, match) and not audio.canHear(range, campaign, match))
assert(audio.canHear(campaign, campaign, match) and not audio.canHear(campaign, attrs({ InCampaign = true }), match))
assert(audio.canHear(zombieOne, zombieTeammate, match) and not audio.canHear(zombieOne, zombieOutsider, match))
assert(not audio.canHear(zombieWaiting, zombieUnassigned, match))

local ids = {}
for _, clip in audio.clips do
	assert(clip.id:match("^%d+$") and not ids[clip.id])
	assert(clip.volume > 0 and clip.volume <= 2)
	if clip.finish then
		assert(clip.finish > (clip.start or 0))
	end
	ids[clip.id] = true
end
assert(audio.clips.staging.looped)
for category, key in audio.weaponShots do
	assert(key == "shot_" .. category and audio.clips[key] and audio.clips[key].finish)
end
for _, weapon in arsenal.Weapons do
	assert(weapon.category == "melee" or audio.weaponShots[weapon.category], "Missing shot for weapon family")
end

print("Passed audio session isolation, private mode routing, and clip selection")
