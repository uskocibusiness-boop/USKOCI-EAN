CREATE OR REPLACE FUNCTION public.rpc_accept_legal_bundle(p_client_request_id text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  u uuid:=auth.uid();
  v_request_id text:=btrim(coalesce(p_client_request_id,''));
  terms_row private.legal_document_versions%rowtype;
  privacy_row private.legal_document_versions%rowtype;
  existing public.account_legal_acceptance_events%rowtype;
  created public.account_legal_acceptance_events%rowtype;
begin
  if u is null then raise exception 'AUTH_REQUIRED' using errcode='28000'; end if;
  if char_length(v_request_id)<16 or char_length(v_request_id)>96 or v_request_id !~ '^[A-Za-z0-9_-]+$' then
    raise exception 'INVALID_CLIENT_REQUEST_ID' using errcode='22023';
  end if;

  select * into terms_row
  from private.legal_document_versions d
  where d.document_kind='TERMS' and d.is_active
    and d.published_at<=statement_timestamp() and d.effective_at<=statement_timestamp()
    and d.retired_at is null
  for share;

  select * into privacy_row
  from private.legal_document_versions d
  where d.document_kind='PRIVACY' and d.is_active
    and d.published_at<=statement_timestamp() and d.effective_at<=statement_timestamp()
    and d.retired_at is null
  for share;

  if terms_row.id is null or privacy_row.id is null then
    raise exception 'LEGAL_DOCUMENTS_NOT_PUBLISHED' using errcode='55000';
  end if;

  perform pg_advisory_xact_lock(hashtextextended(u::text||E'\n'||v_request_id,4412));

  select * into existing
  from public.account_legal_acceptance_events a
  where a.account_id=u and a.request_id=v_request_id;

  if found then
    if existing.terms_document_id<>terms_row.id
       or existing.terms_content_sha256<>terms_row.content_sha256
       or existing.privacy_document_id<>privacy_row.id
       or existing.privacy_content_sha256<>privacy_row.content_sha256 then
      raise exception 'LEGAL_ACCEPTANCE_REQUEST_REUSED_FOR_DIFFERENT_BUNDLE' using errcode='22023';
    end if;
    return jsonb_build_object(
      'accepted',true,'idempotentReplay',true,'acceptedAt',existing.accepted_at,
      'termsVersion',existing.terms_version_label,'termsSha256',existing.terms_content_sha256,
      'privacyVersion',existing.privacy_version_label,'privacySha256',existing.privacy_content_sha256
    );
  end if;

  insert into public.account_legal_acceptance_events(
    account_id,request_id,
    terms_document_id,terms_version_label,terms_content_sha256,
    privacy_document_id,privacy_version_label,privacy_content_sha256,
    acceptance_context
  ) values (
    u,v_request_id,
    terms_row.id,terms_row.version_label,terms_row.content_sha256,
    privacy_row.id,privacy_row.version_label,privacy_row.content_sha256,
    'ACCOUNT_TERMS_PRIVACY_ACK'
  ) returning * into created;

  perform private.audit_marketplace(
    u,'LEGAL_BUNDLE_ACCEPTED','SYSTEM',created.id,null,
    jsonb_build_object(
      'termsVersion',created.terms_version_label,'termsSha256',created.terms_content_sha256,
      'privacyVersion',created.privacy_version_label,'privacySha256',created.privacy_content_sha256
    )
  );

  return jsonb_build_object(
    'accepted',true,'idempotentReplay',false,'acceptedAt',created.accepted_at,
    'termsVersion',created.terms_version_label,'termsSha256',created.terms_content_sha256,
    'privacyVersion',created.privacy_version_label,'privacySha256',created.privacy_content_sha256
  );
end;
$function$
