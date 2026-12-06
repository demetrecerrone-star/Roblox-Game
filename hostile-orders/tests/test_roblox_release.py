import contextlib
import io
import sys
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "tools"))
import roblox_release as release


PRIVATE_UNIVERSE = {
    "id": release.UNIVERSE_ID,
    "rootPlaceId": release.PLACE_ID,
    "name": "Hostile Orders",
    "isArchived": False,
    "privacyType": "Private",
    "audiences": [1, 2],
}


class RobloxReleaseTests(unittest.TestCase):
    def test_destination_mismatch(self):
        with patch.object(release, "request_json", return_value={"universeId": 30871}):
            with self.assertRaisesRegex(release.ReleaseError, "approved Experience 4"):
                release.verify_destination()

    def test_private_playtest_requires_explicit_private_audience(self):
        with (
            patch.object(release, "request_json", return_value=PRIVATE_UNIVERSE),
            contextlib.redirect_stdout(io.StringIO()),
        ):
            release.verify_private_audience()

        for override in (
            {"privacyType": "Public"},
            {"privacyType": None},
            {"audiences": [1, 3]},
            {"audiences": [1, 4]},
            {"audiences": [99]},
            {"audiences": [True]},
            {"audiences": None},
            {"rootPlaceId": 123},
            {"name": "Skyline Circuit"},
        ):
            with self.subTest(override=override):
                metadata = {**PRIVATE_UNIVERSE, **override}
                with patch.object(release, "request_json", return_value=metadata):
                    with self.assertRaises(release.ReleaseError):
                        release.verify_private_audience()

    def test_private_gate_blocks_the_upload(self):
        with tempfile.TemporaryDirectory() as directory:
            place_file = Path(directory) / "HostileOrders.rbxlx"
            place_file.write_bytes(b"<roblox/>")
            with (
                patch.object(sys, "argv", ["roblox_release.py", "publish", str(place_file)]),
                patch.dict(release.os.environ, {"ROBLOX_API_KEY": "mock-key"}),
                patch.object(release, "verify_destination"),
                patch.object(release, "previous_published_revision", return_value=8),
                patch.object(release, "request_json", return_value={**PRIVATE_UNIVERSE, "privacyType": "Public"}),
                patch.object(release, "upload_place") as upload,
                contextlib.redirect_stdout(io.StringIO()),
                contextlib.redirect_stderr(io.StringIO()),
            ):
                with self.assertRaises(SystemExit) as result:
                    release.main()
                self.assertEqual(result.exception.code, 1)
                upload.assert_not_called()

    def test_backup_revision_excludes_unpublished_saves(self):
        versions = [
            {"path": f"{release.ASSET_PATH}/versions/9", "published": False},
            {"path": f"{release.ASSET_PATH}/versions/8", "published": True},
            {"path": f"{release.ASSET_PATH}/versions/7", "published": True},
        ]
        with patch.object(release, "request_json", return_value=versions):
            self.assertEqual(release.previous_published_revision("mock-key"), 8)

    def test_save_waits_for_unpublished_revision_confirmation(self):
        initial_operation = {"path": "operations/test-transaction"}
        completed_operation = {
            "done": True,
            "response": {"path": release.ASSET_PATH, "revisionId": "9", "isPublished": False},
        }
        with (
            patch.object(release, "request_json", side_effect=[initial_operation, completed_operation]) as request,
            patch.object(release.time, "sleep"),
            contextlib.redirect_stdout(io.StringIO()),
        ):
            self.assertEqual(release.upload_place("mock-key", b"<roblox/>", False), "9")
            upload, poll = request.call_args_list
            self.assertIn(b'"published": false', upload.kwargs["body"])
            self.assertIn(b"<roblox/>", upload.kwargs["body"])
            self.assertTrue(poll.args[0].endswith(initial_operation["path"]))

    def test_operation_with_wrong_publication_state_fails(self):
        response = {
            "path": "operations/example",
            "done": True,
            "response": {"path": release.ASSET_PATH, "revisionId": "9", "isPublished": False},
        }
        with (
            patch.object(release, "request_json", return_value=response),
            contextlib.redirect_stdout(io.StringIO()),
        ):
            with self.assertRaisesRegex(release.ReleaseError, "did not confirm"):
                release.upload_place("mock-key", b"<roblox/>", True)


if __name__ == "__main__":
    unittest.main()
