CREATE OR REPLACE FUNCTION private.media_refs_ready(aid uuid, refs text[])
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
 select cardinality(coalesce(refs,'{}'::text[]))<=6 and cardinality(coalesce(refs,'{}'::text[]))=(select count(distinct x) from unnest(refs) x)
  and not exists(select 1 from unnest(refs) x where not exists(select 1 from private.owned_media_assets a
   where a.account_id=aid and a.scope='TASK' and a.state='READY' and a.storage_path=x));
$function$
