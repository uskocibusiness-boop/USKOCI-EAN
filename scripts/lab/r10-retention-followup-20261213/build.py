#!/usr/bin/env python3
"""One reviewed795 -> R10 successor, using the existing source/capture contract."""
from pathlib import Path
import argparse
import copy
import hashlib
import json
import re

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
AI_SHA = '13129d3af1bc86f334d88439a652c9050df0f7a6894d225ec50d50bef873fd25'
CONSENT_SHA = '4a75ae95e715089a239b6be6e5e96eb3ca328e765440c99ed65d7c95668ec6c7'
PREIMAGE_SHA = 'bdbb2429897c831776e34794b9b78f400e79301d6dca70ed8b73ceb8cd19195f'
# New reviewed capture from run 49193288641, not a recovery of the lost old JSON.
# Run 49195099148 proved all three generated SQL outputs byte-identical.
DELTA_SHA = 'fc965c44410edee673d8f8ba1d033f3bb68e7ee1f82f4f66ea098e7760da979c'
REVIEWED_EXECUTABLE_SHA256 = {
    'forward.review.sql': '2d84cfc5ff536703fbbe71f7cd94460280c88312f85818f7b3d0a067376d9466',
    'rollback.sql': '76a9800cc177dc35a84d22a36c7445a23bbaadb64dcf16eb5df4ead0b3253932',
    'definitions.sql': '556538ee504de5e496e69d2879eb7964bc8b0f5bae928a0cddbae8fdc6f9817a',
}
SQL_SHA = '45ecd0aef19191bd25eed0425bc85ec7e0a6e3ef9524dbdac4344ad0900c3f68'
PROVENANCE_SHA = '081733e77b09f43b8b26d83b66ac26531f1ff044510cbf94e64adf05859a1f2d'
QUALIFICATION_SHA = '50a2b0d5a1cb014451062b0dbab9913cf96533e08694da3bbb8236cc9b0497c7'
ARCHIVE = Path('scripts/lab/fresh-install-20261211/ci/run-49173065999/proofs')
canonical = lambda v: json.dumps(v, ensure_ascii=False, separators=(',', ':'), sort_keys=True)
sha = lambda v: hashlib.sha256(v).hexdigest()
q = lambda v: "'"+str(v).replace("'", "''")+"'"
body = lambda v: re.search(r'AS \$function\$(.*?)\$function\$', v, re.S)[1]
md5 = lambda v: hashlib.md5(v.encode()).hexdigest()
key = lambda f: (f['schema'], f['name'], f['identity_arguments'])


def pinned(path, expected):
    raw = Path(path).read_bytes()
    if sha(raw) != expected:
        raise ValueError('R10_FOLLOWUP_INPUT_DRIFT:'+str(path))
    return raw


def require_reviewed_executable_bytes(files):
    for name, expected in REVIEWED_EXECUTABLE_SHA256.items():
        if sha(files[name].encode()) != expected:
            raise ValueError('R10_FOLLOWUP_REVIEWED_EXECUTABLE_DRIFT:'+name)


TARGET = """DO $target$ BEGIN
 IF current_user<>'postgres' OR current_database()<>'postgres'
 OR current_setting('server_version_num')::integer/10000<>17
 OR (SELECT count(*) FROM uskoci_lab.environment_marker)<>1
 OR NOT EXISTS(SELECT 1 FROM uskoci_lab.environment_marker WHERE project_ref='fvyqqudqvizjrxaflhex'
 AND purpose='ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION')
 THEN RAISE EXCEPTION 'R10_FOLLOWUP_WRONG_TARGET';END IF;
 IF current_setting('check_function_bodies')<>'on' THEN RAISE EXCEPTION 'R10_FOLLOWUP_BODY_CHECKS_REQUIRED';END IF;
 IF private.retention_ai_source_ready() IS DISTINCT FROM false
 OR private.retention_execution_binding() IS NOT NULL OR private.data_export_policy_binding() IS NOT NULL
 OR private.closure_binding_v5() IS NOT NULL OR private.closure_erasure_binding_v5() IS NOT NULL
 THEN RAISE EXCEPTION 'R10_FOLLOWUP_REQUIRES_UNBOUND_SOURCE';END IF;
 IF EXISTS(SELECT 1 FROM private.closure_executions_v5 WHERE state<>'CLOSED')
 OR EXISTS(SELECT 1 FROM private.retention_jobs WHERE status='CLAIMED' AND lease_until>clock_timestamp())
 OR EXISTS(SELECT 1 FROM private.retention_storage_actions WHERE state='DISPATCHED')
 THEN RAISE EXCEPTION 'R10_FOLLOWUP_ACTIVE_PRIVACY_WORK';END IF;
END $target$;
"""
SETTINGS = "SET LOCAL search_path=pg_catalog;\nSET LOCAL timezone='UTC';\nSET LOCAL lock_timeout='5s';\nSET LOCAL statement_timeout='120s';\n"
MEASURE = """jsonb_build_object('sourceDigest',private.closure_source_digest_v5(),
 'erasureDigest',private.closure_erasure_program_digest_v5(),'schemaDigest',private.closure_schema_digest_v5_139(),
 'exportProjectionDigest',private.data_export_projection_sha_v5(),'retentionAiSourceReady',private.retention_ai_source_ready(),
 'bindingsUnbound',private.retention_execution_binding() IS NULL AND private.data_export_policy_binding() IS NULL
 AND private.closure_binding_v5() IS NULL AND private.closure_erasure_binding_v5() IS NULL)"""


def build(archive=None):
    archive = Path(archive) if archive else ROOT/ARCHIVE
    raw_sql = pinned(archive/'isolated-candidate-application.sql', SQL_SHA)
    native = json.loads(pinned(archive/'candidate-object-provenance.json', PROVENANCE_SHA))
    qualification = json.loads(pinned(archive/'qualification.json', QUALIFICATION_SHA))
    if (qualification['status']!='ISOLATED_PROFILE_RETIRED_CANDIDATE_SQL_HTTP_AUTH_PASS'
        or qualification['sourceSha']!='637d43b4fbb452f6b3ddffd0ad7b1c1881df7a98'
        or qualification['sourceSqlSha256']!=SQL_SHA or qualification['captureSha256']!=native['input_capture_sha256']):
        raise ValueError('R10_FOLLOWUP_NATIVE795_QUALIFICATION_REQUIRED')
    ai = json.loads(pinned(HERE.parent/'ai-security-retention-20261213/manifest.json', AI_SHA))
    consent = json.loads(pinned(HERE.parent/'legal-consent-retention-20261213/component.json', CONSENT_SHA))
    ai_defs = pinned(HERE.parent/'ai-security-retention-20261213/definitions.sql', 'b502019bb417dc226f77a8412be290f2aa6025029c8c926893da082036e3d95f').decode()
    consent_defs = pinned(HERE.parent/'legal-consent-retention-20261213/definitions.sql', consent['files']['definitions.sql']).decode()
    for name, expected in consent['files'].items():
        pinned(HERE.parent/'legal-consent-retention-20261213'/name, expected)
    pre = json.loads(pinned(HERE/'preimage.json', PREIMAGE_SHA))
    delta = json.loads(pinned(HERE/'expected-catalog-delta.json', DELTA_SHA))
    if any(x['applicationSha256']!=SQL_SHA or x['aiManifestSha256']!=AI_SHA or x['consentComponentSha256']!=CONSENT_SHA for x in (pre,delta)):
        raise ValueError('R10_FOLLOWUP_EXPECTATION_SOURCE_MISMATCH')
    declarations = {x['name']:x for x in ai['changed']+consent['changed']+consent['added']}
    if len(declarations)!=11 or len(delta['functions'])!=11:
        raise ValueError('R10_FOLLOWUP_DECLARED_FOOTPRINT')
    before_map = {key(x):x for x in pre['functions']}
    after_map = copy.deepcopy(before_map)
    for item in delta['functions']:
        after = item['after']; name=after['schema']+'.'+after['name']; decl=declarations[name]
        if after['body_md5']!=(decl.get('afterBodyMd5') or decl['bodyMd5']):
            raise ValueError('R10_FOLLOWUP_BODY_MISMATCH:'+name)
        definition=item['afterDefinition']['definition']
        if md5(body(definition))!=after['body_md5'] or md5(definition)!=after['pinned_definition_md5']:
            raise ValueError('R10_FOLLOWUP_DEFINITION_MISMATCH:'+name)
        if item['before'] is not None:
            if before_map[key(after)]!=item['before'] or item['before']['body_md5']!=decl['beforeBodyMd5']:
                raise ValueError('R10_FOLLOWUP_PREIMAGE_MISMATCH:'+name)
        elif after['owner']!='postgres' or after['acl']!='{postgres=X/postgres}':
            raise ValueError('R10_FOLLOWUP_NEW_HELPER_PRIVILEGE')
        after_map[key(after)] = after
    if len(before_map)!=795 or len(after_map)!=797:
        raise ValueError('R10_FOLLOWUP_ROUTINE_COUNTS')
    before_rows = [before_map[k] for k in sorted(before_map)]
    after_rows = [after_map[k] for k in sorted(after_map)]
    fields = sorted(before_rows[0])
    if any(sorted(r)!=fields for r in before_rows+after_rows):
        raise ValueError('R10_FOLLOWUP_METADATA_FIELDS_CHANGED')

    def grid(rows):
        result=[]
        for row in rows:
            values=[]
            for field in fields:
                value=row[field]
                if field=='effective_access':
                    value=[[x['role'],x['execute'],x['schema_usage']] for x in sorted(value,key=lambda x:x['role'])]
                values.append(value)
            result.append(values)
        return result

    def encoded_grid(rows):
        # Lossless per-column dictionaries reduce repeated metadata in the MCP
        # payload. SQL reconstructs and compares all 24 fields, not a subset.
        columns = [[] for _ in fields]
        maps = [{} for _ in fields]
        encoded = []
        for row in grid(rows):
            indices = []
            for i, value in enumerate(row):
                stable = canonical(value)
                if stable not in maps[i]:
                    maps[i][stable] = len(columns[i])
                    columns[i].append(value)
                indices.append(maps[i][stable])
            encoded.append(indices)
        return {'columns': columns, 'rows': encoded}

    capture_source=(ROOT/'scripts/bootstrap/capture-metadata.sql').read_bytes().decode()
    start=capture_source.index('WITH app_namespaces')
    ending=') AS r01_bootstrap_metadata;'
    end=capture_source.index(ending,start)+len(ending)
    capture=capture_source[start:end]
    if capture.count(' AS r01_bootstrap_metadata;')!=1:
        raise ValueError('R10_FOLLOWUP_CAPTURE_TRANSFORM_UNKNOWN')
    capture=capture.replace(' AS r01_bootstrap_metadata;',' INTO actual;')
    access="(SELECT jsonb_agg(jsonb_build_array(x->'role',x->'execute',x->'schema_usage') ORDER BY x->>'role') FROM jsonb_array_elements(f->'effective_access') x)"
    grid_sql='SELECT jsonb_agg(jsonb_build_array('+','.join(access if field=='effective_access' else "f->"+q(field) for field in fields)+") ORDER BY f->>'schema',f->>'name',f->>'identity_arguments') INTO cohort FROM jsonb_array_elements(actual#>'{catalog_sections,function_inventory}') f WHERE f->>'schema' IN('public','private','rls_private');\n"
    relations=sorted(x['identity'] for x in native['sections']['application_relations']['objects'])
    selected=sorted(x['schema']+'.'+x['name'] for x in pre['relations'])

    def guard(rows, phase, store=False, unchanged=False):
        value=f'DO $catalog$ DECLARE actual jsonb;cohort jsonb;encoded jsonb;expected jsonb;BEGIN\n{capture}\n{grid_sql}'
        value+=f"encoded:={q(canonical(encoded_grid(rows)))}::jsonb;\n"
        value+="""SELECT jsonb_agg(decoded.value ORDER BY r.ordinal) INTO expected
 FROM jsonb_array_elements(encoded->'rows') WITH ORDINALITY r(value,ordinal)
 CROSS JOIN LATERAL(SELECT jsonb_agg(encoded->'columns'->(c.ordinal-1)::integer->(c.value#>>'{}')::integer ORDER BY c.ordinal) AS value
 FROM jsonb_array_elements(r.value) WITH ORDINALITY c(value,ordinal)) decoded;
"""
        value+=f"IF cohort IS DISTINCT FROM expected THEN RAISE EXCEPTION 'R10_FOLLOWUP_FULL_ROUTINE_METADATA_DRIFT' USING DETAIL={q(phase)};END IF;\n"
        value+=f"IF (SELECT jsonb_agg((x->>'schema')||'.'||(x->>'name') ORDER BY x->>'schema',x->>'name') FROM jsonb_array_elements(actual#>'{{catalog_sections,application_relations}}') x) IS DISTINCT FROM {q(canonical(relations))}::jsonb THEN RAISE EXCEPTION 'R10_FOLLOWUP_RELATION_INVENTORY_DRIFT';END IF;\n"
        if unchanged:
            value+="IF (actual->'catalog_sections')-'function_inventory' IS DISTINCT FROM (SELECT nonroutine FROM pg_temp.r10_followup_before) THEN RAISE EXCEPTION 'R10_FOLLOWUP_UNEXPECTED_CATALOG_CHANGE';END IF;\n"
        else:
            for section,expected in [('application_relations',pre['relations']),*pre['sections'].items()]:
                rowname='name' if section=='application_relations' else 'relation'
                order="x->>'schema',x->>'name'" if section=='application_relations' else "x->>'schema',x->>'relation',x->>'name'"
                expected=sorted(expected,key=lambda r:(r['schema'],r[rowname],r.get('name','')))
                extra=" AND x->>'kind'<>'n'" if section=='constraints' else ''
                value+=f"IF (SELECT coalesce(jsonb_agg(x ORDER BY {order}),'[]'::jsonb) FROM jsonb_array_elements(actual#>'{{catalog_sections,{section}}}') x WHERE (x->>'schema')||'.'||(x->>{q(rowname)})=ANY(ARRAY[{','.join(map(q,selected))}]){extra}) IS DISTINCT FROM {q(canonical(expected))}::jsonb THEN RAISE EXCEPTION 'R10_FOLLOWUP_RELATIONAL_PREIMAGE_DRIFT' USING DETAIL={q(section)};END IF;\n"
        if store:
            value+="CREATE TEMP TABLE r10_followup_before(nonroutine jsonb,seals jsonb) ON COMMIT DROP;\n"
            value+=f"INSERT INTO pg_temp.r10_followup_before VALUES((actual->'catalog_sections')-'function_inventory',{MEASURE});\n"
        return value+'END $catalog$;\n'

    definitions=consent_defs+'\n'+ai_defs
    rollback_definitions='\n\n'.join(item['beforeDefinition']['definition'].rstrip()+';' for item in sorted(delta['functions'],key=lambda x:x['identity']) if item['beforeDefinition'])+'\n'
    # Existing CREATE OR REPLACE preserves original owner/ACL. The whole-metadata
    # guards also verify them after both directions; no broad grants are used.
    drops="DROP FUNCTION private.retention_legal_consent_maintenance(integer);\nDROP FUNCTION private.retention_legal_consent_binding();\n"
    proof="""DO $proof$ DECLARE previous jsonb;current_seals jsonb;BEGIN
 SELECT seals INTO STRICT previous FROM pg_temp.r10_followup_before;
 current_seals:="""+MEASURE+""";
 IF current_seals->>'sourceDigest'=previous->>'sourceDigest'
 OR current_seals->>'erasureDigest'=previous->>'erasureDigest'
 OR current_seals->>'exportProjectionDigest' IS DISTINCT FROM previous->>'exportProjectionDigest'
 THEN RAISE EXCEPTION 'R10_FOLLOWUP_SEAL_SCOPE_MISMATCH';END IF;
END $proof$;
"""
    report=f"SELECT jsonb_build_object('scope','R10_RETENTION_FOLLOWUP','functionCount',797,'relationCount',170,'calendarYears',3,'calendarZone','UTC','securityDays',90,'hostedAttestationAdvanced',false)||{MEASURE} AS r10_retention_followup_readback;\n"
    files={
        'definitions.sql':definitions,
        'preflight.sql':'BEGIN READ ONLY;\n'+SETTINGS+TARGET+guard(before_rows,'PREIMAGE795')+'ROLLBACK;\n',
        'forward.review.sql':'BEGIN ISOLATION LEVEL READ COMMITTED;\n'+SETTINGS+TARGET+guard(before_rows,'PREIMAGE795',True)+definitions+'\n'+TARGET+guard(after_rows,'SUCCESSOR797',unchanged=True)+proof+report+'COMMIT;\n',
        'rollback.sql':'BEGIN ISOLATION LEVEL READ COMMITTED;\n'+SETTINGS+TARGET+guard(after_rows,'ROLLBACK_PREIMAGE797',True)+rollback_definitions+drops+TARGET+guard(before_rows,'RESTORED795',unchanged=True)+'COMMIT;\n',
        'readback.sql':'BEGIN READ ONLY;\n'+SETTINGS+TARGET+guard(after_rows,'SUCCESSOR797')+report+'ROLLBACK;\n',
    }
    require_reviewed_executable_bytes(files)
    for name,value in files.items():(HERE/name).write_bytes(value.encode())
    forward_bytes=len(files['forward.review.sql'].encode())
    payload_bytes=len(json.dumps({'project_id':'fvyqqudqvizjrxaflhex','name':'r10_retention_followup_20261213','query':files['forward.review.sql']},ensure_ascii=False).encode())
    if payload_bytes>=1_000_000:
        raise ValueError('R10_FOLLOWUP_TOOL_PAYLOAD_LIMIT')
    changed=[{'signature':item['after']['schema']+'.'+item['after']['name']+'('+','.join(a.strip().split(' ',1)[1] for a in item['after']['identity_arguments'].split(',') if a.strip())+')',
        'beforeBodyMd5':item['before']['body_md5'],'afterBodyMd5':item['after']['body_md5'],
        'beforeDefinition':item['beforeDefinition']['definition'],'afterDefinition':item['afterDefinition']['definition'],
        'owner':item['after']['owner'],'acl':item['after']['acl']} for item in delta['functions'] if item['before']]
    added=[{'signature':item['after']['schema']+'.'+item['after']['name']+'('+','.join(a.strip().split(' ',1)[1] for a in item['after']['identity_arguments'].split(',') if a.strip())+')',
        'bodyMd5':item['after']['body_md5'],'definition':item['afterDefinition']['definition'],'owner':item['after']['owner'],'acl':item['after']['acl']} for item in delta['functions'] if not item['before']]
    manifest={'schemaVersion':'USKOCI_R10_RETENTION_FOLLOWUP_V1','status':'SOURCE_CANDIDATE_NOT_APPLIED',
        'nativePreimage':{'runId':49173065999,'sourceSha':qualification['sourceSha'],'archive':str(ARCHIVE),
            'applicationSha256':SQL_SHA,'provenanceSha256':PROVENANCE_SHA,'qualificationSha256':QUALIFICATION_SHA},
        'components':{'aiManifestSha256':AI_SHA,'consentComponentSha256':CONSENT_SHA},
        'beforeFunctionCount':795,'afterFunctionCount':797,'relationCount':170,'changed':changed,'added':added,
        'all795RoutineMetadataPinned':True,'selectedRelationCount':len(selected),'noRelationalDdl':True,
        'sourceAttestationWritten':False,'policyWritten':False,'readinessAdvanced':False,'businessDataChangedByApply':False,
        'rollback':'Exact routine metadata/definitions/ACL restoration. No restoration of legitimately deleted retention data.',
        'forwardBytes':forward_bytes,'applyMigrationJsonBytes':payload_bytes,
        'files':{name:sha((HERE/name).read_bytes()) for name in [*files,'preimage.json','expected-catalog-delta.json','harvest.cjs','build.py','catalog-projector.cjs']},
        'captureSourceSha256':sha(capture_source.encode())}
    (HERE/'manifest.json').write_text(json.dumps(manifest,ensure_ascii=False,indent=2)+'\n')
    return manifest


if __name__=='__main__':
    parser=argparse.ArgumentParser();parser.add_argument('--archive',type=Path);args=parser.parse_args()
    manifest=build(args.archive)
    print(json.dumps({'changed':len(manifest['changed']),'added':len(manifest['added']),
        'forwardBytes':manifest['forwardBytes'],'applyMigrationJsonBytes':manifest['applyMigrationJsonBytes'],
        'manifestSha256':sha((HERE/'manifest.json').read_bytes())}))
