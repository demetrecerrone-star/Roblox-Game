import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path


class ProfilePersistenceTests(unittest.TestCase):
    def test_profile_lease_and_retry(self):
        project = Path(__file__).resolve().parents[1]
        with tempfile.TemporaryDirectory() as directory:
            scratch = Path(directory)
            for module in ("Arsenal.lua", "Progression.lua", "ZombiesCatalog.lua"):
                shutil.copyfile(project / "src" / "shared" / module, scratch / module)
            source = (project / "src" / "server" / "ProfileService.lua").read_text()
            harness = (project / "tests" / "profile_harness.lua").read_text()
            runner = scratch / "run.luau"
            runner.write_text(f"local profileModule = [====[\n{source}\n]====]\n{harness}")
            subprocess.run(["luau", str(runner)], check=True)


if __name__ == "__main__":
    unittest.main()
