-- WI-37 DEV preimage: private.agreement_photo_context_v5(uuid,uuid,integer,boolean) md5 ba30d6019f4b233e032496cf2ff4a57c; ACL postgres only; sealed by closure_source_digest_v5 and closure_erasure_program_digest_v5
CREATE OR REPLACE FUNCTION private.agreement_photo_context_v5(a uuid, g uuid, v integer, writing boolean)
 RETURNS agreements
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare ag public.agreements;begin
 select * into ag from public.agreements where id=g;
 if not found or a not in(ag.requester_account_id,ag.worker_account_id) then raise exception 'MEDIA_NOT_FOUND' using errcode='42501';end if;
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
