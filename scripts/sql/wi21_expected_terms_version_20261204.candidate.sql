-- STATUS: APPLIED to DEV leqcwgzvjsxugfgzdmth 2026-12-04 as wi21_expected_terms_version_20261204 (ledger 417->418); post md5 read back equal; R10 digests unchanged
-- Expected post md5 helper=f1866dbcf525f40af95e72da2c8a76b3 cancel=ee965db09dc021b1766cd44a876997aa mark=1de331ca0e7293026084d44909e3f833 confirm=e6cc4a62c7519d1fd8ab88a014fd22c9 report=6a31e5838dff810bfb91dc6fda6cbeed
-- WI-21: the four terminal Dogovor commands can carry the terms version the person was shown.
-- Additive only: each existing writer (cancel, mark done, confirm completion, report problem) stays byte-identical and keeps
-- its signature, so an installed APK that sends no version behaves exactly as before. A new overload with one more required
-- argument, p_expected_terms_version, takes the same Need -> Agreement locks in the same order, refuses a stale version with
-- STALE_REVIEW_REQUIRED (detail = the current version), and then runs the unchanged writer inside the same transaction.
-- A terminal Dogovor (CANCELLED / COMPLETED) skips the version check so that the writer's own exact replay still answers.
-- PostgREST picks by argument names; the two shapes never overlap (no defaults), so there is no ambiguous overload.
do $preflight$
declare r record;
begin
  for r in select * from (values
    ('public.rpc_cancel_agreement(uuid,text)','34a748acb3d86906b2b9ea3a4efe528e'),
    ('public.rpc_mark_work_done(uuid)','d5bf8e8b738f8b7ac28a053985e655be'),
    ('public.rpc_confirm_completion(uuid)','bf716e451545b1b6ea37976cc9223fa5'),
    ('public.rpc_report_problem(uuid,text)','1cbdeb2adc7fd021ef4f3c2b4700fe9d')) v(sig,m) loop
    if to_regprocedure(r.sig) is null or md5(pg_get_functiondef(to_regprocedure(r.sig))) <> r.m then
      raise exception 'WI21_PREIMAGE_DRIFT' using detail = r.sig;
    end if;
  end loop;
  if to_regprocedure('public.rpc_cancel_agreement(uuid,text,integer)') is not null
     or to_regprocedure('public.rpc_mark_work_done(uuid,integer)') is not null
     or to_regprocedure('public.rpc_confirm_completion(uuid,integer)') is not null
     or to_regprocedure('public.rpc_report_problem(uuid,text,integer)') is not null
     or to_regprocedure('private.agreement_terms_current_v1(uuid,integer)') is not null then
    raise exception 'WI21_PREIMAGE_DRIFT' using detail = 'versioned overload already present';
  end if;
end
$preflight$;

create function private.agreement_terms_current_v1(p_agreement_id uuid, p_expected_terms_version integer)
 returns void
 language plpgsql
 set search_path to 'pg_catalog'
as $function$
declare
  uid uuid:=auth.uid();
  v_need_id uuid;
  a public.agreements%rowtype;
begin
  if uid is null then raise exception 'AUTH_REQUIRED' using errcode='28000'; end if;
  if p_expected_terms_version is null or p_expected_terms_version < 1 then
    raise exception 'EXPECTED_TERMS_VERSION_REQUIRED' using errcode='22023';
  end if;
  select ag.need_id into v_need_id from public.agreements ag where ag.id=p_agreement_id;
  if not found then raise exception 'AGREEMENT_NOT_FOUND' using errcode='P0002'; end if;
  -- The writers' own lock order: Need first, then the Agreement. The writer re-locks the same rows in this transaction.
  perform 1 from public.needs nd where nd.id=v_need_id for update;
  if not found then raise exception 'NEED_NOT_FOUND' using errcode='P0002'; end if;
  select * into a from public.agreements ag where ag.id=p_agreement_id for update;
  if not found then raise exception 'AGREEMENT_NOT_FOUND' using errcode='P0002'; end if;
  -- A non-party learns nothing about the version; the writer gives its own refusal.
  if uid<>a.requester_account_id and uid<>a.worker_account_id then return; end if;
  -- A settled Dogovor: the writer's exact replay (or its own refusal) answers, whatever version was shown.
  if a.status in ('CANCELLED','COMPLETED') then return; end if;
  if a.current_version<>p_expected_terms_version then
    raise exception 'STALE_REVIEW_REQUIRED' using errcode='P0001', detail=a.current_version::text;
  end if;
end;
$function$;
revoke all on function private.agreement_terms_current_v1(uuid,integer) from public, anon, authenticated;

create function public.rpc_cancel_agreement(p_agreement_id uuid, p_reason text, p_expected_terms_version integer)
 returns void
 language plpgsql
 security definer
 set search_path to 'pg_catalog'
as $function$
begin
  perform private.agreement_terms_current_v1(p_agreement_id, p_expected_terms_version);
  perform public.rpc_cancel_agreement(p_agreement_id, p_reason);
end;
$function$;

create function public.rpc_mark_work_done(p_agreement_id uuid, p_expected_terms_version integer)
 returns timestamp with time zone
 language plpgsql
 security definer
 set search_path to 'pg_catalog'
as $function$
begin
  perform private.agreement_terms_current_v1(p_agreement_id, p_expected_terms_version);
  return public.rpc_mark_work_done(p_agreement_id);
end;
$function$;

create function public.rpc_confirm_completion(p_agreement_id uuid, p_expected_terms_version integer)
 returns jsonb
 language plpgsql
 security definer
 set search_path to 'pg_catalog'
as $function$
begin
  perform private.agreement_terms_current_v1(p_agreement_id, p_expected_terms_version);
  return public.rpc_confirm_completion(p_agreement_id);
end;
$function$;

create function public.rpc_report_problem(p_agreement_id uuid, p_narrative text, p_expected_terms_version integer)
 returns jsonb
 language plpgsql
 security definer
 set search_path to 'pg_catalog'
as $function$
begin
  perform private.agreement_terms_current_v1(p_agreement_id, p_expected_terms_version);
  return public.rpc_report_problem(p_agreement_id, p_narrative);
end;
$function$;

revoke all on function public.rpc_cancel_agreement(uuid,text,integer) from public, anon;
revoke all on function public.rpc_mark_work_done(uuid,integer) from public, anon;
revoke all on function public.rpc_confirm_completion(uuid,integer) from public, anon;
revoke all on function public.rpc_report_problem(uuid,text,integer) from public, anon;
grant execute on function public.rpc_cancel_agreement(uuid,text,integer) to authenticated, service_role;
grant execute on function public.rpc_mark_work_done(uuid,integer) to authenticated, service_role;
grant execute on function public.rpc_confirm_completion(uuid,integer) to authenticated, service_role;
grant execute on function public.rpc_report_problem(uuid,text,integer) to authenticated, service_role;
