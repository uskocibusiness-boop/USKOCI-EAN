#!/usr/bin/env python3
"""Build the O-10 candidate from the exact qualified 771 preimage. Never executes SQL."""
from pathlib import Path
import hashlib
import json
import re

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
preimage = json.loads((HERE / 'preimage.json').read_text())
source_bytes = (ROOT / preimage['source']).read_bytes()
source = source_bytes.decode('utf-8')
assert hashlib.sha256(source_bytes).hexdigest() == preimage['source_sha256'], '771_SOURCE_DRIFT'
before = {x['name']: x['definition'] for x in preimage['functions']}
after = {}

def replace(value, old, new):
    assert value.count(old) == 1, (old, value.count(old))
    return value.replace(old, new)

def write(name, value):
    (HERE / name).write_text(value.rstrip() + '\n')

def body(value):
    return value.split('AS $function$', 1)[1].rsplit('$function$;', 1)[0]

def signature(value):
    head = value.split('\n RETURNS', 1)[0]
    name, args = head.removeprefix('CREATE OR REPLACE FUNCTION ').split('(', 1)
    return name + '(' + ','.join(re.sub(r' DEFAULT .*', '', x.strip()).split(' ', 1)[1]
        for x in args.removesuffix(')').split(',') if x.strip()) + ')'

# Children first; task last. Static predicates are code, never provider/user input.
relations = []
def relation(name, predicate):
    relations.append({'relation': name, 'predicate': predicate})
relation('public.notification_push_attempts', 't.delivery_id in(select id from public.notification_deliveries where event_id=any($6))')
relation('public.notification_deliveries', 't.event_id=any($6)')
relation('public.user_activity_events', 't.id=any($6)')
relation('private.preselection_qa_commands', "t.result->>'questionId'=any($5::text[])")
for name in ['qa_ai_commands','preselection_qa_materiality_decisions','preselection_qa_policy_decisions']:
    relation('private.'+name, 't.need_id=$1')
relation('private.preselection_qa_answer_versions', 't.question_id=any($5)')
relation('private.preselection_qa_questions', 't.need_id=$1')
for name in ['response_revision_resolution_commands','response_decline_commands','response_withdraw_commands','response_submit_commands','response_application_snapshots']:
    relation('private.'+name, 't.response_id=any($4)')
relation('public.marketplace_response_versions', 't.response_id=any($4)')
relation('public.marketplace_responses', 't.need_id=$1')
relation('public.opportunity_deliveries', 't.need_id=$1')
relation('private.dispatch_publication_members_v1', 't.need_id=$1')
relation('private.dispatch_publications_v1', 't.need_id=$1')
relation('private.dispatch_schedule', 't.need_id=$1')
relation('public.dispatch_rounds', 't.need_id=$1')
for name in ['remaining_search_close_commands','need_publish_commands','need_publication_decisions','need_edit_commands','need_revision_events','need_draft_save_commands']:
    relation('private.'+name, 't.need_id=$1')
relation('private.ai_task_review_commands', 't.need_id=$1')
relation('private.ai_task_review_pre_evaluations', 't.review_id=any($3)')
for name in ['work_taxonomy_need_bindings_v1','work_taxonomy_need_skills','work_taxonomy_need_snapshots']:
    relation('private.'+name, 't.need_id=$1')
for name in ['work_taxonomy_review_batches_v1','work_taxonomy_admissions_v1']:
    relation('private.'+name, "t.source_review_id=any($3) and t.purpose='NEED_SERVICE'")
for name in ['ai_need_open_commands','ai_need_turn_commands','classification_turn_hints','work_taxonomy_gemini_turn_hints_v1','ai_confirmed_pin_pending','ai_confirmed_pin_results']:
    relation('private.'+name, 't.conversation_id=any($2)')
relation('private.ai_task_reviews', 't.id=any($3)')
for name in ['ai_messages','ai_action_proposals','ai_structured_facts']:
    relation('public.'+name, 't.conversation_id=any($2)')
relation('public.ai_conversations', 't.id=any($2)')
relation('private.dispatch_match_facts_v1', '(t.need_id=$1 and t.source_kind in(13,14)) or (t.source_kind=7 and t.entity_key=any($7))')
relation('private.geo_privacy_20261121_preimage', 't.need_id=$1')
for name in ['need_sensitive','need_geography','need_requirement_details']:
    relation('public.'+name, 't.need_id=$1')
relation('public.needs', 't.id=$1')
write('relation-inventory.json', json.dumps(relations, indent=2))
inventory = """CREATE OR REPLACE FUNCTION private.retention_task_relations()
 RETURNS jsonb LANGUAGE sql IMMUTABLE SECURITY DEFINER SET search_path TO 'pg_catalog'
AS $function$ SELECT '%s'::jsonb; $function$;
""" % json.dumps(relations, separators=(',', ':')).replace("'", "''")
new = inventory + '\n' + (HERE / 'new-functions.sql').read_bytes().decode('utf-8')
for m in re.finditer(r'CREATE OR REPLACE FUNCTION ([\w.]+)\([\s\S]*?AS \$function\$[\s\S]*?\$function\$;', new):
    after[m[1]] = m[0]

name = 'private.guard_need_write'
value = before[name]
value = replace(value, "  if (tg_op='INSERT' and", """  -- The clock records the server-observed final transition. User input, schedule
  -- dates and mutable updated_at never backdate eligibility. Existing terminal
  -- rows start conservatively at the first observed/backfill timestamp.
  if tg_op='INSERT' then new.retention_terminal_at:=null;
  elsif old.status in('COMPLETED','CANCELLED','EXPIRED','ARCHIVED') then
    new.retention_terminal_at:=coalesce(old.retention_terminal_at,clock_timestamp());
  elsif new.status in('COMPLETED','CANCELLED','EXPIRED','ARCHIVED') then new.retention_terminal_at:=clock_timestamp();
  else new.retention_terminal_at:=null;end if;

  if (tg_op='INSERT' and""")
value = value.replace("array['urgent','updated_at']", "array['urgent','updated_at','retention_terminal_at']")
after[name] = value

name = 'private.retention_execution_binding'
value = before[name]
value = replace(value, " if m-ARRAY['schemaVersion'", " if (m-'taskRetention')-ARRAY['schemaVersion'")
value = replace(value, " if (m->>'retentionSeconds')::numeric>2147483647 then return null;end if;", """ if (m->>'retentionSeconds')::numeric>2147483647 then return null;end if;
 -- Opt-in is part of the existing signed legal binding; absent retains the old AI-only contract.
 if m?'taskRetention' and m->'taskRetention' is distinct from
  '{"schemaVersion":1,"dataset":"NEED_TERMINAL_NO_AGREEMENT","action":"DELETE","trigger":"OBSERVED_TERMINAL_WITHOUT_AGREEMENT","retentionSeconds":2592000}'::jsonb
 then return null;end if;
 if m?'taskRetention' and not exists(select 1 from private.retention_data_classes d
  join private.retention_policy_rules r on r.data_class=d.code and r.policy_id=p.id where d.code='NEED_PUBLIC' and d.active and d.required)
 then return null;end if;""")
value = replace(value, "'retentionSeconds',m->'retentionSeconds',", "'retentionSeconds',m->'retentionSeconds','taskRetentionSeconds',m#>'{taskRetention,retentionSeconds}',")
after[name] = value

name = 'private.claim_retention_job'
value = before[name]
value = replace(value, " now_at:=clock_timestamp();\n if scan.abandoned_at", """ -- Alternate datasets using the existing scope cursor; a sustained task or AI
 -- backlog cannot prevent the other approved dataset from receiving a turn.
 if scan.last_dataset<>'NEED_TERMINAL_NO_AGREEMENT' then
   v:=private.claim_retention_task(p_account_id,b);if v->>'kind'='CLAIMED' then return v;end if;
 end if;
 now_at:=clock_timestamp();
 if scan.abandoned_at""")
value = replace(value, "   return jsonb_build_object('kind','CLAIMED'", "   update private.retention_scan_cursors set last_dataset='AI_ABANDONED_UNBOUND' where scope_id=scope;\n   return jsonb_build_object('kind','CLAIMED'")
value = replace(value, " return jsonb_build_object('kind','NONE');\nend $function$;", """ if scan.last_dataset='NEED_TERMINAL_NO_AGREEMENT' then
   v:=private.claim_retention_task(p_account_id,b);if v->>'kind'='CLAIMED' then return v;end if;
 end if;
 return jsonb_build_object('kind','NONE');
end $function$;""")
after[name] = value

name = 'private.execute_retention_job'
after[name] = replace(before[name], ' perform 1 from public.ai_conversations where id=j.conversation_id for update;',
    " if j.dataset='NEED_TERMINAL_NO_AGREEMENT' then return private.execute_retention_task(j);end if;\n perform 1 from public.ai_conversations where id=j.conversation_id for update;")

name = 'private.reject_need_publication_decision_mutation'
after[name] = replace(before[name], "  raise exception 'PUBLICATION_DECISION_IMMUTABLE'", """  -- This exception is DELETE-only, targets one claimed task, and exists only
  -- inside the actual executor transaction. No public GUC or account-closure
  -- certificate grants ordinary retention authority.
  if tg_op='DELETE' and exists(select 1 from private.retention_jobs j
    where j.need_id=old.need_id and j.dataset='NEED_TERMINAL_NO_AGREEMENT' and j.status='CLAIMED'
    and j.execution_backend_pid=pg_backend_pid() and j.execution_transaction_id=txid_current()
    and j.lease_until>clock_timestamp() and j.due_at<=clock_timestamp()) then return old;end if;
  raise exception 'PUBLICATION_DECISION_IMMUTABLE'""")

name = 'private.retention_maintenance'
value = before[name].replace('deferred integer:=0;', 'deferred integer:=0;tasks integer:=0;')
value = value.replace("'deletedConversations',deleted,", "'deletedConversations',deleted,'deletedTasks',tasks,")
value = replace(value, "if r->>'status'='SUCCEEDED' then deleted:=deleted+1;else deferred:=deferred+1;end if;", "if r->>'status'='SUCCEEDED' then if j->>'dataset'='NEED_TERMINAL_NO_AGREEMENT' then tasks:=tasks+1;else deleted:=deleted+1;end if;else deferred:=deferred+1;end if;")
after[name] = value

name = 'public.rpc_get_retention_execution_status'
# Existing fields continue to describe the AI adapter for the strict client
# decoder. The task adapter is a separately named additive capability.
value = before[name]
value = replace(value, "'unsupportedDataClasses',unsupported,'storageCleanup','NOT_APPLICABLE');", """'unsupportedDataClasses',unsupported,'storageCleanup','NOT_APPLICABLE')
  ||jsonb_build_object('taskRetention',jsonb_build_object('dataset','NEED_TERMINAL_NO_AGREEMENT','retentionSeconds',2592000,
   'ready',coalesce(ready and b->'taskRetentionSeconds'='2592000'::jsonb,false),'mediaSupported',false,
   'storageCleanup','TASK_MEDIA_NOT_YET_SUPPORTED'));""")
after[name] = value

# The existing closure/export owners must cover the additive columns too. A
# global cursor can still name an already deleted task; its existing retention
# job is then the authoritative ownership witness until account closure removes
# that job. Clear only this account's dataset cursor, preserving a peer's cursor.
name = 'private.closure_redaction_patch_v5'
value = before[name]
start = value.index(" if r='private.retention_scan_cursors' then\n")
end = value.index(" if r='private.ai_task_review_pre_evaluations' then\n", start)
value = value[:start] + """ if r='private.retention_scan_cursors' then
  if t->>'scope_id'=a::text then return jsonb_build_object('operation','DELETE','patch','{}'::jsonb);end if;
  if t->>'scope_id'='00000000-0000-0000-0000-000000000000' then
   p:='{}'::jsonb;
   if exists(select 1 from public.ai_conversations c where c.id=(t->>'conversation_id')::uuid and c.account_id=a) then
    p:=p||jsonb_build_object('abandoned_at',null,'conversation_id',null);end if;
   if exists(select 1 from public.needs n where n.id=(t->>'need_id')::uuid and n.requester_account_id=a)
    or exists(select 1 from private.retention_jobs j where j.need_id=(t->>'need_id')::uuid and j.account_id=a) then
    p:=p||jsonb_build_object('terminal_at',null,'need_id',null);end if;
   if p<>'{}'::jsonb then return jsonb_build_object('operation','UPDATE','patch',p);end if;
  end if;
  return null;
 end if;
""" + value[end:]
after[name] = value

name = 'private.closure_redaction_scope_v5'
after[name] = replace(before[name],
 "when r='private.retention_scan_cursors' then '(t.scope_id=$1 or (t.scope_id=''00000000-0000-0000-0000-000000000000''::uuid and t.conversation_id in(select id from public.ai_conversations where account_id=$1)))'",
 "when r='private.retention_scan_cursors' then '(t.scope_id=$1 or (t.scope_id=''00000000-0000-0000-0000-000000000000''::uuid and (t.conversation_id in(select id from public.ai_conversations where account_id=$1) or t.need_id in(select id from public.needs where requester_account_id=$1) or t.need_id in(select need_id from private.retention_jobs where account_id=$1 and need_id is not null))))'")

name = 'private.data_export_snapshot'
value = replace(before[name], "'requiredSlots',t.required_slots) as value from public.needs",
 "'requiredSlots',t.required_slots,'retentionTerminalAt',t.retention_terminal_at) as value from public.needs")
value = replace(value, "'ownRetentionCursor',jsonb_build_object('abandonedAt',t.abandoned_at,'conversationId',t.conversation_id)",
 "'ownRetentionCursor',jsonb_build_object('abandonedAt',t.abandoned_at,'conversationId',t.conversation_id,'terminalAt',t.terminal_at,'needId',t.need_id,'lastDataset',t.last_dataset)")
after[name] = value

name = 'private.data_export_dataset_catalog'
value = replace(before[name],
 '"key":"needs","fields":["countryCode","description","endsAt","executionMode","id","requiredSlots","revision","startsAt","status","timezone","title"]',
 '"key":"needs","fields":["countryCode","description","endsAt","executionMode","id","requiredSlots","retentionTerminalAt","revision","startsAt","status","timezone","title"]')
value = replace(value, '"key":"ownRetentionCursor","fields":["abandonedAt","conversationId"]',
 '"key":"ownRetentionCursor","fields":["abandonedAt","conversationId","terminalAt","needId","lastDataset"]')
after[name] = value

# Change the existing source inventories, never the readiness digest literal.
tracked = sorted(signature(v) for k,v in after.items())
name = 'private.closure_source_digest_v5'
value = before[name]
existing = re.findall(r"'((?:public|private)\.[^']+\))'", value)
normalize = lambda x: re.sub(r'\s+', '', x)
added = [x for x in tracked if normalize(x) not in {normalize(y) for y in existing}]
value = replace(value, ' from unnest(array[', ' from unnest(array[' + ''.join("'%s'," % x for x in added))
count = re.search(r'having count\(\*\)=(\d+)', value)
assert count
value = value[:count.start(1)] + str(int(count[1])+len(added)) + value[count.end(1):]
after[name] = value
name = 'private.closure_erasure_program_digest_v5'
value = before[name]
existing = re.findall(r"'((?:public|private)\.[^']+\))'", value)
added = [x for x in tracked if normalize(x) not in {normalize(y) for y in existing}]
value = replace(value, 'with extra_required as (select signature,to_regprocedure(signature) oid from unnest(array[\n',
 'with extra_required as (select signature,to_regprocedure(signature) oid from unnest(array[\n' + ''.join(" '%s',\n" % x for x in added))
after[name] = value

schema = """ALTER TABLE public.needs ADD COLUMN retention_terminal_at timestamptz;
ALTER TABLE private.retention_jobs
 ALTER COLUMN conversation_id DROP NOT NULL,
 ADD COLUMN need_id uuid UNIQUE,
 ADD COLUMN execution_backend_pid integer,
 ADD COLUMN execution_transaction_id bigint,
 DROP CONSTRAINT retention_jobs_dataset_check,
 ADD CONSTRAINT retention_jobs_dataset_check CHECK(
  (dataset='AI_ABANDONED_UNBOUND' AND conversation_id IS NOT NULL AND need_id IS NULL)
  OR(dataset='NEED_TERMINAL_NO_AGREEMENT' AND conversation_id IS NULL AND need_id IS NOT NULL)),
 ADD CONSTRAINT retention_jobs_execution_check CHECK((execution_backend_pid IS NULL)=(execution_transaction_id IS NULL)
  AND (execution_backend_pid IS NULL OR(dataset='NEED_TERMINAL_NO_AGREEMENT' AND status='CLAIMED')));
ALTER TABLE private.retention_scan_cursors
 ADD COLUMN terminal_at timestamptz,
 ADD COLUMN need_id uuid,
 ADD COLUMN last_dataset text NOT NULL DEFAULT 'AI_ABANDONED_UNBOUND',
 ADD CONSTRAINT retention_scan_task_check CHECK((terminal_at IS NULL)=(need_id IS NULL)),
 ADD CONSTRAINT retention_scan_dataset_check CHECK(last_dataset IN('AI_ABANDONED_UNBOUND','NEED_TERMINAL_NO_AGREEMENT'));
CREATE INDEX needs_retention_terminal_idx ON public.needs(retention_terminal_at,id)
 WHERE status IN('CANCELLED','EXPIRED') AND retention_terminal_at IS NOT NULL;
CREATE INDEX needs_retention_owner_terminal_idx ON public.needs(requester_account_id,retention_terminal_at,id)
 WHERE status IN('CANCELLED','EXPIRED') AND retention_terminal_at IS NOT NULL;
"""
write('schema.sql', schema)
definitions = '\n\n'.join(after.values()) + '\n\n'
for name,value in after.items():
    if name not in before:
        definitions += 'ALTER FUNCTION %s OWNER TO postgres;\nREVOKE ALL ON FUNCTION %s FROM PUBLIC,anon,authenticated,service_role;\n' % (signature(value),signature(value))
write('definitions.sql', definitions)
write('backfill.sql', """-- Conservative server observation only. Never backdate from a mutable lifecycle field.
UPDATE public.needs SET retention_terminal_at=clock_timestamp()
 WHERE status IN('COMPLETED','CANCELLED','EXPIRED','ARCHIVED') AND retention_terminal_at IS NULL
 AND NOT private.closure_account_restricted(requester_account_id);""")

pins = []
for f in preimage['functions']:
    pins.append("('%s','%s','%s','%s')" % (signature(f['definition']),f['body_md5'],f['acl'],f['identity_arguments']))
preflight = """DO $o10_preflight$ BEGIN
 IF current_user<>'postgres' OR current_database()<>'postgres'
 OR (SELECT count(*) FROM uskoci_lab.environment_marker)<>1
 OR NOT EXISTS(SELECT 1 FROM uskoci_lab.environment_marker WHERE project_ref='fvyqqudqvizjrxaflhex' AND purpose='ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION')
 THEN RAISE EXCEPTION 'O10_WRONG_TARGET';END IF;
 IF private.retention_ai_source_ready() IS DISTINCT FROM false THEN RAISE EXCEPTION 'O10_AUTHORITY_OR_READINESS_CHANGED';END IF;
 IF (SELECT count(*) FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace WHERE n.nspname IN('private','public','rls_private') AND NOT EXISTS
 (SELECT 1 FROM pg_depend d WHERE d.classid='pg_proc'::regclass AND d.objid=p.oid AND d.deptype='e'))<>771 THEN RAISE EXCEPTION 'O10_REQUIRES_QUALIFIED_771';END IF;
 IF EXISTS(SELECT 1 FROM (VALUES %s) expected(signature,body_md5,acl,args)
 LEFT JOIN pg_proc p ON p.oid=to_regprocedure(expected.signature)
 WHERE p.oid IS NULL OR md5(p.prosrc)<>expected.body_md5 OR p.proowner<>'postgres'::regrole
 OR p.proconfig IS DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
 OR NOT p.prosecdef OR p.proacl::text IS DISTINCT FROM expected.acl
 OR pg_get_function_identity_arguments(p.oid) IS DISTINCT FROM expected.args) THEN RAISE EXCEPTION 'O10_ROUTINE_PREIMAGE_CHANGED';END IF;
 IF EXISTS(SELECT 1 FROM private.retention_jobs WHERE status='CLAIMED' AND lease_until>clock_timestamp()) THEN RAISE EXCEPTION 'O10_ACTIVE_RETENTION_LEASE';END IF;
 IF EXISTS(SELECT 1 FROM private.retention_policy_sets WHERE retention_execution IS NOT NULL) THEN RAISE EXCEPTION 'O10_REQUIRES_INACTIVE_POLICY';END IF;
 IF EXISTS(SELECT 1 FROM pg_attribute WHERE attrelid='public.needs'::regclass AND attname='retention_terminal_at' AND NOT attisdropped) THEN RAISE EXCEPTION 'O10_ALREADY_PRESENT';END IF;
END $o10_preflight$;
""" % ','.join(pins)
# Native source digests include runtime identity. A reviewed hosted readback must
# be supplied after SQL006/WI70; the disposable CI seals are evidence, not an
# admission for a different database. Absence produces a deliberately closed
# apply artifact while keeping schema/definitions available for isolated proof.
hosted_path = HERE/'hosted-preimage.json'
if hosted_path.exists():
    hosted=json.loads(hosted_path.read_text())
    assert hosted['projectRef']=='fvyqqudqvizjrxaflhex' and hosted['routineCount']==771
    assert hosted['retentionAiSourceReady'] is False and hosted['bindingsUnbound'] is True
    for key in ('schemaDigest','sourceDigest','erasureDigest'):
        assert re.fullmatch('[a-f0-9]{64}',hosted[key])
    native_guard=" IF private.closure_schema_digest_v5_139() IS DISTINCT FROM '"+hosted['schemaDigest']+"'\n OR private.closure_source_digest_v5() IS DISTINCT FROM '"+hosted['sourceDigest']+"'\n OR private.closure_erasure_program_digest_v5() IS DISTINCT FROM '"+hosted['erasureDigest']+"' THEN RAISE EXCEPTION 'O10_FULL_SOURCE_PREIMAGE_CHANGED';END IF;\n"
else:
    native_guard=" RAISE EXCEPTION 'O10_HOSTED_771_PREIMAGE_NOT_CAPTURED';\n"
preflight=preflight.replace(" IF EXISTS(SELECT 1 FROM private.retention_jobs",native_guard+" IF EXISTS(SELECT 1 FROM private.retention_jobs",1)
write('preflight.sql', preflight)
postimage_pins = ','.join("('%s','%s')" % (signature(value), hashlib.md5(body(value).encode()).hexdigest()) for value in after.values())
postimage_guard = """IF EXISTS(SELECT 1 FROM (VALUES %s) expected(signature,body_md5)
 LEFT JOIN pg_proc p ON p.oid=to_regprocedure(expected.signature)
 WHERE p.oid IS NULL OR md5(p.prosrc)<>expected.body_md5 OR p.proowner<>'postgres'::regrole
 OR NOT p.prosecdef OR p.proconfig IS DISTINCT FROM ARRAY['search_path=pg_catalog']::text[])
 THEN RAISE EXCEPTION 'O10_POSTIMAGE_CHANGED';END IF;
""" % postimage_pins
postflight = """DO $o10_postflight$ BEGIN
""" + postimage_guard + """ IF private.retention_ai_source_ready() IS DISTINCT FROM false OR private.retention_execution_binding() IS NOT NULL THEN RAISE EXCEPTION 'O10_READINESS_ADVANCED';END IF;
 IF EXISTS(SELECT 1 FROM private.retention_jobs WHERE execution_backend_pid IS NOT NULL OR execution_transaction_id IS NOT NULL) THEN RAISE EXCEPTION 'O10_EXECUTION_MARKER_LEAK';END IF;
END $o10_postflight$;
"""
write('forward.sql', "BEGIN;\nSET LOCAL lock_timeout='5s';\nSET LOCAL statement_timeout='120s';\nSET LOCAL search_path=pg_catalog;\n" + preflight + schema + definitions + (HERE/'backfill.sql').read_text() + postflight + 'COMMIT;')
rollback = """BEGIN;
SET LOCAL lock_timeout='5s'; SET LOCAL statement_timeout='120s'; SET LOCAL search_path=pg_catalog;
DO $o10_rollback$ BEGIN
""" + postimage_guard + """
 IF EXISTS(SELECT 1 FROM private.retention_jobs WHERE need_id IS NOT NULL)
 OR EXISTS(SELECT 1 FROM private.retention_policy_sets WHERE retention_execution?'taskRetention') THEN RAISE EXCEPTION 'O10_ROLLBACK_HAS_TASK_STATE';END IF;
 IF private.retention_ai_source_ready() IS DISTINCT FROM false THEN RAISE EXCEPTION 'O10_ROLLBACK_READINESS_CHANGED';END IF;
END $o10_rollback$;
""" + '\n'.join(before.values()) + '\n'
for name,value in reversed(list(after.items())):
    if name not in before:
        rollback += 'DROP FUNCTION %s;\n' % signature(value)
rollback += """DROP INDEX public.needs_retention_terminal_idx; DROP INDEX public.needs_retention_owner_terminal_idx;
ALTER TABLE public.needs DROP COLUMN retention_terminal_at;
ALTER TABLE private.retention_jobs DROP CONSTRAINT retention_jobs_dataset_check, DROP CONSTRAINT retention_jobs_execution_check,
 DROP COLUMN need_id, DROP COLUMN execution_backend_pid, DROP COLUMN execution_transaction_id,
 ALTER COLUMN conversation_id SET NOT NULL,
 ADD CONSTRAINT retention_jobs_dataset_check CHECK(dataset='AI_ABANDONED_UNBOUND');
ALTER TABLE private.retention_scan_cursors DROP COLUMN terminal_at,DROP COLUMN need_id,DROP COLUMN last_dataset;
COMMIT;
"""
write('rollback.sql', rollback)
write('manifest.json', json.dumps({'schema':'O10_TASK_RETENTION_CANDIDATE_V1','preimageRun':49140327354,
 'preimageSqlSha256':preimage['source_sha256'],'modifiedFunctions':sorted(before),'newFunctions':sorted(set(after)-set(before)),
 'relations':len(relations),'readinessAdvanced':False,'hostedApplied':False,'hostedPreimageCaptured':hosted_path.exists(),
 'files':{name:hashlib.sha256((HERE/name).read_bytes()).hexdigest() for name in
 ['preimage.json','new-functions.sql','relation-inventory.json','schema.sql','definitions.sql','backfill.sql','preflight.sql','forward.sql','rollback.sql']}},indent=2))
print(json.dumps({'status':'SOURCE_BUILT','relations':len(relations),'modifiedFunctions':len(before),'newFunctions':len(after)-len(before)}))
