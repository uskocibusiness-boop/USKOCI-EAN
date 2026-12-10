CREATE OR REPLACE FUNCTION private.closure_erasure_media_protected_v5(a uuid, p text)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
 select exists(select 1 from private.retention_holds h where account_id=a and active and (conversation_id is null or exists(
  select 1 from private.owned_media_assets m where m.account_id=a and m.storage_path=p and m.conversation_id=h.conversation_id)))
 or exists(select 1 from private.media_evidence_gaps_v5 where account_id=a)
 or exists(select 1 from private.agreement_media_snapshots_v5 where account_id=a and state='UNRESOLVED')
 or exists(select 1 from private.media_evidence_refs_v5 r where r.account_id=a and r.asset_id in(
  select id from private.owned_media_assets where account_id=a and storage_path=p
  union all select id from private.agreement_photo_uploads_v5 where account_id=a and storage_path=p));
$function$
