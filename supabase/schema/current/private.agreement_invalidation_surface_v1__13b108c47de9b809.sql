CREATE OR REPLACE FUNCTION private.agreement_invalidation_surface_v1()
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
select encode(extensions.digest(convert_to(jsonb_build_object(
 'functions',(select jsonb_agg(jsonb_build_object('signature',p.oid::regprocedure::text,'metadata',to_jsonb(p)) order by p.oid::regprocedure::text)
   from pg_proc p where p.oid in(select to_regprocedure(signature) from unnest(array[
     'public.rpc_agreement_invalidation_visible_v1(uuid)',
     'private.agreement_message_invalidate_v1()',
     'private.agreement_invalidation_cleanup_v1()',
     'private.agreement_invalidation_surface_v1()']::text[]) signature)
   having count(*)=4),
 'policies',(select jsonb_agg(to_jsonb(p) order by policyname) from pg_policies p
   where schemaname='public' and tablename='agreement_invalidations_v1'),
 'publications',(select jsonb_agg(to_jsonb(p) order by pubname) from pg_publication_tables p
   where schemaname='public' and tablename in('agreement_invalidations_v1','agreement_messages')),
 'publicationFlags',(select jsonb_build_array(puballtables,pubinsert,pubupdate,pubdelete,pubtruncate)
   from pg_publication where pubname='supabase_realtime')
 )::text,'UTF8'),'sha256'),'hex')
$function$
