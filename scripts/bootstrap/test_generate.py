"""Offline failure-boundary checks; these are not PostgreSQL runtime proof."""
import unittest

from function_sources import FunctionSourceError, parse_function_definition, scan_sql_fragments
from generate import BootstrapError, acl_entries, admit_inventory_shape, admit_sequence_inventory, default_acl_statements, grant_statements, sequence_options


class GenerationBoundaries(unittest.TestCase):
    def test_reviewed_previous_and_current_inventory_shapes(self):
        for shape in ((682, 176, 167, 0), (719, 178, 168, 1), (787, 177, 167, 1),
                      (777, 178, 169, 0), (773, 169, 159, 0)):
            with self.subTest(shape=shape):
                admit_inventory_shape(shape)

    def test_inventory_shape_drift_requires_new_review(self):
        for shape in ((778, 178, 169, 0), (777, 179, 170, 0), (777, 178, 168, 1),
                      (777, 178, 169, 1), (774, 169, 159, 0), (773, 169, 158, 1)):
            with self.subTest(shape=shape), self.assertRaises(BootstrapError):
                admit_inventory_shape(shape)

    def test_wi70_candidate_shape_requires_exact_isolated_scope_without_changing_current_lab(self):
        admit_inventory_shape((771, 169, 159, 0), 'ISOLATED_NATIVE_REHEARSAL')
        for scope in (None, 'HOSTED_LAB', 'ISOLATED_LOCAL', 'ISOLATED_NATIVE_REHEARSAL '):
            with self.subTest(scope=scope), self.assertRaises(BootstrapError):
                admit_inventory_shape((771, 169, 159, 0), scope)
        for shape in ((773, 169, 159, 0), (769, 169, 159, 0), (771, 170, 160, 0)):
            with self.subTest(shape=shape), self.assertRaises(BootstrapError):
                admit_inventory_shape(shape, 'ISOLATED_NATIVE_REHEARSAL')

    def test_retention_candidate_shape_requires_exact_isolated_scope_and_rejects_neighbor_drift(self):
        admit_inventory_shape((797, 170, 160, 0), 'ISOLATED_NATIVE_REHEARSAL')
        for scope in (None, 'HOSTED_LAB', 'ISOLATED_LOCAL', 'ISOLATED_NATIVE_REHEARSAL '):
            with self.subTest(scope=scope), self.assertRaises(BootstrapError):
                admit_inventory_shape((797, 170, 160, 0), scope)
        for shape in ((796, 170, 160, 0), (798, 170, 160, 0),
                      (797, 169, 160, 0), (797, 171, 160, 0),
                      (797, 170, 159, 0), (797, 170, 161, 0), (797, 170, 160, 1)):
            with self.subTest(shape=shape), self.assertRaises(BootstrapError):
                admit_inventory_shape(shape, 'ISOLATED_NATIVE_REHEARSAL')

    def test_profile_retirement_shape_is_exact795_and_is_never_admitted_as_current_lab(self):
        shape = (795, 170, 160, 0)
        admit_inventory_shape(shape, 'ISOLATED_NATIVE_REHEARSAL')
        for scope in (None, 'HOSTED_LAB', 'ISOLATED_LOCAL', 'ISOLATED_NATIVE_REHEARSAL '):
            with self.subTest(scope=scope), self.assertRaises(BootstrapError):
                admit_inventory_shape(shape, scope)
        for other in ((794, 170, 160, 0), (796, 170, 160, 0), (795, 169, 160, 0),
                      (795, 170, 159, 0), (795, 170, 160, 1)):
            with self.subTest(shape=other), self.assertRaises(BootstrapError):
                admit_inventory_shape(other, 'ISOLATED_NATIVE_REHEARSAL')

    def test_agreement812_requires_exact_isolated_scope_and_rejects_inventory_drift(self):
        shape = (812, 170, 160, 0)
        admit_inventory_shape(shape, 'ISOLATED_NATIVE_REHEARSAL')
        for scope in (None, 'HOSTED_LAB', 'ISOLATED_LOCAL', 'ISOLATED_NATIVE_REHEARSAL '):
            with self.subTest(scope=scope), self.assertRaises(BootstrapError):
                admit_inventory_shape(shape, scope)
        for other in ((811, 170, 160, 0), (813, 170, 160, 0),
                      (812, 169, 160, 0), (812, 171, 160, 0),
                      (812, 170, 159, 0), (812, 170, 161, 0), (812, 170, 160, 1)):
            with self.subTest(shape=other), self.assertRaises(BootstrapError):
                admit_inventory_shape(other, 'ISOLATED_NATIVE_REHEARSAL')

    def test_agreement812_preserves_only_the_exact_existing_ten_sequences(self):
        shape = (812, 170, 160, 0)
        owned = [self.sequence(schema='private', name='existing_' + str(i),
                              owned_by=[{'dependency_kind': 'i'}]) for i in range(9)]
        global_order = self.sequence(schema='private', name='dispatch_match_fact_order_v1', owned_by=[])
        admit_sequence_inventory([global_order, *owned], shape)
        invalid = [owned, [global_order, *owned, self.sequence(schema='private', name='extra', owned_by=[])],
                   [global_order, global_order, *owned[:-1]],
                   [global_order | {'owned_by': [{'dependency_kind': 'i'}]}, *owned]]
        invalid.extend([global_order | change, *owned] for change in
            ({'name': 'arbitrary_order'}, {'schema': 'public'}, {'type': 'integer'},
             {'cache': '2'}, {'increment': '2'}, {'cycle': True}, {'max': '9223372036854776000'}))
        for index, sequences in enumerate(invalid):
            with self.subTest(case=index), self.assertRaises(BootstrapError):
                admit_sequence_inventory(sequences, shape)

    def sequence(self, **changes):
        return dict(type="bigint", start="1", increment="1", min="1", max="9223372036854775807", cache="1", cycle=False, **changes)

    def test_only_exact_m02_global_sequence_is_admitted_without_table_ownership(self):
        owned = [self.sequence(schema='private', name='existing_' + str(i),
                              owned_by=[{'dependency_kind': 'i'}]) for i in range(9)]
        global_order = self.sequence(schema='private', name='dispatch_match_fact_order_v1', owned_by=[])
        admit_sequence_inventory([global_order, *owned], (773, 169, 159, 0))
        admit_sequence_inventory([global_order, *owned], (771, 169, 159, 0))
        admit_sequence_inventory(owned, (777, 178, 169, 0))
        for changes in ({'name': 'arbitrary_order'}, {'schema': 'public'}, {'cache': '2'},
                        {'increment': '2'}, {'cycle': True}, {'max': '9223372036854776000'}):
            with self.subTest(changes=changes), self.assertRaises(BootstrapError):
                admit_sequence_inventory([global_order | changes, *owned], (773, 169, 159, 0))
        with self.assertRaises(BootstrapError):
            admit_sequence_inventory([global_order, *owned], (777, 178, 169, 0))
        with self.assertRaises(BootstrapError):
            admit_sequence_inventory([global_order, global_order, *owned[:-1]], (773, 169, 159, 0))

    def test_retention_candidate_preserves_exact_ten_sequences_and_only_reviewed_unowned_m02(self):
        owned = [self.sequence(schema='private', name='existing_' + str(i),
                              owned_by=[{'dependency_kind': 'i'}]) for i in range(9)]
        global_order = self.sequence(schema='private', name='dispatch_match_fact_order_v1', owned_by=[])
        invalid_sets = [owned, [global_order, *owned, self.sequence(schema='private', name='extra', owned_by=[])],
                        [global_order, global_order, *owned[:-1]],
                        [global_order | {'owned_by': [{'dependency_kind': 'i'}]}, *owned]]
        invalid_sets.extend([global_order | change, *owned] for change in
            ({'name': 'arbitrary_order'}, {'schema': 'public'}, {'type': 'integer'},
             {'cache': '2'}, {'increment': '2'}, {'cycle': True}, {'max': '9223372036854776000'}))
        for shape in ((797, 170, 160, 0), (795, 170, 160, 0)):
            admit_sequence_inventory([global_order, *owned], shape)
            for index, sequences in enumerate(invalid_sets):
                with self.subTest(shape=shape, case=index), self.assertRaises(BootstrapError):
                    admit_sequence_inventory(sequences, shape)

    def test_int64_is_lossless(self):
        self.assertIn("MAXVALUE 9223372036854775807", sequence_options(self.sequence()))

    def test_numeric_json_is_refused(self):
        for value in (9223372036854775807, 9.223372036854776e18, True):
            with self.subTest(value=value), self.assertRaises(BootstrapError):
                sequence_options(self.sequence() | {"max": value})

    def test_decimal_spelling_is_canonical(self):
        for value in ("01", "+1", "1e3", "1; SELECT 1", "-0"):
            with self.subTest(value=value), self.assertRaises(BootstrapError):
                sequence_options(self.sequence() | {"start": value})

    def test_rounded_int64_is_refused(self):
        with self.assertRaises(BootstrapError):
            sequence_options(self.sequence() | {"max": "9223372036854776000"})

    def test_sequence_bounds_and_increment(self):
        for changes in ({"increment":"0"}, {"cache":"0"}, {"start":"0"}, {"type":"integer"}):
            with self.subTest(changes=changes), self.assertRaises(BootstrapError):
                sequence_options(self.sequence() | changes)

    def test_acl_preserves_grant_option(self):
        sql = grant_statements("TABLE", '"public"."probe"', "{anon=r*w/postgres}", "postgres")
        self.assertEqual(len(sql), 2)
        self.assertIn('GRANT SELECT ON TABLE "public"."probe" TO "anon" WITH GRANT OPTION;', sql)

    def test_acl_unreviewed_grantor_and_quoting_refused(self):
        with self.assertRaises(BootstrapError):
            grant_statements("TABLE", "public.probe", "{anon=r/other}", "postgres")
        with self.assertRaises(BootstrapError):
            acl_entries('{"role,quoted"=r/postgres}', "TABLE")

    def test_default_acl_cannot_touch_managed_owner(self):
        with self.assertRaises(BootstrapError):
            default_acl_statements([dict(owner="supabase_admin",schema="public",kind="r",acl="{}")])
        with self.assertRaises(BootstrapError):
            default_acl_statements([dict(owner="postgres",schema="storage",kind="r",acl="{}")])

    def test_function_parser_rejects_appended_command(self):
        ddl = "CREATE FUNCTION public.probe(p_value text) RETURNS text LANGUAGE sql AS $body$SELECT p_value$body$;"
        self.assertEqual(parse_function_definition(ddl, source="synthetic").arguments, "p_value text")
        with self.assertRaises(FunctionSourceError):
            parse_function_definition(ddl + " DROP TABLE public.probe;", source="synthetic")

    def test_disposable_procedure_parser_keeps_one_statement(self):
        ddl = "CREATE PROCEDURE private.capacity4_transaction_probe_v1() LANGUAGE plpgsql AS $body$BEGIN NULL; END$body$;"
        source = parse_function_definition(ddl, source="synthetic", kind="p")
        self.assertEqual((source.kind, source.schema, source.name),
                         ("p", "private", "capacity4_transaction_probe_v1"))
        with self.assertRaises(FunctionSourceError):
            parse_function_definition(ddl + " DROP TABLE private.probe;", source="synthetic", kind="p")

    def test_expression_secret_report_contains_no_match(self):
        secret = "sb_secret_" + "SYNTHETICVALUE" * 3
        report = scan_sql_fragments([("default:synthetic", "'" + secret + "'")])
        self.assertEqual(report["blocking"][0]["rule"], "supabase_secret_key")
        self.assertNotIn(secret, str(report))


if __name__ == "__main__":
    unittest.main()
