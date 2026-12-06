"""Verify or upload a place revision to the dedicated Hostile Orders experience."""

import argparse
import json
import os
from pathlib import Path
from urllib.error import HTTPError, URLError
from urllib.request import HTTPRedirectHandler, Request, build_opener


UNIVERSE_ID = 10777926426
PLACE_ID = 140058432352225
DESTINATION_URL = f"https://apis.roblox.com/universes/v1/places/{PLACE_ID}/universe"
AUDIENCE_URL = f"https://develop.roblox.com/v1/universes/{UNIVERSE_ID}"
INTROSPECTION_URL = "https://apis.roblox.com/api-keys/v1/introspect"
VERSIONS_URL = f"https://apis.roblox.com/universes/v1/{UNIVERSE_ID}/places/{PLACE_ID}/versions"
PLAYTEST_AUDIENCES = {1, 2}  # Editors and PlayTesters in the Roblox UniverseModel API.
MAX_PLACE_SIZE = 10 * 1024 * 1024


class ReleaseError(Exception):
    """A failure that can be reported without displaying headers or raw responses."""


class NoRedirect(HTTPRedirectHandler):
    def redirect_request(self, *args, **kwargs):
        return None


def request_json(url, purpose, *, method="GET", key=None, body=None, content_type=None):
    headers = {"Accept": "application/json"}
    if key:
        headers["x-api-key"] = key
    if content_type:
        headers["Content-Type"] = content_type

    request = Request(url, headers=headers, data=body, method=method)
    try:
        with build_opener(NoRedirect).open(request, timeout=30) as response:
            return json.load(response)
    except HTTPError as error:
        raise ReleaseError(f"{purpose} returned HTTP {error.code}.") from None
    except (TimeoutError, URLError):
        message = f"{purpose} could not reach Roblox or timed out."
        if key and method == "POST":
            message += " Check Creator Dashboard for a new revision before retrying."
        raise ReleaseError(message) from None
    except ValueError:
        raise ReleaseError(f"{purpose} returned invalid JSON.") from None


def verify_destination():
    destination = request_json(DESTINATION_URL, "Place lookup")
    if not isinstance(destination, dict) or str(destination.get("universeId")) != str(UNIVERSE_ID):
        raise ReleaseError("The place lookup did not resolve to the approved Experience 4 universe.")
    print(f"Verified Experience 4 universe {UNIVERSE_ID} and place {PLACE_ID}.", flush=True)


def verify_private_audience():
    metadata = request_json(AUDIENCE_URL, "Experience audience lookup")
    if (
        not isinstance(metadata, dict)
        or str(metadata.get("id")) != str(UNIVERSE_ID)
        or str(metadata.get("rootPlaceId")) != str(PLACE_ID)
        or metadata.get("name") != "Hostile Orders"
        or metadata.get("isArchived") is not False
    ):
        raise ReleaseError("Creator Dashboard metadata must identify the active Hostile Orders root place.")

    audiences = metadata.get("audiences")
    if (
        metadata.get("privacyType") != "Private"
        or not isinstance(audiences, list)
        or any(type(audience) is not int or audience not in PLAYTEST_AUDIENCES for audience in audiences)
    ):
        raise ReleaseError("Roblox did not confirm private playtest access. Check Manage Audience in Creator Dashboard.")
    print("Roblox confirmed private access for Hostile Orders.", flush=True)


def verify_key(key):
    response = request_json(
        INTROSPECTION_URL,
        "Roblox key introspection",
        method="POST",
        body=json.dumps({"apiKey": key}).encode(),
        content_type="application/json",
    )
    if not isinstance(response, dict) or response.get("enabled") is not True or response.get("expired") is not False:
        raise ReleaseError("Roblox did not report an enabled and unexpired key.")

    scopes = response.get("scopes")
    if not isinstance(scopes, list) or len(scopes) != 1 or not isinstance(scopes[0], dict):
        raise ReleaseError("The key must grant only place write access to Hostile Orders.")
    scope = scopes[0]
    universe_ids = scope.get("universeIds")
    if (
        scope.get("name") != "universe-places"
        or scope.get("operations") != ["write"]
        or not isinstance(universe_ids, list)
        or len(universe_ids) != 1
        or str(universe_ids[0]) != str(UNIVERSE_ID)
        or any(scope.get(field) for field in ("userIds", "groupIds", "universeDatastores"))
    ):
        raise ReleaseError("The key must grant only universe-places:write to the approved Hostile Orders universe.")
    print("Roblox verified the enabled, unexpired key is scoped to Hostile Orders place writes.", flush=True)


def upload_place(key, place_data, publish):
    if not 0 < len(place_data) <= MAX_PLACE_SIZE:
        raise ReleaseError("The verified place artifact must contain XML and fit the 10 MiB Place API limit.")
    version_type = "Published" if publish else "Saved"
    result = request_json(
        f"{VERSIONS_URL}?versionType={version_type}",
        "Place upload",
        method="POST",
        key=key,
        body=place_data,
        content_type="application/xml",
    )
    revision = result.get("versionNumber") if isinstance(result, dict) else None
    if type(revision) is not int or revision < 1:
        raise ReleaseError("Roblox did not return a valid version number. Check Creator Dashboard before retrying.")
    return revision


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    subcommands = parser.add_subparsers(dest="mode", required=True)
    subcommands.add_parser("verify", help="check the destination, audience and dedicated key scope")
    subcommands.add_parser("save", help="save an unpublished revision").add_argument("place_file", type=Path)
    subcommands.add_parser("publish", help="publish to the private playtest").add_argument("place_file", type=Path)
    args = parser.parse_args()

    try:
        verify_destination()
        key = os.environ.get("ROBLOX_API_KEY", "")
        if not key or any(character.isspace() for character in key):
            raise ReleaseError("Set the dedicated HOSTILE_ORDERS_ROBLOX_API_KEY repository secret.")
        verify_key(key)
        if args.mode == "verify":
            verify_private_audience()
            return

        try:
            place_data = args.place_file.read_bytes()
        except OSError:
            raise ReleaseError("The verified place artifact could not be read.") from None

        verify_private_audience()
        publish = args.mode == "publish"
        revision = upload_place(key, place_data, publish)
        if publish:
            print(f"Published private playtest revision {revision}. https://www.roblox.com/games/{PLACE_ID}")
        else:
            print(f"Saved unpublished revision {revision}. Place write access verified.")
    except ReleaseError as error:
        parser.exit(1, f"{error}\n")


if __name__ == "__main__":
    main()
