import contextlib
import io
import json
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
PLACE_SCOPE = {
    "name": "universe-places",
    "operations": ["write"],
    "universeIds": [str(release.UNIVERSE_ID)],
}
PRIVATE_KEY = {"enabled": True, "expired": False, "scopes": [PLACE_SCOPE]}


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
                with patch.object(release, "request_json", return_value={**PRIVATE_UNIVERSE, **override}):
                    with self.assertRaises(release.ReleaseError):
                        release.verify_private_audience()

    def test_private_gate_blocks_both_upload_modes(self):
        with tempfile.TemporaryDirectory() as directory:
            place_file = Path(directory) / "HostileOrders.rbxlx"
            place_file.write_bytes(b"<roblox/>")
            for mode in ("save", "publish"):
                with (
                    self.subTest(mode=mode),
                    patch.object(sys, "argv", ["roblox_release.py", mode, str(place_file)]),
                    patch.dict(release.os.environ, {"ROBLOX_API_KEY": "mock-key"}),
                    patch.object(release, "verify_destination"),
                    patch.object(release, "verify_key"),
                    patch.object(release, "request_json", return_value={**PRIVATE_UNIVERSE, "privacyType": "Public"}),
                    patch.object(release, "upload_place") as upload,
                    contextlib.redirect_stdout(io.StringIO()),
                    contextlib.redirect_stderr(io.StringIO()),
                ):
                    with self.assertRaises(SystemExit) as result:
                        release.main()
                    self.assertEqual(result.exception.code, 1)
                    upload.assert_not_called()

    def test_key_introspection_sends_key_only_in_first_party_json_body(self):
        log = io.StringIO()
        with patch.object(release, "request_json", return_value=PRIVATE_KEY) as request, contextlib.redirect_stdout(log):
            release.verify_key("mock-key")
        self.assertNotIn("mock-key", log.getvalue())
        self.assertEqual(request.call_args.args[0], release.INTROSPECTION_URL)
        self.assertEqual(json.loads(request.call_args.kwargs["body"]), {"apiKey": "mock-key"})
        self.assertNotIn("key", request.call_args.kwargs)

    def test_key_introspection_rejects_inactive_or_wider_scopes(self):
        for metadata in (
            {**PRIVATE_KEY, "enabled": False},
            {**PRIVATE_KEY, "expired": True},
            {**PRIVATE_KEY, "expired": None},
            {**PRIVATE_KEY, "scopes": [PLACE_SCOPE, {"name": "asset", "operations": ["write"]}]},
            {**PRIVATE_KEY, "scopes": [{**PLACE_SCOPE, "operations": ["read", "write"]}]},
            {**PRIVATE_KEY, "scopes": [{**PLACE_SCOPE, "universeIds": ["*"]}]},
            {**PRIVATE_KEY, "scopes": [{**PLACE_SCOPE, "universeIds": [str(release.UNIVERSE_ID), "1"]}]},
            {**PRIVATE_KEY, "scopes": [{**PLACE_SCOPE, "universeIds": ["1"]}]},
        ):
            with self.subTest(metadata=metadata):
                with patch.object(release, "request_json", return_value=metadata):
                    with self.assertRaises(release.ReleaseError):
                        release.verify_key("mock-key")

    def test_upload_uses_pinned_place_and_explicit_version_type(self):
        for publish, version_type in [(False, "Saved"), (True, "Published")]:
            with (
                self.subTest(publish=publish),
                patch.object(release, "request_json", return_value={"versionNumber": 9}) as request,
            ):
                self.assertEqual(release.upload_place("mock-key", b"<roblox/>", publish), 9)
            url = f"{release.VERSIONS_URL}?versionType={version_type}"
            request.assert_called_once_with(
                url, "Place upload", method="POST", key="mock-key", body=b"<roblox/>", content_type="application/xml"
            )

    def test_upload_requires_valid_platform_version_number(self):
        for version in (None, False, -1, "9"):
            with (
                self.subTest(version=version),
                patch.object(release, "request_json", return_value={"versionNumber": version}),
            ):
                with self.assertRaisesRegex(release.ReleaseError, "did not return a valid version"):
                    release.upload_place("mock-key", b"<roblox/>", True)


if __name__ == "__main__":
    unittest.main()
