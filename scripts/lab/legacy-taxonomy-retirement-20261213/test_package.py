import hashlib
import re
import unittest
from pathlib import Path

from build_rollback import FUNCTIONS, SOURCE, TABLES, build

HERE = Path(__file__).resolve().parent


class RetirementPackageTest(unittest.TestCase):
    def test_rollback_is_reproducible_from_pinned_capture(self):
        self.assertEqual((HERE / "rollback.sql").read_text(encoding="utf-8"), build())

    def test_helper_bodies_match_lab_preimage(self):
        source = SOURCE.read_text(encoding="utf-8")
        expected = {
            "taxonomy_check_standard_coverage_v1": "40142ea31f36f85375bd608078cb8352",
            "taxonomy_requirement_tier_inherited_v1": "c0ddc6a6347384bfcb87d2cca96bc08a",
            "taxonomy_service_meaning_ids_v1": "80ae8bc53187270e6f476dd34ef3c106",
            "taxonomy_service_needs_disambiguation_v1": "63aeca7557aca0f049903799f3db088e",
        }
        for name in FUNCTIONS:
            with self.subTest(name=name):
                body = re.search(
                    r"^CREATE OR REPLACE FUNCTION private\." + name + r"\([^\n]*?\).*?AS \$function\$(.*?)\$function\$;",
                    source,
                    re.M | re.S,
                )
                self.assertIsNotNone(body)
                self.assertEqual(hashlib.md5(body.group(1).encode()).hexdigest(), expected[name])

    def test_forward_and_fresh_overlay_drop_only_the_declared_subset(self):
        for file in ("forward.sql", "fresh-overlay.sql"):
            with self.subTest(file=file):
                sql = (HERE / file).read_text(encoding="utf-8")
                self.assertNotIn("CASCADE", sql.upper())
                dropped_tables = re.findall(r"^DROP TABLE private\.(\w+);$", sql, re.M)
                dropped_functions = re.findall(r"^DROP FUNCTION private\.(\w+)\(", sql, re.M)
                self.assertCountEqual(dropped_tables, TABLES)
                self.assertCountEqual(dropped_functions, FUNCTIONS)
                self.assertLess(sql.index("DROP TABLE private.work_taxonomy_service_scopes;"), sql.index("DROP TABLE private.work_taxonomy_service_meanings;"))
                self.assertLess(sql.index("DROP TABLE private.work_taxonomy_service_verbs;"), sql.index("DROP TABLE private.work_taxonomy_service_meanings;"))

    def test_r10_projection_and_retained_objects(self):
        forward = (HERE / "forward.sql").read_text(encoding="utf-8")
        rollback = (HERE / "rollback.sql").read_text(encoding="utf-8")
        self.assertIn("1880d4ea235d274b4d59f4c8c4d05499cb1209ab293317853d43f08468b27a97", forward)
        self.assertIn("66e2532bc05e86df91bd3768945afaecb939cec894dce5c215584807729192e9", rollback)
        self.assertIn("9b08c2a37c3f91df768f638242b0cf5f7c7944fa070b5bd4ef725459b2c92184", rollback)
        for text in (forward, rollback):
            self.assertIn("closure_source_v5", text)
            self.assertIn("closure_erasure_source_v5", text)
            self.assertIn("closure_executions_v5", text)
            self.assertNotIn("DROP TABLE private.work_taxonomy_aliases", text)
            self.assertNotIn("DROP TABLE private.work_taxonomy_risk_rules", text)


if __name__ == "__main__":
    unittest.main()
