#!/usr/bin/env python3
"""Install the GoogleService-Info.plist held in the FIREBASE_PLIST variable.

The GitHub secret may hold the raw file text or its base64 form. The value is
never printed, and it must belong to the bundle ID being built.
"""
import argparse
import base64
import binascii
from pathlib import Path
import os
import plistlib

BUNDLES = {"qa": "com.onespace.onespace.qa", "production": "com.onespace.onespace"}


def read_plist(value: str, environment: str) -> bytes:
    text = value.lstrip("\ufeff").strip()
    if text.startswith("<"):
        data = text.encode("utf-8")
    else:
        try:
            data = base64.b64decode("".join(text.split()), validate=True)
        except (binascii.Error, ValueError):
            raise SystemExit(f"The {environment} Firebase secret is neither a "
                             "GoogleService-Info.plist nor its base64 form") from None
    try:
        plist = plistlib.loads(data)
    except Exception:
        raise SystemExit(f"The {environment} Firebase secret is not a readable "
                         "GoogleService-Info.plist (is it complete?)") from None
    bundle = BUNDLES[environment]
    if not isinstance(plist, dict) or plist.get("BUNDLE_ID") != bundle:
        raise SystemExit(f"The {environment} Firebase file is not for {bundle}")
    if not plist.get("GOOGLE_APP_ID"):
        raise SystemExit(f"The {environment} Firebase file has no GOOGLE_APP_ID")
    return data


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("environment", choices=BUNDLES)
    parser.add_argument("--optional", action="store_true",
                        help="continue without Firebase when the secret is empty")
    parser.add_argument("--output", type=Path, default=Path("ios/Runner/GoogleService-Info.plist"))
    args = parser.parse_args()
    value = os.environ.get("FIREBASE_PLIST", "")
    if not value.strip():
        if args.optional:
            print(f"iOS Firebase not configured for {args.environment}: "
                  "notification delivery is not verified")
            return
        raise SystemExit(f"The {args.environment} Firebase secret is empty")
    args.output.write_bytes(read_plist(value, args.environment))
    print(f"Firebase iOS configuration installed for {BUNDLES[args.environment]}")


if __name__ == "__main__":
    main()
