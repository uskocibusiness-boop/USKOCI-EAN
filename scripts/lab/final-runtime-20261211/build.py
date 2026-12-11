#!/usr/bin/env python3
"""Compose accepted source inventory and the current export validator; never bind readiness.

Requires pglast 7.x. All execution is offline. Native scripts preserve the original
retention predicate and every legal/source-binding row. The synthetic policy probe
has an outer ROLLBACK and never creates acceptance records.
"""
from pathlib import Path
import hashlib
import json
import re
from pglast import ast, parse_sql, split
from pglast.enums import AlterTableType
from pglast.stream import RawStream

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
PREIMAGE_SHA = 'b1d48bd7972188243a16189d8296bd15b5edc66158389598d4370a2f21a34179'
TARGET = 'fvyqqudqvizjrxaflhex'
SOURCE_PATHS = [
 'scripts/lab/account-integral-20261211/forward.sql',
 'scripts/lab/auth-integral-20261211/core.sql',
 'scripts/lab/matching-integral-20261211/reference.sql',
 'scripts/lab/matching-integral-20261211/definitions.sql',
 'scripts/lab/group-media-20261211/forward.sql',
]
digest = lambda b: hashlib.sha256(b).hexdigest()
md5 = lambda b: hashlib.md5(b.encode()).hexdigest()
literal = lambda s: "'" + s.replace("'", "''") + "'"
pre_bytes = (HERE/'lab-preimage.json').read_bytes()
assert digest(pre_bytes) == PREIMAGE_SHA, 'Independent LAB preimage pin changed'
pre = json.loads(pre_bytes)
assert pre['project'] == TARGET
byname = {f['signature']: f for f in pre['functions']}

def function_node(sql):
 n = parse_sql(sql)[0].stmt
 assert isinstance(n, ast.CreateFunctionStmt)
 return n

def signature(node):
 # Account-integral was authored under public search_path and uses this table
 # composite without a schema. Digest routines run under pg_catalog only.
 # Preserve that exact type identity independently of the caller search_path.
 schema_types={'notification_preferences':'public.notification_preferences'}
 args = [schema_types.get(RawStream()(p.argType),RawStream()(p.argType))
         for p in node.parameters or () if str(p.mode) not in ('o','t')]
 return '.'.join(x.sval for x in node.funcname) + '(' + ','.join(args) + ')'

def canonical(sig):
 return signature(function_node('CREATE FUNCTION ' + sig + ' RETURNS void LANGUAGE sql AS $$SELECT$$'))

def function_body(sql):
 n = function_node(sql)
 return next(o.arg[0].sval for o in n.options if o.defname == 'as')

def functions(sql):
 out = []
 for statement in split(sql):
  n = parse_sql(statement)[0].stmt
  if isinstance(n, ast.CreateFunctionStmt):
   out.append((signature(n), statement))
 return out

required = {}
inputs = {}
for path in SOURCE_PATHS:
 content = (ROOT/path).read_bytes(); inputs[path] = digest(content)
 for sig, statement in functions(content.decode()):
  assert sig not in required, 'Unexpected overlapping ownership: ' + sig
  required[sig] = {'signature': sig, 'sourceMd5': md5(function_body(statement)), 'source': path}

# Old inventories remain in place. Explicitly require every new/changed routine
# in this accepted cohort: missing producers or changed ACL/security invalidate
# the composed digest. This is inventory, never a success or acceptance seal.
source_sig = 'private.closure_source_digest_v5()'
erasure_sig = 'private.closure_erasure_program_digest_v5()'
binding_sig = 'private.data_export_policy_binding()'
source = byname[source_sig]['definition']
match = re.search(r'from unnest\(array\[([\s\S]*?)\]\) signature', source)
assert match
old = re.findall(r"'([^']+)'", match.group(1))
assert len(old) == 141 and len(set(map(canonical, old))) == 141
new = sorted(set(required) - set(map(canonical, old)))
source = source[:match.end(1)] + ',\n ' + ',\n '.join(map(literal, new)) + source[match.end(1):]
assert source.count('having count(*)=141') == 1
source = source.replace('having count(*)=141', 'having count(*)=' + str(141 + len(new)))

erasure = byname[erasure_sig]['definition']
match = re.search(r'with extra_required as \(select signature,to_regprocedure\(signature\) oid from unnest\(array\[([\s\S]*?)\]::text\[\]\) signature\)', erasure)
assert match
old_extra = re.findall(r"'([^']+)'", match.group(1))
extra = sorted(set(required) - set(map(canonical, old_extra)))
erasure = erasure[:match.end(1)] + ',\n  ' + ',\n  '.join(map(literal, extra)) + '\n ' + erasure[match.end(1):]

binding = byname[binding_sig]['definition']
needle = "if jsonb_typeof(m->'datasets') is distinct from 'array' or jsonb_array_length(m->'datasets')<>81 then return null; end if;"
assert binding.count(needle) == 1
binding = binding.replace(needle, """-- The catalog has changed through reviewed retirement, pin and group-media
 -- work. Exactly one explicit policy decision is required for every current
 -- key; an obsolete fixed count must not reject a complete current policy.
 if jsonb_typeof(m->'datasets') is distinct from 'array'
 or jsonb_typeof(private.data_export_dataset_catalog()) is distinct from 'array'
 or jsonb_array_length(private.data_export_dataset_catalog())<1
 or jsonb_array_length(m->'datasets')<>jsonb_array_length(private.data_export_dataset_catalog())
 or jsonb_array_length(private.data_export_dataset_catalog())<>(select count(distinct x->>'key') from jsonb_array_elements(private.data_export_dataset_catalog()) x)
 then return null; end if;""")
needle = "'ownAgreementVoice','ownSupportEvidence') and not('bytesIncluded'=any(fields))"
assert binding.count(needle) == 1
binding = binding.replace(needle, "'ownAgreementVoice','ownSupportEvidence','ownGroupMedia') and not('bytesIncluded'=any(fields))")
changes = {source_sig: source, erasure_sig: erasure, binding_sig: binding}
original_definitions='\n'.join(byname[s]['definition'].rstrip().removesuffix(';')+';' for s in changes)
(HERE/'definitions.sql').write_text('\n\n'.join(s.rstrip().removesuffix(';')+';' for s in changes.values())+'\n')
(HERE/'export-validator.sql').write_text(binding.rstrip().removesuffix(';')+';\n')

pins = [{**{k:f[k] for k in ('signature','sourceMd5','owner','acl')}, 'signature': canonical(f['signature'])}
        for f in pre['functions'] if f['signature'] in changes or f['signature']=='private.retention_ai_source_ready()']
required_list = sorted(required.values(), key=lambda x:x['signature'])
post = [{**p, 'sourceMd5': md5(function_body(changes[p['signature']])) if p['signature'] in changes else p['sourceMd5']} for p in pins]

def function_guard(items, label):
 return """DO $functions$ BEGIN
 IF EXISTS(SELECT 1 FROM jsonb_array_elements("""+literal(json.dumps(items,separators=(',',':')))+"""::jsonb) e
 LEFT JOIN pg_proc p ON p.oid=to_regprocedure(e->>'signature')
 WHERE p.oid IS NULL OR md5(p.prosrc) IS DISTINCT FROM e->>'sourceMd5'
 OR pg_get_userbyid(p.proowner) IS DISTINCT FROM coalesce(e->>'owner','postgres')
 OR (e?'acl' AND p.proacl::text IS DISTINCT FROM e->>'acl')) THEN
 RAISE EXCEPTION '"""+label+"""'; END IF;
END $functions$;
"""

target = """DO $target$ BEGIN
 IF current_user<>'postgres' OR current_database()<>'postgres'
 OR (SELECT count(*) FROM uskoci_lab.environment_marker)<>1
 OR NOT EXISTS(SELECT 1 FROM uskoci_lab.environment_marker WHERE project_ref='fvyqqudqvizjrxaflhex'
 AND purpose='ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION') THEN RAISE EXCEPTION 'FINAL_RUNTIME_WRONG_TARGET'; END IF;
 IF EXISTS(SELECT 1 FROM auth.users) OR EXISTS(SELECT 1 FROM storage.objects) OR EXISTS(SELECT 1 FROM net.http_request_queue)
 OR EXISTS(SELECT 1 FROM private.legal_document_versions WHERE is_active)
 OR EXISTS(SELECT 1 FROM private.retention_policy_sets) OR EXISTS(SELECT 1 FROM private.closure_erasure_source_v5)
 OR private.retention_ai_source_ready() IS TRUE OR private.closure_binding_v5() IS NOT NULL
 OR private.closure_erasure_binding_v5() IS NOT NULL OR private.data_export_policy_binding() IS NOT NULL
 OR private.retention_execution_binding() IS NOT NULL THEN RAISE EXCEPTION 'FINAL_RUNTIME_REQUIRES_EMPTY_UNBOUND_LAB'; END IF;
END $target$;
"""
header = "-- Generated offline by final-runtime-20261211/build.py. LAB only; no legal/source seal activation.\nBEGIN;\nSET LOCAL search_path=pg_catalog,public;\nSET LOCAL lock_timeout='5s';\nSET LOCAL statement_timeout='120s';\n"
preflight = target + function_guard(pins, 'FINAL_RUNTIME_PREIMAGE_DRIFT') + function_guard(required_list, 'FINAL_RUNTIME_COHORT_NOT_INSTALLED')
postcheck = function_guard(post, 'FINAL_RUNTIME_POSTIMAGE_DRIFT')
postcheck += """DO $digests$ BEGIN
 IF private.closure_source_digest_v5() IS NULL OR private.closure_erasure_program_digest_v5() IS NULL
 THEN RAISE EXCEPTION 'FINAL_RUNTIME_REQUIRED_PRODUCER_NOT_RESOLVED';END IF;
END $digests$;
"""
for filename, sql in {
 'preflight.sql': header+preflight+"SELECT 'FINAL_RUNTIME_PREFLIGHT_READY' AS result;\nROLLBACK;\n",
 'forward.sql': header+preflight+(HERE/'definitions.sql').read_text()+postcheck+target+"COMMIT;\n",
 'rollback.sql': header+target+postcheck+original_definitions+function_guard(pins,'FINAL_RUNTIME_ROLLBACK_DRIFT')+target+"COMMIT;\n",
 'readback.sql': header.replace('BEGIN;','BEGIN READ ONLY;')+target+postcheck+function_guard(required_list,'FINAL_RUNTIME_COHORT_NOT_INSTALLED')+"""SELECT jsonb_build_object('status','FINAL_RUNTIME_INVENTORY_AND_EXPORT_VALIDATOR_INSTALLED',
 'source',private.closure_source_digest_v5(),'erasure',private.closure_erasure_program_digest_v5(),'schema',private.closure_schema_digest_v5_139(),
 'projection',private.data_export_projection_sha_v5(),'catalogCount',jsonb_array_length(private.data_export_dataset_catalog()),
 'retentionReady',private.retention_ai_source_ready(),'exportBinding',private.data_export_policy_binding(),'erasureBinding',private.closure_erasure_binding_v5(),
 'activeLegal',(SELECT count(*) FROM private.legal_document_versions WHERE is_active),'policies',(SELECT count(*) FROM private.retention_policy_sets),
 'sourceBindings',(SELECT count(*) FROM private.closure_erasure_source_v5),'qualification','INVENTORY_AND_VALIDATOR_ONLY_NOT_ERASURE_CERTIFICATION') AS readback;\nCOMMIT;\n""",
}.items():
 parse_sql(sql); (HERE/filename).write_text(sql)

# Evaluate existing readiness conjuncts independently, without executing a
# modified predicate or replacing its approved historical source literal.
ready = byname['private.retention_ai_source_ready()']['definition']
expression = parse_sql(function_body(ready))[0].stmt.targetList[0].val
assert isinstance(expression, ast.BoolExpr) and str(expression.boolop)=='0'
checks = list(expression.args)
labels = ['base_relations','no_inheritance','conversation_columns','message_columns','pin_pending_columns','pin_result_columns','incoming_conversation_fks',
 'cascade_fk_shapes','no_incoming_message_fk','trigger_body_event_pins','trigger_options','closure_helper_pins','source_seal']
assert len(checks)==len(labels), (len(checks),len(labels))
check_values = ',\n'.join(literal(label)+',('+RawStream()(node)+')' for label,node in zip(labels,checks))
readiness = "BEGIN READ ONLY;\nSET LOCAL search_path=pg_catalog;\nSELECT jsonb_build_object('ready',private.retention_ai_source_ready(),'predicates',jsonb_build_object(\n"+check_values+"\n),'activeLegal',(SELECT count(*) FROM private.legal_document_versions WHERE is_active),'policies',(SELECT count(*) FROM private.retention_policy_sets)) AS readiness;\nROLLBACK;\n"
parse_sql(readiness); (HERE/'readiness-predicates.sql').write_text(readiness)

# Full source for local validator tests; only table shapes and exact catalog
# functions are required. No hosted source is overwritten by these fixtures.
baseline = (ROOT/'scripts/lab/checkpoint-20261211/current-application.sql').read_text()
table_names = {'legal_document_versions','retention_data_classes','retention_policy_rules','retention_policy_sets'}
tables = [];constraints=[]
for s in split(baseline):
 n=parse_sql(s)[0].stmt
 if isinstance(n,ast.CreateStmt) and n.relation.schemaname=='private' and n.relation.relname in table_names: tables.append(s+';')
 if isinstance(n,ast.AlterTableStmt) and n.relation.schemaname=='private' and n.relation.relname in table_names:
  if all(c.subtype==AlterTableType.AT_AddConstraint for c in n.cmds): constraints.append(s+';')
assert len(tables)==4
catalog_pre=json.loads((HERE/'catalog-preimage.json').read_text())
catalog_order=['private.closure_taxonomy_inventory_v1()', 'private.closure_taxonomy_scope_v1(text)', 'private.closure_taxonomy_export_catalog_v1()']
catalog_by_name={f['signature']:f for f in catalog_pre['functions']}
catalogs=[catalog_by_name[s]['definition'].rstrip().removesuffix(';')+';' for s in catalog_order]
group_functions=dict(functions((ROOT/'scripts/lab/group-media-20261211/forward.sql').read_text()))
catalogs.append(group_functions['private.data_export_dataset_catalog()']+';')
(HERE/'validator-fixture.sql').write_text('\n\n'.join(tables+constraints+catalogs)+'\n')

native_body = HERE/'behavioral-probe.sql'
if native_body.exists():
 # Group producer/export/erasure-scope behavior is run under this exact composed
 # inventory. All business, legal and policy fixtures stay inside ROLLBACK.
 group_probe=(ROOT/'scripts/lab/group-media-20261211/behavioral-probe.sql').read_text()
 sql=header+preflight+(HERE/'definitions.sql').read_text()+postcheck+original_definitions+function_guard(pins,'FINAL_RUNTIME_ROLLBACK_DRIFT')+target+(HERE/'definitions.sql').read_text()+postcheck+"SAVEPOINT final_fixture;\n"+group_probe+'\n'+(HERE/'policy-probe.sql').read_text()+'\n'+native_body.read_text()+"\nROLLBACK TO SAVEPOINT final_fixture;\n"+target+postcheck+"ROLLBACK;\n"
 parse_sql(sql);(HERE/'native-rollback-probe.sql').write_text(sql)

manifest={'projectRef':TARGET,'status':'SOURCE_READY_NATIVE_PROBE_PENDING_NO_R10_GO',
 'capturedAt':pre['observedAt'],'basePreimageSha256':PREIMAGE_SHA,'inputs':inputs,
 'changedFunctions':[p for p in post if p['signature'] in changes],
 'preservedFunctions':[p for p in post if p['signature'] not in changes],
 'cohortFunctions':required_list,'outerSourceCount':141+len(new),
 'newRequiredSignatures':extra,'legalActivation':False,'readinessPredicateChanged':False,
 'freshSchemaRoute':'Existing bootstrap/capture-metadata.sql and bootstrap/generate.py after final native cohort; never replay LAB cleanup.',
 'files':{p.name:{'bytes':p.stat().st_size,'sha256':digest(p.read_bytes())} for p in sorted(HERE.iterdir())
          if p.suffix in('.sql','.py','.json') and p.name not in ('manifest.json','native-execution.json','local-verification.json')},
 'boundaries':['Synthetic policy/registry rows are transaction-only tests, never legal approval or user acceptance.',
               'No ready literal, source certificate, effective retention period or legal document is installed.',
               'Native Storage bytes/Auth deletion and complete erasure lifecycle remain separate qualification.']}
(HERE/'manifest.json').write_text(json.dumps(manifest,ensure_ascii=False,indent=2)+'\n')
print(json.dumps({'changedFunctions':len(changes),'cohortFunctions':len(required),'outerSourceCount':141+len(new),'newErasureRequired':len(extra)}))
