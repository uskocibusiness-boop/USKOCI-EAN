'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const { readFileSync } = require('node:fs');
const { join } = require('node:path');
const { PGlite } = require('@electric-sql/pglite');

const root = join(__dirname, '..');
const candidate = readFileSync(join(__dirname, 'sql/match_score_retirement_20261210.candidate.sql'), 'utf8');
const rollback = readFileSync(join(__dirname, 'sql/match_score_retirement_20261210.rollback.sql'), 'utf8');
const currentDetail = readFileSync(join(root, 'supabase/schema/current/private.match_detail_without_calendar__05670453b0d508e9.sql'), 'utf8');
const currentDispatch = readFileSync(join(root, 'supabase/schema/current/private.dispatch_next_wave__ac15645af224f91d.sql'), 'utf8');
const sourceFence = "DO $source_only$ BEGIN RAISE EXCEPTION 'MATCH_SCORE_RETIREMENT_SOURCE_ONLY_R10_REBASELINE_REQUIRED'; END $source_only$;";
const rollbackFence = "DO $source_only$ BEGIN RAISE EXCEPTION 'MATCH_SCORE_RETIREMENT_ROLLBACK_SOURCE_ONLY_R10_REBASELINE_REQUIRED'; END $source_only$;";
assert.equal(candidate.split(sourceFence).length,2);
assert.equal(rollback.split(rollbackFence).length,2);
const calendar = readFileSync(join(root, 'supabase/schema/current/private.match_detail_for_calendar_interval__a7540ffc5bad2e38.sql'), 'utf8');
const detail = readFileSync(join(root, 'supabase/schema/current/private.match_detail__09da690b8179782a.sql'), 'utf8');
const candidates = readFileSync(join(root, 'supabase/schema/current/private.dispatch_candidates_v2__f1bd00c24a69d86c.sql'), 'utf8');
const notificationCopy = readFileSync(join(__dirname, 'sql/notification_copy_direct_20261210.candidate.sql'), 'utf8');
const emitEvent = notificationCopy.match(/CREATE OR REPLACE FUNCTION private\.emit_event[\s\S]*?\$function\$;/)?.[0];
assert.ok(emitEvent);
const id = n => `00000000-0000-4000-8000-${String(n).padStart(12, '0')}`;
const need = id(1), requester = id(2), allowedAccount = id(3), blockedAccount = id(4);
const allowedProfile = id(13), blockedProfile = id(14);

test('retired score has no remaining candidate calculation or notification dependency while stored values survive', () => {
  assert.doesNotMatch(candidate, /^\s*(?:ALTER TABLE|DROP COLUMN)\b/im);
  assert.match(candidate, /MATCH_SCORE_DEFAULT_PREIMAGE_DRIFT/);
  assert.match(rollback, /MATCH_SCORE_DETAIL_POSTIMAGE_DRIFT/);
  assert.doesNotMatch(candidate, /account_reputation|rating_worker|exposure|NEWCOMER_FAIRNESS|\bscoreComponents\b|'score'/);
  assert.match(candidate, /for c in select \* from private\.dispatch_candidates_v2\(n\.id, lim\) loop/);
  assert.match(candidate, /on conflict do nothing/);
  assert.match(candidate, /if found then\s*inserted := inserted \+ 1/);
  assert.match(candidate, /ACCOUNT_BLOCKED/);
});

test('manual submit, selection and candidate state consume the calendar detail admission', () => {
  const source = name => readFileSync(join(root, `supabase/schema/current/${name}`), 'utf8');
  for (const name of [
    'public.rpc_submit_response_with_scope_v2__3111338e9e558ef3.sql',
    'public.rpc_select_response__d61a019e4e9457fc.sql',
    'private.need_candidate_states_v5__777b521f9ef715ab.sql',
  ]) {
    const sql = source(name);
    assert.match(sql, /private\.match_detail_for_calendar_interval\(/, name);
    assert.match(sql, /->>'responseAllowed'/, name);
  }
  assert.match(calendar, /result:=private\.match_detail_without_calendar\(nid,pid\)/);
  const guard = source('private.safety_guard_interaction_write__1e8cfc0d5fb2fe63.sql');
  assert.match(guard, /tg_table_name='marketplace_responses'[\s\S]*?private\.safety_assert_pair\(new\.worker_account_id,other\)/);
  const structure = JSON.parse(readFileSync(join(root, 'supabase/schema/current/r10-digest-structure-preimage-20261211.json'), 'utf8'));
  assert.ok(structure.triggerState.some(t => t[0] === 'public.marketplace_responses'
    && t[1] === 'pre_v3_safety_response' && t[2] === 'O'));
});

test('manual admission, calendar safety and real wave writer survive score retirement', async () => {
  const db = new PGlite();
  try {
    await db.exec(`
      create schema private; create schema extensions;
      create table public.needs(id uuid primary key, requester_account_id uuid, starts_at timestamptz,
        ends_at timestamptz, published_at timestamptz, task_timezone text, schedule_kind text,
        execution_location_mode text, verified_identity_required boolean default false,
        status text, remaining_search_closed_at timestamptz, required_slots integer, revision integer, title text,
        approx_geog text);
      create table public.app_profiles(id uuid primary key, account_id uuid, kind text, profile_status text,
        rating_worker numeric);
      create table public.worker_match_preferences(worker_profile_id uuid primary key, timezone text,
        proactive_notifications boolean, approximate_geog text);
      create table private.taxonomy_confirmed_worker_modes_v1(worker_account_id uuid,active boolean,category_id uuid);
      create table public.opportunity_deliveries(worker_account_id uuid, worker_profile_id uuid, need_id uuid,
        need_revision integer, dispatch_round_id uuid, match_score numeric(6,2) not null default 0,
        score_components jsonb not null default '{}'::jsonb, reason_codes text[] not null,
        status text, expires_at timestamptz, created_at timestamptz default now(),
        unique(worker_account_id,need_id,need_revision));
      create table public.need_selections(need_id uuid,status text,covered_slots integer);
      create table public.dispatch_rounds(id uuid default gen_random_uuid(),need_id uuid,need_revision integer,
        round_no integer,urgency text,batch_size integer,target_responses integer,candidate_limit_used integer,
        budget_source text,status text,deadline_at timestamptz,stop_reason text);
      create table private.marketplace_config(key text primary key,value jsonb);
      insert into private.marketplace_config values('match_v1_dispatch','{"validMinutes":60,"workerNotifyPerTransaction":50}');
      create table public.notification_preferences(user_id uuid,role_context text,in_app_enabled boolean,
        push_enabled boolean,opportunities_enabled boolean,responses_enabled boolean,dogovor_enabled boolean,
        execution_enabled boolean,recovery_enabled boolean,account_enabled boolean,quiet_hours_enabled boolean);
      create table public.user_activity_events(id uuid primary key default gen_random_uuid(),
        recipient_user_id uuid,recipient_role text,event_type text,entity_type text,entity_id uuid,
        entity_version integer,urgency text,payload jsonb,dedupe_key text unique);
      create table public.notification_deliveries(event_id uuid,recipient_user_id uuid,recipient_role text,
        channel text,priority text,state text,suppression_reason text,title text,body text,
        dedupe_key text unique,expires_at timestamptz);
      create function private.worker_need_fit_v1(nid uuid,pid uuid,first_refusal boolean)
        returns jsonb language sql stable as $$
        select jsonb_build_object('matches', p.account_id <> '${blockedAccount}'::uuid,
          'service',true,'area',true,'timeTier',2,'distanceKm',null,'effectiveRadiusKm',null,
          'matchingExecutionScopes','["ON_SITE"]'::jsonb,'matchingScope','ON_SITE',
          'hard',case when p.account_id='${blockedAccount}'::uuid then '["ACCOUNT_BLOCKED"]'::jsonb else '[]'::jsonb end)
        from public.app_profiles p where p.id=pid$$;
      create function private.accounts_same_world(uuid,uuid) returns boolean language sql stable as $$select true$$;
      create function private.identity_admitted(uuid) returns boolean language sql stable as $$select true$$;
      create function private.account_reputation(uuid) returns jsonb language sql stable as $$select '{}'::jsonb$$;
      create function private.worker_calendar_conflict(uuid,timestamptz,timestamptz,uuid)
        returns boolean language sql stable as $$select current_setting('fixture.calendar',true)='blocked'$$;
      create function public.need_time_open_v1(text,timestamptz,timestamptz,timestamptz,text,timestamptz)
        returns boolean language sql stable as $$select true$$;
      create function private.taxonomy_need_scope_admitted_v2(uuid,text)
        returns boolean language sql stable as $$select true$$;
      create function private.need_service_path_categories_v1(uuid)
        returns uuid[] language sql stable as $$select null::uuid[]$$;
      create function private.worker_saved_areas_v1(uuid)
        returns jsonb language sql stable as $$select '[]'::jsonb$$;
      create function private.dispatch_cheap_candidate_admitted(uuid,uuid)
        returns boolean language sql stable as $$select true$$;
      create function extensions.st_dwithin(text,text,numeric)
        returns boolean language sql stable as $$select true$$;
      create function private.category_of_event(text) returns text language sql immutable
        as $$select 'opportunities'::text$$;
      create function private.push_preference_suppression_v1(uuid,text,text,timestamptz)
        returns text language sql stable as $$select 'PUSH_OFF'::text$$;
    `);
    await db.exec(emitEvent);
    await db.exec(currentDetail + ';');
    await db.exec(currentDispatch + ';');
    await db.exec(`revoke all on function private.match_detail_without_calendar(uuid,uuid) from public;
      revoke all on function private.dispatch_next_wave(uuid) from public;`);
    await db.query(`insert into public.needs(id,requester_account_id,execution_location_mode,status,required_slots,revision,title)
      values($1,$2,'STATIONARY','PUBLISHED',1,1,'Pomoć')`, [need,requester]);
    await db.query(`insert into public.app_profiles(id,account_id,kind,profile_status)
      values($1,$2,'WORKER','ACTIVE'),($3,$4,'WORKER','ACTIVE')`,
      [allowedProfile,allowedAccount,blockedProfile,blockedAccount]);
    await db.query(`insert into public.opportunity_deliveries
      (worker_account_id,worker_profile_id,need_id,need_revision,match_score,score_components,reason_codes,status)
      values($1,$2,$3,1,42.25,'{"legacy":42}'::jsonb,'{}'::text[],'READY')`,
      [id(99),id(199),id(91)]);
    await db.exec("select set_config('fixture.calendar','open',false)");
    const match = async profile => (await db.query('select private.match_detail_without_calendar($1,$2) v',[need,profile])).rows[0].v;
    const currentBlocked = await match(blockedProfile);
    assert.equal(currentBlocked.responseAllowed,true, 'current snapshot omits ACCOUNT_BLOCKED from manual admission');
    assert.equal(currentBlocked.dispatchEligible,false, 'the shared fit still blocks dispatch');
    assert.deepEqual(currentBlocked.hardBlockers,[]);
    await db.exec(candidate.replace(sourceFence,''));
    await db.exec(calendar + ';');
    await db.exec(detail + ';');
    await db.exec(candidates + ';');
    assert.deepEqual((await db.query(`select column_name from information_schema.columns
      where table_schema='public' and table_name='opportunity_deliveries' and column_name in ('match_score','score_components')
      order by column_name`)).rows, [{column_name:'match_score'},{column_name:'score_components'}]);
    assert.deepEqual((await db.query(`select match_score,score_components from public.opportunity_deliveries
      where need_id=$1`,[id(91)])).rows,[{match_score:'42.25',score_components:{legacy:42}}]);
    const allowed = await match(allowedProfile);
    assert.equal(allowed.responseAllowed, true);
    assert.equal(allowed.dispatchEligible, true);
    assert.deepEqual(allowed.reasonCodes,['SERVICE_MATCH','SCHEDULE_MATCH','START_PROXIMITY_MATCH']);
    assert.equal(Object.hasOwn(allowed,'score'),false);
    assert.equal(Object.hasOwn(allowed,'scoreComponents'),false);
    const blocked = await match(blockedProfile);
    assert.equal(blocked.responseAllowed,false);
    assert.equal(blocked.dispatchEligible,false);
    assert.deepEqual(blocked.hardBlockers,['ACCOUNT_BLOCKED']);
    assert.deepEqual((await db.query('select uid from private.dispatch_candidates_v2($1,50)',[need])).rows,
      [{uid:allowedAccount}]);
    await db.exec("select set_config('fixture.calendar','blocked',false)");
    const calendarBlocked = (await db.query('select private.match_detail_for_calendar_interval($1,$2,now(),now()+interval \'1 hour\') v',[need,allowedProfile])).rows[0].v;
    assert.equal(calendarBlocked.responseAllowed,false);
    assert.deepEqual(calendarBlocked.hardBlockers,['CALENDAR_CONFLICT']);
    await db.exec("select set_config('fixture.calendar','open',false)");
    const wave = async () => (await db.query('select private.dispatch_next_wave($1) v',[need])).rows[0].v;
    assert.equal((await wave()).inserted,1);
    assert.deepEqual((await db.query('select worker_account_id from public.opportunity_deliveries where need_id=$1',[need])).rows,[{worker_account_id:allowedAccount}]);
    assert.deepEqual((await db.query('select match_score,score_components from public.opportunity_deliveries where need_id=$1',[need])).rows,
      [{match_score:'0.00',score_components:{}}]);
    assert.deepEqual((await db.query('select recipient_user_id,channel,state,title,body from public.notification_deliveries order by channel')).rows,[
      {recipient_user_id:allowedAccount,channel:'IN_APP',state:'CREATED',title:'Pojavio se novi zadatak za Vas',body:'Pomoć'},
      {recipient_user_id:allowedAccount,channel:'PUSH',state:'SUPPRESSED',title:'Pojavio se novi zadatak za Vas',body:'Pomoć'},
    ]);
    assert.equal((await db.query('select count(*)::int n from public.user_activity_events')).rows[0].n,1);
    assert.equal((await wave()).inserted,0);
    assert.equal((await db.query('select count(*)::int n from public.opportunity_deliveries')).rows[0].n,2);
    await assert.rejects(db.exec(rollback), /MATCH_SCORE_RETIREMENT_ROLLBACK_SOURCE_ONLY_R10_REBASELINE_REQUIRED/);
    await db.exec(rollback.replace(rollbackFence,''));
    const restored = await match(allowedProfile);
    assert.equal(Object.hasOwn(restored,'score'),true);
    assert.equal(Object.hasOwn(restored,'scoreComponents'),true);
    assert.deepEqual((await db.query(`select match_score,score_components from public.opportunity_deliveries
      where need_id=$1`,[id(91)])).rows,[{match_score:'42.25',score_components:{legacy:42}}]);
    await assert.rejects(db.exec(candidate), /MATCH_SCORE_RETIREMENT_SOURCE_ONLY_R10_REBASELINE_REQUIRED/);
    await db.exec('alter table public.opportunity_deliveries alter column match_score set default 1');
    await assert.rejects(db.exec(candidate.replace(sourceFence,'')), /MATCH_SCORE_DEFAULT_PREIMAGE_DRIFT/);
    await db.exec('rollback;');
    assert.equal(Object.hasOwn(await match(allowedProfile),'score'),true,
      'a failed preflight leaves the captured function active');
  } finally { await db.close(); }
});
