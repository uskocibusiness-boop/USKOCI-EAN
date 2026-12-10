CREATE OR REPLACE FUNCTION public.rpc_get_legal_bundle()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  terms_row private.legal_document_versions%rowtype;
  privacy_row private.legal_document_versions%rowtype;
  u uuid:=auth.uid();
  accepted_current boolean:=false;
begin
  select * into terms_row
  from private.legal_document_versions d
  where d.document_kind='TERMS' and d.is_active
    and d.published_at<=statement_timestamp() and d.effective_at<=statement_timestamp()
    and d.retired_at is null;

  select * into privacy_row
  from private.legal_document_versions d
  where d.document_kind='PRIVACY' and d.is_active
    and d.published_at<=statement_timestamp() and d.effective_at<=statement_timestamp()
    and d.retired_at is null;

  if terms_row.id is null or privacy_row.id is null then
    return jsonb_build_object(
      'ready',false,
      'acceptedCurrentBundle',false,
      'documents','[]'::jsonb,
      'reason','LEGAL_DOCUMENTS_NOT_PUBLISHED'
    );
  end if;

  if u is not null then
    select exists(
      select 1 from public.account_legal_acceptance_events a
      where a.account_id=u
        and a.terms_document_id=terms_row.id
        and a.terms_content_sha256=terms_row.content_sha256
        and a.privacy_document_id=privacy_row.id
        and a.privacy_content_sha256=privacy_row.content_sha256
    ) into accepted_current;
  end if;

  return jsonb_build_object(
    'ready',true,
    'acceptedCurrentBundle',accepted_current,
    'reason',null,
    'documents',jsonb_build_array(
      jsonb_build_object('kind','TERMS','version',terms_row.version_label,'sha256',terms_row.content_sha256,'url',terms_row.public_url,'publishedAt',terms_row.published_at,'effectiveAt',terms_row.effective_at),
      jsonb_build_object('kind','PRIVACY','version',privacy_row.version_label,'sha256',privacy_row.content_sha256,'url',privacy_row.public_url,'publishedAt',privacy_row.published_at,'effectiveAt',privacy_row.effective_at)
    )
  );
end;
$function$
