CREATE OR REPLACE FUNCTION private.requester_identity_document(pid uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
 with material as (select jsonb_build_object('schema','REQUESTER_IDENTITY_V1',
   'accountId',p.account_id,'profileId',p.id,'displayName',p.display_name,
   'updatedAt',to_char(p.updated_at at time zone 'UTC','YYYY-MM-DD"T"HH24:MI:SS.US')) doc
   from public.app_profiles p where p.id=pid and p.kind='REQUESTER')
 select (doc-'updatedAt')||jsonb_build_object('revision',encode(extensions.digest(doc::text,'sha256'),'hex'),
   'writableFields',jsonb_build_array('displayName')) from material;
$function$
