local MatchRules = {}

function MatchRules.ready(rosterSize, readyCount, teamSize)
	return rosterSize == teamSize * 2 and readyCount == rosterSize
end

function MatchRules.canBackfill(remaining, rookwell, harrow, config)
	return remaining > config.BackfillTimeCutoff
		and math.max(rookwell, harrow) < config.BackfillScoreCutoff
end

function MatchRules.outcome(remaining, rookwell, harrow, emptySeconds, config)
	if emptySeconds >= config.EmptyTeamSeconds then
		return "Abandoned"
	end
	if remaining > 0 and math.max(rookwell, harrow) < config.KillLimit then
		return nil
	end
	if rookwell == harrow then
		return "Draw"
	end
	return if rookwell > harrow then "Rookwell" else "Harrow"
end

function MatchRules.voteWinner(candidates, votes, random)
	local best = -1
	local eligible = {}
	for _, candidate in candidates do
		local count = votes[candidate] or 0
		if count > best then
			best = count
			table.clear(eligible)
		end
		if count == best then
			table.insert(eligible, candidate)
		end
	end
	return eligible[random:NextInteger(1, #eligible)]
end

return table.freeze(MatchRules)
