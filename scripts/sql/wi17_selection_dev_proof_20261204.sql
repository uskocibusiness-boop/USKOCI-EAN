-- WI-17 selection guard DEV proof, 2026-12-04, leqcwgzvjsxugfgzdmth. Every block ends in RAISE EXCEPTION (rolled back).
-- Results observed:
--   Block 1: INCOMPLETE:LOCATION_INCOMPLETE  REMOTE_GRANTS:0  COMPLETE:NO_FIXTURE
--     (incomplete STATIONARY task: new PHYSICAL execution refused; same Dogovor as REMOTE: accepted, no address grant;
--      DEV has no CONFIRMED physical agreement on a task with complete location, so the positive grant is proven only
--      by PGlite scripts/wi17-exact-location-agreement-mode.test.cjs 11/11)
--   Block 2: need_mode:REMOTE  REMOTE_TASK_AS_PHYSICAL:LOCATION_INCOMPLETE  grants:0
--     (a REMOTE task cannot silently become a physical Dogovor; no invented address)
--   Readback after: executions 11, EXACT_LOCATION grants 0, fixture execution intact, function md5 98443583eb64fec1779503bdebbc066d.
DO $proof$
declare
  r record; v_complete uuid; v_out text := ''; v_grants int;
begin
  select * into r from public.agreement_execution where agreement_id='b0813e07-6906-4bed-bd2c-2541cc267405';
  delete from public.agreement_execution where agreement_id=r.agreement_id;
  begin
    insert into public.agreement_execution(agreement_id,agreement_version,mode,state) values (r.agreement_id,r.agreement_version,'PHYSICAL','CONFIRMED');
    v_out := v_out || 'INCOMPLETE:ALLOWED(FAIL) ';
  exception when sqlstate '22023' then v_out := v_out || 'INCOMPLETE:'||sqlerrm||' '; end;
  insert into public.agreement_execution(agreement_id,agreement_version,mode,state) values (r.agreement_id,r.agreement_version,'REMOTE','CONFIRMED');
  select count(*) into v_grants from public.access_grants where agreement_id=r.agreement_id and channel='EXACT_LOCATION';
  v_out := v_out || 'REMOTE_GRANTS:'||v_grants||' ';
  select a.id into v_complete from public.agreements a join public.agreement_execution e on e.agreement_id=a.id
   where a.status='CONFIRMED' and e.mode='PHYSICAL' and e.state='CONFIRMED'
     and coalesce((private.need_publication_location_readiness(a.need_id)->>'complete')::boolean,false) limit 1;
  if v_complete is null then v_out := v_out || 'COMPLETE:NO_FIXTURE '; end if;
  raise exception 'WI17_SELECTION_PROOF % (rolled back)', v_out;
end $proof$;
DO $proof$
declare r record; v_out text := ''; v_grants int;
begin
  select e.* into r from public.agreement_execution e join public.agreements a on a.id=e.agreement_id
   where a.status='CONFIRMED' and e.mode='REMOTE' and coalesce((private.need_publication_location_readiness(a.need_id)->>'complete')::boolean,false) limit 1;
  v_out := 'need_mode:'||(select private.need_publication_location_readiness(a.need_id)->>'mode' from public.agreements a where a.id=r.agreement_id)||' ';
  delete from public.agreement_execution where agreement_id=r.agreement_id;
  begin
    insert into public.agreement_execution(agreement_id,agreement_version,mode,state) values (r.agreement_id,r.agreement_version,'PHYSICAL','CONFIRMED');
    v_out := v_out || 'REMOTE_TASK_AS_PHYSICAL:ALLOWED(FAIL) ';
  exception when sqlstate '22023' then v_out := v_out || 'REMOTE_TASK_AS_PHYSICAL:'||sqlerrm||' '; end;
  select count(*) into v_grants from public.access_grants where agreement_id=r.agreement_id and channel='EXACT_LOCATION';
  v_out := v_out || 'grants:'||v_grants;
  raise exception 'WI17_SELECTION_PROOF2 % (rolled back)', v_out;
end $proof$;
