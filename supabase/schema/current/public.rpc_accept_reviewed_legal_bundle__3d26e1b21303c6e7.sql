CREATE OR REPLACE FUNCTION public.rpc_accept_reviewed_legal_bundle(p_client_request_id text, p_terms_sha256 text, p_privacy_sha256 text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare b jsonb; r jsonb;
begin
 if auth.uid() is null then raise exception 'AUTH_REQUIRED' using errcode='42501'; end if;
 if p_client_request_id is null or length(p_client_request_id) not between 16 and 96 or p_client_request_id !~ '^[A-Za-z0-9_-]+$' then
  raise exception 'INVALID_CLIENT_REQUEST_ID' using errcode='22023'; end if;
 if p_terms_sha256 is null or p_terms_sha256 !~ '^[0-9a-f]{64}$' or p_privacy_sha256 is null or p_privacy_sha256 !~ '^[0-9a-f]{64}$' then
  raise exception 'LEGAL_REVIEW_CHANGED' using errcode='22023';
 end if;
 -- Protect the active-document pointer as well as row bytes against publication
 -- between review validation and the existing immutable ledger writer.
 lock table private.legal_document_versions in share mode;
 b:=public.rpc_get_legal_bundle();
 if b->>'ready'<>'true' then raise exception 'LEGAL_DOCUMENTS_NOT_PUBLISHED' using errcode='55000'; end if;
 if not exists(select 1 from jsonb_array_elements(b->'documents') d where d->>'kind'='TERMS' and d->>'sha256'=p_terms_sha256)
 or not exists(select 1 from jsonb_array_elements(b->'documents') d where d->>'kind'='PRIVACY' and d->>'sha256'=p_privacy_sha256) then
  raise exception 'LEGAL_REVIEW_CHANGED' using errcode='PT409';
 end if;
 r:=public.rpc_accept_legal_bundle(p_client_request_id);
 return r||jsonb_build_object('accountId',auth.uid(),'clientRequestId',p_client_request_id,'authoritative',true);
end;
$function$
