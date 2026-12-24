import base64
import plistlib
import unittest

from install_firebase_plist import read_plist


def plist(bundle="com.onespace.onespace", app_id="1:1:ios:abc"):
    return plistlib.dumps({"BUNDLE_ID": bundle, "GOOGLE_APP_ID": app_id})


class FirebaseSecretTests(unittest.TestCase):
    def test_accepts_raw_and_base64(self):
        raw = plist()
        encoded = base64.encodebytes(raw).decode()
        for value in (raw.decode(), "\ufeff\n" + raw.decode(), encoded):
            data = read_plist(value, "production")
            self.assertEqual(plistlib.loads(data)["BUNDLE_ID"], "com.onespace.onespace")

    def test_refuses_wrong_app_without_showing_the_value(self):
        for value in (plist("dev.onespace.onespace").decode(),
                      plist("com.onespace.onespace.qa").decode(),
                      plist(app_id="").decode(), "private-value!", "<plist>private-value"):
            with self.assertRaises(SystemExit) as caught:
                read_plist(value, "production")
            self.assertNotIn("private-value", str(caught.exception))


if __name__ == "__main__":
    unittest.main()
