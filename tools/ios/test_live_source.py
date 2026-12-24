from pathlib import Path
import unittest

from live_source import load, problem

ROOT = Path(__file__).resolve().parents[2]


class LiveSourceTests(unittest.TestCase):
    def test_refuses_code_ahead_of_the_production_database(self):
        source = {**load(), "version": "1.2.0", "production_migrations_through": 362}
        ready = ["supabase/schema/0361_a.sql", "supabase/schema/0362_b.sql"]
        self.assertEqual(problem(source, "1.2.0", ready), "")
        self.assertIn("0363", problem(source, "1.2.0", ready + ["supabase/schema/0363_c.sql"]))
        self.assertIn("not 1.3.0", problem(source, "1.3.0", ready))
        self.assertTrue(problem(source, "1.2.0", []))

    def test_live_build_uses_the_pinned_code(self):
        live = (ROOT / ".github/workflows/ios-testflight.yml").read_text()
        self.assertIn('live_source.py check "$VERSION_NAME"', live)
        archive_job = live.split("\n  ios-archive:\n")[1].split("\n  ios-signed:\n")[0]
        self.assertLess(archive_job.index("use_live_source.sh"), archive_job.index("configure_env.py"))


if __name__ == "__main__":
    unittest.main()
