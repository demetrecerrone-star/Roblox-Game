local config = require("../src/shared/Config")
local rules = require("../src/shared/MatchRules")

assert(config.TeamSize == 5 and config.MatchSeconds == 480 and config.KillLimit == 50)
assert(config.RespawnSeconds == 3)
assert(not rules.ready(8, 8, config.TeamSize))
assert(not rules.ready(10, 9, config.TeamSize))
assert(rules.ready(10, 10, config.TeamSize))
assert(not rules.ready(11, 11, config.TeamSize))
assert(rules.outcome(1, 49, 49, 0, config) == nil)
assert(rules.outcome(480, 50, 49, 0, config) == "Rookwell")
assert(rules.outcome(1, 49, 50, 0, config) == "Harrow")
assert(rules.outcome(0, 21, 21, 0, config) == "Draw")
assert(rules.outcome(0, 20, 21, 0, config) == "Harrow")
assert(rules.outcome(300, 20, 21, 30, config) == "Abandoned")
assert(rules.outcome(300, 20, 21, 29.9, config) == nil)
assert(rules.canBackfill(91, 39, 39, config))
assert(not rules.canBackfill(90, 0, 0, config))
assert(not rules.canBackfill(91, 39, 40, config))

local candidates = { "black_harbor", "dustline", "whiteout" }
local random = {
	NextInteger = function(_, minimum, maximum)
		assert(minimum == 1 and maximum >= 1)
		return maximum
	end,
}
assert(rules.voteWinner(candidates, { black_harbor = 3, dustline = 2 }, random) == "black_harbor")
assert(rules.voteWinner(candidates, { black_harbor = 3, dustline = 3 }, random) == "dustline")
assert(rules.voteWinner(candidates, {}, random) == "whiteout")
print("Passed match gates, score and time limits, draws, vacancies and vote ties.")
