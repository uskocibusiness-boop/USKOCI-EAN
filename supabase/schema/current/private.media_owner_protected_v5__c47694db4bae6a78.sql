CREATE OR REPLACE FUNCTION private.media_owner_protected_v5(a uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
 select exists(select 1 from private.media_evidence_refs_v5 where account_id=a)
 or exists(select 1 from private.agreement_media_snapshots_v5 where account_id=a and state='UNRESOLVED')
 or exists(select 1 from private.media_evidence_gaps_v5 where account_id=a) $function$
