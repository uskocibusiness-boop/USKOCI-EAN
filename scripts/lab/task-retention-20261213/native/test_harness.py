"""Ciljane provere admission-a i kompozicije; nisu native Docker potvrda."""
import copy
import importlib.util
import json
from pathlib import Path
import re
import sys
import tempfile
from types import SimpleNamespace
import unittest
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parent))
import harness as h


def projection_fixture():
    """Neizvršni unit ulaz; pravi runner prihvata samo pun nezavisni capture."""
    inputs = h.verified_inputs();pre = inputs['preimage']['functions'];wi = h.wi70_module()
    template = next(r for r in json.loads(h.read(h.ROOT / 'scripts/lab/export-parts-20261213/preimage.json'))['functions']
                    if r['schema'] == 'private' and r['name'] == 'data_export_snapshot')
    rows = [];defs = []
    for row in pre:
        schema,name = row['name'].split('.')
        item = {k: copy.deepcopy(v) for k,v in template.items() if k not in ('definition','preimage_source')}
        item.update(schema=schema,name=name,identity_arguments=row['identity_arguments'],body_md5=row['body_md5'])
        rows.append(item);defs.append({'schema':schema,'name':name,'identity_arguments':row['identity_arguments'],'definition':row['definition'][:-1]+'\n'})
    for i in range(771-len(rows)):
        rows.append({'schema':'private','name':f'unit_only_{i:04d}','identity_arguments':''})
        defs.append({'schema':'private','name':f'unit_only_{i:04d}','identity_arguments':'','definition':'UNIT_FIXTURE_NOT_EXECUTABLE'})
    tables = []
    for table in inputs['contract']['columns']:
        columns=[{'name':f'column_{i}','position':i,'not_null':True} for i in range(1,table['originalColumnCount']+1)]
        if table['relation']=='retention_jobs':columns[2]['name']='conversation_id'
        tables.append({'schema':table['schema'],'name':table['relation'],'columns':columns,'dropped_column_positions':[]})
    tables += [{'schema':'private','name':f'unit_table_{i:03d}'} for i in range(166)]
    constraint={'schema':'private','relation':'retention_jobs','name':'retention_jobs_dataset_check','definition':"CHECK (dataset = 'AI_ABANDONED_UNBOUND'::text)"}
    need=next(r for r in tables if r['name']=='needs')
    return {'unit':'UNIT_FIXTURE_NOT_NATIVE_ADMISSION','captured_at':'unit','transaction_read_only':'on','normalized_sections':{},
        'needs_relation':copy.deepcopy(need),'needs_column_select':[{'role':role,'column':column['name'],
            'table_select':role=='service_role','effective_select':role=='service_role' or column['position']==1}
            for role in ('anon','authenticated','authenticator','service_role') for column in need['columns']],
        'function_inventory':rows,'function_definitions':defs,'catalog_sections':{'function_inventory':copy.deepcopy(rows),
        'application_relations':tables,'constraints':[constraint],'indexes':[]}}


class NativeSource(unittest.TestCase):
    @classmethod
    def setUpClass(cls):cls.inputs=h.verified_inputs()

    def test_raw_pin_i_svih_13_definicija_su_byte_verni(self):
        p=self.inputs['preimage'];raw=(h.ROOT/p['source']).read_bytes()
        self.assertEqual(h.sha(raw),'e7914e6b75a19fbb2d6007ea8f6266be2a134ee5f5993670f866b5d3fc1e181a')
        self.assertEqual(raw.count(b'\r'),263)
        self.assertNotEqual(h.sha(raw),h.sha(raw.decode().replace('\r\n','\n').replace('\r','\n').encode()))
        self.assertTrue(p['source_byte_integrity']['allDefinitionsComparedToRawSource'])

    def test_transform_menja_samo_okruzenje_i_lokalni_oid_guard(self):
        wi=h.wi70_module()
        for direction in ('forward','rollback'):
            source=h.read(h.PACKAGE/(direction+'.sql'));adapted=h.adapt(source,direction,self.inputs)
            self.assertEqual(wi.definitions(source),wi.definitions(adapted))
            self.assertNotIn('FROM uskoci_lab.environment_marker',adapted)
            self.assertNotIn('CREATE OR REPLACE FUNCTION private.retention_ai_source_ready',adapted)
            self.assertEqual(source.count('O10_ROLLBACK_HAS_TASK_STATE'),adapted.count('O10_ROLLBACK_HAS_TASK_STATE'))
            with self.assertRaisesRegex(h.Refused,'ULAZ_PROMENJEN'):h.adapt(source+'\nSELECT 1;',direction,self.inputs)

    def test_ocekivana_projekcija_je_samo_pregledani_delta(self):
        source=projection_fixture();states=h.expected_states(source,self.inputs)
        self.assertEqual([len(states[k]['function_inventory']) for k in ('BASELINE','O10_AFTER','O10_MANUAL')],[771,776,771])
        self.assertEqual(len(states['O10_AFTER']['catalog_sections']['application_relations']),169)
        manual=copy.deepcopy(states['O10_MANUAL'])
        for row in manual['catalog_sections']['application_relations']:
            if row.get('dropped_column_positions'):row['dropped_column_positions']=[]
        manual['needs_relation']['dropped_column_positions']=[]
        self.assertEqual(manual,states['BASELINE'])
        self.assertEqual(len(states['O10_AFTER']['needs_column_select']),len(states['BASELINE']['needs_column_select'])+4)
        self.assertEqual(states['O10_AFTER']['needs_relation']['columns'][-1]['name'],'retention_terminal_at')
        self.assertEqual(len(states['O10_AFTER']['catalog_sections']['indexes']),3)
        self.assertEqual(len(states['O10_AFTER']['catalog_sections']['constraints']),5)

    def test_kompozicija_dokazuje_rollback_i_replay_pre_jedinog_commit(self):
        sql,_=h.build_sql(projection_fixture(),self.inputs)
        self.assertEqual(len(re.findall(r'^BEGIN;$',sql,re.M)),1)
        self.assertEqual(len(re.findall(r'^COMMIT;$',sql,re.M)),1)
        positions=[sql.index("SELECT pg_temp.o10_phase('"+name+"')") for name in h.PHASES]
        self.assertEqual(positions,sorted(positions))
        self.assertLess(positions[2],sql.index('ROLLBACK TO SAVEPOINT o10_exact_preimage'))
        self.assertGreater(positions[3],sql.index('ROLLBACK TO SAVEPOINT o10_exact_preimage'))
        self.assertIn("INSERT INTO pg_temp.o10_seals VALUES('O10_AFTER', :'o10_forward_seal'::jsonb)",sql)
        self.assertNotIn('CREATE SCHEMA uskoci_lab',sql)
        self.assertIn('O10_NATIVE_FIZICKI_RESTORE_NEUSPEO',sql)

    def test_tehnicki_fixture_vraca_celu_originalnu_definiciju_i_podatke(self):
        expected=h.expected_states(projection_fixture(),self.inputs)['O10_AFTER']
        sql=h.build_behavior_sql(expected)
        self.assertNotIn('__FIXTURE_SQL__',sql)
        self.assertEqual(len(re.findall(r'^COMMIT;$',sql,re.M)),0)
        self.assertIn('ROLLBACK TO SAVEPOINT o10_behavior_fixture;',sql)
        self.assertTrue(sql.endswith('ROLLBACK;\n'))
        self.assertIn("PERFORM pg_temp.o10_assert_metadata('O10_AFTER');PERFORM pg_temp.o10_assert_seal('O10_AFTER')",sql)
        self.assertIn('O10_NATIVE_PODTRANSAKCIJA_NIJE_VRACENA',sql)
        self.assertIn('O10_NATIVE_HOLD_POSLE_CLAIM_NEUSPEO',sql)
        self.assertNotIn('INSERT INTO private.closure_erasure_source_v5',sql)

    def test_novi_scenario_mora_proci_stvarni_event_admission_pre_runtime(self):
        path=h.FRESH/'run.py';spec=importlib.util.spec_from_file_location('o10_runner_test',path)
        runner=importlib.util.module_from_spec(spec);spec.loader.exec_module(runner)
        with tempfile.TemporaryDirectory() as directory:
            obj=runner.Runner(Path(directory)/'owned','/not-executed','a'*40,'retention-candidate')
            with patch.dict('os.environ',{'GITHUB_ACTIONS':'true','GITHUB_SHA':'a'*40}),patch.object(obj,'command',return_value='{"scenario":"current-lab"}'),patch.object(runner,'reviewed_inputs') as inputs:
                with self.assertRaisesRegex(runner.Refused,'FRESH_SCENARIO_EVENT_MISMATCH'):obj.run()
                inputs.assert_not_called()


if __name__=='__main__':unittest.main()
