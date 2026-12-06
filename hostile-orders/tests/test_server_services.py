import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path


PROJECT = Path(__file__).resolve().parents[1]


def run_luau_service(module, harness, dependencies=()):
    with tempfile.TemporaryDirectory() as directory:
        scratch = Path(directory)
        for dependency in dependencies:
            shutil.copyfile(PROJECT / "src" / "shared" / dependency, scratch / dependency)
        source = (PROJECT / "src" / "server" / module).read_text()
        test = (PROJECT / "tests" / harness).read_text()
        runner = scratch / "run.luau"
        runner.write_text(f"local serviceSource = [====[\n{source}\n]====]\n{test}")
        subprocess.run(["luau", str(runner)], check=True)


class ServerServiceTests(unittest.TestCase):
    def test_profile_lease_and_retry(self):
        run_luau_service(
            "ProfileService.lua",
            "profile_harness.lua",
            (
                "Arsenal.lua", "Progression.lua", "ChallengeRules.lua", "ZombiesCatalog.lua",
                "SettingsRules.lua", "CamouflageCatalog.lua",
            ),
        )

    def test_party_lifecycle(self):
        run_luau_service("PartyService.lua", "party_harness.lua")


if __name__ == "__main__":
    unittest.main()
