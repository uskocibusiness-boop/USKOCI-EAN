-- TEMPORARY DEV-only lab export (dropped right after use). Schema metadata of public/private only: no rows,
-- no secrets. Callable only by the dedicated QA account through its own session.
CREATE FUNCTION public.qa_lab_schema_export_20261208()
 RETURNS jsonb
 LANGUAGE plpgsql STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE ns oid[];
BEGIN
 IF auth.uid() IS DISTINCT FROM 'd5382849-724c-4e4b-b1a6-d898ab839828'::uuid THEN
  RAISE EXCEPTION 'LAB_EXPORT_DENIED' USING ERRCODE='42501';
 END IF;
 SELECT array_agg(oid) INTO ns FROM pg_namespace WHERE nspname IN ('public','private');
 RETURN jsonb_build_object(
  'version', version(),
  'schemas', (SELECT jsonb_agg(jsonb_build_object('name',nspname,'acl',nspacl::text,'owner',nspowner::regrole::text)) FROM pg_namespace WHERE oid=ANY(ns)),
  'enums', (SELECT coalesce(jsonb_agg(jsonb_build_object('schema',n.nspname,'name',t.typname,
     'labels',(SELECT jsonb_agg(e.enumlabel ORDER BY e.enumsortorder) FROM pg_enum e WHERE e.enumtypid=t.oid))),'[]')
   FROM pg_type t JOIN pg_namespace n ON n.oid=t.typnamespace WHERE t.typnamespace=ANY(ns) AND t.typtype='e'),
  'domains', (SELECT coalesce(jsonb_agg(jsonb_build_object('schema',n.nspname,'name',t.typname,
     'base',format_type(t.typbasetype,t.typtypmod),'notnull',t.typnotnull,'default',t.typdefault,
     'checks',(SELECT jsonb_agg(pg_get_constraintdef(c.oid)) FROM pg_constraint c WHERE c.contypid=t.oid))),'[]')
   FROM pg_type t JOIN pg_namespace n ON n.oid=t.typnamespace WHERE t.typnamespace=ANY(ns) AND t.typtype='d'),
  'composites', (SELECT coalesce(jsonb_agg(jsonb_build_object('schema',n.nspname,'name',t.typname,
     'attrs',(SELECT jsonb_agg(jsonb_build_object('name',a.attname,'type',format_type(a.atttypid,a.atttypmod)) ORDER BY a.attnum)
       FROM pg_attribute a WHERE a.attrelid=t.typrelid AND a.attnum>0 AND NOT a.attisdropped))),'[]')
   FROM pg_type t JOIN pg_namespace n ON n.oid=t.typnamespace JOIN pg_class r ON r.oid=t.typrelid
   WHERE t.typnamespace=ANY(ns) AND t.typtype='c' AND r.relkind='c'),
  'sequences', (SELECT coalesce(jsonb_agg(jsonb_build_object('schema',n.nspname,'name',c.relname,'type',format_type(s.seqtypid,NULL),
     'start',s.seqstart,'inc',s.seqincrement,'min',s.seqmin,'max',s.seqmax,'cache',s.seqcache,'cycle',s.seqcycle,
     'identity',EXISTS(SELECT 1 FROM pg_depend d WHERE d.objid=c.oid AND d.deptype='i'),
     'owned',(SELECT jsonb_build_object('table',tn.nspname||'.'||t.relname,'column',a.attname) FROM pg_depend d
        JOIN pg_class t ON t.oid=d.refobjid JOIN pg_namespace tn ON tn.oid=t.relnamespace
        JOIN pg_attribute a ON a.attrelid=t.oid AND a.attnum=d.refobjsubid WHERE d.objid=c.oid AND d.deptype='a' LIMIT 1),
     'acl',c.relacl::text)),'[]')
   FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace JOIN pg_sequence s ON s.seqrelid=c.oid WHERE c.relnamespace=ANY(ns)),
  'tables', (SELECT coalesce(jsonb_agg(jsonb_build_object('schema',n.nspname,'name',c.relname,'kind',c.relkind,
     'rls',c.relrowsecurity,'forcerls',c.relforcerowsecurity,'acl',c.relacl::text,'owner',c.relowner::regrole::text,
     'partkey',CASE WHEN c.relkind='p' THEN pg_get_partkeydef(c.oid) END,
     'partof',(SELECT pn.nspname||'.'||p.relname FROM pg_inherits i JOIN pg_class p ON p.oid=i.inhparent JOIN pg_namespace pn ON pn.oid=p.relnamespace WHERE i.inhrelid=c.oid LIMIT 1),
     'partbound',CASE WHEN c.relispartition THEN pg_get_expr(c.relpartbound,c.oid) END,
     'columns',(SELECT jsonb_agg(jsonb_build_object('name',a.attname,'type',format_type(a.atttypid,a.atttypmod),
        'notnull',a.attnotnull,'identity',a.attidentity,'generated',a.attgenerated,
        'default',(SELECT pg_get_expr(d.adbin,d.adrelid) FROM pg_attrdef d WHERE d.adrelid=a.attrelid AND d.adnum=a.attnum),
        'collation',CASE WHEN a.attcollation<>0 AND a.attcollation<>(SELECT typcollation FROM pg_type WHERE oid=a.atttypid) THEN (SELECT collname FROM pg_collation WHERE oid=a.attcollation) END,
        'acl',a.attacl::text) ORDER BY a.attnum)
       FROM pg_attribute a WHERE a.attrelid=c.oid AND a.attnum>0 AND NOT a.attisdropped),
     'constraints',(SELECT jsonb_agg(jsonb_build_object('name',k.conname,'type',k.contype,'def',pg_get_constraintdef(k.oid)) ORDER BY k.contype,k.conname)
       FROM pg_constraint k WHERE k.conrelid=c.oid AND k.conislocal),
     'indexes',(SELECT jsonb_agg(pg_get_indexdef(i.indexrelid) ORDER BY i.indexrelid) FROM pg_index i
       WHERE i.indrelid=c.oid AND NOT EXISTS(SELECT 1 FROM pg_constraint k WHERE k.conindid=i.indexrelid AND k.contype IN ('p','u','x'))
        AND NOT EXISTS(SELECT 1 FROM pg_inherits ih WHERE ih.inhrelid=i.indexrelid)),
     'triggers',(SELECT jsonb_agg(pg_get_triggerdef(g.oid) ORDER BY g.tgname) FROM pg_trigger g WHERE g.tgrelid=c.oid AND NOT g.tgisinternal),
     'policies',(SELECT jsonb_agg(jsonb_build_object('name',p.polname,'cmd',p.polcmd,'permissive',p.polpermissive,
        'roles',(SELECT jsonb_agg(CASE WHEN r=0 THEN 'public' ELSE r::regrole::text END) FROM unnest(p.polroles) r),
        'using',pg_get_expr(p.polqual,p.polrelid),'check',pg_get_expr(p.polwithcheck,p.polrelid)) ORDER BY p.polname)
       FROM pg_policy p WHERE p.polrelid=c.oid))),'[]')
   FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace WHERE c.relnamespace=ANY(ns) AND c.relkind IN ('r','p')),
  'views', (SELECT coalesce(jsonb_agg(jsonb_build_object('schema',n.nspname,'name',c.relname,'kind',c.relkind,
     'def',pg_get_viewdef(c.oid),'acl',c.relacl::text,'options',c.reloptions::text,
     'indexes',(SELECT jsonb_agg(pg_get_indexdef(i.indexrelid)) FROM pg_index i WHERE i.indrelid=c.oid))),'[]')
   FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace WHERE c.relnamespace=ANY(ns) AND c.relkind IN ('v','m')),
  'functions', (SELECT coalesce(jsonb_agg(jsonb_build_object('sig',p.oid::regprocedure::text,'kind',p.prokind,
     'def',pg_get_functiondef(p.oid),'acl',p.proacl::text,'owner',p.proowner::regrole::text) ORDER BY p.oid),'[]')
   FROM pg_proc p WHERE p.pronamespace=ANY(ns) AND p.prokind IN ('f','p','w')
    AND NOT EXISTS(SELECT 1 FROM pg_depend d WHERE d.objid=p.oid AND d.deptype='e')),
  'aggregates', (SELECT coalesce(jsonb_agg(p.oid::regprocedure::text),'[]') FROM pg_proc p WHERE p.pronamespace=ANY(ns) AND p.prokind='a'),
  'default_acl', (SELECT coalesce(jsonb_agg(jsonb_build_object('role',d.defaclrole::regrole::text,'schema',n.nspname,'type',d.defaclobjtype,'acl',d.defaclacl::text)),'[]')
   FROM pg_default_acl d LEFT JOIN pg_namespace n ON n.oid=d.defaclnamespace),
  'extensions', (SELECT jsonb_agg(jsonb_build_object('name',e.extname,'version',e.extversion,'schema',n.nspname)) FROM pg_extension e JOIN pg_namespace n ON n.oid=e.extnamespace),
  'rowcounts', (SELECT jsonb_object_agg(n.nspname||'.'||c.relname,c.reltuples) FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace WHERE c.relnamespace=ANY(ns) AND c.relkind IN ('r','p'))
 );
END
$function$;
REVOKE ALL ON FUNCTION public.qa_lab_schema_export_20261208() FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.qa_lab_schema_export_20261208() TO authenticated;
