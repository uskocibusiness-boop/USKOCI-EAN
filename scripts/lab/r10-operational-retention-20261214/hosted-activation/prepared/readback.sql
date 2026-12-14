BEGIN ISOLATION LEVEL REPEATABLE READ READ ONLY;
SET LOCAL search_path=pg_catalog;
SET LOCAL timezone='UTC';
SET LOCAL lock_timeout='5s';
SET LOCAL statement_timeout='120s';
DO $target$ BEGIN
 IF current_user<>'postgres' OR current_database()<>'postgres'
 OR current_setting('server_version_num')::integer/10000<>17
 OR (SELECT count(*) FROM uskoci_lab.environment_marker)<>1
 OR NOT EXISTS(SELECT 1 FROM uskoci_lab.environment_marker
  WHERE project_ref='fvyqqudqvizjrxaflhex' AND purpose='ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION')
 OR (SELECT count(*) FROM supabase_migrations.schema_migrations WHERE name='r10_operational_retention_20261214')<>1
 OR current_setting('check_function_bodies')<>'on'
 THEN RAISE EXCEPTION 'HOSTED_ACTIVATION_WRONG_TARGET_OR_SOURCE';END IF;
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
expected:='{"application_relations":{"row_count":170,"sha256":"9f859438ed32b7d80d5bbf9bb443d4a522d7d2424642739a5b59307cd9727ba0"},"constraints":{"row_count":1188,"sha256":"f2b906cc870d825b3a052c5833ebf180d02a7392cf9f5a5c35b9429e577939fb"},"default_acl":{"row_count":27,"sha256":"99d917a1a8dbc30f8ec80abd241d1ae069528e6fd1a018c40648e45c38762ac2"},"function_inventory":{"row_count":854,"sha256":"de56f7351aed94564aa985dca8508feb75d30ece19dd3ce2b6c67e1e185af25d"},"indexes":{"row_count":437,"sha256":"b0ee6cff819e5d61fe4cc0ceb772944c508b4987d724a7df6a2b86b742f06577"},"managed_relation_contract":{"row_count":6,"sha256":"0db79d616bfcaeea256d0f21db75e102c6a8341082feab0a2256dadad38634a1"},"memberships":{"row_count":24,"sha256":"402cb405ac97706ddf9990f5589b0f9b7c664e093b05032a45462f519a7c9321"},"policies":{"row_count":88,"sha256":"37acd7699ea3ab74a68b05e258a9cd69ab42d55f5a3d016bc3cfc37d1a6459f5"},"safe_role_settings":{"row_count":13,"sha256":"4392b0f53c75e6ee94fff2fa225ad1a2efb40b002d54f71cc76ca1632a77674e"},"schemas":{"row_count":8,"sha256":"2a58e6949effb453673c59514e121987bc67d66101dab47876c7bc672f178ce9"},"triggers":{"row_count":196,"sha256":"53dea20eeab83ab0cfc34f74d246631b182cde63e59e013730de5090ff7759b1"}}'::jsonb;
IF observed IS DISTINCT FROM expected THEN RAISE EXCEPTION 'AGREEMENT_HOSTED_FULL_CATALOG_DRIFT' USING DETAIL='HOSTED850_SINGLE_READINESS_LITERAL_ADMITTED';END IF;
FOR entry IN SELECT * FROM jsonb_each_text('{"event_triggers":"ed22376d551ccd4a1c76740b83d57b476dfca81643f95dfdace6044cd7530c74","function_definitions":"48c6d77520195764549f250fa62ab2bfcd0670019f529ab67b76023be5732f12","sequences":"06f86dc6d418a8471afa428b772b61fc49e04a22df20454a608b6a053e66fe70","view_definitions":"4f53cda18c2baa0c0354bb5f9a3ecbe5ed12ab4d8e11ba873c2f11161202b945"}'::jsonb) LOOP
 IF encode(sha256(convert_to((actual->entry.key)::text,'UTF8')),'hex') IS DISTINCT FROM entry.value THEN RAISE EXCEPTION 'AGREEMENT_HOSTED_EXTRA_METADATA_DRIFT' USING DETAIL=entry.key;END IF;
END LOOP;END $catalog$;
DO $installed$ DECLARE s jsonb;BEGIN
SELECT jsonb_build_object(
 'observedAt',statement_timestamp(),
 'projectRef',(SELECT project_ref FROM uskoci_lab.environment_marker),
 'engineSetting',current_setting('composite_type_mismatch',true),
 'sourceDigest',private.closure_source_digest_v5(),
 'schemaDigest',private.closure_schema_digest_v5_139(),
 'erasureDigest',private.closure_erasure_program_digest_v5(),
 'projectionDigest',private.data_export_projection_sha_v5(),
 'sourceReady',private.retention_ai_source_ready(),
 'structuralReady',(select
 (select count(*)=7 and bool_and(relkind='r' and not relispartition) from pg_class where oid in(
  'public.ai_conversations'::regclass,'public.ai_messages'::regclass,'public.ai_structured_facts'::regclass,
  'public.ai_action_proposals'::regclass,'private.need_draft_save_commands'::regclass,'private.ai_confirmed_pin_pending'::regclass,'private.ai_confirmed_pin_results'::regclass))
 and not exists(select 1 from pg_inherits where inhparent in('public.ai_conversations'::regclass,'public.ai_messages'::regclass,
  'public.ai_structured_facts'::regclass,'public.ai_action_proposals'::regclass,'private.need_draft_save_commands'::regclass,'private.ai_confirmed_pin_pending'::regclass,'private.ai_confirmed_pin_results'::regclass)
  or inhrelid in('public.ai_conversations'::regclass,'public.ai_messages'::regclass,'public.ai_structured_facts'::regclass,
  'public.ai_action_proposals'::regclass,'private.need_draft_save_commands'::regclass,'private.ai_confirmed_pin_pending'::regclass,'private.ai_confirmed_pin_results'::regclass))
 and
 (select array_agg(attname::text||':'||format_type(atttypid,atttypmod)||':'||attnotnull::text||':'||attidentity::text||':'||attgenerated::text order by attname)
  from pg_attribute where attrelid='public.ai_conversations'::regclass and attnum>0 and not attisdropped)
 =array['account_id:uuid:true::','bound_need_id:uuid:false::','completed_at:timestamp with time zone:false::','created_at:timestamp with time zone:true::',
 'fact_schema_version:text:true::','id:uuid:true::','need_edit_base_fingerprint:text:false::','purpose:text:true::',
 'retention_abandoned_at:timestamp with time zone:false::','retention_unbound_origin:boolean:true::','status:text:true::']::text[]
 and (select array_agg(attname::text||':'||format_type(atttypid,atttypmod)||':'||attnotnull::text||':'||attidentity::text||':'||attgenerated::text order by attname)
  from pg_attribute where attrelid='public.ai_messages'::regclass and attnum>0 and not attisdropped)
 =array['account_id:uuid:true::','body:text:true::','conversation_id:uuid:true::','created_at:timestamp with time zone:true::','id:uuid:true::',
 'pin_event_revision:text:false::','proposed_fact_ids:uuid[]:true::','role:text:true::','safety:text:false::','sequence_no:bigint:true:a:']::text[]
 and (select array_agg(attname::text||':'||format_type(atttypid,atttypmod)||':'||attnotnull::text||':'||attidentity::text||':'||attgenerated::text order by attname)
  from pg_attribute where attrelid='private.ai_confirmed_pin_pending'::regclass and attnum>0 and not attisdropped)
 =array['account_id:uuid:true::','changed_at:timestamp with time zone:true::','conversation_id:uuid:true::','location_revision:text:true::']::text[]
 and (select array_agg(attname::text||':'||format_type(atttypid,atttypmod)||':'||attnotnull::text||':'||attidentity::text||':'||attgenerated::text order by attname)
  from pg_attribute where attrelid='private.ai_confirmed_pin_results'::regclass and attnum>0 and not attisdropped)
 =array['account_id:uuid:true::','assistant_message:text:true::','context_hash:text:true::','conversation_id:uuid:true::','created_at:timestamp with time zone:true::','description:text:false::','description_depends:boolean:true::','location_revision:text:true::','title:text:false::','title_depends:boolean:true::']::text[]
 and (select array_agg(conrelid::regclass::text order by conrelid::regclass::text) from pg_constraint where contype='f' and confrelid='public.ai_conversations'::regclass)
 =array['private.ai_confirmed_pin_pending','private.ai_confirmed_pin_results','private.need_draft_save_commands','public.ai_action_proposals','public.ai_messages','public.ai_structured_facts']::text[]
 and not exists(select 1 from pg_constraint c where contype='f' and confrelid='public.ai_conversations'::regclass and
  (confdeltype<>'c' or confkey<>array[1]::smallint[] or conkey<>array[(select attnum from pg_attribute where attrelid=c.conrelid and attname='conversation_id' and not attisdropped)]::smallint[]))
 and not exists(select 1 from pg_constraint where contype='f' and confrelid='public.ai_messages'::regclass)
 -- Exact admitted trigger functions and events: an added/changed DELETE or
 -- statement trigger cannot silently introduce an unreviewed side effect.
 and (select array_agg(t.tgrelid::regclass::text||':'||t.tgname||':'||t.tgtype::text||':'||p.proname||':'||md5(p.prosrc)
   order by t.tgrelid::regclass::text,t.tgname) from pg_trigger t join pg_proc p on p.oid=t.tgfoid
   where not t.tgisinternal and t.tgrelid in('public.ai_conversations'::regclass,'public.ai_messages'::regclass,
    'public.ai_structured_facts'::regclass,'public.ai_action_proposals'::regclass,'private.need_draft_save_commands'::regclass,'private.ai_confirmed_pin_pending'::regclass,'private.ai_confirmed_pin_results'::regclass))
 =array[
  'public.ai_action_proposals:guard_ai_proposal_write_trg:19:guard_ai_proposal_write:0ec9c38c1bfa92db7ce18a68f86ea1a0',
  'public.ai_action_proposals:guard_retention_ai_proposals_trg:31:guard_retention_ai_child:7def0dcc456de4d51b602206c935b756',
  'public.ai_conversations:guard_need_edit_base_marker_trg:23:guard_need_edit_base_marker:7ac64bd041337bed63050ab1d685caf1',
  'public.ai_conversations:guard_retention_ai_origin_trg:23:guard_retention_ai_origin:da806150d17097506a9545731f95c4f3',
  'public.ai_conversations:pre_v3_closure_ai_conversation:23:closure_guard_owned_write:b16762632a542275c96ca8153b27c7ce',
  'public.ai_messages:guard_retention_ai_messages_trg:31:guard_retention_ai_child:7def0dcc456de4d51b602206c935b756',
  'public.ai_messages:pre_v3_closure_ai_message:7:closure_guard_owned_write:b16762632a542275c96ca8153b27c7ce',
  'public.ai_structured_facts:guard_ai_fact_schema_trg:23:guard_ai_fact_schema:5d8d1a2fb5bc8d5d7cdb93ce686ed49b',
  'public.ai_structured_facts:guard_ai_fact_write_trg:19:guard_ai_fact_write:a12fe88a4e6e77821eaf87454dd24ab6',
  'public.ai_structured_facts:guard_resolved_location_fact_trg:23:guard_resolved_location_fact:08fb5e837ee4cfe8c1e56fb9589b5dc2',
  'public.ai_structured_facts:guard_retention_ai_facts_trg:31:guard_retention_ai_child:7def0dcc456de4d51b602206c935b756',
  'public.ai_structured_facts:invalidate_resolved_location_fact_trg:21:invalidate_resolved_location_fact:998febc1ba2a93e6737d77ee46ce0d72',
  'public.ai_structured_facts:pre_v3_closure_ai_fact:23:closure_guard_owned_write:b16762632a542275c96ca8153b27c7ce'
 ]::text[]
 and not exists(select 1 from pg_trigger t join pg_proc p on p.oid=t.tgfoid where not t.tgisinternal
  and t.tgrelid in('public.ai_conversations'::regclass,'public.ai_messages'::regclass,'public.ai_structured_facts'::regclass,
  'public.ai_action_proposals'::regclass,'private.need_draft_save_commands'::regclass,'private.ai_confirmed_pin_pending'::regclass,'private.ai_confirmed_pin_results'::regclass)
  and (t.tgenabled<>'O' or t.tgqual is not null or case
      when t.tgrelid='public.ai_conversations'::regclass and t.tgname='pre_v3_closure_ai_conversation' then
       t.tgnargs<>2 or encode(t.tgargs,'hex')<>'4143434f554e54006163636f756e745f696400'
      when (t.tgrelid='public.ai_messages'::regclass and t.tgname='pre_v3_closure_ai_message')
       or (t.tgrelid='public.ai_structured_facts'::regclass and t.tgname='pre_v3_closure_ai_fact') then
       t.tgnargs<>2 or encode(t.tgargs,'hex')<>'434f4e564552534154494f4e00636f6e766572736174696f6e5f696400'
      else t.tgnargs<>0 or octet_length(t.tgargs)<>0 end
    or case when t.tgrelid='public.ai_structured_facts'::regclass and t.tgname='guard_ai_fact_schema_trg' then
      (select array_agg(a.attname::text order by x.ordinality) from unnest(t.tgattr) with ordinality x(attnum,ordinality)
       join pg_attribute a on a.attrelid=t.tgrelid and a.attnum=x.attnum and not a.attisdropped)
       is distinct from array['conversation_id','fact_key','fact_value','fact_schema_version','value_type','display_value']::text[]
      else t.tgattr<>''::int2vector end
    or p.pronamespace<>'private'::regnamespace or not p.prosecdef or p.proconfig is distinct from array['search_path=pg_catalog']::text[]))
 and (select count(*)=3 and bool_and(md5(p.prosrc)=x.body_md5 and p.prosecdef=x.definer and p.proisstrict=x.strict
 and p.provolatile::text=x.volatility and p.prolang=(select oid from pg_language where lanname=x.language)
 and p.proconfig is not distinct from array['search_path=pg_catalog']::text[])
 from (values
 ('private.closure_assert_open(uuid,uuid)','dc9bc4c718593850da4fdb49e612dbd2',true,false,'v','plpgsql'),
 ('private.closure_account_key(uuid)','2dde6ad2462255b188e4f03ffe88edcd',false,true,'i','sql'),
 ('private.closure_account_restricted(uuid)','f4999250c315e0253374d4611291c7ad',true,false,'s','sql')) x(signature,body_md5,definer,strict,volatility,language)
 join pg_proc p on p.oid=to_regprocedure(x.signature))
 -- Pin the complete reviewed139 relation/trigger inventory. Any later schema
 -- addition requires another exact admission review, including semantic sidecars.
 and true),
 'bindings',jsonb_build_array(private.data_export_policy_binding() IS NOT NULL,private.retention_execution_binding() IS NOT NULL,private.retention_need_binding() IS NOT NULL,private.retention_legal_consent_binding() IS NOT NULL,private.retention_agreement_binding() IS NOT NULL,private.retention_upload_binding() IS NOT NULL,private.retention_core_binding() IS NOT NULL,private.retention_operational_binding('TECHNICAL_LOGS_30D') IS NOT NULL,private.retention_operational_binding('NOTIFICATION_TECHNICAL_30D') IS NOT NULL,private.retention_operational_binding('SECURITY_LOGS_90D') IS NOT NULL,private.closure_binding_v5() IS NOT NULL,private.closure_erasure_binding_v5() IS NOT NULL),
 'sourceRows',(SELECT count(*) FROM private.closure_source_v5),
 'erasureRows',(SELECT count(*) FROM private.closure_erasure_source_v5),
 'protected',jsonb_build_object('policies',encode(sha256(convert_to((SELECT coalesce(jsonb_agg(to_jsonb(x) ORDER BY id),'[]'::jsonb) FROM private.retention_policy_sets x)::text,'UTF8')),'hex'),
'rules',encode(sha256(convert_to((SELECT coalesce(jsonb_agg(to_jsonb(x) ORDER BY policy_id,data_class),'[]'::jsonb) FROM private.retention_policy_rules x)::text,'UTF8')),'hex'),
'classes',encode(sha256(convert_to((SELECT coalesce(jsonb_agg(to_jsonb(x) ORDER BY code),'[]'::jsonb) FROM private.retention_data_classes x)::text,'UTF8')),'hex'),
'legalDocuments',encode(sha256(convert_to((SELECT coalesce(jsonb_agg(to_jsonb(x) ORDER BY id),'[]'::jsonb) FROM private.legal_document_versions x)::text,'UTF8')),'hex'),
'processorMaps',encode(sha256(convert_to((SELECT coalesce(jsonb_agg(to_jsonb(x) ORDER BY id),'[]'::jsonb) FROM private.processor_map_sets x)::text,'UTF8')),'hex'),
'providerInventory',encode(sha256(convert_to((SELECT coalesce(jsonb_agg(to_jsonb(x) ORDER BY code),'[]'::jsonb) FROM private.processor_provider_inventory x)::text,'UTF8')),'hex'),
'legalAcceptanceCount',(SELECT count(*) FROM public.account_legal_acceptance_events)),
 'emptyWork',jsonb_build_object(
  'exportRequests',(SELECT count(*) FROM public.data_export_requests),
  'exportArtifacts',(SELECT count(*) FROM private.data_export_artifacts),
  'retentionJobs',(SELECT count(*) FROM private.retention_jobs),
  'retentionStorageActions',(SELECT count(*) FROM private.retention_storage_actions),
  'closureExecutions',(SELECT count(*) FROM private.closure_executions_v5),
  'storageObjects',(SELECT count(*) FROM storage.objects)),
 'workerJob',(SELECT jsonb_build_object('jobId',jobid,'jobName',jobname,'schedule',schedule,
  'command',command,'active',active,'database',database,'username',username)
  FROM cron.job WHERE jobname='uskoci_edge_workers'),
 'pushTrigger',(SELECT tgenabled FROM pg_trigger WHERE tgrelid='public.notification_deliveries'::regclass
  AND tgname='trg_wake_push_on_delivery' AND NOT tgisinternal),
 'vaultNames',jsonb_build_object('workerKey',(SELECT count(*) FROM vault.secrets WHERE name='uskoci_edge_worker_key'),
  'baseUrl',(SELECT count(*) FROM vault.secrets WHERE name='uskoci_edge_base_url')),
 'pushReadiness',(SELECT jsonb_build_object('senderVersion',sender_version,'observation',observation,
  'observedAt',observed_at,'lastSuccessAt',last_success_at,
  'freshEnabled',sender_version='PRE_V3_PUSH_READINESS_V1'
    AND (observation='PROBE_ENABLED' OR (observation='TICK_OK' AND last_success_at=observed_at))
    AND observed_at>statement_timestamp()-interval '300 seconds' AND observed_at<=statement_timestamp())
   FROM private.push_runtime_readiness WHERE singleton),
 'probeProofs',(SELECT NULL::jsonb)) INTO s;
IF s->'sourceReady' IS DISTINCT FROM 'true'::jsonb OR s->'structuralReady' IS DISTINCT FROM 'true'::jsonb OR s->'bindings' IS DISTINCT FROM '[true,true,true,true,true,true,true,true,true,true,false,true]'::jsonb OR s->'sourceRows' IS DISTINCT FROM '0'::jsonb OR s->'erasureRows' IS DISTINCT FROM '1'::jsonb OR (SELECT sha256 FROM private.closure_erasure_source_v5 WHERE singleton) IS DISTINCT FROM s->>'sourceDigest' OR private.closure_erasure_binding_v5()->>'adapterVersion' IS DISTINCT FROM 'OWNER_AF_D22_EVENT_ERASURE_V1' OR private.closure_erasure_binding_v5()->>'provenance' IS DISTINCT FROM 'OWNER_AF_D22' OR private.closure_erasure_binding_v5()->'legalPolicyAttested' IS DISTINCT FROM 'false'::jsonb OR (SELECT jsonb_object_agg(k,s->k) FROM unnest(ARRAY['sourceDigest','schemaDigest','erasureDigest','projectionDigest']) k) IS DISTINCT FROM '{"erasureDigest":"5138e7eff0a29a4700764062863a68dd96ca35da1eb551d21c1691b234fb79a0","projectionDigest":"43149b7cd6decd51e7b748bd9ddb4f7d42facf006655e076785d9f8004f1bd01","schemaDigest":"da045a1c29a888ab255e1782f67d6ef49bbb1e6880664c530ca41c9a0e080b99","sourceDigest":"dde70541e44f130cbc964a4db9531739c838ad6494b2b22d1aff2614ba804ddc"}'::jsonb OR (SELECT jsonb_object_agg(k,s->'protected'->k) FROM unnest(ARRAY['policies','rules','classes','legalDocuments']) k) IS DISTINCT FROM '{"classes":"5738e5b0edc1021fcb0075731f5a485091d83aba8276796e1fc00e5c28651a27","legalDocuments":"502b085337942cca998e7de191547cf11e5fe6c4039f01392b0615939a36dc1b","policies":"ea04a36cfce8cd77db28b4af813959b07d1e09def0aa7fa160daf8db80582e39","rules":"07f61b7d70ee04e17890fdf0118bdaf7f6c2e5b5facd8eed361b4225da7592fd"}'::jsonb THEN RAISE EXCEPTION 'HOSTED_ACTIVATION_INSTALLED_SOURCE_OR_POLICY_DRIFT';END IF;
END $installed$;
DO $audit$ BEGIN IF (SELECT count(*) FROM private.marketplace_audit_log WHERE entity_id='aead87c3-0d8b-50c4-9463-bdcefcaca314'::uuid AND event_type='R10_OPERATIONAL850_SOURCE_ADMITTED' AND entity_type='SYSTEM' AND actor_user_id IS NULL AND entity_version IS NULL AND detail='{"adapterVersion":"OWNER_AF_D22_EVENT_ERASURE_V1","admissionObservedAt":"2026-12-14T13:07:14.06167+00:00","approvalContinuitySha256":"71e005692d8154fcef1a326d197a0e3b055f8a93c778237a67fa5fe935ab4354","captureSha256":"c882cfa18d21b56bd7211bd04803fe4562083791fef25294a3c01fe86241462f","erasureDigest":"5138e7eff0a29a4700764062863a68dd96ca35da1eb551d21c1691b234fb79a0","legacyClosureActivated":false,"legalPolicyAttested":false,"nativeConfigurationManifestSha256":"fbbccd9e62cdd71e16cecf16295d3d633c0081d6f844daa4c10934b3ecf5e41e","nativeQualificationSha256":"4e772dac61dbd040421992d36104cb8aeb994e3a64d6b9bf8def279f1f87c5c7","nativeRunId":49265610276,"nativeSourceSha":"28de5f7e014b040c8394ec2122f59aa588273bd2","ownerAuthority":["EXISTING_ISOLATED_LAB_CONTINUATION","OWNER_AF_D22","O-09","O-10"],"ownerR53ArchiveSha256":"e652e7eeb9e82e2e0074d1494ba74fd0993f0d9b322f2a7aaf2823761d995f6c","protectedStateAtAdmission":{"classes":"5738e5b0edc1021fcb0075731f5a485091d83aba8276796e1fc00e5c28651a27","legalAcceptanceCount":0,"legalDocuments":"502b085337942cca998e7de191547cf11e5fe6c4039f01392b0615939a36dc1b","policies":"ea04a36cfce8cd77db28b4af813959b07d1e09def0aa7fa160daf8db80582e39","processorMaps":"4f53cda18c2baa0c0354bb5f9a3ecbe5ed12ab4d8e11ba873c2f11161202b945","providerInventory":"4f53cda18c2baa0c0354bb5f9a3ecbe5ed12ab4d8e11ba873c2f11161202b945","rules":"07f61b7d70ee04e17890fdf0118bdaf7f6c2e5b5facd8eed361b4225da7592fd"},"qualifiedPreimageLiteral":"b58700102e1b52a95ab29ff912073d34d31f6cf16b37807f4f277ca8d9cbb31c","readinessChange":"EXACT_SINGLE_DIGEST_LITERAL","schemaDigest":"da045a1c29a888ab255e1782f67d6ef49bbb1e6880664c530ca41c9a0e080b99","sourceDigest":"dde70541e44f130cbc964a4db9531739c838ad6494b2b22d1aff2614ba804ddc","workerProbeEvidence":[{"authenticatedExpectedResult":true,"bodySha256":"4ecd0b72a18244d78e3f3996073b6fd9967c3a926f8d2326e0d57af1fbb7d3ef","fresh":true,"requestId":15,"responseCreatedAt":"2026-12-14T13:06:49.155187+00:00","statusCode":200,"timedOut":false,"transportError":false,"worker":"CLOSURE"},{"authenticatedExpectedResult":true,"bodySha256":"594f259e258cb34bfb65edfca01fd727a6841a2bcc0af86fe560e5ac27c25551","fresh":true,"requestId":14,"responseCreatedAt":"2026-12-14T13:06:49.155187+00:00","statusCode":200,"timedOut":false,"transportError":false,"worker":"EXPORT"},{"authenticatedExpectedResult":true,"bodySha256":"7a9f509bbdd8f9f2ff0b971feba9819766a90f01723a2daa7f295b70b5faf53f","fresh":true,"requestId":13,"responseCreatedAt":"2026-12-14T13:06:49.155187+00:00","statusCode":200,"timedOut":false,"transportError":false,"worker":"PUSH"}]}'::jsonb)<>1 THEN RAISE EXCEPTION 'HOSTED_ACTIVATION_AUDIT_MISSING';END IF;END $audit$;
SELECT jsonb_build_object('status','HOSTED850_SOURCE_EVENT_ERASURE_ADMITTED','sourceDigest',private.closure_source_digest_v5(),'sourceReady',private.retention_ai_source_ready(),'periodicDatasets',9,'erasureBinding',private.closure_erasure_binding_v5(),'legacyClosureBinding',private.closure_binding_v5(),'nativeRunId',49265610276,'captureSha256','c882cfa18d21b56bd7211bd04803fe4562083791fef25294a3c01fe86241462f','admissionWorkerEvidence','[{"authenticatedExpectedResult":true,"bodySha256":"4ecd0b72a18244d78e3f3996073b6fd9967c3a926f8d2326e0d57af1fbb7d3ef","fresh":true,"requestId":15,"responseCreatedAt":"2026-12-14T13:06:49.155187+00:00","statusCode":200,"timedOut":false,"transportError":false,"worker":"CLOSURE"},{"authenticatedExpectedResult":true,"bodySha256":"594f259e258cb34bfb65edfca01fd727a6841a2bcc0af86fe560e5ac27c25551","fresh":true,"requestId":14,"responseCreatedAt":"2026-12-14T13:06:49.155187+00:00","statusCode":200,"timedOut":false,"transportError":false,"worker":"EXPORT"},{"authenticatedExpectedResult":true,"bodySha256":"7a9f509bbdd8f9f2ff0b971feba9819766a90f01723a2daa7f295b70b5faf53f","fresh":true,"requestId":13,"responseCreatedAt":"2026-12-14T13:06:49.155187+00:00","statusCode":200,"timedOut":false,"transportError":false,"worker":"PUSH"}]'::jsonb,'currentState',(SELECT jsonb_build_object(
 'observedAt',statement_timestamp(),
 'projectRef',(SELECT project_ref FROM uskoci_lab.environment_marker),
 'engineSetting',current_setting('composite_type_mismatch',true),
 'sourceDigest',private.closure_source_digest_v5(),
 'schemaDigest',private.closure_schema_digest_v5_139(),
 'erasureDigest',private.closure_erasure_program_digest_v5(),
 'projectionDigest',private.data_export_projection_sha_v5(),
 'sourceReady',private.retention_ai_source_ready(),
 'structuralReady',(select
 (select count(*)=7 and bool_and(relkind='r' and not relispartition) from pg_class where oid in(
  'public.ai_conversations'::regclass,'public.ai_messages'::regclass,'public.ai_structured_facts'::regclass,
  'public.ai_action_proposals'::regclass,'private.need_draft_save_commands'::regclass,'private.ai_confirmed_pin_pending'::regclass,'private.ai_confirmed_pin_results'::regclass))
 and not exists(select 1 from pg_inherits where inhparent in('public.ai_conversations'::regclass,'public.ai_messages'::regclass,
  'public.ai_structured_facts'::regclass,'public.ai_action_proposals'::regclass,'private.need_draft_save_commands'::regclass,'private.ai_confirmed_pin_pending'::regclass,'private.ai_confirmed_pin_results'::regclass)
  or inhrelid in('public.ai_conversations'::regclass,'public.ai_messages'::regclass,'public.ai_structured_facts'::regclass,
  'public.ai_action_proposals'::regclass,'private.need_draft_save_commands'::regclass,'private.ai_confirmed_pin_pending'::regclass,'private.ai_confirmed_pin_results'::regclass))
 and
 (select array_agg(attname::text||':'||format_type(atttypid,atttypmod)||':'||attnotnull::text||':'||attidentity::text||':'||attgenerated::text order by attname)
  from pg_attribute where attrelid='public.ai_conversations'::regclass and attnum>0 and not attisdropped)
 =array['account_id:uuid:true::','bound_need_id:uuid:false::','completed_at:timestamp with time zone:false::','created_at:timestamp with time zone:true::',
 'fact_schema_version:text:true::','id:uuid:true::','need_edit_base_fingerprint:text:false::','purpose:text:true::',
 'retention_abandoned_at:timestamp with time zone:false::','retention_unbound_origin:boolean:true::','status:text:true::']::text[]
 and (select array_agg(attname::text||':'||format_type(atttypid,atttypmod)||':'||attnotnull::text||':'||attidentity::text||':'||attgenerated::text order by attname)
  from pg_attribute where attrelid='public.ai_messages'::regclass and attnum>0 and not attisdropped)
 =array['account_id:uuid:true::','body:text:true::','conversation_id:uuid:true::','created_at:timestamp with time zone:true::','id:uuid:true::',
 'pin_event_revision:text:false::','proposed_fact_ids:uuid[]:true::','role:text:true::','safety:text:false::','sequence_no:bigint:true:a:']::text[]
 and (select array_agg(attname::text||':'||format_type(atttypid,atttypmod)||':'||attnotnull::text||':'||attidentity::text||':'||attgenerated::text order by attname)
  from pg_attribute where attrelid='private.ai_confirmed_pin_pending'::regclass and attnum>0 and not attisdropped)
 =array['account_id:uuid:true::','changed_at:timestamp with time zone:true::','conversation_id:uuid:true::','location_revision:text:true::']::text[]
 and (select array_agg(attname::text||':'||format_type(atttypid,atttypmod)||':'||attnotnull::text||':'||attidentity::text||':'||attgenerated::text order by attname)
  from pg_attribute where attrelid='private.ai_confirmed_pin_results'::regclass and attnum>0 and not attisdropped)
 =array['account_id:uuid:true::','assistant_message:text:true::','context_hash:text:true::','conversation_id:uuid:true::','created_at:timestamp with time zone:true::','description:text:false::','description_depends:boolean:true::','location_revision:text:true::','title:text:false::','title_depends:boolean:true::']::text[]
 and (select array_agg(conrelid::regclass::text order by conrelid::regclass::text) from pg_constraint where contype='f' and confrelid='public.ai_conversations'::regclass)
 =array['private.ai_confirmed_pin_pending','private.ai_confirmed_pin_results','private.need_draft_save_commands','public.ai_action_proposals','public.ai_messages','public.ai_structured_facts']::text[]
 and not exists(select 1 from pg_constraint c where contype='f' and confrelid='public.ai_conversations'::regclass and
  (confdeltype<>'c' or confkey<>array[1]::smallint[] or conkey<>array[(select attnum from pg_attribute where attrelid=c.conrelid and attname='conversation_id' and not attisdropped)]::smallint[]))
 and not exists(select 1 from pg_constraint where contype='f' and confrelid='public.ai_messages'::regclass)
 -- Exact admitted trigger functions and events: an added/changed DELETE or
 -- statement trigger cannot silently introduce an unreviewed side effect.
 and (select array_agg(t.tgrelid::regclass::text||':'||t.tgname||':'||t.tgtype::text||':'||p.proname||':'||md5(p.prosrc)
   order by t.tgrelid::regclass::text,t.tgname) from pg_trigger t join pg_proc p on p.oid=t.tgfoid
   where not t.tgisinternal and t.tgrelid in('public.ai_conversations'::regclass,'public.ai_messages'::regclass,
    'public.ai_structured_facts'::regclass,'public.ai_action_proposals'::regclass,'private.need_draft_save_commands'::regclass,'private.ai_confirmed_pin_pending'::regclass,'private.ai_confirmed_pin_results'::regclass))
 =array[
  'public.ai_action_proposals:guard_ai_proposal_write_trg:19:guard_ai_proposal_write:0ec9c38c1bfa92db7ce18a68f86ea1a0',
  'public.ai_action_proposals:guard_retention_ai_proposals_trg:31:guard_retention_ai_child:7def0dcc456de4d51b602206c935b756',
  'public.ai_conversations:guard_need_edit_base_marker_trg:23:guard_need_edit_base_marker:7ac64bd041337bed63050ab1d685caf1',
  'public.ai_conversations:guard_retention_ai_origin_trg:23:guard_retention_ai_origin:da806150d17097506a9545731f95c4f3',
  'public.ai_conversations:pre_v3_closure_ai_conversation:23:closure_guard_owned_write:b16762632a542275c96ca8153b27c7ce',
  'public.ai_messages:guard_retention_ai_messages_trg:31:guard_retention_ai_child:7def0dcc456de4d51b602206c935b756',
  'public.ai_messages:pre_v3_closure_ai_message:7:closure_guard_owned_write:b16762632a542275c96ca8153b27c7ce',
  'public.ai_structured_facts:guard_ai_fact_schema_trg:23:guard_ai_fact_schema:5d8d1a2fb5bc8d5d7cdb93ce686ed49b',
  'public.ai_structured_facts:guard_ai_fact_write_trg:19:guard_ai_fact_write:a12fe88a4e6e77821eaf87454dd24ab6',
  'public.ai_structured_facts:guard_resolved_location_fact_trg:23:guard_resolved_location_fact:08fb5e837ee4cfe8c1e56fb9589b5dc2',
  'public.ai_structured_facts:guard_retention_ai_facts_trg:31:guard_retention_ai_child:7def0dcc456de4d51b602206c935b756',
  'public.ai_structured_facts:invalidate_resolved_location_fact_trg:21:invalidate_resolved_location_fact:998febc1ba2a93e6737d77ee46ce0d72',
  'public.ai_structured_facts:pre_v3_closure_ai_fact:23:closure_guard_owned_write:b16762632a542275c96ca8153b27c7ce'
 ]::text[]
 and not exists(select 1 from pg_trigger t join pg_proc p on p.oid=t.tgfoid where not t.tgisinternal
  and t.tgrelid in('public.ai_conversations'::regclass,'public.ai_messages'::regclass,'public.ai_structured_facts'::regclass,
  'public.ai_action_proposals'::regclass,'private.need_draft_save_commands'::regclass,'private.ai_confirmed_pin_pending'::regclass,'private.ai_confirmed_pin_results'::regclass)
  and (t.tgenabled<>'O' or t.tgqual is not null or case
      when t.tgrelid='public.ai_conversations'::regclass and t.tgname='pre_v3_closure_ai_conversation' then
       t.tgnargs<>2 or encode(t.tgargs,'hex')<>'4143434f554e54006163636f756e745f696400'
      when (t.tgrelid='public.ai_messages'::regclass and t.tgname='pre_v3_closure_ai_message')
       or (t.tgrelid='public.ai_structured_facts'::regclass and t.tgname='pre_v3_closure_ai_fact') then
       t.tgnargs<>2 or encode(t.tgargs,'hex')<>'434f4e564552534154494f4e00636f6e766572736174696f6e5f696400'
      else t.tgnargs<>0 or octet_length(t.tgargs)<>0 end
    or case when t.tgrelid='public.ai_structured_facts'::regclass and t.tgname='guard_ai_fact_schema_trg' then
      (select array_agg(a.attname::text order by x.ordinality) from unnest(t.tgattr) with ordinality x(attnum,ordinality)
       join pg_attribute a on a.attrelid=t.tgrelid and a.attnum=x.attnum and not a.attisdropped)
       is distinct from array['conversation_id','fact_key','fact_value','fact_schema_version','value_type','display_value']::text[]
      else t.tgattr<>''::int2vector end
    or p.pronamespace<>'private'::regnamespace or not p.prosecdef or p.proconfig is distinct from array['search_path=pg_catalog']::text[]))
 and (select count(*)=3 and bool_and(md5(p.prosrc)=x.body_md5 and p.prosecdef=x.definer and p.proisstrict=x.strict
 and p.provolatile::text=x.volatility and p.prolang=(select oid from pg_language where lanname=x.language)
 and p.proconfig is not distinct from array['search_path=pg_catalog']::text[])
 from (values
 ('private.closure_assert_open(uuid,uuid)','dc9bc4c718593850da4fdb49e612dbd2',true,false,'v','plpgsql'),
 ('private.closure_account_key(uuid)','2dde6ad2462255b188e4f03ffe88edcd',false,true,'i','sql'),
 ('private.closure_account_restricted(uuid)','f4999250c315e0253374d4611291c7ad',true,false,'s','sql')) x(signature,body_md5,definer,strict,volatility,language)
 join pg_proc p on p.oid=to_regprocedure(x.signature))
 -- Pin the complete reviewed139 relation/trigger inventory. Any later schema
 -- addition requires another exact admission review, including semantic sidecars.
 and true),
 'bindings',jsonb_build_array(private.data_export_policy_binding() IS NOT NULL,private.retention_execution_binding() IS NOT NULL,private.retention_need_binding() IS NOT NULL,private.retention_legal_consent_binding() IS NOT NULL,private.retention_agreement_binding() IS NOT NULL,private.retention_upload_binding() IS NOT NULL,private.retention_core_binding() IS NOT NULL,private.retention_operational_binding('TECHNICAL_LOGS_30D') IS NOT NULL,private.retention_operational_binding('NOTIFICATION_TECHNICAL_30D') IS NOT NULL,private.retention_operational_binding('SECURITY_LOGS_90D') IS NOT NULL,private.closure_binding_v5() IS NOT NULL,private.closure_erasure_binding_v5() IS NOT NULL),
 'sourceRows',(SELECT count(*) FROM private.closure_source_v5),
 'erasureRows',(SELECT count(*) FROM private.closure_erasure_source_v5),
 'protected',jsonb_build_object('policies',encode(sha256(convert_to((SELECT coalesce(jsonb_agg(to_jsonb(x) ORDER BY id),'[]'::jsonb) FROM private.retention_policy_sets x)::text,'UTF8')),'hex'),
'rules',encode(sha256(convert_to((SELECT coalesce(jsonb_agg(to_jsonb(x) ORDER BY policy_id,data_class),'[]'::jsonb) FROM private.retention_policy_rules x)::text,'UTF8')),'hex'),
'classes',encode(sha256(convert_to((SELECT coalesce(jsonb_agg(to_jsonb(x) ORDER BY code),'[]'::jsonb) FROM private.retention_data_classes x)::text,'UTF8')),'hex'),
'legalDocuments',encode(sha256(convert_to((SELECT coalesce(jsonb_agg(to_jsonb(x) ORDER BY id),'[]'::jsonb) FROM private.legal_document_versions x)::text,'UTF8')),'hex'),
'processorMaps',encode(sha256(convert_to((SELECT coalesce(jsonb_agg(to_jsonb(x) ORDER BY id),'[]'::jsonb) FROM private.processor_map_sets x)::text,'UTF8')),'hex'),
'providerInventory',encode(sha256(convert_to((SELECT coalesce(jsonb_agg(to_jsonb(x) ORDER BY code),'[]'::jsonb) FROM private.processor_provider_inventory x)::text,'UTF8')),'hex'),
'legalAcceptanceCount',(SELECT count(*) FROM public.account_legal_acceptance_events)),
 'emptyWork',jsonb_build_object(
  'exportRequests',(SELECT count(*) FROM public.data_export_requests),
  'exportArtifacts',(SELECT count(*) FROM private.data_export_artifacts),
  'retentionJobs',(SELECT count(*) FROM private.retention_jobs),
  'retentionStorageActions',(SELECT count(*) FROM private.retention_storage_actions),
  'closureExecutions',(SELECT count(*) FROM private.closure_executions_v5),
  'storageObjects',(SELECT count(*) FROM storage.objects)),
 'workerJob',(SELECT jsonb_build_object('jobId',jobid,'jobName',jobname,'schedule',schedule,
  'command',command,'active',active,'database',database,'username',username)
  FROM cron.job WHERE jobname='uskoci_edge_workers'),
 'pushTrigger',(SELECT tgenabled FROM pg_trigger WHERE tgrelid='public.notification_deliveries'::regclass
  AND tgname='trg_wake_push_on_delivery' AND NOT tgisinternal),
 'vaultNames',jsonb_build_object('workerKey',(SELECT count(*) FROM vault.secrets WHERE name='uskoci_edge_worker_key'),
  'baseUrl',(SELECT count(*) FROM vault.secrets WHERE name='uskoci_edge_base_url')),
 'pushReadiness',(SELECT jsonb_build_object('senderVersion',sender_version,'observation',observation,
  'observedAt',observed_at,'lastSuccessAt',last_success_at,
  'freshEnabled',sender_version='PRE_V3_PUSH_READINESS_V1'
    AND (observation='PROBE_ENABLED' OR (observation='TICK_OK' AND last_success_at=observed_at))
    AND observed_at>statement_timestamp()-interval '300 seconds' AND observed_at<=statement_timestamp())
   FROM private.push_runtime_readiness WHERE singleton),
 'probeProofs',(SELECT NULL::jsonb))),'transportScope','CURRENT_DATABASE_STATUS_AND_HISTORICAL_ADMISSION_PROBES_NOT_PERMANENT_PROVIDER_CERTIFICATION') AS hosted_activation_readback;
ROLLBACK;
