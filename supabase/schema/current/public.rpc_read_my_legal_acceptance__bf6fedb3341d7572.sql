CREATE OR REPLACE FUNCTION public.rpc_read_my_legal_acceptance(p_client_request_id text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare u uuid:=auth.uid(); r public.account_legal_acceptance_events;
begin
 if u is null then raise exception 'AUTH_REQUIRED' using errcode='42501'; end if;
 if p_client_request_id is null or length(p_client_request_id) not between 16 and 96 or p_client_request_id !~ '^[A-Za-z0-9_-]+$' then
  raise exception 'INVALID_CLIENT_REQUEST_ID' using errcode='22023'; end if;
 select * into r from public.account_legal_acceptance_events where account_id=u and request_id=p_client_request_id;
 return jsonb_build_object('accountId',u,'clientRequestId',p_client_request_id,'found',found,'authoritative',true,
  'receipt',case when r.id is not null then jsonb_build_object('accepted',true,'idempotentReplay',true,'acceptedAt',r.accepted_at,
   'termsVersion',r.terms_version_label,'termsSha256',r.terms_content_sha256,
   'privacyVersion',r.privacy_version_label,'privacySha256',r.privacy_content_sha256) else null end);
end;
$function$
