'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const { PGlite } = require('@electric-sql/pglite');

const root = path.resolve(__dirname, '..');
const candidate = fs.readFileSync(path.join(__dirname, 'sql/retire_candidate_evidence_20261210.candidate.sql'), 'utf8');
const prior = fs.readFileSync(path.join(root, 'supabase/migrations/20261129160424_provider_capacity_requester_projection.sql'), 'utf8');
const id = n => `00000000-0000-4000-8000-${String(n).padStart(12, '0')}`;
const R = id(1), OTHER = id(2), W = id(3), W2 = id(4), NEED = id(10);
const definition = (source, name) => {
  const match = source.match(new RegExp(`CREATE OR REPLACE FUNCTION public\\.${name}\\([\\s\\S]*?AS \\$function\\$[\\s\\S]*?\\$function\\$;`, 'i'));
  assert.ok(match, name);
  return match[0];
};
const names = ['rpc_list_need_candidates', 'rpc_list_need_candidates_page'];

test('candidate is source-only and contains complete guarded definitions', () => {
  assert.match(candidate, /SOURCE-ONLY CANDIDATE/);
  assert.ok(candidate.indexOf('CANDIDATE_EVIDENCE_SOURCE_ONLY') < candidate.indexOf('BEGIN;'));
  for (const name of names) {
    const body = definition(candidate, name);
    assert.match(body, /private\.safety_pair_blocked\(v_actor, r\.worker_account_id\)/);
    assert.doesNotMatch(body, /applicationEvidence|worker_tools|worker_vehicles|worker_team_capacity|snapshot_schema|app_profiles/);
    assert.match(body, /snap\.provider_capacity/);
    assert.match(body, /'coveredSlots'|'remainingSlots'/);
    assert.match(body, /'applicationPriceBasis'/);
  }
});

test('requester list and page omit old evidence while retaining offers and security', async () => {
  const db = new PGlite();
  try {
    await db.exec(`
      create role authenticated nologin; create role service_role nologin;
      create schema auth; create schema private;
      create function auth.uid() returns uuid language sql stable as $$select nullif(current_setting('request.uid',true),'')::uuid$$;
      create table public.needs(id uuid primary key, requester_account_id uuid, revision int, required_slots int, mode text, price_basis text);
      create table public.need_selections(need_id uuid, covered_slots int, status text);
      create table public.marketplace_responses(id uuid primary key, need_id uuid, worker_account_id uuid, worker_profile_id uuid,
        status text, current_version int, submitted_against_need_revision int, submitted_at timestamptz, created_at timestamptz);
      create table public.marketplace_response_versions(response_id uuid, version int, need_revision int, content_hash text,
        price_rsd int, price_basis text, covered_slots int, proposed_start_at timestamptz, proposed_end_at timestamptz, scope_note text);
      create table private.response_application_snapshots(response_id uuid, response_version int, snapshot_schema text, pricing_mode text,
        worker_team_capacity int, worker_skills text[], worker_tools text[], worker_licenses text[], worker_vehicles text[],
        provider_capacity text, provider_capacity_category_id uuid);
      create table public.agreements(selected_response_id uuid);
      create table private.account_blocks(blocker uuid, blocked uuid);
      create function private.safety_pair_blocked(a uuid,b uuid) returns boolean language sql stable as
        $$select exists(select 1 from private.account_blocks where (blocker=a and blocked=b) or (blocker=b and blocked=a))$$;
      create function private.need_candidate_states_v5(uuid) returns table(response_id uuid,candidate_state text) language sql as
        $$select id,'SELECTABLE'::text from public.marketplace_responses where need_id=$1$$;
      create function private.need_candidate_states_v5(uuid,uuid[]) returns table(response_id uuid,candidate_state text) language sql as
        $$select id,'SELECTABLE'::text from public.marketplace_responses where need_id=$1 and id=any($2)$$;
      create function public.rpc_get_public_profile(uuid) returns jsonb language sql as $$select jsonb_build_object('profileId',$1)$$;
      create function private.application_calendar_conflict_v1(uuid) returns boolean language sql as $$select false$$;
    `);
    for (const name of names) await db.exec(definition(prior, name));
    await db.exec(`revoke all on function public.rpc_list_need_candidates(uuid) from public;
      grant execute on function public.rpc_list_need_candidates(uuid) to authenticated,service_role;
      revoke all on function public.rpc_list_need_candidates_page(uuid,integer,timestamptz,uuid) from public;
      grant execute on function public.rpc_list_need_candidates_page(uuid,integer,timestamptz,uuid) to authenticated,service_role;`);
    await assert.rejects(db.exec(candidate), /CANDIDATE_EVIDENCE_SOURCE_ONLY/);
    const executable = candidate.replace(/^DO \$source_only\$[^\n]*\n/m, '');
    const [body, postimage] = executable.split('DO $postimage$');
    await db.exec(body + 'COMMIT;');
    const metadata = (await db.query(`select p.proname, md5(p.prosrc) hash, p.proacl::text acl,
      p.proconfig::text config, pg_get_userbyid(p.proowner) owner from pg_proc p
      where p.proname in ('rpc_list_need_candidates','rpc_list_need_candidates_page') order by p.proname`)).rows;
    assert.deepEqual(metadata.map(row => row.hash), ['610f77f8c8a3b67657f1cd6a9b207866','8311e0e2cefbde790bde3b0e5d360913'], JSON.stringify(metadata));
    await db.exec('DO $postimage$' + postimage.replace(/COMMIT;\s*$/, ''));
    await db.query("select set_config('request.uid',$1,false)", [R]);
    await db.query('insert into public.needs values ($1,$2,2,3,\'MY_PRICE\',\'HOURLY\')', [NEED,R]);
    for (const [n,worker] of [[30,W],[31,W2]]) {
      await db.query("insert into public.marketplace_responses values ($1,$2,$3,$4,'SUBMITTED',1,2,now(),now())",
        [id(n),NEED,worker,id(n+20)]);
      await db.query('insert into public.marketplace_response_versions values ($1,1,2,$2,1200,\'HOURLY\',2,null,null,\'Mogu u subotu\')',
        [id(n),'a'.repeat(64)]);
      await db.query("insert into private.response_application_snapshots values ($1,1,'APPLICATION_V1_SELF_DECLARED','MY_PRICE',12,array['Skill'],array['Alat'],array['Dozvola'],array['Kombi'],'PRIVATE',$2)",
        [id(n),id(90)]);
    }
    await db.query('insert into private.account_blocks values ($1,$2)', [R,W2]);
    const list = (await db.query('select public.rpc_list_need_candidates($1) value',[NEED])).rows[0].value;
    const page = (await db.query('select public.rpc_list_need_candidates_page($1,30,null,null) value',[NEED])).rows[0].value;
    assert.equal(list.length,1); assert.equal(page.items.length,1); assert.equal(page.counts.total,1);
    for (const row of [list[0],page.items[0]]) {
      assert.equal(Object.hasOwn(row,'applicationEvidence'),false);
      assert.equal(row.priceRsd,1200); assert.equal(row.applicationPriceBasis,'HOURLY');
      assert.equal(row.applicationPriceMode,'MY_PRICE');
      assert.equal(row.coveredSlots,2); assert.equal(row.remainingSlots,3);
      assert.equal(row.providerCapacity,'PRIVATE'); assert.equal(row.scopeNote,'Mogu u subotu');
      assert.equal(row.proposedStartAt,null); assert.equal(row.proposedEndAt,null);
      assert.equal(row.canSelect,true);
    }
    await db.query("select set_config('request.uid',$1,false)", [OTHER]);
    await assert.rejects(db.query('select public.rpc_list_need_candidates($1)',[NEED]),/NOT_REQUESTER/);
    await assert.rejects(db.query('select public.rpc_list_need_candidates_page($1,30,null,null)',[NEED]),/NOT_REQUESTER/);
    await db.query("select set_config('request.uid','',false)");
    await assert.rejects(db.query('select public.rpc_list_need_candidates($1)',[NEED]),/AUTH_REQUIRED/);
    await assert.rejects(db.query('select public.rpc_list_need_candidates_page($1,30,null,null)',[NEED]),/AUTH_REQUIRED/);
  } finally { await db.close(); }
});
