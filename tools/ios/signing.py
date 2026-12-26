#!/usr/bin/env python3
"""Sign OneSpace for the App Store without a Mac, certificate or profile file.

  prepare  Give an unsigned archive its entitlements with ad-hoc signatures.
           Without this step the exported app silently loses push, invitation
           links and the App Group.
  key      Write the App Store Connect key held in ASC_KEY_P8 to a private file.
  options  Write the export options used by `xcodebuild -exportArchive`.
  why      Show Apple's own reason after a failed export. Xcode prints only
           "Authentication failed" and hides the reason in its log bundle.
  verify   Refuse a signed IPA with the wrong team, identity, version or rights.

Apple holds the distribution certificate (cloud signing) and Xcode creates the
App Store profiles, using an App Store Connect API key with the Admin role.
"""
import argparse
import base64
import binascii
import os
from pathlib import Path
import plistlib
import re
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[2]
BUNDLES = {"qa": "com.onespace.onespace.qa", "production": "com.onespace.onespace"}
APP_GROUPS = "com.apple.security.application-groups"
DOMAINS = "com.apple.developer.associated-domains"
EXTENSION = "PlugIns/OneSpaceShare.appex"


def resolved_entitlements(source: Path, environment: str) -> dict:
    """The source entitlements with this environment's values, for App Store push."""
    text = source.read_text().replace("$(ONESPACE_SHARE_GROUP)", "group." + BUNDLES[environment])
    if "$(" in text:
        sys.exit(f"{source.name} has a build setting that signing.py does not know")
    entitlements = plistlib.loads(text.encode())
    if "aps-environment" in entitlements:
        entitlements["aps-environment"] = "production"
    return entitlements


def private_key(value: str) -> bytes:
    """Accept the .p8 as plain text or base64. Never show the value."""
    text = value.lstrip("\ufeff").strip()
    if not text.startswith("-----BEGIN"):
        try:
            text = base64.b64decode("".join(text.split()), validate=True).decode("ascii").strip()
        except (binascii.Error, ValueError):
            text = ""
    if not re.fullmatch(r"-----BEGIN PRIVATE KEY-----[A-Za-z0-9+/=\s]+-----END PRIVATE KEY-----", text):
        sys.exit("ASC_KEY_P8 is not a complete .p8 key. Open the file in Notepad, "
                 "copy everything including the BEGIN and END lines, and save it again.")
    return (text.replace("\r\n", "\n") + "\n").encode()


def signature_problems(app: dict, extension: dict, environment: str, team: str,
                       version: str, build: str) -> list[str]:
    bundle = BUNDLES[environment]
    problems = []
    for label, item, bundle_id in (("app", app, bundle),
                                   ("Share Extension", extension, bundle + ".ShareExtension")):
        rights, info = item["entitlements"], item["info"]
        expected = {
            "bundle ID": (info.get("CFBundleIdentifier"), bundle_id),
            "version": (info.get("CFBundleShortVersionString"), version),
            "build": (info.get("CFBundleVersion"), build),
            "signed team": (item["team"], team),
            "application identifier": (rights.get("application-identifier"), f"{team}.{bundle_id}"),
            "App Group": (rights.get(APP_GROUPS), ["group." + bundle]),
            "debugging": (bool(rights.get("get-task-allow")), False),
        }
        if label == "app":
            expected["push"] = (rights.get("aps-environment"), "production")
            expected["invitation links"] = (rights.get(DOMAINS), ["applinks:onespace.live"])
        problems += [f"{label}: {name} is {got!r}, expected {want!r}"
                     for name, (got, want) in expected.items() if got != want]
        if not item["authority"].startswith(("Apple Distribution", "iPhone Distribution")):
            problems.append(f"{label}: signed by {item['authority']!r}, not for the App Store")
    return problems


def run(*command) -> subprocess.CompletedProcess:
    return subprocess.run([str(part) for part in command], check=True, capture_output=True)


def signed_entitlements(bundle: Path) -> dict:
    data = run("codesign", "-d", "--entitlements", "-", "--xml", bundle).stdout
    return plistlib.loads(data) if data.strip() else {}


def prepare(archive: Path, environment: str) -> None:
    apps = list((archive / "Products/Applications").glob("*.app"))
    if len(apps) != 1:
        sys.exit("Expected exactly one app in the archive")
    app, extension = apps[0], apps[0] / EXTENSION
    if not extension.is_dir():
        sys.exit("The archive is missing the Share Extension")
    # Inside out: an outer signature needs the code inside it to be signed.
    for nested in [*app.rglob("*.framework"), *app.rglob("*.dylib")]:
        run("codesign", "--force", "--sign", "-", nested)
    for bundle, source in ((extension, ROOT / "ios/ShareExtension/ShareExtension.entitlements"),
                           (app, ROOT / "ios/Runner/Runner.entitlements")):
        wanted = resolved_entitlements(source, environment)
        with tempfile.NamedTemporaryFile(suffix=".plist") as stream:
            plistlib.dump(wanted, stream)
            stream.flush()
            run("codesign", "--force", "--sign", "-", "--entitlements", stream.name, bundle)
        if signed_entitlements(bundle) != wanted:
            sys.exit(f"{bundle.name} did not keep its entitlements")
        print(f"{bundle.name}: {', '.join(sorted(wanted))}")
    run("codesign", "--verify", "--deep", "--strict", app)


def signed_bundle(bundle: Path) -> dict:
    details = run("codesign", "-dvv", bundle).stderr.decode()

    def first(name: str) -> str:
        found = re.search(rf"^{name}=(.*)$", details, re.M)
        return found.group(1) if found else ""

    with (bundle / "Info.plist").open("rb") as stream:
        info = plistlib.load(stream)
    return {"info": info, "entitlements": signed_entitlements(bundle),
            "team": first("TeamIdentifier"), "authority": first("Authority")}


def verify(ipa: Path, environment: str, team: str, version: str, build: str) -> None:
    with tempfile.TemporaryDirectory() as folder:
        run("ditto", "-x", "-k", ipa, folder)
        app = next((Path(folder) / "Payload").glob("*.app"))
        run("codesign", "--verify", "--deep", "--strict", app)
        problems = signature_problems(signed_bundle(app), signed_bundle(app / EXTENSION),
                                      environment, team, version, build)
    if problems:
        sys.exit("Signed app rejected:\n" + "\n".join(problems))
    print(f"Signed for the App Store: {BUNDLES[environment]} {version} ({build})")


REASON = re.compile(
    r"""["']?\b(code|title|detail|resultCode|resultString|userString|httpCode|statusCode|status code|"""
    r"""NSLocalizedDescription|NSLocalizedFailureReason|NSLocalizedRecoverySuggestion)\b["']?"""
    r"""\s*[:=]\s*("[^"\n]{1,300}"|[A-Za-z][^"=;,{}\\\n]{0,200}|-?\d{1,6}\b)""")


REQUEST = re.compile(r"\b(?:(GET|POST|PATCH|DELETE)\b[^\n]{0,80}?)?https://([a-z0-9.-]*apple\.com/[A-Za-z0-9/._-]*)")


def apple_reasons(text: str) -> list[str]:
    """Only named reason fields, with anything that could identify someone removed,
    because workflow logs can be public."""
    text = text.replace('\\"', '"')
    found = [(m.start(), m[1], m[2]) for m in REASON.finditer(text)]
    found += [(m.start(), "request", f"{m[1] or ''} {m[2]}".strip()) for m in REQUEST.finditer(text)]
    reasons = []
    for _, name, value in sorted(found):
        value = value.strip('"')
        value = re.sub(r"\S+@\S+", "[email]", value)
        value = re.sub(r"\b[0-9a-fA-F]{8}(?:-[0-9a-fA-F]{4}){3}-[0-9a-fA-F]{12}\b", "[id]", value)
        value = re.sub(r"\b(?=[A-Z0-9]*\d)[A-Z0-9]{10}\b", "[id]", value)
        value = re.sub(r"[A-Za-z0-9+/_-]{40,}[A-Za-z0-9+/_.=-]*", "[removed]", value)
        line = f"{name}: {value.strip()}"
        # Requests and their results repeat on purpose: their order is the story.
        if line not in reasons or name in ("request", "statusCode", "status code") and line != reasons[-1]:
            reasons.append(line)
    return reasons


def why(folder: Path) -> None:
    logs = sorted(folder.rglob("*.xcdistributionlogs/*.log"))
    print(f"Apple's reasons, from {len(logs)} Xcode logs:")
    for log in logs:
        reasons = apple_reasons(log.read_text(errors="replace"))
        if reasons:
            print(f"{log.name}\n  " + "\n  ".join(reasons[-60:]))


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__,
                                     formatter_class=argparse.RawDescriptionHelpFormatter)
    commands = parser.add_subparsers(dest="command", required=True)
    sub = commands.add_parser("prepare")
    sub.add_argument("archive", type=Path)
    sub.add_argument("environment", choices=BUNDLES)
    sub = commands.add_parser("key")
    sub.add_argument("output", type=Path)
    sub = commands.add_parser("options")
    sub.add_argument("output", type=Path)
    sub.add_argument("--team", required=True)
    sub = commands.add_parser("why")
    sub.add_argument("folder", type=Path)
    sub = commands.add_parser("verify")
    sub.add_argument("ipa", type=Path)
    sub.add_argument("environment", choices=BUNDLES)
    for name in ("--team", "--version", "--build"):
        sub.add_argument(name, required=True)
    args = parser.parse_args()
    if args.command == "prepare":
        prepare(args.archive, args.environment)
    elif args.command == "key":
        data = private_key(os.environ.get("ASC_KEY_P8", ""))
        args.output.parent.mkdir(parents=True, exist_ok=True)
        with os.fdopen(os.open(args.output, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600), "wb") as f:
            f.write(data)
        print("App Store Connect key is ready")
    elif args.command == "options":
        if not re.fullmatch(r"[A-Z0-9]{10}", args.team):
            sys.exit("APPLE_TEAM_ID must be the 10-character Team ID")
        args.output.write_bytes(plistlib.dumps({
            "method": "app-store-connect", "destination": "export", "signingStyle": "automatic",
            "teamID": args.team, "manageAppVersionAndBuildNumber": False, "uploadSymbols": True}))
    elif args.command == "why":
        why(args.folder)
    else:
        verify(args.ipa, args.environment, args.team, args.version, args.build)


if __name__ == "__main__":
    main()
