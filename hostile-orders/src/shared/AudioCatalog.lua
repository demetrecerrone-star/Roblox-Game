local AudioCatalog = {}

-- Public Creator Store effects are selected at runtime after they load.
-- The original shot remains available for comparison in the Firing Range.
AudioCatalog.clips = {
	shot = { id = "124078846745111", volume = 0.50 },
	staging = { id = "92537119163750", volume = 0.30, looped = true, disabled = true },

	-- Pro Sound Effects. Each region contains one report, including on automatic weapons.
	shot_ar = { id = "9113178500", volume = 0.38, finish = 0.54 },
	shot_pistol = { id = "9117400340", volume = 0.44, finish = 0.25 },
	shot_shotgun = { id = "9112909615", volume = 0.64, finish = 0.23 },
	shot_smg = { id = "9113178230", volume = 0.37, finish = 0.20 },
	shot_lmg = { id = "9114705186", volume = 0.47, start = 1.0, finish = 1.32 },
	shot_marksman = { id = "9118174539", volume = 0.43, finish = 0.38 },
	shot_sniper = { id = "9118173988", volume = 0.56, finish = 0.48 },
	shot_launcher = { id = "9113169432", volume = 0.70, start = 0.77, finish = 1.67 },

	reload = { id = "9116331838", volume = 0.71, start = 2.14, finish = 3.39 },
	hit = { id = "9114213267", volume = 0.67, finish = 0.20 },
	confirm = { id = "9118777437", volume = 1.20, finish = 0.27 },
	equipment = { id = "9114461101", volume = 0.68, start = 0.15, finish = 0.66 },
	melee = { id = "9118658975", volume = 0.68, start = 0.12, finish = 0.68 },
	round = { id = "9125935266", volume = 0.77 },
	wave = { id = "9119103113", volume = 0.90, finish = 0.64 },
	extraction = { id = "9113089565", volume = 0.72, finish = 1.35 },
	growl = { id = "9113973128", volume = 0.44, start = 0.11, finish = 1.14, minDistance = 5, maxDistance = 44 },
}

AudioCatalog.weaponShots = {
	ar = "shot_ar", pistol = "shot_pistol", shotgun = "shot_shotgun", smg = "shot_smg",
	lmg = "shot_lmg", marksman = "shot_marksman", sniper = "shot_sniper", launcher = "shot_launcher",
}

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
