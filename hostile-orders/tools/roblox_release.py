"""Verify or upload a place revision to the dedicated Hostile Orders experience."""

import argparse
import json
import os
from pathlib import Path
import re
import time
from urllib.error import HTTPError, URLError
from urllib.parse import urlencode
from urllib.request import HTTPRedirectHandler, Request, build_opener
from uuid import uuid4


UNIVERSE_ID = 10777926426
PLACE_ID = 140058432352225
ASSET_PATH = f"assets/{PLACE_ID}"
ASSETS_API = "https://apis.roblox.com/assets/v1"
DESTINATION_URL = f"https://apis.roblox.com/universes/v1/places/{PLACE_ID}/universe"
AUDIENCE_URL = f"https://develop.roblox.com/v1/universes/{UNIVERSE_ID}"
PLAYTEST_AUDIENCES = {1, 2}  # Editors and PlayTesters in the Roblox UniverseModel API.


class ReleaseError(Exception):
    """A failure that can be reported without displaying headers or raw responses."""


class NoRedirect(HTTPRedirectHandler):
    def redirect_request(self, *args, **kwargs):
        return None


def request_json(url, purpose, *, key=None, body=None, content_type=None):
    headers = {"Accept": "application/json"}
    if key:
        headers["x-api-key"] = key
    if content_type:
        headers["Content-Type"] = content_type

    method = "PATCH" if body is not None else "GET"
    request = Request(url, headers=headers, data=body, method=method)
    try:
        with build_opener(NoRedirect).open(request, timeout=20) as response:
            return json.load(response)
    except HTTPError as error:
        raise ReleaseError(f"{purpose} returned HTTP {error.code}.") from None
    except (TimeoutError, URLError):
        message = f"{purpose} could not reach Roblox or timed out."
        if method == "PATCH":
            message += " Check Creator Dashboard for a new revision before retrying."
        raise ReleaseError(message) from None
    except ValueError:
        raise ReleaseError(f"{purpose} returned invalid JSON.") from None


def verify_destination():
    destination = request_json(DESTINATION_URL, "Place lookup")
    if not isinstance(destination, dict) or str(destination.get("universeId")) != str(UNIVERSE_ID):
        raise ReleaseError("The place lookup did not resolve to the approved Experience 4 universe.")
    print(f"Verified Experience 4 universe {UNIVERSE_ID} and place {PLACE_ID}.", flush=True)


def previous_published_revision(key):
    page_token = ""
    visited_tokens = set()
    published_revision = None
    while True:
        query = {"maxPageSize": 50}
        if page_token:
            query["pageToken"] = page_token
        url = f"{ASSETS_API}/{ASSET_PATH}/versions?{urlencode(query)}"
        response = request_json(url, "Place version lookup", key=key)
        if isinstance(response, list):
            versions, page_token = response, ""
        elif isinstance(response, dict):
            versions, page_token = response.get("assetVersions"), response.get("nextPageToken", "")
        else:
            raise ReleaseError("Roblox returned an unexpected place version list.")
        if not isinstance(versions, list) or not isinstance(page_token, str):
            raise ReleaseError("Roblox returned an unexpected place version list.")

        for version in versions:
            if not isinstance(version, dict):
                raise ReleaseError("Roblox returned an invalid place version record.")
            match = re.fullmatch(rf"{ASSET_PATH}/versions/([1-9][0-9]*)", str(version.get("path")))
            if not match:
                raise ReleaseError("A listed asset version did not match the target place.")
            if version.get("published") is True:
                revision = int(match.group(1))
                published_revision = max(published_revision or 0, revision)

        if not page_token:
            return published_revision
        if page_token in visited_tokens:
            raise ReleaseError("Roblox repeated a place version page token.")
        visited_tokens.add(page_token)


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


def upload_place(key, place_data, publish):
    boundary = uuid4().hex
    fields = json.dumps({"assetId": PLACE_ID, "assetType": "Place", "published": publish})
    body = (
        f"--{boundary}\r\nContent-Disposition: form-data; name=\"request\"\r\n\r\n"
        f"{fields}\r\n--{boundary}\r\n"
        'Content-Disposition: form-data; name="fileContent"; filename="HostileOrders.rbxlx"\r\n'
        "Content-Type: application/xml\r\n\r\n"
    ).encode() + place_data + f"\r\n--{boundary}--\r\n".encode()

    operation = request_json(
        f"{ASSETS_API}/{ASSET_PATH}",
        "Place upload",
        key=key,
        body=body,
        content_type=f"multipart/form-data; boundary={boundary}",
    )
    operation_path = operation.get("path", "") if isinstance(operation, dict) else ""
    if not isinstance(operation_path, str) or not re.fullmatch(r"operations/[a-zA-Z0-9_-]+", operation_path):
        raise ReleaseError("Roblox returned no valid operation ID. Check Creator Dashboard before retrying.")

    print(f"Roblox accepted {operation_path}. Waiting for confirmation.", flush=True)
    deadline = time.monotonic() + 120
    while operation.get("done") is not True:
        if time.monotonic() >= deadline:
            raise ReleaseError(f"{operation_path} is still pending. Check Creator Dashboard before retrying.")
        time.sleep(4)
        operation = request_json(f"{ASSETS_API}/{operation_path}", "Upload status lookup", key=key)
        if not isinstance(operation, dict):
            raise ReleaseError("Roblox returned an invalid operation status. Check Creator Dashboard before retrying.")

    result = operation.get("response")
    if "error" in operation or not isinstance(result, dict) or result.get("path") != ASSET_PATH:
        raise ReleaseError(f"Roblox did not confirm the update for {ASSET_PATH}. Inspect {operation_path} before retrying.")

    revision = str(result.get("revisionId", ""))
    if not re.fullmatch(r"[1-9][0-9]*", revision):
        raise ReleaseError(f"Roblox did not return a valid updated revision for {operation_path}.")

    published = result.get("isPublished")
    if published is None:
        version_path = f"{ASSET_PATH}/versions/{revision}"
        version = request_json(f"{ASSETS_API}/{version_path}", "New place version lookup", key=key)
        if isinstance(version, dict) and version.get("path") == version_path:
            published = version.get("published")
    if published is not publish:
        raise ReleaseError(f"Roblox did not confirm the requested publication state for revision {revision}.")
    return revision


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    subcommands = parser.add_subparsers(dest="mode", required=True)
    subcommands.add_parser("verify", help="check the destination and Assets API read access")
    subcommands.add_parser("save", help="save an unpublished revision").add_argument("place_file", type=Path)
    subcommands.add_parser("publish", help="publish to the private playtest").add_argument("place_file", type=Path)
    args = parser.parse_args()

    try:
        verify_destination()
        key = os.environ.get("ROBLOX_API_KEY", "")
        if not key or any(character.isspace() for character in key):
            raise ReleaseError("Set the dedicated HOSTILE_ORDERS_ROBLOX_API_KEY repository secret.")
        previous_revision = previous_published_revision(key)
        print("The dedicated key can read the approved place's version history.", flush=True)
        if previous_revision is not None:
            print(f"Previous published revision for rollback is {previous_revision}.", flush=True)

        if args.mode == "verify":
            return

        try:
            place_data = args.place_file.read_bytes()
        except OSError:
            raise ReleaseError("The verified place artifact could not be read.") from None
        if not place_data:
            raise ReleaseError("The verified place artifact is empty.")

        publish = args.mode == "publish"
        if publish:
            verify_private_audience()
        revision = upload_place(key, place_data, publish)
        if publish:
            print(f"Published private playtest revision {revision}. https://www.roblox.com/games/{PLACE_ID}")
        else:
            print(f"Saved unpublished revision {revision}. Place write access verified.")
    except ReleaseError as error:
        parser.exit(1, f"{error}\n")


if __name__ == "__main__":
    main()
