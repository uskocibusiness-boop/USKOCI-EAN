CREATE OR REPLACE FUNCTION private.agreement_voice_surface_v1()
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
select encode(extensions.digest(convert_to(jsonb_build_object(
 'bucket',(select jsonb_build_object('id',b.id,'name',b.name,'public',b.public,'fileSizeLimit',b.file_size_limit,'allowedMimeTypes',b.allowed_mime_types)
   from storage.buckets b where b.id='agreement-voice'),
 'policies',(select coalesce(jsonb_agg(jsonb_build_object('name',p.policyname,'permissive',p.permissive,'roles',p.roles,'cmd',p.cmd,'qual',p.qual,'withCheck',p.with_check)
   order by p.policyname),'[]'::jsonb) from pg_policies p where p.schemaname='storage' and p.tablename='objects'
   and (p.permissive='RESTRICTIVE' or coalesce(p.qual,'')||coalesce(p.with_check,'') like '%agreement-voice%')),
 'rowSecurity',(select jsonb_build_array(c.relrowsecurity,c.relforcerowsecurity) from pg_class c where c.oid='storage.objects'::regclass)
 )::text,'UTF8'),'sha256'),'hex')
$function$
