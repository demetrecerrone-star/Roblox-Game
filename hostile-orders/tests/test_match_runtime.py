import unittest

from test_server_services import run_luau_service


class MatchRuntimeTests(unittest.TestCase):
    def test_match_loop(self):
        run_luau_service(
            "Match.lua",
            "match_harness.lua",
            (
                "Config.lua", "Arsenal.lua", "MatchRules.lua", "QueueRules.lua", "ZombiesCatalog.lua",
                "Progression.lua", "ChallengeRules.lua",
            ),
        )


if __name__ == "__main__":
    unittest.main()
