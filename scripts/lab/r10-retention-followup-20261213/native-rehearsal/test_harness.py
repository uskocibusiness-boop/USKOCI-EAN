"""Targeted admission/transport tests for the existing R10 native adapter.

These tests read the real pinned package and qualified795 archive. Mocked
transport receipts exercise Python validation only: they do not execute SQL,
qualify the thirteen semantic cases, or establish native/hosted PASS.
"""
from __future__ import annotations

import copy
import importlib.util
import json
from pathlib import Path
import re
import tempfile
from types import SimpleNamespace
import unittest
from unittest.mock import Mock, patch

HERE = Path(__file__).resolve().parent
spec = importlib.util.spec_from_file_location("r10_followup_adapter_test", HERE / "harness.py")
harness = importlib.util.module_from_spec(spec)
spec.loader.exec_module(harness)


class R10NativeAdmission(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.inputs = harness.verified_inputs()
        cls.baseline = harness.qualified_baseline()

    def test_real_795_lineage_and_raw_package_archive_pins(self):
        baseline = self.baseline
        self.assertEqual(harness.MANIFEST_SHA,
                         "5204a1dbee15fc65f16d0c229c0ddba3ee1b83f2f2de380dacda40c16e8e400a")
        self.assertEqual(baseline["qualification"]["runId"], 49173065999)
        self.assertEqual(baseline["qualification"]["sourceSha"],
                         "637d43b4fbb452f6b3ddffd0ad7b1c1881df7a98")
        self.assertEqual(baseline["qualification"]["status"],
                         "ISOLATED_PROFILE_RETIRED_CANDIDATE_SQL_HTTP_AUTH_PASS")
        self.assertEqual(baseline["manifest"]["sections"]["function_inventory"]["row_count"], 795)
        self.assertEqual(baseline["referenceManifest"]["closureRelations"], 127)
        self.assertEqual(len(baseline["buckets"]), 3)
        self.assertFalse(baseline["runtime"]["retentionAiSourceReady"])
        self.assertTrue(baseline["runtime"]["bindingsUnbound"])
        self.assertEqual((len(self.inputs["manifest"]["changed"]), len(self.inputs["manifest"]["added"])), (9, 2))

        read_bytes = Path.read_bytes
        for target, error in (
            (HERE.parent / "manifest.json", "REVIEWED_MANIFEST_CHANGED"),
            (HERE.parent / "expected-catalog-delta.json", "PINNED_SOURCE_CHANGED"),
            (baseline["sources"]["qualification.json"], "PINNED_SOURCE_CHANGED"),
        ):
            with self.subTest(target=target.name):
                def changed(path):
                    value = read_bytes(path)
                    return value + b"\n" if path == target else value
                with patch.object(Path, "read_bytes", changed):
                    with self.assertRaisesRegex(harness.Refused, error):
                        harness.qualified_baseline()

    def test_owned_target_substitution_preserves_every_other_byte_and_rc(self):
        begin = "BEGIN ISOLATION LEVEL READ COMMITTED;\n"
        end = "COMMIT;\n"
        target_end = " THEN RAISE EXCEPTION 'R10_FOLLOWUP_WRONG_TARGET';END IF;\n"
        for name in ("forward.review.sql", "rollback.sql"):
            with self.subTest(source=name):
                source = harness.text(HERE.parent / name)
                pin = self.inputs["manifest"]["files"][name]
                adapted = harness.adapt(source, pin)
                self.assertTrue(source.startswith(begin) and source.endswith(end))
                body = source[len(begin):-len(end)]
                start = body.index(" IF current_user<>'postgres'")
                stop = body.index(target_end, start) + len(target_end)
                target = body[start:stop]
                self.assertEqual(body.count(target), 2)
                self.assertEqual(adapted, body.replace(target, " PERFORM pg_temp.wi70_target();\n"),
                                 "Only both target blocks and the outer transaction may change")
                self.assertEqual(adapted.count("PERFORM pg_temp.wi70_target();"), 2)
                with self.assertRaisesRegex(harness.Refused, "TRANSACTION_SOURCE_CHANGED"):
                    harness.adapt(source + "\n", pin)
                variants = [
                    (source.replace("current_user<>'postgres'", "current_user<>'another_role'", 1),
                     "UNKNOWN_TARGET_TRANSFORM"),
                    (source.replace(begin, "BEGIN ISOLATION LEVEL REPEATABLE READ;\n", 1),
                     "TRANSACTION_SHAPE_CHANGED"),
                ]
                for guard in ("R10_FOLLOWUP_REQUIRES_UNBOUND_SOURCE",
                              "R10_FOLLOWUP_ACTIVE_PRIVACY_WORK", "R10_FOLLOWUP_BODY_CHECKS_REQUIRED"):
                    variants.append((source.replace(guard, "REMOVED_ADMISSION_GUARD", 1),
                                     "ORIGINAL_ADMISSION_GUARD_LOST"))
                for altered, error in variants:
                    with self.subTest(error=error), self.assertRaisesRegex(harness.Refused, error):
                        harness.adapt(altered, harness.sha(altered.encode("utf-8")))

    def test_owned_transport_rejects_hosted_target_and_foreign_source_before_docker(self):
        helper = harness.previous()
        with tempfile.TemporaryDirectory(prefix="r10-owned-admission-") as folder:
            private = Path(folder)
            config = private / "docker-psql.json"
            config.write_text("{}")
            config.chmod(0o600)
            owner = {"schemaVersion": "USKOCI_ISOLATED_LOCAL_RUNTIME_V1",
                     "sourceSha": "a" * 40, "stackId": "unit-owned", "runtime": "docker"}
            runner = SimpleNamespace(source_sha="a" * 40, owner=owner, private=private,
                                     psql=private / "psql", runtime=dict(owner))
            runner.runtime["databaseUrl"] = (
                "postgresql://postgres:unit@db.fvyqqudqvizjrxaflhex.supabase.co:5432/postgres")
            with patch.object(helper, "load_module",
                              side_effect=AssertionError("Admission must precede Docker inspection")):
                with self.assertRaisesRegex(RuntimeError, "HOSTED_TARGET_REFUSED"):
                    helper.assert_owned_runner(runner)
                runner.runtime["databaseUrl"] = "postgresql://postgres:unit@127.0.0.1:5432/postgres"
                runner.runtime["sourceSha"] = "b" * 40
                with self.assertRaisesRegex(RuntimeError, "OWN_STACK_REQUIRED"):
                    helper.assert_owned_runner(runner)
        with self.assertRaisesRegex(harness.Refused, "SCENARIO_REQUIRED"):
            harness.qualify_candidate(SimpleNamespace(scenario="current-lab"), None, None)

    def test_phase_receipts_require_exact_counts_closed_gates_and_buckets(self):
        buckets = self.baseline["buckets"]
        row = {
            "phase": "R10_FINAL", "scope": harness.SCOPE, "applicationFunctions": 797,
            "applicationRelations": 170, "readiness": False, "bindingsUnbound": True,
            "checkFunctionBodies": "on", "metadataSha256": "a" * 64,
            "functionDefinitionsSha256": "b" * 64, "physicalSha256": "c" * 64,
            "seals": {name: "d" * 64 for name in (
                "source_digest", "schema_digest", "erasure_digest", "export_projection_digest")},
            "buckets": buckets,
        }
        for phase in harness.PHASES:
            expected = row | {"phase": phase, "applicationFunctions":
                              797 if phase in ("R10_FORWARD", "R10_FINAL") else 795}
            self.assertEqual(harness.phase_receipt(expected | {"untrusted": "discard"}, buckets), expected)
        for delta in (
            {"phase": "R10_UNREVIEWED"}, {"scope": "CURRENT_LAB"},
            {"applicationFunctions": 795}, {"applicationRelations": 169},
            {"readiness": True}, {"bindingsUnbound": False}, {"checkFunctionBodies": "off"},
            {"metadataSha256": "not-a-digest"}, {"functionDefinitionsSha256": "e" * 63},
            {"physicalSha256": None}, {"buckets": []},
            {"seals": row["seals"] | {"unexpected": "e" * 64}},
            {"seals": row["seals"] | {"source_digest": None}},
        ):
            with self.subTest(delta=delta), self.assertRaisesRegex(harness.Refused, "PHASE_CONTRACT_MISMATCH"):
                harness.phase_receipt(row | delta, buckets)

    def test_installed_metadata_or_capture_header_drift_is_rejected_before_rebuild(self):
        baseline = self.baseline
        changed = copy.deepcopy(baseline["manifest"])
        changed["sections"]["function_inventory"]["row_count"] = 797
        with self.assertRaisesRegex(harness.Refused, "INSTALLED795_PARITY_REQUIRED"):
            harness.validate_installed({}, changed, baseline)
        header = {"unit": "R01_BOOTSTRAP_METADATA_ONLY", "format_version": 3,
                  "server_version_num": 170000, "transaction_read_only": "on", "database_name": "postgres"}
        helper = harness.previous()
        with patch.object(helper, "load_module",
                          side_effect=AssertionError("Invalid capture must fail before generator loading")):
            for delta in ({"unit": "PROJECTED"}, {"format_version": 2}, {"server_version_num": 180000},
                          {"transaction_read_only": "off"}, {"database_name": "another_database"}):
                with self.subTest(delta=delta), self.assertRaisesRegex(harness.Refused, "REAL_CAPTURE_REQUIRED"):
                    harness.validate_installed(header | delta, baseline["manifest"], baseline)

    def test_one_rc_transaction_orders_real_forward_rollback_and_five_phase_checks(self):
        # Only catalog serialization is replaced for this composition test.
        # These marker values are not an attempted full catalog or a parity proof.
        states = {"R10_BASELINE": {"compositionOnly": "before"}, "R10_AFTER": {"compositionOnly": "after"}}
        with patch.object(harness, "expected_states", return_value=states), \
             patch.object(harness, "qualified_baseline", return_value=self.baseline):
            sql, returned = harness.build_sql(None, self.inputs)
        self.assertEqual(returned, states)
        forward = harness.adapt(harness.text(HERE.parent / "forward.review.sql"),
                                self.inputs["manifest"]["files"]["forward.review.sql"])
        rollback = harness.adapt(harness.text(HERE.parent / "rollback.sql"),
                                 self.inputs["manifest"]["files"]["rollback.sql"])
        self.assertEqual(sql.count(forward), 2)
        self.assertEqual(sql.count(rollback), 1)
        self.assertEqual(len(re.findall(r"^BEGIN ISOLATION LEVEL READ COMMITTED;", sql, re.M)), 1)
        self.assertEqual(len(re.findall(r"^COMMIT;$", sql, re.M)), 1)
        phase = lambda name: "SELECT pg_temp.r10_phase('" + name + "');"
        for name in harness.PHASES:
            self.assertEqual(sql.count(phase(name)), 1)
        ordered = [
            phase("R10_BASELINE"), "SAVEPOINT r10_exact_preimage;", forward,
            phase("R10_FORWARD"), "DROP TABLE pg_temp.r10_followup_before;", rollback,
            "SET LOCAL check_function_bodies=on;", phase("R10_ROLLBACK_RESTORED"),
            "ROLLBACK TO SAVEPOINT r10_exact_preimage;", phase("R10_SAVEPOINT_RESTORED"),
            forward, phase("R10_FINAL"), "COMMIT;",
        ]
        cursor = 0
        for token in ordered:
            position = sql.find(token, cursor)
            self.assertGreaterEqual(position, cursor, "Required transaction stage is absent or reordered")
            cursor = position + len(token)
        self.assertIn("WI70_NATIVE_HOSTED_TARGET_REFUSED", sql)
        self.assertIn("R10_FOLLOWUP_NATIVE_UNEXPECTED_PHYSICAL_CHANGE", sql)
        self.assertIn("PERFORM pg_temp.wi70_assert_metadata(expected_stage);", sql)

    def test_behavior_expands_exact_three_sources_and_retains_13_rollback_only_cases(self):
        source = harness.text(HERE / "behavior.sql")
        markers = ("__OWNED_TARGET__", "__POLICY_SETUP__", "__SCENARIO_SETUP__")
        self.assertEqual(set(re.findall(r"__[A-Z_]+__", source)), set(markers))
        for marker in markers:
            self.assertEqual(source.count(marker), 1)
        rendered = harness.build_behavior_sql()
        self.assertNotRegex(rendered, r"__[A-Z_]+__")
        cases = re.findall(
            r"^SELECT jsonb_build_object\('r10Semantic',true,'case','([A-Z_]+)','status','PASS'\);$",
            rendered, re.M)
        self.assertEqual(tuple(cases), harness.SEMANTIC_CASES)
        self.assertEqual(len(cases), 13)
        self.assertEqual(len(re.findall(r"^BEGIN ISOLATION LEVEL READ COMMITTED;$", rendered, re.M)), 1)
        self.assertNotRegex(rendered, r"(?m)^COMMIT;")
        self.assertTrue(rendered.rstrip().endswith("ROLLBACK;"))
        original = harness.text
        for marker in markers:
            for altered in (source.replace(marker, ""), source.replace(marker, marker + "\n" + marker)):
                with self.subTest(marker=marker):
                    def changed(path):
                        return altered if Path(path) == HERE / "behavior.sql" else original(path)
                    with patch.object(harness, "text", changed):
                        with self.assertRaisesRegex(RuntimeError, "UNKNOWN_TRANSFORM"):
                            harness.build_behavior_sql()

    def test_semantic_adapter_refuses_partial_reordered_or_payload_receipts(self):
        # Fake transport only: all files below are disposable unit outputs.
        # The real thirteen SQL cases are executed separately by the native job.
        rows = [{"r10Semantic": True, "case": name, "status": "PASS"} for name in harness.SEMANTIC_CASES]
        rendered = harness.build_behavior_sql()
        with tempfile.TemporaryDirectory(prefix="r10-receipt-adapter-") as folder:
            private = Path(folder) / "private"
            proofs = Path(folder) / "proofs"
            private.mkdir(); proofs.mkdir()
            runner = SimpleNamespace(private=private, proofs=proofs, source_sha="a" * 40)
            encode = lambda values: "\n".join(json.dumps(row) for row in values) + "\n"
            runner.database = Mock(return_value="BEGIN\n" + encode(rows) + "ROLLBACK\n")
            proof = harness.qualify_semantics(runner)
            runner.database.assert_called_once_with("r10-followup-native-behavior", rendered, bootstrap=True)
            self.assertEqual(proof["cases"], rows)
            self.assertEqual(proof["scope"], "OWNED_PG17_ROLLBACK_ONLY_RELATIONAL_BEHAVIOR")
            self.assertFalse(proof["businessFunctionStubs"])
            self.assertFalse(proof["permanentPolicyOrSourceActivation"])
            self.assertEqual(proof["limits"],
                             {"concurrentSessions": False, "thisProbeGoTrueHttp": False, "hostedDeployment": False})
            self.assertEqual((private / "r10-followup-native-behavior.sql").stat().st_mode & 0o777, 0o600)
            success = proofs / "r10-followup-native-behavior.json"
            invalid = (
                rows[:-1], [rows[1], rows[0]] + rows[2:], rows + [rows[-1]],
                [rows[0] | {"status": "SKIP"}] + rows[1:],
                [rows[0] | {"privatePayload": "unit sentinel"}] + rows[1:],
            )
            for response in invalid:
                success.unlink(missing_ok=True)
                runner.database = Mock(return_value=encode(response))
                with self.subTest(cases=len(response)), self.assertRaisesRegex(
                        harness.Refused, "SEMANTIC_RECEIPT_MISMATCH"):
                    harness.qualify_semantics(runner)
                self.assertFalse(success.exists(), "Rejected receipts cannot write a success proof")
            (private / "r10-followup-native-behavior.stdout").write_text(encode(rows[:2]))
            runner.database = Mock(side_effect=RuntimeError("unit transport failure"))
            with self.assertRaisesRegex(RuntimeError, "unit transport failure"):
                harness.qualify_semantics(runner)
            failed = json.loads((proofs / "r10-followup-native-behavior-failed.json").read_bytes())
            self.assertEqual(failed["status"], "NATIVE_SEMANTIC_PROBE_FAILED")
            self.assertEqual(failed["completedCases"], rows[:2])
            self.assertEqual(failed["rollbackOutcome"], "SESSION_EXIT_ROLLBACK_REQUIRED_NOT_A_PASS")
            self.assertFalse(success.exists())


if __name__ == "__main__":
    unittest.main()
