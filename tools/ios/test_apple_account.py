import subprocess
import unittest

from apple_account import APP, NEEDED, identifier_problems, raw_signature, token


class AppleAccountTests(unittest.TestCase):
    def test_signature_is_64_bytes_even_with_short_or_padded_numbers(self):
        der = bytes([0x30, 9, 2, 1, 5, 2, 4, 0, 0x80, 1, 2])
        self.assertEqual(raw_signature(der), (5).to_bytes(32, "big") + (0x800102).to_bytes(32, "big"))

    def test_token_from_a_real_key_and_refusal_of_a_broken_one(self):
        key = subprocess.run(["openssl", "genpkey", "-algorithm", "EC", "-pkeyopt",
                              "ec_paramgen_curve:P-256"], check=True, capture_output=True).stdout
        parts = token(key, "KEY", "ISSUER").split(".")
        self.assertEqual((len(parts), len(parts[2])), (3, 86))
        with self.assertRaises(SystemExit):
            token(b"-----BEGIN PRIVATE KEY-----\nQUJD\n-----END PRIVATE KEY-----\n", "KEY", "ISSUER")

    def test_missing_identifiers_and_rights_are_named(self):
        self.assertEqual(identifier_problems(NEEDED), [])
        self.assertEqual(len(identifier_problems({})), 2)
        self.assertIn("APP_GROUPS", identifier_problems({**NEEDED, APP + ".ShareExtension": set()})[0])


if __name__ == "__main__":
    unittest.main()
