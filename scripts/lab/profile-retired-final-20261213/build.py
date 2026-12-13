#!/usr/bin/env python3
"""Offline SQL004 successor. Complete definitions; no runtime text surgery."""
from pathlib import Path
import argparse
import copy
import hashlib
import json
import re

HERE = Path(__file__).resolve().parent
q = lambda s: "'" + str(s).replace("'", "''") + "'"
md5 = lambda s: hashlib.md5(s.encode()).hexdigest()
sha = lambda b: hashlib.sha256(b).hexdigest()
canonical = lambda v: json.dumps(v, ensure_ascii=False, sort_keys=True, separators=(',', ':'))
digest = lambda v: sha(canonical(v).encode())
statement = lambda s: s.rstrip().removesuffix(';') + ';\n'


def once(value, old, new):
    if value.count(old) != 1:
        raise ValueError('UNREVIEWED_TRANSFORM:' + old)
    return value.replace(old, new)


def body(value):
    return re.search(r'AS \$function\$(.*?)\$function\$', value, re.S)[1]


def signature(f):
    args = ','.join(x.strip().split(' ', 1)[1] for x in f['identity_arguments'].split(',') if x.strip())
    return f"{f['schema']}.{f['name']}({args})"


def pins(functions):
    sql = 'DO $pins$ BEGIN\n'
    for f in functions:
        predicates = [f"p.oid=to_regprocedure({q(signature(f))})",
            f"md5(pg_get_functiondef(p.oid))={q(f['pinned_definition_md5'])}",
            f"md5(p.prosrc)={q(f['body_md5'])}",
            f"pg_get_userbyid(p.proowner)={q(f['owner'])}",
            'p.proacl::text IS NOT DISTINCT FROM ' + ('NULL' if f['acl'] is None else q(f['acl'])),
            f"p.prosecdef={str(f['security_definer']).lower()}", f"p.proisstrict={str(f['strict']).lower()}",
            f"p.provolatile={q(f['volatility'])}", f"p.proparallel={q(f['parallel'])}",
            f"p.proleakproof={str(f['leakproof']).lower()}", f"p.prokind={q(f['kind'])}",
            f"p.proretset={str(f['returns_set']).lower()}", f"p.procost={f['cost']}", f"p.prorows={f['rows']}",
            f"p.pronargdefaults={f['default_argument_count']}", 'p.prosupport=0',
            f"(SELECT lanname FROM pg_language WHERE oid=p.prolang)={q(f['language'])}",
            f"pg_get_function_result(p.oid)={q(f['returns'])}",
            f"md5(pg_get_function_arguments(p.oid))={q(f['pinned_arguments_md5'])}",
            "p.proconfig IS NOT DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]"]
        sql += 'IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE ' + ' AND '.join(predicates) + \
            f") THEN RAISE EXCEPTION 'PROFILE_RETIRE_SOURCE_DRIFT' USING DETAIL={q(signature(f))};END IF;\n"
    return sql + 'END $pins$;\n'


TARGET = """DO $target$ BEGIN
 IF current_user<>'postgres' OR current_database()<>'postgres'
 OR (SELECT count(*) FROM uskoci_lab.environment_marker)<>1
 OR NOT EXISTS(SELECT 1 FROM uskoci_lab.environment_marker WHERE project_ref='fvyqqudqvizjrxaflhex'
 AND purpose='ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION')
 THEN RAISE EXCEPTION 'PROFILE_RETIRE_WRONG_TARGET';END IF;
 IF current_setting('check_function_bodies')<>'on' THEN RAISE EXCEPTION 'PROFILE_RETIRE_BODY_CHECKS_REQUIRED';END IF;
 IF private.retention_ai_source_ready() IS DISTINCT FROM false
 OR private.retention_execution_binding() IS NOT NULL OR private.data_export_policy_binding() IS NOT NULL
 OR private.closure_binding_v5() IS NOT NULL OR private.closure_erasure_binding_v5() IS NOT NULL
 THEN RAISE EXCEPTION 'PROFILE_RETIRE_REQUIRES_UNBOUND_SOURCE';END IF;
END $target$;
"""
SETTINGS = "SET LOCAL search_path=pg_catalog;\nSET LOCAL lock_timeout='5s';\nSET LOCAL statement_timeout='120s';\n"
RETIRED = ['available_now', 'tools', 'vehicles', 'available_now_expires_at']
REMOVED = ['guard_persistent_availability', 'guard_worker_equipment_retired_v1']
CHANGED = ['guard_worker_fact_authority', 'closure_redaction_patch_v5', 'closure_taxonomy_reset_sections_v1']
DROP_TRIGGERS = ['z_w02_persistent_availability', 'guard_worker_equipment_retired_v1']


def shape(relation, sections, count, absent=False):
    columns = [{'name': c['name'], 'position': c['position'], 'type': c['type'], 'notNull': c['not_null'],
        'default': c['default_or_generated'], 'acl': c['acl'], 'identity': c['identity'], 'generated': c['generated'],
        'collation': c['collation']} for c in relation['columns']]
    sql = """DO $shape$ BEGIN
 IF (SELECT count(*) FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
  WHERE n.nspname IN('public','private','rls_private') AND NOT EXISTS(SELECT 1 FROM pg_depend d
   WHERE d.classid='pg_proc'::regclass AND d.objid=p.oid AND d.deptype='e'))<>%d
 THEN RAISE EXCEPTION 'PROFILE_RETIRE_ROUTINE_COUNT';END IF;
 IF (SELECT count(*) FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace
  WHERE n.nspname IN('public','private','rls_private') AND c.relkind IN('r','p','S','v','m','f')
  AND NOT EXISTS(SELECT 1 FROM pg_depend d WHERE d.classid='pg_class'::regclass AND d.objid=c.oid AND d.deptype='e'))<>170
 THEN RAISE EXCEPTION 'PROFILE_RETIRE_RELATION_COUNT';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_class c WHERE c.oid='public.app_profiles'::regclass
 AND pg_get_userbyid(c.relowner)='postgres' AND c.relacl::text=%s AND c.relrowsecurity AND NOT c.relforcerowsecurity)
 THEN RAISE EXCEPTION 'PROFILE_RETIRE_RELATION_METADATA';END IF;
 IF (SELECT jsonb_agg(jsonb_build_object('name',a.attname,'position',a.attnum,'type',format_type(a.atttypid,a.atttypmod),
 'notNull',a.attnotnull,'default',pg_get_expr(d.adbin,d.adrelid),'acl',a.attacl::text,'identity',a.attidentity::text,
 'generated',a.attgenerated::text,'collation',CASE WHEN a.attcollation=0 THEN NULL ELSE a.attcollation::regcollation::text END) ORDER BY a.attnum)
 FROM pg_attribute a LEFT JOIN pg_attrdef d ON d.adrelid=a.attrelid AND d.adnum=a.attnum
 WHERE a.attrelid='public.app_profiles'::regclass AND a.attnum>0 AND NOT a.attisdropped) IS DISTINCT FROM %s::jsonb
 THEN RAISE EXCEPTION 'PROFILE_RETIRE_COLUMN_DRIFT';END IF;
 IF (SELECT coalesce(array_agg(attnum::integer ORDER BY attnum),'{}'::integer[]) FROM pg_attribute
 WHERE attrelid='public.app_profiles'::regclass AND attnum>0 AND attisdropped) IS DISTINCT FROM ARRAY[%s]::integer[]
 THEN RAISE EXCEPTION 'PROFILE_RETIRE_PHYSICAL_SHAPE';END IF;
""" % (count, q(relation['acl']), q(canonical(columns)), ','.join(map(str, relation['dropped_column_positions'])))
    for table, rows, select in [
        ('TRIGGER', sections['triggers'], "SELECT jsonb_agg(jsonb_build_array(tgname,pg_get_triggerdef(oid,true),tgenabled::text) ORDER BY tgname) FROM pg_trigger WHERE tgrelid='public.app_profiles'::regclass AND NOT tgisinternal"),
        ('INDEX', sections['indexes'], "SELECT jsonb_agg(jsonb_build_array(c.relname,pg_get_indexdef(i.indexrelid)) ORDER BY c.relname) FROM pg_index i JOIN pg_class c ON c.oid=i.indexrelid WHERE i.indrelid='public.app_profiles'::regclass"),
        ('CONSTRAINT', sections['constraints'], "SELECT jsonb_agg(jsonb_build_array(conname,pg_get_constraintdef(oid,true)) ORDER BY conname) FROM pg_constraint WHERE conrelid='public.app_profiles'::regclass AND contype<>'n'")]:
        expected = [[r['name'], r['definition']] + ([r['enabled']] if table == 'TRIGGER' else []) for r in sorted(rows, key=lambda r:r['name'])]
        sql += f"IF ({select}) IS DISTINCT FROM {q(canonical(expected))}::jsonb THEN RAISE EXCEPTION 'PROFILE_RETIRE_{table}_DRIFT';END IF;\n"
    policy_rows = [{k:v for k,v in r.items() if k not in ('schema','relation')} for r in sorted(sections['policies'],key=lambda r:r['name'])]
    sql += "IF (SELECT jsonb_agg(jsonb_build_object('name',p.polname,'command',p.polcmd::text,'permissive',p.polpermissive," \
        "'roles',(SELECT jsonb_agg(CASE WHEN r=0 THEN 'PUBLIC' ELSE pg_get_userbyid(r) END ORDER BY CASE WHEN r=0 THEN 'PUBLIC' ELSE pg_get_userbyid(r) END) FROM unnest(p.polroles) r)," \
        "'using_expression',pg_get_expr(p.polqual,p.polrelid,true),'with_check_expression',pg_get_expr(p.polwithcheck,p.polrelid,true)) ORDER BY p.polname) " \
        f"FROM pg_policy p WHERE p.polrelid='public.app_profiles'::regclass) IS DISTINCT FROM {q(canonical(policy_rows))}::jsonb " \
        "THEN RAISE EXCEPTION 'PROFILE_RETIRE_POLICY_DRIFT';END IF;\n"
    if absent:
        for name in REMOVED:
            sql += f"IF to_regprocedure('private.{name}()') IS NOT NULL THEN RAISE EXCEPTION 'PROFILE_RETIRE_REMOVED_ROUTINE_PRESENT';END IF;\n"
    return sql + 'END $shape$;\n'


DEPENDENCIES = """DO $dependencies$ BEGIN
 IF EXISTS(SELECT 1 FROM pg_depend d WHERE d.refclassid='pg_proc'::regclass
 AND d.refobjid IN('private.guard_persistent_availability()'::regprocedure,'private.guard_worker_equipment_retired_v1()'::regprocedure)
 AND NOT(d.classid='pg_trigger'::regclass AND d.objid IN(SELECT oid FROM pg_trigger WHERE tgrelid='public.app_profiles'::regclass
 AND tgname IN('z_w02_persistent_availability','guard_worker_equipment_retired_v1'))))
 THEN RAISE EXCEPTION 'PROFILE_RETIRE_UNEXPECTED_DEPENDENCY';END IF;
 IF EXISTS(SELECT 1 FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
 WHERE n.nspname IN('public','private','rls_private')
 AND p.proname NOT IN('guard_persistent_availability','guard_worker_equipment_retired_v1')
 AND p.prosrc ~ '\\m(guard_persistent_availability|guard_worker_equipment_retired_v1)\\M')
 THEN RAISE EXCEPTION 'PROFILE_RETIRE_UNEXPECTED_CALLER';END IF;
 IF to_regclass('cron.job') IS NOT NULL AND EXISTS(SELECT 1 FROM cron.job
 WHERE command ~ '\\m(guard_persistent_availability|guard_worker_equipment_retired_v1)\\M')
 THEN RAISE EXCEPTION 'PROFILE_RETIRE_CRON_DEPENDENCY';END IF;
END $dependencies$;
"""
MEASURE = """jsonb_build_object('sourceDigest',private.closure_source_digest_v5(),
 'schemaDigest',private.closure_schema_digest_v5_139(),'erasureDigest',private.closure_erasure_program_digest_v5(),
 'exportProjectionDigest',private.data_export_projection_sha_v5())"""
ROW_HASH = """(SELECT encode(extensions.digest(coalesce(string_agg(encode(extensions.digest(
 (to_jsonb(p)-ARRAY['available_now','available_now_expires_at','tools','vehicles'])::text,'sha256'),'hex'),E'\\n' ORDER BY id),''),'sha256'),'hex') FROM public.app_profiles p)"""


def build(source_root=None):
    pre = json.loads((HERE/'preimage.json').read_bytes())
    source_root = Path(source_root) if source_root else HERE.parents[2]
    source_inputs = {}
    for name, expected in pre['sources'].items():
        raw=(source_root/name).read_bytes()
        if sha(raw)!=expected: raise ValueError('NATIVE_ARTIFACT_DRIFT:'+name)
        source_inputs[name]=raw
    provenance=json.loads(next(v for k,v in source_inputs.items() if k.endswith('candidate-object-provenance.json')))
    qualification=json.loads(next(v for k,v in source_inputs.items() if k.endswith('/qualification.json')))
    if (pre['nativeRun']!=49159911907 or pre['nativeSourceCommit']!='c8e85d42f4def03667911eb7592825275b86f94b'
        or qualification.get('sourceSha')!=pre['nativeSourceCommit']
        or qualification.get('status')!='ISOLATED_NEED_RETENTION_CANDIDATE_SQL_HTTP_AUTH_PASS'
        or qualification.get('captureSha256')!=provenance['input_capture_sha256']
        or qualification.get('sourceSqlSha256')!=provenance['sql_sha256']):
        raise ValueError('QUALIFIED_NATIVE_797_REQUIRED')
    before = {f['name']: f for f in pre['functions']}
    after = copy.deepcopy(before)
    f = after['guard_worker_fact_authority']
    value = f['definition']
    value = once(value, "    if new.available_now and token is distinct from 'AVAILABILITY_REVIEW' then\n      raise exception 'PROFILE_AVAILABILITY_REQUIRES_REVIEW' using errcode='42501';\n    end if;\n", '')
    value = once(value, "    if new.available_now is distinct from old.available_now and token is distinct from 'AVAILABILITY_REVIEW' then\n      raise exception 'PROFILE_AVAILABILITY_REQUIRES_REVIEW' using errcode='42501';\n    end if;\n", '')
    f['definition'] = value
    f = after['closure_redaction_patch_v5']
    for old in ["'tools','[]'::jsonb,", "'vehicles','[]'::jsonb,", "'available_now',false,", "'available_now_expires_at',null,"]:
        f['definition'] = once(f['definition'], old, '')
    f = after['closure_taxonomy_reset_sections_v1']
    match = re.search(r"SELECT '(.*?)'::jsonb", f['definition'], re.S)
    section = json.loads(match[1]); original = copy.deepcopy(section)
    section['worker_profile'] = [s for s in section['worker_profile'] if s not in RETIRED]
    assert len(original['worker_profile'])-len(section['worker_profile']) == 4
    f['definition'] = once(f['definition'], match[1], json.dumps(section, separators=(',', ':')))
    for name in CHANGED:
        f = after[name]; f['body_md5']=md5(body(f['definition']));f['body_chars']=len(body(f['definition']))
        f['pinned_definition_md5']=md5(f['definition'])
    for name in REMOVED: del after[name]
    relation = copy.deepcopy(pre['relation'])
    removed_columns = [c for c in relation['columns'] if c['name'] in RETIRED]
    assert len(removed_columns) == 4
    relation['columns'] = [c for c in relation['columns'] if c['name'] not in RETIRED]
    relation['dropped_column_positions'] = sorted(relation['dropped_column_positions']+[c['position'] for c in removed_columns])
    sections = copy.deepcopy(pre['sections'])
    sections['triggers'] = [r for r in sections['triggers'] if r['name'] not in DROP_TRIGGERS]
    sections['indexes'] = [r for r in sections['indexes'] if r['name']!='app_profiles_available_idx']
    old_guard = pins(before.values())+shape(pre['relation'], pre['sections'], 797)
    # Reconstruction boundary: original middle assembly bytes were lost with
    # the runtime. Preserve the reviewed contracts; do not claim its old hash.
    new_guard = pins(after.values())+shape(relation, sections, 795, absent=True)
    definitions = ''.join(statement(after[n]['definition']) for n in CHANGED)
    schema = ''.join(f'DROP TRIGGER {n} ON public.app_profiles;\n' for n in DROP_TRIGGERS)
    schema += ''.join(f'DROP FUNCTION private.{n}();\n' for n in REMOVED)
    schema += 'DROP INDEX public.app_profiles_available_idx;\n'
    schema += ''.join(f'ALTER TABLE public.app_profiles DROP COLUMN {n};\n' for n in RETIRED)
    start = 'BEGIN;\n'+SETTINGS+TARGET+'LOCK TABLE public.app_profiles IN ACCESS EXCLUSIVE MODE;\n'
    remembered = f'CREATE TEMP TABLE profile_retire_before ON COMMIT DROP AS SELECT {ROW_HASH} AS row_hash,{MEASURE} AS seals;\n'
    row_preserved = f"DO $rows$ BEGIN IF {ROW_HASH} IS DISTINCT FROM (SELECT row_hash FROM pg_temp.profile_retire_before) THEN RAISE EXCEPTION 'PROFILE_RETIRE_ROW_CHANGED';END IF; END $rows$;\n"
    seal_changed = f"DO $seals$ DECLARE old jsonb; current jsonb; key text; BEGIN SELECT seals INTO old FROM pg_temp.profile_retire_before;current:={MEASURE}; FOREACH key IN ARRAY ARRAY['sourceDigest','schemaDigest','erasureDigest','exportProjectionDigest'] LOOP IF current->>key IS NULL OR current->>key !~ '^[a-f0-9]{{64}}$' OR current->>key IS NOT DISTINCT FROM old->>key THEN RAISE EXCEPTION 'PROFILE_RETIRE_SEAL_NOT_CHANGED' USING DETAIL=key;END IF;END LOOP;END $seals$;\n"
    report = f"SELECT jsonb_build_object('status','PROFILE_RETIRE_795_PASS','functionCount',795,'relationCount',170,'digests',{MEASURE});\n"
    forward = start+old_guard+DEPENDENCIES+remembered+schema+definitions+TARGET+new_guard+row_preserved+seal_changed+report+'COMMIT;\n'
    preflight = 'BEGIN READ ONLY;\n'+SETTINGS+TARGET+old_guard+DEPENDENCIES+f"SELECT jsonb_build_object('status','PROFILE_RETIRE_797_PREFLIGHT_PASS','digests',{MEASURE});\nROLLBACK;\n"
    readback = 'BEGIN READ ONLY;\n'+SETTINGS+TARGET+new_guard+report+'ROLLBACK;\n'
    restored = copy.deepcopy(relation)
    restored_columns = []
    restore_schema = ''
    for offset, column in enumerate(removed_columns, start=max(c['position'] for c in pre['relation']['columns'])+1):
        c=copy.deepcopy(column);c['position']=offset;restored_columns.append(c)
        assert c['acl'] is None and c['identity']==c['generated']==''
        restore_schema += f"ALTER TABLE public.app_profiles ADD COLUMN {c['name']} {c['type']}"
        if c['default_or_generated'] is not None:restore_schema+=' DEFAULT '+c['default_or_generated']
        if c['not_null']:restore_schema+=' NOT NULL'
        restore_schema+=';\n'
    restored['columns']+=restored_columns
    restore_definitions=''.join(statement(before[n]['definition']) for n in (*REMOVED,*CHANGED))
    for name in REMOVED:
        f=before[name];assert f['owner']=='postgres' and f['acl']=='{postgres=X/postgres}'
        restore_definitions+=f'ALTER FUNCTION {signature(f)} OWNER TO postgres;\nREVOKE ALL ON FUNCTION {signature(f)} FROM PUBLIC,anon,authenticated,service_role;\nGRANT EXECUTE ON FUNCTION {signature(f)} TO postgres;\n'
    for t in pre['sections']['triggers']:
        if t['name'] in DROP_TRIGGERS:
            assert t['enabled']=='O';restore_definitions+=statement(t['definition'])
    restore_definitions+=''.join(statement(i['definition']) for i in pre['sections']['indexes'] if i['name']=='app_profiles_available_idx')
    rollback = start+'-- SCHEMA ONLY: retired values and original physical slots are not restored after COMMIT.\n'+new_guard+remembered+restore_schema+restore_definitions+TARGET+pins(before.values())+shape(restored,pre['sections'],797)+row_preserved+f"SELECT jsonb_build_object('status','PROFILE_RETIRE_SCHEMA_ONLY_797_PASS','retiredValuesRestored',false,'physicalAttributeSlotsRestored',false,'digests',{MEASURE});\nCOMMIT;\n"
    # The exact postimage metadata is still derived only from the qualified797
    # source and the narrow original3body transforms above.
    metadata=lambda f:{k:v for k,v in f.items() if k!='definition'}
    changes=[]
    for name in (*CHANGED,*REMOVED):
        f=before[name];next_value=after.get(name)
        changes.append({'identity':f"{f['schema']}.{f['name']}({f['identity_arguments']})",'signature':signature(f),
                        'before':metadata(f),'after':None if next_value is None else metadata(next_value),
                        'beforeDefinition':f['definition'],'afterDefinition':None if next_value is None else next_value['definition']})
    delta={'status':'DERIVED_EXPECTATION_NOT_NATIVE_PROOF','beforeFunctionCount':797,'afterFunctionCount':795,
           'functions':changes,'relation':{'before':pre['relation'],'after':relation,'schemaOnlyRollback':restored},
           'sections':{name:{'before':pre['sections'][name],'after':sections[name]} for name in pre['sections']}}
    files={'definitions.sql':definitions,'schema-forward.sql':schema,'preflight.sql':preflight,'forward.sql':forward,
           'readback.sql':readback,'rollback-schema-only.sql':rollback,
           'expected-catalog-delta.json':json.dumps(delta,ensure_ascii=False,indent=2)+'\n'}
    for name,value in files.items():(HERE/name).write_bytes(value.encode('utf8'))
    # Full native object map: only the five declared routine entries, one
    # relation, two triggers and one index differ. No PGlite GIS stand-ins are
    # admitted into this expectation. Row-set SHA is not fabricated from hashes.
    expected_catalog={'status':'DERIVED_EXPECTATION_NOT_NATIVE_PROOF','qualifiedSources':pre['sources'],
        'beforeFunctionCount':797,'afterFunctionCount':795,'beforeRelationCount':170,'afterRelationCount':170,
        'sections':copy.deepcopy(provenance['sections'])}
    changes_by_section={'function_inventory':{},'application_relations':{},'triggers':{},'indexes':{}}
    for change in changes:
        changes_by_section['function_inventory'][change['identity']] = (digest(change['before']),None if change['after'] is None else digest(change['after']))
    changes_by_section['application_relations']['public.app_profiles']=(digest(pre['relation']),digest(relation))
    for section,names in [('triggers',DROP_TRIGGERS),('indexes',['app_profiles_available_idx'])]:
        for row in pre['sections'][section]:
            if row['name'] in names:
                changes_by_section[section][f"public.app_profiles.{row['name']}"]=(digest(row),None)
    for section, changeset in changes_by_section.items():
        data=expected_catalog['sections'][section]
        applied=set();rows=[]
        for row in data['objects']:
            if row['identity'] in changeset:
                before_sha,after_sha=changeset[row['identity']]
                if row['sha256']!=before_sha:raise ValueError('NATIVE_OBJECT_PREIMAGE_DRIFT:'+row['identity'])
                applied.add(row['identity'])
                if after_sha is not None:rows.append({'identity':row['identity'],'sha256':after_sha})
            else:rows.append(row)
        if applied!=set(changeset):raise ValueError('MISSING_NATIVE_OBJECT')
        data['beforeRowSetSha256']=data.pop('sha256')
        data['objects']=rows;data['row_count']=len(rows)
        data['objectManifestSha256']=digest(rows)
    (HERE/'expected-object-manifest.json').write_text(json.dumps(expected_catalog,ensure_ascii=False,indent=2)+'\n')
    files['expected-object-manifest.json']=''
    manifest={'status':'SOURCE_ONLY_NOT_APPLIED','scope':'SQL004_RETIRED_PROFILE_FOUR_COLUMNS',
        'preimageSha256':sha((HERE/'preimage.json').read_bytes()),'sources':pre['sources'],
        'qualification':pre['qualification'],'nativeRun':pre['nativeRun'],'nativeSourceCommit':pre['nativeSourceCommit'],
        'beforeFunctionCount':797,'afterFunctionCount':795,
        'relationCount':170,'removedColumns':RETIRED,'removedFunctions':[signature(before[n]) for n in REMOVED],
        'changed':[{'signature':signature(before[n]),'beforeBodyMd5':before[n]['body_md5'],'afterBodyMd5':after[n]['body_md5'],
                    'owner':after[n]['owner'],'acl':after[n]['acl']} for n in CHANGED],
        'added':[],'readinessActivated':False,'bindingsWritten':False,'newRuntimeObjects':[],
        'finalIntegrationAdmission':'QUALIFIED_797_SQL_HTTP_AUTH_SOURCE',
        'rollback':'SCHEMA_ONLY_AFTER_COMMIT; SAVEPOINT_ROLLBACK_OR_DATABASE_BACKUP_FOR_EXACT_DATA_AND_PHYSICAL_RESTORE',
        'files':{n:sha((HERE/n).read_bytes()) for n in files}}
    (HERE/'manifest.json').write_text(json.dumps(manifest,indent=2)+'\n')
    print(json.dumps({'status':'BUILT','changed':len(CHANGED),'removed':len(REMOVED),'manifestSha256':sha((HERE/'manifest.json').read_bytes())}))


if __name__=='__main__':
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--source-root',type=Path)
    build(parser.parse_args().source_root)
