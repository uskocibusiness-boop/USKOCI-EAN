-- Synthetic load data for the lab (Dopuna 7 t.10-11, Dopuna 8 t.6). Never run against DEV or PROD.
-- psql -v users=10000 -f scripts/lab/load/seed.sql   (idempotent per run: wipes the previous synthetic set first)
-- Every synthetic account email ends in @load.uskoci.invalid; nothing here copies a real person.
-- Shape per registered user U: 60 % also work (WORKER profile, 1-5 services from the real catalog, a point in Serbia),
-- tasks 0.4·U (25 % open, rest history), 3 applications per open task, Dogovori 0.1·U with 6 messages each,
-- 8 activity events per user. Triggers are bypassed only for the bulk insert (session_replication_role=replica);
-- every row has the shape the real writers produce, and the scenarios then run the real functions.
\set ON_ERROR_STOP on
\if :{?users}
\else
\set users 1000
\endif
begin;
set local session_replication_role = replica;
set local synchronous_commit = off;

-- 0. Remove an earlier synthetic set (cascade order: children first).
create temp table old_ids on commit drop as select id from auth.users where email like '%@load.uskoci.invalid';
delete from public.agreement_messages where sender_account_id in (select id from old_ids);
delete from public.notification_deliveries where recipient_user_id in (select id from old_ids);
delete from public.user_activity_events where recipient_user_id in (select id from old_ids);
delete from public.opportunity_deliveries where worker_account_id in (select id from old_ids);
-- With the triggers off (replica) the cascades of needs do not run, and the synthetic ids repeat between seeds: every table that
-- hangs on a need or a Dogovor is cleared here explicitly, or an old completion marker or grant would follow the new task.
delete from public.access_grants where agreement_id in (select id from public.agreements where requester_account_id in (select id from old_ids));
delete from public.dispatch_rounds where need_id in (select id from public.needs where requester_account_id in (select id from old_ids));
delete from public.need_requirement_details where need_id in (select id from public.needs where requester_account_id in (select id from old_ids));
delete from public.agreement_execution where agreement_id in (select id from public.agreements where requester_account_id in (select id from old_ids));
delete from public.agreement_versions where agreement_id in (select id from public.agreements where requester_account_id in (select id from old_ids));
delete from public.agreements where requester_account_id in (select id from old_ids);
delete from public.need_selections where selected_by_account_id in (select id from old_ids);
delete from private.response_application_snapshots where response_id in (select id from public.marketplace_responses where worker_account_id in (select id from old_ids));
delete from public.marketplace_response_versions where response_id in (select id from public.marketplace_responses where worker_account_id in (select id from old_ids));
delete from public.marketplace_responses where worker_account_id in (select id from old_ids);
delete from private.work_taxonomy_need_bindings_v1 where owner_account_id in (select id from old_ids);
delete from private.work_taxonomy_review_batches_v1 where owner_account_id in (select id from old_ids);
delete from private.ai_task_review_commands where account_id in (select id from old_ids);
delete from private.ai_task_reviews where account_id in (select id from old_ids);
delete from private.dispatch_schedule where need_id in (select id from public.needs where requester_account_id in (select id from old_ids));
delete from private.work_taxonomy_need_skills where need_id in (select id from public.needs where requester_account_id in (select id from old_ids));
delete from private.work_taxonomy_need_snapshots where need_id in (select id from public.needs where requester_account_id in (select id from old_ids));
delete from public.need_geography where need_id in (select id from public.needs where requester_account_id in (select id from old_ids));
delete from public.need_sensitive where need_id in (select id from public.needs where requester_account_id in (select id from old_ids));
delete from public.needs where requester_account_id in (select id from old_ids);
delete from private.worker_execution_mode_choices where worker_account_id in (select id from old_ids);
delete from private.work_taxonomy_worker_bindings_v1 where owner_account_id in (select id from old_ids);
delete from private.worker_ai_saves where account_id in (select id from old_ids);
delete from private.taxonomy_confirmed_worker_modes_v1 where worker_account_id in (select id from old_ids);
delete from private.work_taxonomy_worker_capabilities where worker_account_id in (select id from old_ids);
delete from public.worker_match_preferences where worker_account_id in (select id from old_ids);
delete from public.app_profiles where account_id in (select id from old_ids);
delete from public.app_accounts where id in (select id from old_ids);
delete from auth.users where id in (select id from old_ids);

-- 1. Accounts. Ten Serbian cities, a deterministic spread around each.
create temp table city(i int, name text, lat float8, lng float8) on commit drop;
insert into city values (0,'Beograd',44.79,20.45),(1,'Novi Sad',45.25,19.84),(2,'Niš',43.32,21.90),(3,'Kragujevac',44.01,20.92),
 (4,'Subotica',46.10,19.67),(5,'Zrenjanin',45.38,20.39),(6,'Pančevo',44.87,20.64),(7,'Čačak',43.89,20.35),(8,'Kraljevo',43.72,20.69),(9,'Smederevo',44.66,20.93);
create temp table u on commit drop as
 select g as n, (md5('load-user-'||g)::uuid) as id, (md5('load-req-'||g)::uuid) as req_pid, (md5('load-wrk-'||g)::uuid) as wrk_pid,
   (g % 10 < 6) as works, c.name as city, c.lat + ((g::bigint*7919 % 1000)/1000.0 - 0.5)*0.30 as lat, c.lng + ((g::bigint*104729 % 1000)/1000.0 - 0.5)*0.40 as lng
 from generate_series(1, :users) g join city c on c.i = (case when g % 100 < 40 then 0 else g % 10 end);
insert into auth.users(id, email, created_at) select id, 'u'||n||'@load.uskoci.invalid', now() - interval '200 days' from u;
insert into public.app_accounts(id, email, full_name, city, active_mode, onboarding_complete)
 select id, 'u'||n||'@load.uskoci.invalid', 'Korisnik '||n, city, case when works then 'worker' else 'requester' end, true from u;
insert into public.app_profiles(id, account_id, kind, display_name, city, profile_status, operating_country_code)
 select req_pid, id, 'REQUESTER', 'Korisnik '||n, city, 'ACTIVE', 'RS' from u;
insert into public.app_profiles(id, account_id, kind, display_name, city, profile_status, radius_km, operating_country_code,
  worker_dispatch_eligible_since, worker_dispatch_clock_source, skills)
 select wrk_pid, id, 'WORKER', 'Korisnik '||n, city, 'ACTIVE', 10 + (n % 4)*10, 'RS', now() - interval '180 days', 'FIRST_ACTIVATION', array['Usluga']
 from u where works;
insert into public.worker_match_preferences(worker_profile_id, worker_account_id, timezone, approximate_lat, approximate_lng)
 select wrk_pid, id, 'Europe/Belgrade', round(lat::numeric,2), round(lng::numeric,2) from u where works;

-- 2. Services: 1-5 per worker from the real catalog, all on site, so only services the catalog admits ON_SITE on a valid
-- rooted path (taxonomy_service_path_witness_v2); a REMOTE-only service would make an on-site task that never matches.
create temp table cat on commit drop as
 select row_number() over (order by c.id) - 1 as i, c.id from private.work_taxonomy_categories c
 where c.state = 'ESTABLISHED' and c.node_kind = 'SERVICE'
   and exists(select 1 from private.taxonomy_service_path_witness_v2(c.id, 'ON_SITE') w where w.depth = 0 and w.mode_supported);
select count(*) as cats from cat \gset
insert into private.work_taxonomy_worker_capabilities(worker_account_id, category_id, confirmed_at, origin, updated_at)
 select u.id, cat.id, date_trunc('day', now()) - interval '150 days', 'WORKER_CONFIRMED', date_trunc('day', now()) - interval '150 days'
 from u cross join lateral generate_series(0, (u.n % 5)) k join cat on cat.i = ((u.n * 31 + k * 97) % :cats)
 where u.works on conflict do nothing;
-- The signed worker chain the matcher admits (taxonomy_scope_fit_v2): one JA MOGU save per worker, its committed
-- WORKER_CAPABILITY batch and profile binding, the explicit mode choice and one confirmed mode per service, all at one instant.
insert into private.taxonomy_confirmed_worker_modes_v1(worker_account_id, category_id, execution_scope, source_review_id, source_request_key, confirmed_at, active)
 select c.worker_account_id, c.category_id, 'ON_SITE', md5('load-wrev-'||u.n)::uuid, md5('load-wkey-'||u.n)::uuid, c.confirmed_at, true
 from private.work_taxonomy_worker_capabilities c join u on u.id = c.worker_account_id on conflict do nothing;
insert into private.worker_ai_saves(review_id, account_id, client_request_id, receipt, created_at)
 select md5('load-wrev-'||n)::uuid, id, md5('load-wkey-'||n)::uuid,
   jsonb_build_object('saved',true,'authoritative',true,'profileStatus','ACTIVE','profileId',wrk_pid), date_trunc('day', now()) - interval '151 days'
 from u where works;
insert into private.work_taxonomy_review_batches_v1(owner_account_id, request_key, purpose, source_review_id, review_digest, plans_digest, plans, catalog_version, result)
 select u.id, md5('load-wkey-'||u.n)::uuid, 'WORKER_CAPABILITY', md5('load-wrev-'||u.n)::uuid, md5('wr'||u.n)||md5('wd'||u.n), md5('wp'||u.n)||md5('wq'||u.n), '[]'::jsonb,
   (select coalesce(max(catalog_version),1) from private.work_taxonomy_categories),
   jsonb_build_object('schema','CATALOG_REVIEW_BATCH_V2','status','COMMITTED_V2','items',
     (select jsonb_agg(jsonb_build_object('categoryId',c.category_id,'mode','ON_SITE')) from private.work_taxonomy_worker_capabilities c where c.worker_account_id = u.id))
 from u where works;
insert into private.work_taxonomy_worker_bindings_v1(owner_account_id, request_key, source_review_id, profile_id, catalog_version, result, bound_at)
 select id, md5('load-wkey-'||n)::uuid, md5('load-wrev-'||n)::uuid, wrk_pid, (select coalesce(max(catalog_version),1) from private.work_taxonomy_categories),
   '{"status":"BOUND_WORKER_SERVICES_V2"}'::jsonb, date_trunc('day', now()) - interval '150 days'
 from u where works;
insert into private.worker_execution_mode_choices(worker_profile_id, worker_account_id, modes, consent_source, confirmed_at)
 select wrk_pid, id, array['ON_SITE'], 'EXPLICIT_PROFILE_REVIEW', date_trunc('day', now()) - interval '150 days' from u where works;

-- 3. Tasks: 0.4 per user. 25 % open (published in the last 3 days), the rest history.
create temp table t on commit drop as
 select g as n, md5('load-need-'||g)::uuid as id, u.id as owner, u.req_pid, u.lat, u.lng, u.city,
   (g % 4 = 0) as open, cat.id as category_id, 1 + (g % 3) as slots, (g % 2 = 0) as fixed
 from generate_series(1, (:users * 4 / 10)) g
 join u on u.n = 1 + ((g * 7) % :users)
 join cat on cat.i = ((g * 13) % :cats);
insert into public.needs(id, requester_account_id, requester_profile_id, status, title, description, category, category_id,
  approximate_city, approximate_area, approximate_lat, approximate_lng, schedule_kind, starts_at, ends_at, required_slots, mode,
  requester_price_rsd, price_basis, revision, published_at, created_at, execution_location_mode, task_country_code, task_timezone)
 select id, owner, req_pid,
   case when open then 'PUBLISHED' when n % 4 = 1 then 'COMPLETED' when n % 4 = 2 then 'EXPIRED' else 'CANCELLED' end,
   'Zadatak '||n, 'Sintetički opis zadatka '||n||'.', 'Usluga', category_id, city, '', round(lat::numeric,2), round(lng::numeric,2),
   case when fixed then 'FIXED_WINDOW' else 'FLEXIBLE' end,
   case when fixed then (case when open then now() + ((n % 20) + 1) * interval '1 day' else now() - ((n % 120) + 5) * interval '1 day' end) end,
   case when fixed then (case when open then now() + ((n % 20) + 1) * interval '1 day' + interval '3 hours' else now() - ((n % 120) + 5) * interval '1 day' + interval '3 hours' end) end,
   slots, 'MY_PRICE', 2000 + (n % 50) * 100, 'TOTAL', 1,
   case when open then now() - ((n % 72) * interval '1 hour') else now() - ((n % 150) + 10) * interval '1 day' end,
   now() - ((n % 150) + 11) * interval '1 day', 'STATIONARY', 'RS', 'Europe/Belgrade'
 from t;
-- The real public shape (normalize_task_geography): one approximate start point named by its city.
insert into public.need_geography(need_id, public_topology)
 select id, jsonb_build_object('mode','STATIONARY','start',jsonb_build_object('city',city),'acceptsRemote',false) from t;
-- The private exact place the owner confirmed on the pin, in the canonical record (normalize_resolved_location), so that a
-- physical Dogovor opens the exact address through the normal trigger (need_publication_location_readiness is complete).
insert into public.need_sensitive(need_id, exact_address, exact_lat, exact_lng, resolved_location)
 select t.id, 'Laboratorijska '||t.n, round(t.lat::numeric,6), round(t.lng::numeric,6),
   jsonb_build_object('confirmedByAccountId',t.owner::text,'confirmedAt',to_jsonb(now() - interval '6 days'),
     'value',private.normalize_resolved_location(jsonb_build_object('version',1,
       'binding',jsonb_build_object('taskCountryCode','RS','geography',g.geo,'exactAddress','Laboratorijska '||t.n),
       'points',jsonb_build_array(jsonb_build_object('slot','start','latitudeE6',round(t.lat*1000000)::int,'longitudeE6',round(t.lng*1000000)::int,
         'origin',jsonb_build_object('kind','MANUAL_PIN'),'address','Laboratorijska '||t.n))),'RS',g.geo,'Laboratorijska '||t.n))
 from t cross join lateral (select private.normalize_task_geography(jsonb_build_object('mode','STATIONARY','start',jsonb_build_object('city',t.city),'acceptsRemote',false)) geo) g;
insert into private.work_taxonomy_need_snapshots(need_id, need_revision, category_id, catalog_version, reviewed_by_requester, source, classification_state)
 select id, 1, category_id, (select coalesce(max(catalog_version),1) from private.work_taxonomy_categories), true, 'AI_PROPOSED', 'CONFIRMED' from t;
insert into private.work_taxonomy_need_skills(need_id, need_revision, category_id) select id, 1, category_id from t;
-- The signed classification chain the matcher admits (taxonomy_need_scope_admitted_v2): the accepted review command, the
-- committed NEED_SERVICE batch and the revision binding, all naming the same task, revision, category and catalog version.
select coalesce(max(catalog_version),1) as catv from private.work_taxonomy_categories \gset
insert into private.ai_task_reviews(id, account_id, conversation_id, requester_profile_id, source_hash, policy_binding, envelope, created_at, expires_at)
 select md5('load-review-'||n)::uuid, owner, md5('load-conv-'||n)::uuid, req_pid, md5('s'||n)||md5('h'||n), '{}'::jsonb, '{}'::jsonb, now() - interval '5 days', now() + interval '1 day' from t;
insert into private.ai_task_review_commands(review_id, account_id, client_request_id, need_id, need_revision, state)
 select md5('load-review-'||n)::uuid, owner, md5('load-rk-'||n)::uuid, id, 1, 'ACCEPTED' from t;
insert into private.work_taxonomy_review_batches_v1(owner_account_id, request_key, purpose, source_review_id, review_digest, plans_digest, plans, catalog_version, result)
 select owner, md5('load-rk-'||n)::uuid, 'NEED_SERVICE', md5('load-review-'||n)::uuid, md5('r'||n)||md5('d'||n), md5('p'||n)||md5('q'||n), '[]'::jsonb, :catv,
   jsonb_build_object('schema','CATALOG_REVIEW_BATCH_V2','status','COMMITTED_V2','items',jsonb_build_array(jsonb_build_object('categoryId',category_id,'mode','ON_SITE')))
 from t;
insert into private.work_taxonomy_need_bindings_v1(owner_account_id, request_key, source_review_id, need_id, need_revision, category_id, catalog_version, result)
 select owner, md5('load-rk-'||n)::uuid, md5('load-review-'||n)::uuid, id, 1, category_id, :catv,
   jsonb_build_object('status','BOUND_NEED_REVISION_V2','executionScopes',jsonb_build_array('ON_SITE')) from t;
insert into private.dispatch_schedule(need_id, next_run_at) select id, now() + interval '1 day' from t where open;

-- 4. Applications: three workers of the same city per open task.
create temp table w on commit drop as select row_number() over (order by n) as k, id, wrk_pid, city from u where works;
select count(*) as workers from w \gset
-- Applicants are workers who offer the task's own service (as in the product: they found it in "Za mene" or by notification).
create temp table wc on commit drop as
 select c.category_id, c.worker_account_id as uid, row_number() over (partition by c.category_id order by c.worker_account_id) as k,
   count(*) over (partition by c.category_id) as cnt
 from private.work_taxonomy_worker_capabilities c join u on u.id = c.worker_account_id;
insert into public.marketplace_responses(id, need_id, worker_account_id, worker_profile_id, response_kind, status,
  submitted_against_need_revision, price_rsd, price_basis, current_version, covered_slots, created_at)
 select md5('load-resp-'||t.n||'-'||j)::uuid, t.id, w.id, w.wrk_pid, 'APPLICATION',
   case when t.open then 'SUBMITTED' else 'NOT_SELECTED' end, 1, round((2000 + (t.n % 50) * 100)::numeric / t.slots)::int, 'TOTAL', 1, 1, now() - interval '1 day'
 from t cross join lateral generate_series(0,2) j
 join wc on wc.category_id = t.category_id and wc.k = 1 + ((t.n * 3 + j) % wc.cnt)
 join w on w.id = wc.uid
 where w.id <> t.owner on conflict do nothing;
insert into public.marketplace_response_versions(response_id, version, need_revision, price_rsd, price_basis, covered_slots, content_hash)
 select id, 1, 1, price_rsd, 'TOTAL', 1, md5(id::text)||md5(id::text) from public.marketplace_responses r
 where r.id in (select md5('load-resp-'||t.n||'-'||j)::uuid from t, generate_series(0,2) j);
-- The self-declared application snapshot the selection reads its price basis from.
insert into private.response_application_snapshots(response_id, response_version, snapshot_schema, worker_profile_id, worker_team_capacity,
  covered_slots, need_required_slots, need_selected_slots_before_submit, need_remaining_slots_before_submit, pricing_mode, requester_price_rsd, execution_scope, provider_capacity, provider_capacity_revision, provider_capacity_category_id)
 select r.id, 1, 'APPLICATION_V1_SELF_DECLARED', r.worker_profile_id, 1, 1, t.slots, 0, t.slots, 'MY_PRICE', 2000 + (t.n % 50) * 100, 'ON_SITE', 'PRIVATE', 1, t.category_id
 from public.marketplace_responses r join t on t.id = r.need_id
 where r.id in (select md5('load-resp-'||t2.n||'-'||j)::uuid from t t2, generate_series(0,2) j);

-- 5. Dogovori on completed tasks (one per task), with versions, execution and six messages each.
create temp table a on commit drop as
 select t.n, t.id as need_id, t.owner, t.req_pid, r.id as resp, r.worker_account_id as wid, r.worker_profile_id as wpid,
   md5('load-sel-'||t.n)::uuid as sid, md5('load-agr-'||t.n)::uuid as aid
 from t join lateral (select * from public.marketplace_responses x where x.need_id = t.id order by x.id limit 1) r on true
 where t.n % 4 = 1;
update public.marketplace_responses r set status = 'SELECTED' from a where r.id = a.resp;
insert into public.need_selections(id, need_id, need_revision, selected_by_account_id, client_request_id, covered_slots, response_id, worker_account_id, worker_profile_id, status)
 select sid, need_id, 1, owner, 'load-'||sid, 1, resp, wid, wpid, 'SELECTED' from a;
insert into public.agreements(id, need_id, selection_id, selected_response_id, requester_account_id, requester_profile_id, worker_account_id, worker_profile_id, current_version, status)
 select aid, need_id, sid, resp, owner, req_pid, wid, wpid, 1, 'COMPLETED' from a;
insert into public.agreement_versions(agreement_id, version, status, terms, content_hash, created_by_account_id)
 select aid, 1, 'CONFIRMED', '{"price_rsd":2500}'::jsonb, md5(aid::text), owner from a;
insert into public.agreement_execution(agreement_id, agreement_version, state) select aid, 1, 'COMPLETED' from a;
insert into public.agreement_messages(agreement_id, agreement_version, sender_account_id, body, created_at)
 select aid, 1, case when k % 2 = 0 then owner else wid end, 'Poruka '||k, now() - (100 - k) * interval '1 hour' from a, generate_series(1,6) k;

-- 6. Activity: eight events per user (and an in-app delivery each).
insert into public.user_activity_events(id, recipient_user_id, recipient_role, event_type, entity_type, entity_id, dedupe_key, created_at)
 select md5('load-ev-'||u.n||'-'||k)::uuid, u.id, 'REQUESTER', 'RESPONSE_RECEIVED', 'NEED', u.req_pid, 'load-ev-'||u.n||'-'||k, now() - k * interval '1 day'
 from u, generate_series(1,8) k;
commit;
analyze;
select (select count(*) from auth.users where email like '%@load.uskoci.invalid') as users,
       (select count(*) from public.app_profiles p join auth.users x on x.id = p.account_id where x.email like '%@load.uskoci.invalid' and p.kind = 'WORKER') as workers,
       (select count(*) from public.needs n join auth.users x on x.id = n.requester_account_id where x.email like '%@load.uskoci.invalid') as tasks,
       (select count(*) from public.needs n join auth.users x on x.id = n.requester_account_id where x.email like '%@load.uskoci.invalid' and n.status = 'PUBLISHED') as open_tasks,
       (select count(*) from public.marketplace_responses r join auth.users x on x.id = r.worker_account_id where x.email like '%@load.uskoci.invalid') as applications,
       (select count(*) from public.agreements a join auth.users x on x.id = a.requester_account_id where x.email like '%@load.uskoci.invalid') as agreements;
