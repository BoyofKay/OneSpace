#!/usr/bin/env python3
"""Fill in an App Store version page, and submit it only when asked to.

  fill    Create or update the page from release/ios_store_page.json: copyright,
          what's new, automatic release after approval, 7-day gradual release,
          the reviewer details of the previous version, and the uploaded build.
  submit  Do all of `fill`, then send the version to App Review.

Both can be run again: they continue from what Apple already has. Logs can be
public, so reviewer details are copied without being shown.
"""
import argparse
import json
import os
from pathlib import Path
import re
import sys
from urllib import error, request

from apple_account import API, APP, fetch, token
from signing import private_key

PAGE = Path(__file__).resolve().parents[2] / "release/ios_store_page.json"
REVIEW_FIELDS = ("contactFirstName", "contactLastName", "contactPhone", "contactEmail",
                 "demoAccountName", "demoAccountPassword", "demoAccountRequired", "notes")
# States in which Apple still lets us change the page.
EDITABLE = {"PREPARE_FOR_SUBMISSION", "DEVELOPER_REJECTED", "REJECTED", "METADATA_REJECTED", "INVALID_BINARY"}


def errors_of(body: dict) -> list[str]:
    """Apple's error codes and texts, without addresses or phone numbers."""
    lines = []
    for item in body.get("errors", []):
        nested = [n for group in item.get("meta", {}).get("associatedErrors", {}).values() for n in group]
        for one in [item, *nested]:
            text = re.sub(r"\S+@\S+|\+?\d[\d ()-]{7,}\d", "[removed]", one.get("detail") or one.get("title") or "")
            lines.append(f"{one.get('code')}: {text}")
    return lines


class Apple:
    def __init__(self, bearer: str):
        self.bearer = bearer

    def get(self, path: str, **query):
        reply, failed = fetch(path, self.bearer, **query)
        if failed.startswith("404"):
            return None
        if failed:
            sys.exit(f"::error::Apple refused to show {path.split('/')[-1]}: {failed}")
        return reply["data"]

    def send(self, method: str, kind: str, attributes=None, relations=None, item: str = ""):
        data = {"type": kind}
        if item:
            data["id"] = item
        if attributes:
            data["attributes"] = attributes
        if relations:
            data["relationships"] = {name: {"data": {"type": to, "id": key}}
                                     for name, (to, key) in relations.items()}
        call = request.Request(API + kind + (f"/{item}" if item else ""), json.dumps({"data": data}).encode(),
                               {"Authorization": "Bearer " + self.bearer, "Content-Type": "application/json"},
                               method=method)
        try:
            with request.urlopen(call, timeout=60) as reply:
                return json.load(reply)["data"]
        except error.HTTPError as failure:
            try:
                lines = errors_of(json.load(failure))
            except ValueError:
                lines = []
            sys.exit("\n".join(f"::error::{method} {kind}: {line}" for line in lines or [str(failure.code)]))


def fill(apple: Apple, app: str, page: dict) -> str:
    versions = apple.get(f"apps/{app}/appStoreVersions", limit=20)
    by_name = {v["attributes"]["versionString"]: v for v in versions}
    builds = apple.get("builds", **{"filter[app]": app, "filter[preReleaseVersion.version]": page["version"],
                                    "filter[expired]": "false", "sort": "-uploadedDate", "limit": 1})
    if not builds:
        sys.exit(f"::error::Apple has no build of {page['version']} yet")
    build = builds[0]
    if build["attributes"]["processingState"] != "VALID":
        sys.exit(f"::error::Build {build['attributes']['version']} is {build['attributes']['processingState']}")
    settings = {"copyright": page["copyright"], "releaseType": "AFTER_APPROVAL"}
    version = by_name.get(page["version"])
    if version is None:
        version = apple.send("POST", "appStoreVersions",
                             {"platform": "IOS", "versionString": page["version"], **settings},
                             {"app": ("apps", app)})
        print(f"Version {page['version']} created")
    elif version["attributes"]["appStoreState"] not in EDITABLE:
        sys.exit(f"::error::Version {page['version']} is {version['attributes']['appStoreState']}, so it can't be changed")
    key = version["id"]
    apple.send("PATCH", "appStoreVersions", settings, {"build": ("builds", build["id"])}, key)
    print(f"Copyright, release after approval and build {build['attributes']['version']} are set")

    texts = apple.get(f"appStoreVersions/{key}/appStoreVersionLocalizations")
    for text in texts:
        locale = text["attributes"]["locale"]
        if locale not in page["whats_new"]:
            sys.exit(f"::error::release/ios_store_page.json has no what's new text for {locale}")
        apple.send("PATCH", "appStoreVersionLocalizations", {"whatsNew": page["whats_new"][locale]}, item=text["id"])
        shots = apple.get(f"appStoreVersionLocalizations/{text['id']}/appScreenshotSets")
        empty = [n for n in ("description", "keywords", "supportUrl") if not text["attributes"].get(n)]
        if empty or not shots:
            sys.exit(f"::error::{locale} is missing {', '.join(empty) or 'screenshots'}")
        print(f"What's new is set for {locale}; description and {len(shots)} screenshot sets are there")

    source = by_name.get(page["reviewer_details_from"])
    old = source and apple.get(f"appStoreVersions/{source['id']}/appStoreReviewDetail")
    if not old:
        sys.exit("::error::The previous version has no reviewer details")
    details = {name: old["attributes"].get(name) for name in REVIEW_FIELDS}
    if not all(details[name] for name in REVIEW_FIELDS if name != "demoAccountRequired"):
        sys.exit("::error::The previous version's reviewer details are incomplete")
    new = apple.get(f"appStoreVersions/{key}/appStoreReviewDetail")
    if new:
        apple.send("PATCH", "appStoreReviewDetails", details, item=new["id"])
    else:
        apple.send("POST", "appStoreReviewDetails", details, {"appStoreVersion": ("appStoreVersions", key)})
    print("Reviewer contact, test login and notes are set")

    if not apple.get(f"appStoreVersions/{key}/appStoreVersionPhasedRelease"):
        apple.send("POST", "appStoreVersionPhasedReleases", {"phasedReleaseState": "INACTIVE"},
                   {"appStoreVersion": ("appStoreVersions", key)})
    print("7-day gradual release is set")
    return key


def submit(apple: Apple, app: str, version: str) -> None:
    waiting = apple.get("reviewSubmissions", **{"filter[app]": app, "filter[platform]": "IOS",
                                                "filter[state]": "READY_FOR_REVIEW"})
    submission = waiting[0] if waiting else apple.send(
        "POST", "reviewSubmissions", {"platform": "IOS"}, {"app": ("apps", app)})
    items = apple.get(f"reviewSubmissions/{submission['id']}/items", include="appStoreVersion")
    linked = [(i.get("relationships", {}).get("appStoreVersion", {}).get("data") or {}).get("id") for i in items]
    if any(key != version for key in linked):
        sys.exit("::error::An unsent review submission already holds something else. Look at it in App Store Connect")
    if not linked:
        apple.send("POST", "reviewSubmissionItems", None, {
            "reviewSubmission": ("reviewSubmissions", submission["id"]),
            "appStoreVersion": ("appStoreVersions", version)})
    sent = apple.send("PATCH", "reviewSubmissions", {"submitted": True}, item=submission["id"])
    print(f"Sent to App Review: {sent['attributes']['state']}")


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("step", choices=("fill", "submit"))
    step = parser.parse_args().step
    page = json.loads(PAGE.read_text())
    if page["version"] != os.environ["VERSION_NAME"]:
        sys.exit(f"::error::release/ios_store_page.json is for {page['version']}")
    apple = Apple(token(private_key(os.environ.get("ASC_KEY_P8", "")),
                        os.environ["ASC_KEY_ID"].strip(), os.environ["ASC_ISSUER_ID"].strip()))
    app = next(a["id"] for a in apple.get("apps", **{"filter[bundleId]": APP})
               if a["attributes"]["bundleId"] == APP)
    version = fill(apple, app, page)
    if step == "submit":
        submit(apple, app, version)
    state = apple.get(f"appStoreVersions/{version}")["attributes"]["appStoreState"]
    print(f"Version {page['version']} is now {state}")


if __name__ == "__main__":
    main()
