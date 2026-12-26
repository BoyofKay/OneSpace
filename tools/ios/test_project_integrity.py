"""Repository-only iOS checks; no Apple account or macOS runner required."""
from pathlib import Path
import plistlib
import subprocess
import sys
import tempfile
import unittest
import zipfile

ROOT = Path(__file__).resolve().parents[2]
RUNNER = ROOT / "ios/Runner"
EXTENSION = ROOT / "ios/ShareExtension"


class IOSProjectTests(unittest.TestCase):
    def test_provider_package_keeps_marketing_version_separate_from_build(self):
        # Stop at the existing-file guard before packaging, signing or invoking Xcode.
        with tempfile.TemporaryDirectory() as folder:
            command = ["bash", str(ROOT / "tools/ios/provider_source_package.sh"),
                       "HEAD", folder, "A123456789", "18"]
            for args, version in (([], "1.0.0"), (["1.2.3"], "1.2.3")):
                name = f"onespace-ios-source-{version}-b18.zip"
                (Path(folder) / name).touch()
                run = subprocess.run(command + args, cwd=ROOT, capture_output=True, text=True)
                self.assertNotEqual(run.returncode, 0)
                self.assertIn(name + " already exists", run.stdout)
            for invalid in ("", "dev", "1.0.1-qa", "1.0.1+18"):
                run = subprocess.run(command + [invalid], cwd=ROOT, capture_output=True, text=True)
                self.assertNotEqual(run.returncode, 0)
                self.assertIn("marketing version", run.stdout)

    def test_apple_app_group_entitlements_match(self):
        def plist(path):
            with path.open("rb") as stream:
                return plistlib.load(stream)
        main = plist(RUNNER / "Info.plist")
        extension = plist(EXTENSION / "Info.plist")
        main_entitlements = plist(RUNNER / "Runner.entitlements")
        share_entitlements = plist(EXTENSION / "ShareExtension.entitlements")
        group = "$(ONESPACE_SHARE_GROUP)"
        self.assertEqual(main["OneSpaceShareGroup"], group)
        self.assertEqual(extension["OneSpaceShareGroup"], group)
        for ent in (main_entitlements, share_entitlements):
            self.assertEqual(ent["com.apple.security.application-groups"], [group])
        self.assertEqual(extension["NSExtension"]["NSExtensionPointIdentifier"],
                         "com.apple.share-services")

    def test_live_upload_needs_main_and_the_owners_approval(self):
        # Owner, 24 Dec 2026 (D228): no iPhone QA app and no TestFlight testing.
        workflow = (ROOT / ".github/workflows/ios-testflight.yml").read_text()
        for required in (
            '"$GITHUB_REF" != refs/heads/main', "APPROVE APP STORE UPLOAD",
            "needs: [release-gate, apple-account]", "needs: [release-gate, ios-archive]",
            "ios-release-attestation.json",
        ):
            self.assertIn(required, workflow)
        for trigger in ("push:", "pull_request:", "schedule:"):
            self.assertNotIn(trigger, workflow)

    def test_apple_key_is_only_used_by_the_signing_job(self):
        workflow = (ROOT / ".github/workflows/ios-testflight.yml").read_text()
        archive_job, signing_job = workflow.split("\n  ios-archive:\n")[1].split("\n  ios-signed:\n")
        self.assertNotIn("secrets.A", archive_job)
        account_job = workflow.split("\n  apple-account:\n")[1].split("\n  ios-archive:\n")[0]
        self.assertEqual(account_job.count("uses:"), 1)
        self.assertIn("secrets.ASC_KEY_P8 }}", signing_job)
        actions = [line.split("uses:")[1].strip() for line in signing_job.splitlines() if "uses:" in line]
        self.assertTrue(actions)
        self.assertEqual([a for a in actions if not a.startswith("actions/")], [])
        self.assertNotIn("flutter", signing_job.lower())

    def test_invitation_universal_links_entitlement(self):
        with (RUNNER / "Runner.entitlements").open("rb") as stream:
            ent = plistlib.load(stream)
        # onespace.live/app-invite/ (Production) and /qa-invite/ (QA) open the
        # installed app once the website publishes apple-app-site-association.
        self.assertEqual(ent["com.apple.developer.associated-domains"],
                         ["applinks:onespace.live"])

    def test_xcode_share_target_and_flutter_receiver_connected(self):
        project = (ROOT / "ios/Runner.xcodeproj/project.pbxproj").read_text()
        self.assertIn("OneSpaceShare.appex in Embed App Extensions", project)
        self.assertEqual(project.count('ASSETCATALOG_COMPILER_APPICON_NAME = "$(ONESPACE_APP_ICON)";'), 3)
        self.assertIn('"com.apple.product-type.app-extension"', project)
        self.assertIn("OneSpaceShareInbox.swift in Sources", project)
        self.assertIn('PRODUCT_BUNDLE_IDENTIFIER = "$(ONESPACE_IOS_BUNDLE_ID).ShareExtension";', project)
        self.assertEqual(project.count(
            'PROVISIONING_PROFILE_SPECIFIER = "$(ONESPACE_SHARE_EXTENSION_PROFILE)";'), 3)
        self.assertIn("OneSpaceShareInbox.takeNext()",
                      (RUNNER / "AppDelegate.swift").read_text())
        self.assertIn("AppLifecycleState.resumed",
                      (ROOT / "lib/main.dart").read_text())

    def test_both_environments_get_distinct_app_group(self):
        path = ROOT / "ios/Flutter/BuildEnvironment.xcconfig"
        project = ROOT / "ios/Runner.xcodeproj/project.pbxproj"
        original, original_project = path.read_bytes(), project.read_bytes()
        try:
            for env, bundle, group in (
                ("qa", "com.onespace.onespace.qa", "group.com.onespace.onespace.qa"),
                ("production", "com.onespace.onespace", "group.com.onespace.onespace.shared"),
            ):
                subprocess.run([sys.executable,
                                str(ROOT / "tools/ios/configure_env.py"), env],
                               capture_output=True, text=True, check=True)
                config = path.read_text()
                self.assertIn("ONESPACE_IOS_BUNDLE_ID = " + bundle, config)
                self.assertIn("ONESPACE_SHARE_GROUP = " + group, config)
                suffix = ".ShareExtension" if env == "qa" else ".Share"
                self.assertEqual(project.read_text().count(
                    f'PRODUCT_BUNDLE_IDENTIFIER = "$(ONESPACE_IOS_BUNDLE_ID){suffix}";'), 3)
                icon = "AppIconQA" if env == "qa" else "AppIcon"
                self.assertIn("ONESPACE_APP_ICON = " + icon, config.splitlines())
                self.assertTrue((RUNNER / "Assets.xcassets" / (icon + ".appiconset") / "Contents.json").exists())
        finally:
            path.write_bytes(original)
            project.write_bytes(original_project)

    def test_ipa_must_contain_matching_share_extension(self):
        info = {"CFBundleIdentifier": "com.onespace.onespace",
                "OneSpaceEnvironment": "production",
                "CFBundleDisplayName": "OneSpace",
                "OneSpaceShareGroup": "group.com.onespace.onespace.shared",
                "CFBundleURLTypes": [{"CFBundleURLSchemes": ["onespace"]}]}
        firebase = {"BUNDLE_ID": "com.onespace.onespace"}
        ext = {"CFBundleIdentifier": "com.onespace.onespace.Share",
               "OneSpaceShareGroup": "group.com.onespace.onespace.qa"}
        with tempfile.TemporaryDirectory() as temp:
            ipa = Path(temp) / "fixture.ipa"
            def write_ipa():
                with zipfile.ZipFile(ipa, "w") as z:
                    z.writestr("Payload/Runner.app/Info.plist", plistlib.dumps(info))
                    z.writestr("Payload/Runner.app/GoogleService-Info.plist",
                               plistlib.dumps(firebase))
                    z.writestr("Payload/Runner.app/PlugIns/OneSpaceShare.appex/Info.plist",
                               plistlib.dumps(ext))
            cmd = [sys.executable, str(ROOT / "tools/ios/verify_bundle.py"),
                   "--ipa", str(ipa), "--environment", "production",
                   "--require-firebase"]
            write_ipa()
            rejected = subprocess.run(cmd, capture_output=True, text=True)
            self.assertNotEqual(rejected.returncode, 0)
            self.assertIn("wrong App Group", rejected.stderr + rejected.stdout)
            ext["OneSpaceShareGroup"] = "group.com.onespace.onespace.shared"
            write_ipa()
            accepted = subprocess.run(cmd, capture_output=True, text=True)
            self.assertEqual(accepted.returncode, 0,
                             accepted.stderr + accepted.stdout)


if __name__ == "__main__":
    unittest.main()
