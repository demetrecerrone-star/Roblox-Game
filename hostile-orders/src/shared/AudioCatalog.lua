local AudioCatalog = {}

AudioCatalog.clips = {
	shot = { id = "124078846745111", volume = 0.50, granted = true },
	heavy = { id = "105826398428670", volume = 0.58 },
	reload = { id = "79931819330759", volume = 0.36 },
	hit = { id = "101702674358904", volume = 0.24 },
	confirm = { id = "114981180046664", volume = 0.28 },
	equipment = { id = "101815979180043", volume = 0.45 },
	round = { id = "139944906702504", volume = 0.41 },
	staging = { id = "92537119163750", volume = 0.30, looped = true },
}

-- Creator Store clips for the Firing Range audition. The client checks each asset's load status.
AudioCatalog.rangeShots = {
	ar = { id = "9113178500", volume = 0.46 }, -- Assault Rifle 3 (SFX)
	pistol = { id = "2811598570", volume = 0.40 }, -- Gun Shot
	shotgun = { id = "121022761205538", volume = 0.52 }, -- Remington-870 Fire
}

local heavyCategories = { shotgun = true, launcher = true, lmg = true, sniper = true }

function AudioCatalog.shotClip(category)
	return if heavyCategories[category] and AudioCatalog.clips.heavy.granted then "heavy" else "shot"
end

function AudioCatalog.activity(player, matchState)
	if player:GetAttribute("ZombiesActive") == true then
		return "Zombies", player:GetAttribute("ZombiesSessionId")
	elseif player:GetAttribute("InCampaign") == true then
		return "Campaign"
	elseif player:GetAttribute("InRange") == true then
		return "Range"
	elseif player:GetAttribute("InMatch") == true then
		return "Match", matchState:GetAttribute("Phase")
	end
	return "Lobby"
end

function AudioCatalog.canHear(listener, source, matchState)
	local activity, scope = AudioCatalog.activity(listener, matchState)
	if source == listener then
		return activity ~= "Lobby" and (activity ~= "Match" or scope == "Active")
	elseif activity == "Match" or activity == "Zombies" then
		local otherActivity, otherScope = AudioCatalog.activity(source, matchState)
		return activity == otherActivity and scope == otherScope
			and (if activity == "Match" then scope == "Active" else type(scope) == "string" and scope ~= "")
	end
	return false
end

return AudioCatalog
