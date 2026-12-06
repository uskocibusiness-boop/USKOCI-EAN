-- STATUS: APPLIED on DEV 2026-12-05 inside r10_reseal_package_20261205.sql (ledger 425->426, migration 20261205212447).
-- R10-sealed (closure_source_digest_v5, closure_erasure_program_digest_v5); not PROD.
-- Expected post md5 34727877cafe444d2be02f8e547e2f3b
-- WI-37 / FA-027: the photo context helper used `a not in(requester, worker)`, which is NULL (not true) for a NULL actor
-- and so did not refuse. Both agreement columns are NOT NULL and every public caller derives the actor from auth.uid(),
-- so this is defence in depth: the helper now refuses a NULL actor exactly like agreement_voice_context_v1.
DO $preflight$ BEGIN
  IF md5(pg_get_functiondef('private.agreement_photo_context_v5(uuid,uuid,integer,boolean)'::regprocedure)) <> 'ba30d6019f4b233e032496cf2ff4a57c'
  THEN RAISE EXCEPTION 'WI37_PHOTO_CONTEXT_PREIMAGE_DRIFT'; END IF;
END $preflight$;
CREATE OR REPLACE FUNCTION private.agreement_photo_context_v5(a uuid, g uuid, v integer, writing boolean)
 RETURNS agreements
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare ag public.agreements;begin
 select * into ag from public.agreements where id=g;
 if not found or a is null or (a is distinct from ag.requester_account_id and a is distinct from ag.worker_account_id) then raise exception 'MEDIA_NOT_FOUND' using errcode='42501';end if;
 if writing then
  perform private.closure_assert_open(ag.requester_account_id,ag.worker_account_id);
  perform pg_advisory_xact_lock(private.agreement_photo_key_v5(a));
  select * into ag from public.agreements where id=g for share;
  perform private.safety_assert_pair(ag.requester_account_id,ag.worker_account_id);
  if ag.status not in('CONFIRMED','SUPERSEDED') then raise exception 'MEDIA_NOT_EDITABLE' using errcode='42501';end if;
  if v is null or v<>ag.current_version then raise exception 'MEDIA_VERSION_CONFLICT' using errcode='PT409';end if;
  if not exists(select 1 from public.agreement_versions where agreement_id=g and version=v and status in('CONFIRMED','SUPERSEDED')) then raise exception 'MEDIA_NOT_EDITABLE' using errcode='42501';end if;
 end if;return ag;
end $function$
;
