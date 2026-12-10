-- WI-17 DEV behaviour proof, run 2026-12-04 after migration 20261204105254. Everything runs in ONE transaction that ends
-- with RAISE EXCEPTION, so no row is kept (readback after the run: grants 0, modes/needs unchanged). The address itself is
-- never printed, only whether it was returned. Agreement ids are DEV fixtures of that date.
-- Result: 1_onsite_grants_after_confirm=1, 1_worker_reveal=OK address_returned=true, 1_requester_reveal=NO_ACTIVE_GRANT,
-- 1_third_party_reveal=NOT_PARTY, 2_mixed_remote_worker_reveal_with_grant=EXACT_LOCATION_NOT_APPLICABLE,
-- 2_mixed_remote_new_grant=EXACT_LOCATION_NOT_APPLICABLE, 2_mixed_remote_revoke=OK,
-- 3_remote_old_grant_reveal=EXACT_LOCATION_NOT_APPLICABLE, 4_incomplete_grants_after_confirm=0,
-- 4_incomplete_worker_reveal=NO_ACTIVE_GRANT, 4_incomplete_manual_grant=LOCATION_NOT_SET.
create function pg_temp.call_as(p_uid uuid, p_sql text) returns text language plpgsql as $f$
declare r jsonb;
begin
  perform set_config('request.jwt.claim.sub', p_uid::text, true);
  perform set_config('request.jwt.claims', jsonb_build_object('sub',p_uid,'role','authenticated')::text, true);
  execute p_sql into r;
  return 'OK'||case when r ? 'exactAddress' then ' address_returned='||(r->>'exactAddress' is not null)::text else '' end;
exception when others then return 'ERR '||sqlerrm;
end $f$;
do $proof$
declare
  a0 uuid := 'c118254e-8dae-432b-91b1-207bf98fe8f3'; arem uuid := '2a689c81-36fd-4174-9335-f87bc2ffb566'; ainc uuid := 'b0813e07-6906-4bed-bd2c-2541cc267405';
  n uuid; r uuid; w uuid; x uuid; wrem uuid; rrem uuid; winc uuid; rinc uuid; out jsonb := '{}'; rv text;
begin
  select id, requester_account_id into n, r from public.needs nn where execution_location_mode='STATIONARY' and status='PUBLISHED'
    and (private.need_publication_location_readiness(id)->>'complete')::boolean
    and requester_account_id <> (select worker_account_id from public.agreements where id=a0) limit 1;
  select worker_account_id into w from public.agreements where id=a0;
  select id into x from public.app_accounts where id not in (r,w) limit 1;
  update public.agreements set need_id=n, requester_account_id=r where id=a0;
  delete from public.access_grants where agreement_id=a0;
  delete from public.agreement_execution where agreement_id=a0;
  insert into public.agreement_execution(agreement_id,agreement_version,mode,state) values (a0,1,'PHYSICAL','CONFIRMED');
  out := out || jsonb_build_object('1_onsite_grants_after_confirm',(select count(*) from public.access_grants where agreement_id=a0 and channel='EXACT_LOCATION' and status='GRANTED' and granted_to_account_id=w));
  rv := format('select public.rpc_reveal_contact(%L,''EXACT_LOCATION'')', a0);
  out := out || jsonb_build_object('1_worker_reveal', pg_temp.call_as(w, rv), '1_requester_reveal', pg_temp.call_as(r, rv), '1_third_party_reveal', pg_temp.call_as(x, rv));
  update public.agreement_execution set mode='REMOTE' where agreement_id=a0;
  out := out || jsonb_build_object('2_mixed_remote_worker_reveal_with_grant', pg_temp.call_as(w, rv),
    '2_mixed_remote_new_grant', pg_temp.call_as(r, format('select public.rpc_set_contact_grant(%L,''EXACT_LOCATION'',true)', a0)),
    '2_mixed_remote_revoke', pg_temp.call_as(r, format('select public.rpc_set_contact_grant(%L,''EXACT_LOCATION'',false)', a0)));
  select requester_account_id, worker_account_id into rrem, wrem from public.agreements where id=arem;
  insert into public.access_grants(agreement_id,channel,granted_by_account_id,granted_to_account_id,status,granted_at)
    values (arem,'EXACT_LOCATION',rrem,wrem,'GRANTED',now()) on conflict do nothing;
  out := out || jsonb_build_object('3_remote_old_grant_reveal', pg_temp.call_as(wrem, format('select public.rpc_reveal_contact(%L,''EXACT_LOCATION'')', arem)));
  select requester_account_id, worker_account_id into rinc, winc from public.agreements where id=ainc;
  delete from public.access_grants where agreement_id=ainc;
  delete from public.agreement_execution where agreement_id=ainc;
  insert into public.agreement_execution(agreement_id,agreement_version,mode,state) values (ainc,1,'PHYSICAL','CONFIRMED');
  out := out || jsonb_build_object('4_incomplete_grants_after_confirm',(select count(*) from public.access_grants where agreement_id=ainc and status='GRANTED'),
    '4_incomplete_worker_reveal', pg_temp.call_as(winc, format('select public.rpc_reveal_contact(%L,''EXACT_LOCATION'')', ainc)),
    '4_incomplete_manual_grant', pg_temp.call_as(rinc, format('select public.rpc_set_contact_grant(%L,''EXACT_LOCATION'',true)', ainc)));
  raise exception 'WI17_DEV_PROOF %', out::text;
end $proof$;
