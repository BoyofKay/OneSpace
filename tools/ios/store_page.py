#!/usr/bin/env python3
"""Read-only: what a new App Store version of OneSpace still needs.

It changes nothing. Logs can be public, so it says only whether the private
answers (contact, test login) are filled in, never what they are.
"""
import os
import sys

from apple_account import APP, fetch, token
from signing import private_key


def filled(details: dict, *names: str) -> str:
    return ", ".join(f"{name}: {'filled' if details.get(name) not in (None, '') else 'EMPTY'}" for name in names)


def main() -> None:
    bearer = token(private_key(os.environ.get("ASC_KEY_P8", "")),
                   os.environ["ASC_KEY_ID"].strip(), os.environ["ASC_ISSUER_ID"].strip())

    def get(path: str, **query):
        reply, failed = fetch(path, bearer, **query)
        if failed:
            print(f"{path.split('/')[-1]}: not readable ({failed})")
        return reply.get("data") or ([] if path.endswith("s") else {})

    app = next((a for a in get("apps", **{"filter[bundleId]": APP}) if a["attributes"]["bundleId"] == APP), None)
    if not app:
        sys.exit("OneSpace is not readable")
    print("content rights:", app["attributes"].get("contentRightsDeclaration") or "EMPTY")
    for info in get(f"apps/{app['id']}/appInfos"):
        state = info["attributes"].get("state") or info["attributes"].get("appStoreState")
        print(f"app info ({state}), age rating {info['attributes'].get('appStoreAgeRating')}")
        for item in get(f"appInfos/{info['id']}/appInfoLocalizations"):
            print(" ", item["attributes"]["locale"], filled(item["attributes"], "name", "subtitle", "privacyPolicyUrl"))
        rating = get(f"appInfos/{info['id']}/ageRatingDeclaration").get("attributes", {})
        print("  age rating answers missing:", ", ".join(k for k, v in rating.items() if v is None) or "none")
    builds, failed = fetch("builds", bearer, **{"filter[app]": app["id"], "include": "buildBundles", "limit": 5})
    print("builds not readable: " + failed if failed else "rights inside each build:")
    for bundle in builds.get("included", []):
        details = bundle["attributes"]
        for rights in (details.get("entitlements") or {}).values():
            print(f"  {details['bundleId']} (sdk {details.get('sdkBuild')}): push {rights.get('aps-environment')}, "
                  f"names {sorted(rights)}")
    for version in get(f"apps/{app['id']}/appStoreVersions", limit=3):
        details = version["attributes"]
        print(f"version {details['versionString']} ({details.get('appStoreState')}), "
              f"copyright {details.get('copyright')!r}, release {details.get('releaseType')}")
        for item in get(f"appStoreVersions/{version['id']}/appStoreVersionLocalizations"):
            sets = get(f"appStoreVersionLocalizations/{item['id']}/appScreenshotSets")
            print(" ", item["attributes"]["locale"],
                  filled(item["attributes"], "description", "keywords", "supportUrl", "marketingUrl", "whatsNew"),
                  "| screenshots:", ", ".join(s["attributes"]["screenshotDisplayType"] for s in sets) or "none")
        review = get(f"appStoreVersions/{version['id']}/appStoreReviewDetail").get("attributes", {})
        print("  review:", filled(review, "contactFirstName", "contactLastName", "contactPhone", "contactEmail",
                                  "demoAccountName", "demoAccountPassword", "notes"),
              "| test login required:", review.get("demoAccountRequired"))
    print("open submissions:", [s["attributes"].get("state") for s in get(
        "reviewSubmissions", **{"filter[app]": app["id"]})])
    print("countries readable:", bool(get(f"apps/{app['id']}/appAvailabilityV2")))


if __name__ == "__main__":
    main()
