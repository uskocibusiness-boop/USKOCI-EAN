"""Generator-only checks; hosted execution remains a separate LAB qualification."""

import importlib.util
import unittest
from pathlib import Path

from pglast import split


MODULE_PATH = Path(__file__).with_name("build_hosted_review_sql_probe.py")
SPEC = importlib.util.spec_from_file_location("review_sql_probe", MODULE_PATH)
MODULE = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(MODULE)


class ReviewSqlProbeTest(unittest.TestCase):
    def test_forward_and_rollback_are_pinned_and_inverse(self):
        forward, rollback = MODULE.build()
        self.assertEqual(forward.count("CREATE OR REPLACE FUNCTION"), 4)
        self.assertEqual(rollback.count("CREATE OR REPLACE FUNCTION"), 4)
        self.assertNotIn("RAISE EXCEPTION 'CANDIDATE_EVIDENCE_SOURCE_ONLY'", forward)
        self.assertNotIn("RAISE EXCEPTION 'PUSH_BLOCK_RECHECK_SOURCE_ONLY'", forward)
        self.assertNotIn("RAISE EXCEPTION 'PUSH_WINDOW_SOURCE_ONLY'", forward)
        for signature, before, after in MODULE.FUNCTIONS:
            self.assertIn(signature, forward)
            self.assertIn(signature, rollback)
            self.assertIn(before, forward)
            self.assertIn(after, forward)
            self.assertIn(after, rollback)
            self.assertIn(before, rollback)
        self.assertIn("ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION", forward)
        self.assertIn("ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION", rollback)
        self.assertEqual(len([s for s in split(forward) if s.upper() == "COMMIT"]), 1)
        self.assertEqual(len([s for s in split(rollback) if s.upper() == "COMMIT"]), 1)


if __name__ == "__main__":
    unittest.main()
