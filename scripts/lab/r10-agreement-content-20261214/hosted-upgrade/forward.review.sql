BEGIN;
SET LOCAL search_path=pg_catalog;
SET LOCAL timezone='UTC';
SET LOCAL lock_timeout='5s';
SET LOCAL statement_timeout='120s';
DO $target$ BEGIN
 IF current_user<>'postgres' OR current_database()<>'postgres'
 OR current_setting('server_version_num')::integer/10000<>17
 OR (SELECT count(*) FROM uskoci_lab.environment_marker)<>1
 OR NOT EXISTS(SELECT 1 FROM uskoci_lab.environment_marker WHERE project_ref='fvyqqudqvizjrxaflhex'
 AND purpose='ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION')
 THEN RAISE EXCEPTION 'AGREEMENT_HOSTED_WRONG_TARGET';END IF;
 IF current_setting('check_function_bodies')<>'on'
 THEN RAISE EXCEPTION 'AGREEMENT_HOSTED_BODY_CHECKS_REQUIRED';END IF;
 IF private.retention_ai_source_ready() IS DISTINCT FROM false
 OR private.retention_execution_binding() IS NOT NULL OR private.data_export_policy_binding() IS NOT NULL
 OR private.closure_binding_v5() IS NOT NULL OR private.closure_erasure_binding_v5() IS NOT NULL
 THEN RAISE EXCEPTION 'AGREEMENT_HOSTED_REQUIRES_UNBOUND_SOURCE';END IF;
 IF EXISTS(SELECT 1 FROM private.closure_executions_v5 WHERE state<>'CLOSED')
 OR EXISTS(SELECT 1 FROM private.retention_jobs WHERE status='CLAIMED' AND lease_until>clock_timestamp())
 OR EXISTS(SELECT 1 FROM private.retention_storage_actions WHERE state='DISPATCHED')
 THEN RAISE EXCEPTION 'AGREEMENT_HOSTED_ACTIVE_PRIVACY_WORK';END IF;
END $target$;
DO $engine$ BEGIN
 IF current_setting('server_version_num')::integer<>170011
 OR current_setting('composite_type_mismatch',true) IS DISTINCT FROM NULL
 THEN RAISE EXCEPTION 'AGREEMENT_HOSTED_ENGINE_CHANGED';END IF;
END $engine$;
DO $ledger$ BEGIN IF EXISTS(SELECT 1 FROM supabase_migrations.schema_migrations WHERE name='r10_agreement_content_20261214') THEN RAISE EXCEPTION 'AGREEMENT_HOSTED_ALREADY_APPLIED';END IF;END $ledger$;
LOCK TABLE private.retention_jobs,private.retention_storage_actions,public.agreement_execution IN ACCESS EXCLUSIVE MODE;
DO $catalog$ DECLARE actual jsonb;observed jsonb;expected jsonb;entry record;BEGIN
WITH app_namespaces AS MATERIALIZED (
  SELECT oid, nspname FROM pg_namespace
  WHERE nspname IN ('public', 'private', 'rls_private')
), app_relations AS MATERIALIZED (
  SELECT c.*, n.nspname
  FROM pg_class c JOIN app_namespaces n ON n.oid = c.relnamespace
  WHERE c.relkind IN ('r', 'p', 'v', 'm', 'f', 'S', 'c')
), managed_relations AS MATERIALIZED (
  SELECT c.*, n.nspname
  FROM pg_class c JOIN pg_namespace n ON n.oid = c.relnamespace
  WHERE (n.nspname = 'auth' AND c.relname IN
    ('users', 'identities', 'sessions', 'refresh_tokens'))
    OR (n.nspname = 'storage' AND c.relname = 'objects')
    OR (n.nspname = 'realtime' AND c.relname = 'messages')
), target_relations AS MATERIALIZED (
  SELECT * FROM app_relations UNION ALL SELECT * FROM managed_relations
), relation_rows AS MATERIALIZED (
  SELECT c.nspname AS schema, c.relname AS name, c.relkind AS kind,
    pg_get_userbyid(c.relowner) AS owner, c.relacl::text AS acl,
    c.relrowsecurity AS rls, c.relforcerowsecurity AS force_rls,
    c.relpersistence AS persistence, c.relispartition AS is_partition,
    c.relreplident AS replica_identity, c.reloptions AS options,
    am.amname AS access_method,
    (SELECT spcname FROM pg_tablespace WHERE oid = c.reltablespace) AS tablespace,
    (SELECT coalesce(jsonb_agg(jsonb_build_object(
      'position', a.attnum, 'name', a.attname,
      'type', format_type(a.atttypid, a.atttypmod),
      'not_null', a.attnotnull, 'identity', a.attidentity,
      'generated', a.attgenerated, 'acl', a.attacl::text,
      'collation', CASE WHEN a.attcollation = 0 THEN NULL
        ELSE a.attcollation::regcollation::text END,
      'storage', a.attstorage, 'compression', a.attcompression,
      'default_or_generated', pg_get_expr(d.adbin, d.adrelid, true)
    ) ORDER BY a.attnum), '[]'::jsonb)
      FROM pg_attribute a LEFT JOIN pg_attrdef d
        ON d.adrelid = a.attrelid AND d.adnum = a.attnum
      WHERE a.attrelid = c.oid AND a.attnum > 0 AND NOT a.attisdropped) AS columns,
    (SELECT coalesce(jsonb_agg(a.attnum ORDER BY a.attnum), '[]'::jsonb)
      FROM pg_attribute a WHERE a.attrelid = c.oid
        AND a.attnum > 0 AND a.attisdropped) AS dropped_column_positions
  FROM target_relations c LEFT JOIN pg_am am ON am.oid = c.relam
), function_rows AS MATERIALIZED (
  SELECT n.nspname AS schema, p.proname AS name,
    pg_get_function_identity_arguments(p.oid) AS identity_arguments,
    pg_get_function_result(p.oid) AS returns, p.prokind AS kind,
    l.lanname AS language, pg_get_userbyid(p.proowner) AS owner,
    p.prosecdef AS security_definer, p.provolatile AS volatility,
    p.proisstrict AS strict, p.proparallel AS parallel,
    p.proleakproof AS leakproof, p.proretset AS returns_set,
    p.procost AS cost, p.prorows AS rows, p.proconfig AS settings,
    p.proacl::text AS acl, p.pronargdefaults AS default_argument_count,
    md5(pg_get_function_arguments(p.oid)) AS pinned_arguments_md5,
    md5(p.prosrc) AS body_md5, length(p.prosrc) AS body_chars,
    md5(pg_get_functiondef(p.oid)) AS pinned_definition_md5,
    CASE WHEN p.prosupport = 0 THEN NULL
      ELSE p.prosupport::regprocedure::text END AS support_function,
    (SELECT coalesce(jsonb_agg(jsonb_build_object(
      'role', r.rolname, 'execute', has_function_privilege(r.oid, p.oid, 'EXECUTE'),
      'schema_usage', has_schema_privilege(r.oid, n.oid, 'USAGE')
    ) ORDER BY r.rolname), '[]'::jsonb)
      FROM pg_roles r WHERE r.rolname IN
        ('anon', 'authenticated', 'authenticator', 'service_role')) AS effective_access
  FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace
    JOIN pg_language l ON l.oid = p.prolang
  WHERE (n.nspname IN ('public', 'private', 'rls_private')
    OR (n.nspname = 'auth' AND p.proname IN ('uid', 'jwt', 'role', 'email')))
    AND p.prokind IN ('f', 'p')
), constraint_rows AS MATERIALIZED (
  SELECT c.nspname AS schema, c.relname AS relation, co.conname AS name,
    co.contype AS kind, co.condeferrable AS deferrable,
    co.condeferred AS initially_deferred, co.convalidated AS validated,
    co.connoinherit AS no_inherit,
    pg_get_constraintdef(co.oid, true) AS definition
  FROM pg_constraint co JOIN target_relations c ON c.oid = co.conrelid
), index_rows AS MATERIALIZED (
  SELECT c.nspname AS schema, c.relname AS relation, x.relname AS name,
    pg_get_indexdef(i.indexrelid) AS definition, x.reloptions AS options,
    i.indisunique AS is_unique, i.indisprimary AS is_primary,
    i.indisexclusion AS is_exclusion, i.indnullsnotdistinct AS nulls_not_distinct,
    i.indisvalid AS valid, i.indisready AS ready, i.indislive AS live,
    i.indimmediate AS immediate, i.indisreplident AS replica_identity,
    (SELECT coalesce(jsonb_agg(co.conname ORDER BY co.conname), '[]'::jsonb)
      FROM pg_constraint co WHERE co.conindid = i.indexrelid
        AND co.conrelid = c.oid AND co.contype IN ('p', 'u', 'x')) AS constraints
  FROM pg_index i JOIN target_relations c ON c.oid = i.indrelid
    JOIN pg_class x ON x.oid = i.indexrelid
), policy_rows AS MATERIALIZED (
  SELECT c.nspname AS schema, c.relname AS relation, p.polname AS name,
    p.polcmd AS command, p.polpermissive AS permissive,
    (SELECT jsonb_agg(CASE WHEN r = 0 THEN 'PUBLIC'
      ELSE pg_get_userbyid(r) END ORDER BY CASE WHEN r = 0 THEN 'PUBLIC'
      ELSE pg_get_userbyid(r) END) FROM unnest(p.polroles) r) AS roles,
    pg_get_expr(p.polqual, p.polrelid, true) AS using_expression,
    pg_get_expr(p.polwithcheck, p.polrelid, true) AS with_check_expression
  FROM pg_policy p JOIN target_relations c ON c.oid = p.polrelid
), trigger_rows AS MATERIALIZED (
  SELECT n.nspname AS schema, c.relname AS relation, t.tgname AS name,
    pg_get_triggerdef(t.oid, true) AS definition, t.tgenabled AS enabled,
    t.tgfoid::regprocedure::text AS function_signature,
    t.tgdeferrable AS deferrable, t.tginitdeferred AS initially_deferred
  FROM pg_trigger t JOIN pg_class c ON c.oid = t.tgrelid
    JOIN pg_namespace n ON n.oid = c.relnamespace
    JOIN pg_proc f ON f.oid = t.tgfoid
    JOIN pg_namespace fn ON fn.oid = f.pronamespace
  WHERE NOT t.tgisinternal AND (c.oid IN (SELECT oid FROM target_relations)
    OR fn.nspname IN ('public', 'private', 'rls_private'))
), schema_rows AS MATERIALIZED (
  SELECT nspname AS name, pg_get_userbyid(nspowner) AS owner, nspacl::text AS acl
  FROM pg_namespace WHERE nspname IN ('public', 'private', 'rls_private',
    'auth', 'storage', 'realtime', 'extensions', 'graphql_public')
), membership_rows AS MATERIALIZED (
  SELECT pg_get_userbyid(m.roleid) AS role, pg_get_userbyid(m.member) AS member,
    pg_get_userbyid(m.grantor) AS grantor, m.admin_option,
    m.inherit_option, m.set_option
  FROM pg_auth_members m
), default_acl_rows AS MATERIALIZED (
  SELECT pg_get_userbyid(d.defaclrole) AS owner,
    CASE WHEN d.defaclnamespace = 0 THEN NULL
      ELSE d.defaclnamespace::regnamespace::text END AS schema,
    d.defaclobjtype AS kind, d.defaclacl::text AS acl
  FROM pg_default_acl d
), safe_setting_rows AS MATERIALIZED (
  SELECT CASE WHEN s.setdatabase = 0 THEN NULL
      ELSE (SELECT datname FROM pg_database WHERE oid = s.setdatabase) END AS database,
    CASE WHEN s.setrole = 0 THEN NULL ELSE pg_get_userbyid(s.setrole) END AS role,
    x.setting
  FROM pg_db_role_setting s CROSS JOIN LATERAL unnest(s.setconfig) x(setting)
  WHERE split_part(x.setting, '=', 1) IN ('search_path', 'pgrst.db_schemas',
    'pgrst.db_extra_search_path', 'pgrst.db_pre_request', 'pgrst.db_root_spec',
    'statement_timeout', 'idle_in_transaction_session_timeout', 'lock_timeout',
    'default_transaction_read_only')
), catalog_sections AS (
  SELECT 'application_relations' AS name,
    coalesce(jsonb_agg(to_jsonb(r) ORDER BY schema, name), '[]'::jsonb) AS items
    FROM relation_rows r WHERE schema IN ('public', 'private', 'rls_private')
  UNION ALL SELECT 'managed_relation_contract',
    coalesce(jsonb_agg(to_jsonb(r) ORDER BY schema, name), '[]'::jsonb)
    FROM relation_rows r WHERE schema IN ('auth', 'storage', 'realtime')
  UNION ALL SELECT 'constraints',
    coalesce(jsonb_agg(to_jsonb(r) ORDER BY schema, relation, name), '[]'::jsonb) FROM constraint_rows r
  UNION ALL SELECT 'indexes',
    coalesce(jsonb_agg(to_jsonb(r) ORDER BY schema, relation, name), '[]'::jsonb) FROM index_rows r
  UNION ALL SELECT 'policies',
    coalesce(jsonb_agg(to_jsonb(r) ORDER BY schema, relation, name), '[]'::jsonb) FROM policy_rows r
  UNION ALL SELECT 'triggers',
    coalesce(jsonb_agg(to_jsonb(r) ORDER BY schema, relation, name), '[]'::jsonb) FROM trigger_rows r
  UNION ALL SELECT 'function_inventory',
    coalesce(jsonb_agg(to_jsonb(r) ORDER BY schema, name, identity_arguments), '[]'::jsonb) FROM function_rows r
  UNION ALL SELECT 'schemas',
    coalesce(jsonb_agg(to_jsonb(r) ORDER BY name), '[]'::jsonb) FROM schema_rows r
  UNION ALL SELECT 'memberships',
    coalesce(jsonb_agg(to_jsonb(r) ORDER BY role, member, grantor), '[]'::jsonb) FROM membership_rows r
  UNION ALL SELECT 'default_acl',
    coalesce(jsonb_agg(to_jsonb(r) ORDER BY owner, schema, kind), '[]'::jsonb) FROM default_acl_rows r
  UNION ALL SELECT 'safe_role_settings',
    coalesce(jsonb_agg(to_jsonb(r) ORDER BY database, role, setting), '[]'::jsonb) FROM safe_setting_rows r
)
SELECT jsonb_build_object(
  'unit', 'R01_BOOTSTRAP_METADATA_ONLY', 'format_version', 3,
  'captured_at', statement_timestamp(), 'database_name', current_database(),
  'session_role', session_user, 'server_version', current_setting('server_version'),
  'server_version_num', current_setting('server_version_num')::integer,
  'transaction_read_only', current_setting('transaction_read_only'),
  'normalization', jsonb_build_object('search_path', current_setting('search_path'),
    'section_hash', 'md5(ordered JSONB array::text); no OIDs or observation times',
    'rev10_comparison', 'body_md5 is directly comparable; full DDL/expression hashes use a new pinned-path format'),
  'limitations', jsonb_build_array(
    'Metadata capture only; full schema parity and Auth/PostgREST behavior are NOT verified.',
    'No application/Auth data, sequence state, migration-ledger rows, provider settings or hosted service versions are read.',
    'Managed relation metadata describes a contract, not permission to replace managed schemas.',
    'Role/managed-platform differences require explicit review; a section mismatch is not permission to copy hosted operational roles.',
    'Text-function dependency completeness, reference fixtures and closure readiness remain separate checks.'
  ),
  'required_objects', jsonb_build_object(
    'needs', to_regclass('public.needs') IS NOT NULL,
    'auth_users', to_regclass('auth.users') IS NOT NULL,
    'auth_identities', to_regclass('auth.identities') IS NOT NULL,
    'authenticator', EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'authenticator'),
    'closure_pre_request', to_regprocedure('public.rpc_closure_api_guard()') IS NOT NULL),
  'normalized_sections', (SELECT jsonb_object_agg(name, jsonb_build_object(
    'row_count', jsonb_array_length(items), 'md5', md5(items::text)) ORDER BY name) FROM catalog_sections),
  -- Full metadata rows make a differing digest diagnosable and allow a faithful
  -- disposable bootstrap. Keep the output in the private evidence store; source
  -- definitions/defaults may include operational literals and require review
  -- before any derived schema is published. No business rows are selected.
  'catalog_sections', (SELECT jsonb_object_agg(name, items ORDER BY name) FROM catalog_sections),
  'function_definitions', (SELECT coalesce(jsonb_agg(jsonb_build_object(
    'schema', n.nspname, 'name', p.proname,
    'identity_arguments', pg_get_function_identity_arguments(p.oid),
    'definition', pg_get_functiondef(p.oid)
  ) ORDER BY n.nspname, p.proname, pg_get_function_identity_arguments(p.oid)), '[]'::jsonb)
    FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace
    WHERE (n.nspname IN ('public', 'private', 'rls_private')
      OR (n.nspname = 'auth' AND p.proname IN ('uid', 'jwt', 'role', 'email')))
      AND p.prokind IN ('f', 'p')),
  'function_inventory', (SELECT items FROM catalog_sections WHERE name = 'function_inventory'),
  'view_definitions', (SELECT coalesce(jsonb_agg(jsonb_build_object(
    'schema', c.nspname, 'name', c.relname,
    'definition', pg_get_viewdef(c.oid, true)
  ) ORDER BY c.nspname, c.relname), '[]'::jsonb)
    FROM app_relations c WHERE c.relkind = 'v'),
  'schemas', (SELECT items FROM catalog_sections WHERE name = 'schemas'),
  'memberships', (SELECT items FROM catalog_sections WHERE name = 'memberships'),
  'default_acl', (SELECT items FROM catalog_sections WHERE name = 'default_acl'),
  'safe_role_settings', (SELECT items FROM catalog_sections WHERE name = 'safe_role_settings'),
  'roles', (SELECT coalesce(jsonb_agg(jsonb_build_object(
    'name', rolname, 'superuser', rolsuper, 'inherit', rolinherit,
    'bypassrls', rolbypassrls, 'canlogin', rolcanlogin,
    'createrole', rolcreaterole, 'createdb', rolcreatedb,
    'replication', rolreplication) ORDER BY rolname), '[]'::jsonb) FROM pg_roles),
  'extensions', (SELECT coalesce(jsonb_agg(jsonb_build_object(
    'name', e.extname, 'schema', n.nspname, 'version', e.extversion,
    'owner', pg_get_userbyid(e.extowner), 'relocatable', e.extrelocatable
  ) ORDER BY e.extname), '[]'::jsonb)
    FROM pg_extension e JOIN pg_namespace n ON n.oid = e.extnamespace),
  'sequences', (SELECT coalesce(jsonb_agg(jsonb_build_object(
    'schema', c.nspname, 'name', c.relname, 'type', format_type(s.seqtypid, NULL),
    -- Decimal strings preserve all bigint bits through JSON/JavaScript transport.
    'start', s.seqstart::text, 'increment', s.seqincrement::text, 'min', s.seqmin::text,
    'max', s.seqmax::text, 'cache', s.seqcache::text, 'cycle', s.seqcycle,
    'owned_by', (SELECT coalesce(jsonb_agg(jsonb_build_object(
      'schema', n.nspname, 'relation', t.relname, 'column', a.attname,
      'dependency_kind', d.deptype) ORDER BY n.nspname, t.relname, a.attname), '[]'::jsonb)
      FROM pg_depend d JOIN pg_class t ON t.oid = d.refobjid
        JOIN pg_namespace n ON n.oid = t.relnamespace
        JOIN pg_attribute a ON a.attrelid = t.oid AND a.attnum = d.refobjsubid
      WHERE d.classid = 'pg_class'::regclass AND d.objid = c.oid
        AND d.refclassid = 'pg_class'::regclass AND d.deptype IN ('a', 'i'))
  ) ORDER BY c.nspname, c.relname), '[]'::jsonb)
    FROM pg_sequence s JOIN app_relations c ON c.oid = s.seqrelid),
  'event_triggers', (SELECT coalesce(jsonb_agg(jsonb_build_object(
    'name', evtname, 'event', evtevent, 'owner', pg_get_userbyid(evtowner),
    'function_signature', evtfoid::regprocedure::text,
    'enabled', evtenabled, 'tags', evttags) ORDER BY evtname), '[]'::jsonb) FROM pg_event_trigger),
  'needs_relation', (SELECT to_jsonb(r) FROM relation_rows r WHERE schema = 'public' AND name = 'needs'),
  'needs_policies', (SELECT coalesce(jsonb_agg(to_jsonb(r) ORDER BY name), '[]'::jsonb)
    FROM policy_rows r WHERE schema = 'public' AND relation = 'needs'),
  'needs_column_select', (SELECT coalesce(jsonb_agg(jsonb_build_object(
    'role', r.rolname, 'column', a.attname,
    'table_select', has_table_privilege(r.oid, c.oid, 'SELECT'),
    'effective_select', has_column_privilege(r.oid, c.oid, a.attnum, 'SELECT')
  ) ORDER BY r.rolname, a.attnum), '[]'::jsonb)
    FROM app_relations c JOIN pg_attribute a ON a.attrelid = c.oid
      CROSS JOIN pg_roles r
    WHERE c.nspname = 'public' AND c.relname = 'needs'
      AND a.attnum > 0 AND NOT a.attisdropped
      AND r.rolname IN ('anon', 'authenticated', 'authenticator', 'service_role')),
  'managed_auth_relations', (SELECT coalesce(jsonb_agg(to_jsonb(r) ORDER BY name), '[]'::jsonb)
    FROM relation_rows r WHERE schema = 'auth'),
  'managed_auth_constraints', (SELECT coalesce(jsonb_agg(to_jsonb(r) ORDER BY relation, name), '[]'::jsonb)
    FROM constraint_rows r WHERE schema = 'auth'),
  'managed_auth_triggers', (SELECT coalesce(jsonb_agg(to_jsonb(r) ORDER BY relation, name), '[]'::jsonb)
    FROM trigger_rows r WHERE schema = 'auth'),
  'unsupported_shapes', jsonb_build_object(
    'nonordinary_application_relations', (SELECT coalesce(jsonb_agg(jsonb_build_object(
      'schema', nspname, 'name', relname, 'kind', relkind,
      'persistence', relpersistence, 'is_partition', relispartition)
      ORDER BY nspname, relname), '[]'::jsonb) FROM app_relations
      WHERE relkind NOT IN ('r', 'S', 'v') OR relpersistence <> 'p' OR relispartition),
    'inheritance', (SELECT coalesce(jsonb_agg(jsonb_build_object(
      'child', i.inhrelid::regclass::text, 'parent', i.inhparent::regclass::text,
      'sequence', i.inhseqno) ORDER BY i.inhrelid::regclass::text, i.inhseqno), '[]'::jsonb)
      FROM pg_inherits i WHERE i.inhrelid IN (SELECT oid FROM app_relations)
        OR i.inhparent IN (SELECT oid FROM app_relations)),
    'rewrite_rules', (SELECT coalesce(jsonb_agg(jsonb_build_object(
      'relation', r.ev_class::regclass::text, 'name', r.rulename,
      'definition_md5', md5(pg_get_ruledef(r.oid, true)))
      ORDER BY r.ev_class::regclass::text, r.rulename), '[]'::jsonb)
      FROM pg_rewrite r WHERE r.ev_class IN (SELECT oid FROM app_relations)
        AND NOT (r.rulename = '_RETURN' AND EXISTS (
          SELECT 1 FROM app_relations c WHERE c.oid = r.ev_class AND c.relkind = 'v'))),
    'custom_types', (SELECT coalesce(jsonb_agg(jsonb_build_object(
      'schema', n.nspname, 'name', t.typname, 'kind', t.typtype)
      ORDER BY n.nspname, t.typname), '[]'::jsonb)
      FROM pg_type t JOIN app_namespaces n ON n.oid = t.typnamespace
      WHERE t.typtype IN ('e', 'd', 'r', 'm') OR (t.typtype = 'b' AND t.typelem = 0)
        OR (t.typtype = 'c'
        AND EXISTS (SELECT 1 FROM pg_class c WHERE c.oid = t.typrelid AND c.relkind = 'c'))),
    'collations', (SELECT coalesce(jsonb_agg(jsonb_build_object(
      'schema', n.nspname, 'name', c.collname)
      ORDER BY n.nspname, c.collname), '[]'::jsonb)
      FROM pg_collation c JOIN app_namespaces n ON n.oid = c.collnamespace),
    'operators', (SELECT coalesce(jsonb_agg(jsonb_build_object(
      'schema', n.nspname, 'name', o.oprname,
      'left_type', CASE WHEN o.oprleft = 0 THEN NULL ELSE format_type(o.oprleft, NULL) END,
      'right_type', CASE WHEN o.oprright = 0 THEN NULL ELSE format_type(o.oprright, NULL) END)
      ORDER BY n.nspname, o.oprname, o.oprleft::regtype::text, o.oprright::regtype::text), '[]'::jsonb)
      FROM pg_operator o JOIN app_namespaces n ON n.oid = o.oprnamespace),
    'casts', (SELECT coalesce(jsonb_agg(jsonb_build_object(
      'source', format_type(c.castsource, NULL), 'target', format_type(c.casttarget, NULL),
      'context', c.castcontext, 'method', c.castmethod)
      ORDER BY format_type(c.castsource, NULL), format_type(c.casttarget, NULL)), '[]'::jsonb)
      FROM pg_cast c JOIN pg_type s ON s.oid = c.castsource JOIN pg_type t ON t.oid = c.casttarget
      WHERE s.typnamespace IN (SELECT oid FROM app_namespaces)
        OR t.typnamespace IN (SELECT oid FROM app_namespaces)),
    'aggregate_or_window_functions', (SELECT coalesce(jsonb_agg(jsonb_build_object(
      'schema', n.nspname, 'name', p.proname, 'kind', p.prokind,
      'arguments', pg_get_function_identity_arguments(p.oid))
      ORDER BY n.nspname, p.proname, pg_get_function_identity_arguments(p.oid)), '[]'::jsonb)
      FROM pg_proc p JOIN app_namespaces n ON n.oid = p.pronamespace
      WHERE p.prokind NOT IN ('f', 'p'))
  )
) INTO actual;
SELECT jsonb_object_agg(key,jsonb_build_object('row_count',jsonb_array_length(value),'sha256',encode(sha256(convert_to(value::text,'UTF8')),'hex'))) INTO observed FROM jsonb_each(actual->'catalog_sections');
expected:='{"application_relations":{"row_count":170,"sha256":"7c4e105715d91bcf5ecf9aa461ac7c90b18ba08d75494ea1d7964a7514bfb684"},"constraints":{"row_count":1184,"sha256":"e32fcc445ba301ab941cf09755631b4fcfe48caea07e3824f43db79d4ce3fc36"},"default_acl":{"row_count":27,"sha256":"99d917a1a8dbc30f8ec80abd241d1ae069528e6fd1a018c40648e45c38762ac2"},"function_inventory":{"row_count":801,"sha256":"0046dffb9e0a8f22cf1f00cbbe575437026de684d00be131ff577beea1277af9"},"indexes":{"row_count":424,"sha256":"ed14fd0329b7531adcccfd0b6426dfab0baa27ed793af12c3ef5a629cbfa4e13"},"managed_relation_contract":{"row_count":6,"sha256":"0db79d616bfcaeea256d0f21db75e102c6a8341082feab0a2256dadad38634a1"},"memberships":{"row_count":24,"sha256":"402cb405ac97706ddf9990f5589b0f9b7c664e093b05032a45462f519a7c9321"},"policies":{"row_count":88,"sha256":"37acd7699ea3ab74a68b05e258a9cd69ab42d55f5a3d016bc3cfc37d1a6459f5"},"safe_role_settings":{"row_count":13,"sha256":"4392b0f53c75e6ee94fff2fa225ad1a2efb40b002d54f71cc76ca1632a77674e"},"schemas":{"row_count":8,"sha256":"2a58e6949effb453673c59514e121987bc67d66101dab47876c7bc672f178ce9"},"triggers":{"row_count":178,"sha256":"bd57a830e81cb25f8caa196601a070163e4ff5ae098bb6cb06992323fadde5ed"}}'::jsonb;
IF observed IS DISTINCT FROM expected THEN RAISE EXCEPTION 'AGREEMENT_HOSTED_FULL_CATALOG_DRIFT' USING DETAIL='QUALIFIED797';END IF;
FOR entry IN SELECT * FROM jsonb_each_text('{"event_triggers":"ed22376d551ccd4a1c76740b83d57b476dfca81643f95dfdace6044cd7530c74","function_definitions":"0494a4304ff0745bc5a9034eb6401b0632538c3870822a4e43b3e2b76ed3de90","sequences":"06f86dc6d418a8471afa428b772b61fc49e04a22df20454a608b6a053e66fe70","view_definitions":"4f53cda18c2baa0c0354bb5f9a3ecbe5ed12ab4d8e11ba873c2f11161202b945"}'::jsonb) LOOP
 IF encode(sha256(convert_to((actual->entry.key)::text,'UTF8')),'hex') IS DISTINCT FROM entry.value THEN RAISE EXCEPTION 'AGREEMENT_HOSTED_EXTRA_METADATA_DRIFT' USING DETAIL=entry.key;END IF;
END LOOP;END $catalog$;
CREATE TEMP TABLE agreement_hosted_before ON COMMIT DROP AS SELECT (SELECT coalesce(jsonb_agg(jsonb_build_object('relation',c.oid::regclass::text,'relnatts',c.relnatts,'attributes',(SELECT jsonb_agg(to_jsonb(a) ORDER BY a.attnum) FROM pg_attribute a WHERE a.attrelid=c.oid)) ORDER BY c.oid::regclass::text),'[]'::jsonb) FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace WHERE n.nspname IN('public','private','rls_private') AND c.relkind IN('r','p','v','m')) physical,jsonb_build_object('sourceDigest',private.closure_source_digest_v5(),
 'schemaDigest',private.closure_schema_digest_v5_139(),'erasureDigest',private.closure_erasure_program_digest_v5(),
 'exportProjectionDigest',private.data_export_projection_sha_v5(),
 'sourceReady',private.retention_ai_source_ready(),'bindingsUnbound',
 private.retention_execution_binding() IS NULL AND private.data_export_policy_binding() IS NULL
 AND private.closure_binding_v5() IS NULL AND private.closure_erasure_binding_v5() IS NULL) seals;
-- Successor to the independently qualified 797-function source.
-- Existing retention queue and existing Storage worker remain the only owners.
ALTER TABLE private.retention_jobs
 ADD COLUMN agreement_id uuid,
 ADD COLUMN group_id uuid;
ALTER TABLE private.retention_jobs
 DROP CONSTRAINT retention_jobs_dataset_check,
 DROP CONSTRAINT retention_jobs_subject_check,
 DROP CONSTRAINT retention_jobs_attempt_number_check,
 DROP CONSTRAINT retention_jobs_mutation_certificate_check,
 ADD CONSTRAINT retention_jobs_dataset_check CHECK
  (dataset IN ('AI_ABANDONED_UNBOUND','NEED_TERMINAL_UNAGREED','AGREEMENT_MESSAGES')),
 ADD CONSTRAINT retention_jobs_subject_check CHECK (
  (dataset='AI_ABANDONED_UNBOUND' AND conversation_id IS NOT NULL AND need_id IS NULL
   AND agreement_id IS NULL AND group_id IS NULL AND phase='RETENTION_END')
  OR (dataset='NEED_TERMINAL_UNAGREED' AND conversation_id IS NULL AND need_id IS NOT NULL
   AND agreement_id IS NULL AND group_id IS NULL AND phase IN ('PURPOSE_END','RETENTION_END'))
  OR (dataset='AGREEMENT_MESSAGES' AND conversation_id IS NULL AND need_id IS NULL
   AND ((agreement_id IS NOT NULL) <> (group_id IS NOT NULL)) AND phase='RETENTION_END')),
 ADD CONSTRAINT retention_jobs_attempt_number_check CHECK
  (attempt_number>=1 AND (dataset IN ('NEED_TERMINAL_UNAGREED','AGREEMENT_MESSAGES') OR attempt_number<=5)),
 ADD CONSTRAINT retention_jobs_mutation_certificate_check CHECK
  (mutation_certificate IS NULL OR (dataset IN ('NEED_TERMINAL_UNAGREED','AGREEMENT_MESSAGES')
   AND status='CLAIMED' AND jsonb_typeof(mutation_certificate)='object' AND octet_length(mutation_certificate::text)<=8192)),
 ADD CONSTRAINT retention_jobs_account_agreement_key UNIQUE(account_id,agreement_id),
 ADD CONSTRAINT retention_jobs_account_group_key UNIQUE(account_id,group_id);
ALTER TABLE private.retention_storage_actions
 DROP CONSTRAINT retention_storage_actions_bucket_check,
 ADD CONSTRAINT retention_storage_actions_bucket_check CHECK(bucket IN ('profile-media','agreement-voice'));

CREATE INDEX agreement_execution_retention_completed_idx ON public.agreement_execution(completed_at,agreement_id)
 WHERE state='COMPLETED' AND completed_at IS NOT NULL;

-- Canonical cancellation clock only. This does not admit cancelled Agreements
-- to any periodic deletion rule; that policy interpretation remains separate.
ALTER TABLE public.agreement_execution
 ADD COLUMN cancelled_at timestamptz,
 ADD COLUMN cancelled_at_source text,
 ADD CONSTRAINT agreement_execution_cancelled_clock_check CHECK (
  (cancelled_at IS NULL AND cancelled_at_source IS NULL)
  OR (cancelled_at IS NOT NULL AND isfinite(cancelled_at) AND state='CANCELLED'
   AND cancelled_at_source IN('SERVER_TRANSITION','MATCHED_EVENT','MATCHED_MUTUAL_RECEIPT')));

-- Historical clocks require exact surviving canonical server evidence. There is
-- no updated_at fallback, observation-time backdating, or manufactured receipt.
WITH evidence AS (
 SELECT x.agreement_id,e.created_at AS at,'MATCHED_EVENT'::text AS source
 FROM public.agreement_execution x JOIN public.agreements a ON a.id=x.agreement_id
 JOIN public.user_activity_events e ON e.entity_id=a.id AND e.entity_type='AGREEMENT'
  AND e.event_type='AGREEMENT_CANCELLED' AND e.entity_version=a.current_version
  AND e.dedupe_key='agreement-cancelled:'||a.id::text
  AND e.recipient_user_id IN(a.requester_account_id,a.worker_account_id)
 WHERE a.status='CANCELLED' AND x.state='CANCELLED' AND x.agreement_version=a.current_version
  AND isfinite(e.created_at) AND e.created_at>=a.created_at AND e.created_at<=statement_timestamp()
 UNION ALL
 SELECT x.agreement_id,m.responded_at,'MATCHED_MUTUAL_RECEIPT'
 FROM public.agreement_execution x JOIN public.agreements a ON a.id=x.agreement_id
 JOIN private.agreement_mutual_cancellations_v1 m ON m.agreement_id=a.id AND m.agreement_version=a.current_version
  AND m.status='ACCEPTED' AND m.proposer_account_id IN(a.requester_account_id,a.worker_account_id)
  AND m.responder_account_id IN(a.requester_account_id,a.worker_account_id) AND m.proposer_account_id<>m.responder_account_id
 WHERE a.status='CANCELLED' AND x.state='CANCELLED' AND x.agreement_version=a.current_version
  AND m.responded_at IS NOT NULL AND isfinite(m.responded_at) AND m.responded_at>=m.created_at
  AND m.responded_at>=a.created_at AND m.responded_at<=statement_timestamp()
), exact AS (
 SELECT agreement_id,min(at) at,CASE WHEN bool_or(source='MATCHED_EVENT') THEN 'MATCHED_EVENT' ELSE 'MATCHED_MUTUAL_RECEIPT' END source
 FROM evidence GROUP BY agreement_id HAVING count(DISTINCT at)=1
  AND count(*) FILTER(WHERE source='MATCHED_EVENT')<=1 AND count(*) FILTER(WHERE source='MATCHED_MUTUAL_RECEIPT')<=1
)
UPDATE public.agreement_execution x SET cancelled_at=e.at,cancelled_at_source=e.source
 FROM exact e WHERE x.agreement_id=e.agreement_id AND x.cancelled_at IS NULL;

CREATE OR REPLACE FUNCTION private.agreement_execution_cancelled_clock_v1()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'pg_catalog'
AS $function$
BEGIN
 IF TG_OP='INSERT' THEN
  IF NEW.cancelled_at IS NOT NULL OR NEW.cancelled_at_source IS NOT NULL OR NEW.state='CANCELLED' THEN
   RAISE EXCEPTION 'AGREEMENT_CANCELLATION_CLOCK_INVALID' USING ERRCODE='55000';END IF;
  RETURN NEW;
 END IF;
 IF OLD.state='CANCELLED' AND NEW.state IS DISTINCT FROM OLD.state THEN
  RAISE EXCEPTION 'AGREEMENT_CANCELLATION_CLOCK_IMMUTABLE' USING ERRCODE='55000';END IF;
 IF OLD.cancelled_at IS NOT NULL THEN
  IF (NEW.agreement_id,NEW.agreement_version,NEW.cancelled_at,NEW.cancelled_at_source)
    IS DISTINCT FROM(OLD.agreement_id,OLD.agreement_version,OLD.cancelled_at,OLD.cancelled_at_source) THEN
   RAISE EXCEPTION 'AGREEMENT_CANCELLATION_CLOCK_IMMUTABLE' USING ERRCODE='55000';END IF;
  RETURN NEW;
 END IF;
 IF NEW.cancelled_at IS NOT NULL OR NEW.cancelled_at_source IS NOT NULL THEN
  RAISE EXCEPTION 'AGREEMENT_CANCELLATION_CLOCK_INVALID' USING ERRCODE='55000';END IF;
 IF OLD.state<>'CANCELLED' AND NEW.state='CANCELLED' THEN
  IF NOT EXISTS(SELECT 1 FROM public.agreements a WHERE a.id=NEW.agreement_id AND a.status='CANCELLED'
   AND a.current_version=NEW.agreement_version) THEN
   RAISE EXCEPTION 'AGREEMENT_CANCELLATION_CLOCK_INVALID' USING ERRCODE='55000';END IF;
  NEW.cancelled_at:=statement_timestamp();NEW.cancelled_at_source:='SERVER_TRANSITION';
 END IF;
 RETURN NEW;
END $function$;
REVOKE ALL ON FUNCTION private.agreement_execution_cancelled_clock_v1() FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION private.agreement_execution_cancelled_clock_v1() TO postgres;
CREATE TRIGGER agreement_execution_cancelled_clock_v1 BEFORE INSERT OR UPDATE ON public.agreement_execution
 FOR EACH ROW EXECUTE FUNCTION private.agreement_execution_cancelled_clock_v1();

CREATE OR REPLACE FUNCTION private.retention_agreement_binding()
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path TO 'pg_catalog' SET "TimeZone" TO 'UTC'
AS $function$
DECLARE b jsonb;m jsonb;
BEGIN
 b:=private.retention_execution_binding();IF b IS NULL THEN RETURN NULL;END IF;
 SELECT retention_execution->'agreementMessages' INTO m FROM private.retention_policy_sets WHERE id=(b->>'policyId')::uuid;
 IF m IS DISTINCT FROM '{"schemaVersion":1,"adapterVersion":"R53_AGREEMENT_MESSAGES_COMPLETED_V1","dataset":"AGREEMENT_MESSAGES","dataClass":"AGREEMENT_MESSAGES","action":"REDACT_CONTENT_AND_DELETE_MEDIA","trigger":"CANONICAL_COMPLETED_AGREEMENT","calendarYears":1,"calendarZone":"UTC"}'::jsonb
 OR NOT EXISTS(SELECT 1 FROM private.retention_data_classes WHERE code='AGREEMENT_MESSAGES' AND active AND required)
 OR NOT EXISTS(SELECT 1 FROM private.retention_policy_rules WHERE policy_id=(b->>'policyId')::uuid AND data_class='AGREEMENT_MESSAGES')
 THEN RETURN NULL;END IF;
 RETURN (b-'retentionSeconds')||jsonb_build_object('dataset','AGREEMENT_MESSAGES','calendarYears',1,'calendarZone','UTC');
END $function$;

CREATE OR REPLACE FUNCTION private.retention_agreement_candidate(p_agreement_id uuid,p_group_id uuid,p_account_id uuid)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path TO 'pg_catalog' SET "TimeZone" TO 'UTC'
AS $function$
DECLARE a public.agreements;x public.agreement_execution;g private.group_conversations_v5;n public.needs;
 s jsonb;members jsonb;parties jsonb;finished timestamptz;due timestamptz;
BEGIN
 IF p_account_id IS NULL OR ((p_agreement_id IS NOT NULL)=(p_group_id IS NOT NULL)) THEN RETURN NULL;END IF;
 IF p_agreement_id IS NOT NULL THEN
  SELECT * INTO a FROM public.agreements WHERE id=p_agreement_id;
  IF NOT FOUND OR a.status<>'COMPLETED' OR p_account_id NOT IN(a.requester_account_id,a.worker_account_id) THEN RETURN NULL;END IF;
  SELECT * INTO x FROM public.agreement_execution WHERE agreement_id=a.id;
  IF NOT FOUND OR x.state<>'COMPLETED' OR x.agreement_version<>a.current_version OR x.completed_at IS NULL
   OR NOT isfinite(x.completed_at) OR x.completed_at>statement_timestamp() THEN RETURN NULL;END IF;
  finished:=x.completed_at;
  SELECT jsonb_agg(v ORDER BY v) INTO parties FROM (SELECT DISTINCT unnest(ARRAY[a.requester_account_id,a.worker_account_id]) v) q;
  s:=jsonb_build_object('kind','AGREEMENT','subjectId',a.id,'needId',a.need_id,'agreementVersion',a.current_version,
   'accountId',p_account_id,'completedAt',finished,'parties',parties);
 ELSE
  SELECT * INTO g FROM private.group_conversations_v5 WHERE id=p_group_id;IF NOT FOUND THEN RETURN NULL;END IF;
  SELECT * INTO n FROM public.needs WHERE id=g.need_id;
  IF NOT FOUND OR n.status NOT IN('COMPLETED','CANCELLED','EXPIRED','ARCHIVED') THEN RETURN NULL;END IF;
  IF p_account_id<>g.requester_account_id AND NOT EXISTS(SELECT 1 FROM private.group_memberships_v5 WHERE group_id=g.id AND account_id=p_account_id)
  THEN RETURN NULL;END IF;
  -- A shared group remains useful to every current or historical Agreement.
  -- One participant's completion never starts deletion for the others.
  IF NOT EXISTS(SELECT 1 FROM public.agreements WHERE need_id=g.need_id)
   OR EXISTS(SELECT 1 FROM public.agreements a0 LEFT JOIN public.agreement_execution x0 ON x0.agreement_id=a0.id
    WHERE a0.need_id=g.need_id AND (a0.status<>'COMPLETED' OR x0.agreement_id IS NULL OR x0.state<>'COMPLETED'
     OR x0.agreement_version<>a0.current_version OR x0.completed_at IS NULL OR NOT isfinite(x0.completed_at)
     OR x0.completed_at>statement_timestamp()))
   OR EXISTS(SELECT 1 FROM private.group_memberships_v5 m LEFT JOIN public.agreements a0 ON a0.id=m.agreement_id
    WHERE m.group_id=g.id AND (a0.id IS NULL OR a0.need_id<>g.need_id)) THEN RETURN NULL;END IF;
  SELECT max(x0.completed_at),jsonb_agg(jsonb_build_object('id',a0.id,'version',a0.current_version,'completedAt',x0.completed_at)
    ORDER BY a0.id) INTO finished,members
   FROM public.agreements a0 JOIN public.agreement_execution x0 ON x0.agreement_id=a0.id WHERE a0.need_id=g.need_id;
  SELECT jsonb_agg(v ORDER BY v) INTO parties FROM (
   SELECT g.requester_account_id v UNION SELECT requester_account_id FROM public.agreements WHERE need_id=g.need_id
   UNION SELECT worker_account_id FROM public.agreements WHERE need_id=g.need_id
   UNION SELECT account_id FROM private.group_memberships_v5 WHERE group_id=g.id) q;
  s:=jsonb_build_object('kind','GROUP','subjectId',g.id,'needId',g.need_id,'needStatus',n.status,
   'accountId',p_account_id,'completedAt',finished,'parties',parties,'agreements',members);
 END IF;
 -- Calendar arithmetic is explicit UTC, including leap-day anniversaries.
 due:=((finished AT TIME ZONE 'UTC')+interval '1 year') AT TIME ZONE 'UTC';
 RETURN s||jsonb_build_object('dueAt',due,'due',due<=statement_timestamp(),
  'sha256',encode(extensions.digest(s::text,'sha256'),'hex'));
END $function$;

CREATE OR REPLACE FUNCTION private.retention_agreement_lock(p_agreement_id uuid,p_group_id uuid,p_account_id uuid)
RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'pg_catalog'
AS $function$
DECLARE v jsonb;u uuid;v_agreement_id uuid;
BEGIN
 v:=private.retention_agreement_candidate(p_agreement_id,p_group_id,p_account_id);IF v IS NULL THEN RETURN false;END IF;
 -- Try locks make two owners of a shared group defer instead of forming a cycle.
 FOR u IN SELECT value::uuid FROM jsonb_array_elements_text(v->'parties') ORDER BY value LOOP
  IF NOT pg_try_advisory_xact_lock_shared(private.closure_account_key(u))
   OR NOT pg_try_advisory_xact_lock(hashtextextended('uskoci:retention:'||u::text,0)) THEN RETURN false;END IF;
 END LOOP;
 IF private.closure_account_restricted(p_account_id) OR EXISTS(SELECT 1 FROM private.account_closure_requests c
  WHERE c.account_id IN(SELECT value::uuid FROM jsonb_array_elements_text(v->'parties')) AND c.state IN('READY','EXECUTING','FAILED'))
 OR EXISTS(SELECT 1 FROM private.closure_executions_v5 c
  WHERE c.account_id IN(SELECT value::uuid FROM jsonb_array_elements_text(v->'parties')) AND c.state='EXECUTING') THEN RETURN false;END IF;
 PERFORM 1 FROM public.needs WHERE id=(v->>'needId')::uuid FOR UPDATE SKIP LOCKED;IF NOT FOUND THEN RETURN false;END IF;
 FOR v_agreement_id IN SELECT a.id FROM public.agreements a WHERE
  (p_agreement_id IS NOT NULL AND a.id=p_agreement_id) OR (p_group_id IS NOT NULL AND a.need_id=(v->>'needId')::uuid) ORDER BY a.id LOOP
  PERFORM 1 FROM public.agreements WHERE id=v_agreement_id FOR UPDATE SKIP LOCKED;
  IF NOT FOUND THEN RETURN false;END IF;
  PERFORM 1 FROM public.agreement_execution x WHERE x.agreement_id=v_agreement_id FOR UPDATE SKIP LOCKED;
  IF NOT FOUND THEN RETURN false;END IF;
 END LOOP;
 IF p_group_id IS NOT NULL THEN
  PERFORM 1 FROM private.group_conversations_v5 WHERE id=p_group_id FOR UPDATE SKIP LOCKED;IF NOT FOUND THEN RETURN false;END IF;
 END IF;
 IF NOT pg_try_advisory_xact_lock(private.media_evidence_key_v5(p_account_id)) THEN RETURN false;END IF;
 RETURN private.retention_agreement_candidate(p_agreement_id,p_group_id,p_account_id) IS NOT NULL;
END $function$;

CREATE OR REPLACE FUNCTION private.retention_agreement_held(v jsonb)
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path TO 'pg_catalog'
AS $function$
 SELECT v IS NULL OR EXISTS(SELECT 1 FROM private.retention_holds h
  WHERE h.active AND h.conversation_id IS NULL AND h.account_id IN(SELECT value::uuid FROM jsonb_array_elements_text(v->'parties')));
$function$;

CREATE OR REPLACE FUNCTION private.retention_agreement_assets(j private.retention_jobs)
RETURNS TABLE(relation_name text,asset_id uuid,bucket text,object_path text,document jsonb)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path TO 'pg_catalog'
AS $function$
 SELECT 'private.agreement_photo_uploads_v5',m.id,'profile-media',m.storage_path,to_jsonb(m)
 FROM private.agreement_photo_uploads_v5 m WHERE j.dataset='AGREEMENT_MESSAGES' AND j.group_id IS NULL
  AND m.agreement_id=j.agreement_id AND m.account_id=j.account_id
 UNION ALL
 SELECT 'private.agreement_voice_uploads_v1',m.id,'agreement-voice',m.storage_path,to_jsonb(m)
 FROM private.agreement_voice_uploads_v1 m WHERE j.dataset='AGREEMENT_MESSAGES' AND j.group_id IS NULL
  AND m.agreement_id=j.agreement_id AND m.account_id=j.account_id
 UNION ALL
 SELECT 'private.group_media_uploads_v5',m.id,CASE m.kind WHEN 'PHOTO' THEN 'profile-media' ELSE 'agreement-voice' END,m.storage_path,to_jsonb(m)
 FROM private.group_media_uploads_v5 m WHERE j.dataset='AGREEMENT_MESSAGES' AND j.agreement_id IS NULL
  AND m.group_id=j.group_id AND m.account_id=j.account_id;
$function$;

CREATE OR REPLACE FUNCTION private.retention_agreement_asset_blocker(j private.retention_jobs,r text,d jsonb,p_delete boolean DEFAULT false)
RETURNS text LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path TO 'pg_catalog'
AS $function$
DECLARE a record;v jsonb;
BEGIN
 SELECT * INTO a FROM private.retention_agreement_assets(j) WHERE relation_name=r AND asset_id=(d->>'id')::uuid AND document=d;
 IF NOT FOUND THEN RETURN 'SHARED_REFERENCE';END IF;
 v:=private.retention_agreement_candidate(j.agreement_id,j.group_id,j.account_id);
 IF v IS NULL OR private.closure_account_restricted(j.account_id) OR EXISTS(SELECT 1 FROM private.account_closure_requests c
  WHERE c.account_id IN(SELECT value::uuid FROM jsonb_array_elements_text(v->'parties')) AND c.state IN('READY','EXECUTING','FAILED'))
 OR EXISTS(SELECT 1 FROM private.closure_executions_v5 c
  WHERE c.account_id IN(SELECT value::uuid FROM jsonb_array_elements_text(v->'parties')) AND c.state='EXECUTING') THEN RETURN 'SOURCE_CHANGED';END IF;
 IF private.retention_agreement_held(v) THEN RETURN 'HELD';END IF;
 IF d->>'dispatch_state'='DISPATCHING' OR d->>'state'='PROCESSING' THEN RETURN 'PRODUCER_UNSETTLED';END IF;
 IF EXISTS(SELECT 1 FROM private.media_evidence_refs_v5 WHERE asset_id=a.asset_id)
  OR EXISTS(SELECT 1 FROM private.media_evidence_gaps_v5 WHERE account_id=j.account_id)
  OR EXISTS(SELECT 1 FROM private.agreement_media_snapshots_v5 WHERE account_id=j.account_id AND state='UNRESOLVED')
  OR (a.object_path IS NOT NULL AND private.closure_erasure_media_protected_v5(j.account_id,a.object_path))
  OR EXISTS(SELECT 1 FROM public.agreement_messages m WHERE a.asset_id=ANY(m.photo_asset_ids) OR m.voice_asset_id=a.asset_id)
  OR EXISTS(SELECT 1 FROM private.group_messages_v5 m WHERE m.media_asset_id=a.asset_id)
 THEN RETURN 'SHARED_REFERENCE';END IF;
 IF p_delete AND a.object_path IS NOT NULL AND (
  NOT EXISTS(SELECT 1 FROM private.retention_storage_actions s WHERE s.job_id=j.id AND s.asset_id=a.asset_id
   AND s.bucket=a.bucket AND s.object_path=a.object_path AND s.state='VERIFIED')
  OR EXISTS(SELECT 1 FROM storage.objects WHERE bucket_id=a.bucket AND name=a.object_path)) THEN RETURN 'STORAGE_PENDING';END IF;
 RETURN NULL;
END $function$;

CREATE OR REPLACE FUNCTION private.retention_agreement_mutation_allowed(rel oid,op text,before_row jsonb,after_row jsonb)
RETURNS boolean LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path TO 'pg_catalog'
AS $function$
DECLARE c jsonb;
BEGIN
 IF NOT(rel IN('public.agreement_messages'::regclass,'private.group_messages_v5'::regclass,
  'private.agreement_photo_uploads_v5'::regclass,'private.agreement_voice_uploads_v1'::regclass,'private.group_media_uploads_v5'::regclass))
 THEN RETURN false;END IF;
 SELECT mutation_certificate INTO c FROM private.retention_jobs WHERE dataset='AGREEMENT_MESSAGES' AND status='CLAIMED'
  AND mutation_certificate->>'backendPid'=pg_backend_pid()::text AND mutation_certificate->>'transactionId'=txid_current()::text
  AND mutation_certificate->>'relationOid'=rel::text AND mutation_certificate->>'operation'=op
  AND mutation_certificate->>'beforeSha256'=encode(extensions.digest(before_row::text,'sha256'),'hex');
 IF NOT FOUND OR c IS NULL THEN RETURN false;END IF;
 RETURN CASE op WHEN 'DELETE' THEN after_row IS NULL AND c->'afterSha256'='null'::jsonb
  WHEN 'UPDATE' THEN after_row IS NOT NULL AND c->>'afterSha256'=encode(extensions.digest(after_row::text,'sha256'),'hex')
  ELSE false END;
END $function$;

CREATE OR REPLACE FUNCTION private.retention_agreement_apply_row(jid uuid,rel regclass,row_id uuid)
RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'pg_catalog'
AS $function$
DECLARE j private.retention_jobs;b jsonb;v jsonb;before_row jsonb;after_row jsonb;op text;patch jsonb;changed integer;assignment text;
 marker constant text:='Sadržaj uklonjen po isteku roka čuvanja.';
BEGIN
 SELECT * INTO j FROM private.retention_jobs WHERE id=jid FOR UPDATE;
 b:=private.retention_agreement_binding();v:=private.retention_agreement_candidate(j.agreement_id,j.group_id,j.account_id);
 IF NOT FOUND OR j.dataset<>'AGREEMENT_MESSAGES' OR j.status<>'CLAIMED' OR j.lease_until<=clock_timestamp()
  OR b IS NULL OR b->>'sha256' IS DISTINCT FROM j.policy_sha256 OR NOT coalesce(private.retention_ai_source_ready(),false)
  OR v IS NULL OR v->>'sha256' IS DISTINCT FROM j.source_sha256 OR v->'due' IS DISTINCT FROM 'true'::jsonb
  OR private.retention_agreement_held(v) OR private.closure_account_restricted(j.account_id)
  OR EXISTS(SELECT 1 FROM private.account_closure_requests c
  WHERE c.account_id IN(SELECT value::uuid FROM jsonb_array_elements_text(v->'parties')) AND c.state IN('READY','EXECUTING','FAILED'))
 OR EXISTS(SELECT 1 FROM private.closure_executions_v5 c
  WHERE c.account_id IN(SELECT value::uuid FROM jsonb_array_elements_text(v->'parties')) AND c.state='EXECUTING')
  OR NOT(rel IN('public.agreement_messages'::regclass,'private.group_messages_v5'::regclass,
   'private.agreement_photo_uploads_v5'::regclass,'private.agreement_voice_uploads_v1'::regclass,'private.group_media_uploads_v5'::regclass))
 THEN RAISE EXCEPTION 'RETENTION_MUTATION_INVALID' USING ERRCODE='42501';END IF;
 EXECUTE format('SELECT to_jsonb(t) FROM %s t WHERE id=$1 FOR UPDATE',rel) INTO before_row USING row_id;
 IF before_row IS NULL THEN RETURN false;END IF;
 IF rel='public.agreement_messages'::regclass THEN
  IF before_row->>'sender_account_id' IS DISTINCT FROM j.account_id::text OR before_row->>'agreement_id' IS DISTINCT FROM j.agreement_id::text
   OR j.group_id IS NOT NULL THEN RAISE EXCEPTION 'RETENTION_SCOPE_INVALID' USING ERRCODE='42501';END IF;
  op:='UPDATE';patch:=jsonb_build_object('body',marker,'photo_asset_ids','[]'::jsonb,'voice_asset_id',NULL);
 ELSIF rel='private.group_messages_v5'::regclass THEN
  IF before_row->>'sender_account_id' IS DISTINCT FROM j.account_id::text OR before_row->>'group_id' IS DISTINCT FROM j.group_id::text
   OR j.agreement_id IS NOT NULL THEN RAISE EXCEPTION 'RETENTION_SCOPE_INVALID' USING ERRCODE='42501';END IF;
  op:='UPDATE';patch:=jsonb_build_object('body',marker,'body_sha256',encode(extensions.digest(marker,'sha256'),'hex'),'media_asset_id',NULL);
 ELSE
  IF private.retention_agreement_asset_blocker(j,rel::text,before_row,true) IS NOT NULL THEN RETURN false;END IF;
  op:='DELETE';
 END IF;
 after_row:=CASE WHEN op='UPDATE' THEN before_row||patch END;
 IF op='UPDATE' AND after_row=before_row THEN RETURN false;END IF;
 UPDATE private.retention_jobs SET mutation_certificate=jsonb_build_object('backendPid',pg_backend_pid(),'transactionId',txid_current()::text,
  'relationOid',rel::oid::text,'operation',op,'beforeSha256',encode(extensions.digest(before_row::text,'sha256'),'hex'),
  'afterSha256',CASE WHEN after_row IS NOT NULL THEN encode(extensions.digest(after_row::text,'sha256'),'hex') END) WHERE id=j.id;
 BEGIN
  IF op='DELETE' THEN
   EXECUTE format('DELETE FROM %s t WHERE id=$1 AND to_jsonb(t)=$2',rel) USING row_id,before_row;
  ELSE
   SELECT string_agg(format('%1$I=x.%1$I',key),',' ORDER BY key) INTO assignment FROM jsonb_object_keys(patch) k(key);
   EXECUTE format('UPDATE %s t SET %s FROM jsonb_populate_record(NULL::%s,$3) x WHERE t.id=$1 AND to_jsonb(t)=$2',rel,assignment,rel)
    USING row_id,before_row,after_row;
  END IF;
  GET DIAGNOSTICS changed=ROW_COUNT;
 EXCEPTION WHEN foreign_key_violation THEN changed:=0;
 END;
 UPDATE private.retention_jobs SET mutation_certificate=NULL WHERE id=j.id;
 RETURN changed=1;
END $function$;

CREATE OR REPLACE FUNCTION private.claim_agreement_retention_job(p_account_id uuid DEFAULT NULL::uuid)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'pg_catalog' SET "TimeZone" TO 'UTC'
AS $function$
DECLARE b jsonb;candidate record;v jsonb;j private.retention_jobs;token uuid;now_at timestamptz;
BEGIN
 LOCK TABLE private.retention_policy_sets,private.retention_policy_rules,private.retention_data_classes,private.legal_document_versions IN SHARE MODE;
 b:=private.retention_agreement_binding();
 IF b IS NULL THEN RETURN jsonb_build_object('kind','NOT_READY','code','POLICY_NOT_READY');END IF;
 IF NOT coalesce(private.retention_ai_source_ready(),false) THEN RETURN jsonb_build_object('kind','NOT_READY','code','SOURCE_NOT_READY');END IF;
 -- The cursor may skip any number of busy/closing parents. A pre-lock
 -- LIMIT would repeatedly hide a later independent eligible subject.
 FOR candidate IN
  WITH owners AS (
   -- Candidate discovery starts from canonical completed parents, not a scan
   -- of all message bodies.365 days is only an indexable lower bound;
   -- the exact UTC calendar anniversary below is the deletion authority.
   SELECT a.id agreement_id,NULL::uuid group_id,unnest(ARRAY[a.requester_account_id,a.worker_account_id]) account_id
    FROM public.agreement_execution x JOIN public.agreements a ON a.id=x.agreement_id
    WHERE a.status='COMPLETED' AND x.state='COMPLETED' AND x.agreement_version=a.current_version
     AND x.completed_at IS NOT NULL AND x.completed_at<=statement_timestamp()-interval '365 days'
   UNION SELECT NULL::uuid,g.id,g.requester_account_id FROM private.group_conversations_v5 g
    JOIN public.needs n ON n.id=g.need_id WHERE n.status IN('COMPLETED','CANCELLED','EXPIRED','ARCHIVED')
   UNION SELECT NULL::uuid,g.id,m.account_id FROM private.group_conversations_v5 g
    JOIN public.needs n ON n.id=g.need_id JOIN private.group_memberships_v5 m ON m.group_id=g.id
    WHERE n.status IN('COMPLETED','CANCELLED','EXPIRED','ARCHIVED'))
  SELECT o.*,coalesce(j0.next_attempt_at,'-infinity'::timestamptz) retry_at
   FROM owners o LEFT JOIN private.retention_jobs j0 ON j0.dataset='AGREEMENT_MESSAGES' AND j0.account_id=o.account_id
    AND j0.agreement_id IS NOT DISTINCT FROM o.agreement_id AND j0.group_id IS NOT DISTINCT FROM o.group_id
   WHERE (p_account_id IS NULL OR o.account_id=p_account_id) AND NOT private.closure_account_restricted(o.account_id)
    AND (j0.id IS NULL OR (j0.status<>'SUCCEEDED' AND coalesce(j0.next_attempt_at,'-infinity'::timestamptz)<=clock_timestamp()
     AND (j0.status<>'CLAIMED' OR j0.lease_until<=clock_timestamp())))
    AND (EXISTS(SELECT 1 FROM public.agreement_messages m WHERE m.agreement_id=o.agreement_id AND m.sender_account_id=o.account_id)
     OR EXISTS(SELECT 1 FROM private.agreement_photo_uploads_v5 m WHERE m.agreement_id=o.agreement_id AND m.account_id=o.account_id)
     OR EXISTS(SELECT 1 FROM private.agreement_voice_uploads_v1 m WHERE m.agreement_id=o.agreement_id AND m.account_id=o.account_id)
     OR EXISTS(SELECT 1 FROM private.group_messages_v5 m WHERE m.group_id=o.group_id AND m.sender_account_id=o.account_id)
     OR EXISTS(SELECT 1 FROM private.group_media_uploads_v5 m WHERE m.group_id=o.group_id AND m.account_id=o.account_id))
    AND private.retention_agreement_candidate(o.agreement_id,o.group_id,o.account_id)->'due'='true'::jsonb
   ORDER BY retry_at,o.account_id,o.agreement_id,o.group_id
 LOOP
  IF NOT private.retention_agreement_lock(candidate.agreement_id,candidate.group_id,candidate.account_id) THEN CONTINUE;END IF;
  v:=private.retention_agreement_candidate(candidate.agreement_id,candidate.group_id,candidate.account_id);
  IF v IS NULL OR v->'due' IS DISTINCT FROM 'true'::jsonb THEN CONTINUE;END IF;
  SELECT * INTO j FROM private.retention_jobs WHERE dataset='AGREEMENT_MESSAGES' AND account_id=candidate.account_id
   AND agreement_id IS NOT DISTINCT FROM candidate.agreement_id AND group_id IS NOT DISTINCT FROM candidate.group_id FOR UPDATE;
  now_at:=clock_timestamp();
  IF FOUND AND (j.status='SUCCEEDED' OR j.next_attempt_at>now_at OR (j.status='CLAIMED' AND j.lease_until>now_at)) THEN CONTINUE;END IF;
  token:=gen_random_uuid();
  IF j.id IS NULL THEN
   INSERT INTO private.retention_jobs(account_id,agreement_id,group_id,dataset,phase,status,attempt_id,attempt_number,lease_until,
    policy_id,policy_sha256,source_sha256,source_scope,due_at)
   VALUES(candidate.account_id,candidate.agreement_id,candidate.group_id,'AGREEMENT_MESSAGES','RETENTION_END','CLAIMED',token,1,
    now_at+interval '120 seconds',(b->>'policyId')::uuid,b->>'sha256',v->>'sha256',v,(v->>'dueAt')::timestamptz) RETURNING * INTO j;
  ELSE
   UPDATE private.retention_jobs SET status='CLAIMED',attempt_id=token,attempt_number=attempt_number+1,
    lease_until=now_at+interval '120 seconds',policy_id=(b->>'policyId')::uuid,policy_sha256=b->>'sha256',
    source_sha256=v->>'sha256',source_scope=v,due_at=(v->>'dueAt')::timestamptz,
    next_attempt_at=NULL,last_code=NULL,result=NULL,mutation_certificate=NULL,updated_at=now_at WHERE id=j.id RETURNING * INTO j;
  END IF;
  RETURN jsonb_build_object('kind','CLAIMED','jobId',j.id,'attemptId',j.attempt_id,'leaseExpiresAt',j.lease_until,
   'dataset',j.dataset,'phase',j.phase,'policyVersion',b->>'policyVersion');
 END LOOP;
 RETURN jsonb_build_object('kind','NONE');
END $function$;

CREATE OR REPLACE FUNCTION private.execute_agreement_retention_job(p_job_id uuid,p_attempt_id uuid)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'pg_catalog' SET "TimeZone" TO 'UTC'
AS $function$
DECLARE j private.retention_jobs;b jsonb;v jsonb;r record;code text;blocked text[]:='{}';v_result jsonb;
 changed integer:=0;deleted integer:=0;pending boolean;remaining boolean;
 marker constant text:='Sadržaj uklonjen po isteku roka čuvanja.';
BEGIN
 LOCK TABLE private.retention_policy_sets,private.retention_policy_rules,private.retention_data_classes,private.legal_document_versions IN SHARE MODE;
 SELECT * INTO j FROM private.retention_jobs WHERE id=p_job_id AND dataset='AGREEMENT_MESSAGES';
 IF NOT FOUND OR j.attempt_id IS DISTINCT FROM p_attempt_id THEN RAISE EXCEPTION 'RETENTION_ATTEMPT_STALE' USING ERRCODE='PT409';END IF;
 IF j.result IS NOT NULL THEN RETURN j.result||jsonb_build_object('idempotentReplay',true);END IF;
 IF NOT private.retention_agreement_lock(j.agreement_id,j.group_id,j.account_id) THEN
  RETURN jsonb_build_object('jobId',j.id,'dataset',j.dataset,'status','WAITING','code','SOURCE_CHANGED','rowsChanged',0,'idempotentReplay',false);
 END IF;
 SELECT * INTO j FROM private.retention_jobs WHERE id=p_job_id FOR UPDATE;
 IF j.attempt_id IS DISTINCT FROM p_attempt_id THEN RAISE EXCEPTION 'RETENTION_ATTEMPT_STALE' USING ERRCODE='PT409';END IF;
 IF j.result IS NOT NULL THEN RETURN j.result||jsonb_build_object('idempotentReplay',true);END IF;
 b:=private.retention_agreement_binding();v:=private.retention_agreement_candidate(j.agreement_id,j.group_id,j.account_id);
 code:=CASE WHEN j.status<>'CLAIMED' OR j.lease_until<=clock_timestamp() THEN 'LEASE_EXPIRED'
  WHEN b IS NULL OR b->>'sha256' IS DISTINCT FROM j.policy_sha256 THEN 'POLICY_CHANGED'
  WHEN NOT coalesce(private.retention_ai_source_ready(),false) OR v IS NULL OR v->>'sha256' IS DISTINCT FROM j.source_sha256
   OR v->'due' IS DISTINCT FROM 'true'::jsonb THEN 'SOURCE_CHANGED'
  WHEN private.retention_agreement_held(v) THEN 'HELD' END;
 IF code IS NOT NULL THEN
  v_result:=jsonb_build_object('jobId',j.id,'dataset',j.dataset,'status','BLOCKED','code',code,'rowsChanged',0,'idempotentReplay',false);
  UPDATE private.retention_jobs SET status='BLOCKED',last_code=code,result=v_result,mutation_certificate=NULL,
   next_attempt_at=clock_timestamp()+interval '60 seconds',updated_at=clock_timestamp() WHERE id=j.id;
  RETURN v_result;
 END IF;
 -- Only ordinary message content is removed. The global client key and source
 -- identity remain an opaque anti-replay receipt; core terms and support copies
 -- have separate existing purposes. No arbitrary caller patch is accepted.
 IF j.agreement_id IS NOT NULL THEN
  FOR r IN SELECT id FROM public.agreement_messages WHERE agreement_id=j.agreement_id AND sender_account_id=j.account_id
   AND (body<>marker OR cardinality(photo_asset_ids)>0 OR voice_asset_id IS NOT NULL) ORDER BY created_at,id LIMIT 100 FOR UPDATE SKIP LOCKED LOOP
   IF private.retention_agreement_apply_row(j.id,'public.agreement_messages',r.id) THEN changed:=changed+1;END IF;
  END LOOP;
 ELSE
  FOR r IN SELECT id FROM private.group_messages_v5 WHERE group_id=j.group_id AND sender_account_id=j.account_id
   AND (body<>marker OR body_sha256<>encode(extensions.digest(marker,'sha256'),'hex') OR media_asset_id IS NOT NULL)
   ORDER BY sequence,id LIMIT 100 FOR UPDATE SKIP LOCKED LOOP
   IF private.retention_agreement_apply_row(j.id,'private.group_messages_v5',r.id) THEN changed:=changed+1;END IF;
  END LOOP;
 END IF;
 -- Protected or unsettled assets do not consume the work batch and cannot
 -- starve an independent later asset. They remain visible in the result.
 FOR r IN SELECT a.* FROM private.retention_agreement_assets(j) a
  WHERE private.retention_agreement_asset_blocker(j,a.relation_name,a.document,false) IS NULL
   AND (a.object_path IS NULL OR NOT EXISTS(SELECT 1 FROM private.retention_storage_actions queued
    WHERE queued.job_id=j.id AND queued.asset_id=a.asset_id AND queued.bucket=a.bucket
     AND queued.object_path=a.object_path AND queued.state<>'VERIFIED'))
  ORDER BY a.asset_id LIMIT 100 LOOP
  code:=private.retention_agreement_asset_blocker(j,r.relation_name,r.document,false);
  IF code IS NOT NULL THEN blocked:=array_append(blocked,code);CONTINUE;END IF;
  IF r.object_path IS NOT NULL THEN
   INSERT INTO private.retention_storage_actions(job_id,account_id,asset_id,bucket,object_path)
    VALUES(j.id,j.account_id,r.asset_id,r.bucket,r.object_path) ON CONFLICT(job_id,bucket,object_path) DO NOTHING;
  END IF;
  IF private.retention_agreement_apply_row(j.id,r.relation_name::regclass,r.asset_id) THEN deleted:=deleted+1;END IF;
 END LOOP;
 SELECT coalesce(array_agg(DISTINCT private.retention_agreement_asset_blocker(j,a.relation_name,a.document,false))
  FILTER(WHERE private.retention_agreement_asset_blocker(j,a.relation_name,a.document,false) IS NOT NULL),'{}'::text[])
  INTO blocked FROM private.retention_agreement_assets(j) a;
 pending:=EXISTS(SELECT 1 FROM private.retention_storage_actions WHERE job_id=j.id AND state<>'VERIFIED');
 remaining:=EXISTS(SELECT 1 FROM private.retention_agreement_assets(j))
  OR EXISTS(SELECT 1 FROM public.agreement_messages WHERE agreement_id=j.agreement_id AND sender_account_id=j.account_id
   AND (body<>marker OR cardinality(photo_asset_ids)>0 OR voice_asset_id IS NOT NULL))
  OR EXISTS(SELECT 1 FROM private.group_messages_v5 WHERE group_id=j.group_id AND sender_account_id=j.account_id
   AND (body<>marker OR body_sha256<>encode(extensions.digest(marker,'sha256'),'hex') OR media_asset_id IS NOT NULL));
 code:=CASE WHEN pending THEN 'STORAGE_PENDING' WHEN 'HELD'=ANY(blocked) THEN 'HELD'
  WHEN 'PRODUCER_UNSETTLED'=ANY(blocked) THEN 'PRODUCER_UNSETTLED' WHEN 'SHARED_REFERENCE'=ANY(blocked) THEN 'SHARED_REFERENCE' END;
 v_result:=jsonb_build_object('jobId',j.id,'dataset',j.dataset,'phase',j.phase,
  'status',CASE WHEN remaining OR pending THEN 'WAITING' ELSE 'SUCCEEDED' END,'code',code,
  'redactedMessages',changed,'deletedMediaRecords',deleted,'storagePending',pending,'idempotentReplay',false);
 UPDATE private.retention_jobs SET status=CASE WHEN remaining OR pending THEN 'WAITING' ELSE 'SUCCEEDED' END,
  last_code=code,result=v_result,mutation_certificate=NULL,
  next_attempt_at=CASE WHEN remaining OR pending THEN clock_timestamp()+interval '60 seconds' END,updated_at=clock_timestamp() WHERE id=j.id;
 RETURN v_result;
END $function$;

CREATE OR REPLACE FUNCTION private.retention_agreement_maintenance(p_batch integer DEFAULT 25)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'pg_catalog'
AS $function$
DECLARE j jsonb;r jsonb;i integer;finished integer:=0;deferred integer:=0;messages integer:=0;media integer:=0;
BEGIN
 FOR i IN 1..greatest(1,least(coalesce(p_batch,25),25)) LOOP
  j:=private.claim_agreement_retention_job();IF j->>'kind'<>'CLAIMED' THEN EXIT;END IF;
  r:=private.execute_agreement_retention_job((j->>'jobId')::uuid,(j->>'attemptId')::uuid);
  messages:=messages+coalesce((r->>'redactedMessages')::integer,0);media:=media+coalesce((r->>'deletedMediaRecords')::integer,0);
  IF r->>'status'='SUCCEEDED' THEN finished:=finished+1;ELSE deferred:=deferred+1;END IF;
 END LOOP;
 RETURN jsonb_build_object('completedJobs',finished,'deferred',deferred,'redactedMessages',messages,'deletedMediaRecords',media,
  'state',coalesce(nullif(j->>'kind','CLAIMED'),'BATCH_COMPLETED'),'code',j->>'code','scope','PROVEN_COMPLETED_ONLY');
END $function$;

CREATE OR REPLACE FUNCTION private.retention_agreement_storage_authorized(j private.retention_jobs,a private.retention_storage_actions)
RETURNS boolean LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path TO 'pg_catalog'
AS $function$
DECLARE b jsonb;v jsonb;r record;
BEGIN
 IF j.id IS NULL OR j.dataset IS DISTINCT FROM 'AGREEMENT_MESSAGES' OR j.phase IS DISTINCT FROM 'RETENTION_END'
  OR a.job_id IS DISTINCT FROM j.id OR a.account_id IS DISTINCT FROM j.account_id OR j.status IS DISTINCT FROM 'WAITING'
  OR j.last_code IS DISTINCT FROM 'STORAGE_PENDING' THEN RETURN false;END IF;
 b:=private.retention_agreement_binding();v:=private.retention_agreement_candidate(j.agreement_id,j.group_id,j.account_id);
 IF b IS NULL OR b->>'policyId' IS DISTINCT FROM j.policy_id::text OR b->>'sha256' IS DISTINCT FROM j.policy_sha256
  OR NOT coalesce(private.retention_ai_source_ready(),false) OR v IS NULL OR v->>'sha256' IS DISTINCT FROM j.source_sha256
  OR v->'due' IS DISTINCT FROM 'true'::jsonb OR private.retention_agreement_held(v) OR private.closure_account_restricted(j.account_id)
  OR EXISTS(SELECT 1 FROM private.account_closure_requests c
  WHERE c.account_id IN(SELECT value::uuid FROM jsonb_array_elements_text(v->'parties')) AND c.state IN('READY','EXECUTING','FAILED'))
 OR EXISTS(SELECT 1 FROM private.closure_executions_v5 c
  WHERE c.account_id IN(SELECT value::uuid FROM jsonb_array_elements_text(v->'parties')) AND c.state='EXECUTING')
 THEN RETURN false;END IF;
 SELECT * INTO r FROM private.retention_agreement_assets(j) WHERE asset_id=a.asset_id AND bucket=a.bucket AND object_path=a.object_path;
 IF NOT FOUND THEN RETURN false;END IF;
 RETURN private.retention_agreement_asset_blocker(j,r.relation_name,r.document,false) IS NULL;
END $function$;

CREATE OR REPLACE FUNCTION private.retention_agreement_storage_lock_asset(j private.retention_jobs,a private.retention_storage_actions)
RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'pg_catalog'
AS $function$
DECLARE r record;v jsonb;
BEGIN
 SELECT * INTO r FROM private.retention_agreement_assets(j) WHERE asset_id=a.asset_id AND bucket=a.bucket AND object_path=a.object_path;
 IF NOT FOUND THEN RETURN false;END IF;
 EXECUTE format('SELECT to_jsonb(t) FROM %s t WHERE id=$1 FOR UPDATE SKIP LOCKED',r.relation_name::regclass) INTO v USING a.asset_id;
 RETURN v IS NOT NULL AND v=r.document;
END $function$;

CREATE OR REPLACE FUNCTION private.retention_agreement_storage_delete_allowed(p_bucket text,p_path text,p_asset_id uuid)
RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'pg_catalog'
AS $function$
DECLARE j private.retention_jobs;a private.retention_storage_actions;
BEGIN
 LOCK TABLE private.retention_policy_sets,private.retention_policy_rules,private.retention_data_classes,private.legal_document_versions IN SHARE MODE;
 SELECT j0.* INTO j FROM private.retention_storage_actions a0 JOIN private.retention_jobs j0 ON j0.id=a0.job_id
  WHERE j0.dataset='AGREEMENT_MESSAGES' AND a0.bucket=p_bucket AND a0.object_path=p_path AND a0.asset_id=p_asset_id
   AND a0.state='DISPATCHED' ORDER BY a0.created_at,a0.id LIMIT 1;
 IF NOT FOUND OR NOT private.retention_agreement_lock(j.agreement_id,j.group_id,j.account_id) THEN RETURN false;END IF;
 SELECT * INTO j FROM private.retention_jobs WHERE id=j.id FOR UPDATE;
 SELECT * INTO a FROM private.retention_storage_actions WHERE job_id=j.id AND bucket=p_bucket AND object_path=p_path
  AND asset_id=p_asset_id AND state='DISPATCHED' FOR UPDATE;
 IF NOT FOUND OR NOT private.retention_agreement_storage_lock_asset(j,a) THEN RETURN false;END IF;
 -- Storage's service connection may lack JWT claims. The exact dispatched
 -- action, fresh policy/source, immutable path and scoped holds are authority.
 RETURN private.retention_agreement_storage_authorized(j,a);
END $function$;

CREATE OR REPLACE FUNCTION private.retention_execution_binding()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare p private.retention_policy_sets;m jsonb;privacy private.legal_document_versions;rules jsonb;binding jsonb;
begin
 select * into p from private.retention_policy_sets where retired_at is null and effective_at<=statement_timestamp();
 if not found or p.retention_execution is null then return null;end if;m:=p.retention_execution;
 if m-ARRAY['needTerminal','legalConsent','agreementMessages']-ARRAY['schemaVersion','adapterVersion','dataClass','dataset','action','trigger','retentionSeconds','privacyDocumentId','privacyContentSha256','contentSha256']<>'{}'::jsonb
 or not(m ?& ARRAY['schemaVersion','adapterVersion','dataClass','dataset','action','trigger','retentionSeconds','privacyDocumentId','privacyContentSha256','contentSha256'])
 or m->'schemaVersion' is distinct from '1'::jsonb or m->>'adapterVersion' is distinct from 'P3_AI_ABANDONED_UNBOUND_V1'
 or m->>'dataClass' is distinct from 'AI_VOLATILE' or m->>'dataset' is distinct from 'AI_ABANDONED_UNBOUND'
 or m->>'action' is distinct from 'DELETE' or m->>'trigger' is distinct from 'OBSERVED_ABANDONMENT'
 or jsonb_typeof(m->'retentionSeconds') is distinct from 'number' or (m->>'retentionSeconds')!~'^[1-9][0-9]{0,9}$'
 or coalesce(m->>'privacyDocumentId','')!~'^[a-f0-9]{8}(-[a-f0-9]{4}){3}-[a-f0-9]{12}$'
 or coalesce(m->>'privacyContentSha256','')!~'^[a-f0-9]{64}$' or coalesce(m->>'contentSha256','')!~'^[a-f0-9]{64}$'
 then return null;end if;
 if (m->>'retentionSeconds')::numeric>2147483647 then return null;end if;
 if encode(extensions.digest(convert_to((m-'contentSha256')::text,'UTF8'),'sha256'),'hex')<>m->>'contentSha256' then return null;end if;
 select * into privacy from private.legal_document_versions where id=(m->>'privacyDocumentId')::uuid and document_kind='PRIVACY'
 and is_active and published_at<=statement_timestamp() and effective_at<=statement_timestamp() and content_sha256=m->>'privacyContentSha256';
 if not found or not exists(select 1 from private.retention_data_classes where code='AI_VOLATILE' and active and required)
 or exists(select 1 from private.retention_data_classes d where d.active and d.required and not exists(select 1 from private.retention_policy_rules r where r.policy_id=p.id and r.data_class=d.code))
 then return null;end if;
 select jsonb_agg(to_jsonb(r) order by r.data_class) into rules from private.retention_policy_rules r where policy_id=p.id;
 binding:=jsonb_build_object('policyId',p.id,'policyVersion',p.policy_version,'effectiveAt',p.effective_at,'counselReference',p.counsel_reference,
 'rules',rules,'execution',m,'privacy',jsonb_build_object('id',privacy.id,'contentSha256',privacy.content_sha256,'version',privacy.version_label));
 return jsonb_build_object('policyId',p.id,'policyVersion',p.policy_version,'retentionSeconds',m->'retentionSeconds',
 'sha256',encode(extensions.digest(convert_to(binding::text,'UTF8'),'sha256'),'hex'));
end $function$;

CREATE OR REPLACE FUNCTION private.retention_storage_authorized(j private.retention_jobs, a private.retention_storage_actions)
 RETURNS boolean
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE b jsonb;v jsonb;m private.owned_media_assets;
BEGIN
 IF j.dataset='AGREEMENT_MESSAGES' THEN RETURN private.retention_agreement_storage_authorized(j,a);END IF;
 IF j.id IS NULL OR a.job_id IS DISTINCT FROM j.id OR a.account_id IS DISTINCT FROM j.account_id
 OR j.dataset IS DISTINCT FROM 'NEED_TERMINAL_UNAGREED' OR j.phase IS DISTINCT FROM 'RETENTION_END'
 OR j.status IS DISTINCT FROM 'WAITING' OR j.last_code IS DISTINCT FROM 'STORAGE_PENDING'
 OR a.bucket IS DISTINCT FROM 'profile-media' THEN RETURN false;END IF;
 b:=private.retention_need_binding();v:=private.retention_need_candidate(j.need_id);
 IF b IS NULL OR b->>'policyId' IS DISTINCT FROM j.policy_id::text
 OR b->>'sha256' IS DISTINCT FROM j.policy_sha256 OR NOT coalesce(private.retention_ai_source_ready(),false)
 OR v IS NULL OR v->>'phase' IS DISTINCT FROM 'RETENTION_END' OR v->'due' IS DISTINCT FROM 'true'::jsonb
 OR v->>'accountId' IS DISTINCT FROM j.account_id::text
 OR v->>'sha256' IS DISTINCT FROM j.source_sha256 OR private.closure_account_restricted(j.account_id)
 THEN RETURN false;END IF;
 SELECT * INTO m FROM private.owned_media_assets WHERE id=a.asset_id;
 RETURN FOUND AND m.account_id=j.account_id AND m.storage_path=a.object_path
  AND m.dispatch_state<>'DISPATCHING' AND m.state<>'PROCESSING'
  AND coalesce(private.retention_need_media_exclusive(j.need_id,m.id),false)
  AND private.closure_erasure_media_protected_v5(j.account_id,m.storage_path) IS false;
END $function$;

CREATE OR REPLACE FUNCTION private.retention_storage_path_retired(p_path text)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
 SELECT EXISTS(SELECT 1 FROM private.retention_storage_actions
  WHERE object_path=p_path AND first_dispatched_at IS NOT NULL);
$function$;

CREATE OR REPLACE FUNCTION private.retention_assert_media_path_available(p_path text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE account uuid;
BEGIN
 -- The canonical owner is in the immutable owned media path even before its
 -- first retention action exists. Taking this lock only after finding an
 -- action would miss a concurrent first dispatch/new reference transaction.
 IF p_path IS NULL OR p_path !~ '^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}/(v5|agreement-v5|agreement-voice-v1|group-photo-v5|group-voice-v5)/[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}/[0-9a-f]{64}[.](jpg|m4a)$'
 THEN RETURN;END IF;
 account:=split_part(p_path,'/',1)::uuid;
 PERFORM pg_advisory_xact_lock(private.media_evidence_key_v5(account));
 -- This VOLATILE helper reads after the lock, not from a pre-wait statement
 -- snapshot. first_dispatched_at survives retry and VERIFIED reconciliation.
 IF private.retention_storage_path_retired(p_path) THEN
  RAISE EXCEPTION 'RETENTION_STORAGE_PATH_RETIRED' USING ERRCODE='55000';
 END IF;
END $function$;

CREATE OR REPLACE FUNCTION private.retention_storage_write_fence()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
BEGIN
 -- A rename/update must not move a dispatched object outside the exact path
 -- the worker is reconciling. DELETE remains the existing Storage operation.
 IF TG_OP='UPDATE' AND OLD.bucket_id IN('profile-media','agreement-voice') THEN
  PERFORM private.retention_assert_media_path_available(OLD.name);
 END IF;
 IF NEW.bucket_id IN('profile-media','agreement-voice') THEN
  PERFORM private.retention_assert_media_path_available(NEW.name);
 END IF;
 RETURN NEW;
END $function$;

CREATE OR REPLACE FUNCTION private.agreement_photo_asset_guard_v5()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
begin
 -- One exact periodic row certificate, minted by the fixed-patch private
 -- executor in this same backend/transaction. Caller roles or GUCs are not authority.
 IF TG_OP IN('UPDATE','DELETE') AND private.retention_agreement_mutation_allowed(
  TG_RELID,TG_OP,to_jsonb(OLD),CASE WHEN TG_OP='UPDATE' THEN to_jsonb(NEW) END) THEN
  IF TG_OP='DELETE' THEN RETURN OLD;END IF;RETURN NEW;
 END IF;

 if auth.role()='service_role' then
  if TG_OP in ('UPDATE','DELETE') and private.closure_redaction_allowed_v5(TG_RELID,TG_OP,to_jsonb(OLD),case when TG_OP='UPDATE' then to_jsonb(NEW) else null end) then
   if TG_OP='DELETE' then return OLD;end if;return NEW;
  end if;
 end if;

 perform pg_advisory_xact_lock(private.media_evidence_key_v5(old.account_id));
 if tg_op='DELETE' then raise exception 'MEDIA_ASSET_IMMUTABLE' using errcode='55000';end if;
 if(new.id,new.account_id,new.agreement_id,new.agreement_version,new.client_request_id,new.attempt_id,new.input_sha256,new.input_bytes,new.input_type,new.admitted_at,new.created_at)
 is distinct from(old.id,old.account_id,old.agreement_id,old.agreement_version,old.client_request_id,old.attempt_id,old.input_sha256,old.input_bytes,old.input_type,old.admitted_at,old.created_at)
 or(old.storage_path is not null and(new.storage_path,new.sanitized_sha256,new.width,new.height,new.byte_size) is distinct from(old.storage_path,old.sanitized_sha256,old.width,old.height,old.byte_size))
 or(old.attached_message_id is not null and(new.attached_message_id,new.state) is distinct from(old.attached_message_id,old.state))
 or(old.cancelled_at is not null and(new.cancelled_at,new.state) is distinct from(old.cancelled_at,old.state))
 or(old.dispatch_state='SETTLED' and(new.dispatch_state,new.dispatch_outcome) is distinct from(old.dispatch_state,old.dispatch_outcome))
 or(old.dispatch_state='DISPATCHING' and new.dispatch_state='NOT_DISPATCHED')
 or(old.state='FAILED' and new.state not in('FAILED','CANCELLED'))
 or(old.state='READY' and new.state not in('READY','CANCELLED'))
 or(old.state='STAGED' and new.state='PROCESSING')
 then raise exception 'MEDIA_ASSET_IMMUTABLE' using errcode='55000';end if;
 if new.attached_message_id is not null and not exists(select 1 from public.agreement_messages m where m.id=new.attached_message_id
  and m.sender_account_id=new.account_id and m.agreement_id=new.agreement_id and m.agreement_version=new.agreement_version and new.id=any(m.photo_asset_ids))
 then raise exception 'MEDIA_MESSAGE_LINK_INCOMPLETE' using errcode='55000';end if;
 return new;
end $function$;

CREATE OR REPLACE FUNCTION private.agreement_voice_asset_guard_v1()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
begin
 -- One exact periodic row certificate, minted by the fixed-patch private
 -- executor in this same backend/transaction. Caller roles or GUCs are not authority.
 IF TG_OP IN('UPDATE','DELETE') AND private.retention_agreement_mutation_allowed(
  TG_RELID,TG_OP,to_jsonb(OLD),CASE WHEN TG_OP='UPDATE' THEN to_jsonb(NEW) END) THEN
  IF TG_OP='DELETE' THEN RETURN OLD;END IF;RETURN NEW;
 END IF;

  -- The account-closure erasure certificate (one locked row, one fixed patch, inside the service-owned SQL transaction) is the only way past this guard.
  if auth.role() = 'service_role' then
    if tg_op in ('UPDATE', 'DELETE') and private.closure_redaction_allowed_v5(tg_relid, tg_op, to_jsonb(old), case when tg_op = 'UPDATE' then to_jsonb(new) else null end) then
      if tg_op = 'DELETE' then return old; end if;
      return new;
    end if;
  end if;
  perform pg_advisory_xact_lock(private.media_evidence_key_v5(old.account_id));
  if tg_op = 'DELETE' then raise exception 'MEDIA_ASSET_IMMUTABLE' using errcode = '55000'; end if;
  if (new.id, new.account_id, new.agreement_id, new.agreement_version, new.client_request_id, new.attempt_id, new.input_sha256, new.input_bytes, new.input_type, new.admitted_at, new.created_at)
     is distinct from (old.id, old.account_id, old.agreement_id, old.agreement_version, old.client_request_id, old.attempt_id, old.input_sha256, old.input_bytes, old.input_type, old.admitted_at, old.created_at)
     or (old.storage_path is not null and (new.storage_path, new.validated_sha256, new.byte_size, new.duration_ms) is distinct from (old.storage_path, old.validated_sha256, old.byte_size, old.duration_ms))
     or (old.attached_message_id is not null and (new.attached_message_id, new.state) is distinct from (old.attached_message_id, old.state))
     or (old.cancelled_at is not null and (new.cancelled_at, new.state) is distinct from (old.cancelled_at, old.state))
     or (old.dispatch_state = 'SETTLED' and (new.dispatch_state, new.dispatch_outcome) is distinct from (old.dispatch_state, old.dispatch_outcome))
     or (old.dispatch_state = 'DISPATCHING' and new.dispatch_state = 'NOT_DISPATCHED')
     or (old.state = 'FAILED' and new.state not in ('FAILED','CANCELLED'))
     or (old.state = 'READY' and new.state not in ('READY','CANCELLED'))
     or (old.state = 'STAGED' and new.state = 'PROCESSING') then
    raise exception 'MEDIA_ASSET_IMMUTABLE' using errcode = '55000';
  end if;
  if new.attached_message_id is not null and not exists(select 1 from public.agreement_messages m where m.id = new.attached_message_id
      and m.sender_account_id = new.account_id and m.agreement_id = new.agreement_id and m.agreement_version = new.agreement_version and m.voice_asset_id = new.id) then
    raise exception 'MEDIA_MESSAGE_LINK_INCOMPLETE' using errcode = '55000';
  end if;
  return new;
end $function$;

CREATE OR REPLACE FUNCTION private.agreement_photo_message_guard_v5()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare x uuid;a private.agreement_photo_uploads_v5;begin
 -- One exact periodic row certificate, minted by the fixed-patch private
 -- executor in this same backend/transaction. Caller roles or GUCs are not authority.
 IF TG_OP IN('UPDATE','DELETE') AND private.retention_agreement_mutation_allowed(
  TG_RELID,TG_OP,to_jsonb(OLD),CASE WHEN TG_OP='UPDATE' THEN to_jsonb(NEW) END) THEN
  IF TG_OP='DELETE' THEN RETURN OLD;END IF;RETURN NEW;
 END IF;

 if auth.role()='service_role' then
  if TG_OP in ('UPDATE','DELETE') and private.closure_redaction_allowed_v5(TG_RELID,TG_OP,to_jsonb(OLD),case when TG_OP='UPDATE' then to_jsonb(NEW) else null end) then
   if TG_OP='DELETE' then return OLD;end if;return NEW;
  end if;
 end if;

 if tg_op='UPDATE' then
  if old.photo_asset_ids is distinct from new.photo_asset_ids or(cardinality(old.photo_asset_ids)>0 and
   (new.id,new.agreement_id,new.agreement_version,new.sender_account_id,new.client_message_id,new.body) is distinct from
   (old.id,old.agreement_id,old.agreement_version,old.sender_account_id,old.client_message_id,old.body)) then raise exception 'MEDIA_MESSAGE_IMMUTABLE' using errcode='55000';end if;
  return new;
 end if;
 if cardinality(new.photo_asset_ids)=0 then return new;end if;
 if cardinality(new.photo_asset_ids)>6 or array_ndims(new.photo_asset_ids)<>1 or array_lower(new.photo_asset_ids,1)<>1
 or array_position(new.photo_asset_ids,null) is not null or(select count(distinct u) from unnest(new.photo_asset_ids)u)<>cardinality(new.photo_asset_ids)
 or auth.uid() is distinct from new.sender_account_id or new.client_message_id is null then raise exception 'MEDIA_INPUT_INVALID' using errcode='22023';end if;
 perform private.agreement_photo_context_v5(new.sender_account_id,new.agreement_id,new.agreement_version,true);
 foreach x in array new.photo_asset_ids loop
  select * into a from private.agreement_photo_uploads_v5 where id=x for update;
  if not found or a.account_id<>new.sender_account_id or a.agreement_id<>new.agreement_id or a.agreement_version<>new.agreement_version
  or a.state<>'READY' or a.attached_message_id is not null then raise exception 'MEDIA_NOT_EDITABLE' using errcode='42501';end if;
 end loop;return new;
end $function$;

CREATE OR REPLACE FUNCTION private.agreement_voice_message_guard_v1()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare a private.agreement_voice_uploads_v1;
begin
 -- One exact periodic row certificate, minted by the fixed-patch private
 -- executor in this same backend/transaction. Caller roles or GUCs are not authority.
 IF TG_OP IN('UPDATE','DELETE') AND private.retention_agreement_mutation_allowed(
  TG_RELID,TG_OP,to_jsonb(OLD),CASE WHEN TG_OP='UPDATE' THEN to_jsonb(NEW) END) THEN
  IF TG_OP='DELETE' THEN RETURN OLD;END IF;RETURN NEW;
 END IF;

  -- The account-closure erasure certificate (one locked row, one fixed patch, inside the service-owned SQL transaction) is the only way past this guard.
  if auth.role() = 'service_role' then
    if tg_op in ('UPDATE', 'DELETE') and private.closure_redaction_allowed_v5(tg_relid, tg_op, to_jsonb(old), case when tg_op = 'UPDATE' then to_jsonb(new) else null end) then
      if tg_op = 'DELETE' then return old; end if;
      return new;
    end if;
  end if;
  if tg_op = 'UPDATE' then
    if old.voice_asset_id is distinct from new.voice_asset_id
       or (old.voice_asset_id is not null and (new.id, new.agreement_id, new.agreement_version, new.sender_account_id, new.client_message_id, new.body, new.photo_asset_ids)
           is distinct from (old.id, old.agreement_id, old.agreement_version, old.sender_account_id, old.client_message_id, old.body, old.photo_asset_ids)) then
      raise exception 'MEDIA_MESSAGE_IMMUTABLE' using errcode = '55000';
    end if;
    return new;
  end if;
  if new.voice_asset_id is null then return new; end if;
  if auth.uid() is distinct from new.sender_account_id or new.client_message_id is null or btrim(new.body) <> '' or cardinality(new.photo_asset_ids) <> 0 then
    raise exception 'MEDIA_INPUT_INVALID' using errcode = '22023';
  end if;
  perform private.agreement_voice_context_v1(new.sender_account_id, new.agreement_id, new.agreement_version, true);
  select * into a from private.agreement_voice_uploads_v1 where id = new.voice_asset_id for update;
  if not found or a.account_id <> new.sender_account_id or a.agreement_id <> new.agreement_id or a.agreement_version <> new.agreement_version
     or a.state <> 'READY' or a.attached_message_id is not null then
    raise exception 'MEDIA_NOT_EDITABLE' using errcode = '42501';
  end if;
  return new;
end $function$;

CREATE OR REPLACE FUNCTION private.group_media_message_guard_v5()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare a private.group_media_uploads_v5;
begin
 -- One exact periodic row certificate, minted by the fixed-patch private
 -- executor in this same backend/transaction. Caller roles or GUCs are not authority.
 IF TG_OP IN('UPDATE','DELETE') AND private.retention_agreement_mutation_allowed(
  TG_RELID,TG_OP,to_jsonb(OLD),CASE WHEN TG_OP='UPDATE' THEN to_jsonb(NEW) END) THEN
  IF TG_OP='DELETE' THEN RETURN OLD;END IF;RETURN NEW;
 END IF;

 if tg_op='UPDATE' then
  if auth.role()='service_role' and private.closure_redaction_allowed_v5(tg_relid,tg_op,to_jsonb(old),to_jsonb(new)) then return new;end if;
  if old.media_asset_id is distinct from new.media_asset_id or(old.media_asset_id is not null and
   (new.id,new.group_id,new.sender_account_id,new.client_request_id,new.body,new.sequence) is distinct from
   (old.id,old.group_id,old.sender_account_id,old.client_request_id,old.body,old.sequence)) then raise exception 'MEDIA_MESSAGE_IMMUTABLE' using errcode='55000';end if;
  return new;
 end if;
 if new.media_asset_id is null then return new;end if;
 select * into a from private.group_media_uploads_v5 where id=new.media_asset_id for update;
 if not found or a.account_id<>new.sender_account_id or a.group_id<>new.group_id or a.state<>'READY' or a.attached_message_id is not null
  or auth.uid() is distinct from new.sender_account_id then raise exception 'MEDIA_NOT_EDITABLE' using errcode='42501';end if;
 return new;
end $function$;

CREATE OR REPLACE FUNCTION private.group_media_link_guard_v5()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
begin
 -- One exact periodic row certificate, minted by the fixed-patch private
 -- executor in this same backend/transaction. Caller roles or GUCs are not authority.
 IF TG_OP IN('UPDATE','DELETE') AND private.retention_agreement_mutation_allowed(
  TG_RELID,TG_OP,to_jsonb(OLD),CASE WHEN TG_OP='UPDATE' THEN to_jsonb(NEW) END) THEN
  IF TG_OP='DELETE' THEN RETURN OLD;END IF;RETURN NEW;
 END IF;

 if tg_op='UPDATE' and auth.role()='service_role' and private.closure_redaction_allowed_v5(tg_relid,tg_op,to_jsonb(old),to_jsonb(new)) then return new;end if;
 if new.media_asset_id is not null and not exists(select 1 from private.group_media_uploads_v5 a where a.id=new.media_asset_id and a.attached_message_id=new.id
  and a.account_id=new.sender_account_id and a.group_id=new.group_id and a.state='READY') then raise exception 'MEDIA_MESSAGE_LINK_INCOMPLETE' using errcode='55000';end if;
 return new;
end $function$;

CREATE OR REPLACE FUNCTION private.agreement_photo_storage_guard_v5()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare a private.agreement_photo_uploads_v5;e private.closure_executions_v5;begin
 if old.bucket_id<>'profile-media' or split_part(old.name,'/',2)<>'agreement-v5' then return case when tg_op='DELETE' then old else new end;end if;
 select * into a from private.agreement_photo_uploads_v5 where storage_path=old.name;
 if not found then raise exception 'MEDIA_ASSET_IMMUTABLE' using errcode='55000';end if;
 if tg_op='UPDATE' then
  if(to_jsonb(new)-array['last_accessed_at']) is distinct from(to_jsonb(old)-array['last_accessed_at']) then raise exception 'MEDIA_ASSET_IMMUTABLE' using errcode='55000';end if;
  return new;
 end if;
 -- Periodic content retention and account closure both require their own
 -- exact dispatched object authority; neither grants a general delete bypass.
 IF private.retention_agreement_storage_delete_allowed(OLD.bucket_id,OLD.name,a.id) THEN RETURN OLD;END IF;
 perform pg_advisory_xact_lock_shared(private.closure_account_key(a.account_id));
 select x.* into e from private.closure_executions_v5 x join private.closure_actions_v5 c on c.generation=x.generation and c.account_id=x.account_id
 where x.account_id=a.account_id and x.state='EXECUTING' and c.kind='STORAGE_DELETE' and c.state='DISPATCHED' and c.bucket=old.bucket_id and c.object_path=old.name;
 if not found then raise exception 'MEDIA_ASSET_IMMUTABLE' using errcode='55000';end if;
 perform private.closure_assert_current_v5(e);
 perform pg_advisory_xact_lock(private.media_evidence_key_v5(a.account_id));
 if (e.binding->>'adapterVersion'='OWNER_AF_D22_EVENT_ERASURE_V1'
  and private.closure_erasure_media_protected_v5(a.account_id,old.name))
  or (e.binding->>'adapterVersion' is distinct from 'OWNER_AF_D22_EVENT_ERASURE_V1'
   and (exists(select 1 from private.media_evidence_refs_v5 where asset_id=a.id)
    or exists(select 1 from private.retention_holds where account_id=a.account_id and active)))
 then raise exception 'MEDIA_EVIDENCE_POLICY_NOT_READY' using errcode='55000';end if;
 return old;
end $function$;

CREATE OR REPLACE FUNCTION private.agreement_voice_storage_guard_v1()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare a private.agreement_voice_uploads_v1; e private.closure_executions_v5;
begin
  if old.bucket_id <> 'agreement-voice' or split_part(old.name,'/',2)='group-voice-v5' then return case when tg_op = 'DELETE' then old else new end; end if;
  select * into a from private.agreement_voice_uploads_v1 where storage_path = old.name;
  if not found then raise exception 'MEDIA_ASSET_IMMUTABLE' using errcode = '55000'; end if;
  if tg_op = 'UPDATE' then
    if (to_jsonb(new) - array['last_accessed_at']) is distinct from (to_jsonb(old) - array['last_accessed_at']) then
      raise exception 'MEDIA_ASSET_IMMUTABLE' using errcode = '55000';
    end if;
    return new;
  end if;
  IF private.retention_agreement_storage_delete_allowed(OLD.bucket_id,OLD.name,a.id) THEN RETURN OLD;END IF;
  perform pg_advisory_xact_lock_shared(private.closure_account_key(a.account_id));
  select x.* into e from private.closure_executions_v5 x join private.closure_actions_v5 c on c.generation = x.generation and c.account_id = x.account_id
    where x.account_id = a.account_id and x.state = 'EXECUTING' and c.kind = 'STORAGE_DELETE' and c.state = 'DISPATCHED' and c.bucket = old.bucket_id and c.object_path = old.name;
  if not found then raise exception 'MEDIA_ASSET_IMMUTABLE' using errcode = '55000'; end if;
  perform private.closure_assert_current_v5(e);
  perform pg_advisory_xact_lock(private.media_evidence_key_v5(a.account_id));
  -- Only an account-wide hold refuses (it is also a hard closure blocker); a hold scoped to one AI conversation never protects a voice object.
  if exists(select 1 from private.retention_holds where account_id = a.account_id and active and conversation_id is null) then
    raise exception 'MEDIA_EVIDENCE_POLICY_NOT_READY' using errcode = '55000';
  end if;
  return old;
end $function$;

CREATE OR REPLACE FUNCTION private.group_media_storage_guard_v5()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare a private.group_media_uploads_v5;e private.closure_executions_v5;b text;p text;
begin
 b:=case when tg_op='INSERT' then new.bucket_id else old.bucket_id end;
 p:=case when tg_op='INSERT' then new.name else old.name end;
 if not((b='profile-media' and split_part(p,'/',2)='group-photo-v5')or(b='agreement-voice' and split_part(p,'/',2)='group-voice-v5')) then return case when tg_op='DELETE' then old else new end;end if;
 select * into a from private.group_media_uploads_v5 where storage_path=p;
 if found and tg_op='INSERT' then
  perform pg_advisory_xact_lock_shared(private.closure_account_key(a.account_id));
  select * into a from private.group_media_uploads_v5 where id=a.id for update;
 end if;
 if not found or b is distinct from (case a.kind when 'PHOTO' then 'profile-media' else 'agreement-voice' end) then raise exception 'MEDIA_ASSET_IMMUTABLE' using errcode='55000';end if;
 if tg_op='INSERT' then
  -- Client roles are denied by the restrictive policy. Storage's own service connection
  -- may omit request JWT claims, so the immutable admitted dispatch is the SQL authority.
  if a.dispatch_state<>'DISPATCHING' or a.dispatch_deadline<=clock_timestamp() or private.closure_account_restricted(a.account_id) then raise exception 'MEDIA_ASSET_IMMUTABLE' using errcode='55000';end if;
  return new;
 elsif tg_op='UPDATE' then
  if(to_jsonb(new)-array['last_accessed_at']) is distinct from(to_jsonb(old)-array['last_accessed_at']) then raise exception 'MEDIA_ASSET_IMMUTABLE' using errcode='55000';end if;
  return new;
 end if;
 IF private.retention_agreement_storage_delete_allowed(OLD.bucket_id,OLD.name,a.id) THEN RETURN OLD;END IF;
 perform pg_advisory_xact_lock_shared(private.closure_account_key(a.account_id));
 select x.* into e from private.closure_executions_v5 x join private.closure_actions_v5 c on c.generation=x.generation and c.account_id=x.account_id
 where x.account_id=a.account_id and x.state='EXECUTING' and c.kind='STORAGE_DELETE' and c.state='DISPATCHED' and c.bucket=b and c.object_path=p;
 if not found then raise exception 'MEDIA_ASSET_IMMUTABLE' using errcode='55000';end if;
 perform private.closure_assert_current_v5(e);
 perform pg_advisory_xact_lock(private.media_evidence_key_v5(a.account_id));
 if private.closure_erasure_media_protected_v5(a.account_id,p) then raise exception 'MEDIA_EVIDENCE_POLICY_NOT_READY' using errcode='55000';end if;
 return old;
end $function$;

CREATE OR REPLACE FUNCTION private.support_capture_media_v5(cid uuid, ver integer, snapshot jsonb)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare x jsonb;m private.owned_media_assets;p private.agreement_photo_uploads_v5;gm private.group_media_uploads_v5;begin
 for x in select value from jsonb_array_elements(coalesce(snapshot#>'{content,media}','[]')) loop
  if snapshot->>'kind'='GROUP_MESSAGE' then
   select * into gm from private.group_media_uploads_v5 where id=(x->>'assetId')::uuid and attached_message_id=(snapshot->>'id')::uuid;
   if not found then raise exception 'SUPPORT_MEDIA_REFERENCE_NOT_AVAILABLE' using errcode='55000';end if;
   perform pg_advisory_xact_lock(private.media_evidence_key_v5(gm.account_id));
   perform private.retention_assert_media_path_available(gm.storage_path);
   if gm.state<>'READY' or gm.sanitized_sha256 is distinct from x->>'sha256' or not exists(select 1 from storage.objects where bucket_id=case gm.kind when 'PHOTO' then 'profile-media' else 'agreement-voice' end and name=gm.storage_path) then raise exception 'SUPPORT_MEDIA_REFERENCE_NOT_AVAILABLE' using errcode='55000';end if;
   insert into private.media_evidence_refs_v5(asset_id,account_id,source_kind,source_id,source_version) values(gm.id,gm.account_id,'SUPPORT_CASE',cid,ver) on conflict do nothing;
   continue;
  end if;
  if snapshot->>'kind'='AGREEMENT_MESSAGE' then
   select * into p from private.agreement_photo_uploads_v5 where id=(x->>'assetId')::uuid and attached_message_id=(snapshot->>'id')::uuid and agreement_version=(snapshot->>'revision')::integer;
   if not found then raise exception 'SUPPORT_MEDIA_REFERENCE_NOT_AVAILABLE' using errcode='55000';end if;
   perform pg_advisory_xact_lock(private.media_evidence_key_v5(p.account_id));
   perform private.retention_assert_media_path_available(p.storage_path);
   if p.state<>'READY' or p.sanitized_sha256 is distinct from x->>'sha256' or not exists(select 1 from storage.objects where bucket_id='profile-media' and name=p.storage_path) then raise exception 'SUPPORT_MEDIA_REFERENCE_NOT_AVAILABLE' using errcode='55000';end if;
   insert into private.media_evidence_refs_v5(asset_id,account_id,source_kind,source_id,source_version) values(p.id,p.account_id,'SUPPORT_CASE',cid,ver) on conflict do nothing;
   continue;
  end if;
  select * into m from private.owned_media_assets where id=(x->>'assetId')::uuid;
  if m.id is null then raise exception 'SUPPORT_MEDIA_REFERENCE_NOT_AVAILABLE' using errcode='55000';end if;
  perform pg_advisory_xact_lock(private.media_evidence_key_v5(m.account_id));
  select * into m from private.owned_media_assets where id=m.id and state='READY' and sanitized_sha256=x->>'sha256';
  if not found or not exists(select 1 from storage.objects where bucket_id='profile-media' and name=m.storage_path) then raise exception 'SUPPORT_MEDIA_REFERENCE_NOT_AVAILABLE' using errcode='55000';end if;
  perform private.retention_assert_media_path_available(m.storage_path);
  insert into private.media_evidence_refs_v5(asset_id,account_id,source_kind,source_id,source_version) values(m.id,m.account_id,'SUPPORT_CASE',cid,ver) on conflict do nothing;
 end loop;
end $function$;

CREATE OR REPLACE FUNCTION public.rpc_claim_retention_storage_action_service()
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE candidate record;j private.retention_jobs;a private.retention_storage_actions;
BEGIN
 IF auth.role() IS DISTINCT FROM 'service_role' THEN RAISE EXCEPTION 'SERVICE_ROLE_REQUIRED' USING ERRCODE='42501';END IF;
 LOCK TABLE private.retention_policy_sets,private.retention_policy_rules,private.retention_data_classes,private.legal_document_versions IN SHARE MODE;
 IF private.retention_need_binding() IS NULL AND private.retention_agreement_binding() IS NULL THEN RETURN jsonb_build_object('kind','NOT_READY','code','POLICY_NOT_READY');END IF;
 IF NOT coalesce(private.retention_ai_source_ready(),false) THEN RETURN jsonb_build_object('kind','NOT_READY','code','SOURCE_NOT_READY');END IF;
 FOR candidate IN SELECT a0.id,a0.account_id,a0.job_id FROM private.retention_storage_actions a0
  JOIN private.retention_jobs j0 ON j0.id=a0.job_id
  WHERE a0.state<>'VERIFIED' AND j0.status='WAITING' AND j0.last_code='STORAGE_PENDING'
   AND NOT private.closure_account_restricted(a0.account_id)
  ORDER BY coalesce(a0.last_checked_at,a0.created_at),a0.id LOOP
  IF NOT pg_try_advisory_xact_lock_shared(private.closure_account_key(candidate.account_id)) THEN CONTINUE;END IF;
  IF NOT pg_try_advisory_xact_lock(hashtextextended('uskoci:retention:'||candidate.account_id::text,0)) THEN CONTINUE;END IF;
  SELECT * INTO j FROM private.retention_jobs WHERE id=candidate.job_id FOR UPDATE SKIP LOCKED;
  IF NOT FOUND THEN CONTINUE;END IF;
  IF j.dataset='AGREEMENT_MESSAGES' THEN
   IF NOT private.retention_agreement_lock(j.agreement_id,j.group_id,j.account_id) THEN CONTINUE;END IF;
  ELSE
   PERFORM 1 FROM public.needs WHERE id=j.need_id FOR UPDATE SKIP LOCKED;IF NOT FOUND THEN CONTINUE;END IF;
  END IF;
  IF NOT pg_try_advisory_xact_lock(private.media_evidence_key_v5(j.account_id)) THEN CONTINUE;END IF;
  SELECT * INTO a FROM private.retention_storage_actions WHERE id=candidate.id FOR UPDATE SKIP LOCKED;
  IF NOT FOUND OR a.state='VERIFIED' THEN CONTINUE;END IF;
  IF j.dataset='AGREEMENT_MESSAGES' THEN
   IF NOT private.retention_agreement_storage_lock_asset(j,a) THEN CONTINUE;END IF;
  ELSE
   PERFORM 1 FROM private.owned_media_assets WHERE id=a.asset_id FOR UPDATE SKIP LOCKED;
   IF NOT FOUND THEN CONTINUE;END IF;
  END IF;
  UPDATE private.retention_storage_actions SET last_checked_at=clock_timestamp() WHERE id=a.id;
  IF private.retention_storage_authorized(j,a) IS NOT true THEN CONTINUE;END IF;
  -- Same F-325 recovery as closure: a genuinely present immutable object after
  -- the bounded dispatch lease gets a new attempt. Unknown is never absence.
  IF a.state='DISPATCHED' AND a.dispatched_at<=clock_timestamp()-interval '15 minutes'
   AND EXISTS(SELECT 1 FROM storage.objects WHERE bucket_id=a.bucket AND name=a.object_path) THEN
   UPDATE private.retention_storage_actions SET state='PENDING',attempt_id=gen_random_uuid(),dispatched_at=NULL
    WHERE id=a.id RETURNING * INTO a;
  END IF;
  RETURN private.retention_storage_document(a,j);
 END LOOP;
 RETURN jsonb_build_object('kind','NONE');
END $function$;

CREATE OR REPLACE FUNCTION public.rpc_dispatch_retention_storage_action_service(p_job_id uuid, p_action_id uuid, p_attempt_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE j private.retention_jobs;a private.retention_storage_actions;account uuid;admitted boolean:=false;
BEGIN
 IF auth.role() IS DISTINCT FROM 'service_role' THEN RAISE EXCEPTION 'SERVICE_ROLE_REQUIRED' USING ERRCODE='42501';END IF;
 IF p_job_id IS NULL OR p_action_id IS NULL OR p_attempt_id IS NULL
 THEN RAISE EXCEPTION 'RETENTION_INPUT_INVALID' USING ERRCODE='22023';END IF;
 LOCK TABLE private.retention_policy_sets,private.retention_policy_rules,private.retention_data_classes,private.legal_document_versions IN SHARE MODE;
 SELECT account_id INTO account FROM private.retention_jobs WHERE id=p_job_id;
 IF account IS NULL THEN RAISE EXCEPTION 'RETENTION_JOB_NOT_FOUND' USING ERRCODE='PT409';END IF;
 PERFORM pg_advisory_xact_lock_shared(private.closure_account_key(account));
 PERFORM pg_advisory_xact_lock(hashtextextended('uskoci:retention:'||account::text,0));
 SELECT * INTO j FROM private.retention_jobs WHERE id=p_job_id FOR UPDATE;
 IF NOT FOUND OR j.account_id IS DISTINCT FROM account THEN RAISE EXCEPTION 'RETENTION_JOB_NOT_FOUND' USING ERRCODE='PT409';END IF;
 IF j.dataset='AGREEMENT_MESSAGES' THEN
  IF NOT private.retention_agreement_lock(j.agreement_id,j.group_id,j.account_id) THEN
   RAISE EXCEPTION 'RETENTION_STORAGE_NOT_AVAILABLE' USING ERRCODE='55000';END IF;
 ELSE PERFORM 1 FROM public.needs WHERE id=j.need_id FOR UPDATE;END IF;
 PERFORM pg_advisory_xact_lock(private.media_evidence_key_v5(account));
 SELECT * INTO a FROM private.retention_storage_actions WHERE id=p_action_id AND job_id=j.id FOR UPDATE;
 IF NOT FOUND OR a.attempt_id IS DISTINCT FROM p_attempt_id OR a.account_id IS DISTINCT FROM j.account_id
 THEN RAISE EXCEPTION 'RETENTION_ATTEMPT_STALE' USING ERRCODE='PT409';END IF;
 IF a.state='VERIFIED' THEN RETURN jsonb_build_object('admitted',false,'action',private.retention_storage_document(a,j));END IF;
 IF j.dataset='AGREEMENT_MESSAGES' THEN
  IF NOT private.retention_agreement_storage_lock_asset(j,a) THEN
   RAISE EXCEPTION 'RETENTION_STORAGE_NOT_AVAILABLE' USING ERRCODE='55000';END IF;
 ELSE PERFORM 1 FROM private.owned_media_assets WHERE id=a.asset_id FOR UPDATE;END IF;
 IF private.retention_storage_authorized(j,a) IS NOT true THEN RAISE EXCEPTION 'RETENTION_STORAGE_NOT_AVAILABLE' USING ERRCODE='55000';END IF;
 IF a.state='PENDING' THEN
  UPDATE private.retention_storage_actions SET state='DISPATCHED',first_dispatched_at=coalesce(first_dispatched_at,clock_timestamp()),
   dispatched_at=clock_timestamp(),last_checked_at=clock_timestamp()
   WHERE id=a.id RETURNING * INTO a;admitted:=true;
 END IF;
 RETURN jsonb_build_object('admitted',admitted,'action',private.retention_storage_document(a,j));
END $function$;

CREATE OR REPLACE FUNCTION public.rpc_complete_retention_storage_action_service(p_job_id uuid, p_action_id uuid, p_attempt_id uuid, p_evidence text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE j private.retention_jobs;a private.retention_storage_actions;account uuid;
BEGIN
 IF auth.role() IS DISTINCT FROM 'service_role' THEN RAISE EXCEPTION 'SERVICE_ROLE_REQUIRED' USING ERRCODE='42501';END IF;
 IF p_job_id IS NULL OR p_action_id IS NULL OR p_attempt_id IS NULL
 THEN RAISE EXCEPTION 'RETENTION_INPUT_INVALID' USING ERRCODE='22023';END IF;
 IF p_evidence IS DISTINCT FROM 'STORAGE_OBJECT_ABSENT' THEN RAISE EXCEPTION 'RETENTION_EVIDENCE_INVALID' USING ERRCODE='22023';END IF;
 LOCK TABLE private.retention_policy_sets,private.retention_policy_rules,private.retention_data_classes,private.legal_document_versions IN SHARE MODE;
 SELECT account_id INTO account FROM private.retention_jobs WHERE id=p_job_id;
 IF account IS NULL THEN RAISE EXCEPTION 'RETENTION_JOB_NOT_FOUND' USING ERRCODE='PT409';END IF;
 PERFORM pg_advisory_xact_lock_shared(private.closure_account_key(account));
 PERFORM pg_advisory_xact_lock(hashtextextended('uskoci:retention:'||account::text,0));
 SELECT * INTO j FROM private.retention_jobs WHERE id=p_job_id FOR UPDATE;
 IF NOT FOUND OR j.account_id IS DISTINCT FROM account THEN RAISE EXCEPTION 'RETENTION_JOB_NOT_FOUND' USING ERRCODE='PT409';END IF;
 IF j.dataset='AGREEMENT_MESSAGES' THEN
  IF NOT private.retention_agreement_lock(j.agreement_id,j.group_id,j.account_id) THEN
   RAISE EXCEPTION 'RETENTION_STORAGE_NOT_AVAILABLE' USING ERRCODE='55000';END IF;
 ELSE PERFORM 1 FROM public.needs WHERE id=j.need_id FOR UPDATE;END IF;
 PERFORM pg_advisory_xact_lock(private.media_evidence_key_v5(account));
 SELECT * INTO a FROM private.retention_storage_actions WHERE id=p_action_id AND job_id=j.id FOR UPDATE;
 IF NOT FOUND OR a.attempt_id IS DISTINCT FROM p_attempt_id OR a.account_id IS DISTINCT FROM j.account_id
 THEN RAISE EXCEPTION 'RETENTION_ATTEMPT_STALE' USING ERRCODE='PT409';END IF;
 IF a.state='PENDING' THEN RAISE EXCEPTION 'RETENTION_STORAGE_NOT_DISPATCHED' USING ERRCODE='PT409';END IF;
 IF a.state='VERIFIED' THEN RETURN private.retention_storage_document(a,j)||jsonb_build_object('evidence',p_evidence);END IF;
 IF j.dataset='AGREEMENT_MESSAGES' THEN
  IF NOT private.retention_agreement_storage_lock_asset(j,a) THEN
   RAISE EXCEPTION 'RETENTION_STORAGE_NOT_AVAILABLE' USING ERRCODE='55000';END IF;
 ELSE PERFORM 1 FROM private.owned_media_assets WHERE id=a.asset_id FOR UPDATE;END IF;
 IF private.retention_storage_authorized(j,a) IS NOT true THEN RAISE EXCEPTION 'RETENTION_STORAGE_NOT_AVAILABLE' USING ERRCODE='55000';END IF;
 IF EXISTS(SELECT 1 FROM storage.objects WHERE bucket_id=a.bucket AND name=a.object_path)
 THEN RAISE EXCEPTION 'RETENTION_STORAGE_NOT_ABSENT' USING ERRCODE='55000';END IF;
 UPDATE private.retention_storage_actions SET state='VERIFIED',verified_at=clock_timestamp(),last_checked_at=clock_timestamp()
  WHERE id=a.id RETURNING * INTO a;
 UPDATE private.retention_jobs SET next_attempt_at=clock_timestamp() WHERE id=j.id;
 RETURN private.retention_storage_document(a,j)||jsonb_build_object('evidence',p_evidence);
END $function$;

CREATE OR REPLACE FUNCTION private.execute_retention_job(p_job_id uuid, p_attempt_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare j private.retention_jobs;b jsonb;v jsonb;now_at timestamptz;code text;v_result jsonb;message_count integer:=0;account uuid;
begin
 IF EXISTS(SELECT 1 FROM private.retention_jobs WHERE id=p_job_id AND dataset='AGREEMENT_MESSAGES') THEN
  RETURN private.execute_agreement_retention_job(p_job_id,p_attempt_id);
 END IF;
 IF EXISTS(SELECT 1 FROM private.retention_jobs WHERE id=p_job_id AND dataset='NEED_TERMINAL_UNAGREED') THEN
  RETURN private.execute_need_retention_job(p_job_id,p_attempt_id);
 END IF;

 lock table private.retention_policy_sets,private.retention_policy_rules,private.retention_data_classes,private.legal_document_versions in share mode;
 select account_id into account from private.retention_jobs where id=p_job_id;if not found then raise exception 'RETENTION_JOB_NOT_FOUND';end if;
 -- Preserve immutable result replay; acquire the shared closure fence first.
 perform pg_advisory_xact_lock_shared(private.closure_account_key(account));
 perform pg_advisory_xact_lock(hashtextextended('uskoci:retention:'||account::text,0));
 select * into j from private.retention_jobs where id=p_job_id for update;
 if p_attempt_id is null or j.attempt_id<>p_attempt_id then raise exception 'RETENTION_ATTEMPT_STALE' using errcode='PT409';end if;
 if j.result is not null then return j.result||jsonb_build_object('idempotentReplay',true);end if;
 perform 1 from public.ai_conversations where id=j.conversation_id for update;
 now_at:=clock_timestamp();b:=private.retention_execution_binding();v:=private.retention_ai_candidate(j.conversation_id);
 code:=case when j.lease_until<=now_at then 'LEASE_EXPIRED'
   when exists(select 1 from private.retention_holds where account_id=j.account_id and active and (conversation_id is null or conversation_id=j.conversation_id)) then 'HELD'
   when b is null or b->>'sha256'<>j.policy_sha256 then 'POLICY_CHANGED'
   when not coalesce(private.retention_ai_source_ready(),false) or v is null or v->>'sha256'<>j.source_sha256 or j.due_at>now_at then 'SOURCE_CHANGED' else null end;
 if code is null then
   begin
     -- No network or Storage work: final hold check and complete deletion commit
     -- atomically under the account+parent locks. The candidate has no facts,
     -- proposals, draft receipts or links to Need/edit evidence.
     message_count:=(v->>'messageCount')::integer;
     delete from public.ai_conversations where id=j.conversation_id;
     if not found then raise exception 'RETENTION_SOURCE_DISAPPEARED';end if;
     v_result:=jsonb_build_object('jobId',j.id,'status','SUCCEEDED','deletedConversation',true,'deletedMessages',message_count,'idempotentReplay',false);
     update private.retention_jobs set status='SUCCEEDED',result=v_result,last_code=null,next_attempt_at=null,updated_at=clock_timestamp() where id=j.id;
     perform private.audit_marketplace(null,'RETENTION_DELETE_COMPLETED','SYSTEM',j.id,null,jsonb_build_object('dataset',j.dataset,'policyId',j.policy_id,'deletedMessages',message_count));
     return v_result;
   exception when others then
     -- Subtransaction rollback restores every deleted row before recording a
     -- bounded technical retry. Never expose exception text or private content.
     code:='EXECUTION_FAILED';
   end;
 end if;
 v_result:=jsonb_build_object('jobId',j.id,'status',case when code='EXECUTION_FAILED' then 'FAILED' else 'BLOCKED' end,
 'code',code,'deletedConversation',false,'deletedMessages',0,'idempotentReplay',false);
 update private.retention_jobs set status=case when code='EXECUTION_FAILED' then 'FAILED' else 'BLOCKED' end,last_code=code,result=v_result,
  next_attempt_at=case when attempt_number<5 then clock_timestamp()+interval '60 seconds' else null end,updated_at=clock_timestamp() where id=j.id;
 perform private.audit_marketplace(null,'RETENTION_DELETE_DEFERRED','SYSTEM',j.id,null,jsonb_build_object('code',code,'attempt',j.attempt_number));
 return v_result;
end $function$;

CREATE OR REPLACE FUNCTION private.retention_maintenance(p_batch integer DEFAULT 25)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
 SET "TimeZone" TO 'UTC'
AS $function$
DECLARE i integer;j jsonb;r jsonb;consent jsonb;agreements jsonb;deleted integer:=0;needs integer:=0;deferred integer:=0;
BEGIN
 FOR i IN 1..greatest(1,least(coalesce(p_batch,25),25)) LOOP
  j:=private.claim_retention_job();IF j->>'kind'<>'CLAIMED' THEN EXIT;END IF;
  r:=private.execute_retention_job((j->>'jobId')::uuid,(j->>'attemptId')::uuid);
  IF r->>'status'='SUCCEEDED' THEN
   IF j->>'dataset'='NEED_TERMINAL_UNAGREED' THEN needs:=needs+1;ELSE deleted:=deleted+1;END IF;
  ELSE deferred:=deferred+1;END IF;
 END LOOP;
 consent:=private.retention_legal_consent_maintenance(p_batch);
 agreements:=private.retention_agreement_maintenance(p_batch);
 RETURN jsonb_build_object('deletedConversations',deleted,'deletedNeeds',needs,'deferred',deferred,
  'state',coalesce(nullif(j->>'kind','CLAIMED'),'BATCH_COMPLETED'),'code',j->>'code','storageCleanup','TASK_AND_COMPLETED_AGREEMENT_MEDIA','legalConsent',consent,'agreementMessages',agreements);
END $function$;

CREATE OR REPLACE FUNCTION private.edge_worker_tick_v5(p_at timestamp with time zone DEFAULT statement_timestamp())
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  v_base text;
  v_key text;
  v_workers jsonb := '{}'::jsonb;
  w record;
begin
  -- Close provider tickets older than the 24h receipt window even when
  -- Expo transport is disabled. The previous expiration lived only inside
  -- rpc_claim_push_transport, which an inactive transport never reaches.
  -- No new sends, claims, provider calls or ticket replays are created here.
  UPDATE public.notification_push_attempts a
     SET transport_state='UNKNOWN', outcome='FATAL',
         error_code='RECEIPT_UNAVAILABLE', lease_id=NULL, lease_until=NULL
   WHERE a.transport_state='TICKET_PENDING'
     AND a.ticket_received_at IS NOT NULL
     AND a.ticket_received_at <= p_at - interval '24 hours'
     AND (a.lease_until IS NULL OR a.lease_until <= p_at);
  select s.decrypted_secret into v_base from vault.decrypted_secrets s where s.name = 'uskoci_edge_base_url';
  select s.decrypted_secret into v_key from vault.decrypted_secrets s where s.name = 'uskoci_edge_worker_key';
  -- Only a Supabase project address over HTTPS, or the disposable local stack's own gateway.
  if v_base is null or v_base !~ '^(https://[a-z0-9]{20}\.supabase\.co|http://supabase_kong_[a-z0-9_-]+:8000)$' then
    return jsonb_build_object('kind', 'NOT_CONFIGURED', 'missing', 'BASE_URL');
  end if;
  -- The shape of a server key, a legacy JWT or a secret key (the length is checked apart: a regular expression
  -- repetition count cannot exceed 255). The key itself is never returned or logged.
  if v_key is null or length(v_key) not between 16 and 4096 or v_key !~ '^[A-Za-z0-9._~-]+$' then
    return jsonb_build_object('kind', 'NOT_CONFIGURED', 'missing', 'WORKER_KEY');
  end if;
  -- One call a minute per worker, and only when it has work. Every worker finishes or gives up inside
  -- 55 seconds, so two calls to the same worker never overlap. "Has work" may be wider than what a worker
  -- would take, never narrower: a wasted call is harmless, a skipped one leaves the work where it is.
  for w in
    select * from (values
      ('PUSH', 'uskoci-push-transport', '{"action":"tick"}'::jsonb,
        exists (select 1 from public.notification_deliveries d
                 where d.channel = 'PUSH' and d.push_started_at is null
                   and d.state in ('CREATED', 'QUEUED', 'FAILED_RETRYABLE'))
        or exists (select 1 from public.notification_push_attempts a
                    where a.transport_state in ('PENDING', 'RETRYABLE', 'SEND_LEASED', 'SEND_STARTED',
                                                'TICKET_PENDING', 'RECEIPT_LEASED'))),
      ('DATA_EXPORT', 'uskoci-data-export-worker', '{"action":"tick"}'::jsonb,
        (private.data_export_policy_binding() is not null
          and exists (select 1 from public.data_export_requests r
                       where r.export_revoked_at is null and r.status in ('REQUESTED', 'PROCESSING')))
        or exists (select 1 from private.data_export_artifacts x where x.cleanup_not_before <= p_at)),
      ('ACCOUNT_CLOSURE', 'uskoci-account-closure-worker', '{"action":"maintenance","maxSteps":8}'::jsonb,
        (private.closure_erasure_binding_v5() is not null
        and exists (select 1 from private.closure_executions_v5 e where e.state = 'EXECUTING'))
        or ((private.retention_need_binding() is not null or private.retention_agreement_binding() is not null) and coalesce(private.retention_ai_source_ready(),false)
        and exists(select 1 from private.retention_storage_actions where state<>'VERIFIED')))
    ) x(worker, slug, body, has_work)
  loop
    if w.has_work then
      v_workers := v_workers || jsonb_build_object(w.worker, jsonb_build_object('requestId',
        net.http_post(
          url := v_base || '/functions/v1/' || w.slug,
          body := w.body,
          -- PKG-030a: on apikey. A secret key (sb_secret_) is not a JWT, so as a Bearer it never passes the gateway.
          headers := jsonb_build_object('Content-Type', 'application/json', 'apikey', v_key),
          timeout_milliseconds := 60000)));
    else
      v_workers := v_workers || jsonb_build_object(w.worker, 'IDLE');
    end if;
  end loop;
  return jsonb_build_object('kind', 'TICKED', 'workers', v_workers);
end
$function$;

CREATE OR REPLACE FUNCTION public.rpc_get_retention_execution_status()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
 SET "TimeZone" TO 'UTC'
AS $function$
DECLARE b jsonb;n jsonb;l jsonb;g jsonb;s boolean;unsupported jsonb;
BEGIN
 IF auth.uid() IS NULL THEN RAISE EXCEPTION 'AUTH_REQUIRED' USING ERRCODE='28000';END IF;
 b:=private.retention_execution_binding();n:=private.retention_need_binding();l:=private.retention_legal_consent_binding();g:=private.retention_agreement_binding();s:=coalesce(private.retention_ai_source_ready(),false);
 SELECT coalesce(jsonb_agg(code ORDER BY code),'[]'::jsonb) INTO unsupported FROM private.retention_data_classes
  WHERE active AND code NOT IN('AI_VOLATILE','NEED_PUBLIC','LEGAL_CONSENT','AGREEMENT_MESSAGES');
 RETURN jsonb_build_object('engineVersion','R10_RETENTION_V4','executionAdmitted',s AND (b IS NOT NULL OR n IS NOT NULL OR l IS NOT NULL OR g IS NOT NULL),
  'policyVersion',b->>'policyVersion','datasets',jsonb_build_array(
   jsonb_build_object('dataset','AI_ABANDONED_UNBOUND','dataClass','AI_VOLATILE','action','DELETE','ready',s AND b IS NOT NULL,
    'reason',CASE WHEN b IS NULL THEN 'POLICY_NOT_READY' WHEN NOT s THEN 'SOURCE_NOT_READY' END),
   jsonb_build_object('dataset','NEED_TERMINAL_UNAGREED','dataClass','NEED_PUBLIC','action','DELETE','ready',s AND n IS NOT NULL,
    'reason',CASE WHEN n IS NULL THEN 'POLICY_NOT_READY' WHEN NOT s THEN 'SOURCE_NOT_READY' END),
   jsonb_build_object('dataset','LEGAL_CONSENT_CLOSED','dataClass','LEGAL_CONSENT','action','DELETE','ready',s AND l IS NOT NULL,
    'reason',CASE WHEN l IS NULL THEN 'POLICY_NOT_READY' WHEN NOT s THEN 'SOURCE_NOT_READY' END),
   jsonb_build_object('dataset','AGREEMENT_MESSAGES','dataClass','AGREEMENT_MESSAGES','action','REDACT_CONTENT_AND_DELETE_MEDIA',
    'scope','PROVEN_COMPLETED_ONLY','calendarYears',1,'calendarZone','UTC','ready',s AND g IS NOT NULL,
    'reason',CASE WHEN g IS NULL THEN 'POLICY_NOT_READY' WHEN NOT s THEN 'SOURCE_NOT_READY' END)),
  'unsupportedDataClasses',unsupported,'storageCleanup','TASK_AND_COMPLETED_AGREEMENT_MEDIA');
END $function$;

CREATE OR REPLACE FUNCTION private.closure_source_digest_v5()
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
 select encode(extensions.digest(convert_to(private.closure_schema_digest_v5_139()||':'||private.closure_erasure_program_digest_v5()||':'||private.agreement_invalidation_surface_v1()||':'||private.agreement_voice_surface_v1()||':'||string_agg(signature||':'||md5(p.prosrc),E'\n' order by signature),'UTF8'),'sha256'),'hex')
 from unnest(array['private.agreement_execution_cancelled_clock_v1()','private.agreement_cancellation_facts_v1(uuid)','private.retention_agreement_binding()','private.retention_agreement_candidate(uuid,uuid,uuid)','private.retention_agreement_lock(uuid,uuid,uuid)','private.retention_agreement_held(jsonb)','private.retention_agreement_assets(private.retention_jobs)','private.retention_agreement_asset_blocker(private.retention_jobs,text,jsonb,boolean)','private.retention_agreement_mutation_allowed(oid,text,jsonb,jsonb)','private.retention_agreement_apply_row(uuid,regclass,uuid)','private.claim_agreement_retention_job(uuid)','private.execute_agreement_retention_job(uuid,uuid)','private.retention_agreement_maintenance(integer)','private.retention_agreement_storage_authorized(private.retention_jobs,private.retention_storage_actions)','private.retention_agreement_storage_lock_asset(private.retention_jobs,private.retention_storage_actions)','private.retention_agreement_storage_delete_allowed(text,text,uuid)','private.ai_task_review_immutable()','private.claim_need_retention_job(uuid)','private.claim_retention_job(uuid)','private.dispatch_match_fact_capture_v1()','private.edge_worker_tick_v5(timestamp with time zone)','private.execute_need_retention_job(uuid,uuid)','private.execute_retention_job(uuid,uuid)','private.guard_ai_fact_schema()','private.guard_ai_fact_write()','private.guard_media_evidence_asset_v5()','private.guard_need_edit_base_marker()','private.guard_need_write()','private.guard_profile_write()','private.guard_remaining_search_close_fields()','private.guard_retention_ai_origin()','private.reject_need_publication_decision_mutation()','private.retention_assert_media_path_available(text)','private.retention_execution_binding()','private.retention_legal_consent_binding()','private.retention_legal_consent_maintenance(integer)','public.rpc_accept_legal_bundle(text)','public.rpc_accept_reviewed_legal_bundle(text,text,text)','private.closure_assert_open(uuid,uuid)','private.closure_account_key(uuid)','private.closure_account_restricted(uuid)','private.retention_maintenance(integer)','private.retention_need_account_held(uuid)','private.retention_need_apply_row(uuid,text,tid,jsonb,jsonb)','private.retention_need_binding()','private.retention_need_candidate(uuid,timestamp with time zone)','private.retention_need_conversation_held(uuid,uuid)','private.retention_need_conversations(uuid)','private.retention_need_ids(jsonb,text)','private.retention_need_media_exclusive(uuid,uuid)','private.retention_need_mutation_allowed(oid,text,jsonb,jsonb)','private.retention_need_patch(text,jsonb,text)','private.retention_need_relations()','private.retention_need_row_blocker(private.retention_jobs,text,jsonb)','private.retention_need_scope(text)','private.retention_need_scope_snapshot(uuid,jsonb)','private.retention_need_terminal_clock()','private.retention_storage_authorized(private.retention_jobs,private.retention_storage_actions)','private.retention_storage_document(private.retention_storage_actions,private.retention_jobs)','private.retention_storage_path_retired(text)','private.retention_storage_write_fence()','private.set_updated_at()','public.rpc_ai_need_review_v2(uuid)','public.rpc_claim_retention_storage_action_service()','public.rpc_complete_retention_storage_action_service(uuid,uuid,uuid,text)','public.rpc_dispatch_retention_storage_action_service(uuid,uuid,uuid)','public.rpc_get_ai_confirmed_pin_state(uuid)','public.rpc_get_need_location_review(uuid)','public.rpc_get_retention_execution_status()','public.rpc_read_task(uuid)','public.rpc_record_need_publication_decision_service(uuid,integer,text,text,text,text[],text,text[],text,text,jsonb,jsonb)','rls_private.retention_need_source_visible(uuid)','private.data_export_descriptor(uuid,uuid)','private.data_export_lock(uuid,uuid,boolean)','private.data_export_maintenance(integer)','private.data_export_part_document(private.data_export_artifacts)','private.revoke_data_export_receipt(uuid,uuid)','public.rpc_authorize_data_export_download(uuid,uuid)','public.rpc_claim_data_export(uuid,uuid)','public.rpc_claim_data_export_cleanup(uuid,uuid)','public.rpc_complete_data_export(uuid,uuid,bigint,text)','public.rpc_complete_data_export_cleanup(uuid,uuid,uuid,boolean)','public.rpc_confirm_data_export_download(uuid,uuid)','public.rpc_fail_data_export(uuid,uuid,text,boolean)','public.rpc_get_data_export_status()','public.rpc_record_data_export_part(uuid,uuid,integer,integer,text,boolean)','public.rpc_renew_data_export_lease(uuid,uuid)','public.rpc_request_data_export(text)','public.rpc_resolve_data_export_download(uuid,uuid,uuid)','private.capture_agreement_media_v5(uuid,integer,boolean)','private.capture_case_media_v5(text,uuid,bigint,uuid,uuid,uuid,uuid)',
 'private.media_owner_protected_v5(uuid)','private.media_evidence_key_v5(uuid)','private.closure_blockers_v5(uuid)','private.resolve_media_snapshot_v5(uuid,jsonb)',
 'private.support_auth_v5(uuid)','private.support_operator_key_v5()','private.support_command_key_v5(uuid,uuid)',
 'private.support_safe_exit_v5(uuid,uuid)','private.support_operator_revision_v5(uuid)','private.support_immutable_v5()',
 'private.support_case_guard_v5()','private.support_command_document_v5(uuid,uuid)',
 'public.rpc_support_read_command_v5(uuid,uuid)','public.rpc_support_cancel_command_v5(uuid,uuid)',
 'private.support_reference_v5(uuid,jsonb)','private.support_capture_media_v5(uuid,integer,jsonb)',
 'private.support_safety_case_v5(private.safety_reports,boolean)','private.support_safety_capture_v5()','private.support_safety_closure_v5()',
 'private.support_event_document_v5(private.support_events_v5)','private.support_decision_document_v5(private.support_decisions_v5)',
 'private.support_allowed_actions_v5(private.support_cases_v5,uuid,integer)',
 'public.rpc_support_set_operator_service_v5(uuid,boolean,integer,uuid)','public.rpc_support_submit_v5(uuid,uuid,text,uuid,integer,text)',
 'public.rpc_support_capabilities_v5(uuid)','public.rpc_support_inbox_v5(uuid,text,text)',
 'public.rpc_support_detail_v5(uuid,uuid,text)','public.rpc_support_mark_read_v5(uuid,uuid,text)',
 'public.rpc_support_find_context_v5(uuid,text,uuid)','public.rpc_support_media_service_v5(uuid,uuid,uuid,uuid)',
 'public.rpc_closure_api_guard()',
 'private.agreement_photo_key_v5(uuid)','private.agreement_photo_context_v5(uuid,uuid,integer,boolean)',
 'private.agreement_photo_document_v5(private.agreement_photo_uploads_v5)','private.agreement_photo_transfer_v5(private.agreement_photo_uploads_v5)',
 'private.agreement_photo_message_guard_v5()','private.agreement_photo_link_guard_v5()','private.agreement_photo_asset_guard_v5()','private.agreement_photo_storage_guard_v5()',
 'public.rpc_agreement_photo_upload_service_v5(uuid,uuid,text,uuid,integer,uuid,jsonb)','public.rpc_agreement_photo_read_service_v5(uuid,uuid,uuid,uuid,uuid)',
 'public.rpc_send_agreement_photo_message_v5(uuid,uuid,integer,text,text,uuid[])','public.rpc_read_agreement_photo_messages_v5(uuid,uuid,uuid[])','private.closure_redaction_allowed_v5(oid,text,jsonb,jsonb)','private.closure_redaction_relations_v5()','private.closure_erasure_media_protected_v5(uuid,text)','private.closure_erasure_agreement_protected_v5(uuid)','private.closure_erasure_scope_author_v5(uuid,integer)','private.closure_erasure_exceptions_v5(uuid)','private.closure_redaction_scope_v5(text)','private.closure_redaction_patch_v5(text,jsonb,uuid,uuid)','private.closure_erasure_lock_v5(uuid)','private.closure_erasure_hard_blockers_v5(uuid)','private.closure_erasure_binding_v5()','private.closure_erasure_assert_current_v5(private.closure_executions_v5)','private.closure_erasure_progress_v5(private.closure_executions_v5)','private.closure_erasure_refresh_steps_v5(private.closure_executions_v5)','private.closure_auth_dispatched_v5(uuid)','private.closure_support_source_fence_v5(uuid,text,uuid)','public.rpc_redact_account_closure_step_service(uuid,uuid,uuid,uuid)','public.rpc_review_account_closure_execution(uuid)','public.rpc_start_account_closure_execution(uuid,uuid,integer,uuid,text)','public.rpc_claim_account_closure_action_service(uuid,uuid)','public.rpc_dispatch_account_closure_action_service(uuid,uuid,uuid,uuid)','public.rpc_complete_account_closure_action_service(uuid,uuid,uuid,uuid,text)','public.rpc_finalize_account_closure_service(uuid,uuid)','public.rpc_read_account_closure_execution(uuid,uuid)','public.rpc_list_account_closure_work_service(integer)','public.handle_uskoci_auth_user_updated()','private.closure_assert_current_v5(private.closure_executions_v5)',
 'public.rpc_agreement_invalidation_visible_v1(uuid)','private.agreement_message_invalidate_v1()',
 'private.agreement_invalidation_cleanup_v1()','private.agreement_invalidation_surface_v1()','private.agreement_voice_key_v1(uuid)','private.agreement_voice_context_v1(uuid,uuid,integer,boolean)','private.agreement_voice_document_v1(private.agreement_voice_uploads_v1)','private.agreement_voice_transfer_v1(private.agreement_voice_uploads_v1)','private.agreement_voice_message_guard_v1()','private.agreement_voice_link_guard_v1()','private.agreement_voice_asset_guard_v1()','private.agreement_voice_storage_guard_v1()','public.rpc_agreement_voice_upload_service_v1(uuid,uuid,text,uuid,integer,uuid,jsonb)','public.rpc_agreement_voice_read_service_v1(uuid,uuid,uuid,uuid,uuid)','public.rpc_send_agreement_voice_message_v1(uuid,uuid,integer,text,uuid)','private.agreement_voice_surface_v1()','private.ai_location_context_valid(jsonb)','private.ai_location_request_hash(uuid,text,jsonb)','private.ai_location_review_matches(uuid,jsonb)','private.ai_location_turn_document(uuid,uuid,uuid)','private.ai_claim_need_turn_context_v1(uuid,uuid,uuid,text,jsonb)','public.rpc_ai_claim_need_location_turn_v1_service(uuid,uuid,uuid,text,jsonb)','public.rpc_ai_complete_need_location_turn_v1_service(uuid,uuid,uuid,uuid,text,text,text,jsonb,jsonb,text)','public.rpc_ai_read_need_location_turn_v1(uuid,uuid)','public.rpc_ai_read_need_location_turn_v1_service(uuid,uuid,uuid)','public.rpc_ai_claim_need_turn_v2_service(uuid,uuid,uuid,text)','private.ai_need_turn_status(uuid,uuid,uuid)','public.rpc_claim_push_transport(text)','public.rpc_begin_push_send(uuid,uuid)','public.rpc_complete_push_transport(uuid,uuid,text,text)','private.push_session_valid(uuid,uuid)','private.push_suppression(public.notification_deliveries)','private.admit_push_single_target_v1(uuid,uuid,uuid,text,uuid,uuid,uuid,bigint,uuid,timestamptz,timestamptz)','public.rpc_claim_push_single_target(uuid)','public.rpc_claim_push_single_target_receipt(uuid)','private.revoke_push_single_target_v1(uuid)','private.closure_taxonomy_inventory_v1()','private.closure_taxonomy_semantic_keys_v1()','private.closure_taxonomy_reset_sections_v1()','private.closure_taxonomy_scope_v1(text)','private.closure_taxonomy_owner_immutable_v1()','private.closure_taxonomy_held_v1(text,jsonb,uuid)','private.closure_taxonomy_patch_v1(text,jsonb,uuid,uuid)','private.closure_taxonomy_try_owner_v1(uuid)','private.closure_taxonomy_profile_erasing_v1(uuid)','private.closure_taxonomy_semantic_v1(jsonb)','private.closure_taxonomy_project_v1(text,jsonb,uuid)','private.closure_taxonomy_export_rows_v1(uuid)','private.closure_taxonomy_export_catalog_v1()','public.rpc_taxonomy_bind_reviewed_worker_service(uuid,uuid,uuid,uuid)','private.data_export_policy_binding()','public.rpc_taxonomy_capture_gemini_turn_hints_service(uuid,uuid,uuid,uuid,uuid,text,bigint,jsonb)','private.taxonomy_signed_binding_requeue_v1()','private.data_export_dataset_catalog()','public.rpc_taxonomy_assign_worker_categories_service(uuid,uuid[])','public.rpc_taxonomy_bind_reviewed_need_service(uuid,uuid,uuid,uuid,integer)','private.data_export_projection_sha_v5()','public.rpc_set_worker_execution_modes(uuid,text[])','private.sync_worker_skills_to_taxonomy_capabilities(uuid,text[])','private.data_export_snapshot(uuid,uuid,jsonb,timestamp with time zone)','private.taxonomy_handoff_fit_v1(uuid,uuid)','private.taxonomy_handoff_display_v1(jsonb)','private.taxonomy_handoff_compatible_v1(jsonb,jsonb)','private.taxonomy_preserve_review_handoff_v1(jsonb,uuid,uuid)','private.taxonomy_handoff_valid_v1(jsonb)',
 'private.group_can_send_v5(private.group_conversations_v5,uuid)',
 'private.group_media_document_v5(private.group_media_uploads_v5)',
 'private.group_media_link_guard_v5()',
 'private.group_media_message_guard_v5()',
 'private.group_media_metadata_v5(private.group_media_uploads_v5)',
 'private.group_media_storage_guard_v5()',
 'private.group_message_receipt_v5(private.group_messages_v5,boolean)',
 'private.group_message_write_v5(uuid,uuid,uuid,text,uuid)',
 'private.initialize_auth_account_v1(uuid,boolean)',
 'private.notification_preferences_settings(public.notification_preferences)',
 'private.worker_area_fit_v1(jsonb,text,text,text,numeric,numeric)',
 'private.worker_need_geo_area_v1(public.needs,public.app_profiles)',
 'public.handle_uskoci_auth_user_created()',
 'public.rpc_agreement_mutual_cancel_v1(uuid)',
 'public.rpc_cancel_agreement(uuid,text)',
 'public.rpc_complete_google_registration_v1(uuid,boolean)',
 'public.rpc_get_notification_preferences(uuid,text)',
 'public.rpc_get_public_profile(uuid)',
 'public.rpc_group_media_read_service_v5(uuid,uuid,uuid,uuid,uuid)',
 'public.rpc_group_media_upload_service_v5(uuid,uuid,uuid,uuid,text,jsonb)',
 'public.rpc_propose_mutual_cancel_v1(uuid,integer,text,uuid)',
 'public.rpc_read_group_messages_v5(uuid,uuid,text,text)',
 'public.rpc_read_locality_boundaries_service(text[])',
 'public.rpc_send_group_media_message_v5(uuid,uuid,uuid,text,uuid)',
 'public.rpc_send_group_message_v5(uuid,uuid,uuid,text)',
 'public.rpc_set_notification_preferences(uuid,text,jsonb,bigint)',
 'public.rpc_store_locality_boundary_service(text,text,text,jsonb)']) signature
 join pg_proc p on p.oid=to_regprocedure(signature) having count(*)=253
$function$;

CREATE OR REPLACE FUNCTION private.closure_erasure_program_digest_v5()
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
 -- Do not include retention_ai_source_ready(): its body contains the approved digest literal.
 with extra_required as (select signature,to_regprocedure(signature) oid from unnest(array['private.agreement_execution_cancelled_clock_v1()','private.agreement_cancellation_facts_v1(uuid)','private.retention_agreement_binding()','private.retention_agreement_candidate(uuid,uuid,uuid)','private.retention_agreement_lock(uuid,uuid,uuid)','private.retention_agreement_held(jsonb)','private.retention_agreement_assets(private.retention_jobs)','private.retention_agreement_asset_blocker(private.retention_jobs,text,jsonb,boolean)','private.retention_agreement_mutation_allowed(oid,text,jsonb,jsonb)','private.retention_agreement_apply_row(uuid,regclass,uuid)','private.claim_agreement_retention_job(uuid)','private.execute_agreement_retention_job(uuid,uuid)','private.retention_agreement_maintenance(integer)','private.retention_agreement_storage_authorized(private.retention_jobs,private.retention_storage_actions)','private.retention_agreement_storage_lock_asset(private.retention_jobs,private.retention_storage_actions)','private.retention_agreement_storage_delete_allowed(text,text,uuid)',
'private.ai_need_turn_status(uuid,uuid,uuid)','private.ai_task_review_immutable()','private.claim_need_retention_job(uuid)','private.dispatch_match_fact_capture_v1()','private.edge_worker_tick_v5(timestamp with time zone)','private.execute_need_retention_job(uuid,uuid)','private.guard_ai_fact_schema()','private.guard_ai_fact_write()','private.guard_media_evidence_asset_v5()','private.guard_need_edit_base_marker()','private.guard_need_write()','private.guard_profile_write()','private.guard_remaining_search_close_fields()','private.guard_retention_ai_origin()','private.reject_need_publication_decision_mutation()','private.retention_assert_media_path_available(text)','private.retention_legal_consent_binding()','private.retention_legal_consent_maintenance(integer)','public.rpc_accept_legal_bundle(text)','public.rpc_accept_reviewed_legal_bundle(text,text,text)','private.retention_maintenance(integer)','private.retention_need_account_held(uuid)','private.retention_need_apply_row(uuid,text,tid,jsonb,jsonb)','private.retention_need_binding()','private.retention_need_candidate(uuid,timestamp with time zone)','private.retention_need_conversation_held(uuid,uuid)','private.retention_need_conversations(uuid)','private.retention_need_ids(jsonb,text)','private.retention_need_media_exclusive(uuid,uuid)','private.retention_need_mutation_allowed(oid,text,jsonb,jsonb)','private.retention_need_patch(text,jsonb,text)','private.retention_need_relations()','private.retention_need_row_blocker(private.retention_jobs,text,jsonb)','private.retention_need_scope(text)','private.retention_need_scope_snapshot(uuid,jsonb)','private.retention_need_terminal_clock()','private.retention_storage_authorized(private.retention_jobs,private.retention_storage_actions)','private.retention_storage_document(private.retention_storage_actions,private.retention_jobs)','private.retention_storage_path_retired(text)','private.retention_storage_write_fence()','private.set_updated_at()','public.rpc_ai_need_review_v2(uuid)','public.rpc_claim_retention_storage_action_service()','public.rpc_complete_retention_storage_action_service(uuid,uuid,uuid,text)','public.rpc_dispatch_retention_storage_action_service(uuid,uuid,uuid)','public.rpc_get_need_location_review(uuid)','public.rpc_get_retention_execution_status()','public.rpc_read_task(uuid)','public.rpc_record_need_publication_decision_service(uuid,integer,text,text,text,text[],text,text[],text,text,jsonb,jsonb)','rls_private.retention_need_source_visible(uuid)',  'private.data_export_descriptor(uuid,uuid)',
  'private.data_export_lock(uuid,uuid,boolean)',
  'private.data_export_maintenance(integer)',
  'private.data_export_part_document(private.data_export_artifacts)',
  'private.revoke_data_export_receipt(uuid,uuid)',
  'public.rpc_authorize_data_export_download(uuid,uuid)',
  'public.rpc_claim_data_export(uuid,uuid)',
  'public.rpc_claim_data_export_cleanup(uuid,uuid)',
  'public.rpc_complete_data_export(uuid,uuid,bigint,text)',
  'public.rpc_complete_data_export_cleanup(uuid,uuid,uuid,boolean)',
  'public.rpc_confirm_data_export_download(uuid,uuid)',
  'public.rpc_fail_data_export(uuid,uuid,text,boolean)',
  'public.rpc_get_data_export_status()',
  'public.rpc_record_data_export_part(uuid,uuid,integer,integer,text,boolean)',
  'public.rpc_renew_data_export_lease(uuid,uuid)',
  'public.rpc_request_data_export(text)',
  'public.rpc_resolve_data_export_download(uuid,uuid,uuid)',
  'private.taxonomy_review_candidate_projection_v2(text, jsonb, jsonb, uuid, uuid)',
  'private.taxonomy_validate_capture_v2(jsonb, text, jsonb)',
  'private.taxonomy_commit_signed_capture_v2(uuid, uuid, text, uuid)',
  'public.rpc_save_need_location_review(uuid, text, jsonb, boolean)',
  'private.ai_pin_guard_review()',
  'public.rpc_get_ai_confirmed_pin_state(uuid)',
  'public.rpc_ai_store_confirmed_pin_result_service(uuid,uuid,text,text,text,boolean,text,boolean,text)',
  'public.rpc_ai_confirmed_pin_context_service(uuid,uuid,text)',
  'public.rpc_ai_complete_confirmed_pin_event_service(uuid,uuid,text,text,text,boolean,text,boolean,text)',
  'private.worker_provider_capacity_bind_review_v1()',
  'private.worker_bind_confirmed_review_v1(uuid,uuid,uuid,uuid)',
  'private.worker_provider_capacity_context_v1(uuid,uuid,jsonb)',
  'private.worker_provider_capacity_draft_next_v1(jsonb,jsonb,jsonb,jsonb,text)',
  'private.worker_provider_capacity_review_v1(uuid,uuid,jsonb)',
  'public.rpc_worker_service_from_application(uuid,uuid,uuid,integer,boolean)',
  'public.rpc_get_worker_execution_modes(uuid,boolean)',
  'private.application_capacity_declare_v1(uuid,uuid,text)',
  'public.rpc_submit_response_with_scope_v2(uuid,integer,uuid,integer,integer,timestamp with time zone,timestamp with time zone,text,text,text,integer,text)',
  'public.rpc_read_response_submit_result_with_scope_v2(uuid,integer,uuid,integer,integer,timestamp with time zone,timestamp with time zone,text,text,text,integer,text)',
  'public.rpc_get_application_provider_capacity_v1(uuid,integer,uuid)',
  'private.stale_response_capacity_v1(uuid,uuid,integer,uuid)',
  'public.rpc_get_stale_response_capacity_v1(uuid,integer,integer)',
  'public.rpc_resolve_stale_response_after_need_edit(uuid,integer,integer,text,text,integer,integer,timestamptz,timestamptz,text,text,integer)',
  'private.data_export_worker_provider_capacities_v1(jsonb)',
  'public.rpc_read_worker_ai_context_service(uuid,uuid)',
  'public.rpc_complete_worker_ai_turn_service(uuid,uuid,uuid,uuid,jsonb)',
  'public.rpc_patch_worker_ai(uuid,integer,jsonb)',
  'public.rpc_prepare_worker_ai_review_taxonomy(uuid,integer,boolean)',
  'public.rpc_prepare_worker_ai_review_taxonomy_confirmed(uuid,integer,boolean,jsonb)',
  'public.rpc_save_worker_ai_review(uuid,text,uuid)',
  'public.rpc_prepare_worker_ai_review(uuid,integer,boolean)',
  'public.rpc_complete_worker_profile(uuid)',
  'public.rpc_complete_worker_ai_turn_with_first_plan_service(uuid,uuid,uuid,uuid,jsonb,jsonb)',
  'private.account_closure_preparation(uuid)',
  'private.provider_capacity_actor_v1()',
  'private.provider_service_categories_v1(uuid)',
  'public.rpc_list_need_candidates(uuid)',
  'public.rpc_list_need_candidates_page(uuid, integer, timestamp with time zone, uuid)',
  'private.provider_service_capacity_snapshot_v1(uuid, uuid)',
  'public.rpc_list_my_service_capacity_v1()',
  'public.rpc_declare_my_service_capacity_v1(uuid, text, integer, uuid)',
  'private.provider_capacity_snapshot_v1(uuid)',
  'public.rpc_resolve_stale_response_after_need_edit(uuid, integer, integer, text, text, integer, integer, timestamp with time zone, timestamp with time zone, text)',
  'public.rpc_get_my_provider_capacity_v1()',
  'public.rpc_declare_my_provider_capacity_v1(text, integer, uuid)',
  'private.ai_account_eligible_v1(uuid)',
  'private.claim_retention_job(uuid)',
  'private.classification_conversation_revision_v1(uuid)',
  'private.classification_hint_owner_open_v1(uuid)',
  'private.closure_account_key(uuid)',
  'private.closure_account_restricted(uuid)',
  'private.closure_assert_open(uuid, uuid)',
  'private.data_export_array_v5(jsonb, text)',
  'private.data_export_scalar_v5(jsonb, text)',
  'private.data_export_task_facts_v5(jsonb)',
  'private.data_export_worker_areas_v5(jsonb)',
  'private.data_export_worker_candidate_v5(jsonb)',
  'private.execute_retention_job(uuid, uuid)',
  'private.public_location_point_sanitize(jsonb)',
  'private.public_location_text_sanitize(text)',
  'private.public_topology_sanitize(jsonb)',
  'private.retention_ai_candidate(uuid)',
  'private.retention_execution_binding()',
  'private.sanitize_need_geography_public_topology()',
  'private.validate_worker_areas_v1(jsonb)',
  'public.rpc_ai_dispatch_prepared_input_service(uuid, uuid, uuid, uuid, text, text)',
  'public.rpc_ai_prepare_input_service(uuid, uuid, uuid, uuid, text, jsonb)',
  'public.rpc_ai_test_budget_reserve_service(uuid, uuid, text, bigint)',
  'public.rpc_claim_ai_task_review_pre_evaluation_service(uuid, uuid, text, text)',
  'public.rpc_clear_my_agreement_period(uuid)',
  'public.rpc_complete_ai_task_review_pre_evaluation_service(uuid, text, uuid, text, text[], text[], text)',
  'public.rpc_decline_response(uuid, integer, integer, text)',
  'public.rpc_get_my_agreement_periods(timestamp with time zone, timestamp with time zone)',
  'public.rpc_prepare_account_closure(uuid, integer, uuid)',
  'public.rpc_read_ai_task_review_pre_evaluation_service(uuid, text, text)',
  'public.rpc_set_my_agreement_period(uuid, timestamp with time zone, timestamp with time zone)',
  'public.rpc_set_retention_hold(uuid, uuid, text, boolean, bigint)',
  'public.rpc_taxonomy_consume_turn_hint_revision_service(uuid, bigint, text)',
  'public.rpc_taxonomy_consume_turn_hint_service(uuid, text)',
  'public.rpc_taxonomy_get_unconsumed_turn_hint_service(uuid, bigint)',
  'public.rpc_taxonomy_store_classification_turn_hint_service(uuid, bigint, text, text, text, text)'
 ,
  'private.agreement_voice_storage_guard_v1()',
  'private.closure_blockers_v5(uuid)',
  'private.closure_erasure_media_protected_v5(uuid,text)',
  'private.closure_redaction_patch_v5(text,jsonb,uuid,uuid)',
  'private.closure_redaction_relations_v5()',
  'private.closure_redaction_scope_v5(text)',
  'private.data_export_dataset_catalog()',
  'private.data_export_snapshot(uuid,uuid,jsonb,timestamp with time zone)',
  'private.group_can_send_v5(private.group_conversations_v5,uuid)',
  'private.group_media_document_v5(private.group_media_uploads_v5)',
  'private.group_media_link_guard_v5()',
  'private.group_media_message_guard_v5()',
  'private.group_media_metadata_v5(private.group_media_uploads_v5)',
  'private.group_media_storage_guard_v5()',
  'private.group_message_receipt_v5(private.group_messages_v5,boolean)',
  'private.group_message_write_v5(uuid,uuid,uuid,text,uuid)',
  'private.initialize_auth_account_v1(uuid,boolean)',
  'private.notification_preferences_settings(public.notification_preferences)',
  'private.support_capture_media_v5(uuid,integer,jsonb)',
  'private.support_reference_v5(uuid,jsonb)',
  'private.worker_area_fit_v1(jsonb,text,text,text,numeric,numeric)',
  'private.worker_need_geo_area_v1(public.needs,public.app_profiles)',
  'public.handle_uskoci_auth_user_created()',
  'public.rpc_agreement_mutual_cancel_v1(uuid)',
  'public.rpc_cancel_agreement(uuid,text)',
  'public.rpc_complete_google_registration_v1(uuid,boolean)',
  'public.rpc_get_notification_preferences(uuid,text)',
  'public.rpc_get_public_profile(uuid)',
  'public.rpc_group_media_read_service_v5(uuid,uuid,uuid,uuid,uuid)',
  'public.rpc_group_media_upload_service_v5(uuid,uuid,uuid,uuid,text,jsonb)',
  'public.rpc_propose_mutual_cancel_v1(uuid,integer,text,uuid)',
  'public.rpc_read_group_messages_v5(uuid,uuid,text,text)',
  'public.rpc_read_locality_boundaries_service(text[])',
  'public.rpc_send_group_media_message_v5(uuid,uuid,uuid,text,uuid)',
  'public.rpc_send_group_message_v5(uuid,uuid,uuid,text)',
  'public.rpc_set_notification_preferences(uuid,text,jsonb,bigint)',
  'public.rpc_store_locality_boundary_service(text,text,text,jsonb)',
  'public.rpc_support_media_service_v5(uuid,uuid,uuid,uuid)'
 ]::text[]) signature)
 select encode(extensions.digest(convert_to(jsonb_build_object(
 'functions',(select jsonb_agg(jsonb_build_object('signature',p.oid::regprocedure::text,'source',md5(p.prosrc),'owner',p.proowner,'acl',p.proacl::text,'definer',p.prosecdef,'strict',p.proisstrict,'volatility',p.provolatile,'language',p.prolang,'config',p.proconfig,'args',p.proargtypes::text,'result',p.prorettype) order by p.oid::regprocedure::text)
 from pg_proc p where p.oid in(select to_regprocedure(x) from unnest('{"private.capture_agreement_media_v5(uuid,integer,boolean)","private.capture_case_media_v5(text,uuid,bigint,uuid,uuid,uuid,uuid)",private.media_owner_protected_v5(uuid),private.media_evidence_key_v5(uuid),private.closure_blockers_v5(uuid),"private.resolve_media_snapshot_v5(uuid,jsonb)",private.support_auth_v5(uuid),private.support_operator_key_v5(),"private.support_command_key_v5(uuid,uuid)","private.support_safe_exit_v5(uuid,uuid)",private.support_operator_revision_v5(uuid),private.support_immutable_v5(),private.support_case_guard_v5(),"private.support_command_document_v5(uuid,uuid)","public.rpc_support_read_command_v5(uuid,uuid)","public.rpc_support_cancel_command_v5(uuid,uuid)","private.support_reference_v5(uuid,jsonb)","private.support_capture_media_v5(uuid,integer,jsonb)","private.support_safety_case_v5(private.safety_reports,boolean)",private.support_safety_capture_v5(),private.support_safety_closure_v5(),private.support_event_document_v5(private.support_events_v5),private.support_decision_document_v5(private.support_decisions_v5),"private.support_allowed_actions_v5(private.support_cases_v5,uuid,integer)","public.rpc_support_set_operator_service_v5(uuid,boolean,integer,uuid)","public.rpc_support_submit_v5(uuid,uuid,text,uuid,integer,text)",public.rpc_support_capabilities_v5(uuid),"public.rpc_support_inbox_v5(uuid,text,text)","public.rpc_support_detail_v5(uuid,uuid,text)","public.rpc_support_mark_read_v5(uuid,uuid,text)","public.rpc_support_find_context_v5(uuid,text,uuid)","public.rpc_support_media_service_v5(uuid,uuid,uuid,uuid)",public.rpc_closure_api_guard(),private.agreement_photo_key_v5(uuid),"private.agreement_photo_context_v5(uuid,uuid,integer,boolean)",private.agreement_photo_document_v5(private.agreement_photo_uploads_v5),private.agreement_photo_transfer_v5(private.agreement_photo_uploads_v5),private.agreement_photo_message_guard_v5(),private.agreement_photo_link_guard_v5(),private.agreement_photo_asset_guard_v5(),private.agreement_photo_storage_guard_v5(),"public.rpc_agreement_photo_upload_service_v5(uuid,uuid,text,uuid,integer,uuid,jsonb)","public.rpc_agreement_photo_read_service_v5(uuid,uuid,uuid,uuid,uuid)","public.rpc_send_agreement_photo_message_v5(uuid,uuid,integer,text,text,uuid[])","public.rpc_read_agreement_photo_messages_v5(uuid,uuid,uuid[])","private.closure_redaction_allowed_v5(oid,text,jsonb,jsonb)",private.closure_redaction_relations_v5(),"private.closure_erasure_media_protected_v5(uuid,text)",private.closure_erasure_agreement_protected_v5(uuid),"private.closure_erasure_scope_author_v5(uuid,integer)",private.closure_erasure_exceptions_v5(uuid),private.closure_redaction_scope_v5(text),"private.closure_redaction_patch_v5(text,jsonb,uuid,uuid)",private.closure_erasure_lock_v5(uuid),private.closure_erasure_hard_blockers_v5(uuid),private.closure_erasure_binding_v5(),private.closure_erasure_assert_current_v5(private.closure_executions_v5),private.closure_erasure_progress_v5(private.closure_executions_v5),private.closure_erasure_refresh_steps_v5(private.closure_executions_v5),private.closure_auth_dispatched_v5(uuid),"private.closure_support_source_fence_v5(uuid,text,uuid)","public.rpc_redact_account_closure_step_service(uuid,uuid,uuid,uuid)",public.rpc_review_account_closure_execution(uuid),"public.rpc_start_account_closure_execution(uuid,uuid,integer,uuid,text)","public.rpc_claim_account_closure_action_service(uuid,uuid)","public.rpc_dispatch_account_closure_action_service(uuid,uuid,uuid,uuid)","public.rpc_complete_account_closure_action_service(uuid,uuid,uuid,uuid,text)","public.rpc_finalize_account_closure_service(uuid,uuid)","public.rpc_read_account_closure_execution(uuid,uuid)",public.rpc_list_account_closure_work_service(integer),public.handle_uskoci_auth_user_updated(),private.closure_assert_current_v5(private.closure_executions_v5),private.closure_source_digest_v5(),private.closure_erasure_program_digest_v5(),private.agreement_voice_key_v1(uuid),"private.agreement_voice_context_v1(uuid,uuid,integer,boolean)",private.agreement_voice_document_v1(private.agreement_voice_uploads_v1),private.agreement_voice_transfer_v1(private.agreement_voice_uploads_v1),private.agreement_voice_message_guard_v1(),private.agreement_voice_link_guard_v1(),private.agreement_voice_asset_guard_v1(),private.agreement_voice_storage_guard_v1(),"public.rpc_agreement_voice_upload_service_v1(uuid,uuid,text,uuid,integer,uuid,jsonb)","public.rpc_agreement_voice_read_service_v1(uuid,uuid,uuid,uuid,uuid)","public.rpc_send_agreement_voice_message_v1(uuid,uuid,integer,text,uuid)",private.agreement_voice_surface_v1(),private.ai_location_context_valid(jsonb),"private.ai_location_request_hash(uuid,text,jsonb)","private.ai_location_review_matches(uuid,jsonb)","private.ai_location_turn_document(uuid,uuid,uuid)","private.ai_claim_need_turn_context_v1(uuid,uuid,uuid,text,jsonb)","public.rpc_ai_claim_need_location_turn_v1_service(uuid,uuid,uuid,text,jsonb)","public.rpc_ai_complete_need_location_turn_v1_service(uuid,uuid,uuid,uuid,text,text,text,jsonb,jsonb,text)","public.rpc_ai_read_need_location_turn_v1(uuid,uuid)","public.rpc_ai_read_need_location_turn_v1_service(uuid,uuid,uuid)","public.rpc_ai_claim_need_turn_v2_service(uuid,uuid,uuid,text)","private.ai_need_turn_status(uuid,uuid,uuid)","public.rpc_claim_push_transport(text)","public.rpc_begin_push_send(uuid,uuid)","public.rpc_complete_push_transport(uuid,uuid,text,text)","private.push_session_valid(uuid,uuid)","private.push_suppression(public.notification_deliveries)","private.admit_push_single_target_v1(uuid,uuid,uuid,text,uuid,uuid,uuid,bigint,uuid,timestamptz,timestamptz)","public.rpc_claim_push_single_target(uuid)","public.rpc_claim_push_single_target_receipt(uuid)","private.revoke_push_single_target_v1(uuid)"}'::text[]) x)
 or p.oid in(select to_regprocedure(x) from unnest(ARRAY['private.closure_taxonomy_inventory_v1()','private.closure_taxonomy_semantic_keys_v1()','private.closure_taxonomy_reset_sections_v1()','private.closure_taxonomy_scope_v1(text)','private.closure_taxonomy_owner_immutable_v1()','private.closure_taxonomy_held_v1(text,jsonb,uuid)','private.closure_taxonomy_patch_v1(text,jsonb,uuid,uuid)','private.closure_taxonomy_try_owner_v1(uuid)','private.closure_taxonomy_profile_erasing_v1(uuid)','private.closure_taxonomy_semantic_v1(jsonb)','private.closure_taxonomy_project_v1(text,jsonb,uuid)','private.closure_taxonomy_export_rows_v1(uuid)','private.closure_taxonomy_export_catalog_v1()','public.rpc_taxonomy_bind_reviewed_worker_service(uuid,uuid,uuid,uuid)','private.data_export_policy_binding()','private.closure_redaction_scope_v5(text)','public.rpc_taxonomy_capture_gemini_turn_hints_service(uuid,uuid,uuid,uuid,uuid,text,bigint,jsonb)','private.taxonomy_signed_binding_requeue_v1()','private.data_export_dataset_catalog()','public.rpc_taxonomy_assign_worker_categories_service(uuid,uuid[])','private.closure_redaction_relations_v5()','public.rpc_taxonomy_bind_reviewed_need_service(uuid,uuid,uuid,uuid,integer)','private.data_export_projection_sha_v5()','public.rpc_set_worker_execution_modes(uuid,text[])','private.sync_worker_skills_to_taxonomy_capabilities(uuid,text[])','private.closure_redaction_patch_v5(text,jsonb,uuid,uuid)','private.data_export_snapshot(uuid,uuid,jsonb,timestamp with time zone)','private.taxonomy_handoff_fit_v1(uuid,uuid)','private.taxonomy_handoff_display_v1(jsonb)','private.taxonomy_handoff_compatible_v1(jsonb,jsonb)','private.taxonomy_preserve_review_handoff_v1(jsonb,uuid,uuid)','private.taxonomy_handoff_valid_v1(jsonb)']::text[]) x)
 or p.oid in(select oid from extra_required)
 or p.oid in(select tgfoid from pg_trigger where not tgisinternal and tgrelid in(select unnest(private.closure_redaction_relations_v5())::regclass))),
 'tables',(select jsonb_agg(jsonb_build_array(c.oid::regclass::text,c.relowner,c.relacl::text,c.relrowsecurity,c.relforcerowsecurity) order by c.oid::regclass::text)
 from pg_class c where c.relnamespace in('private'::regnamespace,'public'::regnamespace) and c.relkind in('r','p')),
 'datasetCatalog',(select jsonb_agg(jsonb_build_object('class',data_class,'relations',relations) order by data_class) from private.closure_dataset_catalog_v5),
 'rowPolicies',(select jsonb_agg(jsonb_build_object('table',c.oid::regclass::text,'name',pol.polname,'command',pol.polcmd,'permissive',pol.polpermissive,'roles',pol.polroles,'using',pg_get_expr(pol.polqual,pol.polrelid),'check',pg_get_expr(pol.polwithcheck,pol.polrelid)) order by c.oid::regclass::text,pol.polname) from pg_policy pol join pg_class c on c.oid=pol.polrelid where c.relnamespace in('private'::regnamespace,'public'::regnamespace) or c.oid='storage.objects'::regclass),
 'triggerState',(select jsonb_agg(jsonb_build_array(t.tgrelid::regclass::text,t.tgname,t.tgenabled) order by t.tgrelid::regclass::text,t.tgname)
 from pg_trigger t join pg_class c on c.oid=t.tgrelid where not t.tgisinternal
 and (c.relnamespace in('private'::regnamespace,'public'::regnamespace) or t.tgrelid='storage.objects'::regclass))
 )::text,'UTF8'),'sha256'),'hex')
 where not exists(select 1 from extra_required where oid is null)
 $function$;

CREATE OR REPLACE FUNCTION private.agreement_cancellation_facts_v1(p_agreement_id uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
  -- Canonical cancellation time is preferred when present; legacy updated_at
  -- remains display-only and is never a periodic-retention clock.
  -- CANCEL-INFO (2026-10-07). When, by which side and why ONE cancelled Dogovor was cancelled, read from exactly what the only
  -- writer, public.rpc_cancel_agreement(uuid,text) (body pinned by md5 when this package is applied), leaves behind inside ONE
  -- statement, so all three carry the same statement_timestamp():
  --   1. public.agreements: status 'CANCELLED', updated_at stamped by the trigger private.set_updated_at();
  --   2. the event AGREEMENT_CANCELLED with the dedupe key 'agreement-cancelled:<id>', sent to the OTHER party;
  --   3. unless the pair was blocked or a party was under a closure restriction at that moment: the canceller's own message
  --      'Otkazujem Dogovor. Razlog: <reason>' in the Dogovor's conversation. The current writer retains up to 4,000 characters
  --      in one message or a bounded two/three-part sequence of ordinary author-owned messages.
  -- No other function sets a Dogovor CANCELLED (catalog scan of canonical DEV, 2026-10-07), so there is no SYSTEM side today: a
  -- future system path must record its side and this helper must learn it. A closure deletes the events of a closing RECIPIENT and
  -- replaces the text of a closing SENDER's messages; the side then comes from what is left and is null when nothing is left
  -- (never guessed). Returns null for a Dogovor that does not exist or is not cancelled.
  select jsonb_build_object(
    'agreementId', a.id,
    'cancelledAt', coalesce(a.cancelled_at, e.created_at, a.updated_at),
    'cancelledBy', case
      when e.recipient_user_id = a.worker_account_id then 'REQUESTER'
      when e.recipient_user_id = a.requester_account_id then 'WORKER'
      when m.sender_account_id = a.requester_account_id then 'REQUESTER'
      when m.sender_account_id = a.worker_account_id then 'WORKER' end,
    'sideSource', case
      when e.recipient_user_id in (a.worker_account_id, a.requester_account_id) then 'EVENT'
      when m.sender_account_id in (a.requester_account_id, a.worker_account_id) then 'MESSAGE' end,
    'cancelledByAccountId', case
      when e.recipient_user_id = a.worker_account_id then a.requester_account_id
      when e.recipient_user_id = a.requester_account_id then a.worker_account_id
      when m.sender_account_id in (a.requester_account_id, a.worker_account_id) then m.sender_account_id end,
    'reason', case when left(m.body, 27) = 'Otkazujem Dogovor. Razlog: ' then coalesce(parts.reason, nullif(substr(m.body, 28), '')) end,
    'reasonState', case
      when m.sender_account_id is null then 'NOT_KEPT'
      when left(m.body, 27) = 'Otkazujem Dogovor. Razlog: ' then 'KEPT'
      else 'REMOVED' end)
  from (select x.id, x.updated_at, x.requester_account_id, x.worker_account_id, ex.cancelled_at
          from public.agreements x left join public.agreement_execution ex on ex.agreement_id=x.id and ex.agreement_version=x.current_version
         where x.id = p_agreement_id and x.status = 'CANCELLED') a
  left join lateral (
    select ev.created_at, ev.recipient_user_id from public.user_activity_events ev
     where ev.dedupe_key = 'agreement-cancelled:' || a.id::text and ev.event_type = 'AGREEMENT_CANCELLED'
       and ev.entity_type = 'AGREEMENT' and ev.entity_id = a.id) e on true
  left join lateral (
    select msg.id, msg.agreement_version, msg.sender_account_id, msg.body from public.agreement_messages msg
     where msg.agreement_id = a.id and msg.created_at = coalesce(a.cancelled_at, e.created_at, a.updated_at)
       and msg.sender_account_id in (a.requester_account_id, a.worker_account_id)
     order by (left(msg.body, 27) = 'Otkazujem Dogovor. Razlog: ') desc, msg.id
     limit 1) m on true
  -- R08: the writer stores a reason longer than 1,973 characters as two or
  -- three ordinary sender-owned messages. Reconstruct only a complete writer
  -- sequence, never adjacent conversation text or another version/author.
  -- Incomplete, removed, or unrecognized legacy content retains the previous
  -- visibly numbered first-part fallback; no missing text is invented.
  left join lateral (
    select string_agg(piece.content, '' order by part.i) as reason
      from (select substring(m.body from '^Otkazujem Dogovor[.] Razlog: \[1/([23])\] ')::integer as total) header
      cross join lateral generate_series(1, header.total) part(i)
      join public.agreement_messages chunk
        on chunk.id = (left(m.id::text, 35) || part.i::text)::uuid
       and chunk.agreement_id = a.id
       and chunk.agreement_version = m.agreement_version
       and chunk.created_at = coalesce(a.cancelled_at, e.created_at, a.updated_at)
       and chunk.sender_account_id = m.sender_account_id
      cross join lateral (select case when part.i = 1
        then 'Otkazujem Dogovor. Razlog: ' || format('[%s/%s] ', part.i, header.total)
        else format('Razlog otkazivanja [%s/%s]: ', part.i, header.total) end as text) prefix
      cross join lateral (select substr(chunk.body, char_length(prefix.text) + 1) as content) piece
     where right(m.id::text, 1) = '1'
       and left(chunk.body, char_length(prefix.text)) = prefix.text
       and char_length(piece.content) between 1 and 1967
       and (part.i = header.total or char_length(piece.content) = 1967)
     group by header.total
    having count(*) = header.total
       and sum(char_length(piece.content)) between 1974 and 4000
  ) parts on true;
$function$;

-- Preserve explicit own-account export context for the Agreement retention successor.
-- Existing dataset identities and ownership filters stay unchanged. Only the
-- canonical version-matched cancellation clock is exported; unknown is NULL.
-- The source projection digest must be measured from this new source cohort.

CREATE OR REPLACE FUNCTION private.data_export_dataset_catalog()
 RETURNS jsonb
 LANGUAGE sql
 IMMUTABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$ select '[{"key":"account","fields":["activeMode","city","createdAt","email","fullName","id","phone"],"dataClass":"ACCOUNT_IDENTITY","ownershipFilter":"t.id=REQUEST_ACCOUNT"},{"key":"profiles","fields":["bio","city","displayName","headline","id","kind","operatingCountryCode","skills","status","dispatchEligibleSince","dispatchClockSource"],"dataClass":"PROFILE_DATA","ownershipFilter":"t.account_id=REQUEST_ACCOUNT"},{"key":"calendar","fields":["agreementId","endsAt","startsAt","state"],"dataClass":"PROFILE_DATA","ownershipFilter":"t.worker_account_id=REQUEST_ACCOUNT"},{"key":"needs","fields":["countryCode","description","endsAt","executionMode","id","requiredSlots","revision","startsAt","status","timezone","title"],"dataClass":"NEED_PUBLIC","ownershipFilter":"t.requester_account_id=REQUEST_ACCOUNT"},{"key":"needPrivate","fields":["accessNotes","exactAddress","latitude","longitude","needId","resolvedPoints"],"dataClass":"NEED_SENSITIVE","ownershipFilter":"n.requester_account_id=REQUEST_ACCOUNT"},{"key":"responses","fields":["coveredSlots","createdAt","id","kind","message","needId","needRevision","priceRsd","scopeNote","status"],"dataClass":"RESPONSES_SELECTION","ownershipFilter":"t.worker_account_id=REQUEST_ACCOUNT"},{"key":"ownQuestions","fields":["createdAt","id","needId","question","status"],"dataClass":"PRESELECTION_QA","ownershipFilter":"t.asker_account_id=REQUEST_ACCOUNT"},{"key":"ownAnswers","fields":["answer","createdAt","id","questionId","version"],"dataClass":"PRESELECTION_QA","ownershipFilter":"t.answered_by_account_id=REQUEST_ACCOUNT"},{"key":"agreements","fields":["createdAt","currentVersion","id","needId","status","cancelledAt"],"dataClass":"AGREEMENT_CORE","ownershipFilter":"t.requester_account_id=REQUEST_ACCOUNT or t.worker_account_id=REQUEST_ACCOUNT"},{"key":"ownAgreementMessages","fields":["agreementId","body","createdAt","id","agreementVersion","assetIds","voiceAssetId"],"dataClass":"AGREEMENT_MESSAGES","ownershipFilter":"t.sender_account_id=REQUEST_ACCOUNT and (a.requester_account_id=REQUEST_ACCOUNT or a.worker_account_id=REQUEST_ACCOUNT)"},{"key":"consent","fields":["acceptedAt","id","privacySha256","privacyVersion","termsSha256","termsVersion"],"dataClass":"LEGAL_CONSENT","ownershipFilter":"t.account_id=REQUEST_ACCOUNT"},{"key":"notifications","fields":["body","channel","createdAt","id","readAt","role","state","title"],"dataClass":"NOTIFICATION_DELIVERY","ownershipFilter":"t.recipient_user_id=REQUEST_ACCOUNT"},{"key":"aiMessages","fields":["content","conversationId","createdAt","id","pinEventRevision","role"],"dataClass":"AI_VOLATILE","ownershipFilter":"t.account_id=REQUEST_ACCOUNT and c.account_id=REQUEST_ACCOUNT"},{"key":"mediaMetadata","fields":["bytesIncluded","createdAt","name"],"dataClass":"MEDIA_OBJECTS","ownershipFilter":"t.bucket_id=''profile-media'' and split_part(t.name,''/'',1)=REQUEST_ACCOUNT::text"},{"key":"exportRequests","fields":["completedAt","id","kind","requestedAt","status"],"dataClass":"COMMAND_LEDGERS","ownershipFilter":"t.account_id=REQUEST_ACCOUNT"},{"key":"ownAudit","fields":["createdAt","entityId","entityType","eventType","id"],"dataClass":"AUDIT_SECURITY_LOGS","ownershipFilter":"t.actor_user_id=REQUEST_ACCOUNT"},{"key":"ownAgreementReviews","fields":["agreementId","createdAt","id","rating","tags","comment"],"dataClass":"AGREEMENT_REVIEWS","ownershipFilter":"t.reviewer_account_id=REQUEST_ACCOUNT and (a.requester_account_id=REQUEST_ACCOUNT or a.worker_account_id=REQUEST_ACCOUNT)"},{"key":"ownSafetyReports","fields":["agreementId","category","createdAt","id","narrative","needId","reason","status"],"dataClass":"AUDIT_SECURITY_LOGS","ownershipFilter":"t.reporter_account_id=REQUEST_ACCOUNT"},{"key":"ownBlocks","fields":["active","revision","targetAccountId","updatedAt"],"dataClass":"AUDIT_SECURITY_LOGS","ownershipFilter":"t.blocker_account_id=REQUEST_ACCOUNT"},{"key":"workerAiDrafts","fields":["conversationId","createdAt","profile","profileId","revision","safety","providerCapacities"],"dataClass":"AI_VOLATILE","ownershipFilter":"t.account_id=REQUEST_ACCOUNT and c.account_id=REQUEST_ACCOUNT"},{"key":"workerAiReviews","fields":["activate","conversationId","createdAt","id","profile","revision","providerCapacities"],"dataClass":"AI_VOLATILE","ownershipFilter":"t.account_id=REQUEST_ACCOUNT and c.account_id=REQUEST_ACCOUNT"},{"key":"taskAiReviews","fields":["conversationId","createdAt","draftId","draftRevision","id","privateFacts","publicFacts","responseDeadline"],"dataClass":"AI_VOLATILE","ownershipFilter":"t.account_id=REQUEST_ACCOUNT and c.account_id=REQUEST_ACCOUNT"},{"key":"taskAiFacts","fields":["conversationId","facts","id"],"dataClass":"AI_VOLATILE","ownershipFilter":"c.account_id=REQUEST_ACCOUNT"},{"key":"workerAiTurns","fields":["cancelledAt","conversationId","createdAt","id","preparedAt","preparedInput","state"],"dataClass":"COMMAND_LEDGERS","ownershipFilter":"t.account_id=REQUEST_ACCOUNT"},{"key":"workerAiSaves","fields":["createdAt","reviewId"],"dataClass":"COMMAND_LEDGERS","ownershipFilter":"t.account_id=REQUEST_ACCOUNT"},{"key":"taskReviewCommands","fields":["createdAt","needId","needRevision","reviewId","state"],"dataClass":"COMMAND_LEDGERS","ownershipFilter":"t.account_id=REQUEST_ACCOUNT"},{"key":"taskAiTurns","fields":["cancelledAt","conversationId","createdAt","id","preparedAt","preparedInput","state"],"dataClass":"COMMAND_LEDGERS","ownershipFilter":"t.account_id=REQUEST_ACCOUNT"},{"key":"qaClassifications","fields":["createdAt","id","materiality","needId","needRevision","outcome","questionId","state","type"],"dataClass":"COMMAND_LEDGERS","ownershipFilter":"t.account_id=REQUEST_ACCOUNT"},{"key":"qaCommands","fields":["createdAt","questionId","status","type"],"dataClass":"COMMAND_LEDGERS","ownershipFilter":"t.actor_account_id=REQUEST_ACCOUNT"},{"key":"ownedMediaAssets","fields":["byteSize","bytesIncluded","conversationId","createdAt","height","id","profileId","scope","selected","state","width"],"dataClass":"MEDIA_OBJECTS","ownershipFilter":"t.account_id=REQUEST_ACCOUNT"},{"key":"testAdmission","fields":["admittedAt","retiredAt"],"dataClass":"AUDIT_SECURITY_LOGS","ownershipFilter":"t.account_id=REQUEST_ACCOUNT"},{"key":"testAllocations","fields":["allocatedMaximumMicrousd","createdAt","kind","measuredAudioBytes","measuredProviderCharge","measuredTranscriptChars","model","outputTokens","promptTokens","settledAt","settledMicrousd","settlementBasis","totalTokens","usageRecordedAt"],"dataClass":"AUDIT_SECURITY_LOGS","ownershipFilter":"t.account_id=REQUEST_ACCOUNT"},{"key":"closureRequests","fields":["closedAt","id","preparedAt","requestedAt","revision","state"],"dataClass":"COMMAND_LEDGERS","ownershipFilter":"t.account_id=REQUEST_ACCOUNT"},{"key":"closureExecution","fields":["closedAt","requestId","requestedAt","state"],"dataClass":"COMMAND_LEDGERS","ownershipFilter":"t.account_id=REQUEST_ACCOUNT"},{"key":"closureActions","fields":["dispatchedAt","evidence","kind","state","verifiedAt"],"dataClass":"COMMAND_LEDGERS","ownershipFilter":"t.account_id=REQUEST_ACCOUNT"},{"key":"ownGroupMessages","fields":["id","groupId","body","createdAt"],"dataClass":"AGREEMENT_MESSAGES","ownershipFilter":"t.sender_account_id=REQUEST_ACCOUNT"},{"key":"ownGroupMemberships","fields":["groupId","agreementId","joinedAt","endedAt"],"dataClass":"AGREEMENT_CORE","ownershipFilter":"t.account_id=REQUEST_ACCOUNT"},{"key":"ownLocationSnapshots","fields":["agreementId","agreementVersion","latitude","longitude","accuracyMeters","capturedAt","sharedAt"],"dataClass":"NEED_SENSITIVE","ownershipFilter":"t.actor_account_id=REQUEST_ACCOUNT and a.worker_account_id=REQUEST_ACCOUNT"},{"key":"ownLocationCommands","fields":["agreementId","agreementVersion","kind","state","createdAt"],"dataClass":"COMMAND_LEDGERS","ownershipFilter":"t.actor_account_id=REQUEST_ACCOUNT and REQUEST_ACCOUNT in(a.requester_account_id,a.worker_account_id)"},{"key":"ownAcceptedTaskMedia","fields":["agreementId","agreementVersion","needId","needRevision","state","assets","capturedAt","bytesIncluded"],"dataClass":"MEDIA_OBJECTS","ownershipFilter":"t.account_id=REQUEST_ACCOUNT and a.requester_account_id=REQUEST_ACCOUNT"},{"key":"ownSupportCases","fields":["id","caseNumber","channel","topic","title","desiredOutcome","context","status","revision","createdAt","updatedAt"],"dataClass":"AUDIT_SECURITY_LOGS","ownershipFilter":"t.account_id=REQUEST_ACCOUNT"},{"key":"ownSupportEvents","fields":["id","caseId","sequence","kind","authorRole","body","decisionId","appealId","createdAt"],"dataClass":"AUDIT_SECURITY_LOGS","ownershipFilter":"c.account_id=REQUEST_ACCOUNT"},{"key":"ownSupportDecisions","fields":["id","caseId","caseRevision","outcome","reasonCode","explanation","effect","evidenceIds","priorDecisionId","createdAt"],"dataClass":"AUDIT_SECURITY_LOGS","ownershipFilter":"c.account_id=REQUEST_ACCOUNT"},{"key":"ownSupportAppeals","fields":["id","caseId","decisionId","status","decisionResultId","createdAt"],"dataClass":"AUDIT_SECURITY_LOGS","ownershipFilter":"t.account_id=REQUEST_ACCOUNT and c.account_id=REQUEST_ACCOUNT"},{"key":"ownSupportEvidence","fields":["id","caseId","eventId","reference","createdAt","bytesIncluded"],"dataClass":"AUDIT_SECURITY_LOGS","ownershipFilter":"t.submitted_by_account_id=REQUEST_ACCOUNT and c.account_id=REQUEST_ACCOUNT"},{"key":"ownSupportCommands","fields":["kind","state","caseId","createdAt"],"dataClass":"COMMAND_LEDGERS","ownershipFilter":"t.account_id=REQUEST_ACCOUNT"},{"key":"ownSupportReadMarkers","fields":["caseId","sequence","updatedAt"],"dataClass":"NOTIFICATION_DELIVERY","ownershipFilter":"t.account_id=REQUEST_ACCOUNT"},{"key":"ownAgreementPhotos","fields":["id","agreementId","agreementVersion","messageId","state","width","height","byteSize","createdAt","cancelledAt","bytesIncluded"],"dataClass":"MEDIA_OBJECTS","ownershipFilter":"t.account_id=REQUEST_ACCOUNT"},{"key":"ownErasureSteps","fields":["generation","ordinal","state","rowsChanged","verifiedAt"],"dataClass":"COMMAND_LEDGERS","ownershipFilter":"t.account_id=REQUEST_ACCOUNT"},{"key":"ownAgreementVoice","fields":["id","agreementId","agreementVersion","messageId","state","durationMs","byteSize","createdAt","cancelledAt","bytesIncluded"],"dataClass":"MEDIA_OBJECTS","ownershipFilter":"t.account_id=REQUEST_ACCOUNT"}]'::jsonb || private.closure_taxonomy_export_catalog_v1() || '[{"key":"needRequirements","fields":["needId","criticalConditions","handoff"],"dataClass":"NEED_PUBLIC","ownershipFilter":"n.requester_account_id=REQUEST_ACCOUNT"}]'::jsonb || '[{"key":"ownAgreementPersonalPeriods","fields":["agreementId","startsAt","endsAt","updatedAt"],"dataClass":"PROFILE_DATA","ownershipFilter":"t.account_id=REQUEST_ACCOUNT and REQUEST_ACCOUNT in(a.requester_account_id,a.worker_account_id)"}]'::jsonb || '[{"key":"ownClassificationHints","fields":["conversationId","draftRevision","service","mode","ambiguityPrompt","reason","createdAt","consumedAt"],"dataClass":"AI_VOLATILE","ownershipFilter":"c.account_id=REQUEST_ACCOUNT"}]'::jsonb || '[{"key":"ownTaskPreEvaluations","fields":["reviewId","state","outcome","createdAt","settledAt"],"dataClass":"AI_VOLATILE","ownershipFilter":"t.account_id=REQUEST_ACCOUNT"},{"key":"ownResponseDeclines","fields":["responseId","responseVersion","status","createdAt"],"dataClass":"COMMAND_LEDGERS","ownershipFilter":"t.requester_account_id=REQUEST_ACCOUNT"}]'::jsonb || '[{"key":"ownLocationMigrationPreimage","fields":["needId","capturedAt","confirmedAt","points"],"dataClass":"NEED_SENSITIVE","ownershipFilter":"n.requester_account_id=REQUEST_ACCOUNT; points only when confirmedByAccountId=REQUEST_ACCOUNT"},{"key":"ownRetentionCursor","fields":["abandonedAt","conversationId"],"dataClass":"COMMAND_LEDGERS","ownershipFilter":"t.scope_id=REQUEST_ACCOUNT and scope is not global"}]'::jsonb || '[{"key":"ownProviderCapacityDeclarations","fields":["revision","capacity","declaredAt","categoryId","declarationScope"],"dataClass":"PROFILE_DATA","ownershipFilter":"t.account_id=REQUEST_ACCOUNT"}]'::jsonb || '[{"key":"ownApplicationCapacitySnapshots","fields":["responseId","responseVersion","capacity","declarationRevision","createdAt","categoryId"],"dataClass":"RESPONSES_SELECTION","ownershipFilter":"r.worker_account_id=REQUEST_ACCOUNT"}]'::jsonb || '[{"key":"aiPinPending","fields":["conversationId","locationRevision","changedAt"],"dataClass":"AI_VOLATILE","ownershipFilter":"t.account_id=REQUEST_ACCOUNT and c.account_id=REQUEST_ACCOUNT"},{"key":"aiPinResults","fields":["conversationId","locationRevision","assistantMessage","title","description","createdAt"],"dataClass":"AI_VOLATILE","ownershipFilter":"t.account_id=REQUEST_ACCOUNT and c.account_id=REQUEST_ACCOUNT"}]'::jsonb || '[{"key":"ownGroupMedia","fields":["id","groupId","messageId","kind","state","width","height","durationMs","byteSize","createdAt","cancelledAt","bytesIncluded"],"dataClass":"MEDIA_OBJECTS","ownershipFilter":"t.account_id=REQUEST_ACCOUNT"}]'::jsonb || '[{"key":"dispatchMatchingFacts","fields":["revision","sourceKind","entityKey","recordedAt","deleted","payload"],"dataClass":"NOTIFICATION_DELIVERY","ownershipFilter":"t.owner_account_id=REQUEST_ACCOUNT"},{"key":"dispatchOwnPublications","fields":["needId","needRevision","publishedAt","audienceCompletedAt","distributionCompletedAt","stoppedAt","memberCount"],"dataClass":"NOTIFICATION_DELIVERY","ownershipFilter":"t.requester_account_id=REQUEST_ACCOUNT"},{"key":"dispatchOwnMemberships","fields":["needId","needRevision","recordedAt","checkedAt","outcome","reasonCodes"],"dataClass":"NOTIFICATION_DELIVERY","ownershipFilter":"t.worker_account_id=REQUEST_ACCOUNT"}]'::jsonb || '[{"key":"ownRetentionJobs","fields":["id","needId","conversationId","agreementId","groupId","dataset","phase","status","dueAt","lastCode","createdAt","updatedAt"],"dataClass":"COMMAND_LEDGERS","ownershipFilter":"t.account_id=REQUEST_ACCOUNT"},{"key":"ownRetentionStorageActions","fields":["id","jobId","assetId","state","createdAt","firstDispatchedAt","verifiedAt"],"dataClass":"COMMAND_LEDGERS","ownershipFilter":"t.account_id=REQUEST_ACCOUNT"}]'::jsonb; $function$;

CREATE OR REPLACE FUNCTION private.data_export_snapshot(p_account_id uuid, p_receipt_id uuid, p_binding jsonb, p_cutoff timestamp with time zone)
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
 with configured as (select value as config from jsonb_array_elements(p_binding#>'{delivery,datasets}')),
 owned_rows as materialized (select 'account' as key,jsonb_build_object('id',t.id,'email',t.email,'fullName',t.full_name,'city',t.city,'phone',t.phone,'activeMode',t.active_mode,'createdAt',t.created_at) as value from public.app_accounts t where t.id=p_account_id
union all
select 'profiles' as key,jsonb_build_object('id',t.id,'kind',t.kind,'displayName',t.display_name,'city',t.city,'headline',t.headline,'bio',t.bio,'status',t.profile_status,'skills',t.skills,'operatingCountryCode',t.operating_country_code,'dispatchEligibleSince',t.worker_dispatch_eligible_since,'dispatchClockSource',t.worker_dispatch_clock_source) as value from public.app_profiles t where t.account_id=p_account_id
union all
select 'calendar' as key,jsonb_build_object('agreementId',t.agreement_id,'startsAt',t.starts_at,'endsAt',t.ends_at,'state',t.state) as value from private.worker_calendar_events t where t.worker_account_id=p_account_id
union all
select 'needs' as key,jsonb_build_object('id',t.id,'title',t.title,'description',t.description,'status',t.status,'revision',t.revision,'countryCode',t.task_country_code,'timezone',t.task_timezone,'executionMode',t.execution_location_mode,'startsAt',t.starts_at,'endsAt',t.ends_at,'requiredSlots',t.required_slots) as value from public.needs t where t.requester_account_id=p_account_id
union all
select 'needPrivate' as key,jsonb_build_object('needId',t.need_id,'exactAddress',t.exact_address,'accessNotes',t.access_notes,'latitude',t.exact_lat,'longitude',t.exact_lng,'resolvedPoints',coalesce((select jsonb_agg(jsonb_build_object('slot',v->'slot','latitudeE6',v->'latitudeE6','longitudeE6',v->'longitudeE6','address',v->'address','accessNotes',v->'accessNotes') order by v->>'slot') from jsonb_array_elements(t.resolved_location#>'{value,points}') v),'[]'::jsonb)) as value from public.need_sensitive t join public.needs n on n.id=t.need_id where n.requester_account_id=p_account_id
union all
select 'responses' as key,jsonb_build_object('id',t.id,'needId',t.need_id,'kind',t.response_kind,'status',t.status,'needRevision',t.submitted_against_need_revision,'priceRsd',t.price_rsd,'coveredSlots',t.covered_slots,'scopeNote',t.scope_note,'message',t.bounded_message,'createdAt',t.created_at) as value from public.marketplace_responses t where t.worker_account_id=p_account_id
union all
select 'ownQuestions' as key,jsonb_build_object('id',t.id,'needId',t.need_id,'question',t.question_text,'status',t.status,'createdAt',t.created_at) as value from private.preselection_qa_questions t where t.asker_account_id=p_account_id
union all
select 'ownAnswers' as key,jsonb_build_object('id',t.id,'questionId',t.question_id,'version',t.answer_version,'answer',t.answer_text,'createdAt',t.created_at) as value from private.preselection_qa_answer_versions t where t.answered_by_account_id=p_account_id
union all
select 'agreements' as key,jsonb_build_object('id',t.id,'needId',t.need_id,'status',t.status,'currentVersion',t.current_version,'createdAt',t.created_at,'cancelledAt',ex.cancelled_at) as value
 from public.agreements t left join public.agreement_execution ex on ex.agreement_id=t.id and ex.agreement_version=t.current_version
  and t.status='CANCELLED' and ex.state='CANCELLED'
 where t.requester_account_id=p_account_id or t.worker_account_id=p_account_id
union all
select 'ownAgreementMessages' as key,jsonb_build_object('id',t.id,'agreementId',t.agreement_id,'body',t.body,'createdAt',t.created_at,'agreementVersion',t.agreement_version,'assetIds',to_jsonb(t.photo_asset_ids),'voiceAssetId',t.voice_asset_id) as value from public.agreement_messages t join public.agreements a on a.id=t.agreement_id where t.sender_account_id=p_account_id and (a.requester_account_id=p_account_id or a.worker_account_id=p_account_id)
union all
select 'consent' as key,jsonb_build_object('id',t.id,'termsVersion',t.terms_version_label,'termsSha256',t.terms_content_sha256,'privacyVersion',t.privacy_version_label,'privacySha256',t.privacy_content_sha256,'acceptedAt',t.accepted_at) as value from public.account_legal_acceptance_events t where t.account_id=p_account_id
union all
select 'notifications' as key,jsonb_build_object('id',t.id,'role',t.recipient_role,'channel',t.channel,'state',t.state,'title',t.title,'body',t.body,'createdAt',t.created_at,'readAt',t.read_at) as value from public.notification_deliveries t where t.recipient_user_id=p_account_id
union all
select 'aiMessages' as key,jsonb_build_object('id',t.id,'conversationId',t.conversation_id,'role',t.role,'content',t.body,'pinEventRevision',t.pin_event_revision,'createdAt',t.created_at) as value from public.ai_messages t join public.ai_conversations c on c.id=t.conversation_id where t.account_id=p_account_id and c.account_id=p_account_id
union all
select 'aiPinPending' as key,jsonb_build_object('conversationId',t.conversation_id,'locationRevision',t.location_revision,'changedAt',t.changed_at) as value
 from private.ai_confirmed_pin_pending t join public.ai_conversations c on c.id=t.conversation_id
 where t.account_id=p_account_id and c.account_id=p_account_id
union all
select 'aiPinResults' as key,jsonb_build_object('conversationId',t.conversation_id,'locationRevision',t.location_revision,
 'assistantMessage',t.assistant_message,'title',t.title,'description',t.description,'createdAt',t.created_at) as value
 from private.ai_confirmed_pin_results t join public.ai_conversations c on c.id=t.conversation_id
 where t.account_id=p_account_id and c.account_id=p_account_id
union all
select 'mediaMetadata' as key,jsonb_build_object('name',t.name,'createdAt',t.created_at,'bytesIncluded',false) as value from storage.objects t where t.bucket_id='profile-media' and split_part(t.name,'/',1)=p_account_id::text
union all
select 'exportRequests' as key,jsonb_build_object('id',t.id,'kind',t.request_kind,'status',t.status,'requestedAt',t.requested_at,'completedAt',t.completed_at) as value from public.data_export_requests t where t.account_id=p_account_id
union all
select 'ownAudit' as key,jsonb_build_object('id',t.id,'eventType',t.event_type,'entityType',t.entity_type,'entityId',t.entity_id,'createdAt',t.created_at) as value from private.marketplace_audit_log t where t.actor_user_id=p_account_id
union all
select 'ownAgreementReviews' as key,jsonb_build_object('id',t.id,'agreementId',t.agreement_id,'rating',t.rating,'tags',t.tags,'createdAt',t.created_at,'comment',(select c.comment from private.agreement_review_comments_v1 c where c.review_id=t.id)) as value from private.agreement_reviews t join public.agreements a on a.id=t.agreement_id where t.reviewer_account_id=p_account_id and (a.requester_account_id=p_account_id or a.worker_account_id=p_account_id)
union all
select 'ownSafetyReports' as key,jsonb_build_object('id',t.id,'needId',t.need_id,'agreementId',t.agreement_id,'category',t.category,'reason',t.reason,'narrative',t.narrative,'status',t.status,'createdAt',t.created_at) as value from private.safety_reports t where t.reporter_account_id=p_account_id
union all
select 'ownBlocks' as key,jsonb_build_object('targetAccountId',t.blocked_account_id,'active',t.active,'revision',t.revision,'updatedAt',t.updated_at) as value from private.account_blocks t where t.blocker_account_id=p_account_id
union all
select 'workerAiDrafts' as key,jsonb_build_object('conversationId',t.conversation_id,'profileId',t.profile_id,'revision',t.revision,'safety',t.safety,'profile',private.data_export_worker_candidate_v5(t.candidate),'providerCapacities',private.data_export_worker_provider_capacities_v1(t.provider_capacity_draft),'createdAt',t.created_at) as value from private.worker_ai_sessions t join public.ai_conversations c on c.id=t.conversation_id where t.account_id=p_account_id and c.account_id=p_account_id
union all
select 'workerAiReviews' as key,jsonb_build_object('id',t.id,'conversationId',t.conversation_id,'revision',t.revision,'activate',private.data_export_scalar_v5(t.envelope->'activate','boolean'),'profile',private.data_export_worker_candidate_v5(t.envelope->'profile'),'providerCapacities',private.data_export_worker_provider_capacities_v1(t.envelope->'reviewedProviderCapacities'),'createdAt',t.created_at) as value from private.worker_ai_reviews t join public.ai_conversations c on c.id=t.conversation_id where t.account_id=p_account_id and c.account_id=p_account_id
union all
select 'taskAiReviews' as key,jsonb_build_object('id',t.id,'conversationId',t.conversation_id,'draftId',private.data_export_scalar_v5(t.envelope->'draftId','string'),'draftRevision',private.data_export_scalar_v5(t.envelope->'draftRevision','number'),'responseDeadline',private.data_export_scalar_v5(t.envelope->'responseDeadline','string'),'publicFacts',private.data_export_task_facts_v5(t.envelope->'publicProjection'),'privateFacts',private.data_export_task_facts_v5(t.envelope->'ownerPrivateProjection'),'createdAt',t.created_at) as value from private.ai_task_reviews t join public.ai_conversations c on c.id=t.conversation_id where t.account_id=p_account_id and c.account_id=p_account_id
union all
select 'taskAiFacts' as key,jsonb_build_object('id',t.id,'conversationId',t.conversation_id,'facts',private.data_export_task_facts_v5(jsonb_build_array(jsonb_build_object('key',t.fact_key,'value',t.fact_value,'displayValue',t.display_value,'status',t.status)))) as value from public.ai_structured_facts t join public.ai_conversations c on c.id=t.conversation_id where c.account_id=p_account_id
union all
select 'workerAiTurns' as key,jsonb_build_object('id',t.turn_id,'conversationId',t.conversation_id,'state',t.state,'createdAt',t.created_at,'cancelledAt',t.cancelled_at,'preparedInput',CASE WHEN t.prepared_input IS NULL THEN NULL ELSE jsonb_build_object('userText',t.prepared_input#>>'{input,userText}') END,'preparedAt',t.prepared_at) as value from private.worker_ai_turns t where t.account_id=p_account_id
union all
select 'workerAiSaves' as key,jsonb_build_object('reviewId',t.review_id,'createdAt',t.created_at) as value from private.worker_ai_saves t where t.account_id=p_account_id
union all
select 'taskReviewCommands' as key,jsonb_build_object('reviewId',t.review_id,'needId',t.need_id,'needRevision',t.need_revision,'state',t.state,'createdAt',t.created_at) as value from private.ai_task_review_commands t where t.account_id=p_account_id
union all
select 'taskAiTurns' as key,jsonb_build_object('id',t.turn_id,'conversationId',t.conversation_id,'state',t.state,'cancelledAt',t.cancelled_at,'createdAt',t.created_at,'preparedInput',CASE WHEN t.prepared_input IS NULL THEN NULL ELSE jsonb_build_object('userText',t.prepared_input#>>'{input,userText}') END,'preparedAt',t.prepared_at) as value from private.ai_need_turn_commands t where t.account_id=p_account_id
union all
select 'qaClassifications' as key,jsonb_build_object('id',t.id,'needId',t.need_id,'needRevision',t.need_revision,'questionId',t.question_id,'type',t.command_type,'state',t.state,'outcome',t.outcome,'materiality',t.materiality,'createdAt',t.created_at) as value from private.qa_ai_commands t where t.account_id=p_account_id
union all
select 'qaCommands' as key,jsonb_build_object('type',t.command_type,'questionId',private.data_export_scalar_v5(t.result->'questionId','string'),'status',private.data_export_scalar_v5(t.result->'status','string'),'createdAt',t.created_at) as value from private.preselection_qa_commands t where t.actor_account_id=p_account_id
union all
select 'ownedMediaAssets' as key,jsonb_build_object('id',t.id,'scope',t.scope,'conversationId',t.conversation_id,'profileId',t.profile_id,'state',t.state,'selected',t.selected,'width',t.width,'height',t.height,'byteSize',t.byte_size,'bytesIncluded',false,'createdAt',t.created_at) as value from private.owned_media_assets t where t.account_id=p_account_id
union all
select 'testAdmission' as key,jsonb_build_object('admittedAt',t.admitted_at,'retiredAt',t.retired_at) as value from private.ai_test_accounts_v5 t where t.account_id=p_account_id
union all
select 'testAllocations' as key,jsonb_build_object('kind',t.kind,'allocatedMaximumMicrousd',t.max_cost_microusd,'measuredProviderCharge',coalesce(t.settlement_basis='MEASURED',false),'settledMicrousd',t.settled_microusd,'settlementBasis',t.settlement_basis,'settledAt',t.settled_at,'createdAt',t.created_at,
 'model',case when char_length(u.model) between 1 and 100 and char_length(btrim(u.model))>0 then u.model else null end,
 'promptTokens',case when u.prompt_tokens between 0 and 10000000 then u.prompt_tokens else null end,
 'outputTokens',case when u.output_tokens between 0 and 10000000 then u.output_tokens else null end,
 'totalTokens',case when u.total_tokens between 0 and 20000000 then u.total_tokens else null end,
 'usageRecordedAt',case when isfinite(u.recorded_at) then u.recorded_at else null end,
 'measuredAudioBytes',case when t.kind='STT' and t.measured_audio_bytes>0 then t.measured_audio_bytes::text else null end,
 'measuredTranscriptChars',case when t.kind='STT' and t.measured_transcript_chars>=0 then t.measured_transcript_chars else null end
 ) as value from private.ai_test_reservations_v5 t
 left join private.ai_test_usage_v5 u on u.operation_id=t.operation_id and u.account_id=t.account_id
 where t.account_id=p_account_id
union all
select 'closureRequests' as key,jsonb_build_object('id',t.id,'state',t.state,'revision',t.revision,'requestedAt',t.requested_at,'preparedAt',t.prepared_at,'closedAt',t.closed_at) as value from private.account_closure_requests t where t.account_id=p_account_id
union all
select 'closureExecution' as key,jsonb_build_object('requestId',t.request_id,'state',t.state,'requestedAt',t.requested_at,'closedAt',t.closed_at) as value from private.closure_executions_v5 t where t.account_id=p_account_id
union all
select 'closureActions' as key,jsonb_build_object('kind',t.kind,'state',t.state,'dispatchedAt',t.dispatched_at,'verifiedAt',t.verified_at,'evidence',t.evidence) as value from private.closure_actions_v5 t where t.account_id=p_account_id
union all
select 'ownGroupMessages' as key,jsonb_build_object('id',t.id,'groupId',t.group_id,'body',t.body,'createdAt',t.created_at) as value
 from private.group_messages_v5 t where t.sender_account_id=p_account_id
union all
select 'ownGroupMemberships' as key,jsonb_build_object('groupId',t.group_id,'agreementId',t.agreement_id,'joinedAt',t.joined_at,'endedAt',t.ended_at) as value
 from private.group_memberships_v5 t where t.account_id=p_account_id
union all
select 'ownLocationSnapshots' as key,jsonb_build_object('agreementId',c.agreement_id,'agreementVersion',c.agreement_version,
 'latitude',t.latitude,'longitude',t.longitude,'accuracyMeters',t.accuracy_meters,'capturedAt',t.captured_at,'sharedAt',t.shared_at) as value
 from private.agreement_location_points t join private.agreement_location_commands c using(actor_account_id,client_request_id)
 join public.agreements a on a.id=c.agreement_id where t.actor_account_id=p_account_id and a.worker_account_id=p_account_id and c.kind='SHARE' and c.state='COMMITTED'
union all
select 'ownLocationCommands' as key,jsonb_build_object('agreementId',t.agreement_id,'agreementVersion',t.agreement_version,'kind',t.kind,'state',t.state,'createdAt',t.created_at) as value
 from private.agreement_location_commands t join public.agreements a on a.id=t.agreement_id where t.actor_account_id=p_account_id and p_account_id in(a.requester_account_id,a.worker_account_id)
union all
select 'ownAcceptedTaskMedia' as key,jsonb_build_object('agreementId',t.agreement_id,'agreementVersion',t.agreement_version,'needId',t.need_id,'needRevision',t.need_revision,'state',t.state,'capturedAt',t.captured_at,'bytesIncluded',false,
 'assets',(select coalesce(jsonb_agg(jsonb_build_object('assetId',x->>'assetId','width',private.data_export_scalar_v5(x->'width','number'),'height',private.data_export_scalar_v5(x->'height','number'),'byteSize',private.data_export_scalar_v5(x->'byteSize','number')) order by ordinal),'[]') from jsonb_array_elements(t.assets) with ordinality as j(x,ordinal))) as value
 from private.agreement_media_snapshots_v5 t join public.agreements a on a.id=t.agreement_id where t.account_id=p_account_id and a.requester_account_id=p_account_id
union all
select 'ownSupportCases',jsonb_build_object('id',t.id,'caseNumber',t.case_number::text,'channel',t.channel,'topic',t.topic,'title',t.title,'desiredOutcome',t.desired_outcome,'context',t.context,'status',t.status,'revision',t.revision,'createdAt',t.created_at,'updatedAt',t.updated_at) from private.support_cases_v5 t where t.account_id=p_account_id
union all
select 'ownSupportEvents',jsonb_build_object('id',t.id,'caseId',t.case_id,'sequence',t.sequence::text,'kind',t.kind,'authorRole',t.author_role,'body',case when t.kind='SAFETY_REPORT' then (select narrative from private.safety_reports where id=c.safety_report_id) else t.body end,'decisionId',t.decision_id,'appealId',t.appeal_id,'createdAt',t.created_at) from private.support_events_v5 t join private.support_cases_v5 c on c.id=t.case_id where c.account_id=p_account_id
union all
select 'ownSupportDecisions',jsonb_build_object('id',t.id,'caseId',t.case_id,'caseRevision',t.case_revision,'outcome',t.outcome,'reasonCode',t.reason_code,'explanation',t.explanation,'effect',t.effect,'evidenceIds',to_jsonb(t.evidence_ids),'priorDecisionId',t.prior_decision_id,'createdAt',t.created_at) from private.support_decisions_v5 t join private.support_cases_v5 c on c.id=t.case_id where c.account_id=p_account_id
union all
select 'ownSupportAppeals',jsonb_build_object('id',t.id,'caseId',t.case_id,'decisionId',t.decision_id,'status',t.status,'decisionResultId',t.decision_result_id,'createdAt',t.created_at) from private.support_appeals_v5 t join private.support_cases_v5 c on c.id=t.case_id where t.account_id=p_account_id and c.account_id=p_account_id
union all
select 'ownSupportEvidence',jsonb_build_object('id',t.id,'caseId',t.case_id,'eventId',t.event_id,'reference',t.snapshot,'createdAt',t.created_at,'bytesIncluded',false) from private.support_evidence_v5 t join private.support_cases_v5 c on c.id=t.case_id where t.submitted_by_account_id=p_account_id and c.account_id=p_account_id
union all
select 'ownSupportCommands',jsonb_build_object('kind',t.kind,'state',t.state,'caseId',t.case_id,'createdAt',t.created_at) from private.support_commands_v5 t where t.account_id=p_account_id
union all
select 'ownSupportReadMarkers',jsonb_build_object('caseId',t.case_id,'sequence',t.sequence::text,'updatedAt',t.updated_at) from private.support_read_markers_v5 t where t.account_id=p_account_id
union all
select 'ownAgreementPhotos',jsonb_build_object('id',t.id,'agreementId',t.agreement_id,'agreementVersion',t.agreement_version,'messageId',t.attached_message_id,'state',t.state,
 'width',t.width,'height',t.height,'byteSize',t.byte_size,'createdAt',t.created_at,'cancelledAt',t.cancelled_at,'bytesIncluded',false) from private.agreement_photo_uploads_v5 t where t.account_id=p_account_id
union all
select 'ownGroupMedia',jsonb_build_object('id',t.id,'groupId',t.group_id,'messageId',t.attached_message_id,'kind',t.kind,'state',t.state,'width',t.width,'height',t.height,'durationMs',t.duration_ms,'byteSize',t.byte_size,'createdAt',t.admitted_at,'cancelledAt',t.cancelled_at,'bytesIncluded',false) from private.group_media_uploads_v5 t where t.account_id=p_account_id
union all
select 'ownAgreementVoice',jsonb_build_object('id',t.id,'agreementId',t.agreement_id,'agreementVersion',t.agreement_version,'messageId',t.attached_message_id,'state',t.state,
 'durationMs',t.duration_ms,'byteSize',t.byte_size,'createdAt',t.created_at,'cancelledAt',t.cancelled_at,'bytesIncluded',false) from private.agreement_voice_uploads_v1 t where t.account_id=p_account_id
union all
select 'ownErasureSteps',jsonb_build_object('generation',t.generation,'ordinal',t.ordinal,'state',t.state,'rowsChanged',t.affected_rows,'verifiedAt',t.verified_at) from private.closure_redaction_steps_v5 t where t.account_id=p_account_id
 union all select 'ownLocationMigrationPreimage',jsonb_build_object('needId',t.need_id,'capturedAt',t.captured_at,'confirmedAt',case when t.resolved_location->>'confirmedByAccountId'=p_account_id::text then private.data_export_scalar_v5(t.resolved_location->'confirmedAt','string') else null end,'points',case when t.resolved_location->>'confirmedByAccountId'=p_account_id::text then (select coalesce(jsonb_agg(jsonb_build_object('slot',private.data_export_scalar_v5(pt->'slot','string'),'address',private.data_export_scalar_v5(pt->'address','string'),'latitudeE6',private.data_export_scalar_v5(pt->'latitudeE6','number'),'longitudeE6',private.data_export_scalar_v5(pt->'longitudeE6','number')) order by ord),'[]'::jsonb) from jsonb_array_elements(case when jsonb_typeof(t.resolved_location#>'{value,points}')='array' then t.resolved_location#>'{value,points}' else '[]'::jsonb end) with ordinality as points(pt,ord) where jsonb_typeof(pt)='object') else '[]'::jsonb end) from private.geo_privacy_20261121_preimage t join public.needs n on n.id=t.need_id where n.requester_account_id=p_account_id
 union all select 'ownRetentionCursor',jsonb_build_object('abandonedAt',t.abandoned_at,'conversationId',t.conversation_id) from private.retention_scan_cursors t where t.scope_id=p_account_id and t.scope_id<>'00000000-0000-0000-0000-000000000000'::uuid
 union all select 'ownTaskPreEvaluations',jsonb_build_object('reviewId',t.review_id,'state',t.state,'outcome',t.outcome,'createdAt',t.created_at,'settledAt',t.settled_at) from private.ai_task_review_pre_evaluations t where t.account_id=p_account_id
 union all select 'ownResponseDeclines',jsonb_build_object('responseId',t.response_id,'responseVersion',t.response_version,'status',t.result->>'status','createdAt',t.created_at) from private.response_decline_commands t where t.requester_account_id=p_account_id
 union all select 'ownClassificationHints',jsonb_build_object('conversationId',t.conversation_id,'draftRevision',t.draft_revision,'service',t.service,'mode',t.mode,'ambiguityPrompt',t.ambiguity_prompt,'reason',t.reason,'createdAt',t.created_at,'consumedAt',t.consumed_at) from private.classification_turn_hints t join public.ai_conversations c on c.id=t.conversation_id where c.account_id=p_account_id
 union all select 'ownApplicationCapacitySnapshots',jsonb_build_object('responseId',t.response_id,'responseVersion',t.response_version,'capacity',t.provider_capacity,'declarationRevision',t.provider_capacity_revision,'createdAt',t.created_at,'categoryId',t.provider_capacity_category_id) from private.response_application_snapshots t join public.marketplace_responses r on r.id=t.response_id where r.worker_account_id=p_account_id and t.provider_capacity_revision is not null
 union all select 'ownProviderCapacityDeclarations',jsonb_build_object('revision',t.revision,'capacity',t.capacity,'declaredAt',t.declared_at,'categoryId',t.category_id,'declarationScope',t.declaration_scope) from private.provider_capacity_declarations_v1 t where t.account_id=p_account_id
 union all select 'ownAgreementPersonalPeriods',jsonb_build_object('agreementId',t.agreement_id,'startsAt',t.starts_at,'endsAt',t.ends_at,'updatedAt',t.updated_at) from private.agreement_personal_periods t join public.agreements a on a.id=t.agreement_id where t.account_id=p_account_id and p_account_id in(a.requester_account_id,a.worker_account_id)
 union all select key,value from private.closure_taxonomy_export_rows_v1(p_account_id) union all select 'needRequirements',jsonb_build_object('needId',t.need_id,'criticalConditions',t.critical_conditions,'handoff',t.handoff) from public.need_requirement_details t join public.needs n on n.id=t.need_id where n.requester_account_id=p_account_id
 union all select 'dispatchMatchingFacts',jsonb_build_object('revision',t.revision,'sourceKind',t.source_kind,
  'entityKey',t.entity_key,'recordedAt',t.recorded_at,'deleted',t.deleted,'payload',t.payload)
  from private.dispatch_match_facts_v1 t where t.owner_account_id=p_account_id
 union all select 'dispatchOwnPublications',jsonb_build_object('needId',t.need_id,'needRevision',t.captured_revision,
  'publishedAt',t.published_at,'audienceCompletedAt',t.audience_completed_at,
  'distributionCompletedAt',t.distribution_completed_at,'stoppedAt',t.stopped_at,'memberCount',t.member_count)
  from private.dispatch_publications_v1 t where t.requester_account_id=p_account_id
 union all select 'dispatchOwnMemberships',jsonb_build_object('needId',t.need_id,'needRevision',t.captured_revision,
  'recordedAt',t.recorded_at,'checkedAt',t.delivery_checked_at,
  'outcome',t.delivery_outcome,'reasonCodes',t.delivery_reason_codes)
  from private.dispatch_publication_members_v1 t where t.worker_account_id=p_account_id
 union all select 'ownRetentionJobs',jsonb_build_object('id',t.id,'needId',t.need_id,'conversationId',t.conversation_id,
  'agreementId',t.agreement_id,'groupId',t.group_id,'dataset',t.dataset,'phase',t.phase,'status',t.status,'dueAt',t.due_at,'lastCode',t.last_code,'createdAt',t.created_at,'updatedAt',t.updated_at)
  from private.retention_jobs t where t.account_id=p_account_id
 union all select 'ownRetentionStorageActions',jsonb_build_object('id',t.id,'jobId',t.job_id,'assetId',t.asset_id,'state',t.state,
  'createdAt',t.created_at,'firstDispatchedAt',t.first_dispatched_at,'verifiedAt',t.verified_at)
  from private.retention_storage_actions t where t.account_id=p_account_id),
 projected as (select r.key,(select jsonb_object_agg(field,r.value->field order by field) from jsonb_array_elements_text(c.config->'fields') field) as value
 from owned_rows r join configured c on c.config->>'key'=r.key and c.config->>'mode'='INCLUDE'),
 grouped as (select c.config->>'key' as key,coalesce(jsonb_agg(p.value order by p.value::text) filter(where p.key is not null),'[]'::jsonb) as rows
 from configured c left join projected p on p.key=c.config->>'key' where c.config->>'mode'='INCLUDE' group by c.config->>'key')
 select jsonb_build_object('schemaVersion','USKOCI_DATA_EXPORT_V2','receiptId',p_receipt_id,'accountId',p_account_id,'snapshotAt',p_cutoff,
 'projectionVersion','OWN_ACCOUNT_V5_20','policy',jsonb_build_object('policyId',p_binding->'policyId','policyVersion',p_binding->'policyVersion','privacyDocumentId',p_binding->'privacyDocumentId','privacyContentSha256',p_binding->'privacyContentSha256','sha256',p_binding->'sha256'),
 'datasets',(select jsonb_object_agg(key,rows order by key) from grouped),
 'datasetCounts',(select jsonb_object_agg(key,jsonb_array_length(rows) order by key) from grouped),
 'reviewedOmissions',(select coalesce(jsonb_agg(config order by config->>'key'),'[]'::jsonb) from configured where config->>'mode'='EXCLUDE'))::text
 where exists(select 1 from public.app_accounts where id=p_account_id);
$function$;


REVOKE ALL ON FUNCTION private.retention_agreement_binding() FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION private.retention_agreement_binding() TO postgres;
REVOKE ALL ON FUNCTION private.retention_agreement_candidate(uuid,uuid,uuid) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION private.retention_agreement_candidate(uuid,uuid,uuid) TO postgres;
REVOKE ALL ON FUNCTION private.retention_agreement_lock(uuid,uuid,uuid) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION private.retention_agreement_lock(uuid,uuid,uuid) TO postgres;
REVOKE ALL ON FUNCTION private.retention_agreement_held(jsonb) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION private.retention_agreement_held(jsonb) TO postgres;
REVOKE ALL ON FUNCTION private.retention_agreement_assets(private.retention_jobs) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION private.retention_agreement_assets(private.retention_jobs) TO postgres;
REVOKE ALL ON FUNCTION private.retention_agreement_asset_blocker(private.retention_jobs,text,jsonb,boolean) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION private.retention_agreement_asset_blocker(private.retention_jobs,text,jsonb,boolean) TO postgres;
REVOKE ALL ON FUNCTION private.retention_agreement_mutation_allowed(oid,text,jsonb,jsonb) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION private.retention_agreement_mutation_allowed(oid,text,jsonb,jsonb) TO postgres;
REVOKE ALL ON FUNCTION private.retention_agreement_apply_row(uuid,regclass,uuid) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION private.retention_agreement_apply_row(uuid,regclass,uuid) TO postgres;
REVOKE ALL ON FUNCTION private.claim_agreement_retention_job(uuid) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION private.claim_agreement_retention_job(uuid) TO postgres;
REVOKE ALL ON FUNCTION private.execute_agreement_retention_job(uuid,uuid) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION private.execute_agreement_retention_job(uuid,uuid) TO postgres;
REVOKE ALL ON FUNCTION private.retention_agreement_maintenance(integer) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION private.retention_agreement_maintenance(integer) TO postgres;
REVOKE ALL ON FUNCTION private.retention_agreement_storage_authorized(private.retention_jobs,private.retention_storage_actions) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION private.retention_agreement_storage_authorized(private.retention_jobs,private.retention_storage_actions) TO postgres;
REVOKE ALL ON FUNCTION private.retention_agreement_storage_lock_asset(private.retention_jobs,private.retention_storage_actions) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION private.retention_agreement_storage_lock_asset(private.retention_jobs,private.retention_storage_actions) TO postgres;
REVOKE ALL ON FUNCTION private.retention_agreement_storage_delete_allowed(text,text,uuid) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION private.retention_agreement_storage_delete_allowed(text,text,uuid) TO postgres;

DO $target$ BEGIN
 IF current_user<>'postgres' OR current_database()<>'postgres'
 OR current_setting('server_version_num')::integer/10000<>17
 OR (SELECT count(*) FROM uskoci_lab.environment_marker)<>1
 OR NOT EXISTS(SELECT 1 FROM uskoci_lab.environment_marker WHERE project_ref='fvyqqudqvizjrxaflhex'
 AND purpose='ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION')
 THEN RAISE EXCEPTION 'AGREEMENT_HOSTED_WRONG_TARGET';END IF;
 IF current_setting('check_function_bodies')<>'on'
 THEN RAISE EXCEPTION 'AGREEMENT_HOSTED_BODY_CHECKS_REQUIRED';END IF;
 IF private.retention_ai_source_ready() IS DISTINCT FROM false
 OR private.retention_execution_binding() IS NOT NULL OR private.data_export_policy_binding() IS NOT NULL
 OR private.closure_binding_v5() IS NOT NULL OR private.closure_erasure_binding_v5() IS NOT NULL
 THEN RAISE EXCEPTION 'AGREEMENT_HOSTED_REQUIRES_UNBOUND_SOURCE';END IF;
 IF EXISTS(SELECT 1 FROM private.closure_executions_v5 WHERE state<>'CLOSED')
 OR EXISTS(SELECT 1 FROM private.retention_jobs WHERE status='CLAIMED' AND lease_until>clock_timestamp())
 OR EXISTS(SELECT 1 FROM private.retention_storage_actions WHERE state='DISPATCHED')
 THEN RAISE EXCEPTION 'AGREEMENT_HOSTED_ACTIVE_PRIVACY_WORK';END IF;
END $target$;
DO $engine$ BEGIN
 IF current_setting('server_version_num')::integer<>170011
 OR current_setting('composite_type_mismatch',true) IS DISTINCT FROM NULL
 THEN RAISE EXCEPTION 'AGREEMENT_HOSTED_ENGINE_CHANGED';END IF;
END $engine$;
DO $catalog$ DECLARE actual jsonb;observed jsonb;expected jsonb;entry record;BEGIN
WITH app_namespaces AS MATERIALIZED (
  SELECT oid, nspname FROM pg_namespace
  WHERE nspname IN ('public', 'private', 'rls_private')
), app_relations AS MATERIALIZED (
  SELECT c.*, n.nspname
  FROM pg_class c JOIN app_namespaces n ON n.oid = c.relnamespace
  WHERE c.relkind IN ('r', 'p', 'v', 'm', 'f', 'S', 'c')
), managed_relations AS MATERIALIZED (
  SELECT c.*, n.nspname
  FROM pg_class c JOIN pg_namespace n ON n.oid = c.relnamespace
  WHERE (n.nspname = 'auth' AND c.relname IN
    ('users', 'identities', 'sessions', 'refresh_tokens'))
    OR (n.nspname = 'storage' AND c.relname = 'objects')
    OR (n.nspname = 'realtime' AND c.relname = 'messages')
), target_relations AS MATERIALIZED (
  SELECT * FROM app_relations UNION ALL SELECT * FROM managed_relations
), relation_rows AS MATERIALIZED (
  SELECT c.nspname AS schema, c.relname AS name, c.relkind AS kind,
    pg_get_userbyid(c.relowner) AS owner, c.relacl::text AS acl,
    c.relrowsecurity AS rls, c.relforcerowsecurity AS force_rls,
    c.relpersistence AS persistence, c.relispartition AS is_partition,
    c.relreplident AS replica_identity, c.reloptions AS options,
    am.amname AS access_method,
    (SELECT spcname FROM pg_tablespace WHERE oid = c.reltablespace) AS tablespace,
    (SELECT coalesce(jsonb_agg(jsonb_build_object(
      'position', a.attnum, 'name', a.attname,
      'type', format_type(a.atttypid, a.atttypmod),
      'not_null', a.attnotnull, 'identity', a.attidentity,
      'generated', a.attgenerated, 'acl', a.attacl::text,
      'collation', CASE WHEN a.attcollation = 0 THEN NULL
        ELSE a.attcollation::regcollation::text END,
      'storage', a.attstorage, 'compression', a.attcompression,
      'default_or_generated', pg_get_expr(d.adbin, d.adrelid, true)
    ) ORDER BY a.attnum), '[]'::jsonb)
      FROM pg_attribute a LEFT JOIN pg_attrdef d
        ON d.adrelid = a.attrelid AND d.adnum = a.attnum
      WHERE a.attrelid = c.oid AND a.attnum > 0 AND NOT a.attisdropped) AS columns,
    (SELECT coalesce(jsonb_agg(a.attnum ORDER BY a.attnum), '[]'::jsonb)
      FROM pg_attribute a WHERE a.attrelid = c.oid
        AND a.attnum > 0 AND a.attisdropped) AS dropped_column_positions
  FROM target_relations c LEFT JOIN pg_am am ON am.oid = c.relam
), function_rows AS MATERIALIZED (
  SELECT n.nspname AS schema, p.proname AS name,
    pg_get_function_identity_arguments(p.oid) AS identity_arguments,
    pg_get_function_result(p.oid) AS returns, p.prokind AS kind,
    l.lanname AS language, pg_get_userbyid(p.proowner) AS owner,
    p.prosecdef AS security_definer, p.provolatile AS volatility,
    p.proisstrict AS strict, p.proparallel AS parallel,
    p.proleakproof AS leakproof, p.proretset AS returns_set,
    p.procost AS cost, p.prorows AS rows, p.proconfig AS settings,
    p.proacl::text AS acl, p.pronargdefaults AS default_argument_count,
    md5(pg_get_function_arguments(p.oid)) AS pinned_arguments_md5,
    md5(p.prosrc) AS body_md5, length(p.prosrc) AS body_chars,
    md5(pg_get_functiondef(p.oid)) AS pinned_definition_md5,
    CASE WHEN p.prosupport = 0 THEN NULL
      ELSE p.prosupport::regprocedure::text END AS support_function,
    (SELECT coalesce(jsonb_agg(jsonb_build_object(
      'role', r.rolname, 'execute', has_function_privilege(r.oid, p.oid, 'EXECUTE'),
      'schema_usage', has_schema_privilege(r.oid, n.oid, 'USAGE')
    ) ORDER BY r.rolname), '[]'::jsonb)
      FROM pg_roles r WHERE r.rolname IN
        ('anon', 'authenticated', 'authenticator', 'service_role')) AS effective_access
  FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace
    JOIN pg_language l ON l.oid = p.prolang
  WHERE (n.nspname IN ('public', 'private', 'rls_private')
    OR (n.nspname = 'auth' AND p.proname IN ('uid', 'jwt', 'role', 'email')))
    AND p.prokind IN ('f', 'p')
), constraint_rows AS MATERIALIZED (
  SELECT c.nspname AS schema, c.relname AS relation, co.conname AS name,
    co.contype AS kind, co.condeferrable AS deferrable,
    co.condeferred AS initially_deferred, co.convalidated AS validated,
    co.connoinherit AS no_inherit,
    pg_get_constraintdef(co.oid, true) AS definition
  FROM pg_constraint co JOIN target_relations c ON c.oid = co.conrelid
), index_rows AS MATERIALIZED (
  SELECT c.nspname AS schema, c.relname AS relation, x.relname AS name,
    pg_get_indexdef(i.indexrelid) AS definition, x.reloptions AS options,
    i.indisunique AS is_unique, i.indisprimary AS is_primary,
    i.indisexclusion AS is_exclusion, i.indnullsnotdistinct AS nulls_not_distinct,
    i.indisvalid AS valid, i.indisready AS ready, i.indislive AS live,
    i.indimmediate AS immediate, i.indisreplident AS replica_identity,
    (SELECT coalesce(jsonb_agg(co.conname ORDER BY co.conname), '[]'::jsonb)
      FROM pg_constraint co WHERE co.conindid = i.indexrelid
        AND co.conrelid = c.oid AND co.contype IN ('p', 'u', 'x')) AS constraints
  FROM pg_index i JOIN target_relations c ON c.oid = i.indrelid
    JOIN pg_class x ON x.oid = i.indexrelid
), policy_rows AS MATERIALIZED (
  SELECT c.nspname AS schema, c.relname AS relation, p.polname AS name,
    p.polcmd AS command, p.polpermissive AS permissive,
    (SELECT jsonb_agg(CASE WHEN r = 0 THEN 'PUBLIC'
      ELSE pg_get_userbyid(r) END ORDER BY CASE WHEN r = 0 THEN 'PUBLIC'
      ELSE pg_get_userbyid(r) END) FROM unnest(p.polroles) r) AS roles,
    pg_get_expr(p.polqual, p.polrelid, true) AS using_expression,
    pg_get_expr(p.polwithcheck, p.polrelid, true) AS with_check_expression
  FROM pg_policy p JOIN target_relations c ON c.oid = p.polrelid
), trigger_rows AS MATERIALIZED (
  SELECT n.nspname AS schema, c.relname AS relation, t.tgname AS name,
    pg_get_triggerdef(t.oid, true) AS definition, t.tgenabled AS enabled,
    t.tgfoid::regprocedure::text AS function_signature,
    t.tgdeferrable AS deferrable, t.tginitdeferred AS initially_deferred
  FROM pg_trigger t JOIN pg_class c ON c.oid = t.tgrelid
    JOIN pg_namespace n ON n.oid = c.relnamespace
    JOIN pg_proc f ON f.oid = t.tgfoid
    JOIN pg_namespace fn ON fn.oid = f.pronamespace
  WHERE NOT t.tgisinternal AND (c.oid IN (SELECT oid FROM target_relations)
    OR fn.nspname IN ('public', 'private', 'rls_private'))
), schema_rows AS MATERIALIZED (
  SELECT nspname AS name, pg_get_userbyid(nspowner) AS owner, nspacl::text AS acl
  FROM pg_namespace WHERE nspname IN ('public', 'private', 'rls_private',
    'auth', 'storage', 'realtime', 'extensions', 'graphql_public')
), membership_rows AS MATERIALIZED (
  SELECT pg_get_userbyid(m.roleid) AS role, pg_get_userbyid(m.member) AS member,
    pg_get_userbyid(m.grantor) AS grantor, m.admin_option,
    m.inherit_option, m.set_option
  FROM pg_auth_members m
), default_acl_rows AS MATERIALIZED (
  SELECT pg_get_userbyid(d.defaclrole) AS owner,
    CASE WHEN d.defaclnamespace = 0 THEN NULL
      ELSE d.defaclnamespace::regnamespace::text END AS schema,
    d.defaclobjtype AS kind, d.defaclacl::text AS acl
  FROM pg_default_acl d
), safe_setting_rows AS MATERIALIZED (
  SELECT CASE WHEN s.setdatabase = 0 THEN NULL
      ELSE (SELECT datname FROM pg_database WHERE oid = s.setdatabase) END AS database,
    CASE WHEN s.setrole = 0 THEN NULL ELSE pg_get_userbyid(s.setrole) END AS role,
    x.setting
  FROM pg_db_role_setting s CROSS JOIN LATERAL unnest(s.setconfig) x(setting)
  WHERE split_part(x.setting, '=', 1) IN ('search_path', 'pgrst.db_schemas',
    'pgrst.db_extra_search_path', 'pgrst.db_pre_request', 'pgrst.db_root_spec',
    'statement_timeout', 'idle_in_transaction_session_timeout', 'lock_timeout',
    'default_transaction_read_only')
), catalog_sections AS (
  SELECT 'application_relations' AS name,
    coalesce(jsonb_agg(to_jsonb(r) ORDER BY schema, name), '[]'::jsonb) AS items
    FROM relation_rows r WHERE schema IN ('public', 'private', 'rls_private')
  UNION ALL SELECT 'managed_relation_contract',
    coalesce(jsonb_agg(to_jsonb(r) ORDER BY schema, name), '[]'::jsonb)
    FROM relation_rows r WHERE schema IN ('auth', 'storage', 'realtime')
  UNION ALL SELECT 'constraints',
    coalesce(jsonb_agg(to_jsonb(r) ORDER BY schema, relation, name), '[]'::jsonb) FROM constraint_rows r
  UNION ALL SELECT 'indexes',
    coalesce(jsonb_agg(to_jsonb(r) ORDER BY schema, relation, name), '[]'::jsonb) FROM index_rows r
  UNION ALL SELECT 'policies',
    coalesce(jsonb_agg(to_jsonb(r) ORDER BY schema, relation, name), '[]'::jsonb) FROM policy_rows r
  UNION ALL SELECT 'triggers',
    coalesce(jsonb_agg(to_jsonb(r) ORDER BY schema, relation, name), '[]'::jsonb) FROM trigger_rows r
  UNION ALL SELECT 'function_inventory',
    coalesce(jsonb_agg(to_jsonb(r) ORDER BY schema, name, identity_arguments), '[]'::jsonb) FROM function_rows r
  UNION ALL SELECT 'schemas',
    coalesce(jsonb_agg(to_jsonb(r) ORDER BY name), '[]'::jsonb) FROM schema_rows r
  UNION ALL SELECT 'memberships',
    coalesce(jsonb_agg(to_jsonb(r) ORDER BY role, member, grantor), '[]'::jsonb) FROM membership_rows r
  UNION ALL SELECT 'default_acl',
    coalesce(jsonb_agg(to_jsonb(r) ORDER BY owner, schema, kind), '[]'::jsonb) FROM default_acl_rows r
  UNION ALL SELECT 'safe_role_settings',
    coalesce(jsonb_agg(to_jsonb(r) ORDER BY database, role, setting), '[]'::jsonb) FROM safe_setting_rows r
)
SELECT jsonb_build_object(
  'unit', 'R01_BOOTSTRAP_METADATA_ONLY', 'format_version', 3,
  'captured_at', statement_timestamp(), 'database_name', current_database(),
  'session_role', session_user, 'server_version', current_setting('server_version'),
  'server_version_num', current_setting('server_version_num')::integer,
  'transaction_read_only', current_setting('transaction_read_only'),
  'normalization', jsonb_build_object('search_path', current_setting('search_path'),
    'section_hash', 'md5(ordered JSONB array::text); no OIDs or observation times',
    'rev10_comparison', 'body_md5 is directly comparable; full DDL/expression hashes use a new pinned-path format'),
  'limitations', jsonb_build_array(
    'Metadata capture only; full schema parity and Auth/PostgREST behavior are NOT verified.',
    'No application/Auth data, sequence state, migration-ledger rows, provider settings or hosted service versions are read.',
    'Managed relation metadata describes a contract, not permission to replace managed schemas.',
    'Role/managed-platform differences require explicit review; a section mismatch is not permission to copy hosted operational roles.',
    'Text-function dependency completeness, reference fixtures and closure readiness remain separate checks.'
  ),
  'required_objects', jsonb_build_object(
    'needs', to_regclass('public.needs') IS NOT NULL,
    'auth_users', to_regclass('auth.users') IS NOT NULL,
    'auth_identities', to_regclass('auth.identities') IS NOT NULL,
    'authenticator', EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'authenticator'),
    'closure_pre_request', to_regprocedure('public.rpc_closure_api_guard()') IS NOT NULL),
  'normalized_sections', (SELECT jsonb_object_agg(name, jsonb_build_object(
    'row_count', jsonb_array_length(items), 'md5', md5(items::text)) ORDER BY name) FROM catalog_sections),
  -- Full metadata rows make a differing digest diagnosable and allow a faithful
  -- disposable bootstrap. Keep the output in the private evidence store; source
  -- definitions/defaults may include operational literals and require review
  -- before any derived schema is published. No business rows are selected.
  'catalog_sections', (SELECT jsonb_object_agg(name, items ORDER BY name) FROM catalog_sections),
  'function_definitions', (SELECT coalesce(jsonb_agg(jsonb_build_object(
    'schema', n.nspname, 'name', p.proname,
    'identity_arguments', pg_get_function_identity_arguments(p.oid),
    'definition', pg_get_functiondef(p.oid)
  ) ORDER BY n.nspname, p.proname, pg_get_function_identity_arguments(p.oid)), '[]'::jsonb)
    FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace
    WHERE (n.nspname IN ('public', 'private', 'rls_private')
      OR (n.nspname = 'auth' AND p.proname IN ('uid', 'jwt', 'role', 'email')))
      AND p.prokind IN ('f', 'p')),
  'function_inventory', (SELECT items FROM catalog_sections WHERE name = 'function_inventory'),
  'view_definitions', (SELECT coalesce(jsonb_agg(jsonb_build_object(
    'schema', c.nspname, 'name', c.relname,
    'definition', pg_get_viewdef(c.oid, true)
  ) ORDER BY c.nspname, c.relname), '[]'::jsonb)
    FROM app_relations c WHERE c.relkind = 'v'),
  'schemas', (SELECT items FROM catalog_sections WHERE name = 'schemas'),
  'memberships', (SELECT items FROM catalog_sections WHERE name = 'memberships'),
  'default_acl', (SELECT items FROM catalog_sections WHERE name = 'default_acl'),
  'safe_role_settings', (SELECT items FROM catalog_sections WHERE name = 'safe_role_settings'),
  'roles', (SELECT coalesce(jsonb_agg(jsonb_build_object(
    'name', rolname, 'superuser', rolsuper, 'inherit', rolinherit,
    'bypassrls', rolbypassrls, 'canlogin', rolcanlogin,
    'createrole', rolcreaterole, 'createdb', rolcreatedb,
    'replication', rolreplication) ORDER BY rolname), '[]'::jsonb) FROM pg_roles),
  'extensions', (SELECT coalesce(jsonb_agg(jsonb_build_object(
    'name', e.extname, 'schema', n.nspname, 'version', e.extversion,
    'owner', pg_get_userbyid(e.extowner), 'relocatable', e.extrelocatable
  ) ORDER BY e.extname), '[]'::jsonb)
    FROM pg_extension e JOIN pg_namespace n ON n.oid = e.extnamespace),
  'sequences', (SELECT coalesce(jsonb_agg(jsonb_build_object(
    'schema', c.nspname, 'name', c.relname, 'type', format_type(s.seqtypid, NULL),
    -- Decimal strings preserve all bigint bits through JSON/JavaScript transport.
    'start', s.seqstart::text, 'increment', s.seqincrement::text, 'min', s.seqmin::text,
    'max', s.seqmax::text, 'cache', s.seqcache::text, 'cycle', s.seqcycle,
    'owned_by', (SELECT coalesce(jsonb_agg(jsonb_build_object(
      'schema', n.nspname, 'relation', t.relname, 'column', a.attname,
      'dependency_kind', d.deptype) ORDER BY n.nspname, t.relname, a.attname), '[]'::jsonb)
      FROM pg_depend d JOIN pg_class t ON t.oid = d.refobjid
        JOIN pg_namespace n ON n.oid = t.relnamespace
        JOIN pg_attribute a ON a.attrelid = t.oid AND a.attnum = d.refobjsubid
      WHERE d.classid = 'pg_class'::regclass AND d.objid = c.oid
        AND d.refclassid = 'pg_class'::regclass AND d.deptype IN ('a', 'i'))
  ) ORDER BY c.nspname, c.relname), '[]'::jsonb)
    FROM pg_sequence s JOIN app_relations c ON c.oid = s.seqrelid),
  'event_triggers', (SELECT coalesce(jsonb_agg(jsonb_build_object(
    'name', evtname, 'event', evtevent, 'owner', pg_get_userbyid(evtowner),
    'function_signature', evtfoid::regprocedure::text,
    'enabled', evtenabled, 'tags', evttags) ORDER BY evtname), '[]'::jsonb) FROM pg_event_trigger),
  'needs_relation', (SELECT to_jsonb(r) FROM relation_rows r WHERE schema = 'public' AND name = 'needs'),
  'needs_policies', (SELECT coalesce(jsonb_agg(to_jsonb(r) ORDER BY name), '[]'::jsonb)
    FROM policy_rows r WHERE schema = 'public' AND relation = 'needs'),
  'needs_column_select', (SELECT coalesce(jsonb_agg(jsonb_build_object(
    'role', r.rolname, 'column', a.attname,
    'table_select', has_table_privilege(r.oid, c.oid, 'SELECT'),
    'effective_select', has_column_privilege(r.oid, c.oid, a.attnum, 'SELECT')
  ) ORDER BY r.rolname, a.attnum), '[]'::jsonb)
    FROM app_relations c JOIN pg_attribute a ON a.attrelid = c.oid
      CROSS JOIN pg_roles r
    WHERE c.nspname = 'public' AND c.relname = 'needs'
      AND a.attnum > 0 AND NOT a.attisdropped
      AND r.rolname IN ('anon', 'authenticated', 'authenticator', 'service_role')),
  'managed_auth_relations', (SELECT coalesce(jsonb_agg(to_jsonb(r) ORDER BY name), '[]'::jsonb)
    FROM relation_rows r WHERE schema = 'auth'),
  'managed_auth_constraints', (SELECT coalesce(jsonb_agg(to_jsonb(r) ORDER BY relation, name), '[]'::jsonb)
    FROM constraint_rows r WHERE schema = 'auth'),
  'managed_auth_triggers', (SELECT coalesce(jsonb_agg(to_jsonb(r) ORDER BY relation, name), '[]'::jsonb)
    FROM trigger_rows r WHERE schema = 'auth'),
  'unsupported_shapes', jsonb_build_object(
    'nonordinary_application_relations', (SELECT coalesce(jsonb_agg(jsonb_build_object(
      'schema', nspname, 'name', relname, 'kind', relkind,
      'persistence', relpersistence, 'is_partition', relispartition)
      ORDER BY nspname, relname), '[]'::jsonb) FROM app_relations
      WHERE relkind NOT IN ('r', 'S', 'v') OR relpersistence <> 'p' OR relispartition),
    'inheritance', (SELECT coalesce(jsonb_agg(jsonb_build_object(
      'child', i.inhrelid::regclass::text, 'parent', i.inhparent::regclass::text,
      'sequence', i.inhseqno) ORDER BY i.inhrelid::regclass::text, i.inhseqno), '[]'::jsonb)
      FROM pg_inherits i WHERE i.inhrelid IN (SELECT oid FROM app_relations)
        OR i.inhparent IN (SELECT oid FROM app_relations)),
    'rewrite_rules', (SELECT coalesce(jsonb_agg(jsonb_build_object(
      'relation', r.ev_class::regclass::text, 'name', r.rulename,
      'definition_md5', md5(pg_get_ruledef(r.oid, true)))
      ORDER BY r.ev_class::regclass::text, r.rulename), '[]'::jsonb)
      FROM pg_rewrite r WHERE r.ev_class IN (SELECT oid FROM app_relations)
        AND NOT (r.rulename = '_RETURN' AND EXISTS (
          SELECT 1 FROM app_relations c WHERE c.oid = r.ev_class AND c.relkind = 'v'))),
    'custom_types', (SELECT coalesce(jsonb_agg(jsonb_build_object(
      'schema', n.nspname, 'name', t.typname, 'kind', t.typtype)
      ORDER BY n.nspname, t.typname), '[]'::jsonb)
      FROM pg_type t JOIN app_namespaces n ON n.oid = t.typnamespace
      WHERE t.typtype IN ('e', 'd', 'r', 'm') OR (t.typtype = 'b' AND t.typelem = 0)
        OR (t.typtype = 'c'
        AND EXISTS (SELECT 1 FROM pg_class c WHERE c.oid = t.typrelid AND c.relkind = 'c'))),
    'collations', (SELECT coalesce(jsonb_agg(jsonb_build_object(
      'schema', n.nspname, 'name', c.collname)
      ORDER BY n.nspname, c.collname), '[]'::jsonb)
      FROM pg_collation c JOIN app_namespaces n ON n.oid = c.collnamespace),
    'operators', (SELECT coalesce(jsonb_agg(jsonb_build_object(
      'schema', n.nspname, 'name', o.oprname,
      'left_type', CASE WHEN o.oprleft = 0 THEN NULL ELSE format_type(o.oprleft, NULL) END,
      'right_type', CASE WHEN o.oprright = 0 THEN NULL ELSE format_type(o.oprright, NULL) END)
      ORDER BY n.nspname, o.oprname, o.oprleft::regtype::text, o.oprright::regtype::text), '[]'::jsonb)
      FROM pg_operator o JOIN app_namespaces n ON n.oid = o.oprnamespace),
    'casts', (SELECT coalesce(jsonb_agg(jsonb_build_object(
      'source', format_type(c.castsource, NULL), 'target', format_type(c.casttarget, NULL),
      'context', c.castcontext, 'method', c.castmethod)
      ORDER BY format_type(c.castsource, NULL), format_type(c.casttarget, NULL)), '[]'::jsonb)
      FROM pg_cast c JOIN pg_type s ON s.oid = c.castsource JOIN pg_type t ON t.oid = c.casttarget
      WHERE s.typnamespace IN (SELECT oid FROM app_namespaces)
        OR t.typnamespace IN (SELECT oid FROM app_namespaces)),
    'aggregate_or_window_functions', (SELECT coalesce(jsonb_agg(jsonb_build_object(
      'schema', n.nspname, 'name', p.proname, 'kind', p.prokind,
      'arguments', pg_get_function_identity_arguments(p.oid))
      ORDER BY n.nspname, p.proname, pg_get_function_identity_arguments(p.oid)), '[]'::jsonb)
      FROM pg_proc p JOIN app_namespaces n ON n.oid = p.pronamespace
      WHERE p.prokind NOT IN ('f', 'p'))
  )
) INTO actual;
SELECT jsonb_object_agg(key,jsonb_build_object('row_count',jsonb_array_length(value),'sha256',encode(sha256(convert_to(value::text,'UTF8')),'hex'))) INTO observed FROM jsonb_each(actual->'catalog_sections');
expected:='{"application_relations":{"row_count":170,"sha256":"af7c35cf5afea13d03a2b7c9f85f28afbcab57f2b3260c81a1cb68d1edd638d0"},"constraints":{"row_count":1187,"sha256":"c48f04ffbd9153a52328cca4a5736c8f3f5d7bf474bbd3e4a1229624fe0b201d"},"default_acl":{"row_count":27,"sha256":"99d917a1a8dbc30f8ec80abd241d1ae069528e6fd1a018c40648e45c38762ac2"},"function_inventory":{"row_count":816,"sha256":"e1271451130bcb8e555ca6d573e73c0352671df2e2415b88e4d7745ae614a77a"},"indexes":{"row_count":427,"sha256":"4ee81eb3a933b5d0fffc45d42a666762b1a7cf38ac7415788489f2062d60e1f8"},"managed_relation_contract":{"row_count":6,"sha256":"0db79d616bfcaeea256d0f21db75e102c6a8341082feab0a2256dadad38634a1"},"memberships":{"row_count":24,"sha256":"402cb405ac97706ddf9990f5589b0f9b7c664e093b05032a45462f519a7c9321"},"policies":{"row_count":88,"sha256":"37acd7699ea3ab74a68b05e258a9cd69ab42d55f5a3d016bc3cfc37d1a6459f5"},"safe_role_settings":{"row_count":13,"sha256":"4392b0f53c75e6ee94fff2fa225ad1a2efb40b002d54f71cc76ca1632a77674e"},"schemas":{"row_count":8,"sha256":"2a58e6949effb453673c59514e121987bc67d66101dab47876c7bc672f178ce9"},"triggers":{"row_count":179,"sha256":"df7ad830f78331d6d9167a80e1277a2ad0d7f3276b064b1fe8b7e741ad91acb2"}}'::jsonb;
IF observed IS DISTINCT FROM expected THEN RAISE EXCEPTION 'AGREEMENT_HOSTED_FULL_CATALOG_DRIFT' USING DETAIL='AGREEMENT812';END IF;
FOR entry IN SELECT * FROM jsonb_each_text('{"event_triggers":"ed22376d551ccd4a1c76740b83d57b476dfca81643f95dfdace6044cd7530c74","function_definitions":"c068313e86ad24c93558873fda15ef9d83753810c7f571e535b118881bcc7bd2","sequences":"06f86dc6d418a8471afa428b772b61fc49e04a22df20454a608b6a053e66fe70","view_definitions":"4f53cda18c2baa0c0354bb5f9a3ecbe5ed12ab4d8e11ba873c2f11161202b945"}'::jsonb) LOOP
 IF encode(sha256(convert_to((actual->entry.key)::text,'UTF8')),'hex') IS DISTINCT FROM entry.value THEN RAISE EXCEPTION 'AGREEMENT_HOSTED_EXTRA_METADATA_DRIFT' USING DETAIL=entry.key;END IF;
END LOOP;END $catalog$;
DO $new_attributes$ DECLARE a record;seen integer:=0;BEGIN
 FOR a IN SELECT att.* FROM pg_attribute att JOIN pg_class c ON c.oid=att.attrelid
 JOIN pg_namespace n ON n.oid=c.relnamespace
 WHERE n.nspname||'.'||c.relname||'.'||att.attname=ANY(ARRAY[
 'private.retention_jobs.agreement_id','private.retention_jobs.group_id',
 'public.agreement_execution.cancelled_at','public.agreement_execution.cancelled_at_source']) LOOP
 seen:=seen+1;
 IF a.attisdropped OR a.attnum<=0 THEN RAISE EXCEPTION 'AGREEMENT_HOSTED_NEW_ATTRIBUTE_INVALID';END IF;
IF a.attoptions IS NOT NULL
 THEN RAISE EXCEPTION 'AGREEMENT_HOSTED_UNEXPECTED_ATTRIBUTE_OPTIONS';END IF;
 END LOOP;
 IF seen<>4 THEN RAISE EXCEPTION 'AGREEMENT_HOSTED_NEW_ATTRIBUTE_COUNT';END IF;
END $new_attributes$;
DO $physical$ DECLARE current_physical jsonb;current_seals jsonb;previous jsonb;k text;BEGIN
SELECT coalesce(jsonb_agg(jsonb_build_object('relation',c.oid::regclass::text,'relnatts',c.relnatts-CASE WHEN n.nspname||'.'||c.relname IN('private.retention_jobs','public.agreement_execution') THEN 2 ELSE 0 END,'attributes',(SELECT jsonb_agg(to_jsonb(a) ORDER BY a.attnum) FROM pg_attribute a WHERE a.attrelid=c.oid AND NOT(n.nspname||'.'||c.relname||'.'||a.attname=ANY(ARRAY['private.retention_jobs.agreement_id','private.retention_jobs.group_id','public.agreement_execution.cancelled_at','public.agreement_execution.cancelled_at_source'])))) ORDER BY c.oid::regclass::text),'[]'::jsonb) INTO current_physical FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace WHERE n.nspname IN('public','private','rls_private') AND c.relkind IN('r','p','v','m');
IF current_physical IS DISTINCT FROM (SELECT physical FROM pg_temp.agreement_hosted_before)
 THEN RAISE EXCEPTION 'AGREEMENT_HOSTED_EXISTING_PHYSICAL_ATTRIBUTE_CHANGED';END IF;
 SELECT seals INTO STRICT previous FROM pg_temp.agreement_hosted_before;
 current_seals:=jsonb_build_object('sourceDigest',private.closure_source_digest_v5(),
 'schemaDigest',private.closure_schema_digest_v5_139(),'erasureDigest',private.closure_erasure_program_digest_v5(),
 'exportProjectionDigest',private.data_export_projection_sha_v5(),
 'sourceReady',private.retention_ai_source_ready(),'bindingsUnbound',
 private.retention_execution_binding() IS NULL AND private.data_export_policy_binding() IS NULL
 AND private.closure_binding_v5() IS NULL AND private.closure_erasure_binding_v5() IS NULL);
 FOREACH k IN ARRAY ARRAY['schemaDigest','sourceDigest','erasureDigest','exportProjectionDigest'] LOOP
 IF current_seals->>k IS NULL OR current_seals->>k !~ '^[a-f0-9]{64}$'
 OR current_seals->>k IS NOT DISTINCT FROM previous->>k
 THEN RAISE EXCEPTION 'AGREEMENT_HOSTED_LOCAL_SEAL_NOT_CHANGED' USING DETAIL=k;END IF;
 END LOOP;
END $physical$;
SELECT jsonb_build_object('status','AGREEMENT_HOSTED_812_READBACK_PASS','routines',812,'relations',170,'nativeRunId',49232904780,'policyActivated',false)||jsonb_build_object('sourceDigest',private.closure_source_digest_v5(),
 'schemaDigest',private.closure_schema_digest_v5_139(),'erasureDigest',private.closure_erasure_program_digest_v5(),
 'exportProjectionDigest',private.data_export_projection_sha_v5(),
 'sourceReady',private.retention_ai_source_ready(),'bindingsUnbound',
 private.retention_execution_binding() IS NULL AND private.data_export_policy_binding() IS NULL
 AND private.closure_binding_v5() IS NULL AND private.closure_erasure_binding_v5() IS NULL) AS agreement_hosted_readback;
NOTIFY pgrst,'reload schema';
COMMIT;
