#!/usr/bin/env bash
# iOS publishing provider package ("Plan B", PROJECT_BOOK D156): a standalone, sanitized snapshot of the OneSpace PRODUCTION
# iPhone app that the publishing provider builds, signs and uploads from his own Mac and Apple account.
# Built from ONE commit with an explicit ALLOWLIST (never "copy everything, then delete"): app code, iOS project (app + Share
# Extension), assets, dependency manifest + lockfile and the two iOS identity tools. No database files, Android, website, tests,
# CI, docs, Git history or secrets. The iOS project is pre-wired for Production (com.onespace.onespace, Production backend),
# push (aps-environment production), the App Group, invitation links (applinks:onespace.live) and the provider's Team ID.
# The owner hands over the Production Firebase file GoogleService-Info.plist (public client configuration) separately.
# Fails when the scan finds anything forbidden. Never developed further: fixes go to this repository and a new package.
#
# Usage (from anywhere in the repository): tools/ios/provider_source_package.sh <commit> <out-dir> <Team ID> [build number] [marketing version]
set -euo pipefail
SHA="${1:?commit}"; OUT="${2:?out dir}"; TEAM_ID="${3:?Team ID of the provider (10 characters)}"; BUILD="${4:-1}"
[[ "$TEAM_ID" =~ ^[A-Z0-9]{10}$ ]] || { echo "Team ID must be 10 capital letters/digits"; exit 1; }
[[ "$BUILD" =~ ^[1-9][0-9]{0,5}$ ]] || { echo "build number must be a positive whole number"; exit 1; }
# Preserve old invocations. For a new store version pass the approved marketing
# version separately from the build number, as in the Android Play build.
VERSION="${5-1.0.0}"
[[ "$VERSION" =~ ^[0-9]{1,10}\.[0-9]{1,10}\.[0-9]{1,10}$ ]] || { echo "marketing version must have three numeric components"; exit 1; }
BUNDLE_ID="com.onespace.onespace"   # Production; QA (com.onespace.onespace.qa) is never packaged for the provider
SHARE_GROUP="group.com.onespace.onespace"
FLUTTER_VERSION="3.50.0"            # same as ios-testflight.yml
ROOT="$(git rev-parse --show-toplevel)"
SHA="$(git -C "$ROOT" rev-parse --verify "$SHA^{commit}")"
PKG="onespace-ios-source-${VERSION}-b${BUILD}"
WORK="$(mktemp -d)"; trap 'rm -rf "$WORK"' EXIT
mkdir -p "$OUT"; OUT="$(cd "$OUT" && pwd)"
[ ! -e "$OUT/$PKG.zip" ] || { echo "$OUT/$PKG.zip already exists: use a new build number or remove it"; exit 1; }

ALLOW=(lib assets ios pubspec.yaml pubspec.lock analysis_options.yaml .metadata tools/ios/configure_env.py tools/ios/verify_bundle.py)
mkdir -p "$WORK/$PKG"
git -C "$ROOT" archive --format=tar "$SHA" -- "${ALLOW[@]}" | tar -x -C "$WORK/$PKG"
P="$WORK/$PKG"
# Local-only files that must never travel, even if someone commits one by mistake; unit-test target sources are not needed.
rm -rf "$P/ios/Flutter/Local.xcconfig" "$P/ios/Runner/GoogleService-Info.plist" "$P/ios/Flutter/ephemeral" "$P/ios/Pods"
grep -q 'PRODUCT_BUNDLE_IDENTIFIER = "$(ONESPACE_IOS_BUNDLE_ID)";' "$P/ios/Runner.xcodeproj/project.pbxproj" \
  || { echo "commit $SHA: Xcode bundle ID is not environment-aware"; exit 1; }
grep -q "'production': *(\"$BUNDLE_ID\"\|\"production\": (\"$BUNDLE_ID\"" "$P/tools/ios/configure_env.py" \
  || { echo "commit $SHA: configure_env.py does not map production to $BUNDLE_ID"; exit 1; }

# --- Pre-wire the iOS project for Production (same result as ios-testflight.yml, but automatic signing with his team) ---------
python3 "$P/tools/ios/configure_env.py" production
cat > "$P/ios/Runner/Runner.entitlements" <<'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>aps-environment</key>
	<string>production</string>
	<key>com.apple.developer.associated-domains</key>
	<array><string>applinks:onespace.live</string></array>
	<key>com.apple.security.application-groups</key>
	<array><string>$(ONESPACE_SHARE_GROUP)</string></array>
</dict>
</plist>
EOF
python3 - "$P/ios/Runner/Info.plist" <<'EOF'
import plistlib, sys
p = sys.argv[1]
d = plistlib.load(open(p, 'rb'))
modes = d.get('UIBackgroundModes', [])
if 'remote-notification' not in modes:
    d['UIBackgroundModes'] = modes + ['remote-notification']
plistlib.dump(d, open(p, 'wb'))
EOF
TEAM_ID="$TEAM_ID" ruby -e '
  require "xcodeproj"
  p = Xcodeproj::Project.open(ARGV[0])
  %w[Runner OneSpaceShare].each do |name|
    t = p.targets.find { |x| x.name == name } or abort("target #{name} missing")
    t.build_configurations.each do |c|
      c.build_settings["DEVELOPMENT_TEAM"] = ENV["TEAM_ID"]
      c.build_settings["CODE_SIGN_STYLE"] = "Automatic"
      c.build_settings.delete("PROVISIONING_PROFILE_SPECIFIER")
    end
  end
  p.save' "$P/ios/Runner.xcodeproj"
grep -q "DEVELOPMENT_TEAM = $TEAM_ID;" "$P/ios/Runner.xcodeproj/project.pbxproj" || { echo "Team ID not written"; exit 1; }
! grep -q "PROVISIONING_PROFILE_SPECIFIER" "$P/ios/Runner.xcodeproj/project.pbxproj" || { echo "manual profile still set"; exit 1; }

python3 - "$P/ExportOptions.plist" "$TEAM_ID" <<'EOF'
import plistlib, sys
plistlib.dump({'method': 'app-store-connect', 'destination': 'export', 'teamID': sys.argv[2], 'signingStyle': 'automatic',
               'uploadSymbols': True, 'stripSwiftSymbols': True, 'manageAppVersionAndBuildNumber': False},
              open(sys.argv[1], 'wb'))
EOF

# --- One-command build on the provider's Mac ----------------------------------------------------------------------------------
cat > "$P/build-ios.sh" <<'EOF'
#!/usr/bin/env bash
# Builds, signs (your Apple Distribution certificate, Team __TEAM_ID__) and checks OneSpace.ipa. Run from this folder: ./build-ios.sh
set -euo pipefail
cd "$(dirname "$0")"
BUNDLE_ID="__BUNDLE_ID__"; TEAM_ID="__TEAM_ID__"; VERSION="__VERSION__"; BUILD="__BUILD__"; GROUP="__SHARE_GROUP__"
die() { echo "STOP: $*"; exit 1; }
PB() { /usr/libexec/PlistBuddy -c "Print :$1" "$2" 2>/dev/null || true; }

# 1. Tools
command -v flutter >/dev/null || die "Flutter is not installed (need __FLUTTER_VERSION__: https://docs.flutter.dev/install/archive)"
command -v pod >/dev/null || die "CocoaPods is not installed (brew install cocoapods)"
XC="$(xcodebuild -version | head -1 | awk '{print $2}')"; [ "${XC%%.*}" -ge 26 ] || die "Xcode $XC is too old: Xcode 26 or newer is required"
FV="$(flutter --version | head -1)"
case "$FV" in *" __FLUTTER_VERSION__ "*) ;; *) echo "WARNING: $FV — OneSpace builds with Flutter __FLUTTER_VERSION__ (that version is safest)";; esac

# 2. Firebase file (push notifications), Production only
if [ -f GoogleService-Info.plist ]; then cp GoogleService-Info.plist ios/Runner/GoogleService-Info.plist; fi
[ -f ios/Runner/GoogleService-Info.plist ] || die "GoogleService-Info.plist missing: put the file the OneSpace owner gave you next to build-ios.sh"
[ "$(PB BUNDLE_ID ios/Runner/GoogleService-Info.plist)" = "$BUNDLE_ID" ] || die "GoogleService-Info.plist is for '$(PB BUNDLE_ID ios/Runner/GoogleService-Info.plist)', expected $BUNDLE_ID: ask the OneSpace owner for the Production file"
[[ "$(PB GOOGLE_APP_ID ios/Runner/GoogleService-Info.plist)" =~ ^1:[0-9]+:ios:[0-9a-f]+$ ]] || die "GoogleService-Info.plist has no iOS GOOGLE_APP_ID"

# 3. Production identity (bundle ID, sign-in callback, app name, App Group), then build + sign with automatic signing.
#    Xcode must be signed in to your Apple account (Xcode → Settings → Accounts).
python3 tools/ios/configure_env.py production
flutter clean >/dev/null
flutter pub get --enforce-lockfile
flutter build ipa --release --build-name="$VERSION" --build-number="$BUILD" \
  --dart-define=ONESPACE_ENV=production --dart-define=ONESPACE_VERSION="$VERSION" \
  --export-options-plist=ExportOptions.plist

# 4. Check what was built
IPA="$(ls build/ios/ipa/*.ipa | head -1)"; [ -f "$IPA" ] || die "no .ipa produced"
python3 tools/ios/verify_bundle.py --ipa "$IPA" --environment production --require-firebase
CHK="$(mktemp -d)"; unzip -q "$IPA" -d "$CHK"; APP="$(ls -d "$CHK"/Payload/*.app)"
EXT="$APP/PlugIns/OneSpaceShare.appex"; [ -d "$EXT" ] || die "Share Extension missing from the app"
GOT_V="$(PB CFBundleShortVersionString "$APP/Info.plist")+$(PB CFBundleVersion "$APP/Info.plist")"
ENTF="$(mktemp)"; codesign -d --entitlements :- "$APP" > "$ENTF" 2>/dev/null
XENTF="$(mktemp)"; codesign -d --entitlements :- "$EXT" > "$XENTF" 2>/dev/null
APS="$(PB aps-environment "$ENTF")"
DOMAINS="$(PB com.apple.developer.associated-domains "$ENTF")"
GROUPS_APP="$(PB com.apple.security.application-groups "$ENTF")"
GROUPS_EXT="$(PB com.apple.security.application-groups "$XENTF")"
EXT_ID="$(PB CFBundleIdentifier "$EXT/Info.plist")"
TEAM="$(codesign -dv "$APP" 2>&1 | sed -n 's/^TeamIdentifier=//p')"
AUTH="$(codesign -dvv "$APP" 2>&1 | sed -n 's/^Authority=//p' | head -1)"
echo "bundle=$BUNDLE_ID version=$GOT_V team=$TEAM signed_by=$AUTH aps-environment=$APS extension=$EXT_ID"
[ "$GOT_V" = "$VERSION+$BUILD" ] || die "version is $GOT_V, expected $VERSION+$BUILD"
[ "$TEAM" = "$TEAM_ID" ] || die "signed by team $TEAM, expected $TEAM_ID"
case "$AUTH" in "Apple Distribution"*|"iPhone Distribution"*) ;; *) die "not signed for the App Store ($AUTH)";; esac
[ "$APS" = production ] || die "push entitlement missing: tick Push Notifications on the App ID $BUNDLE_ID"
case "$DOMAINS" in *applinks:onespace.live*) ;; *) die "Associated Domains missing: tick it on the App ID $BUNDLE_ID";; esac
case "$GROUPS_APP" in *"$GROUP"*) ;; *) die "App Group $GROUP missing on the App ID $BUNDLE_ID";; esac
[ "$EXT_ID" = "$BUNDLE_ID.ShareExtension" ] || die "Share Extension ID is $EXT_ID"
case "$GROUPS_EXT" in *"$GROUP"*) ;; *) die "App Group $GROUP missing on the App ID $BUNDLE_ID.ShareExtension";; esac
rm -rf "$CHK" "$ENTF" "$XENTF"
mkdir -p signed; cp "$IPA" signed/OneSpace.ipa
shasum -a 256 signed/OneSpace.ipa
echo "OK: signed/OneSpace.ipa — send the OneSpace owner its SHA-256, then upload with Transporter (PROVIDER_GUIDE.md step 6)."
EOF
sed -i.bak -e "s|__TEAM_ID__|$TEAM_ID|g" -e "s|__BUNDLE_ID__|$BUNDLE_ID|g" -e "s|__VERSION__|$VERSION|g" -e "s|__BUILD__|$BUILD|g" \
  -e "s|__SHARE_GROUP__|$SHARE_GROUP|g" -e "s|__FLUTTER_VERSION__|$FLUTTER_VERSION|g" "$P/build-ios.sh" && rm -f "$P/build-ios.sh.bak"
! grep -q "__[A-Z_]*__" "$P/build-ios.sh" || { echo "unfilled placeholder in build-ios.sh"; exit 1; }
bash -n "$P/build-ios.sh"
chmod +x "$P/build-ios.sh"

cat > "$P/BUILD.md" <<EOF
# OneSpace iPhone app — build package ${VERSION} (build ${BUILD})

Production source snapshot of commit \`${SHA}\`: bundle ID \`${BUNDLE_ID}\` (Share Extension \`${BUNDLE_ID}.ShareExtension\`),
Team \`${TEAM_ID}\`, Production backend. **Do not change the code, name, version or build number.** Report any problem to the OneSpace
owner; OneSpace fixes it at the source and sends a new package. Keep this package confidential, use it only to publish OneSpace,
and delete it when the OneSpace owner asks.

The Firebase file \`GoogleService-Info.plist\` is **not** in this package: the OneSpace owner gives it to you separately.

## Build (one command, after PROVIDER_GUIDE.md steps 1–4)
\`\`\`bash
unzip ${PKG}.zip && cd ${PKG}
cp ~/Downloads/GoogleService-Info.plist .
./build-ios.sh
\`\`\`
It checks your tools and the Firebase file, builds the Production app, signs the app and its Share Extension with your team
(automatic signing), and checks the result: version ${VERSION} (${BUILD}), your Team ID, Apple Distribution signature, Push,
Associated Domains and the App Group on both. It writes \`signed/OneSpace.ipa\`.

**If automatic signing fails** (manual way, same result): copy GoogleService-Info.plist into \`ios/Runner/\`, run
\`python3 tools/ios/configure_env.py production\`, \`flutter pub get\`, then
\`flutter build ios --release --config-only --build-name=${VERSION} --build-number=${BUILD} --dart-define=ONESPACE_ENV=production --dart-define=ONESPACE_VERSION=${VERSION}\`,
open \`ios/Runner.xcworkspace\`, choose Team ${TEAM_ID} on **Runner** and **OneSpaceShare** (Signing & Capabilities), then
**Product → Archive → Distribute App → App Store Connect**.
EOF

cat > "$P/PROVIDER_GUIDE.md" <<EOF
# OneSpace iPhone app: guide for the publishing provider

Thank you for publishing OneSpace from your Apple account. This is the same process as Hatly, with two differences: OneSpace has a
**Share Extension** (a second App ID) and uses an **App Group** and **Associated Domains**. About one hour the first time.

## What you receive

| File | What it is |
|---|---|
| \`${PKG}.zip\` | The OneSpace app, ready to build on your Mac. Your Team ID is already set inside it. |
| \`GoogleService-Info.plist\` | OneSpace's Firebase file (notifications). Sent separately by the OneSpace owner. |
| A checksum code | Sent separately, so you can check that the zip arrived complete. |

## Ground rules

- **Do not change** the app, its name, version or build number. If something must change, tell the OneSpace owner, who sends a
  new package.
- **Keep the package private.** Use it only to publish OneSpace, and delete it when the owner asks.
- **No TestFlight testers.** Submit for review and release **only when the OneSpace owner says so.**

## The app

| Item | Value |
|---|---|
| App Store name | OneSpace (or as the owner tells you) |
| Name on the phone | OneSpace |
| Bundle ID (app) | \`${BUNDLE_ID}\` |
| Bundle ID (Share Extension) | \`${BUNDLE_ID}.ShareExtension\` |
| App Group | \`${SHARE_GROUP}\` |
| Version and build | ${VERSION} (${BUILD}) — also in \`MANIFEST.json\` |
| Capabilities, app | **Push Notifications**, **Associated Domains**, **App Groups** |
| Capabilities, Share Extension | **App Groups** |
| Encryption | Standard HTTPS only (already declared in the app) |
| Minimum iOS | 15.0 |
| Sign in with Apple | Not used (email and password only) |

## Step 1. What you need on your Mac (once)

1. **Xcode 26 or newer**, signed in to your Apple account (Xcode → Settings → Accounts), with your **Apple Distribution** certificate.
2. **Flutter ${FLUTTER_VERSION}**: https://docs.flutter.dev/install/archive
3. **CocoaPods**: \`brew install cocoapods\`
4. **Transporter** (free, Mac App Store), to upload the app.

## Step 2. Set up the identifiers in your Apple account (once)

On **developer.apple.com → Certificates, Identifiers & Profiles → Identifiers**:

1. **+ → App Groups**: description \`OneSpace\`, identifier \`${SHARE_GROUP}\`.
2. **+ → App IDs → App**: description \`OneSpace\`, Bundle ID **Explicit** \`${BUNDLE_ID}\`. Tick **Push Notifications**,
   **Associated Domains** and **App Groups**; Save; then open it again, App Groups → **Configure** → choose \`${SHARE_GROUP}\`.
3. **+ → App IDs → App**: description \`OneSpace Share\`, Bundle ID **Explicit** \`${BUNDLE_ID}.ShareExtension\`. Tick
   **App Groups**; Save; then **Configure** → choose \`${SHARE_GROUP}\`.

If Apple says a Bundle ID is not available, **stop and tell the OneSpace owner** (do not pick another one yourself).

## Step 3. Notification key for OneSpace (once, together with the OneSpace owner)

Partners get reminders and updates by notification, so OneSpace needs one notification key from your account. It covers only push
notifications, and you can revoke it at any time without affecting your other clients. If you already made one for Hatly, make a
**separate** key for OneSpace.

1. **Keys → +**. Name it \`OneSpace APNs\`, tick **Apple Push Notifications service (APNs)**.
2. Download the \`.p8\` file (Apple allows this only once). Note the **Key ID** and your **Team ID**.
3. Give the \`.p8\`, the Key ID and the Team ID **to the OneSpace owner only, in person or on a shared screen**. Never by chat or
   email. The owner uploads them to OneSpace's Firebase. You never need access to Firebase.
4. Delete your copy of the \`.p8\` once the owner confirms the upload.

## Step 4. App Store Connect record (once)

1. **Apps → + → New App**: platform iOS, name as agreed with the owner, primary language **English** (or as agreed), bundle ID
   \`${BUNDLE_ID}\`, SKU \`onespace-ios\`.
2. **Users and Access**: invite the OneSpace owner with the **App Manager** role, for this app only. The owner fills in the
   description, screenshots, privacy answers and the review notes with a demo account.

## Step 5. Build the app (each new version)

\`\`\`bash
shasum -a 256 ${PKG}.zip       # must match the code the OneSpace owner sent you
unzip ${PKG}.zip
cd ${PKG}
cp ../GoogleService-Info.plist .        # the Firebase file from the OneSpace owner
./build-ios.sh
\`\`\`

It should end with \`OK: signed/OneSpace.ipa\` and a long code just above it. **Send that code to the OneSpace owner before you
upload.** If it stops, it prints \`STOP:\` and the reason (table below). If the reason is not there, send the full message to the owner.

## Step 6. Upload

Open **Transporter**, sign in, drag in \`signed/OneSpace.ipa\`, **Verify**, then **Deliver**. After 5–30 minutes the build appears in
App Store Connect under the app's **Distribution** tab.

## Step 7. Submit for review (only when the owner says so)

1. On the version page, choose the uploaded build.
2. Check that the owner has completed the description, screenshots, privacy answers, age rating and review notes (demo account).
3. **Version Release**: **Manually release this version**. Then **Add for Review → Submit**.

## Step 8. Public release (only when the owner says so)

When the app shows **Pending Developer Release**, press **Release This Version** after the owner confirms.

## If something goes wrong

| Message | What to do |
|---|---|
| \`STOP: Flutter is not installed\` / \`CocoaPods ...\` / \`Xcode ... is too old\` | Install or update the tool (step 1), run \`./build-ios.sh\` again. |
| \`STOP: GoogleService-Info.plist missing\` or \`is for ..., expected ${BUNDLE_ID}\` | Ask the owner for the **Production** Firebase file for \`${BUNDLE_ID}\`. |
| \`No profiles for '${BUNDLE_ID}' (or '.ShareExtension') were found\` | Step 2 is not complete, or Xcode is not signed in to your account. |
| \`STOP: push entitlement missing\` / \`Associated Domains missing\` / \`App Group ... missing\` | Tick the capability on that App ID (step 2), run \`./build-ios.sh\` again. |
| \`STOP: not signed for the App Store\` | Your Mac needs an **Apple Distribution** certificate (not Development). |
| \`CFBundleVersion already used\` (on upload) | Do not change it: ask the owner for a new package with a new build number. |
| Apple email "Missing Push Notification Entitlement" | Push Notifications is not ticked on the App ID. Tick it and build again. |

## Moving the app to OneSpace's own Apple account (later)

When the owner asks: **App Store Connect → App → App Information → Transfer App** (account holder). Both accounts must have accepted
the latest agreements, the app must have one approved version and no build in review. Revoke the OneSpace APNs key (step 3) after.
EOF

# --- Scan: nothing secret or out of scope may leave -------------------------------------------------------------------------
fail=0; say() { echo "SCAN FAIL: $*"; fail=1; }
while IFS= read -r -d '' f; do say "forbidden file: ${f#$P/}"; done < <(find "$P" -type f \( \
  -name '*.p8' -o -name '*.p12' -o -name '*.pfx' -o -name '*.pem' -o -name '*.key' -o -name '*.jks' -o -name '*.keystore' \
  -o -name '*.mobileprovision' -o -name 'id_rsa*' -o -name 'id_ed25519*' -o -name '.env' -o -name '.env.*' -o -name '*.env' \
  -o -name '*.sql' -o -name '*.dump' -o -name '*.sqlite' -o -name '*.db' -o -name 'service-account*.json' \
  -o -name 'google-services.json' -o -name 'GoogleService-Info.plist' -o -name 'key.properties' -o -name 'Local.xcconfig' \
  -o -name '*.tfstate' -o -name '.npmrc' -o -name 'wrangler.toml' -o -name 'wrangler.jsonc' \) -print0)
while IFS= read -r -d '' d; do say "forbidden folder: ${d#$P/}"; done < <(find "$P" -type d \( -name .git -o -name node_modules \
  -o -name supabase -o -name android -o -name website -o -name .github -o -name docs -o -name release -o -name Pods \) -print0)
for pat in 'BEGIN ([A-Z]+ )?PRIVATE KEY' '"private_key"[[:space:]]*:' 'AKIA[0-9A-Z]{16}' 'gh[pousr]_[A-Za-z0-9]{36}' \
  'github_pat_[A-Za-z0-9_]{20,}' 'sk_live_[A-Za-z0-9]{10,}' 'sb_secret_[A-Za-z0-9_-]{10,}' 'service_role' \
  'xox[abpr]-[A-Za-z0-9-]{10,}' 'postgres(ql)?://[^[:space:]"]+:[^[:space:]"@]+@' \
  'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9\.[A-Za-z0-9_-]*cm9sZSI6InNlcnZpY2Vfcm9sZ'; do
  while IFS= read -r f; do say "secret-like content /$pat/ in ${f#$P/}"; done < <(grep -rlaE "$pat" "$P" 2>/dev/null || true)
done
grep -rqa "ugwrpeduzyzrujkizqfo" "$P/ios" && say "QA project referenced in the iOS project"
[ "$fail" = 0 ] || { echo "Package scan FAILED"; exit 1; }
echo "Package scan passed: $(find "$P" -type f | wc -l | tr -d ' ') files, no forbidden files or secret-like content."

NOW="$(date -u +%Y-%m-%dT%H:%M:%SZ)"
python3 - "$P/MANIFEST.json" <<EOF
import json, sys
json.dump({"application": "OneSpace iPhone app — provider source package (Plan B)", "environment": "production",
  "bundle_id": "$BUNDLE_ID", "share_extension_bundle_id": "$BUNDLE_ID.ShareExtension", "app_group": "$SHARE_GROUP",
  "associated_domains": ["applinks:onespace.live"], "team_id": "$TEAM_ID", "version": "$VERSION", "build": "$BUILD",
  "git_commit": "$SHA", "generated_utc": "$NOW", "flutter": "$FLUTTER_VERSION", "minimum_xcode": "26", "minimum_ios": "15.0",
  "contents_allowlist": "$(IFS=,; echo "${ALLOW[*]}")",
  "firebase_plist": "not included: the OneSpace owner gives it separately (Production Firebase, bundle $BUNDLE_ID)",
  "required_capabilities": {"app": ["Push Notifications", "Associated Domains", "App Groups"], "share_extension": ["App Groups"]},
  "required_entitlements": {"aps-environment": "production"}}, open(sys.argv[1], "w"), indent=2, ensure_ascii=False)
EOF
(cd "$WORK" && zip -qry "$OUT/$PKG.zip" "$PKG")
(cd "$OUT" && sha256sum "$PKG.zip" | tee "$PKG.zip.sha256")
echo "Provider package: $OUT/$PKG.zip ($(find "$P" -type f | wc -l | tr -d ' ') files)"
