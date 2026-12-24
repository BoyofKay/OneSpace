import base64
import contextlib
import io
from pathlib import Path
import unittest

from signing import APP_GROUPS, DOMAINS, private_key, resolved_entitlements, signature_problems

ROOT = Path(__file__).resolve().parents[2]
TEAM = "A123456789"
PEM = "-----BEGIN PRIVATE KEY-----\nQUJD\nREVG\n-----END PRIVATE KEY-----"


def signed(bundle, group, **rights):
    return {"info": {"CFBundleIdentifier": bundle, "CFBundleShortVersionString": "1.2.0",
                     "CFBundleVersion": "101"},
            "entitlements": {"application-identifier": f"{TEAM}.{bundle}", APP_GROUPS: [group], **rights},
            "team": TEAM, "authority": "Apple Distribution: Example (A123456789)"}


class SigningTests(unittest.TestCase):
    def setUp(self):
        group = "group.com.onespace.onespace"
        self.app = signed("com.onespace.onespace", group, **{
            "aps-environment": "production", DOMAINS: ["applinks:onespace.live"]})
        self.extension = signed("com.onespace.onespace.ShareExtension", group)

    def problems(self):
        return signature_problems(self.app, self.extension, "production", TEAM, "1.2.0", "101")

    def test_entitlements_match_the_environment(self):
        for environment, group in (("qa", "group.com.onespace.onespace.qa"),
                                   ("production", "group.com.onespace.onespace")):
            main = resolved_entitlements(ROOT / "ios/Runner/Runner.entitlements", environment)
            share = resolved_entitlements(ROOT / "ios/ShareExtension/ShareExtension.entitlements", environment)
            self.assertEqual(main, {APP_GROUPS: [group], DOMAINS: ["applinks:onespace.live"],
                                    "aps-environment": "production"})
            self.assertEqual(share, {APP_GROUPS: [group]})

    def test_key_is_accepted_as_text_or_base64_and_never_shown(self):
        want = (PEM + "\n").encode()
        for value in (PEM, "\ufeff" + PEM.replace("\n", "\r\n") + "\r\n",
                      base64.encodebytes(PEM.encode()).decode()):
            self.assertEqual(private_key(value), want)
        for value in ("", "QUJD", "secret!", PEM[:40], PEM.replace("PRIVATE", "PUBLIC")):
            with self.assertRaises(SystemExit) as caught, contextlib.redirect_stderr(io.StringIO()):
                private_key(value)
            self.assertNotIn("QUJD", str(caught.exception))

    def test_correctly_signed_app_passes(self):
        self.assertEqual(self.problems(), [])

    def test_lost_rights_and_wrong_team_are_refused(self):
        for right in ("aps-environment", DOMAINS, APP_GROUPS):
            value = self.app["entitlements"].pop(right)
            self.assertEqual(len(self.problems()), 1, right)
            self.app["entitlements"][right] = value
        self.extension["team"] = "B123456789"
        self.extension["authority"] = "Apple Development: Example"
        self.assertEqual(len(self.problems()), 2)


if __name__ == "__main__":
    unittest.main()
