'use strict';
// Generate explicit full-function SQL from the immutable DEV catalog evidence.
// No live function body is edited with replace(pg_get_functiondef(...)).
const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');
const root = path.resolve(__dirname, '../..');
const catalog = path.join(root, 'supabase/schema/current');
const entries = require(path.join(catalog, 'manifest.json')).entries;
const output = path.join(__dirname, 'wi62_taxonomy_pending_retirement_20261210.candidate.sql');
const rollbackOutput = path.join(__dirname, 'wi62_taxonomy_pending_retirement_20261210.rollback.sql');
const names = [
  'closure_redaction_relations_v5', 'closure_redaction_scope_v5',
  'closure_redaction_patch_v5', 'closure_taxonomy_inventory_v1',
  'closure_taxonomy_patch_v1', 'closure_source_digest_v5',
  'closure_erasure_program_digest_v5',
];
const retired = ['taxonomy_pending_saved_event_v1', 'taxonomy_reconcile_pending_reviews_v1'];
const all = [...names, ...retired];
const byName = new Map(entries.filter(e => e.schema === 'private').map(e => [e.name, e]));
const original = new Map();
for (const name of all) {
  const entry = byName.get(name);
  if (!entry) throw new Error(`missing catalog entry: ${name}`);
  const sql = fs.readFileSync(path.join(catalog, entry.file), 'utf8').replace(/\r\n/g, '\n').trimEnd();
  const hash = crypto.createHash('md5').update(fs.readFileSync(path.join(catalog, entry.file))).digest('hex');
  if (hash !== entry.md5) throw new Error(`catalog hash mismatch: ${name}`);
  original.set(name, sql);
}
const one = (input, oldText, newText, label) => {
  const hits = input.split(oldText).length - 1;
  if (hits !== 1) throw new Error(`${label}: expected once, got ${hits}`);
  return input.replace(oldText, newText);
};
const relation = 'private.work_taxonomy_pending_reviews_v1';
const changed = new Map();
for (const name of names) {
  let sql = original.get(name);
  if (name === 'closure_taxonomy_inventory_v1') {
    const match = sql.match(/'((?:[^']|'')*)'::jsonb/);
    if (!match) throw new Error('taxonomy inventory JSON literal missing');
    const inventory = JSON.parse(match[1].replace(/''/g, "'"));
    if (inventory.filter(x => x.relation === relation).length !== 1) throw new Error('pending inventory entry not unique');
    const next = JSON.stringify(inventory.filter(x => x.relation !== relation)).replace(/'/g, "''");
    sql = one(sql, match[0], `'${next}'::jsonb`, name);
  } else if (name === 'closure_taxonomy_patch_v1') {
    sql = one(sql,
      " ELSIF r='private.work_taxonomy_pending_reviews_v1' THEN\n  p:=jsonb_build_object('resolution_state','SUPERSEDED','classification_state','REVIEW_REQUIRED');\n",
      '\n', name);
  } else {
    const token = `'${relation}',`;
    if (['closure_redaction_relations_v5', 'closure_redaction_scope_v5', 'closure_redaction_patch_v5'].includes(name)) {
      sql = one(sql, token, '', name);
    }
    if (name === 'closure_source_digest_v5' || name === 'closure_erasure_program_digest_v5') {
      sql = one(sql, "'private.taxonomy_reconcile_pending_reviews_v1(integer)',", '', name);
      sql = one(sql, "'private.taxonomy_pending_saved_event_v1()',", '', name);
      if (name === 'closure_source_digest_v5') sql = one(sql, 'having count(*)=147', 'having count(*)=145', name);
    }
  }
  if (sql.includes(relation) || sql.includes('private.taxonomy_pending_saved_event_v1()') || sql.includes('private.taxonomy_reconcile_pending_reviews_v1(integer)')) {
    throw new Error(`retired identity remains in ${name}`);
  }
  changed.set(name, sql);
}
const signatures = new Map([
  ['closure_redaction_relations_v5', 'private.closure_redaction_relations_v5()'],
  ['closure_redaction_scope_v5', 'private.closure_redaction_scope_v5(text)'],
  ['closure_redaction_patch_v5', 'private.closure_redaction_patch_v5(text,jsonb,uuid,uuid)'],
  ['closure_taxonomy_inventory_v1', 'private.closure_taxonomy_inventory_v1()'],
  ['closure_taxonomy_patch_v1', 'private.closure_taxonomy_patch_v1(text,jsonb,uuid,uuid)'],
  ['closure_source_digest_v5', 'private.closure_source_digest_v5()'],
  ['closure_erasure_program_digest_v5', 'private.closure_erasure_program_digest_v5()'],
  ['taxonomy_pending_saved_event_v1', 'private.taxonomy_pending_saved_event_v1()'],
  ['taxonomy_reconcile_pending_reviews_v1', 'private.taxonomy_reconcile_pending_reviews_v1(integer)'],
]);
const preflight = all.map(name => {
  const sig = signatures.get(name);
  return `  if to_regprocedure('${sig}') is null or md5(pg_get_functiondef('${sig}'::regprocedure)) <> '${byName.get(name).md5}' then raise exception 'WI62P_PREIMAGE_CHANGED: ${sig}'; end if;`;
}).join('\n');
const commonGuard = `  if to_regclass('private.work_taxonomy_pending_control_v1') is null or to_regclass('private.work_taxonomy_pending_reviews_v1') is null then raise exception 'WI62P_TABLE_MISSING'; end if;
  if current_user <> 'postgres' then raise exception 'WI62P_POSTGRES_OWNER_REQUIRED'; end if;
  if exists(select 1 from pg_class c where c.oid in ('private.work_taxonomy_pending_control_v1'::regclass,'private.work_taxonomy_pending_reviews_v1'::regclass)
    and (c.relowner::regrole::text <> 'postgres' or c.relacl::text is distinct from '{postgres=arwdDxtm/postgres}'
      or c.relrowsecurity is distinct from true or c.relforcerowsecurity is distinct from false))
  then raise exception 'WI62P_TABLE_ACL_OR_RLS_CHANGED'; end if;
  if exists(select 1 from pg_proc p where p.oid in (${all.map(name => `'${signatures.get(name)}'::regprocedure`).join(',')})
    and (p.proowner::regrole::text <> 'postgres' or p.proacl::text is distinct from '{postgres=X/postgres}'))
  then raise exception 'WI62P_FUNCTION_ACL_CHANGED'; end if;
  if (select count(*) from private.work_taxonomy_pending_reviews_v1) <> 0 then raise exception 'WI62P_LEDGER_NOT_EMPTY'; end if;
  if exists(select 1 from private.work_taxonomy_pending_control_v1 where enabled) then raise exception 'WI62P_CONTROL_ENABLED'; end if;
  if (select count(*) from pg_trigger where not tgisinternal and tgname in ('taxonomy_pending_need_save_v1','taxonomy_pending_worker_save_v1')) <> 2 then raise exception 'WI62P_SAVE_TRIGGERS_CHANGED'; end if;
  if (select count(*) from private.closure_dataset_catalog_v5 where '${relation}'=any(relations)) <> 1 then raise exception 'WI62P_DATASET_CATALOG_CHANGED'; end if;`;
const updateCatalog = `update private.closure_dataset_catalog_v5
set relations=array(select r from unnest(relations) with ordinality u(r,o) where r<>'${relation}' order by o)
where '${relation}'=any(relations);`;
const r10Closed = `private.data_export_policy_binding() is not null
    or private.closure_binding_v5() is not null
    or private.closure_erasure_binding_v5() is not null
    or private.retention_execution_binding() is not null
    or private.retention_ai_source_ready() is distinct from false`;
const sourceOnlyFence = `DO $source_only$ BEGIN RAISE EXCEPTION 'WI62P_SOURCE_ONLY'; END $source_only$;`;
const forward = `-- SOURCE-ONLY R10 closed-gate candidate. Full closure function definitions, no live-body text patch.
-- The R10 source certificate, policy and readiness pin are deliberately not modified.
-- Preflight enforces zero ledger rows, disabled control, exact DEV definitions and closed R10 gates.
-- No CASCADE. Final legal/source admission remains a separate R10 release decision.
${sourceOnlyFence}
begin;
do $preflight$ begin
${preflight}
${commonGuard}
  if ${r10Closed} then raise exception 'WI62P_R10_GATES_NOT_CLOSED'; end if;
end $preflight$;
drop trigger taxonomy_pending_need_save_v1 on private.ai_task_review_commands;
drop trigger taxonomy_pending_worker_save_v1 on private.worker_ai_saves;
${updateCatalog}
${names.map(name => changed.get(name) + ';').join('\n')}
drop function private.taxonomy_pending_saved_event_v1();
drop function private.taxonomy_reconcile_pending_reviews_v1(integer);
drop table private.work_taxonomy_pending_reviews_v1 restrict;
drop table private.work_taxonomy_pending_control_v1 restrict;
do $postflight$ begin
  if to_regclass('private.work_taxonomy_pending_reviews_v1') is not null or to_regclass('private.work_taxonomy_pending_control_v1') is not null then raise exception 'WI62P_RELATION_REMAINS'; end if;
  if to_regprocedure('private.taxonomy_pending_saved_event_v1()') is not null or to_regprocedure('private.taxonomy_reconcile_pending_reviews_v1(integer)') is not null then raise exception 'WI62P_FUNCTION_REMAINS'; end if;
  if '${relation}'=any(private.closure_redaction_relations_v5()) then raise exception 'WI62P_CLOSURE_RELATION_REMAINS'; end if;
  if private.closure_source_digest_v5() is null or private.closure_erasure_program_digest_v5() is null then raise exception 'WI62P_DIGEST_NULL'; end if;
  if ${r10Closed} then raise exception 'WI62P_R10_GATES_OPENED'; end if;
end $postflight$;
commit;
`;
const restoreTables = `create table private.work_taxonomy_pending_control_v1 (
  singleton boolean primary key default true check (singleton), enabled boolean not null default false
);
create table private.work_taxonomy_pending_reviews_v1 (
  id uuid primary key default gen_random_uuid(), owner_account_id uuid not null,
  request_key uuid not null, source_review_id uuid not null,
  purpose text not null check (purpose in ('WORKER_CAPABILITY','NEED_SERVICE')),
  classification_state text not null check (classification_state in ('PENDING_CLASSIFICATION','SERVICE_MODE_CONFIRMATION_REQUIRED','REVIEW_REQUIRED','CATALOG_UNAVAILABLE','STALE_CATALOG')),
  resolution_state text not null default 'OPEN' check (resolution_state in ('OPEN','RESOLVED','SUPERSEDED')),
  saved_at timestamptz not null, created_at timestamptz not null default statement_timestamp(),
  constraint work_taxonomy_pending_reviews__owner_account_id_request_key_key unique(owner_account_id,request_key)
);
alter table private.work_taxonomy_pending_control_v1 enable row level security;
alter table private.work_taxonomy_pending_reviews_v1 enable row level security;
create index work_taxonomy_pending_open_v1 on private.work_taxonomy_pending_reviews_v1(resolution_state,created_at);
create trigger closure_f01_immutable before update on private.work_taxonomy_pending_reviews_v1 for each row execute function private.closure_taxonomy_owner_immutable_v1('owner_account_id');
create trigger closure_f01_owned before insert or delete or update on private.work_taxonomy_pending_reviews_v1 for each row execute function private.closure_guard_owned_write('ACCOUNT','owner_account_id');
revoke all on private.work_taxonomy_pending_control_v1, private.work_taxonomy_pending_reviews_v1 from public, anon, authenticated, service_role;
grant all on private.work_taxonomy_pending_control_v1, private.work_taxonomy_pending_reviews_v1 to postgres;`;
const rollback = `-- Structure-only rollback. The forward preflight required zero pending rows, so none are lost.
-- R10 gates remain closed; no policy, certificate or readiness pin is changed.
${sourceOnlyFence}
begin;
do $preflight$ begin
  if ${r10Closed} then raise exception 'WI62P_ROLLBACK_R10_GATES_NOT_CLOSED'; end if;
  if to_regclass('private.work_taxonomy_pending_reviews_v1') is not null or to_regclass('private.work_taxonomy_pending_control_v1') is not null then raise exception 'WI62P_ROLLBACK_TABLE_PRESENT'; end if;
end $preflight$;
${restoreTables}
update private.closure_dataset_catalog_v5
set relations=relations[1:array_position(relations,'private.work_taxonomy_review_outbox_v1')]
  || array['${relation}']::text[]
  || relations[array_position(relations,'private.work_taxonomy_review_outbox_v1')+1:array_length(relations,1)]
where 'private.work_taxonomy_review_outbox_v1'=any(relations)
  and not '${relation}'=any(relations);
${all.map(name => original.get(name) + ';').join('\n')}
revoke all on function private.taxonomy_pending_saved_event_v1() from public, anon, authenticated, service_role;
grant execute on function private.taxonomy_pending_saved_event_v1() to postgres;
revoke all on function private.taxonomy_reconcile_pending_reviews_v1(integer) from public, anon, authenticated, service_role;
grant execute on function private.taxonomy_reconcile_pending_reviews_v1(integer) to postgres;
create trigger taxonomy_pending_need_save_v1 after insert or update of state on private.ai_task_review_commands for each row execute function private.taxonomy_pending_saved_event_v1();
create trigger taxonomy_pending_worker_save_v1 after insert on private.worker_ai_saves for each row execute function private.taxonomy_pending_saved_event_v1();
do $postflight$ begin
  if ${r10Closed} then raise exception 'WI62P_ROLLBACK_R10_GATES_OPENED'; end if;
  if private.closure_source_digest_v5() is null or private.closure_erasure_program_digest_v5() is null then raise exception 'WI62P_ROLLBACK_DIGEST_NULL'; end if;
end $postflight$;
commit;
`;
fs.writeFileSync(output, forward);
fs.writeFileSync(rollbackOutput, rollback);
console.log(`wrote ${path.basename(output)} and ${path.basename(rollbackOutput)}`);
