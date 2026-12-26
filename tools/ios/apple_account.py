#!/usr/bin/env python3
"""Read-only check of the Apple account behind the App Store Connect key.

Answers: does Apple accept the key, is OneSpace in this account, and are the
identifiers that signing needs registered? It changes nothing. Workflow logs can
be public, so it prints only facts about OneSpace and Apple's error codes, never
the key, the IDs or anything else in the account.
"""
import base64
import json
import os
import re
import subprocess
import sys
import tempfile
import time
from urllib import error, parse, request

from identifiers import BUNDLES, SHARE_EXTENSIONS
from signing import private_key

API = "https://api.appstoreconnect.apple.com/v1/"
APP = BUNDLES["production"]
SHARE = SHARE_EXTENSIONS["production"]
# Team of the previous publisher, already public in the website's app link file.
PREVIOUS_TEAM = "83YH99T3ND"
NEEDED = {
    APP: {"PUSH_NOTIFICATIONS", "ASSOCIATED_DOMAINS", "APP_GROUPS"},
    SHARE: {"APP_GROUPS"},
}


def raw_signature(der: bytes) -> bytes:
    """OpenSSL's DER signature as the 64 bytes that a web token needs."""
    numbers, position = [], 2
    for _ in range(2):
        size = der[position + 1]
        numbers.append(int.from_bytes(der[position + 2:position + 2 + size], "big"))
        position += 2 + size
    return b"".join(number.to_bytes(32, "big") for number in numbers)


def token(key: bytes, key_id: str, issuer: str) -> str:
    def encode(data: bytes) -> str:
        return base64.urlsafe_b64encode(data).rstrip(b"=").decode()

    now = int(time.time())
    text = ".".join(encode(json.dumps(part).encode()) for part in (
        {"alg": "ES256", "kid": key_id, "typ": "JWT"},
        {"iss": issuer, "iat": now, "exp": now + 600, "aud": "appstoreconnect-v1"}))
    with tempfile.NamedTemporaryFile() as file:  # created readable by this user only
        file.write(key)
        file.flush()
        signed = subprocess.run(["openssl", "dgst", "-sha256", "-sign", file.name],
                                input=text.encode(), capture_output=True)
    if signed.returncode:
        sys.exit("ASC_KEY_P8 is not a working App Store Connect key")
    return text + "." + encode(raw_signature(signed.stdout))


def fetch(path: str, bearer: str, **query) -> tuple[dict, str]:
    """The answer, or Apple's error code."""
    call = request.Request(API + path + "?" + parse.urlencode(query),
                           headers={"Authorization": "Bearer " + bearer})
    try:
        with request.urlopen(call, timeout=30) as reply:
            return json.load(reply), ""
    except error.HTTPError as failure:
        try:
            code = json.load(failure)["errors"][0]["code"]
        except (ValueError, KeyError, IndexError):
            code = "unknown"
        return {}, f"{failure.code} {re.sub(r'[^A-Z_.a-z]', '', code)}"


def identifier_problems(found: dict[str, set[str]]) -> list[str]:
    problems = []
    for identifier, needed in NEEDED.items():
        if identifier not in found:
            problems.append(f"App ID {identifier} is not registered in this account")
        elif missing := needed - found[identifier]:
            problems.append(f"App ID {identifier} lacks {', '.join(sorted(missing))}")
    return problems


def team_problems(prefixes: set[str], team: str) -> list[str]:
    """With another account's team, Xcode says only "Authentication failed"."""
    if team in prefixes:
        return []
    if prefixes <= {PREVIOUS_TEAM}:
        return []  # nothing here names the account's own team, so it proves nothing
    return ["APPLE_TEAM_ID is not the team of the account that the key belongs to"]


def main() -> None:
    key_id, issuer = (os.environ.get(name, "").strip() for name in ("ASC_KEY_ID", "ASC_ISSUER_ID"))
    problems = []
    for name, value, shape in (("APPLE_TEAM_ID", os.environ.get("APPLE_TEAM_ID", ""), r"[A-Z0-9]{10}"),
                               ("ASC_KEY_ID", os.environ.get("ASC_KEY_ID", ""), r"[A-Z0-9]{10}"),
                               ("ASC_ISSUER_ID", os.environ.get("ASC_ISSUER_ID", ""), r"[0-9a-fA-F-]{36}")):
        if not re.fullmatch(shape, value):
            problems.append(f"{name} is saved but does not look right (extra spaces or another value?)")
    bearer = token(private_key(os.environ.get("ASC_KEY_P8", "")), key_id, issuer)
    apps, failed = fetch("apps", bearer, **{"filter[bundleId]": APP, "limit": 5})
    if failed:
        problems.append(f"Apple refused the key: {failed}")
        sys.exit("\n".join(f"::error::{text}" for text in problems))
    print("Apple accepts the key")
    if os.environ.get("APPLE_TEAM_ID") == PREVIOUS_TEAM:
        problems.append("APPLE_TEAM_ID is the previous publisher's team, not the new account")
    _, failed = fetch("users", bearer, limit=1)
    print("Key has the Admin role" if not failed else f"Key may lack the Admin role: {failed}")
    app = next((item for item in apps["data"] if item["attributes"]["bundleId"] == APP), None)
    if app:
        print("OneSpace is in this account")
        versions, failed = fetch(f"apps/{app['id']}/appStoreVersions", bearer, limit=5)
        for item in versions.get("data", []):
            details = item["attributes"]
            print(f"  version {details['versionString']}: {details.get('appVersionState') or details.get('appStoreState')}")
        # Exporting asks Apple about the app: show that no build reached the account.
        builds, failed = fetch("builds", bearer, **{"filter[app]": app["id"], "sort": "-uploadedDate", "limit": 5})
        print(f"Builds could not be listed: {failed}" if failed else f"Builds in App Store Connect: {len(builds['data'])}")
        for item in builds.get("data", []):
            details = item["attributes"]
            print(f"  build {details['version']}: {details['processingState']}, uploaded {details['uploadedDate']}")
    else:
        problems.append("OneSpace is not in this account yet: the app transfer is not finished")
    ids, failed = fetch("bundleIds", bearer, **{
        "filter[identifier]": APP, "include": "bundleIdCapabilities", "limit": 50})
    if failed:
        problems.append(f"Apple did not list the App IDs: {failed}")
    else:
        kinds = {item["id"]: item["attributes"].get("capabilityType") for item in ids.get("included", [])}
        found = {}
        for item in ids["data"]:
            links = item.get("relationships", {}).get("bundleIdCapabilities", {}).get("data", [])
            found[item["attributes"]["identifier"]] = {kinds.get(link["id"]) for link in links}
            # The query matches by text, so this can only name OneSpace's own App IDs.
            if item["attributes"]["identifier"].startswith(APP):
                print(f"App ID {item['attributes']['identifier']} is registered")
        # Every App ID in the account, because a transferred app can keep its old prefix.
        everything, _ = fetch("bundleIds", bearer, **{"fields[bundleIds]": "seedId", "limit": 200})
        prefixes = {item["attributes"].get("seedId") for item in everything.get("data", [])} - {None, ""}
        team = os.environ.get("APPLE_TEAM_ID", "")
        print("Team ID: " + ("matches this account's App IDs" if team in prefixes else
              "cannot be confirmed, the App IDs only name the previous publisher" if prefixes <= {PREVIOUS_TEAM}
              else "belongs to another account"))
        problems += team_problems(prefixes, team)
        # Xcode can register these while signing, and `signing.py verify` refuses
        # an app without its rights, so this is a warning and not a stop.
        for text in identifier_problems(found):
            print(f"::warning::{text}")
    for kind in ("certificates", "profiles"):
        listed, failed = fetch(kind, bearer, limit=200)
        if failed:
            print(f"::warning::Key cannot read {kind}: {failed}")
            continue
        names = [item["attributes"].get("certificateType") or item["attributes"].get("profileType")
                 for item in listed["data"]]
        print(f"{kind}: " + (", ".join(f"{names.count(n)} {n}" for n in sorted(set(names))) or "none"))
    if problems:
        sys.exit("\n".join(f"::error::{text}" for text in problems))


if __name__ == "__main__":
    main()
