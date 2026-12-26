import json
import unittest
from unittest import mock

import submit_version
from submit_version import PAGE, errors_of, fill, submit


class Fake:
    """Apple with one live version, its reviewer details and one processed build."""

    def __init__(self, state="VALID", items=()):
        self.state, self.items, self.sent = state, list(items), []

    def get(self, path, **query):
        if path.endswith("/appStoreVersions"):
            return [{"id": "old", "attributes": {"versionString": "1.1.0", "appStoreState": "READY_FOR_SALE"}}]
        if path == "builds":
            return [{"id": "b", "attributes": {"version": "118", "processingState": self.state}}]
        if path.endswith("Localizations"):
            return [{"id": "t", "attributes": {"locale": "en-US", "description": "d", "keywords": "k", "supportUrl": "u"}}]
        if path.endswith("appScreenshotSets"):
            return [{}]
        if path == "appStoreVersions/old/appStoreReviewDetail":
            return {"id": "r", "attributes": dict.fromkeys(submit_version.REVIEW_FIELDS, "x")}
        if path.endswith("/items"):
            return [{"relationships": {"appStoreVersion": {"data": {"id": key}}}} for key in self.items]
        return [{"id": "s"}] if path == "reviewSubmissions" and self.items else None

    def send(self, method, kind, attributes=None, relations=None, item=""):
        self.sent.append((method, kind, attributes))
        return {"id": "new", "attributes": {"state": "WAITING_FOR_REVIEW"}}


@mock.patch("builtins.print")
class SubmitVersionTests(unittest.TestCase):
    page = json.loads(PAGE.read_text())

    def test_filling_the_page_never_submits(self, _):
        apple = Fake()
        self.assertEqual(fill(apple, "app", self.page), "new")
        self.assertNotIn("reviewSubmissions", [kind for _, kind, _ in apple.sent])

    def test_an_unprocessed_build_stops_before_any_change(self, _):
        apple = Fake(state="PROCESSING")
        with self.assertRaises(SystemExit):
            fill(apple, "app", self.page)
        self.assertEqual(apple.sent, [])

    def test_submit_sends_only_this_version(self, _):
        apple = Fake()
        submit(apple, "app", "new")
        self.assertEqual(apple.sent[-1], ("PATCH", "reviewSubmissions", {"submitted": True}))
        other = Fake(items=["something else"])
        with self.assertRaises(SystemExit):
            submit(other, "app", "new")
        self.assertEqual(other.sent, [])

    def test_apple_errors_hide_contact_details(self, _):
        lines = errors_of({"errors": [{"code": "X", "detail": "bad +20 100 000 0000 for a@b.com"}]})
        self.assertEqual(lines, ["X: bad [removed] for [removed]"])


if __name__ == "__main__":
    unittest.main()
